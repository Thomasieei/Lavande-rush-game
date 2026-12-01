extends SceneTree
## Tests réels du personnage (physique, animation, entrées tactiles injectées) dans le
## terrain d'essai, puis persistance dans la scène de jeu. Fonctionne sans fenêtre.
## Les valeurs mesurées sont imprimées pour DEV_STATE (pas d'estimation).

var failures: PackedStringArray = []
var checks := 0
var lab
var p  # Player (non typé : script compilé avant les autoloads)

func _initialize() -> void:
	call_deferred("_run")

func _ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures.append(label)
		printerr("FAIL: ", label)

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _release() -> void:
	for a in [&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint"]:
		Input.action_release(a)

## Place le joueur, orienté vers +Z, caméra derrière, au repos.
func _place(pos: Vector3, facing := 0.0) -> void:
	_release()
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = facing
	p.camera_rig.yaw = facing + PI
	p.mode = p.Mode.GROUND
	p.reset_physics_interpolation()
	await _frames(8)

func _hspeed() -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/test/movement_lab.tscn")
	await _frames(20)
	lab = current_scene
	p = lab.player
	_ok(p != null and p.visual.mesh_count() == 3, "personnage assemblé (corps, tenue, cheveux)")
	_ok(p.visual.skeleton.get_bone_count() == 65, "squelette 65 os")
	_ok(p.animator.state == &"idle", "repos animé au démarrage (pas de pose en T)")
	await _test_speeds_and_sliding()
	await _test_jump_and_air()
	await _test_sprint_stamina()
	await _test_dodge()
	await _test_slopes()
	await _test_stairs_and_blocks()
	await _test_wall_and_camera()
	await _test_touch_multifinger()
	await _test_interaction()
	await _test_equipment()
	await _test_persistence()
	print("ETERNAL personnage : %d contrôles, %d échecs" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

## Vitesse atteinte par allure + glissement mesuré du pied d'appui, tel qu'il est affiché :
## transformée interpolée du squelette, échantillonnée à chaque image ; un pied est « en appui »
## quand sa hauteur au-dessus du sol reste sous sa hauteur de repos + 2,5 cm sur deux images.
func _foot(bone: String) -> Vector3:
	var sk: Skeleton3D = p.visual.skeleton
	return sk.get_global_transform_interpolated() * sk.get_bone_global_pose(sk.find_bone(bone)).origin

func _test_speeds_and_sliding() -> void:
	await _place(Vector3(-36, 0.05, -40))
	var rest := {"ball_l": 0.0, "ball_r": 0.0}
	var cases := [["walk", 0.35, false, 0.975], ["jog", 1.0, false, 5.357], ["sprint", 1.0, true, 8.25]]
	for c in cases:
		await _place(Vector3(-36, 0.05, -40))
		Input.action_press(&"move_forward", c[1])
		if c[2]:
			Input.action_press(&"sprint")
		await _frames(25)
		var speeds := []
		var samples := []   # par image : {os: {pos, h}}
		var cost := 0.0
		for i in 90:
			await process_frame
			var ground: float = p.get_global_transform_interpolated().origin.y
			var row := {"dt": get_process_delta_time_safe()}
			for b in rest:
				var f := _foot(b)
				row[b] = {"pos": f, "h": f.y - ground}
			samples.append(row)
			if i % 3 == 0:
				speeds.append(_hspeed())
				cost += p.physics_cost_us
		# Appui = hauteur du pied sous son minimum observé + 3 cm, sur deux images consécutives.
		var slides := []
		for b in rest:
			var hmin := INF
			for r in samples:
				hmin = minf(hmin, r[b].h)
			for k in range(1, samples.size()):
				var a: Dictionary = samples[k - 1][b]
				var c2: Dictionary = samples[k][b]
				if a.h < hmin + 0.03 and c2.h < hmin + 0.03:
					var d: Vector3 = c2.pos - a.pos
					slides.append(Vector2(d.x, d.z).length() / float(samples[k].dt))
		_release()
		var avg := 0.0
		for s in speeds:
			avg += s
		avg /= speeds.size()
		slides.sort()
		var median: float = slides[slides.size() / 2] if not slides.is_empty() else 999.0
		var mean := 0.0
		for s in slides:
			mean += s
		mean /= maxf(slides.size(), 1)
		print("  %s : %.2f m/s (cible %.2f) · pied d'appui : médiane %.3f m/s, moyenne %.3f m/s, %d mesures · CPU joueur %.0f µs/tick" % [
			c[0], avg, c[3], median, mean, slides.size(), cost / speeds.size()])
		_ok(p.animator.state == StringName(c[0]), "%s : clip %s actif (%s)" % [c[0], c[0], p.animator.state])
		_ok(absf(avg - c[3]) / c[3] < 0.12, "%s : vitesse %.2f ≈ %.2f" % [c[0], avg, c[3]])
		_ok(slides.size() >= 10, "%s : appuis détectés (%d)" % [c[0], slides.size()])
		var ref := _reference_slide(c[0], c[3])
		print("    référence root-motion de l'animateur : %.3f m/s ; écart jeu %.3f m/s (%.1f %% de la vitesse)" % [ref, median - ref, (median - ref) / avg * 100.0])
		# native_speed = vitesse d'appui des pieds calibrée (tools/test_player.gd, balayage), pas la
		# moyenne du root-motion : le jeu doit glisser moins que le clip d'origine et < 5 % (ou 6 cm/s).
		_ok(median <= ref + 0.01, "%s : pied d'appui %.3f m/s ≤ référence de l'animateur %.3f" % [c[0], median, ref])
		_ok(median <= maxf(avg * 0.05, 0.06), "%s : glissement %.3f m/s ≤ 5 %% de %.2f m/s" % [c[0], median, avg])

## Même mesure sur le clip root-motion d'origine (vérité de l'animateur), hors physique.
func _reference_slide(state: String, native: float) -> float:
	var clip := str(root.get_node("GameData").get_entry(&"animations", state).clip)
	var vis = load("res://actors/character_visual.gd").new()
	root.add_child(vis)
	vis.build({"body": "male"}, "outfit_peasant")
	var ap := AnimationPlayer.new()
	vis.add_child(ap)
	ap.root_node = ap.get_path_to(vis.rig_root)
	ap.add_animation_library("rm", load("res://assets/animations/ual1/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard_RM.glb"))
	var anim := ap.get_animation("rm/" + clip)
	ap.play("rm/" + clip)
	ap.pause()
	var sk: Skeleton3D = vis.skeleton
	var rows := []
	var dt := 1.0 / 60.0
	var t := 0.0
	while t < anim.length - dt:
		ap.seek(t, true)
		rows.append({"ball_l": sk.get_bone_global_pose(sk.find_bone("ball_l")).origin,
			"ball_r": sk.get_bone_global_pose(sk.find_bone("ball_r")).origin})
		t += dt
	var slides := []
	for b in ["ball_l", "ball_r"]:
		var hmin := INF
		for r in rows:
			hmin = minf(hmin, r[b].y)
		for k in range(1, rows.size()):
			if rows[k - 1][b].y < hmin + 0.03 and rows[k][b].y < hmin + 0.03:
				var d: Vector3 = rows[k][b] - rows[k - 1][b]
				slides.append(Vector2(d.x, d.z).length() / dt)
	vis.queue_free()
	slides.sort()
	return slides[slides.size() / 2] if not slides.is_empty() else 0.0

func get_process_delta_time_safe() -> float:
	return maxf(root.get_process_delta_time(), 1.0 / 240.0)

func _test_jump_and_air() -> void:
	await _place(Vector3(-36, 0.05, -30))
	var y0: float = p.global_position.y
	var states := {}
	var max_y := y0
	p.request_jump()
	for i in 60:
		await physics_frame
		max_y = maxf(max_y, p.global_position.y)
		states[p.animator.state] = true
	print("  saut : hauteur %.2f m (cible 1.15)" % (max_y - y0))
	_ok(absf(max_y - y0 - 1.15) < 0.12, "hauteur de saut %.2f ≈ 1.15 m" % (max_y - y0))
	_ok(states.has(&"jump_start") and states.has(&"fall"), "enchaînement impulsion -> chute %s" % [states.keys()])
	_ok(p.is_on_floor() and p.mode == p.Mode.GROUND, "atterrissage")
	_ok(states.has(&"land"), "réception jouée après une chute longue")
	# Mémoire d'appui : saut demandé juste avant de toucher le sol.
	p.request_jump()
	await _frames(14)
	var jumped := [false]
	p.jumped.connect(func(): jumped[0] = true, CONNECT_ONE_SHOT)
	for i in 40:
		await physics_frame
		if p.velocity.y < -2.0 and not jumped[0] and p.global_position.y < y0 + 0.35:
			p.request_jump()
		if jumped[0]:
			break
	_ok(jumped[0], "saut mémorisé juste avant l'atterrissage (tampon)")
	await _frames(40)

func _test_sprint_stamina() -> void:
	await _place(Vector3(-36, 0.05, -40))
	Input.action_press(&"move_forward", 1.0)
	Input.action_press(&"sprint")
	var t := 0
	while p.stats.current[&"stamina"] > 0.0 and t < 600:
		await physics_frame
		t += 1
	print("  sprint : endurance vidée en %.1f s" % (t / 30.0))
	_ok(p.sprint_locked, "épuisement : sprint bloqué à 0 d'endurance")
	await _frames(20)
	_ok(p.gait == &"jog", "retour à la course quand l'endurance est vide")
	_release()
	await _frames(90)
	_ok(p.stats.ratio(&"stamina") > 0.6, "régénération de l'endurance (%.0f %%)" % (p.stats.ratio(&"stamina") * 100.0))
	_ok(not p.sprint_locked, "sprint de nouveau disponible")

func _test_dodge() -> void:
	await _place(Vector3(-36, 0.05, -20))
	var start: Vector3 = p.global_position
	var before: float = p.stats.current[&"stamina"]
	p.request_dodge()
	await _frames(3)
	_ok(p.mode == p.Mode.DODGE and p.animator.state == &"dodge_roll", "esquive déclenchée")
	await _frames(50)
	var dist := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	print("  esquive : %.2f m (courbe root-motion du clip : 4.99 m)" % dist)
	_ok(absf(dist - 4.99) < 0.35, "distance d'esquive %.2f ≈ 4.99 m" % dist)
	_ok(p.stats.current[&"stamina"] < before, "coût d'endurance de l'esquive")
	_ok(p.mode == p.Mode.GROUND, "fin d'esquive")

## Avance tout droit et renvoie l'altitude maximale atteinte en restant au sol.
func _climb(start: Vector3, frames: int) -> float:
	await _place(start)
	Input.action_press(&"move_forward", 1.0)
	var best := 0.0
	for i in frames:
		await physics_frame
		if p.is_on_floor():
			best = maxf(best, p.global_position.y)
	_release()
	await _frames(6)
	return best

func _test_slopes() -> void:
	for i in lab.RAMPS.size():
		var deg: float = lab.RAMPS[i]
		var x: float = -24.0 + i * 6.0
		var top: float = 8.0 * sin(deg_to_rad(deg))
		var y: float = await _climb(Vector3(x, 0.05, 3.0), 75)
		print("  pente %d° : altitude %.2f m (sommet %.2f)" % [deg, y, top])
		if deg <= 46.0:
			_ok(y > top - 0.15, "pente %d° gravie (%.2f / %.2f m)" % [deg, y, top])
		else:
			_ok(y < 1.2, "pente %d° infranchissable (%.2f m)" % [deg, y])

func _test_stairs_and_blocks() -> void:
	for i in lab.STAIRS.size():
		var rise: float = lab.STAIRS[i]
		var y: float = await _climb(Vector3(8.0 + i * 6.0, 0.05, 4.0), 60)
		print("  marches %d cm : altitude %.2f m (palier %.2f)" % [int(rise * 100), y, rise * 6.0])
		if rise <= 0.35:
			_ok(y > rise * 6.0 - 0.05, "escalier %d cm gravi" % int(rise * 100))
		else:
			_ok(y < 0.5, "marches %d cm bloquantes" % int(rise * 100))
	for i in lab.BLOCKS.size():
		var h: float = lab.BLOCKS[i]
		await _place(Vector3(-10.0 + i * 5.0, 0.05, -12.5), PI)
		Input.action_press(&"move_forward", 0.5)
		while p.global_position.z > -14.8 + 0.32 + 0.45:
			await physics_frame
		p.request_jump()
		await _frames(26)
		_release()
		await _frames(20)
		var on_top: bool = p.global_position.y > h - 0.05
		print("  bloc %.1f m : altitude finale %.2f" % [h, p.global_position.y])
		if h <= 1.0:
			_ok(on_top, "bloc %.1f m atteint en sautant" % h)
		else:
			_ok(not on_top, "bloc %.1f m trop haut" % h)

func _test_wall_and_camera() -> void:
	await _place(Vector3(16, 0.05, -16), PI)
	Input.action_press(&"move_forward", 1.0)
	await _frames(60)
	_release()
	var limit := -19.7 + 0.32
	print("  mur : z = %.3f (limite %.3f)" % [p.global_position.z, limit])
	_ok(p.global_position.z >= limit - 0.02, "aucune pénétration du mur")
	await _place(Vector3(23.5, 0.05, -12), PI)
	p.camera_rig.zoom = 6.0
	p.camera_rig.pitch = -0.5
	await _frames(30)
	await process_frame
	var cam_pos: Vector3 = p.camera_rig.camera.global_position
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.position = cam_pos
	q.collision_mask = 1
	var inside := space.intersect_point(q)
	var ray := PhysicsRayQueryParameters3D.create(p.camera_rig._pivot, cam_pos, 1, [p.get_rid()])
	var hit := space.intersect_ray(ray)
	print("  tunnel : distance caméra %.2f m (souhaitée 6.0)" % p.camera_rig.current_distance)
	_ok(p.camera_rig.current_distance < 3.0, "caméra rapprochée sous le plafond")
	_ok(inside.is_empty() and hit.is_empty(), "caméra hors des murs, vue dégagée")
	await _place(Vector3(-30, 0.05, 20))
	await _frames(60)
	_ok(p.camera_rig.current_distance > 3.5, "caméra revenue à distance en terrain libre")

## Trois doigts simultanés : joystick (gauche), caméra (droite), bouton de saut.
func _test_touch_multifinger() -> void:
	await _place(Vector3(-36, 0.05, -10))
	var vp := root
	var yaw0: float = p.camera_rig.yaw
	_touch(0, Vector2(220, 520), true)
	await process_frame
	_touch(1, Vector2(900, 300), true)
	await process_frame
	for i in 10:
		_drag(0, Vector2(220, 520 - 9 * (i + 1)), Vector2(0, -9))
		_drag(1, Vector2(900 + 12 * (i + 1), 300), Vector2(12, 0))
		await process_frame
	var strength := Input.get_action_strength(&"move_forward")
	await _frames(15)
	var moving := _hspeed() > 0.5
	var jump_center: Vector2 = p.hud.btn_jump.get_global_rect().get_center()
	var jumped := [false]
	p.jumped.connect(func(): jumped[0] = true, CONNECT_ONE_SHOT)
	_touch(2, jump_center, true)
	await _frames(3)
	_touch(2, jump_center, false)
	await _frames(3)
	_touch(0, Vector2(220, 430), false)
	_touch(1, Vector2(1020, 300), false)
	await _frames(40)
	print("  tactile : joystick %.2f, rotation caméra %.2f rad, saut %s" % [strength, absf(p.camera_rig.yaw - yaw0), jumped[0]])
	_ok(strength > 0.3, "joystick natif : action move_forward (%.2f)" % strength)
	_ok(moving, "le personnage avance au joystick")
	_ok(absf(p.camera_rig.yaw - yaw0) > 0.3, "rotation caméra au doigt pendant le déplacement")
	_ok(jumped[0], "bouton de saut avec deux autres doigts posés")
	# Pincement : deux doigts côté caméra.
	var z0: float = p.camera_rig.zoom
	_touch(3, Vector2(800, 360), true)
	_touch(4, Vector2(1000, 360), true)
	for i in 6:
		_drag(4, Vector2(1000 + 20 * (i + 1), 360), Vector2(20, 0))
		await process_frame
	_touch(3, Vector2(800, 360), false)
	_touch(4, Vector2(1120, 360), false)
	_ok(p.camera_rig.zoom < z0 - 0.3, "pincement : zoom avant (%.2f -> %.2f)" % [z0, p.camera_rig.zoom])

func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)

func _drag(index: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)

func _test_interaction() -> void:
	await _place(Vector3(-4, 0.05, -0.4), PI)
	await _frames(10)
	_ok(p.interaction.focus != null and p.interaction.focus.prompt == "Ouvrir le coffre", "coffre repéré et proposé")
	_ok(p.hud.btn_interact.visible, "bouton d'interaction affiché")
	_ok(p.request_interact(), "interaction lancée")
	await _frames(2)
	_ok(p.animator.state == &"open_chest", "animation d'ouverture jouée (%s)" % p.animator.state)
	_ok(int(lab.interactions_done.get("chest", 0)) == 1, "signal reçu par le coffre")
	await _frames(70)
	_ok(p.mode == p.Mode.GROUND, "contrôle rendu après l'action")
	await _place(Vector3(-20, 0.05, -10))
	await _frames(5)
	_ok(p.interaction.focus == null and not p.hud.btn_interact.visible, "pas d'interaction hors de portée")

func _test_equipment() -> void:
	_ok(p.equipment.equip(&"outfit", "outfit_ranger"), "équipement : tenue de rôdeur")
	await _frames(3)
	_ok(not p.visual.has_part(&"hair") and p.visual.has_part(&"outfit"), "capuche : cheveux masqués")
	_ok(p.animator.tree.active and p.visual.skeleton.get_bone_count() == 65, "animation conservée pendant le changement")
	_ok(not p.equipment.equip(&"outfit", "objet_inexistant"), "ID inconnu refusé")
	p.equipment.equip(&"outfit", "outfit_peasant")
	await _frames(3)
	_ok(p.visual.has_part(&"hair"), "tenue de paysan : cheveux visibles")
	p.stats.set_modifier(&"test_amulet", {"max_stamina": 50})
	_ok(is_equal_approx(p.stats.max_of(&"stamina"), 150.0), "modificateur de statistique")
	p.stats.clear_modifier(&"test_amulet")

## Partie réelle : nouvelle partie, déplacement, tenue, sauvegarde, reprise.
func _test_persistence() -> void:
	var saves = root.get_node("SaveService")
	var original_dir: String = saves.save_dir
	saves.save_dir = "user://test_saves_player/"
	saves.delete_slot(0)
	saves.new_game(0)
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _frames(30)
	var pl = current_scene.player
	_ok(pl != null and pl.is_on_floor(), "joueur posé dans le monde")
	pl.global_position = Vector3(7.5, 0.05, -3.25)
	pl.facing = 1.2
	pl.equipment.equip(&"outfit", "outfit_ranger")
	pl.stats.spend(&"stamina", 30.0)
	await _frames(5)
	var pos_before: Vector3 = pl.global_position
	_ok(saves.save_current(), "sauvegarde en jeu")
	var stam: float = pl.stats.current[&"stamina"]
	saves.close_game()
	_ok(saves.load_game(0) == saves.Result.OK, "rechargement")
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _frames(20)
	pl = current_scene.player
	print("  reprise : position %s (avant %s), tenue %s" % [pl.global_position, pos_before, pl.equipment.get_item(&"outfit")])
	_ok(pl.global_position.distance_to(pos_before) < 0.2, "position restaurée")
	_ok(absf(pl.facing - 1.2) < 0.01, "orientation restaurée")
	_ok(pl.equipment.get_item(&"outfit") == "outfit_ranger", "tenue restaurée")
	_ok(pl.stats.current[&"stamina"] <= stam + 25.0, "endurance restaurée (puis régénérée)")
	saves.close_game()
	saves.delete_slot(0)
	saves.save_dir = original_dir
