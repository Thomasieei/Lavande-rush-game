class_name Interactable
extends Area3D
## Point d'interaction du monde (coffre, levier, porte, PNJ...). Détecté par
## InteractionComponent ; l'effet concret est branché sur le signal `interacted`.
## La logique serveur (objets, monnaie) passera par un service autoritaire à l'étape 7.

signal interacted(actor: Node)

const LAYER := 1 << 4   # couche 5 : interactions (n'entre pas en collision physique)

@export var prompt := "Interagir"
@export var action_anim := "interact"   # ID de la table animations
@export var interaction_id := ""        # ID stable pour la sauvegarde
@export var repeatable := true
@export var radius := 1.4

var uses := 0

func _ready() -> void:
	collision_layer = LAYER
	collision_mask = 0
	monitoring = false
	monitorable = true
	if get_child_count() == 0 or not _has_shape():
		var col := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = radius
		col.shape = sphere
		col.position.y = 0.9
		add_child(col)

func can_interact(_actor: Node) -> bool:
	return repeatable or uses == 0

func interact(actor: Node) -> void:
	uses += 1
	interacted.emit(actor)

func _has_shape() -> bool:
	for c in get_children():
		if c is CollisionShape3D:
			return true
	return false
