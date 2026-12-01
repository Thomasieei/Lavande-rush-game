extends SceneTree
## Construit les prefabs de bâtiments fusionnés à partir de world/prefabs/specs.json.
## Usage : godot --headless --path . --script tools/build_prefabs.gd [-- specs.json [ids...]]
## Sortie : world/prefabs/<id>.scn (binaire compressé, maillages fusionnés intégrés)
## Les modules MegaKit ne sont pas modifiés ; seules leurs copies fusionnées sont enregistrées.

const OUT := "res://world/prefabs/"
const NEAR := 38.0   # au-delà : HLOD une surface (texture échantillonnée en couleurs de sommets)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var specs_path: String = args[0] if args.size() > 0 else "res://world/prefabs/specs.json"
	var only := args.slice(1)
	var specs: Array = JSON.parse_string(FileAccess.get_file_as_string(specs_path))
	var report := []
	for s in specs:
		if not only.is_empty() and not only.has(str(s.id)):
			continue
		report.append(await _build_one(s))
	for r in report:
		print("PREFAB %-14s far %6d tri %6d surf %2d (coque %d, intérieur %d, détail %d) collisions %d points %d" % [
			r.id, r.far_tris, r.tris, r.surfaces, r.shell_tris, r.interior_tris, r.detail_tris, r.shapes, r.points])
	quit(0)

func _build_one(s: Dictionary) -> Dictionary:
	var builder := BuildingBuilder.new()
	var root := builder.build(s)
	get_root().add_child(root)
	await process_frame
	var frame := root.get_node("Frame") as Node3D
	# HLOD lointain, cuit avant la fusion (les groupes sont libérés ensuite).
	var far_mat := StandardMaterial3D.new()
	far_mat.resource_name = "building_far"
	far_mat.vertex_color_use_as_albedo = true
	far_mat.vertex_color_is_srgb = true
	far_mat.roughness = 0.92
	var far_mesh := BuildingBuilder.bake_far([frame.get_node("Shell"), frame.get_node("Detail"), frame.get_node("Doors")], frame, far_mat)
	far_mesh.resource_name = "%s_far" % s.id
	var stats := {"id": s.id, "tris": 0, "surfaces": 0, "shell_tris": 0, "interior_tris": 0, "detail_tris": 0}
	# Coque et détails partagent les mêmes matériaux et la même portée : un seul maillage
	# (une surface par matériau au lieu de deux).
	var detail := frame.get_node("Detail") as Node3D
	stats.detail_tris = 0
	for c in detail.get_children():
		var xf: Transform3D = (c as Node3D).transform
		detail.remove_child(c)
		frame.get_node("Shell").add_child(c)
		(c as Node3D).transform = detail.transform * xf
	for part in [["Shell", NEAR, "shell"], ["Interior", 22.0, "interior"], ["Detail", NEAR, "detail"]]:
		var group := frame.get_node(part[0]) as Node3D
		if group.get_child_count() == 0:
			group.free()
			continue
		var mesh := BuildingBuilder.merge(group, frame)
		mesh.resource_name = "%s_%s" % [s.id, part[2]]
		var mi := MeshInstance3D.new()
		mi.name = part[0] + "Mesh"
		mi.mesh = mesh   # intégré au .scn (un seul fichier : pas de dépendances chargées en parallèle)
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if part[1] > 0.0:
			mi.visibility_range_end = part[1]
			mi.visibility_range_end_margin = 4.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if part[2] == "interior" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		frame.add_child(mi)
		frame.move_child(mi, 0)
		group.free()
		var t := _tris(mesh)
		stats.tris += t
		stats[part[2] + "_tris"] = t
		stats.surfaces += mesh.get_surface_count()
	var far := MeshInstance3D.new()
	far.name = "FarMesh"
	far.mesh = far_mesh
	far.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	far.visibility_range_begin = NEAR
	far.visibility_range_begin_margin = 4.0
	far.lod_bias = 0.2   # vu à 38 m et plus : simplification agressive, silhouette conservée
	frame.add_child(far)
	stats.far_tris = _tris(far_mesh)
	for d in frame.get_node("Doors").find_children("*", "MeshInstance3D", true, false):
		(d as MeshInstance3D).visibility_range_end = NEAR
		(d as MeshInstance3D).visibility_range_end_margin = 4.0
	if bool(s.get("enterable", false)):
		# Éclairage intérieur chaud : 1 à 2 lumières sans ombre, coupées au-delà de 24 m.
		var n_lights := 2 if float(s.length) >= 10.0 else 1
		for li in n_lights:
			var l := OmniLight3D.new()
			l.name = "InteriorLight%d" % li
			l.light_color = Color(1.0, 0.72, 0.42)
			l.light_energy = 1.1
			l.omni_range = 6.5
			l.omni_attenuation = 1.2
			var zl := 0.0 if n_lights == 1 else (-0.25 + 0.5 * li) * float(s.length)
			l.position = Vector3(0, 2.4, zl)
			l.distance_fade_enabled = true
			l.distance_fade_begin = 20.0
			l.distance_fade_length = 4.0
			frame.add_child(l)
		var vol := Area3D.new()
		vol.name = "InteriorVolume"
		vol.set_script(load("res://world/interactables/interior_volume.gd"))
		var cs := CollisionShape3D.new()
		var vb := BoxShape3D.new()
		vb.size = Vector3(float(s.gable_width) - 0.8, float(s.get("floors", 1)) * 3.0, float(s.length) - 0.8)
		cs.shape = vb
		cs.position = Vector3(0, vb.size.y * 0.5, 0)
		vol.add_child(cs)
		frame.add_child(vol)
	if not bool(s.get("enterable", false)):
		var occ := OccluderInstance3D.new()
		occ.name = "Occluder"
		var box := BoxOccluder3D.new()
		box.size = Vector3(float(s.gable_width) - 0.6, float(s.get("floors", 1)) * 3.0 - 0.2, float(s.length) - 0.6)
		occ.occluder = box
		occ.position = Vector3(0, box.size.y * 0.5, 0)
		frame.add_child(occ)
	stats.shapes = frame.get_node("Collision").get_child_count() + frame.get_node("CameraBlock").get_child_count()
	stats.points = frame.get_node("ActivityPoints").get_child_count()
	root.set_meta("prefab_id", s.id)
	root.set_meta("role", s.get("role", s.id))
	_own(root, root)
	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, OUT + "%s.scn" % s.id, ResourceSaver.FLAG_COMPRESS)
	root.queue_free()
	await process_frame
	return stats

func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		if c.has_meta("runtime"):
			continue
		c.owner = owner_node
		# Les portes contiennent des instances de modules : on garde leur scène liée.
		if c.scene_file_path.is_empty():
			_own(c, owner_node)

func _tris(m: Mesh) -> int:
	var t := 0
	for i in m.get_surface_count():
		var arr := m.surface_get_arrays(i)
		t += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if arr[Mesh.ARRAY_INDEX] != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return t
