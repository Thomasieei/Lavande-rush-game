extends Node
## Sauvegardes locales versionnées (user://saves/slot_N.json).
##
## Enveloppe : format, version, version du jeu, date, somme SHA-256 de la charge utile.
## Écriture atomique : fichier temporaire relu et vérifié, puis l'ancien fichier devient .bak.
## Lecture : si le fichier principal est corrompu, repli sur .bak ; sinon il est isolé en .corrupt.
## Migrations : une fonction par version (N -> N+1), appliquées dans l'ordre au chargement.
## Sauvegarde automatique : mise en arrière-plan Android, perte de focus, fermeture, minuterie.
## La charge utile ne référence le contenu que par IDs stables de GameData.
## Ces sauvegardes sont locales : l'autorité serveur sur objets et monnaie arrive à l'étape 7.

const FORMAT := "eternal.save"
const VERSION := 1
const SLOT_COUNT := 3
const AUTOSAVE_SECONDS := 120.0

enum Result { OK, MISSING, CORRUPT, RECOVERED_FROM_BACKUP, TOO_NEW, WRITE_FAILED }

var save_dir := "user://saves/"
var active_slot := -1
var data: Dictionary = {}  # charge utile de la partie en cours
var last_result: Result = Result.OK
var last_save_ms := 0.0

## Migrations indexées par version source. Chaque Callable reçoit et renvoie la charge utile.
var _migrations: Dictionary = {}
var _autosave_timer: Timer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_autosave_timer = Timer.new()
	_autosave_timer.wait_time = AUTOSAVE_SECONDS
	_autosave_timer.timeout.connect(autosave)
	add_child(_autosave_timer)

func has_active_game() -> bool:
	return active_slot >= 0 and not data.is_empty()

# --- Partie -------------------------------------------------------------------

func new_game(slot: int) -> Dictionary:
	active_slot = slot
	data = _default_payload()
	_autosave_timer.start()
	EventBus.game_started.emit(slot, true)
	return data

func load_game(slot: int) -> Result:
	var payload := read_slot(slot)
	if payload.is_empty():
		return last_result
	active_slot = slot
	data = payload
	_autosave_timer.start()
	EventBus.game_started.emit(slot, false)
	return last_result

func close_game() -> void:
	_autosave_timer.stop()
	active_slot = -1
	data = {}

func save_current() -> bool:
	if not has_active_game():
		return false
	EventBus.save_preparing.emit()
	return write_slot(active_slot, data)

func autosave() -> void:
	if has_active_game():
		save_current()

# --- Lecture / écriture -------------------------------------------------------

func slot_path(slot: int) -> String:
	return save_dir.path_join("slot_%d.json" % slot)

func slot_exists(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot)) or FileAccess.file_exists(slot_path(slot) + ".bak")

## Métadonnées pour l'écran de chargement, sans activer la partie.
func slot_info(slot: int) -> Dictionary:
	var env := _read_envelope(slot_path(slot))
	if env.is_empty():
		env = _read_envelope(slot_path(slot) + ".bak")
	if env.is_empty():
		return {}
	var p: Dictionary = env.payload
	return {"slot": slot, "saved_at": int(env.saved_at), "version": int(env.version),
		"region_id": str(p.get("player", {}).get("region_id", "")),
		"play_time_s": float(p.get("stats", {}).get("play_time_s", 0.0))}

func write_slot(slot: int, payload: Dictionary) -> bool:
	var t0 := Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(save_dir)
	var path := slot_path(slot)
	# Somme calculée sur la forme relue (JSON ne distingue pas 1 de 1.0), donc stable au rechargement.
	var normalized: Dictionary = JSON.parse_string(_canonical(payload))
	var body := _canonical(normalized)
	var env := {"format": FORMAT, "version": VERSION,
		"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"saved_at": int(Time.get_unix_time_from_system()),
		"checksum": body.sha256_text(), "payload": normalized}
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return _write_failed(slot, "ouverture impossible (%s)" % error_string(FileAccess.get_open_error()))
	f.store_string(JSON.stringify(env, "", true, true))
	f.flush()
	var write_err := f.get_error()
	f.close()
	if write_err != OK or _read_envelope(tmp).is_empty():
		DirAccess.remove_absolute(tmp)
		return _write_failed(slot, "vérification après écriture échouée")
	# Rotation sans jamais perdre le dernier exemplaire valide :
	# - principal valide : .bak -> .bak.old, principal -> .bak, puis .tmp -> principal ;
	# - principal corrompu : .bak (dernier valide) n'est pas touché, le principal est isolé ;
	# chaque renommage est vérifié, toute panne restaure l'état précédent et le signale.
	var bak := path + ".bak"
	var old := bak + ".old"
	var main_valid := not _read_envelope(path).is_empty()
	_remove_any(old)
	var rotated := false
	if main_valid:
		if _exists_any(bak) and _rename(bak, old) != OK:
			_remove_any(tmp)
			return _write_failed(slot, "rotation .bak impossible ; sauvegardes précédentes intactes")
		if _rename(path, bak) != OK:
			var back_ok := not _exists_any(old) or _rename(old, bak) == OK
			_remove_any(tmp)
			return _write_failed(slot, "rotation du principal impossible ; principal intact%s" % ("" if back_ok else ", .bak.old à récupérer"))
		rotated = true
	elif FileAccess.file_exists(path):
		if _rename(path, path + ".corrupt_%d" % Time.get_unix_time_from_system()) != OK:
			_remove_any(tmp)
			return _write_failed(slot, "principal corrompu non déplaçable ; .bak intact")
	if _rename(tmp, path) != OK:
		var detail := "dernier exemplaire valide conservé dans .bak"
		if rotated:
			if _rename(bak, path) == OK:
				detail = "sauvegarde précédente restaurée"
				if _exists_any(old):
					_rename(old, bak)
			else:
				detail = "restauration impossible ; sauvegarde précédente dans .bak (relue automatiquement)"
		_remove_any(tmp)
		return _write_failed(slot, "renommage final impossible ; " + detail)
	_remove_any(old)
	last_save_ms = (Time.get_ticks_usec() - t0) / 1000.0
	EventBus.save_completed.emit(slot, true)
	return true

## Lit, vérifie, migre et assainit un emplacement. Renvoie {} en cas d'échec (voir last_result).
func read_slot(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"):
		last_result = Result.MISSING
		return {}
	var env := _read_envelope(path)
	var recovered := false
	if env.is_empty():
		env = _read_envelope(path + ".bak")
		recovered = not env.is_empty()
		if FileAccess.file_exists(path):
			DirAccess.rename_absolute(path, path + ".corrupt_%d" % Time.get_unix_time_from_system())
	if env.is_empty():
		last_result = Result.CORRUPT
		return {}
	var version := int(env.version)
	if version > VERSION:
		last_result = Result.TOO_NEW
		return {}
	var payload: Dictionary = env.payload
	while version < VERSION:
		if not _migrations.has(version):
			push_error("SaveService: migration %d -> %d manquante" % [version, version + 1])
			last_result = Result.CORRUPT
			return {}
		payload = _migrations[version].call(payload)
		version += 1
	payload = sanitize(payload)
	last_result = Result.RECOVERED_FROM_BACKUP if recovered else Result.OK
	return payload

func delete_slot(slot: int) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(slot_path(slot) + suffix):
			DirAccess.remove_absolute(slot_path(slot) + suffix)

## Point d'extension pour les futures versions de format (et pour les tests).
func register_migration(from_version: int, migration: Callable) -> void:
	_migrations[from_version] = migration

# --- Contenu -----------------------------------------------------------------

func _default_payload() -> Dictionary:
	var region := "bourg_reference" if GameData.has(&"regions", "bourg_reference") else ""
	return {
		"player": {"display_name": "", "region_id": region, "position": [0.0, 0.0, 0.0],
			"yaw": 0.0, "level": 1, "xp": 0, "coins": 0, "inventory": {},
			"has_spawned": false, "equipment": {}, "appearance": {}, "stats": {}, "zone_id": ""},
		"world": {"minute": 0, "seed": randi()},
		"flags": {},
		"stats": {"play_time_s": 0.0},
	}

## Complète les champs absents et retire les références de contenu inconnues,
## pour qu'une donnée retirée du jeu ne casse jamais une ancienne sauvegarde.
func sanitize(payload: Dictionary) -> Dictionary:
	var clean := _default_payload()
	clean.world.seed = 0
	_merge(clean, payload)
	var player: Dictionary = clean.player
	if not GameData.has(&"regions", str(player.region_id)):
		player.region_id = clean_region()
	var inv := {}
	var raw_inv = player.get("inventory", {})
	if raw_inv is Dictionary:
		for item_id in raw_inv:
			var qty := int(raw_inv[item_id])
			if not GameData.has(&"items", str(item_id)):
				push_warning("SaveService: objet inconnu retiré '%s'" % item_id)
			elif qty > 0:
				inv[str(item_id)] = qty
	player.inventory = inv
	var equip := {}
	if player.get("equipment") is Dictionary:
		for slot in player.equipment:
			var item := str(player.equipment[slot])
			if GameData.has(&"outfits", item):
				equip[str(slot)] = item
			else:
				push_warning("SaveService: équipement inconnu retiré '%s'" % item)
	player.equipment = equip
	if player.get("appearance") is Dictionary:
		for key in ["hair", "facial_hair"]:
			var hair := str(player.appearance.get(key, ""))
			if not hair.is_empty() and not GameData.has(&"hairstyles", hair):
				player.appearance[key] = ""
	player.coins = maxi(0, int(player.coins))
	player.level = maxi(1, int(player.level))
	return clean

func clean_region() -> String:
	var all := GameData.ids(&"regions")
	return all[0] if not all.is_empty() else ""

func _merge(into: Dictionary, src: Dictionary) -> void:
	for k in src:
		if into.has(k) and into[k] is Dictionary and src[k] is Dictionary:
			_merge(into[k], src[k])
		else:
			into[k] = src[k]

# --- Internes ------------------------------------------------------------------

func _canonical(payload: Dictionary) -> String:
	return JSON.stringify(payload, "", true, true)

func _read_envelope(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK:
		return {}
	var parsed = json.data
	if not parsed is Dictionary or parsed.get("format") != FORMAT:
		return {}
	if not parsed.get("payload") is Dictionary or not parsed.has("version"):
		return {}
	if _canonical(parsed.payload).sha256_text() != str(parsed.get("checksum", "")):
		return {}
	return parsed

## Opérations fichier centralisées : un point unique d'injection de pannes pour les tests.
var fault_injection: Dictionary = {}   # "a->b" (suffixes) : true pour faire échouer ce renommage

func _rename(from: String, to: String) -> Error:
	var key := "%s->%s" % [_suffix(from), _suffix(to)]
	if fault_injection.get(key, false):
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(from, to)

func _suffix(p: String) -> String:
	var f := p.get_file()
	var i := f.find(".json")
	return f.substr(i + 5) if i >= 0 else f

func _exists_any(p: String) -> bool:
	return FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p)

func _remove_any(p: String) -> void:
	if _exists_any(p):
		DirAccess.remove_absolute(p)

func _write_failed(slot: int, reason: String) -> bool:
	last_result = Result.WRITE_FAILED
	push_error("SaveService: écriture slot %d échouée : %s" % [slot, reason])
	EventBus.save_failed.emit(slot, reason)
	return false

func _process(delta: float) -> void:
	if has_active_game() and not get_tree().paused:
		data.stats.play_time_s = float(data.stats.play_time_s) + delta

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			autosave()
		NOTIFICATION_WM_CLOSE_REQUEST:
			autosave()
			get_tree().quit()
