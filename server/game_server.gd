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
		"wait":
			if ch.idle():
				sim.order(ch, WaitOrder.new(1.0))
		"orders":
			var steps = msg.get("steps")
			if not steps is Array or ch.tracks.move.size() + steps.size() > MAX_QUEUE:
				return
			var orders: Array[Order] = []
			var waypoint := _last_waypoint(ch)
			var last: Order = ch.tracks.move.back() if not ch.tracks.move.is_empty() else null
			var look: Variant = last.look if last is LookOrder else null
			var look_name: String = last.look_name if last is LookOrder else ""
			for step in steps:
				if not step is Dictionary:
					return
				var to = step.get("to")
				var at = step.get("at")
				var target = step.get("target")
				match step.get("type"):
					"walk":
						if not (to is Vector3 and to.is_finite()) or not sim.reachable(waypoint, to):
							outbox[from].append({ t = sim.time, kind = "refused", actor = ch.id, pos = to if to is Vector3 else ch.pos })
							_send_state(from)
							return
						orders.append(WalkOrder.new(to, look, look_name))
						waypoint = to
					"look":
						if not (at is Vector3 and at.is_finite()):
							return
						look = at
						look_name = ""
						if target is int and ch.seen.has(target):
							look = target
							look_name = sim.characters[target].name
						orders.append(LookOrder.new(look, look_name))
					_:
						return
			for o in orders:
				sim.order(ch, o)
	_send_state(from)


func _last_waypoint(ch: SimCharacter) -> Vector3:
	for i in range(ch.tracks.move.size() - 1, -1, -1):
		if ch.tracks.move[i] is WalkOrder:
			return ch.tracks.move[i].target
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
			others.append(c.public_snapshot())
	var waiting := "you" if ch.idle() else ("another player" if not sim.waiting_for().is_empty() else "")
	_send(id, { type = "state", t = sim.time, me = ch.snapshot(sim), others = others,
		waiting = waiting, timer = ch.timer, events = outbox[id], dev = _dev_data(id) })
	outbox[id] = []


## Everyone's full snapshot, for a client with "see all" on; empty otherwise.
func _dev_data(id: int) -> Array:
	if not DEV_TOOLS or not dev_viewers.has(id):
		return []
	return sim.characters.map(func(c): return c.snapshot(sim))


func _send(id: int, msg: Dictionary) -> void:
	peer.set_target_peer(id)
	peer.put_packet(var_to_bytes(msg))
