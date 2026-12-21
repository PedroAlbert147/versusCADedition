extends Node

## Ana walks upstairs to the window and looks out; Bruno walks round to the yard, watching her window.
## Left click: walk there. Right click: at the last waypoint, turn to face that point; the next walk keeps facing it.
## Tab: follow the other character.

var map := preload("res://maps/test_house.tscn").instantiate()
var sim := Simulation.new()
var view := DebugView.new()


func _ready() -> void:
	add_child(sim)
	add_child(view)
	await sim.load_map(map)
	view.world.pieces = WorldBuilder.pieces(map)
	view.world.space = sim.get_world_3d().direct_space_state
	var ana := sim.add_character("Ana", Vector3(3, 0, 4), Color("d9665f"))
	var bruno := sim.add_character("Bruno", Vector3(7, 0, 6), Color("6f9fd8"))
	sim.event.connect(func(e):
		var roster := {}
		for c in sim.characters:
			roster[c.id] = { name = c.name }
		var text := EventText.text(e, roster)
		print("[%.1f s] %s at %s, to %s" % [e.t, text, e.pos.snapped(Vector3.ONE * 0.1), e.to])
		if e.to.has(view.world.focus):
			view.say(e.pos, text, sim.characters[e.actor].color))
	view.ground_clicked.connect(_on_walk)
	view.look_clicked.connect(_on_look)
	sim.order(ana, WalkOrder.new(Vector3(9, 3.2, 4)))
	sim.order(bruno, WalkOrder.new(Vector3(7, 0, 11)))
	sim.order(ana, LookOrder.new(Vector3(15, 0, 6)))
	sim.order(ana, WalkOrder.new(Vector3(2, 0, 6)))
	sim.order(bruno, WalkOrder.new(Vector3(15, 0, 4), Vector3(9, 3.2, 4)))
	sim.running = true


## A look sits at the last waypoint: turn there, and the next walk queued keeps facing it.
func _on_look(p: Vector3) -> void:
	sim.order(sim.characters[view.world.focus], LookOrder.new(p))


func _on_walk(p: Vector3) -> void:
	var ch := sim.characters[view.world.focus]
	var last: Order = ch.tracks.move.back() if not ch.tracks.move.is_empty() else null
	var look: Variant = null
	if last is LookOrder:
		look = last.look
	sim.order(ch, WalkOrder.new(p, look))


func _process(_delta: float) -> void:
	view.world.characters.assign(sim.characters.map(func(c): return c.snapshot(sim)))
	var waiting := sim.waiting_for().map(func(c): return "%s (%.0f s)" % [c.name, maxf(c.timer, 0)])
	var queues := view.world.characters.map(func(c): return "%s: %s" % [c.name, c.queue])
	view.hud.text = "Clock: %.1f s\nWaiting for: %s\n%s" % [sim.time, ", ".join(waiting) if waiting else "nobody", "\n".join(queues)]


func _exit_tree() -> void:
	map.free()
