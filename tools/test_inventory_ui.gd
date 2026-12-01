extends SceneTree
func _initialize() -> void:
	call_deferred("_test")
func _test() -> void:
	var packed := load("res://ui/inventory_preview.tscn") as PackedScene
	if packed == null:
		quit(1)
		return
	root.size = Vector2i(1280,720)
	var ui = packed.instantiate()
	root.add_child(ui)
	await process_frame
	if ui.grid.get_child_count() != 56:
		push_error("Expected 56 rendered item buttons")
		quit(1)
		return
	ui._set_filter("equipment")
	if ui.grid.get_child_count() != 24:
		push_error("Equipment filter count mismatch")
		quit(1)
		return
	ui._set_filter("items")
	if ui.grid.get_child_count() != 32:
		push_error("Item filter count mismatch")
		quit(1)
		return
	ui._set_filter("all")
	var first := ui.grid.get_child(0) as Button
	first.pressed.emit()
	if ui.preview.texture == null:
		push_error("Item selection did not load preview")
		quit(1)
		return
	print("PASS: 56 items, 24 equipment, 32 other items, selection.")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/previews"))
		if img.save_png("res://docs/previews/inventory_v1.png") != OK:
			quit(1)
			return
	quit(0)
