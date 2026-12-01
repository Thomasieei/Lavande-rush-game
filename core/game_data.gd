extends Node
## Registre unique des données de jeu, adressées par ID stable.
## Les sources sont déclarées dans res://data/registry.json et restent là où elles vivent
## (catalogues existants réutilisés, aucune copie). Les scènes ne contiennent pas de données de jeu.
##
## Contrôles au chargement : JSON valide, champs requis, format et unicité des IDs,
## valeurs énumérées, fichiers référencés présents, références croisées entre tables.

const REGISTRY_PATH := "res://data/registry.json"

var loaded := false
var errors: PackedStringArray = []
var load_time_ms := 0.0
var _tables: Dictionary = {}  # table -> { id -> Dictionary }
var _order: Dictionary = {}   # table -> PackedStringArray (ordre source, déterministe)

func _ready() -> void:
	load_all()

func load_all() -> bool:
	var t0 := Time.get_ticks_usec()
	_tables.clear()
	_order.clear()
	errors.clear()
	var registry = _read_json(REGISTRY_PATH)
	if not registry is Dictionary or not registry.has("tables"):
		_fail("Registre illisible : " + REGISTRY_PATH)
		return _finish(t0)
	var id_re := RegEx.create_from_string(str(registry.get("id_pattern", "^[a-z][a-z0-9_]{1,63}$")))
	var specs: Dictionary = registry.tables
	for table in specs:
		_load_table(StringName(table), specs[table], id_re)
	for table in specs:
		_check_refs(StringName(table), specs[table])
	return _finish(t0)

func _finish(t0: int) -> bool:
	load_time_ms = (Time.get_ticks_usec() - t0) / 1000.0
	loaded = errors.is_empty()
	for e in errors:
		push_error("GameData: " + e)
	EventBus.data_loaded.emit(report())
	return loaded

func _load_table(table: StringName, spec: Dictionary, id_re: RegEx) -> void:
	var rows = _read_json("res://" + str(spec.source))
	if spec.has("key"):
		rows = rows.get(spec.key) if rows is Dictionary else null
	if not rows is Array:
		_fail("%s : source invalide (%s)" % [table, spec.source])
		return
	var id_field: String = spec.get("id_field", "id")
	var required: Array = spec.get("required", [])
	var enums: Dictionary = spec.get("enums", {})
	var by_id := {}
	var order := PackedStringArray()
	for i in rows.size():
		var row = rows[i]
		if not row is Dictionary:
			_fail("%s[%d] : entrée non objet" % [table, i])
			continue
		var missing := required.filter(func(f): return not row.has(f))
		if not missing.is_empty():
			_fail("%s[%d] : champs manquants %s" % [table, i, missing])
			continue
		var id := str(row[id_field])
		if id_re.search(id) == null:
			_fail("%s : ID invalide '%s'" % [table, id])
			continue
		if by_id.has(id):
			_fail("%s : ID en double '%s'" % [table, id])
			continue
		for field in enums:
			if str(row.get(field)) not in enums[field]:
				_fail("%s/%s : %s='%s' hors liste" % [table, id, field, row.get(field)])
		for field in spec.get("files", []):
			var value = row.get(field)
			var paths: Array = value.values() if value is Dictionary else [value]
			for path in paths:
				if not _res_exists(str(path)):
					_fail("%s/%s : fichier absent %s" % [table, id, path])
		for pattern in spec.get("file_patterns", []):
			var p := str(pattern).replace("{id}", id)
			if not _res_exists(p):
				_fail("%s/%s : fichier absent %s" % [table, id, p])
		row.make_read_only()
		by_id[id] = row
		order.append(id)
	_tables[table] = by_id
	_order[table] = order

func _check_refs(table: StringName, spec: Dictionary) -> void:
	var refs: Dictionary = spec.get("refs", {})
	for field in refs:
		var target := StringName(refs[field])
		for id in _order.get(table, []):
			var value := str(_field(_tables[table][id], field))
			if value.is_empty():
				continue  # référence optionnelle absente
			if not has(target, value):
				_fail("%s/%s : %s='%s' introuvable dans %s" % [table, id, field, value, target])

## Lit un champ éventuellement imbriqué ("equipment.outfit").
func _field(row: Dictionary, path: String) -> Variant:
	var cur: Variant = row
	for part in path.split("."):
		if not cur is Dictionary or not cur.has(part):
			return ""
		cur = cur[part]
	return cur

# --- Lecture publique (lecture seule) -------------------------------------

func has(table: StringName, id: String) -> bool:
	return _tables.has(table) and _tables[table].has(id)

## Renvoie l'entrée (lecture seule) ou un dictionnaire vide si l'ID est inconnu.
func get_entry(table: StringName, id: String) -> Dictionary:
	if not has(table, id):
		return {}
	return _tables[table][id]

func ids(table: StringName) -> PackedStringArray:
	return _order.get(table, PackedStringArray())

func count(table: StringName) -> int:
	return ids(table).size()

func table_names() -> Array:
	return _tables.keys()

func report() -> Dictionary:
	var counts := {}
	for t in _tables:
		counts[t] = _tables[t].size()
	return {"ok": errors.is_empty(), "counts": counts, "errors": errors, "ms": load_time_ms}

# --- Utilitaires ------------------------------------------------------------

func _fail(message: String) -> void:
	errors.append(message)

func _res_exists(path: String) -> bool:
	var p := path if path.begins_with("res://") else "res://" + path
	return ResourceLoader.exists(p) or FileAccess.file_exists(p)

func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_fail("Fichier introuvable : " + path)
		return null
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK:
		_fail("%s : JSON invalide ligne %d (%s)" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data
