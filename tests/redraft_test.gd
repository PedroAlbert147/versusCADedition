extends Node

## After an interrupt, the client puts the cancelled steps back in the draft (no server needed).


func _ready() -> void:
	var client := GameClient.new()
	add_child(client)
	client.add_child(client.world)
	client.add_child(client.view)
	client._handle({ type = "welcome", you = 0, map = "res://maps/test_house.tscn" })
	while not client.nav_ready:
		await get_tree().physics_frame
	client.state = { me = { pos = Vector3(7, 0, 6), plans = [], steps = [], facing = 0.0 } }
	var out := []

	client._redraft([{ type = "walk", to = Vector3(7, 0, 7.2) },
		{ type = "action", action = "open", object = "FrontDoor" }, { type = "walk", to = Vector3(7, 0, 11) }])
	out.append(["Walk, open, walk come back as the draft", _types(client) == ["walk", "action", "walk"]])

	client.draft.clear()
	client.draft.add({ type = "look", at = Vector3(9, 0, 9) })
	client._redraft([{ type = "walk", to = Vector3(5, 0, 4) }])
	out.append(["Cancelled steps go ahead of what was already sketched", _types(client) == ["walk", "look"]])

	client.draft.clear()
	client._redraft([{ type = "walk", to = Vector3(7, 0, 11) }, { type = "look", at = Vector3(9, 0, 9) }])
	out.append(["A walk that no longer works ends the draft there", client.draft.steps.is_empty()])

	client.draft.clear()
	client._redraft([{ type = "wait", seconds = 0.5 }, { type = "walk", to = Vector3(5, 0, 4) }])
	out.append(["A wait the player asked for comes back too", _types(client) == ["wait", "walk"]])

	client.draft.clear()
	for spot in [Vector3(8, 0, 3), Vector3(3, 0, 4)]:
		var stop: Variant = client._into_reach(spot)
		out.append(["Walking into reach of %s stops just inside it" % spot, stop != null
			and Actions.connects("unarmed", stop, spot) and ReachLine.gap(stop, spot) > 1.2])
	out.append(["Already in reach: no walk offered", client._into_reach(Vector3(7, 0, 5)) == null])
	out.append(["The line's segments end where hits land and orders stop",
		ReachLine.segments(2.1).map(func(s): return snappedf(s[1], 0.01)) == [1.3, 1.8, 2.1]
		and ReachLine.segments(1.0).size() == 1])

	var failed := 0
	for c in out:
		failed += 0 if c[1] else 1
		print("%s  %s" % ["PASS" if c[1] else "FAIL", c[0]])
	print("Redraft test: %d/%d passed" % [out.size() - failed, out.size()])


func _types(client: GameClient) -> Array:
	return client.draft.steps.map(func(d): return d.type)
