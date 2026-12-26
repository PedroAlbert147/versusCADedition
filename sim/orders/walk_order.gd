class_name WalkOrder
extends Order

var target: Vector3
var path := PackedVector3Array()
var next := 1
var look: Variant = null
var look_name := ""
## What earlier steps in the queue will have done to objects (name: properties), for planning.
var changes := {}
var _est_from := Vector3.INF
var _est_path := PackedVector3Array()


## look: a point or a character id to face during this walk and after it; null faces the way it walks.
func _init(to: Vector3, look_at: Variant = null, label := "") -> void:
	target = to
	look = look_at
	look_name = label


func start(sim: Simulation, ch: SimCharacter) -> void:
	ch.set_look(look)
	path = sim.find_path(ch.pos, target, changes)
	if path.size() < 2:
		sim.emit_event("cant_reach", ch)
	else:
		sim.emit_event("walk", ch)


func describe() -> String:
	var text := "walk to x%.1f y%.1f h%.1f" % [target.x, target.z, target.y]
	if look != null:
		text += " " + Order.look_text(look, look_name)
	return text


func plan(ch: SimCharacter) -> PackedVector3Array:
	if not started:
		return PackedVector3Array([target])
	var out := PackedVector3Array([ch.pos])
	out.append_array(path.slice(next))
	return out


func step(sim: Simulation, ch: SimCharacter, dt: float) -> bool:
	var budget := Simulation.WALK_SPEED * dt
	while budget > 0.0001 and next < path.size():
		var to := path[next]
		var move := minf(budget, ch.pos.distance_to(to))
		var pos := ch.pos.move_toward(to, move)
		if sim.blocked(ch, pos) or sim.door_between(ch.pos, pos):
			sim.emit_event("blocked", ch)
			spare = budget / Simulation.WALK_SPEED
			return true
		ch.move_dir = pos - ch.pos
		ch.pos = pos
		budget -= move
		if ch.pos.distance_to(to) < 0.001:
			next += 1
	if next >= path.size():
		ch.move_dir = Vector3.ZERO
		spare = budget / Simulation.WALK_SPEED
		if path.size() >= 2:
			sim.emit_event("arrive", ch)
		return true
	return false


func estimate(sim: Simulation, ch: SimCharacter, from: Vector3, facing: float) -> Array:
	var route: PackedVector3Array
	if started:
		route = plan(ch)
	else:
		if not from.is_equal_approx(_est_from):
			_est_from = from
			_est_path = sim.find_path(from, target, changes)
		route = _est_path
	var end_facing := facing
	if look is Vector3:
		end_facing = Order.turn_time(facing, target, look)[1]
	elif route.size() >= 2:
		var d := route[-1] - route[-2]
		end_facing = atan2(d.z, d.x)
	return [Order.path_length(route) / Simulation.WALK_SPEED, target, end_facing]
