@tool
extends EditorScript
## Run in a Godot 4 project after copying world/ and adding calibrated prefabs.
## Creates a new unsaved scene, never modifies an existing authored map.
const PLAN := "res://world/plans/reference_town.json"
const PREFABS := "res://world/prefabs/"
func _run() -> void:
	var file := FileAccess.open(PLAN, FileAccess.READ)
	if file == null:
		push_error("ETERNAL: missing plan " + PLAN)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("ETERNAL: invalid plan")
		return
	var root := Node3D.new()
	root.name = "ReferenceTown"
	var ground: Dictionary = parsed.world_bounds
	_make_box(root, "Ground", ground, -0.15, 0.3, Color("#526747"))
	for road in parsed.roads:
		_make_box(root, road.id, road, 0.03, 0.06, Color("#aa947a"))
	_make_box(root, "Plaza", parsed.plaza, 0.08, 0.08, Color("#c6b59b"))
	var missing: Array[String] = []
	for lot in parsed.lots:
		var path: String = PREFABS + str(lot.prefab) + ".tscn"
		if not ResourceLoader.exists(path, "PackedScene"):
			_make_box(root, str(lot.id) + "_PLACEHOLDER", lot, 1.5, 3.0, Color("#976b54"))
			missing.append(path)
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			missing.append(path)
			continue
		var node := packed.instantiate() as Node3D
		if node == null:
			missing.append(path)
			continue
		node.name = lot.id
		root.add_child(node)
		node.owner = root
		node.position = Vector3(float(lot.x), 0.0, float(lot.z))
		node.rotation_degrees.y = float(lot.yaw)
		node.set_meta("eternal_lot_id", lot.id)
		node.set_meta("eternal_prefab", lot.prefab)
	var out := "res://world/reference_town_generated.tscn"
	if FileAccess.file_exists(out):
		push_error("Refusing to overwrite existing generated scene: rename or remove it first.")
		root.free()
		return
	var scene := PackedScene.new()
	var result := scene.pack(root)
	if result == OK:
		result = ResourceSaver.save(scene, out)
	root.free()
	if result != OK:
		push_error("ETERNAL: failed to save scene: " + str(result))
		return
	get_editor_interface().open_scene_from_path(out)
	print("ETERNAL: generated layout. Missing prefab placements: ", missing.size(), " ", missing)
func _make_box(root: Node3D, label: String, rect: Dictionary, y: float, height: float, color: Color) -> void:
	var item := MeshInstance3D.new()
	item.name = label
	var mesh := BoxMesh.new()
	mesh.size = Vector3(float(rect.w), height, float(rect.d))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	item.mesh = mesh
	root.add_child(item)
	item.owner = root
	item.position = Vector3(float(rect.x), y, float(rect.z))
