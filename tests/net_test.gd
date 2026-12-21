extends Control

## A server and two clients in one window: Ana on the left, Bruno on the right.
## Each client only knows what the server sends it. Click in a half to give that player orders.
## Bruno starts on autopilot so the clock doesn't stop for him. The decision timer is infinite:
## the clock moves only once every player has confirmed orders.

@export var demo := true

var server := GameServer.new()
var clients: Array[GameClient] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(server)
	server.sim.decision_time = INF
	var err: Error = await server.start("res://maps/test_house.tscn")
	if err != OK:
		push_error("Server failed to start: %s" % error_string(err))
		return
	var row := HBoxContainer.new()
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
		var client := GameClient.new()
		port.add_child(client)
		client.connect_to("127.0.0.1")
		clients.append(client)
		while client.me_id < 0:
			await get_tree().process_frame
	clients[1].send({ type = "dev", autopilot = clients[1].me_id, on = true })
	for c in clients:
		if not demo:
			break
		if c.me_id == 0:
			c.send({ type = "orders", steps = [
				{ type = "walk", to = Vector3(9, 3.2, 4) },
				{ type = "look", at = Vector3(15, 0, 6) },
				{ type = "walk", to = Vector3(2, 0, 6) }] })
		else:
			c.send({ type = "orders", steps = [
				{ type = "walk", to = Vector3(7, 0, 7.2) },
				{ type = "action", action = "open", object = "FrontDoor" },
				{ type = "walk", to = Vector3(7, 0, 11) },
				{ type = "look", at = Vector3(9, 3.2, 4) },
				{ type = "walk", to = Vector3(15, 0, 4) }] })
