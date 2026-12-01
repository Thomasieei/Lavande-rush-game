extends SceneTree
## Captures réelles de l'étape 4 (combat, créatures, gardien, compétences, interface, dialogues,
## inventaire, boutique, journal, carte, récompenses). Usage :
## xvfb-run godot --path . --rendering-method gl_compatibility --script tools/capture_step4.gd -- <dossier> [noms...]

var out_dir := "/tmp/cap4"
var w
var p
var R
var Q
var only: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _phys(n: int) -> void:
	for i in n:
		await physics_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("SHOT ", name, " ", root.get_node("PerfMonitor").last_sample)

func _want(name: String) -> bool:
	return only.is_empty() or only.has(name)

func _place(pos: Vector3, facing: float, yaw_off := 0.3, pitch := -0.22, zoom := 4.5) -> void:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.5, pos - Vector3.UP * 50, 1)
	var hit = w.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		pos.y = hit.position.y + 0.05
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = facing
	p.reset_physics_interpolation()
	p.camera_rig.yaw = facing + PI + yaw_off
	p.camera_rig.pitch = pitch
	p.camera_rig.zoom = zoom
	var ex: Array[RID] = [p.get_rid()]
	p.camera_rig.attach(p, ex)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	only = args.slice(1)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var saves = root.get_node("SaveService")
	saves.save_dir = "user://cap4_saves/"
	saves.delete_slot(0)
	saves.new_game(0)
	R = root.get_node("RPG")
	Q = root.get_node("Quests")
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _frames(40)
	w = current_scene
	p = w.player
	# Personnage de niveau 5 équipé, deux quêtes en cours (situation de milieu de partie).
	Q.start("q_registration")
	Q.turn_in("q_registration")
	Q.start("q_wolves")
	Q.start("q_herbs")
	R.add_xp(1200)
	R.add_item("weapon_sword", 1)
	R.add_item("weapon_shield_heater", 1)
	R.equip("weapon_sword")
	R.equip("weapon_shield_heater")
	R.add_item("prop_potion_2", 2)
	R.add_item("loot_bone", 3)
	R.add_item("res_herb", 2)
	R.add_coins(140)
	p.fight.refresh_gear()
	await _phys(10)
	if _want("01_hud_bourg"):
		_place(Vector3(14, 0, -44), PI, 0.5, -0.18, 5.0)
		await _frames(30)
		await _shot("01_hud_bourg")
	if _want("02_dialogue_guilde"):
		_place(Vector3(23, 0, -36.5), PI * 0.5, 0.9, -0.15, 3.2)
		await _phys(20)
		root.get_node("EventBus").dialogue_requested.emit("npc_guildmaster")
		await _frames(90)
		await _shot("02_dialogue_guilde")
		w.menus.current.queue_free()
		w.menus._closed()
	if _want("03_combat_loups"):
		_place(Vector3(-52, 0, -182), PI, 0.6, -0.25, 5.5)
		await _phys(60)
		var wolves = w.director.get_children().filter(func(n): return n.get("creature_id") == "wolf")
		if wolves.size() > 0:
			var tw = wolves[0]
			p.facing = atan2(tw.global_position.x - p.global_position.x, tw.global_position.z - p.global_position.z)
			p.global_position = tw.global_position - Vector3(sin(p.facing), 0, cos(p.facing)) * 2.2
			p.reset_physics_interpolation()
			p.camera_rig.yaw = p.facing + PI + 0.7
			await _phys(4)
			p.fight.attack("light")
			await _phys(6)
		await _frames(2)
		await _shot("03_combat_loups")
		await _phys(30)
		p.fight.attack("light")
		await _phys(12)
		p.fight.attack("light")
		await _phys(20)
		await _shot("04_combo_finisher")
	if _want("05_sort_flamme"):
		R.add_xp(900)
		await _phys(5)
		var wolves = w.director.get_children().filter(func(n): return n.get("creature_id") == "wolf" and not n.combatant.dead)
		if wolves.size() > 0:
			var tw = wolves[0]
			p.facing = atan2(tw.global_position.x - p.global_position.x, tw.global_position.z - p.global_position.z)
			p.camera_rig.yaw = p.facing + PI + 0.9
			p.fight.locked = tw.combatant
			p.combat.target = tw.combatant
		p.stats.restore(&"mana", 999.0)
		p.fight.use_skill("fire")
		await _phys(9)
		await _shot("05_sort_flamme")
	if _want("06_inventaire"):
		w.menus.open_inventory()
		await _frames(10)
		await _shot("06_inventaire")
		w.menus.current.close()
	if _want("07_boutique"):
		w.menus.open_shop("shop_smith")
		await _frames(10)
		await _shot("07_boutique")
		w.menus.current.queue_free()
		w.menus._closed()
	if _want("08_journal"):
		w.menus.open_journal()
		await _frames(10)
		await _shot("08_journal")
		w.menus.current.queue_free()
		w.menus._closed()
	if _want("09_carte"):
		w.menus.open_map()
		await _frames(10)
		await _shot("09_carte")
		w.menus.current.queue_free()
		w.menus._closed()
	if _want("10_crypte_morts") or _want("11_gardien") or _want("12_gardien_phase2") or _want("13_tresor"):
		await w.request_zone("dungeon", "entrance")
		await _phys(30)
		p.stats.set_modifier(&"capture", {"max_health": 2000})
		p.stats.restore(&"health", 9999)
	if _want("10_crypte_morts"):
		_place(Vector3(30, 0.2, 30), -PI * 0.5, 0.5, -0.2, 5.0)
		await _phys(80)
		p.fight.attack("light")
		await _phys(8)
		await _shot("10_crypte_morts")
		await _phys(60)
	if _want("11_gardien"):
		_place(Vector3(5, -1.6, 50), 0.0, 0.35, -0.12, 6.5)
		await _phys(50)
		var boss = null
		for n in w.director.get_children():
			if n.get("creature_id") == "crypt_guardian":
				boss = n
		if boss:
			boss.combat.target = p.combatant
			boss.combat.start_attack("bs_slam")
			await _phys(14)
		await _shot("11_gardien")
		if boss:
			await _phys(40)
			boss.stats.restore(&"health", -boss.stats.max_of(&"health") * 0.55)
			boss._check_phase(null, "hit")
			await _phys(30)
			boss._cooldown = 0.0
			boss.combat.start_attack("bs_shockwave")
			await _phys(12)
			await _shot("12_gardien_phase2")
			await _phys(60)
			var h = load("res://game/combat/hit_info.gd").new()
			h.attacker = p.combatant
			h.damage = 99999.0
			h.direction = Vector3(0, 0, 1)
			boss.combatant.invulnerable_until = -100.0
			boss.combatant.receive(h)
			await _phys(40)
	if _want("13_tresor"):
		var loot = get_nodes_in_group(&"loot")
		for l in loot:
			l.collect()
		_place(Vector3(5, -1.6, 81.5), 0.0, 0.6, -0.2, 3.6)
		await _phys(20)
		var chest = w.population.get_node_or_null("TreasureChest")
		if chest:
			chest.interact(p)
		await _phys(25)
		await _shot("13_tresor")
	quit(0)
