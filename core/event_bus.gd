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

# --- RPG (étape 4) : événements de jeu, sans logique ---------------------------------
signal combat_hit(attacker: Node, target: Node, damage: float, result: String, crit: bool)
signal actor_killed(victim: Node, killer: Node, creature_id: String)
signal xp_changed(xp: int, level: int, to_next: int)
signal level_up(level: int)
signal inventory_changed(item_id: String, count: int)
signal coins_changed(coins: int)
signal equipment_changed(slot: String, item_id: String)
signal reward_granted(reward_id: String, summary: Dictionary)
signal quest_changed(quest_id: String)
signal objective_event(kind: String, target: String, amount: int)
signal notify(text: String, kind: String)
signal dialogue_requested(npc_id: String)
signal player_died
signal player_respawned
signal boss_state(boss_id: String, state: String)

