class_name SwapPanel
extends PanelContainer

## Choosing what to take from a container and what to leave in it. The choice becomes one swap
## action, however many items move.

signal chosen(take: Array, leave: Array)

var _take := {}
var _leave := {}


func _ready() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.07, 0.92)
	bg.border_color = Color(1, 0.85, 0.5, 0.5)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	bg.set_content_margin_all(10)
	add_theme_stylebox_override("panel", bg)


func open(container: String, contents: Array, carried: Array) -> void:
	for c in get_children():
		c.queue_free()
	_take.clear()
	_leave.clear()
	var box := VBoxContainer.new()
	add_child(box)
	_title(box, "In the %s (as you last saw it)" % container)
	if contents.is_empty():
		_note(box, "nothing")
	for item in contents:
		_take[item.id] = _check(box, "Take " + Items.label(item))
	_title(box, "On you")
	if carried.is_empty():
		_note(box, "nothing")
	for item in carried:
		_leave[item.id] = _check(box, "Leave " + Items.label(item))
	var row := HBoxContainer.new()
	box.add_child(row)
	var ok := Button.new()
	ok.text = "Add to draft (%.0f s)" % Actions.seconds("swap")
	ok.pressed.connect(func():
		chosen.emit(_picked(_take), _picked(_leave))
		hide())
	row.add_child(ok)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(hide)
	row.add_child(cancel)
	for b in [ok, cancel]:
		b.focus_mode = Control.FOCUS_NONE
	show()


func _picked(checks: Dictionary) -> Array:
	return checks.keys().filter(func(id): return checks[id].button_pressed)


func _title(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	box.add_child(l)


func _note(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = "  " + text
	l.modulate.a = 0.6
	box.add_child(l)


func _check(box: VBoxContainer, text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	box.add_child(c)
	return c
