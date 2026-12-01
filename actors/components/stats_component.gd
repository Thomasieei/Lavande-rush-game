class_name StatsComponent
extends Node
## Ressources (santé, endurance, mana) et caractéristiques d'un acteur.
## Valeurs de base lues dans GameData (table actors) ; modificateurs par source
## (équipement, compétences, effets) pour l'évolution future sans changer ce code.
## État sérialisable (get_state/apply_state) pour la sauvegarde et la synchronisation réseau.

signal resource_changed(stat: StringName, value: float, max_value: float)
signal depleted(stat: StringName)

const RESOURCES: Array[StringName] = [&"health", &"stamina", &"mana"]

var base: Dictionary = {}          # valeurs de la fiche (max_health, stamina_regen, ...)
var modifiers: Dictionary = {}     # source -> { clé: bonus additif }
var current: Dictionary = {&"health": 0.0, &"stamina": 0.0, &"mana": 0.0}
var _regen_block: Dictionary = {}  # stat -> secondes restantes avant régénération

func setup(stats_def: Dictionary) -> void:
	base = stats_def.duplicate(true)
	for r in RESOURCES:
		current[r] = max_of(r)
		resource_changed.emit(r, current[r], max_of(r))

func value(key: String) -> float:
	var v := float(base.get(key, 0.0))
	for src in modifiers:
		v += float(modifiers[src].get(key, 0.0))
	return v

func max_of(stat: StringName) -> float:
	return maxf(1.0, value("max_" + stat))

func ratio(stat: StringName) -> float:
	return current[stat] / max_of(stat)

func can_spend(stat: StringName, amount: float) -> bool:
	return current[stat] >= amount

## Dépense ponctuelle (saut, esquive). Refusée si la réserve est insuffisante.
func spend(stat: StringName, amount: float) -> bool:
	if not can_spend(stat, amount):
		return false
	_assign(stat, current[stat] - amount)
	_regen_block[stat] = value(stat + "_regen_delay")
	return true

## Consommation continue (sprint). Renvoie false quand la réserve est vide.
func drain(stat: StringName, per_second: float, delta: float) -> bool:
	_regen_block[stat] = value(stat + "_regen_delay")
	_assign(stat, current[stat] - per_second * delta)
	return current[stat] > 0.0

func restore(stat: StringName, amount: float) -> void:
	_assign(stat, current[stat] + amount)

func set_modifier(source: StringName, values: Dictionary) -> void:
	modifiers[source] = values
	for r in RESOURCES:
		_assign(r, current[r])  # re-borne aux nouveaux maximums

func clear_modifier(source: StringName) -> void:
	modifiers.erase(source)
	for r in RESOURCES:
		_assign(r, current[r])

func _physics_process(delta: float) -> void:
	for r in RESOURCES:
		var rate := value(r + "_regen")
		if rate <= 0.0 or current[r] >= max_of(r):
			continue
		var block := float(_regen_block.get(r, 0.0))
		if block > 0.0:
			_regen_block[r] = block - delta
			continue
		_assign(r, current[r] + rate * delta)

func _assign(stat: StringName, v: float) -> void:
	var clamped := clampf(v, 0.0, max_of(stat))
	if is_equal_approx(clamped, current[stat]):
		return
	current[stat] = clamped
	resource_changed.emit(stat, clamped, max_of(stat))
	if clamped <= 0.0:
		depleted.emit(stat)

func get_state() -> Dictionary:
	return {"health": current[&"health"], "stamina": current[&"stamina"], "mana": current[&"mana"]}

func apply_state(state: Dictionary) -> void:
	for r in RESOURCES:
		if state.has(String(r)):
			_assign(r, float(state[String(r)]))
