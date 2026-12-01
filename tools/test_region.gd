extends SceneTree
## Tests réels de la région de référence (étape 3), dans la vraie scène de jeu :
## contenu, points d'activité, sol continu, limites et chute, portes et intérieurs,
## caméra en espace étroit, PNJ qui naviguent (bourg et crypte), changements de zone,
## sauvegarde/reprise de zone. Valeurs mesurées imprimées (aucune estimation).
## Usage : godot --headless --path . --script tools/test_region.gd

var failures: PackedStringArray = []
var checks := 0
var world
var p
var saves
var measures := {}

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

func _place(pos: Vector3, facing: float) -> void:
	_release()
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = facing
	p.camera_rig.yaw = facing + PI
	p.camera_rig.pitch = -0.25
	p.reset_physics_interpolation()
	await _frames(6)

func _walk(seconds: float, facing: float) -> void:
	p.camera_rig.yaw = facing + PI
	Input.action_press(&"move_forward")
	var zone0: String = world.zone_id
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		if world.zone_id != zone0 or world._switching:
			break   # changement de zone : on lâche la commande comme un joueur
	_release()
	while world._switching:
		await physics_frame

func _ground(x: float, z: float, from_y := 300.0) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -300, z), 1)
	var hit = world.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else null

func _run() -> void:
	root.size = Vector2i(1280, 720)
	saves = root.get_node("SaveService")
	saves.save_dir = "user://test_region_saves/"
	saves.delete_slot(0)
	saves.new_game(0)
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _frames(30)
	world = current_scene
	p = world.player
	await _test_content()
	await _test_points()
	await _test_ground_and_bounds()
	await _test_door_interior_camera()
	await _test_npcs(_overworld_trips(), "bourg")
	await _test_zone_travel()
	await _test_dungeon()
	await _test_npcs(_dungeon_trips(), "crypte")
	await _test_exit_and_resume()
	saves.close_game()
	saves.delete_slot(0)
	print("MESURES ", JSON.stringify(measures))
	print("REGION TESTS %d/%d" % [checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)

# --- Contenu -------------------------------------------------------------------------

func _test_content() -> void:
	_ok(world.zone_id == "overworld", "zone extérieure chargée par défaut")
	var z: Node3D = world.zone
	for n in ["Terrain", "Water", "Town/Buildings", "Town/Plaza", "Farmland", "Landmarks", "Vegetation", "ActivityPoints", "WorldBounds", "Navigation"]:
		_ok(z.has_node(n), "région : nœud " + n)
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/plans/reference_town.json"))
	var lots := z.get_node("Town/Buildings").get_children()
	_ok(lots.size() == plan.lots.size(), "bourg : %d lots du plan validé posés (%d)" % [plan.lots.size(), lots.size()])
	var ids := {}
	for l in lots:
		ids[str(l.get_meta("lot_id", ""))] = l
	var all_ok := true
	for lot in plan.lots:
		if not ids.has(str(lot.id)) or str(ids[str(lot.id)].get_meta("prefab_id", "")) != str(lot.prefab):
			all_ok = false
	_ok(all_ok, "chaque lot garde son ID et son prefab du plan")
	var nm: NavigationMesh = z.get_node("Navigation").navigation_mesh
	measures.nav_polygons_bourg = nm.get_polygon_count()
	_ok(nm.get_polygon_count() > 2000, "maillage de navigation du bourg cuit (%d polygones)" % nm.get_polygon_count())
	var veg := 0
	for mmi in z.get_node("Vegetation").get_children():
		if mmi is MultiMeshInstance3D:
			veg += mmi.multimesh.instance_count
	measures.vegetation_instances = veg
	_ok(veg > 5000, "végétation présente après chargement (%d instances)" % veg)
	var gate := z.find_child("CryptGate", true, false)
	_ok(gate != null, "porte de la crypte présente")

func _test_points() -> void:
	var pts: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/regions/bourg_reference/activity_points.json"))
	var seen := {}
	var dup := false
	for e in pts:
		dup = dup or seen.has(e.id)
		seen[e.id] = e
	_ok(not dup, "IDs de points d'activité uniques (%d)" % pts.size())
	var in_scene := {}
	for m in world.zone.find_children("*", "Marker3D", true, false):
		if m.has_meta("activity_id"):
			in_scene[str(m.get_meta("activity_id"))] = m
	var missing := 0
	for id in seen:
		if not in_scene.has(id) or (in_scene[id] as Node3D).global_position.distance_to(Vector3(seen[id].p[0], seen[id].p[1], seen[id].p[2])) > 0.05:
			missing += 1
	_ok(missing == 0, "points exportés = points de la scène (écarts : %d)" % missing)
	var kinds := {}
	for id in seen:
		kinds[seen[id].kind] = true
	for k in ["home", "work", "shop", "rest", "talk", "train", "resource", "creature_spawn", "spawn"]:
		_ok(kinds.has(k), "type de point présent : " + k)
	_ok(world.spawn_point("player_start") != null and world.spawn_point("dungeon_return") != null, "points d'apparition du bourg")
	# Chaque point est posé sur un sol atteignable (navmesh à moins de 1,2 m).
	var map: RID = world.get_world_3d().navigation_map
	# Synchronisation asynchrone du maillage (gros maillage) : on attend qu'il réponde.
	var probe: Vector3 = _pt("player_start")
	for i in 600:
		if NavigationServer3D.map_get_closest_point(map, probe).distance_to(probe) < 1.0:
			break
		await physics_frame
	await _frames(3)
	var far := 0
	for id in seen:
		var pos := Vector3(seen[id].p[0], seen[id].p[1], seen[id].p[2])
		if NavigationServer3D.map_get_closest_point(map, pos).distance_to(pos) > 1.2:
			far += 1
			print("  point loin du navmesh : ", id)
	_ok(far == 0, "tous les points sont sur une zone navigable (hors : %d)" % far)

# --- Sol, limites, chute ------------------------------------------------------------------

func _test_ground_and_bounds() -> void:
	var holes := 0
	var n := 0
	var x := -170.0
	while x <= 170.0:
		var z := -290.0
		while z <= 140.0:
			n += 1
			if _ground(x, z) == null:
				holes += 1
			z += 12.0
		x += 12.0
	measures.ground_rays = n
	_ok(holes == 0, "sol continu sur toute la région (%d rayons, %d trous)" % [n, holes])
	# Limite est : 6 s de course vers le bord.
	var gy = _ground(160.0, 0.0)
	await _place(Vector3(160, float(gy) + 0.2, 0), PI * 0.5)
	Input.action_press(&"sprint")
	await _walk(6.0, PI * 0.5)
	measures.east_limit_x = snappedf(p.global_position.x, 0.01)
	_ok(p.global_position.x < 180.0 and p.global_position.y > -5.0, "impossible de sortir par le bord est (x = %.1f)" % p.global_position.x)
	# Chute hors du monde -> retour au dernier point sûr.
	await _place(Vector3(0, float(_ground(0, 18)) + 0.2, 18), 0.0)
	await _frames(70)   # laisse world_root mémoriser une position sûre
	p.global_position = Vector3(0, -60, 18)
	p.reset_physics_interpolation()
	await _frames(10)
	_ok(p.global_position.y > -40.0 and p.global_position.distance_to(Vector3(0, p.global_position.y, 18)) < 3.0, "chute hors du monde : retour au sol (y = %.1f)" % p.global_position.y)

# --- Portes, intérieur, caméra -------------------------------------------------------------

func _test_door_interior_camera() -> void:
	for lot_id in ["lot_1_4", "lot_1_3"]:
		var lot: Node3D = world.zone.get_node("Town/Buildings/" + lot_id)
		var door: Node3D = lot.find_children("Door_*", "Node3D", true, false)[0]
		var inward: Vector3 = -lot.global_transform.basis.z
		var center: Vector3 = door.global_position + door.global_transform.basis.x * 0.53
		var start := center - inward * 3.5
		start.y = float(_ground(start.x, start.z, center.y + 3.0)) + 0.1
		var facing := atan2(inward.x, inward.z)
		await _place(start, facing)
		var opened := false
		p.camera_rig.yaw = facing + PI
		Input.action_press(&"move_forward")
		for i in 150:
			await physics_frame
			if door.has_method("is_open") and door.is_open():
				opened = true
		_release()
		await _frames(10)
		var depth: float = (p.global_position - center).dot(inward)
		_ok(opened, "%s : la porte s'ouvre à l'approche" % lot_id)
		_ok(depth > 2.0, "%s : le joueur entre dans le bâtiment (%.1f m)" % [lot_id, depth])
		var cam: Camera3D = p.camera_rig.camera
		_ok(is_equal_approx(cam.far, 48.0), "%s : vue intérieure (far %.0f m)" % [lot_id, cam.far])
		_ok(_camera_clear(), "%s : caméra non obstruée à l'intérieur" % lot_id)
		# Tour complet de caméra dans la pièce : jamais à travers un mur.
		var bad := 0
		for k in 12:
			p.camera_rig.yaw = facing + k * TAU / 12.0
			await _frames(4)
			if not _camera_clear():
				bad += 1
		_ok(bad == 0, "%s : rotation caméra 360° sans traverser les murs (%d échecs)" % [lot_id, bad])
		await _walk(4.0, facing + PI)   # ressortir
		await _frames(10)
		_ok(cam.far > 100.0, "%s : vue extérieure rétablie en sortant (far %.0f m)" % [lot_id, cam.far])

func _camera_clear() -> bool:
	var cam: Camera3D = p.camera_rig.camera
	var head: Vector3 = p.global_position + Vector3.UP * 1.5
	var q := PhysicsRayQueryParameters3D.create(head, cam.global_position, 1 | (1 << 2), [p.get_rid()])
	var hit = world.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.position.distance_to(cam.global_position) < 0.15

# --- PNJ ----------------------------------------------------------------------------------

func _pt(id: String) -> Vector3:
	var m: Marker3D = world.spawn_point(id)
	return m.global_position if m else Vector3.INF

func _overworld_trips() -> Array:
	return [
		["villager_female", "plaza_fountain_s", "lot_1_4:rest_table_2"],          # place -> auberge (intérieur)
		["villager_male", "player_start", "lot_1_3:work_clerk"],              # entrée -> guilde (intérieur)
		["villager_female_ranger", "lot_1_4:entrance", "lot_1_1:work_anvil"],  # auberge -> forge
		["villager_male", "gate_north_guard", "plaza_center"],                 # porte nord -> place
		["villager_female", "lot_1_1:entrance", "gate_south_guard"],           # forge -> porte sud
		["villager_female_ranger", "gate_north_guard", "res_wood_1"],           # porte nord -> lisière de la forêt
	]

func _dungeon_trips() -> Array:
	return [
		["villager_male", "entrance", "gardien"],              # escalier descendant, salle du gardien
		["villager_female", "entrance", "recompense"],          # jusqu'au trésor
		["villager_female_ranger", "garde_1", "ossuaire_2"],    # corps de garde -> ossuaire
		["villager_male", "recompense", "ossuaire_1"],          # retour par la galerie (escalier montant)
	]

func _test_npcs(trips: Array, label: String) -> void:
	var walkers := []
	for t in trips:
		var a: Vector3 = _pt(t[1])
		var b: Vector3 = _pt(t[2])
		_ok(a != Vector3.INF and b != Vector3.INF, "%s : points %s / %s trouvés" % [label, t[1], t[2]])
		if a == Vector3.INF or b == Vector3.INF:
			continue
		var w = load("res://actors/npc/npc_walker.gd").new()
		w.name = "Npc_%s_%d" % [label, walkers.size()]
		world.zone.add_child(w)
		w.setup_actor(str(t[0]))
		w.global_position = a + Vector3.UP * 0.1
		w.set_meta("goal", b)
		w.set_meta("trip", "%s -> %s" % [t[1], t[2]])
		walkers.append(w)
	await _frames(4)
	for w in walkers:
		w.go_to(w.get_meta("goal"))
	var t0 := Time.get_ticks_msec()
	var sim := 0
	var limit := 150 * Engine.physics_ticks_per_second
	while sim < limit:
		await physics_frame
		sim += 1
		if walkers.all(func(w): return not w.walking):
			break
	measures["npc_%s_sim_s" % label] = snappedf(sim / float(Engine.physics_ticks_per_second), 0.1)
	var map: RID = world.get_world_3d().navigation_map
	for w in walkers:
		var goal: Vector3 = NavigationServer3D.map_get_closest_point(map, w.get_meta("goal"))
		var d: float = w.global_position.distance_to(goal)
		_ok(d < 1.5, "%s : PNJ %s arrive (reste %.1f m, blocages %d)" % [label, w.get_meta("trip"), d, w.stuck_events])
		_ok(w.stuck_events <= 3, "%s : PNJ %s sans blocage durable (%d)" % [label, w.get_meta("trip"), w.stuck_events])
		_ok(w.visual.mesh_count() >= 2 and w.visual.skeleton.get_bone_count() == 65 and w.animator.state != &"", "%s : PNJ %s assemblé et animé (%d maillages, état %s)" % [label, w.get_meta("trip"), w.visual.mesh_count(), w.animator.state])
		w.queue_free()
	await _frames(2)

# --- Zones ----------------------------------------------------------------------------------

func _test_zone_travel() -> void:
	var gate: Node3D = world.zone.find_child("CryptGate", true, false)
	var front: Vector3 = gate.global_position + gate.global_transform.basis.z * 4.0
	front.y = float(_ground(front.x, front.z)) + 0.1
	await _place(front, atan2(-gate.global_transform.basis.z.x, -gate.global_transform.basis.z.z))
	await _walk(4.0, p.facing)
	await _frames(10)
	_ok(world.zone_id == "dungeon", "entrer dans la porte mène à la crypte (zone : %s)" % world.zone_id)
	var spawn: Vector3 = _pt("entrance")
	_ok(p.global_position.distance_to(spawn) < 3.0, "apparition à l'entrée de la crypte")
	_ok(not world.sun.visible, "crypte : soleil coupé, éclairage intérieur")
	_ok(str(saves.data.player.zone_id) == "dungeon", "zone enregistrée dans la sauvegarde au changement")

func _test_dungeon() -> void:
	var z: Node3D = world.zone
	var nm: NavigationMesh = z.get_node("Navigation").navigation_mesh
	measures.nav_polygons_crypte = nm.get_polygon_count()
	_ok(nm.get_polygon_count() > 200, "maillage de navigation de la crypte (%d polygones)" % nm.get_polygon_count())
	for id in ["entrance", "gardien", "recompense", "garde_1", "ossuaire_1", "galerie_1"]:
		_ok(world.spawn_point(id) != null, "crypte : point " + id)
	var chest := false
	for n in z.find_children("*", "Node3D", true, false):
		chest = chest or n.has_meta("reward_chest")
	_ok(_pt("recompense").distance_to(_pt("gardien")) > 15.0, "récompense après la salle du gardien")
	# Couloirs étroits : caméra jamais dans les murs, à 8 orientations, en 4 endroits.
	var bad := 0
	for spot in [[5.0, 14.0, 0.0], [34.0, 60.0, -2.0], [20.0, 82.0, -2.0], [5.0, 74.0, -2.0]]:
		var gy = _ground(spot[0], spot[1], spot[2] + 2.0)
		await _place(Vector3(spot[0], float(gy) + 0.1, spot[1]), 0.0)
		for k in 8:
			p.camera_rig.yaw = k * TAU / 8.0
			p.camera_rig.pitch = -0.3 if k % 2 == 0 else 0.25
			await _frames(4)
			if not _camera_clear():
				bad += 1
	_ok(bad == 0, "crypte : caméra libre en couloirs étroits (%d obstructions / 32)" % bad)
	# Escalier : on descend vraiment jusqu'à la salle du gardien.
	await _place(Vector3(5, float(_ground(5, 38, 2.0)) + 0.1, 38), 0.0)
	await _walk(2.4, 0.0)
	measures.stairs_descent_y = snappedf(p.global_position.y, 0.01)
	_ok(p.global_position.y < -1.3 and p.global_position.z > 46.0, "crypte : escalier descendu (y = %.2f, z = %.1f)" % [p.global_position.y, p.global_position.z])

func _test_exit_and_resume() -> void:
	# Sauvegarde dans la crypte puis reprise : même zone, même position.
	await _place(Vector3(6, float(_ground(6, 12, 2.0)) + 0.1, 12), PI)
	await _frames(10)
	var before: Vector3 = p.global_position
	saves.save_current()
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _frames(40)
	world = current_scene
	p = world.player
	_ok(world.zone_id == "dungeon", "reprise : la crypte est rechargée (%s)" % world.zone_id)
	_ok(p.global_position.distance_to(before) < 0.6, "reprise : position conservée (écart %.2f m)" % p.global_position.distance_to(before))
	# Sortie par l'escalier nord -> parvis de la crypte, dehors.
	await _walk(5.0, PI)
	await _frames(10)
	_ok(world.zone_id == "overworld", "l'escalier de sortie ramène dehors (%s)" % world.zone_id)
	_ok(p.global_position.distance_to(_pt("dungeon_return")) < 3.0, "retour sur le parvis de la crypte")
