extends Node

## Conditionals from clicks to the simulation: a real server and two clients, driven through the
## same calls the buttons and menus make.

const PORT := 7791

var server := GameServer.new()
var client: GameClient
var failed := 0
var total := 0


func _ready() -> void:
	add_child(server)
	server.sim.decision_time = INF
	await server.start("res://maps/test_house.tscn", PORT)
	var clients: Array[GameClient] = []
	for i in 2:
		var port := SubViewport.new()
		port.own_world_3d = true
		add_child(port)
		var c := GameClient.new()
		port.add_child(c)
		c.connect_to("127.0.0.1", PORT)
		clients.append(c)
		while c.me_id < 0:
			await get_tree().process_frame
	client = clients[0]
	while client.state.is_empty() or not client.nav_ready:
		await get_tree().process_frame
	var ana := server.sim.characters[0]
	var d := client.draft

	d.add_if(_c("attacks"))
	client._on_person(IfOrder.SOMEONE, 0)
	_check("Clicking `someone` offers actions on `them`", _menu() == ["Look at them", "Punch them", "Kick them", "Check them"])
	d.add({ type = "action", action = "block", at = ana.pos })
	_press("Punch them")
	_check("They go into the branch", d.open.branches[0].steps.map(func(s): return s.action) == ["block", "punch"])
	client._on_button("and")
	_press("someone...")
	_check("`and` offers no second event, nor `someone` out of sight", _menu() == ["if I see someone",
		"if someone is in reach", "if someone is out of reach"])
	_press("if someone is in reach")
	client._on_button("if")
	_press("Bruno...")
	_check("A name offers every trigger", _menu().size() == 7)
	_press("if Bruno hits me")
	client._draft_walk(Vector3(7, 0, 11))
	_check("A branch may walk past a closed door", d.current().size() == 1)
	client._on_button("otherwise")
	client._draft_walk(Vector3(7, 0, 11))
	_check("`otherwise` may not", d.current().is_empty())
	client._draft_walk(Vector3(5, 0, 6))
	_check("Steps after start where `otherwise` ends", client._draft_end() == Vector3(5, 0, 6))
	client._confirm()
	_check("Space closes the conditional first", not d.is_open() and d.steps.size() == 1)
	client._draft_walk(Vector3(3, 0, 6))

	await get_tree().process_frame
	var text: String = client.view.outline.text.get_parsed_text()
	print(text)
	_check("The outline reads as typed", text.contains("if  someone  attacks me and  someone  is in reach:")
		and text.contains("punch  them ") and text.contains("if Bruno hits me:") and text.contains("otherwise:"))
	_check("Branch tags count from the trigger", d.steps[0].branches[0].steps[0].plus
		and absf(d.steps[0].branches[0].steps[0].ends - 1.3) < 0.001 and not d.steps[1].plus)

	var sent := d.message()
	client._confirm()
	await _wait()
	_check("The server takes it", ana.queue.size() == 2 and ana.queue[0] is IfOrder and d.steps.is_empty())
	var q: IfOrder = ana.queue[0]
	_check("...whole", q.conditions == 3 and q.branches[0].orders[1].target == Order.THEM
		and q.branches[1].when == [_c("hits", 1)] and q.otherwise.size() == 1)
	_check("The confirmed queue shows it", client.state.me.orders.map(func(s): return s.type) == ["if", "walk"])

	server.sim.interrupt(ana, "sight", { target = 1 })
	await _wait()
	_check("An interrupt brings it back to the draft", _shape(d.message()) == _shape(sent) and not d.is_open())

	d.clear()
	d.add_if(_c("spot"))
	d.add({ type = "action", action = "block", at = ana.pos })
	client._redraft([{ type = "walk", to = Vector3(5, 0, 4) }])
	_check("A conditional being written stays open through an interrupt", d.is_open() and d.cursor == 0
		and d.steps.size() == 2 and d.current().size() == 1)

	d.add_and(_c("reach"))
	d.done()
	var seen := []
	for i in 6:
		d.undo()
		seen.append([d.steps.size(), d.is_open()])
	_check("Undo peels it piece by piece", seen == [[2, true], [2, true], [2, true], [1, false], [0, false], [0, false]])

	d.add_if(_c("reach", 1))
	d.done()
	_check("Done without `otherwise` waits", d.steps[0].otherwise == [{ type = "wait", seconds = INF }])
	d.clear()

	var bad := [
		{ type = "wait", seconds = INF },
		{ type = "action", action = "punch", target = Order.THEM },
		_if([_c("attacks"), _c("hits")], []), _if([], []), _if([_c("unseen")], []), _if([_c("see", 0)], []),
		_if([_c("see", 9)], []), _if([_c("nonsense")], []), _if([_c("see")], [{ type = "wait", seconds = INF }]),
		_if([_c("see")], [_if([_c("see")], [])]), _if([_c("see")], [{ type = "action", action = "punch", target = 0 }]),
		_if([_c("see")], range(60).map(func(_i): return { type = "action", action = "block" })),
		{ type = "if", branches = 3, otherwise = null }, { type = "if" },
	]
	for step in bad:
		client.send({ type = "orders", steps = [step] })
	await _wait()
	_check("The server refuses malformed conditionals", ana.queue.is_empty())

	d.clear()
	d.add_if(_c("attacks", 1))
	d.done()
	client._draft_walk(Vector3(3, 0, 6))
	client._confirm()
	await _wait()
	server.sim._tick()
	server.sim._tick()
	await _wait()
	_check("Stop waiting shows in a wait with no limit", client.view.outline.buttons.stop.visible)
	client._on_button("stop")
	await _wait()
	_check("...ends it and its watch, and the queue carries on", not ana.watching() and ana.queue.size() == 1
		and ana.queue[0] is WalkOrder and not client.view.outline.buttons.stop.visible)
	client._on_button("stop")
	await _wait()
	_check("...and touches no other order", ana.queue.size() == 1)
	print("Draft test: %d/%d passed" % [total - failed, total])


func _c(on: String, who := IfOrder.SOMEONE) -> Dictionary:
	return { on = on, who = who }


func _if(when: Array, steps: Array) -> Dictionary:
	return { type = "if", branches = [{ when = when, steps = steps }], otherwise = [] }


func _shape(steps: Array) -> Array:
	return steps.map(func(s): return [s.branches.map(func(b): return [b.when, _shape(b.steps)]), _shape(s.otherwise)] \
		if s.type == "if" else [s.type, s.get("to"), s.get("action"), s.get("target")])


func _buttons() -> Array:
	return client.view._menu.get_child(0).get_children()


func _menu() -> Array:
	return _buttons().map(func(b): return b.text)


func _press(label: String) -> void:
	for b in _buttons():
		if b.text == label:
			b.pressed.emit()
			return
	_check("Menu has " + label, false)


func _wait() -> void:
	await get_tree().create_timer(0.5).timeout


func _check(what: String, ok: bool) -> void:
	total += 1
	failed += 0 if ok else 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
