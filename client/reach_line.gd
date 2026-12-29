class_name ReachLine
extends Node2D

## The distance to one person, as a line in segments measured from them: where to stand for an attack to
## land, where it can be ordered but only lands if the gap closes, and where it isn't offered.
## Shown only near reach. Thin and quiet: solid, then dashed, then dotted, so the segments don't rely on
## colour alone.

## How close (metres) someone has to be for the line to show, enough to plan the approach.
const SHOW := 3.0
const LANDS := Color("ffb52e")
const ORDERS := Color("38a8ff")
const FAR := Color("d5d9dd")
const OPACITY := 0.95
const WIDTH := 1.25
## Dash and gap in pixels for each segment; no gap is a solid line.
const SOLID := Vector2(1, 0)
const DASHES := Vector2(4, 3)
const DOTS := Vector2(2, 4)
## The line starts this far (metres) from the player's end, clear of the body.
const MARGIN := 0.2
const LIFT := Vector3(0, 0.05, 0)

## Both ends in the world, or null for no line.
var from: Variant = null
var to: Variant = null


static func gap(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## The segments for a gap: [start, end, colour, dash and gap].
static func segments(length: float) -> Array:
	var out := []
	var start := 0.0
	for s in [[Actions.hit_range("unarmed"), LANDS, SOLID], [Actions.order_range("unarmed"), ORDERS, DASHES], [INF, FAR, DOTS]]:
		var end := minf(length, s[0])
		if end > start:
			out.append([start, end, s[1], s[2]])
			start = end
	return out


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if from == null or to == null:
		return
	var length := gap(from, to)
	if length < 0.05:
		return
	var at := func(d: float) -> Vector2: return WorldView.project(to.lerp(from, d / length) + LIFT)
	var parts := segments(length)
	var margin := minf(MARGIN, length / 4.0)
	for s in parts:
		var b := minf(s[1], length - margin)
		if b > s[0]:
			_line(at.call(s[0]), at.call(b), Color(s[2], OPACITY), s[3])
	# Rounded up, so the number never says an attack lands when it doesn't.
	var text := "%.1f m" % (ceilf(length * 10.0 - 0.01) / 10.0)
	var font := ThemeDB.fallback_font
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	var spot: Vector2 = at.call(length / 2.0) + Vector2(-size.x / 2.0, 15)
	draw_string_outline(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.7))
	draw_string(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, parts[-1][2])


func _line(a: Vector2, b: Vector2, col: Color, pattern: Vector2) -> void:
	if pattern.y == 0.0:
		draw_line(a, b, col, WIDTH, true)
		return
	var length := a.distance_to(b)
	var d := pattern.y / 2.0
	while d < length:
		draw_line(a.move_toward(b, d), a.move_toward(b, minf(d + pattern.x, length)), col, WIDTH, true)
		d += pattern.x + pattern.y
