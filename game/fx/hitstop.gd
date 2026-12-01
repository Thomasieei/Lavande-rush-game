class_name Hitstop
extends Node
## Arrêt sur image très bref à l'impact (sensation de poids) : le temps de jeu ralentit
## pendant quelques images affichées puis revient à 1. Compté en images (pas en secondes)
## pour ne jamais rester bloqué, quel que soit le rythme d'affichage ; plafonné à 6 images.

static var _node: Hitstop
var _frames_left := 0

static func request(duration: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	if _node == null or not is_instance_valid(_node):
		_node = Hitstop.new()
		_node.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(_node)
	_node._frames_left = maxi(_node._frames_left, clampi(int(round(duration * 60.0)), 1, 6))
	Engine.time_scale = 0.08

func _process(_d: float) -> void:
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left == 0:
			Engine.time_scale = 1.0
