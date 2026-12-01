class_name ShopScreen
extends Control
## Commerce avec un marchand présent dans le monde : achat sur son stock (limité, mémorisé
## dans la sauvegarde) et vente des objets qu'il rachète (40 % de la valeur). Transactions
## vérifiées par RPG (monnaie, place, stock, objet équipé ou de quête).

signal closed

var shop: Dictionary
var player: Player
var mode := "buy"
var selected := ""
var grid: GridContainer
var detail: VBoxContainer
var coins_label: Label
var tab_buy: Button
var tab_sell: Button

func open(shop_id: String, p: Player) -> void:
	shop = GameData.get_entry(&"shops", shop_id)
	player = p
	theme = EternalTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, 0.82)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var main := HBoxContainer.new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main.offset_left = 40
	main.offset_right = -40
	main.offset_top = 24
	main.offset_bottom = -24
	main.add_theme_constant_override("separation", 14)
	add_child(main)
	var left := MenuKit.panel()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	var head := HBoxContainer.new()
	lv.add_child(head)
	var t := MenuKit.title(str(shop.name), 24)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	coins_label = MenuKit.label("", 18, EternalTheme.GOLD)
	head.add_child(coins_label)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	lv.add_child(tabs)
	tab_buy = MenuKit.button("Acheter", func(): mode = "buy"; selected = ""; _refresh(), 150)
	tab_sell = MenuKit.button("Vendre", func(): mode = "sell"; selected = ""; _refresh(), 150)
	tab_buy.toggle_mode = true
	tab_sell.toggle_mode = true
	tabs.add_child(tab_buy)
	tabs.add_child(tab_sell)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(sp)
	tabs.add_child(MenuKit.button("Fermer", func(): closed.emit(); queue_free(), 130))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	var right := MenuKit.panel()
	right.custom_minimum_size.x = 340
	main.add_child(right)
	detail = VBoxContainer.new()
	detail.add_theme_constant_override("separation", 6)
	right.add_child(detail)
	_refresh()

func _entries() -> Array:
	var out := []
	if mode == "buy":
		for row in shop.stock:
			out.append([str(row[0]), RPG.stock_left(str(shop.id), str(row[0]), int(row[1]))])
	else:
		var buys: Array = shop.get("buys", [])
		for id in RPG.items():
			var e := GameData.get_entry(&"items", id)
			if str(e.get("type", "")) in buys and int(e.get("value", 0)) > 0 and not bool(e.get("quest", false)):
				out.append([id, RPG.count(id)])
	return out

func _stock(id: String) -> int:
	for row in shop.stock:
		if str(row[0]) == id:
			return int(row[1])
	return 0

func _refresh() -> void:
	coins_label.text = "%d pièces" % RPG.coins()
	tab_buy.button_pressed = mode == "buy"
	tab_sell.button_pressed = mode == "sell"
	for c in grid.get_children():
		c.queue_free()
	var list := _entries()
	if selected.is_empty() and not list.is_empty():
		selected = list[0][0]
	for pair in list:
		var id: String = pair[0]
		var box := VBoxContainer.new()
		var tile := MenuKit.item_tile(id, int(pair[1]), false, id == selected, 92)
		if int(pair[1]) <= 0:
			tile.modulate = Color(1, 1, 1, 0.35)
		tile.gui_input.connect(func(ev): if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed): selected = id; _refresh())
		box.add_child(tile)
		var price := RPG.buy_price(id) if mode == "buy" else RPG.sell_price(id)
		var pl := MenuKit.label("%d po" % price, 14, EternalTheme.GOLD if mode == "sell" or RPG.coins() >= price else Color("#ff8a7a"))
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(pl)
		grid.add_child(box)
	_detail()

func _detail() -> void:
	for c in detail.get_children():
		c.queue_free()
	if selected.is_empty():
		detail.add_child(MenuKit.label("Rien à vendre ici." if mode == "sell" else "Plus rien en stock.", 16, EternalTheme.MUTED, true))
		return
	var e := GameData.get_entry(&"items", selected)
	var big := TextureRect.new()
	big.texture = MenuKit.item_icon(selected)
	big.custom_minimum_size = Vector2(150, 150)
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail.add_child(big)
	var n := MenuKit.title(str(e.name), 21)
	n.add_theme_color_override("font_color", MenuKit.rarity_color(str(e.rarity)))
	detail.add_child(n)
	detail.add_child(MenuKit.label("%s · %s" % [MenuKit.rarity_name(str(e.rarity)), MenuKit.type_name(e)], 14, EternalTheme.MUTED))
	detail.add_child(MenuKit.label(str(e.get("desc", "")), 15, EternalTheme.LIGHT, true))
	for line in MenuKit.stat_lines(selected):
		detail.add_child(MenuKit.label(line[0], 15, line[1]))
	if mode == "buy":
		var left := RPG.stock_left(str(shop.id), selected, _stock(selected))
		detail.add_child(MenuKit.label("Prix : %d pièces · stock %d" % [RPG.buy_price(selected), left], 16, EternalTheme.GOLD))
		detail.add_child(MenuKit.button("Acheter", func(): _buy(), 200))
	else:
		detail.add_child(MenuKit.label("Rachat : %d pièces · vous en avez %d" % [RPG.sell_price(selected), RPG.count(selected)], 16, EternalTheme.GOLD))
		detail.add_child(MenuKit.button("Vendre", func(): _sell(), 200))

func _buy() -> void:
	var r := RPG.buy(str(shop.id), selected, _stock(selected))
	match r:
		"ok":
			Sfx.ui("coins", -3.0)
			EventBus.notify.emit("Acheté : %s" % GameData.get_entry(&"items", selected).name, "item")
		"no_coins":
			Sfx.ui("ui_error")
			EventBus.notify.emit("Pas assez de pièces.", "warning")
		"inventory_full":
			Sfx.ui("ui_error")
			EventBus.notify.emit("Inventaire plein.", "warning")
		"out_of_stock":
			Sfx.ui("ui_error")
			EventBus.notify.emit("Rupture de stock.", "warning")
	_refresh()

func _sell() -> void:
	var r := RPG.sell(selected)
	if r == "ok":
		Sfx.ui("coins", -3.0)
		if RPG.count(selected) < 1:
			selected = ""
	else:
		Sfx.ui("ui_error")
		EventBus.notify.emit({"equipped": "Retirez d'abord cet objet.", "quest_item": "Objet de quête : impossible à vendre."}.get(r, "Impossible."), "warning")
	_refresh()
