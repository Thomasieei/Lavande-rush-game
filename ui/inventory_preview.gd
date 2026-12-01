extends Control
# Inventory showcase, not a live RPG inventory.
const GOLD := EternalTheme.GOLD
const LIGHT := EternalTheme.LIGHT
const DARK := EternalTheme.DARK
const PANEL := EternalTheme.PANEL
const LINE := EternalTheme.LINE
var entries: Array = []
var filter: String = "all"
var grid: GridContainer
var counter: Label
var preview: TextureRect
var detail: Label
var scroll: ScrollContainer
func _ready() -> void:
	theme = Theme.new()
	theme.default_font_size = 17
	theme.set_color("font_color", "Label", LIGHT)
	theme.set_color("font_color", "Button", LIGHT)
	theme.set_color("font_hover_color", "Button", GOLD)
	theme.set_stylebox("normal", "Button", _style(PANEL, LINE, 8))
	theme.set_stylebox("hover", "Button", _style(Color("#303d48"), GOLD, 8))
	theme.set_stylebox("pressed", "Button", _style(Color("#343a3b"), GOLD, 8))
	theme.set_stylebox("panel", "PanelContainer", _style(PANEL,LINE,10))
	var bg := ColorRect.new()
	bg.color = DARK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top","bottom","left","right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title := Label.new()
	title.text = "E T E R N A L    /    INVENTAIRE"
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	counter = Label.new()
	heading.add_child(counter)
	var vitals := HBoxContainer.new()
	vitals.add_theme_constant_override("separation", 14)
	column.add_child(vitals)
	_vital(vitals, "VIE", 82, Color("#b84751"))
	_vital(vitals, "MANA", 64, Color("#4b8ac6"))
	_vital(vitals, "ENDURANCE", 91, Color("#c3a35b"))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	column.add_child(tabs)
	for pair in [["Tout","all"],["Équipement","equipment"],["Objets","items"]]:
		var button := Button.new()
		button.text = pair[0]
		button.custom_minimum_size.y = 48
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_set_filter.bind(pair[1]))
		tabs.add_child(button)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 250
	body.add_child(card)
	var sidebar := VBoxContainer.new()
	sidebar.add_theme_constant_override("separation", 14)
	card.add_child(sidebar)
	preview = TextureRect.new()
	preview.custom_minimum_size = Vector2(220,220)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sidebar.add_child(preview)
	detail = Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.text = "Sélectionne un objet.\n\nBibliothèque 3D · prototype visuel"
	sidebar.add_child(detail)
	var f := FileAccess.open("res://data/items.json",FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Array:
			entries = parsed
	_refresh()
	resized.connect(_resize_grid)
	_resize_grid()
func _style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s
func _vital(parent: HBoxContainer, label_text: String, value: float, color: Color) -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var label := Label.new()
	label.text = label_text + "   " + str(int(value)) + "%"
	label.add_theme_font_size_override("font_size",14)
	box.add_child(label)
	var bar := ProgressBar.new()
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size.y = 16
	bar.add_theme_stylebox_override("background",_style(Color("#090e13"),LINE,5))
	bar.add_theme_stylebox_override("fill",_style(color,color,5))
	box.add_child(bar)
func _resize_grid() -> void:
	grid.columns = clampi(int((size.x - 330.0) / 106.0),2,8)
func _set_filter(category: String) -> void:
	filter = category
	_refresh()
func _refresh() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var shown := 0
	for entry in entries:
		var item: Dictionary = entry
		if filter != "all" and item.category != filter:
			continue
		var path := "res://assets/ui/eternal_items/" + str(item.id) + ".png"
		if not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			continue
		var b := Button.new()
		b.custom_minimum_size = Vector2(96,96)
		b.icon = tex
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = str(item.model).get_file().get_basename().replace("_"," ")
		b.pressed.connect(_select.bind(item,tex))
		grid.add_child(b)
		shown += 1
	counter.text = str(shown) + " objets"
	if shown == 0:
		detail.text = "Aucun rendu disponible."
func _select(item: Dictionary, tex: Texture2D) -> void:
	preview.texture = tex
	detail.text = str(item.model).get_file().get_basename().replace("_"," ").capitalize() + "\n\n" + ("Équipement" if item.category == "equipment" else "Objet") + "\n\nRendu du modèle 3D réel. Statistiques à définir."
