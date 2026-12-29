class_name Perception

## Sight by 3D raycasts inside a vision cone; sound muffled by every surface it crosses.

const EYE := 1.6
const BODY_POINTS := [0.2, 1.0, 1.6]
const DOWN_POINTS := [0.25]
const SIGHT_RANGE := 30.0
const HEARING_THRESHOLD := 15.0

static var _materials := {}


static func materials() -> Dictionary:
	if _materials.is_empty():
		_materials = JSON.parse_string(FileAccess.get_file_as_string("res://data/materials.json"))
	return _materials


static func in_cone(pos: Vector3, facing: float, fov: float, point: Vector3) -> bool:
	var d := Vector2(point.x - pos.x, point.z - pos.z)
	if d.length() > SIGHT_RANGE:
		return false
	return d.length() < 0.01 or absf(angle_difference(facing, d.angle())) <= deg_to_rad(fov) / 2


static func can_see(space: PhysicsDirectSpaceState3D, pos: Vector3, facing: float, fov: float, target: Vector3, heights := BODY_POINTS) -> bool:
	var eye := pos + Vector3(0, EYE, 0)
	for h in heights:
		var p: Vector3 = target + Vector3(0, h, 0)
		if in_cone(pos, facing, fov, p) and space.intersect_ray(
				PhysicsRayQueryParameters3D.create(eye, p, WorldBuilder.LAYER_SIGHT)).is_empty():
			return true
	return false


## Whether an object is in view: some point of it in the cone with nothing else in the way.
static func can_see_object(space: PhysicsDirectSpaceState3D, pos: Vector3, facing: float, fov: float, obj: WorldObject) -> bool:
	var eye := pos + Vector3(0, EYE, 0)
	for h in [0.3, 0.5, 0.9]:
		var p := Vector3(obj.centre.x, lerpf(obj.base, obj.top, h), obj.centre.y)
		if not in_cone(pos, facing, fov, p):
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, p, WorldBuilder.LAYER_SIGHT)
		if obj.body:
			query.exclude = [obj.body.get_rid()]
		if space.intersect_ray(query).is_empty():
			return true
	return false


## Where sight stops at eye level across the cone, one point per ray.
static func cone_outline(space: PhysicsDirectSpaceState3D, pos: Vector3, facing: float, fov: float, rays: int) -> PackedVector3Array:
	var eye := pos + Vector3(0, EYE, 0)
	var half := deg_to_rad(fov) / 2
	var out := PackedVector3Array()
	for i in rays + 1:
		var a := facing - half + 2 * half * i / rays
		var to := eye + Vector3(cos(a), 0, sin(a)) * SIGHT_RANGE
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, WorldBuilder.LAYER_SIGHT))
		out.append(hit.position if hit else to)
	return out


## Total muffling of every surface between two points.
static func muffle(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> float:
	var total := 0.0
	var query := PhysicsRayQueryParameters3D.create(from, to, WorldBuilder.LAYER_MOVEMENT | WorldBuilder.LAYER_SIGHT)
	for i in 16:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		total += materials().get(hit.collider.get_meta("material", ""), {}).get("muffle", 20.0)
		query.exclude += [hit.rid]
	return total


## Sound level at the listener: loudness at 1 m, minus distance falloff and muffling.
static func hearing_level(space: PhysicsDirectSpaceState3D, source: Vector3, loudness: float, ear: Vector3) -> Dictionary:
	var m := muffle(space, source, ear)
	return { level = loudness - 20.0 * log(maxf(source.distance_to(ear), 1.0)) / log(10.0) - m, muffled = m > 0 }
