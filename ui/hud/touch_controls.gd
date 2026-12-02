class_name TouchControls
extends CanvasLayer
## Commandes tactiles paysage du joueur (pouce gauche : déplacement ; pouce droit : combat).
## - Moitié gauche : joystick flottant natif (VirtualJoystick) écrivant dans les actions move_*.
## - Moitié droite : glisser = caméra, pincer = zoom.
## - Grappe de combat autour du gros bouton d'attaque : attaque lourde, garde (maintenir),
##   esquive, saut ; arc de 4 compétences illustrées avec recharge ; verrouillage ; potion.
## - Bouton d'interaction contextuel (parler, cueillir, ouvrir) avec son libellé.
## Chaque doigt est suivi par son index : joystick, caméra et boutons s'utilisent ensemble.

const JOYSTICK_ZONE := 0.42
const ATTACK_CENTER := Vector2(-132, -130)

var player: Player
var root: Control
var joystick: VirtualJoystick
var btn_attack: TouchButton
var btn_heavy: TouchButton
var btn_block: TouchButton
var btn_dodge: TouchButton
var btn_jump: TouchButton
var btn_sprint: TouchButton
var btn_lock: TouchButton
var btn_potion: TouchButton
var btn_interact: TouchButton
var skill_buttons: Array[TouchButton] = []
var prompt: Label
var buttons: Array[TouchButton] = []
var enabled := true
var _finger_button: Dictionary = {}
var _camera_fingers: Dictionary = {}
var _skill_paths := {}
var painter: ButtonPainter

func bind(p: Player) -> void:
	player = p
	layer = 10
	root = Control.new()
	root.theme = EternalTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_joystick()
	# Peintre unique de tous les boutons (au-dessus d'eux dans l'ordre de dessin).
	painter = ButtonPainter.new()
	painter.name = "ButtonPainter"
	btn_attack = _button("res://ui/icons/attack.svg", 62.0, ATTACK_CENTER)
	btn_heavy = _button("res://ui/icons/heavy.svg", 38.0, Vector2(-268, -128))
	btn_block = _button("res://ui/icons/block.svg", 40.0, Vector2(-222, -236))
	btn_dodge = _button("res://ui/icons/dodge.svg", 42.0, Vector2(-112, -268))
	btn_jump = _button("res://ui/icons/jump.svg", 32.0, Vector2(-262, -38))
	btn_sprint = _button("res://ui/icons/sprint.svg", 30.0, Vector2(-44, -336))
	btn_lock = _button("res://ui/icons/lock.svg", 30.0, Vector2(-44, -236))
	btn_potion = _button("res://assets/ui/eternal_items/prop_potion_1.png", 32.0, Vector2(-372, -40))
	btn_interact = _button("res://ui/icons/interact.svg", 46.0, Vector2(-492, -318))
	btn_block.held = true
	# Arc de compétences au-dessus de la grappe.
	for i in 4:
		var c := ATTACK_CENTER + Vector2(-cos(deg_to_rad(i * 25.0)), -sin(deg_to_rad(i * 25.0))) * 250.0
		var b := _button("", 34.0, c)
		b.visible = false
		skill_buttons.append(b)
	btn_attack.pressed.connect(func(): player.fight.attack("light"))
	btn_heavy.pressed.connect(func(): player.fight.attack("heavy"))
	btn_block.pressed.connect(func(): player.fight.set_block(true))
	btn_block.released.connect(func(): player.fight.set_block(false))
	btn_dodge.pressed.connect(player.request_dodge)
	btn_jump.pressed.connect(player.request_jump)
	btn_sprint.pressed.connect(player.toggle_sprint)
	btn_lock.pressed.connect(func(): player.fight.toggle_lock())
	btn_potion.pressed.connect(func(): player.fight.quick_potion())
	btn_interact.pressed.connect(func(): player.request_interact())
	for i in 4:
		skill_buttons[i].pressed.connect(func(): _use_skill(i))
	btn_interact.visible = false
	painter.buttons = buttons
	root.add_child(painter)
	prompt = Label.new()
	prompt.add_theme_font_size_override("font_size", 19)
	prompt.add_theme_color_override("font_color", EternalTheme.LIGHT)
	prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	prompt.add_theme_constant_override("outline_size", 6)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	prompt.offset_left = -820
	prompt.offset_right = -548
	prompt.offset_top = -336
	prompt.offset_bottom = -300
	prompt.visible = false
	root.add_child(prompt)
	player.interaction.focus_changed.connect(_on_focus)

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
	root.add_child(joystick)

func _button(icon: String, r: float, center_from_bottom_right: Vector2) -> TouchButton:
	var b := TouchButton.new(icon, r)
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = center_from_bottom_right.x - r
	b.offset_top = center_from_bottom_right.y - r
	b.offset_right = center_from_bottom_right.x + r
	b.offset_bottom = center_from_bottom_right.y + r
	root.add_child(b)
	buttons.append(b)
	return b

func _use_skill(i: int) -> void:
	var sk := player.hud_skill(i)
	if not sk.is_empty() and not player.fight.use_skill(sk):
		Sfx.ui("ui_error", -10.0)

func _on_focus(target: Interactable) -> void:
	btn_interact.visible = target != null
	prompt.visible = target != null
	if target:
		prompt.text = target.prompt

func set_enabled(on: bool) -> void:
	enabled = on
	root.visible = on
	if not on:
		for b in _finger_button.values():
			b.release()
		_finger_button.clear()
		_camera_fingers.clear()

func _process(_delta: float) -> void:
	if player == null or not root.visible:
		return
	if btn_interact.visible and player.interaction.focus:
		prompt.text = player.interaction.focus.prompt
	btn_sprint.active = player.is_sprinting() or player._sprint_toggle
	btn_sprint.dimmed = player.sprint_locked
	btn_sprint.fill = player.stats.ratio(&"stamina")
	btn_dodge.dimmed = not player.stats.can_spend(&"stamina", player.stats.value("dodge_cost") * player.dodge_cost_mult)
	btn_block.active = player.mode == CharacterMotor.Mode.BLOCK
	btn_lock.active = player.fight.locked != null
	var counter := player.combat.clock_counter_open()
	btn_attack.ring_color = Color(0.6, 0.85, 1.0, 0.9) if counter else Color(0, 0, 0, 0)
	var pots := RPG.count("prop_potion_1")
	btn_potion.badge = str(pots)
	btn_potion.dimmed = pots <= 0
	for i in 4:
		var b := skill_buttons[i]
		var sk := player.hud_skill(i)
		b.visible = not sk.is_empty()
		if sk.is_empty():
			continue
		if _skill_paths.get(i, "") != sk:
			_skill_paths[i] = sk
			b.set_icon_path("res://" + str(GameData.get_entry(&"skills", sk).icon))
		var cd := GameData.get_entry(&"skills", sk)
		b.cooldown = player.fight.cooldown_left(sk) / maxf(float(cd.get("cooldown", 1.0)), 0.01)
		b.dimmed = not player.fight.skill_ready(sk) and b.cooldown <= 0.0

## Routage multi-doigts : boutons et caméra ; les doigts du joystick sont laissés à celui-ci.
func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			for b in buttons:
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
