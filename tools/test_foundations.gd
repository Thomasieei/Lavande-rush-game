extends SceneTree
## Test headless des fondations : réglages projet, données, sauvegarde, migrations,
## parcours boot -> titre -> nouvelle partie -> monde -> titre -> continuer.
## Ne valide pas le rendu visuel (voir tools/capture_foundations.gd).

var failures: PackedStringArray = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures.append(label)
		printerr("FAIL: ", label)

func _svc(name: String) -> Node:
	return root.get_node(name)

func _run() -> void:
	await process_frame
	_test_project_settings()
	_test_data()
	_test_save()
	_test_settings()
	await _test_flow()
	print("ETERNAL fondations : %d contrôles, %d échecs" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _test_project_settings() -> void:
	_ok(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile") == "mobile", "rendu Mobile sur Android")
	_ok(ProjectSettings.get_setting("rendering/rendering_device/fallback_to_opengl3") == true, "repli OpenGL")
	_ok(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc") == true, "textures ETC2/ASTC")
	_ok(ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics", "physique Jolt")
	_ok(ProjectSettings.get_setting("physics/common/physics_interpolation") == true, "interpolation physique")
	_ok(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 4, "paysage capteur")
	for name in ["EventBus", "Settings", "GameData", "SaveService", "SceneRouter", "PerfMonitor"]:
		_ok(root.has_node(name), "autoload " + name)

func _test_data() -> void:
	var gd := _svc("GameData")
	_ok(gd.loaded, "données chargées sans erreur %s" % [gd.errors])
	var expected := {&"items": 66, &"skills": 18, &"prefabs": 14, &"npc_roles": 5, &"regions": 1, &"town_lots": 16}
	for t in expected:
		_ok(gd.count(t) == expected[t], "table %s : %d attendu, %d lu" % [t, expected[t], gd.count(t)])
	_ok(gd.has(&"items", "weapon_axe"), "lookup objet")
	_ok(gd.get_entry(&"items", "inconnu").is_empty(), "ID inconnu -> vide")
	_ok(gd.get_entry(&"items", "weapon_axe").is_read_only(), "entrées en lecture seule")
	_ok(gd.load_time_ms < 500.0, "chargement données < 500 ms (%.1f ms)" % gd.load_time_ms)
	print("Données : ", gd.report().counts, " en %.1f ms" % gd.load_time_ms)

func _test_save() -> void:
	var s := _svc("SaveService")
	var original_dir: String = s.save_dir
	s.save_dir = "user://test_saves/"
	for slot in s.SLOT_COUNT:
		s.delete_slot(slot)
	# Aller-retour
	var data: Dictionary = s.new_game(1)
	data.player.coins = 42
	data.player.inventory = {"weapon_axe": 2, "objet_supprime": 5, "weapon_dagger": 0}
	data.player.position = [1.5, 0.0, -3.25]
	data.stats.play_time_s = 1234.56789012345
	data.world.seed = 4294967295
	_ok(s.save_current(), "écriture")
	_ok(s.last_save_ms < 50.0, "écriture < 50 ms (%.2f ms)" % s.last_save_ms)
	var back: Dictionary = s.read_slot(1)
	_ok(s.last_result == s.Result.OK, "relecture OK")
	_ok(int(back.player.coins) == 42, "monnaie conservée")
	_ok(back.player.inventory == {"weapon_axe": 2}, "inventaire assaini (ID inconnu et quantité 0 retirés)")
	_ok(is_equal_approx(float(back.player.position[2]), -3.25), "position conservée")
	_ok(str(back.player.region_id) == "bourg_reference", "région par ID")
	_ok(is_equal_approx(float(back.stats.play_time_s), 1234.56789012345), "flottant pleine précision")
	_ok(int(back.world.seed) == 4294967295, "graine 32 bits conservée")
	# Deuxième écriture -> .bak présent ; corruption du principal -> repli
	data.player.coins = 43
	s.save_current()
	_ok(FileAccess.file_exists(s.slot_path(1) + ".bak"), "copie de secours créée")
	var f := FileAccess.open(s.slot_path(1), FileAccess.READ_WRITE)
	f.seek(40)
	f.store_string("#CORROMPU#")
	f.close()
	var rec: Dictionary = s.read_slot(1)
	_ok(s.last_result == s.Result.RECOVERED_FROM_BACKUP, "corruption détectée, repli sur .bak")
	_ok(int(rec.player.coins) == 42, "données de secours = sauvegarde précédente")
	# Pannes simulées (REVIEW étape 2) : le dernier exemplaire valide n'est jamais perdu.
	s.delete_slot(1)
	data.player.coins = 43
	s.write_slot(1, data)
	data.player.coins = 50
	s.write_slot(1, data)                     # principal = 50, .bak = 43
	data.player.coins = 99
	s.fault_injection = {"->.bak": true}      # A : rotation du principal impossible
	_ok(not s.write_slot(1, data), "panne A : rotation refusée")
	_ok(int(s.read_slot(1).player.coins) == 50 and s.last_result == s.Result.OK, "panne A : principal intact")
	s.fault_injection = {".tmp->": true}      # B : renommage final impossible, restauration OK
	_ok(not s.write_slot(1, data), "panne B : écriture refusée")
	_ok(int(s.read_slot(1).player.coins) == 50 and s.last_result == s.Result.OK, "panne B : sauvegarde précédente restaurée")
	s.fault_injection = {".tmp->": true, ".bak->": true}   # C : final ET restauration impossibles
	_ok(not s.write_slot(1, data), "panne C : écriture refusée")
	var c_read: Dictionary = s.read_slot(1)
	_ok(int(c_read.get("player", {}).get("coins", -1)) == 50 and s.last_result == s.Result.RECOVERED_FROM_BACKUP, "panne C : dernier valide relu depuis .bak")
	s.fault_injection = {}
	s.delete_slot(1)
	data.player.coins = 42
	s.write_slot(1, data)
	data.player.coins = 44
	s.write_slot(1, data)                     # principal = 44, .bak = 42
	var fc := FileAccess.open(s.slot_path(1), FileAccess.WRITE)
	fc.store_string("{corrompu")
	fc.close()
	s.fault_injection = {".tmp->": true}      # D : principal corrompu + panne finale
	_ok(not s.write_slot(1, data), "panne D : écriture refusée")
	var d_read: Dictionary = s.read_slot(1)
	_ok(int(d_read.get("player", {}).get("coins", -1)) == 42 and s.last_result == s.Result.RECOVERED_FROM_BACKUP, "panne D : .bak valide conservé malgré principal corrompu")
	s.fault_injection = {}
	_ok(s.write_slot(1, data) and int(s.read_slot(1).player.coins) == 44, "écriture normale après pannes")
	_ok(not FileAccess.file_exists(s.slot_path(1) + ".tmp") and not FileAccess.file_exists(s.slot_path(1) + ".bak.old"), "aucun fichier temporaire abandonné")
	# Tout corrompu -> erreur propre, aucune donnée inventée
	for p in [s.slot_path(1), s.slot_path(1) + ".bak"]:
		var w := FileAccess.open(p, FileAccess.WRITE)
		w.store_string("{pas du json")
		w.close()
	_ok(s.read_slot(1).is_empty() and s.last_result == s.Result.CORRUPT, "double corruption -> CORRUPT")
	# Version future -> refus
	var env := {"format": s.FORMAT, "version": s.VERSION + 1, "checksum": "", "payload": {}}
	var w2 := FileAccess.open(s.slot_path(2), FileAccess.WRITE)
	w2.store_string(JSON.stringify(env))
	w2.close()
	_ok(s.read_slot(2).is_empty(), "fichier illisible ou trop récent refusé")
	# Migration : un ancien fichier v0 (champ renommé) est converti au chargement
	s.register_migration(0, func(p: Dictionary) -> Dictionary:
		p.player = {"coins": p.get("gold", 0), "region_id": "bourg_reference"}
		p.erase("gold")
		return p)
	var old_payload := {"gold": 7}
	var body: String = s._canonical(JSON.parse_string(s._canonical(old_payload)))
	var old := {"format": s.FORMAT, "version": 0, "checksum": body.sha256_text(), "payload": old_payload}
	var w3 := FileAccess.open(s.slot_path(0), FileAccess.WRITE)
	w3.store_string(JSON.stringify(old))
	w3.close()
	var migrated: Dictionary = s.read_slot(0)
	_ok(s.last_result == s.Result.OK and int(migrated.player.coins) == 7, "migration v0 -> v1")
	_ok(migrated.has("world") and migrated.has("stats"), "champs manquants complétés")
	s._migrations.erase(0)
	for slot in s.SLOT_COUNT:
		s.delete_slot(slot)
	s.close_game()
	s.save_dir = original_dir

func _test_settings() -> void:
	var st := _svc("Settings")
	var before: StringName = st.quality
	for tier in st.TIERS:
		st.quality = tier
		st.apply()
		var v: Dictionary = st.tier_values()
		_ok(is_equal_approx(root.scaling_3d_scale, v.render_scale), "échelle 3D palier " + tier)
		_ok(Engine.max_fps == v.max_fps, "FPS max palier " + tier)
	st.quality = before
	st.apply()

func _test_flow() -> void:
	var s := _svc("SaveService")
	var router := _svc("SceneRouter")
	var original_dir: String = s.save_dir
	s.save_dir = "user://test_saves/"
	change_scene_to_file("res://scenes/boot/boot.tscn")
	_ok(await _wait_scene("TitleScreen"), "boot -> écran titre")
	var title := current_scene
	_ok(not title.continue_button.visible, "pas de 'Continuer' sans sauvegarde")
	title._open_slots()
	title._on_slot_pressed(0)
	_ok(await _wait_scene("WorldRoot"), "nouvelle partie -> monde")
	_ok(s.slot_exists(0), "sauvegarde créée au lancement")
	_ok(current_scene.region.get("id") == "bourg_reference", "région chargée depuis la sauvegarde")
	await process_frame
	current_scene._to_title()
	_ok(await _wait_scene("TitleScreen"), "monde -> titre")
	_ok(current_scene.continue_button.visible, "'Continuer' proposé")
	current_scene._on_continue()
	_ok(await _wait_scene("WorldRoot"), "continuer -> monde")
	_ok(s.active_slot == 0, "emplacement repris")
	_ok(current_scene.handle_back(), "retour Android géré dans le monde")
	await _wait_scene("TitleScreen")
	_ok(not router.is_loading, "routeur libre")
	s.close_game()
	s.delete_slot(0)
	s.save_dir = original_dir

func _wait_scene(scene_name: String, max_frames := 600) -> bool:
	for i in max_frames:
		await process_frame
		var router := _svc("SceneRouter")
		if current_scene != null and current_scene.name == scene_name and not router.is_loading:
			return true
	return false
