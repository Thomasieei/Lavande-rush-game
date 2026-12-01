extends Node
## Quêtes (data/quests.json) : états locked → available → active → ready → done.
## La progression écoute les événements de jeu (EventBus.objective_event, actor_killed) ;
## la remise passe par RPG.grant_reward (attribution unique, tout ou rien).
## État persistant dans SaveService.data.rpg.quests : {id: {state, progress: {obj: n}}}.

func _ready() -> void:
	EventBus.objective_event.connect(_on_objective)
	EventBus.actor_killed.connect(func(_v, killer, creature_id): if killer != null and killer.get("faction") == &"player": _on_objective("kill", creature_id, 1))

func _q() -> Dictionary:
	return RPG.quests_state()

func def(qid: String) -> Dictionary:
	return GameData.get_entry(&"quests", qid)

func state(qid: String) -> String:
	var s: Dictionary = _q().get(qid, {})
	if s.has("state"):
		return str(s.state)
	for req in def(qid).get("requires", []):
		if state(str(req)) != "done":
			return "locked"
	return "available"

func progress(qid: String, obj_id: String) -> int:
	return int(_q().get(qid, {}).get("progress", {}).get(obj_id, 0))

func active_ids() -> Array:
	var out := []
	for id in GameData.ids(&"quests"):
		if state(id) in ["active", "ready"]:
			out.append(id)
	return out

func start(qid: String) -> bool:
	if state(qid) != "available":
		return false
	_q()[qid] = {"state": "active", "progress": {}}
	# Les objets déjà possédés comptent (cueillette faite avant de prendre la quête).
	for o in def(qid).objectives:
		if str(o.kind) in ["collect", "deliver"]:
			_q()[qid].progress[str(o.id)] = mini(RPG.count(str(o.target)), int(o.count))
	_check_ready(qid)
	EventBus.quest_changed.emit(qid)
	EventBus.notify.emit("Nouvelle quête : %s" % def(qid).name, "quest")
	if bool(def(qid).get("auto_complete", false)):
		_on_objective("talk", str(def(qid).giver), 1)
	return true

func _on_objective(kind: String, target: String, amount: int) -> void:
	for qid in active_ids():
		if state(qid) != "active":
			continue
		var changed := false
		for o in def(qid).objectives:
			if str(o.kind) != kind and not (kind == "collect" and str(o.kind) == "deliver"):
				continue
			if str(o.target) != target:
				continue
			var oid := str(o.id)
			var cur := progress(qid, oid)
			var goal := int(o.count)
			if cur >= goal:
				continue
			var n := mini(goal, cur + amount) if kind != "collect" else mini(goal, RPG.count(target))
			if n != cur:
				_q()[qid].progress[oid] = n
				changed = true
				EventBus.notify.emit("%s : %d/%d" % [o.text, n, goal], "objective")
		if changed:
			_check_ready(qid)
			EventBus.quest_changed.emit(qid)

func _check_ready(qid: String) -> void:
	for o in def(qid).objectives:
		var oid := str(o.id)
		if str(o.kind) in ["collect", "deliver"]:
			_q()[qid].progress[oid] = mini(int(o.count), RPG.count(str(o.target)))
		if progress(qid, oid) < int(o.count):
			if state(qid) == "ready":
				_q()[qid].state = "active"
			return
	if _q()[qid].state != "ready":
		_q()[qid].state = "ready"
		EventBus.notify.emit("Quête terminée : retournez voir %s" % GameData.get_entry(&"npcs", str(def(qid).turn_in)).get("name", ""), "quest")

## Remise auprès du PNJ : consomme les objets demandés puis donne la récompense, une fois.
func turn_in(qid: String) -> bool:
	if state(qid) != "ready":
		return false
	var d := def(qid)
	# Vérification complète avant toute modification.
	for o in d.objectives:
		if str(o.kind) in ["collect", "deliver"] and RPG.count(str(o.target)) < int(o.count):
			_check_ready(qid)
			return false
	var take := {}
	for o in d.objectives:
		if str(o.kind) == "deliver" or (str(o.kind) == "collect" and bool(o.get("consume", false))):
			take[str(o.target)] = int(o.count)
	for id in take:
		RPG.remove_item(id, take[id])
	if not RPG.grant_reward("quest:" + qid, d.reward):
		# Inventaire plein : on rend les objets pris, la quête reste prête.
		for id in take:
			RPG._p.inventory[id] = RPG.count(id) + take[id]
			EventBus.inventory_changed.emit(id, RPG.count(id))
		return false
	_q()[qid].state = "done"
	EventBus.quest_changed.emit(qid)
	EventBus.notify.emit("Récompense : %s" % d.name, "reward")
	return true

## Un objectif « reach » : atteindre un point d'activité (appelé par le monde).
func reached(point_id: String) -> void:
	_on_objective("reach", point_id, 1)

## Quêtes proposées ou à rendre chez ce PNJ, dans l'ordre des données.
func quests_for(npc_id: String) -> Array:
	var out := []
	for id in GameData.ids(&"quests"):
		var d := def(id)
		var st := state(id)
		if (st == "available" and str(d.giver) == npc_id) or (st == "ready" and str(d.turn_in) == npc_id):
			out.append(id)
	return out
