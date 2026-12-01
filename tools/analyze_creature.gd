extends SceneTree
## Mesures d'une créature animée (GLB) : hauteur réelle, vitesse sans glissement de ses clips de
## marche/course (vitesse arrière du pied au sol), instants d'impact de ses attaques (pic de
## vitesse de la tête). Usage : -- <glb> <os_pied> <os_tête>
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var n: Node3D = load(args[0]).instantiate()
	root.add_child(n)
	var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
	var foot := sk.find_bone(args[1])
	var head := sk.find_bone(args[2])
	var top := 0.0
	var front := 0.0
	var back := 0.0
	ap.play(ap.get_animation_list()[0])
	for name in ap.get_animation_list():
		var a := ap.get_animation(name)
		ap.play(name)
		var dt := 1.0 / 60.0
		var t := 0.0
		var prev_f := Vector3.INF
		var prev_h := Vector3.INF
		var low := INF
		var samples := []
		var peaks := []
		var hv := []
		while t <= a.length:
			ap.seek(t, true)
			var pf := sk.global_transform * sk.get_bone_global_pose(foot).origin
			var ph := sk.global_transform * sk.get_bone_global_pose(head).origin
			if name.ends_with("Idle"):
				for b in sk.get_bone_count():
					var pb := sk.global_transform * sk.get_bone_global_pose(b).origin
					top = maxf(top, pb.y)
					front = maxf(front, pb.z)
					back = minf(back, pb.z)
			low = minf(low, pf.y)
			if prev_f != Vector3.INF:
				samples.append([pf.y, -(pf.z - prev_f.z) / dt])
				hv.append([t, (ph - prev_h).length() / dt])
			prev_f = pf
			prev_h = ph
			t += dt
		var stance := []
		for s in samples:
			if s[0] < low + float(OS.get_environment("FOOT_TOL") if OS.get_environment("FOOT_TOL") != "" else "0.03"):
				stance.append(s[1])
		stance.sort()
		for i in range(2, hv.size() - 2):
			var v: float = hv[i][1]
			if v > 1.5 and v >= hv[i - 1][1] and v >= hv[i + 1][1] and v >= hv[i - 2][1] and v >= hv[i + 2][1]:
				peaks.append(snappedf(hv[i][0], 0.01))
		print("CLIP ", name, " len=", snappedf(a.length, 0.01), " loop=", a.loop_mode, " stance=", snappedf(stance[stance.size() / 2] if stance.size() else 0.0, 0.01), " head_peaks=", peaks.slice(0, 6))
	print("SIZE top=", snappedf(top, 0.01), " front=", snappedf(front, 0.01), " back=", snappedf(back, 0.01))
	quit(0)
