class_name Sfx
extends RefCounted
## Sons ponctuels spatialisés (combat, interactions, récompenses). Banque déclarée ici,
## variantes tirées au hasard, petit groupe de lecteurs réutilisés (pas d'allocation en combat).

const BANK := {
	"swing": ["res://assets/audio/sfx/whoosh_1.ogg", "res://assets/audio/sfx/whoosh_2.ogg", "res://assets/audio/sfx/whoosh_3.ogg"],
	"swing_heavy": ["res://assets/audio/sfx/whoosh_heavy.ogg"],
	"hit_flesh": ["res://assets/audio/impacts/Audio/impactPunch_medium_000.ogg", "res://assets/audio/impacts/Audio/impactPunch_medium_001.ogg", "res://assets/audio/impacts/Audio/impactPunch_medium_002.ogg"],
	"hit_heavy": ["res://assets/audio/impacts/Audio/impactPunch_heavy_000.ogg", "res://assets/audio/impacts/Audio/impactPunch_heavy_001.ogg"],
	"hit_metal": ["res://assets/audio/impacts/Audio/impactMetal_medium_000.ogg", "res://assets/audio/impacts/Audio/impactMetal_medium_001.ogg", "res://assets/audio/impacts/Audio/impactMetal_medium_002.ogg"],
	"block": ["res://assets/audio/impacts/Audio/impactPlate_medium_000.ogg", "res://assets/audio/impacts/Audio/impactPlate_medium_001.ogg"],
	"parry": ["res://assets/audio/impacts/Audio/impactBell_heavy_000.ogg", "res://assets/audio/impacts/Audio/impactBell_heavy_001.ogg"],
	"bone": ["res://assets/audio/impacts/Audio/impactWood_medium_000.ogg", "res://assets/audio/impacts/Audio/impactWood_medium_001.ogg"],
	"fire_cast": ["res://assets/audio/sfx/fire_cast.ogg"],
	"fire_hit": ["res://assets/audio/sfx/fire_explode.ogg"],
	"heal": ["res://assets/audio/sfx/heal.ogg"],
	"level_up": ["res://assets/audio/sfx/level_up.ogg"],
	"coins": ["res://assets/audio/rpg/Audio/handleCoins.ogg", "res://assets/audio/rpg/Audio/handleCoins2.ogg"],
	"pickup": ["res://assets/audio/rpg/Audio/handleSmallLeather.ogg", "res://assets/audio/rpg/Audio/handleSmallLeather2.ogg"],
	"equip": ["res://assets/audio/rpg/Audio/drawKnife1.ogg", "res://assets/audio/rpg/Audio/drawKnife2.ogg"],
	"chest": ["res://assets/audio/rpg/Audio/creak1.ogg"],
	"reward": ["res://assets/audio/sfx/reward.ogg"],
	"ui_click": ["res://assets/audio/interface/Audio/click_001.ogg", "res://assets/audio/interface/Audio/click_002.ogg"],
	"ui_open": ["res://assets/audio/interface/Audio/open_001.ogg"],
	"ui_close": ["res://assets/audio/interface/Audio/close_001.ogg"],
	"ui_error": ["res://assets/audio/interface/Audio/error_003.ogg"],
	"quest": ["res://assets/audio/sfx/quest.ogg"],
	"page": ["res://assets/audio/rpg/Audio/bookFlip1.ogg", "res://assets/audio/rpg/Audio/bookFlip2.ogg"],
	"roar": ["res://assets/audio/sfx/boss_roar.ogg"],
	"shockwave": ["res://assets/audio/sfx/shockwave.ogg"],
	"growl": ["res://assets/audio/sfx/growl.ogg"],
	"death_beast": ["res://assets/audio/sfx/whimper.ogg"],
	"door": ["res://assets/audio/rpg/Audio/doorOpen_1.ogg", "res://assets/audio/rpg/Audio/doorOpen_2.ogg"],
	"harvest": ["res://assets/audio/rpg/Audio/cloth1.ogg", "res://assets/audio/rpg/Audio/cloth2.ogg"],
}

static var _cache := {}
static var _pool: Array = []
static var _pool2d: Array = []
static var _rng := RandomNumberGenerator.new()

static func _stream(name: String) -> AudioStream:
	var list: Array = BANK.get(name, [])
	if list.is_empty():
		return null
	var path: String = list[_rng.randi() % list.size()]
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]

## Son 3D à une position (portée ~30 m). volume en dB.
static func at(name: String, pos: Vector3, volume := 0.0, pitch_var := 0.08) -> void:
	var st := _stream(name)
	var tree := Engine.get_main_loop() as SceneTree
	if st == null or tree == null or tree.current_scene == null:
		return
	var p: AudioStreamPlayer3D = null
	for q in _pool:
		if is_instance_valid(q) and not q.playing:
			p = q
			break
	if p == null:
		if _pool.size() >= 14:
			p = _pool[_rng.randi() % _pool.size()]
		else:
			p = AudioStreamPlayer3D.new()
			p.unit_size = 7.0
			p.max_distance = 34.0
			p.max_polyphony = 1
			tree.root.add_child(p)
			_pool.append(p)
	if not is_instance_valid(p):
		_pool.erase(p)
		return
	p.stream = st
	p.global_position = pos
	p.volume_db = volume
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_var, pitch_var)
	p.play()

## Son d'interface (non spatialisé).
static func ui(name: String, volume := -4.0) -> void:
	var st := _stream(name)
	var tree := Engine.get_main_loop() as SceneTree
	if st == null or tree == null:
		return
	var p: AudioStreamPlayer = null
	for q in _pool2d:
		if is_instance_valid(q) and not q.playing:
			p = q
			break
	if p == null:
		p = AudioStreamPlayer.new()
		tree.root.add_child(p)
		_pool2d.append(p)
	p.stream = st
	p.volume_db = volume
	p.play()
