class_name CombatRules
extends RefCounted
## Règles de combat déterministes (aucun aléa, aucune entrée) : mêmes résultats sur client et
## futur serveur. Toutes les valeurs d'équilibrage sont ici ou dans data/*.json.

const PARRY_WINDOW := 0.2          # s après la levée de garde pendant lesquelles un coup est paré
const DODGE_IFRAMES := Vector2(0.05, 0.42)   # fenêtre d'invulnérabilité de la roulade (s)
const BLOCK_STAMINA_PER_DAMAGE := 0.9
const COUNTER_WINDOW := 1.1        # s pour riposter après une parade
const POISE_REGEN := 18.0          # points d'équilibre récupérés par seconde
const CRIT_MULT := 1.5
const FRONT_DOT := 0.25            # la garde ne protège que de face (~150°)

## Dégâts bruts avant défense : (arme + puissance) × multiplicateur de l'attaque.
static func raw_damage(weapon_damage: float, power: float, mult: float, crit: bool) -> float:
	return (weapon_damage + power) * mult * (CRIT_MULT if crit else 1.0)

## Réduction par la défense, rendement décroissant ; jamais moins d'un point.
static func after_defense(raw: float, defense: float) -> float:
	return maxf(1.0, raw * 100.0 / (100.0 + maxf(defense, 0.0)))

static func blocked(raw: float, block_ratio: float) -> float:
	return raw * (1.0 - clampf(block_ratio, 0.0, 0.95))

static func block_stamina(raw: float) -> float:
	return raw * BLOCK_STAMINA_PER_DAMAGE

## Une cible bloque un coup si elle lui fait face.
static func faces(target_facing: float, from_dir: Vector3) -> bool:
	var fwd := Vector3(sin(target_facing), 0.0, cos(target_facing))
	return fwd.dot(-from_dir.normalized()) >= FRONT_DOT

## Expérience donnée par une victoire, modulée par l'écart de niveau (pas de farming facile).
static func xp_for_kill(base_xp: int, enemy_level: int, player_level: int) -> int:
	var gap := enemy_level - player_level
	var mult := clampf(1.0 + gap * 0.15, 0.25, 1.6)
	return maxi(1, int(round(base_xp * mult)))
