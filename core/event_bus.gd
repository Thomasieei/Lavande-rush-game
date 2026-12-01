extends Node
## Bus d'événements global. Les systèmes émettent, l'interface écoute.
## Aucun état ici : uniquement des signaux, pour garder les modules découplés.

@warning_ignore_start("unused_signal")
signal data_loaded(report: Dictionary)
signal quality_changed(tier: StringName)
signal game_started(slot: int, is_new: bool)
signal save_preparing  # juste avant l'écriture : chaque système recopie son état dans SaveService.data
signal save_completed(slot: int, ok: bool)
signal save_failed(slot: int, reason: String)
signal scene_change_started(path: String)
signal scene_change_finished(path: String)
signal back_requested
@warning_ignore_restore("unused_signal")
