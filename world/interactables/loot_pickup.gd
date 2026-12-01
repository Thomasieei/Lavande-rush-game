class_name LootPickup
extends Node3D
## Butin au sol : petite bourse ou objet réel qui tourne, colonne de lumière à la couleur de
## la meilleure rareté. Ramassé automatiquement en passant dessus (ou par interaction).
## Les butins uniques passent par RPG.grant_reward (registre) : jamais donnés deux fois.

const PICK_RADIUS := 1.4

var items: Dictionary = {}
var coins := 0
var reward_id := ""
var _visual: Node3D
var _t := 0.0
var _check := 0.0

static func drop(parent: Node, pos: Vector3, its: Dictionary, money: int, rid: String) -> LootPickup:
	if not rid.is_empty() and RPG.reward_claimed(rid):
		return null
	var p := LootPickup.new()
	p.items = its
	p.coins = money
	p.reward_id = rid
	parent.add_child(p)
	p.global_position = pos + Vector3.UP * 0.25
	return p

func _ready() -> void:
	var best := "common"
	var order := ["common", "uncommon", "rare", "epic", "legendary"]
	var model_path := "res://assets/props/Exports/glTF/Pouch_Large.gltf"
	for id in items:
		var e := GameData.get_entry(&"items", id)
		if order.find(str(e.get("rarity", "common"))) >= order.find(best):
			best = str(e.get("rarity", "common"))
			if items.size() == 1 or best in ["rare", "epic"]:
				model_path = "res://" + str(e.model)
	if items.is_empty():
		model_path = "res://assets/props/Exports/glTF/Coin_Pile.gltf"
	_visual = Node3D.new()
	add_child(_visual)
	var m := (load(model_path) as PackedScene).instantiate() as Node3D
	_visual.add_child(m)
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var sz := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if sz > 0.0001:
		_visual.scale = Vector3.ONE * (0.45 / sz)
	var col := Color(str(RPG.progression.rarity_colors.get(best, "#ffffff")))
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.22
	cyl.height = 2.2
	beam.mesh = cyl
	var mat := VfxLibrary.fx_material(col, 2, 0.9)
	mat.set_shader_parameter("life", 1.0)
	beam.material_override = mat
	beam.position.y = 1.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.7
	l.omni_range = 2.5
	l.position.y = 0.5
	add_child(l)
	add_to_group(&"loot")

func _process(delta: float) -> void:
	_t += delta
	_visual.rotation.y = _t * 1.6
	_visual.position.y = 0.12 + sin(_t * 2.4) * 0.06

func _physics_process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.15
	var tree := get_tree()
	for n in tree.get_nodes_in_group(&"combatant"):
		var c := n as Combatant
		if c and c.faction == &"player" and not c.dead and c.actor.global_position.distance_to(global_position) < PICK_RADIUS:
			collect()
			return

func collect() -> bool:
	var ok := false
	if not reward_id.is_empty():
		ok = RPG.grant_reward(reward_id, {"items": items, "coins": coins})
	else:
		ok = true
		for id in items.keys():
			if RPG.add_item(id, int(items[id]), "loot"):
				items.erase(id)
			else:
				ok = false
		if coins > 0:
			RPG.add_coins(coins, "loot")
			coins = 0
	if ok:
		Sfx.at("coins" if items.is_empty() else "pickup", global_position, -2.0)
		var names := []
		for id in items:
			names.append("%s ×%d" % [GameData.get_entry(&"items", id).name, int(items[id])])
		EventBus.notify.emit("Butin ramassé", "loot")
		queue_free()
	else:
		EventBus.notify.emit("Inventaire plein", "warning")
		_check = 2.0
	return ok
