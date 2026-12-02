class_name CharacterMotor
extends CharacterBody3D
## Déplacement physique commun (joueur aujourd'hui, PNJ demain) piloté par une « intention ».
## Le contrôleur (tactile, IA, réseau) remplit `intent` ; le moteur ne lit jamais l'entrée.
## Gère : allures marche/course/sprint, accélération, rotation, gravité, saut (tolérance de
## bord et mémoire d'appui), pentes, marches, esquive guidée par la courbe root-motion du clip,
## actions verrouillantes (interaction). État sérialisable pour sauvegarde et réseau.

signal jumped
signal landed(fall_time: float)
signal dodged
signal action_started(anim_id: String)

enum Mode { GROUND, AIR, DODGE, ACTION, ATTACK, HURT, BLOCK, CAST, DEAD }

const GRAVITY := 18.0
const FALL_MULTIPLIER := 1.15

## Intention du tour courant (écrite par le contrôleur).
var intent := {"move": Vector3.ZERO, "sprint": false, "jump": false, "dodge": false}

var actor_id := ""
var move_def: Dictionary = {}
var mode: Mode = Mode.GROUND
var facing := 0.0                 # lacet du modèle (+Z = 0)
var gait: StringName = &"idle"
var sprint_locked := false        # épuisement : sprint bloqué jusqu'à 30 % d'endurance
var visual: CharacterVisual
var animator: CharacterAnimator
var stats: StatsComponent
var foot_ik: FootIK
var equipment: EquipmentComponent
var combat: CombatBody            # null pour les acteurs non combattants
var combatant: Combatant
var dodge_cost_mult := 1.0

var _coyote := 0.0
var _jump_buffer := 0.0
var _air_time := 0.0
var _mode_time := 0.0
var _action_lock := 0.0
var _dodge_curve: PackedFloat32Array = []   # déplacement avant (m) échantillonné à 60 Hz
var _dodge_dir := Vector3.ZERO
var _step_smooth := 0.0
var _step_ofs_y := 0.0
var physics_cost_us := 0.0                  # mesure CPU du dernier tour (µs)
var _lean := Vector2.ZERO                   # x : tangage (accélération), y : roulis (virage)
var _prev_facing := 0.0
var _prev_hvel := Vector3.ZERO
const LEAN_MAX_ROLL := 0.14                 # ~8° dans les virages serrés
const LEAN_MAX_PITCH := 0.09                # ~5° à l'accélération / au freinage

func setup_actor(id: String, appearance_override := {}, equipment_override := {}) -> void:
	actor_id = id
	var def := GameData.get_entry(&"actors", id)
	move_def = def.movement
	floor_max_angle = deg_to_rad(float(move_def.max_slope_deg))
	floor_snap_length = float(move_def.step_height) + 0.1
	floor_constant_speed = true
	floor_stop_on_slope = true
	floor_block_on_wall = true
	safe_margin = 0.01
	var shape := CapsuleShape3D.new()
	shape.radius = float(move_def.capsule_radius)
	shape.height = float(move_def.capsule_height)
	var col := CollisionShape3D.new()
	col.name = "Capsule"
	col.shape = shape
	col.position.y = shape.height * 0.5
	add_child(col)
	stats = StatsComponent.new()
	stats.name = "Stats"
	add_child(stats)
	stats.setup(def.stats)
	equipment = EquipmentComponent.new()
	equipment.name = "Equipment"
	add_child(equipment)
	visual = CharacterVisual.new()
	visual.name = "Visual"
	add_child(visual)
	var appearance: Dictionary = def.appearance.duplicate()
	appearance.merge(appearance_override, true)
	var outfit := str(equipment_override.get("outfit", def.equipment.outfit))
	visual.build(appearance, outfit)
	equipment.equip(&"outfit", outfit)
	equipment.equipped.connect(_on_equipped)
	animator = CharacterAnimator.new()
	animator.name = "Animator"
	add_child(animator)
	animator.setup(visual)
	_dodge_curve = _sample_root_curve("dodge_roll")
	foot_ik = FootIK.new()
	foot_ik.name = "FootIK"
	add_child(foot_ik)
	foot_ik.setup(self)

## Rend l'acteur combattant : encaissement (Combatant) et actions (CombatBody).
func setup_combat(faction: StringName) -> void:
	combatant = Combatant.new()
	combatant.name = "Combatant"
	add_child(combatant)
	combatant.setup(self, stats, faction)
	combatant.radius = float(move_def.capsule_radius)
	combatant.height = float(move_def.capsule_height)
	combat = CombatBody.new()
	combat.name = "CombatBody"
	add_child(combat)
	combat.setup(self, combatant)

func _on_equipped(slot: StringName, item_id: String) -> void:
	if slot == &"outfit":
		visual.set_outfit(item_id)

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_mode_time += delta
	var on_floor := is_on_floor()
	_coyote = float(move_def.coyote_time) if on_floor else maxf(0.0, _coyote - delta)
	_jump_buffer = float(move_def.jump_buffer) if intent.jump else maxf(0.0, _jump_buffer - delta)
	intent.jump = false
	var want_dodge: bool = intent.dodge
	intent.dodge = false
	# L'esquive interrompt la garde et la fin d'une attaque (fenêtre d'annulation).
	if want_dodge and combat and mode in [Mode.BLOCK, Mode.ATTACK, Mode.HURT] and on_floor:
		if mode == Mode.BLOCK or (mode == Mode.HURT and combat.hurt_elapsed >= CombatBody.HURT_ESCAPE and not combatant.dead) \
				or (mode == Mode.ATTACK and (combat.t >= float(combat.def.get("cancel", 9.0)) or combat._recovering)):
			combat.interrupt()
	match mode:
		Mode.DODGE:
			_process_dodge(delta)
		Mode.ACTION:
			_process_action(delta, on_floor)
		Mode.ATTACK, Mode.HURT, Mode.BLOCK, Mode.CAST, Mode.DEAD:
			combat.process(delta)
		_:
			if want_dodge and on_floor and _can_dodge():
				_start_dodge()
			else:
				_process_move(delta, on_floor)
	_update_visual_offset(delta)
	physics_cost_us = Time.get_ticks_usec() - t0

func _process_move(delta: float, on_floor: bool) -> void:
	var move: Vector3 = intent.move
	move.y = 0.0
	var amount := minf(move.length(), 1.0)
	var dir := move.normalized() if amount > 0.05 else Vector3.ZERO
	var target_speed := 0.0
	gait = &"idle"
	if amount > 0.05:
		var sprinting: bool = intent.sprint and not sprint_locked and on_floor
		if sprinting:
			gait = &"sprint"
			target_speed = float(move_def.sprint_speed)
			if not stats.drain(&"stamina", stats.value("sprint_cost"), delta):
				sprint_locked = true
		elif amount < float(move_def.walk_threshold):
			gait = &"walk"
			target_speed = float(move_def.walk_speed) * lerpf(0.65, 1.3, amount / float(move_def.walk_threshold))
		else:
			gait = &"jog"
			var t := (amount - float(move_def.walk_threshold)) / (1.0 - float(move_def.walk_threshold))
			target_speed = float(move_def.jog_speed) * lerpf(0.78, 1.0, t)
	if sprint_locked and stats.ratio(&"stamina") >= 0.3:
		sprint_locked = false
	var h_vel := Vector3(velocity.x, 0.0, velocity.z)
	var target := dir * target_speed
	var accel := float(move_def.acceleration) if target.length() > h_vel.length() else float(move_def.deceleration)
	if not on_floor:
		accel *= float(move_def.air_control)
	h_vel = h_vel.move_toward(target, accel * delta)
	if dir != Vector3.ZERO:
		var turn := deg_to_rad(float(move_def.turn_speed_deg)) * delta * (1.0 if on_floor else 0.5)
		facing = rotate_toward(facing, atan2(dir.x, dir.z), turn)
	# Saut (avec tolérance de bord et mémoire d'appui).
	if _jump_buffer > 0.0 and _coyote > 0.0 and stats.spend(&"stamina", stats.value("jump_cost")):
		# + g·dt/2 : compense l'intégration discrète à 30 Hz pour atteindre la hauteur exacte.
		velocity.y = sqrt(2.0 * GRAVITY * float(move_def.jump_height)) + GRAVITY * get_physics_process_delta_time() * 0.5
		_jump_buffer = 0.0
		_coyote = 0.0
		on_floor = false
		mode = Mode.AIR
		_air_time = 0.0
		animator.restart(&"jump_start", 0.08)
		jumped.emit()
	if not on_floor:
		velocity.y -= GRAVITY * (FALL_MULTIPLIER if velocity.y < 0.0 else 1.0) * delta
	velocity.x = h_vel.x
	velocity.z = h_vel.z
	_slide_with_steps(delta, on_floor)
	_update_air_state(delta)

func _update_air_state(delta: float) -> void:
	var h_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor():
		if mode == Mode.AIR:
			mode = Mode.GROUND
			var fell := _air_time
			landed.emit(fell)
			if fell > 0.35 and h_speed < 1.5:
				animator.restart(&"land", 0.1)
				_action_lock = 0.35
		_air_time = 0.0
		if _action_lock > 0.0:
			_action_lock -= delta
			animator.tick(delta)
			if h_speed < 1.0:
				return
		animator.update_ground(delta, h_speed, gait)
	else:
		_air_time += delta
		if mode == Mode.GROUND and _air_time > 0.15:
			mode = Mode.AIR  # chute sans saut (bord de plateforme)
			animator.travel(&"fall", 0.25)
		elif mode == Mode.AIR and animator.state == &"jump_start" and (velocity.y < 1.0 or animator.is_state_finished(0.4)):
			animator.travel(&"fall", 0.3)
		animator.tick(delta)

## Déplacement avec montée automatique des marches (hauteur max move_def.step_height).
func _slide_with_steps(delta: float, on_floor: bool) -> void:
	var h_motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if on_floor and h_motion.length() > 0.0005:
		var stepped := _try_step(h_motion)
		if stepped > 0.0:
			_step_ofs_y -= stepped  # le visuel rattrape la marche en douceur
	move_and_slide()

func _try_step(h_motion: Vector3) -> float:
	var xf := global_transform
	if not test_move(xf, h_motion):
		return 0.0
	var up := Vector3.UP * float(move_def.step_height)
	if test_move(xf, up):
		return 0.0
	# Sonde d'un rayon de capsule : le bas arrondi doit se poser sur le dessus de la marche,
	# pas sur son arête (normale inclinée qui serait prise pour un mur).
	var probe := h_motion.normalized() * (float(move_def.capsule_radius) + 0.05)
	var raised := xf.translated(up)
	if test_move(raised, probe):
		return 0.0
	var res := KinematicCollision3D.new()
	var moved := raised.translated(probe)
	if not test_move(moved, -up - Vector3.UP * 0.05, res):
		return 0.0
	if res.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return 0.0
	var new_origin := moved.origin + res.get_travel()
	var rise := new_origin.y - xf.origin.y
	if rise < 0.02:
		return 0.0
	global_position = Vector3(xf.origin.x, new_origin.y, xf.origin.z)
	return rise

func _update_visual_offset(delta: float) -> void:
	_step_ofs_y = move_toward(_step_ofs_y, 0.0, delta * 2.8) * exp(-12.0 * delta)
	var pelvis := foot_ik.pelvis_offset if foot_ik else 0.0
	visual.position.y = _step_ofs_y + pelvis
	if foot_ik:
		foot_ik.applied_pelvis = pelvis
	# Inclinaison procédurale : dans les virages (roulis) et selon l'accélération (tangage),
	# nulle à l'arrêt, en l'air et pendant les actions.
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var target_lean := Vector2.ZERO
	if mode == Mode.GROUND and delta > 0.0:
		var turn_rate := wrapf(facing - _prev_facing, -PI, PI) / delta
		var speed := hv.length()
		target_lean.y = clampf(-turn_rate * speed * 0.012, -LEAN_MAX_ROLL, LEAN_MAX_ROLL)
		var fwd := Vector3(sin(facing), 0.0, cos(facing))
		var accel := (hv - _prev_hvel).dot(fwd) / delta
		target_lean.x = clampf(accel * 0.006, -LEAN_MAX_PITCH, LEAN_MAX_PITCH)
	_lean = _lean.lerp(target_lean, 1.0 - exp(-8.0 * delta))
	_prev_facing = facing
	_prev_hvel = hv
	visual.rotation = Vector3(_lean.x, facing, _lean.y)

# --- Esquive -----------------------------------------------------------------

func _can_dodge() -> bool:
	return not _dodge_curve.is_empty() and stats.spend(&"stamina", stats.value("dodge_cost") * dodge_cost_mult)

func _start_dodge() -> void:
	var move: Vector3 = intent.move
	move.y = 0.0
	if move.length() > 0.1:
		facing = atan2(move.x, move.z)
	_dodge_dir = Vector3(sin(facing), 0.0, cos(facing))
	mode = Mode.DODGE
	_mode_time = 0.0
	animator.restart(&"dodge_roll", 0.08)
	if combatant:
		combatant.dodge_since = Combatant.clock()
	dodged.emit()

func _process_dodge(delta: float) -> void:
	var dur := float(animator.lengths.get(&"dodge_roll", 1.0))
	var i0 := int((_mode_time - delta) * 60.0)
	var i1 := int(_mode_time * 60.0)
	var d0 := _dodge_curve[clampi(i0, 0, _dodge_curve.size() - 1)]
	var d1 := _dodge_curve[clampi(i1, 0, _dodge_curve.size() - 1)]
	var speed := (d1 - d0) / maxf(delta, 0.0001)
	velocity.x = _dodge_dir.x * speed
	velocity.z = _dodge_dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	animator.tick(delta)
	var move: Vector3 = intent.move
	# Fin du clip, ou sortie anticipée pendant la phase de relevé si le joueur se déplace.
	if _mode_time >= dur or (_mode_time >= dur * 0.78 and move.length() > 0.2):
		mode = Mode.GROUND

func _sample_root_curve(anim_id: String) -> PackedFloat32Array:
	var e := GameData.get_entry(&"animations", anim_id)
	if e.is_empty() or not e.has("root_motion_library"):
		return PackedFloat32Array()
	var lib := load("res://" + str(GameData.get_entry(&"animation_libraries", e.root_motion_library).path)) as AnimationLibrary
	var anim := lib.get_animation(str(e.clip))
	var track := anim.find_track(NodePath("Armature/Skeleton3D:root"), Animation.TYPE_POSITION_3D)
	var out := PackedFloat32Array()
	if track < 0:
		push_warning("CharacterMotor: piste root absente pour " + anim_id)
		return out
	var z0 := anim.position_track_interpolate(track, 0.0).z
	var t := 0.0
	while t <= anim.length + 0.0001:
		out.append(anim.position_track_interpolate(track, t).z - z0)
		t += 1.0 / 60.0
	return out

# --- Actions (interaction, ramasser, ouvrir) ----------------------------------

func start_action(anim_id: String, face_point = null) -> bool:
	if mode != Mode.GROUND or not animator.has_state(StringName(anim_id)):
		return false
	if face_point is Vector3:
		var to: Vector3 = face_point - global_position
		facing = atan2(to.x, to.z)
	mode = Mode.ACTION
	_mode_time = 0.0
	velocity = Vector3(0.0, velocity.y, 0.0)
	animator.restart(StringName(anim_id), 0.15)
	action_started.emit(anim_id)
	return true

func _process_action(delta: float, on_floor: bool) -> void:
	if not on_floor:
		velocity.y -= GRAVITY * delta
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	move_and_slide()
	animator.tick(delta)
	var move: Vector3 = intent.move
	var len := float(animator.lengths.get(animator.state, 1.0))
	if _mode_time >= len - 0.25 or (_mode_time >= minf(0.9, len * 0.5) and move.length() > 0.3):
		mode = Mode.GROUND

# --- État sérialisable ---------------------------------------------------------

func get_state() -> Dictionary:
	var p := global_position
	return {"position": [p.x, p.y, p.z], "yaw": facing, "stats": stats.get_state(),
		"equipment": equipment.get_state()}

func apply_state(s: Dictionary) -> void:
	var p: Array = s.get("position", [])
	if p.size() == 3:
		global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		reset_physics_interpolation()
	facing = float(s.get("yaw", facing))
	if s.get("stats") is Dictionary:
		stats.apply_state(s.stats)
	if s.get("equipment") is Dictionary:
		equipment.apply_state(s.equipment)
	velocity = Vector3.ZERO
