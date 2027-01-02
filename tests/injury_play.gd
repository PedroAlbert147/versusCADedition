extends "res://tests/net_test.gd"

## Injuries to try by hand, in one room: a strip of situations over the two players. Picking one
## starts it afresh. Both carry a bandage, a medic kit and a knife.

const SITUATIONS := [
	["Knife fight", "Both have a knife in hand and Bruno attacks. Block, stab, then see to your wounds."],
	["Bare hands", "Bruno stabs; Ana's hands are empty. Blocking stops the knife but cuts an arm."],
	["Bare hands, Fighting 7", "The same, but Ana is skilled enough to block a knife without a scratch."],
	["Fist fight", "Bruno attacks with bare fists. See how long it takes to knock someone out."],
	["Bleeding", "Bruno stands still with a cut thigh. Check, bandage or treat the wound, or watch what happens."],
	["Bleeding inside", "Bruno stands still, hurt inside. A bandage won't help; only a medic kit can."],
	["On the ground", "Bruno is knocked out, dying or dead. You can't tell which without checking."],
	["Your own wound", "Ana's thigh is cut, badly. Bandage it, try surgery on yourself, or pass out and hold on."],
]
const BAR := 62
const ZOOM := 1.4
const FAST := 5.0

static var chosen := 0


## Stands where it is, so the clock doesn't stop for it.
class Still extends Brain:
	func think(_sim: Simulation, _ch: SimCharacter) -> Array[Order]:
		return [WaitOrder.new(1.0)]


func _init() -> void:
	map_path = "res://maps/test_injuries.tscn"


func _begin() -> void:
	_add_bar()
	for c in clients:
		c.view.camera.zoom = Vector2.ONE * ZOOM
	var sim := server.sim
	var ana := sim.characters[0]
	var bruno := sim.characters[1]
	ana.pos = Vector3(3, 0, 4)
	bruno.pos = Vector3(5, 0, 4)
	ana.facing = 0.0
	bruno.facing = PI
	for ch in [ana, bruno]:
		for type in ["bandage", "medic_kit", "knife"]:
			ch.place(Items.make(type))
	bruno.brain = Brain.new() if chosen < 4 else Still.new()
	match SITUATIONS[chosen][0]:
		"Knife fight":
			_arm(ana)
			_arm(bruno)
		"Bare hands":
			_arm(bruno)
		"Bare hands, Fighting 7":
			_arm(bruno)
			ana.stats.fighting = 7
		"Bleeding":
			_injure(bruno, "leg", "cut thigh artery")
		"Bleeding inside":
			_injure(bruno, "torso", "punctured liver")
		"On the ground":
			_lay_down(bruno)
		"Your own wound":
			_injure(ana, "leg", "cut thigh artery")
	sim._update_sight()


func _injure(ch: SimCharacter, part: String, wound: String) -> void:
	ch.body.injure(server.sim.rng, Body.harm_named("cut", part, wound), "cut", "left leg" if part == "leg" else part)


func _arm(ch: SimCharacter) -> void:
	ch.hands = ch.remove(ch.carried().filter(func(i): return i.type == "knife")[0].id)


## Knocked out, dying or dead, one chance in three each.
func _lay_down(ch: SimCharacter) -> void:
	var fate := server.sim.rng.randi_range(0, 2)
	if fate == 0:
		ch.body.daze = 0.95
		ch.body.step(0.1)
	else:
		_injure(ch, "torso", "punctured liver")
		while ch.body.awake or fate == 2 and not ch.body.dead:
			ch.body.step(0.1)
	ch.down = true


func _add_bar() -> void:
	var bar := VBoxContainer.new()
	bar.position = Vector2(8, 4)
	add_child(bar)
	_fit_bar(bar)
	get_window().size_changed.connect(_fit_bar.bind(bar))
	var buttons := HBoxContainer.new()
	bar.add_child(buttons)
	for i in SITUATIONS.size():
		var b := _button(buttons, SITUATIONS[i][0])
		b.disabled = i == chosen
		b.pressed.connect(_start.bind(i))
	_button(buttons, "Restart").pressed.connect(func(): _start(chosen))
	var fast := _button(buttons, "Time x%d" % FAST)
	fast.toggle_mode = true
	fast.toggled.connect(func(on): Engine.time_scale = FAST if on else 1.0)
	var hint := Label.new()
	hint.text = SITUATIONS[chosen][1]
	bar.add_child(hint)


func _fit_bar(bar: Control) -> void:
	bar.scale = Vector2.ONE * _grow()
	row.offset_top = BAR * _grow()


func _button(to: Container, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = FOCUS_NONE
	to.add_child(b)
	return b


func _start(i: int) -> void:
	chosen = i
	get_tree().reload_current_scene()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	server.peer.close()
