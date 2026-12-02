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
	# 66 objets depuis l'étape 4 : les 56 d'origine (identifiants conservés) + 10 ajoutés.
	var total: int = ui.grid.get_child_count()
	if total != 66:
		push_error("Expected 66 rendered item buttons, got %d" % total)
		quit(1)
		return
	ui._set_filter("equipment")
	var equipment: int = ui.grid.get_child_count()
	ui._set_filter("items")
	var others: int = ui.grid.get_child_count()
	if equipment + others != total or equipment < 24:
		push_error("Filter counts mismatch: %d + %d != %d" % [equipment, others, total])
		quit(1)
		return
	ui._set_filter("all")
	var first := ui.grid.get_child(0) as Button
	first.pressed.emit()
	if ui.preview.texture == null:
		push_error("Item selection did not load preview")
		quit(1)
		return
	print("PASS: %d items, %d equipment, %d other items, selection." % [total, equipment, others])
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/previews"))
		if img.save_png("res://docs/previews/inventory_v1.png") != OK:
			quit(1)
			return
	quit(0)
