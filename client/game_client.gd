class_name GameClient
extends Node

## Connects to a server, draws only what it is sent, and sends the player's clicks as orders.
## Put it in a SubViewport with its own 3D world when several clients share one window.

const SMOOTHING := 12.0

var peer := ENetMultiplayerPeer.new()
var view := DebugView.new()
var world := Node3D.new()
var map: Node
var me_id := -1
var roster := {}
var state := {}
var _shown := {}


func connect_to(address: String, port := GameServer.PORT) -> Error:
	add_child(world)
	add_child(view)
	view.allow_tab = false
	view.ground_clicked.connect(func(p): send({ type = "walk", to = p }))
	view.look_clicked.connect(func(p): send({ type = "look", at = p }))
	return peer.create_client(address, port)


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
	_update_view(delta)


func _handle(msg: Dictionary) -> void:
	match msg.get("type"):
		"welcome":
			me_id = msg.you
			var path: String = msg.map
			if path.begins_with("res://maps/") and path.ends_with(".tscn"):
				map = load(path).instantiate()
				WorldBuilder.build(map, world)
				view.world.pieces = WorldBuilder.pieces(map)
				view.world.space = world.get_world_3d().direct_space_state
		"roster":
			roster = msg.roster
		"state":
			state = msg
			for e in msg.events:
				var col: Color = roster[e.actor].color if roster.has(e.actor) else Color.WHITE
				var text := EventText.text(e, roster)
				print("[%.1f s] %s's client: %s" % [e.t, EventText.name_of(me_id, roster), text])
				view.say(e.pos, text, col)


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
		waiting = "you (%.0f s)" % maxf(state.timer, 0)
	view.hud.text = "Clock: %.1f s\nWaiting for: %s\nYou: %s" % [state.t, waiting if waiting else "nobody", state.me.queue]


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
