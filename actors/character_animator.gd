class_name CharacterAnimator
extends Node
## Pilote d'animation commun (joueur et futurs PNJ), construit depuis GameData (table animations).
##
## Arbre : Transition « state » (fondus) -> OneShot « upper » (couche haut du corps,
## prête pour attaques/sorts/outils pendant le déplacement) -> sortie.
## Anti-glissement : les clips de locomotion sont « sur place » ; leur vitesse de lecture
## est réglée chaque image sur vitesse réelle / vitesse native mesurée du clip,
## donc les pieds avancent exactement à la vitesse du corps.

const XFADE := 0.2
const IDLE_VARIANT_DELAY := Vector2(9.0, 15.0)

var anim_player: AnimationPlayer
var tree: AnimationTree
var state: StringName = &"idle"
var state_time := 0.0
var lengths: Dictionary = {}   # état -> durée du clip (s)
var native_speed: Dictionary = {}
var _states: Array[StringName] = []
var _idle_timer := 0.0
var _next_variant := 12.0
var _variant_until := 0.0
var _upper_bones: Array[String] = []
var _visual: Node3D
var _last_pos := Vector3.ZERO
var _shown_speed := 0.0
var size_scale := 1.0            # personnage agrandi (gardien) : foulée plus longue

func setup(visual: CharacterVisual) -> void:
	_visual = visual
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	visual.add_child(anim_player)
	anim_player.root_node = anim_player.get_path_to(visual.rig_root)
	var root := AnimationNodeBlendTree.new()
	var trans := AnimationNodeTransition.new()
	trans.xfade_time = XFADE
	for id in GameData.ids(&"animations"):
		var e := GameData.get_entry(&"animations", id)
		var lib_id := str(e.library)
		if not anim_player.has_animation_library(lib_id):
			var lib_path := str(GameData.get_entry(&"animation_libraries", lib_id).path)
			anim_player.add_animation_library(lib_id, load("res://" + lib_path) as AnimationLibrary)
		var anim_name := "%s/%s" % [lib_id, e.clip]
		if not anim_player.has_animation(anim_name):
			push_error("CharacterAnimator: clip absent " + anim_name)
			continue
		var sid := StringName(id)
		_states.append(sid)
		lengths[sid] = anim_player.get_animation(anim_name).length
		var node := AnimationNodeAnimation.new()
		node.animation = anim_name
		root.add_node("a_" + id, node)
		trans.add_input(id)
		if e.has("native_speed"):
			native_speed[sid] = float(e.native_speed)
		# Vitesse de lecture réglable pour tous les états (cadence de marche, vitesse d'arme).
		root.add_node("ts_" + id, AnimationNodeTimeScale.new())
		root.connect_node("ts_" + id, 0, "a_" + id)
	root.add_node("state", trans)
	for i in _states.size():
		var sid := _states[i]
		root.connect_node("state", i, "ts_" + sid)
	# Couche haut du corps (OneShot filtré) pour les actions futures en mouvement.
	var upper := AnimationNodeOneShot.new()
	upper.fadein_time = 0.15
	upper.fadeout_time = 0.2
	upper.filter_enabled = true
	_upper_bones = _descendants(visual.skeleton, "spine_01")
	for b in _upper_bones:
		upper.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
	root.add_node("upper", upper)
	root.add_node("upper_anim", AnimationNodeAnimation.new())
	root.connect_node("upper", 0, "state")
	root.connect_node("upper", 1, "upper_anim")
	root.connect_node("output", 0, "upper")
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	visual.add_child(tree)
	tree.anim_player = tree.get_path_to(anim_player)
	tree.root_node = anim_player.root_node
	tree.tree_root = root
	# Cadence d'image (60 i/s) : la physique tourne à 30 Hz interpolés, l'animation doit rester fluide.
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	tree.active = true
	state = &""
	travel(&"idle", 0.0)
	_next_variant = randf_range(IDLE_VARIANT_DELAY.x, IDLE_VARIANT_DELAY.y)

## Cadence calée sur le déplacement réellement affiché (transformée interpolée) à chaque
## image : la physique tourne à 30 Hz, l'animation à la fréquence d'affichage ; sans ce calage,
## un écart d'une image se voit comme un glissement aux grandes vitesses.
func _process(delta: float) -> void:
	if _visual == null or delta <= 0.0:
		return
	var p := _visual.get_global_transform_interpolated().origin
	var d := Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length() / delta
	_last_pos = p
	if d > 20.0:
		return  # téléportation
	_shown_speed = lerpf(_shown_speed, d, 0.5)
	if native_speed.has(state) and _shown_speed > 0.3:
		set_play_rate(state, clampf(_shown_speed / (float(native_speed[state]) * size_scale), 0.3, 1.6))

func has_state(s: StringName) -> bool:
	return s in _states

func travel(s: StringName, xfade := XFADE) -> void:
	if s == state or not has_state(s):
		return
	(tree.tree_root.get_node("state") as AnimationNodeTransition).xfade_time = xfade
	tree.set("parameters/state/transition_request", String(s))
	state = s
	state_time = 0.0

## Rejoue un état non bouclé depuis le début (atterrissage, esquive, interaction).
func restart(s: StringName, xfade := 0.12) -> void:
	if s == state:
		state = &""
	travel(s, xfade)

func set_play_rate(s: StringName, rate: float) -> void:
	if has_state(s):
		tree.set("parameters/ts_%s/scale" % s, rate)

## Repositionne l'état courant (attaque commencée en cours de clip : riposte).
func seek_current(time: float) -> void:
	if state != &"":
		state_time = time

## Allures et repos remplaçables (morts-vivants : marche traînante ; combat : garde).
var locomotion := {&"idle": &"idle", &"walk": &"walk", &"jog": &"jog", &"sprint": &"sprint"}

func is_state_finished(margin := 0.0) -> bool:
	return state_time >= float(lengths.get(state, 0.0)) - margin

## Locomotion au sol : choisit l'allure et règle la cadence sur la vitesse réelle.
func update_ground(delta: float, h_speed: float, gait: StringName) -> void:
	state_time += delta
	if h_speed < 0.12 and gait == &"idle":
		_update_idle(delta)
		return
	_idle_timer = 0.0
	var clip: StringName = gait if native_speed.has(gait) else (&"jog" if h_speed > 2.5 else &"walk")
	clip = locomotion.get(clip, clip)
	var rate := clampf(h_speed / (float(native_speed.get(clip, 1.0)) * size_scale), 0.3, 1.6)
	set_play_rate(clip, rate)
	travel(clip, 0.18 if state in [&"walk", &"jog", &"sprint", &"zombie_walk"] else XFADE)

func _update_idle(delta: float) -> void:
	if state in [&"idle_fold_arms", &"idle_look"]:
		if state_time >= _variant_until:
			travel(&"idle", 0.5)
		return
	var idle_id: StringName = locomotion.get(&"idle", &"idle")
	travel(idle_id, 0.25)
	if idle_id != &"idle":
		return
	_idle_timer += delta
	if _idle_timer >= _next_variant:
		_idle_timer = 0.0
		_next_variant = randf_range(IDLE_VARIANT_DELAY.x, IDLE_VARIANT_DELAY.y)
		var variant: StringName = [&"idle_fold_arms", &"idle_look"].pick_random()
		_variant_until = minf(float(lengths.get(variant, 4.0)) * 2.0, 6.0)
		travel(variant, 0.5)

func tick(delta: float) -> void:
	state_time += delta

## Joue une animation sur le haut du corps seulement (attaque, sort, outil) : étapes futures.
func play_upper(anim_id: String) -> void:
	var e := GameData.get_entry(&"animations", anim_id)
	if e.is_empty():
		return
	var node := tree.tree_root.get_node("upper_anim") as AnimationNodeAnimation
	node.animation = "%s/%s" % [e.library, e.clip]
	tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func _descendants(skel: Skeleton3D, bone: String) -> Array[String]:
	var out: Array[String] = []
	var stack := [skel.find_bone(bone)]
	while not stack.is_empty():
		var b: int = stack.pop_back()
		out.append(skel.get_bone_name(b))
		stack.append_array(skel.get_bone_children(b))
	return out
