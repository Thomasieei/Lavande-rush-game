class_name JournalScreen
extends Control
## Journal des quêtes : quêtes en cours, prêtes à rendre et accomplies ; objectifs avec
## progression ; récompenses annoncées (icônes réelles des objets).

signal closed

var list: VBoxContainer
var detail: VBoxContainer
var selected := ""

func open() -> void:
	theme = EternalTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05, 0.82)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var main := HBoxContainer.new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main.offset_left = 60
	main.offset_right = -60
	main.offset_top = 30
	main.offset_bottom = -30
	main.add_theme_constant_override("separation", 14)
	add_child(main)
	var left := MenuKit.panel()
	left.custom_minimum_size.x = 380
	main.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	lv.add_child(MenuKit.title("Journal", 26))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	lv.add_child(MenuKit.button("Fermer", func(): closed.emit(); queue_free(), 160))
	var right := MenuKit.panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(right)
	detail = VBoxContainer.new()
	detail.add_theme_constant_override("separation", 8)
	right.add_child(detail)
	_refresh()

func _refresh() -> void:
	for c in list.get_children():
		c.queue_free()
	var groups := [["En cours", ["active", "ready"]], ["Accomplies", ["done"]]]
	for g in groups:
		var any := false
		for id in GameData.ids(&"quests"):
			if Quests.state(id) in g[1]:
				if not any:
					list.add_child(MenuKit.label(g[0], 15, EternalTheme.MUTED))
					any = true
				if selected.is_empty():
					selected = id
				var st := Quests.state(id)
				var txt := ("✓ " if st == "done" else ("» " if st == "ready" else "• ")) + str(Quests.def(id).name)
				var b := MenuKit.button(txt, func(): selected = id; _refresh(), 340)
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				if id == selected:
					b.add_theme_color_override("font_color", EternalTheme.GOLD)
				list.add_child(b)
	if list.get_child_count() == 0:
		list.add_child(MenuKit.label("Aucune quête. Parlez aux habitants du bourg : la guilde des aventuriers cherche du monde.", 15, EternalTheme.MUTED, true))
	_detail()

func _detail() -> void:
	for c in detail.get_children():
		c.queue_free()
	if selected.is_empty():
		return
	var d := Quests.def(selected)
	detail.add_child(MenuKit.title(str(d.name), 24))
	var giver := GameData.get_entry(&"npcs", str(d.giver))
	detail.add_child(MenuKit.label("Confiée par %s, %s" % [giver.get("name", ""), str(giver.get("title", "")).to_lower()], 14, EternalTheme.MUTED))
	detail.add_child(MenuKit.label(str(d.summary), 16, EternalTheme.LIGHT, true))
	detail.add_child(MenuKit.title("Objectifs", 18))
	var st := Quests.state(selected)
	for o in d.objectives:
		var n := Quests.progress(selected, str(o.id)) if st != "done" else int(o.count)
		var ok := n >= int(o.count)
		var line := ("✓ " if ok else "○ ") + str(o.text) + ("  %d/%d" % [n, int(o.count)] if int(o.count) > 1 else "")
		detail.add_child(MenuKit.label(line, 16, Color("#9fe08a") if ok else EternalTheme.LIGHT))
	if st == "ready":
		detail.add_child(MenuKit.label("Retournez voir %s pour la récompense." % GameData.get_entry(&"npcs", str(d.turn_in)).get("name", ""), 15, EternalTheme.GOLD, true))
	detail.add_child(MenuKit.title("Récompense", 18))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	detail.add_child(row)
	var rw: Dictionary = d.reward
	for id in rw.get("items", {}):
		row.add_child(MenuKit.item_tile(id, int(rw.items[id]), false, false, 64))
	var txt := []
	if int(rw.get("coins", 0)) > 0:
		txt.append("%d pièces" % int(rw.coins))
	if int(rw.get("xp", 0)) > 0:
		txt.append("%d XP" % int(rw.xp))
	row.add_child(MenuKit.label("  ".join(txt), 16, EternalTheme.GOLD))
