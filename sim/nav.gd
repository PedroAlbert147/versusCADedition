class_name Nav
extends RefCounted

## The navmesh, baked from the movement collision of whatever is under a node, with every door
## closed; routes cross the doors a walker expects open.
## The server and every client bake the same one from the same map.

const CELL := 0.1
const BODY_RADIUS := 0.3
const REACH_TOLERANCE := 0.5
## Doors farther off the straight line than this (metres, plus twice its length) are not tried.
const DOOR_SEARCH := 20.0


static func bake(root: Node3D) -> NavigationMesh:
	var nav_map := root.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, CELL)
	NavigationServer3D.map_set_cell_height(nav_map, CELL)
	var nav := NavigationMesh.new()
	nav.cell_size = CELL
	nav.cell_height = CELL
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = WorldBuilder.LAYER_MOVEMENT | WorldBuilder.LAYER_NAV_BLOCK
	nav.agent_radius = BODY_RADIUS
	nav.agent_height = 1.7
	nav.agent_max_climb = 0.2
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, source, root)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	root.add_child(region)
	var probe := nav.vertices[0]
	while NavigationServer3D.map_get_iteration_id(nav_map) == 0 \
			or not NavigationServer3D.map_get_closest_point_owner(nav_map, probe).is_valid():
		await root.get_tree().physics_frame
	return nav


## A route that may cross doors: the navmesh treats every door as closed, and each door in `doors`
## (the ones the walker expects open) adds a crossing between its two sides. Empty if none arrives.
static func path(root: Node3D, from: Vector3, to: Vector3, doors: Array = []) -> PackedVector3Array:
	var map := root.get_world_3d().navigation_map
	var nodes: Array[Vector3] = [NavigationServer3D.map_get_closest_point(map, from),
		NavigationServer3D.map_get_closest_point(map, to)]
	var straight := from.distance_to(to)
	for d: WorldObject in doors:
		var c := d.point()
		if from.distance_to(c) + c.distance_to(to) <= straight * 2.0 + DOOR_SEARCH:
			for side in d.sides(BODY_RADIUS + 0.2):
				nodes.append(NavigationServer3D.map_get_closest_point(map, side))
	var n := nodes.size()
	var dist: Array[float] = []
	var prev: Array[int] = []
	var legs := {}
	var done: Array[bool] = []
	for i in n:
		dist.append(INF)
		prev.append(-1)
		done.append(false)
	dist[0] = 0.0
	while true:
		var u := -1
		for i in n:
			if not done[i] and dist[i] < INF and (u < 0 or dist[i] < dist[u]):
				u = i
		if u < 0 or u == 1:
			break
		done[u] = true
		for v in n:
			if done[v]:
				continue
			var leg: PackedVector3Array
			if u >= 2 and v == (u ^ 1):
				leg = PackedVector3Array([nodes[u], nodes[v]])
			else:
				leg = NavigationServer3D.map_get_path(map, nodes[u], nodes[v], true)
				if leg.is_empty() or leg[-1].distance_to(nodes[v]) > 0.1:
					continue
			var cost := dist[u] + Order.path_length(leg)
			if cost < dist[v]:
				dist[v] = cost
				prev[v] = u
				legs[v] = leg
	if dist[1] == INF:
		return PackedVector3Array()
	var chain: Array[int] = []
	var at := 1
	while at > 0:
		chain.push_front(at)
		at = prev[at]
	var out := PackedVector3Array([nodes[0]])
	for i in chain:
		var leg: PackedVector3Array = legs[i]
		out.append_array(leg.slice(1) if out[-1].is_equal_approx(leg[0]) else leg)
	return out


## Whether a walk from one point can end at another: the target must lie on the navmesh
## (within REACH_TOLERANCE) and a route must arrive there.
static func reachable(root: Node3D, from: Vector3, to: Vector3, doors: Array = []) -> bool:
	var map := root.get_world_3d().navigation_map
	if NavigationServer3D.map_get_closest_point(map, to).distance_to(to) > REACH_TOLERANCE:
		return false
	return not path(root, from, to, doors).is_empty()


static func random_near(root: Node3D, pos: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3:
	var map := root.get_world_3d().navigation_map
	var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf() * radius
	return NavigationServer3D.map_get_closest_point(map, pos + Vector3(offset.x, 0, offset.y))
