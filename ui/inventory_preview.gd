extends Control
## Interface prototype: sample data, no authoritative inventory or transactions.
const COLORS = {"common":Color("#a1aab8"),"rare":Color("#69aaff"),"epic":Color("#bd8ce9"),"legendary":Color("#e9bf73")}
var items: Array = []
var filtered: Array = []
var selected: Dictionary = {}
var category := "all"
var grid: GridContainer
var detail: VBoxContainer
var count_label: Label
var search_box: LineEdit
var portrait: TextureRect
var hp: ProgressBar
var mana: ProgressBar
var stamina: ProgressBar
func _ready() -> void:
	var f := FileAccess.open("res://ui/item_sources.json",FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Array: items = parsed
	_build()
	_refresh()
func _style(bg: String, edge: String, radius: int = 8) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(bg)
	st.border_color = Color(edge)
	st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	return st
func _label(s: String, size: int = 18, color: Color = Color("#e6dfce")) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	return l
func _button(s: String) -> Button:
	var b := Button.new()
	b.text = s
	b.custom_minimum_size = Vector2(0,48)
	b.add_theme_stylebox_override("normal",_style("#1b2735","#536072"))
	b.add_theme_stylebox_override("hover",_style("#293b4d","#d3b47a"))
	b.add_theme_stylebox_override("pressed",_style("#324255","#d3b47a"))
	b.add_theme_color_override("font_color",Color("#eee4d0"))
	return b
func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",_style("#111b27","#74644c",12))
	return p
func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#09111c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,24)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation",16)
	margin.add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	header.add_child(_label("ETERNAL  /  INVENTAIRE",28,Color("#dfbf81")))
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(space)
	header.add_child(_label("APERÇU • DONNÉES DE DÉMONSTRATION",14,Color("#a1aab8")))
	var stats := HBoxContainer.new()
	root.add_child(stats)
	hp = _bar(stats,"VIE",2460,3000,"#ad3948")
	mana = _bar(stats,"MANA",640,1000,"#3678c1")
	stamina = _bar(stats,"ENDURANCE",910,1000,"#b59a52")
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation",16)
	root.add_child(split)
	var main := _panel()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(main)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation",12)
	main.add_child(left)
	var tabs := HBoxContainer.new()
	left.add_child(tabs)
	for pair in [["all","Tout"],["equipment","Équipement"],["items","Objets"]]:
		var b := _button(pair[1])
		tabs.add_child(b)
		var key: String = pair[0]
		b.pressed.connect(func(): category=key; _refresh())
	search_box = LineEdit.new()
	search_box.placeholder_text = "Rechercher un objet…"
	search_box.custom_minimum_size.y = 48
	search_box.text_changed.connect(func(_value): _refresh())
	left.add_child(search_box)
	count_label = _label("",15,Color("#a1aab8"))
	left.add_child(count_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	scroll.add_child(grid)
	var right := _panel()
	right.custom_minimum_size.x = 280
	split.add_child(right)
	detail = VBoxContainer.new()
	detail.add_theme_constant_override("separation",12)
	right.add_child(detail)
	_show_detail({})
func _bar(parent: HBoxContainer, name: String, value: float, limit: float, tint: String) -> ProgressBar:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	column.add_child(_label(name+"   "+str(int(value))+" / "+str(int(limit)),14))
	var bar := ProgressBar.new()
	bar.max_value=limit
	bar.value=value
	bar.show_percentage=false
	bar.custom_minimum_size.y=14
	bar.add_theme_stylebox_override("background",_style("#16202e","#364354",4))
	bar.add_theme_stylebox_override("fill",_style(tint,tint,4))
	column.add_child(bar)
	return bar
func _texture(id: String) -> Texture2D:
	var path := "res://assets/ui/eternal_items/"+id+".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	# Supports newly generated files before an editor import.
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty(): return ImageTexture.create_from_image(img)
	return null
func _name(item: Dictionary) -> String:
	return str(item.get("model","")).get_file().get_basename().replace("_"," ")
func _refresh() -> void:
	if grid == null: return
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	filtered.clear()
	for item in items:
		if category != "all" and item.category != category: continue
		if not search_box.text.is_empty() and not _name(item).to_lower().contains(search_box.text.to_lower()): continue
		filtered.append(item)
		var card := _button("")
		card.custom_minimum_size = Vector2(104,104)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = _name(item)
		var icon := _texture(str(item.id))
		if icon != null:
			card.icon=icon
			card.expand_icon=true
		else:
			card.text="Image\nnon rendue"
		grid.add_child(card)
		var entry: Dictionary = item
		card.pressed.connect(func(): _show_detail(entry))
	count_label.text = str(filtered.size())+" objets référencés"
func _show_detail(item: Dictionary) -> void:
	selected=item
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	detail.add_child(_label("FICHE OBJET",18,Color("#dfbf81")))
	if item.is_empty():
		detail.add_child(_label("Sélectionnez un objet",16,Color("#a1aab8")))
		return
	var title := _label(_name(item),24)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(title)
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2(220,220)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture = _texture(str(item.id))
	detail.add_child(image)
	detail.add_child(_label("Catégorie : "+str(item.category),16))
	detail.add_child(_label("Modèle 3D original • sans statistiques inventées",14,Color("#a1aab8")))
