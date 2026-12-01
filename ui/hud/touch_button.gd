class_name TouchButton
extends Control
## Bouton tactile rond dessiné (fond translucide, anneau bronze, icône vectorielle).
## Les appuis sont routés par TouchControls (multi-doigts) ; ce nœud ne fait qu'afficher.

signal pressed
signal released

var icon: Texture2D
var radius := 46.0
var is_pressed := false
var active := false        # bascule allumée (sprint)
var dimmed := false        # action indisponible (endurance)
var fill := 0.0            # 0..1 jauge circulaire optionnelle (endurance du sprint)
var cooldown := 0.0        # 0..1 part de recharge restante (secteur sombre)
var badge := ""            # petit compteur (potions)
var icon_tint := Color.WHITE
var ring_color := Color(0, 0, 0, 0)   # anneau de couleur (rareté, compétence prête)
var held := false          # bouton à maintenir (garde)
var _scale := 1.0

func _init(icon_path: String, r: float) -> void:
	icon = load(icon_path) if not icon_path.is_empty() else null
	radius = r
	custom_minimum_size = Vector2(r, r) * 2.0
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func contains(global_point: Vector2) -> bool:
	# Zone de contact 20 % plus large que le disque visible.
	return global_point.distance_to(get_global_rect().get_center()) <= radius * 1.2

func press() -> void:
	if not is_pressed:
		is_pressed = true
		pressed.emit()

func release() -> void:
	if is_pressed:
		is_pressed = false
		released.emit()

func _process(delta: float) -> void:
	var goal := 0.9 if is_pressed else 1.0
	_scale = lerpf(_scale, goal, 1.0 - exp(-24.0 * delta))
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var r := radius * _scale
	var bg := Color(0.07, 0.1, 0.13, 0.62 if not is_pressed else 0.8)
	draw_circle(c, r, bg, true, -1.0, true)
	var ring := EternalTheme.GOLD if (active or is_pressed) else Color(EternalTheme.GOLD, 0.55)
	draw_arc(c, r - 1.5, 0.0, TAU, 64, ring, 3.0 if active else 2.0, true)
	if fill > 0.0 and fill < 0.999:
		draw_arc(c, r + 5.0, -PI * 0.5, -PI * 0.5 + TAU * fill, 64, Color(EternalTheme.GOLD, 0.85), 4.0, true)
	if icon:
		var s := r * (1.15 if icon.get_width() <= 160 else 1.5)
		var mod := Color(icon_tint, 0.35 if dimmed else icon_tint.a)
		draw_texture_rect(icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, mod)
	if cooldown > 0.001:
		var pts := PackedVector2Array([c])
		var steps := 32
		for i in steps + 1:
			var a := -PI * 0.5 + TAU * cooldown * float(i) / steps
			pts.append(c + Vector2(cos(a), sin(a)) * (r - 2.0))
		draw_colored_polygon(pts, Color(0.02, 0.03, 0.05, 0.62))
	if ring_color.a > 0.0:
		draw_arc(c, r + 2.5, 0.0, TAU, 64, ring_color, 2.5, true)
	if not badge.is_empty():
		var f := EternalTheme.get_theme().default_font
		var bp := c + Vector2(r * 0.62, r * 0.62)
		draw_circle(bp, 13.0, Color(0.08, 0.1, 0.13, 0.95))
		draw_arc(bp, 13.0, 0, TAU, 24, EternalTheme.GOLD, 1.5, true)
		draw_string(f, bp + Vector2(-13, 6), badge, HORIZONTAL_ALIGNMENT_CENTER, 26, 15, EternalTheme.LIGHT)
