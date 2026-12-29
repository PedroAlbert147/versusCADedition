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

	bruno.queue.clear()
	bruno.stun_left = 0.0
	var hits := 0
	for i in 40:
		events.clear()
		bruno.pos = Vector3(3.7, 0, 4)
		bruno.body.daze = 0.0
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		_run(sim, 10)
		hits += 1 if _attacks(events)[0].result == "hit" else 0
	out.append(["Uncontested punches mostly hit", hits >= 30])
	out.append(["Every hit leaves a wound", bruno.body.wounds.size() >= hits])

	bruno.pos = Vector3(3.7, 0, 4)
	events.clear()
	var hit := false
	for i in 30:
		if hit:
			break
		events.clear()
		_heal([ana, bruno])
		bruno.queue.clear()
		bruno.stun_left = 0.0
		bruno.pos = Vector3(3.7, 0, 4)
		var walk := WalkOrder.new(Vector3(3.7, 0, 6), ana.id, "Ana")
		sim.order(bruno, walk)
		sim.order(bruno, WaitOrder.new(5.0))
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		_run(sim, 2)
		hit = _attacks(events)[0].result == "hit"
		_run(sim, 8)
	var stop: Array = events.filter(func(e): return e.kind == "interrupted")
	out.append(["A hit interrupts: the queue is cleared", hit
		and bruno.queue.is_empty()])
	out.append(["The cancelled steps come back for the draft", not stop.is_empty()
		and stop[0].cancelled.map(func(st): return st.type) == ["look", "walk"]])

	var pairs := 0
	var ok := true
	for i in 40:
		events.clear()
		_heal([ana, bruno])
		ana.queue.clear()
		ana.stun_left = 0.0
		bruno.queue.clear()
		bruno.stun_left = 0.0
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
		ana.queue.clear()
		ana.stun_left = 0.0
		bruno.queue.clear()
		bruno.stun_left = 0.0
	out.append(["Same-tick punches: tiebreak, and a hit first stops the other", pairs > 30 and ok])

	out.append(["Sight, setting on: someone new interrupts", _sight(sim, ana, bruno, events, true, true)])
	out.append(["Sight, setting off: no interrupt", not _sight(sim, ana, bruno, events, false, true)])
	out.append(["Sight: someone seen moments ago doesn't interrupt", not _sight(sim, ana, bruno, events, true, false)])

	_reset(ana, bruno)
	sim.order(ana, ActionOrder.new("punch", bruno.id))
	_run(sim, 2)
	sim.interrupt(ana, "hit")
	var kept: bool = not ana.queue.is_empty() and ana.queue[0].action == "punch"
	_run(sim, 8)
	out.append(["A landed punch keeps its recovery through a hit", kept and ana.idle()])

	var stopped := []
	for i in 30:
		_reset(ana, bruno)
		ana.hit_at = sim.time - 0.5 if stopped.size() == 1 else -INF
		events.clear()
		sim.order(ana, WaitOrder.new(5.0))
		sim.order(bruno, ActionOrder.new("punch", ana.id))
		_run(sim, 2)
		if _attacks(events)[0].result == "hit":
			stopped.append(events.any(func(e): return e.kind == "interrupted" and e.actor == ana.id and e.why == "hit"))
			if stopped.size() == 2:
				break
		_run(sim, 8)
	_run(sim, 8)
	out.append(["A hit interrupts, but not within 1 s of the last one", stopped == [true, false]])

	_reset(ana, bruno)
	bruno.pos = Vector3(4.7, 0, 4)
	var far := ActionOrder.new("punch", bruno.id)
	sim.order(ana, far)
	_run(sim, 2)
	out.append(["A punch can start 0.5 m beyond reach plus leeway", not far.failed
		and not Actions.can_order("punch", ana.pos, Vector3(5.0, 0, 4))])
	events.clear()
	_run(sim, 8)
	_reset(ana, bruno)
	var near := ActionOrder.new("punch", bruno.id)
	bruno.pos = Vector3(4.7, 0, 4)
	sim.order(ana, near)
	_run(sim, 1)
	bruno.pos = Vector3(4.0, 0, 4)
	_run(sim, 1)
	var landed: Array = _attacks(events)
	_run(sim, 8)
	var stunned := []
	for i in 30:
		_reset(ana, bruno)
		events.clear()
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		_run(sim, 2)
		if _attacks(events)[0].result != "hit":
			_run(sim, 8)
			continue
		var counter := ActionOrder.new("punch", ana.id)
		sim.order(bruno, counter)
		var waited := 0
		while not counter.started and waited < 20:
			_run(sim, 1)
			waited += 1
		stunned = [bruno.stunned() == false, waited, ana.idle()]
		break
	out.append(["A hit stuns until the attacker's recovery ends", stunned.size() == 3 and stunned[1] == 9])
	_run(sim, 10)
	var freed := []
	for i in 40:
		_reset(ana, bruno)
		events.clear()
		sim.order(bruno, ActionOrder.new("block"))
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		_run(sim, 2)
		var atk: Array = _attacks(events)
		if atk.is_empty() or atk[0].result != "blocked":
			_run(sim, 10)
			continue
		_run(sim, 1)
		freed = [bruno.idle(), ana.idle()]
		_run(sim, 10)
		break
	out.append(["A block that holds frees the defender at once", freed == [true, false]])
	out.append(["...and lands if the target is in reach at impact", not landed.is_empty() and landed[-1].result != "out of reach"])
	_run(sim, 8)

	_reset(ana, bruno)
	bruno.pos = Vector3(3, 0, 6)
	for i in 3:
		sim.order(ana, ActionOrder.new("block"))
	var chained := _until_idle(sim, ana)
	out.append(["Three 1 s actions in a row take 3 s (%.1f)" % (chained * 0.1), chained == 30])
	for i in 5:
		sim.order(ana, WaitOrder.new(0.1))
	chained = _until_idle(sim, ana)
	out.append(["Five 0.1 s waits take 0.5 s (%.1f)" % (chained * 0.1), chained == 5])
	for x in [3.5, 4.0, 4.5, 5.0]:
		sim.order(ana, WalkOrder.new(Vector3(x, 0, 4)))
	sim.order(ana, ActionOrder.new("block"))
	chained = _until_idle(sim, ana)
	out.append(["Four 0.5 m walks and a block take 2.43 s, to the next tick (%.1f)" % (chained * 0.1), chained == 25])

	# The distance line's segments against what really happens to an attack on someone standing still.
	var true_line := true
	for action in ["punch", "kick"]:
		for gap in [0.7, 1.29, 1.31, 1.79, 1.81, 2.5]:
			_reset(ana, bruno)
			bruno.pos = ana.pos + Vector3(gap, 0, 0)
			events.clear()
			sim.order(ana, ActionOrder.new(action, bruno.id))
			_run(sim, 5)
			var tried := _attacks(events)
			var color: Color = ReachLine.segments(gap)[-1][2]
			var expected := ReachLine.FAR if tried.is_empty() else ReachLine.ORDERS if tried[0].result == "out of reach" else ReachLine.LANDS
			true_line = true_line and color == expected
	out.append(["The distance line's colours match where attacks land and can start", true_line])

	var failed := 0
	for c in out:
		failed += 0 if c[1] else 1
		print("%s  %s" % ["PASS" if c[1] else "FAIL", c[0]])
	print("Combat test: %d/%d passed" % [out.size() - failed, out.size()])


## Bruno steps from behind Ana into her view while she has a queue; true if she was interrupted.
func _sight(sim: Simulation, ana: SimCharacter, bruno: SimCharacter, events: Array, setting: bool, forgotten: bool) -> bool:
	for c in [ana, bruno]:
		c.queue.clear()
		c.stun_left = 0.0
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


func _until_idle(sim: Simulation, ch: SimCharacter) -> int:
	var ticks := 0
	while not ch.idle() and ticks < 100:
		_run(sim, 1)
		ticks += 1
	return ticks


func _heal(who: Array) -> void:
	for c in who:
		c.body = Body.new()
		c.down = false


func _reset(ana: SimCharacter, bruno: SimCharacter) -> void:
	_heal([ana, bruno])
	for c in [ana, bruno]:
		c.queue.clear()
		c.stun_left = 0.0
		c.hit_at = -INF
	ana.pos = Vector3(3, 0, 4)
	ana.facing = 0.0
	bruno.pos = Vector3(3.7, 0, 4)
	bruno.facing = PI
	ana.seen.assign([bruno.id])
	bruno.seen.assign([ana.id])


func _attacks(events: Array) -> Array:
	return events.filter(func(e): return e.kind == "attack")


func _run(sim: Simulation, ticks: int) -> void:
	for i in ticks:
		sim._tick()
