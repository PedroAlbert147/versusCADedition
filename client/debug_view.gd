class_name DebugView
extends Node2D

## Tab: follow the next character (when allowed). Mouse wheel: zoom. Middle drag or arrow keys: move
## the camera, which then stays there until C or the button brings it back to the character.
## Space: confirm_pressed. Backspace: undo_pressed. Esc: closes the menu, or clear_pressed.
## Enter or /: type in the terminal; while something is written there, left click inserts what is under
## the mouse. Left click: ground_clicked. Right click: target_clicked on a visible character, object_clicked on
## something that can be acted on, otherwise look_clicked.
## Clicks land on the first surface under the mouse, skipping walls and what the cutaway hides.
## The mouse position is only a preview.

const OUTSIDE := Vector2(-1, -1)
const PAN_KEYS := { KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN }
## Screen pixels per second.
const PAN_SPEED := 600.0

signal ground_clicked(point: Vector3)
signal look_clicked(point: Vector3)
signal target_clicked(target: Dictionary, screen: Vector2)
signal object_clicked(object: String, screen: Vector2)
signal confirm_pressed
signal undo_pressed
signal clear_pressed

var world := WorldView.new()
var fight := FightView.new()
var reach := ReachLine.new()
var feed := RichTextLabel.new()
var shake := 0.0
## Signs of injuries, the player's own and of those in view, and the last check.
var condition := RichTextLabel.new()
var out := OutView.new()
var camera := Camera2D.new()
var hud := Label.new()
## The chance that every order works, the biggest number on the screen.
var total := Label.new()
var total_note := Label.new()
var ui := CanvasLayer.new()
var texts := Node2D.new()
var timeline := Timeline.new()
var dev := DevPanel.new()
var dev_button := Button.new()
## Player settings, until the UI pass.
var sight_button := Button.new()
var swap_panel := SwapPanel.new()
var outline := Outline.new()
var report := ReportPanel.new()
var terminal := Terminal.new()
## The coordinates under the mouse, shown while typing.
var readout := Label.new()
var allow_tab := true
var center_button := Button.new()
## The camera was moved by hand, so it doesn't follow the character.
var camera_free := false
var _held := {}
## Where the last mouse event was, for menus opened from the interface.
var mouse := OUTSIDE
## The view under the mouse, when several share a window.
static var _under: DebugView
var _menu: Control


func _ready() -> void:
	add_child(world)
	fight.world = world
	fight.feed = feed
	fight.own_hit.connect(func(): shake = 0.12)
	add_child(reach)
	add_child(fight)
	add_child(camera)
	add_child(texts)
	add_child(ui)
	ui.add_child(out)
	ui.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	hud.offset_right = -190
	hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label: Label in [total, total_note]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_constant_override("outline_size", 8)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		ui.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
		label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	total.add_theme_font_size_override("font_size", 72)
	total.offset_top = -8
	total_note.text = "all your orders work"
	total_note.add_theme_font_size_override("font_size", 12)
	total_note.offset_top = 84
	feed.bbcode_enabled = true
	feed.fit_content = true
	feed.scroll_active = false
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.add_theme_font_size_override("normal_font_size", 13)
	feed.custom_minimum_size = Vector2(330, 0)
	ui.add_child(feed)
	feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	feed.offset_top = 150
	condition.bbcode_enabled = true
	condition.fit_content = true
	condition.scroll_active = false
	condition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	condition.add_theme_font_size_override("normal_font_size", 12)
	condition.custom_minimum_size = Vector2(290, 0)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.6)
	back.set_content_margin_all(6)
	condition.add_theme_stylebox_override("normal", back)
	ui.add_child(condition)
	condition.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	condition.grow_vertical = Control.GROW_DIRECTION_BEGIN
	condition.offset_bottom = -52
	condition.offset_top = -52
	timeline.visible = false
	timeline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(timeline)
	dev_button.text = "Dev"
	dev_button.focus_mode = Control.FOCUS_NONE
	dev_button.toggle_mode = true
	ui.add_child(dev_button)
	dev_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	dev_button.toggled.connect(func(on): dev.visible = on)
	sight_button.text = "Stop on sight: on"
	sight_button.toggled.connect(func(on): sight_button.text = "Stop on sight: %s" % ("on" if on else "off"))
	sight_button.tooltip_text = "On: seeing someone not seen lately stops your queue and hands it back as a draft.\nOff: keep going."
	sight_button.focus_mode = Control.FOCUS_NONE
	sight_button.toggle_mode = true
	sight_button.button_pressed = true
	ui.add_child(sight_button)
	sight_button.position = Vector2(8, 112)
	center_button.text = "Back to my character (C)"
	center_button.focus_mode = Control.FOCUS_NONE
	center_button.visible = false
	center_button.pressed.connect(func(): camera_free = false)
	ui.add_child(center_button)
	center_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 8)
	center_button.position.y = 112
	terminal.view = self
	ui.add_child(terminal)
	readout.add_theme_font_size_override("font_size", 11)
	readout.add_theme_font_override("font", Terminal.font())
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(readout)
	ui.add_child(outline)
	swap_panel.visible = false
	ui.add_child(swap_panel)
	swap_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	dev.visible = false
	ui.add_child(dev)
	dev.alignment = FlowContainer.ALIGNMENT_END
	dev.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dev.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	dev.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dev.offset_right = -56
	dev.offset_bottom = -8
	ui.add_child(report)


func _process(delta: float) -> void:
	var pan := Vector2.ZERO
	for key in _held:
		pan += PAN_KEYS[key]
	if pan:
		move_camera(pan * PAN_SPEED * delta)
	center_button.visible = camera_free
	_place_outline()
	world.preview = pick(mouse) if on_map() else null
	readout.visible = terminal.has_keys() and world.preview != null
	if readout.visible:
		readout.text = Outline.place(world.preview)
		readout.position = mouse + Vector2(14, 12)
	if not world.characters.is_empty() and not camera_free:
		camera.position = WorldView.project(world.characters[world.focus].pos)
	shake = maxf(shake - delta, 0.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 14.0 * shake


## The draft sits in the bottom left corner, above whatever else is open there, and grows upwards.
func _place_outline() -> void:
	var bottom := terminal.position.y
	for other: Control in [timeline, dev]:
		if other.visible:
			bottom = minf(bottom, other.position.y)
	outline.reset_size()
	outline.position = Vector2(8, bottom - outline.size.y - 6)


## `chance` below 0: nothing is ordered.
func show_total(chance: float) -> void:
	total.visible = chance >= 0.0
	total_note.visible = total.visible
	if total.visible:
		total.text = Chances.text(chance)
		total.add_theme_color_override("font_color", Chances.color(chance))


## Moves the camera by screen pixels, no further than the edge of the map.
func move_camera(by: Vector2) -> void:
	camera_free = true
	camera.position += by / camera.zoom
	var area := Rect2()
	for p in world.pieces:
		var size := p.size.rotated(p.rotation).abs()
		var r := Rect2((p.metres() - size / 2) * WorldView.SCALE, size * WorldView.SCALE)
		area = area.merge(r) if area.has_area() else r
	if area.has_area():
		camera.position = camera.position.clamp(area.position, area.end)


func say(pos: Vector3, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(240, 20)
	label.position = WorldView.project(pos + Vector3(0, 2.2, 0)) - Vector2(120, 10)
	for other: Label in texts.get_children():
		if absf(other.position.x - label.position.x) < 120 and absf(other.position.y - label.position.y) < 18:
			label.position.y = other.position.y - 18
	label.add_theme_color_override("font_color", color.lightened(0.4))
	label.z_index = 10
	texts.add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 30, 2.5)
	tween.tween_property(label, "modulate:a", 0.0, 2.5)
	tween.chain().tween_callback(label.queue_free)


## A small menu at a screen point: entries are [label, Callable], and a colour if any. Any
## other click closes it. It moves to stay on screen.
func show_menu(screen: Vector2, entries: Array) -> void:
	close_menu()
	var box := VBoxContainer.new()
	var panel := PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.14, 0.14, 0.16)
	bg.border_color = Color(1, 1, 1, 0.25)
	bg.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", bg)
	panel.add_child(box)
	panel.position = screen
	for entry in entries:
		var button := Button.new()
		button.text = entry[0]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if entry.size() > 2:
			button.add_theme_color_override("font_color", entry[2])
			button.add_theme_color_override("font_hover_color", entry[2])
		var action: Callable = entry[1]
		button.pressed.connect(func():
			close_menu()
			action.call())
		box.add_child(button)
	ui.add_child(panel)
	var room := get_viewport_rect().size - panel.get_combined_minimum_size()
	panel.position = screen.min(room).max(Vector2.ZERO)
	_menu = panel


func close_menu() -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
	_menu = null


## Whether the mouse is on the map, not on the interface.
func on_map() -> bool:
	return not is_instance_valid(_menu) and get_viewport_rect().has_point(mouse) and get_viewport().gui_get_hovered_control() == null


## The name of the first object that can be acted on under a screen point, or "".
func object_at(screen: Vector2) -> String:
	var hit := _ray(screen, WorldBuilder.LAYER_PICK)
	return hit.collider.get_meta("object", "") if hit else ""


## The first surface under a screen point. A screen point is a slanted line through the world:
## every height h at ground position (x, y + h * K). Pieces the cutaway hides are skipped, and so are
## walls, windows and doors: nobody stands on them, so the click is for what is behind.
func pick(screen: Vector2) -> Vector3:
	var hit := _ray(screen, WorldBuilder.LAYER_MOVEMENT, true)
	if hit:
		return hit.position
	var m := get_canvas_transform().affine_inverse() * screen / WorldView.SCALE
	var h := _focus_height()
	return Vector3(m.x, h, m.y + h * WorldView.K)


func _focus_height() -> float:
	return world.characters[world.focus].pos.y if not world.characters.is_empty() else 0.0


func _ray(screen: Vector2, mask: int, past_upright := false) -> Dictionary:
	if not world.space:
		return {}
	var m := get_canvas_transform().affine_inverse() * screen / WorldView.SCALE
	var h := _focus_height()
	var limit := h + WorldView.CUTOFF
	var high := h + 20.0
	var low := h - 20.0
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(m.x, high, m.y + high * WorldView.K), Vector3(m.x, low, m.y + low * WorldView.K), mask)
	for i in 16:
		var hit := world.space.intersect_ray(query)
		if hit.is_empty():
			break
		var upright: bool = WorldBuilder.piece_types()[hit.collider.get_meta("type")].get("upright", false)
		if hit.collider.get_meta("base", 0.0) < limit and not (past_upright and upright):
			return hit
		query.exclude += [hit.rid]
	return {}


## A character drawn under a screen point: the followed one or one it sees.
func character_at(screen: Vector2) -> Dictionary:
	if world.characters.is_empty():
		return {}
	var p := get_canvas_transform().affine_inverse() * screen
	var f := world.characters[world.focus]
	for c in world.characters:
		if c.id != f.id and not f.seen.has(c.id):
			continue
		var feet := WorldView.project(WorldView.body_point(c, 0.0, 0.0))
		var head := WorldView.project(WorldView.body_point(c, 0.0, 1.7))
		if Geometry2D.get_closest_point_to_segment(p, feet, head).distance_to(p) < 0.35 * WorldView.SCALE:
			return c
	return {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_VP_MOUSE_EXIT:
		mouse = OUTSIDE
		_held.clear()


## What is under a screen point, as the terminal calls it.
func _words_at(screen: Vector2) -> String:
	var target := character_at(screen)
	if not target.is_empty() and target.id != world.characters[world.focus].id:
		return target.name
	var object := object_at(screen)
	if object and world.known.has(object):
		return world.objects[object].label()
	return Outline.place(pick(screen))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.pressed:
		_held.erase(event.keycode)
	if event is InputEventMouse:
		if is_instance_valid(_under) and _under != self:
			_under.mouse = OUTSIDE
		_under = self
		mouse = event.position


func _unhandled_input(event: InputEvent) -> void:
	if allow_tab and event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		world.focus = (world.focus + 1) % world.characters.size()
		camera_free = false
		close_menu()
		for label in texts.get_children():
			label.queue_free()
	elif event is InputEventKey and event.pressed and not event.echo:
		if is_instance_valid(Terminal.active) and event.keycode != KEY_F1:
			return
		match event.keycode:
			KEY_ESCAPE:
				if is_instance_valid(_menu):
					close_menu()
				elif report.visible:
					report.hide()
				else:
					clear_pressed.emit()
			KEY_F1:
				dev_button.button_pressed = not dev_button.button_pressed
			KEY_SPACE:
				close_menu()
				confirm_pressed.emit()
			KEY_BACKSPACE:
				undo_pressed.emit()
			KEY_ENTER, KEY_KP_ENTER, KEY_SLASH:
				if mouse != OUTSIDE:
					terminal.focus()
					get_viewport().set_input_as_handled()
			KEY_C:
				camera_free = false
			KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
				if mouse != OUTSIDE:
					_held[event.keycode] = true
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		move_camera(-event.relative)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				close_menu()
				if terminal.is_typing():
					terminal.insert(_words_at(event.position))
				else:
					terminal.leave()
					ground_clicked.emit(pick(event.position))
			MOUSE_BUTTON_RIGHT:
				close_menu()
				var target := character_at(event.position)
				var object := object_at(event.position) if target.is_empty() else ""
				if not target.is_empty():
					target_clicked.emit(target, event.position)
				elif object:
					object_clicked.emit(object, event.position)
				else:
					look_clicked.emit(pick(event.position))
			MOUSE_BUTTON_WHEEL_UP:
				camera.zoom *= 1.1
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.zoom /= 1.1
