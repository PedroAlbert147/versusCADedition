extends Node3D

## Conditionals: the watch, the delay and penalty, `them`, each trigger, what they cover, `and`,
## `until` and `wait until`.

var sim := Simulation.new()
var ana: SimCharacter
var bruno: SimCharacter
var events := []
var out := []


func _ready() -> void:
	add_child(sim)
	var map: Node = preload("res://maps/test_house.tscn").instantiate()
	await sim.load_map(map)
	map.free()
	sim.event.connect(func(e): events.append(e))
	ana = sim.add_character("Ana", Vector3(3, 0, 4), Color.RED)
	bruno = sim.add_character("Bruno", Vector3(3.7, 0, 4), Color.BLUE)

	_reset()
	var guard := ActionOrder.new("block")
	sim.order(bruno, _if_hit([], [guard]))
	_run(2)
	var early := guard.landed
	_run(1)
	_check("A block in `otherwise` is up at 0.3 s, not 0.2 s", not early and guard.landed)
	_run(20)
	_check("With no hit, the queue ends after `otherwise`", bruno.idle() and not bruno.watching())

	var other := WaitOrder.new(5.0)
	var counter := ActionOrder.new("punch", Order.THEM)
	var after := WaitOrder.new(2.0)
	var hit := _hit_on(func(): return [_if_hit([counter], [other]), after],
		func(): return [])
	other = hit[0].otherwise[0]
	counter = hit[0].branches[0].orders[0]
	after = hit[1]
	_check("A covered hit fires the trigger and doesn't interrupt", _kinds().has("triggered") and not _kinds().has("interrupted"))
	_check("`otherwise` is dropped, the rest of the queue stays", other.cancelled and not bruno.queue.has(other) and bruno.queue[-1] == after)
	_check("The hit still stuns and wounds", bruno.stunned() and not bruno.body.wounds.is_empty())
	_check("`them` is whoever hit", counter.target == ana.id)
	_check("The branch rolls at -1", counter.penalty == 1)
	var ticks := 0
	while not counter.started and ticks < 30:
		_run(1)
		ticks += 1
	_check("The branch starts when the stun ends plus 0.1 s", ticks == 10)
	_run(12)
	_check("After the branch the queue carries on", after.started and not after.cancelled)

	_hit_on(func(): return [_if_hit([WaitOrder.new(3.0)], [WaitOrder.new(5.0)])], func(): return [])
	_run(12)
	events.clear()
	sim.interrupt(bruno, "sight", { target = ana.id })
	_check("Once fired, it watches no more", not bruno.watching() and _kinds().has("interrupted"))

	_hit_on(func(): return [WaitOrder.new(3.0), _if_hit([], [WaitOrder.new(5.0)])], func(): return [])
	_check("A conditional not reached yet covers nothing", _kinds().has("interrupted") and bruno.queue.is_empty())

	_hit_on(func(): return [IfOrder.new([{ when = [{ on = "hits", who = bruno.id }], orders = [] }], [WaitOrder.new(5.0)])], func(): return [])
	_check("A hit from someone the trigger doesn't name interrupts", _kinds().has("interrupted"))

	_hit_on(func(): return [_if_hit([], [WaitOrder.new(5.0)])], func(): bruno.hit_at = sim.time)
	_check("A hit within the cooldown doesn't fire it", bruno.watching() and not _kinds().has("triggered"))

	_reset()
	sim.order(bruno, _if_hit([ActionOrder.new("punch", Order.THEM)], [WalkOrder.new(Vector3(6, 0, 4))]))
	sim.order(bruno, ActionOrder.new("block"))
	_run(3)
	sim.interrupt(bruno, "sight", { target = ana.id })
	var steps: Array = events.filter(func(e): return e.kind == "interrupted")[0].cancelled
	_check("Another interrupt gives the whole conditional back", bruno.queue.is_empty()
		and steps.map(func(s): return s.type) == ["if", "action"]
		and steps[0].otherwise.map(func(s): return s.type) == ["walk"]
		and steps[0].branches[0].steps[0].target == Order.THEM)

	_reset()
	sim.order(bruno, _if_hit([], [WaitOrder.new(2.0)]))
	sim.order(bruno, WaitOrder.new(1.0))
	var plan := bruno.steps(sim)
	_check("Estimates follow `otherwise`, delay included", absf(plan[-1].ends - 3.1) < 0.001)
	bruno.snapshot(sim)

	_triggers()

	var failed := out.filter(func(c): return not c).size()
	print("Conditional test: %d/%d passed" % [out.size() - failed, out.size()])


func _triggers() -> void:
	var lands := []
	for who in [[ana, bruno], [bruno, ana]]:
		for n in [1, 2]:
			_reset()
			var up := ActionOrder.new("block")
			var when := [_c("attacks")] if n == 1 else [_c("attacks"), _c("see")]
			sim.order(who[1], IfOrder.new([{ when = when, orders = [up] }], [WaitOrder.new(5.0)]))
			_run(5)
			sim.order(who[0], ActionOrder.new("kick", who[1].id))
			var ticks := 0
			while not up.landed and ticks < 20:
				_run(1)
				ticks += 1
			lands.append([ticks, _attack().get("defence") != null])
	_check("Reaction block: up 0.3 s after the kick starts, 0.4 s with two conditions, whoever runs first",
		lands.map(func(l): return l[0]) == [3, 4, 3, 4])
	_run(4)

	var contested := []
	for action in ["punch", "kick"]:
		_reset()
		sim.order(bruno, IfOrder.new([{ when = [_c("attacks")], orders = [ActionOrder.new("block")] }], [WaitOrder.new(5.0)]))
		_run(5)
		sim.order(ana, ActionOrder.new(action, bruno.id))
		_run(5)
		contested.append(_attack().has("defence"))
	_check("A reaction block stops a kick, not a punch", contested == [false, true])

	_reset()
	bruno.facing = 0.0
	bruno.seen.clear()
	sim.order(bruno, IfOrder.new([{ when = [_c("attacks")], orders = [ActionOrder.new("block")] }], [WaitOrder.new(5.0)]))
	_run(2)
	sim.order(ana, ActionOrder.new("kick", bruno.id))
	_run(2)
	_check("An attack from behind doesn't fire `attacks me`", not _kinds().has("triggered"))

	_check("`I spot someone` fires and covers the sight interrupt", _appear([_c("spot")]) == ["triggered"])
	_check("`I spot Ana` too", _appear([_c("spot", ana.id)]) == ["triggered"])
	_check("Someone the trigger doesn't name still interrupts", _appear([_c("spot", bruno.id)]) == ["interrupted"])
	_check("A trigger about something else still interrupts", _appear([_c("hits")]) == ["interrupted"])
	_check("`I see Ana` fires and covers it", _appear([_c("see", ana.id)]) == ["triggered"])
	_check("`I spot` doesn't fire for someone seen moments ago", _appear([_c("spot")], false) == [])
	_check("...but `I see` does", _appear([_c("see")], false) == ["triggered"])
	_check("`and`: spotted, but not in reach, doesn't fire or interrupt",
		_appear([_c("spot"), _c("reach")], true, 3.0) == [])
	_check("`and`: spotted and in reach fires", _appear([_c("spot"), _c("reach")]) == ["triggered"])

	_check("In reach: true at 1.3 m", _state("reach", 1.3))
	_check("In reach: false at 1.4 m", not _state("reach", 1.4))
	_check("Out of reach at 1.4 m, not at 1.3 m", _state("out_of_reach", 1.4) and not _state("out_of_reach", 1.3))
	_check("Unseen: out of sight, but neither in nor out of reach", _state("unseen", 1.0, false)
		and not _state("reach", 1.0, false) and not _state("out_of_reach", 1.0, false))
	_check("Seen: not out of sight", not _state("unseen", 1.0))

	_reset()
	var punch := ActionOrder.new("punch", Order.THEM)
	sim.order(bruno, IfOrder.new([{ when = [_c("reach", ana.id)], orders = [punch] }], [WalkOrder.new(Vector3(6, 0, 4))]))
	_run(2)
	_check("A state already true fires at once: the punch starts after 0.1 s", punch.started
		and absf(punch.elapsed - 0.1) < 0.001 and bruno.pos.is_equal_approx(Vector3(3.7, 0, 4)))
	_check("`them` is the last one named", punch.target == ana.id)
	_run(10)

	_reset()
	var second := WaitOrder.new(3.0)
	sim.order(bruno, IfOrder.new([{ when = [_c("unseen", ana.id)], orders = [WaitOrder.new(3.0)] },
		{ when = [_c("see", ana.id)], orders = [second] }, { when = [_c("reach", ana.id)], orders = [WaitOrder.new(3.0)] }], []))
	_run(5)
	_check("The first true branch runs", bruno.queue == [second])

	_reset()
	var next := WaitOrder.new(3.0)
	ana.pos = Vector3(6.5, 0, 5.5)
	bruno.facing = 0.0
	var walk := WalkOrder.new(Vector3(6, 0, 4))
	sim.order(bruno, IfOrder.until([walk], [_c("reach", ana.id)]))
	sim.order(bruno, next)
	_run(5)
	var walking := walk.started and not walk.done
	ana.pos = bruno.pos + Vector3(1, 0, 0)
	_run(2)
	_check("`walk until`: stops when it holds, and the queue carries on", walking and walk.cancelled and next.started)

	_reset()
	bruno.facing = 0.0
	bruno.seen.clear()
	sim.order(bruno, IfOrder.wait_until([_c("see", ana.id)]))
	_run(100)
	var held := not bruno.idle()
	var text: Dictionary = bruno.snapshot(sim)
	ana.pos = Vector3(4.7, 0, 4)
	_run(2)
	_check("`wait until` waits with no limit, then ends", held and is_finite(text.steps[-1].ends) and bruno.idle())

	_reset()
	sim.order(bruno, IfOrder.wait_until([_c("hits")], 1.0))
	_run(12)
	_check("`wait until ... for 1 s` gives up", bruno.idle())

	_reset()
	sim.order(bruno, IfOrder.wait_until([_c("attacks")]))
	_run(2)
	sim.interrupt(bruno, "sight", { target = ana.id })
	var step: Dictionary = events[-1].cancelled[0]
	_check("An interrupted `wait until` comes back whole", step.type == "if"
		and step.otherwise == [{ type = "wait", seconds = INF }] and step.branches[0].when == [_c("attacks")])


func _c(on: String, who := IfOrder.SOMEONE) -> Dictionary:
	return { on = on, who = who }


func _attack() -> Dictionary:
	for e in events:
		if e.kind == "attack":
			return e
	return {}


## Ana steps into Bruno's view while he watches for `when`; the kinds of reaction he had.
func _appear(when: Array, forgotten := true, distance := 1.0) -> Array:
	_reset()
	bruno.facing = 0.0
	bruno.seen.clear()
	sim.order(bruno, IfOrder.new([{ when = when, orders = [WaitOrder.new(1.0)] }], [WaitOrder.new(5.0)]))
	_run(2)
	if forgotten:
		bruno.last_seen.clear()
	ana.pos = bruno.pos + Vector3(distance, 0, 0)
	_run(1)
	return _kinds().filter(func(k): return k in ["triggered", "interrupted"])


## Whether a state about Ana holds for Bruno, at a distance, in view or behind him.
func _state(on: String, distance: float, seen := true) -> bool:
	_reset()
	ana.pos = bruno.pos - Vector3(distance, 0, 0)
	if not seen:
		bruno.facing = 0.0
		bruno.seen.clear()
	sim.order(bruno, IfOrder.new([{ when = [_c(on, ana.id)], orders = [WaitOrder.new(1.0)] }], [WaitOrder.new(5.0)]))
	_run(2)
	return _kinds().has("triggered")


func _if_hit(branch: Array, otherwise: Array) -> IfOrder:
	return IfOrder.new([{ when = [_c("hits")], orders = branch }], otherwise)


## Ana punches Bruno while he runs these orders, again from scratch until a punch hits; returns the orders.
func _hit_on(orders: Callable, before: Callable) -> Array:
	for i in 40:
		_reset()
		var list: Array = orders.call()
		for o in list:
			sim.order(bruno, o)
		before.call()
		sim.order(ana, ActionOrder.new("punch", bruno.id))
		_run(2)
		if events.any(func(e): return e.kind == "attack" and e.result == "hit"):
			return list
	return []


func _reset() -> void:
	for c in [ana, bruno]:
		c.queue.clear()
		c.stun_left = 0.0
		c.hit_at = -INF
		c.body = Body.new()
		c.down = false
		c.set_look(null)
	ana.pos = Vector3(3, 0, 4)
	ana.facing = 0.0
	bruno.pos = Vector3(3.7, 0, 4)
	bruno.facing = PI
	ana.seen.assign([bruno.id])
	bruno.seen.assign([ana.id])
	for c in [ana, bruno]:
		c.last_seen = { ana.id: sim.time, bruno.id: sim.time }
	events.clear()


func _check(what: String, ok: bool) -> void:
	out.append(ok)
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _kinds() -> Array:
	return events.map(func(e): return e.kind)


func _run(ticks: int) -> void:
	for i in ticks:
		sim._tick()
