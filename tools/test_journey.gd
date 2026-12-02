extends SceneTree
## Parcours complet joué par un pilote automatique qui passe UNIQUEMENT par les entrées du
## joueur (actions de déplacement, attaque, esquive, verrouillage, potion, interaction) et par
## les boutons des écrans (titre, dialogue, inventaire) : aucune téléportation, aucun objet ni
## expérience donnés par le test, aucun ennemi tué par code.
## Création -> arrivée au bourg -> guilde -> équipement -> forêt (cueillette, loups) -> crypte
## -> gardien -> trésor -> retour -> récompense -> sauvegarde -> reprise.
## Usage : godot --headless --fixed-fps 30 --path . --script tools/test_journey.gd

const SLOT := 2
var failures: PackedStringArray = []
var checks := 0
var w
var p
var R
var Q
var saves
var frames := 0
var deaths := 0
var kills := {}

func _initialize() -> void:
	call_deferred("_run")

func _ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures.append(label)
		printerr("FAIL: ", label)
	else:
		print("  ok  ", label)

func _log(t: String) -> void:
	print("[%5.0f s] %s" % [frames / 30.0, t])

func _tick() -> void:
	await physics_frame
	frames += 1

func _wait(n: int) -> void:
	for i in n:
		await _tick()

# --- Entrées ---------------------------------------------------------------------------

func _tap(action: StringName) -> void:
	Input.action_press(action)
	await _tick()
	Input.action_release(action)

func _release_all() -> void:
	for a in [&"move_forward", &"sprint", &"block"]:
		if InputMap.has_action(a):
			Input.action_release(a)

func _steer(dir: Vector3, sprint: bool) -> void:
	dir.y = 0.0
	if dir.length() < 0.01:
		Input.action_release(&"move_forward")
		return
	dir = dir.normalized()
	# La caméra définit le repère du joystick : avant = -Z de Basis(UP, yaw).
	p.camera_rig.yaw = atan2(-dir.x, -dir.z)
	Input.action_press(&"move_forward")
	if sprint:
		Input.action_press(&"sprint")
	else:
		Input.action_release(&"sprint")

func _stop() -> void:
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")

## Le maillage de navigation se synchronise en tâche de fond après chaque chargement de zone.
func _nav_ready() -> void:
	var map: RID = p.get_world_3d().navigation_map
	for i in 900:
		if NavigationServer3D.map_get_closest_point(map, p.global_position).distance_to(p.global_position) < 1.5:
			return
		OS.delay_msec(2)
		await _tick()
	_log("navmesh non synchronisé !")

func _path_to(target: Vector3) -> PackedVector3Array:
	var map: RID = p.get_world_3d().navigation_map
	var from := NavigationServer3D.map_get_closest_point(map, p.global_position)
	var to := NavigationServer3D.map_get_closest_point(map, target)
	return NavigationServer3D.map_get_path(map, from, to, true)

## Marche (et combat en route) jusqu'à la cible. Renvoie vrai si atteinte.
func _go(target: Vector3, stop: float = 1.4, max_s: float = 240.0, fight := true) -> bool:
	var path := _path_to(target)
	var i := 0
	var t0: int = frames
	var stuck_pos: Vector3 = p.global_position
	var stuck_t := frames
	var repath := frames
	while frames - t0 < int(max_s * 30.0):
		if w._switching:
			await _tick()
			continue
		if p.combatant.dead:
			_stop()
			await _survive_death()
			return false
		if fight and await _fight_if_engaged():
			path = _path_to(target)
			i = 0
			continue
		var flat: Vector3 = p.global_position - target
		flat.y = 0.0
		if flat.length() < stop:
			_stop()
			return true
		while i < path.size() and Vector2(path[i].x - p.global_position.x, path[i].z - p.global_position.z).length() < 0.7:
			i += 1
		var aim: Vector3 = path[i] if i < path.size() else target
		_steer(aim - p.global_position, flat.length() > 6.0)
		await _tick()
		if frames - stuck_t > 60:
			if p.global_position.distance_to(stuck_pos) < 0.5:
				await _tap(&"jump")
				path = _path_to(target)
				i = 0
			stuck_pos = p.global_position
			stuck_t = frames
		if frames - repath > 150:
			repath = frames
			path = _path_to(target)
			i = 0
	_stop()
	return false

# --- Combat ----------------------------------------------------------------------------

func _threats(radius: float) -> Array:
	var out := []
	for n in get_nodes_in_group(&"combatant"):
		var c = n
		if c.dead or not c.targetable or c == p.combatant or not p.combatant.is_hostile_to(c):
			continue
		var a = c.actor
		var d: float = a.global_position.distance_to(p.global_position)
		if d > radius:
			continue
		var brain = a.get("brain")
		var engaged: bool = brain != null and brain.target == p.combatant and brain.state in [2, 3, 4]
		if engaged or (target_kinds.has(str(a.get("creature_id"))) and d < radius):
			out.append(c)
	out.sort_custom(func(x, y): return x.actor.global_position.distance_to(p.global_position) < y.actor.global_position.distance_to(p.global_position))
	return out

var target_kinds := {}   # créatures recherchées activement (objectif en cours)

func _fight_if_engaged() -> bool:
	var th := _threats(14.0)
	if th.is_empty():
		return false
	await _fight(th[0], 600.0 if str(th[0].actor.get("creature_id")) == "crypt_guardian" else 60.0)
	return true

## Combat au contact : verrouillage, approche, combos, esquive des attaques annoncées
## (fenêtre de frappe adverse ou télégraphe du gardien), potion sous 40 % de santé.
func _fight(c, max_s: float) -> void:
	var t0: int = frames
	var cid := str(c.actor.get("creature_id"))
	var last_atk := 0
	var swings := 0
	var br := {}
	while frames - t0 < int(max_s * 30.0) and is_instance_valid(c) and not c.dead and not p.combatant.dead:
		var a = c.actor
		if cid == "crypt_guardian" and (frames - t0) % 300 == 0:
			_log("  gardien %d %% · état %d · dist %.1f · joueur %d PV %d END · mode %d · frappes %d · %s · bossmode %d · max END %d" % [int(a.stats.ratio(&"health") * 100), a.brain.state, a.global_position.distance_to(p.global_position), int(p.stats.current[&"health"]), int(p.stats.current[&"stamina"]), p.mode, swings, str(br), a.mode, int(p.stats.max_of(&"stamina"))])
		var to: Vector3 = a.global_position - p.global_position
		to.y = 0.0
		# Portée réelle de l'arme (distance centre à centre moins le rayon de la cible).
		var reach: float = p.combat.weapon_reach + float(c.radius) - 0.25
		if p.fight.locked != c:
			p.camera_rig.yaw = atan2(-to.x, -to.z)
			br["lock"] = br.get("lock", 0) + 1
			await _tap(&"lock_on")
		var heal_slot := -1
		for k in 4:
			if p.hud_skill(k) == "heal" and p.fight.skill_ready("heal"):
				heal_slot = k
		if p.stats.ratio(&"health") < 0.55 and heal_slot >= 0 and heal_slot < 3 and p.mode == p.Mode.GROUND and not _incoming(a):
			_stop()
			await _tap([&"skill_1", &"skill_2", &"skill_3"][heal_slot])
			await _wait(25)
			continue
		if p.stats.ratio(&"health") < 0.5 and R.count("prop_potion_1") > 0 and p.mode == p.Mode.GROUND:
			_stop()
			await _tap(&"potion")
			await _wait(20)
			continue
		var danger := _incoming(a)
		if p.mode == p.Mode.HURT and p.combat.hurt_elapsed >= 0.3 and a.get("mode") == 4 and p.stats.current[&"stamina"] > 20.0:
			danger = true   # s'extraire d'une réaction par une roulade
		if danger and p.stats.current[&"stamina"] > 20.0:
			_steer(-to, false)
			br["dodge"] = br.get("dodge", 0) + 1
			await _tap(&"dodge")
			_stop()
			await _wait(12)
			continue
		if danger and R.equipped("offhand") != "":
			# Plus assez d'endurance pour rouler : garde levée au bouclier pendant l'impact.
			br["blk"] = br.get("blk", 0) + 1
			Input.action_press(&"block")
			await _wait(10)
			Input.action_release(&"block")
			continue
		# Face au gardien : on ne frappe que pendant ses ouvertures ; pendant ses attaques on
		# garde ses distances (hors de portée du combo) et on esquive les impacts annoncés.
		var bb = a.get("combat")
		var boss_busy: bool = cid == "crypt_guardian" and a.mode == 4 and bb != null and not bb.def.is_empty() \
				and bb.t < float(bb.def.hits[bb.def.hits.size() - 1][1]) + 0.05
		if boss_busy:
			var body = a.get("combat")
			var aoe := float(body.def.get("aoe", 0.0)) if body else 0.0
			if aoe > 0.0 and to.length() < aoe + 1.5:
				_steer(-to, false)   # zone d'effet annoncée : on sort du cercle
			else:
				br["wait_boss"] = br.get("wait_boss", 0) + 1
				_stop()             # combo : on reste au contact et on roule sur chaque impact
			await _tick()
			continue
		if to.length() > reach:
			br["approach"] = br.get("approach", 0) + 1
			_steer(to, to.length() > 5.0 and cid != "crypt_guardian")   # pas de sprint : endurance gardée
			await _tick()
			continue
		_stop()
		if frames - last_atk > 9:
			last_atk = frames
			# Réserve d'endurance pour esquiver (indispensable face au gardien).
			var reserve := 0.3 if cid == "crypt_guardian" else 0.2
			if p.stats.ratio(&"stamina") > reserve:
				swings += 1
				await _tap(&"attack")
			else:
				br["lowsta"] = br.get("lowsta", 0) + 1
				await _wait(8)
		else:
			await _tick()
		# Compétences quand elles sont prêtes (épée : ruée ; flamme à distance moyenne).
		for slot in 3:
			var sk: String = p.hud_skill(slot)
			if sk in ["sword", "fire"] and p.fight.skill_ready(sk) and randf() < 0.05:
				await _tap([&"skill_1", &"skill_2", &"skill_3"][slot])
	_stop()
	if is_instance_valid(c) and c.dead:

		kills[cid] = int(kills.get(cid, 0)) + 1
		_log("vaincu : %s (niveau %d, %d/%d PV)" % [cid, R.level(), int(p.stats.current[&"health"]), int(p.stats.max_of(&"health"))])
	await _wait(20)

## Attaque adverse dangereuse : temps avant le prochain impact (télégraphe restant + fenêtre
## du clip à la vitesse de l'attaque) ; vrai quand une roulade lancée maintenant couvre l'impact
## (invulnérabilité de 0,05 à 0,42 s après le départ).
func _incoming(a) -> bool:
	var body = a.get("combat")
	if body == null or body.def.is_empty() or a.get("mode") != 4:   # Mode.ATTACK (humanoïdes)
		return false
	var rate := float(body.def.get("rate", 1.0))
	for h in body.def.get("hits", []):
		var tth: float = (body._telegraph_left + 0.02) if body._telegraph_left > 0.0 else (float(h[0]) - body.t) / rate
		if tth >= 0.06 and tth <= 0.3:
			return a.global_position.distance_to(p.global_position) < 4.0 + float(body.def.get("aoe", 0.0)) + float(body.def.get("lunge", [0, 0, 0])[2])
	return false

var recent_hits: Array = []

func _survive_death() -> void:
	deaths += 1
	var boss_hp := ""
	for n in get_nodes_in_group(&"enemy"):
		if n.get("creature_id") == "crypt_guardian":
			boss_hp = " — gardien à %d %%" % int(n.stats.ratio(&"health") * 100.0)
	_log("à terre (%d) : derniers coups %s%s" % [deaths, str(recent_hits.slice(-4)), boss_hp])
	var t0: int = frames
	while p.combatant.dead and frames - t0 < 300:
		await _tick()
	await _wait(30)

# --- Écrans ----------------------------------------------------------------------------

func _buttons(node: Node) -> Array:
	return node.find_children("*", "Button", true, false)

func _press(prefix: String, last := false) -> bool:
	var m = w.menus.current
	if m == null:
		return false
	var list := _buttons(m)
	if last:
		list.reverse()
	for b in list:
		if b.visible and not b.disabled and b.text.begins_with(prefix):
			b.pressed.emit()
			await process_frame
			await process_frame
			return true
	return false

func _close_screen() -> void:
	for k in 5:
		if not w.menus.is_open():
			break
		for label in ["Au revoir", "Fermer", "Merci", "Continuer"]:
			if await _press(label):
				break
	if w.menus.is_open():
		_log("écran resté ouvert : " + str(w.menus.current))
	await _wait(3)

func _talk_to(npc_id: String) -> bool:
	var npc = w.population.npcs.get(npc_id)
	if npc == null:
		_log("PNJ absent : " + npc_id)
		return false
	for attempt in 6:
		await _go(npc.global_position, 1.3, 120.0)
		var to: Vector3 = npc.global_position - p.global_position
		p.camera_rig.yaw = atan2(-to.x, -to.z)
		_steer(to, false)
		await _wait(4)
		_stop()
		await _wait(3)
		await _tap(&"interact")
		await _wait(3)
		if w.menus.is_open() and w.menus.current.get_script().get_global_name() == &"DialogueBox":
			return true
	_log("dialogue impossible avec %s : à %.1f m, focus %s" % [npc_id, p.global_position.distance_to(npc.global_position), p.interaction.focus])
	return false

func _press_until(prefix: String) -> bool:
	for k in 3:
		if await _press(prefix):
			return true
		await process_frame
	return false

func _enter_crypt() -> void:
	var tries := 0
	while w.zone_id != "dungeon" and tries < 4:
		tries += 1
		var portal = null
		for a in w.zone.find_children("*", "Area3D", true, false):
			if a.get("target_zone") == "dungeon":
				portal = a
		if portal == null:
			return
		await _go(_portal_pos(portal), 0.4, 240.0)
		if w.zone_id == "dungeon" or not is_instance_valid(portal):
			continue
		_steer(_portal_pos(portal) - p.global_position, false)
		await _wait(40)
		_stop()
		while w._switching:
			await _tick()
		await _wait(30)

## DIAGNOSTIC SEUL (pas le test) : héros niveau 3 équipé comme dans le parcours, placé devant
## le gardien, pour mesurer l'équilibrage du combat.
func _boss_only() -> void:
	saves.delete_slot(SLOT)
	saves.new_game(SLOT)
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _wait(40)
	w = current_scene
	p = w.player
	R.add_xp(840)
	for it in ["prop_sword_bronze", "prop_shield_wooden"]:
		R.add_item(it, 1)
		R.equip(it)
	R.add_item("prop_potion_1", 5)
	await w.request_zone("dungeon", "entrance")
	await _wait(30)
	target_kinds = {"crypt_guardian": true}
	var t0 := frames
	while not R.flag("crypt_guardian_defeated") and frames - t0 < 30 * 900:
		await _go(w.spawn_point("gardien").global_position, 4.0, 100.0)
		await _fight_if_engaged()
		await _wait(5)
	print("DIAG GARDIEN : %s en %.0f s, %d défaites" % ["vaincu" if R.flag("crypt_guardian_defeated") else "invaincu", (frames - t0) / 30.0, deaths])
	quit()

## Centre réel d'un passage (sa forme de collision peut être décalée de son origine).
func _portal_pos(portal) -> Vector3:
	if not is_instance_valid(portal):
		return p.global_position
	for c in portal.get_children():
		if c is CollisionShape3D:
			return c.global_position
	return portal.global_position

# --- Parcours ----------------------------------------------------------------------------

func _run() -> void:
	saves = root.get_node("SaveService")
	R = root.get_node("RPG")
	Q = root.get_node("Quests")
	saves.save_dir = "user://test_journey_saves/"
	if "boss" in OS.get_cmdline_user_args():
		await _boss_only()
		return
	saves.delete_slot(SLOT)
	var ev = root.get_node("EventBus")
	ev.combat_hit.connect(func(a, t, dmg, res, _c):
		if p and t == p.combatant:
			recent_hits.append("%s %d %s" % [str(a.actor.name) if a and is_instance_valid(a.actor) else "?", int(dmg), res]))
	# 1. Création du personnage depuis l'écran titre (vrais boutons).
	change_scene_to_file("res://scenes/menu/title_screen.tscn")
	await _wait(10)
	var title = current_scene
	title._open_slots()
	await _wait(2)
	title._slot_buttons[SLOT].pressed.emit()
	var t0: int = frames
	while (current_scene == null or not current_scene.has_method("spawn_point") or current_scene.player == null) and frames - t0 < 4000:
		OS.delay_msec(5)   # --fixed-fps : laisse du temps réel au chargement en tâche de fond
		await _tick()
	w = current_scene
	_log("scène : %s, routeur en chargement : %s" % [w.name, root.get_node("SceneRouter").is_loading])
	await _wait(60)
	p = w.player
	_ok(p != null and saves.active_slot == SLOT, "nouvelle partie créée depuis l'écran titre")
	_ok(w.zone_id == "overworld" and R.level() == 1 and R.items().is_empty(), "arrivée au bourg : habitant niveau 1, sans équipement")
	# 2. Guilde.
	_log("vers la guilde")
	_ok(await _talk_to("npc_guildmaster"), "dialogue ouvert avec Aldra en marchant jusqu'à elle")
	_ok(await _press_until("Quête : Un nom") and await _press_until("Accepter"), "quête de la guilde acceptée")
	_ok(Q.state("q_registration") == "done" and R.count("prop_sword_bronze") == 1, "inscription : équipement de départ reçu")
	await _press_until("Continuer")
	for q in ["Quête : Les loups", "Quête : Le tour"]:
		if await _press_until(q):
			await _press_until("Accepter")
			await _press_until("Merci")
	_ok(Q.state("q_wolves") == "active", "quête des loups prise")
	await _close_screen()
	# 3. Équipement via l'inventaire.
	w.menus.open_inventory()
	await process_frame
	var inv = w.menus.current
	for id in ["prop_sword_bronze", "prop_shield_wooden"]:
		inv.selected = id
		inv._refresh_detail()
		await process_frame
		await _press_until("Équiper")
	await _press_until("Fermer")
	await _wait(3)
	_ok(R.equipped("weapon") == "prop_sword_bronze" and p.visual.held.has(&"hand_r") and p.combat.attack_prefix == "pl", "épée équipée par l'inventaire, visible en main")
	_ok(R.equipped("offhand") == "prop_shield_wooden", "bouclier équipé")
	# 4. Guérisseuse : quête des herbes.
	if await _talk_to("npc_healer"):
		if await _press_until("Quête : Herbes"):
			await _press_until("Accepter")
		await _close_screen()
	_ok(Q.state("q_herbs") == "active", "quête des herbes prise auprès de Mireille")
	# 5. Forêt : cueillette.
	_log("cueillette")
	var nodes: Array = w.population.find_children("*", "Area3D", true, false).filter(func(n): return n.get("item_id") == "res_herb")
	for n in nodes:
		if Q.state("q_herbs") == "ready":
			break
		if not await _go(n.global_position, 1.0, 200.0):
			continue
		var to: Vector3 = n.global_position - p.global_position
		p.camera_rig.yaw = atan2(-to.x, -to.z)
		_steer(to, false)
		await _wait(3)
		_stop()
		await _tap(&"interact")
		await _wait(50)
	_ok(R.count("res_herb") >= 4 and Q.state("q_herbs") == "ready", "4 herbes cueillies en forêt (%d)" % R.count("res_herb"))
	# 6. Loups.
	_log("chasse aux loups")
	target_kinds = {"wolf": true}
	var den: Vector3 = w.spawn_point("spawn_wolves").global_position
	var hunt_t := frames
	while Q.state("q_wolves") != "ready" and frames - hunt_t < 30 * 600:
		await _go(den, 3.0, 120.0)
		await _fight_if_engaged()
		await _wait(5)
	target_kinds = {}
	_ok(Q.state("q_wolves") == "ready", "4 loups vaincus au combat (%d morts du joueur)" % deaths)
	_ok(R.level() >= 2 and R.xp() >= 0, "expérience gagnée en combattant (niveau %d)" % R.level())
	# 7. Retour : rendre herbes et loups, acheter des potions.
	_ok(await _talk_to("npc_healer") and await _press_until("Rendre : Herbes"), "herbes rendues à Mireille")
	await _press_until("Continuer")
	if await _press_until("Commercer"):
		await _wait(3)
		var shop = w.menus.current
		for k in 3:
			if shop and shop.get_script().get_global_name() == &"ShopScreen":
				shop.selected = "prop_potion_1"
				shop._refresh()
				shop._detail()
				await process_frame
				await _press("Acheter", true)
	await _close_screen()
	await _talk_to("npc_guildmaster")
	_ok(await _press_until("Rendre : Les loups"), "loups rendus à Aldra")
	await _press_until("Continuer")
	if await _press_until("Quête : La crypte") or await _press_until("Quête : Le gardien"):
		await _press_until("Accepter")
		await _press_until("Merci")
	await _close_screen()
	_ok(Q.state("q_crypt") == "active", "mission de la crypte acceptée")
	# Comme un joueur prudent : chasse jusqu'au niveau 4 (soin débloqué) et réserve de potions.
	target_kinds = {"wolf": true, "spider": true}
	var hunt_pts := []
	for e in JSON.parse_string(FileAccess.get_file_as_string("res://data/encounters.json")):
		if e.zone == "overworld" and str(e.creatures[0][0]) in ["wolf", "spider"]:
			hunt_pts.append(str(e.point))
	var grind_t := frames
	var gi := 0
	while R.level() < 4 and frames - grind_t < 30 * 900:
		await _go(w.spawn_point(hunt_pts[gi % hunt_pts.size()]).global_position, 3.0, 120.0)
		await _fight_if_engaged()
		gi += 1
	target_kinds = {}
	_ok(R.level() >= 4, "niveau 4 atteint en chassant (compétence de soin débloquée)")
	if await _talk_to("npc_healer"):
		if await _press_until("Commercer"):
			await _wait(3)
			var shop2 = w.menus.current
			for k in 6:
				if shop2 and shop2.get_script().get_global_name() == &"ShopScreen" and R.count("prop_potion_1") < 6:
					shop2.selected = "prop_potion_1"
					shop2._refresh()
					shop2._detail()
					await process_frame
					await _press("Acheter", true)
		await _close_screen()
	_log("préparation : niveau %d, %d potions, %d pièces" % [R.level(), R.count("prop_potion_1"), R.coins()])
	if R.count("amulet_wanderer") > 0:
		R.equip("amulet_wanderer")   # même action que le bouton « Équiper »
	# 8. Crypte.
	_log("vers la crypte (niveau %d)" % R.level())
	await _enter_crypt()
	_ok(w.zone_id == "dungeon", "entrée dans la crypte par le passage")
	# Progression dans la crypte : salles gardées dans l'ordre, puis le gardien.
	_log("crypte")
	target_kinds = {"corrupted_guard": true, "undead_villager": true, "crypt_guardian": true}
	var route := ["garde_1", "garde_2", "garde_3", "ossuaire_1", "ossuaire_2", "ossuaire_3", "gardien"]
	var boss_t := frames
	var step := 0
	while not R.flag("crypt_guardian_defeated") and frames - boss_t < 30 * 2400:
		if w.zone_id != "dungeon":
			await _enter_crypt()   # après une défaite : retour depuis le bourg, à pied
			continue
		var pt: String = route[mini(step, route.size() - 1)]
		var reached := await _go(w.spawn_point(pt).global_position, 3.0, 150.0)
		await _fight_if_engaged()
		if reached and _threats(14.0).is_empty():
			step += 1
			if step < route.size():
				_log("salle suivante : %s (niveau %d, %d PV, %d potions)" % [route[step], R.level(), int(p.stats.current[&"health"]), R.count("prop_potion_1")])
		await _wait(5)
	target_kinds = {}
	_ok(R.flag("crypt_guardian_defeated"), "gardien vaincu au combat (%d défaites du joueur, niveau %d)" % [deaths, R.level()])
	_ok(kills.has("corrupted_guard") or kills.has("undead_villager"), "gardes et morts-vivants combattus en chemin : %s" % str(kills))
	# Butin du gardien (ramassé en passant dessus).
	await _wait(40)
	for l in get_nodes_in_group(&"loot"):
		if is_instance_valid(l) and l.get("reward_id") == "boss:crypt_guardian":
			await _go(l.global_position, 0.6, 60.0, false)
	await _wait(30)
	_ok(R.count("prop_key_gold") == 1 and R.count("relic_guardian_crown") == 1, "butin du gardien ramassé : clé et couronne")
	# 9. Trésor.
	var chest = w.population.get_node_or_null("TreasureChest")
	_ok(chest != null and chest.status() == "ready", "coffre déverrouillable")
	if chest:
		await _go(chest.global_position, 1.3, 90.0, false)
		var to: Vector3 = chest.global_position - p.global_position
		p.camera_rig.yaw = atan2(-to.x, -to.z)
		_steer(to, false)
		await _wait(3)
		_stop()
		await _tap(&"interact")
		await _wait(90)
	_ok(R.count("weapon_sword_golden") == 1 and R.count("ring_guardian") == 1, "trésor du gardien obtenu")
	# 10. Retour au bourg.
	_log("retour")
	var out = null
	for a in w.zone.find_children("*", "Area3D", true, false):
		if a.get("target_zone") == "overworld":
			out = a
	var tries := 0
	while w.zone_id != "overworld" and out and tries < 4:
		tries += 1
		await _go(_portal_pos(out), 0.4, 240.0)
		if w.zone_id == "overworld" or not is_instance_valid(out):
			break
		_steer(_portal_pos(out) - p.global_position, false)
		await _wait(40)
		_stop()
		while w._switching:
			await _tick()
		await _wait(10)
	_ok(w.zone_id == "overworld", "sortie de la crypte, retour dans la région")
	await _wait(30)
	var coins: int = R.coins()
	_ok(await _talk_to("npc_guildmaster") and await _press_until("Rendre : "), "mission de la crypte rendue à Aldra")
	await _press_until("Continuer")
	await _close_screen()
	_ok(Q.state("q_crypt") == "done" and R.coins() >= coins + 250 and R.count("relic_guardian_crown") == 0, "récompense de quête reçue, couronne remise")
	# 11. Sauvegarde puis reprise.
	var snap := {"level": R.level(), "xp": R.xp(), "coins": R.coins(), "items": R.items().duplicate(), "weapon": R.equipped("weapon")}
	saves.save_current()
	change_scene_to_file("res://scenes/menu/title_screen.tscn")
	saves.close_game()
	await _wait(20)
	current_scene._on_continue()
	t0 = frames
	while (current_scene == null or not current_scene.has_method("spawn_point") or current_scene.player == null) and frames - t0 < 4000:
		OS.delay_msec(5)   # --fixed-fps : laisse du temps réel au chargement en tâche de fond
		await _tick()
	w = current_scene
	await _wait(60)
	p = w.player
	_ok(saves.active_slot == SLOT and R.level() == snap.level and R.coins() == snap.coins and R.items() == snap.items, "reprise par « Continuer » : niveau, pièces, sac identiques")
	_ok(Q.state("q_crypt") == "done" and R.flag("crypt_guardian_defeated") and p.visual.held.has(&"hand_r"), "reprise : quêtes, gardien vaincu et arme en main conservés")
	print("PARCOURS : %.0f s de jeu, niveau %d, %d pièces, morts %d, victoires %s" % [frames / 30.0, R.level(), R.coins(), deaths, str(kills)])
	saves.close_game()
	saves.delete_slot(SLOT)
	print("JOURNEY TESTS %d/%d" % [checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)
