class_name HarvestNode
extends Interactable
## Plante ou champignon à cueillir : donne la ressource, disparaît, repousse après un délai.

var item_id := "res_herb"
var regrow_s := 120.0
var model: Node3D
var _ready_at := 0.0

func configure(item: String, model_path: String, scale_m: float) -> void:
	item_id = item
	prompt = "Cueillir : %s" % GameData.get_entry(&"items", item).get("name", item)
	action_anim = "pick_up"
	radius = 1.1
	model = (load(model_path) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * scale_m
	add_child(model)
	# Petit éclat doré : la ressource se repère de loin sans icône flottante.
	var glint := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.25, 0.25)
	glint.mesh = q
	var m := VfxLibrary.fx_material(Color(1.0, 0.95, 0.6), 3, 1.6)
	m.set_shader_parameter("life", 1.0)
	glint.material_override = m
	glint.position.y = 0.55
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glint)

func _ready() -> void:
	super()
	interacted.connect(_on_harvest)

func can_interact(_actor: Node) -> bool:
	return Combatant.clock() >= _ready_at

func _process(_d: float) -> void:
	visible = Combatant.clock() >= _ready_at

func _on_harvest(_actor: Node) -> void:
	if RPG.add_item(item_id, 1, "harvest"):
		Sfx.at("harvest", global_position, -2.0)
		EventBus.notify.emit("+1 %s" % GameData.get_entry(&"items", item_id).name, "item")
		_ready_at = Combatant.clock() + regrow_s
	else:
		EventBus.notify.emit("Inventaire plein", "warning")
