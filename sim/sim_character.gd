class_name SimCharacter
extends RefCounted

const BODY_PARTS := ["left leg", "right leg", "left arm", "right arm", "torso", "head"]

var id: int
var name: String
var color: Color
var pos: Vector3
var facing := 0.0
var look_target: Variant = null
var track_id := -1
## When a hit last interrupted this character.
var hit_at := -INF
var track_seen := false
var track_last := Vector3.ZERO
var track_vel := Vector3.ZERO
var track_lost := 0.0
var move_dir := Vector3.ZERO
var stats := {
	force = 4, perception = 4, durability = 4, charisma = 4, intellect = 4,
	agility = 4, luck = 4, fighting = 4, aiming = 4,
}
## Orders run one at a time, front first.
var queue: Array = []
## Hitstun seconds left: nothing new starts until it ends.
var stun_left := 0.0
var timer := Simulation.DECISION_TIME
var seen: Array[int] = []
var heard := {}
var step_clock := 0.0
var brain: Brain
## Damage per body part.
var wounds := {}
## A player setting: seeing someone not seen lately interrupts the queue.
var stop_on_sight := true
## When each character was last seen (id: time).
var last_seen := {}
var worn := ["jeans", "jacket"]
var pockets := Items.pockets_of(worn)
## The one item in the hands, or empty.
var hands := {}
## Containers this character has searched (names).
var searched := {}


func carried() -> Array:
	var out := [] if hands.is_empty() else [hands]
	for p in pockets:
		out.append_array(p.items)
	return out


func weight_limit() -> float:
	return stats.force * Items.KG_PER_FORCE


## Puts an item in the smallest pocket it fits, else in empty hands; returns where, or "" when it
## doesn't fit or is too heavy.
func place(item: Dictionary) -> String:
	if Items.weight(carried()) + Items.info(item).weight > weight_limit() + 0.0001:
		return ""
	var need := Items.room(Items.info(item).size)
	var best: Dictionary = {}
	for p in pockets:
		var size := Items.room(p.size)
		if need <= size and Items.used(p) + need <= size and (best.is_empty() or size < Items.room(best.size)):
			best = p
	if not best.is_empty():
		best.items.append(item)
		return best.name
	if hands.is_empty():
		hands = item
		return "hands"
	return ""


## Takes an item out of a pocket or the hands by id; empty if not carried.
func remove(id: int) -> Dictionary:
	if hands.get("id") == id:
		var item := hands
		hands = {}
		return item
	for p in pockets:
		for item in p.items:
			if item.id == id:
				p.items.erase(item)
				return item
	return {}


func stunned() -> bool:
	return stun_left > 0.0001


## Nothing to run; a stunned character isn't asked yet (they can still premove).
func idle() -> bool:
	return queue.is_empty() and not stunned()


## Stops every queued order (an interrupt) and returns them as draft steps, the way a client
## sends them, so the player can confirm them again. Waits are dropped. A landed action keeps its
## recovery (an attack only once its impact is resolved).
func cancel(sim: Simulation) -> Array:
	var out := []
	var look: Variant = null
	var kept := []
	for o: Order in queue:
		if o is ActionOrder and o.landed and (o.struck or o.data().get("kind") != "attack"):
			kept.append(o)
			continue
		o.cancelled = true
		o.done = true
		if o is WalkOrder:
			if o.look != null and (typeof(o.look) != typeof(look) or o.look != look):
				var at: Variant = _look_point(sim, o.look)
				if at != null:
					out.append(_look_step(o.look, at))
			look = o.look
			out.append({ type = "walk", to = o.target })
		elif o is LookOrder:
			var at: Variant = _look_point(sim, o.look)
			if at != null:
				out.append(_look_step(o.look, at))
			look = o.look
		elif o is ActionOrder:
			var step := { type = "action", action = o.action }
			if o.action == "swap":
				step.take = o.take.duplicate()
				step.leave = o.leave.duplicate()
			if o.object:
				step.object = o.object
			elif o.target >= 0:
				step.target = o.target
			out.append(step)
	queue.assign(kept)
	move_dir = Vector3.ZERO
	timer = sim.decision_time
	return out


func _look_point(sim: Simulation, look: Variant) -> Variant:
	if look is Vector3:
		return look
	if look is int and seen.has(look):
		return sim.characters[look].pos
	return look_target


func _look_step(look: Variant, at: Vector3) -> Dictionary:
	var step := { type = "look", at = at }
	if look is int:
		step.target = look
	return step


## A look is a point (Vector3), a character to track (int id), or null to face the way it walks.
func set_look(look: Variant) -> void:
	track_id = look if look is int else -1
	track_seen = false
	track_lost = 0.0
	if look is int:
		look_target = null
	else:
		look_target = look


## A tracked character is followed while seen. Out of sight, the character keeps turning toward
## where it was heading (from what was seen) for TRACK_GRACE seconds, then faces the last seen spot.
func update_tracking(sim: Simulation, dt: float) -> void:
	if track_id < 0:
		return
	if seen.has(track_id):
		var now: Vector3 = sim.characters[track_id].pos
		track_vel = (now - track_last) / dt if track_seen and track_lost == 0.0 else Vector3.ZERO
		track_last = now
		track_seen = true
		track_lost = 0.0
		look_target = now
		return
	track_lost += dt
	if not track_seen:
		if track_lost > Simulation.TRACK_GRACE:
			track_id = -1
		return
	if track_lost <= Simulation.TRACK_GRACE:
		look_target = track_last + track_vel * track_lost
	else:
		look_target = track_last
		track_id = -1


## Turns toward the look target, or the walking direction, at a limited speed.
func update_facing(dt: float) -> void:
	var want: Variant = null
	if look_target != null:
		var d: Vector3 = look_target - pos
		if Vector2(d.x, d.z).length() > 0.05:
			want = atan2(d.z, d.x)
	elif Vector2(move_dir.x, move_dir.z).length() > 0.0001:
		want = atan2(move_dir.z, move_dir.x)
	if want != null:
		var diff := angle_difference(facing, want)
		facing += clampf(diff, -Simulation.TURN_SPEED * dt, Simulation.TURN_SPEED * dt)


func snapshot(sim: Simulation) -> Dictionary:
	var plans := []
	var looks := []
	var from := pos
	for o in queue:
		plans.append(o.plan(self))
		var look: Variant = o.get("look")
		if look is int:
			look = look_target if o.started and look_target != null else null
		if look != null:
			looks.append([from, look])
		if o is WalkOrder:
			from = o.target
	var said: Array = queue.map(func(o): return o.describe())
	if stunned():
		said.push_front("stunned %.1f s" % stun_left)
	return {
		hands = hands.duplicate(), pockets = pockets.duplicate(true),
		weight = Items.weight(carried()), weight_limit = weight_limit(),
		tracking = track_id, steps = steps(sim), autopilot = brain != null, wounds = wounds.duplicate(), stop_on_sight = stop_on_sight,
		id = id, name = name, pos = pos, seen = seen.duplicate(), facing = facing, fov = 30.0 * stats.perception, color = color,
		plans = plans, looks = looks, queue = ", then ".join(said) if said else "nothing",
	}


## The stun, then every queued order, with its estimated seconds, when it ends counted from now,
## and where to label it (null for none). Only an order already running overlaps the stun.
func steps(sim: Simulation) -> Array:
	var out := []
	if stunned():
		out.append({ text = "stunned %.1f s" % stun_left, seconds = stun_left, ends = stun_left, at = null })
	var t := 0.0
	var from := pos
	var face := facing
	for o: Order in queue:
		if not o.started:
			t = maxf(t, stun_left)
		var e: Array = o.estimate(sim, self, from, face)
		from = e[1]
		face = e[2]
		t += e[0]
		var label: Variant = null
		var extra := {}
		if o is WalkOrder:
			label = o.target
			extra = { looks = true }
		elif o is LookOrder:
			label = o.look if o.look is Vector3 else null
			extra = { looks = true }
		elif o is ActionOrder:
			label = sim.objects[o.object].point() if o.object else e[1]
			extra = { action = o.action }
			if o.object:
				extra.object = o.object
		var step := { text = o.describe(), seconds = e[0], ends = t, at = label }
		step.merge(extra)
		out.append(step)
	return out


## What another character may know when it sees this one.
func public_snapshot() -> Dictionary:
	return { id = id, name = name, pos = pos, facing = facing, color = color }
