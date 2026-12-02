class_name CharacterVisual
extends Node3D
## Apparence modulaire d'un personnage sur UN squelette partagé (Quaternius, 65 os).
## Pièces : corps (visible hors tenue), tenue, coiffure, pilosité faciale.
## Changer de tenue remplace seulement les maillages : le squelette et l'animation continuent.
## Le modèle regarde vers +Z ; la rotation de ce nœud donne l'orientation du personnage.

signal rebuilt

const CHARACTER_LAYER := 1 << 1
const SOCKETS := {&"hand_r": "hand_r", &"hand_l": "hand_l", &"back": "spine_03", &"head": "Head"}

var body := "male"
var hair_id := ""
var facial_id := ""
var outfit_id := ""
var hair_color := Color("#3b2a20")  # les textures de cheveux Quaternius sont en niveaux de gris, teintées ici
var skeleton: Skeleton3D
var rig_root: Node3D           # contient Armature/Skeleton3D (racine des pistes d'animation)
var sockets: Dictionary = {}   # nom -> BoneAttachment3D (armes, torches, outils à venir)
var _parts: Dictionary = {}    # catégorie -> Array[MeshInstance3D]

func build(appearance: Dictionary, outfit: String) -> void:
	body = str(appearance.get("body", "male"))
	hair_id = str(appearance.get("hair", ""))
	facial_id = str(appearance.get("facial_hair", ""))
	hair_color = Color(str(appearance.get("hair_color", hair_color.to_html())))
	set_outfit(outfit)

func set_outfit(new_outfit_id: String) -> void:
	var outfit := GameData.get_entry(&"outfits", new_outfit_id)
	if outfit.is_empty():
		push_error("CharacterVisual: tenue inconnue " + new_outfit_id)
		return
	outfit_id = new_outfit_id
	if skeleton == null:
		_create_rig(str(outfit.body_models[body]))
	_replace(&"body", str(outfit.body_models[body]))
	_replace(&"outfit", str(outfit.models[body]))
	var hair := GameData.get_entry(&"hairstyles", hair_id)
	_replace(&"hair", "" if outfit.hides_hair or hair.is_empty() else str(hair.model))
	var facial := GameData.get_entry(&"hairstyles", facial_id)
	_replace(&"facial", "" if facial.is_empty() else str(facial.model))
	_apply_hair_color()
	rebuilt.emit()

## Teinte les surfaces pileuses (coiffure, barbe, sourcils du corps) avec une copie de matériau
## partagée par personnage : une seule variante par couleur, pas un matériau par maillage.
func _apply_hair_color() -> void:
	var tinted: Dictionary = {}
	for cat in [&"hair", &"facial", &"body"]:
		for mi in _parts.get(cat, []):
			var mesh: Mesh = mi.mesh
			for i in mesh.get_surface_count():
				var mat := mesh.surface_get_material(i) as StandardMaterial3D
				if mat == null or not mat.resource_name.contains("Hair"):
					continue
				if not tinted.has(mat):
					var copy := mat.duplicate() as StandardMaterial3D
					copy.albedo_color = hair_color
					tinted[mat] = copy
				mi.set_surface_override_material(i, tinted[mat])

func set_hair(new_hair_id: String) -> void:
	hair_id = new_hair_id
	set_outfit(outfit_id)

func mesh_count() -> int:
	var n := 0
	for k in _parts:
		n += _parts[k].size()
	return n

func has_part(category: StringName) -> bool:
	return not _parts.get(category, []).is_empty()

func bone_global(bone_name: String) -> Vector3:
	var idx := skeleton.find_bone(bone_name)
	return skeleton.global_transform * skeleton.get_bone_global_pose(idx).origin

func _create_rig(base_path: String) -> void:
	rig_root = (load("res://" + base_path) as PackedScene).instantiate() as Node3D
	rig_root.name = "Rig"
	add_child(rig_root)
	skeleton = rig_root.get_node("Armature/Skeleton3D") as Skeleton3D
	# Les maillages fournis avec le squelette sont gérés comme des pièces ordinaires.
	for mi in skeleton.get_children():
		if mi is MeshInstance3D:
			mi.free()
	for socket_name in SOCKETS:
		var att := BoneAttachment3D.new()
		att.name = "Socket_" + socket_name
		att.bone_name = SOCKETS[socket_name]
		skeleton.add_child(att)
		sockets[socket_name] = att

## Objets tenus (arme en main droite, bouclier en main gauche) : modèle réel de l'objet,
## mis à l'échelle et orienté selon data/weapon_grips.json (calé en capture).
var held: Dictionary = {}      # socket -> Node3D
static var _grips: Dictionary = {}

func set_held(socket: StringName, item_id: String) -> void:
	if held.has(socket) and is_instance_valid(held[socket]):
		held[socket].queue_free()
	held.erase(socket)
	if item_id.is_empty() or not sockets.has(socket):
		return
	var item := GameData.get_entry(&"items", item_id)
	if item.is_empty():
		return
	if _grips.is_empty():
		_grips = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapon_grips.json"))
	var model := (load("res://" + str(item.model)) as PackedScene).instantiate() as Node3D
	var kind := "shield" if str(item.get("type", "")) == "shield" else "weapon"
	var g: Dictionary = _grips.get(item_id, _grips.get("_" + kind + "_" + str(item.model).get_extension(), _grips.get("_" + kind, {})))
	var holder := Node3D.new()
	holder.name = "Held_" + String(socket)
	var rot: Array = g.get("rot", [0, 0, 0])
	var pos: Array = g.get("pos", [0, 0, 0])
	holder.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot[0]), deg_to_rad(rot[1]), deg_to_rad(rot[2]))), Vector3(pos[0], pos[1], pos[2]))
	holder.scale = Vector3.ONE * float(g.get("scale", 1.0))
	holder.add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	(sockets[socket] as Node3D).add_child(holder)
	held[socket] = holder
	# Échelle réelle : la plus grande dimension de l'objet ramenée à sa taille cible (m),
	# indépendamment des unités du fichier et de l'échelle du squelette.
	var target := float(g.get("length", item.get("length", _default_length(item))))
	if target > 0.0 and is_inside_tree():
		var box := AABB()
		var first := true
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var cur := maxf(box.size.x, maxf(box.size.y, box.size.z))
		if cur > 0.001:
			holder.scale *= target / cur

static func _default_length(item: Dictionary) -> float:
	var m := str(item.model).get_file().get_basename().to_lower()
	if str(item.get("type", "")) == "shield":
		return 0.62 if m.contains("round") else 0.8
	for pair in [["claymore", 1.5], ["sword_big", 1.35], ["sword_golden", 1.1], ["sword", 1.0], ["dagger", 0.45],
			["axe_double", 1.15], ["axe_small", 0.55], ["axe", 0.8], ["hammer_double", 1.15], ["hammer", 0.75],
			["spear", 2.0], ["scythe", 1.6], ["pickaxe", 0.85]]:
		if m.contains(pair[0]):
			return pair[1]
	return 0.9

func _replace(category: StringName, path: String) -> void:
	for mi in _parts.get(category, []):
		mi.queue_free()
	_parts[category] = []
	if path.is_empty():
		return
	var src := (load("res://" + path) as PackedScene).instantiate()
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var skin: Skin = mi.skin
		mi.get_parent().remove_child(mi)
		mi.owner = null
		mi.name = "%s_%s" % [category, mi.name]
		skeleton.add_child(mi)
		mi.skin = skin
		mi.skeleton = NodePath("..")
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.layers = 1 | CHARACTER_LAYER   # lumière d'appoint des personnages (couche 2 seulement)
		# Niveaux de détail : cheveux et barbe disparaissent au-delà de 26 m (invisibles à
		# cette distance), le personnage entier au-delà de 95 m.
		mi.visibility_range_end = 26.0 if category in [&"hair", &"facial"] else 95.0
		mi.visibility_range_end_margin = 2.0
		_parts[category].append(mi)
	src.free()
