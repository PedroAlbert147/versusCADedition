class_name DebugView
extends Node2D

## Tab: follow the next character. Mouse wheel: zoom.
## Left click: ground_clicked. Right click: look_clicked.
## The mouse position is only a preview. All points are at the followed character's height.

signal ground_clicked(point: Vector3)
signal look_clicked(point: Vector3)

var world := WorldView.new()
var camera := Camera2D.new()
var hud := Label.new()
var allow_tab := true


func _ready() -> void:
	add_child(world)
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.position = Vector2(8, 8)
	layer.add_child(hud)


func _process(_delta: float) -> void:
	if not world.characters.is_empty():
		camera.position = WorldView.project(world.characters[world.focus].pos)


func say(pos: Vector3, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(240, 20)
	label.position = WorldView.project(pos + Vector3(0, 2.2, 0)) - Vector2(120, 10)
	label.add_theme_color_override("font_color", color.lightened(0.4))
	label.z_index = 10
	add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 30, 2.5)
	tween.tween_property(label, "modulate:a", 0.0, 2.5)
	tween.chain().tween_callback(label.queue_free)


func ground_point(screen: Vector2) -> Vector3:
	var m := get_canvas_transform().affine_inverse() * screen / WorldView.SCALE
	var h: float = world.characters[world.focus].pos.y if not world.characters.is_empty() else 0.0
	return Vector3(m.x, h, m.y + h * WorldView.K)


func _unhandled_input(event: InputEvent) -> void:
	if allow_tab and event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		world.focus = (world.focus + 1) % world.characters.size()
	elif event is InputEventMouseMotion:
		world.preview = ground_point(event.position)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				ground_clicked.emit(ground_point(event.position))
			MOUSE_BUTTON_RIGHT:
				look_clicked.emit(ground_point(event.position))
			MOUSE_BUTTON_WHEEL_UP:
				camera.zoom *= 1.1
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.zoom /= 1.1
