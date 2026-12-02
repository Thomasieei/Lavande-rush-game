class_name ButtonPainter
extends Control
## Dessine un groupe de TouchButton en passes regroupées (formes, icônes de l'atlas commun,
## voiles, textes) et seulement quand l'aspect d'un bouton change : quelques appels de dessin
## pour tout le groupe, aucun redessin à l'arrêt.

var buttons: Array = []
var _last_sig := ""

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var moving := false
	var sig := ""
	for b in buttons:
		moving = b.animate(delta) or moving
		sig += b.signature()
	if moving or sig != _last_sig:
		_last_sig = sig
		queue_redraw()

func _draw() -> void:
	var vis := buttons.filter(func(b): return b.is_visible_in_tree())
	var centers := vis.map(func(b): return b.center_in(self))
	for i in vis.size():
		vis[i].paint_shapes(self, centers[i])
	for i in vis.size():
		vis[i].paint_icon(self, centers[i])
	for i in vis.size():
		vis[i].paint_overlay(self, centers[i])
	for i in vis.size():
		vis[i].paint_text(self, centers[i])
