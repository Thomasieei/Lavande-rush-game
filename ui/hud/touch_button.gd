class_name TouchButton
extends Control
## Bouton tactile rond (fond translucide, anneau bronze, icône vectorielle).
## Les appuis sont routés par TouchControls (multi-doigts). Le dessin de TOUS les boutons est
## fait par un seul ButtonPainter, en passes regroupées (formes, puis icônes d'un atlas commun,
## puis textes) : quelques appels de dessin pour toute la grappe au lieu de ~6 par bouton.

signal pressed
signal released

var icon: Texture2D
var icon_big := false      # illustration (objet, compétence) : affichée plus grande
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
	set_icon_path(icon_path)
	radius = r
	custom_minimum_size = Vector2(r, r) * 2.0
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_icon_path(icon_path: String) -> void:
	icon = IconAtlas.get_icon(icon_path)
	icon_big = not icon_path.is_empty() and IconAtlas.source_width(icon_path) > 160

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

## Anime l'enfoncement ; renvoie vrai si l'aspect a changé (le peintre redessine alors).
func animate(delta: float) -> bool:
	var goal := 0.9 if is_pressed else 1.0
	if absf(_scale - goal) < 0.002:
		_scale = goal
		return false
	_scale = lerpf(_scale, goal, 1.0 - exp(-24.0 * delta))
	return true

func signature() -> String:
	return "%s%s%s%s%.2f%.2f%s%s%s" % [visible, is_pressed, active, dimmed, fill, cooldown, badge, ring_color, icon]

func center_in(painter: Control) -> Vector2:
	return get_global_rect().get_center() - painter.get_global_rect().position

## Passe 0 : formes (fond, anneaux) — rectangles texturés de l'atlas commun, regroupés avec
## les icônes en un seul appel de dessin.
func paint_shapes(cv: CanvasItem, c: Vector2) -> void:
	var r := radius * _scale
	cv.draw_texture_rect(IconAtlas.disc(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.07, 0.1, 0.13, 0.62 if not is_pressed else 0.8))
	var ring := EternalTheme.GOLD if (active or is_pressed) else Color(EternalTheme.GOLD, 0.55)
	var w := (3.0 if active else 2.0) * 63.0 / r
	cv.draw_texture_rect(IconAtlas.ring(w), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, ring)
	if ring_color.a > 0.0:
		var rr := r + 4.0
		cv.draw_texture_rect(IconAtlas.ring(2.5 * 63.0 / rr), Rect2(c - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, ring_color)

## Passe 1 : icône (texture de l'atlas commun).
func paint_icon(cv: CanvasItem, c: Vector2) -> void:
	if icon == null:
		return
	var r := radius * _scale
	var s := r * (1.5 if icon_big else 1.15)
	cv.draw_texture_rect(icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(icon_tint, 0.35 if dimmed else icon_tint.a))

## Passe 2 : voile de recharge et pastille (au-dessus des icônes).
func paint_overlay(cv: CanvasItem, c: Vector2) -> void:
	var r := radius * _scale
	if fill > 0.0 and fill < 0.999:
		cv.draw_arc(c, r + 5.0, -PI * 0.5, -PI * 0.5 + TAU * fill, 48, Color(EternalTheme.GOLD, 0.85), 4.0, true)
	if cooldown > 0.001:
		var pts := PackedVector2Array([c])
		var steps := 32
		for i in steps + 1:
			var a := -PI * 0.5 + TAU * cooldown * float(i) / steps
			pts.append(c + Vector2(cos(a), sin(a)) * (r - 2.0))
		cv.draw_colored_polygon(pts, Color(0.02, 0.03, 0.05, 0.62))
	if not badge.is_empty():
		var bp := c + Vector2(r * 0.62, r * 0.62)
		cv.draw_texture_rect(IconAtlas.disc(), Rect2(bp - Vector2(13, 13), Vector2(26, 26)), false, Color(0.08, 0.1, 0.13, 0.95))
		cv.draw_texture_rect(IconAtlas.ring(7.0), Rect2(bp - Vector2(13, 13), Vector2(26, 26)), false, EternalTheme.GOLD)

## Passe 3 : texte de la pastille.
func paint_text(cv: CanvasItem, c: Vector2) -> void:
	if badge.is_empty():
		return
	var r := radius * _scale
	var bp := c + Vector2(r * 0.62, r * 0.62)
	cv.draw_string(EternalTheme.get_theme().default_font, bp + Vector2(-13, 6), badge, HORIZONTAL_ALIGNMENT_CENTER, 26, 15, EternalTheme.LIGHT)
