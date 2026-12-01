class_name RpgHud
extends CanvasLayer
## Interface de jeu (paysage, Android) : identité du personnage (portrait réel rendu une fois,
## nom, niveau), barres nommées santé/mana/endurance avec valeurs, expérience ; mini-carte ;
## suivi de quête ; cible verrouillée ; barre du gardien ; chiffres de dégâts ; notifications.
## Trois boutons discrets (sac, journal, menu) remplacent les gros boutons du prototype.

signal open_inventory
signal open_journal
signal open_menu
signal open_map

const BAR_W := 236.0

var world_root: Node
var player: Player
var root: Control
var portrait: TextureRect
var name_label: Label
var level_label: Label
var bars := {}
var xp_fill: ColorRect
var xp_back: Panel
var coins_label: Label
var minimap: Minimap
var tracker: VBoxContainer
var notify_box: VBoxContainer
var zone_title: Label
var target_panel: PanelContainer
var target_name: Label
var target_fill: ColorRect
var boss_panel: Control
var boss_fill: ColorRect
var boss_name: Label
var boss: Combatant
var _numbers: Array = []
var _portrait_vp: SubViewport
var _font_title: Font
var _menu_buttons: Array[TouchButton] = []

func setup(wr: Node, p: Player) -> void:
	world_root = wr
	player = p
	layer = 12
	_font_title = EternalTheme.title_font(700)
	root = Control.new()
	root.theme = EternalTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_identity()
	_build_minimap()
	_build_tracker()
	_build_target()
	_build_boss()
	_build_notifications()
	_build_zone_title()
	player.stats.resource_changed.connect(_on_resource)
	for r in StatsComponent.RESOURCES:
		_on_resource(r, player.stats.current[r], player.stats.max_of(r))
	EventBus.xp_changed.connect(func(_x, _l, _n): _refresh_xp())
	EventBus.level_up.connect(_on_level_up)
	EventBus.coins_changed.connect(func(c): coins_label.text = "%d" % c)
	EventBus.notify.connect(notify)
	EventBus.quest_changed.connect(func(_q): _refresh_tracker())
	EventBus.combat_hit.connect(_on_combat_hit)
	EventBus.boss_state.connect(_on_boss_state)
	EventBus.equipment_changed.connect(func(_s, _i): refresh_portrait())
	player.fight.lock_changed.connect(func(_t): pass)
	_refresh_xp()
	coins_label.text = "%d" % RPG.coins()
	_refresh_tracker()
	refresh_portrait()

# --- Identité et ressources ---------------------------------------------------------------

func _build_identity() -> void:
	var frame := Control.new()
	frame.position = Vector2(18, 14)
	root.add_child(frame)
	var ring := Panel.new()
	ring.size = Vector2(92, 92)
	ring.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.05, 0.07, 0.09, 0.85), EternalTheme.GOLD, 46, 2))
	frame.add_child(ring)
	portrait = TextureRect.new()
	portrait.position = Vector2(4, 4)
	portrait.size = Vector2(84, 84)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var mask := ShaderMaterial.new()
	mask.shader = load("res://ui/hud/circle_mask.gdshader")
	portrait.material = mask
	frame.add_child(portrait)
	var badge := Panel.new()
	badge.position = Vector2(62, 64)
	badge.size = Vector2(34, 30)
	badge.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.1, 0.08, 0.05, 0.95), EternalTheme.GOLD, 8, 2))
	frame.add_child(badge)
	level_label = Label.new()
	level_label.position = Vector2(62, 64)
	level_label.size = Vector2(34, 30)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.add_theme_font_override("font", _font_title)
	level_label.add_theme_font_size_override("font_size", 17)
	level_label.add_theme_color_override("font_color", EternalTheme.GOLD)
	frame.add_child(level_label)
	name_label = Label.new()
	name_label.position = Vector2(104, 0)
	name_label.text = "Habitant du bourg"
	name_label.add_theme_font_override("font", _font_title)
	name_label.add_theme_font_size_override("font_size", 17)
	name_label.add_theme_color_override("font_color", EternalTheme.GOLD)
	name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	name_label.add_theme_constant_override("outline_size", 5)
	frame.add_child(name_label)
	var y := 26.0
	var defs := [[&"health", "PV", Color("#c4454f"), 15.0], [&"mana", "MANA", Color("#4c8fd6"), 11.0], [&"stamina", "END", Color("#d8b45a"), 11.0]]
	for d in defs:
		var stat: StringName = d[0]
		var back := Panel.new()
		back.position = Vector2(104, y)
		back.size = Vector2(BAR_W, d[3])
		back.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.03, 0.05, 0.07, 0.78), Color(EternalTheme.LINE, 0.9), 4))
		frame.add_child(back)
		var fill := ColorRect.new()
		fill.color = d[2]
		fill.position = Vector2(2, 2)
		fill.size = Vector2(BAR_W - 4, d[3] - 4)
		back.add_child(fill)
		var tag := Label.new()
		tag.text = d[1]
		tag.position = Vector2(104 + BAR_W + 6, y - 5)
		tag.add_theme_font_size_override("font_size", 12)
		tag.add_theme_color_override("font_color", Color(d[2], 1.0).lightened(0.25))
		tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		tag.add_theme_constant_override("outline_size", 4)
		frame.add_child(tag)
		var val := Label.new()
		val.position = Vector2(110, y - 4)
		val.add_theme_font_size_override("font_size", 12 if stat == &"health" else 10)
		val.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		val.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		val.add_theme_constant_override("outline_size", 4)
		frame.add_child(val)
		bars[stat] = {"fill": fill, "back": back, "value": val}
		y += d[3] + 5.0
	xp_back = Panel.new()
	xp_back.position = Vector2(104, y + 1)
	xp_back.size = Vector2(BAR_W, 6)
	xp_back.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.03, 0.05, 0.07, 0.7), Color(EternalTheme.LINE, 0.6), 3))
	frame.add_child(xp_back)
	xp_fill = ColorRect.new()
	xp_fill.color = Color("#a46ae0")
	xp_fill.position = Vector2(1, 1)
	xp_fill.size = Vector2(0, 4)
	xp_back.add_child(xp_fill)
	var coin := TextureRect.new()
	coin.texture = load("res://assets/ui/eternal_items/prop_coin.png")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.position = Vector2(102, y + 9)
	coin.size = Vector2(22, 22)
	frame.add_child(coin)
	coins_label = Label.new()
	coins_label.position = Vector2(126, y + 9)
	coins_label.add_theme_font_size_override("font_size", 15)
	coins_label.add_theme_color_override("font_color", EternalTheme.GOLD)
	coins_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	coins_label.add_theme_constant_override("outline_size", 4)
	frame.add_child(coins_label)

func _on_resource(stat: StringName, value: float, max_value: float) -> void:
	if not bars.has(stat):
		return
	var b: Dictionary = bars[stat]
	b.fill.size.x = (BAR_W - 4.0) * clampf(value / max_value, 0.0, 1.0)
	b.value.text = "%d / %d" % [int(ceil(value)), int(max_value)]

func _refresh_xp() -> void:
	level_label.text = str(RPG.level())
	var need := RPG.xp_to_next()
	xp_fill.size.x = (BAR_W - 2.0) * (float(RPG.xp()) / need if need > 0 else 1.0)

func _on_level_up(l: int) -> void:
	_refresh_xp()
	Sfx.ui("level_up", -2.0)
	VfxLibrary.level_up(player)
	_banner("NIVEAU %d" % l, "Santé, mana, endurance et puissance augmentent.")

## Portrait réel : le personnage (même apparence, même équipement) rendu une seule fois
## dans un petit monde isolé ; rien ne tourne en continu.
func refresh_portrait() -> void:
	if _portrait_vp:
		_portrait_vp.queue_free()
	var vp := SubViewport.new()
	vp.size = Vector2i(192, 192)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	_portrait_vp = vp
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#1a2430")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#c8d4e8")
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 30, 0)
	key.light_energy = 1.3
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, 200, 0)
	rim.light_color = Color(1.0, 0.85, 0.6)
	rim.light_energy = 1.2
	vp.add_child(rim)
	var v := CharacterVisual.new()
	vp.add_child(v)
	v.build({"body": player.visual.body, "hair": player.visual.hair_id, "facial_hair": player.visual.facial_id,
		"hair_color": player.visual.hair_color.to_html(false)}, player.visual.outfit_id)
	var ap := AnimationPlayer.new()
	v.add_child(ap)
	ap.root_node = ap.get_path_to(v.rig_root)
	ap.add_animation_library("ual1", load("res://" + str(GameData.get_entry(&"animation_libraries", "ual1").path)))
	ap.play("ual1/Idle")
	ap.seek(0.4, true)
	var cam := Camera3D.new()
	cam.fov = 26.0
	vp.add_child(cam)
	cam.position = Vector3(0.12, 1.62, 0.9)
	cam.look_at(Vector3(0.0, 1.55, 0.0))
	cam.current = true
	portrait.texture = vp.get_texture()

# --- Mini-carte, menu, suivi -----------------------------------------------------------------

func _build_minimap() -> void:
	minimap = Minimap.new()
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -186
	minimap.offset_right = -18
	minimap.offset_top = 14
	minimap.offset_bottom = 182
	root.add_child(minimap)
	minimap.setup(world_root, player)
	var icons := ["res://ui/icons/bag.svg", "res://ui/icons/journal.svg", "res://ui/icons/map.svg", "res://ui/icons/menu.svg"]
	var signals := [open_inventory, open_journal, open_map, open_menu]
	for i in icons.size():
		var b := TouchButton.new(icons[i], 23.0)
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		var cx := -204.0 - 52.0 * (icons.size() - 1 - i) - 23.0
		b.offset_left = cx - 23.0 + 0.0
		b.offset_right = cx + 23.0
		b.offset_top = 16.0
		b.offset_bottom = 62.0
		root.add_child(b)
		var sig: Signal = signals[i]
		b.pressed.connect(func(): Sfx.ui("ui_click"); sig.emit())
		_menu_buttons.append(b)

func _build_tracker() -> void:
	tracker = VBoxContainer.new()
	tracker.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tracker.offset_left = -330
	tracker.offset_right = -18
	tracker.offset_top = 194
	tracker.alignment = BoxContainer.ALIGNMENT_BEGIN
	tracker.add_theme_constant_override("separation", 2)
	tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tracker)

func _refresh_tracker() -> void:
	for c in tracker.get_children():
		c.queue_free()
	var ids: Array = Quests.active_ids()
	for qid in ids.slice(0, 2):
		var d: Dictionary = Quests.def(qid)
		var t := _tracker_label(d.name, 15, EternalTheme.GOLD, true)
		tracker.add_child(t)
		if Quests.state(qid) == "ready":
			tracker.add_child(_tracker_label("✓ Retourner voir %s" % GameData.get_entry(&"npcs", str(d.turn_in)).get("name", ""), 13, Color("#9fe08a")))
			continue
		for o in d.objectives:
			var n := Quests.progress(qid, str(o.id))
			if n >= int(o.count):
				continue
			var txt := "• %s" % o.text + ("  %d/%d" % [n, int(o.count)] if int(o.count) > 1 else "")
			tracker.add_child(_tracker_label(txt, 13, EternalTheme.LIGHT))
			break

func _tracker_label(text: String, size: int, col: Color, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 300
	if title:
		l.add_theme_font_override("font", _font_title)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	return l

# --- Cibles ---------------------------------------------------------------------------------

func _build_target() -> void:
	target_panel = PanelContainer.new()
	target_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	target_panel.offset_left = -130
	target_panel.offset_right = 130
	target_panel.offset_top = 16
	target_panel.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.04, 0.06, 0.08, 0.72), Color(EternalTheme.LINE, 0.8), 6))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	target_panel.add_child(box)
	target_name = Label.new()
	target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_name.add_theme_font_size_override("font_size", 14)
	box.add_child(target_name)
	var back := Panel.new()
	back.custom_minimum_size = Vector2(220, 8)
	back.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.02, 0.03, 0.04, 0.9), Color(0, 0, 0, 0), 3))
	box.add_child(back)
	target_fill = ColorRect.new()
	target_fill.color = Color("#c4454f")
	target_fill.size = Vector2(220, 8)
	back.add_child(target_fill)
	target_panel.visible = false
	root.add_child(target_panel)

func _build_boss() -> void:
	boss_panel = Control.new()
	boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_panel.offset_left = -300
	boss_panel.offset_right = 300
	boss_panel.offset_top = 70
	boss_panel.offset_bottom = 120
	boss_panel.visible = false
	root.add_child(boss_panel)
	boss_name = Label.new()
	boss_name.size = Vector2(600, 26)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_name.add_theme_font_override("font", _font_title)
	boss_name.add_theme_font_size_override("font_size", 20)
	boss_name.add_theme_color_override("font_color", Color("#e8d2a0"))
	boss_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	boss_name.add_theme_constant_override("outline_size", 6)
	boss_panel.add_child(boss_name)
	var back := Panel.new()
	back.position = Vector2(0, 30)
	back.size = Vector2(600, 14)
	back.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.03, 0.03, 0.05, 0.9), EternalTheme.GOLD_DIM, 4, 2))
	boss_panel.add_child(back)
	boss_fill = ColorRect.new()
	boss_fill.color = Color("#b0303c")
	boss_fill.position = Vector2(2, 2)
	boss_fill.size = Vector2(596, 10)
	back.add_child(boss_fill)

func _on_boss_state(boss_id: String, state: String) -> void:
	match state:
		"engaged":
			for n in get_tree().get_nodes_in_group(&"combatant"):
				var c := n as Combatant
				if c and c.actor.get("creature_id") == boss_id:
					boss = c
			boss_name.text = GameData.get_entry(&"creatures", boss_id).get("name", "")
			boss_panel.visible = true
			_banner(boss_name.text, "Gardien de la crypte")
		"phase2":
			boss_fill.color = Color("#e0452e")
			notify("Le gardien entre en fureur !", "warning")
		"defeated":
			boss_panel.visible = false
			_banner("VICTOIRE", "Le gardien est tombé. Le trésor n'est plus scellé.")
			Sfx.ui("reward", 0.0)
		"reset":
			boss_panel.visible = false
			boss_fill.color = Color("#b0303c")

# --- Chiffres de dégâts, notifications, bannières --------------------------------------------

func _on_combat_hit(attacker: Node, target: Node, damage: float, result: String, crit: bool) -> void:
	var t := target as Combatant
	if t == null or not is_instance_valid(t.actor):
		return
	var txt := str(int(round(damage)))
	var col := Color(1, 0.92, 0.75)
	match result:
		"iframe":
			txt = "Esquivé"
			col = Color(0.7, 0.9, 1.0)
		"parried":
			txt = "Paré !"
			col = Color(0.6, 0.85, 1.0)
		"blocked":
			col = Color(0.75, 0.75, 0.8)
	if t.faction == &"player" and result not in ["iframe", "parried"]:
		col = Color(1.0, 0.45, 0.4)
	if crit:
		col = Color(1.0, 0.75, 0.2)
		txt += " !"
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", _font_title)
	l.add_theme_font_size_override("font_size", 26 if crit or result == "parried" else 20)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	root.add_child(l)
	_numbers.append({"label": l, "pos": t.actor.global_position + Vector3.UP * (t.height + 0.2), "age": 0.0, "dx": randf_range(-20, 20)})

func _build_notifications() -> void:
	notify_box = VBoxContainer.new()
	notify_box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	notify_box.offset_left = 22
	notify_box.offset_top = -150
	notify_box.offset_right = 460
	notify_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notify_box.add_theme_constant_override("separation", 4)
	root.add_child(notify_box)

func notify(text: String, kind := "info") -> void:
	var col: Color = {"quest": EternalTheme.GOLD, "reward": Color("#f0c860"), "warning": Color("#ff9a7a"), "xp": Color("#c9a6f2"),
		"skill": Color("#8fd0ff"), "objective": EternalTheme.LIGHT, "loot": Color("#f0d9a0"), "item": EternalTheme.LIGHT}.get(kind, EternalTheme.LIGHT)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.04, 0.06, 0.08, 0.7), Color(col, 0.6), 6))
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", col)
	p.add_child(l)
	notify_box.add_child(p)
	if kind in ["quest", "reward"]:
		Sfx.ui("quest", -6.0)
	while notify_box.get_child_count() > 5:
		notify_box.get_child(0).queue_free()
		notify_box.remove_child(notify_box.get_child(0))
	var tw := p.create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

var _banner_queue: Array = []
var _banner_busy := false

## Bannières (niveau, victoire, gardien) : affichées l'une après l'autre, jamais superposées.
func _banner(title: String, sub: String) -> void:
	_banner_queue.append([title, sub])
	if not _banner_busy:
		_next_banner()

func _next_banner() -> void:
	if _banner_queue.is_empty():
		_banner_busy = false
		return
	_banner_busy = true
	var item: Array = _banner_queue.pop_front()
	var title: String = item[0]
	var sub: String = item[1]
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -400
	box.offset_right = 400
	box.offset_top = -150
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", _font_title)
	t.add_theme_font_size_override("font_size", 42)
	t.add_theme_color_override("font_color", EternalTheme.GOLD)
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	t.add_theme_constant_override("outline_size", 8)
	box.add_child(t)
	var s := Label.new()
	s.text = sub
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_font_size_override("font_size", 18)
	s.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	s.add_theme_constant_override("outline_size", 5)
	box.add_child(s)
	root.add_child(box)
	box.modulate.a = 0.0
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.3)
	tw.tween_interval(2.4)
	tw.tween_property(box, "modulate:a", 0.0, 0.8)
	tw.tween_callback(box.queue_free)
	tw.tween_callback(_next_banner)

func _build_zone_title() -> void:
	zone_title = Label.new()
	zone_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	zone_title.offset_left = -400
	zone_title.offset_right = 400
	zone_title.offset_top = 120
	zone_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_title.add_theme_font_override("font", _font_title)
	zone_title.add_theme_font_size_override("font_size", 30)
	zone_title.add_theme_color_override("font_color", EternalTheme.GOLD)
	zone_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	zone_title.add_theme_constant_override("outline_size", 7)
	zone_title.modulate.a = 0.0
	root.add_child(zone_title)

## Titre de zone affiché à l'arrivée puis effacé (plus de bandeau permanent).
func show_zone(text: String) -> void:
	zone_title.text = text
	var tw := zone_title.create_tween()
	tw.tween_property(zone_title, "modulate:a", 1.0, 0.6)
	tw.tween_interval(2.5)
	tw.tween_property(zone_title, "modulate:a", 0.0, 1.0)

func set_visible_hud(on: bool) -> void:
	root.visible = on

func _process(delta: float) -> void:
	if player == null:
		return
	# Cible : verrouillée sinon la plus proche engagée.
	var t: Combatant = player.fight.locked if player.fight.locked else player.combat.target
	if t and is_instance_valid(t.actor) and not t.dead and t != boss:
		target_panel.visible = true
		target_name.text = "%s  · niv. %d" % [t.display_name, t.level] + ("  ◎" if t == player.fight.locked else "")
		target_fill.size.x = 220.0 * t.stats.ratio(&"health")
	else:
		target_panel.visible = false
	if boss_panel.visible and boss and is_instance_valid(boss.actor):
		boss_fill.size.x = 596.0 * boss.stats.ratio(&"health")
	var cam := get_viewport().get_camera_3d()
	for n in _numbers.duplicate():
		n.age += delta
		var l: Label = n.label
		if n.age > 0.9 or cam == null or cam.is_position_behind(n.pos):
			l.queue_free()
			_numbers.erase(n)
			continue
		var sp := cam.unproject_position(n.pos + Vector3.UP * n.age * 0.8)
		l.position = sp - l.size * 0.5 + Vector2(n.dx * n.age, 0)
		l.modulate.a = 1.0 - clampf((n.age - 0.5) / 0.4, 0.0, 1.0)
