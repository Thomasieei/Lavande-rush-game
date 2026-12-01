class_name CharacterVisual
extends Node3D
## Apparence modulaire d'un personnage sur UN squelette partagé (Quaternius, 65 os).
## Pièces : corps (visible hors tenue), tenue, coiffure, pilosité faciale.
## Changer de tenue remplace seulement les maillages : le squelette et l'animation continuent.
## Le modèle regarde vers +Z ; la rotation de ce nœud donne l'orientation du personnage.

signal rebuilt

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
		_parts[category].append(mi)
	src.free()
