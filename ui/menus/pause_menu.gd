class_name PauseMenu
extends Control
## Menu de pause : reprendre, sauvegarder, qualité graphique, retour au titre.

signal closed
signal quit_to_title

const TIERS := ["low", "medium", "high"]
const NAMES := {"low": "Qualité : économie", "medium": "Qualité : équilibrée", "high": "Qualité : élevée"}
var _qb: Button

func _cycle_quality() -> void:
	var i := (TIERS.find(str(Settings.quality)) + 1) % TIERS.size()
	Settings.set_quality(StringName(TIERS[i]))
	_qb.text = NAMES.get(str(Settings.quality), "Qualité")

func open() -> void:
	theme = EternalTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, 0.8)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := MenuKit.panel()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -220
	box.offset_right = 220
	box.offset_top = -230
	box.offset_bottom = 230
	add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(v)
	var t := MenuKit.title("Pause", 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var status := MenuKit.label("", 14, EternalTheme.MUTED)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(MenuKit.button("Reprendre", func(): closed.emit(); queue_free(), 380))
	v.add_child(MenuKit.button("Sauvegarder", func(): status.text = "Sauvegardé." if SaveService.save_current() else "Échec de la sauvegarde.", 380))
	_qb = MenuKit.button(NAMES.get(str(Settings.quality), "Qualité"), _cycle_quality, 380)
	v.add_child(_qb)
	v.add_child(MenuKit.button("Retour au titre", func(): quit_to_title.emit(), 380))
	v.add_child(status)
