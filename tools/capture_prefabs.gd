extends SceneTree
## Rendu de contrôle des prefabs de bâtiments (fenêtre requise).
## Usage : godot --path . --script tools/capture_prefabs.gd -- <dossier> [catalogue.json]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://captures_prefabs"
	var catalog_path: String = args[1] if args.size() > 1 else "res://world/prefabs_draft/catalog.json"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = load("res://world/environment/default_environment.tres")
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.42, 0.3)
	ground.material_override = gm
	stage.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 55
	stage.add_child(cam)
	cam.make_current()
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(catalog_path))
	for e in entries:
		var path: String = "res://" + str(e.path)
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		stage.add_child(inst)
		# Contrôle du rendu proche : HLOD lointain masqué, portées de visibilité neutralisées.
		for g in inst.find_children("*", "GeometryInstance3D", true, false):
			if g.name == "FarMesh":
				g.visible = false
			(g as GeometryInstance3D).visibility_range_end = 0.0
		var box := AABB()
		var first := true
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			if not mi.visible:
				continue
			var b: AABB = mi.global_transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var c := box.get_center()
		var r: float = box.size.length() * 0.5
		for view in [["face", Vector3(0.45, 0.25, 1.0)], ["dos", Vector3(-0.8, 0.4, -0.7)]]:
			var dir: Vector3 = (view[1] as Vector3).normalized()
			cam.position = c + dir * r * 2.1
			cam.look_at(c)
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [e.get("role", e.get("id", "x")), view[0]]))
		inst.free()
	quit(0)
