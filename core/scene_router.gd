extends Node
## Changement de scène sans gel : chargement en tâche de fond, fondu, barre de progression.
## Gère aussi le bouton retour Android : la scène courante peut implémenter
## handle_back() -> bool ; sinon l'application sauvegarde puis se ferme.

const FADE_TIME := 0.25

var is_loading := false
var _target := ""
var _layer: CanvasLayer
var _veil: ColorRect
var _bar: ProgressBar

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_veil = ColorRect.new()
	_veil.color = Color("#111820")
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_veil.modulate.a = 0.0
	_veil.visible = false
	_layer.add_child(_veil)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(360, 4)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.position.y -= 72
	_bar.position.x -= 180
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#d5be8c")
	var back := StyleBoxFlat.new()
	back.bg_color = Color("#202a35")
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	_veil.add_child(_bar)
	set_process(false)

func goto(path: String) -> void:
	if is_loading:
		return
	if not ResourceLoader.exists(path, "PackedScene"):
		push_error("SceneRouter: scène introuvable " + path)
		return
	is_loading = true
	_target = path
	EventBus.scene_change_started.emit(path)
	_bar.value = 0.0
	_veil.visible = true
	var tw := create_tween()
	tw.tween_property(_veil, "modulate:a", 1.0, FADE_TIME)
	await tw.finished
	if ResourceLoader.load_threaded_request(path, "PackedScene", true) != OK:
		push_error("SceneRouter: requête de chargement refusée " + path)
		is_loading = false
		_veil.visible = false
		return
	set_process(true)

func _process(_delta: float) -> void:
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(_target, progress)
	if not progress.is_empty():
		_bar.value = float(progress[0]) * 100.0
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			set_process(false)
			_finish(ResourceLoader.load_threaded_get(_target) as PackedScene)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			set_process(false)
			push_error("SceneRouter: échec du chargement " + _target)
			is_loading = false
			_fade_out()

func _finish(packed: PackedScene) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_packed(packed)
	await get_tree().process_frame
	await get_tree().process_frame
	is_loading = false
	EventBus.scene_change_finished.emit(_target)
	_fade_out()

## Fondu au noir sans changer de scène (changement de zone dans un même monde).
func fade_to_black() -> void:
	_bar.value = 0.0
	_veil.visible = true
	var tw := create_tween()
	tw.tween_property(_veil, "modulate:a", 1.0, FADE_TIME)
	await tw.finished

func fade_from_black() -> void:
	var tw := create_tween()
	tw.tween_property(_veil, "modulate:a", 0.0, FADE_TIME)
	await tw.finished
	_veil.visible = false

func _fade_out() -> void:
	var tw := create_tween()
	tw.tween_property(_veil, "modulate:a", 0.0, FADE_TIME)
	tw.tween_callback(func(): _veil.visible = false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not is_loading:
		EventBus.back_requested.emit()
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("handle_back") and scene.handle_back():
			return
		SaveService.autosave()
		get_tree().quit()
