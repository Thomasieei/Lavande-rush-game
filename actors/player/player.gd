class_name Player
extends CharacterMotor
## Joueur local : traduit l'entrée (joystick tactile natif, clavier, manette) en intention
## pour CharacterMotor, possède la caméra, l'interaction et le HUD tactile.
## Persistance : écrit son état dans SaveService juste avant chaque sauvegarde.

@export var persist := true        # faux dans le terrain d'essai : la sauvegarde n'est pas modifiée

var camera_rig: ThirdPersonCamera
var interaction: InteractionComponent
var hud: TouchControls
var _sprint_toggle := false
var fight: PlayerCombat

func _ready() -> void:
	collision_layer = 1 << 1   # couche 2 : personnages
	collision_mask = 1         # monde
	var save: Dictionary = SaveService.data.get("player", {}) if persist else {}
	setup_actor("player_default", save.get("appearance", {}), save.get("equipment", {}))
	setup_combat(&"player")
	var fx := CombatFx.new()
	fx.name = "CombatFx"
	add_child(fx)
	fx.setup(self)
	fight = PlayerCombat.new()
	fight.name = "PlayerCombat"
	add_child(fight)
	fight.setup(self)
	interaction = InteractionComponent.new()
	interaction.name = "Interaction"
	add_child(interaction)
	interaction.setup(self)
	camera_rig = ThirdPersonCamera.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	var steps := FootstepAudio.new()
	steps.name = "Footsteps"
	add_child(steps)
	steps.setup(self)
	hud = TouchControls.new()
	hud.name = "TouchControls"
	add_child(hud)
	hud.bind(self)
	if persist and save.has("position") and save.get("has_spawned", false):
		apply_state(save)
	camera_rig.yaw = facing + PI
	camera_rig.attach(self, [get_rid()])
	EventBus.save_preparing.connect(_write_save)

func _physics_process(delta: float) -> void:
	_read_input()
	super(delta)

func _read_input() -> void:
	var v := Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.MOVE_FORWARD, InputActions.MOVE_BACK)
	intent.move = camera_rig.flat_basis() * Vector3(v.x, 0.0, v.y)
	if v.length() < 0.05 and mode == Mode.GROUND:
		_sprint_toggle = false   # le sprint tactile s'arrête avec le mouvement
	# Tactile : bouton à bascule ; clavier/manette : maintenir.
	intent.sprint = _sprint_toggle or Input.is_action_pressed(InputActions.SPRINT)
	if Input.is_action_just_pressed(InputActions.JUMP):
		intent.jump = true
	if Input.is_action_just_pressed(InputActions.DODGE):
		intent.dodge = true
	if Input.is_action_just_pressed(InputActions.INTERACT):
		interaction.interact()
	if Input.is_action_just_pressed(InputActions.ATTACK):
		fight.attack("light")
	if Input.is_action_just_pressed(InputActions.HEAVY):
		fight.attack("heavy")
	if Input.is_action_just_pressed(InputActions.BLOCK):
		fight.set_block(true)
	elif Input.is_action_just_released(InputActions.BLOCK):
		fight.set_block(false)
	for i in 3:
		if Input.is_action_just_pressed([InputActions.SKILL_1, InputActions.SKILL_2, InputActions.SKILL_3][i]):
			var sk := hud_skill(i)
			if not sk.is_empty():
				fight.use_skill(sk)
	if Input.is_action_just_pressed(InputActions.LOCK_ON):
		fight.toggle_lock()
	if Input.is_action_just_pressed(InputActions.POTION):
		fight.quick_potion()

## Compétence affichée dans l'emplacement i du HUD : les compétences actives débloquées, dans l'ordre.
func hud_skill(i: int) -> String:
	var unlocked := []
	for sk in PlayerCombat.SKILL_SLOTS:
		if RPG.skill_unlocked(sk):
			unlocked.append(sk)
	return unlocked[i] if i < unlocked.size() else ""

func is_sprinting() -> bool:
	return gait == &"sprint"

# Commandes du HUD tactile.
func toggle_sprint() -> void:
	_sprint_toggle = not _sprint_toggle

func request_jump() -> void:
	intent.jump = true

func request_dodge() -> void:
	intent.dodge = true

func request_interact() -> bool:
	return interaction.interact()

func _unhandled_input(event: InputEvent) -> void:
	# Souris (PC) : glisser avec le bouton droit pour tourner, molette pour zoomer.
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_rig.rotate_by(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_rig.zoom_by(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_rig.zoom_by(1.1)

func _write_save() -> void:
	if not persist or not SaveService.has_active_game():
		return
	var p: Dictionary = SaveService.data.player
	p.merge(get_state(), true)
	p.appearance = {"body": visual.body, "hair": visual.hair_id, "facial_hair": visual.facial_id,
		"hair_color": visual.hair_color.to_html(false)}
	p.has_spawned = true
