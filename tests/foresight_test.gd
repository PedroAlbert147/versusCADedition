extends Node

## Orders bound to fail must be refused when written, wherever they are written, and orders that can
## work must not be. Ana carries a knife, a bandage and a medic kit, next to a crate she has searched
## that holds a bandage, two axes and a bat. Bruno stands within reach.

const PORT := 7793
const BAD := [
	# Without the thing in hand
	"stab Bruno", "stow", "wait 1 s then stab Bruno", "wait until Bruno is in reach then stab them",
	"wait until Bruno attacks me then stow", "if Bruno attacks me: stab them", "if Bruno attacks me: stow otherwise: wait",
	"if Bruno attacks me: block otherwise: stab Bruno", "if Bruno attacks me: draw bandage then stab them",
	"draw bandage then stab Bruno", "draw bandage then wait until Bruno is in reach then stab them",
	# Put away or left behind
	"draw knife then stow then stab Bruno", "draw knife then stow then wait until Bruno is in reach then stab them",
	"draw knife then draw bandage then stab Bruno", "draw knife then leave knife then stab Bruno", "stow then stow",
	"draw knife then stow then stow", "leave knife then draw knife", "leave bandage then bandage yourself",
	"leave medic kit then treat yourself", "leave knife then leave knife",
	"leave bandage then wait until Bruno is in reach then bandage yourself",
	# Used up
	"bandage yourself then bandage yourself", "treat yourself then treat yourself", "bandage Bruno then bandage yourself",
	"treat Bruno then wait 2 s then treat yourself", "bandage yourself then leave bandage", "bandage yourself then draw bandage",
	"bandage yourself then if Bruno attacks me: bandage yourself",
	"if Bruno attacks me: bandage yourself then bandage yourself",
	"if Bruno attacks me: bandage yourself otherwise: bandage yourself. bandage yourself",
	# Already done
	"draw knife then draw knife", "draw knife then wait until Bruno is in reach then draw knife",
	"take bandage then take bandage", "take bandage then wait until Bruno attacks me then take bandage",
	# No room
	"take axe then draw knife", "take 2 axe", "take axe then take bat", "take axe then take axe",
	# Conditions that can't hold, or that rule out what follows
	"if Bruno is out of sight: punch Bruno", "if Bruno is out of sight: punch them",
	"wait until Bruno is out of sight then kick Bruno", "if Bruno is in reach and Bruno is out of reach: block",
	"if Bruno is in reach and Bruno is out of sight: block", "if I see Bruno and Bruno is out of sight: block",
	"if Bruno attacks me and Bruno is out of sight: block", "if I spot Bruno and Bruno is out of sight: block",
]
const GOOD := [
	"draw knife then stab Bruno", "draw knife then wait until Bruno is in reach then stab them",
	"if Bruno attacks me: draw knife then stab them", "draw knife then if Bruno attacks me: stab them",
	"if Bruno attacks me: stab them otherwise: draw knife then wait 5 s",
	"if Bruno attacks me: draw knife otherwise: wait. stab Bruno",
	"draw knife then stow", "draw knife then stow then draw knife", "draw knife then stab Bruno until Bruno is out of reach then stab Bruno",
	"bandage yourself", "bandage yourself then take bandage then bandage yourself", "take bandage then bandage yourself then bandage yourself",
	"if Bruno attacks me: bandage yourself otherwise: bandage yourself",
	"bandage yourself until Bruno attacks me then bandage yourself",
	"take axe", "take bandage then leave bandage then take bandage",
	"leave knife then take knife then draw knife then stab Bruno", "take axe then leave axe then take bat",
	"treat Bruno then bandage yourself", "if Bruno is out of sight: look at Bruno then punch Bruno",
	"if Bruno is out of sight: wait 1 s then punch Bruno", "wait until Bruno is out of sight for 2 s then punch Bruno",
	"if Bruno hits me and Bruno is out of sight: walk 1 m south", "if Bruno is out of reach and I see Bruno: block",
	"wait until Bruno is in reach then punch them", "if someone attacks me: block then kick them",
]

var server := GameServer.new()
var client: GameClient
var ana: SimCharacter
var bruno: SimCharacter
var crate: WorldObject
var failed := 0
var total := 0


func _ready() -> void:
	add_child(server)
	server.sim.decision_time = INF
	await server.start("res://maps/test_crates.tscn", PORT)
	for i in 2:
		var port := SubViewport.new()
		port.own_world_3d = true
		add_child(port)
		var c := GameClient.new()
		port.add_child(c)
		c.connect_to("127.0.0.1", PORT)
		while c.me_id < 0:
			await get_tree().process_frame
		if i == 0:
			client = c
	while client.state.is_empty() or not client.nav_ready:
		await get_tree().process_frame
	ana = server.sim.characters[0]
	bruno = server.sim.characters[1]
	crate = server.sim.objects["Crate"]
	await _set_up()
	for line in BAD:
		client.draft.clear()
		_check("Refused: %s -> %s" % [line, client.commands.error if not client.commands.run(line) else "ACCEPTED"], client.commands.error != "")
	for line in GOOD:
		client.draft.clear()
		_check("Allowed: %s %s" % [line, client.commands.error if not client.commands.run(line) else ""], client.commands.error == "")
	for line in GOOD:
		await _set_up()
		client.commands.run(line)
		client._confirm()
		await _wait()
		_check("The server takes it: " + line, not ana.queue.is_empty())
	await _work()
	await _clicks()
	print("Foresight test: %d/%d passed" % [total - failed, total])


## What is foreseen is what happens: plain chains of allowed orders never fail.
func _work() -> void:
	for line in GOOD:
		if "if " in line or "until" in line or "Bruno" in line:
			continue
		await _set_up()
		var fails := []
		var hear := func(e): if e.kind == "cant_act" or e.kind == "swapped" and (e.missing or e.no_room): fails.append(e)
		server.sim.event.connect(hear)
		client.commands.run(line)
		client._confirm()
		await _wait()
		ana.body.injure(server.sim.rng, Body.harm_named("cut", "leg", "cut thigh vein"), "cut", "left leg")
		for i in 400:
			server.sim._tick()
			if ana.queue.is_empty():
				break
		server.sim.event.disconnect(hear)
		_check("It works: %s %s" % [line, fails if fails else ""], fails.is_empty() and ana.queue.is_empty())


## Clicks go through the same look ahead, and so do orders already running.
func _clicks() -> void:
	await _set_up()
	_check("Menu with a bandage", _menu().has("Bandage yourself") and not _menu().has("Put away"))
	client.draft.add({ type = "action", action = "bandage", at = ana.pos })
	_check("Menu once it is used up", not _menu().has("Bandage yourself"))
	client._confirm()
	await _wait()
	server.sim._tick()
	server._send_state(server.characters.find_key(ana))
	await _wait()
	_check("Menu while the only bandage is being used", not _menu().has("Bandage yourself"))
	_check("Typed while the only bandage is being used", not client.commands.run("bandage yourself"))
	await _set_up()
	client.draft.add_if({ on = "reach", who = bruno.id })
	client.draft.add_and({ on = "unseen", who = bruno.id })
	client.draft.add({ type = "action", action = "block", at = ana.pos })
	client.draft.done()
	client._confirm()
	await _wait()
	_check("A clicked conditional that can't happen isn't sent", ana.queue.is_empty() and not client.draft.steps.is_empty())
	client.draft.clear()
	client._open_swap(crate.name)
	_check("The swap panel opens", client.view.swap_panel._take.size() == 4 and client.view.swap_panel._leave.size() == 3)
	client.commands.run("take bandage")
	client._open_swap(crate.name)
	_check("The swap panel counts drafted swaps", client.view.swap_panel._take.size() == 3 and client.view.swap_panel._leave.size() == 4)
	client.view.swap_panel.hide()


func _menu() -> Array:
	client._on_target({ id = client.me_id }, Vector2.ZERO)
	var out: Array = client.view._menu.get_child(0).get_children().map(func(b): return b.text)
	client.view.close_menu()
	return out


func _set_up() -> void:
	client.draft.clear()
	for c in [ana, bruno]:
		c.queue.clear()
		c.watch = null
		c.stun_left = 0.0
		c.body = Body.new()
		c.hands = {}
		c.pockets = Items.pockets_of(c.worn)
		c.stop_on_sight = false
	ana.pos = Vector3(7.5, 0, 6)
	bruno.pos = Vector3(6.7, 0, 6)
	ana.set_look(bruno.pos)
	ana.facing = PI
	for type in ["knife", "bandage", "medic_kit"]:
		ana.place(Items.make(type))
	crate.contents = ["bandage", "axe", "axe", "bat"].map(Items.make)
	ana.searched[crate.name] = true
	server.sim._tick()
	server._send_state(server.characters.find_key(ana))
	await _wait()


func _wait() -> void:
	await get_tree().create_timer(0.15).timeout


func _check(what: String, ok: bool) -> void:
	total += 1
	failed += 0 if ok else 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
