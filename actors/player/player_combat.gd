class_name PlayerCombat
extends Node
## Commandes de combat du joueur : traduit l'entrée (boutons tactiles, clavier, manette) en
## ordres pour CombatBody ; gère compétences (coût, recharge, déblocage par niveau), verrouillage
## de cible, potion rapide, équipement visible et caractéristiques issues de RPG, mort et
## réapparition. Les règles restent dans CombatBody/Combatant/RPG : ce nœud n'en contient pas.

signal lock_changed(target: Combatant)
signal skill_used(slot: int, skill_id: String)

const SKILL_SLOTS := ["sword", "shield", "fire", "heal"]   # ordre d'affichage
const LOCK_RANGE := 16.0
const QUICK_POTION := "prop_potion_1"

var player: CharacterMotor
var cooldowns: Dictionary = {}     # skill -> fin de recharge (horloge combat)
var locked: Combatant
var _block_held := false
var _respawn_left := -1.0
var in_combat_until := -100.0

func setup(p: CharacterMotor) -> void:
	player = p
	player.combat.hit_landed.connect(_on_hit_landed)
	player.combat.cast_event.connect(_on_cast_event)
	player.combatant.died.connect(_on_died)
	player.combatant.hurt.connect(func(_h, r): if r != "iframe": in_combat_until = Combatant.clock() + 6.0)
	player.combatant.display_name = "Vous"
	EventBus.equipment_changed.connect(func(_s, _i): refresh_gear())
	EventBus.level_up.connect(func(_l): refresh_gear(); player.stats.restore(&"health", 9999.0); player.stats.restore(&"mana", 9999.0))
	refresh_gear()

## Caractéristiques et objets tenus d'après RPG (niveau, équipement, passifs).
func refresh_gear() -> void:
	if not RPG.has_method("stat_modifiers"):
		return
	var mods: Dictionary = RPG.stat_modifiers()
	player.stats.set_modifier(&"progression", mods)
	player.combatant.power = float(mods.get("power", 0.0))
	player.combatant.defense = float(mods.get("defense", 0.0))
	player.combatant.level = RPG.level()
	var w := GameData.get_entry(&"items", RPG.equipped("weapon"))
	var cb: CombatBody = player.combat
	if w.is_empty():
		cb.attack_prefix = "un"
		cb.weapon_damage = 5.0
		cb.weapon_speed = 1.0
		cb.weapon_reach = 1.3
		cb.weapon_stamina = 1.0
		cb.weapon_poise = 0.8
	else:
		var st: Dictionary = w.stats
		cb.attack_prefix = "pl"
		cb.weapon_damage = float(st.damage)
		cb.weapon_speed = float(st.speed)
		cb.weapon_reach = float(st.reach)
		cb.weapon_stamina = float(st.stamina_mult)
		cb.weapon_poise = float(st.poise)
	var sh := GameData.get_entry(&"items", RPG.equipped("offhand"))
	player.combatant.block_ratio = float(sh.get("stats", {}).get("block", 0.3)) if not sh.is_empty() else (0.4 if not w.is_empty() else 0.2)
	player.visual.set_held(&"hand_r", RPG.equipped("weapon"))
	player.visual.set_held(&"hand_l", RPG.equipped("offhand"))
	var dodge := GameData.get_entry(&"skills", "dodge")
	var dodge_on: bool = RPG.skill_unlocked("dodge")
	player.dodge_cost_mult = float(dodge.get("effects", {}).get("dodge_cost_mult", 1.0)) if dodge_on else 1.0
	player.combatant.iframe_bonus = float(dodge.get("effects", {}).get("iframe_bonus", 0.0)) if dodge_on else 0.0

# --- Ordres ----------------------------------------------------------------------------

func attack(kind: String) -> void:
	if player.combatant.dead:
		return
	_acquire_soft_target()
	if player.combat.request_attack(kind):
		in_combat_until = Combatant.clock() + 6.0

func set_block(on: bool) -> void:
	_block_held = on
	if on:
		_acquire_soft_target()
	player.combat.set_block(on)

func cooldown_left(skill_id: String) -> float:
	return maxf(0.0, float(cooldowns.get(skill_id, 0.0)) - Combatant.clock())

func skill_ready(skill_id: String) -> bool:
	if not RPG.skill_unlocked(skill_id) or cooldown_left(skill_id) > 0.0:
		return false
	var cost: Dictionary = GameData.get_entry(&"skills", skill_id).get("cost", {})
	for k in cost:
		if not player.stats.can_spend(StringName(k), float(cost[k])):
			return false
	return true

func use_skill(skill_id: String) -> bool:
	if player.combatant.dead or not skill_ready(skill_id):
		return false
	var e := GameData.get_entry(&"skills", skill_id)
	_acquire_soft_target()
	var ok := false
	match skill_id:
		"sword":
			ok = player.combat.start_attack("sk_sword_dash")
		"shield":
			ok = player.combat.start_attack("sk_shield_bash")
			if ok:
				player.combatant.damage_reduction = float(e.get("reduction", 0.5))
				player.combatant.reduction_until = Combatant.clock() + float(e.get("duration", 4.0))
		"fire":
			ok = player.combat.cast("fire", "spell_shoot", 0.16)
		"heal":
			ok = player.combat.cast("heal", "spell_cast", 0.4)
	if not ok:
		return false
	var cost: Dictionary = e.get("cost", {})
	for k in cost:
		player.stats.spend(StringName(k), float(cost[k]))
	cooldowns[skill_id] = Combatant.clock() + float(e.get("cooldown", 5.0))
	skill_used.emit(SKILL_SLOTS.find(skill_id), skill_id)
	EventBus.objective_event.emit("skill", skill_id, 1)
	return true

func quick_potion() -> bool:
	if player.combatant.dead or player.mode != CharacterMotor.Mode.GROUND:
		return false
	for id in [QUICK_POTION, "prop_mug", "prop_carrot", "res_mushroom"]:
		if RPG.count(id) > 0 and RPG.use_item(id, player.stats):
			player.start_action("consume")
			EventBus.notify.emit("%s utilisée" % GameData.get_entry(&"items", id).name, "item")
			return true
	return false

## Verrouillage : bascule sur la cible la plus proche du centre de l'écran, puis la suivante.
func toggle_lock() -> void:
	if locked and not locked.dead:
		var nxt := _next_lock_candidate(locked)
		locked = nxt
	else:
		locked = _next_lock_candidate(null)
	player.combat.target = locked
	lock_changed.emit(locked)

func _next_lock_candidate(skip: Combatant) -> Combatant:
	var cam: Camera3D = player.camera_rig.camera
	var best: Combatant = null
	var best_score := INF
	for node in player.get_tree().get_nodes_in_group(&"combatant"):
		var c := node as Combatant
		if c == null or c.dead or c == skip or not c.targetable or not player.combatant.is_hostile_to(c):
			continue
		var d: float = c.actor.global_position.distance_to(player.global_position)
		if d > LOCK_RANGE:
			continue
		var to: Vector3 = (c.actor.global_position - cam.global_position).normalized()
		var score := d * 0.15 + (1.0 - (-cam.global_transform.basis.z).dot(to)) * 10.0
		if score < best_score:
			best_score = score
			best = c
	return best

func _acquire_soft_target() -> void:
	if locked and not locked.dead and locked.actor.global_position.distance_to(player.global_position) < LOCK_RANGE:
		player.combat.target = locked
		return
	# Aide à la visée : l'ennemi le plus proche devant (ou dans la direction du joystick).
	var move: Vector3 = player.intent.move
	if move.length() > 0.3:
		player.facing = atan2(move.x, move.z)
	player.combat.target = player.combat.pick_target(4.5, 75.0)

func _physics_process(delta: float) -> void:
	if player == null:
		return
	if locked and (locked.dead or not is_instance_valid(locked.actor) or locked.actor.global_position.distance_to(player.global_position) > LOCK_RANGE * 1.3):
		locked = null
		player.combat.target = null
		lock_changed.emit(null)
	# Caméra : en verrouillage, elle tourne doucement pour garder la cible devant.
	if locked:
		var to: Vector3 = locked.actor.global_position - player.global_position
		var want := atan2(to.x, to.z) + PI
		player.camera_rig.yaw = rotate_toward(player.camera_rig.yaw, want, delta * 3.5)
	# Garde : relâchée si le bouton ne l'est plus (fin d'une attaque pendant l'appui).
	if _block_held and player.mode == CharacterMotor.Mode.GROUND:
		player.combat.set_block(true)
	# Posture de combat : garde levée au repos tant qu'un combat est récent.
	var fighting := Combatant.clock() < in_combat_until and not RPG.equipped("weapon").is_empty()
	player.animator.locomotion[&"idle"] = &"combat_idle" if fighting else &"idle"
	if _respawn_left > 0.0:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_respawn()

# --- Effets ------------------------------------------------------------------------------

func _on_hit_landed(target: Combatant, hit: HitInfo, result: String) -> void:
	in_combat_until = Combatant.clock() + 6.0
	if result in ["hit", "stagger", "killed", "blocked", "guard_break"]:
		Hitstop.request(0.05 if hit.reaction == "light" else 0.09)
		player.camera_rig.shake(0.05 if hit.reaction == "light" else 0.14)

func _on_cast_event(skill_id: String) -> void:
	var e := GameData.get_entry(&"skills", skill_id)
	match skill_id:
		"heal":
			player.stats.restore(&"health", player.stats.max_of(&"health") * float(e.get("heal_ratio", 0.4)))
			VfxLibrary.heal(player)
		"fire":
			var fwd := Vector3(sin(player.facing), 0.0, cos(player.facing))
			var origin: Vector3 = player.global_position + Vector3.UP * 1.35 + fwd * 0.6
			var aim := fwd
			if player.combat.target and is_instance_valid(player.combat.target.actor):
				aim = ((player.combat.target.actor.global_position + Vector3.UP * player.combat.target.height * 0.55) - origin).normalized()
			var dmg := CombatRules.raw_damage(player.combat.weapon_damage * 0.6 + 8.0, player.combatant.power, float(e.get("power", 1.3)), false)
			Projectile.launch(player.get_parent(), player.combatant, origin, aim, float(e.get("speed", 16.0)), float(e.get("range", 22.0)), dmg, "fire")

func _on_died(_hit: HitInfo) -> void:
	locked = null
	player.combat.target = null
	_respawn_left = 3.5
	EventBus.player_died.emit()

## Conséquence mesurée : 10 % de la bourse (plafonnée), retour au point sûr de la zone,
## 60 % de santé et brève invulnérabilité. Aucun objet perdu.
func _respawn() -> void:
	var death: Dictionary = RPG.progression.death
	var loss := mini(int(RPG.coins() * float(death.coin_loss_ratio)), int(death.coin_loss_max))
	RPG.add_coins(-loss, "death")
	player.combatant.revive(float(death.respawn_health))
	player.combatant.invulnerable_until = Combatant.clock() + float(death.invulnerable_s)
	player.mode = CharacterMotor.Mode.GROUND
	player.animator.restart(&"idle", 0.3)
	EventBus.player_respawned.emit()
	EventBus.notify.emit("Vous reprenez conscience... (%d pièces perdues)" % loss, "warning")
