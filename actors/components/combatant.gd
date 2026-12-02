class_name Combatant
extends Node
## Partie « encaissement » d'un acteur : santé (via StatsComponent), équilibre (poise),
## garde et parade, invulnérabilité, mort. Ne lit jamais l'entrée ; l'acteur réagit aux signaux.
## Toutes les cibles possibles sont dans le groupe « combatant » (recherche sans physique).

signal hurt(hit: HitInfo, result: String)
signal died(hit: HitInfo)
signal parried_attack(attacker: Combatant)

var actor: CharacterBody3D
var stats: StatsComponent
var faction := &"monster"        # player | villager | monster | undead
var display_name := ""
var level := 1
var power := 0.0                 # bonus de dégâts additif
var defense := 0.0
var poise_max := 30.0
var poise := 30.0
## Après une mise à terre / un déséquilibre, brève protection contre un nouveau déséquilibre
## (les dégâts passent toujours) : aucun enchaînement d'étourdissements sans issue.
const STAGGER_GUARD := 1.1
var stagger_guard_until := -100.0
var radius := 0.4
var height := 1.8
var blocking := false
var block_ratio := 0.0
var block_since := -100.0
var dodge_since := -100.0
var iframe_bonus := 0.0
var invulnerable_until := -100.0
var super_armor := false         # pas d'interruption sur coups légers (gardien, coups lourds)
var damage_reduction := 0.0
var reduction_until := -100.0
var counter_until := -100.0      # fenêtre de riposte ouverte par une parade réussie
var dead := false
var last_hit: HitInfo
var targetable := true

func setup(owner_actor: CharacterBody3D, owner_stats: StatsComponent, owner_faction: StringName) -> void:
	actor = owner_actor
	stats = owner_stats
	faction = owner_faction
	poise = poise_max
	add_to_group(&"combatant")

## Horloge de jeu : trames physiques (déterministe, insensible aux ralentis d'affichage).
static func clock() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)

func health() -> float:
	return stats.current[&"health"]

func is_hostile_to(other: Combatant) -> bool:
	if other == null or other == self:
		return false
	if faction == &"player":
		return other.faction in [&"monster", &"undead", &"beast"]
	if other.faction == &"player":
		return faction in [&"monster", &"undead", &"beast"]
	return false

func is_invulnerable() -> bool:
	var now := clock()
	if now < invulnerable_until:
		return true
	var t := now - dodge_since
	return t >= CombatRules.DODGE_IFRAMES.x and t <= CombatRules.DODGE_IFRAMES.y + iframe_bonus

func set_blocking(on: bool) -> void:
	if on and not blocking:
		block_since = clock()
	blocking = on

func _physics_process(delta: float) -> void:
	if not dead and poise < poise_max:
		poise = minf(poise_max, poise + CombatRules.POISE_REGEN * delta)

## Applique un coup. Résultats : iframe | parried | blocked | guard_break | hit | stagger | killed.
func receive(hit: HitInfo) -> String:
	if dead or not targetable:
		return "ignored"
	if is_invulnerable():
		hurt.emit(hit, "iframe")
		return "iframe"
	var facing: float = actor.get("facing") if actor.get("facing") != null else 0.0
	var amount := hit.damage
	var result := "hit"
	if blocking and CombatRules.faces(facing, hit.direction):
		if hit.parryable and clock() - block_since <= CombatRules.PARRY_WINDOW:
			counter_until = clock() + CombatRules.COUNTER_WINDOW
			if hit.attacker:
				parried_attack.emit(hit.attacker)
			hurt.emit(hit, "parried")
			return "parried"
		var cost := CombatRules.block_stamina(hit.damage)
		if stats.spend(&"stamina", cost):
			amount = CombatRules.blocked(hit.damage, block_ratio)
			result = "blocked"
		else:
			stats.spend(&"stamina", stats.current[&"stamina"])
			result = "guard_break"
			blocking = false
	if clock() < reduction_until:
		amount *= 1.0 - damage_reduction
	amount = CombatRules.after_defense(amount, defense)
	last_hit = hit
	stats.restore(&"health", -amount)
	hit.damage = amount
	if result == "hit":
		poise -= hit.poise
		var heavy := hit.reaction in ["heavy", "knockback"]
		if (poise <= 0.0 or (heavy and not super_armor)) and clock() >= stagger_guard_until:
			poise = poise_max
			result = "stagger"
			stagger_guard_until = clock() + STAGGER_GUARD
	if stats.current[&"health"] <= 0.0:
		dead = true
		result = "killed"
		hurt.emit(hit, result)
		died.emit(hit)
		return result
	hurt.emit(hit, result)
	return result

func revive(ratio := 1.0) -> void:
	dead = false
	poise = poise_max
	stats.restore(&"health", stats.max_of(&"health") * ratio)
	invulnerable_until = clock() + 2.0
