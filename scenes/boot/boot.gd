extends Control
## Amorçage : thème, contrôle des données, puis écran titre.
## Si les données sont invalides, affiche les erreurs au lieu de lancer un jeu incohérent.

const TITLE_SCENE := "res://scenes/menu/title_screen.tscn"

func _ready() -> void:
	theme = EternalTheme.get_theme()
	if not GameData.loaded:
		_show_errors(GameData.errors)
		return
	await get_tree().process_frame
	SceneRouter.goto(TITLE_SCENE)

func _show_errors(errors: PackedStringArray) -> void:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 40
	label.offset_top = 40
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", EternalTheme.DANGER)
	label.text = "Données de jeu invalides (%d) :\n\n%s" % [errors.size(), "\n".join(errors.slice(0, 20))]
	add_child(label)
