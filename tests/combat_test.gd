extends Node3D

## Punch and block: timing from priority and cost, reach plus leeway, the guard window, rolls.


func _ready() -> void:
	var sim := Simulation.new()
	add_child(sim)
	var map: Node = preload("res://maps/test_house.tscn").instantiate()
	await sim.load_map(map)
	map.free()
	var events := []
	sim.event.connect(func(e): events.append(e))
	var ana := sim.add_character("Ana", Vector3(3, 0, 4), Color.RED)
	var bruno := sim.add_character("Bruno", Vector3(3.7, 0, 4), Color.BLUE)
	bruno.facing = PI
	ana.seen.assign([bruno.id])
	bruno.seen.assign([ana.id])
	var out := []

	var punch := ActionOrder.new("punch", bruno.id)
	sim.order(ana, punch)
	_run(sim, 1)
	out.append(["Nothing lands before 0.2 s", _attacks(events).is_empty()])
	_run(sim, 1)
	out.append(["The punch lands at 0.2 s", _attacks(events).size() == 1])
	_run(sim, 8)
	out.append(["The punch ends at 1 s", ana.idle()])

	events.clear()
	sim.order(bruno, ActionOrder.new("block"))
	sim.order(ana, ActionOrder.new("punch", bruno.id))
	_run(sim, 10)
	var a: Dictionary = _attacks(events)[0]
	out.append(["A punch into a raised guard is contested", a.has("defence")])
	out.append(["The defender wins ties", (a.result == "blocked") == (a.defence >= a.attack)])

	events.clear()
	sim.order(ana, ActionOrder.new("punch", bruno.id))
	_run(sim, 1)
	sim.order(bruno, ActionOrder.new("block"))
	_run(sim, 9)
	out.append(["A guard raised too late doesn't contest", not _attacks(events)[0].has("defence")])

	events.clear()
	bruno.facing = 0.0
	sim.order(bruno, ActionOrder.new("block"))
	_run(sim, 3)
	sim.order(ana, ActionOrder.new("punch", bruno.id))
	_run(sim, 10)
	out.append(["An unseen attacker can't be blocked", not _attacks(events)[0].has("defence")])
	bruno.facing = PI

	events.clear()
	sim.order(ana, ActionOrder.new("punch", bruno.id))
	sim.order(bruno, WalkOrder.new(Vector3(6, 0, 4)))
	_run(sim, 10)
	out.append(["Walking away doesn't escape a punch", _attacks(events)[0].result != "out of reach"])

	bruno.tracks.move.clear()
	var hits := 0
	for i in 40:
		events.clear()
		bruno.pos = Vector3(3.7, 0, 4)
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		_run(sim, 10)
		hits += 1 if _attacks(events)[0].result == "hit" else 0
	out.append(["Uncontested punches mostly hit", hits >= 30])
	var total := 0
	for part in bruno.wounds:
		total += bruno.wounds[part]
	out.append(["Hits add up as wounds", total >= hits])

	bruno.pos = Vector3(3.7, 0, 4)
	ana.wounds.clear()
	events.clear()
	var hit := false
	for i in 30:
		if hit:
			break
		events.clear()
		bruno.tracks.move.clear()
		bruno.tracks.act.clear()
		bruno.pos = Vector3(3.7, 0, 4)
		var walk := WalkOrder.new(Vector3(3.7, 0, 6), ana.id, "Ana")
		sim.order(bruno, walk)
		sim.order(bruno, WaitOrder.new(5.0))
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		_run(sim, 2)
		hit = _attacks(events)[0].result == "hit"
		_run(sim, 8)
	var stop: Array = events.filter(func(e): return e.kind == "interrupted")
	out.append(["A hit interrupts: the queue is cleared", hit and bruno.tracks.move.is_empty() and bruno.tracks.act.is_empty()])
	out.append(["The cancelled steps come back for the draft", not stop.is_empty()
		and stop[0].cancelled.map(func(st): return st.type) == ["look", "walk"]])

	var pairs := 0
	var ok := true
	for i in 40:
		events.clear()
		ana.tracks.move.clear()
		bruno.tracks.move.clear()
		ana.pos = Vector3(3, 0, 4)
		bruno.pos = Vector3(3.7, 0, 4)
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		sim.order(bruno, ActionOrder.new("punch", ana.id))
		_run(sim, 2)
		var atk := _attacks(events)
		if atk.is_empty():
			continue
		pairs += 1
		ok = ok and atk[0].has("tiebreak") and (atk.size() == 1) == (atk[0].result == "hit")
		_run(sim, 8)
		ana.tracks.act.clear()
		bruno.tracks.act.clear()
	out.append(["Same-tick punches: tiebreak, and a hit first stops the other", pairs > 30 and ok])

	out.append(["Sight, setting on: someone new interrupts", _sight(sim, ana, bruno, events, true, true)])
	out.append(["Sight, setting off: no interrupt", not _sight(sim, ana, bruno, events, false, true)])
	out.append(["Sight: someone seen moments ago doesn't interrupt", not _sight(sim, ana, bruno, events, true, false)])

	var failed := 0
	for c in out:
		failed += 0 if c[1] else 1
		print("%s  %s" % ["PASS" if c[1] else "FAIL", c[0]])
	print("Combat test: %d/%d passed" % [out.size() - failed, out.size()])


## Bruno steps from behind Ana into her view while she has a queue; true if she was interrupted.
func _sight(sim: Simulation, ana: SimCharacter, bruno: SimCharacter, events: Array, setting: bool, forgotten: bool) -> bool:
	for c in [ana, bruno]:
		c.tracks.move.clear()
		c.tracks.act.clear()
	ana.set_look(null)
	ana.facing = 0.0
	ana.pos = Vector3(3, 0, 4)
	ana.stop_on_sight = setting
	bruno.pos = Vector3(1.5, 0, 4)
	_run(sim, 1)
	if forgotten:
		ana.last_seen.clear()
	events.clear()
	sim.order(ana, WaitOrder.new(5.0))
	bruno.pos = Vector3(4.5, 0, 4)
	_run(sim, 1)
	return events.any(func(e): return e.kind == "interrupted" and e.actor == ana.id and e.why == "sight")


func _attacks(events: Array) -> Array:
	return events.filter(func(e): return e.kind == "attack")


func _run(sim: Simulation, ticks: int) -> void:
	for i in ticks:
		sim._tick()
