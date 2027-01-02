extends Node

## The terminal's language against a real server: every kind of command, error and suggestion in the
## guide, on the test house with more crates.

const PORT := 7792
const MAP := "res://maps/test_crates.tscn"

var server := GameServer.new()
var client: GameClient
var ana: SimCharacter
var bruno: SimCharacter
var crate := ""
var near := ""
var door := ""
var failed := 0
var total := 0


func _ready() -> void:
	add_child(server)
	server.sim.decision_time = INF
	await server.start(MAP, PORT)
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
	ana = server.sim.characters[0]
	bruno = server.sim.characters[1]
	await _place(Vector3(8, 0, 6.5), -PI / 2, Vector3(8.5, 0, 3))
	while not client.nav_ready:
		await get_tree().process_frame
	crate = client.objects["Crate"].label()
	near = client.objects["Crate2"].label()
	door = client.objects["FrontDoor"].label()
	print("%s, %s, %s; Ana sees %s" % [crate, near, door, client.in_sight])
	client.known["FrontDoor"] = true
	client.known["Crate2"] = true

	_check("Names are the same on the server", server.sim.objects["Crate"].label() == crate and crate != near)
	_check("Nobody names a wall", client.objects["G_WallN"].handle == "")

	_reads("walk to " + door, ["walk to " + door])
	_reads("Walk to THE %s then open it" % door, ["walk to " + door, "open " + door])
	_reads("walk to %s then open it then walk 1 m past it then close it" % door,
		["walk to " + door, "open " + door, "walk to x7.0 y8.9", "close " + door])
	_reads("walk to %s while looking at %s" % [crate, door], ["look at " + door, "walk to " + crate])
	_reads("walk to x5.5 y6; look north", ["walk to x5.5 y6.0", "look north"])
	_reads("walk 1 m north", ["walk to x8.0 y5.5"], true)
	_reads("walk 1 m at 9 o'clock", ["walk to x7.0 y6.5"])
	_reads("walk 1 m toward " + door, ["walk to x7.4 y7.3"], true)
	_reads("walk to bruno then punch him", ["walk to Bruno", "punch Bruno"])
	_reads("pu bru", [], false, "Bruno is too far to punch")
	_reads("look at Bruno", ["look at Bruno"])
	_reads("face 3 o'clock then turn to x5 y5 then look at 12 o'clock", ["look at 3 o'clock", "look at x5.0 y5.0", "look at 12 o'clock"])
	_reads("wait then stay 2.5 s then guard", ["wait 1.0 s", "wait 2.5 s", "block"])
	_reads("wait until Bruno is in reach then punch him", ["wait until Bruno is in reach", "punch Bruno"])
	_reads("wait until I spot someone for 10 s then kick them", ["wait until I spot someone for 10.0 s", "kick them"])
	_reads("walk to %s until I spot someone then look at %s" % [crate, door], ["walk to %s until I spot someone" % crate, "look at " + door])
	_reads("walk to %s while looking at %s until Bruno hits me" % [crate, door],
		["walk to %s while looking at %s until Bruno hits me" % [crate, door]])
	_reads("walk to nearest crate then search it", ["walk to " + crate, "search " + crate])
	_reads("walk into reach of Bruno then punch him", ["walk to x8.3 y4.2", "punch Bruno"], true)

	_reads("if someone hits me: walk to %s then close it otherwise: search %s. walk to %s" % [door, crate, door],
		["if someone hits me [walk to %s, close %s] otherwise [search %s]" % [door, door, crate], "walk to " + door])
	_reads("when Bruno attacks me: block if Bruno is out of reach: walk to Bruno otherwise: wait",
		["if Bruno attacks me [block] if Bruno is out of reach [walk to Bruno] otherwise [wait]"])
	_reads("if someone attacks me and someone is in reach: punch them",
		["if someone attacks me and someone is in reach [punch them] otherwise [wait]"])
	_reads("if someone is in reach: kick them. block", ["if someone is in reach [kick them] otherwise [wait]", "block"])
	_check("Everything above that is an order is taken by the server", await _all_taken())

	_reads("look e then look a bru then look w", ["look east", "look at Bruno", "look west"])
	_reads("walk to %s while looking north" % crate, ["look north", "walk to " + crate])
	_wrong("look nor", "Which: north", "look north")
	_wrong("look n", "Which: nearest", "look north")
	_wrong("punch Carla", "No one called Carla is in this match. In the match: Ana, Bruno.")
	_wrong("stab Bruno", "You need a knife in your hand")
	_wrong("attack Bruno", "Which attack: punch or kick?", "punch Bruno")
	_wrong("punch them", "Punch whom?")
	_wrong("punch someone", "`someone` only works in a condition.")
	_wrong("punch Ana", "That's you")
	_wrong("walk to %s while punching" % door, "Only looking can happen during a walk.", "walk to %s then punch" % door)
	_wrong("open " + door, "is too far to open", "walk to %s then open it" % door)
	_wrong("search " + door, "You can't search a door. It works on: crate.")
	_wrong("walk to " + crate.split(" ")[1], "Say what it is too", "walk to " + crate)
	_wrong("walk to %s then close it" % door, "is already closed")
	_wrong("wait 3", "Write the unit", "wait 3 s")
	_wrong("walk 0 m north", "more than 0")
	_wrong("walk to x99 y99", "There's no way there")
	_wrong("walk to x7 y11", "Closed: " + door)
	_wrong("if someone hits me block", "Put a colon", "if someone hits me: block")
	_wrong("if someone hits me: if Bruno hits me: block", "can't go inside another")
	_wrong("if someone attacks me and Bruno hits me: block", "Only one of")
	_wrong("if someone hits me: walk to %s until I see Bruno" % door, "`until` can't go inside")
	_wrong("if someone is out of sight: block", "someone")
	_wrong("walk to %s then" % door, "What comes after")
	_wrong("block block", "Put `then` before", "block then block")
	_wrong("block then look at 13 o'clock", "1 o'clock to 12")
	_wrong("take knife", "Search a container first")
	_wrong("walk to crate zzz", "You don't know a crate")
	client.known.erase("Crate2")
	_wrong("walk to " + near, "You don't know a crate called")
	client.known["Crate2"] = true
	client.in_sight = ["Crate", "Crate2"]
	_wrong("search crate", "Which crate: ", "search " + _nearest())
	_reads("search each crate", ["walk to " + _nearest(), "search " + _nearest(), "walk to " + _other(), "search " + _other()])
	_wrong("open each crate", "It works on: door")
	client.in_sight = []
	_wrong("search each crate", "There's no crate in sight")
	_reads("search each crate within 30 m", ["walk to " + _nearest(), "search " + _nearest(), "walk to " + _other(), "search " + _other()])

	client.draft.clear()
	client.commands.run("block")
	client.commands.run("block then punch Carla")
	_check("A line with a mistake leaves the draft as it was", _texts() == ["block"])
	client.commands.run("und")
	_check("undo", client.draft.steps.is_empty())
	client.commands.run("block")
	client.commands.run("clear")
	_check("clear", client.draft.steps.is_empty())
	_check("help drafts nothing", client.commands.run("help search") and client.commands.reply.contains("search <container>")
		and client.commands.run("help") and client.draft.steps.is_empty())
	var long := " then ".join(range(80).map(func(_i): return "block"))
	_check("Too long a line is refused", not client.commands.run(long) and client.commands.error.contains("too long"))

	_offers("", ["walk", "punch", "if", "undo"], ["attack", "them"])
	_offers("w", ["walk", "wait"], ["look"])
	_offers("punch ", ["Bruno"], ["Ana", "them", "someone", "crate"])
	_offers("walk to ", ["Bruno", "door", "crate", "nearest"], ["it", "them", "then"])
	_offers("walk to door ", [door.split(" ")[1]], [])
	_offers("walk to %s then open " % door, ["it", "door"], ["crate", "Bruno"])
	_offers("search ", ["each", "crate"], ["door"])
	_offers("if ", ["I spot", "I see", "Bruno", "someone"], [])
	_offers("if someone ", ["attacks me", "is in reach"], ["is out of sight"])
	_offers("if someone hits me", [":", "and"], [])
	_offers("if someone hits me: punch ", ["them", "Bruno"], [])
	_offers("block ", ["then", "until"], ["punch"])
	client.state.me.hands = Items.make("bandage")
	client.searched["Crate"] = true
	client.containers["Crate"] = [Items.make("knife"), Items.make("scrap_metal")]
	for line in ["look at Bruno", "look at %s" % door, "look at 3 o'clock", "look north", "look at x5 y5 then look at Bruno",
			"walk to %s while looking at %s then open it" % [door, door], "walk to Bruno while looking at 3 o'clock",
			"walk to Bruno while looking north", "walk to nearest crate until I spot someone then look at them",
			"walk 3 m north", "walk 3 m at 2 o'clock", "walk 3 m toward Bruno", "walk 2 m past %s then close it" % door,
			"walk into reach of Bruno while looking at Bruno then punch them", "wait until Bruno is in reach for 3 s then kick Bruno",
			"wait until someone is out of reach", "wait 2 s then block", "search each crate within 10 m then block",
			"open each door", "search nearest crate", "search %s" % crate, "take knife and scrap metal from %s" % crate,
			"take all knife", "take knife, leave bandage", "take knife and leave bandage in %s" % crate, "leave bandage", "take 1 knife then block", "help search", "undo", "clear", "confirm", "stop waiting",
			"if someone attacks me and someone is in reach: block then punch them if Bruno is out of sight: look at Bruno otherwise: wait. block",
			"if I see Bruno: look north then walk to him otherwise: search each crate"]:
		_completes(line)
	client.state.me.hands = {}
	client.searched.clear()
	client.containers.clear()
	_check("Suggesting drafts nothing", client.draft.steps.is_empty())
	_check("A suggestion completes the word", client.commands.suggest("pun")[0].line == "punch ")

	await _swaps()
	await _until_them()
	await _typed()
	print("Terminal test: %d/%d passed" % [total - failed, total])


func _swaps() -> void:
	var box: WorldObject = server.sim.objects["Crate"]
	box.contents = [Items.make("knife"), Items.make("bandage"), Items.make("bandage"), Items.make("cloth")]
	await _place(Vector3(7.5, 0, 6), -PI / 2, Vector3(3, 0, 3))
	_check("Search, typed", client.commands.run("search " + crate))
	await _go(35)
	_offers("take ", ["knife", "bandage", "cloth", "all"], ["axe"])
	_reads("take knife and 2 bandage from " + crate, ["take knife and 2 bandage from " + crate])
	_wrong("take 3 bandage", "has only 2 bandage")
	_wrong("take axe", "There's no `axe`")
	_wrong("leave knife", "You carry nothing")
	_wrong("bandage yourself", "You have no bandage")
	_wrong("draw knife", "You carry nothing else")
	_wrong("stow", "You hold nothing")
	client.commands.run("take knife, cloth and all bandage")
	await _go(25)
	_check("Take, typed", box.contents.is_empty())
	_reads("leave cloth in " + crate, ["leave cloth in " + crate])
	client.commands.run("leave cloth")
	await _go(25)
	_check("Leave, typed", box.contents.size() == 1)
	_wrong("stab Bruno", "You need a knife in your hand", "draw knife then stab Bruno")
	_wrong("wait until Bruno is in reach then stab them", "You need a knife in your hand")
	_wrong("if Bruno attacks me: stab them", "You need a knife in your hand")
	_reads("draw knife then wait until Bruno is in reach then stab Bruno", ["draw knife", "wait until Bruno is in reach", "stab Bruno"])
	_reads("draw knife then stow then bandage yourself", ["draw knife", "stow", "bandage yourself"])
	_reads("check me", ["check yourself"])
	_reads("if someone attacks me: draw knife then stab them otherwise: check yourself",
		["if someone attacks me [draw knife, stab them] otherwise [check yourself]"])
	_wrong("treat yourself", "You have no medic kit")
	_wrong("heal Bruno", "Closest: bandage, treat")
	_offers("draw ", ["knife", "bandage"], [])
	_offers("check ", ["yourself", "Bruno"], [])
	_completes("draw knife then stab Bruno then bandage yourself")
	client.commands.run("draw knife then bandage yourself")
	await _go(60)
	_check("Drawn, typed", ana.hands.get("type") == "knife")
	client.commands.run("stow")
	await _go(12)
	_reads("take cloth, leave knife", ["take cloth, leave knife in " + crate])


func _until_them() -> void:
	await _place(Vector3(3, 0, 6), 0.0, Vector3(4.2, 0, 6))
	client.commands.run("wait until someone is in reach then punch them")
	client._confirm()
	await _wait()
	_check("Until and `them` reach the server", ana.queue.size() == 2 or ana.watching())
	server.sim._tick()
	server.sim._tick()
	_check("`them` is whoever ended the wait", ana.planned().any(func(o): return o is ActionOrder and o.target == bruno.id))
	await _place(Vector3(3, 0, 6), PI, Vector3(15, 0, 6))
	client.commands.run("wait until I spot someone for 1 s then look at them then punch them")
	client._confirm()
	await _wait()
	for i in 13:
		server.sim._tick()
	_check("Nobody came: orders on `them` do nothing", absf(angle_difference(ana.facing, PI)) < 0.01)


func _typed() -> void:
	await _place(Vector3(8, 0, 6.5), -PI / 2, Vector3(8.5, 0, 3))
	var line := client.view.terminal
	line.focus()
	line.insert("walk to")
	line.insert(crate)
	_check("Clicked names are spaced", line.edit.text == "walk to %s " % crate)
	line._submit(line.edit.text)
	_check("Enter drafts the line", _texts() == ["walk to " + crate] and line.edit.text == "")
	line._submit("fight Bruno")
	_check("A mistake stays to be fixed", line.info.get_parsed_text().contains("Closest") and _texts().size() == 1)
	line._use(0)
	_check("...and a fix fills in", line.edit.text == "punch Bruno")
	line._write("")
	line._submit("")
	await _wait()
	_check("Enter on an empty line confirms", client.draft.steps.is_empty() and ana.queue.size() == 1)


func _place(at: Vector3, facing: float, other: Vector3) -> void:
	client.draft.clear()
	for c in [ana, bruno]:
		c.queue.clear()
		c.watch = null
		c.set_look(null)
	ana.pos = at
	ana.facing = facing
	bruno.pos = other
	client.last_seen[bruno.id] = other
	server.sim._update_seen() if server.sim.has_method("_update_seen") else server.sim._tick()
	server._send_state(server.characters.find_key(ana))
	await _wait()


func _go(ticks: int) -> void:
	client._confirm()
	await _wait()
	for i in ticks:
		server.sim._tick()
	server._send_state(server.characters.find_key(ana))
	await _wait()


var _sendable := []


## The line drafts these steps (or, with `error`, is refused with it). `close`: coordinates may be off by 0.1.
func _reads(line: String, want: Array, close := false, wrong := "") -> void:
	client.draft.clear()
	var ok: bool = client.commands.run(line)
	var got := _texts()
	if wrong:
		_check("%s -> %s" % [line, wrong], not ok and client.commands.error.contains(wrong))
		return
	var same := got == want or close and _near(got, want)
	_check(line, ok and same)
	if not ok or not same:
		print("      got %s %s\n      want %s" % [got, client.commands.error, want])
	elif ok:
		_sendable.append(client.draft.message())
	client.draft.clear()


func _near(got: Array, want: Array) -> bool:
	if got.size() != want.size():
		return false
	var number := RegEx.create_from_string("-?\\d+\\.\\d")
	for i in got.size():
		var a := number.search_all(got[i])
		var b := number.search_all(want[i])
		if a.size() != b.size() or number.sub(got[i], "", true) != number.sub(want[i], "", true):
			return false
		for k in a.size():
			if absf(float(a[k].get_string()) - float(b[k].get_string())) > 0.15:
				return false
	return true


func _wrong(line: String, message: String, fix := "") -> void:
	client.draft.clear()
	var ok: bool = client.commands.run(line)
	var ways: Array = client.commands.fixes.map(func(f): return f[1])
	var fine := not ok and client.commands.error.contains(message) and client.draft.steps.is_empty() \
		and (fix == "" or ways.has(fix))
	_check("%s -> %s" % [line, client.commands.error], fine)
	if not fine:
		print("      want %s / %s, fixes %s" % [message, fix, ways])
	client.draft.clear()


func _offers(line: String, some: Array, none: Array) -> void:
	client.draft.clear()
	var words: Array = client.commands.suggest(line).map(func(s): return s.word)
	var fine := some.all(func(w): return words.has(w)) and not none.any(func(w): return words.has(w))
	_check("`%s` offers %s" % [line, some], fine)
	if not fine:
		print("      got %s" % [words])


## However much of a word is written, the whole word is suggested.
func _completes(line: String) -> void:
	client.draft.clear()
	var missing := []
	for m in RegEx.create_from_string("(?<![\\w'])[A-Za-z][A-Za-z']+").search_all(line):
		if m.get_string() == "him":
			continue
		for n in range(0, m.get_string().length()):
			var part := line.left(m.get_start() + n)
			if not client.commands.suggest(part).any(func(s): return s.word.to_lower().begins_with(m.get_string().to_lower())):
				missing.append(part)
	_check("Suggests its way through: " + line, missing.is_empty())
	if missing:
		print("      nothing for %s" % [missing])


## The server takes every step the terminal drafted.
func _all_taken() -> bool:
	var fine := true
	for steps in _sendable:
		ana.queue.clear()
		ana.watch = null
		client.send({ type = "orders", steps = steps })
		await _wait()
		if ana.queue.is_empty():
			fine = false
			print("      refused: ", steps)
	ana.queue.clear()
	server._send_state(server.characters.find_key(ana))
	await _wait()
	return fine


func _nearest() -> String:
	return crate if client.commands._gap(client.objects["Crate"]) < client.commands._gap(client.objects["Crate2"]) else near


func _other() -> String:
	return near if _nearest() == crate else crate


func _texts() -> Array:
	var tags := RegEx.create_from_string("\\[/?(?:bg)?color[^\\]]*\\]")
	return client.draft.steps.map(func(s): return tags.sub(_text(s), "", true).replace("  ", " ").replace(" ]", "]").strip_edges())


func _text(st: Dictionary) -> String:
	if st.type != "if":
		return Outline.step_text(st, client.roster)
	if Draft.is_until(st):
		return Outline.until_text(st, client.roster)
	var out := []
	for b in st.branches:
		out.append("if %s [%s]" % [Outline._when(b.when, client.roster, -2), ", ".join(b.steps.map(_text))])
	return " ".join(out) + " otherwise [%s]" % ", ".join(st.otherwise.map(_text))


func _wait() -> void:
	await get_tree().create_timer(0.25).timeout


func _check(what: String, ok: bool) -> void:
	total += 1
	failed += 0 if ok else 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
