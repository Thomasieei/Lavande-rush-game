extends SceneTree
## Construit la scène figée de la région de référence (extérieur : bourg, champs, forêt).
## Usage : xvfb-run godot --path . --rendering-method gl_compatibility --script tools/build_region.gd [-- nonav]
## Un vrai moteur de rendu est OBLIGATOIRE : en mode --headless, Godot ne conserve pas les
## tampons des MultiMesh (forêt, herbe, clôtures) et la scène figée serait vide de végétation.
## Entrées : world/regions/bourg_reference/layout.json, world/plans/reference_town.json,
##           world/prefabs/specs.json + prefabs .scn
## Sorties : world/regions/bourg_reference/overworld.scn, activity_points.json, build_report.json

const DIR := "res://world/regions/bourg_reference/"

func _initialize() -> void:
	call_deferred("_run")

func _json(p: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(p))

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("build_region : lancer avec un moteur de rendu (voir l'en-tête), pas en --headless.")
		quit(1)
		return
	var t0 := Time.get_ticks_msec()
	var builder := RegionBuilder.new()
	var region := builder.build(_json(DIR + "layout.json"), _json("res://world/plans/reference_town.json"), _json("res://world/prefabs/specs.json"))
	get_root().add_child(region)
	await process_frame
	await physics_frame
	# Petits ensembles décoratifs : un maillage fusionné par groupe (moins d'appels de dessin).
	for path in ["Water/Bridge", "Farmland"]:
		SceneBaker.freeze(region.get_node(path))
	# Bourg hors bâtiments (place, portes, cours, accessoires) : cellules de 48 m.
	var town := region.get_node("Town")
	SceneBaker.freeze(town, 96.0, [town.get_node("Buildings")], 110.0)
	SceneBaker.freeze(region.get_node("Landmarks"), 96.0, [], 140.0)
	# Portes ouvertes pendant la cuisson : les intérieurs ouverts au public sont navigables.
	for door in region.find_children("Door_*", "Node3D", true, false):
		if door.has_method("is_open"):
			door._blocker_shape.disabled = true
	if not OS.get_cmdline_user_args().has("nonav"):
		_bake_navigation(region)
	var points := _export_points(region)
	_own(region, region)
	var packed := PackedScene.new()
	packed.pack(region)
	ResourceSaver.save(packed, DIR + "overworld.scn", ResourceSaver.FLAG_COMPRESS)
	var report := builder.stats.duplicate()
	report.activity_points = points
	report.build_ms = Time.get_ticks_msec() - t0
	report.nodes = _count(region)
	FileAccess.open(ProjectSettings.globalize_path(DIR + "build_report.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  ") + "\n")
	print("REGION ", report)
	quit(0)

func _bake_navigation(region: Node3D) -> void:
	var nm := SceneBaker.bake_navigation(region, AABB(Vector3(-172, -20, -292), Vector3(344, 80, 436)))
	print("NAV polygones : ", nm.get_polygon_count())

func _export_points(region: Node3D) -> int:
	var out := []
	for m in region.find_children("*", "Marker3D", true, false):
		if not m.has_meta("activity_id"):
			continue
		var id := str(m.get_meta("activity_id"))
		# Points des bâtiments : préfixés par l'ID du lot (stable dans le plan).
		var lot := m.get_parent()
		while lot != null and not lot.has_meta("lot_id"):
			lot = lot.get_parent()
		if lot != null:
			id = "bourg_reference:%s:%s" % [lot.get_meta("lot_id"), str(m.get_meta("activity_id")).split(".")[-1]]
			m.set_meta("activity_id", id)
		var p: Vector3 = m.global_position
		out.append({"id": id, "kind": m.get_meta("kind"), "zone": "overworld", "p": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]})
	out.sort_custom(func(a, b): return a.id < b.id)
	FileAccess.open(ProjectSettings.globalize_path(DIR + "activity_points.json"), FileAccess.WRITE).store_string(JSON.stringify(out, " ") + "\n")
	return out.size()

func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		if c.has_meta("runtime"):
			continue
		c.owner = owner_node
		if c.scene_file_path.is_empty():
			_own(c, owner_node)

func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k
