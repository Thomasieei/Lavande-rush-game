extends SceneTree
## Construit la scène figée de la crypte (zone « dungeon » de la région de référence).
## Usage : xvfb-run godot --path . --rendering-method gl_compatibility --script tools/build_dungeon.gd [-- nonav]
## (moteur de rendu obligatoire, comme build_region : tampons MultiMesh des flammes)
## Entrée : world/regions/bourg_reference/dungeon_layout.json
## Sorties : dungeon.scn, activity_points_crypte.json, dungeon_report.json

const DIR := "res://world/regions/bourg_reference/"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("build_dungeon : lancer avec un moteur de rendu, pas en --headless.")
		quit(1)
		return
	var t0 := Time.get_ticks_msec()
	var b := DungeonBuilder.new()
	var dungeon := b.build(JSON.parse_string(FileAccess.get_file_as_string(DIR + "dungeon_layout.json")))
	get_root().add_child(dungeon)
	await process_frame
	RegionBuilder.flames(dungeon.get_node("Geometry"))
	# Cellules de 12 m : au plus 4 torches (+ lumières d'ambiance) touchent chaque maillage.
	SceneBaker.freeze(dungeon.get_node("Geometry"), 12.0, [], 0.0)
	var report := b.stats.duplicate()
	if not OS.get_cmdline_user_args().has("nonav"):
		var nm := SceneBaker.bake_navigation(dungeon, AABB(Vector3(-40, -10, -10), Vector3(100, 30, 110)))
		report.nav_polygons = nm.get_polygon_count()
	var pts := []
	for m in dungeon.find_children("*", "Marker3D", true, false):
		if m.has_meta("activity_id"):
			var p: Vector3 = m.global_position
			pts.append({"id": m.get_meta("activity_id"), "kind": m.get_meta("kind"), "zone": "dungeon", "p": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]})
	pts.sort_custom(func(x, y): return x.id < y.id)
	FileAccess.open(ProjectSettings.globalize_path(DIR + "activity_points_crypte.json"), FileAccess.WRITE).store_string(JSON.stringify(pts, " ") + "\n")
	SceneBaker.own(dungeon, dungeon)
	var packed := PackedScene.new()
	packed.pack(dungeon)
	ResourceSaver.save(packed, DIR + "dungeon.scn", ResourceSaver.FLAG_COMPRESS)
	report.points = pts.size()
	report.build_ms = Time.get_ticks_msec() - t0
	report.nodes = SceneBaker.count(dungeon)
	FileAccess.open(ProjectSettings.globalize_path(DIR + "dungeon_report.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  ") + "\n")
	print("DUNGEON ", report)
	quit(0)
