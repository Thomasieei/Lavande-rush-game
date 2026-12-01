class_name EternalTheme
extends RefCounted
## Palette et thème uniques de l'interface ETERNAL (charbon, métal, bronze).
## Toute interface lit ses couleurs et polices ici : aucune palette recopiée ailleurs.

const GOLD := Color("#d5be8c")
const GOLD_DIM := Color("#8f7d58")
const LIGHT := Color("#e9edf0")
const MUTED := Color("#9aa6b2")
const DARK := Color("#111820")
const DEEP := Color("#090e13")
const PANEL := Color("#202a35")
const PANEL_HOVER := Color("#303d48")
const PANEL_PRESSED := Color("#343a3b")
const LINE := Color("#465260")
const DANGER := Color("#b84751")

const TITLE_FONT_PATH := "res://assets/fonts/Cinzel-Variable.ttf"
const BODY_FONT_PATH := "res://assets/fonts/NotoSans-Variable.ttf"
## Cible tactile minimale (px à 720 p de référence), au-dessus des 48 dp recommandés.
const TOUCH_MIN := 56

static var _theme: Theme

static func title_font(weight := 600) -> Font:
	var v := FontVariation.new()
	v.base_font = load(TITLE_FONT_PATH)
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return v

static func body_font(weight := 450) -> Font:
	var v := FontVariation.new()
	v.base_font = load(BODY_FONT_PATH)
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return v

static func style(bg: Color, border: Color, radius := 8, border_width := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s

## Thème partagé, construit une seule fois.
static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 18
	for type in ["Label", "Button", "CheckBox"]:
		t.set_color("font_color", type, LIGHT)
	t.set_color("font_hover_color", "Button", GOLD)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_focus_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.45))
	t.set_stylebox("normal", "Button", style(Color(PANEL, 0.92), LINE))
	t.set_stylebox("hover", "Button", style(PANEL_HOVER, GOLD))
	t.set_stylebox("pressed", "Button", style(PANEL_PRESSED, GOLD))
	t.set_stylebox("focus", "Button", style(Color(0, 0, 0, 0), GOLD_DIM, 8, 2))
	t.set_stylebox("disabled", "Button", style(Color(PANEL, 0.5), Color(LINE, 0.5)))
	t.set_stylebox("panel", "PanelContainer", style(Color(PANEL, 0.94), LINE, 10))
	t.set_stylebox("panel", "Panel", style(Color(PANEL, 0.94), LINE, 10))
	_theme = t
	return t
