class_name HumanoidEnemy
extends CharacterMotor
## Ennemi humanoïde (mort-vivant, garde corrompu, gardien) : même squelette, mêmes clips et
## même moteur que le joueur ; matériaux teintés et yeux luisants pour l'identifier au premier
## coup d'œil ; IA locale (EnemyBrain) ; navigation par NavigationAgent3D.

var def: Dictionary = {}
var brain: EnemyBrain
var agent: NavigationAgent3D
var creature_id := ""
var spawn_id := ""
var _cooldown := 0.0
var _want_chain := false
var _rng := RandomNumberGenerator.new()
var _block_until := 0.0
var fx: CombatFx

func setup_enemy(d: Dictionary, seed_value: int) -> void:
	def = d
	creature_id = str(d.id)
	_rng.seed = seed_value
	collision_layer = 1 << 1
	collision_mask = 1 | (1 << 1)
	setup_actor(str(d.actor))
	var sc := float(d.get("scale", 1.0))
	if sc != 1.0:
		visual.scale = Vector3.ONE * sc
		animator.size_scale = sc
	stats.base.max_health = float(d.health)
	stats.base.stamina_regen = 30.0
	stats.setup(stats.base)
	setup_combat(StringName(d.faction))
	combatant.display_name = str(d.name)
	combatant.level = int(d.level)
	combatant.defense = float(d.defense)
	combatant.poise_max = float(d.poise)
	combatant.poise = combatant.poise_max
	combatant.radius = float(d.radius)
	combatant.height = float(d.height)
	combat.use_stamina = false
	combat.weapon_damage = float(d.damage)
	combat.weapon_reach = float(d.attack_range)
	combat.attack_prefix = "gd"
	combat.lunge_stop = 0.6
	if d.has("weapon"):
		visual.set_held(&"hand_r", str(d.weapon))
	if d.has("offhand"):
		visual.set_held(&"hand_l", str(d.offhand))
		combatant.block_ratio = 0.6
	var loco: Dictionary = d.get("locomotion", {})
	for k in loco:
		animator.locomotion[StringName(k)] = StringName(loco[k])
	_tint(Color(str(d.get("tint", "#ffffff"))), Color(str(d.get("eyes", "#000000"))))
	fx = CombatFx.new()
	fx.name = "CombatFx"
	add_child(fx)
	fx.setup(self)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.8
	agent.target_desired_distance = 0.6
	agent.radius = float(d.radius)
	agent.path_postprocessing = NavigationPathQueryParameters3D.PATH_POSTPROCESSING_EDGECENTERED
	add_child(agent)
	brain = _make_brain()
	brain.name = "Brain"
	add_child(brain)
	brain.setup(self, d, seed_value)
	combatant.died.connect(_on_died)
	add_to_group(&"enemy")

func _make_brain() -> EnemyBrain:
	return EnemyBrain.new()

## Teinte des matériaux (peau grise des morts) et deux yeux luisants (silhouette lisible de nuit).
func _tint(col: Color, eyes: Color) -> void:
	var cache := {}
	for mi in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null or mi.get_parent() is BoneAttachment3D or String(mi.name).begins_with("Held"):
			continue
		for i in mesh.get_surface_count():
			var m := (mi as MeshInstance3D).get_active_material(i) as BaseMaterial3D
			if m == null:
				continue
			if not cache.has(m):
				var c := m.duplicate() as BaseMaterial3D
				c.albedo_color = m.albedo_color * col
				cache[m] = c
			(mi as MeshInstance3D).set_surface_override_material(i, cache[m])
	if eyes.a > 0.0 and eyes != Color.BLACK and visual.sockets.has(&"head"):
		var mat := VfxLibrary.fx_material(eyes, 3, 4.0)
		mat.set_shader_parameter("life", 1.0)
		for side in [-1.0, 1.0]:
			var e := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.06, 0.06)
			e.mesh = q
			e.material_override = mat
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			e.position = Vector3(side * 0.035, 0.07, 0.105)
			(visual.sockets[&"head"] as Node3D).add_child(e)

# --- Interface pour EnemyBrain -------------------------------------------------------------

func move_to(p: Vector3, run: bool) -> void:
	if agent.target_position.distance_to(p) > 0.5:
		agent.target_position = p
	var next := agent.get_next_path_position()
	var to := next - global_position
	to.y = 0.0
	if to.length() < 0.05:
		intent.move = Vector3.ZERO
		return
	intent.move = to.normalized() * (1.0 if run else 0.45)
	intent.sprint = false

func stop() -> void:
	intent.move = Vector3.ZERO

func face(p: Vector3) -> void:
	var to := p - global_position
	if Vector2(to.x, to.z).length() > 0.05:
		facing = rotate_toward(facing, atan2(to.x, to.z), deg_to_rad(float(move_def.turn_speed_deg)) * get_physics_process_delta_time())

func is_busy() -> bool:
	return combat.is_busy()

func attack_ready() -> bool:
	return _cooldown <= 0.0 and mode in [Mode.GROUND, Mode.BLOCK]

func try_attack(target: Combatant) -> bool:
	combat.target = target
	var set_: Array = def.get("attack_set", [])
	if set_.is_empty():
		return false
	if mode == Mode.BLOCK:
		combat.set_block(false)
	var id: String = set_[0]
	if set_.size() > 1 and _rng.randf() < 0.3:
		id = set_[1]
	_want_chain = _rng.randf() < 0.6
	var ok := combat.start_attack(id)
	if ok:
		_cooldown = _rng.randf_range(1.2, 2.4)
	return ok

func wait_in_range(target: Combatant) -> void:
	combat.target = target
	if def.has("block_chance") and mode == Mode.GROUND and Combatant.clock() > _block_until and _rng.randf() < float(def.block_chance) * get_physics_process_delta_time() * 3.0:
		combat.set_block(true)
		_block_until = Combatant.clock() + _rng.randf_range(0.8, 1.6)
	elif mode == Mode.BLOCK and Combatant.clock() > _block_until:
		combat.set_block(false)

func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	if mode == Mode.ATTACK and _want_chain and combat._in_chain_window():
		_want_chain = false
		combat.request_attack("light")
	if mode == Mode.DEAD:
		intent.move = Vector3.ZERO
	super(delta)

func _on_died(hit: HitInfo) -> void:
	stop()
	collision_layer = 0
	EventBus.actor_killed.emit(self, hit.attacker, creature_id)
	VfxLibrary.sink_and_free(self, 5.0)
