class_name Nav
extends RefCounted

## The navmesh, baked from the movement collision of whatever is under a node.
## The server and every client bake the same one from the same map.

const CELL := 0.1
const BODY_RADIUS := 0.3
const REACH_TOLERANCE := 0.5


static func bake(root: Node3D) -> NavigationMesh:
	var nav_map := root.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, CELL)
	NavigationServer3D.map_set_cell_height(nav_map, CELL)
	var nav := NavigationMesh.new()
	nav.cell_size = CELL
	nav.cell_height = CELL
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = WorldBuilder.LAYER_MOVEMENT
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


static func path(root: Node3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	var map := root.get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(map, from, NavigationServer3D.map_get_closest_point(map, to), true)


## Whether a walk from one point can end at another: the target must lie on the navmesh
## (within REACH_TOLERANCE) and a path must arrive there.
static func reachable(root: Node3D, from: Vector3, to: Vector3) -> bool:
	var map := root.get_world_3d().navigation_map
	var end := NavigationServer3D.map_get_closest_point(map, to)
	if end.distance_to(to) > REACH_TOLERANCE:
		return false
	var p := NavigationServer3D.map_get_path(map, NavigationServer3D.map_get_closest_point(map, from), end, true)
	return not p.is_empty() and p[-1].distance_to(end) < 0.1


static func random_near(root: Node3D, pos: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3:
	var map := root.get_world_3d().navigation_map
	var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf() * radius
	return NavigationServer3D.map_get_closest_point(map, pos + Vector3(offset.x, 0, offset.y))
