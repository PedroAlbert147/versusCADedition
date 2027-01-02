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
const WIDTH := 310

## Object labels by name, and item labels by id, as this player knows them.
static var labels := {}
static var items := {}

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
		if not is_open and Draft.is_until(st):
			lines.append(pad + until_text(st, roster) + _tag(st.otherwise[-1] if st.otherwise else st))
			continue
		for i in st.branches.size():
			var b: Dictionary = st.branches[i]
			var here: bool = is_open and draft.cursor == i
			var when := _when(b.when, roster, i if is_open else -2)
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


static func _when(when: Array, roster: Dictionary, branch: int) -> String:
	return " and ".join(when.map(func(c): return (IfOrder.EVENTS.get(c.on, IfOrder.STATES.get(c.on, "%s?"))
		% person(c.who, roster, branch, "someone"))))


static func until_text(st: Dictionary, roster: Dictionary) -> String:
	var when := _when(st.branches[0].when, roster, -2)
	var steps: Array = st.otherwise
	if steps.is_empty():
		return "wait until " + when
	if steps[0].type == "wait":
		return "wait until %s%s" % [when, "" if is_inf(steps[0].seconds) else " for %.1f s" % steps[0].seconds]
	if steps.size() == 2 and steps[0].type == "look" and steps[1].type == "walk":
		return "%s while looking %s until %s" % [step_text(steps[1], roster), step_text(steps[0], roster).trim_prefix("look "), when]
	return "%s until %s" % [" then ".join(steps.map(func(s): return step_text(s, roster))), when]


static func place(p: Vector3) -> String:
	return "x%.1f y%.1f%s" % [p.x, p.z, " h%.1f" % p.y if p.y > 0.5 else ""]


## What the player named for a walk or look, or the spot.
static func _named(st: Dictionary, spot: Vector3, roster: Dictionary) -> String:
	var about: Variant = st.get("about")
	if about is int:
		return person(about, roster, -2, "them")
	return labels[about] if labels.has(about) else place(spot)


static func _swap_text(st: Dictionary) -> String:
	var parts := []
	for verb in ["take", "leave"]:
		var counts := {}
		for id in st.get(verb, []):
			var label: String = items.get(id, "?").to_lower()
			counts[label] = counts.get(label, 0) + 1
		if not counts.is_empty():
			parts.append(verb + " " + " and ".join(counts.keys().map(func(l): return l if counts[l] == 1 else "%d %s" % [counts[l], l])))
	return "%s %s %s" % [", ".join(parts), "in" if st.get("leave", []) else "from", labels.get(st.object, st.object)]


## A step in the words of the terminal. `branch`: where its people's links add steps, -2 for no links.
static func step_text(st: Dictionary, roster: Dictionary, branch := -2) -> String:
	match st.type:
		"walk": return "walk to " + _named(st, st.to, roster)
		"look":
			if st.has("target"):
				return "look at " + person(st.target, roster, branch, "them")
			if st.get("about") in Places.ALL:
				return "look " + st.about
			return "look at " + _named(st, st.at, roster)
		"wait": return "wait" if is_inf(st.seconds) else "wait %.1f s" % st.seconds
		"action":
			if st.has("item"):
				return "%s %s" % [st.action, items.get(st.item, "item").to_lower()]
			if st.has("target"):
				return "%s %s" % [st.action, person(st.target, roster, branch, "them")]
			if st.action == "swap":
				return _swap_text(st)
			return "%s %s" % [st.action, labels.get(st.object, st.object)] if st.has("object") else \
				st.action + (" yourself" if Actions.acts_on(st.action, "character") else "")
	return st.type


static func person(id: int, roster: Dictionary, branch: int, unknown: String) -> String:
	var out := ""
	if id < 0:
		out = "[bgcolor=#%s][color=#%s] %s [/color][/bgcolor]" % [PERSON_BG.to_html(false), PERSON.to_html(false), unknown]
	else:
		var known: Dictionary = roster.get(id, { name = "?", color = Color.WHITE })
		out = "[color=#%s]%s[/color]" % [known.color.lightened(0.3).to_html(false), known.name.replace("[", "[lb]")]
	return out if branch == -2 else "[url=who:%d:%d]%s[/url]" % [id, branch, out]


## When a step ends and, if it can fail, its chance of working.
static func _tag(st: Dictionary) -> String:
	var out := ""
	if st.has("ends"):
		var fill := Durations.color(st.ends)
		out = "  [bgcolor=#%s][color=#%s] %s%s [/color][/bgcolor]" % [fill.to_html(false),
			Durations.ink(fill).to_html(false), "+" if st.plus else "", Durations.text(st.ends)]
	if st.has("chance"):
		out += "  [b][color=#%s]%s[/color][/b]" % [Chances.color(st.chance).to_html(false), Chances.text(st.chance)]
	return out


static func _dim(s: String) -> String:
	return "[color=#999999]%s[/color]" % s


func _on_meta(meta: Variant) -> void:
	var parts := str(meta).split(":")
	if parts[0] == "go":
		section_clicked.emit(int(parts[1]))
	elif parts[0] == "who":
		person_clicked.emit(int(parts[1]), int(parts[2]))
