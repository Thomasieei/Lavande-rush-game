class_name VfxLibrary
extends RefCounted
## Effets visuels de combat, tous procéduraux et légers (aucune texture, peu de particules,
## matériaux partagés, nœuds libérés automatiquement). Lisibles sur petit écran.

static var _fx_shader: Shader
static var _tele_shader: Shader
static var _mats := {}
static var _arc_mesh: ArrayMesh
static var _quad: QuadMesh
static var _plane: PlaneMesh

static func _scene_root() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.current_scene if tree else null

static func fx_material(color: Color, mode: int, intensity := 2.0) -> ShaderMaterial:
	if _fx_shader == null:
		_fx_shader = load("res://assets/shaders/fx_additive.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _fx_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("intensity", intensity)
	return m

## Arc de traînée (demi-anneau) : passe devant l'acteur pendant la fenêtre d'impact.
static func _arc() -> ArrayMesh:
	if _arc_mesh:
		return _arc_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 18
	for i in seg:
		for k in 2:
			pass
	for i in seg:
		var a0 := lerpf(-1.3, 1.3, float(i) / seg)
		var a1 := lerpf(-1.3, 1.3, float(i + 1) / seg)
		var r0 := 0.55
		var r1 := 1.0
		var p := [Vector3(sin(a0) * r0, 0, cos(a0) * r0), Vector3(sin(a0) * r1, 0, cos(a0) * r1), Vector3(sin(a1) * r1, 0, cos(a1) * r1), Vector3(sin(a1) * r0, 0, cos(a1) * r0)]
		var u0 := float(i) / seg
		var u1 := float(i + 1) / seg
		var uv := [Vector2(u0, 0), Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[idx])
			st.add_vertex(p[idx])
	_arc_mesh = st.commit()
	return _arc_mesh

static func slash(actor: Node3D, facing: float, reach: float, tilt_deg: float, color := Color(1.0, 0.86, 0.6), heavy := false) -> void:
	var root := _scene_root()
	if root == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _arc()
	var m := fx_material(color, 0, 2.6 if heavy else 1.8)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var b := Basis(Vector3.UP, facing) * Basis(Vector3.FORWARD, deg_to_rad(tilt_deg))
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * (reach + 0.3)), actor.global_position + Vector3.UP * 1.15)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("life", v), 1.0, 0.0, 0.2 if not heavy else 0.3)
	tw.tween_callback(mi.queue_free)

static func burst(pos: Vector3, color: Color, amount := 14, speed := 4.0, size := 0.07, lifetime := 0.35) -> void:
	var root := _scene_root()
	if root == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	p.mesh = q
	var m := fx_material(color, 3, 3.0)
	m.set_shader_parameter("life", 1.0)
	p.material_override = m
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	root.get_tree().create_timer(lifetime + 0.2).timeout.connect(p.queue_free)

static func hit(pos: Vector3, result: String, element := "") -> void:
	match result:
		"blocked", "guard_break":
			burst(pos, Color(1.0, 0.9, 0.6), 10, 3.5, 0.06)
		"parried":
			burst(pos, Color(0.7, 0.9, 1.0), 22, 5.5, 0.08)
			ring(pos, 1.4, Color(0.6, 0.85, 1.0), 0.3)
		"iframe":
			pass
		_:
			if element == "fire":
				burst(pos, Color(1.0, 0.45, 0.1), 24, 5.0, 0.1, 0.5)
			else:
				burst(pos, Color(1.0, 0.75, 0.45), 14, 4.0, 0.07)

static func ring(pos: Vector3, radius: float, color: Color, duration: float, flat := true) -> void:
	var root := _scene_root()
	if root == null:
		return
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2, 2)
	var mi := MeshInstance3D.new()
	mi.mesh = _plane
	var m := fx_material(color, 1, 2.2)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos + Vector3.UP * 0.06
	mi.scale = Vector3.ONE * 0.2
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3.ONE * radius, duration)
	tw.tween_method(func(v: float): m.set_shader_parameter("life", v), 1.0, 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)

static func heal(actor: Node3D) -> void:
	ring(actor.global_position, 1.3, Color(0.5, 1.0, 0.6), 0.7)
	burst(actor.global_position + Vector3.UP * 0.4, Color(0.7, 1.0, 0.6), 24, 2.5, 0.08, 0.9)
	Sfx.at("heal", actor.global_position, -2.0, 0.0)

static func level_up(actor: Node3D) -> void:
	ring(actor.global_position, 2.2, Color(1.0, 0.85, 0.4), 1.0)
	burst(actor.global_position + Vector3.UP, Color(1.0, 0.85, 0.4), 40, 4.0, 0.09, 1.0)

## Zone d'attaque annoncée au sol (gardien) : se remplit jusqu'à l'impact puis s'efface.
static func telegraph(pos: Vector3, facing: float, shape: int, size: Vector2, duration: float, color := Color(1.0, 0.25, 0.12)) -> Node3D:
	var root := _scene_root()
	if root == null:
		return null
	if _tele_shader == null:
		_tele_shader = load("res://assets/shaders/telegraph.gdshader")
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	if shape == 2:
		pm.center_offset = Vector3(0, 0, size.y * 0.5)
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = _tele_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("shape", shape)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, facing), pos + Vector3.UP * 0.05)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("progress", v), 0.0, 1.0, maxf(duration, 0.05))
	tw.tween_interval(0.25)
	tw.tween_callback(mi.queue_free)
	return mi

## Disparition d'un corps vaincu : il s'enfonce doucement puis est libéré.
static func sink_and_free(node: Node3D, delay := 4.0) -> void:
	var tw := node.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(node, "position:y", node.position.y - 1.6, 2.5)
	tw.tween_callback(node.queue_free)
