extends SceneTree
## Analyse des clips de combat et de locomotion sur le vrai squelette (65 os) :
## - instant du pic de vitesse de la main droite (frappe) et de la main gauche,
## - vitesse « sans glissement » d'un clip sur place (vitesse arrière du pied d'appui).
## Usage : godot --headless --path . --script tools/analyze_clips.gd -- ual2/Sword_Regular_A ual1/Walk ...
## Sert à caler les fenêtres d'impact (data/attacks.json) et les vitesses natives.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var GD = root.get_node("GameData")
	var vis = load("res://actors/character_visual.gd").new()
	root.add_child(vis)
	vis.build({"body": "male", "hair": "", "facial_hair": "", "hair_color": "#333333"}, "outfit_peasant")
	var ap := AnimationPlayer.new()
	vis.add_child(ap)
	ap.root_node = ap.get_path_to(vis.rig_root)
	for lib_id in ["ual1", "ual2"]:
		ap.add_animation_library(lib_id, load("res://" + str(GD.get_entry(&"animation_libraries", lib_id).path)))
	var sk: Skeleton3D = vis.skeleton
	var hr := sk.find_bone("hand_r")
	var hl := sk.find_bone("hand_l")
	var fl := sk.find_bone("foot_l")
	var fr := sk.find_bone("foot_r")
	var out := {}
	for arg in OS.get_cmdline_user_args():
		var name := str(arg)
		if not ap.has_animation(name):
			print("ABSENT ", name)
			continue
		var anim := ap.get_animation(name)
		ap.play(name)
		var dt := 1.0 / 60.0
		var t := 0.0
		var prev_r := Vector3.INF
		var prev_l := Vector3.INF
		var best_r := 0.0
		var best_rt := 0.0
		var best_l := 0.0
		var best_lt := 0.0
		var stance := []
		var prev_f := {}
		var reach := 0.0
		var speeds := []
		while t <= anim.length:
			ap.seek(t, true)
			sk.force_update_all_bone_transforms() if sk.has_method("force_update_all_bone_transforms") else null
			var pr := sk.get_bone_global_pose(hr).origin
			var pl := sk.get_bone_global_pose(hl).origin
			reach = maxf(reach, Vector2(pr.x, pr.z).length())
			if prev_r != Vector3.INF:
				var vr := (pr - prev_r).length() / dt
				var vl := (pl - prev_l).length() / dt
				speeds.append([t, vr])
				if vr > best_r:
					best_r = vr
					best_rt = t
				if vl > best_l:
					best_l = vl
					best_lt = t
			prev_r = pr
			prev_l = pl
			for f in [fl, fr]:
				var pf := sk.get_bone_global_pose(f).origin
				if prev_f.has(f):
					var v: Vector3 = (pf - prev_f[f]) / dt
					if pf.y < 0.12:   # pied au sol (repère du squelette, échelle 1)
						stance.append(-v.z)
				prev_f[f] = pf
			t += dt
		stance.sort()
		var stance_speed: float = stance[stance.size() / 2] if stance.size() > 0 else 0.0
		var peaks := []
		for i in range(2, speeds.size() - 2):
			var v: float = speeds[i][1]
			if v > 12.0 and v >= speeds[i - 1][1] and v >= speeds[i + 1][1] and v >= speeds[i - 2][1] and v >= speeds[i + 2][1]:
				peaks.append(snappedf(speeds[i][0], 0.01))
		out[name] = {"peaks": peaks, "length": snappedf(anim.length, 0.01), "hand_r_peak_t": snappedf(best_rt, 0.01), "hand_r_peak_v": snappedf(best_r, 0.1),
			"hand_l_peak_t": snappedf(best_lt, 0.01), "stance_speed": snappedf(stance_speed, 0.01), "reach": snappedf(reach, 0.01)}
		print("CLIP ", name, " ", out[name])
	quit(0)
