extends Node
## Réglages joueur (user://settings.cfg) et paliers de qualité graphique Android.
## Les paliers sont des points de départ : leur coût réel doit être mesuré sur appareil.

const PATH := "user://settings.cfg"
const TIERS: Array[StringName] = [&"low", &"medium", &"high"]

## Valeurs par palier. max_fps 30 privilégie une cadence stable plutôt qu'un 60 irrégulier.
const TIER_VALUES := {
	&"low": {"render_scale": 0.7, "msaa": Viewport.MSAA_DISABLED, "shadow_atlas": 1024,
		"lod_threshold": 2.0, "max_fps": 30, "shadows": false},
	&"medium": {"render_scale": 0.85, "msaa": Viewport.MSAA_DISABLED, "shadow_atlas": 2048,
		"lod_threshold": 1.5, "max_fps": 30, "shadows": true},
	&"high": {"render_scale": 1.0, "msaa": Viewport.MSAA_2X, "shadow_atlas": 2048,
		"lod_threshold": 1.0, "max_fps": 60, "shadows": true},
}

var quality: StringName = &"medium"
var show_perf_overlay := false
var master_volume := 1.0
var music_volume := 0.8
var sfx_volume := 1.0
var camera_sensitivity := 1.0

func _ready() -> void:
	InputActions.ensure()
	quality = _default_tier()
	load_settings()
	apply()

func _default_tier() -> StringName:
	return &"medium" if OS.has_feature("mobile") else &"high"

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	var q := StringName(str(cfg.get_value("graphics", "quality", quality)))
	quality = q if q in TIERS else _default_tier()
	show_perf_overlay = bool(cfg.get_value("graphics", "show_perf_overlay", false))
	master_volume = clampf(float(cfg.get_value("audio", "master", 1.0)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", 1.0)), 0.0, 1.0)
	camera_sensitivity = clampf(float(cfg.get_value("controls", "camera_sensitivity", 1.0)), 0.2, 3.0)

func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", String(quality))
	cfg.set_value("graphics", "show_perf_overlay", show_perf_overlay)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("controls", "camera_sensitivity", camera_sensitivity)
	return cfg.save(PATH)

func set_quality(tier: StringName) -> void:
	if tier not in TIERS:
		push_warning("Palier de qualité inconnu : %s" % tier)
		return
	quality = tier
	apply()
	save_settings()
	EventBus.quality_changed.emit(tier)

func cycle_quality() -> StringName:
	set_quality(TIERS[(TIERS.find(quality) + 1) % TIERS.size()])
	return quality

func tier_values() -> Dictionary:
	return TIER_VALUES[quality]

## Applique le palier courant au viewport racine. Les scènes 3D lisent tier_values()
## pour les options qui dépendent d'elles (ombres de la lumière principale, etc.).
func apply() -> void:
	var v: Dictionary = TIER_VALUES[quality]
	var root := get_tree().root
	# FSR 1 n'existe pas en mode Compatibilité (repli OpenGL des appareils sans Vulkan).
	var fsr_ok := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr_ok and v.render_scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = v.render_scale
	root.msaa_3d = v.msaa
	root.mesh_lod_threshold = v.lod_threshold
	Engine.max_fps = v.max_fps
	RenderingServer.directional_shadow_atlas_set_size(v.shadow_atlas, true)
	_apply_volume(&"Master", master_volume)

func _apply_volume(bus_name: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
