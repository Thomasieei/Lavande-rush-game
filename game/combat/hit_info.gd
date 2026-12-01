class_name HitInfo
extends RefCounted
## Description d'un coup porté : produite par l'attaquant (règles), consommée par la cible.
## Pure donnée : aucune référence à l'entrée, sérialisable pour un futur serveur autoritaire.

var attacker: Node          # Combatant de l'attaquant (peut être null : piège, chute)
var source_id := ""         # attaque ou compétence (data/attacks.json, skills)
var damage := 0.0
var poise := 0.0
var reaction := "light"     # light | heavy | knockback
var direction := Vector3.ZERO   # sens du coup (de l'attaquant vers la cible), horizontal
var origin := Vector3.ZERO
var parryable := true
var crit := false
var element := ""           # "" | fire | holy ...
var projectile := false

func describe() -> Dictionary:
	return {"source": source_id, "damage": snappedf(damage, 0.1), "poise": poise, "reaction": reaction, "crit": crit}
