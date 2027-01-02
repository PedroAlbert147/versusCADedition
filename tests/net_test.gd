extends Control

## A server and two clients in one window: Ana on the left, Bruno on the right.
## Each client only knows what the server sends it. Click in a half to give that player orders.
## Bruno starts on autopilot so the clock doesn't stop for him. The decision timer is infinite:
## the clock moves only once every player has confirmed orders. Ana starts with none.
## The window opens maximized, and everything in each half grows with it, drawn at full resolution.

## The window size at which everything has its normal size; larger windows enlarge it.
const NORMAL_SIZE := Vector2(1280, 660)
const ZOOM := 1.4

var map_path := "res://maps/test_house.tscn"
var row := HBoxContainer.new()
var server := GameServer.new()
var clients: Array[GameClient] = []


func _ready() -> void:
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if not Engine.is_embedded_in_editor():
		get_window().mode = Window.MODE_MAXIMIZED
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(server)
	server.sim.decision_time = INF
	var err: Error = await server.start(map_path)
	if err != OK:
		push_error("Server failed to start: %s" % error_string(err))
		return
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(row)
	for i in 2:
		var box := SubViewportContainer.new()
		box.stretch = true
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		var port := SubViewport.new()
		port.own_world_3d = true
		box.add_child(port)
		row.add_child(box)
		port.size_2d_override_stretch = true
		port.size_changed.connect(_fit.bind(port))
		_fit(port)
		var client := GameClient.new()
		port.add_child(client)
		client.view.camera.zoom = Vector2.ONE * ZOOM
		client.connect_to("127.0.0.1")
		clients.append(client)
		while client.me_id < 0:
			await get_tree().process_frame
	_begin()


func _begin() -> void:
	clients[1].send({ type = "dev", autopilot = clients[1].me_id, on = true })
	clients[1].send({ type = "orders", steps = [
		{ type = "walk", to = Vector3(7, 0, 7.2) },
		{ type = "action", action = "open", object = "FrontDoor" },
		{ type = "walk", to = Vector3(7, 0, 11) },
		{ type = "look", at = Vector3(9, 3.2, 4) },
		{ type = "walk", to = Vector3(15, 0, 4) }] })


## How much larger than normal everything is drawn.
func _grow() -> float:
	var grow := Vector2(get_window().size) / NORMAL_SIZE
	return maxf(minf(grow.x, grow.y), 1.0)


func _fit(port: SubViewport) -> void:
	var to := Vector2i(Vector2(port.size) / _grow())
	if port.size_2d_override != to:
		port.size_2d_override = to
