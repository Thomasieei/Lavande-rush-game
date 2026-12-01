class_name Creature
extends CharacterBody3D
## Animal ou créature quadrupède/arachnide (modèles Quaternius animés) : déplacement par
## navigation, cadence des pattes calée sur la vitesse réelle (vitesses natives mesurées par
## tools/analyze_creature.gd), attaques à fenêtres d'impact calées sur les clips, réactions
## aux coups, mort. Même Combatant et même EnemyBrain que les humanoïdes.

const GRAVITY := 18.0

var def: Dictionary
var creature_id := ""
var spawn_id := ""
var stats: StatsComponent
var combatant: Combatant
var brain: EnemyBrain
var agent: NavigationAgent3D
var model: Node3D
var anim: AnimationPlayer
var facing := 0.0
var target: Combatant
var _desired := Vector3.ZERO
var _run := false
var _attacking := false
var _atk_t := 0.0
var _hit_done := {}
var _hurt_left := 0.0
var _cooldown := 0.0
var _dead := false
var _current := ""
var _rng := RandomNumberGenerator.new()

func setup_creature(d: Dictionary, seed_value: int) -> void:
	def = d
	creature_id = str(d.id)
	_rng.seed = seed_value
	collision_layer = 1 << 1
	collision_mask = 1 | (1 << 1)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(d.radius)
	cap.height = maxf(float(d.height), cap.radius * 2.0 + 0.05)
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	model = (load("res://" + str(d.model)) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * float(d.scale)
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		(mi as MeshInstance3D).layers = 1 | CharacterVisual.CHARACTER_LAYER
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for key in ["idle", "idle2", "walk", "run"]:
		var a: String = d.anims.get(key, "")
		if not a.is_empty() and anim.has_animation(a):
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	stats = StatsComponent.new()
	stats.name = "Stats"
	add_child(stats)
	stats.setup({"max_health": float(d.health), "max_stamina": 100.0, "max_mana": 0.0, "stamina_regen": 20.0})
	combatant = Combatant.new()
	combatant.name = "Combatant"
	add_child(combatant)
	combatant.setup(self, stats, StringName(d.faction))
	combatant.display_name = str(d.name)
	combatant.level = int(d.level)
	combatant.defense = float(d.defense)
	combatant.poise_max = float(d.poise)
	combatant.poise = combatant.poise_max
	combatant.radius = float(d.radius)
	combatant.height = float(d.height)
	combatant.hurt.connect(_on_hurt)
	combatant.died.connect(_on_died)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.8
	agent.target_desired_distance = 0.6
	agent.radius = float(d.radius)
	add_child(agent)
	brain = EnemyBrain.new()
	brain.name = "Brain"
	add_child(brain)
	brain.setup(self, d, seed_value)
	_play("idle", 0.0)
	add_to_group(&"enemy")

func _play(key: String, blend := 0.2, speed := 1.0) -> void:
	var a: String = def.anims.get(key, def.anims.idle)
	if _current != a:
		anim.play(a, blend)
		_current = a
	anim.speed_scale = speed

# --- Interface pour EnemyBrain -------------------------------------------------------------

func move_to(p: Vector3, run: bool) -> void:
	if agent.target_position.distance_to(p) > 0.5:
		agent.target_position = p
	var next := agent.get_next_path_position()
	var to := next - global_position
	to.y = 0.0
	_desired = to.normalized() if to.length() > 0.05 else Vector3.ZERO
	_run = run

func stop() -> void:
	_desired = Vector3.ZERO

func face(p: Vector3) -> void:
	var to := p - global_position
	if Vector2(to.x, to.z).length() > 0.05:
		facing = rotate_toward(facing, atan2(to.x, to.z), deg_to_rad(400.0) * get_physics_process_delta_time())

func is_busy() -> bool:
	return _attacking or _hurt_left > 0.0 or _dead

func attack_ready() -> bool:
	return _cooldown <= 0.0 and float(def.get("damage", 0)) > 0.0

func try_attack(t: Combatant) -> bool:
	if float(def.get("damage", 0)) <= 0.0:
		return false
	target = t
	_attacking = true
	_atk_t = 0.0
	_hit_done = {}
	_play("attack", 0.08)
	if creature_id == "wolf" and _rng.randf() < 0.5:
		Sfx.at("growl", global_position, -4.0)
	return true

func wait_in_range(t: Combatant) -> void:
	face(t.actor.global_position)

# --- Boucle --------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	var v := velocity
	if not is_on_floor():
		v.y -= GRAVITY * delta
	else:
		v.y = 0.0
	if _dead:
		v.x = move_toward(v.x, 0.0, 10.0 * delta)
		v.z = move_toward(v.z, 0.0, 10.0 * delta)
	elif _hurt_left > 0.0:
		_hurt_left -= delta
		v.x = move_toward(v.x, 0.0, 8.0 * delta)
		v.z = move_toward(v.z, 0.0, 8.0 * delta)
		if _hurt_left <= 0.0:
			_play("idle", 0.2)
	elif _attacking:
		v = _process_attack(delta, v)
	else:
		var speed := float(def.run_speed if _run else def.walk_speed)
		var want := _desired * speed
		v.x = move_toward(v.x, want.x, 14.0 * delta)
		v.z = move_toward(v.z, want.z, 14.0 * delta)
		var hs := Vector2(v.x, v.z).length()
		if _desired != Vector3.ZERO:
			facing = rotate_toward(facing, atan2(_desired.x, _desired.z), deg_to_rad(300.0) * delta)
		# Cadence calée sur la vitesse réelle (pas de glissement des pattes).
		if hs > 0.15:
			var native: Dictionary = def.native
			var running := hs > float(def.walk_speed) * 1.4
			var n := float(native.run if running else native.walk)
			_play("run" if running else "walk", 0.2, clampf(hs / n, 0.4, 2.6))
		else:
			_play("idle", 0.3)
	velocity = v
	move_and_slide()
	model.rotation.y = facing

func _process_attack(delta: float, v: Vector3) -> Vector3:
	var a: Dictionary = def.attack
	var prev := _atk_t
	_atk_t += delta
	if target and is_instance_valid(target.actor) and _atk_t < float(a.hits[0][0]):
		face(target.actor.global_position)
	var lunge: Array = a.get("lunge", [0, 0, 0])
	var step := (smoothstep(float(lunge[0]), maxf(float(lunge[1]), float(lunge[0]) + 0.01), _atk_t) - smoothstep(float(lunge[0]), maxf(float(lunge[1]), float(lunge[0]) + 0.01), prev)) * float(lunge[2])
	if target and is_instance_valid(target.actor):
		var gap := Vector2(target.actor.global_position.x - global_position.x, target.actor.global_position.z - global_position.z).length() - target.radius - combatant.radius
		if gap < 0.35:
			step = 0.0
	var fwd := Vector3(sin(facing), 0, cos(facing))
	v.x = fwd.x * step / maxf(delta, 0.0001)
	v.z = fwd.z * step / maxf(delta, 0.0001)
	for i in a.hits.size():
		var w: Array = a.hits[i]
		if _atk_t >= float(w[0]) and prev <= float(w[1]) and not _hit_done.has(i):
			_try_hit(i, float(w[2]))
	if _atk_t >= float(a.end):
		_attacking = false
		var cd: Array = a.cooldown
		_cooldown = _rng.randf_range(float(cd[0]), float(cd[1]))
		_play("idle", 0.15)
	return v

func _try_hit(i: int, mult: float) -> void:
	if target == null or target.dead:
		return
	var to: Vector3 = target.actor.global_position - global_position
	if absf(to.y) > 1.5:
		return
	to.y = 0.0
	var reach := float(def.attack_range) + 0.25
	var fwd := Vector3(sin(facing), 0, cos(facing))
	if to.length() - target.radius > reach or (to.length() > 0.3 and fwd.angle_to(to.normalized()) > deg_to_rad(60.0)):
		return
	_hit_done[i] = true
	var h := HitInfo.new()
	h.attacker = combatant
	h.source_id = creature_id + "_attack"
	h.damage = CombatRules.raw_damage(float(def.damage), 0.0, mult, false)
	h.poise = float(def.attack.get("poise", 10))
	h.reaction = str(def.attack.get("reaction", "light"))
	h.direction = to.normalized()
	h.origin = global_position
	var r := target.receive(h)
	var pos: Vector3 = target.actor.global_position + Vector3.UP * target.height * 0.55
	VfxLibrary.hit(pos, r)
	Sfx.at("block" if r == "blocked" else ("parry" if r == "parried" else "hit_flesh"), pos)
	EventBus.combat_hit.emit(combatant, target, h.damage, r, false)
	if r == "parried":
		_attacking = false
		_hurt_left = 1.3
		_play("hit_l", 0.05)

func _on_hurt(hit: HitInfo, result: String) -> void:
	if result in ["iframe", "killed"]:
		return
	if result == "stagger" or not _attacking:
		_attacking = false if result == "stagger" else _attacking
		_hurt_left = 0.45 if result != "stagger" else 0.8
		var side := "hit_l" if Vector3(sin(facing), 0, cos(facing)).cross(hit.direction).y > 0.0 else "hit_r"
		_play(side, 0.05)
		var push := hit.direction * (3.0 if result == "stagger" else 1.0)
		velocity.x = push.x
		velocity.z = push.z
	if creature_id == "wolf" and _rng.randf() < 0.4:
		Sfx.at("growl", global_position, -2.0)

func _on_died(hit: HitInfo) -> void:
	_dead = true
	_attacking = false
	collision_layer = 0
	_play("death", 0.1)
	if def.kind == "beast":
		Sfx.at("death_beast", global_position, -3.0)
	EventBus.actor_killed.emit(self, hit.attacker, creature_id)
	VfxLibrary.sink_and_free(self, 6.0)
