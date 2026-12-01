class_name MapScreen
extends Control
## Carte plein écran de la zone : même rendu que la mini-carte, à l'échelle de la zone.

signal closed

func open(wr: Node, p: Node3D) -> void:
	theme = EternalTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, 0.9)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var m := Minimap.new()
	m.full = true
	m.radius_m = 120.0 if wr.zone_id == "overworld" else 50.0
	m.set_anchors_preset(Control.PRESET_CENTER)
	m.offset_left = -330
	m.offset_right = 330
	m.offset_top = -330
	m.offset_bottom = 330
	add_child(m)
	m.setup(wr, p)
	var t := MenuKit.title("Carte", 26)
	t.position = Vector2(40, 30)
	add_child(t)
	var legend := MenuKit.label("! quête à prendre   ? quête à rendre   ◆ objectif   ● ennemi", 14, EternalTheme.MUTED)
	legend.position = Vector2(40, 72)
	add_child(legend)
	var b := MenuKit.button("Fermer", func(): closed.emit(); queue_free(), 160)
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = -200
	b.offset_top = 30
	b.offset_right = -40
	add_child(b)
