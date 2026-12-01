extends Area3D
## Passage entre zones (entrée du donjon, sortie vers l'extérieur). Le joueur qui y entre
## déclenche un changement de zone en fondu géré par world_root (aucun chargement de scène).

signal travel_requested(zone: String, spawn: String)

@export var target_zone := ""
@export var target_spawn := ""
var _armed := false

func _ready() -> void:
	collision_layer = 1 << 4
	collision_mask = 1 << 1
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(func(b): if b is Player: _armed = true)
	# Pas de renvoi immédiat si le joueur apparaît dans le volume : il doit d'abord en sortir.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_armed = not get_overlapping_bodies().any(func(b): return b is Player)

func _on_body_entered(body: Node) -> void:
	if _armed and body is Player and not target_zone.is_empty():
		_armed = false
		travel_requested.emit(target_zone, target_spawn)
