class_name FootIK
extends Node
## Adaptation des pieds au terrain (pentes, marches, bords) par TwoBoneIK3D natif (Godot 4.7).
## Principe : sous chaque pied, un rayon trouve le sol ; le bassin descend pour que le pied le
## plus bas touche, l'IK relève l'autre jambe. Actif au repos et à la marche, s'efface en course,
## en l'air et pendant les actions (là, l'animation d'origine prime). Coût : 2 rayons par image.

const MAX_PELVIS_DROP := 0.32
const MAX_FOOT_RAISE := 0.45
const ANKLE_HEIGHT := 0.085
const FADE_SPEED := 6.0

var motor: CharacterMotor
var skeleton: Skeleton3D
var ik: TwoBoneIK3D
var weight := 0.0
var pelvis_offset := 0.0      # descente visée du bassin (≤ 0)
var applied_pelvis := 0.0     # descente réellement appliquée au visuel par le moteur
var _targets: Array[Marker3D] = []
var _poles: Array[Marker3D] = []
var _corr: Array[float] = [0.0, 0.0]        # correction verticale appliquée par pied à l'image précédente
var _foot_bones := PackedInt32Array()
const SIDES := ["l", "r"]

func setup(owner_motor: CharacterMotor) -> void:
	motor = owner_motor
	skeleton = motor.visual.skeleton
	ik = TwoBoneIK3D.new()
	ik.name = "FootIK"
	skeleton.add_child(ik)
	ik.set_setting_count(2)
	for i in 2:
		var s: String = SIDES[i]
		var t := Marker3D.new()
		t.name = "FootTarget_" + s
		t.top_level = true
		motor.add_child(t)
		var pole := Marker3D.new()
		pole.name = "KneePole_" + s
		pole.top_level = true
		motor.add_child(pole)
		_targets.append(t)
		_poles.append(pole)
		ik.set_root_bone_name(i, "thigh_" + s)
		ik.set_middle_bone_name(i, "calf_" + s)
		ik.set_end_bone_name(i, "foot_" + s)
		ik.set_target_node(i, ik.get_path_to(t))
		ik.set_pole_node(i, ik.get_path_to(pole))
		_foot_bones.append(skeleton.find_bone("foot_" + s))
	ik.influence = 0.0
	process_priority = 50   # après l'arbre d'animation

func _process(delta: float) -> void:
	var speed := Vector2(motor.velocity.x, motor.velocity.z).length()
	var want := 1.0 if motor.is_on_floor() and motor.mode == CharacterMotor.Mode.GROUND and speed < 1.6 else 0.0
	weight = move_toward(weight, want, FADE_SPEED * delta)
	var base := motor.get_global_transform_interpolated().origin
	var space := motor.get_world_3d().direct_space_state
	var drops: Array[float] = [0.0, 0.0]
	var foot_pos: Array[Vector3] = []
	for i in 2:
		var final_pos := skeleton.global_transform * skeleton.get_bone_global_pose(_foot_bones[i]).origin
		var animated := final_pos - Vector3.UP * _corr[i] * ik.influence
		foot_pos.append(animated)
		var from := Vector3(animated.x, base.y + 0.6, animated.z)
		var q := PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * 1.2, 1, [motor.get_rid()])
		var hit := space.intersect_ray(q)
		drops[i] = clampf(hit.position.y - base.y, -MAX_PELVIS_DROP, MAX_FOOT_RAISE) if not hit.is_empty() else 0.0
	var target_pelvis := clampf(minf(minf(drops[0], drops[1]), 0.0), -MAX_PELVIS_DROP, 0.0) * weight
	pelvis_offset = lerpf(pelvis_offset, target_pelvis, 1.0 - exp(-14.0 * delta))
	var fwd := Vector3(sin(motor.facing), 0.0, cos(motor.facing))
	var applied := applied_pelvis
	for i in 2:
		# foot_pos inclut déjà la descente du bassin appliquée au visuel : on vise
		# « pied animé à plat + décalage du sol », soit + (sol - bassin appliqué).
		_corr[i] = maxf(0.0, drops[i] - applied) if weight > 0.0 else 0.0
		_targets[i].global_position = foot_pos[i] + Vector3.UP * _corr[i]
		_poles[i].global_position = foot_pos[i] + fwd * 1.2 + Vector3.UP * 0.6
	ik.influence = weight
