extends Node3D

## Doors: actions from data, reach, the order a draft runs in, and a closed door stopping a walk.


func _ready() -> void:
	var sim := Simulation.new()
	add_child(sim)
	var map: Node = preload("res://maps/test_house.tscn").instantiate()
	await sim.load_map(map)
	map.free()
	var door: WorldObject = sim.objects["FrontDoor"]
	var out := []
	out.append(["The door starts closed", door.state.open == false])
	out.append(["Open fits a closed door", Actions.available(door, door.props(), Vector3(7, 0, 7.2)) == ["open"]])
	out.append(["Nothing reaches from 3 m away", Actions.available(door, door.props(), Vector3(7, 0, 5)).is_empty()])
	var opened := { FrontDoor = { open = true } }
	out.append(["A closed door blocks the route", not sim.reachable(Vector3(7, 0, 6), Vector3(7, 0, 11))])
	out.append(["After an open order the route goes through", sim.reachable(Vector3(7, 0, 6), Vector3(7, 0, 11), opened)])
	out.append(["A close order blocks the route again",
		not sim.reachable(Vector3(7, 0, 6), Vector3(7, 0, 11), { FrontDoor = { open = false } })])

	var ana := sim.add_character("Ana", Vector3(7, 0, 6), Color.RED)
	var hopeful := WalkOrder.new(Vector3(7, 0, 11))
	hopeful.changes = opened
	sim.order(ana, hopeful)
	await _run(sim, 40)
	out.append(["A walk expecting it open bumps into the closed door", ana.pos.z < 7.9 and ana.idle()])

	var w1 := WalkOrder.new(Vector3(7, 0, 7.2))
	var act := ActionOrder.new("open", "FrontDoor")
	act.after = w1
	var w2 := WalkOrder.new(Vector3(7, 0, 11))
	w2.after = act
	w2.changes = opened
	for o in [w1, act, w2]:
		sim.order(ana, o)
	var st := ana.steps(sim)
	out.append(["Estimates run in placement order", st[1].ends > st[0].ends and st[2].ends > st[1].ends])
	await _run(sim, 1)
	out.append(["The open waits for the walk", not act.started])
	await _run(sim, 20)
	out.append(["The door is open", door.state.open == true])
	out.append(["An open door lets sight through", door.body.collision_layer & WorldBuilder.LAYER_SIGHT == 0])
	await _run(sim, 50)
	out.append(["The walk through finishes in the yard", Vector2(ana.pos.x, ana.pos.z).distance_to(Vector2(7, 11)) < 0.05])

	sim.order(ana, ActionOrder.new("close", "FrontDoor"))
	await _run(sim, 15)
	out.append(["Closing from the yard fails: too far", door.state.open == true])

	var failed := 0
	for c in out:
		failed += 0 if c[1] else 1
		print("%s  %s" % ["PASS" if c[1] else "FAIL", c[0]])
	print("Door test: %d/%d passed" % [out.size() - failed, out.size()])


func _run(sim: Simulation, ticks: int) -> void:
	for i in ticks:
		sim._tick()
		await get_tree().physics_frame
