extends Node
## Mesures réelles (aucune valeur estimée) : FPS, temps de frame CPU, appels de dessin,
## primitives, mémoire. Échantillon chaque seconde ; affichage optionnel (Options) ;
## journal CSV optionnel dans user://perf_log.csv pour les sessions de test Android.

const SAMPLE_SECONDS := 1.0

var last_sample: Dictionary = {}
var logging := false
var _acc := 0.0
var _worst_frame_ms := 0.0
var _label: Label
var _layer: CanvasLayer
var _log: FileAccess

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 99
	add_child(_layer)
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color("#e9edf0"))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_label)
	set_overlay(Settings.show_perf_overlay)

func set_overlay(enabled: bool) -> void:
	_layer.visible = enabled

func start_log() -> void:
	_log = FileAccess.open("user://perf_log.csv", FileAccess.WRITE)
	if _log != null:
		_log.store_line("t_ms,fps,worst_frame_ms,draw_calls,primitives,objects,static_mem_mb,video_mem_mb,scene")
		logging = true

func stop_log() -> void:
	logging = false
	_log = null

func _process(delta: float) -> void:
	_worst_frame_ms = maxf(_worst_frame_ms, delta * 1000.0)
	_acc += delta
	if _acc < SAMPLE_SECONDS:
		return
	_acc = 0.0
	var scene := get_tree().current_scene
	last_sample = {
		"fps": Performance.get_monitor(Performance.TIME_FPS),
		"worst_frame_ms": _worst_frame_ms,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"scene": scene.scene_file_path.get_file() if scene else "",
	}
	_worst_frame_ms = 0.0
	if _layer.visible:
		var s := last_sample
		_label.text = "%d FPS  pire %.1f ms  CPU %.1f ms\n%d draw calls  %dk tri  %d obj\nRAM %.0f Mo  VRAM %.0f Mo  %s  %s" % [
			s.fps, s.worst_frame_ms, s.process_ms, s.draw_calls, int(s.primitives / 1000.0), s.objects,
			s.static_mem_mb, s.video_mem_mb, Settings.quality, RenderingServer.get_current_rendering_method()]
	if logging and _log != null:
		var s := last_sample
		_log.store_line("%d,%.1f,%.2f,%d,%d,%d,%.1f,%.1f,%s" % [Time.get_ticks_msec(), s.fps, s.worst_frame_ms,
			s.draw_calls, s.primitives, s.objects, s.static_mem_mb, s.video_mem_mb, s.scene])
		_log.flush()
