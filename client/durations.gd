class_name Durations
extends RefCounted

## How long until a step finishes, as a tag: the number and the colour both show the same time.
## The scale is set by combat, where tenths of a second matter, so calm actions read as slow.
## Palettes avoid telling red from green: they use the blue-yellow axis and lightness, so they
## read with red-green colour blindness. Times are placeholders.

const TIMES := [0.3, 0.7, 1.5, 3.0, 6.0]
## Each palette: [fill, border] from quick to slow.
## Lava to ice: molten lava with a black crust, then flowing lava, then dark basalt with glowing
## cracks at its edge, frosted stone, and glacier ice with white edges. Ink: paper to ink,
## lightness only, the most readable with any colour blindness. Green to red: the familiar
## traffic-light reading, each tag edged in a darker shade of its own colour; the green is kept
## brighter than the red so they stay apart with red-green colour blindness.
const PALETTES := {
	"Lava to ice": [["ffb43a", "1c0a04"], ["f0642a", "2b0d06"], ["2e2422", "f0642a"],
		["a9bccb", "eef6fb"], ["3d8fd6", "ffffff"]],
	"Ink": [["ffffff", "111111"], ["d6d6d6", "222222"], ["8c8c8c", "1a1a1a"],
		["4a4a4a", "9a9a9a"], ["151515", "e0e0e0"]],
	"Green to red": [["3fbf7f", "1f6b45"], ["a3cf55", "566e22"], ["f2c94c", "8a6a12"],
		["ee8a3a", "7a3d10"], ["c8333f", "5e1218"]],
}

static var palette := "Lava to ice"


static func color(seconds: float) -> Color:
	return _pick(seconds, 0)


## Borders don't blend: each one is a theme marker (a crust, a glowing crack, frost), so the
## border of the nearest anchor is used.
static func border(seconds: float) -> Color:
	var cols: Array = PALETTES[palette]
	var best := 0
	for i in TIMES.size():
		if absf(log(maxf(seconds, 0.01) / TIMES[i])) < absf(log(maxf(seconds, 0.01) / TIMES[best])):
			best = i
	return Color(cols[best][1])


static func _pick(seconds: float, part: int) -> Color:
	var cols: Array = PALETTES[palette]
	if seconds <= TIMES[0]:
		return Color(cols[0][part])
	for i in range(1, TIMES.size()):
		if seconds <= TIMES[i]:
			var t: float = log(seconds / TIMES[i - 1]) / log(TIMES[i] / TIMES[i - 1])
			return Color(cols[i - 1][part]).lerp(Color(cols[i][part]), t)
	return Color(cols[-1][part])


static func ink(bg: Color) -> Color:
	return Color(0.08, 0.08, 0.08) if bg.get_luminance() > 0.45 else Color.WHITE


static func text(seconds: float) -> String:
	if seconds < 10.0:
		return "%.1f s" % seconds
	if seconds < 60.0:
		return "%d s" % roundi(seconds)
	return "%d m %02d s" % [floori(seconds / 60.0), int(seconds) % 60]


## A rounded tag centred above a screen point; a dimmer border for steps still in the draft, a
## plus for a conditional's branch, whose time counts from when it can start. `chance`: shown beside it
## when the step can fail.
static func draw_tag(canvas: CanvasItem, at: Vector2, seconds: float, faded := false, plus := false, chance := -1.0) -> void:
	var font := ThemeDB.fallback_font
	var label := ("+" if plus else "") + text(seconds)
	var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12) + Vector2(10, 4)
	var rect := Rect2(at - Vector2(size.x / 2, size.y + 12), size)
	var bg := color(seconds)
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(int(size.y / 2))
	box.border_color = border(seconds) if not faded else Color(border(seconds), 0.5)
	box.set_border_width_all(2)
	canvas.draw_style_box(box, rect)
	canvas.draw_string(font, rect.position + Vector2(5, size.y - 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink(bg))
	if chance >= 0.0:
		var beside := rect.position + Vector2(size.x + 6, size.y - 4)
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.06, 0.06, 0.07)
		back.set_corner_radius_all(4)
		canvas.draw_style_box(back, Rect2(rect.position + Vector2(size.x + 2, 0), Vector2(font.get_string_size(Chances.text(chance), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 8, size.y)))
		canvas.draw_string(font, beside, Chances.text(chance), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Chances.color(chance))
