extends SceneTree
## Captures réelles du parcours d'amorçage (fenêtre requise, pas de --headless).
## Usage : godot --path . --script tools/capture_foundations.gd -- <dossier_sortie>
## Sauvegardes isolées dans user://capture_saves/. Mesures PerfMonitor imprimées.

var out_dir := "user://captures"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	call_deferred("_run")

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file_name))
	print("capture ", file_name)

func _wait(scene_name: String) -> void:
	for i in 900:
		await process_frame
		if current_scene and current_scene.name == scene_name and not root.get_node("SceneRouter").is_loading:
			break
	for i in 20:
		await process_frame

func _run() -> void:
	var saves := root.get_node("SaveService")
	saves.save_dir = "user://capture_saves/"
	for s in saves.SLOT_COUNT:
		saves.delete_slot(s)
	print("rendu : ", RenderingServer.get_current_rendering_method(), " / ", RenderingServer.get_video_adapter_name())
	change_scene_to_file("res://scenes/boot/boot.tscn")
	await _wait("TitleScreen")
	await _shot("01_titre.png")
	current_scene._open_slots()
	await _wait("TitleScreen")
	await _shot("02_emplacements.png")
	current_scene._open_options()
	await _wait("TitleScreen")
	await _shot("03_options.png")
	current_scene._back_to_menu()
	current_scene._open_slots()
	current_scene._on_slot_pressed(0)
	await _wait("WorldRoot")
	for i in 90:
		await process_frame
	await _shot("04_monde.png")
	print("perf monde : ", root.get_node("PerfMonitor").last_sample)
	current_scene._on_save_pressed()
	await _wait("WorldRoot")
	await _shot("05_monde_sauvegarde.png")
	current_scene._to_title()
	await _wait("TitleScreen")
	await _shot("06_titre_continuer.png")
	saves.close_game()
	for s in saves.SLOT_COUNT:
		saves.delete_slot(s)
	quit(0)
