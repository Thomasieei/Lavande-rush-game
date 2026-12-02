class_name GuardianBoss
extends HumanoidEnemy
## Le Gardien de la crypte : 2,9 m, armure sombre, casque et épaulières de chevalier, claymore,
## yeux bleus. Jamais interrompu par un coup léger (super-armure) mais son équilibre peut
## céder sous les coups lourds et les ripostes (fenêtre de punition).
## Phase 1 : combo à quatre frappes, frappe écrasante annoncée (disque au sol), charge en ligne
## (couloir au sol). Phase 2 (≤ 50 %) : rugissement, aura rouge, plus rapide, onde de choc
## à sauter ou esquiver, invocation de deux morts sans repos.

signal phase_changed(phase: int)

var phase := 1
var _aura: OmniLight3D

func _make_brain() -> EnemyBrain:
	return BossBrain.new()

func setup_enemy(d: Dictionary, seed_value: int) -> void:
	super(d, seed_value)
	combatant.set_meta("always_armor", true)
	combatant.super_armor = true
	combatant.targetable = true
	for spec in [["Helmet2", &"head", Vector3(0, 0.02, 0.02), Vector3.ZERO], ["ShoulderPads", &"back", Vector3(0, 0.05, 0), Vector3.ZERO]]:
		var path := "res://assets/creatures/knight_parts/%s.glb" % spec[0]
		if not ResourceLoader.exists(path) or not visual.sockets.has(spec[1]):
			continue
		var part := (load(path) as PackedScene).instantiate() as Node3D
		var holder := Node3D.new()
		holder.position = spec[2]
		holder.add_child(part)
		(visual.sockets[spec[1]] as Node3D).add_child(holder)
		# Mise à l'échelle sur la taille du crâne / des épaules (unités du fichier inconnues).
		var box := AABB()
		var first := true
		for mi in part.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var want := 0.34 if spec[0] == "Helmet2" else 0.62
		var cur := maxf(box.size.x, maxf(box.size.y, box.size.z))
		if cur > 0.0001:
			holder.scale = Vector3.ONE * (want / cur)
		for mi in part.find_children("*", "MeshInstance3D", true, false):
			for i in (mi as MeshInstance3D).mesh.get_surface_count():
				var m := (mi as MeshInstance3D).mesh.surface_get_material(i) as BaseMaterial3D
				if m:
					var c := m.duplicate() as BaseMaterial3D
					c.albedo_color = m.albedo_color * Color(0.55, 0.58, 0.68)
					c.metallic = 0.6
					c.roughness = 0.45
					(mi as MeshInstance3D).set_surface_override_material(i, c)
	_aura = OmniLight3D.new()
	_aura.light_color = Color(0.45, 0.7, 1.0)
	_aura.light_energy = 0.8
	_aura.omni_range = 5.0
	_aura.position = Vector3(0, 2.2, 0)
	add_child(_aura)
	combatant.hurt.connect(_check_phase)

func _check_phase(_h: HitInfo, _r: String) -> void:
	if phase == 1 and stats.ratio(&"health") <= 0.5 and not combatant.dead:
		phase = 2
		_aura.light_color = Color(1.0, 0.3, 0.2)
		_aura.light_energy = 1.6
		combat.weapon_damage = float(def.damage) * 1.15
		phase_changed.emit(2)
		EventBus.boss_state.emit(creature_id, "phase2")
		Sfx.at("roar", global_position, 4.0, 0.0)
		VfxLibrary.ring(global_position, 6.0, Color(1.0, 0.3, 0.2), 0.8)
		(brain as BossBrain).on_phase2()
		_rune_tint(Color(1.0, 0.25, 0.15), 0.9)

## Le cercle runique de l'arène suit l'état du combat (bleu, puis rouge en phase 2).
func _rune_tint(c: Color, intensity: float) -> void:
	var zone := get_tree().current_scene.get("zone") as Node
	var runes := zone.find_child("RuneCircle", true, false) as MeshInstance3D if zone else null
	if runes == null or not runes.material_override is ShaderMaterial:
		return
	var m := runes.material_override as ShaderMaterial
	var tw := create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("tint", Color(m.get_shader_parameter("tint")).lerp(c, v)); m.set_shader_parameter("intensity", lerpf(float(m.get_shader_parameter("intensity")), intensity, v)), 0.0, 1.0, 1.2)

func reset_fight() -> void:
	phase = 1
	_aura.light_color = Color(0.45, 0.7, 1.0)
	_aura.light_energy = 0.8
	combat.weapon_damage = float(def.damage)
	stats.restore(&"health", stats.max_of(&"health"))
	_rune_tint(Color(0.35, 0.6, 1.0), 0.55)
	EventBus.boss_state.emit(creature_id, "reset")


class BossBrain extends EnemyBrain:
	var _next_combo := 0
	var _since_special := 0.0
	var _summoned := false
	var _engaged := false

	func on_phase2() -> void:
		_since_special = 99.0
		_summoned = false

	func _think_idle(delta: float, player: Combatant) -> void:
		if player and _dist(player) < float(def.detect) and _sees(player):
			target = player
			if not _engaged:
				_engaged = true
				EventBus.boss_state.emit(str(def.id), "engaged")
				Sfx.at("roar", body.global_position, 2.0, 0.0)
			_set_state(State.CHASE)

	func _think_chase(player: Combatant) -> void:
		_since_special += get_physics_process_delta_time()
		if target == null or target.dead:
			target = null
			if _engaged:
				_engaged = false
				(body as GuardianBoss).reset_fight()
			_set_state(State.RETURN)
			return
		var boss := body as GuardianBoss
		var d := _dist(target)
		body.face(target.actor.global_position)
		if not body.attack_ready():
			if d > 3.0:
				body.move_to(target.actor.global_position, false)
			else:
				body.stop()
			return
		# Phase 2 : invocation une fois, puis onde de choc régulière.
		if boss.phase == 2 and not _summoned:
			_summoned = true
			_summon()
		var choice := ""
		if boss.phase == 2 and _since_special > 7.0 and d < 7.0:
			choice = "bs_shockwave"
		elif d > 6.0 and d < 12.0 and _since_special > 4.0:
			choice = "bs_charge"
		elif d <= 3.4:
			choice = ["bs_combo", "bs_slam", "bs_combo"][_next_combo % 3]
			_next_combo += 1
		elif d < 4.5 and _since_special > 3.0:
			choice = "bs_slam"
		if choice.is_empty():
			body.move_to(target.actor.global_position, d > 6.0)
			return
		body.stop()
		boss.combat.target = target
		var rate := 1.15 if boss.phase == 2 else 1.0
		if boss.combat.start_attack(choice, rate):
			if choice in ["bs_shockwave", "bs_charge", "bs_slam"]:
				_since_special = 0.0
			# Ouvertures lisibles : après chaque attaque le gardien reprend son souffle (plus
			# longtemps après le coup au sol, lame plantée) ; c'est là que le joueur frappe.
			boss._cooldown = (2.3 if boss.phase == 1 else 1.5) + (1.0 if choice == "bs_slam" else 0.0)
			if choice == "bs_shockwave":
				body.get_tree().create_timer(0.3 / rate + 0.1).timeout.connect(func(): Sfx.at("shockwave", body.global_position, 3.0, 0.0))
			_set_state(State.ATTACK)

	func _summon() -> void:
		var spawner := body.get_tree().get_first_node_in_group(&"encounter_director")
		if spawner and spawner.has_method("summon_near"):
			spawner.summon_near("undead_villager", body.global_position, 2)
