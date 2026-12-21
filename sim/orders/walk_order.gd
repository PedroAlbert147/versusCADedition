class_name WalkOrder
extends Order

var target: Vector3
var path := PackedVector3Array()
var next := 1
var look: Variant = null


## look: a point to face during this walk and after it; null faces the way it walks.
func _init(to: Vector3, look_at: Variant = null) -> void:
	target = to
	look = look_at
	track = "move"


func start(sim: Simulation, ch: SimCharacter) -> void:
	ch.look_target = look
	path = sim.find_path(ch.pos, target)
	if path.size() < 2:
		sim.emit_event("cant_reach", ch)
	else:
		sim.emit_event("walk", ch)


func describe() -> String:
	var text := "walk to x%.1f y%.1f h%.1f" % [target.x, target.z, target.y]
	if look != null:
		text += " facing x%.1f y%.1f" % [look.x, look.z]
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
		if sim.blocked(ch, pos):
			sim.emit_event("blocked", ch)
			return true
		ch.move_dir = pos - ch.pos
		ch.pos = pos
		budget -= move
		if ch.pos.distance_to(to) < 0.001:
			next += 1
	if next >= path.size():
		ch.move_dir = Vector3.ZERO
		if path.size() >= 2:
			sim.emit_event("arrive", ch)
		return true
	return false
