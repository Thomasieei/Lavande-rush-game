class_name AmbienceDirector
extends Node3D
## Ambiances sonores de zone : fond stéréo (village / forêt / crypte) qui glisse selon la
## position du joueur, et sources 3D ponctuelles (ruisseau, fontaine, forge, auberge, torches)
## posées sur la géographie réelle. Peu de voix simultanées, portée limitée.

const DIR := "res://assets/audio/ambience/"

var world_root: Node
var zone_id := ""
var bed_a: AudioStreamPlayer
var bed_b: AudioStreamPlayer
var _tick := 0.0

func setup(root: Node, zone: Node3D, zid: String) -> void:
	world_root = root
	zone_id = zid
	bed_a = _bed("crypt" if zid == "dungeon" else "village")
	bed_b = _bed("forest") if zid == "overworld" else null
	if zid == "overworld":
		var pond: Marker3D = root.spawn_point("rest_pond")
		if pond:
			_emitter("stream", pond.global_position + Vector3(12, 0, -20), 26.0, -6.0)
			_emitter("stream", pond.global_position, 22.0, -9.0)
		var fountain: Marker3D = root.spawn_point("plaza_fountain_n")
		if fountain:
			_emitter("fountain", fountain.global_position + Vector3(0, 0.5, 6), 16.0, -8.0)
		var forge: Marker3D = root.spawn_point("lot_1_1:work_anvil")
		if forge:
			_emitter("forge", forge.global_position + Vector3.UP, 20.0, -7.0)
		var inn: Marker3D = root.spawn_point("lot_1_4:talk_hall")
		if inn:
			_emitter("tavern", inn.global_position + Vector3.UP, 13.0, -6.0)
		var gate: Node = zone.find_child("CryptGate", true, false)
		if gate:
			_emitter("fire", gate.global_position + Vector3(0, 2, 0.5), 9.0, -10.0)
	else:
		# Torches : une source de crépitement pour quelques torches proches (lecteurs recyclés).
		var lights := zone.find_children("*", "OmniLight3D", true, false).filter(func(l): return l.has_meta("torch_light"))
		var step := maxi(1, lights.size() / 8)
		for i in range(0, lights.size(), step):
			_emitter("fire", (lights[i] as Node3D).global_position, 6.0, -14.0)

func _bed(name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var st := load(DIR + name + ".ogg") as AudioStreamOggVorbis
	if st == null:
		return null
	st.loop = true
	p.stream = st
	p.volume_db = -60.0
	add_child(p)
	p.play()
	return p

func _emitter(name: String, pos: Vector3, max_d: float, vol: float) -> void:
	var st := load(DIR + name + ".ogg") as AudioStreamOggVorbis
	if st == null:
		return
	st.loop = true
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.max_distance = max_d
	p.unit_size = max_d * 0.25
	p.volume_db = vol
	p.attenuation_filter_cutoff_hz = 6000.0
	add_child(p)
	p.global_position = pos
	p.play()

func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0 or world_root.player == null:
		return
	_tick = 0.25
	var pp: Vector3 = world_root.player.global_position
	if zone_id == "dungeon":
		_fade(bed_a, -9.0)
		return
	# Bourg au centre, forêt au nord et sur les bords : mélange progressif.
	var forest_w := clampf((-pp.z - 70.0) / 50.0, 0.0, 1.0)
	forest_w = maxf(forest_w, clampf((absf(pp.x) - 90.0) / 30.0, 0.0, 1.0))
	_fade(bed_a, lerpf(-9.0, -30.0, forest_w))
	_fade(bed_b, lerpf(-30.0, -8.0, forest_w))

func _fade(p: AudioStreamPlayer, target: float) -> void:
	if p:
		p.volume_db = move_toward(p.volume_db, target, 3.0)
