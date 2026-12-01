class_name SceneBaker
extends RefCounted
## Outils de cuisson partagés par les constructeurs de zones (extérieur, crypte).

## Fusionne tous les maillages décoratifs d'un groupe, par cellule de `cell` mètres et par matériau.
## Les instances de modèles sources sont supprimées (sinon le .scn les ré-instancierait au chargement
## et tout serait dessiné deux fois) ; leurs corps physiques sont conservés, déplacés dans le groupe.
static func freeze(group: Node3D, cell := 0.0, skip: Array = [], vis_end := 160.0) -> void:
	var buckets := {}
	for mi in group.find_children("*", "MeshInstance3D", true, false):
		if _under_any(mi, skip) or String(mi.name).begins_with("Merged"):
			continue
		var gp: Vector3 = (mi as Node3D).global_position
		var key := Vector2i(floori(gp.x / cell), floori(gp.z / cell)) if cell > 0.0 else Vector2i.ZERO
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(mi)
	for key in buckets:
		var list: Array = buckets[key]
		var out := MeshInstance3D.new()
		out.name = "Merged_%d_%d" % [key.x, key.y]
		out.mesh = BuildingBuilder.merge_list(list, group)
		out.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		out.visibility_range_end = vis_end
		out.visibility_range_end_margin = 6.0
		for mi in list:
			if not is_instance_valid(mi):
				continue
			var inst: Node = mi
			while inst != group and inst.scene_file_path.is_empty():
				inst = inst.get_parent()
			if inst == group:
				mi.free()
				continue
			for body in inst.find_children("*", "CollisionObject3D", true, false):
				var xf: Transform3D = (body as Node3D).global_transform
				body.get_parent().remove_child(body)
				inst.get_parent().add_child(body)
				(body as Node3D).global_transform = xf
			inst.free()
		group.add_child(out)

static func _under_any(n: Node, roots: Array) -> bool:
	for r in roots:
		if r != null and (r == n or (r as Node).is_ancestor_of(n)):
			return true
	return false

static func bake_navigation(region: Node3D, filter: AABB) -> NavigationMesh:
	var nav := NavigationRegion3D.new()
	nav.name = "Navigation"
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.3   # portes de 1,2 m : l'érosion à 0,35 coupait certains intérieurs
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.35
	nm.agent_max_slope = 40.0
	nm.cell_size = 0.3
	nm.cell_height = 0.2
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.region_min_size = 4.0
	nm.filter_baking_aabb = filter
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, region)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	nav.navigation_mesh = nm
	region.add_child(nav)
	return nm

static func own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		if c.has_meta("runtime"):
			continue
		c.owner = owner_node
		if c.scene_file_path.is_empty():
			own(c, owner_node)

static func count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += count(c)
	return k
