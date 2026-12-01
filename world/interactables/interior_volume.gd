extends Area3D
## Volume intérieur d'un bâtiment ouvert au public. Quand le joueur y entre, la caméra raccourcit
## sa distance de vue : l'extérieur n'est plus visible qu'à travers portes et fenêtres, inutile
## de rendre la forêt et les collines (gros gain de triangles et d'appels de dessin à l'intérieur).

const INSIDE_FAR := 48.0
static var _inside := 0
static var _outside_far := 500.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 << 1
	monitorable = false
	body_entered.connect(_on_enter)
	body_exited.connect(_on_exit)

func _camera(body: Node) -> Camera3D:
	if body is Player and body.camera_rig:
		return body.camera_rig.camera
	return null

func _on_enter(body: Node) -> void:
	var cam := _camera(body)
	if cam == null:
		return
	if _inside == 0:
		_outside_far = cam.far
	_inside += 1
	cam.far = INSIDE_FAR

func _on_exit(body: Node) -> void:
	var cam := _camera(body)
	if cam == null:
		return
	_inside = maxi(_inside - 1, 0)
	if _inside == 0:
		cam.far = _outside_far

func _exit_tree() -> void:
	if get_overlapping_bodies().any(func(b): return b is Player):
		_inside = maxi(_inside - 1, 0)
