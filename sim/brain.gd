class_name Brain
extends RefCounted

## A primitive decision maker for a character no player controls: autopilot now, NPCs later.
## Asked only when its character runs out of orders, and gives orders like a player would.
## Sees someone standing: tracks the nearest, walks up to them and punches when in reach. Otherwise wanders
## and glances around.

const WANDER := 8.0
const CLOSE := 0.7


func think(sim: Simulation, ch: SimCharacter) -> Array[Order]:
	var target: SimCharacter = null
	for id in ch.seen:
		var c := sim.characters[id]
		if c.down:
			continue
		if target == null or c.pos.distance_to(ch.pos) < target.pos.distance_to(ch.pos):
			target = c
	if target:
		if Actions.reaches("punch", ch.pos, target.pos):
			var punch := ActionOrder.new("punch", target.id)
			punch.target_name = target.name
			return [punch]
		var orders: Array[Order] = [LookOrder.new(target.id, target.name)]
		var d := target.pos - ch.pos
		if Vector2(d.x, d.z).length() > CLOSE + 0.05:
			var to := target.pos - Vector3(d.x, 0, d.z).normalized() * CLOSE
			if sim.reachable(ch.pos, to):
				orders.append(WalkOrder.new(to, target.id, target.name))
				return orders
		orders.append(WaitOrder.new(1.0))
		return orders
	for i in 10:
		var p := Nav.random_near(sim, ch.pos, WANDER, sim.rng)
		if p.distance_to(ch.pos) > 1.0 and sim.reachable(ch.pos, p):
			var glance := Vector2.from_angle(sim.rng.randf() * TAU) * 3.0
			return [WalkOrder.new(p), LookOrder.new(p + Vector3(glance.x, 0, glance.y))]
	return [WaitOrder.new(1.0)]
