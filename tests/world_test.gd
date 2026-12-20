extends Node3D

const S := WorldBuilder.LAYER_SIGHT
const M := WorldBuilder.LAYER_MOVEMENT

# name, from, to (x, height, y in metres), layer mask, expected clear
var checks := [
	["Ground floor can't see through the upper slab", Vector3(7, 1.6, 4), Vector3(7, 4.8, 5), S, false],
	["Upstairs sees down the stairwell", Vector3(6, 4.8, 0.8), Vector3(2, 2.2, 1.0), S, true],
	["Upstairs sees the yard through the window", Vector3(9.4, 4.8, 4), Vector3(16, 0.5, 4), S, true],
	["Upstairs can't see the yard through a wall", Vector3(9.4, 4.8, 1.5), Vector3(16, 0.5, 1.5), S, false],
	["Window blocks walking", Vector3(9.4, 4.8, 4), Vector3(16, 0.5, 4), M, false],
	["Sight passes the doorway", Vector3(3, 1.6, 4), Vector3(7, 1.6, 4), S, true],
	["Interior wall blocks sight", Vector3(3, 1.6, 2.5), Vector3(7, 1.6, 2.5), S, false],
	["Crate blocks a low ray", Vector3(6.5, 0.5, 5), Vector3(8.5, 0.5, 5), S, false],
	["Crate doesn't block eye level", Vector3(6.5, 1.6, 5), Vector3(8.5, 1.6, 5), S, true],
]


func _ready() -> void:
	var map := preload("res://maps/test_house.tscn").instantiate()
	var chunks := WorldBuilder.build(map, self)
	map.free()
	print("Chunks: ", chunks.keys())
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var failed := 0
	for c in checks:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(c[1], c[2], c[3]))
		var ok: bool = hit.is_empty() == c[4]
		if not ok:
			failed += 1
		print("%s  %s%s" % ["PASS" if ok else "FAIL", c[0], "" if hit.is_empty() else " (hit %s)" % hit.collider.name])
	print("World test: %d/%d passed" % [checks.size() - failed, checks.size()])
