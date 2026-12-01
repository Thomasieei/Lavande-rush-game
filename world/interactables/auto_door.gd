extends Node3D
## Porte qui s'ouvre à l'approche d'un personnage (joueur ou PNJ, couche 2) et se referme
## derrière lui. Pivot = charnière ; le battant tourne vers l'intérieur. Collision active
## seulement porte fermée. Sauvegarde inutile : l'état dépend de la présence.

const OPEN_ANGLE := -100.0
const RADIUS := 2.4

var _area: Area3D
var _blocker: AnimatableBody3D
var _blocker_shape: CollisionShape3D
var _open := 0.0
var _target := 0.0
var _base_yaw := 0.0

func _ready() -> void:
	_base_yaw = rotation_degrees.y
	# Les nœuds créés ici n'appartiennent qu'à l'exécution : jamais enregistrés par les outils
	# de cuisson (meta « runtime »), sinon un second battant fermé resterait dans la scène.
	for c in get_children():
		if c.has_meta("runtime"):
			c.free()
	_area = Area3D.new()
	_area.set_meta("runtime", true)
	_area.collision_layer = 0
	_area.collision_mask = 1 << 1
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = RADIUS
	cs.shape = sp
	cs.position = Vector3(0.53, 1.0, 0)
	_area.add_child(cs)
	add_child(_area)
	_blocker = AnimatableBody3D.new()
	_blocker.set_meta("runtime", true)
	_blocker.collision_layer = 1
	var bc := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.1, 2.3, 0.12)
	bc.shape = bx
	bc.position = Vector3(0.53, 1.15, 0)
	_blocker.add_child(bc)
	_blocker_shape = bc
	add_child(_blocker)

func is_open() -> bool:
	return _open > 0.6

func _physics_process(delta: float) -> void:
	_target = 1.0 if _area.has_overlapping_bodies() else 0.0
	_open = move_toward(_open, _target, delta * 2.6)
	var eased := _open * _open * (3.0 - 2.0 * _open)
	rotation_degrees.y = _base_yaw + OPEN_ANGLE * eased
	_blocker_shape.disabled = _open > 0.05   # porte entrouverte : passage libre, pas de poussée
