extends SceneTree
# Headless resource and scene test only. Does not approve visual quality.
func _initialize() -> void:
	call_deferred("_validate")
func _validate() -> void:
	var failures: Array[String] = []
	var file := FileAccess.open("res://world/prefabs_draft/catalog.json", FileAccess.READ)
	if file == null:
		push_error("Missing prefab catalog")
		quit(1)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Array:
		push_error("Invalid prefab catalog")
		quit(1)
		return
	var checked := 0
	for entry in parsed:
		var path: String = "res://" + str(entry["path"])
		var packed := load(path) as PackedScene
		if packed == null:
			failures.append("Cannot load " + path)
			continue
		var node := packed.instantiate() as Node3D
		if node == null:
			failures.append("Cannot instantiate " + path)
			continue
		var geo := node.get_node_or_null("Geometry")
		var col := node.get_node_or_null("Collision")
		var points := node.get_node_or_null("ActivityPoints")
		if geo == null or col == null or points == null:
			failures.append("Missing structural nodes: " + path)
		else:
			if geo.get_child_count() != int(entry["module_instances"]):
				failures.append("Geometry count mismatch: " + path)
			if col.get_child_count() != int(entry["collision_shapes"]):
				failures.append("Collider count mismatch: " + path)
			for marker in entry["activity_points"]:
				if not points.has_node(NodePath(str(marker))):
					failures.append("Missing activity point " + str(marker) + ": " + path)
		node.free()
		checked += 1
	for shader_name in ["water_mobile", "terrain_mobile", "foliage_wind", "portal_mobile"]:
		var shader := load("res://assets/shaders/" + shader_name + ".gdshader") as Shader
		if shader == null:
			failures.append("Cannot load shader " + shader_name)
	for failure in failures:
		push_error(failure)
	print("ETERNAL headless scene test: ", checked, " draft scenes; ", failures.size(), " failures. Visual review still required.")
	quit(0 if failures.is_empty() and checked == parsed.size() else 1)
