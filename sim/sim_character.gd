class_name SimCharacter
extends RefCounted

var id: int
var name: String
var color: Color
var pos: Vector3
var facing := 0.0
var look_target: Variant = null
var track_id := -1
var track_seen := false
var track_last := Vector3.ZERO
var track_vel := Vector3.ZERO
var track_lost := 0.0
var move_dir := Vector3.ZERO
var stats := {
	force = 4, perception = 4, durability = 4, charisma = 4, intellect = 4,
	agility = 4, luck = 4, fighting = 4, aiming = 4,
}
var tracks := { move = [], act = [] }
var timer := Simulation.DECISION_TIME
var seen: Array[int] = []
var heard := {}
var step_clock := 0.0
var brain: Brain


func idle() -> bool:
	return tracks.move.is_empty() and tracks.act.is_empty()


## A look is a point (Vector3), a character to track (int id), or null to face the way it walks.
func set_look(look: Variant) -> void:
	track_id = look if look is int else -1
	track_seen = false
	track_lost = 0.0
	if look is int:
		look_target = null
	else:
		look_target = look


## A tracked character is followed while seen. Out of sight, the character keeps turning toward
## where it was heading (from what was seen) for TRACK_GRACE seconds, then faces the last seen spot.
func update_tracking(sim: Simulation, dt: float) -> void:
	if track_id < 0:
		return
	if seen.has(track_id):
		var now: Vector3 = sim.characters[track_id].pos
		track_vel = (now - track_last) / dt if track_seen and track_lost == 0.0 else Vector3.ZERO
		track_last = now
		track_seen = true
		track_lost = 0.0
		look_target = now
		return
	track_lost += dt
	if not track_seen:
		if track_lost > Simulation.TRACK_GRACE:
			track_id = -1
		return
	if track_lost <= Simulation.TRACK_GRACE:
		look_target = track_last + track_vel * track_lost
	else:
		look_target = track_last
		track_id = -1


## Turns toward the look target, or the walking direction, at a limited speed.
func update_facing(dt: float) -> void:
	var want: Variant = null
	if look_target != null:
		var d: Vector3 = look_target - pos
		if Vector2(d.x, d.z).length() > 0.05:
			want = atan2(d.z, d.x)
	elif Vector2(move_dir.x, move_dir.z).length() > 0.0001:
		want = atan2(move_dir.z, move_dir.x)
	if want != null:
		var diff := angle_difference(facing, want)
		facing += clampf(diff, -Simulation.TURN_SPEED * dt, Simulation.TURN_SPEED * dt)


func snapshot(sim: Simulation) -> Dictionary:
	var plans := []
	var looks := []
	var from := pos
	for o in tracks.move:
		plans.append(o.plan(self))
		var look: Variant = o.get("look")
		if look is int:
			look = look_target if o.started and look_target != null else null
		if look != null:
			looks.append([from, look])
		if o is WalkOrder:
			from = o.target
	var queue := []
	for track in ["move", "act"]:
		if not tracks[track].is_empty():
			queue.append("%s: %s" % [track, ", then ".join(tracks[track].map(func(o): return o.describe()))])
	return {
		steps = steps(sim), autopilot = brain != null,
		id = id, name = name, pos = pos, seen = seen.duplicate(), facing = facing, fov = 30.0 * stats.perception, color = color,
		plans = plans, looks = looks, queue = " | ".join(queue) if queue else "nothing",
	}


## Every queued order with its estimated seconds and where to label it (null for none).
func steps(sim: Simulation) -> Array:
	var out := []
	for track in ["move", "act"]:
		var at := pos
		var face := facing
		for o: Order in tracks[track]:
			var e: Array = o.estimate(sim, self, at, face)
			var label: Variant = null
			if o is WalkOrder:
				label = o.target
			elif o is LookOrder and o.look is Vector3:
				label = o.look
			out.append({ track = track, text = o.describe(), seconds = e[0], at = label })
			at = e[1]
			face = e[2]
	return out


## What another character may know when it sees this one.
func public_snapshot() -> Dictionary:
	return { id = id, name = name, pos = pos, facing = facing, color = color }
