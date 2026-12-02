class_name WorldPopulation
extends Node3D
## Habitants et éléments de jeu posés sur les points d'activité de la zone chargée :
## PNJ parlants (data/npcs.json), plantes et champignons à cueillir, coffre du trésor,
## détection des lieux visités (objectifs « atteindre »). Tout est recréé à chaque chargement
## de zone ; l'état durable (quêtes, récompenses, objets) vit dans RPG/Quests.

const REACH_RADIUS := 9.0

var world_root: Node
var npcs := {}           # npc_id -> NpcWalker
var _reach_tick := 0.0

func setup(root: Node, zone_id: String) -> void:
	world_root = root
	if zone_id == "overworld":
		_spawn_npcs()
		_spawn_harvest("res_herbs_1", "res_herb", "res://assets/nature/glTF/Flower_4_Group.gltf", 5, 0.9)
		_spawn_harvest("res_herbs_2", "res_herb", "res://assets/nature/glTF/Flower_4_Group.gltf", 5, 0.9)
		_spawn_harvest("res_mushrooms", "res_mushroom", "res://assets/nature/glTF/Mushroom_Common.gltf", 4, 1.1)
	elif zone_id == "dungeon":
		_setup_chest()

func _spawn_npcs() -> void:
	var walker_script := load("res://actors/npc/npc_walker.gd")
	for id in GameData.ids(&"npcs"):
		var d := GameData.get_entry(&"npcs", id)
		var m: Marker3D = world_root.spawn_point(str(d.point))
		if m == null:
			continue
		var w = walker_script.new()
		w.name = id
		add_child(w)
		w.setup_actor(str(d.actor))
		var pos: Vector3 = m.global_position
		w.global_position = pos + Vector3.UP * 0.05
		w.facing = m.global_rotation.y
		w.set_meta("npc_id", id)
		w.set_meta("home_facing", w.facing)
		if str(d.get("anim", "idle")) == "talk":
			w.animator.locomotion[&"idle"] = &"talk"
		var talk := Interactable.new()
		talk.name = "Talk"
		talk.prompt = "Parler à %s" % d.name
		talk.action_anim = ""
		talk.radius = 1.6
		talk.interaction_id = id
		w.add_child(talk)
		talk.interacted.connect(func(_a): _talk(id))
		var label := Label3D.new()
		label.text = "%s\n%s" % [d.name, d.title]
		label.font_size = 30
		label.outline_size = 8
		label.pixel_size = 0.0011
		label.fixed_size = true       # taille constante à l'écran, lisible sans masquer la scène
		label.modulate = Color(1.0, 0.93, 0.75)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.y = 2.15
		label.visibility_range_end = 16.0   # noms affichés à proximité seulement
		label.visibility_range_end = 11.0
		label.no_depth_test = false
		w.add_child(label)
		npcs[id] = w

func _talk(npc_id: String) -> void:
	var w = npcs.get(npc_id)
	if w and world_root.player:
		var to: Vector3 = world_root.player.global_position - w.global_position
		w.facing = atan2(to.x, to.z)
	EventBus.objective_event.emit("talk", npc_id, 1)
	EventBus.dialogue_requested.emit(npc_id)

func _spawn_harvest(point: String, item: String, model: String, count: int, sc: float) -> void:
	var m: Marker3D = world_root.spawn_point(point)
	if m == null:
		return
	for i in count:
		var a := TAU * i / count + 0.4
		var r := 1.6 + fmod(i * 0.77, 1.4)
		var p: Vector3 = m.global_position + Vector3(cos(a) * r, 0, sin(a) * r)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5, p - Vector3.UP * 10, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var h := HarvestNode.new()
		h.name = "%s_%d" % [point, i]
		h.configure(item, model, sc)
		add_child(h)
		h.global_position = hit.position if hit else p

func _setup_chest() -> void:
	for n in world_root.zone.find_children("*", "Node3D", true, false):
		if n.has_meta("reward_chest"):
			var c := TreasureChest.new()
			c.name = "TreasureChest"
			add_child(c)
			c.global_position = n.global_position
			return
	# Scène figée : le coffre est fusionné au décor ; on se cale sur le point « recompense ».
	var m: Marker3D = world_root.spawn_point("recompense")
	if m:
		var c := TreasureChest.new()
		c.name = "TreasureChest"
		add_child(c)
		c.global_position = m.global_position + Vector3(0, 0, 1.5)

func _physics_process(delta: float) -> void:
	_reach_tick -= delta
	if _reach_tick > 0.0 or world_root == null or world_root.player == null:
		return
	_reach_tick = 0.5
	var pp: Vector3 = world_root.player.global_position
	for qid in Quests.active_ids():
		for o in Quests.def(qid).objectives:
			if str(o.kind) != "reach" or Quests.progress(qid, str(o.id)) >= int(o.count):
				continue
			var m: Marker3D = world_root.spawn_point(str(o.target))
			if m and m.global_position.distance_to(pp) < REACH_RADIUS:
				Quests.reached(str(o.target))
	# Les PNJ reprennent leur orientation de poste quand le joueur s'éloigne.
	for id in npcs:
		var w = npcs[id]
		if is_instance_valid(w) and w.global_position.distance_to(pp) > 4.0:
			w.facing = rotate_toward(w.facing, float(w.get_meta("home_facing")), 0.3)
