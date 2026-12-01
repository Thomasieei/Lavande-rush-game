extends SceneTree
# Render the actual game mesh in a reusable photography studio. No screen captures of UI.
const SIZE := 512
var stage: SubViewport
var holder: Node3D
var camera: Camera3D
var failures: Array[String] = []
var report: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A graphics renderer is required. Run under Xvfb, not --headless.")
		quit(1)
		return
	stage = SubViewport.new()
	stage.size = Vector2i(SIZE, SIZE)
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage.msaa_3d = Viewport.MSAA_4X
	root.add_child(stage)
	holder = Node3D.new()
	stage.add_child(holder)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#dce8f8")
	env.ambient_light_energy = 0.95
	env_node.environment = env
	stage.add_child(env_node)
	_light(Vector3(-3, 5, 4), Color("#fff1da"), 2.1)
	_light(Vector3(4, 2, 1), Color("#b5d4ff"), 1.15)
	_light(Vector3(1, 4, -4), Color("#ffe3ae"), 1.45)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.01
	camera.far = 100.0
	stage.add_child(camera)
	camera.current = true
	var file := FileAccess.open("res://ui/item_sources.json", FileAccess.READ)
	if file == null:
		quit(1)
		return
	var entries = JSON.parse_string(file.get_as_text())
	if not entries is Array:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/eternal_items"))
	for item in entries:
		await _render_item(item)
	var out := FileAccess.open("res://ui/icon_render_report.json", FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify({"resolution":SIZE,"rendered":report,"failures":failures}, "\t"))
	print("ETERNAL icons: ", report.size(), " rendered; ", failures.size(), " failed")
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() and report.size() == entries.size() else 1)

func _light(pos: Vector3, color: Color, energy: float) -> void:
	var l := DirectionalLight3D.new()
	stage.add_child(l)
	l.position = pos
	l.look_at(Vector3.ZERO, Vector3.UP)
	l.light_color = color
	l.light_energy = energy

func _meshes(n: Node, result: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D and n.mesh != null:
		result.append(n)
	for child in n.get_children():
		_meshes(child, result)

func _render_item(item: Dictionary) -> void:
	var id := str(item.id)
	var packed := load("res://" + str(item.model)) as PackedScene
	if packed == null:
		failures.append(id + ": resource not loaded")
		return
	var node := packed.instantiate() as Node3D
	if node == null:
		failures.append(id + ": not Node3D")
		return
	holder.add_child(node)
	var meshes: Array[MeshInstance3D] = []
	_meshes(node, meshes)
	if meshes.is_empty():
		failures.append(id + ": no geometry")
		node.free()
		return
	var bounds: AABB = meshes[0].global_transform * meshes[0].get_aabb()
	for mesh in meshes:
		bounds = bounds.merge(mesh.global_transform * mesh.get_aabb())
	var span := bounds.size.length()
	if span < 0.0001:
		failures.append(id + ": degenerate geometry")
		node.free()
		return
	var center := bounds.get_center()
	var dir := Vector3(3.0, 2.0, 4.0).normalized()
	camera.position = center + dir * (span + 4.0)
	camera.look_at(center, Vector3.UP)
	# A diagonal pose uses square thumbnail space more efficiently for long upright models.
	if bounds.size.y > maxf(bounds.size.x, bounds.size.z) * 1.6:
		camera.rotate_object_local(Vector3.BACK, deg_to_rad(-34.0))
	var inv := camera.global_transform.affine_inverse()
	var half_span: float = 0.0
	for i in range(8):
		var corner: Vector3 = inv * bounds.get_endpoint(i)
		half_span = maxf(half_span, maxf(absf(corner.x), absf(corner.y)))
	camera.size = maxf(half_span * 2.0 * 1.10, 0.03)
	camera.far = maxf(100.0, span * 4.0 + 10.0)
	for frame in range(3):
		await process_frame
		await RenderingServer.frame_post_draw
	var img := stage.get_texture().get_image()
	if img == null or img.is_empty():
		failures.append(id + ": empty image")
		node.free()
		return
	img.convert(Image.FORMAT_RGBA8)
	var visible := img.get_used_rect()
	if visible.size.x < 16 or visible.size.y < 16 or visible.size.x >= SIZE or visible.size.y >= SIZE:
		failures.append(id + ": invalid alpha bounds " + str(visible))
		node.free()
		return
	var output := "res://assets/ui/eternal_items/" + id + ".png"
	var saved := img.save_png(output)
	if saved != OK:
		failures.append(id + ": PNG save failed")
	else:
		report.append({"id":id,"model":item.model,"image":output.trim_prefix("res://"),"width":SIZE,"height":SIZE,"alpha_bounds":[visible.position.x,visible.position.y,visible.size.x,visible.size.y]})
	node.free()
