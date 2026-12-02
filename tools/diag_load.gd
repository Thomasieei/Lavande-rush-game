extends SceneTree
## Diagnostic du chargement de la scène du monde (processus séparé par mode) :
##   godot --headless --path . --script tools/diag_load.gd -- sync|thread|subthread [chemin]
## Imprime statut, progression et temps ; code de sortie 0 si la scène est chargée.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "thread"
	var path: String = args[1] if args.size() > 1 else "res://scenes/world/world_root.tscn"
	var t0 := Time.get_ticks_msec()
	var ok := false
	if mode == "sync":
		ok = load(path) is PackedScene
	else:
		var err := ResourceLoader.load_threaded_request(path, "PackedScene", mode == "subthread")
		print("requête : ", error_string(err))
		var last := -1.0
		for i in 3000:
			await process_frame
			var pr := []
			var st := ResourceLoader.load_threaded_get_status(path, pr)
			var v: float = pr[0] if not pr.is_empty() else -1.0
			if v != last:
				last = v
				print("  %d ms statut %d progression %.2f" % [Time.get_ticks_msec() - t0, st, v])
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				ok = ResourceLoader.load_threaded_get(path) is PackedScene
				break
			if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				break
	print("DIAG %s : %s en %d ms" % [mode, "CHARGÉ" if ok else "ÉCHEC", Time.get_ticks_msec() - t0])
	quit(0 if ok else 1)
