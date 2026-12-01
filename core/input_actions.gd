class_name InputActions
extends RefCounted
## Actions d'entrée du jeu, déclarées en un seul endroit (clavier/manette pour PC,
## le joystick tactile natif de Godot écrit dans les mêmes actions move_*).

const MOVE_LEFT := &"move_left"
const MOVE_RIGHT := &"move_right"
const MOVE_FORWARD := &"move_forward"
const MOVE_BACK := &"move_back"
const JUMP := &"jump"
const SPRINT := &"sprint"
const DODGE := &"dodge"
const INTERACT := &"interact"

static func ensure() -> void:
	_add(MOVE_LEFT, [KEY_A, KEY_Q, KEY_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_add(MOVE_RIGHT, [KEY_D, KEY_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_add(MOVE_FORWARD, [KEY_W, KEY_Z, KEY_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add(MOVE_BACK, [KEY_S, KEY_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_add(JUMP, [KEY_SPACE], [], [JOY_BUTTON_A])
	_add(SPRINT, [KEY_SHIFT], [], [JOY_BUTTON_LEFT_STICK])
	_add(DODGE, [KEY_CTRL, KEY_C], [], [JOY_BUTTON_B])
	_add(INTERACT, [KEY_E, KEY_F], [], [JOY_BUTTON_X])

static func _add(action: StringName, keys: Array, axes: Array, buttons: Array = []) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.15)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for a in axes:
		var j := InputEventJoypadMotion.new()
		j.axis = a[0]
		j.axis_value = a[1]
		InputMap.action_add_event(action, j)
	for b in buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = b
		InputMap.action_add_event(action, jb)
