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
	# Caméra placée à chaque image depuis la position interpolée de la cible : on désactive
	# l'interpolation physique de Godot sur ce nœud (sinon double lissage et avertissement).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 62.0
	camera.near = 0.08
	camera.far = 500.0
	add_child(camera)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	var goal := _safe_pivot(_target_point())
	_pivot = goal if snap else _pivot.lerp(goal, 1.0 - exp(-FOLLOW_SHARPNESS * delta))
	_pivot = _safe_pivot(_pivot)
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var back := rot * Vector3(0, 0, 1)
	var free_dist := _free_distance(_pivot, back, zoom)
	if free_dist < current_distance or snap:
		current_distance = free_dist      # rentre immédiatement : jamais dans un mur
	else:
		current_distance = minf(free_dist, current_distance + RETURN_SPEED * delta)
	current_distance = minf(current_distance, zoom)
	global_position = _pivot
	camera.global_transform = Transform3D(rot, _pivot + back * maxf(current_distance, 0.3))
	# Secousse d'impact : petite, amortie, décalage latéral/vertical seulement (jamais dans un mur).
	if _shake > 0.001:
		_shake_t += delta * 38.0
		var off := Vector3(sin(_shake_t * 1.3), cos(_shake_t * 1.7), 0.0) * _shake
		camera.position += camera.transform.basis * off * 0.5
		_shake = move_toward(_shake, 0.0, delta * 0.9)

var _shake := 0.0
var _shake_t := 0.0

func shake(amount: float) -> void:
	_shake = clampf(maxf(_shake, amount), 0.0, 0.3)

## Le pivot (épaules) peut se retrouver dans un mur ou un plafond bas : on le ramène
## sur la ligne libre qui part du centre du corps (toujours dégagé, dans la capsule).
func _safe_pivot(p: Vector3) -> Vector3:
	if target == null:
		return p
	var space := get_world_3d().direct_space_state
	var center := target.get_global_transform_interpolated().origin + Vector3.UP * 0.9
	var ray := PhysicsRayQueryParameters3D.create(center, p, 1, exclude)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return p
	var dir := (p - center).normalized()
	return center + dir * maxf(0.0, center.distance_to(hit.position) - PROBE_RADIUS)

## Distance libre derrière le pivot. Lancer de sphère ; si la sphère chevauche déjà
## un décor au départ (coin étroit), repli sur un rayon avec marge.
func _free_distance(from: Vector3, dir: Vector3, length: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.exclude = exclude
	q.collision_mask = 1
	if space.intersect_shape(q, 1).is_empty():
		q.motion = dir * length
		var frac := space.cast_motion(q)
		return length * frac[0] if frac.size() > 0 else length
	var ray := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1, exclude)
	var hit := space.intersect_ray(ray)
	return length if hit.is_empty() else maxf(0.0, from.distance_to(hit.position) - 0.12)
