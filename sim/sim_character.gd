class_name SimCharacter
extends RefCounted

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
## The conditional last unfolded into the queue; its triggers count while watching().
var watch: IfOrder = null
## Hitstun seconds left: nothing new starts until it ends.
var stun_left := 0.0
var timer := Simulation.DECISION_TIME
var seen: Array[int] = []
var heard := {}
var step_clock := 0.0
var brain: Brain
var body := Body.new()
## On the ground: unconscious, dead or getting up.
var down := false
## Whom this character has checked closely, and how old the body was then (id: seconds).
var checked := {}
## External blood lost since the last drop on the floor, in litres.
var dripped := 0.0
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


func speed() -> float:
	return Simulation.WALK_SPEED * snappedf(body.walking(), 0.05)


## Degrees; sight narrows as consciousness goes.
func fov() -> float:
	return 30.0 * stats.perception * snappedf(lerpf(0.4, 1.0, body.vigor()), 0.05)


## How much longer than usual actions take, in tenths so they still end on ticks.
func slowness() -> float:
	return snappedf(1.0 + 0.6 * (1.0 - body.vigor()), 0.1)


func stunned() -> bool:
	return stun_left > 0.0001


## Nothing to run; a stunned character isn't asked yet (they can still premove), and nobody waits for
## an unconscious or dead one.
func idle() -> bool:
	return queue.is_empty() and not stunned() and body.awake


func watching() -> bool:
	return watch != null and queue.any(func(o): return watch.running.has(o))


## An `until` is queued or running, so where the character will be after it can't be told.
func unsure() -> bool:
	return queue.any(func(o): return o is IfOrder and o.is_until()) or watching() and watch.is_until()


## Running a wait with no limit, the one confirmed order a player may call off.
func waiting_endlessly() -> bool:
	return not queue.is_empty() and queue[0] is WaitOrder and is_inf(queue[0].left)


## Ends that wait, and the watch if it was its last step; the queue carries on.
func stop_waiting(sim: Simulation) -> void:
	if not waiting_endlessly():
		return
	queue[0].cancelled = true
	queue[0].done = true
	queue.pop_front()
	timer = sim.decision_time


## The queue as if no trigger fires: conditionals not started yet replaced by their `otherwise`.
func planned() -> Array:
	var out := []
	for o in queue:
		if o is IfOrder:
			out.append_array(o.running)
		else:
			out.append(o)
	return out


## Checks the watched triggers against what just happened (see IfOrder.match_branch). The first
## branch that holds replaces what is left of `otherwise` (a landed action keeps its recovery) and
## the rest of the queue stays; returns whether one fired. `only`: just branches with this event.
func fire(sim: Simulation, happened := [], only := "") -> bool:
	if not watching():
		return false
	var found := watch.match_branch(sim, self, happened, only)
	if found.is_empty():
		return false
	var fired := watch
	var mine := queue.filter(func(o): return fired.running.has(o))
	var rest := queue.filter(func(o): return not fired.running.has(o))
	fired.bind_after(rest, found.who)
	queue = _stop(mine) + fired.fired(found.branch, found.who, found.ago) + rest
	watch = null
	move_dir = Vector3.ZERO
	timer = sim.decision_time
	sim.emit_event("triggered", self, { trigger = IfOrder.when_text(sim, found.branch.when) }, [id])
	return true


## Cancels orders and returns the ones that keep running: landed actions in recovery.
func _stop(orders: Array) -> Array:
	var kept := []
	for o: Order in orders:
		if o is ActionOrder and o.recovering():
			kept.append(o)
		else:
			o.cancelled = true
			o.done = true
	return kept


## Stops every queued order (an interrupt) and returns them as draft steps, the way a client
## sends them, so the player can confirm them again. Waits nobody asked for are
## dropped. A landed action keeps its recovery. A conditional being watched comes back with what was left of its `otherwise`.
func cancel(sim: Simulation) -> Array:
	var kept := _stop(queue)
	var out := pending(sim, queue.filter(func(o): return not kept.has(o)))
	queue = kept
	watch = null
	move_dir = Vector3.ZERO
	timer = sim.decision_time
	return out


## Orders of the queue as draft steps, with a conditional being watched put back together.
func pending(sim: Simulation, rest: Array, waits := false) -> Array:
	var out := []
	if watching():
		var left := rest.filter(func(o): return watch.running.slice(1).has(o))
		if waits or not left.is_empty():
			out.append(_if_step(sim, watch, left))
		rest = rest.filter(func(o): return not watch.running.has(o))
	out.append_array(_draft_steps(sim, rest, waits))
	return out


func _if_step(sim: Simulation, o: IfOrder, otherwise: Array) -> Dictionary:
	return { type = "if", otherwise = _draft_steps(sim, otherwise, true),
		branches = o.branches.map(func(b): return { when = b.when, steps = _draft_steps(sim, b.orders, true) }) }


func _draft_steps(sim: Simulation, orders: Array, waits := false) -> Array:
	var out := []
	var look: Variant = null
	for o: Order in orders:
		if o is IfOrder:
			out.append(_if_step(sim, o, o.otherwise))
		elif o is WaitOrder and (waits or o.asked):
			out.append({ type = "wait", seconds = o.left })
		elif o is WalkOrder:
			if o.look != null and (typeof(o.look) != typeof(look) or o.look != look):
				var at: Variant = _look_point(sim, o.look)
				if at != null:
					out.append(_look_step(o.look, at))
			look = o.look
			var walk := { type = "walk", to = o.target }
			if o.about != null:
				walk.about = o.about
			out.append(walk)
		elif o is LookOrder:
			var at: Variant = _look_point(sim, o.look)
			if at != null:
				var turn := _look_step(o.look, at)
				if o.about != null:
					turn.about = o.about
				out.append(turn)
			look = o.look
		elif o is ActionOrder:
			var step := { type = "action", action = o.action }
			if o.action == "swap":
				step.take = o.take.duplicate()
				step.leave = o.leave.duplicate()
			if o.item >= 0:
				step.item = o.item
			if o.object:
				step.object = o.object
			elif o.target != -1:
				step.target = o.target
			if waits:
				step.merge(_roll_state(o))
			out.append(step)
	return out


## What the chance of an order that runs or waits depends on: its penalty, and whether it is decided.
func _roll_state(o: ActionOrder) -> Dictionary:
	return { penalty = o.penalty, past = o.struck or o.landed and o.data().has("does") }


func _look_point(sim: Simulation, look: Variant) -> Variant:
	if look is Vector3:
		return look
	if look is int and seen.has(look):
		return sim.characters[look].pos
	if look is int and look == Order.THEM:
		return pos
	return pos if look_target == null else look_target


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
	for o in planned():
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
		said.push_front(_stun_text())
	return {
		odds = Odds.table(sim, self) if body.awake else {},
		orders = pending(sim, queue, true), endless = waiting_endlessly(), hands = hands.duplicate(), pockets = pockets.duplicate(true),
		weight = Items.weight(carried()), weight_limit = weight_limit(),
		tracking = track_id, steps = steps(sim), autopilot = brain != null, stop_on_sight = stop_on_sight,
		id = id, name = name, pos = pos, seen = seen.duplicate(), facing = facing, fov = fov(), color = color,
		speed = speed(), slow = slowness(), down = down, holding = hands.get("type", ""), marks = Signs.marks(self, self) if body.awake else [],
		feelings = Signs.feelings(body) if body.awake else [], out = null if body.awake else body.senses(),
		plans = plans, looks = looks, queue = ", then ".join(said) if said else "nothing",
	}


func _stun_text() -> String:
	return "%s %.1f s" % ["getting up" if down else "stunned", stun_left]


## The stun, then every queued order, with its estimated seconds, when it ends counted from now,
## and where to label it (null for none). Only an order already running overlaps the stun.
func steps(sim: Simulation) -> Array:
	var out := []
	if stunned():
		out.append({ text = _stun_text(), seconds = stun_left, ends = stun_left, at = null })
	var t := 0.0
	var from := pos
	var face := facing
	for o: Order in planned():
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
			label = o.look if o.look is Vector3 and o.about not in Places.ALL else null
			extra = { looks = true }
		elif o is ActionOrder:
			label = sim.objects[o.object].point() if o.object else e[1]
			extra = { action = o.action }
			extra.merge(_roll_state(o))
			if o.object:
				extra.object = o.object
			elif o.target != -1:
				extra.target = o.target
		var step := { text = o.describe(), seconds = e[0], ends = t, at = label }
		step.merge(extra)
		out.append(step)
	return out


## What another character may know when it sees this one.
func public_snapshot(viewer: SimCharacter) -> Dictionary:
	return { id = id, name = name, pos = pos, facing = facing, color = color, down = down,
		marks = Signs.marks(viewer, self), outside = Signs.outside(self), holding = hands.get("type", "") }
