class_name InventoryScreen
extends Control
## Inventaire : personnage et équipement porté (gauche), possessions en vignettes rendues des
## vrais modèles 3D avec cadre de rareté, filtres et tri (centre), fiche détaillée avec
## comparaison à l'objet équipé, équiper / retirer / utiliser (droite). Toutes les actions
## passent par RPG (transactions vérifiées).

signal closed

const FILTERS := [["Tout", ""], ["Équipement", "gear"], ["Consommables", "consumable"], ["Autres", "other"]]
const SORTS := [["Rareté", "rarity"], ["Valeur", "value"], ["Nom", "name"], ["Type", "type"]]

var player: Player
var portrait_tex: Texture2D
var filter := ""
var sort_i := 0
var selected := ""
var grid: GridContainer
var detail: VBoxContainer
var equip_box: VBoxContainer
var stats_box: VBoxContainer
var slots_label: Label
var sort_btn: Button
var filter_btns: Array = []

func open(p: Player, portrait: Texture2D) -> void:
	player = p
	portrait_tex = portrait
	theme = EternalTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, 0.82)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var main := HBoxContainer.new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main.offset_left = 22
	main.offset_right = -22
	main.offset_top = 18
	main.offset_bottom = -18
	main.add_theme_constant_override("separation", 14)
	add_child(main)
	# Gauche : personnage.
	var left := MenuKit.panel()
	left.custom_minimum_size.x = 250
	main.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	lv.add_child(MenuKit.title("Personnage", 22))
	var pic := TextureRect.new()
	pic.texture = portrait_tex
	pic.custom_minimum_size = Vector2(120, 120)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lv.add_child(pic)
	stats_box = VBoxContainer.new()
	lv.add_child(stats_box)
	lv.add_child(MenuKit.title("Équipement", 18))
	equip_box = VBoxContainer.new()
	equip_box.add_theme_constant_override("separation", 6)
	lv.add_child(equip_box)
	# Centre : possessions.
	var mid := MenuKit.panel()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(mid)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	mid.add_child(mv)
	var head := HBoxContainer.new()
	mv.add_child(head)
	var t := MenuKit.title("Inventaire", 24)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	slots_label = MenuKit.label("", 15, EternalTheme.MUTED)
	head.add_child(slots_label)
	head.add_child(MenuKit.button("Fermer", func(): close(), 120))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	mv.add_child(tabs)
	for f in FILTERS:
		var b := MenuKit.button(f[0], func(): filter = f[1]; _refresh(), 84)
		b.toggle_mode = true
		tabs.add_child(b)
		filter_btns.append([b, f[1]])
	sort_btn = MenuKit.button("", func(): sort_i = (sort_i + 1) % SORTS.size(); _refresh(), 120)
	tabs.add_child(sort_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mv.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	# Droite : fiche.
	var right := MenuKit.panel()
	right.custom_minimum_size.x = 300
	main.add_child(right)
	detail = VBoxContainer.new()
	detail.add_theme_constant_override("separation", 6)
	right.add_child(detail)
	EventBus.inventory_changed.connect(_on_inv)
	EventBus.equipment_changed.connect(_on_equip)
	_refresh()

func _on_inv(_id: String, _n: int) -> void:
	if is_inside_tree():
		_refresh()

func _on_equip(_s: String, _i: String) -> void:
	if is_inside_tree():
		_refresh()

func close() -> void:
	EventBus.inventory_changed.disconnect(_on_inv)
	EventBus.equipment_changed.disconnect(_on_equip)
	closed.emit()
	queue_free()

func _visible_items() -> Array:
	var out := []
	for id in RPG.items():
		var e := GameData.get_entry(&"items", id)
		var ty := str(e.get("type", ""))
		match filter:
			"gear":
				if ty not in ["weapon", "shield", "accessory", "ranged", "ammo"]:
					continue
			"consumable":
				if ty not in ["consumable", "skill_book"]:
					continue
			"other":
				if ty in ["weapon", "shield", "accessory", "consumable", "skill_book"]:
					continue
		out.append(id)
	var order := ["common", "uncommon", "rare", "epic", "legendary"]
	var key: String = SORTS[sort_i][1]
	out.sort_custom(func(a, b):
		var ea := GameData.get_entry(&"items", a)
		var eb := GameData.get_entry(&"items", b)
		match key:
			"rarity":
				var ra := order.find(str(ea.rarity))
				var rb := order.find(str(eb.rarity))
				return ra > rb if ra != rb else str(ea.name) < str(eb.name)
			"value":
				return int(ea.value) > int(eb.value)
			"type":
				return str(ea.type) < str(eb.type) if str(ea.type) != str(eb.type) else str(ea.name) < str(eb.name)
		return str(ea.name) < str(eb.name))
	return out

func _refresh() -> void:
	for c in grid.get_children():
		c.queue_free()
	var list := _visible_items()
	if selected.is_empty() or RPG.count(selected) < 1:
		selected = list[0] if not list.is_empty() else ""
	for id in list:
		var equipped: bool = id in [RPG.equipped("weapon"), RPG.equipped("offhand"), RPG.equipped("accessory")]
		var tile := MenuKit.item_tile(id, RPG.count(id), equipped, id == selected)
		tile.gui_input.connect(func(ev): if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed): selected = id; Sfx.ui("ui_click", -10.0); _refresh())
		grid.add_child(tile)
	for fb in filter_btns:
		fb[0].button_pressed = fb[1] == filter
	sort_btn.text = "Tri : %s" % SORTS[sort_i][0]
	slots_label.text = "%d / %d emplacements   " % [RPG.used_slots(), int(RPG.progression.inventory_slots)]
	_refresh_equipment()
	_refresh_stats()
	_refresh_detail()

func _refresh_equipment() -> void:
	for c in equip_box.get_children():
		c.queue_free()
	for pair in [["weapon", "Arme"], ["offhand", "Main gauche"], ["accessory", "Accessoire"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var id := RPG.equipped(pair[0])
		if id.is_empty():
			var empty := Panel.new()
			empty.custom_minimum_size = Vector2(56, 56)
			empty.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.05, 0.06, 0.08, 0.9), Color(EternalTheme.LINE, 0.6), 8))
			row.add_child(empty)
		else:
			var tile := MenuKit.item_tile(id, 1, false, false, 56)
			tile.gui_input.connect(func(ev): if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed): selected = id; _refresh())
			row.add_child(tile)
		var col := VBoxContainer.new()
		col.add_child(MenuKit.label(pair[1], 13, EternalTheme.MUTED))
		col.add_child(MenuKit.label(GameData.get_entry(&"items", id).get("name", "—") if not id.is_empty() else "—", 15,
			MenuKit.rarity_color(str(GameData.get_entry(&"items", id).get("rarity", "common"))) if not id.is_empty() else EternalTheme.MUTED))
		row.add_child(col)
		equip_box.add_child(row)

func _refresh_stats() -> void:
	for c in stats_box.get_children():
		c.queue_free()
	var st := player.stats
	var lines := [
		"Niveau %d  ·  %d / %d XP" % [RPG.level(), RPG.xp(), RPG.xp_to_next()],
		"Santé %d · Mana %d · Endurance %d" % [int(st.max_of(&"health")), int(st.max_of(&"mana")), int(st.max_of(&"stamina"))],
		"Puissance %d · Défense %d" % [int(player.combatant.power + player.combat.weapon_damage), int(player.combatant.defense)],
		"Pièces : %d" % RPG.coins()]
	for l in lines:
		stats_box.add_child(MenuKit.label(l, 14))

func _refresh_detail() -> void:
	for c in detail.get_children():
		c.queue_free()
	if selected.is_empty():
		detail.add_child(MenuKit.label("Votre sac est vide.", 16, EternalTheme.MUTED))
		return
	var e := GameData.get_entry(&"items", selected)
	var big := TextureRect.new()
	big.texture = MenuKit.item_icon(selected)
	big.custom_minimum_size = Vector2(170, 170)
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail.add_child(big)
	var n := MenuKit.title(str(e.name), 22)
	n.add_theme_color_override("font_color", MenuKit.rarity_color(str(e.rarity)))
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(n)
	detail.add_child(MenuKit.label("%s · %s" % [MenuKit.rarity_name(str(e.rarity)), MenuKit.type_name(e)], 14, EternalTheme.MUTED))
	detail.add_child(MenuKit.label(str(e.get("desc", "")), 15, EternalTheme.LIGHT, true))
	for line in MenuKit.stat_lines(selected):
		detail.add_child(MenuKit.label(line[0], 15, line[1]))
	if int(e.get("value", 0)) > 0:
		detail.add_child(MenuKit.label("Valeur : %d pièces" % int(e.value), 14, EternalTheme.GOLD))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	detail.add_child(actions)
	var slot := RPG.can_equip(selected)
	var equipped_here := not slot.is_empty() and RPG.equipped(slot) == selected
	if equipped_here:
		actions.add_child(MenuKit.button("Retirer", func(): RPG.unequip(slot); Sfx.ui("ui_close")))
	elif not slot.is_empty():
		actions.add_child(MenuKit.button("Équiper", func(): if RPG.equip(selected): Sfx.at("equip", player.global_position, -2.0)))
	if str(e.get("type", "")) in ["consumable", "skill_book"]:
		actions.add_child(MenuKit.button("Utiliser", func(): _use()))
	if bool(e.get("future", false)):
		detail.add_child(MenuKit.label("Utilisable lorsqu'arriveront les métiers d'archer.", 13, EternalTheme.MUTED, true))

func _use() -> void:
	if RPG.use_item(selected, player.stats):
		Sfx.ui("heal", -6.0)
		player.fight.refresh_gear()
	else:
		Sfx.ui("ui_error", -6.0)
		EventBus.notify.emit("Inutile pour l'instant.", "warning")
	_refresh()
