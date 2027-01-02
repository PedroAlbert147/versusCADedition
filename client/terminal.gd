class_name Terminal
extends PanelContainer

## The command line: Enter drafts what is written, or confirms the draft when nothing is. Under
## what is typed it lists what can come next, or what is wrong and how to fix it. Tab takes the
## first suggestion or fix, Up and Down bring back earlier lines, Esc gives the keys back to the game.

signal confirmed

const SHOWN := 10
const WRONG := "ff9a8a"
const DIM := "9a9a9a"
const LINK := "9ad0ff"

static var _font: Font
## The command line being typed in, if any: with two players in one window, only one gets the keys.
static var active: Terminal

var view: DebugView
var commands: Commands
var edit := LineEdit.new()
var info := RichTextLabel.new()
var _history: Array[String] = []
var _back := 0
## The frame the keys were last given back: a click on the map does that before the map sees it.
var _left := -1
## The lines Tab and the links lead to.
var _ways: Array[String] = []


static func font() -> Font:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Consolas", "Menlo", "DejaVu Sans Mono", "monospace"])
	return _font


func _ready() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.06, 0.07, 0.9)
	bg.set_corner_radius_all(4)
	bg.set_content_margin_all(6)
	add_theme_stylebox_override("panel", bg)
	set_anchors_preset(PRESET_BOTTOM_WIDE)
	grow_vertical = GROW_DIRECTION_BEGIN
	offset_left = 8
	offset_right = -56
	offset_bottom = -8
	offset_top = -8
	var box := VBoxContainer.new()
	add_child(box)
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.focus_mode = FOCUS_NONE
	info.visible = false
	info.add_theme_font_override("normal_font", font())
	info.add_theme_font_size_override("normal_font_size", 12)
	info.meta_clicked.connect(func(i): _use(int(str(i))))
	box.add_child(info)
	edit.placeholder_text = "Type an order (Enter)"
	edit.keep_editing_on_text_submit = true
	edit.context_menu_enabled = false
	edit.add_theme_font_override("font", font())
	edit.add_theme_font_size_override("font_size", 13)
	edit.text_changed.connect(func(_t): _suggest())
	edit.text_submitted.connect(_submit)
	edit.gui_input.connect(_on_key)
	edit.focus_entered.connect(func():
		if is_instance_valid(active) and active != self:
			active.edit.release_focus()
		active = self
		_suggest())
	edit.focus_exited.connect(func():
		if active == self:
			active = null
		_left = Engine.get_process_frames()
		info.visible = false)
	box.add_child(edit)


## Only as tall as what it shows, from the bottom up.
func _process(_delta: float) -> void:
	offset_top = offset_bottom - get_combined_minimum_size().y


## Whether keys go to the command line.
func has_keys() -> bool:
	return edit.has_focus()


func is_typing() -> bool:
	return (has_keys() or _left == Engine.get_process_frames()) and edit.text.strip_edges() != ""


func leave() -> void:
	edit.release_focus()


func focus() -> void:
	edit.grab_focus()
	edit.edit()


## Adds words at the caret, spaced from what is around them.
func insert(words: String) -> void:
	focus()
	var before := edit.text.left(edit.caret_column)
	var after := edit.text.substr(edit.caret_column)
	before += ("" if before == "" or before.ends_with(" ") else " ") + words + " "
	_write(before + after.lstrip(" "))
	edit.caret_column = before.length()


func _write(line: String) -> void:
	edit.text = line
	edit.caret_column = line.length()
	_suggest()


func _submit(line: String) -> void:
	line = line.strip_edges()
	if line == "":
		confirmed.emit()
		return
	if commands.client.state.is_empty() or not commands.client.nav_ready:
		return
	if commands.run(line):
		_history.erase(line)
		_history.append(line)
		_back = 0
		_write("")
		if commands.reply:
			_show(commands.reply.replace("[", "[lb]"))
		return
	_ways.assign(commands.fixes.map(func(f): return f[1]))
	var text := "[color=#%s]%s[/color]" % [WRONG, commands.error.replace("[", "[lb]")]
	if not commands.fixes.is_empty():
		text += "\n" + _links(commands.fixes.map(func(f): return f[0]))
	_show(text)


func _suggest() -> void:
	_ways.clear()
	if not has_keys() or commands == null or commands.client.state.is_empty():
		info.visible = false
		return
	if edit.caret_column < edit.text.length():
		_show("")
		return
	var found := commands.suggest(edit.text)
	var words := []
	var examples := []
	for s in found:
		if s.example:
			examples.append(s.word)
		elif words.size() < SHOWN:
			words.append(s.word)
			_ways.append(s.line)
	var text := _links(words) if edit.text != "" else "[color=#%s]Enter confirms the draft. Try `help`, or start with:[/color]\n%s" % [DIM, _links(words)]
	if not examples.is_empty() and edit.text != "":
		text += "  [color=#%s]%s[/color]" % [DIM, "  ".join(examples)]
	_show(text)


func _links(words: Array) -> String:
	var out := []
	for i in words.size():
		out.append("[url=%d][color=#%s]%s[/color][/url]" % [i, LINK, str(words[i]).replace("[", "[lb]")])
	return "[color=#%s]Tab[/color] " % DIM + "   ".join(out) if out else ""


func _show(text: String) -> void:
	info.text = text
	info.visible = text != ""


func _use(i: int) -> void:
	if i < _ways.size():
		focus()
		_write(_ways[i])


func _on_key(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_TAB:
			_use(0)
		KEY_UP, KEY_DOWN:
			_back = clampi(_back + (1 if event.keycode == KEY_UP else -1), 0, _history.size())
			_write(_history[-_back] if _back > 0 else "")
		KEY_ESCAPE:
			leave()
		_:
			return
	edit.accept_event()
