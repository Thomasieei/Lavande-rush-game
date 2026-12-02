class_name BuildingBuilder
extends RefCounted
## Assemble un bâtiment à partir des modules Medieval Village MegaKit selon une fiche
## (world/prefabs/specs.json), puis le fusionne pour Android :
##   - coque : un seul maillage par matériau (≈ 6-9 surfaces), LOD automatiques ;
##   - intérieur : maillage fusionné séparé, visible seulement de près ;
##   - collisions : boîtes par pan de mur (ouverture de porte réelle), sols, volume de toit
##     réservé à la caméra ;
##   - portes animées, points d'activité (Marker3D avec ID stable), occulteur boîte.
## Repère : origine au centre de l'emprise au sol, façade principale vers +Z, mètres.
## Convention des modules : murs 2 m de large, 3 m de haut par étage, face extérieure en +Z local.

const ARCH := "res://assets/architecture/glTF/"
const PROPS := "res://assets/props/Exports/glTF/"
const FLOOR_H := 3.0
const CAMERA_LAYER := 1 << 2        # couche 3 : bloque la caméra, pas les personnages
const WORLD_LAYER := 1

var spec: Dictionary
var root: Node3D
var shell := Node3D.new()          # modules de coque (fusionnés)
var interior := Node3D.new()       # mobilier intérieur (fusionné)
var detail := Node3D.new()         # décor extérieur proche (fusionné, distance réduite)
var body := StaticBody3D.new()   # méta « surface » = bois (planchers), posée dans build()
var camera_body := StaticBody3D.new()
var points := Node3D.new()
var doors := Node3D.new()
var _scene_cache := {}

# Dimensions locales (avant rotation finale) : faîtage selon Z, pignon de largeur gw en X.
var gw := 6
var length := 8
var floors := 1

func build(s: Dictionary) -> Node3D:
	spec = s
	gw = int(s.gable_width)
	length = int(s.length)
	floors = int(s.get("floors", 1))
	root = Node3D.new()
	root.name = str(s.id).to_pascal_case()
	var frame := Node3D.new()      # repère de construction, tourné pour que la porte regarde +Z
	frame.name = "Frame"
	root.add_child(frame)
	for n in [shell, interior, detail, doors, points]:
		frame.add_child(n)
	shell.name = "Shell"
	interior.name = "Interior"
	detail.name = "Detail"
	doors.name = "Doors"
	points.name = "ActivityPoints"
	body.name = "Collision"
	body.set_meta("surface", "wood")
	body.collision_layer = WORLD_LAYER
	camera_body.name = "CameraBlock"
	camera_body.collision_layer = CAMERA_LAYER
	frame.add_child(body)
	frame.add_child(camera_body)
	_build_walls()
	_build_floors()
	_build_roof()
	for item in s.get("exterior", []):
		_place(detail, item)
	for item in s.get("interior", []):
		_place(interior, item)
	for p in s.get("points", []):
		_point(p)
	frame.rotation_degrees.y = {"front": 0.0, "right": -90.0, "back": 180.0, "left": 90.0}[str(s.door.side)]
	return root

# --- Murs ------------------------------------------------------------------------

## Côtés : front (+Z), back (-Z), right (+X), left (-X). Emplacements de 2 m numérotés
## de gauche à droite vus de l'extérieur.
func _side_info(side: String) -> Dictionary:
	match side:
		"front": return {"n": gw / 2, "yaw": 0.0, "origin": Vector3(-gw * 0.5 + 1.0, 0, length * 0.5), "step": Vector3(2, 0, 0)}
		"back": return {"n": gw / 2, "yaw": 180.0, "origin": Vector3(gw * 0.5 - 1.0, 0, -length * 0.5), "step": Vector3(-2, 0, 0)}
		"right": return {"n": length / 2, "yaw": 90.0, "origin": Vector3(gw * 0.5, 0, length * 0.5 - 1.0), "step": Vector3(0, 0, -2)}
		_: return {"n": length / 2, "yaw": -90.0, "origin": Vector3(-gw * 0.5, 0, -length * 0.5 + 1.0), "step": Vector3(0, 0, 2)}

func _build_walls() -> void:
	var door: Dictionary = spec.door
	var styles: Array = spec.get("styles", ["brick", "plaster"])
	for f in floors:
		var style: String = styles[mini(f, styles.size() - 1)]
		var y := f * FLOOR_H
		for side in ["front", "back", "right", "left"]:
			var info := _side_info(side)
			var windows: Array[int] = []
			for w in spec.get("windows", {}).get(side, []):
				windows.append(int(w))   # JSON lit les nombres en flottants
			var runs: Array = []          # segments pleins pour la collision
			var run_start := -1
			for i in info.n:
				var pos: Vector3 = info.origin + info.step * i + Vector3(0, y, 0)
				var is_door: bool = f == 0 and side == door.side and i == int(door.slot)
				var is_extra_door: bool = f == 0 and (spec.get("extra_doors", []) as Array).has("%s:%d" % [side, i])
				is_door = is_door and int(door.slot) == i
				var is_window: bool = windows.has(i) or (f > 0 and windows.is_empty() and i % 2 == 1)
				var kind := "door" if (is_door or is_extra_door) else ("window" if is_window else "plain")
				_add(shell, _wall_piece(style, kind), pos, info.yaw)
				if style == "timber" and kind == "plain":
					_add(shell, ARCH + "Wall_Plaster_WoodGrid.gltf", pos, info.yaw)   # colombage posé sur l'enduit
				if is_window:
					_add(shell, ARCH + ("Window_Wide_Flat1.gltf" if style == "timber" else "Window_Wide_Round1.gltf"), pos, info.yaw)
					if spec.get("shutters", true):
						_add(detail, ARCH + ("WindowShutters_Wide_Flat_Open.gltf" if style == "timber" else "WindowShutters_Wide_Round_Open.gltf"), pos, info.yaw)
				if f == 0 and style != "wood":
					_add(shell, ARCH + "Wall_BottomCover.gltf", pos, info.yaw)
				if is_door or is_extra_door:
					if run_start >= 0:
						runs.append([run_start, i - 1])
						run_start = -1
					_door_collision(pos, info.yaw, y)
					if is_door:
						_door(pos, info.yaw, bool(spec.get("enterable", false)))
					else:
						_add(shell, ARCH + "Door_2_Round.gltf", pos + Basis(Vector3.UP, deg_to_rad(info.yaw)) * Vector3(-0.53, 0, -0.05), info.yaw)
				elif run_start < 0:
					run_start = i
			if run_start >= 0:
				runs.append([run_start, info.n - 1])
			for r in runs:
				var a: Vector3 = info.origin + info.step * r[0]
				var b: Vector3 = info.origin + info.step * r[1]
				var mid: Vector3 = (a + b) * 0.5 + Vector3(0, y + FLOOR_H * 0.5, 0)
				var span: float = (r[1] - r[0] + 1) * 2.0
				_box(body, mid, Vector3(span + 0.2, FLOOR_H, 0.4), info.yaw, Vector3(0, 0, -0.11))
		for cx in [-1, 1]:
			for cz in [-1, 1]:
				_add(shell, ARCH + ("Corner_Exterior_Wood.gltf"), Vector3(cx * gw * 0.5, y, cz * length * 0.5), 0.0)

func _wall_piece(style: String, kind: String) -> String:
	var table := {
		"brick": {"plain": "Wall_UnevenBrick_Straight", "window": "Wall_UnevenBrick_Window_Wide_Round", "door": "Wall_UnevenBrick_Door_Round"},
		"plaster": {"plain": "Wall_Plaster_Straight", "window": "Wall_Plaster_Window_Wide_Round", "door": "Wall_Plaster_Door_Round"},
		"timber": {"plain": "Wall_Plaster_Straight", "window": "Wall_Plaster_Window_Wide_Flat", "door": "Wall_Plaster_Door_Flat"},
	}
	return ARCH + str(table.get(style, table.plaster)[kind]) + ".gltf"

func _door_collision(pos: Vector3, yaw: float, y: float) -> void:
	# Embrasure : deux jambages + linteau ; passage libre 1,2 m × 2,3 m.
	for sx in [-0.8, 0.8]:
		_box(body, pos + Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(sx, 0, 0) + Vector3(0, FLOOR_H * 0.5, 0), Vector3(0.4, FLOOR_H, 0.4), yaw, Vector3(0, 0, -0.11))
	_box(body, pos + Vector3(0, 2.65, 0), Vector3(2.0, 0.7, 0.4), yaw, Vector3(0, 0, -0.11))

## Porte : battant pivotant (nœud séparé, non fusionné). Les bâtiments ouverts au joueur
## ont une porte qui s'ouvre à l'approche (joueur et futurs PNJ) ; les autres restent fermées.
func _door(pos: Vector3, yaw: float, enterable: bool) -> void:
	var hinge := Node3D.new()
	hinge.name = "Door_%d" % doors.get_child_count()
	doors.add_child(hinge)
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	hinge.position = pos + b * Vector3(-0.53, 0, -0.05)
	hinge.rotation_degrees.y = yaw
	var leaf := _instance(ARCH + str(spec.get("door_model", "Door_1_Round")) + ".gltf")
	hinge.add_child(leaf)
	if enterable:
		hinge.set_script(load("res://world/interactables/auto_door.gd"))
		hinge.set_meta("door_id", "%s_door" % spec.id)
	else:
		var col := StaticBody3D.new()
		col.collision_layer = WORLD_LAYER
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(1.2, 2.3, 0.15)
		cs.shape = bx
		cs.position = Vector3(0.53, 1.15, 0)
		col.add_child(cs)
		hinge.add_child(col)

# --- Sols, plafonds, toit -----------------------------------------------------------

func _build_floors() -> void:
	var tile: String = ARCH + str(spec.get("floor_tile", "Floor_WoodDark")) + ".gltf"
	for x in gw / 2:
		for z in length / 2:
			var p := Vector3(-gw * 0.5 + 1.0 + x * 2.0, 0.02, -length * 0.5 + 1.0 + z * 2.0)
			_add(shell, tile, p, 0.0)
			if bool(spec.get("enterable", false)):
				# Plafond du rez-de-chaussée (dessous retourné du plancher de l'étage ou du comble).
				_add(shell, ARCH + "Floor_WoodDark.gltf", p + Vector3(0, FLOOR_H - 0.04, 0), 0.0, Vector3(180, 0, 0))
	_box(body, Vector3(0, -0.1, 0), Vector3(gw, 0.24, length), 0.0)
	if bool(spec.get("enterable", false)):
		_box(camera_body, Vector3(0, FLOOR_H + 0.1, 0), Vector3(gw, 0.2, length), 0.0)

func _build_roof() -> void:
	var top := floors * FLOOR_H
	var roof_name := "Roof_RoundTiles_%dx%d" % [gw, length]
	_add(shell, ARCH + roof_name + ".gltf", Vector3(0, top, 0), 0.0)
	_add(shell, ARCH + "Roof_Front_Brick%d.gltf" % gw, Vector3(0, top, length * 0.5), 0.0)
	_add(shell, ARCH + "Roof_Front_Brick%d.gltf" % gw, Vector3(0, top, -length * 0.5), 180.0)
	var ridge: float = {4: 3.7, 6: 4.9, 8: 6.0}[gw]
	# Volume du toit pour la caméra (jamais dans les combles).
	_box(camera_body, Vector3(0, top + ridge * 0.35, 0), Vector3(gw * 0.8, ridge * 0.7, length + 0.6), 0.0)
	if not bool(spec.get("enterable", false)):
		_box(camera_body, Vector3(0, top * 0.5, 0), Vector3(gw - 0.5, top - 0.2, length - 0.5), 0.0)
	for c in spec.get("chimneys", []):
		_add(shell, ARCH + "Prop_Chimney.gltf", Vector3(float(c[0]), top + ridge * float(c[2]), float(c[1])), 0.0)

# --- Placement générique ---------------------------------------------------------------

## item : {"m": modèle (chemin relatif à props/ ou arch:...), "p": [x,y,z], "r": lacet, "s": échelle, "col": [sx,sy,sz]}
func _place(parent: Node3D, item: Dictionary) -> void:
	var m := str(item.m)
	var path := (ARCH + m.substr(5) if m.begins_with("arch:") else PROPS + m) + ".gltf"
	var p: Array = item.p
	var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
	var inst := _add(parent, path, pos, float(item.get("r", 0.0)))
	if item.has("s"):
		inst.scale = Vector3.ONE * float(item.s)
	if item.has("col"):
		var c: Array = item.col
		_box(body, pos + Vector3(0, float(c[1]) * 0.5, 0), Vector3(float(c[0]), float(c[1]), float(c[2])), float(item.get("r", 0.0)))

func _point(p: Dictionary) -> void:
	var m := Marker3D.new()
	m.name = str(p.id)
	var pos: Array = p.p
	m.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	m.rotation_degrees.y = float(p.get("r", 0.0))
	m.set_meta("activity_id", "%s.%s" % [spec.id, p.id])
	m.set_meta("kind", str(p.kind))
	points.add_child(m)

func _instance(path: String) -> Node3D:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path)
		if _scene_cache[path] == null:
			push_error("BuildingBuilder: module absent " + path)
	return (_scene_cache[path] as PackedScene).instantiate() as Node3D

func _add(parent: Node3D, path: String, pos: Vector3, yaw: float, euler := Vector3.ZERO) -> Node3D:
	var inst := _instance(path)
	inst.position = pos
	inst.rotation_degrees = Vector3(euler.x, yaw + euler.y, euler.z)
	parent.add_child(inst)
	return inst

func _box(parent: StaticBody3D, center: Vector3, size: Vector3, yaw: float, local_offset := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	cs.transform = Transform3D(b, center + b * local_offset)
	parent.add_child(cs)

# --- Fusion pour le mobile ------------------------------------------------------------

## Transformée de `node` dans le repère de `base` (fonctionne hors de l'arbre de scène).
static func _relative(node: Node3D, base: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != base:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf

## Fusionne tous les maillages d'un groupe en un ArrayMesh par matériau, avec LOD.
static func merge(group: Node3D, relative_to: Node3D) -> ArrayMesh:
	return merge_list(group.find_children("*", "MeshInstance3D", true, false), relative_to)

const ARRAY_DIR := "res://assets/architecture/array/"
static var _array_table := {}
static var _array_mat: Material

## Table matériau MegaKit -> couche du Texture2DArray (voir tools/build_material_array.gd).
static func array_table() -> Dictionary:
	if _array_table.is_empty() and FileAccess.file_exists(ARRAY_DIR + "layers.json"):
		_array_table = JSON.parse_string(FileAccess.get_file_as_string(ARRAY_DIR + "layers.json")).materials
		_array_mat = load(ARRAY_DIR + "megakit_array.tres")
	return _array_table

static func merge_list(list: Array, relative_to: Node3D) -> ArrayMesh:
	var tools := {}   # nom de matériau -> SurfaceTool (chaque glTF importe sa propre copie du
	var mats := {}    # même matériau MegaKit : on les unifie par nom pour fusionner vraiment)
	var table := array_table()
	# Matériaux opaques MegaKit : tous dans UNE surface (couche de texture en UV2.x).
	var av := PackedVector3Array()
	var an := PackedVector3Array()
	var auv := PackedVector2Array()
	var auv2 := PackedVector2Array()
	var acol := PackedColorArray()
	var aidx := PackedInt32Array()
	for mi in list:
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null:
			continue
		var xf: Transform3D = _relative(mi, relative_to)
		var nb := xf.basis.inverse().transposed()
		for s in m.get_surface_count():
			var mat: Material = (mi as MeshInstance3D).get_active_material(s)
			var key: String = mat.resource_name if mat and not mat.resource_name.is_empty() else str(mat)
			if table.has(key):
				var info: Dictionary = table[key]
				var arr := m.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var col = arr[Mesh.ARRAY_COLOR] if bool(info.vertex_color) else null
				var tint := Color(info.tint[0], info.tint[1], info.tint[2])
				var base := av.size()
				var layer := Vector2(float(info.layer), 0.0)
				for i in v.size():
					av.append(xf * v[i])
					an.append((nb * nn[i]).normalized())
					auv.append(uv[i] if i < uv.size() else Vector2.ZERO)
					auv2.append(layer)
					acol.append(((col[i] as Color) * tint) if col != null else tint)
				var ii = arr[Mesh.ARRAY_INDEX]
				if ii == null:
					for i in v.size():
						aidx.append(base + i)
				else:
					for i in (ii as PackedInt32Array):
						aidx.append(base + i)
				continue
			if not tools.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[key] = st
				mats[key] = mat
			(tools[key] as SurfaceTool).append_from(m, s, xf)
	var importer := ImporterMesh.new()
	if not av.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = av
		arrays[Mesh.ARRAY_NORMAL] = an
		arrays[Mesh.ARRAY_TEX_UV] = auv
		arrays[Mesh.ARRAY_TEX_UV2] = auv2
		arrays[Mesh.ARRAY_COLOR] = acol
		arrays[Mesh.ARRAY_INDEX] = aidx
		var st := SurfaceTool.new()
		st.create_from_arrays(arrays)
		st.index()
		st.generate_tangents()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, _array_mat, "megakit_array")
	for key in tools:
		var st: SurfaceTool = tools[key]
		st.index()
		var arrays := st.commit_to_arrays()
		if arrays[Mesh.ARRAY_TEX_UV] != null:   # modèles sans UV (accessoires RPG) : pas de tangentes
			st.create_from_arrays(arrays)
			st.generate_tangents()
			arrays = st.commit_to_arrays()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mats[key], key)
	importer.generate_lods(25.0, 60.0, [])
	return importer.get_mesh()


## HLOD lointain : tout le bâtiment en une seule surface (1 appel de dessin). La couleur de chaque
## sommet est échantillonnée dans la texture d'albédo réelle (planches de trim MegaKit) à son UV,
## multipliée par la couleur du matériau : les poutres, tuiles et enduits gardent leur teinte.
const FAR_TRIS := 6000
const FAR_MIN_TRIS := 2500

static func bake_far(nodes: Array, relative_to: Node3D, mat: Material) -> ArrayMesh:
	var cache := {}
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for root in nodes:
		for mi in (root as Node).find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (mi as MeshInstance3D).mesh
			if m == null or not (mi as MeshInstance3D).visible:
				continue
			var xf: Transform3D = _relative(mi, relative_to)
			var nb := xf.basis.inverse().transposed()
			for si in m.get_surface_count():
				var arr := m.surface_get_arrays(si)
				var mt := (mi as MeshInstance3D).get_active_material(si) as BaseMaterial3D
				var tint := mt.albedo_color if mt else Color.WHITE
				var img: Image = _sample_image(mt.albedo_texture if mt else null, cache)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var uv = arr[Mesh.ARRAY_TEX_UV]
				var base := verts.size()
				for i in v.size():
					verts.append(xf * v[i])
					norms.append((nb * n[i]).normalized())
					var c := tint
					if img != null and uv != null:
						var t: Vector2 = uv[i]
						var x := posmod(int(t.x * img.get_width()), img.get_width())
						var y := posmod(int(t.y * img.get_height()), img.get_height())
						c = img.get_pixel(x, y) * tint * 1.12   # compense l'absence de carte normale/AO
					cols.append(Color(c.r, c.g, c.b, 1.0))
				var ii = arr[Mesh.ARRAY_INDEX]
				if ii == null:
					for i in v.size():
						idx.append(base + i)
				else:
					for i in (ii as PackedInt32Array):
						idx.append(base + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	# Soudure des sommets identiques : sans elle, la simplification LOD ne peut rien réduire.
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.index()
	var welded := st.commit_to_arrays()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, welded, [], {}, mat, "far")
	importer.generate_lods(25.0, 60.0, [])
	# Un bâtiment vu à 38 m et plus couvre ~100 px : on garde comme base le premier niveau
	# simplifié sous FAR_TRIS triangles (silhouette, toit, colombages restent lisibles).
	var best := -1
	var lc := importer.get_surface_lod_count(0)
	for l in lc:
		best = l
		if importer.get_surface_lod_indices(0, l).size() / 3 <= FAR_TRIS:
			break
	# Un saut trop brutal (murs disparus) : on reprend le niveau précédent.
	if best > 0 and importer.get_surface_lod_indices(0, best).size() / 3 < FAR_MIN_TRIS:
		best -= 1
	if best >= 0:
		welded[Mesh.ARRAY_INDEX] = importer.get_surface_lod_indices(0, best)
		importer = ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, welded, [], {}, mat, "far")
		importer.generate_lods(25.0, 60.0, [])
	return importer.get_mesh()

static func _sample_image(tex: Texture2D, cache: Dictionary) -> Image:
	if tex == null:
		return null
	var key := tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_instance_id())
	if cache.has(key):
		return cache[key]
	var img := tex.get_image()
	if img != null:
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(64, 64, Image.INTERPOLATE_LANCZOS)   # moyenne locale ≈ ce qu'on voit à 40 m+
	cache[key] = img
	return img
