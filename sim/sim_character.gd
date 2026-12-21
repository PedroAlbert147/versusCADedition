class_name SimCharacter
extends RefCounted

var id: int
var name: String
var color: Color
var pos: Vector3
var facing := 0.0
var look_target: Variant = null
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


func idle() -> bool:
	return tracks.move.is_empty() and tracks.act.is_empty()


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


func snapshot() -> Dictionary:
	var plans := []
	var looks := []
	var from := pos
	for o in tracks.move:
		plans.append(o.plan(self))
		if o.get("look") != null:
			looks.append([from, o.look])
		if o is WalkOrder:
			from = o.target
	var queue := []
	for track in ["move", "act"]:
		if not tracks[track].is_empty():
			queue.append("%s: %s" % [track, ", then ".join(tracks[track].map(func(o): return o.describe()))])
	return {
		id = id, name = name, pos = pos, seen = seen.duplicate(), facing = facing, fov = 30.0 * stats.perception, color = color,
		plans = plans, looks = looks, queue = " | ".join(queue) if queue else "nothing",
	}


## What another character may know when it sees this one.
func public_snapshot() -> Dictionary:
	return { id = id, name = name, pos = pos, facing = facing, color = color }
