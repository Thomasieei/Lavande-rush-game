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

func setup(wr: Node, p: Node3D) -> void:
	world_root = wr
	player = p
	_font = EternalTheme.get_theme().default_font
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
	# 15 rafraîchissements par seconde suffisent à une mini-carte (moins de travail 2D).
	_acc += _d
	if _acc >= 1.0 / 15.0 or full:
		_acc = 0.0
		queue_redraw()

var _acc := 0.0
var _labels: Array = []

func world_to_map(p: Vector3, center: Vector3) -> Vector2:
	var s := size.x * 0.5 / radius_m
	return size * 0.5 + Vector2(p.x - center.x, p.z - center.z) * s

func _draw() -> void:
	if player == null:
		return
	var c := player.global_position
	var saved_r := radius_m
	if full and _tex:
		# Carte plein écran : toute la zone, centrée sur ses limites (aucune bordure étirée).
		c = Vector3(_bounds.get_center().x, 0.0, _bounds.get_center().y)
		radius_m = maxf(_bounds.size.x, _bounds.size.y) * 0.5
	_labels.clear()
	# Carte : disque (ou carré en plein écran) texturé par la vue de dessus, découpé par la
	# géométrie elle-même (aucun shader de masque).
	var mid := size * 0.5
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var segs := 48
	for i in segs:
		var a := TAU * i / segs
		var d := Vector2(cos(a), sin(a))
		if full:
			d = d / maxf(absf(d.x), absf(d.y))
		pts.append(mid + d * mid.x)
		var wpos := Vector2(c.x, c.z) + d * radius_m
		uvs.append(((wpos - _bounds.position) / _bounds.size) if _tex else Vector2.ZERO)
	if _tex and full:
		var a := world_to_map(Vector3(_bounds.position.x, 0, _bounds.position.y), c)
		var b := world_to_map(Vector3(_bounds.end.x, 0, _bounds.end.y), c)
		draw_texture_rect(_tex, Rect2(a, b - a), false)
	elif _tex:
		draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, _tex)
	else:
		draw_colored_polygon(pts, Color("#141c24"))
	var tree := get_tree()
	# Ennemis proches (points rouges), butin (or).
	for e in tree.get_nodes_in_group(&"enemy"):
		var n := e as Node3D
		if n and n.global_position.distance_to(c) < radius_m * 0.93 and not n.combatant.dead:
			var boss := n is GuardianBoss
			_dot(world_to_map(n.global_position, c), 6.0 if boss else 3.2, Color("#e04848") if n.combatant.faction != &"beast" or n.brain.def.behavior != "passive" else Color("#c8c8a0"))
	for l in tree.get_nodes_in_group(&"loot"):
		_dot(world_to_map((l as Node3D).global_position, c), 3.5, Color("#f0c860"))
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
			if not full and mp.distance_to(mid) > mid.x - 6.0:
				if mark.is_empty():
					continue
				mp = mid + (mp - mid).limit_length(mid.x - 10.0)   # quête hors champ : au bord
			if mark.is_empty():
				_dot(mp, 3.0, Color("#9fc3e0"))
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
	var pp := world_to_map(player.global_position, c)
	draw_colored_polygon(PackedVector2Array([pp + dir * 9.0, pp - dir * 6.0 + side * 6.0, pp - dir * 3.0, pp - dir * 6.0 - side * 6.0]), Color.WHITE)
	if not full:
		draw_texture_rect(IconAtlas.ring(2.5 * 63.0 / mid.x), Rect2(Vector2.ZERO, size), false, EternalTheme.GOLD)
		_labels.append([Vector2(mid.x - 6, 16), "N", EternalTheme.GOLD, 14])
	radius_m = saved_r
	for l in _labels:
		draw_string(_font, l[0], l[1], HORIZONTAL_ALIGNMENT_LEFT if l[1] == "N" else HORIZONTAL_ALIGNMENT_CENTER, -1 if l[1] == "N" else 16, l[3], l[2])

## Point (texture d'atlas : regroupé avec les autres marqueurs en un seul appel).
func _dot(p: Vector2, r: float, col: Color) -> void:
	draw_texture_rect(IconAtlas.disc(), Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)

func _marker(p: Vector2, s: String, col: Color) -> void:
	_dot(p, 8.0, Color(0.05, 0.06, 0.08, 0.9))
	draw_texture_rect(IconAtlas.ring(12.0), Rect2(p - Vector2(8, 8), Vector2(16, 16)), false, col)
	_labels.append([p + Vector2(-8, 6), s, col, 15])

func _diamond(p: Vector2, col: Color) -> void:
	draw_set_transform(p, PI * 0.25)
	draw_texture_rect(IconAtlas.white(), Rect2(-4.5, -4.5, 9, 9), false, col)
	draw_set_transform(Vector2.ZERO)

