extends SceneTree
## Parcours d'entrée réel, en temps réel (lancer SANS --fixed-fps, le chargement en tâche de
## fond a besoin de vrai temps) et sans préchargement : boot -> titre -> Nouvelle partie ->
## emplacement -> monde ; retour au titre -> Continuer -> monde ; doubles appuis ; échec simulé
## puis nouvel essai. Aucun accès direct au monde.
## Usage : godot --headless --path . --script tools/test_title_flow.gd

const SLOT := 2
var failures: PackedStringArray = []
var checks := 0
var router
var saves

func _initialize() -> void:
	call_deferred("_run")

func _ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures.append(label)
		printerr("FAIL: ", label)
	else:
		print("  ok  ", label)

## Attend une scène qui possède la méthode donnée (temps réel, 20 s maximum).
func _wait_scene(method: String) -> int:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		await process_frame
		if current_scene != null and current_scene.has_method(method) and not router.is_loading:
			return Time.get_ticks_msec() - t0
	return -1

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	router = root.get_node("SceneRouter")
	saves = root.get_node("SaveService")
	saves.save_dir = "user://test_title_saves/"
	for s in 3:
		saves.delete_slot(s)
	# Boot -> titre (scène principale du projet).
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	var ms := await _wait_scene("_open_slots")
	_ok(ms >= 0, "boot -> écran titre (%d ms)" % ms)
	var title = current_scene
	_ok(not title.continue_button.visible, "titre sans sauvegarde : pas de « Continuer »")
	# Nouvelle partie, emplacement 3, avec double appui.
	title._open_slots()
	await _frames(2)
	title._slot_buttons[SLOT].pressed.emit()
	title._slot_buttons[SLOT].pressed.emit()
	title._slot_buttons[0].pressed.emit()
	ms = await _wait_scene("spawn_point")
	_ok(ms >= 0, "Nouvelle partie -> monde chargé en tâche de fond (%d ms)" % ms)
	_ok(saves.active_slot == SLOT and not saves.slot_exists(0), "doubles appuis ignorés : une seule partie créée (emplacement %d)" % (saves.active_slot + 1))
	await _frames(20)
	var w = current_scene
	_ok(w.player != null and w.zone_id == "overworld", "joueur présent au bourg")
	# Retour au titre puis Continuer.
	w._to_title()
	ms = await _wait_scene("_open_slots")
	_ok(ms >= 0 and not saves.has_active_game(), "retour au titre (%d ms), partie sauvegardée et fermée" % ms)
	title = current_scene
	_ok(title.continue_button.visible and saves.slot_exists(SLOT), "« Continuer » proposé")
	title.continue_button.pressed.emit()
	title.continue_button.pressed.emit()
	ms = await _wait_scene("spawn_point")
	_ok(ms >= 0 and saves.active_slot == SLOT, "Continuer -> monde (%d ms)" % ms)
	await _frames(10)
	# Échec simulé : état remis à zéro, message visible, nouvel essai réussi.
	current_scene._to_title()
	await _wait_scene("_open_slots")
	title = current_scene
	router.is_loading = true
	router._target = "res://scenes/world/world_root.tscn"
	router._fail("échec simulé")
	await _frames(2)
	_ok(not router.is_loading and title.continue_button.text.begins_with("Chargement impossible"), "échec : message visible, chargeur réinitialisé")
	title.continue_button.pressed.emit()
	ms = await _wait_scene("spawn_point")
	_ok(ms >= 0, "nouvel essai après échec réussi (%d ms)" % ms)
	saves.close_game()
	for s in 3:
		saves.delete_slot(s)
	print("TITLE FLOW TESTS %d/%d" % [checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)
