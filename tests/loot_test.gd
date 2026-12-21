extends Node3D

## Search and swap: loot decided on the first search, pockets by size, one item in the hands,
## the weight cap, and items gone before a swap.


func _ready() -> void:
	var sim := Simulation.new()
	add_child(sim)
	var map: Node = preload("res://maps/test_house.tscn").instantiate()
	await sim.load_map(map)
	map.free()
	var events := []
	sim.event.connect(func(e): events.append(e))
	var ana := sim.add_character("Ana", Vector3(6.6, 0, 5), Color.RED)
	var bruno := sim.add_character("Bruno", Vector3(6.6, 0, 6), Color.BLUE)
	var crate: WorldObject = sim.objects["Crate"]
	var out := []

	sim.order(ana, ActionOrder.new("swap", "Crate"))
	_run(sim, 1)
	out.append(["A swap needs a search first", events.any(func(e): return e.kind == "cant_act" and e.why == "search it first")])
	_run(sim, 25)

	var search := ActionOrder.new("search", "Crate")
	sim.order(ana, search)
	_run(sim, 29)
	out.append(["Search takes 3 s", crate.contents == null])
	_run(sim, 1)
	out.append(["The first search decides the contents", crate.contents is Array])
	var told: Array = events.filter(func(e): return e.kind == "searched")
	out.append(["Only the searcher is told what's inside", told.size() == 1 and told[0].to == [ana.id]])
	var first: Array = crate.contents.duplicate()
	sim.order(bruno, ActionOrder.new("search", "Crate"))
	_run(sim, 32)
	out.append(["A later search finds the same items", crate.contents == first])

	crate.contents = [Items.make("knife"), Items.make("axe"), Items.make("bat"), Items.make("painkiller")]
	var ids: Array = crate.contents.map(func(i): return i.id)
	var swap := ActionOrder.new("swap", "Crate")
	swap.take = ids
	sim.order(ana, swap)
	_run(sim, 20)
	out.append(["The knife goes in a small pocket", _where(ana, "knife").begins_with("jeans")])
	out.append(["The painkiller goes in a pocket", _where(ana, "painkiller") != "" and _where(ana, "painkiller") != "hands"])
	out.append(["The axe goes in the hands", ana.hands.get("type") == "axe"])
	out.append(["Hands hold one item: the bat stays", crate.contents.size() == 1 and crate.contents[0].type == "bat"])
	out.append(["The whole swap is one 2 s action", ana.idle()])

	var axe_id: int = ana.hands.id
	swap = ActionOrder.new("swap", "Crate")
	swap.leave = [axe_id]
	swap.take = [crate.contents[0].id]
	sim.order(ana, swap)
	_run(sim, 20)
	out.append(["Leaving the axe frees the hands for the bat", ana.hands.get("type") == "bat"
		and crate.contents.any(func(i): return i.id == axe_id)])

	var heavy := []
	for i in 6:
		heavy.append(Items.make("bear_trap"))
	crate.contents = heavy
	ana.remove(ana.hands.id)
	ana.stats.force = 1
	swap = ActionOrder.new("swap", "Crate")
	swap.take = [heavy[0].id]
	sim.order(ana, swap)
	_run(sim, 20)
	out.append(["Over the weight limit, an item stays", ana.hands.is_empty()
		and events.back().kind == "swapped" and events.back().no_room.size() == 1])
	ana.stats.force = 4

	swap = ActionOrder.new("swap", "Crate")
	swap.take = [9999]
	sim.order(ana, swap)
	_run(sim, 20)
	out.append(["An item already gone is skipped", events.back().kind == "swapped" and events.back().missing == [9999]])

	var pockets := Items.pockets_of(["jacket"])
	var p: Dictionary = pockets[0]
	for i in 4:
		p.items.append(Items.make("painkiller"))
	out.append(["A medium pocket holds four tiny items", Items.used(p) == Items.room(p.size)])

	var failed := 0
	for c in out:
		failed += 0 if c[1] else 1
		print("%s  %s" % ["PASS" if c[1] else "FAIL", c[0]])
	print("Loot test: %d/%d passed" % [out.size() - failed, out.size()])
	get_tree().quit()


func _where(ch: SimCharacter, type: String) -> String:
	if ch.hands.get("type") == type:
		return "hands"
	for p in ch.pockets:
		for item in p.items:
			if item.type == type:
				return p.name
	return ""


func _run(sim: Simulation, ticks: int) -> void:
	for i in ticks:
		sim._tick()
