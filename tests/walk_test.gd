extends Node

## Ana walks upstairs to the window; Bruno walks round to the yard under her window.
## Click to send the followed character somewhere; the mouse sets where it looks.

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
		print("[%.1f s] %s at %s, to %s" % [e.t, e.text, e.pos.snapped(Vector3.ONE * 0.1), e.to])
		if e.to.has(view.world.focus):
			view.say(e.pos, e.text, sim.characters[e.actor].color))
	view.ground_clicked.connect(func(p): sim.order(sim.characters[view.world.focus], WalkOrder.new(p)))
	view.ground_hovered.connect(func(p): sim.characters[view.world.focus].look_point = p)
	sim.order(ana, WalkOrder.new(Vector3(9, 3.2, 4)))
	sim.order(bruno, WalkOrder.new(Vector3(7, 0, 11)))
	sim.order(ana, WalkOrder.new(Vector3(2, 0, 6)))
	sim.order(bruno, WalkOrder.new(Vector3(15, 0, 4)))
	sim.running = true


func _process(_delta: float) -> void:
	view.world.characters.assign(sim.characters.map(func(c): return c.snapshot()))
	var waiting := sim.waiting_for().map(func(c): return "%s (%.0f s)" % [c.name, maxf(c.timer, 0)])
	var queues := view.world.characters.map(func(c): return "%s: %s" % [c.name, c.queue])
	view.hud.text = "Clock: %.1f s\nWaiting for: %s\n%s" % [sim.time, ", ".join(waiting) if waiting else "nobody", "\n".join(queues)]


func _exit_tree() -> void:
	map.free()
