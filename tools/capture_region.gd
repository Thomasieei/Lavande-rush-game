extends SceneTree
## Captures réelles de la région (jeu complet : world_root, joueur, HUD tactile).
## Usage : godot --path . --script tools/capture_region.gd -- <dossier> [plan.json]
## Le plan liste des prises : {"name", "zone", "player":[x,z] ou "door": lot, "facing", "yaw", "pitch",
## "zoom"} (vue joueur) ou {"free": [x,y,z], "look": [x,y,z]} (caméra libre, ex. vue aérienne).

var out_dir := "user://captures_region"
var world
var shots: Array = [
	{"name": "01_vue_aerienne", "free": [95, 75, 85], "look": [0, 0, -20], "fov": 60},
	{"name": "02_entree_nord_du_bourg", "player": [2, -76], "facing": 180, "yaw": 0.15, "pitch": -0.18, "zoom": 5.0},
	{"name": "03_place_du_marche", "player": [-4, 14], "facing": 160, "yaw": 0.3, "pitch": -0.22, "zoom": 6.0},
	{"name": "04_rue_avec_personnage", "player": [30, -4], "facing": 90, "yaw": -0.6, "pitch": -0.2, "zoom": 4.2},
	{"name": "05_auberge_facade", "player": [40, -44], "facing": 0, "yaw": 0.4, "pitch": -0.1, "zoom": 5.5},
	{"name": "06_auberge_interieur", "door": "lot_1_4", "inside": 3.0, "yaw": 0.0, "pitch": -0.25, "zoom": 3.0},
	{"name": "07_guilde_interieur", "door": "lot_1_3", "inside": 3.0, "yaw": 0.5, "pitch": -0.25, "zoom": 3.0},
	{"name": "08_forge", "player": [-40, -46], "facing": 0, "yaw": -0.5, "pitch": -0.2, "zoom": 6.0},
	{"name": "09_champs_sud", "player": [-6, 92], "facing": 270, "yaw": 0.3, "pitch": -0.15, "zoom": 6.0},
	{"name": "10_foret_sentier", "player": [-14, -112], "facing": 220, "yaw": 0.2, "pitch": -0.12, "zoom": 4.5},
	{"name": "11_clairiere_pierre", "player": [-30, -144], "facing": 230, "yaw": 0.2, "pitch": -0.2, "zoom": 6.0},
	{"name": "12_ruisseau_pont", "player": [-84, 2], "facing": 270, "yaw": 0.5, "pitch": -0.18, "zoom": 6.5},
	{"name": "13_entree_donjon", "player": [8, -214], "facing": 180, "yaw": 0.1, "pitch": -0.08, "zoom": 5.5},
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		shots = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var saves = root.get_node("SaveService")
	saves.save_dir = "user://capture_saves/"
	saves.delete_slot(0)
	saves.new_game(0)
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _frames(30)
	world = current_scene
	var p = world.player
	print("rendu : ", RenderingServer.get_current_rendering_method())
	for s in shots:
		if s.get("zone", "overworld") != world.zone_id:
			await world.request_zone(s.get("zone", "overworld"), s.get("spawn", "player_start"))
			await _frames(20)
		var cam: Camera3D = p.camera_rig.camera
		if s.has("free"):
			p.camera_rig.set_process(false)
			cam.fov = float(s.get("fov", 62))
			cam.global_position = Vector3(s.free[0], s.free[1], s.free[2])
			cam.look_at(Vector3(s.look[0], s.look[1], s.look[2]))
			await _frames(14)
		else:
			p.camera_rig.set_process(true)
			cam.fov = 62.0
			var pos: Vector3
			var facing := deg_to_rad(float(s.get("facing", 0)))
			if s.has("door"):
				var lot = world.zone.get_node("Town/Buildings/" + s.door)
				var door: Node3D = lot.find_children("Door_*", "Node3D", true, false)[0]
				var inward: Vector3 = -lot.global_transform.basis.z
				pos = door.global_position + door.global_transform.basis.x * 0.53 + inward * float(s.inside)
				facing = atan2(inward.x, inward.z)
			else:
				pos = Vector3(s.player[0], 0, s.player[1])
				pos.y = _ground(pos, float(s.get("y", 198.0)) + 2.0) + 0.1
			p.global_position = pos
			p.velocity = Vector3.ZERO
			p.facing = facing
			p.reset_physics_interpolation()
			p.camera_rig.yaw = facing + PI + float(s.get("yaw", 0))
			p.camera_rig.pitch = float(s.get("pitch", -0.25))
			p.camera_rig.zoom = float(s.get("zoom", 4.2))
			var ex: Array[RID] = [p.get_rid()]
			p.camera_rig.attach(p, ex)
			await _frames(14)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out_dir.path_join(s.name + ".png"))
		print("capture ", s.name, " · ", root.get_node("PerfMonitor").last_sample)
	saves.close_game()
	saves.delete_slot(0)
	quit(0)

func _ground(pos: Vector3, from_y := 200.0) -> float:
	var space = world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, from_y, pos.z), Vector3(pos.x, -200, pos.z), 1)
	var hit = space.intersect_ray(q)
	return hit.position.y if hit else 0.0
