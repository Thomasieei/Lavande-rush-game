class_name IdentityPanel
extends Control
## Bloc d'identité du HUD dessiné d'un seul tenant : portrait circulaire (rendu une fois et
## découpé sur le processeur), anneau, badge de niveau, barres PV / mana / endurance avec leurs
## valeurs, barre d'expérience, pièces. Toutes les formes et images viennent de l'atlas commun
## (un appel de dessin), puis tous les textes (un second). Redessin seulement si une valeur change.

const BAR_W := 236.0
const X := 104.0
const DEFS := [[&"health", "PV", Color("#c4454f"), 15.0], [&"mana", "MANA", Color("#4c8fd6"), 11.0], [&"stamina", "END", Color("#d8b45a"), 11.0]]

var portrait_tex: Texture2D
var title := "Habitant du bourg"
var level := 1
var xp_ratio := 0.0
var coins := 0
var values := {}   # stat -> [valeur, max]
var _font: Font
var _font_title: Font
var _coin: Texture2D

func _init() -> void:
	position = Vector2(18, 14)
	size = Vector2(420, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = EternalTheme.get_theme().default_font
	_font_title = EternalTheme.title_font(700)
	_coin = IconAtlas.get_icon("res://assets/ui/eternal_items/prop_coin.png")

func set_value(stat: StringName, v: float, m: float) -> void:
	var nv := [int(ceil(v)), int(m)]
	if values.get(stat) != nv:
		values[stat] = nv
		queue_redraw()

func set_info(lvl: int, xp: float, c: int) -> void:
	if lvl != level or absf(xp - xp_ratio) > 0.002 or c != coins:
		level = lvl
		xp_ratio = xp
		coins = c
		queue_redraw()

func set_portrait(t: Texture2D) -> void:
	portrait_tex = t
	queue_redraw()

func _rect(r: Rect2, col: Color) -> void:
	draw_texture_rect(IconAtlas.white(), r, false, col)

func _draw() -> void:
	# --- Passe 1 : atlas (formes, portrait, icône de pièce).
	draw_texture_rect(IconAtlas.disc(), Rect2(0, 0, 92, 92), false, Color(0.05, 0.07, 0.09, 0.85))
	if portrait_tex:
		draw_texture_rect(portrait_tex, Rect2(4, 4, 84, 84), false)
	draw_texture_rect(IconAtlas.ring(3.0), Rect2(0, 0, 92, 92), false, EternalTheme.GOLD)
	_rect(Rect2(62, 64, 34, 30), EternalTheme.GOLD)
	_rect(Rect2(64, 66, 30, 26), Color(0.1, 0.08, 0.05, 1.0))
	var y := 26.0
	for d in DEFS:
		var h: float = d[3]
		var v: Array = values.get(d[0], [0, 1])
		_rect(Rect2(X, y, BAR_W, h), Color(EternalTheme.LINE, 0.9))
		_rect(Rect2(X + 1, y + 1, BAR_W - 2, h - 2), Color(0.03, 0.05, 0.07, 0.9))
		_rect(Rect2(X + 2, y + 2, (BAR_W - 4) * clampf(float(v[0]) / maxf(float(v[1]), 1.0), 0.0, 1.0), h - 4), d[2])
		y += h + 5.0
	_rect(Rect2(X, y + 1, BAR_W, 6), Color(EternalTheme.LINE, 0.6))
	_rect(Rect2(X + 1, y + 2, BAR_W - 2, 4), Color(0.03, 0.05, 0.07, 0.9))
	_rect(Rect2(X + 1, y + 2, (BAR_W - 2) * clampf(xp_ratio, 0.0, 1.0), 4), Color("#a46ae0"))
	if _coin:
		draw_texture_rect(_coin, Rect2(X - 2, y + 9, 22, 22), false)
	# --- Passe 2 : textes, contours d'abord puis remplissages (lots regroupés).
	_texts.clear()
	_text(_font_title, Vector2(X, 17), title, 17, EternalTheme.GOLD, 5)
	_text(_font_title, Vector2(64, 85), str(level), 17, EternalTheme.GOLD, 0, 30)
	y = 26.0
	for d in DEFS:
		var h: float = d[3]
		var v: Array = values.get(d[0], [0, 1])
		var fs := 12 if d[0] == &"health" else 10
		_text(_font, Vector2(X + 6, y + h - 2.0), "%d / %d" % v, fs, Color(1, 1, 1, 0.95), 4)
		_text(_font, Vector2(X + BAR_W + 6, y + h - 2.0), d[1], 12, Color(d[2], 1.0).lightened(0.25), 4)
		y += h + 5.0
	_text(_font, Vector2(X + 22, y + 26), str(coins), 15, EternalTheme.GOLD, 4)
	for e in _texts:
		if e[6] > 0:
			draw_string_outline(e[0], e[1], e[2], e[5], e[7], e[3], e[6], Color(0, 0, 0, 0.85))
	for e in _texts:
		draw_string(e[0], e[1], e[2], e[5], e[7], e[3], e[4])

var _texts: Array = []

func _text(f: Font, pos: Vector2, t: String, fs: int, col: Color, outline: int, width := -1.0) -> void:
	var align := HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	_texts.append([f, pos, t, fs, col, align, outline, width])
