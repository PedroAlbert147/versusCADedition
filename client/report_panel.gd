class_name ReportPanel
extends PanelContainer

## Medical reports (Autopsy) on paper, one person at a time: a tab for each, a chart of the body
## with every wound numbered, and the text, which scrolls. Esc or Close puts it away.

const PAPER := Color("efe8d6")
const INK := Color("2a2622")
const SIZE := 14

var _tabs := HBoxContainer.new()
var _scroll := ScrollContainer.new()
var _head := RichTextLabel.new()
var _text := RichTextLabel.new()
var _chart := BodyChart.new()
var _reports := []
var _shown := -1


## Front and back of a body, the front as seen by someone facing it: their right is on the left.
class BodyChart extends Control:
	const METRE := 105.0
	const BODY := Color("c9bfa8")
	var marks := []

	func _init() -> void:
		custom_minimum_size = Vector2(190, 215)
		mouse_filter = MOUSE_FILTER_PASS

	func _draw() -> void:
		for back in [false, true]:
			var feet := Vector2(142 if back else 48, 190)
			var at := func(x: float, h: float) -> Vector2: return feet + Vector2(x if back else -x, -h) * METRE
			draw_circle(at.call(0.0, 1.59), 0.11 * METRE, BODY)
			draw_line(at.call(0.0, 1.5), at.call(0.0, 1.35), BODY, 0.1 * METRE)
			draw_line(at.call(0.0, 1.42), at.call(0.0, 0.82), BODY, 0.34 * METRE)
			for side in [-1.0, 1.0]:
				draw_line(at.call(0.245 * side, 1.42), at.call(0.245 * side, 0.78), BODY, 0.09 * METRE)
				draw_line(at.call(0.09 * side, 0.85), at.call(0.09 * side, 0.0), BODY, 0.14 * METRE)
			draw_string(get_theme_default_font(), feet + Vector2(-40, 18), "Back" if back else "Front", HORIZONTAL_ALIGNMENT_CENTER, 80, 12, INK)
			for i in marks.size():
				var m: Dictionary = marks[i]
				if m.back != back:
					continue
				var p: Vector2 = at.call(m.x, m.h)
				draw_circle(p, 3.0, Color("a01818") if m.kind == "cut" else Color("5b3a78"))
				draw_string_outline(get_theme_default_font(), p + Vector2(4, 4), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, PAPER)
				draw_string(get_theme_default_font(), p + Vector2(4, 4), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)


func _ready() -> void:
	visible = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = PAPER
	bg.set_content_margin_all(14)
	bg.shadow_color = Color(0, 0, 0, 0.5)
	bg.shadow_size = 10
	add_theme_stylebox_override("panel", bg)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 12)
	var box := VBoxContainer.new()
	add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	_tabs.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_tabs)
	var close := Button.new()
	close.text = "Close"
	close.focus_mode = FOCUS_NONE
	close.pressed.connect(hide)
	top.add_child(close)
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	_scroll.add_child(page)
	var first := HBoxContainer.new()
	page.add_child(first)
	_style(_head)
	first.add_child(_head)
	first.add_child(_chart)
	_style(_text)
	page.add_child(_text)


func _style(label: RichTextLabel) -> void:
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = MOUSE_FILTER_PASS
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.add_theme_color_override("default_color", INK)
	label.add_theme_constant_override("line_separation", 3)
	for weight in [400, 700]:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Cambria", "Georgia", "Liberation Serif", "serif"])
		font.font_weight = weight
		var kind := "normal" if weight == 400 else "bold"
		label.add_theme_font_override(kind + "_font", font)
		label.add_theme_font_size_override(kind + "_font_size", SIZE)


## Shows reports as they are now, on the person last looked at, or `first`.
func open(reports: Array, first: int) -> void:
	_reports = reports
	for old in _tabs.get_children():
		old.queue_free()
	for r in reports:
		var tab := Button.new()
		tab.text = r.name
		tab.toggle_mode = true
		tab.focus_mode = FOCUS_NONE
		tab.set_meta("id", r.id)
		tab.pressed.connect(_show.bind(r.id))
		_tabs.add_child(tab)
	show()
	_show(_shown if _shown >= 0 else first)


func _show(id: int) -> void:
	_shown = id
	for tab in _tabs.get_children():
		tab.set_pressed_no_signal(tab.get_meta("id") == id)
	for r in _reports:
		if r.id == id:
			_head.text = r.head
			_text.text = r.text
			_chart.marks = r.marks
	_chart.queue_redraw()
	_scroll.scroll_vertical = 0
