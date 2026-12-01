extends SceneTree
## Rend la carte vue de dessus de chaque zone (projection orthogonale) pour la mini-carte :
## assets/ui/maps/<zone>.png + <zone>.json (bornes en mètres). Moteur de rendu requis.
## Usage : xvfb-run godot --path . --rendering-method gl_compatibility --script tools/bake_minimap.gd

const ZONES := {
	"overworld": {"scene": "res://world/regions/bourg_reference/overworld.scn", "x0": -180.0, "x1": 180.0, "z0": -300.0, "z1": 150.0, "cam_y": 200.0, "px": 900},
	"dungeon": {"scene": "res://world/regions/bourg_reference/dungeon.scn", "x0": -36.0, "x1": 48.0, "z0": -4.0, "z1": 92.0, "cam_y": 2.3, "px": 640},
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for zid in ZONES:
		var z: Dictionary = ZONES[zid]
		var w := float(z.x1) - float(z.x0)
		var h := float(z.z1) - float(z.z0)
		var px_w := int(z.px)
		var px_h := int(round(px_w * h / w))
		var vp := SubViewport.new()
		vp.size = Vector2i(px_w, px_h)
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var scene := (load(z.scene) as PackedScene).instantiate() as Node3D
		vp.add_child(scene)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color("#10161c")
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(1, 1, 1)
		e.ambient_light_energy = 0.55 if zid == "overworld" else 1.4
		env.environment = e
		vp.add_child(env)
		if zid == "overworld":
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = Vector3(-60, 35, 0)
			sun.light_energy = 1.1
			vp.add_child(sun)
		for l in scene.find_children("*", "OmniLight3D", true, false):
			(l as OmniLight3D).light_energy *= 0.3
		# Végétation lointaine incluse (portées de visibilité neutralisées pour la vue haute).
		for g in scene.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).visibility_range_end = 0.0
			(g as GeometryInstance3D).visibility_range_begin = 0.0
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = h
		cam.near = 0.05
		cam.far = 400.0
		vp.add_child(cam)
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0, 0)), Vector3((float(z.x0) + float(z.x1)) * 0.5, float(z.cam_y), (float(z.z0) + float(z.z1)) * 0.5))
		cam.current = true
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.adjust_bcs(1.05, 1.15, 1.1)
		img.save_png(ProjectSettings.globalize_path("res://assets/ui/maps/%s.png" % zid))
		FileAccess.open(ProjectSettings.globalize_path("res://assets/ui/maps/%s.json" % zid), FileAccess.WRITE).store_string(JSON.stringify({"x0": z.x0, "x1": z.x1, "z0": z.z0, "z1": z.z1, "note": "tools/bake_minimap.gd"}))
		print("MAP ", zid, " ", img.get_size())
		vp.queue_free()
		await process_frame
	quit(0)
