class_name Minimap
extends Control
## Mini-carte nord en haut : vue de dessus réelle de la zone (rendue par tools/bake_minimap.gd),
## joueur, PNJ de quête (! à prendre, ? à rendre), objectifs, ennemis proches, butin.
## Dessin 2D léger (une texture + quelques formes) ; découpe circulaire par shader.

var world_root: Node
var player: Node3D
var radius_m := 55.0         # rayon visible en mètres
var full := false            # carte plein écran
var _maps := {}
var _tex: Texture2D
var _bounds := Rect2()
var _zone := ""
var _font: Font
var _frame: Control

func setup(wr: Node, p: Node3D) -> void:
	world_root = wr
	player = p
	_font = EternalTheme.get_theme().default_font
	if not full:
		var m := ShaderMaterial.new()
		m.shader = load("res://ui/hud/circle_mask.gdshader")
		material = m
		_frame = Control.new()
		_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame.draw.connect(_draw_frame)
		add_child(_frame)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _load_zone(z: String) -> void:
	_zone = z
	var base := "res://assets/ui/maps/%s" % z
	if ResourceLoader.exists(base + ".png") and FileAccess.file_exists(base + ".json"):
		_tex = load(base + ".png")
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
		_bounds = Rect2(j.x0, j.z0, j.x1 - j.x0, j.z1 - j.z0)
	else:
		_tex = null

func _process(_d: float) -> void:
	if world_root == null or not is_visible_in_tree():
		return
	if world_root.zone_id != _zone:
		_load_zone(world_root.zone_id)
	queue_redraw()
	if _frame:
		_frame.queue_redraw()

func world_to_map(p: Vector3, center: Vector3) -> Vector2:
	var s := size.x * 0.5 / radius_m
	return size * 0.5 + Vector2(p.x - center.x, p.z - center.z) * s

func _draw() -> void:
	if player == null:
		return
	var c := player.global_position
	draw_rect(Rect2(Vector2.ZERO, size), Color("#141c24"))
	if _tex:
		# Région de texture correspondant au carré visible.
		var tw := float(_tex.get_width())
		var th := float(_tex.get_height())
		var u0 := (c.x - radius_m - _bounds.position.x) / _bounds.size.x * tw
		var v0 := (c.z - radius_m - _bounds.position.y) / _bounds.size.y * th
		var uw := radius_m * 2.0 / _bounds.size.x * tw
		var vh := radius_m * 2.0 / _bounds.size.y * th
		draw_texture_rect_region(_tex, Rect2(Vector2.ZERO, size), Rect2(u0, v0, uw, vh))
	var tree := get_tree()
	# Ennemis proches (points rouges), butin (or).
	for e in tree.get_nodes_in_group(&"enemy"):
		var n := e as Node3D
		if n and n.global_position.distance_to(c) < radius_m and not n.combatant.dead:
			var boss := n is GuardianBoss
			draw_circle(world_to_map(n.global_position, c), 6.0 if boss else 3.2, Color("#e04848") if n.combatant.faction != &"beast" or n.brain.def.behavior != "passive" else Color("#c8c8a0"))
	for l in tree.get_nodes_in_group(&"loot"):
		draw_circle(world_to_map((l as Node3D).global_position, c), 3.5, Color("#f0c860"))
	# PNJ de quête.
	if world_root.population:
		for id in world_root.population.npcs:
			var w = world_root.population.npcs[id]
			if not is_instance_valid(w):
				continue
			var mark := ""
			for q in Quests.quests_for(id):
				mark = "?" if Quests.state(q) == "ready" else ("!" if mark.is_empty() else mark)
			var mp := world_to_map(w.global_position, c)
			if mark.is_empty():
				draw_circle(mp, 3.0, Color("#9fc3e0"))
			else:
				_marker(mp, mark, Color("#f0c860") if mark == "!" else Color("#9fe08a"))
	# Objectifs « atteindre ».
	for qid in Quests.active_ids():
		for o in Quests.def(qid).objectives:
			if str(o.kind) == "reach" and Quests.progress(qid, str(o.id)) < int(o.count):
				var m: Marker3D = world_root.spawn_point(str(o.target))
				if m:
					var mp := world_to_map(m.global_position, c)
					mp = size * 0.5 + (mp - size * 0.5).limit_length(size.x * 0.5 - 10.0)
					_diamond(mp, Color("#f0c860"))
	# Joueur : flèche orientée.
	var f: float = player.get("facing")
	var dir := Vector2(sin(f), cos(f))
	var side := Vector2(dir.y, -dir.x)
	var mid := size * 0.5
	draw_colored_polygon(PackedVector2Array([mid + dir * 9.0, mid - dir * 6.0 + side * 6.0, mid - dir * 3.0, mid - dir * 6.0 - side * 6.0]), Color.WHITE)

func _marker(p: Vector2, s: String, col: Color) -> void:
	draw_circle(p, 8.0, Color(0.05, 0.06, 0.08, 0.9))
	draw_arc(p, 8.0, 0, TAU, 20, col, 1.5, true)
	draw_string(_font, p + Vector2(-8, 6), s, HORIZONTAL_ALIGNMENT_CENTER, 16, 15, col)

func _diamond(p: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -7), p + Vector2(6, 0), p + Vector2(0, 7), p + Vector2(-6, 0)]), col)

func _draw_frame() -> void:
	var r := size.x * 0.5
	_frame.draw_arc(size * 0.5, r - 1.0, 0, TAU, 64, EternalTheme.GOLD, 2.5, true)
	_frame.draw_string(_font, Vector2(r - 6, 16), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, EternalTheme.GOLD)
