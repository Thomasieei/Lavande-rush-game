extends Control
## Écran titre : continuer, nouvelle partie (3 emplacements), options, quitter.
## Aucune logique de jeu ici : tout passe par SaveService, Settings et SceneRouter.

const WORLD_SCENE := "res://scenes/world/world_root.tscn"
const LAB_SCENE := "res://scenes/test/movement_lab.tscn"   # outil de validation (versions de test)
const QUALITY_NAMES := {&"low": "Basse", &"medium": "Moyenne", &"high": "Haute"}

var main_menu: VBoxContainer
var slots_panel: PanelContainer
var options_panel: PanelContainer
var continue_button: Button
var _slot_buttons: Array[Button] = []
var _pending_overwrite := -1
var _quality_button: Button
var _perf_button: Button

func _ready() -> void:
	theme = EternalTheme.get_theme()
	_build_background()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 8)
	center.add_child(column)
	var title := Label.new()
	title.text = "ETERNAL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_font := EternalTheme.title_font(700) as FontVariation
	title_font.spacing_glyph = 14
	title.add_theme_font_override("font", title_font)
	title.add_theme_font_size_override("font_size", 104)
	title.add_theme_color_override("font_color", EternalTheme.GOLD)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 4)
	column.add_child(title)
	var tagline := Label.new()
	tagline.text = "Un monde qui vit, même en ton absence"
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.add_theme_font_override("font", EternalTheme.title_font(450))
	tagline.add_theme_font_size_override("font_size", 22)
	tagline.add_theme_color_override("font_color", EternalTheme.MUTED)
	column.add_child(tagline)
	var rule := ColorRect.new()
	rule.color = Color(EternalTheme.GOLD, 0.45)
	rule.custom_minimum_size = Vector2(300, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_spacer(18))
	column.add_child(rule)
	column.add_child(_spacer(26))

	SceneRouter.load_failed.connect(_on_load_failed)

	main_menu = VBoxContainer.new()
	main_menu.add_theme_constant_override("separation", 12)
	main_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(main_menu)
	continue_button = _menu_button(main_menu, "Continuer", _on_continue)
	_menu_button(main_menu, "Nouvelle partie", _open_slots)
	_menu_button(main_menu, "Options", _open_options)
	if OS.is_debug_build():
		_menu_button(main_menu, "Terrain d'essai", func(): SceneRouter.goto(LAB_SCENE))
	_menu_button(main_menu, "Quitter", _quit)

	slots_panel = _panel(column, "Choisir un emplacement")
	var slot_box: VBoxContainer = slots_panel.get_child(0)
	for slot in SaveService.SLOT_COUNT:
		var b := _menu_button(slot_box, "", _on_slot_pressed.bind(slot), 520)
		_slot_buttons.append(b)
	_menu_button(slot_box, "Retour", _back_to_menu, 520)

	options_panel = _panel(column, "Options")
	var opt_box: VBoxContainer = options_panel.get_child(0)
	_quality_button = _menu_button(opt_box, "", _on_quality, 520)
	_perf_button = _menu_button(opt_box, "", _on_perf, 520)
	_menu_button(opt_box, "Retour", _back_to_menu, 520)

	var version := Label.new()
	version.text = "v%s · fondations" % ProjectSettings.get_setting("application/config/version")
	version.add_theme_font_size_override("font_size", 14)
	version.add_theme_color_override("font_color", Color(EternalTheme.MUTED, 0.7))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -220
	version.offset_top = -40
	version.offset_right = -24
	version.offset_bottom = -16
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(version)
	_back_to_menu()

func _build_background() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color("#1e2a36"))
	grad.set_color(1, Color("#06090c"))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.42)
	tex.fill_to = Vector2(1.15, 1.1)
	tex.width = 512
	tex.height = 288
	var bg := TextureRect.new()
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c

func _menu_button(parent: Node, text: String, action: Callable, width := 440) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, EternalTheme.TOUCH_MIN)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _panel(parent: Node, heading: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	p.add_child(box)
	var h := Label.new()
	h.text = heading
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_override("font", EternalTheme.title_font(600))
	h.add_theme_font_size_override("font_size", 24)
	h.add_theme_color_override("font_color", EternalTheme.GOLD)
	box.add_child(h)
	parent.add_child(p)
	return p

func _show(panel: Control) -> void:
	main_menu.visible = panel == main_menu
	slots_panel.visible = panel == slots_panel
	options_panel.visible = panel == options_panel

func _back_to_menu() -> void:
	_pending_overwrite = -1
	var latest := _latest_slot()
	continue_button.visible = latest >= 0
	if latest >= 0:
		continue_button.text = "Continuer · %s" % _slot_summary(SaveService.slot_info(latest))
	_show(main_menu)
	(continue_button if continue_button.visible else main_menu.get_child(1)).grab_focus()

func _latest_slot() -> int:
	var best := -1
	var best_time := -1
	for slot in SaveService.SLOT_COUNT:
		var info := SaveService.slot_info(slot)
		if not info.is_empty() and info.saved_at > best_time:
			best_time = info.saved_at
			best = slot
	return best

func _slot_summary(info: Dictionary) -> String:
	if info.is_empty():
		return "vide"
	var region := str(GameData.get_entry(&"regions", info.region_id).get("name", "—"))
	var d := Time.get_datetime_dict_from_unix_time(info.saved_at + _utc_offset())
	var date := "%02d/%02d %02d:%02d" % [d.day, d.month, d.hour, d.minute]
	var minutes := int(info.play_time_s / 60.0)
	return "%s · %s" % [region, date] if minutes < 1 else "%s · %d min · %s" % [region, minutes, date]

func _utc_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60

func _open_slots() -> void:
	_pending_overwrite = -1
	for slot in _slot_buttons.size():
		var info := SaveService.slot_info(slot)
		_slot_buttons[slot].text = "Emplacement %d · %s" % [slot + 1, _slot_summary(info)]
	_show(slots_panel)
	_slot_buttons[0].grab_focus()

func _on_slot_pressed(slot: int) -> void:
	if SceneRouter.is_loading:
		return   # double appui pendant le chargement : ignoré (pas de seconde partie créée)
	if SaveService.slot_exists(slot) and _pending_overwrite != slot:
		_pending_overwrite = slot
		_slot_buttons[slot].text = "Emplacement %d · toucher encore pour écraser" % (slot + 1)
		return
	SaveService.delete_slot(slot)
	SaveService.new_game(slot)
	SaveService.save_current()
	SceneRouter.goto(WORLD_SCENE)

func _on_continue() -> void:
	if SceneRouter.is_loading:
		return
	var slot := _latest_slot()
	if slot < 0:
		return
	var result := SaveService.load_game(slot)
	if result == SaveService.Result.OK or result == SaveService.Result.RECOVERED_FROM_BACKUP:
		SceneRouter.goto(WORLD_SCENE)
	else:
		continue_button.text = "Sauvegarde illisible (code %d)" % result

## Chargement impossible : message visible, retour au menu, nouvel essai possible.
func _on_load_failed(_path: String, reason: String) -> void:
	_back_to_menu()
	continue_button.text = "Chargement impossible : %s · toucher pour réessayer" % reason
	continue_button.disabled = false

func _open_options() -> void:
	_refresh_options()
	_show(options_panel)
	_quality_button.grab_focus()

func _refresh_options() -> void:
	_quality_button.text = "Qualité graphique : %s" % QUALITY_NAMES[Settings.quality]
	_perf_button.text = "Mesures de performance : %s" % ("affichées" if Settings.show_perf_overlay else "masquées")

func _on_quality() -> void:
	Settings.cycle_quality()
	_refresh_options()

func _on_perf() -> void:
	Settings.show_perf_overlay = not Settings.show_perf_overlay
	Settings.save_settings()
	PerfMonitor.set_overlay(Settings.show_perf_overlay)
	_refresh_options()

func _quit() -> void:
	get_tree().quit()

## Bouton retour Android : ferme le sous-menu ; sur le menu principal, laisse quitter.
func handle_back() -> bool:
	if main_menu.visible:
		return false
	_back_to_menu()
	return true
