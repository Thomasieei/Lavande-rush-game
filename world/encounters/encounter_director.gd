class_name EncounterDirector
extends Node3D
## Peuplement en créatures d'une zone (data/encounters.json) autour des points d'activité.
## Groupes activés à l'approche du joueur (< ACTIVATE m) et retirés au loin (> DEACTIVATE m)
## pour ne simuler que l'utile ; réapparition après délai pour la faune ; ennemis uniques
## (gardien) jamais recréés après leur défaite (drapeau persistant).
## Attribue aussi les récompenses de victoire (expérience, butin au sol) une seule fois par mort.

const ACTIVATE := 70.0
const DEACTIVATE := 100.0

var world_root: Node
var zone_id := ""
var groups := {}     # enc id -> {def, alive: [], respawn_at, anchor}
var _tick := 0.0
var _seed := 1

func setup(root: Node, zone: Node3D, zid: String) -> void:
	world_root = root
	zone_id = zid
	add_to_group(&"encounter_director")
	_seed = int(SaveService.data.get("world", {}).get("seed", 7))
	for id in GameData.ids(&"encounters"):
		var e := GameData.get_entry(&"encounters", id)
		if str(e.zone) != zid:
			continue
		var m: Marker3D = root.spawn_point(str(e.point))
		if m == null:
			continue
		var off: Array = e.get("offset", [0, 0])
		groups[id] = {"def": e, "alive": [], "respawn_at": -1.0, "anchor": m.global_position + Vector3(off[0], 0, off[1])}
	# Butin unique du gardien non ramassé (zone quittée) : il attend toujours le joueur.
	if zid == "dungeon" and RPG.flag("crypt_guardian_defeated") and not RPG.reward_claimed("boss:crypt_guardian"):
		var m: Marker3D = root.spawn_point("gardien")
		if m:
			LootPickup.drop.call_deferred(self, m.global_position + Vector3(0, 0, -1.5), {"relic_guardian_crown": 1, "prop_key_gold": 1}, 0, "boss:crypt_guardian")
	if not EventBus.actor_killed.is_connected(_on_killed):
		EventBus.actor_killed.connect(_on_killed)

func _exit_tree() -> void:
	if EventBus.actor_killed.is_connected(_on_killed):
		EventBus.actor_killed.disconnect(_on_killed)

func _physics_process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0 or world_root == null or world_root.player == null:
		return
	_tick = 0.5
	var pp: Vector3 = world_root.player.global_position
	var now := Combatant.clock()
	for id in groups:
		var g: Dictionary = groups[id]
		g.alive = g.alive.filter(func(n): return is_instance_valid(n) and not n.combatant.dead)
		var d: float = pp.distance_to(g.anchor)
		var flag := str(g.def.get("unique_flag", ""))
		if not flag.is_empty() and RPG.flag(flag):
			continue
		if d < ACTIVATE and g.alive.is_empty() and (g.respawn_at < 0.0 or now >= g.respawn_at):
			if g.get("spawned_once", false) and float(g.def.get("respawn_s", 0)) <= 0.0:
				continue   # ennemis de la crypte : une fois par visite
			_spawn_group(id, g)
		elif d > DEACTIVATE and not g.alive.is_empty():
			# Groupe lointain intact : retiré (il reviendra à l'approche), pas de récompense.
			var hurt: bool = g.alive.any(func(n): return n.combatant.stats.ratio(&"health") < 0.999)
			if not hurt:
				for n in g.alive:
					n.queue_free()
				g.alive = []

func _spawn_group(id: String, g: Dictionary) -> void:
	g.spawned_once = true
	g.respawn_at = -1.0
	var i := 0
	for pair in g.def.creatures:
		for k in int(pair[1]):
			var a := float(i) * 2.399 + float(_seed % 7)
			var r := float(g.def.get("spread", 3.0)) * (0.4 + 0.6 * fmod(float(i) * 0.37 + 0.2, 1.0))
			var pos: Vector3 = g.anchor + Vector3(cos(a) * r, 0, sin(a) * r)
			var n := spawn_creature(str(pair[0]), pos, hash(id) + i + _seed)
			if n:
				n.set_meta("encounter", id)
				g.alive.append(n)
			i += 1

func spawn_creature(cid: String, pos: Vector3, seed_value: int) -> Node3D:
	var d := GameData.get_entry(&"creatures", cid)
	if d.is_empty():
		return null
	pos = _ground(pos)
	var n: Node3D
	if str(d.kind) == "boss":
		n = GuardianBoss.new()
	elif str(d.kind) == "humanoid":
		n = HumanoidEnemy.new()
	else:
		n = Creature.new()
	n.name = "%s_%d" % [cid, absi(seed_value) % 100000]
	add_child(n)
	n.global_position = pos + Vector3.UP * 0.1
	if n is HumanoidEnemy:
		n.setup_enemy(d, seed_value)
		n.facing = randf_range(0.0, TAU) if str(d.kind) != "boss" else PI
	else:
		n.setup_creature(d, seed_value)
		n.facing = float(seed_value % 628) / 100.0
	n.brain.home = n.global_position
	return n

## Invocation du gardien en phase 2.
func summon_near(cid: String, pos: Vector3, count: int) -> void:
	for k in count:
		var a := TAU * k / count + 0.6
		var n := spawn_creature(cid, pos + Vector3(cos(a), 0, sin(a)) * 3.5, int(Combatant.clock() * 1000) + k)
		if n:
			VfxLibrary.burst(n.global_position + Vector3.UP, Color(0.5, 0.75, 1.0), 30, 3.0, 0.1, 0.8)
			VfxLibrary.ring(n.global_position, 1.5, Color(0.5, 0.75, 1.0), 0.6)
			n.brain.target = world_root.player.combatant
			n.brain.provoked = true
			n.brain._set_state(EnemyBrain.State.CHASE)

func _ground(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p - Vector3.UP * 30.0, 1)
	var hit := space.intersect_ray(q)
	return hit.position if hit else p

# --- Récompenses ---------------------------------------------------------------------

func _on_killed(victim: Node, killer: Node, creature_id: String) -> void:
	if not is_instance_valid(victim) or not is_ancestor_of(victim):
		return
	var enc := str(victim.get_meta("encounter", ""))
	if groups.has(enc):
		var g: Dictionary = groups[enc]
		var resp := float(g.def.get("respawn_s", 0))
		if resp > 0.0:
			g.respawn_at = Combatant.clock() + resp
	if killer == null or killer.get("faction") != &"player":
		return
	var d := GameData.get_entry(&"creatures", creature_id)
	var xp := CombatRules.xp_for_kill(int(d.get("xp", 0)), int(d.get("level", 1)), RPG.level())
	RPG.add_kill(creature_id)
	RPG.add_xp(xp, creature_id)
	EventBus.notify.emit("+%d XP" % xp, "xp")
	var pos: Vector3 = victim.global_position
	if str(d.kind) == "boss":
		RPG.set_flag("crypt_guardian_defeated")
		EventBus.boss_state.emit(creature_id, "defeated")
		# Récompense unique : la couronne (preuve pour la guilde) et la clé du trésor.
		LootPickup.drop(self, pos + Vector3(0, 0, -1.5), {"relic_guardian_crown": 1, "prop_key_gold": 1}, 0, "boss:" + creature_id)
		return
	var items: Dictionary = RPG.roll_loot(d.get("loot", []))
	var coins := RPG.roll_range(d.get("coins", [0, 0]))
	if not items.is_empty() or coins > 0:
		LootPickup.drop(self, pos, items, coins, "")
