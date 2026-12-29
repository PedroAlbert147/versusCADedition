class_name IfOrder
extends Order

## A conditional: when it comes up, `otherwise` unfolds into the queue and the triggers are watched
## until its last order ends (SimCharacter.fire). Branches: [{ when, orders }], checked in order,
## where `when` is a list of conditions that must all hold: [{ on, who = character id or SOMEONE }].
## Conditionals don't nest. `until` is one with a single empty branch.

const SOMEONE := -1
const LAG := 0.1
const PENALTY := 1
## Events are moments, reported by the simulation; at most one per branch. States hold or don't.
const EVENTS := { "hits": "%s hits me", "attacks": "%s attacks me", "spot": "I spot %s" }
const STATES := { "see": "I see %s", "unseen": "%s is out of sight",
	"reach": "%s is in reach", "out_of_reach": "%s is out of reach" }

var branches: Array
var otherwise: Array
var conditions := 0
## The delay plus `otherwise`: the orders the watch lasts for.
var running: Array


func _init(ifs: Array, other: Array) -> void:
	branches = ifs
	otherwise = other
	for b in branches:
		conditions += b.when.size()
	running = _prepare(other)


## Runs orders until a condition holds, then goes on with the queue.
static func until(orders: Array, when: Array) -> IfOrder:
	return IfOrder.new([{ when = when, orders = [] }], orders)


## Whether it only stops what it runs: then nobody knows where the character is afterwards.
func is_until() -> bool:
	return branches.size() == 1 and branches[0].orders.is_empty()


## After an `until someone ...` ends, `them` in the orders behind it is that person, up to the next
## `until someone`.
func bind_after(rest: Array, who: int) -> void:
	if not is_until() or not _names_someone(branches[0]):
		return
	for o: Order in rest:
		if o is IfOrder:
			_bind(o.otherwise, who)
			for b in o.branches:
				if not _names_someone(b):
					_bind(b.orders, who)
			if o.is_until() and _names_someone(o.branches[0]):
				return
		else:
			_bind([o], who)


static func _names_someone(branch: Dictionary) -> bool:
	return branch.when.any(func(c): return c.who == SOMEONE)


static func _bind(orders: Array, who: int) -> void:
	for o: Order in orders:
		if o is ActionOrder and o.target == THEM:
			o.target = who
		elif (o is LookOrder or o is WalkOrder) and o.look is int and o.look == THEM:
			o.look = who


static func wait_until(when: Array, seconds := INF) -> IfOrder:
	return until([WaitOrder.new(seconds)], when)


## A state already true fires at once, instead of `otherwise`.
func start(sim: Simulation, ch: SimCharacter) -> void:
	ch.queue = running + ch.queue.slice(1)
	ch.watch = self
	ch.fire(sim)
	ch.queue.push_front(self)


## The first branch that holds, with the events that just happened ([{ on, who, ago }]), as
## { branch, who, ago }; empty if none does. `someone` is one person for the whole branch: whoever
## did the event, else the nearest in view who isn't on the ground. Without `someone`, `who` is the last one named.
## `only`: skip branches without this event.
func match_branch(sim: Simulation, ch: SimCharacter, happened: Array, only := "") -> Dictionary:
	var near := ch.seen.filter(func(id): return not sim.characters[id].down)
	near.sort_custom(func(a, b): return ch.pos.distance_to(sim.characters[a].pos) < ch.pos.distance_to(sim.characters[b].pos))
	for b in branches:
		var event := {}
		var someone := false
		for c in b.when:
			someone = someone or c.who == SOMEONE
			if EVENTS.has(c.on):
				event = c
		if only and event.get("on") != only:
			continue
		var causes: Array = [{ who = SOMEONE, ago = 0.0 }] if event.is_empty() else \
			happened.filter(func(h): return h.on == event.on and event.who in [SOMEONE, h.who])
		for h in causes:
			var who_list: Array = near if someone else [b.when[-1].who]
			if someone and not event.is_empty() and event.who == SOMEONE:
				who_list = [h.who]
			for who in who_list:
				if b.when.all(func(c): return EVENTS.has(c.on) or _holds(sim, ch, c.on, who if c.who == SOMEONE else c.who)):
					return { branch = b, who = who, ago = h.ago }
	return {}


## In reach: a melee hit from this character would connect now. Not known of anyone out of sight.
func _holds(sim: Simulation, ch: SimCharacter, state: String, who: int) -> bool:
	var seen := ch.seen.has(who)
	match state:
		"see": return seen
		"unseen": return not seen
		"reach": return seen and Actions.connects("unarmed", ch.pos, sim.characters[who].pos)
		"out_of_reach": return seen and not Actions.connects("unarmed", ch.pos, sim.characters[who].pos)
	return false


## Whether seeing this character is something the conditional already talks about, so it doesn't
## interrupt, even if no branch fires.
func covers_sight(who: int) -> bool:
	return branches.any(func(b): return b.when.any(func(c):
		return c.on in ["spot", "see", "unseen"] and c.who in [SOMEONE, who]))


## A fired branch's orders after the delay, with `them` made a character. `ago`: how much of the
## delay has already passed since the event.
func fired(branch: Dictionary, who: int, ago := 0.0) -> Array:
	_bind(branch.orders, who)
	return _prepare(branch.orders, ago) if branch.orders else []


## Every condition delays whichever branch runs, and weakens its rolls.
func _prepare(orders: Array, ago := 0.0) -> Array:
	for o in orders:
		if o is ActionOrder:
			o.penalty = PENALTY * conditions
	return [WaitOrder.new(maxf(LAG * conditions - ago, 0.0))] + orders


static func when_text(sim: Simulation, when: Array) -> String:
	return " and ".join(when.map(func(c):
		return EVENTS.get(c.on, STATES.get(c.on, "%s?")) % ("someone" if c.who == SOMEONE else sim.characters[c.who].name)))


func describe() -> String:
	return "if (%d) otherwise: %s" % [conditions, " then ".join(otherwise.map(func(o): return o.describe()))]
