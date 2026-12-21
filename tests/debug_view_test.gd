extends Node

var map := preload("res://maps/test_house.tscn").instantiate()
var view := DebugView.new()
var events := [[0, "Ana punches Bruno: blocked"], [1, "Bruno searches the crate"], [0, "Ana hides"], [1, "Bruno opens the door"]]


func _ready() -> void:
	add_child(view)
	view.world.pieces = WorldBuilder.pieces(map)
	view.world.characters = [
		{ id = 0, seen = [], name = "Ana", pos = Vector3(3, 0, 4), facing = 0.0, fov = 120.0, color = Color("d9665f") },
		{ id = 1, seen = [], name = "Bruno", pos = Vector3(7, 3.2, 3), facing = PI, fov = 120.0, color = Color("6f9fd8") },
	]
	var timer := Timer.new()
	timer.wait_time = 1.5
	timer.timeout.connect(func():
		var e: Array = events.pick_random()
		var ch: Dictionary = view.world.characters[e[0]]
		view.say(ch.pos, e[1], ch.color))
	add_child(timer)
	timer.start()


func _exit_tree() -> void:
	map.free()
