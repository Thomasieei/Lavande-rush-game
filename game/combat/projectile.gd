class_name Projectile
extends Node3D
## Projectile de sort (boule de feu) : trajectoire droite, collision avec le décor (rayon) et
## avec les combattants hostiles (distance), explosion à l'impact. Pas de corps physique.

var owner_combatant: Combatant
var velocity := Vector3.ZERO
var max_dist := 20.0
var damage := 10.0
var element := "fire"
var _travel := 0.0
var _light: OmniLight3D

static func launch(parent: Node, owner_c: Combatant, origin: Vector3, dir: Vector3, speed: float, range_m: float, dmg: float, elem: String) -> Projectile:
	var p := Projectile.new()
	p.owner_combatant = owner_c
	p.velocity = dir.normalized() * speed
	p.max_dist = range_m
	p.damage = dmg
	p.element = elem
	parent.add_child(p)
	p.global_position = origin
	Sfx.at("fire_cast", origin, -2.0)
	return p

func _ready() -> void:
	var core := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	core.mesh = q
	var m := VfxLibrary.fx_material(Color(1.0, 0.55, 0.15), 3, 3.5)
	m.set_shader_parameter("life", 1.0)
	core.material_override = m
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	var trail := CPUParticles3D.new()
	trail.amount = 18
	trail.lifetime = 0.35
	trail.local_coords = false
	trail.direction = Vector3.UP
	trail.spread = 180.0
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 0.8
	trail.gravity = Vector3(0, 1.5, 0)
	var tq := QuadMesh.new()
	tq.size = Vector2(0.22, 0.22)
	trail.mesh = tq
	var tm := VfxLibrary.fx_material(Color(1.0, 0.4, 0.1), 3, 2.2)
	tm.set_shader_parameter("life", 1.0)
	trail.material_override = tm
	add_child(trail)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.light_energy = 1.6
	_light.omni_range = 4.0
	add_child(_light)

func _physics_process(delta: float) -> void:
	var step := velocity * delta
	var from := global_position
	var to := from + step
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	# Cible touchée : sphère de 0,5 m autour du projectile.
	for node in get_tree().get_nodes_in_group(&"combatant"):
		var c := node as Combatant
		if c == null or c.dead or not owner_combatant.is_hostile_to(c):
			continue
		var center: Vector3 = c.actor.global_position + Vector3.UP * c.height * 0.5
		var closest := Geometry3D.get_closest_point_to_segment(center, from, to)
		if closest.distance_to(center) <= c.radius + 0.45 + c.height * 0.25:
			_explode(closest, c)
			return
	if not hit.is_empty():
		_explode(hit.position, null)
		return
	global_position = to
	_travel += step.length()
	if _travel >= max_dist:
		_explode(global_position, null)

func _explode(pos: Vector3, target: Combatant) -> void:
	if target:
		var h := HitInfo.new()
		h.attacker = owner_combatant
		h.source_id = "skill_fire"
		h.damage = damage
		h.poise = 25.0
		h.reaction = "heavy"
		h.element = element
		h.projectile = true
		h.parryable = false
		h.direction = velocity.normalized()
		h.origin = global_position
		var r := target.receive(h)
		EventBus.combat_hit.emit(owner_combatant, target, h.damage, r, false)
	VfxLibrary.hit(pos, "hit", "fire")
	VfxLibrary.ring(pos, 1.6, Color(1.0, 0.5, 0.15), 0.35)
	Sfx.at("fire_hit", pos, 0.0)
	queue_free()
