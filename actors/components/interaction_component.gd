class_name InteractionComponent
extends Area3D
## Détecte les Interactable proches et choisit la cible la plus pertinente
## (distance + alignement avec le regard). Le contrôleur appelle interact().

signal focus_changed(target: Interactable)

var focus: Interactable
var motor: CharacterMotor

func setup(owner_motor: CharacterMotor) -> void:
	motor = owner_motor
	collision_layer = 0
	collision_mask = Interactable.LAYER
	monitoring = true
	monitorable = false
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.2
	col.shape = sphere
	col.position.y = 0.9
	add_child(col)

func _physics_process(_delta: float) -> void:
	var best: Interactable = null
	var best_score := INF
	var fwd := Vector3(sin(motor.facing), 0.0, cos(motor.facing))
	for area in get_overlapping_areas():
		if not area is Interactable or not area.can_interact(motor):
			continue
		var to: Vector3 = area.global_position - motor.global_position
		to.y = 0.0
		var score := to.length() - fwd.dot(to.normalized()) * 0.6
		if score < best_score:
			best_score = score
			best = area
	if best != focus:
		focus = best
		focus_changed.emit(focus)

func interact() -> bool:
	if focus == null or not focus.can_interact(motor):
		return false
	if not focus.action_anim.is_empty() and not motor.start_action(focus.action_anim, focus.global_position):
		return false
	focus.interact(motor)
	return true
