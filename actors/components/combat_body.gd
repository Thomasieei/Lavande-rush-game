class_name CombatBody
extends Node
## Exécution des actions de combat d'un acteur humanoïde (joueur, gardes, morts-vivants,
## gardien) sur son CharacterMotor : attaques enchaînées calées sur les clips (fenêtres
## d'impact mesurées par tools/analyze_clips.gd), élan court, garde/parade, réactions aux
## coups, sorts, mort. Le contrôleur (tactile, IA, réseau) appelle les méthodes publiques ;
## aucune entrée n'est lue ici.

signal attack_started(attack_id: String)
signal hit_landed(target: Combatant, hit: HitInfo, result: String)
signal swing(attack_id: String, window: int)       # début d'une fenêtre d'impact (son « whoosh »)
signal telegraph(attack_id: String, duration: float, aoe: float)
signal cast_event(skill_id: String)                  # instant d'effet d'un sort (projectile, soin)
signal action_finished

const TURN_SPEED := deg_to_rad(540.0)

var motor: CharacterMotor
var combatant: Combatant
var weapon_damage := 4.0           # poings
var weapon_speed := 1.0
var weapon_reach := 1.3
var weapon_stamina := 1.0
var weapon_poise := 1.0
var attack_prefix := "un"          # un (mains nues) | pl (arme) | autre jeu d'attaques (IA)
var target: Combatant              # verrouillage ou cible automatique
var lunge_stop := 0.9              # l'élan s'arrête à cette distance du bord de la cible
var use_stamina := true

var def: Dictionary = {}
var t := 0.0
var rate := 1.0
var _hit_sets: Array = []          # par fenêtre : ensemble des cibles déjà touchées
var _queued := ""                  # attaque suivante demandée pendant la fenêtre d'enchaînement
var _recovering := false
var _lunge_done := 0.0
var _hurt_left := 0.0
var _cast_skill := ""
var _cast_at := 0.0
var _cast_fired := false
var _telegraph_left := 0.0
var _swing_sent: Dictionary = {}

func setup(m: CharacterMotor, c: Combatant) -> void:
	motor = m
	combatant = c
	c.hurt.connect(_on_hurt)
	c.died.connect(_on_died)

# --- Commandes ------------------------------------------------------------------------

func is_busy() -> bool:
	return motor.mode in [CharacterMotor.Mode.ATTACK, CharacterMotor.Mode.HURT, CharacterMotor.Mode.CAST, CharacterMotor.Mode.DEAD]

## Attaque normale ou lourde. Pendant une attaque, mémorise l'enchaînement.
func request_attack(kind: String) -> bool:
	if combatant.dead:
		return false
	var first := ("pl_light_1" if kind == "light" else "pl_heavy") if attack_prefix == "pl" else ("un_jab" if kind == "light" else "un_heavy")
	if kind == "light" and clock_counter_open():
		return start_attack("un_heavy" if attack_prefix == "un" else "pl_counter")
	if motor.mode == CharacterMotor.Mode.ATTACK:
		if kind == "light" and _in_chain_window() and def.has("next"):
			_queued = str(def.next)
			return true
		return false
	if motor.mode in [CharacterMotor.Mode.GROUND, CharacterMotor.Mode.BLOCK]:
		return start_attack(first)
	return false

func clock_counter_open() -> bool:
	return Combatant.clock() < combatant.counter_until and motor.mode in [CharacterMotor.Mode.GROUND, CharacterMotor.Mode.BLOCK]

func start_attack(attack_id: String, extra_rate := 1.0) -> bool:
	var d := GameData.get_entry(&"attacks", attack_id)
	if d.is_empty():
		return false
	var cost := float(d.get("stamina", 0)) * weapon_stamina
	if use_stamina and cost > 0.0 and not motor.stats.spend(&"stamina", cost):
		return false
	if attack_id == "pl_counter":
		combatant.counter_until = -100.0
	def = d
	rate = float(d.get("rate", 1.0)) * extra_rate * (weapon_speed if attack_id.begins_with("pl") or attack_id.begins_with("un") else 1.0)
	t = 0.0
	_hit_sets = []
	for h in d.hits:
		_hit_sets.append({})
	_swing_sent = {}
	_queued = ""
	_recovering = false
	_lunge_done = 0.0
	combatant.set_blocking(false)
	motor.mode = CharacterMotor.Mode.ATTACK
	motor.animator.restart(StringName(d.anim), 0.08)
	motor.animator.set_play_rate(StringName(d.anim), rate)
	_face_target(PI)
	combatant.super_armor = bool(d.get("windup_armor", false)) or combatant.get_meta("always_armor", false)
	var tele := float(d.get("telegraph", 0.0))
	if tele > 0.0:
		_telegraph_left = tele
		telegraph.emit(attack_id, tele, float(d.get("aoe", 0.0)))
	attack_started.emit(attack_id)
	return true

func set_block(on: bool) -> void:
	if combatant.dead:
		return
	if on and motor.mode == CharacterMotor.Mode.GROUND:
		motor.mode = CharacterMotor.Mode.BLOCK
		combatant.set_blocking(true)
		motor.animator.travel(&"block", 0.1)
	elif not on and motor.mode == CharacterMotor.Mode.BLOCK:
		combatant.set_blocking(false)
		motor.mode = CharacterMotor.Mode.GROUND

## Sort ou compétence animée : l'effet (projectile, soin) part à `at` secondes du clip.
func cast(skill_id: String, anim: String, at: float, attack_id := "") -> bool:
	if combatant.dead or motor.mode not in [CharacterMotor.Mode.GROUND, CharacterMotor.Mode.BLOCK]:
		return false
	if not attack_id.is_empty():
		var ok := start_attack(attack_id)
		if ok:
			_cast_skill = skill_id
			_cast_at = at
			_cast_fired = false
		return ok
	combatant.set_blocking(false)
	motor.mode = CharacterMotor.Mode.CAST
	motor._mode_time = 0.0
	_cast_skill = skill_id
	_cast_at = at
	_cast_fired = false
	motor.animator.restart(StringName(anim), 0.1)
	_face_target(PI)
	return true

# --- Boucle (appelée par CharacterMotor selon le mode) -----------------------------------

func process(delta: float) -> void:
	match motor.mode:
		CharacterMotor.Mode.ATTACK:
			_process_attack(delta)
		CharacterMotor.Mode.HURT:
			_process_hurt(delta)
		CharacterMotor.Mode.BLOCK:
			_process_block(delta)
		CharacterMotor.Mode.CAST:
			_process_cast(delta)
		CharacterMotor.Mode.DEAD:
			_brake(delta, 12.0)
			motor.animator.tick(delta)

func _process_attack(delta: float) -> void:
	var prev := t
	var first_hit := float(def.hits[0][0])
	if _telegraph_left > 0.0:
		# Attaque annoncée : la préparation est ralentie pour que le premier impact tombe
		# exactement à la fin de l'annonce (cercle au sol, posture) — toujours esquivable.
		var eff := clampf((first_hit - t) / maxf(_telegraph_left, delta), 0.0, rate)
		_telegraph_left -= delta
		t += delta * eff
		motor.animator.set_play_rate(StringName(def.anim), eff)
		if _telegraph_left <= 0.0:
			motor.animator.set_play_rate(StringName(def.anim), rate)
	else:
		t += delta * rate
	motor.animator.tick(delta)
	# Orientation : libre avant le premier impact (vise la cible), figée ensuite.
	if t < first_hit:
		_face_target(TURN_SPEED * delta)
	# Élan court, calé sur la fenêtre de l'attaque ; jamais à travers la cible.
	var lunge: Array = def.get("lunge", [0, 0, 0])
	var vel := Vector3.ZERO
	if float(lunge[2]) > 0.0 and not _recovering:
		var a := float(lunge[0])
		var b := maxf(float(lunge[1]), a + 0.01)
		var s0 := smoothstep(a, b, prev)
		var s1 := smoothstep(a, b, t)
		var step := (s1 - s0) * float(lunge[2])
		if target and is_instance_valid(target) and not target.dead:
			var gap := _flat_dist(target) - target.radius - combatant.radius
			if gap < lunge_stop and not bool(def.get("pierce", false)):
				step = 0.0
		var fwd := Vector3(sin(motor.facing), 0.0, cos(motor.facing))
		vel = fwd * (step / maxf(delta, 0.0001))
	motor.velocity.x = vel.x
	motor.velocity.z = vel.z
	motor.velocity.y = 0.0 if motor.is_on_floor() else motor.velocity.y - CharacterMotor.GRAVITY * delta
	motor.move_and_slide()
	if not _recovering:
		var hits: Array = def.hits
		for i in hits.size():
			var w: Array = hits[i]
			if t >= float(w[0]) and not _swing_sent.has(i):
				_swing_sent[i] = true
				swing.emit(str(def.id), i)
			if t >= float(w[0]) and prev <= float(w[1]):
				_apply_window(i, float(w[2]))
		if not _cast_skill.is_empty() and not _cast_fired and t >= _cast_at:
			_cast_fired = true
			cast_event.emit(_cast_skill)
	# Enchaînement : dès la fin du dernier impact, l'attaque suivante part.
	var last_hit_end := float(def.hits[-1][1])
	if not _queued.is_empty() and t >= last_hit_end:
		var nxt := _queued
		_queued = ""
		if start_attack(nxt):
			return
	var strike_len := float(motor.animator.lengths.get(StringName(def.anim), 1.0))
	var end_t := float(def.get("end", strike_len))
	if not _recovering and t >= minf(end_t, strike_len):
		if def.has("recover_anim"):
			_recovering = true
			t = 0.0
			motor.animator.restart(StringName(def.recover_anim), 0.06)
			motor.animator.set_play_rate(StringName(def.recover_anim), rate)
		else:
			_finish()
			return
	if _recovering:
		var rec_len := float(motor.animator.lengths.get(StringName(def.recover_anim), 0.6))
		if t >= rec_len * 0.85:
			_finish()
			return
	# Annulation : après le temps de « cancel », bouger ou esquiver reprend la main.
	var cancel := float(def.get("cancel", 9.0))
	var moving: bool = Vector3(motor.intent.move).length() > 0.3
	if (_recovering or t >= cancel) and (moving or motor.intent.dodge):
		_finish()

func _apply_window(index: int, mult: float) -> void:
	var done: Dictionary = _hit_sets[index]
	var reach := weapon_reach if not def.has("reach") else float(def.reach)
	var arc := deg_to_rad(float(def.get("arc", 120)))
	var aoe := float(def.get("aoe", 0.0))
	var me := motor.global_position
	var fwd := Vector3(sin(motor.facing), 0.0, cos(motor.facing))
	for node in motor.get_tree().get_nodes_in_group(&"combatant"):
		var c := node as Combatant
		if c == null or c == combatant or c.dead or done.has(c) or not combatant.is_hostile_to(c):
			continue
		var to: Vector3 = c.actor.global_position - me
		if absf(to.y) > 1.8:
			continue
		to.y = 0.0
		var dist := to.length() - c.radius
		if aoe > 0.0:
			if bool(def.get("ring", false)):
				# Onde de choc : touche quand le front de l'onde passe sur la cible au sol.
				var w: Array = def.hits[index]
				var k := clampf((t - float(w[0])) / maxf(float(w[1]) - float(w[0]), 0.01), 0.0, 1.0)
				var front := aoe * k
				if dist > front or dist < front - 1.6 or not c.actor.is_on_floor():
					continue
			elif dist > aoe:
				continue
		else:
			if dist > reach:
				continue
			if to.length() > 0.3 and fwd.angle_to(to.normalized()) > arc * 0.5:
				continue
		done[c] = true
		var hit := HitInfo.new()
		hit.attacker = combatant
		hit.source_id = str(def.id)
		hit.crit = bool(def.get("crit", false))
		hit.damage = CombatRules.raw_damage(weapon_damage, combatant.power, mult, hit.crit)
		hit.poise = float(def.get("poise", 10)) * weapon_poise
		hit.reaction = str(def.get("reaction", "light"))
		hit.direction = to.normalized() if to.length() > 0.01 else fwd
		hit.origin = me
		hit.parryable = aoe <= 0.0
		var result := c.receive(hit)
		hit_landed.emit(c, hit, result)
		if result == "parried":
			_on_parried()
			return

## Temps écoulé dans la réaction en cours : l'esquive peut l'interrompre après HURT_ESCAPE s.
const HURT_ESCAPE := 0.28
var hurt_elapsed := 0.0

func _process_hurt(delta: float) -> void:
	_hurt_left -= delta
	hurt_elapsed += delta
	_brake(delta, 9.0)
	motor.animator.tick(delta)
	if _hurt_left <= 0.0:
		motor.mode = CharacterMotor.Mode.GROUND
		action_finished.emit()

func _process_block(delta: float) -> void:
	motor.animator.tick(delta)
	# Déplacement lent en garde, face à la cible.
	var move: Vector3 = motor.intent.move
	move.y = 0.0
	var v := move.limit_length(1.0) * 1.4
	motor.velocity.x = move_toward(motor.velocity.x, v.x, 12.0 * delta)
	motor.velocity.z = move_toward(motor.velocity.z, v.z, 12.0 * delta)
	motor.velocity.y = 0.0 if motor.is_on_floor() else motor.velocity.y - CharacterMotor.GRAVITY * delta
	_face_target(TURN_SPEED * delta * 0.6)
	if target == null and move.length() > 0.1:
		motor.facing = rotate_toward(motor.facing, atan2(move.x, move.z), TURN_SPEED * 0.4 * delta)
	motor.move_and_slide()

func _process_cast(delta: float) -> void:
	motor._mode_time += delta
	_brake(delta, 14.0)
	motor.animator.tick(delta)
	_face_target(TURN_SPEED * delta)
	if not _cast_fired and motor._mode_time >= _cast_at:
		_cast_fired = true
		cast_event.emit(_cast_skill)
	var len := float(motor.animator.lengths.get(motor.animator.state, 0.6))
	if motor._mode_time >= len * 0.92:
		_cast_skill = ""
		motor.mode = CharacterMotor.Mode.GROUND
		action_finished.emit()

func _finish() -> void:
	_recovering = false
	_queued = ""
	_cast_skill = ""
	combatant.super_armor = combatant.get_meta("always_armor", false)
	motor.mode = CharacterMotor.Mode.GROUND
	action_finished.emit()

func interrupt() -> void:
	if motor.mode in [CharacterMotor.Mode.ATTACK, CharacterMotor.Mode.CAST, CharacterMotor.Mode.BLOCK, CharacterMotor.Mode.HURT]:
		combatant.set_blocking(false)
		_finish()

# --- Réactions ------------------------------------------------------------------------

func _on_hurt(hit: HitInfo, result: String) -> void:
	match result:
		"stagger", "guard_break":
			_stagger(hit, hit.reaction == "knockback" or result == "guard_break")
		"hit":
			# Coup léger : réaction du haut du corps seulement, l'action continue.
			if motor.mode != CharacterMotor.Mode.DEAD:
				motor.animator.play_upper(["hit_chest", "hit_head"][int(Combatant.clock() * 10.0) % 2])
		"blocked":
			motor.animator.play_upper("parry")
		"parried":
			motor.animator.restart(&"parry", 0.05)

func _stagger(hit: HitInfo, strong: bool) -> void:
	if motor.mode == CharacterMotor.Mode.DEAD:
		return
	combatant.set_blocking(false)
	_recovering = false
	_queued = ""
	_cast_skill = ""
	motor.mode = CharacterMotor.Mode.HURT
	hurt_elapsed = 0.0
	var anim: StringName = &"hit_knockback" if strong else [&"hit_chest", &"hit_head"][int(Combatant.clock() * 10.0) % 2]
	motor.animator.restart(anim, 0.06)
	_hurt_left = float(motor.animator.lengths.get(anim, 0.5)) * (0.9 if strong else 1.1)
	var push := hit.direction * (4.5 if strong else 1.6)
	motor.velocity.x = push.x
	motor.velocity.z = push.z
	if hit.direction.length() > 0.1:
		motor.facing = atan2(-hit.direction.x, -hit.direction.z)

## Notre coup a été paré : ouverture longue, punissable par une riposte.
func _on_parried() -> void:
	var h := HitInfo.new()
	h.direction = -Vector3(sin(motor.facing), 0.0, cos(motor.facing))
	_stagger(h, true)
	_hurt_left = 1.2

func _on_died(_hit: HitInfo) -> void:
	_queued = ""
	_recovering = false
	combatant.set_blocking(false)
	motor.mode = CharacterMotor.Mode.DEAD
	motor.animator.restart(&"death", 0.1)

# --- Outils ----------------------------------------------------------------------------

func _brake(delta: float, k: float) -> void:
	motor.velocity.x = move_toward(motor.velocity.x, 0.0, k * delta)
	motor.velocity.z = move_toward(motor.velocity.z, 0.0, k * delta)
	motor.velocity.y = 0.0 if motor.is_on_floor() else motor.velocity.y - CharacterMotor.GRAVITY * delta
	motor.move_and_slide()

func _flat_dist(c: Combatant) -> float:
	var d: Vector3 = c.actor.global_position - motor.global_position
	d.y = 0.0
	return d.length()

func _face_target(max_turn: float) -> void:
	if target == null or not is_instance_valid(target) or target.dead:
		return
	var d: Vector3 = target.actor.global_position - motor.global_position
	if Vector2(d.x, d.z).length() < 0.05:
		return
	motor.facing = rotate_toward(motor.facing, atan2(d.x, d.z), max_turn)

func _in_chain_window() -> bool:
	var ch: Array = def.get("chain", [])
	return ch.size() == 2 and t >= float(ch[0]) and t <= float(ch[1]) + 0.2

## Cible automatique la plus pertinente devant l'acteur (accessible au débutant).
func pick_target(max_dist: float, max_angle_deg: float) -> Combatant:
	var best: Combatant = null
	var best_score := INF
	var fwd := Vector3(sin(motor.facing), 0.0, cos(motor.facing))
	for node in motor.get_tree().get_nodes_in_group(&"combatant"):
		var c := node as Combatant
		if c == null or c.dead or not c.targetable or not combatant.is_hostile_to(c):
			continue
		var to: Vector3 = c.actor.global_position - motor.global_position
		if absf(to.y) > 2.5:
			continue
		to.y = 0.0
		var d := to.length()
		if d > max_dist:
			continue
		var ang := rad_to_deg(fwd.angle_to(to.normalized())) if d > 0.1 else 0.0
		if ang > max_angle_deg:
			continue
		var score := d + ang * 0.05
		if score < best_score:
			best_score = score
			best = c
	return best
