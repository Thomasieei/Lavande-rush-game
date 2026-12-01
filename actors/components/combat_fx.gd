class_name CombatFx
extends Node
## Sons et effets du combat d'un acteur humanoïde, branchés sur les signaux de CombatBody :
## traînée d'arme et souffle au début de chaque fenêtre d'impact, étincelles et son à l'impact,
## avertissements au sol des attaques annoncées. Aucun effet sur les règles.

var motor: CharacterMotor
var heavy_voice := ""

func setup(m: CharacterMotor) -> void:
	motor = m
	m.combat.swing.connect(_on_swing)
	m.combat.hit_landed.connect(_on_hit)
	m.combat.telegraph.connect(_on_telegraph)
	m.combatant.hurt.connect(_on_hurt)

func _on_swing(attack_id: String, window: int) -> void:
	var d := GameData.get_entry(&"attacks", attack_id)
	var heavy := str(d.get("reaction", "light")) != "light"
	if float(d.get("aoe", 0.0)) > 0.0:
		return   # attaques de zone : effets propres (onde, impact au sol)
	var reach := motor.combat.weapon_reach if not d.has("reach") else float(d.reach)
	var tilt: float = [25.0, -30.0, 70.0, -15.0][(window + attack_id.length()) % 4]
	var col := Color(1.0, 0.86, 0.6) if motor.combatant.faction == &"player" else Color(0.75, 0.85, 1.0)
	if attack_id.begins_with("sk_"):
		col = Color(0.6, 0.85, 1.0)
	if not attack_id.begins_with("un_") and not attack_id.begins_with("zb_"):
		VfxLibrary.slash(motor, motor.facing, reach * motor.visual.scale.x, tilt, col, heavy)
	Sfx.at("swing_heavy" if heavy else "swing", motor.global_position + Vector3.UP, -3.0)

func _on_hit(target: Combatant, hit: HitInfo, result: String) -> void:
	var pos: Vector3 = target.actor.global_position + Vector3.UP * target.height * 0.6 - hit.direction * target.radius
	VfxLibrary.hit(pos, result, hit.element)
	match result:
		"blocked", "guard_break":
			Sfx.at("block", pos, -1.0)
		"parried":
			Sfx.at("parry", pos, 0.0)
		"iframe":
			pass
		_:
			var undead: bool = target.faction == &"undead"
			Sfx.at("hit_heavy" if hit.reaction != "light" else ("bone" if undead else "hit_flesh"), pos, 0.0)
			if not GameData.get_entry(&"items", RPG.equipped("weapon")).is_empty() and motor.combatant.faction == &"player":
				Sfx.at("hit_metal", pos, -8.0)
	EventBus.combat_hit.emit(motor.combatant, target, hit.damage, result, hit.crit)

func _on_hurt(_hit: HitInfo, result: String) -> void:
	if result == "killed" and motor.combatant.faction != &"player":
		VfxLibrary.burst(motor.global_position + Vector3.UP * 1.0, Color(0.55, 0.75, 1.0) if motor.combatant.faction == &"undead" else Color(1, 0.8, 0.5), 30, 3.0, 0.08, 0.8)

func _on_telegraph(attack_id: String, duration: float, aoe: float) -> void:
	var d := GameData.get_entry(&"attacks", attack_id)
	var pos := motor.global_position
	if aoe > 0.0:
		VfxLibrary.telegraph(pos, motor.facing, 1 if bool(d.get("ring", false)) else 0, Vector2(aoe, aoe) * 2.0, duration)
	elif bool(d.get("pierce", false)):
		var lunge: Array = d.get("lunge", [0, 0, 6])
		VfxLibrary.telegraph(pos, motor.facing, 2, Vector2(2.2, float(lunge[2]) + 2.0), duration)
	else:
		VfxLibrary.telegraph(pos + Vector3(sin(motor.facing), 0, cos(motor.facing)) * 1.4, motor.facing, 0, Vector2(3.4, 3.4), duration, Color(1.0, 0.6, 0.15))
