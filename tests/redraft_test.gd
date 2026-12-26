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

	var failed := 0
	for c in out:
		failed += 0 if c[1] else 1
		print("%s  %s" % ["PASS" if c[1] else "FAIL", c[0]])
	print("Redraft test: %d/%d passed" % [out.size() - failed, out.size()])


func _types(client: GameClient) -> Array:
	return client.draft.steps.map(func(d): return d.type)
