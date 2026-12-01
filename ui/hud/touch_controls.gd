class_name TouchControls
extends CanvasLayer
## Interface tactile paysage du joueur.
## - Moitié gauche : joystick flottant natif Godot 4.7 (VirtualJoystick, mode dynamique),
##   qui écrit dans les actions move_* (même chemin que clavier et manette).
## - Moitié droite : glisser un doigt pour tourner la caméra, pincer à deux doigts pour zoomer.
## - Boutons : saut, esquive, sprint (bascule + jauge d'endurance), interaction (contextuelle).
## Chaque doigt est suivi par son index : déplacement, caméra et boutons fonctionnent ensemble.
## Mise en page ancrée sur les coins ; l'étirement canvas_items s'adapte aux résolutions.

const JOYSTICK_ZONE := 0.42      # part gauche de l'écran réservée au joystick

var player: Player
var root: Control
var joystick: VirtualJoystick
var btn_jump: TouchButton
var btn_dodge: TouchButton
var btn_sprint: TouchButton
var btn_interact: TouchButton
var prompt: Label
var bars: Dictionary = {}        # stat -> {"fill": ColorRect, "back": Panel}
var _finger_button: Dictionary = {}   # index -> TouchButton
var _camera_fingers: Dictionary = {}  # index -> dernière position

func bind(p: Player) -> void:
	player = p
	layer = 10
	root = Control.new()
	root.theme = EternalTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_joystick()
	btn_jump = _button("res://ui/icons/jump.svg", 60.0, Vector2(-150, -150))
	btn_dodge = _button("res://ui/icons/dodge.svg", 44.0, Vector2(-290, -112))
	btn_sprint = _button("res://ui/icons/sprint.svg", 44.0, Vector2(-118, -300))
	btn_interact = _button("res://ui/icons/interact.svg", 48.0, Vector2(-262, -262))
	btn_jump.pressed.connect(player.request_jump)
	btn_dodge.pressed.connect(player.request_dodge)
	btn_sprint.pressed.connect(player.toggle_sprint)
	btn_interact.pressed.connect(func(): player.request_interact())
	btn_interact.visible = false
	prompt = Label.new()
	prompt.add_theme_font_size_override("font_size", 18)
	prompt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	prompt.add_theme_constant_override("shadow_offset_y", 2)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	prompt.offset_left = -560
	prompt.offset_right = -318
	prompt.offset_top = -292
	prompt.offset_bottom = -262
	prompt.visible = false
	root.add_child(prompt)
	_build_bars()
	player.interaction.focus_changed.connect(_on_focus)
	player.stats.resource_changed.connect(_on_resource)
	for r in StatsComponent.RESOURCES:
		_on_resource(r, player.stats.current[r], player.stats.max_of(r))

func _build_joystick() -> void:
	joystick = VirtualJoystick.new()
	joystick.name = "Joystick"
	joystick.joystick_mode = VirtualJoystick.JOYSTICK_DYNAMIC
	joystick.visibility_mode = VirtualJoystick.VISIBILITY_ALWAYS
	joystick.joystick_size = 190.0
	joystick.tip_size = 84.0
	joystick.deadzone_ratio = 0.12
	joystick.clampzone_ratio = 1.0
	joystick.action_left = InputActions.MOVE_LEFT
	joystick.action_right = InputActions.MOVE_RIGHT
	joystick.action_up = InputActions.MOVE_FORWARD
	joystick.action_down = InputActions.MOVE_BACK
	joystick.anchor_left = 0.0
	joystick.anchor_right = JOYSTICK_ZONE
	joystick.anchor_top = 0.3
	joystick.anchor_bottom = 1.0
	joystick.offset_left = 0
	joystick.offset_right = 0
	joystick.offset_top = 0
	joystick.offset_bottom = 0
	root.add_child(joystick)

func _button(icon: String, r: float, center_from_bottom_right: Vector2) -> TouchButton:
	var b := TouchButton.new(icon, r)
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = center_from_bottom_right.x - r
	b.offset_top = center_from_bottom_right.y - r
	b.offset_right = center_from_bottom_right.x + r
	b.offset_bottom = center_from_bottom_right.y + r
	root.add_child(b)
	return b

func _build_bars() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(28, 104)
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	var colors := {&"health": Color("#b84751"), &"stamina": Color("#d5b25e"), &"mana": Color("#4b8ac6")}
	for stat in StatsComponent.RESOURCES:
		var back := Panel.new()
		back.custom_minimum_size = Vector2(250 if stat == &"health" else 210, 12 if stat == &"health" else 9)
		back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN  # le conteneur ne doit pas l'élargir
		back.add_theme_stylebox_override("panel", EternalTheme.style(Color(0.03, 0.05, 0.07, 0.7), Color(EternalTheme.LINE, 0.9), 4))
		var fill := ColorRect.new()
		fill.color = colors[stat]
		fill.position = Vector2(2, 2)
		fill.size = back.custom_minimum_size - Vector2(4, 4)
		back.add_child(fill)
		box.add_child(back)
		bars[stat] = {"fill": fill, "back": back}

func _on_resource(stat: StringName, value: float, max_value: float) -> void:
	if not bars.has(stat):
		return
	var b: Dictionary = bars[stat]
	var w: float = (b.back.custom_minimum_size.x - 4.0) * clampf(value / max_value, 0.0, 1.0)
	b.fill.size.x = w

func _on_focus(target: Interactable) -> void:
	btn_interact.visible = target != null
	prompt.visible = target != null
	if target:
		prompt.text = target.prompt

func _process(_delta: float) -> void:
	if player == null:
		return
	btn_sprint.active = player.is_sprinting() or player._sprint_toggle
	btn_sprint.dimmed = player.sprint_locked
	btn_sprint.fill = player.stats.ratio(&"stamina")
	btn_dodge.dimmed = not player.stats.can_spend(&"stamina", player.stats.value("dodge_cost"))
	var fill: ColorRect = bars[&"stamina"].fill
	fill.color = Color("#a8463c") if player.sprint_locked else Color("#d5b25e")

## Routage multi-doigts : boutons et caméra ; les doigts du joystick sont laissés à celui-ci.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			for b in [btn_jump, btn_dodge, btn_sprint, btn_interact]:
				if b.visible and b.contains(event.position):
					_finger_button[event.index] = b
					b.press()
					get_viewport().set_input_as_handled()
					return
			var vw := root.get_viewport_rect().size.x
			if event.position.x > vw * JOYSTICK_ZONE:
				_camera_fingers[event.index] = event.position
				get_viewport().set_input_as_handled()
		else:
			if _finger_button.has(event.index):
				_finger_button[event.index].release()
				_finger_button.erase(event.index)
				get_viewport().set_input_as_handled()
			elif _camera_fingers.erase(event.index):
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _camera_fingers.has(event.index):
		if _camera_fingers.size() >= 2:
			var others := _camera_fingers.keys().filter(func(k): return k != event.index)
			var other: Vector2 = _camera_fingers[others[0]]
			var before: float = other.distance_to(_camera_fingers[event.index])
			var after: float = other.distance_to(event.position)
			if before > 10.0 and after > 10.0:
				player.camera_rig.zoom_by(before / after)
		else:
			player.camera_rig.rotate_by(event.position - _camera_fingers[event.index])
		_camera_fingers[event.index] = event.position
		get_viewport().set_input_as_handled()
