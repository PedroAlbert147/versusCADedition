extends Node3D

## The chances shown to players against what the simulation really rolls.

const TRIES := 3000

var sim := Simulation.new()
var ana: SimCharacter
var bruno: SimCharacter
var result := ""
var failed := 0
var total := 0


func _ready() -> void:
	add_child(sim)
	sim.rng.seed = 5
	sim.event.connect(func(e): result = e.get("result", result))
	ana = sim.add_character("Ana", Vector3(3, 0, 4), Color.RED)
	bruno = sim.add_character("Bruno", Vector3(3.7, 0, 4), Color.BLUE)
	ana.seen.assign([bruno.id])
	bruno.seen.assign([ana.id])
	for stats in [[4, 4, 0], [2, 8, 0], [8, 2, 0], [4, 4, 2]]:
		ana.stats.fighting = stats[0]
		bruno.stats.fighting = stats[1]
		var open := _hits(stats[2], false)
		var guarded := _hits(stats[2], true)
		var odds := Odds.table(sim, ana)
		_near("Punch, Fighting %d against %d, penalty %d" % stats, odds.punch[bruno.id][stats[2]], lerpf(open, guarded, Odds.GUARDED))
		if stats[2] == 0:
			_near("Block, Fighting %d against %d" % [stats[1], stats[0]], Odds.table(sim, bruno).block[ana.id][0], 1.0 - guarded)
	bruno.down = true
	_near("On the ground nobody guards", Odds.table(sim, ana).punch[bruno.id][0], 0.95)
	bruno.down = false
	var told := Odds.table(sim, ana)
	bruno.body.injure(sim.rng, Body.harm_named("blunt", "arm", "broken forearm"), "blunt", "left arm")
	_check("A rival's injuries don't change them", Odds.table(sim, ana) == told)
	ana.body.injure(sim.rng, Body.harm_named("cut", "torso", "punctured liver"), "cut", "torso")
	_check("Nor do they give away bleeding inside", Odds.table(sim, ana).treat[ana.id][0] > 0.8)
	print("Odds test: %d/%d passed" % [total - failed, total])


func _hits(penalty: int, guarded: bool) -> float:
	var hits := 0
	for i in TRIES:
		for c in [ana, bruno]:
			c.body = Body.new()
			c.queue.clear()
			c.stun_left = 0.0
		if guarded:
			var guard := ActionOrder.new("block")
			guard.landed = true
			bruno.queue.append(guard)
		var o := ActionOrder.new("punch", bruno.id)
		o.penalty = penalty
		sim.resolve_attack(ana, o)
		hits += 1 if result == "hit" else 0
	return float(hits) / TRIES


func _near(text: String, shown: float, real: float) -> void:
	_check("%s: shown %d%%, real %d%%" % [text, roundi(shown * 100), roundi(real * 100)], absf(shown - real) < 0.03)


func _check(text: String, ok: bool) -> void:
	total += 1
	failed += 0 if ok else 1
	print("%s  %s" % ["PASS" if ok else "FAIL", text])
