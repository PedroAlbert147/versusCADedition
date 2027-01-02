extends Node3D

## Injuries in the simulation: passing out, waking, dying, treatment, the knife and what each player
## is told.

var sim := Simulation.new()
var ana: SimCharacter
var bruno: SimCharacter
var events := []
var failed := 0
var total := 0


func _ready() -> void:
	add_child(sim)
	var map: Node = preload("res://maps/test_house.tscn").instantiate()
	await sim.load_map(map)
	map.free()
	sim.rng.seed = 3
	sim.event.connect(func(e): events.append(e))
	ana = sim.add_character("Ana", Vector3(3, 0, 4), Color.RED)
	bruno = sim.add_character("Bruno", Vector3(3.7, 0, 4), Color.BLUE)

	_reset()
	bruno.stop_on_sight = false
	sim.order(bruno, WalkOrder.new(Vector3(6, 0, 4)))
	bruno.body.daze = 0.9
	_run(3)
	_check("A big daze knocks out and drops the queue", bruno.down and not bruno.body.awake and bruno.queue.is_empty())
	_check("Nobody waits for an unconscious player", not sim.waiting_for().has(bruno))
	_check("They see nobody and learn of no events but sounds", bruno.seen.is_empty() and sim.known_objects(bruno).is_empty()
		and events.all(func(e): return not e.to.has(bruno.id) or e.kind in Simulation.REACHES_OUT or e.t < 0.2))
	_check("Ana sees them fall", ana.seen.has(bruno.id) and _kinds(ana).has("collapses"))
	_check("A body on the floor doesn't block", not sim.blocked(ana, bruno.pos))
	var later := WaitOrder.new(1.0)
	sim.order(bruno, later)
	_run(100)
	_check("Orders given meanwhile wait", not later.started)
	var ticks := 0
	while not bruno.body.awake and ticks < 1000:
		_run(1)
		ticks += 1
	_check("They wake alone (%d s) and take time to stand" % (10 + ticks / 10), bruno.body.awake and bruno.down)
	_run(22)
	_check("Then stand and carry on", not bruno.down and later.started)

	_reset()
	_injure(bruno, "cut thigh artery")
	for i in 2400:
		_run(1)
	_check("An artery nobody treats kills", bruno.body.dead)
	_check("The clock no longer waits for the dead", not sim.waiting_for().has(bruno))
	_check("It leaves a trail of blood", sim.blood.size() > 20)
	_check("Dead and unconscious look the same", _look(bruno) == ["on the ground, not moving"])
	var check := ActionOrder.new("check", bruno.id)
	sim.order(ana, check)
	_run(21)
	var found: Array = events.filter(func(e): return e.kind == "checked")
	_check("Checking tells: no pulse", not found.is_empty() and found[0].found[0].contains("no pulse") and found[0].to == [ana.id])
	print(Autopsy.plain(bruno))
	_check("The report names the cause and the time", Autopsy.cause(bruno.body).what == "blood loss" and Autopsy.report(bruno).head.contains("deceased"))
	var blood := ana.body.blood
	ana.body.injure(sim.rng, Body.harm_named("cut", "leg", "cut thigh artery"), "cut", "left leg")
	_check("The outlook sees death coming and leaves the body as it was", Autopsy.report(ana).text.contains("will be dead")
		and ana.body.blood == blood and ana.body.events.size() == 1 and not ana.body.dead)

	_reset()
	_injure(bruno, "cut thigh artery")
	bruno.body.daze = 0.9
	_run(20)
	sim.order(ana, ActionOrder.new("bandage", bruno.id))
	_run(5)
	_check("Bandaging needs a bandage", _whys().has("no bandage"))
	ana.place(Items.make("bandage"))
	sim.order(ana, ActionOrder.new("bandage", bruno.id))
	_run(41)
	_check("A bandage takes 4 s, is used up and slows the bleeding", bruno.body.wounds[0].bandaged and ana.carried().is_empty() and bruno.body.bleeding() < 200)
	_run(3000)
	_check("Someone bandaged in time lives", bruno.body.awake)

	_reset()
	sim.order(ana, ActionOrder.new("stab", bruno.id))
	_run(2)
	_check("Stabbing needs a blade in hand", _whys().has("no blade in hand"))
	var knife := Items.make("knife")
	ana.place(knife)
	var draw := ActionOrder.new("draw")
	draw.item = knife.id
	sim.order(ana, draw)
	_run(10)
	_check("Drawing puts it in the hand", ana.hands.get("id") == knife.id)
	for i in 10:
		bruno.pos = Vector3(3.7, 0, 4)
		sim.order(ana, ActionOrder.new("stab", bruno.id))
		_run(10)
	_check("Stabs leave cuts", bruno.body.wounds.size() >= 6 and bruno.body.wounds.all(func(w): return w.kind == "cut"))
	sim.order(ana, ActionOrder.new("stow"))
	_run(10)
	_check("Stowing puts it back", ana.hands.is_empty() and ana.carried().has(knife))

	_check("Bare hands below Fighting 7: blocks cost only shallow arm cuts", _block_stabs(6, false) == ["shallow arm cut"])
	_check("Fighting 7 blocks clean", _block_stabs(7, false) == [])
	_check("Something in the hands blocks clean", _block_stabs(4, true) == [])

	var worked := [0, 0]
	for i in 200:
		for own in 2:
			_reset()
			var who: SimCharacter = [bruno, ana][own]
			_injure(who, "punctured liver")
			who.body.step(0.1)
			ana.place(Items.make("medic_kit"))
			var o := ActionOrder.new("treat", bruno.id) if own == 0 else ActionOrder.new("treat")
			o.started = true
			sim.do_treat(ana, o)
			worked[own] += 1 if who.body.wounds[0].treated else 0
	print("Treating a liver: %d%% on someone else, %d%% on oneself" % [worked[0] / 2, worked[1] / 2])
	_check("Surgery on oneself rarely works", worked[0] > 150 and worked[1] < 65 and worked[1] > 15)

	_reset()
	_injure(bruno, "broken shin")
	bruno.body.adrenaline = 0.0
	_run(1)
	_check("A broken leg slows the walk and shows", bruno.speed() < 0.5 and _look(bruno).has("limping"))
	var secret: Dictionary = bruno.public_snapshot(ana)
	var told := var_to_str(secret) + var_to_str(bruno.snapshot(sim))
	_check("Clients never get what a wound really is", not told.contains("shin") and not told.contains("flow") and not told.contains("loss"))
	var off := 0
	for i in 400:
		bruno.body.wounds[0].erase("doubt")
		ana.body.adrenaline = 1.0
		off += 1 if Signs.marks(ana, bruno)[0].look != Body.data().looks.blunt[3] else 0
	_check("Signs are sometimes off, mostly right (%d%% off)" % (off / 4), off > 20 and off < 160)
	ana.checked[bruno.id] = bruno.body.clock
	_check("After checking they are right", Signs.marks(ana, bruno)[0].look == Body.data().looks.blunt[3])

	_reset()
	bruno.down = true
	bruno.body.awake = false
	sim.order(ana, IfOrder.new([{ when = [{ on = "reach", who = IfOrder.SOMEONE }], orders = [ActionOrder.new("punch", Order.THEM)] }], [WaitOrder.new(0.5)]))
	_run(3)
	_check("`someone` isn't a body on the floor", not _kinds(ana).has("triggered"))
	_reset()
	_check("A bandage, a medic kit and a knife fit in the pockets", ["bandage", "medic_kit", "knife"].all(func(t): return ana.place(Items.make(t)) not in ["", "hands"]))
	print("Injury test: %d/%d passed" % [total - failed, total])


## The different wounds left by stabs that a guard stopped.
func _block_stabs(fighting: int, armed: bool) -> Array:
	var names := {}
	var blocked := 0
	for i in 200:
		_reset()
		bruno.stats.fighting = fighting
		ana.hands = Items.make("knife")
		if armed:
			bruno.hands = Items.make("knife")
		var guard := ActionOrder.new("block")
		sim.order(bruno, guard)
		_run(3)
		sim.resolve_attack(ana, ActionOrder.new("stab", bruno.id))
		var e: Dictionary = events.filter(func(x): return x.kind == "attack")[0]
		if e.result != "blocked":
			continue
		blocked += 1
		if bruno.stunned() or bruno.body.wounds.any(func(w): return not w.part.ends_with(" arm")):
			names["reached the body"] = true
		for w in bruno.body.wounds:
			names[w.name] = true
	bruno.stats.fighting = 4
	return names.keys() if blocked > 20 else ["too few blocks"]


func _injure(ch: SimCharacter, name: String) -> void:
	for kind in Body.data().harm:
		for part in Body.data().harm[kind]:
			for h in Body.data().harm[kind][part]:
				if h.name == name:
					ch.body.injure(sim.rng, h, kind, ("left " if part in ["arm", "leg"] else "") + part)


func _look(ch: SimCharacter) -> Array:
	return Signs.outside(ch)


func _whys() -> Array:
	return events.filter(func(e): return e.kind == "cant_act").map(func(e): return e.why)


func _kinds(ch: SimCharacter) -> Array:
	return events.filter(func(e): return e.to.has(ch.id)).map(func(e): return e.kind)


func _reset() -> void:
	for c in [ana, bruno]:
		c.queue.clear()
		c.watch = null
		c.stun_left = 0.0
		c.hit_at = -INF
		c.body = Body.new()
		c.down = false
		c.checked.clear()
		c.hands = {}
		c.pockets = Items.pockets_of(c.worn)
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


func _run(ticks: int) -> void:
	for i in ticks:
		sim._tick()


func _check(text: String, ok: bool) -> void:
	total += 1
	failed += 0 if ok else 1
	print("%s  %s" % ["PASS" if ok else "FAIL", text])
