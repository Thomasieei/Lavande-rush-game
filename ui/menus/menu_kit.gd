class_name MenuKit
extends RefCounted
## Briques d'interface communes aux écrans (inventaire, journal, boutique, dialogue, pause) :
## panneaux, titres, boutons tactiles (≥ 56 px), vignettes d'objets avec cadre de rareté.

static func rarity_color(r: String) -> Color:
	return Color(str(RPG.progression.rarity_colors.get(r, "#c9c4b8")))

static func rarity_name(r: String) -> String:
	return str(RPG.progression.rarity_names.get(r, r))

static func item_icon(id: String) -> Texture2D:
	var p := "res://assets/ui/eternal_items/%s.png" % id
	return load(p) if ResourceLoader.exists(p) else null

static func panel(bg := Color(0.08, 0.11, 0.14, 0.96), border := EternalTheme.LINE, radius := 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", EternalTheme.style(bg, border, radius))
	return p

static func title(text: String, size := 26) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", EternalTheme.title_font(700))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", EternalTheme.GOLD)
	return l

static func label(text: String, size := 16, col := EternalTheme.LIGHT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func button(text: String, cb: Callable, min_w := 150) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, EternalTheme.TOUCH_MIN)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): Sfx.ui("ui_click"); cb.call())
	return b

## Vignette d'objet : icône rendue du modèle 3D, cadre de rareté, quantité, marque d'équipement.
static func item_tile(id: String, qty: int, equipped: bool, selected: bool, size := 92) -> Control:
	var e := GameData.get_entry(&"items", id)
	var col := rarity_color(str(e.get("rarity", "common")))
	var tile := Panel.new()
	tile.custom_minimum_size = Vector2(size, size)
	var sb := EternalTheme.style(Color(0.06, 0.08, 0.1, 0.95) if not selected else Color(0.16, 0.18, 0.16, 0.98), col if not selected else EternalTheme.GOLD, 8, 3 if selected else 2)
	sb.bg_color = sb.bg_color.lerp(col, 0.1)
	tile.add_theme_stylebox_override("panel", sb)
	var icon := TextureRect.new()
	icon.texture = item_icon(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(6, 6)
	icon.size = Vector2(size - 12, size - 12)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(icon)
	if qty > 1:
		var q := label("×%d" % qty, 14, EternalTheme.LIGHT)
		q.position = Vector2(size - 38, size - 24)
		q.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		q.add_theme_constant_override("outline_size", 4)
		tile.add_child(q)
	if equipped:
		var m := label("É", 13, Color("#9fe08a"))
		m.position = Vector2(7, 3)
		m.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		m.add_theme_constant_override("outline_size", 4)
		tile.add_child(m)
	return tile

## Lignes de caractéristiques d'un objet, comparées à l'objet équipé dans le même emplacement.
static func stat_lines(id: String) -> Array:
	var e := GameData.get_entry(&"items", id)
	var out := []
	var names := {"damage": "Dégâts", "speed": "Vitesse", "reach": "Portée", "block": "Parade", "max_health": "Santé max",
		"max_stamina": "Endurance max", "max_mana": "Mana max", "power": "Puissance", "defense": "Défense", "stamina_regen": "Récup. endurance",
		"poise": "Impact", "stamina_mult": "Coût en endurance"}
	var other := {}
	var slot := str(e.get("slot", ""))
	if not slot.is_empty() and RPG.equipped(slot) != id:
		other = GameData.get_entry(&"items", RPG.equipped(slot)).get("stats", {})
	var st: Dictionary = e.get("stats", {})
	for k in st:
		if not names.has(k):
			continue
		var v := float(st[k])
		var txt := "%s : %s" % [names[k], _fmt(k, v)]
		var col := EternalTheme.LIGHT
		if not other.is_empty() and other.has(k):
			var d := v - float(other[k])
			if absf(d) > 0.001:
				var better := d > 0.0 if k != "stamina_mult" else d < 0.0
				txt += "  (%s%s)" % ["+" if d > 0 else "", _fmt(k, d)]
				col = Color("#9fe08a") if better else Color("#ff8a7a")
		elif not other.is_empty() or slot.is_empty() or RPG.equipped(slot).is_empty():
			pass
		out.append([txt, col])
	var use: Dictionary = e.get("use", {})
	for k in use:
		out.append(["Rend %s %s" % ["tout" if float(use[k]) >= 999 else str(int(use[k])), {"health": "de santé", "mana": "de mana", "stamina": "d'endurance"}.get(k, k)], Color("#9fd8ff")])
	if e.has("teaches"):
		out.append(["Enseigne : %s" % GameData.get_entry(&"skills", str(e.teaches)).get("name", ""), Color("#9fd8ff")])
	return out

static func _fmt(k: String, v: float) -> String:
	if k in ["speed", "stamina_mult"]:
		return "%d %%" % int(round(v * 100.0)) if absf(v) >= 0.2 else "%+d %%" % int(round(v * 100.0))
	if k == "block":
		return "%d %%" % int(round(v * 100.0))
	if k == "reach":
		return "%.1f m" % v
	return str(int(round(v))) if absf(v - round(v)) < 0.05 else "%.1f" % v

static func type_name(e: Dictionary) -> String:
	return {"weapon": "Arme" + (" à deux mains" if str(e.get("style", "")) == "two_hand" else ""), "shield": "Bouclier", "accessory": "Accessoire",
		"consumable": "Consommable", "material": "Matériau", "valuable": "Objet de valeur", "quest": "Objet de quête", "skill_book": "Parchemin",
		"ranged": "Arme à distance (prochainement)", "ammo": "Munition (prochainement)", "currency": "Monnaie", "world_object": "Décor"}.get(str(e.get("type", "")), "")
