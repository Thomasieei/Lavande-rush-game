extends SceneTree
## Tests des règles RPG et de la sécurité des données (étape 4), dans la vraie scène de jeu :
## progression, inventaire, équipement, consommables, commerce, quêtes, attribution unique des
## récompenses, absence de duplication, sauvegarde pendant une quête, reprise après
## interruption, mort et réapparition, coffre du gardien rouvert sans duplication, combat
## (fenêtres d'impact, esquive, parade, garde, compétences). Valeurs mesurées imprimées.
## Usage : godot --headless --fixed-fps 30 --path . --script tools/test_rpg.gd

var failures: PackedStringArray = []
var checks := 0
var w
var p
var R
var Q
var saves
var EB

func _initialize() -> void:
	call_deferred("_run")

func _ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures.append(label)
		printerr("FAIL: ", label)

func _phys(n: int) -> void:
	for i in n:
		await physics_frame

func _boot() -> void:
	change_scene_to_file("res://scenes/world/world_root.tscn")
	await _phys(40)
	w = current_scene
	p = w.player

func _run() -> void:
	saves = root.get_node("SaveService")
	R = root.get_node("RPG")
	Q = root.get_node("Quests")
	EB = root.get_node("EventBus")
	saves.save_dir = "user://test_rpg_saves/"
	saves.delete_slot(0)
	saves.new_game(0)
	await _boot()
	await _test_npcs_reachable()
	await _test_start_state()
	await _test_inventory_and_equipment()
	await _test_trade()
	await _test_quests_and_rewards()
	await _test_combat_rules()
	await _test_death_respawn()
	await _test_save_resume()
	await _test_boss_chest()
	saves.close_game()
	saves.delete_slot(0)
	print("RPG TESTS %d/%d" % [checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)

## Chaque PNJ (quêtes, commerce) est atteignable à pied depuis le départ du joueur.
func _test_npcs_reachable() -> void:
	var map: RID = p.get_world_3d().navigation_map
	for i in 900:
		if NavigationServer3D.map_get_closest_point(map, p.global_position).distance_to(p.global_position) < 1.5:
			break
		OS.delay_msec(2)
		await physics_frame
	var start := NavigationServer3D.map_get_closest_point(map, p.global_position)
	for id in w.population.npcs:
		var npc = w.population.npcs[id]
		var path := NavigationServer3D.map_get_path(map, start, NavigationServer3D.map_get_closest_point(map, npc.global_position), true)
		var gap: float = path[path.size() - 1].distance_to(npc.global_position) if path.size() > 0 else INF
		_ok(gap < 1.6, "PNJ %s atteignable à pied (%.2f m)" % [id, gap])

func _test_start_state() -> void:
	_ok(R.level() == 1 and R.xp() == 0 and R.coins() == 0, "départ : habitant ordinaire (niveau 1, 0 XP, 0 pièce)")
	_ok(R.items().is_empty() and R.equipped("weapon").is_empty(), "départ : ni objet ni arme")
	_ok(p.combat.attack_prefix == "un", "départ : combat à mains nues")
	var exceptional := 0
	for sk in root.get_node("GameData").ids(&"skills"):
		if R.skill_unlocked(sk):
			exceptional += 1
	_ok(exceptional == 0, "aucune compétence au niveau 1")
	R.add_xp(20000)
	var gd = root.get_node("GameData")
	var given := []
	for sk in gd.ids(&"skills"):
		if R.skill_unlocked(sk) and str(gd.get_entry(&"skills", sk).get("kind")) == "exceptional":
			given.append(sk)
	_ok(given.is_empty(), "pouvoirs exceptionnels jamais distribués, même au niveau maximal")
	_ok(R.level() == int(R.progression.max_level), "plafond de niveau respecté (%d)" % R.level())
	print("  niveau max atteint : ", R.level(), " santé max ", p.stats.max_of(&"health"))
	# Retour au niveau 1 pour la suite (sauvegarde fraîche).
	saves.delete_slot(0)
	saves.new_game(0)
	await _boot()
	_ok(R.level() == 1, "nouvelle partie : progression remise à zéro")

func _test_inventory_and_equipment() -> void:
	_ok(not R.add_item("prop_anvil", 1), "objet de décor non obtenable")
	_ok(not R.add_item("weapon_bow_wooden", 1), "arme future (arc) non obtenable")
	_ok(not R.add_item("unknown_item", 1), "objet inconnu refusé")
	_ok(R.add_item("weapon_sword", 1) and R.count("weapon_sword") == 1, "ajout d'une épée")
	_ok(R.equip("weapon_sword") and R.equipped("weapon") == "weapon_sword", "épée équipée")
	await _phys(2)
	_ok(p.combat.attack_prefix == "pl" and is_equal_approx(p.combat.weapon_damage, 15.0), "caractéristiques de l'arme appliquées au combat")
	_ok(p.visual.held.has(&"hand_r"), "arme visible dans la main droite")
	_ok(R.add_item("weapon_shield_round", 1) and R.equip("weapon_shield_round") and p.visual.held.has(&"hand_l"), "bouclier visible dans la main gauche")
	_ok(R.add_item("weapon_claymore", 1) and R.equip("weapon_claymore") and R.equipped("offhand").is_empty(), "arme à deux mains : main gauche libérée")
	R.equip("weapon_sword")
	_ok(not R.equip("prop_potion_1"), "consommable non équipable")
	_ok(not R.equip("weapon_axe"), "objet non possédé non équipable")
	# Consommable : refusé si inutile, consommé sinon.
	R.add_item("prop_potion_1", 2)
	_ok(not R.use_item("prop_potion_1", p.stats) and R.count("prop_potion_1") == 2, "potion refusée à santé pleine (rien de perdu)")
	p.stats.restore(&"health", -60.0)
	var before: float = p.stats.current[&"health"]
	_ok(R.use_item("prop_potion_1", p.stats) and R.count("prop_potion_1") == 1 and p.stats.current[&"health"] > before, "potion : +santé, une seule consommée")
	# Retirer un objet équipé le déséquipe.
	R.add_item("ring_guardian", 1)
	R.equip("ring_guardian")
	var hp_max: float = p.stats.max_of(&"health")
	R.remove_item("ring_guardian", 1)
	await _phys(2)
	_ok(R.equipped("accessory").is_empty() and p.stats.max_of(&"health") < hp_max, "objet retiré : déséquipé, bonus retiré")
	# Capacité de l'inventaire.
	var n := 0
	while R.add_item("loot_skull", 99):
		n += 1
		if n > 100:
			break
	_ok(R.free_slots() >= 0 and not R.can_add("weapon_dagger", 1), "inventaire plein : aucun ajout au-delà de %d emplacements" % int(R.progression.inventory_slots))
	R.remove_item("loot_skull", R.count("loot_skull"))
	_ok(R.free_slots() > 30, "place libérée")

func _test_trade() -> void:
	R.add_coins(100)
	var c0: int = R.coins()
	var r1: String = R.buy("shop_smith", "weapon_dagger", 2)
	_ok(r1 == "ok" and R.coins() == c0 - 22 and R.count("weapon_dagger") == 1, "achat : 22 pièces débitées, dague reçue")
	_ok(R.stock_left("shop_smith", "weapon_dagger", 2) == 1, "stock du marchand diminué")
	R.buy("shop_smith", "weapon_dagger", 2)
	_ok(R.buy("shop_smith", "weapon_dagger", 2) == "out_of_stock", "rupture de stock respectée")
	var c1: int = R.coins()
	_ok(R.buy("shop_smith", "weapon_claymore", 1) == "no_coins" and R.coins() == c1, "achat refusé sans assez de pièces, rien débité")
	var c2: int = R.coins()
	_ok(R.sell("weapon_dagger") == "ok" and R.coins() == c2 + R.sell_price("weapon_dagger"), "vente : prix de rachat crédité (%d)" % R.sell_price("weapon_dagger"))
	_ok(R.sell_price("weapon_dagger") < R.buy_price("weapon_dagger"), "rachat inférieur au prix d'achat (pas de boucle d'enrichissement)")
	R.add_item("prop_key_metal", 1)
	_ok(R.sell("prop_key_metal") == "quest_item" and R.count("prop_key_metal") == 1, "objet de quête invendable")
	_ok(R.sell("weapon_sword") == "equipped" and R.count("weapon_sword") == 1, "dernier exemplaire équipé invendable")
	_ok(R.sell("weapon_sword_golden") == "invalid", "vente d'un objet non possédé refusée")
	# Achat avec inventaire plein : rien ne change.
	while R.add_item("loot_bone", 99):
		pass
	var c3: int = R.coins()
	var r_full: String = R.buy("shop_healer", "prop_scroll_2", 1)
	_ok((r_full == "inventory_full" or r_full == "no_coins") and R.coins() == c3, "achat refusé inventaire plein, pièces intactes")
	R.remove_item("loot_bone", R.count("loot_bone"))

func _test_quests_and_rewards() -> void:
	_ok(Q.state("q_wolves") == "locked", "quête des loups verrouillée avant l'inscription")
	_ok(Q.start("q_registration") and Q.state("q_registration") == "ready", "inscription : prête dès la discussion")
	var coins: int = R.coins()
	_ok(Q.turn_in("q_registration") and Q.state("q_registration") == "done", "inscription rendue")
	_ok(R.count("prop_sword_bronze") == 1 and R.coins() == coins + 15, "récompense d'inscription reçue")
	_ok(not Q.turn_in("q_registration") and R.count("prop_sword_bronze") == 1, "récompense jamais donnée deux fois")
	_ok(not R.grant_reward("quest:q_registration", {"coins": 999}) and R.coins() == coins + 15, "registre : même ID de récompense refusé")
	# Récolte : objets possédés comptés, consommés à la remise.
	R.add_item("res_herb", 2)
	_ok(Q.start("q_herbs") and Q.progress("q_herbs", "herbs") == 2, "objets déjà possédés comptés au démarrage")
	_ok(not Q.turn_in("q_herbs"), "remise impossible tant que l'objectif manque")
	R.add_item("res_herb", 3)
	_ok(Q.state("q_herbs") == "ready", "quête prête après la cueillette")
	R.remove_item("res_herb", 4)
	_ok(Q.state("q_herbs") != "done" and not Q.turn_in("q_herbs"), "objets vendus/jetés avant remise : remise refusée")
	R.add_item("res_herb", 4)
	var pots: int = R.count("prop_potion_1")
	_ok(Q.turn_in("q_herbs") and R.count("res_herb") == 1 and R.count("prop_potion_1") == pots + 3, "remise : 4 herbes prises, 3 potions données")
	# Quête de chasse : progression par événements de combat.
	Q.start("q_wolves")
	for i in 4:
		EB.actor_killed.emit(null, p.combatant, "wolf")
	_ok(Q.state("q_wolves") == "ready", "loups vaincus comptés (4/4)")
	EB.actor_killed.emit(null, null, "wolf")
	_ok(Q.progress("q_wolves", "wolves") == 4, "victoires d'autrui ignorées")

func _test_combat_rules() -> void:
	# Mannequin : garde corrompu immobile face au joueur.
	var pos: Vector3 = p.global_position + Vector3(0, 0, 2.2)
	var g = w.director.spawn_creature("corrupted_guard", pos, 77)
	g.brain.set_physics_process(false)
	g.facing = PI
	p.facing = 0.0
	R.equip("weapon_sword")
	await _phys(5)
	var hp0: float = g.combatant.health()
	p.combat.target = g.combatant
	p.combat.start_attack("pl_light_1")
	# Pas d'impact avant la fenêtre de frappe du clip.
	await _phys(3)
	_ok(is_equal_approx(g.combatant.health(), hp0), "pas de dégât avant la fenêtre d'impact (0,1 s)")
	await _phys(10)
	var dmg: float = hp0 - g.combatant.health()
	_ok(dmg > 0.0, "impact pendant la fenêtre du clip (%.1f dégâts)" % dmg)
	await _phys(40)
	# Hors de portée : aucun dégât à distance.
	g.global_position = p.global_position + Vector3(0, 0, 4.5)
	await _phys(3)
	var hp1: float = g.combatant.health()
	p.combat.start_attack("pl_light_1")
	await _phys(30)
	_ok(is_equal_approx(g.combatant.health(), hp1), "aucun dégât hors portée (4,5 m)")
	# Dans le dos : hors de l'arc.
	g.global_position = p.global_position + Vector3(0, 0, -1.6)
	await _phys(3)
	p.facing = 0.0
	p.combat.target = null
	p.combat.start_attack("pl_light_1")
	await _phys(30)
	_ok(is_equal_approx(g.combatant.health(), hp1), "aucun dégât derrière soi (arc de frappe)")
	# Esquive : invulnérable pendant la fenêtre de la roulade.
	g.global_position = p.global_position + Vector3(0, 0, 1.6)
	g.facing = PI
	await _phys(3)
	p.stats.restore(&"stamina", 999)
	p.intent.dodge = true
	await _phys(4)
	var h = _hit(g.combatant, 20.0)
	_ok(p.combatant.receive(h) == "iframe", "esquive : coup évité pendant la roulade")
	await _phys(40)
	_ok(p.combatant.receive(_hit(g.combatant, 5.0)) in ["hit", "stagger"], "après la roulade : de nouveau vulnérable")
	await _phys(30)
	# Garde : dégâts réduits, endurance consommée ; parade dans la fenêtre.
	p.stats.restore(&"stamina", 999)
	p.combat.set_block(true)
	await _phys(12)
	var st0: float = p.stats.current[&"stamina"]
	var hpb: float = p.stats.current[&"health"]
	var hb = _hit(g.combatant, 20.0)
	hb.direction = Vector3(0, 0, -1)
	_ok(p.combatant.receive(hb) == "blocked" and p.stats.current[&"stamina"] < st0 and hpb - p.stats.current[&"health"] < 20.0, "garde : dégâts réduits, endurance consommée")
	p.combat.set_block(false)
	await _phys(2)
	p.combat.set_block(true)
	await _phys(2)
	var hp_ = _hit(g.combatant, 20.0)
	hp_.direction = Vector3(0, 0, -1)
	_ok(p.combatant.receive(hp_) == "parried", "parade : coup paré dans les 0,2 s de la garde")
	_ok(p.combat.clock_counter_open(), "parade : fenêtre de riposte ouverte")
	p.combat.set_block(false)
	await _phys(2)
	_ok(p.fight.cooldown_left("fire") == 0.0, "compétence : pas de recharge au départ")
	_ok(not p.fight.use_skill("fire"), "compétence verrouillée au niveau %d refusée" % R.level())
	R.add_xp(2600)
	await _phys(3)
	p.stats.restore(&"mana", 999)
	var m0: float = p.stats.current[&"mana"]
	_ok(p.fight.use_skill("fire"), "Flamme lancée une fois débloquée (niveau %d)" % R.level())
	_ok(p.stats.current[&"mana"] < m0 and p.fight.cooldown_left("fire") > 0.0, "Flamme : mana dépensé, recharge active")
	_ok(not p.fight.use_skill("fire"), "Flamme refusée pendant la recharge")
	await _phys(40)
	g.queue_free()
	await _phys(2)

func _hit(att, dmg: float):
	var h = load("res://game/combat/hit_info.gd").new()
	h.attacker = att
	h.damage = dmg
	h.poise = 5.0
	h.reaction = "light"
	h.direction = Vector3(0, 0, -1)
	return h

func _test_death_respawn() -> void:
	R.add_coins(500 - R.coins())
	var items_before: Dictionary = R.items().duplicate()
	var killer = _hit(null, 99999.0)
	p.combatant.invulnerable_until = -100.0
	p.combatant.dodge_since = -100.0
	p.combatant.receive(killer)
	_ok(p.combatant.dead and p.mode == p.Mode.DEAD, "mort : joueur à terre")
	await _phys(150)
	_ok(not p.combatant.dead and p.stats.ratio(&"health") > 0.99, "réapparition en pleine santé")
	_ok(R.coins() == 450, "conséquence : 10 %% des pièces perdues (%d)" % R.coins())
	_ok(R.items() == items_before, "aucun objet perdu à la mort")
	_ok(p.global_position.distance_to(w.spawn_point("player_start").global_position) < 3.0, "réapparition au point sûr du bourg")

func _test_save_resume() -> void:
	Q.start("q_explore")
	Q.reached("rest_stone_circle")
	var prog: int = Q.progress("q_explore", "stones")
	var lvl: int = R.level()
	var inv: Dictionary = R.items().duplicate()
	var coins: int = R.coins()
	saves.save_current()
	# Interruption : progression non sauvegardée après l'écriture, puis rechargement brutal.
	R.add_coins(1000)
	R.add_item("loot_crystal", 1)
	saves.close_game()
	_ok(saves.load_game(0) == 0, "reprise : sauvegarde relue")
	await _boot()
	_ok(Q.state("q_explore") == "active" and Q.progress("q_explore", "stones") == prog, "quête en cours conservée (objectif 1/3)")
	_ok(R.level() == lvl and R.coins() == coins and R.items() == inv, "après interruption : état de la dernière sauvegarde, sans duplication")
	_ok(R.equipped("weapon") == "weapon_sword" and p.visual.held.has(&"hand_r"), "équipement restauré et visible")
	_ok(Q.state("q_registration") == "done" and R.reward_claimed("quest:q_registration"), "quêtes et registre des récompenses restaurés")

func _test_boss_chest() -> void:
	R.set_flag("crypt_guardian_defeated")
	var ok_boss: bool = R.grant_reward("boss:crypt_guardian", {"items": {"relic_guardian_crown": 1, "prop_key_gold": 1}})
	_ok(ok_boss and R.count("prop_key_gold") == 1, "butin du gardien : clé et couronne")
	_ok(not R.grant_reward("boss:crypt_guardian", {"items": {"relic_guardian_crown": 1, "prop_key_gold": 1}}) and R.count("relic_guardian_crown") == 1, "butin du gardien unique")
	await w.request_zone("dungeon", "entrance")
	await _phys(30)
	var chest = w.population.get_node_or_null("TreasureChest")
	_ok(chest != null, "coffre du trésor présent dans la crypte")
	if chest == null:
		return
	_ok(chest.status() == "ready", "coffre ouvrable (gardien vaincu, clé en main)")
	chest.interact(p)
	await _phys(5)
	_ok(R.count("weapon_sword_golden") == 1 and R.count("ring_guardian") == 1 and R.count("prop_key_gold") == 0, "trésor reçu, clé consommée")
	chest.interact(p)
	chest.interact(p)
	await _phys(5)
	_ok(R.count("weapon_sword_golden") == 1 and chest.status() == "empty", "coffre rouvert : vide, aucune duplication")
	saves.save_current()
	saves.close_game()
	saves.load_game(0)
	await _boot()
	await _phys(10)
	var chest2 = w.population.get_node_or_null("TreasureChest")
	if chest2:
		chest2.interact(p)
	await _phys(5)
	_ok(R.count("weapon_sword_golden") == 1, "après rechargement : coffre toujours vide (%d lame)" % R.count("weapon_sword_golden"))
	var guardians = w.director.get_children().filter(func(n): return n.get("creature_id") == "crypt_guardian")
	_ok(guardians.is_empty(), "gardien vaincu : jamais recréé")
