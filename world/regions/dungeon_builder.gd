class_name DungeonBuilder
extends RefCounted
## Construit la crypte à partir du plan posé à la main (dungeon_layout.json), en modules MegaKit
## (moellons, briques, dalles) et accessoires de la même famille. Cases de 2 m.
## Murs : face extérieure du module (+Z) tournée vers la salle, donc parement de pierre à l'intérieur.
## Toute la géométrie est ensuite fusionnée par cellules de 12 m (≤ 8 lumières par maillage).

const ARCH := "res://assets/architecture/glTF/"
const PROPS := "res://assets/props/Exports/glTF/"
const NATURE := "res://assets/nature/glTF/"
const WALL_H := 3.12
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var L: Dictionary
var root: Node3D
var geo: Node3D          # géométrie décorative (fusionnée ensuite)
var body: StaticBody3D   # collisions simplifiées (boîtes)
var cells := {}          # Vector2i -> {area, floor, ceil, stairs: {top, bottom, dir}}
var area_of := {}        # id -> area
var torches: Array[Transform3D] = []
var stats := {"cells": 0, "walls": 0, "lights": 0, "props": 0}

func build(layout: Dictionary) -> Node3D:
	L = layout
	root = Node3D.new()
	root.name = "Dungeon"
	root.set_meta("interior", true)
	root.set_meta("region_id", "bourg_reference")
	geo = Node3D.new()
	geo.name = "Geometry"
	root.add_child(geo)
	body = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1 | (1 << 2)
	body.set_meta("surface", "stone")
	root.add_child(body)
	_collect()
	_floors_and_ceilings()
	_walls()
	_pillars()
	_dais()
	_exit()
	_props()
	_guardian_room()
	_lights()
	_points()
	return root

## Salle du gardien : identité propre (repères de combat lisibles) — cercle runique au sol qui
## délimite l'arène, deux braseros allumés, ossements et crânes au pied de l'estrade, trône
## d'ossements derrière le point d'apparition du gardien.
const RPG := "res://assets/props/rpg/"

func _guardian_room() -> void:
	var a: Dictionary = area_of.get("salle_du_gardien", {})
	if a.is_empty():
		return
	var lvl := float(a.get("level", 0))
	var arena := Vector3(8.0, lvl + 0.03, 52.0)
	# Cercle runique (sous root : matériau émissif conservé, hors fusion de la géométrie).
	var runes := MeshInstance3D.new()
	runes.name = "RuneCircle"
	var pm := PlaneMesh.new()
	pm.size = Vector2(10.5, 10.5)
	runes.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/rune_circle.gdshader")
	mat.set_shader_parameter("tint", Color(0.35, 0.6, 1.0))
	mat.set_shader_parameter("intensity", 0.55)
	runes.material_override = mat
	runes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	runes.position = arena
	root.add_child(runes)
	# Braseros : chaudron sur trépied de pierre, trois flammes chacun, lumière chaude propre.
	var fire_xf: Array[Transform3D] = []
	for bp in [Vector3(1.4, lvl, 50.0), Vector3(14.6, lvl, 50.0)]:
		var cau := _place(PROPS + "Cauldron.gltf", bp, 0.0, Vector3.ONE * 1.25)
		var top := _aabb(cau).end.y
		for k in 3:
			# Trois langues de feu croisées au-dessus de la vasque.
			fire_xf.append(Transform3D(Basis(Vector3.UP, k * PI / 3.0), Vector3(bp.x, top - 0.12, bp.z)))
		_box(bp + Vector3(0, 0.5, 0), Vector3(1.1, 1.0, 1.1))
		torches.append(Transform3D(Basis(), bp + Vector3(0, 1.2, -0.6)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(0.75, 1.05)
	q.center_offset = Vector3(0, 0.45, 0)
	var fm := ShaderMaterial.new()
	fm.shader = load("res://assets/shaders/torch_flame.gdshader")
	q.material = fm
	mm.mesh = q
	mm.instance_count = fire_xf.size()
	for i in fire_xf.size():
		mm.set_instance_transform(i, fire_xf[i])
	var fire := MultiMeshInstance3D.new()
	fire.name = "BrazierFire"
	fire.multimesh = mm
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fire)
	# Trône d'ossements : rochers sombres et crânes derrière l'apparition du gardien.
	var throne := Vector3(8.0, lvl + 0.5, 63.2)
	var bones := [[throne + Vector3(-0.6, 0.15, 0.0), 0.24, "Skull", 20.0], [throne + Vector3(0.3, 0.12, -0.2), 0.22, "Skull", -35.0],
		[throne + Vector3(1.0, 0.45, 0.4), 0.2, "Skull", 80.0], [throne + Vector3(-1.2, 0.5, 0.4), 0.2, "Skull", -60.0],
		[throne + Vector3(0.0, 0.05, 0.5), 0.45, "Bone", 15.0], [throne + Vector3(-0.9, 0.05, -0.4), 0.42, "Bone", 100.0]]
	# Ossements épars au pied de l'estrade et le long de l'arène.
	var scatter := [[2.5, 56.4], [5.2, 57.2], [11.5, 56.8], [13.8, 57.4], [-3.0, 48.5], [18.0, 60.0], [-4.5, 61.0], [16.4, 47.6], [0.4, 66.5], [15.2, 67.2]]
	for i in scatter.size():
		var sp: Array = scatter[i]
		bones.append([Vector3(sp[0], lvl, sp[1]), 0.42 if i % 3 else 0.22, "Bone" if i % 3 else "Skull", i * 47.0])
		bones.append([Vector3(sp[0] + 0.35, lvl, sp[1] - 0.25), 0.38, "Bone", i * 83.0 + 40.0])
	for bspec in bones:
		_place_sized(RPG + str(bspec[2]) + ".glb", bspec[0], float(bspec[3]), float(bspec[1]))
	_place(PROPS + "Chain_Coil.gltf", Vector3(-0.2, lvl, 56.0), 120.0)
	_place(PROPS + "Chain_Coil.gltf", Vector3(16.2, lvl, 57.0), 300.0)
	stats.guardian_room = bones.size() + 8

## Modèle mis à l'échelle sur sa plus grande dimension (modèles RPG en unités inconnues).
func _place_sized(path: String, pos: Vector3, yaw_deg: float, size_m: float) -> void:
	var inst := _place(path, pos, yaw_deg)
	var box := _aabb(inst)
	var cur := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if cur > 0.0001:
		inst.scale = Vector3.ONE * (size_m / cur)
		inst.position.y = pos.y - (box.position.y - inst.position.y) * (size_m / cur)

func _collect() -> void:
	for a in L.areas:
		area_of[a.id] = a
		var r: Array = a.rect
		for x in range(int(r[0]), int(r[2]) + 1):
			for z in range(int(r[1]), int(r[3]) + 1):
				var c := {"area": a}
				if a.kind == "stairs":
					c.stairs = {"top": float(a.top), "bottom": float(a.bottom), "dir": Vector2i(int(a.dir[0]), int(a.dir[1]))}
					# Chaque case d'escalier descend d'une part égale de la volée.
					var n := (int(r[3]) - int(r[1]) + 1) if a.dir[1] != 0 else (int(r[2]) - int(r[0]) + 1)
					var k := (z - int(r[1])) if a.dir[1] > 0 else ((int(r[3]) - z) if a.dir[1] < 0 else ((x - int(r[0])) if a.dir[0] > 0 else (int(r[2]) - x)))
					var step := (float(a.top) - float(a.bottom)) / n
					c.stairs.top = float(a.top) - step * k
					c.stairs.bottom = c.stairs.top - step
					c.floor = c.stairs.bottom
					c.ceil = float(a.top) + WALL_H * int(a.h)
				else:
					c.floor = float(a.level)
					c.ceil = float(a.level) + WALL_H * int(a.h)
				cells[Vector2i(x, z)] = c
	for p in L.pillars:
		cells.erase(Vector2i(int(p[0]), int(p[1])))
	stats.cells = cells.size()

func center(c: Vector2i) -> Vector3:
	return Vector3(c.x * 2.0 + 1.0, 0, c.y * 2.0 + 1.0)

## Hauteur du sol au bord de la case, côté `d`.
func edge_floor(c: Vector2i, d: Vector2i) -> float:
	var info: Dictionary = cells[c]
	if info.has("stairs"):
		return info.stairs.top if d == -info.stairs.dir else info.stairs.bottom
	return info.floor

func _place(path: String, pos: Vector3, yaw_deg: float, scale := Vector3.ONE, parent: Node3D = null) -> Node3D:
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	inst.scale = scale
	(parent if parent else geo).add_child(inst)
	return inst

func _box(center_pos: Vector3, size: Vector3, basis := Basis()) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.transform = Transform3D(basis, center_pos)
	body.add_child(cs)

func _floors_and_ceilings() -> void:
	for c in cells:
		var info: Dictionary = cells[c]
		var p := center(c)
		if info.has("stairs"):
			var s: Dictionary = info.stairs
			var d: Vector2i = s.dir
			# Le module monte vers -Z local (vérifié en capture) : la descente suit +Z local = `dir`.
			var yaw := rad_to_deg(atan2(float(d.x), float(d.y)))
			var st := _place(ARCH + "Stairs_Exterior_Straight.gltf", p + Vector3(0, s.bottom, 0), yaw, Vector3(1.0, (s.top - s.bottom) / 1.0, 1.0))
			st.set_meta("stairs", true)
			# Collision : rampe simple (pas de marches physiques, aucun accrochage).
			var run := 2.0
			var rise: float = s.top - s.bottom
			var ang := atan2(rise, run)
			var dir3 := Vector3(d.x, 0, d.y)
			var axis := Vector3.UP.cross(dir3).normalized()
			var b := Basis(axis, ang) * Basis.looking_at(dir3, Vector3.UP)   # +dir vers le bas
			_box(p + Vector3(0, (s.top + s.bottom) * 0.5 - 0.15, 0), Vector3(2.0, 0.3, sqrt(run * run + rise * rise) + 0.05), b)
		else:
			var floor_model: String = info.area.get("floor", "Floor_Brick")
			_place(ARCH + floor_model + ".gltf", p + Vector3(0, info.floor, 0), float((c.x * 7 + c.y * 3) % 4) * 90.0)
			_box(p + Vector3(0, info.floor - 0.15, 0), Vector3(2.0, 0.3, 2.0))
		var ceil := _place(ARCH + "Floor_Brick.gltf", p + Vector3(0, info.ceil, 0), 0.0)
		ceil.rotation_degrees.x = 180.0
		_box(p + Vector3(0, info.ceil + 0.15, 0), Vector3(2.0, 0.3, 2.0))

func _wall_stack(c: Vector2i, d: Vector2i, y0: float, y1: float, torch_ok: bool) -> void:
	var n := maxi(int(ceil((y1 - y0) / WALL_H - 0.02)), 1)
	var edge := center(c) + Vector3(d.x, 0, d.y) * 1.0
	var yaw := rad_to_deg(atan2(float(-d.x), float(-d.y)))
	for k in n:
		_place(ARCH + "Wall_UnevenBrick_Straight.gltf", edge + Vector3(0, y0 + k * WALL_H, 0), yaw)
		stats.walls += 1
	var out := Vector3(d.x, 0, d.y)
	_box(edge + out * 0.11 + Vector3(0, (y0 + y0 + n * WALL_H) * 0.5, 0), Vector3(2.0 if d.y != 0 else 0.42, n * WALL_H, 0.42 if d.y != 0 else 2.0))
	# Torches : une case sur trois le long des murs pleins, à hauteur d'homme.
	if torch_ok and (c.x * 3 + c.y * 5) % 7 == 0:
		var tp := edge - out * 0.1 + Vector3(0, y0 + 2.0, 0)
		var t := _place(PROPS + "Torch_Metal.gltf", tp, yaw)
		torches.append(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), tp))
		t.set_meta("flame", true)

func _walls() -> void:
	for c in cells:
		var info: Dictionary = cells[c]
		for d in DIRS:
			var n: Vector2i = c + d
			var y0: float = edge_floor(c, d)
			if not cells.has(n):
				_wall_stack(c, d, minf(y0, info.floor), info.ceil, not info.has("stairs"))
				continue
			var ni: Dictionary = cells[n]
			if float(ni.ceil) < float(info.ceil) - 0.05:
				_wall_stack(c, d, float(ni.ceil), float(info.ceil), false)
			var nf := edge_floor(n, -d)
			if nf > y0 + 0.05:
				_wall_stack(c, d, y0, nf, false)

## Piliers : une case pleine entourée de 4 murs (déjà posés par _walls) + chapiteau de pierre.
func _pillars() -> void:
	for p in L.pillars:
		var c := Vector2i(int(p[0]), int(p[1]))
		var pos := center(c)
		var lvl := 0.0
		for d in DIRS:
			if cells.has(c + d):
				lvl = float(cells[c + d].floor)
		for k in 4:
			var yaw := k * 90.0
			_place(ARCH + "Prop_ExteriorBorder_Straight1.gltf", pos + Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(0, lvl, 1.05), yaw)

func _dais() -> void:
	var dz: Dictionary = L.dais
	var r: Array = dz.rect
	var h := float(dz.height)
	for x in range(int(r[0]), int(r[2]) + 1):
		for z in range(int(r[1]), int(r[3]) + 1):
			var c := Vector2i(x, z)
			var lvl := float(cells[c].floor)
			var p := center(c) + Vector3(0, lvl, 0)
			_place(ARCH + "Floor_RedBrick.gltf", p + Vector3(0, h, 0), 0.0)
			var edge := x == int(r[0]) or x == int(r[2]) or z == int(r[1]) or z == int(r[3])
			if edge:
				for d in DIRS:
					var n: Vector2i = c + d
					if n.x < int(r[0]) or n.x > int(r[2]) or n.y < int(r[1]) or n.y > int(r[3]):
						var yaw := rad_to_deg(atan2(float(d.x), float(d.y)))
						_place(ARCH + "Prop_ExteriorBorder_Straight1.gltf", p + Vector3(d.x, 0, d.y) * 0.65, yaw, Vector3(1, h / 0.13, 1))
	# Collision : estrade + marches basses (0,3 m) sur ses quatre côtés.
	var x0 := float(r[0]) * 2.0
	var x1 := float(r[2]) * 2.0 + 2.0
	var z0 := float(r[1]) * 2.0
	var z1 := float(r[3]) * 2.0 + 2.0
	var lvl0 := float(cells[Vector2i(int(r[0]), int(r[1]))].floor)
	_box(Vector3((x0 + x1) * 0.5, lvl0 + h * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, h, z1 - z0))
	_box(Vector3((x0 + x1) * 0.5, lvl0 + h * 0.25, (z0 + z1) * 0.5), Vector3(x1 - x0 + 1.2, h * 0.5, z1 - z0 + 1.2))

## Sortie : volée montante contre le mur nord de l'entrée, lumière du jour au sommet.
func _exit() -> void:
	var ex: Dictionary = L.exit_stairs
	var mid := Vector3.ZERO
	for cc in ex.cells:
		var c := Vector2i(int(cc[0]), int(cc[1]))
		var p := center(c)
		mid += p
		_place(ARCH + "Stairs_Exterior_Straight.gltf", p + Vector3(0, 0, 0), 0.0)
	mid /= float(ex.cells.size())
	var day := OmniLight3D.new()
	day.light_color = Color(0.75, 0.85, 1.0)
	day.light_energy = 1.3
	day.omni_range = 7.5
	day.position = mid + Vector3(0, 2.6, -0.3)
	root.add_child(day)
	stats.lights += 1
	var glow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 2.0)
	glow.mesh = q
	# Lueur du jour : dégradé vertical (clair en haut, fondu vers le bas), sans texture lourde.
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var grad := Gradient.new()
	grad.set_color(0, Color(0.85, 0.92, 1.0, 0.95))
	grad.set_color(1, Color(0.55, 0.65, 0.8, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 4
	gt.height = 64
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	m.albedo_texture = gt
	glow.material_override = m
	glow.position = mid + Vector3(0, 2.1, -0.85)
	root.add_child(glow)
	var portal := Area3D.new()
	portal.name = "ExitToOverworld"
	portal.set_script(load("res://world/interactables/zone_portal.gd"))
	portal.set("target_zone", "overworld")
	portal.set("target_spawn", str(ex.spawn))
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(3.6, 2.4, 1.6)
	cs.shape = bx
	cs.position = mid + Vector3(0, 1.2, 0.0)
	portal.add_child(cs)
	root.add_child(portal)
	# Rampe de collision de la volée de sortie.


const COLLIDE := ["Barrel", "Crate_Wooden", "Crate_Metal", "Table_Large", "WeaponStand", "Cage_Small", "Chest_Wood",
	"Dummy", "CandleStick_Stand", "Shelf_Arch", "BookStand"]

func _props() -> void:
	for pr in L.props:
		var path := PROPS + str(pr[0]) + ".gltf"
		var lvl := float(area_of[str(pr[4])].get("level", 0))
		var pos := Vector3(float(pr[1]), lvl, float(pr[2]))
		if pr.size() > 5 and typeof(pr[5]) == TYPE_FLOAT:
			pos.y += float(pr[5])   # accessoire mural (bannière...) : hauteur au-dessus du sol
		var inst := _place(path, pos, float(pr[3]))
		stats.props += 1
		if pr.size() > 5 and str(pr[5]) == "reward":
			inst.set_meta("reward_chest", true)
		if str(pr[0]) in COLLIDE:
			var box := _aabb(inst)
			_box(box.get_center(), box.size * Vector3(0.9, 1.0, 0.9))
	for r in L.rocks:
		var lvl := float(area_of[str(r[5])].get("level", 0))
		var inst := _place(NATURE + str(r[0]) + ".gltf", Vector3(float(r[1]), lvl - 0.1, float(r[2])), float(r[3]), Vector3.ONE * float(r[4]))
		var box := _aabb(inst)
		_box(box.get_center(), box.size * 0.8)
	for m in L.mushrooms:
		var c := Vector2i(floori(float(m[0]) / 2.0), floori(float(m[1]) / 2.0))
		var lvl: float = cells[c].floor if cells.has(c) else 0.0
		_place(NATURE + ("Mushroom_Common" if int(m[0] * 10) % 2 == 0 else "Mushroom_Laetiporus") + ".gltf", Vector3(float(m[0]), lvl, float(m[1])), float(m[1]) * 37.0, Vector3.ONE * 0.8)

func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var k: Node = mi
		while k != geo:
			xf = (k as Node3D).transform * xf
			k = k.get_parent()
		var b: AABB = xf * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

## Éclairage : une lumière chaude par torche (sans ombre), plafonnée par cellule de 12 m.
func _lights() -> void:
	var per_cell := {}
	for t in torches:
		var key := Vector2i(floori(t.origin.x / 12.0), floori(t.origin.z / 12.0))
		per_cell[key] = int(per_cell.get(key, 0)) + 1
		if per_cell[key] > 4:
			continue
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.28)
		l.light_energy = 1.5
		l.omni_range = 8.5
		l.omni_attenuation = 1.4
		l.position = t.origin + t.basis * Vector3(0, 0.55, 0.6)
		l.set_meta("torch_light", true)
		root.add_child(l)
		stats.lights += 1
	# Salle du gardien : lumière froide zénithale sur l'estrade.
	var dz: Dictionary = L.dais
	var r: Array = dz.rect
	var top := OmniLight3D.new()
	top.light_color = Color(0.55, 0.7, 1.0)
	top.light_energy = 1.2
	top.omni_range = 9.0
	top.position = Vector3((float(r[0]) + float(r[2])) + 1.0, -2.0 + 2.8, (float(r[1]) + float(r[3])) + 1.0)
	root.add_child(top)
	stats.lights += 1

func _points() -> void:
	var pts := Node3D.new()
	pts.name = "ActivityPoints"
	root.add_child(pts)
	for p in L.points:
		var m := Marker3D.new()
		m.name = str(p[0])
		var c := Vector2i(floori(float(p[2]) / 2.0), floori(float(p[3]) / 2.0))
		var lvl: float = cells[c].floor if cells.has(c) else 0.0
		m.position = Vector3(float(p[2]), lvl + 0.05, float(p[3]))
		m.rotation_degrees.y = float(p[4])
		m.set_meta("activity_id", "bourg_reference:crypte:" + str(p[0]))
		m.set_meta("kind", str(p[1]))
		pts.add_child(m)
	var routes := Node3D.new()
	routes.name = "Routes"
	root.add_child(routes)
	for r in L.routes:
		var holder := Node3D.new()
		holder.name = str(r[0])
		holder.set_meta("route_id", "bourg_reference:crypte:" + str(r[0]))
		routes.add_child(holder)
		var i := 0
		for wp in r[1]:
			var m := Marker3D.new()
			m.name = "wp_%02d" % i
			var c := Vector2i(floori(float(wp[0]) / 2.0), floori(float(wp[1]) / 2.0))
			var lvl: float = cells[c].floor if cells.has(c) else 0.0
			m.position = Vector3(float(wp[0]), lvl + 0.05, float(wp[1]))
			holder.add_child(m)
			i += 1
