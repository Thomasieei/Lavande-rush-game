class_name DialogueBox
extends Control
## Dialogue avec un habitant présent dans le monde : portrait réel du PNJ (rendu de son
## apparence), nom et fonction, texte qui s'écrit, choix tactiles : quêtes à prendre ou à
## rendre, commerce, ragots, au revoir. Les effets passent par Quests / RPG.

signal closed
signal open_shop(shop_id: String)

var npc_id := ""
var npc: Dictionary
var text_label: RichTextLabel
var options: VBoxContainer
var portrait: TextureRect
var _vp: SubViewport
var _full := ""
var _shown := 0.0
var _line_i := 0

func open(id: String) -> void:
	npc_id = id
	npc = GameData.get_entry(&"npcs", id)
	theme = EternalTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.25)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var box := MenuKit.panel(Color(0.06, 0.08, 0.11, 0.95), EternalTheme.GOLD_DIM, 12)
	box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = 60
	box.offset_right = -60
	box.offset_top = -268
	box.offset_bottom = -18
	add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(200, 200)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var mask := ShaderMaterial.new()
	mask.shader = load("res://ui/hud/circle_mask.gdshader")
	portrait.material = mask
	row.add_child(portrait)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	var name_row := HBoxContainer.new()
	col.add_child(name_row)
	name_row.add_child(MenuKit.title(str(npc.name), 24))
	var t := MenuKit.label("  " + str(npc.title), 16, EternalTheme.MUTED)
	name_row.add_child(t)
	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.fit_content = true
	text_label.custom_minimum_size = Vector2(0, 70)
	text_label.add_theme_font_size_override("normal_font_size", 18)
	col.add_child(text_label)
	options = VBoxContainer.new()
	options.add_theme_constant_override("separation", 6)
	col.add_child(options)
	_render_portrait()
	_main_menu()
	Sfx.ui("page", -6.0)

func _say(text: String) -> void:
	_full = text
	_shown = 0.0
	text_label.text = ""

func _process(delta: float) -> void:
	if _shown < _full.length():
		_shown = minf(float(_full.length()), _shown + delta * 55.0)
		text_label.text = _full.substr(0, int(_shown))

func _skip_text() -> void:
	_shown = _full.length()
	text_label.text = _full

func _options(list: Array) -> void:
	for c in options.get_children():
		c.queue_free()
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 6)
	options.add_child(flow)
	for o in list:
		var b := MenuKit.button(o[0], o[1], 200)
		if o.size() > 2:
			b.add_theme_color_override("font_color", o[2])
		flow.add_child(b)

func _main_menu() -> void:
	var quests: Array = Quests.quests_for(npc_id)
	var text := str(npc.greeting)
	if _line_i > 0:
		var lines: Array = npc.get("idle_lines", [])
		if not lines.is_empty():
			text = lines[(_line_i - 1) % lines.size()]
	_say(text)
	var opts := []
	for qid in quests:
		var d := Quests.def(qid)
		if Quests.state(qid) == "ready":
			opts.append(["Rendre : %s" % d.name, func(): _turn_in(qid), Color("#9fe08a")])
		else:
			opts.append(["Quête : %s" % d.name, func(): _offer(qid), EternalTheme.GOLD])
	if npc.has("shop"):
		opts.append(["Commercer", func(): open_shop.emit(str(npc.shop)); _close()])
	if not npc.get("idle_lines", []).is_empty():
		opts.append(["Des nouvelles ?", func(): _line_i += 1; _main_menu()])
	opts.append(["Au revoir", func(): _close()])
	_options(opts)

func _offer(qid: String) -> void:
	var d := Quests.def(qid)
	var rw: Dictionary = d.reward
	var bits := []
	for id in rw.get("items", {}):
		bits.append(str(GameData.get_entry(&"items", id).name))
	if int(rw.get("coins", 0)) > 0:
		bits.append("%d pièces" % int(rw.coins))
	if int(rw.get("xp", 0)) > 0:
		bits.append("%d XP" % int(rw.xp))
	_say("%s\n[color=#d5be8c]Récompense : %s[/color]" % [d.summary, ", ".join(bits)])
	_options([["Accepter", func(): _accept(qid), EternalTheme.GOLD], ["Plus tard", func(): _main_menu()]])

func _accept(qid: String) -> void:
	Quests.start(qid)
	Sfx.ui("quest", -4.0)
	if Quests.state(qid) == "ready" and bool(Quests.def(qid).get("auto_complete", false)):
		_turn_in(qid)
		return
	_say("Bien. Revenez me voir quand ce sera fait.")
	_options([["Merci", func(): _main_menu()]])

func _turn_in(qid: String) -> void:
	if Quests.turn_in(qid):
		Sfx.ui("reward", -2.0)
		var d := Quests.def(qid)
		var thanks: String = {"q_registration": "Votre nom est inscrit. Prenez cette épée et ce bouclier : ils ont servi avant vous. Revenez me voir, la guilde a toujours du travail.",
			"q_herbs": "Parfait, elles sont fraîches. Tenez, ces potions vous seront plus utiles qu'à moi.",
			"q_wolves": "La lisière respirera mieux. Cette amulette appartenait à un éclaireur ; elle vous ira bien.",
			"q_explore": "Voilà qui est précis. Gardez cette carte : vous en aurez besoin sous la falaise.",
			"q_crypt": "La couronne du gardien... Le bourg vous doit beaucoup. Le registre portera votre nom en lettres d'or."}.get(qid, "Merci.")
		_say("%s\n[color=#9fe08a]Quête accomplie : %s[/color]" % [thanks, d.name])
	else:
		_say("Il vous manque encore quelque chose... ou votre sac est trop plein.")
	_options([["Continuer", func(): _main_menu()]])

func _close() -> void:
	closed.emit()
	queue_free()

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed):
		_skip_text()

## Portrait du PNJ : son apparence réelle, rendue une fois.
func _render_portrait() -> void:
	var actor := GameData.get_entry(&"actors", str(npc.actor))
	if actor.is_empty():
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(256, 256)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#1a2430")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#c8d4e8")
	e.ambient_light_energy = 0.8
	env.environment = e
	_vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-25, 25, 0)
	key.light_energy = 1.3
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, 200, 0)
	rim.light_color = Color(1.0, 0.85, 0.6)
	rim.light_energy = 1.1
	_vp.add_child(rim)
	var v := CharacterVisual.new()
	_vp.add_child(v)
	v.build(actor.appearance, str(actor.equipment.outfit))
	var ap := AnimationPlayer.new()
	v.add_child(ap)
	ap.root_node = ap.get_path_to(v.rig_root)
	ap.add_animation_library("ual1", load("res://" + str(GameData.get_entry(&"animation_libraries", "ual1").path)))
	ap.play("ual1/Idle_Talking")
	ap.seek(0.8, true)
	var cam := Camera3D.new()
	cam.fov = 24.0
	_vp.add_child(cam)
	var h := 1.55 if str(actor.appearance.get("body", "male")) == "male" else 1.48
	cam.position = Vector3(0.15, h + 0.06, 1.0)
	cam.look_at(Vector3(0, h, 0))
	cam.current = true
	portrait.texture = _vp.get_texture()
