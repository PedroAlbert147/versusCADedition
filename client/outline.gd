class_name Outline
extends PanelContainer

## The confirmed queue and the draft as text, conditionals indented as they are typed, with the
## draft buttons. In an open conditional, people are links (their menu, adding to that branch) and
## each `if` and `otherwise` moves the cursor there.

signal person_clicked(id: int, branch: int)
signal section_clicked(branch: int)
signal button_pressed(what: String)

## `someone` and `them`, and nothing else.
const PERSON := Color("e58cff")
const PERSON_BG := Color("43204f")
const WIDTH := 330

var text := RichTextLabel.new()
var buttons := {}
var _last := ""


func _ready() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.06, 0.07, 0.85)
	bg.set_corner_radius_all(4)
	bg.set_content_margin_all(8)
	add_theme_stylebox_override("panel", bg)
	var box := VBoxContainer.new()
	add_child(box)
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.custom_minimum_size.x = WIDTH
	text.add_theme_font_size_override("normal_font_size", 13)
	text.meta_clicked.connect(_on_meta)
	box.add_child(text)
	var row := HFlowContainer.new()
	box.add_child(row)
	for b in [["if", "If..."], ["and", "And..."], ["otherwise", "Otherwise"], ["done", "Done"],
			["wait", "Wait..."], ["undo", "Undo"], ["clear", "Clear"], ["confirm", "Confirm"], ["stop", "Stop waiting"]]:
		var button := Button.new()
		button.text = b[1]
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 12)
		button.pressed.connect(func(): button_pressed.emit(b[0]))
		row.add_child(button)
		buttons[b[0]] = button


## `endless`: the character is in a wait with no limit, which can be called off.
func update(confirmed: Array, draft: Draft, roster: Dictionary, endless := false) -> void:
	var lines := []
	if not confirmed.is_empty():
		lines.append(_dim("Queue"))
		_section(lines, confirmed, 1, roster, null, 0)
	lines.append(_dim("Draft"))
	if draft.steps.is_empty():
		lines.append("    " + _dim("nothing (Confirm waits 1 s)"))
	_section(lines, draft.steps, 1, roster, draft, 0)
	var now := "\n".join(lines)
	if now != _last:
		_last = now
		text.text = now
		reset_size()
	var writing := draft.is_open()
	buttons["if"].text = "+ If..." if writing else "If..."
	buttons["and"].visible = draft.in_branch()
	buttons.otherwise.visible = draft.in_branch()
	buttons.done.visible = writing
	buttons.confirm.visible = not writing
	buttons.stop.visible = endless
	buttons.undo.disabled = draft.steps.is_empty()
	buttons.clear.disabled = draft.steps.is_empty()


## `draft`: set for the draft's own steps, null for the confirmed queue. `branch`: the one these are in.
func _section(lines: Array, steps: Array, indent: int, roster: Dictionary, draft: Draft, branch: int, writing := false) -> void:
	var pad := "    ".repeat(indent)
	for st in steps:
		if st.type != "if":
			lines.append(pad + step_text(st, roster, branch if writing else -2) + _tag(st))
			continue
		var is_open := draft != null and is_same(st, draft.open)
		for i in st.branches.size():
			var b: Dictionary = st.branches[i]
			var here: bool = is_open and draft.cursor == i
			var when := " and ".join(b.when.map(func(c): return (IfOrder.EVENTS.get(c.on, IfOrder.STATES.get(c.on, "%s?"))
				% person(c.who, roster, i if is_open else -2, "someone"))))
			lines.append("%s%s %s:" % [pad, _head("if", i, is_open, here), when])
			_section(lines, b.steps, indent + 1, roster, draft, i, is_open)
			if b.steps.is_empty():
				var someone: bool = b.when.any(func(c): return c.who == IfOrder.SOMEONE)
				lines.append(pad + "    " + (person(Order.THEM, roster, i, "them...") if is_open and someone else _dim("...")))
		var last: bool = is_open and draft.cursor == Draft.OTHERWISE
		lines.append("%s%s:" % [pad, _head("otherwise", Draft.OTHERWISE, is_open, last)])
		_section(lines, st.otherwise, indent + 1, roster, draft, Draft.OTHERWISE)
		if st.otherwise.is_empty():
			lines.append(pad + "    " + _dim("wait"))


func _head(word: String, branch: int, is_open: bool, here: bool) -> String:
	if not is_open:
		return word
	return "%s[url=go:%d]%s[/url]" % ["> " if here else "", branch, "[b]%s[/b]" % word if here else word]


## A step in the words of the terminal. `branch`: where its people's links add steps, -2 for no links.
static func step_text(st: Dictionary, roster: Dictionary, branch := -2) -> String:
	match st.type:
		"walk": return "walk to x%.1f y%.1f" % [st.to.x, st.to.z]
		"look":
			if st.has("target"):
				return "look at " + person(st.target, roster, branch, "them")
			return "look at x%.1f y%.1f" % [st.at.x, st.at.z]
		"wait": return "wait" if is_inf(st.seconds) else "wait %.1f s" % st.seconds
		"action":
			if st.has("target"):
				return "%s %s" % [st.action, person(st.target, roster, branch, "them")]
			return "%s %s" % [st.action, st.object] if st.has("object") else st.action
	return st.type


static func person(id: int, roster: Dictionary, branch: int, unknown: String) -> String:
	var out := ""
	if id < 0:
		out = "[bgcolor=#%s][color=#%s] %s [/color][/bgcolor]" % [PERSON_BG.to_html(false), PERSON.to_html(false), unknown]
	else:
		var known: Dictionary = roster.get(id, { name = "?", color = Color.WHITE })
		out = "[color=#%s]%s[/color]" % [known.color.lightened(0.3).to_html(false), known.name.replace("[", "[lb]")]
	return out if branch == -2 else "[url=who:%d:%d]%s[/url]" % [id, branch, out]


static func _tag(st: Dictionary) -> String:
	if not st.has("ends"):
		return ""
	var fill := Durations.color(st.ends)
	return "  [bgcolor=#%s][color=#%s] %s%s [/color][/bgcolor]" % [fill.to_html(false),
		Durations.ink(fill).to_html(false), "+" if st.plus else "", Durations.text(st.ends)]


static func _dim(s: String) -> String:
	return "[color=#999999]%s[/color]" % s


func _on_meta(meta: Variant) -> void:
	var parts := str(meta).split(":")
	if parts[0] == "go":
		section_clicked.emit(int(parts[1]))
	elif parts[0] == "who":
		person_clicked.emit(int(parts[1]), int(parts[2]))
