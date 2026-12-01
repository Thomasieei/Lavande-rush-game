extends Node3D
## Racine du monde : charge la région de la sauvegarde active, applique la qualité,
## fournit le HUD minimal (sauvegarder, menu). La région elle-même est construite à l'étape 3 :
## ici, seuls le terrain de base, le ciel et la lumière sont présents (aucun bâtiment factice).

const TITLE_SCENE := "res://scenes/menu/title_screen.tscn"

@onready var sun: DirectionalLight3D = $Sun
@onready var camera: Camera3D = $Camera3D
var region: Dictionary = {}
var _status: Label
var _orbit := 0.0

func _ready() -> void:
	if not SaveService.has_active_game():
		SaveService.new_game(0)  # lancement direct de la scène depuis l'éditeur
	region = GameData.get_entry(&"regions", str(SaveService.data.player.region_id))
	_apply_quality(Settings.quality)
	EventBus.quality_changed.connect(_apply_quality)
	EventBus.save_completed.connect(_on_saved)
	EventBus.save_failed.connect(func(_s, reason): _status.text = "Échec : " + reason)
	_build_hud()

func _apply_quality(_tier: StringName) -> void:
	sun.shadow_enabled = bool(Settings.tier_values().shadows)

func _process(delta: float) -> void:
	# Caméra d'observation lente en attendant le personnage (étape 2).
	_orbit += delta * 0.04
	camera.position = Vector3(sin(_orbit) * 34.0, 13.0, cos(_orbit) * 34.0)
	camera.look_at(Vector3(0, 1.5, 0))

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.theme = EternalTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)
	var info := VBoxContainer.new()
	info.position = Vector2(28, 22)
	root.add_child(info)
	var name_label := Label.new()
	name_label.text = str(region.get("name", "Région inconnue"))
	name_label.add_theme_font_override("font", EternalTheme.title_font(600))
	name_label.add_theme_font_size_override("font_size", 28)
	name_label.add_theme_color_override("font_color", EternalTheme.GOLD)
	name_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	info.add_child(name_label)
	_status = Label.new()
	_status.text = "Terrain de base · bourg à construire (étape 3)"
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	info.add_child(_status)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	buttons.offset_left = -400
	buttons.offset_top = 22
	buttons.offset_right = -28
	buttons.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(buttons)
	for pair in [["Sauvegarder", _on_save_pressed], ["Menu", _to_title]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(170, EternalTheme.TOUCH_MIN)
		b.pressed.connect(pair[1])
		buttons.add_child(b)

func _on_save_pressed() -> void:
	SaveService.save_current()

func _on_saved(slot: int, _ok: bool) -> void:
	_status.text = "Sauvegardé · emplacement %d · %.1f ms" % [slot + 1, SaveService.last_save_ms]

func _to_title() -> void:
	SaveService.save_current()
	SaveService.close_game()
	SceneRouter.goto(TITLE_SCENE)

func handle_back() -> bool:
	_to_title()
	return true
