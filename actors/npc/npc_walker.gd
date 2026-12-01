class_name NpcWalker
extends CharacterMotor
## PNJ marcheur (étape 3 : navigation seulement, pas d'IA). Suit un chemin calculé sur le
## maillage de navigation de la zone vers un point d'activité, à pied, avec le même moteur,
## les mêmes animations et la même IK que le joueur. Détecte et corrige les blocages.
## L'IA (besoins, horaires, décisions) arrivera à l'étape 6 et pilotera `go_to`.

signal arrived(target: Vector3)

const ARRIVE_DIST := 0.6
const WALK_INTENT := 0.5        # sous le seuil de marche : vraie marche, pas de trottinement
const STUCK_TIME := 1.6

var agent: NavigationAgent3D
var walking := false
var stuck_events := 0
var repaths := 0
var _target := Vector3.ZERO
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO

func _ready() -> void:
	collision_layer = 1 << 1
	collision_mask = 1
	agent = NavigationAgent3D.new()
	agent.name = "Agent"
	agent.path_desired_distance = 0.7
	agent.target_desired_distance = ARRIVE_DIST
	agent.radius = 0.35
	agent.height = 1.8
	agent.path_max_distance = 2.0
	# Chemin par le milieu des passages (portes de 1,2 m) plutôt qu'au ras des jambages.
	agent.path_postprocessing = NavigationPathQueryParameters3D.PATH_POSTPROCESSING_EDGECENTERED
	add_child(agent)

func go_to(target: Vector3) -> void:
	_target = target
	agent.target_position = target
	walking = true
	_stuck_t = 0.0
	_last_pos = global_position

func _physics_process(delta: float) -> void:
	if walking:
		_steer(delta)
	else:
		intent.move = Vector3.ZERO
	super(delta)

func _steer(delta: float) -> void:
	if agent.is_navigation_finished() or global_position.distance_to(_target) < ARRIVE_DIST:
		walking = false
		intent.move = Vector3.ZERO
		arrived.emit(_target)
		return
	var next := agent.get_next_path_position()
	var to := next - global_position
	to.y = 0.0
	intent.move = to.normalized() * WALK_INTENT if to.length() > 0.05 else Vector3.ZERO
	# Blocage : presque immobile alors qu'on veut avancer -> nouveau calcul de chemin,
	# puis petit pas de côté si le blocage persiste.
	if global_position.distance_to(_last_pos) < 0.25 * delta:
		_stuck_t += delta
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
	_last_pos = global_position
	if _stuck_t > STUCK_TIME:
		stuck_events += 1
		repaths += 1
		_stuck_t = 0.0
		agent.target_position = _target
		var side := Vector3(-to.z, 0, to.x).normalized() * (1.0 if stuck_events % 2 == 0 else -1.0)
		global_position += side * 0.3
