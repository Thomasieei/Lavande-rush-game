extends SceneTree
## Ventilation des appels de dessin à un point de vue : total, puis en masquant tour à tour
## l'interface, les habitants/créatures, la végétation, les bâtiments, le terrain.
## Usage : xvfb-run godot --rendering-method gl_compatibility --path . --script tools/diag_perf.gd -- x z yaw

func _initialize() -> void:
	call_deferred("_run")

func _draws() -> Array:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var vp := root.get_viewport_rid()
	return [int(RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)),
		int(RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)),
		int(RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))]

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var saves = root.get_node("SaveService")
	saves.save_dir = "user://diag_saves/"
	saves.delete_slot(0)
	saves.new_game(0)
	change_scene_to_file("res://scenes/world/world_root.tscn")
	for i in 60:
		await physics_frame
	var w = current_scene
	var p = w.player
	p.global_position = Vector3(float(a[0]), 3.0, float(a[1]))
	p.facing = deg_to_rad(float(a[2]))
	p.camera_rig.yaw = p.facing + PI
	for i in 90:
		await physics_frame
	print("total (visible, ombres, 2D) : ", await _draws())
	if a.has("hud"):
		for layer in [w.rpg_hud, p.hud]:
			for c in layer.get_children():
				if c is CanvasItem and c.visible:
					c.visible = false
					print("  sans %s/%s : %s" % [layer.name, c.name, await _draws()])
					c.visible = true
		for c in w.rpg_hud.root.get_children():
			if c is CanvasItem and c.visible:
				c.visible = false
				print("    sans hud/%s (%s) : %s" % [c.name, c.get_class(), await _draws()])
				c.visible = true
		var base: Control = null
		for c in p.hud.get_children():
			if c is Control:
				base = c
		if base:
			for c in base.get_children():
				if c is CanvasItem and c.visible:
					c.visible = false
					print("    sans touch/%s/%s : %s" % [base.name, c.name, await _draws()])
					c.visible = true
	w.rpg_hud.visible = false
	p.hud.visible = false
	print("sans interface : ", await _draws())
	var cnt := 0
	for mi in w.population.find_children("*", "GeometryInstance3D", true, false):
		cnt += 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("habitants sans ombres (%d géométries) : %s" % [cnt, await _draws()])
	for n in [w.population, w.director]:
		n.visible = false
	print("sans habitants ni créatures : ", await _draws())
	p.visible = false
	print("sans joueur : ", await _draws())
	for path in ["Vegetation", "Town", "Landmarks", "Terrain", "Water", "Farmland"]:
		var n := w.zone.find_child(path, true, false) as Node3D
		if n:
			n.visible = false
			print("sans ", path, " : ", await _draws())
	quit()
