class_name GameClient
extends Node

## Connects to a server and draws only what it is sent. Clicks sketch a draft of orders on this
## client; Space sends the draft (or a wait when it is empty), Backspace erases the last step, Esc all.
## Put it in a SubViewport with its own 3D world when several clients share one window.

const SMOOTHING := 12.0

var peer := ENetMultiplayerPeer.new()
var view := DebugView.new()
var world := Node3D.new()
var map: Node
var objects := {}
var me_id := -1
var roster := {}
var state := {}
var draft: Array[Dictionary] = []
var nav_ready := false
var show_ghosts := false
## What each searched container held when last near it (name: items).
var containers := {}
## The match clock as the client estimates it between updates, for fight timings.
var clock := 0.0
var _shown := {}


func connect_to(address: String, port := GameServer.PORT) -> Error:
	add_child(world)
	add_child(view)
	view.allow_tab = false
	view.ground_clicked.connect(_draft_walk)
	view.look_clicked.connect(func(p): draft.append({ type = "look", at = p }))
	view.target_clicked.connect(_on_target)
	view.object_clicked.connect(_on_object)
	view.confirm_pressed.connect(_confirm)
	view.undo_pressed.connect(func(): draft.pop_back())
	view.clear_pressed.connect(func(): draft.clear())
	view.dev.changed.connect(_on_dev)
	view.sight_button.toggled.connect(func(on): send({ type = "settings", stop_on_sight = on }))
	view.dev.autopilot.connect(func(id, on): send({ type = "dev", autopilot = id, on = on }))
	return peer.create_client(address, port)


## The menu for a character the player sees: look, walk up, and the actions that reach them from
## where the draft ends. On the player's own character: actions on oneself, like block.
func _on_target(target: Dictionary, screen: Vector2) -> void:
	var entries := []
	if target.id == me_id:
		for a in Actions.on_self():
			var action: String = a
			entries.append([Actions.all()[a].label, func(): draft.append({ type = "action", action = action, at = _draft_end() })])
		if not entries.is_empty():
			view.show_menu(screen, entries)
		return
	var who: String = target.name
	var at: Vector3 = target.pos
	var id: int = target.id
	entries = [
		["Look at %s" % who, func(): draft.append({ type = "look", at = at, target = id })],
		["Walk to %s" % who, func(): _draft_walk(_approach(at))],
	]
	for a in Actions.on_character(_draft_end(), at):
		var action: String = a
		entries.append(["%s %s" % [Actions.all()[a].label, who],
			func(): draft.append({ type = "action", action = action, target = id, at = _draft_end() })])
	view.show_menu(screen, entries)


## The menu for an object: look at it, and the actions that fit it and reach it from where the
## draft ends. Actions never add walks, so an action shows only once a waypoint is close enough.
func _on_object(object_name: String, screen: Vector2) -> void:
	var obj: WorldObject = objects[object_name]
	var at := obj.point()
	var entries := [["Look at the %s" % obj.label(), func(): draft.append({ type = "look", at = at })]]
	for a in Actions.available(obj, _predicted(obj), _draft_end()):
		var action: String = a
		if action == "swap":
			if containers.has(object_name):
				entries.append(["%s the %s..." % [Actions.all()[a].label, obj.label()], func(): _open_swap(object_name)])
			continue
		entries.append(["%s the %s" % [Actions.all()[a].label, obj.label()],
			func(): draft.append({ type = "action", action = action, object = object_name, at = at })])
	view.show_menu(screen, entries)


## The swap panel for a searched container; its choice becomes one drafted swap.
func _open_swap(object_name: String) -> void:
	var obj: WorldObject = objects[object_name]
	var carried: Array = [] if state.me.hands.is_empty() else [state.me.hands]
	for p in state.me.pockets:
		carried.append_array(p.items)
	for c in view.swap_panel.chosen.get_connections():
		view.swap_panel.chosen.disconnect(c.callable)
	view.swap_panel.chosen.connect(func(take, leave):
		if not (take.is_empty() and leave.is_empty()):
			draft.append({ type = "action", action = "swap", object = object_name, at = obj.point(), take = take, leave = leave }))
	view.swap_panel.open(obj.label(), containers[object_name], carried)


## An object's properties as they will be after the queued and drafted actions on it.
func _predicted(obj: WorldObject) -> Dictionary:
	var props := obj.props()
	props.merge(_changes().get(obj.name, {}), true)
	return props


## What the queued and drafted actions will set on objects, assuming they work (name: properties).
func _changes() -> Dictionary:
	var out := {}
	for st in state.me.steps + draft:
		if st.has("object"):
			if not out.has(st.object):
				out[st.object] = {}
			out[st.object].merge(Actions.all()[st.action].get("effects", {}), true)
	return out


func _on_dev(option: String, on: bool) -> void:
	match option:
		"collision":
			view.world.show_collision = on
		"see_all":
			show_ghosts = on
		"timeline":
			view.timeline.visible = on
	send({ type = "dev", see_all = show_ghosts or view.timeline.visible })


func _draft_walk(to: Vector3) -> void:
	if not nav_ready or state.is_empty():
		return
	var from := _draft_end()
	var doors := WorldObject.passable(objects, _changes())
	if not Nav.reachable(world, from, to, doors):
		view.say(to, "can't go there", Color(1, 0.5, 0.5))
		return
	draft.append({ type = "walk", to = to, path = Nav.path(world, from, to, doors) })


## After an interrupt: the cancelled steps come back as the draft, ahead of anything already
## sketched, so Space carries on as planned. Walks are re-planned from where the character stands;
## the first that no longer works ends the draft there.
func _redraft(cancelled: Array) -> void:
	var steps := cancelled.duplicate()
	for d in draft:
		var st: Dictionary = d.duplicate()
		st.erase("path")
		steps.append(st)
	draft.clear()
	for st in steps:
		if st.type == "walk":
			var before := draft.size()
			_draft_walk(st.to)
			if draft.size() == before:
				return
		else:
			if not st.has("at"):
				st.at = _draft_end()
			draft.append(st)


func _confirm() -> void:
	if draft.is_empty():
		send({ type = "wait" })
		return
	var steps := []
	for d in draft:
		var step := d.duplicate()
		step.erase("path")
		steps.append(step)
	send({ type = "orders", steps = steps })
	draft.clear()


## Where the next sketched step starts: the last drafted walk, else the last confirmed waypoint.
func _draft_end() -> Vector3:
	for i in range(draft.size() - 1, -1, -1):
		if draft[i].type == "walk":
			return draft[i].to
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
				view.world.objects = objects
				view.world.space = world.get_world_3d().direct_space_state
				_bake()
		"roster":
			roster = msg.roster
		"state":
			state = msg
			clock = clampf(clock, msg.t - 0.05, msg.t + 0.1)
			view.fight.me = me_id
			for object_name in msg.get("objects", {}):
				if objects.has(object_name):
					objects[object_name].set_state(msg.objects[object_name])
			containers.merge(msg.get("containers", {}), true)
			for e in msg.events:
				if e.kind == "interrupted" and e.actor == me_id and not state.me.autopilot:
					_redraft(e.cancelled)
				var col: Color = roster[e.actor].color if roster.has(e.actor) else Color.WHITE
				var text := EventText.text(e, roster)
				print("[%.1f s] %s's client: %s" % [e.t, EventText.name_of(me_id, roster), text])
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
	var waiting: String = state.waiting
	if waiting == "you":
		waiting = "you" if is_inf(state.timer) else "you (%.0f s)" % maxf(state.timer, 0)
	var dv := _draft_view()
	view.world.draft = dv
	_update_dev(seen, dv.get("steps", []))
	var sketch := ", ".join(draft.map(func(d): return d.get("action", d.type))) if draft else "nothing (Space waits)"
	var hurt := []
	for part in state.me.wounds:
		hurt.append("%s %d" % [part, state.me.wounds[part]])
	var carrying := []
	if not state.me.hands.is_empty():
		carrying.append("%s in hand" % Items.label(state.me.hands))
	for p in state.me.pockets:
		for item in p.items:
			carrying.append("%s (%s)" % [Items.label(item), p.name])
	view.hud.text = "Clock: %.1f s\nWaiting for: %s\nYou: %s\nDraft: %s\nWounds: %s\nCarrying %.1f/%.0f kg: %s" % [
		state.t, waiting if waiting else "nobody", state.me.queue, sketch, ", ".join(hurt) if hurt else "none",
		state.me.weight, state.me.weight_limit, ", ".join(carrying) if carrying else "nothing"]


## The draft as the view draws it: routes, looks from the waypoint where each one sits, and tags
## with when each step ends. A draft runs in the order it was placed, after the confirmed queue.
func _draft_view() -> Dictionary:
	if draft.is_empty():
		return {}
	var plans := []
	var looks := []
	var tags := []
	var steps := []
	var look: Variant = null
	if state.me.steps.is_empty():
		for c in state.others:
			if c.id == state.me.get("tracking", -1):
				look = c.pos
	var from := _confirmed_end()
	var face: float = state.me.facing
	var ends := 0.0
	for st in state.me.steps:
		ends = maxf(ends, st.ends)
	for d in draft:
		var seconds := 0.0
		var track := "move"
		var text: String = d.type
		match d.type:
			"walk":
				plans.append(d.path)
				if look != null:
					looks.append([from, look])
				seconds = Order.path_length(d.path) / Simulation.WALK_SPEED
				if look != null:
					face = Order.turn_time(face, d.to, look)[1]
				elif d.path.size() >= 2:
					var seg: Vector3 = d.path[-1] - d.path[-2]
					face = atan2(seg.z, seg.x)
				from = d.to
			"look":
				look = d.at
				looks.append([from, look])
				var turn := Order.turn_time(face, from, d.at)
				seconds = turn[0]
				face = turn[1]
				text = "turn"
			"action":
				seconds = Actions.seconds(d.action)
				track = Actions.all()[d.action].get("track", "act")
				text = d.action
		ends += seconds
		tags.append([d.get("to", d.get("at")), ends])
		steps.append({ track = track, text = text, seconds = seconds, ends = ends })
	return { plans = plans, looks = looks, tags = tags, steps = steps, end = _draft_end() }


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
