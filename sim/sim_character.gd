class_name SimCharacter
extends RefCounted

var id: int
var name: String
var color: Color
var pos: Vector3
var facing := 0.0
var look_point: Variant = null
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


func update_facing() -> void:
	if look_point != null:
		var d: Vector3 = look_point - pos
		if Vector2(d.x, d.z).length() > 0.05:
			facing = atan2(d.z, d.x)
	elif Vector2(move_dir.x, move_dir.z).length() > 0.0001:
		facing = atan2(move_dir.z, move_dir.x)


func snapshot() -> Dictionary:
	var plans := []
	for o in tracks.move:
		plans.append(o.plan(self))
	var queue := []
	for track in ["move", "act"]:
		if not tracks[track].is_empty():
			queue.append("%s: %s" % [track, ", then ".join(tracks[track].map(func(o): return o.describe()))])
	return {
		id = id, name = name, pos = pos, seen = seen.duplicate(), facing = facing, fov = 30.0 * stats.perception, color = color,
		plans = plans, queue = " | ".join(queue) if queue else "nothing",
	}
