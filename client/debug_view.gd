class_name DebugView
extends Node2D

## Tab: follow the next character. Mouse wheel: zoom.

var world := WorldView.new()
var camera := Camera2D.new()


func _ready() -> void:
	add_child(world)
	add_child(camera)


func _process(_delta: float) -> void:
	if not world.characters.is_empty():
		camera.position = WorldView.project(world.characters[world.focus].pos)


func say(character: int, text: String) -> void:
	var ch := world.characters[character]
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(240, 20)
	label.position = WorldView.project(ch.pos + Vector3(0, 2.2, 0)) - Vector2(120, 10)
	label.add_theme_color_override("font_color", ch.color.lightened(0.4))
	label.z_index = 10
	add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 30, 2.5)
	tween.tween_property(label, "modulate:a", 0.0, 2.5)
	tween.chain().tween_callback(label.queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		world.focus = (world.focus + 1) % world.characters.size()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom *= 1.1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom /= 1.1
