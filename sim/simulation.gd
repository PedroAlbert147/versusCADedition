class_name Simulation
extends Node3D

## One clock for the match. Ticks run at 1 in-game second per real second,
## and the clock waits while a character has nothing to do and its decision timer runs.

signal event(e: Dictionary)

const TICK := 0.1
const WALK_SPEED := 1.4
const DECISION_TIME := 3.0
const BODY_RADIUS := Nav.BODY_RADIUS
const TURN_SPEED := TAU
const TRACK_GRACE := 1.0
## Seeing someone interrupts only if they weren't seen within this many seconds.
const SIGHT_MEMORY := 3.0
## After a hit interrupts a character, further hits for this long wound but don't interrupt,
## so a character can't be kept from acting by a stream of hits.
const HIT_COOLDOWN := 1.0
const STEP_INTERVAL := 1.0
const FOOTSTEP_LOUDNESS := 45.0
const HEAR_REPEAT := 3.0
const BLOW_LOUDNESS := 50.0
const FALL_LOUDNESS := 60.0
## How much less an unconscious character hears.
const OUT_MUFFLE := 8.0
const GET_UP := 2.0
## Litres of blood on the wound's outside per drop left on the floor.
const DROP := 0.03
## All an unconscious character is told about.
const REACHES_OUT := ["hears", "interrupted"]

var characters: Array[SimCharacter] = []
var objects := {}
## Attacks landing this tick, resolved once everything else this tick has landed.
var impacts := []
## Events of this tick that conditionals can watch for: { to, on, who, ago (seconds) }.
var happened := []
## Blood on the floor, in the order it fell.
var blood: Array[Vector3] = []
var time := 0.0
var running := false
var rng := RandomNumberGenerator.new()
## Seconds a character with nothing to do has to decide before it waits; INF waits for the player.
var decision_time := DECISION_TIME
var _carry := 0.0
var _seq := 0


func load_map(map: Node) -> void:
	WorldBuilder.build(map, self, objects)
	await Nav.bake(self)


func add_character(char_name: String, pos: Vector3, color: Color) -> SimCharacter:
	var ch := SimCharacter.new()
	ch.id = characters.size()
	ch.name = char_name
	ch.pos = pos
	ch.color = color
	ch.timer = decision_time
	characters.append(ch)
	return ch


func order(ch: SimCharacter, o: Order) -> void:
	_seq += 1
	o.seq = _seq
	ch.queue.append(o)


func waiting_for() -> Array[SimCharacter]:
	return characters.filter(func(c): return c.idle())


func _process(delta: float) -> void:
	if not running:
		return
	for ch in waiting_for():
		if ch.brain:
			for o in ch.brain.think(self, ch):
				order(ch, o)
			continue
		ch.timer -= delta
		if ch.timer <= 0:
			emit_event("wait", ch)
			order(ch, WaitOrder.new(1.0))
	if not waiting_for().is_empty():
		return
	_carry += delta
	while _carry >= TICK:
		_carry -= TICK
		_tick()


func _tick() -> void:
	time += TICK
	for ch in characters:
		_step_body(ch)
	for ch: SimCharacter in _turns():
		var before := ch.pos
		_run(ch)
		ch.stun_left = maxf(ch.stun_left - TICK, 0.0)
		ch.update_facing(TICK)
		if ch.pos != before:
			ch.step_clock += TICK
			if ch.step_clock >= STEP_INTERVAL:
				ch.step_clock -= STEP_INTERVAL
				sound(ch, "footsteps", FOOTSTEP_LOUDNESS)
	_resolve_impacts()
	_update_sight()
	for ch in characters:
		if ch.watching():
			ch.fire(self, happened.filter(func(h): return h.to == ch.id and (h.on != "attacks" or ch.seen.has(h.who))))
	happened.clear()


## The body runs on; passing out drops the queue and the character, waking takes GET_UP to stand.
func _step_body(ch: SimCharacter) -> void:
	var was := ch.body.awake
	ch.body.step(TICK, was and not ch.queue.is_empty() and not ch.queue[0] is WaitOrder)
	ch.dripped += ch.body.bleeding(true) / 60000.0 * TICK
	if ch.dripped >= DROP:
		ch.dripped -= DROP
		blood.append(ch.pos + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)))
	if was and not ch.body.awake:
		emit_event("collapses", ch)
		interrupt(ch, "collapse")
		for o in ch.queue:
			o.cancelled = true
			o.done = true
		ch.queue.clear()
		ch.stun_left = 0.0
		ch.down = true
		ch.set_look(null)
		sound(ch, "someone falling", FALL_LOUDNESS)
	elif ch.body.awake and not was:
		ch.stun_left = GET_UP
		ch.timer = decision_time
		emit_event("wakes", ch)
	elif ch.down and was and not ch.stunned():
		ch.down = false


## Everyone in a random order, new every tick: whoever runs first takes a contested spot, so a fixed
## order would favour the same character all match.
func _turns() -> Array:
	var keyed := characters.map(func(ch): return [rng.randf(), ch])
	keyed.sort_custom(func(a, b): return a[0] < b[0])
	return keyed.map(func(k): return k[1])


## Runs the front of the queue; an order that ends partway through the tick leaves the rest of it to
## the next one. While stunned, an order already running goes on but nothing new starts.
func _run(ch: SimCharacter) -> void:
	if not ch.body.awake:
		return
	var dt := TICK
	while dt > 0.0001 and not ch.queue.is_empty():
		var o: Order = ch.queue[0]
		if not o.started:
			if ch.stunned():
				return
			o.started = true
			o.began = time - dt
			o.start(self, ch)
		if not o.step(self, ch, dt):
			return
		dt = o.spare
		o.done = true
		ch.queue.pop_front()
		if ch.idle():
			ch.timer = decision_time


func _update_sight() -> void:
	var space := get_world_3d().direct_space_state
	for a in characters:
		var now: Array[int] = []
		if not a.body.awake and not a.body.glimpsing():
			a.seen = now
			continue
		for b in characters:
			if b != a and Perception.can_see(space, a.pos, a.facing, a.fov(), b.pos, Perception.DOWN_POINTS if b.down else Perception.BODY_POINTS):
				now.append(b.id)
		if not a.body.awake:
			a.seen = now
			continue
		var surprise := -1
		for id in now:
			if not a.seen.has(id):
				emit_event("sees", a, { target = id, pos = characters[id].pos }, [a.id])
				if time - a.last_seen.get(id, -INF) > SIGHT_MEMORY:
					happened.append({ to = a.id, on = "spot", who = id, ago = 0.0 })
					if not (a.watching() and a.watch.covers_sight(id)):
						surprise = id
			a.last_seen[id] = time
		for id in a.seen:
			if not now.has(id):
				emit_event("loses_sight", a, { target = id, pos = characters[id].pos }, [a.id])
		a.seen = now
		a.update_tracking(self, TICK)
		if surprise >= 0 and a.stop_on_sight and not a.idle():
			interrupt(a, "sight", { target = surprise })


## A sound made by a character; everyone who hears it and can't see the source is told.
func sound(source: SimCharacter, what: String, loudness: float) -> void:
	var space := get_world_3d().direct_space_state
	for l in characters:
		if l == source or l.seen.has(source.id) or time - l.heard.get(source.id, -INF) < HEAR_REPEAT:
			continue
		var h := Perception.hearing_level(space, source.pos + Vector3(0, 0.1, 0), loudness, l.pos + Vector3(0, Perception.EYE, 0))
		if not l.body.awake:
			h.level -= OUT_MUFFLE
			h.muffled = true
		if h.level >= Perception.HEARING_THRESHOLD - 2.0 * (l.stats.perception - 4):
			l.heard[source.id] = time
			emit_event("hears", l, { sound = what, muffled = h.muffled, pos = source.pos }, [l.id])


## A presentation event: structured data that clients turn into text, animation or sound.
## By default the actor and everyone who sees the actor perceive it; `to` lists who does.
func emit_event(kind: String, ch: SimCharacter, data := {}, to: Array = []) -> void:
	if to.is_empty():
		to = [ch.id]
		for c in characters:
			if c.seen.has(ch.id):
				to.append(c.id)
	if kind not in REACHES_OUT:
		to = to.filter(func(id): return characters[id].body.awake)
	var e := { t = time, kind = kind, actor = ch.id, pos = ch.pos, to = to }
	e.merge(data, true)
	event.emit(e)


## `changes`: what earlier queued steps will have done to objects (name: properties), so a walk
## after an open plans through that door.
func find_path(from: Vector3, to: Vector3, changes := {}) -> PackedVector3Array:
	return Nav.path(self, from, to, WorldObject.passable(objects, changes))


func reachable(from: Vector3, to: Vector3, changes := {}) -> bool:
	return Nav.reachable(self, from, to, WorldObject.passable(objects, changes))


## Attacks landing on the same tick go in tiebreak order (the rulebook's tying rule: d20 plus the
## attack's stat modifier, then the higher stat, then chance). An attacker hit first is interrupted,
## so their own attack never lands.
func _resolve_impacts() -> void:
	if impacts.is_empty():
		return
	var keyed := []
	for hit in impacts:
		var ch: SimCharacter = hit[0]
		var roll: Dictionary = hit[1].data().roll
		var stat := int(ch.stats.get(roll.get("stat", ""), 4))
		keyed.append([rng.randi_range(1, 20) + stat - 4, stat, rng.randf(), hit])
	keyed.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else (a[1] > b[1] if a[1] != b[1] else a[2] > b[2]))
	impacts.clear()
	for k in keyed:
		var o: ActionOrder = k[3][1]
		if not o.cancelled:
			o.struck = true
			resolve_attack(k[3][0], o, k[0] if keyed.size() > 1 else null)


## An interrupt: the character's queue stops and they decide again. Only they are told what was
## cancelled, as steps their client puts back in the draft.
func interrupt(ch: SimCharacter, why: String, data := {}) -> void:
	var e := { why = why, cancelled = ch.cancel(self) }
	e.merge(data)
	emit_event("interrupted", ch, e, [ch.id])


## An attack landing: it needs the target within reach plus leeway. A target whose guard is up
## against it, and who sees the attacker, contests it (Versus: the defender wins ties; a guard that
## holds ends at once, freeing the defender while the attacker recovers); otherwise
## only a natural 1 misses. A hit injures the body (Body.hurt) where the move, the side it comes from
## and chance say, interrupts the target (or fires the
## `hits me` trigger they are watching for) and stuns them (Actions.stun), unless a hit already did within HIT_COOLDOWN.
func resolve_attack(attacker: SimCharacter, o: ActionOrder, tiebreak: Variant = null) -> void:
	var data := o.data()
	var target := characters[o.target]
	var e := { action = o.action, target = target.id }
	if tiebreak != null:
		e.tiebreak = tiebreak
	var to := [attacker.id, target.id]
	for c in characters:
		if c.seen.has(attacker.id) or c.seen.has(target.id):
			to.append(c.id)
	if not Actions.reaches(o.action, attacker.pos, target.pos, Actions.LEEWAY):
		e.result = "out of reach"
		emit_event("attack", attacker, e, to)
		return
	var die := rng.randi_range(1, 20)
	var attack := die + roll_bonus(attacker, data.roll, data.limbs) - o.penalty
	e.attack = attack
	var guard: ActionOrder = null
	var current: Array = target.queue
	if target.body.awake and not current.is_empty() and current[0] is ActionOrder and current[0].guards(data.get("type", "")) \
			and target.seen.has(attacker.id):
		guard = current[0]
	if guard:
		var defence := rng.randi_range(1, 20) + roll_bonus(target, guard.data().roll) - guard.penalty
		e.defence = defence
		e.defended_with = guard.action
		if defence >= attack:
			e.result = "blocked"
			guard.ended = true
			_cut_guard(attacker, target, o, guard, e)
			emit_event("attack", attacker, e, to)
			return
	elif die == 1:
		e.result = "missed"
		emit_event("attack", attacker, e, to)
		return
	var side := _side(target, attacker.pos)
	var way: Dictionary = data.get("down", data) if target.down else data
	var part := Body.pick_part(rng, way.aims, side)
	var force: float = way.force * (1.0 + 0.1 * (attacker.stats.force - 4)) * attacker.body.striking(data.limbs)
	var wound := target.body.hurt(rng, data.harm, part, side, force, attacker.stats.luck - target.stats.luck, target.stats.durability)
	wound.by = attacker.name
	wound.with = o.action
	e.result = "hit"
	e.part = part
	e.harm = data.harm
	var stuns := target.body.awake and time - target.hit_at >= HIT_COOLDOWN - 0.001
	if stuns:
		e.stun = Actions.stun(o.action) * o.slow
	emit_event("attack", attacker, e, to)
	sound(target, "a blow", BLOW_LOUDNESS)
	if stuns:
		target.hit_at = time
		if not target.fire(self, [{ on = "hits", who = attacker.id, ago = 0.0 }], "hits"):
			interrupt(target, "hit")
		target.stun_left = maxf(target.stun_left, e.stun)


## A guard that holds with empty hands still costs a cut on an arm against a blade, unless the
## defender's stat is high enough. It never reaches the body, interrupts or stuns.
func _cut_guard(attacker: SimCharacter, target: SimCharacter, o: ActionOrder, guard: ActionOrder, e: Dictionary) -> void:
	var bare: Dictionary = guard.data().get("bare", {})
	if bare.is_empty() or not target.hands.is_empty() or o.data().harm != bare.harm \
			or target.stats[guard.data().roll.stat] >= bare.clean_from:
		return
	e.cut = Body.SIDES[rng.randi_range(0, 1)] + " arm"
	var wound := target.body.injure(rng, Body.harm_named(bare.harm, "arm", bare.wound), bare.harm, e.cut)
	wound.by = attacker.name
	wound.with = o.action
	wound.defence = true


## Where an attack on someone comes from: front, back, left or right; by chance when they lie down.
func _side(target: SimCharacter, from: Vector3) -> String:
	if target.down:
		return "front" if rng.randf() < 0.5 else "back"
	var turn := angle_difference(target.facing, atan2(from.z - target.pos.z, from.x - target.pos.x))
	if absf(turn) <= PI / 3:
		return "front"
	if absf(turn) >= PI * 2 / 3:
		return "back"
	return "right" if turn > 0 else "left"


## Stat modifier (stat - 4) plus the action's difficulty level, as in the tabletop rules, minus up to
## 4 for hurt limbs and weakness.
func roll_bonus(ch: SimCharacter, roll: Dictionary, limbs := "arm") -> int:
	return int(ch.stats.get(roll.get("stat", ""), 4)) - 4 + int(roll.get("dl", 0)) - roundi(4.0 * (1.0 - ch.body.striking(limbs)))


## Whether a closed door (or anything on the dynamic layer) stands between two points, a body radius ahead.
func door_between(from: Vector3, to: Vector3) -> bool:
	var d := to - from
	if d.length() < 0.0001:
		return false
	var lift := Vector3(0, 0.5, 0)
	var query := PhysicsRayQueryParameters3D.create(from + lift, to + lift + d.normalized() * BODY_RADIUS, WorldBuilder.LAYER_DYNAMIC)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Objects to act on that a character sees, or is close enough to touch: their state by name.
func known_objects(ch: SimCharacter) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var out := {}
	if not ch.body.awake and not ch.body.glimpsing():
		return out
	for obj: WorldObject in objects.values():
		if not obj.usable():
			continue
		if obj.distance_to(ch.pos) < 1.5 or Perception.can_see_object(space, ch.pos, ch.facing, ch.fov(), obj):
			out[obj.name] = obj.state.duplicate()
	return out


## Search: the first search of a container decides its contents from the searcher's Luck. The
## searcher learns what it holds; only they are told.
func do_search(ch: SimCharacter, o: ActionOrder) -> void:
	var obj: WorldObject = objects[o.object]
	if obj.contents == null:
		obj.contents = Items.generate(rng, int(ch.stats.luck))
	ch.searched[obj.name] = true
	emit_event("searched", ch, { object = obj.label(), found = obj.contents.map(func(i): return Items.label(i)) }, [ch.id])


## Swap: everything chosen to leave goes in, then everything chosen to take comes out, each to the
## smallest pocket it fits or the hands. Items already gone, or that don't fit, are skipped.
func do_swap(ch: SimCharacter, o: ActionOrder) -> void:
	var obj: WorldObject = objects[o.object]
	var e := { object = obj.label(), took = [], left = [], missing = [], no_room = [] }
	for id in o.leave:
		var item := ch.remove(int(id))
		if not item.is_empty():
			obj.contents.append(item)
			e.left.append(Items.label(item))
	for id in o.take:
		var found: Dictionary = {}
		for item in obj.contents:
			if item.id == int(id):
				found = item
		if found.is_empty():
			e.missing.append(id)
			continue
		var where := ch.place(found)
		if where:
			obj.contents.erase(found)
			e.took.append("%s (%s)" % [Items.label(found), where])
		else:
			e.no_room.append(Items.label(found))
	emit_event("swapped", ch, e, [ch.id])


## What a character knows each searched container holds, sent while they are within reach of it.
func known_contents(ch: SimCharacter) -> Dictionary:
	var out := {}
	if not ch.body.awake:
		return out
	for name in ch.searched:
		var obj: WorldObject = objects[name]
		if obj.distance_to(ch.pos) < 1.5:
			out[name] = obj.contents.duplicate(true)
	return out


## Whom an action is done to: someone else, or the actor.
func _patient(ch: SimCharacter, o: ActionOrder) -> SimCharacter:
	return characters[o.target] if o.target >= 0 else ch


## Check: a close look, after which the wounds they have now show as they are. Only the checker is told.
func do_check(ch: SimCharacter, o: ActionOrder) -> void:
	var who := _patient(ch, o)
	ch.checked[who.id] = who.body.clock
	emit_event("checked", ch, { target = who.id, found = Signs.checkup(who.body) }, [ch.id])


## Bandage: presses on the open wound that bleeds most. It does nothing for bleeding inside.
func do_bandage(ch: SimCharacter, o: ActionOrder) -> void:
	var who := _patient(ch, o)
	var w := who.body.to_bandage()
	if w:
		who.body.bandage(w)
		who.body.note("%s bandaged by %s" % [w.part, ch.name], true)
		_use_up(ch, "bandage")
	emit_event("bandaged", ch, { target = who.id, part = w.get("part", "") })


## Treat with a medic kit, which it uses up: the worst wound, bleeding inside included. Severe wounds
## on oneself rarely work, and a failure makes the wound worse.
func do_treat(ch: SimCharacter, o: ActionOrder) -> void:
	var who := _patient(ch, o)
	var w := who.body.to_treat()
	var e := { target = who.id, part = w.get("part", "") }
	if w and not who.body.dead:
		e.worked = rng.randf() < treat_chance(ch, who == ch and Body.severe(w))
		who.body.treat(w, e.worked)
		who.body.note("%s treated by %s, %s" % [w.part, ch.name, "it held" if e.worked else "made worse"], true)
		_use_up(ch, "medic_kit")
	emit_event("treated", ch, e)


static func treat_chance(ch: SimCharacter, severe_on_self: bool) -> float:
	return clampf((0.2 if severe_on_self else 0.85) + 0.05 * (ch.stats.intellect - 4), 0.0, 1.0)


func _use_up(ch: SimCharacter, type: String) -> void:
	for item in ch.carried():
		if item.type == type:
			ch.remove(item.id)
			return


## Draw: a carried item goes to the hands; what was there goes to a pocket.
func do_draw(ch: SimCharacter, o: ActionOrder) -> void:
	var item := ch.remove(o.item)
	if item.is_empty():
		emit_event("cant_act", ch, { action = o.action, object = o.item_label, why = "not carried" }, [ch.id])
		return
	var old := ch.hands
	ch.hands = item
	if not old.is_empty() and ch.place(old) == "":
		ch.hands = old
		ch.place(item)
		emit_event("cant_act", ch, { action = o.action, object = o.item_label, why = "no pocket for " + Items.label(old).to_lower() }, [ch.id])


func do_stow(ch: SimCharacter, o: ActionOrder) -> void:
	var item := ch.hands
	ch.hands = {}
	if ch.place(item) == "hands":
		emit_event("cant_act", ch, { action = o.action, object = Items.label(item).to_lower(), why = "no pocket fits it" }, [ch.id])


## Standing bodies block; one already overlapping doesn't stop a character from moving off it.
func blocked(ch: SimCharacter, pos: Vector3) -> bool:
	for other in characters:
		if other == ch or other.down or absf(other.pos.y - pos.y) >= 1.5:
			continue
		var gap := Vector2(other.pos.x - pos.x, other.pos.z - pos.z).length()
		if gap < BODY_RADIUS * 2 and gap < Vector2(other.pos.x - ch.pos.x, other.pos.z - ch.pos.z).length():
			return true
	return false
