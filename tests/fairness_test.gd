extends Node3D

## Two characters with the same plan strike first equally often, whoever joined first.

const DUELS := 600

var sim := Simulation.new()
var ana: SimCharacter
var bruno: SimCharacter
var first := -1


func _ready() -> void:
	add_child(sim)
	var map: Node = preload("res://maps/test_house.tscn").instantiate()
	await sim.load_map(map)
	map.free()
	sim.rng.seed = 1
	ana = sim.add_character("Ana", Vector3(3, 0, 12), Color.RED)
	bruno = sim.add_character("Bruno", Vector3(7, 0, 12), Color.BLUE)
	sim.event.connect(func(e):
		if e.kind == "attack" and e.result == "hit" and first < 0:
			first = e.actor)
	var failed := 0
	for conditional in [false, true]:
		var wins := [0, 0]
		for i in DUELS:
			var who := _duel(conditional)
			if who >= 0:
				wins[who] += 1
		var share: float = 100.0 * wins[0] / maxi(wins[0] + wins[1], 1)
		var ok := absf(share - 50.0) < 7.0
		failed += 0 if ok else 1
		print("%s  %s: Ana strikes first %d%% of the time" % ["PASS" if ok else "FAIL",
			"If in reach punch, otherwise walk" if conditional else "Walk up and punch", roundi(share)])
	print("Fairness test: %d/2 passed" % (2 - failed))


func _duel(conditional: bool) -> int:
	var gap := sim.rng.randf_range(3.0, 6.0)
	ana.pos = Vector3(3, 0, 12)
	bruno.pos = Vector3(3 + gap, 0, 12)
	ana.facing = 0.0
	bruno.facing = PI
	sim.impacts.clear()
	sim.happened.clear()
	for pair in [[ana, bruno], [bruno, ana]]:
		var me: SimCharacter = pair[0]
		var foe: SimCharacter = pair[1]
		me.queue.clear()
		me.body = Body.new()
		me.down = false
		me.watch = null
		me.stun_left = 0.0
		me.hit_at = -INF
		me.stop_on_sight = false
		me.set_look(foe.id)
		me.seen.assign([foe.id])
		var walk := WalkOrder.new(foe.pos + (me.pos - foe.pos).normalized() * 0.7, foe.id)
		var punch := ActionOrder.new("punch", foe.id)
		if conditional:
			sim.order(me, IfOrder.new([{ when = [{ on = "reach", who = foe.id }], orders = [punch] }], [walk]))
		else:
			sim.order(me, walk)
			sim.order(me, punch)
	first = -1
	for i in 80:
		sim._tick()
		if first >= 0:
			break
	return first
