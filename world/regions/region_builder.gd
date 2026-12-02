class_name RegionBuilder
extends RefCounted
## Fabrique la scène figée d'une région extérieure depuis layout.json + le plan du bourg.
## Sorties : relief en tuiles (maillage + collision trimesh), bourg (prefabs aux lots du plan,
## place pavée, fontaine, marché, portes, clôtures), champs, ruisseau, étang, pont, forêt et herbe
## en MultiMesh par tuiles avec distance de visibilité, points d'activité, itinéraires,
## limites du monde, navigation cuite. Tout est déterministe (graine du layout).

const NATURE := "res://assets/nature/glTF/"
const PROPS := "res://assets/props/Exports/glTF/"
const ARCH := "res://assets/architecture/glTF/"
const CHUNK := 96.0
const VEG_CHUNK := 128.0

var L: Dictionary
var plan: Dictionary
var specs := {}
var root: Node3D
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var stats := {}
var _mesh_cache := {}
var _segments: Array = []     # [a, b, half_width, kind] (chemins hors bourg + routes du plan)
var _extra_veg := {}          # arbres posés par l'aménagement des parcelles
var _yard_fences: Array[Transform3D] = []
var _yard_crops: Array[Transform3D] = []

func build(layout: Dictionary, town_plan: Dictionary, prefab_specs: Array) -> Node3D:
	L = layout
	plan = town_plan
	for s in prefab_specs:
		specs[s.id] = s
	rng.seed = int(L.seed)
	noise.seed = int(L.seed)
	noise.frequency = float(L.noise.freq)
	noise.fractal_octaves = 3
	root = Node3D.new()
	root.name = "Region_" + str(L.id)
	root.set_meta("region_id", L.id)
	_collect_segments()
	_collect_pads()
	_build_terrain()
	_build_water()
	_build_town()
	_build_fields()
	_build_landmarks()
	_build_vegetation()
	_build_points()
	_build_bounds()
	return root

# --- Relief ------------------------------------------------------------------------

func _collect_segments() -> void:
	for p in L.paths:
		var pts: Array = p.pts
		for i in pts.size() - 1:
			_segments.append([Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1]), float(p.w) * 0.5, p.kind])
	for r in plan.roads:
		var c := Vector2(r.x, r.z)
		var hw := Vector2(r.w, r.d) * 0.5
		if hw.x > hw.y:
			_segments.append([c - Vector2(hw.x, 0), c + Vector2(hw.x, 0), hw.y * 0.55, "street"])
		else:
			_segments.append([c - Vector2(0, hw.y), c + Vector2(0, hw.y), hw.x * 0.55, "street"])

static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func path_dist(p: Vector2, kinds := []) -> float:
	var best := INF
	for s in _segments:
		if kinds.is_empty() or kinds.has(s[3]):
			best = minf(best, seg_dist(p, s[0], s[1]) - float(s[2]))
	return best

func stream_info(p: Vector2) -> Vector2:
	## (distance au lit, profondeur locale)
	var best := Vector2(INF, 0)
	var pts: Array = L.stream
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		var d := seg_dist(p, a, b)
		var w := lerpf(float(pts[i][2]), float(pts[i + 1][2]), 0.5)
		if d - w * 0.5 < best.x:
			best = Vector2(d - w * 0.5, lerpf(float(pts[i][3]), float(pts[i + 1][3]), 0.5))
	return best

## Plateformes de lots : chaque parcelle est aplanie à la hauteur de son bâtiment (le sol ne
## traverse plus les planchers), avec un raccord doux de PAD_BLEND mètres vers le relief naturel.
const PAD_BLEND := 4.0
const PAD_SINK := 0.12
var _pads: Array = []

func _collect_pads() -> void:
	_pads.clear()
	for lot in plan.lots:
		var c := building_center(lot)
		_pads.append({"x": float(lot.x), "z": float(lot.z), "yaw": deg_to_rad(float(lot.yaw)),
			"hw": float(lot.w) * 0.5, "hd": float(lot.d) * 0.5, "y": _height_raw(c.x, c.z)})

## Centre du bâtiment dans son lot (façade alignée sur la rue, 2,6 m de recul).
func building_center(lot: Dictionary) -> Vector3:
	var s: Dictionary = specs[lot.prefab]
	var eave_front: bool = str(s.door.side) in ["right", "left"]
	var depth := float(s.gable_width) if eave_front else float(s.length)
	var yaw := deg_to_rad(float(lot.yaw))
	var front := Vector3(sin(yaw), 0, cos(yaw))
	return Vector3(lot.x, 0, lot.z) + front * (float(lot.d) * 0.5 - depth * 0.5 - 2.6)

## Distance (m) au lot le plus proche (0 à l'intérieur) et proximité de sa façade avant.
func _pad_local(pad: Dictionary, x: float, z: float) -> Vector2:
	var dx := x - float(pad.x)
	var dz := z - float(pad.z)
	var yaw: float = pad.yaw
	return Vector2(dx * cos(yaw) - dz * sin(yaw), dx * sin(yaw) + dz * cos(yaw))

func _pad_dist(x: float, z: float) -> float:
	var best := INF
	for pad in _pads:
		var l := _pad_local(pad, x, z).abs()
		var e := Vector2(maxf(l.x - float(pad.hw), 0.0), maxf(l.y - float(pad.hd), 0.0))
		best = minf(best, e.length())
	return best

## Distance (m) à l'emprise du bâtiment le plus proche (toiture débordante comprise) :
## la végétation des cours n'entre jamais dans les murs ni les toits.
func building_dist(x: float, z: float) -> float:
	var best := INF
	for lot in plan.lots:
		var sp: Dictionary = specs[lot.prefab]
		var eave_front: bool = str(sp.door.side) in ["right", "left"]
		var w := float(sp.length) if eave_front else float(sp.gable_width)
		var d := float(sp.gable_width) if eave_front else float(sp.length)
		var c := building_center(lot)
		var yaw := deg_to_rad(float(lot.yaw))
		var dx := x - c.x
		var dz := z - c.z
		var l := Vector2(absf(dx * cos(yaw) - dz * sin(yaw)), absf(dx * sin(yaw) + dz * cos(yaw)))
		var e := Vector2(maxf(l.x - w * 0.5 - 0.7, 0.0), maxf(l.y - d * 0.5 - 0.7, 0.0))
		best = minf(best, e.length())
	return best

## Parvis de terre battue devant chaque façade (entre la rue et la porte).
func _forecourt(x: float, z: float) -> float:
	for pad in _pads:
		var l := _pad_local(pad, x, z)
		if absf(l.x) < float(pad.hw) - 0.5 and l.y > float(pad.hd) - 3.4 and l.y < float(pad.hd) + 4.6:
			return 1.0 - smoothstep(float(pad.hw) - 3.0, float(pad.hw) - 0.5, absf(l.x))
	return 0.0

func height(x: float, z: float) -> float:
	var h := _height_raw(x, z)
	for pad in _pads:
		var dx := x - float(pad.x)
		var dz := z - float(pad.z)
		var yaw: float = pad.yaw
		var lx := absf(dx * cos(yaw) - dz * sin(yaw))
		var lz := absf(dx * sin(yaw) + dz * cos(yaw))
		var ex := maxf(lx - float(pad.hw), 0.0)
		var ez := maxf(lz - float(pad.hd), 0.0)
		var d := sqrt(ex * ex + ez * ez)
		if d < PAD_BLEND:
			h = lerpf(h, float(pad.y) - PAD_SINK, 1.0 - smoothstep(0.0, PAD_BLEND, d))
	return h

func _height_raw(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := float(L.base_height)
	h += noise.get_noise_2d(x, z) * float(L.noise.amp)
	for hill in L.hills:
		var d := p.distance_to(Vector2(hill[0], hill[1])) / float(hill[2])
		if d < 1.0:
			h += float(hill[3]) * (0.5 + 0.5 * cos(d * PI))
	var b: Dictionary = L.bounds
	var edge := minf(minf(x - b.x0, b.x1 - x), minf(z - b.z0, b.z1 - z))
	var er: Dictionary = L.edge_rise
	if edge < float(er.width):
		var t := 1.0 - edge / float(er.width)
		# Profil adouci (dérivée nulle aux deux bouts) modulé par le bruit : collines lointaines
		# arrondies et irrégulières plutôt qu'une crête droite.
		h += float(er.height) * (t * t * (3.0 - 2.0 * t)) * (0.8 + 0.4 * (noise.get_noise_2d(x * 0.6, z * 0.6) * 0.5 + 0.5))
	for f in L.flats:
		var dx := maxf(absf(x - float(f[0])) - float(f[2]) * 0.5, 0.0)
		var dz := maxf(absf(z - float(f[1])) - float(f[3]) * 0.5, 0.0)
		var d := sqrt(dx * dx + dz * dz)
		var w := 1.0 - smoothstep(0.0, float(f[5]), d)
		if w > 0.0:
			var inside_noise := noise.get_noise_2d(x * 1.7, z * 1.7) * 0.25 * w
			h = lerpf(h, float(f[4]) + inside_noise, w)
	# Chemins : légère emprise aplanie (suit le relief, lisse les bosses).
	var pd := path_dist(p, ["road", "trail"])
	if pd < 2.0:
		h -= 0.12 * (1.0 - smoothstep(-2.0, 2.0, pd))
	var si := stream_info(p)
	if si.x < 3.0:
		h -= si.y * (1.0 - smoothstep(-1.5, 3.0, si.x))
	var pond: Dictionary = L.pond
	var pe := Vector2((x - float(pond.x)) / float(pond.rx), (z - float(pond.z)) / float(pond.rz)).length()
	if pe < 1.4:
		h = lerpf(h, float(pond.water_y) - 1.2, 1.0 - smoothstep(0.7, 1.4, pe))
	return h

## Couleur de mélange par sommet : R chemin, G champ, B sol forestier, A pierre/berge.
func splat(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var c := Color(0, 0, 0, 0)
	var pd := path_dist(p)
	c.r = 1.0 - smoothstep(-0.8, 1.2, pd + noise.get_noise_2d(x * 3.0, z * 3.0) * 0.8)
	c.r = maxf(c.r, _forecourt(x, z) * clampf(0.8 + noise.get_noise_2d(x * 2.5, z * 2.5) * 0.6, 0.0, 1.0))
	for f in L.fields:
		var dx := absf(x - float(f[0])) - float(f[2]) * 0.5
		var dz := absf(z - float(f[1])) - float(f[3]) * 0.5
		c.g = maxf(c.g, 1.0 - smoothstep(-0.5, 1.0, maxf(dx, dz)))
	if z < -70.0 or absf(x) > 120.0:
		c.b = clampf(0.55 + noise.get_noise_2d(x * 0.6, z * 0.6) * 0.6, 0.0, 1.0)
	var si := stream_info(p)
	c.a = 1.0 - smoothstep(0.0, 2.5, si.x)
	var pond: Dictionary = L.pond
	var pe := Vector2((x - float(pond.x)) / float(pond.rx), (z - float(pond.z)) / float(pond.rz)).length()
	c.a = maxf(c.a, 1.0 - smoothstep(0.9, 1.2, pe))
	return c

func _build_terrain() -> void:
	var b: Dictionary = L.bounds
	var cell := float(L.cell)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/terrain_region.gdshader")
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	root.add_child(terrain)
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.set_meta("surface", "grass")
	terrain.add_child(body)
	var tris := 0
	var cx := float(b.x0)
	while cx < float(b.x1):
		var cz := float(b.z0)
		while cz < float(b.z1):
			var n := int(CHUNK / cell)
			var heights := PackedFloat32Array()
			heights.resize((n + 1) * (n + 1))
			for j in n + 1:
				for i in n + 1:
					heights[j * (n + 1) + i] = height(cx + i * cell, cz + j * cell)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in n + 1:
				for i in n + 1:
					var x := cx + i * cell
					var z := cz + j * cell
					var hx := height(x + cell, z) - height(x - cell, z)
					var hz := height(x, z + cell) - height(x, z - cell)
					st.set_normal(Vector3(-hx, 2.0 * cell, -hz).normalized())
					st.set_color(splat(x, z))
					st.set_uv(Vector2(x, z) * 0.25)
					st.add_vertex(Vector3(x, heights[j * (n + 1) + i], z))
			for j in n:
				for i in n:
					var a := j * (n + 1) + i
					st.add_index(a); st.add_index(a + 1); st.add_index(a + n + 1)
					st.add_index(a + 1); st.add_index(a + n + 2); st.add_index(a + n + 1)
			var raw := st.commit()
			# LOD automatique : les collines lointaines perdent leurs triangles inutiles.
			var imp := ImporterMesh.new()
			imp.add_surface(Mesh.PRIMITIVE_TRIANGLES, raw.surface_get_arrays(0))
			imp.generate_lods(25.0, 60.0, [])
			var mesh := imp.get_mesh()
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [int(cx), int(cz)]
			mi.mesh = mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # reçoit seulement
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			terrain.add_child(mi)
			var cs := CollisionShape3D.new()
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(raw.get_faces())
			cs.shape = shape
			body.add_child(cs)
			tris += n * n * 2
			cz += CHUNK
		cx += CHUNK
	stats.terrain_tris = tris

# --- Eau ---------------------------------------------------------------------------

func _water_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/water_mobile.gdshader")
	return m

func _build_water() -> void:
	var water := Node3D.new()
	water.name = "Water"
	root.add_child(water)
	var mat := _water_material()
	# Ruisseau : ruban qui suit le lit, au-dessus du fond creusé.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = L.stream
	var dense: Array = []
	for i in pts.size() - 1:
		for k in 8:
			var t := k / 8.0
			dense.append([lerpf(pts[i][0], pts[i + 1][0], t), lerpf(pts[i][1], pts[i + 1][1], t), lerpf(pts[i][2], pts[i + 1][2], t), lerpf(pts[i][3], pts[i + 1][3], t)])
	dense.append(pts[pts.size() - 1])
	for i in dense.size() - 1:
		var a := Vector2(dense[i][0], dense[i][1])
		var c := Vector2(dense[i + 1][0], dense[i + 1][1])
		var dir := (c - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var wa := float(dense[i][2]) * 0.5 + 0.9
		var wc := float(dense[i + 1][2]) * 0.5 + 0.9
		var ya := height(a.x + nrm.x * wa * 1.4, a.y + nrm.y * wa * 1.4) * 0.5 + height(a.x - nrm.x * wa * 1.4, a.y - nrm.y * wa * 1.4) * 0.5 - float(dense[i][3]) * 0.45
		var yc := height(c.x + nrm.x * wc * 1.4, c.y + nrm.y * wc * 1.4) * 0.5 + height(c.x - nrm.x * wc * 1.4, c.y - nrm.y * wc * 1.4) * 0.5 - float(dense[i + 1][3]) * 0.45
		var q := [Vector3(a.x + nrm.x * wa, ya, a.y + nrm.y * wa), Vector3(a.x - nrm.x * wa, ya, a.y - nrm.y * wa),
			Vector3(c.x + nrm.x * wc, yc, c.y + nrm.y * wc), Vector3(c.x - nrm.x * wc, yc, c.y - nrm.y * wc)]
		for v in [q[0], q[2], q[1], q[1], q[2], q[3]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z) * 0.2)
			st.add_vertex(v)
	var stream := MeshInstance3D.new()
	stream.name = "Stream"
	stream.mesh = st.commit()
	stream.material_override = mat
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.add_child(stream)
	var pond: Dictionary = L.pond
	var disk := MeshInstance3D.new()
	disk.name = "Pond"
	var pm := PlaneMesh.new()
	pm.size = Vector2(float(pond.rx) * 2.6, float(pond.rz) * 2.6)
	pm.subdivide_width = 16
	pm.subdivide_depth = 16
	disk.mesh = pm
	disk.material_override = mat
	disk.position = Vector3(pond.x, float(pond.water_y), pond.z)
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.add_child(disk)
	for br in L.bridges:
		_bridge(water, br)

func _bridge(parent: Node3D, br: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Bridge"
	parent.add_child(node)
	var y := maxf(height(br.x, br.z), height(br.x + 5, br.z)) + 0.35
	node.position = Vector3(br.x, y, br.z)
	node.rotation_degrees.y = float(br.yaw)
	var n := int(float(br.len) / 2.0)
	for i in n:
		var z := -float(br.len) * 0.5 + 1.0 + i * 2.0
		for x in [-1.0, 1.0]:
			_place_model(node, ARCH + "Floor_WoodDark.gltf", Vector3(x, 0, z), 0.0)
		_place_model(node, ARCH + "Prop_WoodenFence_Single.gltf", Vector3(-2.0, 0, z), 90.0)
		_place_model(node, ARCH + "Prop_WoodenFence_Single.gltf", Vector3(2.0, 0, z), 90.0)
	var body := StaticBody3D.new()
	body.set_meta("surface", "wood")
	node.add_child(body)
	_box_shape(body, Vector3(0, -0.2, 0), Vector3(4.0, 0.4, float(br.len) + 1.0))
	for x in [-2.1, 2.1]:
		_box_shape(body, Vector3(x, 0.5, 0), Vector3(0.2, 1.0, float(br.len)))
	# Rampes d'accès aux deux extrémités.
	for s in [-1.0, 1.0]:
		var ramp := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(4.0, 0.3, 3.0)
		ramp.shape = bx
		ramp.position = Vector3(0, -0.45, s * (float(br.len) * 0.5 + 1.2))
		ramp.rotation_degrees.x = 12.0 * s
		body.add_child(ramp)

# --- Bourg ---------------------------------------------------------------------------

func _build_town() -> void:
	var town := Node3D.new()
	town.name = "Town"
	root.add_child(town)
	var buildings := Node3D.new()
	buildings.name = "Buildings"
	town.add_child(buildings)
	for lot in plan.lots:
		var s: Dictionary = specs[lot.prefab]
		var eave_front: bool = str(s.door.side) in ["right", "left"]
		var depth := float(s.gable_width) if eave_front else float(s.length)
		var yaw := deg_to_rad(float(lot.yaw))
		var center := building_center(lot)
		center.y = height(center.x, center.z) + PAD_SINK
		var inst := (load("res://world/prefabs/%s.scn" % lot.prefab) as PackedScene).instantiate() as Node3D
		inst.name = str(lot.id)
		inst.position = center
		inst.rotation.y = yaw
		inst.set_meta("lot_id", lot.id)
		buildings.add_child(inst)
		_dress_lot(town, lot, s, depth)
	_plaza(town)
	_gates_and_fences(town)
	var yards := Node3D.new()
	yards.name = "Yards"
	town.add_child(yards)
	_multimesh(yards, "YardFences", ARCH + "Prop_WoodenFence_Single.gltf", _yard_fences, 90.0, true)
	_multimesh(yards, "Gardens", NATURE + "Plant_7_Big.gltf", _yard_crops, 50.0, false)

## Aménagement d'arrière-cour : clôture, arbres d'angle, potager ou tas de bois selon la fonction.
func _dress_lot(town: Node3D, lot: Dictionary, s: Dictionary, depth: float) -> void:
	var yaw := deg_to_rad(float(lot.yaw))
	var b := Basis(Vector3.UP, yaw)
	var c := Vector3(lot.x, 0, lot.z)
	var hw := float(lot.w) * 0.5 - 0.6
	var hd := float(lot.d) * 0.5 - 0.4
	var rear := -hd
	var yard_front := hd - depth - 2.6   # arrière du bâtiment (repère du lot)
	# Clôture : arrière complet + côtés jusqu'au bâtiment.
	var n := int(hw * 2.0 / 2.06)
	for i in n:
		var lx := -hw + 1.03 + i * 2.06
		_yard_fences.append(Transform3D(b, _ground_at(c + b * Vector3(lx, 0, rear))))
	for side in [-1.0, 1.0]:
		var m := int((yard_front - rear) / 2.06)
		for i in m:
			_yard_fences.append(Transform3D(b * Basis(Vector3.UP, PI * 0.5), _ground_at(c + b * Vector3(side * hw, 0, rear + 1.03 + i * 2.06))))
	var kind := str(lot.prefab)
	var tree: String = ["CommonTree_3", "CommonTree_5", "CommonTree_3", "Pine_5"][int(abs(float(lot.x) + float(lot.z))) % 4]
	# Arbre d'angle : seulement si sa couronne (≈ 3,2 m) reste hors du bâtiment ; sinon l'autre angle.
	for side in [1.0, -1.0]:
		var corner := c + b * Vector3(side * (hw - 2.2), 0, rear + 2.2)
		if building_dist(corner.x, corner.z) < 3.2:
			continue
		if not _extra_veg.has(tree):
			_extra_veg[tree] = [] as Array[Transform3D]
		_extra_veg[tree].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.05)), Vector3(corner.x, height(corner.x, corner.z), corner.z)))
		break
	if kind.begins_with("housing") or kind in ["farm_shop", "bakery", "clinic"]:
		for r in 3:
			for k in 5:
				var lp := c + b * Vector3(-hw + 1.6 + k * 1.1, 0, rear + 1.4 + r * 1.2)
				if building_dist(lp.x, lp.z) < 1.0:
					continue
				_yard_crops.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.1)), Vector3(lp.x, height(lp.x, lp.z), lp.z)))
		_place_model(town, PROPS + "Bucket_Wooden_1.gltf", _ground_at(c + b * Vector3(-hw + 1.0, 0, rear + 4.8)), rng.randf() * 360.0)
	else:
		for k in 3:
			_place_model(town, ARCH + "Prop_Crate.gltf", _ground_at(c + b * Vector3(-hw + 1.4 + k * 1.15, 0, rear + 1.2)), rng.randf_range(-12, 12), Vector3.ONE, Vector3(1.0, 1.0, 1.0) if k == 0 else Vector3.ZERO)
		_place_model(town, PROPS + "Barrel.gltf", _ground_at(c + b * Vector3(-hw + 1.2, 0, rear + 2.6)), 0.0)

func _ground_at(p: Vector3) -> Vector3:
	return Vector3(p.x, height(p.x, p.z), p.z)

func _plaza(town: Node3D) -> void:
	var pz: Dictionary = plan.plaza
	var plaza := Node3D.new()
	plaza.name = "Plaza"
	town.add_child(plaza)
	var xf: Array[Transform3D] = []
	var half := int(float(pz.w) / 2.0)
	for i in half:
		for j in half:
			var x := float(pz.x) - float(pz.w) * 0.5 + 1.0 + i * 2.0
			var z := float(pz.z) - float(pz.d) * 0.5 + 1.0 + j * 2.0
			if Vector2(x, z).length() < 3.6:
				continue
			# Légère sur-échelle : les joints entre dalles ne laissent plus voir l'herbe.
			xf.append(Transform3D(Basis(Vector3.UP, (i + j) % 4 * PI * 0.5).scaled(Vector3(1.04, 1.0, 1.04)), Vector3(x, height(x, z) + 0.03, z)))
	_multimesh(plaza, "Paving", ARCH + "Floor_UnevenBrick.gltf", xf, 0.0, false)
	plaza.get_child(0).set_meta("surface", "stone")
	# Fontaine : margelle octogonale en pierre, eau, bancs.
	var basin := Node3D.new()
	basin.name = "Fountain"
	plaza.add_child(basin)
	basin.position = Vector3(pz.x, height(pz.x, pz.z), pz.z)
	for k in 8:
		var a := k * TAU / 8.0
		_place_model(basin, ARCH + "Prop_ExteriorBorder_Straight1.gltf", Vector3(sin(a), 0, cos(a)) * 2.55, rad_to_deg(a) + 180.0, Vector3(1.1, 2.6, 1.0))
	var water := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.5
	cm.bottom_radius = 2.5
	cm.height = 0.05
	cm.radial_segments = 24
	water.mesh = cm
	water.material_override = _water_material()
	water.position.y = 0.25
	basin.add_child(water)
	var fb := StaticBody3D.new()
	fb.set_meta("surface", "stone")
	basin.add_child(fb)
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 3.1
	cyl.height = 0.7
	col.shape = cyl
	col.position.y = 0.35
	fb.add_child(col)
	# Vasque centrale : margelle intérieure surélevée, colonne de moellons, vase-déversoir et
	# jet d'eau (aucun arbre dans le bassin).
	for k in 6:
		var a := k * TAU / 6.0
		_place_model(basin, ARCH + "Prop_ExteriorBorder_Straight1.gltf", Vector3(sin(a), 0.05, cos(a)) * 0.95, rad_to_deg(a) + 180.0, Vector3(0.42, 3.4, 0.6))
	for k in 4:
		_place_model(basin, ARCH + "Prop_Brick%d.gltf" % (k + 1), Vector3(0, 0.55 + k * 0.22, 0), k * 37.0, Vector3(2.2, 1.6, 2.2))
	_place_model(basin, PROPS + "Vase_2.gltf", Vector3(0, 1.45, 0), 0.0, Vector3.ONE * 1.6)
	var jet := MeshInstance3D.new()
	var jm := CylinderMesh.new()
	jm.top_radius = 0.05
	jm.bottom_radius = 0.16
	jm.height = 1.0
	jm.radial_segments = 8
	jm.rings = 1
	jet.mesh = jm
	jet.material_override = _water_material()
	jet.position.y = 1.05
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	basin.add_child(jet)
	for k in 4:
		var a := k * TAU / 4.0 + PI / 4.0
		_place_model(basin, PROPS + "Bench.gltf", Vector3(sin(a), 0, cos(a)) * 4.6, rad_to_deg(a), Vector3.ONE, Vector3(2.8, 0.5, 0.6))
	# Marché : quatre étals garnis aux angles de la place.
	var stalls := [[-9, -9, 45, "Stall_Cart_Empty", ["FarmCrate_Apple", "FarmCrate_Carrot"]], [9, -9, -45, "Stall_Empty", ["Pot_1", "Vase_4"]],
		[-9, 9, 135, "Stall_Empty", ["Bag", "Pouch_Large"]], [9, 9, -135, "Stall_Cart_Empty", ["FarmCrate_Apple", "Barrel_Apples"]]]
	for s in stalls:
		var p := Vector3(s[0], height(s[0], s[1]), s[1])
		_place_model(plaza, PROPS + s[3] + ".gltf", p, s[2], Vector3.ONE, Vector3(2.0, 1.2, 1.0))
		var b := Basis(Vector3.UP, deg_to_rad(s[2]))
		_place_model(plaza, PROPS + s[4][0] + ".gltf", p + b * Vector3(-0.3, 0.95, 0), s[2])
		_place_model(plaza, PROPS + s[4][1] + ".gltf", p + b * Vector3(0.3, (0.95 if s[3] == "Stall_Empty" else 0.0), 0.9 if s[3] != "Stall_Empty" else 0.0), s[2])
		_place_model(plaza, PROPS + "Crate_Wooden.gltf", p + b * Vector3(1.3, 0, 0.5), s[2] + 20)
		_place_model(plaza, PROPS + "Barrel.gltf", p + b * Vector3(-1.4, 0, 0.6), 0)
		# Garniture : marchandises empilées, sacs, panier, enseigne en tissu sur poteau.
		_place_model(plaza, PROPS + "Crate_Wooden.gltf", p + b * Vector3(1.3, 0.62, 0.5), s[2] + 5, Vector3.ONE * 0.8)
		_place_model(plaza, PROPS + "FarmCrate_Empty.gltf", p + b * Vector3(1.6, 0, -0.5), s[2] - 15)
		_place_model(plaza, PROPS + "Bag.gltf", p + b * Vector3(-1.25, 0, -0.55), s[2] + 60)
		_place_model(plaza, PROPS + "Bag.gltf", p + b * Vector3(-1.75, 0, -0.2), s[2] + 140, Vector3.ONE * 0.85)
		_place_model(plaza, PROPS + "Bucket_Wooden_1.gltf", p + b * Vector3(0.9, 0, 1.25), 0)
		_place_model(plaza, PROPS + "Stool.gltf", p + b * Vector3(-0.6, 0, -1.2), s[2])
		_place_model(plaza, ARCH + "Prop_Support.gltf", p + b * Vector3(-2.2, 0, -0.9), s[2], Vector3(0.7, 1.35, 0.7))
		_place_model(plaza, PROPS + "Banner_%d_Cloth.gltf" % (1 if int(s[0]) > 0 else 2), p + b * Vector3(-2.2, 2.65, -0.75), s[2] + 90, Vector3.ONE * 0.8)
		_place_model(plaza, PROPS + "Lantern_Wall.gltf", p + b * Vector3(-2.2, 2.2, -0.7), s[2])
	# Entre les étals : chariot de foin, tonneaux, caisses en attente (vie de marché).
	for spot in [[-15, 0, 90], [15, 0, -90], [0, -15, 0], [0, 15, 180]]:
		var q := Vector3(spot[0], height(spot[0], spot[1]), spot[1])
		var qb := Basis(Vector3.UP, deg_to_rad(spot[2]))
		_place_model(plaza, PROPS + "Barrel_Holder.gltf", q + qb * Vector3(-2.6, 0, 0), spot[2])
		_place_model(plaza, PROPS + "Barrel.gltf", q + qb * Vector3(2.4, 0, 0.3), 0)
		_place_model(plaza, PROPS + "Crate_Wooden.gltf", q + qb * Vector3(2.5, 0, -0.9), spot[2] + 12)

func _gates_and_fences(town: Node3D) -> void:
	var fence := Node3D.new()
	fence.name = "Enclosure"
	town.add_child(fence)
	var xf: Array[Transform3D] = []
	var gaps: Array[Vector2] = []
	for g in L.gates:
		gaps.append(Vector2(g.x, g.z))
	# Palissade le long du périmètre extérieur des routes de ceinture.
	var rect := [Vector2(-66, -56), Vector2(66, -56), Vector2(66, 56), Vector2(-66, 56)]
	for e in 4:
		var a: Vector2 = rect[e]
		var b: Vector2 = rect[(e + 1) % 4]
		var n := int(a.distance_to(b) / 2.06)
		var dir := (b - a).normalized()
		for i in n:
			var p := a + dir * (1.03 + i * 2.06)
			var skip := false
			for g in gaps:
				if p.distance_to(g) < 6.5:
					skip = true
			if path_dist(p, ["road", "trail"]) < 1.5:
				skip = true
			if skip:
				continue
			xf.append(Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y) - PI * 0.5), Vector3(p.x, height(p.x, p.y), p.y)))
	_multimesh(fence, "Palisade", ARCH + "Prop_WoodenFence_Single.gltf", xf, 120.0, true)
	var body := StaticBody3D.new()
	body.name = "PalisadeCollision"
	fence.add_child(body)
	for t in xf:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(2.06, 1.2, 0.25)
		cs.shape = bx
		cs.transform = Transform3D(t.basis, t.origin + Vector3.UP * 0.6)
		body.add_child(cs)
	for g in L.gates:
		_gate(town, g)

## Porche d'entrée : arcades MegaKit sous un auvent de bois, piliers de briques.
func _gate(parent: Node3D, g: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Gate_" + str(g.id)
	parent.add_child(node)
	node.position = Vector3(g.x, height(g.x, g.z), g.z)
	node.rotation_degrees.y = float(g.yaw)
	for i in 4:
		_place_model(node, ARCH + "Wall_Arch.gltf", Vector3(-3.0 + i * 2.0, 0, 0), 0.0)
		_place_model(node, ARCH + "Roof_Wooden_2x1.gltf", Vector3(-3.0 + i * 2.0, 3.0, 0.0), 0.0)
		_place_model(node, ARCH + "Roof_Wooden_2x1.gltf", Vector3(-3.0 + i * 2.0, 3.0, 0.06), 180.0)
	for s in [-1.0, 1.0]:
		for f in 2:
			_place_model(node, ARCH + "Wall_UnevenBrick_Straight.gltf", Vector3(s * 5.2, f * 3.0, 0.1), 90.0 * s)
			_place_model(node, ARCH + "Wall_UnevenBrick_Straight.gltf", Vector3(s * 5.2, f * 3.0, -0.1), -90.0 * s + 180.0)
		_place_model(node, ARCH + "Prop_Chimney2.gltf", Vector3(s * 5.2, 6.0, 0.0), 0.0, Vector3(1.3, 0.35, 1.3))
		_place_model(node, PROPS + "Torch_Metal.gltf", Vector3(s * 4.8, 2.3, 0.6), 0.0)
	_place_model(node, PROPS + "Banner_1.gltf", Vector3(-4.6, 5.2, 0.45), 0.0)
	_place_model(node, PROPS + "Banner_1.gltf", Vector3(3.0, 5.2, 0.45), 0.0)
	var body := StaticBody3D.new()
	node.add_child(body)
	for s in [-1.0, 1.0]:
		_box_shape(body, Vector3(s * 5.2, 3.0, 0), Vector3(1.0, 6.0, 1.0))
	var cam := StaticBody3D.new()
	cam.collision_layer = 1 << 2
	node.add_child(cam)
	_box_shape(cam, Vector3(0, 4.0, 0), Vector3(9.0, 1.2, 2.0))

# --- Champs, points remarquables -----------------------------------------------------

func _build_fields() -> void:
	var farm := Node3D.new()
	farm.name = "Farmland"
	root.add_child(farm)
	for f in L.fields:
		var crop := NATURE + ("Grass_Wispy_Tall.gltf" if f[4] == "wheat" else "Plant_7_Big.gltf")
		var xf: Array[Transform3D] = []
		var rows := int(float(f[3]) / 1.4)
		var cols := int(float(f[2]) / 1.2)
		for r in rows:
			for c in cols:
				var x := float(f[0]) - float(f[2]) * 0.5 + 0.6 + c * 1.2 + rng.randf_range(-0.15, 0.15)
				var z := float(f[1]) - float(f[3]) * 0.5 + 0.7 + r * 1.4
				var s := rng.randf_range(0.8, 1.15)
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * (1.3 if f[4] == "wheat" else 1.0), s)), Vector3(x, height(x, z), z)))
		_multimesh(farm, "Field_%d_%d" % [int(f[0]), int(f[1])], crop, xf, 90.0, false)
		# Clôture basse et épouvantail.
		var corner := Vector3(float(f[0]) - float(f[2]) * 0.5 - 1.0, 0, float(f[1]) - float(f[3]) * 0.5)
		_place_model(farm, PROPS + "Dummy.gltf", Vector3(f[0], height(f[0], f[1]), f[1]), rng.randf() * 360.0)
		_place_model(farm, PROPS + "FarmCrate_Empty.gltf", Vector3(corner.x, height(corner.x, corner.z), corner.z), 20.0)
		_place_model(farm, PROPS + "Bucket_Wooden_1.gltf", Vector3(corner.x + 0.8, height(corner.x + 0.8, corner.z - 0.6), corner.z - 0.6), 0.0)

func _build_landmarks() -> void:
	var lm := Node3D.new()
	lm.name = "Landmarks"
	root.add_child(lm)
	var body := StaticBody3D.new()
	body.name = "LandmarkCollision"
	lm.add_child(body)
	for l in L.landmarks:
		var p := Vector3(l[1], height(l[1], l[2]) - 0.15 * float(l[4]), l[2])
		var s := float(l[4])
		var inst := _place_model(lm, NATURE + str(l[0]) + ".gltf", p, float(l[3]), Vector3.ONE * s)
		if str(l[0]).begins_with("Rock"):
			# Rochers : enveloppe convexe réelle du modèle (les cylindres débordaient de 10 m).
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				var hull := (mi as MeshInstance3D).mesh.create_convex_shape(true, true) as ConvexPolygonShape3D
				var pts := PackedVector3Array()
				var xf := Basis(Vector3.UP, deg_to_rad(float(l[3]))).scaled(Vector3.ONE * s) * (mi as MeshInstance3D).transform.basis
				for v in hull.points:
					pts.append(xf * v)
				hull.points = pts
				var hc := CollisionShape3D.new()
				hc.shape = hull
				hc.position = p
				body.add_child(hc)
			continue
		var r := 0.35 * s
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = r
		cyl.height = 6.0 * s
		cs.shape = cyl
		cs.position = p + Vector3.UP * cyl.height * 0.3
		body.add_child(cs)
	_dungeon_portal(lm)

## Porte de la crypte, encastrée dans la falaise : façade de moellons à porte cintrée, fronton
## de briques, deux torches allumées, vestibule sombre. Le volume de passage est derrière la porte.
func _dungeon_portal(parent: Node3D) -> void:
	var e: Dictionary = L.dungeon_entrance
	var gate := Node3D.new()
	gate.name = "CryptGate"
	var y := height(e.x, e.z + 6.0)
	gate.position = Vector3(e.x, y, e.z - 2.0)
	gate.rotation_degrees.y = float(e.get("yaw", 0))
	parent.add_child(gate)
	var body := StaticBody3D.new()
	body.name = "GateCollision"
	body.set_meta("surface", "stone")
	gate.add_child(body)
	# Façade : 3 modules (porte au centre) sur deux niveaux + fronton.
	for i in 3:
		var x := (i - 1) * 2.0
		var model := "Wall_UnevenBrick_Door_Round" if i == 1 else "Wall_UnevenBrick_Straight"
		_place_model(gate, ARCH + model + ".gltf", Vector3(x, 0, 0), 0.0)
		_place_model(gate, ARCH + "Wall_UnevenBrick_Straight.gltf", Vector3(x, 3.12, 0), 0.0)
		if i != 1:
			_box_shape(body, Vector3(x, 1.56, -0.11), Vector3(2.0, 3.12, 0.42))
	_box_shape(body, Vector3(0, 2.9 + 1.8, -0.11), Vector3(6.0, 3.6, 0.42))
	_place_model(gate, ARCH + "DoorFrame_Round_Brick.gltf", Vector3(0, 0, 0.02), 0.0)
	_place_model(gate, ARCH + "Roof_Front_Brick6.gltf", Vector3(0, 6.24, 0), 0.0)
	for side in [-1.0, 1.0]:
		_place_model(gate, ARCH + "Corner_ExteriorWide_Brick.gltf", Vector3(side * 3.0, 0, 0), 0.0 if side > 0 else 270.0)
		_place_model(gate, ARCH + "Corner_ExteriorWide_Brick.gltf", Vector3(side * 3.0, 3.12, 0), 0.0 if side > 0 else 270.0)
		var torch := _place_model(gate, PROPS + "Torch_Metal.gltf", Vector3(side * 1.55, 2.2, 0.12), 0.0)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.3)
		light.light_energy = 1.6
		light.omni_range = 7.0
		light.position = Vector3(side * 1.55, 2.75, 0.55)
		gate.add_child(light)
		torch.set_meta("flame", true)
	# Marches de pierre devant le seuil.
	_place_model(gate, ARCH + "Prop_ExteriorBorder_Straight1.gltf", Vector3(0, 0, 0.75), 0.0)
	# Vestibule : murs latéraux, plafond, fond noir (descente vers la crypte).
	for side in [-1.0, 1.0]:
		for k in 2:
			_place_model(gate, ARCH + "Wall_UnevenBrick_Straight.gltf", Vector3(side * 1.0, 0, -1.0 - k * 2.0), 90.0 * side)
		_box_shape(body, Vector3(side * 1.2, 1.56, -2.4), Vector3(0.4, 3.12, 4.4))
	for k in 2:
		var ceil := _place_model(gate, ARCH + "Floor_Brick.gltf", Vector3(0, 3.0, -1.2 - k * 2.0), 0.0)
		ceil.rotation_degrees.x = 180.0
		_place_model(gate, ARCH + "Floor_Brick.gltf", Vector3(0, 0.02, -1.2 - k * 2.0), 0.0)
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 3.2)
	back.mesh = quad
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.0, 0.0, 0.0)
	back.material_override = black
	back.position = Vector3(0, 1.5, -4.0)
	gate.add_child(back)
	_box_shape(body, Vector3(0, 1.56, -4.3), Vector3(2.4, 3.12, 0.4))
	_box_shape(body, Vector3(0, 3.2, -2.2), Vector3(2.4, 0.3, 4.4))
	# Volume de passage dans le vestibule.
	var portal := Area3D.new()
	portal.name = "DungeonEntrance"
	portal.set_script(load("res://world/interactables/zone_portal.gd"))
	portal.set("target_zone", "dungeon")
	portal.set("target_spawn", "entrance")
	portal.set_meta("zone_link", {"zone": "dungeon", "spawn": "entrance"})
	var pcs := CollisionShape3D.new()
	var pb := BoxShape3D.new()
	pb.size = Vector3(1.8, 2.4, 1.6)
	pcs.shape = pb
	pcs.position = Vector3(0, 1.2, -2.6)
	portal.add_child(pcs)
	gate.add_child(portal)
	flames(gate)

## Flammes de torche : billboards animés par shader, un seul MultiMesh par groupe.
static func flames(parent: Node3D) -> void:
	var xf: Array[Transform3D] = []
	for t in parent.find_children("*", "Node3D", true, false):
		if t.has_meta("flame"):
			# Repère local au parent (le groupe n'est pas encore dans l'arbre).
			var xf_t := Transform3D.IDENTITY
			var n: Node = t
			while n != parent:
				xf_t = (n as Node3D).transform * xf_t
				n = n.get_parent()
			xf.append(Transform3D(Basis(), xf_t * Vector3(0, 0.42, 0.22)))
	if xf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.6)
	q.center_offset = Vector3(0, 0.22, 0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/torch_flame.gdshader")
	q.material = mat
	mm.mesh = q
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Flames"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 100, 400))
	parent.add_child(mmi)

# --- Végétation (MultiMesh par tuiles) ---------------------------------------------------

func _in_poly(p: Vector2, poly: Array) -> bool:
	var inside := false
	var j := poly.size() - 1
	for i in poly.size():
		var a := Vector2(poly[i][0], poly[i][1])
		var b := Vector2(poly[j][0], poly[j][1])
		if ((a.y > p.y) != (b.y > p.y)) and (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x):
			inside = not inside
		j = i
	return inside

func _blocked(p: Vector2, margin: float) -> bool:
	if path_dist(p) < margin:
		return true
	if stream_info(p).x < margin + 1.0:
		return true
	for c in L.clear_radius:
		if p.distance_to(Vector2(c[0], c[1])) < float(c[2]):
			return true
	if absf(p.x) < 72 and absf(p.y) < 62:
		return true   # bourg : arbres posés à la main uniquement
	return false

func _build_vegetation() -> void:
	var veg := Node3D.new()
	veg.name = "Vegetation"
	root.add_child(veg)
	var buckets := {}   # modèle -> Array[Transform3D]
	var pick_forest := {
		"mixed": ["Pine_5", "Pine_5", "Pine_5", "Pine_1", "Pine_2", "CommonTree_3", "CommonTree_5"],
		"broadleaf": ["CommonTree_3", "CommonTree_5", "CommonTree_3", "Pine_5"],
	}
	var count := 0
	for f in L.forest:
		var poly: Array = f.poly
		var minp := Vector2(INF, INF)
		var maxp := Vector2(-INF, -INF)
		for v in poly:
			minp = minp.min(Vector2(v[0], v[1]))
			maxp = maxp.max(Vector2(v[0], v[1]))
		var area := (maxp.x - minp.x) * (maxp.y - minp.y)
		var tries := int(area * float(f.density) * 1.6)
		var placed: Array[Vector2] = []
		for t in tries:
			var p := Vector2(rng.randf_range(minp.x, maxp.x), rng.randf_range(minp.y, maxp.y))
			if not _in_poly(p, poly) or _blocked(p, 3.5):
				continue
			var ok := true
			for q in placed:
				if q.distance_squared_to(p) < 30.0:
					ok = false
					break
			if not ok:
				continue
			placed.append(p)
			var model: String = pick_forest[f.kind][rng.randi() % pick_forest[f.kind].size()]
			if p.y < -205.0 and rng.randf() < 0.45:
				model = ["DeadTree_1", "DeadTree_3"][rng.randi() % 2]
			var s := rng.randf_range(0.9, 1.35)
			_bucket(buckets, model, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, height(p.x, p.y) - 0.1, p.y)))
			count += 1
			# Sous-bois : 2 à 4 éléments par arbre (fougères, buissons, plantes, champignons,
			# souches de pierre), en touffes au pied et en lisière de couronne.
			var under_pool := ["Fern_1", "Fern_1", "Fern_1", "Bush_Common", "Bush_Common_Flowers", "Plant_1", "Plant_7", "Mushroom_Common", "Rock_Medium_3", "Grass_Wispy_Tall"]
			var under_scale := {"Fern_1": 0.3, "Bush_Common": 0.9, "Bush_Common_Flowers": 0.85, "Plant_1": 0.8, "Plant_7": 0.8, "Mushroom_Common": 0.55, "Rock_Medium_3": 0.5, "Grass_Wispy_Tall": 0.9}
			for k in rng.randi_range(2, 4):
				var ang := rng.randf() * TAU
				var o := p + Vector2(cos(ang), sin(ang)) * rng.randf_range(0.8, 3.6)
				if _blocked(o, 1.4):
					continue
				var under: String = under_pool[rng.randi() % under_pool.size()]
				var us := rng.randf_range(0.75, 1.25) * float(under_scale[under])
				_bucket(buckets, under, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * us), Vector3(o.x, height(o.x, o.y) - 0.03, o.y)))
	stats.trees = count
	# Arbres et haies posés à la main dans le bourg et aux portes.
	var town_trees := [[-28, -46, "CommonTree_3"], [28, -26, "CommonTree_5"], [-28, 26, "CommonTree_3"], [30, 44, "CommonTree_3"],
		[-52, -26, "CommonTree_5"], [52, 26, "CommonTree_3"], [-52, 44, "Pine_5"], [52, -44, "CommonTree_5"],
		[-12, -30, "Bush_Common_Flowers"], [12, 30, "Bush_Common_Flowers"], [-30, -10, "Bush_Common_Flowers"], [30, 12, "Bush_Common_Flowers"],
		[8, -60, "Bush_Common_Flowers"], [-8, 60, "Bush_Common_Flowers"], [-74, 8, "CommonTree_3"], [74, -8, "CommonTree_5"]]
	for t in town_trees:
		if building_dist(t[0], t[1]) < (3.2 if not str(t[2]).begins_with("Bush") else 1.0):
			continue
		_bucket(buckets, t[2], Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(t[0], height(t[0], t[1]), t[1])))
	for model in _extra_veg:
		for t in _extra_veg[model]:
			_bucket(buckets, model, t)
	for model in buckets:
		var small: bool = model.begins_with("Bush") or model.begins_with("Fern") or model.begins_with("Plant") or model.begins_with("Rock") or model.begins_with("Mushroom") or model.begins_with("Grass")
		_chunked_multimesh(veg, model, NATURE + model + ".gltf", buckets[model], 60.0 if small else 190.0, not small)
	_tree_collisions(veg, buckets)
	_build_ground_cover(veg)

func _bucket(b: Dictionary, model: String, t: Transform3D) -> void:
	if not b.has(model):
		b[model] = [] as Array[Transform3D]
	b[model].append(t)

func _tree_collisions(parent: Node3D, buckets: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = "TreeCollision"
	parent.add_child(body)
	for model in buckets:
		if not (model.begins_with("Pine") or model.contains("Tree")):
			continue
		for t in buckets[model]:
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.35 * t.basis.get_scale().x
			cyl.height = 4.0
			cs.shape = cyl
			cs.position = t.origin + Vector3.UP * 2.0
			body.add_child(cs)

## Herbe, fleurs, trèfles, cailloux : tapis dense mais visible de près seulement.
func _build_ground_cover(parent: Node3D) -> void:
	var buckets := {}
	var b: Dictionary = L.bounds
	var pool := ["Grass_Common_Short", "Grass_Common_Short", "Grass_Common_Short", "Grass_Common_Tall", "Flower_3_Single", "Clover_1"]
	# Sol forestier : herbes folles, fougères basses, trèfles, pétales et cailloux (sol varié).
	var forest_pool := ["Grass_Wispy_Short", "Grass_Wispy_Short", "Grass_Wispy_Tall", "Fern_1", "Clover_2", "Petal_1", "Pebble_Round_2", "Grass_Common_Short"]
	var scale_of := {"Grass_Common_Short": 0.75, "Grass_Common_Tall": 0.6, "Flower_3_Single": 0.4, "Clover_1": 0.35,
		"Grass_Wispy_Short": 0.8, "Grass_Wispy_Tall": 0.7, "Fern_1": 0.2, "Clover_2": 0.4, "Petal_1": 0.5, "Pebble_Round_2": 0.5}
	var n := int((float(b.x1) - float(b.x0)) * (float(b.z1) - float(b.z0)) * 0.05)
	for i in n:
		var p := Vector2(rng.randf_range(b.x0 + 20, b.x1 - 20), rng.randf_range(b.z0 + 20, b.z1 - 20))
		if path_dist(p) < 0.6 or stream_info(p).x < 1.2:
			continue
		var pz: Dictionary = plan.plaza
		if absf(p.x - float(pz.x)) < float(pz.w) * 0.5 + 1 and absf(p.y - float(pz.z)) < float(pz.d) * 0.5 + 1:
			continue
		if _pad_dist(p.x, p.y) < 1.5 or _forecourt(p.x, p.y) > 0.2:
			continue
		var in_forest := p.y < -70.0 or absf(p.x) > 120.0
		var model: String = (forest_pool if in_forest else pool)[rng.randi() % (forest_pool if in_forest else pool).size()]
		var s := rng.randf_range(0.8, 1.2) * float(scale_of[model])
		_bucket(buckets, model, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, height(p.x, p.y) - 0.02, p.y)))
	for model in buckets:
		_chunked_multimesh(parent, model, NATURE + model + ".gltf", buckets[model], 30.0, false)
	stats.ground_cover = n

# --- Points d'activité, itinéraires, limites ---------------------------------------------

func _build_points() -> void:
	var pts := Node3D.new()
	pts.name = "ActivityPoints"
	root.add_child(pts)
	for p in L.points:
		var m := Marker3D.new()
		m.name = str(p[0])
		m.position = Vector3(p[2], height(p[2], p[3]), p[3])
		m.set_meta("activity_id", "%s:%s" % [L.id, p[0]])
		m.set_meta("kind", p[1])
		pts.add_child(m)
	var routes := Node3D.new()
	routes.name = "Routes"
	root.add_child(routes)
	for r in L.routes:
		var path := Node3D.new()
		path.name = str(r.id)
		path.set_meta("route_id", "%s:%s" % [L.id, r.id])
		routes.add_child(path)
		var i := 0
		for q in r.pts:
			var m := Marker3D.new()
			m.name = "wp_%02d" % i
			m.position = Vector3(q[0], height(q[0], q[1]), q[1])
			path.add_child(m)
			i += 1

func _build_bounds() -> void:
	var b: Dictionary = L.bounds
	var body := StaticBody3D.new()
	body.name = "WorldBounds"
	root.add_child(body)
	for d in [[Vector3(b.x0 + 8, 0, 0), Vector3.RIGHT], [Vector3(b.x1 - 8, 0, 0), Vector3.LEFT],
		[Vector3(0, 0, b.z0 + 8), Vector3.BACK], [Vector3(0, 0, b.z1 - 8), Vector3.FORWARD]]:
		var cs := CollisionShape3D.new()
		var wb := WorldBoundaryShape3D.new()
		wb.plane = Plane(d[1], d[0].dot(d[1]))
		cs.shape = wb
		body.add_child(cs)

# --- Utilitaires -------------------------------------------------------------------

func _mesh_of(path: String) -> Array:
	## Fusionne tous les maillages d'un modèle (repère du modèle) : [ArrayMesh].
	if _mesh_cache.has(path):
		return _mesh_cache[path]
	var scene := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(scene)
	var mesh := BuildingBuilder.merge(scene, scene)
	scene.free()
	_windify(mesh, path)
	_mesh_cache[path] = [mesh]
	return _mesh_cache[path]

var _wind_mats := {}

## Feuillages et herbes : matériau d'origine remplacé par le shader de vent (même texture).
func _windify(mesh: ArrayMesh, path: String) -> void:
	if not path.begins_with(NATURE):
		return
	var model := path.get_file().get_basename()
	var hgt := maxf(mesh.get_aabb().end.y, 0.3)
	var grass := model.begins_with("Grass") or model.begins_with("Flower") or model.begins_with("Clover") or model.begins_with("Fern") or model.begins_with("Plant")
	var tree := model.contains("Tree") or model.begins_with("Pine") or model.begins_with("Birch") or model.begins_with("Willow")
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as BaseMaterial3D
		if m == null:
			continue
		if tree and not (m.resource_name.begins_with("Leaves") or m.resource_name in ["Grass", "Flowers"]):
			# Tronc : s'efface en tramé quand la caméra s'en approche (jamais de tronc plein
			# écran entre la caméra et le joueur) ; même seuils que le feuillage.
			var bkey := "bark|" + m.resource_name
			if not _wind_mats.has(bkey):
				var bm := m.duplicate() as BaseMaterial3D
				bm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
				bm.distance_fade_min_distance = 1.2
				bm.distance_fade_max_distance = 2.6
				_wind_mats[bkey] = bm
			mesh.surface_set_material(i, _wind_mats[bkey])
			continue
		if not (m.resource_name.begins_with("Leaves") or m.resource_name in ["Grass", "Flowers"]):
			continue
		var key := "%s|%s" % [m.resource_name, model]
		if not _wind_mats.has(key):
			var sm := ShaderMaterial.new()
			sm.shader = load("res://assets/shaders/foliage_wind.gdshader")
			sm.resource_name = "Wind_" + m.resource_name
			sm.set_shader_parameter("albedo_tex", m.albedo_texture)
			sm.set_shader_parameter("albedo_color", m.albedo_color)
			sm.set_shader_parameter("alpha_cut", m.alpha_scissor_threshold if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.01)
			sm.set_shader_parameter("height_ref", hgt)
			sm.set_shader_parameter("sway", 0.09 if grass else clampf(hgt * 0.018, 0.04, 0.16))
			sm.set_shader_parameter("speed", 1.7 if grass else 1.1)
			_wind_mats[key] = sm
		mesh.surface_set_material(i, _wind_mats[key])

func _multimesh(parent: Node3D, label: String, path: String, xf: Array[Transform3D], vis_end: float, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh_of(path)[0]
	mm.instance_count = xf.size()
	var mesh_box: AABB = mm.mesh.get_aabb()
	var box := AABB()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		var b: AABB = xf[i] * mesh_box
		box = b if i == 0 else box.merge(b)
	# Boîte explicite : celle calculée à l'exécution n'est pas conservée dans la scène figée,
	# et une boîte nulle ferait éliminer toute la tuile par le moteur.
	mm.custom_aabb = box
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
		mmi.visibility_range_end_margin = 8.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)
	return mmi

func _chunked_multimesh(parent: Node3D, model: String, path: String, xf: Array, vis_end: float, shadows := true) -> void:
	var cells := {}
	for t in xf:
		var key := Vector2i(floori(t.origin.x / VEG_CHUNK), floori(t.origin.z / VEG_CHUNK))
		if not cells.has(key):
			cells[key] = [] as Array[Transform3D]
		cells[key].append(t)
	for key in cells:
		_multimesh(parent, "%s_%d_%d" % [model, key.x, key.y], path, cells[key], vis_end, shadows)

func _place_model(parent: Node3D, path: String, pos: Vector3, yaw: float, scale := Vector3.ONE, col_size := Vector3.ZERO) -> Node3D:
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees.y = yaw
	inst.scale = scale
	parent.add_child(inst)
	if col_size != Vector3.ZERO:
		var body := StaticBody3D.new()
		inst.add_child(body)
		_box_shape(body, Vector3(0, col_size.y * 0.5, 0), col_size / scale)
	return inst

func _box_shape(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = center
	body.add_child(cs)
