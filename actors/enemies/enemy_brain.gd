class_name EnemyBrain
extends Node
## Comportement local d'une créature ou d'un ennemi (aucun appel réseau ni LLM) :
## repos/errance autour du point d'apparition → détection (distance + ligne de vue) →
## poursuite par navigation → attaque quand à portée (jetons d'attaque partagés : jamais plus
## de deux assaillants à la fois) → retour au point d'origine si trop loin (laisse).
## Types : passive (fuit), defensive (riposte si frappé), territorial (défend sa zone, appelle
## la meute), aggressive (attaque à vue), boss (piloté par une sous-classe).
## Le corps (`body`) fournit : move_to(p, run), stop(), face(p), try_attack() -> bool,
## attack_ready() -> bool, is_busy() -> bool, combatant, home.

enum State { IDLE, WANDER, ALERT, CHASE, ATTACK, FLEE, RETURN, DEAD }

const REPATH := 0.35
static var _tokens: Dictionary = {}      # cible -> [assaillants]

var body: Node3D
var def: Dictionary
var state: State = State.IDLE
var target: Combatant
var home := Vector3.ZERO
var _t := 0.0
var _repath := 0.0
var _wander_at := 0.0
var _rng := RandomNumberGenerator.new()
var provoked := false

func setup(b: Node3D, d: Dictionary, seed_value: int) -> void:
	body = b
	def = d
	home = b.global_position
	_rng.seed = seed_value
	_wander_at = _rng.randf_range(3.0, 8.0)
	b.combatant.hurt.connect(_on_hurt)
	b.combatant.died.connect(func(_h): _set_state(State.DEAD))

func _set_state(s: State) -> void:
	if s == state:
		return
	if state == State.ATTACK or s == State.DEAD:
		_release_token()
	state = s
	_t = 0.0

func _player() -> Combatant:
	for n in body.get_tree().get_nodes_in_group(&"combatant"):
		var c := n as Combatant
		if c and c.faction == &"player" and not c.dead:
			return c
	return null

func _dist(c: Combatant) -> float:
	var d: Vector3 = c.actor.global_position - body.global_position
	d.y = 0.0
	return d.length()

func _sees(c: Combatant) -> bool:
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var from: Vector3 = body.global_position + Vector3.UP * 1.0
	var to: Vector3 = c.actor.global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return space.intersect_ray(q).is_empty()

func _on_hurt(hit: HitInfo, result: String) -> void:
	if result in ["iframe", "killed"]:
		return
	provoked = true
	if hit.attacker and hit.attacker is Combatant:
		target = hit.attacker
	if str(def.behavior) == "passive":
		_set_state(State.FLEE)
	elif state in [State.IDLE, State.WANDER, State.ALERT, State.RETURN]:
		_set_state(State.CHASE)
		_call_pack()

## Les loups proches rejoignent le combat.
func _call_pack() -> void:
	var r := float(def.get("pack_call", 0.0))
	if r <= 0.0:
		return
	for n in body.get_tree().get_nodes_in_group(&"enemy_brain"):
		var b := n as EnemyBrain
		if b and b != self and b.def.id == def.id and b.state in [State.IDLE, State.WANDER, State.ALERT] \
				and b.body.global_position.distance_to(body.global_position) <= r:
			b.target = target
			b.provoked = true
			b._set_state(State.CHASE)

func _ready() -> void:
	add_to_group(&"enemy_brain")

func _physics_process(delta: float) -> void:
	if body == null or state == State.DEAD:
		return
	_t += delta
	_repath -= delta
	if body.is_busy():
		return
	var player := _player()
	match state:
		State.IDLE, State.WANDER:
			_think_idle(delta, player)
		State.ALERT:
			body.stop()
			if player:
				body.face(player.actor.global_position)
			if _t > 0.6:
				_set_state(State.CHASE)
		State.CHASE:
			_think_chase(player)
		State.ATTACK:
			_think_attack()
		State.FLEE:
			_think_flee(player)
		State.RETURN:
			body.move_to(home, false)
			if body.global_position.distance_to(home) < 1.5:
				body.stop()
				provoked = false
				_set_state(State.IDLE)

func _think_idle(_delta: float, player: Combatant) -> void:
	var beh := str(def.behavior)
	if player and beh != "defensive":
		var d := _dist(player)
		var detect := float(def.get("detect", 10.0))
		if beh == "passive":
			if d < detect * 0.7:
				target = player
				_set_state(State.FLEE)
				return
		elif d < detect and (beh == "aggressive" or beh == "boss" or player.actor.global_position.distance_to(home) < detect + 4.0):
			if _sees(player):
				target = player
				_set_state(State.ALERT)
				_call_pack()
				return
	# Errance : petits déplacements autour du point d'apparition.
	if state == State.IDLE and _t > _wander_at:
		_wander_at = _rng.randf_range(5.0, 11.0)
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(2.0, 6.0)
		_wander_goal = home + Vector3(cos(a), 0, sin(a)) * r
		_set_state(State.WANDER)
	elif state == State.WANDER:
		body.move_to(_wander_goal, false)
		if body.global_position.distance_to(_wander_goal) < 1.0 or _t > 8.0:
			body.stop()
			_set_state(State.IDLE)

var _wander_goal := Vector3.ZERO

func _think_chase(player: Combatant) -> void:
	if target == null or target.dead:
		target = player
	if target == null:
		_set_state(State.RETURN)
		return
	if body.global_position.distance_to(home) > float(def.get("leash", 30.0)):
		target = null
		_heal_on_reset()
		_set_state(State.RETURN)
		return
	var d := _dist(target)
	var reach := float(def.get("attack_range", 1.6)) + target.radius
	if d <= reach:
		body.stop()
		body.face(target.actor.global_position)
		if body.attack_ready() and _take_token():
			_set_state(State.ATTACK)
			if not body.try_attack(target):
				_set_state(State.CHASE)
		else:
			body.wait_in_range(target)
		return
	if _repath <= 0.0:
		_repath = REPATH
	body.move_to(target.actor.global_position, true)

func _think_attack() -> void:
	# L'attaque est terminée (corps libre) : on reprend la poursuite.
	_release_token()
	_set_state(State.CHASE)

func _think_flee(player: Combatant) -> void:
	var from := player.actor.global_position if player else body.global_position
	var away: Vector3 = body.global_position - from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(1, 0, 0)
	body.move_to(body.global_position + away.normalized() * 6.0, true)
	if (player == null or _dist(player) > float(def.get("detect", 10.0)) * 1.6) and _t > 3.0:
		_set_state(State.RETURN)

func _heal_on_reset() -> void:
	var st: StatsComponent = body.combatant.stats
	st.restore(&"health", st.max_of(&"health"))

func _take_token() -> bool:
	if target == null:
		return false
	var list: Array = _tokens.get(target, [])
	list = list.filter(func(b): return is_instance_valid(b) and b.state == State.ATTACK and b != self)
	if list.size() >= 2 and str(def.behavior) != "boss":
		_tokens[target] = list
		return false
	list.append(self)
	_tokens[target] = list
	return true

func _release_token() -> void:
	if target and _tokens.has(target):
		_tokens[target].erase(self)
