class_name GameClient
extends Node

## Connects to a server and draws only what it is sent. Clicks sketch a draft of orders on this
## client; Space closes an open conditional, else sends the draft (or a wait when it is empty),
## Backspace erases the last step, Esc all.
## Put it in a SubViewport with its own 3D world when several clients share one window.

const SMOOTHING := 12.0
## The waits offered by the Wait button; more of them add up.
const WAITS := [0.2, 0.5, 1.0, 2.0]
## Walking into reach stops this far inside the distance at which a hit lands.
const REACH_MARGIN := 0.05
## Walking to an object stops this far from it.
const BESIDE := 0.45
const CHECK_SHOWN := 20.0

var peer := ENetMultiplayerPeer.new()
var view := DebugView.new()
var world := Node3D.new()
var map: Node
var objects := {}
var me_id := -1
var roster := {}
var state := {}
var draft := Draft.new()
var nav_ready := false
var show_ghosts := false
## What each searched container held when last near it (name: items).
var containers := {}
var searched := {}
## Objects seen at some time, which can be named, and those in sight now (names).
var known := {}
var in_sight := []
## Where each other person was last seen.
var last_seen := {}
var commands := Commands.new(self)
## The match clock as the client estimates it between updates, for fight timings.
var clock := 0.0
var _shown := {}
## The server's chances for rolls (Odds.table), kept for people who go out of view.
var odds := {}
## The last check: [text, match time it goes].
var checkup := ["", 0.0]


func connect_to(address: String, port := GameServer.PORT) -> Error:
	add_child(world)
	add_child(view)
	view.allow_tab = false
	view.ground_clicked.connect(_draft_walk)
	view.terminal.commands = commands
	view.terminal.confirmed.connect(_confirm)
	view.look_clicked.connect(func(p): draft.add({ type = "look", at = p }))
	view.target_clicked.connect(_on_target)
	view.object_clicked.connect(_on_object)
	view.confirm_pressed.connect(_confirm)
	view.undo_pressed.connect(draft.undo)
	view.clear_pressed.connect(draft.clear)
	view.outline.button_pressed.connect(_on_button)
	view.outline.person_clicked.connect(_on_person)
	view.outline.section_clicked.connect(func(i): draft.cursor = i)
	view.dev.changed.connect(_on_dev)
	view.sight_button.toggled.connect(func(on): send({ type = "settings", stop_on_sight = on }))
	view.out.held_on.connect(func(): send({ type = "hold_on" }))
	view.dev.autopilot.connect(func(id, on): send({ type = "dev", autopilot = id, on = on }))
	return peer.create_client(address, port)


## The menu for a character the player sees: look, walk up, and the actions that reach them from
## where the draft ends. On the player's own character: actions on oneself, like block.
func _on_target(target: Dictionary, screen: Vector2) -> void:
	if target.id != me_id:
		_person_menu(target.id, target.name, target.pos, screen)
		return
	var entries := []
	for a in Actions.on_self():
		var action: String = a
		if lacks(action) == "":
			entries.append([Actions.all()[a].label + (" yourself" if Actions.acts_on(a, "character") else ""),
				func(): draft.add({ type = "action", action = action, at = _draft_end() })])
	var worlds := Foresight.here(self)
	for item in Foresight.carried(worlds):
		if Items.info(item).has("blade") and worlds.any(func(w): return w.who.hands.get("id") != item.id):
			entries.append(["Draw %s" % Items.label(item).to_lower(),
				func(): draft.add({ type = "action", action = "draw", item = item.id, at = _draft_end() })])
	if not entries.is_empty():
		view.show_menu(screen, entries)


## `at`: where they are seen, or null when unknown (`them`, or someone out of view).
func _person_menu(id: int, who: String, at: Variant, screen: Vector2) -> void:
	var spot: Vector3 = _draft_end() if at == null else at
	var entries := [["Look at %s" % who, func(): draft.add({ type = "look", at = spot, target = id })]]
	if at != null:
		entries.append(["Walk to %s" % who, func(): _draft_walk(_approach(spot), id)])
		var stop: Variant = _into_reach(spot)
		if stop != null:
			entries.append(["Walk into reach of %s" % who, func(): _draft_walk(stop)])
	for a in Actions.on_character(_draft_end(), spot, _unchecked()):
		var action: String = a
		if lacks(action):
			continue
		entries.append(["%s %s" % [Actions.all()[a].label, who],
			func(): draft.add({ type = "action", action = action, target = id, at = _draft_end() })])
	view.show_menu(screen, entries)


## A person clicked in the draft's text: the same menu, for the branch they are in.
func _on_person(id: int, branch: int) -> void:
	draft.cursor = branch
	var screen := view.mouse
	if id < 0:
		_person_menu(Order.THEM, "them", null, screen)
		return
	var at: Variant = null
	for c in state.others:
		if c.id == id:
			at = c.pos
	_person_menu(id, roster[id].name, at, screen)


func _on_button(what: String) -> void:
	view.close_menu()
	match what:
		"if": _pick_subject(draft.add_if, false)
		"and": _pick_subject(draft.add_and, _has_event())
		"otherwise": draft.cursor = Draft.OTHERWISE
		"done": draft.done()
		"wait": view.show_menu(view.mouse, WAITS.map(func(s):
			return ["Wait %.1f s" % s, func(): draft.add({ type = "wait", seconds = s })]))
		"undo": draft.undo()
		"clear": draft.clear()
		"confirm": _confirm()
		"stop": send({ type = "stop_waiting" })


func _has_event() -> bool:
	return draft.open.branches[draft.cursor].when.any(func(c): return IfOrder.EVENTS.has(c.on))


## Picking a trigger: first who it is about, then what they do. One event per branch.
func _pick_subject(add: Callable, no_events: bool) -> void:
	var screen := view.mouse
	var subjects := [[IfOrder.SOMEONE, "someone", Outline.PERSON]]
	for id in roster:
		if id != me_id:
			subjects.append([id, roster[id].name, roster[id].color.lightened(0.3)])
	view.show_menu(screen, subjects.map(func(s): return [s[1] + "...", func(): _pick_trigger(add, no_events, s, screen), s[2]]))


func _pick_trigger(add: Callable, no_events: bool, subject: Array, screen: Vector2) -> void:
	var triggers := IfOrder.STATES.duplicate()
	if not no_events:
		triggers = IfOrder.EVENTS.merged(triggers)
	if subject[0] == IfOrder.SOMEONE:
		triggers.erase("unseen")
	view.show_menu(screen, triggers.keys().map(func(on):
		return ["if " + triggers[on] % subject[1], func(): add.call({ on = on, who = subject[0] }), subject[2]]))


## The menu for an object: look at it, and the actions that fit it and reach it from where the
## draft ends. Actions never add walks, so an action shows only once a waypoint is close enough;
## in a conditional's branch, every action it could take.
func _on_object(object_name: String, screen: Vector2) -> void:
	var obj: WorldObject = objects[object_name]
	var at := obj.point()
	var entries := [["Look at %s" % obj.label(), func(): draft.add({ type = "look", at = at, about = object_name })]]
	for a in Actions.available(obj, _predicted(obj), _draft_end(), _unchecked()):
		var action: String = a
		if action == "swap":
			if containers.has(object_name):
				entries.append(["%s %s..." % [Actions.all()[a].label, obj.label()], func(): _open_swap(object_name)])
			continue
		entries.append(["%s %s" % [Actions.all()[a].label, obj.label()],
			func(): draft.add({ type = "action", action = action, object = object_name, at = at })])
	view.show_menu(screen, entries)


## The swap panel for a searched container; its choice becomes one drafted swap.
func _open_swap(object_name: String) -> void:
	var obj: WorldObject = objects[object_name]
	for c in view.swap_panel.chosen.get_connections():
		view.swap_panel.chosen.disconnect(c.callable)
	view.swap_panel.chosen.connect(func(take, leave):
		if not (take.is_empty() and leave.is_empty()):
			draft.add({ type = "action", action = "swap", object = object_name, at = obj.point(), take = take, leave = leave }))
	var worlds := Foresight.here(self)
	view.swap_panel.open(obj.label(), Foresight.inside(worlds, object_name), Foresight.carried(worlds))


## An object's properties as they will be after the queued and drafted actions on it.
func _predicted(obj: WorldObject) -> Dictionary:
	var props := obj.props()
	props.merge(_changes().get(obj.name, {}), true)
	return props


## What the queued and drafted actions will set on objects, assuming they work (name: properties).
func _changes() -> Dictionary:
	var out := {}
	for st in state.me.steps + draft.before():
		if st.has("object"):
			if not out.has(st.object):
				out[st.object] = {}
			out[st.object].merge(Actions.all()[st.action].get("effects", {}), true)
	return out


func _on_dev(option: String, on: bool) -> void:
	match option:
		"collision":
			view.world.show_collision = on
		"report", "give":
			if option == "report" and view.report.visible:
				view.report.hide()
			else:
				send({ "type": "dev", option: true })
			return
		"see_all":
			show_ghosts = on
		"timeline":
			view.timeline.visible = on
	send({ type = "dev", see_all = show_ghosts or view.timeline.visible })


func _draft_walk(to: Vector3, about: Variant = null) -> void:
	if nav_ready and not state.is_empty() and not _try_walk(to, about):
		view.say(to, "can't go there", Color(1, 0.5, 0.5))


## Sketches a walk if a route leads there. `about`: what the player named as its place, if anything.
func _try_walk(to: Vector3, about: Variant = null) -> bool:
	if not nav_ready or state.is_empty() or not Nav.reachable(world, _draft_end(), to, _doors()):
		return false
	var step := { type = "walk", to = to, path = Nav.path(world, _draft_end(), to, _doors()) }
	if about != null:
		step.about = about
	draft.add(step)
	return true


## The doors a sketched walk may use.
func _doors() -> Array:
	return WorldObject.passable(objects, WorldObject.all_open(objects) if _unchecked() else _changes())


## Whether the next step can't be checked: in a branch or after an `until`, nobody knows where the
## character will be.
func _unchecked() -> bool:
	return draft.in_branch() or draft.steps.any(Draft.is_until) or state.me.get("orders", []).any(Draft.is_until)


func _route(to: Vector3) -> float:
	return Order.path_length(Nav.path(world, _draft_end(), to, _doors()))


## The spot beside an object with the shortest route, or null.
func _beside(obj: WorldObject) -> Variant:
	var spots := obj.sides(BESIDE)
	if not obj.kind().get("openable", false):
		spots.clear()
		for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var off := (way * (obj.size / 2 + Vector2.ONE * BESIDE)).rotated(obj.rotation)
			spots.append(obj.point() + Vector3(off.x, 0, off.y))
	var best: Variant = null
	for spot in spots:
		if Nav.reachable(world, _draft_end(), spot, _doors()) and (best == null or _route(spot) < _route(best)):
			best = spot
	return best


func sees(id: int) -> bool:
	return state.others.any(func(c): return c.id == id)


func carried() -> Array:
	var out: Array = [] if state.me.hands.is_empty() else [state.me.hands]
	for p in state.me.pockets:
		out.append_array(p.items)
	return out


## What the player will miss for an action when the draft ends, or "".
func lacks(action: String) -> String:
	return Foresight.lacks(Foresight.here(self), action)


## The height of the floor the character is on.
func floor_height() -> float:
	return state.me.pos.y if not state.is_empty() else 0.0


## How many more orders fit after the draft.
func queue_room() -> int:
	return GameServer.MAX_QUEUE - _count(draft.steps) - _count(state.me.orders)


static func _count(steps: Array) -> int:
	var n := steps.size()
	for st in steps:
		if st.type == "if":
			n += _count(st.otherwise)
			for b in st.branches:
				n += b.when.size() + _count(b.steps)
	return n


## Which way the character will face when the draft ends.
func _draft_facing() -> float:
	return _draft_view().get("face", state.me.facing)


## After an interrupt: the cancelled steps come back as the draft, ahead of anything already
## sketched, so Space carries on as planned. Walks are re-planned from where the character stands;
## the first that no longer works ends the draft there (in a branch, only that walk goes).
func _redraft(cancelled: Array) -> void:
	var steps := cancelled + draft.message()
	var writing := draft.is_open()
	var cursor := draft.cursor
	draft.clear()
	for i in steps.size():
		var st: Dictionary = steps[i]
		if st.type != "if":
			if not _readd(st):
				return
			continue
		for b in st.branches:
			draft.add_if(b.when[0])
			for c in b.when.slice(1):
				draft.add_and(c)
			for inner in b.steps:
				_readd(inner)
		draft.cursor = Draft.OTHERWISE
		var whole: bool = st.otherwise.all(_readd)
		if whole and writing and i == steps.size() - 1:
			draft.cursor = cursor
			return
		draft.done()
		if not whole:
			return


func _readd(st: Dictionary) -> bool:
	if st.type == "walk":
		var before := draft.current().size()
		_draft_walk(st.to, st.get("about"))
		return draft.current().size() > before
	var step := st.duplicate()
	step.erase("penalty")
	step.erase("past")
	if step.type == "action" and not step.has("at"):
		step.at = _draft_end()
	draft.add(step)
	return true


## Closes an open conditional first, so sending always takes a look at the whole draft.
func _confirm() -> void:
	if draft.is_open():
		draft.done()
		return
	if draft.steps.is_empty():
		send({ type = "wait" })
		return
	var problems := Foresight.problems(self)
	if not problems.is_empty():
		view.say(state.me.pos, Foresight.text(problems[0], self), Color(1, 0.5, 0.5))
		return
	send({ type = "orders", steps = draft.message() })
	draft.clear()


## Where the next sketched step starts: the last walk before it, else the last confirmed waypoint.
func _draft_end() -> Vector3:
	var before := draft.before()
	for i in range(before.size() - 1, -1, -1):
		if before[i].type == "walk":
			return before[i].to
	return _confirmed_end()


## Where the confirmed queue ends.
func _confirmed_end() -> Vector3:
	var end: Vector3 = state.me.pos
	for plan: PackedVector3Array in state.me.plans:
		if not plan.is_empty():
			end = plan[-1]
	return end


## A point 0.7 m short of a target (inside punch reach), coming from where the draft ends.
func _approach(at: Vector3) -> Vector3:
	var from := _draft_end()
	var d := Vector3(at.x - from.x, 0, at.z - from.z)
	return at if d.length() < 0.7 else at - d.normalized() * 0.7


## The first point on the way to someone from which a hit would land, or null when there is no way or
## the draft already ends within reach.
func _into_reach(at: Vector3) -> Variant:
	var from := _draft_end()
	if not nav_ready or Actions.connects("unarmed", from, at):
		return null
	var near := _approach(at)
	if not Nav.reachable(world, from, near, _doors()):
		return null
	var path := Nav.path(world, from, near, _doors())
	var limit := Actions.hit_range("unarmed") - REACH_MARGIN
	for i in range(1, path.size()):
		var steps := maxi(ceili(path[i - 1].distance_to(path[i]) / 0.02), 1)
		for k in range(1, steps + 1):
			var p := path[i - 1].lerp(path[i], float(k) / steps)
			if ReachLine.gap(p, at) <= limit and absf(p.y - at.y) < 1.5:
				return p
	return null


## The distance line: to the person under the mouse, else to the nearest one close enough. It starts
## at the spot under the mouse when that is near them (where a walk would end), else where the draft
## ends, else at the player's character.
func _update_reach(shown: Array[Dictionary]) -> void:
	view.reach.from = null
	view.reach.to = null
	var others := shown.slice(1)
	var start: Vector3 = shown[0].pos if draft.steps.is_empty() else _draft_end()
	if view.on_map():
		var under := view.character_at(view.mouse)
		if not under.is_empty() and under.id != me_id:
			if absf(under.pos.y - start.y) < 1.5:
				view.reach.from = start
				view.reach.to = under.pos
			return
		if under.is_empty() and _reach_to(view.pick(view.mouse), others) and _can_walk(view.reach.from):
			return
	view.reach.from = null
	view.reach.to = null
	_reach_to(start, others)


func _can_walk(to: Vector3) -> bool:
	return nav_ready and Nav.reachable(world, _draft_end(), to, _doors())


func _reach_to(start: Vector3, others: Array) -> bool:
	var best := ReachLine.SHOW
	for c in others:
		var d := ReachLine.gap(start, c.pos)
		if d <= best and absf(c.pos.y - start.y) < 1.5:
			best = d
			view.reach.from = start
			view.reach.to = c.pos
	return view.reach.to != null


func send(msg: Dictionary) -> void:
	peer.set_target_peer(1)
	peer.put_packet(var_to_bytes(msg))


func _process(delta: float) -> void:
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var msg = bytes_to_var(peer.get_packet())
		if msg is Dictionary:
			_handle(msg)
	if not state.is_empty():
		clock = minf(clock + delta, state.t + 0.1)
		view.fight.clock = clock
	_update_view(delta)


func _handle(msg: Dictionary) -> void:
	match msg.get("type"):
		"welcome":
			me_id = msg.you
			var path: String = msg.map
			if path.begins_with("res://maps/") and path.ends_with(".tscn"):
				map = load(path).instantiate()
				WorldBuilder.build(map, world, objects)
				view.world.pieces = WorldBuilder.pieces(map)
				view.world.known = known
				for object_name in objects:
					Outline.labels[object_name] = objects[object_name].label()
				view.world.objects = objects
				view.world.space = world.get_world_3d().direct_space_state
				_bake()
		"roster":
			roster = msg.roster
		"report":
			view.report.open(msg.reports, me_id)
		"state":
			state = msg
			view.world.blood.append_array(msg.blood)
			view.out.senses = msg.me.out
			for action in msg.me.odds:
				odds[action] = odds.get(action, {}).merged(msg.me.odds[action], true)
			clock = clampf(clock, msg.t - 0.05, msg.t + 0.1)
			view.fight.me = me_id
			for object_name in msg.get("objects", {}):
				if objects.has(object_name):
					objects[object_name].set_state(msg.objects[object_name])
					known[object_name] = true
			in_sight = msg.get("objects", {}).keys()
			containers.merge(msg.get("containers", {}), true)
			for object_name in msg.get("containers", {}):
				searched[object_name] = true
				for item in msg.containers[object_name]:
					Outline.items[item.id] = Items.label(item)
			for item in carried():
				Outline.items[item.id] = Items.label(item)
			for c in msg.others:
				last_seen[c.id] = c.pos
			for e in msg.events:
				if e.kind == "interrupted" and e.actor == me_id:
					view.camera_free = false
					if not state.me.autopilot:
						_redraft(e.cancelled)
				var col: Color = roster[e.actor].color if roster.has(e.actor) else Color.WHITE
				var text := EventText.text(e, roster)
				print("[%.1f s] %s's client: %s" % [e.t, EventText.name_of(me_id, roster), text])
				if e.kind == "checked":
					checkup = ["%s, checked: %s" % [EventText.name_of(e.target, roster), "; ".join(e.found)], e.t + CHECK_SHOWN]
				if e.kind == "hears" and state.me.out != null:
					view.out.hear(e.sound, WorldView.project(e.pos - state.me.pos).angle())
				if not view.fight.add(e, roster):
					view.say(e.pos, text, col)


func _bake() -> void:
	var nav := await Nav.bake(world)
	for i in nav.get_polygon_count():
		var poly := PackedVector3Array()
		for v in nav.get_polygon(i):
			poly.append(nav.vertices[v])
		view.world.nav_polys.append(poly)
	nav_ready = true


## Characters move smoothly between the server's 0.1 s updates.
func _update_view(delta: float) -> void:
	if state.is_empty():
		return
	var shown: Array[Dictionary] = []
	var seen: Array[int] = []
	for c in [state.me] + state.others:
		var d: Dictionary = c.duplicate()
		var s = _shown.get(c.id)
		if s == null or s.pos.distance_to(c.pos) > 2.0:
			s = { pos = c.pos, facing = c.facing }
		else:
			var k := minf(1.0, delta * SMOOTHING)
			s.pos = s.pos.lerp(c.pos, k)
			s.facing = lerp_angle(s.facing, c.facing, k)
		_shown[c.id] = s
		d.pos = s.pos
		d.facing = s.facing
		if c.id == me_id:
			_attach_to(d, c.pos, s.pos)
		if c.id != me_id:
			seen.append(c.id)
		shown.append(d)
	shown[0].seen = seen
	view.world.characters = shown
	view.world.focus = 0
	_update_reach(shown)
	var waiting: String = state.waiting
	if waiting == "you":
		waiting = "you" if is_inf(state.timer) else "you (%.0f s)" % maxf(state.timer, 0)
	_show_chances()
	var dv := _draft_view()
	view.world.draft = dv
	_update_dev(seen, dv.get("steps", []))
	view.outline.update(state.me.orders, draft, roster, state.me.endless)
	_show_condition()
	var carrying := []
	if not state.me.hands.is_empty():
		carrying.append("%s in hand" % Items.label(state.me.hands))
	for p in state.me.pockets:
		for item in p.items:
			carrying.append("%s (%s)" % [Items.label(item), p.name])
	view.hud.text = "Clock: %.1f s\nWaiting for: %s\nCarrying %.1f/%.0f kg: %s" % [
		state.t, waiting if waiting else "nobody",
		state.me.weight, state.me.weight_limit, ", ".join(carrying) if carrying else "nothing"]


## The chance of each order that can fail, and of all of them together.
func _show_chances() -> void:
	Chances.rate(state.me.steps, self)
	var all := Chances.rate(state.me.orders, self) * Chances.rate(draft.steps, self)
	view.show_total(all if state.me.out == null and not (state.me.orders.is_empty() and draft.steps.is_empty()) else -1.0)


## The chance that an action works, or -1 when it doesn't roll. `who`: whom its branch is about.
func chance_of(st: Dictionary, penalty: int, who: int) -> float:
	if not odds.has(st.action):
		return -1.0
	var id: int = st.get("target", who if Actions.all()[st.action].get("kind") == "defence" else me_id)
	if id < 0:
		id = who if who >= 0 else _nearest()
	var by: Dictionary = odds[st.action]
	var chances: Array = by.get(id, by.get(Odds.AVERAGE, [-1.0]))
	return chances[mini(penalty, chances.size() - 1)]


func _nearest() -> int:
	var best := Odds.AVERAGE
	var near := INF
	for c in state.others:
		if not c.down and c.pos.distance_to(state.me.pos) < near:
			near = c.pos.distance_to(state.me.pos)
			best = c.id
	return best


## Signs in words, until the art shows them.
func _show_condition() -> void:
	var lines := []
	for c in [state.me] + state.others:
		var signs: Array = c.get("feelings", c.get("outside", [])) + c.marks.map(Signs.text)
		if signs:
			lines.append("%s: %s" % [Outline.person(c.id, roster, -2, ""), "; ".join(signs)])
	if checkup[0] and state.t < checkup[1]:
		lines.append("[color=#cde]%s[/color]" % checkup[0])
	view.condition.visible = not lines.is_empty()
	view.condition.text = "\n".join(lines)


## The draft as the view draws it: routes, looks from the waypoint where each one sits, and tags
## with when each step ends. A draft runs in the order it was placed, after the confirmed queue.
func _draft_view() -> Dictionary:
	if draft.steps.is_empty():
		return {}
	var out := { plans = [], branch_plans = [], looks = [], tags = [], steps = [], end = _draft_end() }
	var at := { from = _confirmed_end(), face = state.me.facing, look = null, ends = 0.0 }
	if not state.me.steps.any(func(s): return s.get("looks", false)):
		for c in state.others:
			if c.id == state.me.get("tracking", -1):
				at.look = c.pos
	for st in state.me.steps:
		at.ends = maxf(at.ends, st.ends)
	_sketch(draft.steps, at, out, false)
	out.face = at.face
	return out


## Adds steps to the view from `at` (position, facing, look and time where they start), and notes on
## each when it ends. `branch`: a conditional's branch, timed from when it can start.
func _sketch(steps: Array, at: Dictionary, out: Dictionary, branch: bool) -> void:
	for d in steps:
		if d.type == "if":
			var lag := 0.0
			for b in d.branches:
				lag += IfOrder.LAG * b.when.size()
			for b in d.branches:
				var start := at.duplicate()
				start.ends = lag
				_sketch(b.steps, start, out, true)
			at.ends += lag
			_sketch(d.otherwise, at, out, false)
			continue
		var seconds := 0.0
		var text: String = d.type
		match d.type:
			"walk":
				(out.branch_plans if branch else out.plans).append(d.path)
				if at.look != null:
					out.looks.append([at.from, at.look])
				seconds = Order.path_length(d.path) / state.me.speed
				if at.look != null:
					at.face = Order.turn_time(at.face, d.to, at.look)[1]
				elif d.path.size() >= 2:
					var seg: Vector3 = d.path[-1] - d.path[-2]
					at.face = atan2(seg.z, seg.x)
				at.from = d.to
			"look":
				text = "turn"
				at.look = null if d.get("target", 0) == Order.THEM else d.at
				if at.look != null:
					out.looks.append([at.from, at.look])
					var turn := Order.turn_time(at.face, at.from, at.look)
					seconds = turn[0]
					at.face = turn[1]
			"action":
				seconds = Actions.seconds(d.action) * state.me.slow
				if not (d.has("target") or d.has("object")):
					seconds *= Actions.all()[d.action].get("self_slow", 1.0)
				text = d.action
			"wait":
				seconds = 0.0 if is_inf(d.seconds) else d.seconds
		at.ends += seconds
		if d.type != "wait" or not is_inf(d.seconds):
			d.ends = at.ends
			d.plus = branch
			if d.type != "wait" and d.get("about") not in Places.ALL:
				out.tags.append([d.get("to", d.get("at")), at.ends, branch, d.get("chance", -1.0)])
		if not branch:
			out.steps.append({ text = text, seconds = seconds, ends = at.ends })


## Dev data: unseen characters as ghosts, autopilot switches and the timeline.
func _update_dev(seen: Array[int], draft_steps: Array) -> void:
	var dev: Array = state.get("dev", [])
	var ghosts: Array[Dictionary] = []
	var auto := { me_id: state.me.autopilot }
	for c in dev:
		auto[c.id] = c.autopilot
		if show_ghosts and c.id != me_id and not seen.has(c.id):
			ghosts.append(c)
	view.world.ghosts = ghosts
	view.dev.set_characters(roster, auto)
	if not view.timeline.visible:
		return
	var rows := []
	var waiting := []
	for c in dev if not dev.is_empty() else [state.me]:
		var mine: bool = c.id == me_id
		var label: String = c.name + (" (AI)" if c.autopilot else "")
		var busy: bool = c.steps.any(func(st): return not String(st.text).begins_with("wait"))
		if not busy and not (mine and not draft_steps.is_empty()):
			waiting.append(label)
			continue
		rows.append({ name = label, color = c.color, steps = c.steps, draft = draft_steps if mine else [], idle = "" })
	view.timeline.waiting = ", ".join(waiting)
	view.timeline.rows = rows


## Routes and looks that start at the server's position start at the smoothed one instead.
func _attach_to(d: Dictionary, raw: Vector3, smooth: Vector3) -> void:
	var plans := []
	for plan: PackedVector3Array in d.plans:
		var p := plan.duplicate()
		if not p.is_empty() and p[0] == raw:
			p[0] = smooth
		plans.append(p)
	d.plans = plans
	var looks := []
	for pair in d.looks:
		looks.append([smooth if pair[0] == raw else pair[0], pair[1]])
	d.looks = looks


func _exit_tree() -> void:
	if map:
		map.free()
