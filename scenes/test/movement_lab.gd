extends Node3D
## Terrain d'essai technique (étape 2) : pentes, escaliers, blocs, mur, tunnel bas,
## interactions. Grille monde 1 m / 4 m pour juger visuellement le glissement des pieds.
## Pas une région du jeu : la première région arrive à l'étape 3.
## Géométrie générée ici car c'est un banc de mesure aux cotes exactes, pas un décor.

const TITLE_SCENE := "res://scenes/menu/title_screen.tscn"
const GRID := preload("res://assets/shaders/prototype_grid.gdshader")

## Mesures exposées aux tests (positions des bancs d'essai).
const RAMPS := [15.0, 25.0, 35.0, 45.0, 55.0]   # degrés ; 46° max praticable
const STAIRS := [0.15, 0.25, 0.35, 0.45]        # hauteur de marche ; 0.35 max
const BLOCKS := [0.5, 1.0, 1.4]                 # hauteur des blocs de saut

var player: Player
var interactions_done: Dictionary = {}

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = load("res://world/environment/default_environment.tres")
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 1.15
	sun.light_color = Color(1, 0.95, 0.86)
	sun.shadow_enabled = bool(Settings.tier_values().shadows)
	sun.shadow_bias = 0.08
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	_box("Ground", Vector3(0, -0.25, 0), Vector3(90, 0.5, 90), Color(0.44, 0.47, 0.48))
	_build_ramps()
	_build_stairs()
	_build_blocks()
	_build_walls()
	_build_interactables()
	player = Player.new()
	player.name = "Player"
	player.persist = false
	add_child(player)
	player.global_position = Vector3(0, 0.05, -6)
	_build_hud()

func _material(tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GRID
	m.set_shader_parameter("base_color", tint)
	m.set_shader_parameter("line_color", tint.darkened(0.45))
	return m

func _box(label: String, pos: Vector3, size: Vector3, tint: Color, rot := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _material(tint)
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.position = pos
	body.rotation_degrees = rot
	return body

func _sign(text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = EternalTheme.body_font(600)
	l.font_size = 64
	l.pixel_size = 0.004
	l.outline_size = 12
	l.modulate = EternalTheme.LIGHT
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.position = pos
	add_child(l)

## Rampes de 8 m vers +Z, plateforme au sommet. x = -24 .. 0.
func _build_ramps() -> void:
	for i in RAMPS.size():
		var a := deg_to_rad(RAMPS[i])
		var length := 8.0
		var h := length * sin(a)
		var x := -24.0 + i * 6.0
		var z0 := 6.0
		var center := Vector3(x, h * 0.5 - 0.2 * cos(a), z0 + length * cos(a) * 0.5)
		_box("Ramp_%d" % RAMPS[i], center, Vector3(3.2, 0.4, length), Color(0.72, 0.56, 0.38), Vector3(-RAMPS[i], 0, 0))
		_box("RampTop_%d" % RAMPS[i], Vector3(x, h * 0.5 - 0.01, z0 + length * cos(a) + 1.5), Vector3(3.2, h, 3.0), Color(0.6, 0.5, 0.4))
		_sign("%d°" % RAMPS[i], Vector3(x, 2.2, z0 - 1.0))

## Escaliers de 6 marches (profondeur 0,4 m) vers +Z. x = 8 .. 26.
func _build_stairs() -> void:
	for i in STAIRS.size():
		var rise: float = STAIRS[i]
		var x := 8.0 + i * 6.0
		for s in 6:
			var h := rise * (s + 1)
			_box("Stair_%d_%d" % [i, s], Vector3(x, h * 0.5, 6.2 + s * 0.4), Vector3(3.0, h, 0.4), Color(0.4, 0.52, 0.66))
		_box("StairTop_%d" % i, Vector3(x, rise * 3.0, 6.0 + 6 * 0.4 + 1.5), Vector3(3.0, rise * 6.0, 3.0), Color(0.36, 0.46, 0.58))
		_sign("marche %d cm" % int(rise * 100.0), Vector3(x, rise * 6.0 + 1.6, 5.0))

## Blocs à sauter. z = -16.
func _build_blocks() -> void:
	for i in BLOCKS.size():
		var h: float = BLOCKS[i]
		_box("Block_%d" % int(h * 100.0), Vector3(-10.0 + i * 5.0, h * 0.5, -16.0), Vector3(2.4, h, 2.4), Color(0.55, 0.6, 0.46))
		_sign("%.1f m" % h, Vector3(-10.0 + i * 5.0, h + 1.2, -16.0))

## Mur, piliers et tunnel bas (collision caméra). x = 10 .. 22, z = -18 .. -8.
func _build_walls() -> void:
	_box("Wall", Vector3(16, 1.5, -20), Vector3(14, 3.0, 0.6), Color(0.58, 0.55, 0.52))
	for i in 3:
		_box("Pillar_%d" % i, Vector3(11.0 + i * 4.0, 1.5, -13.0), Vector3(0.8, 3.0, 0.8), Color(0.58, 0.55, 0.52))
	_box("TunnelL", Vector3(22.0, 1.25, -12.0), Vector3(0.5, 2.5, 10.0), Color(0.5, 0.48, 0.46))
	_box("TunnelR", Vector3(25.0, 1.25, -12.0), Vector3(0.5, 2.5, 10.0), Color(0.5, 0.48, 0.46))
	_box("TunnelRoof", Vector3(23.5, 2.75, -12.0), Vector3(3.5, 0.5, 10.0), Color(0.45, 0.43, 0.42))
	_sign("tunnel bas : caméra", Vector3(23.5, 3.6, -6.5))

func _build_interactables() -> void:
	_prop_interactable("chest", "res://assets/props/Exports/glTF/Chest_Wood.gltf", Vector3(-4, 0, -2), 180.0,
		"Ouvrir le coffre", "open_chest")
	_prop_interactable("barrel", "res://assets/props/Exports/glTF/Barrel_Apples.gltf", Vector3(4, 0, -2), 0.0,
		"Prendre une pomme", "pick_up")

func _prop_interactable(id: String, model: String, pos: Vector3, yaw: float, text: String, anim: String) -> void:
	var holder := StaticBody3D.new()
	holder.name = "Prop_" + id
	holder.collision_layer = 1
	var inst := (load(model) as PackedScene).instantiate() as Node3D
	holder.add_child(inst)
	add_child(holder)
	holder.position = pos
	holder.rotation_degrees.y = yaw
	var aabb := _aabb(holder)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = aabb.size
	col.shape = shape
	col.position = aabb.get_center()
	holder.add_child(col)
	var it := Interactable.new()
	it.name = "Interact_" + id
	it.prompt = text
	it.action_anim = anim
	it.interaction_id = "lab_" + id
	it.radius = 1.0
	holder.add_child(it)
	it.interacted.connect(func(_a): interactions_done[id] = int(interactions_done.get(id, 0)) + 1)

func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (n.global_transform.affine_inverse() * mi.global_transform) * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var title := Label.new()
	title.text = "Terrain d'essai · validation technique"
	title.position = Vector2(28, 22)
	title.add_theme_font_override("font", EternalTheme.title_font(600))
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", EternalTheme.GOLD)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	layer.add_child(title)
	var back := Button.new()
	back.text = "Menu"
	back.theme = EternalTheme.get_theme()
	back.custom_minimum_size = Vector2(150, EternalTheme.TOUCH_MIN)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	back.offset_left = -178
	back.offset_top = 22
	back.offset_right = -28
	back.offset_bottom = 22 + EternalTheme.TOUCH_MIN
	back.pressed.connect(_to_title)
	layer.add_child(back)

func _to_title() -> void:
	SceneRouter.goto(TITLE_SCENE)

func handle_back() -> bool:
	_to_title()
	return true
