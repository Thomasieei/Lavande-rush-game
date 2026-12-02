class_name GameMenus
extends CanvasLayer
## Gestionnaire des écrans (inventaire, journal, carte, pause, dialogue, boutique).
## Un seul écran à la fois ; le monde est mis en pause et les commandes tactiles masquées
## pendant qu'un écran est ouvert.

var world_root: Node
var player: Player
var hud: RpgHud
var current: Control

func setup(wr: Node, p: Player, h: RpgHud) -> void:
	world_root = wr
	player = p
	hud = h
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	h.open_inventory.connect(open_inventory)
	h.open_journal.connect(open_journal)
	h.open_menu.connect(open_pause)
	h.open_map.connect(open_map)
	EventBus.dialogue_requested.connect(open_dialogue)

func is_open() -> bool:
	return current != null and is_instance_valid(current)

func _show(c: Control) -> void:
	if is_open():
		current.queue_free()
	current = c
	c.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(c)
	get_tree().paused = true
	player.hud.set_enabled(false)
	hud.set_visible_hud(false)
	Sfx.ui("ui_open", -8.0)

func _closed() -> void:
	current = null
	get_tree().paused = false
	player.hud.set_enabled(true)
	hud.set_visible_hud(true)
	player.fight.refresh_gear()
	Sfx.ui("ui_close", -8.0)

func open_inventory() -> void:
	var s := InventoryScreen.new()
	s.closed.connect(_closed)
	_show(s)
	s.open(player, hud.ident.portrait_tex)

func open_journal() -> void:
	var s := JournalScreen.new()
	s.closed.connect(_closed)
	_show(s)
	s.open()

func open_pause() -> void:
	var s := PauseMenu.new()
	s.closed.connect(_closed)
	s.quit_to_title.connect(func(): get_tree().paused = false; world_root._to_title())
	_show(s)
	s.open()

func open_map() -> void:
	var s := MapScreen.new()
	s.closed.connect(_closed)
	_show(s)
	s.open(world_root, player)

func open_dialogue(npc_id: String) -> void:
	var s := DialogueBox.new()
	s.closed.connect(_closed)
	s.open_shop.connect(func(shop_id): open_shop.call_deferred(shop_id))
	_show(s)
	s.open(npc_id)

func open_shop(shop_id: String) -> void:
	var s := ShopScreen.new()
	s.closed.connect(_closed)
	_show(s)
	s.open(shop_id, player)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.INVENTORY) and not is_open():
		open_inventory()
	elif event.is_action_pressed(InputActions.JOURNAL) and not is_open():
		open_journal()
