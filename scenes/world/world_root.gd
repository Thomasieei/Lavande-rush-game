extends Node3D
## Racine du monde : charge la zone de la région (extérieur, donjon...) indiquée par la
## sauvegarde, place le joueur (position sauvegardée ou point d'apparition), gère les
## changements de zone en fondu sans recharger le joueur ni le HUD, la réapparition en cas
## de chute hors du monde, et le HUD minimal (sauvegarder, menu).

const TITLE_SCENE := "res://scenes/menu/title_screen.tscn"
const FALL_LIMIT := -40.0

@onready var sun: DirectionalLight3D = $Sun
var region: Dictionary = {}
var zone_id := ""
var zone: Node3D
var player: Player
var _switching := false
var _last_safe := Vector3.ZERO
var _safe_timer := 0.0
var _music: AudioStreamPlayer
var director: EncounterDirector
var population: WorldPopulation
var ambience: AmbienceDirector

func _ready() -> void:
	if not SaveService.has_active_game():
		SaveService.new_game(0)  # lancement direct de la scène depuis l'éditeur
	RPG.bind_save()
	var p: Dictionary = SaveService.data.player
	region = GameData.get_entry(&"regions", str(p.region_id))
	_apply_quality(Settings.quality)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	var wanted := str(p.get("zone_id", ""))
	if not region.get("zones", {}).has(wanted):
		wanted = str(region.get("default_zone", "overworld"))
	_load_zone(wanted)
	if p.get("has_spawned", false) and str(p.get("zone_id", "")) == wanted:
		pass  # Player._ready a déjà restauré position et orientation
	else:
		_spawn_at(str(region.get("default_spawn", "player_start")))
	_last_safe = player.global_position
	EventBus.quality_changed.connect(_apply_quality)
	EventBus.save_completed.connect(_on_saved)
	EventBus.save_failed.connect(func(_s, reason): if rpg_hud: rpg_hud.notify("Échec de la sauvegarde : " + reason, "warning"))
	EventBus.save_preparing.connect(func(): SaveService.data.player.zone_id = zone_id)
	EventBus.player_respawned.connect(_on_player_respawned)
	_build_hud()

func _apply_quality(_tier: StringName) -> void:
	sun.shadow_enabled = bool(Settings.tier_values().shadows)
	if zone and zone.has_method("apply_quality"):
		zone.apply_quality(Settings.tier_values())

# --- Zones -------------------------------------------------------------------------

func _load_zone(id: String) -> void:
	if zone:
		zone.queue_free()
		zone = null
	zone_id = id
	var info: Dictionary = region.zones[id]
	zone = (load("res://" + str(info.scene)) as PackedScene).instantiate() as Node3D
	add_child(zone)
	move_child(zone, 0)
	_canonical_points(zone)
	_populate.call_deferred(id)
	# Lumière et ciel : les zones intérieures (donjon) fournissent leur propre éclairage.
	var interior := zone.has_meta("interior") and bool(zone.get_meta("interior"))
	sun.visible = not interior
	_character_fill(interior)
	$WorldEnvironment.environment = load("res://world/environment/dungeon_environment.tres") if interior and ResourceLoader.exists("res://world/environment/dungeon_environment.tres") else load("res://world/environment/default_environment.tres")
	for portal in zone.find_children("*", "Area3D", true, false):
		if portal.has_signal("travel_requested"):
			portal.travel_requested.connect(request_zone)
	if rpg_hud:
		rpg_hud.show_zone(_zone_title())
	_play_music(str(info.get("music", "")))

## Lumière d'appoint des personnages : directionnelle sans ombre, venant de la caméra,
## n'éclairant que la couche des personnages (visages et tenues lisibles à contre-jour et en
## intérieur) ; aucun coût sur le décor.
var _fill: DirectionalLight3D

func _character_fill(interior: bool) -> void:
	if _fill == null:
		_fill = DirectionalLight3D.new()
		_fill.name = "CharacterFill"
		_fill.shadow_enabled = false
		_fill.light_cull_mask = CharacterVisual.CHARACTER_LAYER
		add_child(_fill)
	_fill.light_color = Color(1.0, 0.86, 0.7) if interior else Color(0.85, 0.9, 1.0)
	_fill.light_energy = 0.55 if interior else 0.4

func _process(_delta: float) -> void:
	if _fill and player and player.camera_rig:
		var cam: Camera3D = player.camera_rig.camera
		# Légèrement au-dessus et sur le côté de la caméra.
		_fill.global_transform = Transform3D(cam.global_transform.basis * Basis(Vector3.UP, 0.35) * Basis(Vector3.RIGHT, -0.35), cam.global_position)

## Créatures, habitants, cueillette, coffre et sons d'ambiance de la zone.
func _populate(id: String) -> void:
	for n in [director, population, ambience]:
		if is_instance_valid(n):
			n.queue_free()
	director = EncounterDirector.new()
	director.name = "Encounters"
	add_child(director)
	director.setup(self, zone, id)
	population = WorldPopulation.new()
	population.name = "Population"
	add_child(population)
	population.setup(self, id)
	ambience = AmbienceDirector.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.setup(self, zone, id)

## Réapparition après une défaite : point sûr de la zone (entrée de la crypte, place du bourg).
func _on_player_respawned() -> void:
	var sp := "entrance" if zone_id == "dungeon" else "player_start"
	_spawn_at(sp)
	_last_safe = player.global_position

## Points des bâtiments : les prefabs portent des IDs locaux (« entrance »...) ; dans la zone,
## ils deviennent « <région>:<lot>:<point> », IDs stables tirés du plan validé.
func _canonical_points(z: Node) -> void:
	for lot in z.find_children("*", "Node3D", true, false):
		if not lot.has_meta("lot_id"):
			continue
		for m in lot.find_children("*", "Marker3D", true, false):
			if m.has_meta("activity_id"):
				var local := str(m.get_meta("activity_id")).split(":")[-1].split(".")[-1]
				m.set_meta("activity_id", "%s:%s:%s" % [region.get("id", ""), lot.get_meta("lot_id"), local])

## Musique de zone (boucle). Fondu d'entrée court ; le fondu au noir couvre la coupure.
func _play_music(key: String) -> void:
	if _music == null:
		_music = AudioStreamPlayer.new()
		_music.name = "Music"
		add_child(_music)
	var path := "res://assets/audio/music/%s.mp3" % key
	if key.is_empty() or not ResourceLoader.exists(path):
		_music.stop()
		return
	var st := load(path) as AudioStreamMP3
	if _music.stream == st and _music.playing:
		return
	st.loop = true
	_music.stream = st
	_music.volume_db = -40.0
	_music.play()
	create_tween().tween_property(_music, "volume_db", -10.0, 1.6)

func spawn_point(spawn_id: String) -> Marker3D:
	for m in zone.find_children("*", "Marker3D", true, false):
		if m.name == spawn_id or str(m.get_meta("activity_id", "")).ends_with(":" + spawn_id):
			return m
	return null

func _spawn_at(spawn_id: String) -> void:
	var m := spawn_point(spawn_id)
	var pos := m.global_position if m else Vector3(0, 2, 0)
	player.global_position = pos + Vector3.UP * 0.1
	player.facing = m.global_rotation.y if m else 0.0
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.yaw = player.facing + PI
	player.camera_rig.attach(player, [player.get_rid()])

## Changement de zone en fondu (pas de changement de scène : joueur, HUD et état conservés).
func request_zone(target_zone: String, spawn_id: String) -> void:
	if _switching or not region.zones.has(target_zone):
		return
	_switching = true
	await SceneRouter.fade_to_black()
	_load_zone(target_zone)
	await get_tree().physics_frame
	_spawn_at(spawn_id)
	_last_safe = player.global_position
	SaveService.save_current()
	await SceneRouter.fade_from_black()
	_switching = false

func _physics_process(delta: float) -> void:
	if player == null or _switching:
		return
	# Réapparition sûre : mémorise une position au sol toutes les 2 s ; chute hors du monde -> retour.
	_safe_timer += delta
	if player.is_on_floor() and _safe_timer > 2.0:
		_safe_timer = 0.0
		_last_safe = player.global_position
	if player.global_position.y < FALL_LIMIT:
		player.global_position = _last_safe + Vector3.UP * 0.5
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()

func _zone_title() -> String:
	return "%s · %s" % [region.get("name", ""), {"overworld": "le bourg et ses environs", "dungeon": "la crypte"}.get(zone_id, zone_id)]

# --- HUD ---------------------------------------------------------------------------

var rpg_hud: RpgHud
var menus: GameMenus

func _build_hud() -> void:
	rpg_hud = RpgHud.new()
	rpg_hud.name = "RpgHud"
	add_child(rpg_hud)
	rpg_hud.setup(self, player)
	menus = GameMenus.new()
	menus.name = "Menus"
	add_child(menus)
	menus.setup(self, player, rpg_hud)
	rpg_hud.show_zone(_zone_title())
	EventBus.player_died.connect(func(): rpg_hud.notify("Vous êtes à terre...", "warning"))

func _on_save_pressed() -> void:
	SaveService.save_current()

func _on_saved(slot: int, _ok: bool) -> void:
	if rpg_hud:
		rpg_hud.notify("Partie sauvegardée", "info")

func _to_title() -> void:
	SaveService.save_current()
	SaveService.close_game()
	SceneRouter.goto(TITLE_SCENE)

func handle_back() -> bool:
	# Retour Android : ferme l'écran ouvert, sinon ouvre la pause (jamais de sortie brutale).
	if menus and menus.is_open():
		menus.current.queue_free()
		menus._closed()
	elif menus:
		menus.open_pause()
	return true
