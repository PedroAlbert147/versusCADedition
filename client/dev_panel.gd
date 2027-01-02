class_name DevPanel
extends HFlowContainer

## Dev and debug toggles as one strip of small buttons (hover for what each does).
## F1 or the Dev button shows it. Autopilot gets one button per character.

signal changed(option: String, on: bool)
signal autopilot(id: int, on: bool)

const OPTIONS := [
	["collision", "Boxes", "Collision boxes and the navmesh"],
	["see_all", "Everyone", "Show characters you can't see, as outlines"],
	["timeline", "Timeline", "Every character's queued orders along the clock"],
]

var _auto: Dictionary = {}


func _ready() -> void:
	custom_minimum_size.x = 470
	for o in OPTIONS:
		var b := _button(o[1], o[2])
		b.toggled.connect(func(on): changed.emit(o[0], on))
	for once in [["report", "Autopsy", "Everyone's medical report, one tab each"], ["give", "Supplies", "Put a bandage, a medic kit and a knife on this character"]]:
		var b := _button(once[1], once[2])
		b.toggle_mode = false
		b.pressed.connect(func(): changed.emit(once[0], true))
	var colours := _button("Colours: " + Durations.palette, "Duration colours: click for the next palette")
	colours.toggle_mode = false
	colours.pressed.connect(func():
		var names := Durations.PALETTES.keys()
		Durations.palette = names[(names.find(Durations.palette) + 1) % names.size()]
		colours.text = "Colours: " + Durations.palette)


## One autopilot button per character; its state follows the server.
func set_characters(roster: Dictionary, on: Dictionary) -> void:
	for id in roster:
		if not _auto.has(id):
			var b := _button("AI " + roster[id].name, "Autopilot: an AI brain gives %s orders when the queue runs out" % roster[id].name)
			b.toggled.connect(func(v): autopilot.emit(id, v))
			_auto[id] = b
		if on.has(id):
			_auto[id].set_pressed_no_signal(on[id])


func _button(label: String, tip: String) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	add_child(b)
	return b
