class_name GameServer
extends Node

## Runs the simulation and talks to clients over ENet.
## Clients send orders; each one gets back only what its own character perceives.

const PORT := 7777
const SEND_INTERVAL := 0.1
const MAX_QUEUE := 50
## Dev tools let a client see everything and switch autopilot on any character. Off for real matches.
const DEV_TOOLS := true
const SPAWNS := [Vector3(3, 0, 4), Vector3(7, 0, 6)]
const NAMES := ["Ana", "Bruno"]
const COLORS := [Color("d9665f"), Color("6f9fd8")]

var map_path: String
var players_needed := 2
var sim := Simulation.new()
var peer := ENetMultiplayerPeer.new()
var characters := {}
var outbox := {}
var dev_viewers := {}
var found_blood := {}
var _send_clock := 0.0


## bind_ip "127.0.0.1" accepts only this computer; "*" accepts the network.
func start(path: String, port := PORT, bind_ip := "127.0.0.1") -> Error:
	map_path = path
	add_child(sim)
	var map: Node = load(path).instantiate()
	await sim.load_map(map)
	map.free()
	sim.event.connect(_on_event)
	peer.set_bind_ip(bind_ip)
	var err := peer.create_server(port, NAMES.size())
	if err == OK:
		peer.peer_connected.connect(_on_join)
	return err


func _on_join(id: int) -> void:
	if characters.size() >= NAMES.size():
		peer.disconnect_peer(id)
		return
	var i := characters.size()
	characters[id] = sim.add_character(NAMES[i], SPAWNS[i], COLORS[i])
	outbox[id] = []
	_send(id, { type = "welcome", you = characters[id].id, map = map_path })
	for p in characters:
		_send(p, { type = "roster", roster = _roster() })
	if characters.size() >= players_needed:
		sim.running = true


func _roster() -> Dictionary:
	var out := {}
	for c in sim.characters:
		out[c.id] = { name = c.name, color = c.color }
	return out


func _process(delta: float) -> void:
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		var msg = bytes_to_var(peer.get_packet())
		if msg is Dictionary and characters.has(from):
			_handle(from, msg)
	_send_clock += delta
	if _send_clock >= SEND_INTERVAL:
		_send_clock = 0.0
		for id in characters:
			_send_state(id)


## Turns a confirmed draft into orders, all or none. A walk must be reachable from the waypoint
## before it; a character can be tracked only if seen now, otherwise the look falls back to the clicked spot.
## An action must reach its object from the waypoint before it. Orders run one at a time, in the
## order they were placed.
func _handle(from: int, msg: Dictionary) -> void:
	var ch: SimCharacter = characters[from]
	match msg.get("type"):
		"dev":
			if not DEV_TOOLS:
				return
			if msg.has("see_all"):
				if msg.see_all:
					dev_viewers[from] = true
				else:
					dev_viewers.erase(from)
			var id = msg.get("autopilot")
			if id is int and id >= 0 and id < sim.characters.size():
				sim.characters[id].brain = Brain.new() if msg.get("on") else null
			if msg.get("report"):
				_send(from, { type = "report", reports = sim.characters.map(Autopsy.report) })
			if msg.get("give") and ch.hands.is_empty():
				for type in ["bandage", "medic_kit", "knife"]:
					ch.place(Items.make(type))
		"settings":
			if msg.get("stop_on_sight") is bool:
				ch.stop_on_sight = msg.stop_on_sight
		"wait":
			if ch.idle():
				sim.order(ch, WaitOrder.new(1.0))
		"hold_on":
			ch.body.hold_on()
		"stop_waiting":
			ch.stop_waiting(sim)
		"orders":
			var steps = msg.get("steps")
			if not steps is Array:
				return
			var ctx := { waypoint = _last_waypoint(ch), changes = {}, look = null, look_name = "",
				branch = false, nested = false, loose = ch.unsure(), room = MAX_QUEUE - ch.queue.size() }
			var last: Order = null
			for o in ch.planned():
				if o is LookOrder or o is WalkOrder:
					last = o
				elif o is ActionOrder:
					_change(ctx.changes, o)
			if last:
				ctx.look = last.look
				ctx.look_name = last.look_name
			elif ch.track_id >= 0:
				ctx.look = ch.track_id
				ctx.look_name = sim.characters[ch.track_id].name
			var orders = _orders(from, ch, steps, ctx)
			if orders != null:
				for o in orders:
					sim.order(ch, o)
	_send_state(from)


## Steps from a client as orders, or null if any can't be ordered (the client is told which). `ctx`
## is what the steps before leave behind: waypoint, look, object changes, room in the queue. In a
## conditional's branch, and after an `until` (`loose`), nobody knows where the character will be, so reach and sight aren't checked;
## a step that turns out impossible fails when it runs.
func _orders(from: int, ch: SimCharacter, steps: Array, ctx: Dictionary) -> Variant:
	var out := []
	for step in steps:
		ctx.room -= 1
		if not step is Dictionary or ctx.room < 0:
			return null
		var to = step.get("to")
		var at = step.get("at")
		var target = step.get("target")
		var unsure: bool = ctx.branch or ctx.loose
		match step.get("type"):
			"walk":
				var doors: Dictionary = WorldObject.all_open(sim.objects) if unsure else ctx.changes
				if not (to is Vector3 and to.is_finite()) or not sim.reachable(ctx.waypoint, to, doors):
					outbox[from].append({ t = sim.time, kind = "refused", actor = ch.id, pos = to if to is Vector3 else ch.pos })
					return null
				var o := WalkOrder.new(to, ctx.look, ctx.look_name)
				o.changes = ctx.changes.duplicate(true)
				o.about = _about(ch, step)
				out.append(o)
				ctx.waypoint = to
			"look":
				if not (at is Vector3 and at.is_finite()):
					return null
				ctx.look = at
				ctx.look_name = ""
				if unsure and target is int and target == Order.THEM:
					ctx.look = target
					ctx.look_name = "them"
				elif target is int and (ch.seen.has(target) or unsure and _is_other(ch, target)):
					ctx.look = target
					ctx.look_name = sim.characters[target].name
				var o := LookOrder.new(ctx.look, ctx.look_name)
				o.about = _about(ch, step)
				out.append(o)
			"action":
				var o := _action(ch, step, ctx.waypoint, unsure)
				if o == null:
					outbox[from].append({ t = sim.time, kind = "cant_act", actor = ch.id, pos = ch.pos,
						action = str(step.get("action")), object = "that", why = "not possible from there" })
					return null
				out.append(o)
				_change(ctx.changes, o)
			"wait":
				var seconds = step.get("seconds")
				if not (seconds is float and seconds > 0.0) or (is_inf(seconds) and (ctx.branch or not ctx.nested)):
					return null
				var o := WaitOrder.new(seconds)
				o.asked = true
				out.append(o)
			"if":
				var o = null if ctx.nested else _conditional(from, ch, step, ctx)
				if o == null:
					return null
				ctx.loose = ctx.loose or o.is_until()
				out.append(o)
			_:
				return null
	return out


func _conditional(from: int, ch: SimCharacter, step: Dictionary, ctx: Dictionary) -> IfOrder:
	var branches = step.get("branches")
	var otherwise = step.get("otherwise")
	if not (branches is Array and otherwise is Array) or branches.is_empty():
		return null
	var ifs := []
	for b in branches:
		if not (b is Dictionary and b.get("steps") is Array and _valid_when(ch, b.get("when"))):
			return null
		var inside := ctx.duplicate(true)
		inside.branch = true
		inside.nested = true
		inside.room -= b.when.size()
		var orders = _orders(from, ch, b.steps, inside)
		if orders == null:
			return null
		ctx.room = inside.room
		ifs.append({ when = b.when.map(func(c): return { on = c.on, who = c.who }), orders = orders })
	ctx.nested = true
	var other = _orders(from, ch, otherwise, ctx)
	ctx.nested = false
	if other == null:
		return null
	return IfOrder.new(ifs, other if other else [WaitOrder.new(INF)])


## Conditions that make sense together: known triggers about someone else, at most one event, and no
## unnamed person out of sight.
func _valid_when(ch: SimCharacter, when: Variant) -> bool:
	if not when is Array or when.is_empty():
		return false
	var events := 0
	for c in when:
		if not (c is Dictionary and c.get("on") is String and c.get("who") is int):
			return false
		if not (c.who == IfOrder.SOMEONE and c.on != "unseen" or _is_other(ch, c.who)):
			return false
		if IfOrder.EVENTS.has(c.on):
			events += 1
		elif not IfOrder.STATES.has(c.on):
			return false
	return events <= 1


## What the player named for a walk or look, if it is something they may name; it only comes back to them.
func _about(ch: SimCharacter, step: Dictionary) -> Variant:
	var about = step.get("about")
	if about is int and _is_other(ch, about) or about is String and (sim.objects.has(about) or about in Places.ALL):
		return about
	return null


func _is_other(ch: SimCharacter, id: int) -> bool:
	return id >= 0 and id < sim.characters.size() and id != ch.id


## An action step from a client, or null if it can't be ordered from the waypoint before it:
## an object must be in reach; a character must be seen now and in reach of where they are seen.
## `anywhere` (a conditional's branch) skips reach and sight, and allows `them`.
func _action(ch: SimCharacter, step: Dictionary, waypoint: Vector3, anywhere := false) -> ActionOrder:
	var action = step.get("action")
	if not (action is String and Actions.all().has(action)):
		return null
	var item = step.get("item")
	if Actions.acts_on(action, "item"):
		if not item is int:
			return null
		# It may come from a container by then; if it doesn't, the order fails when it runs.
		var o := ActionOrder.new(action)
		o.item = item
		o.item_label = "that"
		for it in sim.objects.values().reduce(func(all, obj): return all + (obj.contents if obj.contents else []), ch.carried()):
			if it.id == item:
				o.item_label = Items.label(it)
		return o
	var on := "object" if step.has("object") else "character" if step.has("target") else "self"
	if not Actions.acts_on(action, on):
		return null
	match on:
		"object":
			var obj = sim.objects.get(step.get("object"))
			if obj is WorldObject and (Actions.could_fit(action, obj) if anywhere else Actions.in_reach(action, obj, waypoint)):
				var o := ActionOrder.new(action, obj.name)
				o.object_label = obj.label()
				if action == "swap":
					var take = step.get("take", [])
					var leave = step.get("leave", [])
					if not (take is Array and leave is Array and ch.searched.has(obj.name)) \
							or (take + leave).any(func(id): return not id is int):
						return null
					o.take = take
					o.leave = leave
				return o
		"character":
			var target = step.get("target")
			if anywhere and target is int and target == Order.THEM:
				return ActionOrder.new(action, target)
			if target is int and _is_other(ch, target) and (anywhere or ch.seen.has(target) \
					and Actions.can_order(action, waypoint, sim.characters[target].pos)):
				var o := ActionOrder.new(action, target)
				o.target_name = sim.characters[target].name
				return o
		"self":
			return ActionOrder.new(action)
	return null


## Adds what an action will set on its object, assuming it works.
func _change(changes: Dictionary, o: ActionOrder) -> void:
	if not o.object:
		return
	if not changes.has(o.object):
		changes[o.object] = {}
	changes[o.object].merge(Actions.all()[o.action].get("effects", {}), true)


func _last_waypoint(ch: SimCharacter) -> Vector3:
	var queue := ch.planned()
	for i in range(queue.size() - 1, -1, -1):
		if queue[i] is WalkOrder:
			return queue[i].target
	return ch.pos


func _on_event(e: Dictionary) -> void:
	for id in characters:
		if e.to.has(characters[id].id):
			var copy := e.duplicate()
			copy.erase("to")
			outbox[id].append(copy)


func _send_state(id: int) -> void:
	var ch: SimCharacter = characters[id]
	var others := []
	for c in sim.characters:
		if ch.seen.has(c.id):
			others.append(c.public_snapshot(ch))
	var waiting := "you" if ch.idle() else ("another player" if not sim.waiting_for().is_empty() else "")
	_send(id, { type = "state", t = sim.time, me = ch.snapshot(sim), others = others,
		waiting = waiting, timer = ch.timer, events = outbox[id], dev = _dev_data(id),
		objects = sim.known_objects(ch), containers = sim.known_contents(ch), blood = _new_blood(id, ch) })
	outbox[id] = []


## Blood on the floor this player sees for the first time.
func _new_blood(id: int, ch: SimCharacter) -> Array:
	var out := []
	if not ch.body.awake:
		return out
	if not found_blood.has(id):
		found_blood[id] = {}
	for i in sim.blood.size():
		if not found_blood[id].has(i) and Perception.can_see(sim.get_world_3d().direct_space_state, ch.pos, ch.facing, ch.fov(), sim.blood[i], [0.05]):
			found_blood[id][i] = true
			out.append(sim.blood[i])
	return out


## Everyone's full snapshot, for a client with "see all" on; empty otherwise.
func _dev_data(id: int) -> Array:
	if not DEV_TOOLS or not dev_viewers.has(id):
		return []
	return sim.characters.map(func(c): return c.snapshot(sim))


func _send(id: int, msg: Dictionary) -> void:
	peer.set_target_peer(id)
	peer.put_packet(var_to_bytes(msg))
