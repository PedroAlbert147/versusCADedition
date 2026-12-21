extends Node3D

# Sight: name, viewer feet, facing (degrees), target feet, expected seen
var sight := [
	["Sees through the doorway", Vector3(3, 0, 4), 0.0, Vector3(8, 0, 4), true],
	["Doesn't see behind", Vector3(3, 0, 4), 180.0, Vector3(8, 0, 4), false],
	["Interior wall hides", Vector3(3, 0, 2.5), 0.0, Vector3(8, 0, 2.5), false],
	["Upstairs window sees the yard", Vector3(9.4, 3.2, 4), 0.0, Vector3(16, 0, 4), true],
	["Ground floor can't see upstairs", Vector3(7, 0, 6), -90.0, Vector3(7, 3.2, 4), false],
	["Upstairs sees down the stairwell", Vector3(6, 3.2, 0.8), 180.0, Vector3(2, 0.8, 1), true],
]
# Hearing: name, source feet, listener feet, expected heard
var hearing := [
	["Footsteps through the wooden floor", Vector3(7, 3.2, 4), Vector3(7, 0, 6), true],
	["Footsteps through a concrete wall", Vector3(3, 0, 2.5), Vector3(7, 0, 2.5), false],
	["Footsteps across the open yard", Vector3(14, 0, 12), Vector3(14, 0, 25), true],
]


func _ready() -> void:
	var map := preload("res://maps/test_house.tscn").instantiate()
	WorldBuilder.build(map, self)
	map.free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var failed := 0
	for c in sight:
		var got := Perception.can_see(space, c[1], deg_to_rad(c[2]), 120.0, c[3])
		failed += _report(c[0], got == c[4], "")
	for c in hearing:
		var h := Perception.hearing_level(space, c[1] + Vector3(0, 0.1, 0), Simulation.FOOTSTEP_LOUDNESS, c[2] + Vector3(0, Perception.EYE, 0))
		failed += _report(c[0], (h.level >= Perception.HEARING_THRESHOLD) == c[3], " (level %.1f)" % h.level)
	print("Perception test: %d/%d passed" % [sight.size() + hearing.size() - failed, sight.size() + hearing.size()])


func _report(what: String, ok: bool, extra: String) -> int:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, extra])
	return 0 if ok else 1
