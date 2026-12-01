extends SceneTree
## Captures réelles du personnage dans le terrain d'essai (fenêtre requise).
## Usage : godot --path . --script tools/capture_player.gd -- <dossier>

var out_dir := "user://captures_player"
var lab: Node
var p  # non typé : les scripts --script se compilent avant les autoloads

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _shot(file_name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file_name))
	print("capture ", file_name, "  état=", p.animator.state, " vitesse=%.2f" % Vector2(p.velocity.x, p.velocity.z).length())

func _cam(yaw_offset: float, pitch: float, zoom: float) -> void:
	p.camera_rig.yaw = p.facing + yaw_offset
	p.camera_rig.pitch = pitch
	p.camera_rig.zoom = zoom
	p.camera_rig.current_distance = zoom

func _release_all() -> void:
	for a in [InputActions.MOVE_FORWARD, InputActions.MOVE_BACK, InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.SPRINT]:
		Input.action_release(a)

func _run() -> void:
	change_scene_to_file("res://scenes/test/movement_lab.tscn")
	await _frames(30)
	lab = current_scene
	p = lab.player
	p.global_position = Vector3(0, 0.05, -30)
	p.facing = 0.0
	await _frames(20)
	_cam(0.0, -0.12, 2.3)          # face, plan rapproché
	await _frames(10)
	await _shot("01_face_idle.png")
	_cam(PI * 0.5, -0.1, 2.6)
	await _frames(6)
	await _shot("02_profil_idle.png")
	_cam(PI, -0.3, 4.2)
	await _frames(6)
	await _shot("03_dos_idle.png")
	# Marche (joystick partiel), vue de profil
	p.global_position = Vector3(-30, 0.05, -30)
	await _frames(4)
	Input.action_press(InputActions.MOVE_FORWARD, 0.4)
	await _frames(50)
	_cam(PI * 0.5, -0.12, 3.2)
	await _frames(13)
	await _shot("04_marche_profil.png")
	Input.action_press(InputActions.MOVE_FORWARD, 1.0)
	await _frames(40)
	_cam(PI * 0.5, -0.12, 3.6)
	await _frames(7)
	await _shot("05_course_profil.png")
	Input.action_press(InputActions.SPRINT)
	await _frames(40)
	_cam(PI * 0.7, -0.15, 4.2)
	await _frames(5)
	await _shot("06_sprint.png")
	_release_all()
	await _frames(40)
	p.request_jump()
	await _frames(14)
	_cam(PI * 0.5, -0.05, 4.0)
	await _shot("07_saut.png")
	await _frames(40)
	p.request_dodge()
	await _frames(20)
	_cam(PI * 0.5, -0.1, 4.0)
	await _shot("08_esquive.png")
	await _frames(70)
	# Tenue de rôdeur (échange d'équipement à chaud)
	p.equipment.equip(&"outfit", "outfit_ranger")
	await _frames(20)
	_cam(0.2, -0.12, 2.6)
	await _frames(6)
	await _shot("09_rodeur_face.png")
	p.equipment.equip(&"outfit", "outfit_peasant")
	# Tunnel bas : caméra repoussée par le plafond et les murs
	p.global_position = Vector3(23.5, 0.05, -12.0)
	p.facing = PI
	await _frames(10)
	_cam(PI, -0.45, 6.0)
	await _frames(40)
	await _shot("10_tunnel_camera.png")
	# Interface tactile près du coffre (vue de jeu normale)
	p.global_position = Vector3(-4, 0.05, -0.2)
	p.facing = PI
	await _frames(20)
	_cam(PI + 0.5, -0.3, 4.2)
	await _frames(20)
	await _shot("11_hud_coffre.png")
	p.request_interact()
	await _frames(40)
	await _shot("12_ouvre_coffre.png")
	# Escalier 25 cm, en montée
	p.global_position = Vector3(14, 0.05, 3.5)
	p.facing = 0.0
	await _frames(10)
	Input.action_press(InputActions.MOVE_FORWARD, 1.0)
	p.camera_rig.yaw = PI
	await _frames(26)
	_cam(PI * 0.62, -0.25, 5.0)
	await _frames(4)
	await _shot("13_escalier.png")
	_release_all()
	quit(0)
