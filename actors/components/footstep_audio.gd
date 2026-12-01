class_name FootstepAudio
extends AudioStreamPlayer3D
## Pas du personnage selon le sol (méta « surface » du corps physique touché) : herbe, pierre,
## bois. Cadence calée sur la distance parcourue (foulée selon l'allure), variations aléatoires
## de hauteur et de volume, aucun son en l'air. Échantillons Kenney (CC0) déjà importés.

const DIR := "res://assets/audio/impacts/Audio/"
const SETS := {"grass": "footstep_grass_00%d.ogg", "stone": "footstep_concrete_00%d.ogg", "wood": "footstep_carpet_00%d.ogg"}
const STRIDE := {&"walk": 0.72, &"jog": 1.35, &"sprint": 1.9}

var motor: CharacterMotor
var _streams := {}
var _dist := 0.0
var _last := Vector3.ZERO
var _rng := RandomNumberGenerator.new()

func setup(m: CharacterMotor) -> void:
	motor = m
	max_polyphony = 2
	unit_size = 6.0
	max_distance = 28.0
	attenuation_filter_cutoff_hz = 12000.0
	position.y = 0.05
	for k in SETS:
		var arr := []
		for i in 5:
			arr.append(load(DIR + SETS[k] % i))
		_streams[k] = arr
	_last = m.global_position

func _physics_process(_delta: float) -> void:
	if motor == null:
		return
	var pos := motor.global_position
	var moved := Vector2(pos.x - _last.x, pos.z - _last.z).length()
	_last = pos
	if not motor.is_on_floor() or not STRIDE.has(motor.gait):
		_dist = 0.0 if not motor.is_on_floor() else _dist
		return
	_dist += moved
	if _dist >= float(STRIDE[motor.gait]):
		_dist = 0.0
		_play(_surface())

func _surface() -> String:
	var q := PhysicsRayQueryParameters3D.create(motor.global_position + Vector3.UP * 0.3, motor.global_position - Vector3.UP * 0.6, 1, [motor.get_rid()])
	var hit := motor.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "grass"
	var s := str((hit.collider as Object).get_meta("surface", "grass"))
	return s if _streams.has(s) else "grass"

func _play(surface: String) -> void:
	var arr: Array = _streams[surface]
	stream = arr[_rng.randi() % arr.size()]
	pitch_scale = _rng.randf_range(0.9, 1.1) * (0.85 if surface == "wood" else 1.0)
	volume_db = _rng.randf_range(-9.0, -6.0) + (2.0 if motor.gait == &"sprint" else 0.0)
	play()
