extends Node3D

# name, from, to, expected reachable
var cases := [
	["Upstairs window by the stairs", Vector3(3, 0, 4), Vector3(9, 3.2, 4), true],
	["Out to the yard: the front door is closed", Vector3(3, 0, 4), Vector3(16, 0, 4), false],
	["Near a wall (within the body radius)", Vector3(3, 0, 4), Vector3(4.85, 0, 4.8), true],
	["Top of the crate", Vector3(3, 0, 4), Vector3(8, 0.8, 5), false],
	["Inside the interior wall", Vector3(3, 0, 4), Vector3(5, 1.5, 2), false],
	["The roof", Vector3(3, 0, 4), Vector3(5, 6.4, 4), false],
	["Off the map", Vector3(3, 0, 4), Vector3(40, 0, 40), false],
]


func _ready() -> void:
	var sim := Simulation.new()
	add_child(sim)
	var map: Node = preload("res://maps/test_house.tscn").instantiate()
	await sim.load_map(map)
	map.free()
	var failed := 0
	for c in cases:
		var ok: bool = sim.reachable(c[1], c[2]) == c[3]
		failed += 0 if ok else 1
		print("%s  %s" % ["PASS" if ok else "FAIL", c[0]])
	var checks := _tracking(sim)
	for c in checks:
		failed += 0 if c[1] else 1
		print("%s  %s" % ["PASS" if c[1] else "FAIL", c[0]])
	var total := cases.size() + checks.size()
	print("Controls test: %d/%d passed" % [total - failed, total])


## Ana tracks Bruno, who walks east 0.14 m per tick; sight is set by hand.
func _tracking(sim: Simulation) -> Array:
	var ana := sim.add_character("Ana", Vector3(0, 0, 0), Color.RED)
	var bruno := sim.add_character("Bruno", Vector3(5, 0, 0), Color.BLUE)
	var out := []
	ana.set_look(bruno.id)
	var walk := func(ticks: int, in_view: bool):
		for i in ticks:
			bruno.pos.x += 0.14
			ana.seen.assign([bruno.id] if in_view else [])
			ana.update_tracking(sim, 0.1)
	walk.call(5, true)
	out.append(["Follows him while seen", ana.look_target.is_equal_approx(bruno.pos)])
	walk.call(5, false)
	out.append(["Brief block: keeps tracking", ana.track_id == bruno.id])
	out.append(["Brief block: turns where he was heading", absf(ana.look_target.x - bruno.pos.x) < 0.01])
	walk.call(1, true)
	out.append(["Seen again: locks back on", ana.look_target.is_equal_approx(bruno.pos)])
	walk.call(12, false)
	out.append(["Gone past the grace: stops tracking", ana.track_id == -1])
	out.append(["Gone past the grace: faces the last seen spot", is_equal_approx(ana.look_target.x, bruno.pos.x - 12 * 0.14)])
	ana.set_look(null)
	out.append(["A walk without a look ends it", ana.look_target == null and ana.track_id == -1])
	return out
