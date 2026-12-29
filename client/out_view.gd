class_name OutView
extends Control

## What an unconscious player gets instead of the world: their heartbeat, muffled sounds from where
## they come, blurred glimpses when close to waking, and a way to hold on when close to death.
## Placeholder for the real effects.

signal held_on

const HEARD := 3.0

var senses: Variant = null
var hold := Button.new()
var _dark := ColorRect.new()
var _blur := ShaderMaterial.new()
var _glimpse := 0.0
var _beat := 0.0
var _heard := []
var _thump := AudioStreamPlayer.new()


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_blur.shader = preload("res://client/blur.gdshader")
	_dark.material = _blur
	_dark.mouse_filter = MOUSE_FILTER_IGNORE
	_dark.show_behind_parent = true
	add_child(_dark)
	_dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hold.text = "Hold on"
	hold.focus_mode = FOCUS_NONE
	hold.pressed.connect(func(): held_on.emit())
	add_child(hold)
	hold.set_anchors_and_offsets_preset(PRESET_CENTER)
	hold.position.y += 90
	_thump.stream = _thump_sound()
	add_child(_thump)


## A sound from `angle` (radians on the screen).
func hear(what: String, angle: float) -> void:
	_heard.append({ text = what, angle = angle, left = HEARD })


func _process(delta: float) -> void:
	visible = senses != null
	if not visible:
		_heard.clear()
		return
	_glimpse = move_toward(_glimpse, 1.0 if senses.glimpse else 0.0, delta * 3.0)
	_blur.set_shader_parameter("glimpse", _glimpse)
	hold.visible = senses.dying
	for h in _heard:
		h.left -= delta
	_heard = _heard.filter(func(h): return h.left > 0.0)
	if not senses.dead:
		_beat += delta * senses.pulse / 60.0
		if _beat >= 1.0:
			_beat = fmod(_beat, 1.0)
			_thump.volume_db = lerpf(-30.0, -10.0, senses.strength)
			_thump.play()
	queue_redraw()


func _draw() -> void:
	if senses == null:
		return
	var middle := size / 2
	var font := ThemeDB.fallback_font
	if senses.dead:
		draw_string(font, middle - Vector2(100, 0), "You died.", HORIZONTAL_ALIGNMENT_CENTER, 200, 20, Color(0.7, 0.2, 0.2))
		return
	var k := exp(-_beat * 5.0)
	var strength: float = 0.25 + 0.75 * senses.strength
	draw_circle(middle, 26.0 + 22.0 * k * strength, Color(0.6, 0.08, 0.08, (0.15 + 0.6 * k) * strength))
	for h in _heard:
		var at := middle + Vector2.from_angle(h.angle) * size * 0.36
		draw_string(font, at - Vector2(100, 0), h.text, HORIZONTAL_ALIGNMENT_CENTER, 200, 15, Color(0.75, 0.75, 0.8, 0.6 * h.left / HEARD))


static func _thump_sound() -> AudioStreamWAV:
	var bytes := PackedByteArray()
	for i in 5500:
		var t := i / 22050.0
		var wave := sin(TAU * 50.0 * t) * exp(-t * 22.0) + (0.7 * sin(TAU * 42.0 * (t - 0.13)) * exp(-(t - 0.13) * 26.0) if t > 0.13 else 0.0)
		bytes.append_array([0, 0])
		bytes.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 30000))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = 22050
	out.data = bytes
	return out
