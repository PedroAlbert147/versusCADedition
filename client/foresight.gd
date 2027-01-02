class_name Foresight

## What the player will carry after the orders before, to refuse orders bound to fail as they are
## written. Only what nobody else can change counts: their pockets and hands, and what they last saw
## in containers. A conditional leads to several worlds, one for each way it can go; an order is
## refused only if it fails in all of them.

const MOST := 64
## Conditions that need the person in view.
const IN_VIEW := ["see", "spot", "attacks", "reach", "out_of_reach"]
const NOBODY := -9


class World:
	var who := SimCharacter.new()
	var boxes := {}

	func copy() -> World:
		var out := World.new()
		out.who.hands = who.hands
		out.who.pockets = who.pockets.duplicate(true)
		out.who.stats = who.stats
		out.boxes = boxes.duplicate(true)
		return out

	func key() -> String:
		return str(who.hands, who.pockets, boxes)


static func now(client: GameClient) -> Array:
	var w := World.new()
	w.who.hands = client.state.me.hands
	w.who.pockets = client.state.me.pockets.duplicate(true)
	w.who.stats.force = client.state.me.weight_limit / Items.KG_PER_FORCE
	w.boxes = client.containers.duplicate(true)
	return [w]


## The worlds where the next drafted step starts.
static func here(client: GameClient) -> Array:
	var draft := client.draft
	var worlds := _run(now(client), client.state.me.orders, [])
	if not draft.is_open():
		return _run(worlds, draft.steps, [])
	worlds = _run(worlds, draft.steps.slice(0, -1), [])
	if draft.cursor == Draft.OTHERWISE:
		return _run(worlds, draft.open.otherwise, [])
	return _run(_any_time(worlds, draft.open.otherwise, []), draft.current(), [])


## The drafted steps bound to fail: [{ step (or the branch, for its condition), why, worlds }].
static func problems(client: GameClient) -> Array:
	var out := []
	_run(_run(now(client), client.state.me.orders, []), client.draft.steps, out, client.draft)
	return out


static func carried(worlds: Array) -> Array:
	return _union(worlds.map(func(w): return w.who.carried()))


static func inside(worlds: Array, box: String) -> Array:
	return _union(worlds.map(func(w): return w.boxes.get(box, [])))


static func _union(lists: Array) -> Array:
	var out := {}
	for list in lists:
		for item in list:
			out[item.id] = item
	return out.values()


## Why an action can't work in any of these worlds, or "".
static func lacks(worlds: Array, action: String) -> String:
	var why := ""
	for w in worlds:
		why = Actions.lacks(action, w.who.hands, w.who.carried())
		if why == "":
			return ""
	return why


## Runs steps in every world and returns the worlds they lead to.
static func _run(worlds: Array, steps: Array, found: Array, draft: Draft = null) -> Array:
	var hidden := NOBODY
	for st in steps:
		if hidden != NOBODY and _acts_on(st, hidden):
			found.append({ step = st, why = "out of sight", worlds = worlds })
		hidden = NOBODY
		if st.type == "if":
			worlds = _run_if(worlds, st, found, draft)
			if Draft.is_until(st) and st.otherwise.all(func(s): return s.type == "wait" and is_inf(s.seconds)):
				hidden = _unseen(st.branches[0].when)
		elif st.type == "action":
			worlds = _act(worlds, st, found)
	return worlds


static func _run_if(worlds: Array, st: Dictionary, found: Array, draft: Draft) -> Array:
	var any := _any_time(worlds, st.otherwise, [])
	var ends := _run(worlds, st.otherwise, found, draft)
	# While its `otherwise` isn't written yet, nobody knows what a branch starts with.
	var unfinished: bool = draft != null and draft.is_open() and is_same(st, draft.open) and st.otherwise.is_empty()
	for b in st.branches:
		if _impossible(b.when):
			found.append({ step = b, why = "never", worlds = worlds })
		var who := _unseen(b.when)
		if who != NOBODY and not b.steps.is_empty() and _acts_on(b.steps[0], who):
			found.append({ step = b.steps[0], why = "out of sight", worlds = worlds })
		ends = ends + _run(any, b.steps, [] if unfinished else found, draft)
	return _distinct(ends)


## The worlds a trigger can find while these steps run.
static func _any_time(worlds: Array, steps: Array, found: Array) -> Array:
	var out := worlds
	for st in steps:
		worlds = _run(worlds, [st], found)
		out = out + worlds
	return _distinct(out)


static func _distinct(worlds: Array) -> Array:
	var out := {}
	for w in worlds:
		out[w.key()] = w
	return out.values().slice(0, MOST)


static func _act(worlds: Array, st: Dictionary, found: Array) -> Array:
	var out := []
	var why := ""
	var works := false
	for w in worlds:
		var next: World = w.copy()
		var problem := "" if st.get("past", false) else _do(next, st)
		works = works or problem == ""
		why = why if problem == "" else problem
		out.append(next if problem == "" else w)
	if not works:
		found.append({ step = st, why = why, worlds = worlds })
	return out


## Does to a world what the simulation does (Simulation.do_draw and the others); returns why it can't.
static func _do(w: World, st: Dictionary) -> String:
	var me := w.who
	var why := Actions.lacks(st.action, me.hands, me.carried())
	if why:
		return why
	match Actions.all()[st.action].get("does", ""):
		"bandage", "treat":
			var type: String = Actions.all()[st.action].needs.item
			me.remove(me.carried().filter(func(i): return i.type == type)[0].id)
		"draw":
			if me.hands.get("id") == st.item:
				return "already in hand"
			var item := me.remove(st.item)
			if item.is_empty():
				return "not carried"
			var old := me.hands
			me.hands = item
			if not old.is_empty() and me.place(old) == "":
				return "no pocket for " + Items.label(old).to_lower()
		"stow":
			var held := me.hands
			me.hands = {}
			if me.place(held) == "hands":
				return "no pocket for " + Items.label(held).to_lower()
		"swap":
			return _swap(w, st)
	return ""


static func _swap(w: World, st: Dictionary) -> String:
	if not w.boxes.has(st.object):
		return ""
	var box: Array = w.boxes[st.object]
	for id in st.get("leave", []):
		var item := w.who.remove(id)
		if item.is_empty():
			return "not carried"
		box.append(item)
	for id in st.get("take", []):
		var there := box.filter(func(i): return i.id == id)
		if there.is_empty():
			return "already taken"
		if w.who.place(there[0]) == "":
			return "no room for " + Items.label(there[0]).to_lower()
		box.erase(there[0])
	return ""


## Conditions that can't all hold at once about the same person.
static func _impossible(when: Array) -> bool:
	return when.any(func(a): return when.any(func(b): return a.who == b.who and (
		a.on == "unseen" and b.on in IN_VIEW or a.on == "reach" and b.on == "out_of_reach")))


## Whom these conditions say is out of sight, or NOBODY.
static func _unseen(when: Array) -> int:
	for c in when:
		if c.on == "unseen" and c.who == when[-1].who:
			return c.who
	return NOBODY


static func _acts_on(st: Dictionary, who: int) -> bool:
	return st.type == "action" and st.get("target", NOBODY) in [who, Order.THEM]


## A problem as the player reads it.
static func text(problem: Dictionary, client: GameClient) -> String:
	var st: Dictionary = problem.step
	match problem.why:
		"never":
			return "Those conditions can never be true at the same time."
		"out of sight":
			return "You can't %s someone who is out of sight. Look for them first." % st.action
		"no blade in hand":
			return "You need a knife in your hand to stab."
		"no item in hand":
			return "You hold nothing."
		"already in hand":
			return "It will already be in your hand."
		"already taken":
			return "You will already have taken that."
		"not carried":
			return "You won't have that on you by then."
	var why: String = problem.why
	if why.begins_with("no room") or why.begins_with("no pocket"):
		return "You'll have %s." % why
	return ("You have %s." if Actions.lacks(st.action, client.state.me.hands, client.carried()) else "You'll have %s left by then.") % why
