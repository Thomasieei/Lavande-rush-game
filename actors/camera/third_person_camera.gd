class_name ThirdPersonCamera
extends Node3D
## Caméra troisième personne : rotation libre (doigt/souris), zoom (pincement/molette),
## suivi lissé sur la position interpolée de la cible, anti-traversée des décors par
## lancer de sphère (rentre vite, ressort lentement : pas de tremblement).
## Sensibilité : Settings.camera_sensitivity.

const PITCH_MIN := -1.15
const PITCH_MAX := 0.55
const ZOOM_MIN := 1.6
const ZOOM_MAX := 7.5
const PIVOT_HEIGHT := 1.55
const PROBE_RADIUS := 0.22
const FOLLOW_SHARPNESS := 16.0
const RETURN_SPEED := 4.0          # m/s quand l'obstacle disparaît

var target: Node3D
var yaw := PI                      # derrière un modèle qui regarde +Z
var pitch := -0.32
var zoom := 4.2
var exclude: Array[RID] = []
var camera: Camera3D
var current_distance := 4.2
var _pivot := Vector3.ZERO
var _shape := SphereShape3D.new()

func _ready() -> void:
	top_level = true
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 62.0
	camera.near = 0.08
	camera.far = 500.0
	add_child(camera)
	camera.make_current()
	_shape.radius = PROBE_RADIUS
	process_priority = 100  # après le personnage

func attach(new_target: Node3D, collision_rids: Array[RID]) -> void:
	target = new_target
	exclude = collision_rids
	_pivot = _target_point()
	current_distance = zoom
	_update_camera(0.0, true)

func rotate_by(screen_delta: Vector2) -> void:
	var k := 0.0055 * Settings.camera_sensitivity
	yaw -= screen_delta.x * k
	pitch = clampf(pitch - screen_delta.y * k, PITCH_MIN, PITCH_MAX)

func zoom_by(factor: float) -> void:
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)

## Base horizontale de la caméra pour convertir le joystick en direction monde.
func flat_basis() -> Basis:
	return Basis(Vector3.UP, yaw)

func _target_point() -> Vector3:
	var p := target.get_global_transform_interpolated().origin if target is Node3D else Vector3.ZERO
	return p + Vector3.UP * PIVOT_HEIGHT

func _process(delta: float) -> void:
	if target == null:
		return
	_update_camera(delta, false)

func _update_camera(delta: float, snap: bool) -> void:
	var goal := _target_point()
	_pivot = goal if snap else _pivot.lerp(goal, 1.0 - exp(-FOLLOW_SHARPNESS * delta))
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var back := rot * Vector3(0, 0, 1)
	var wanted := zoom
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform = Transform3D(Basis.IDENTITY, _pivot)
	q.motion = back * zoom
	q.exclude = exclude
	q.collision_mask = 1
	var frac := space.cast_motion(q)
	var free_dist := zoom * frac[0] if frac.size() > 0 else zoom
	if free_dist < current_distance or snap:
		current_distance = free_dist      # rentre immédiatement : jamais dans un mur
	else:
		current_distance = minf(free_dist, current_distance + RETURN_SPEED * delta)
	current_distance = minf(current_distance, wanted)
	global_position = _pivot
	camera.global_transform = Transform3D(rot, _pivot + back * maxf(current_distance, 0.3))
