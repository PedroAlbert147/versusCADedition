class_name ReachLine
extends Node2D

## The distance to one person, as a line in segments measured from the player's side: where an attack
## lands, where it can be ordered but only lands if the gap closes, and where it isn't offered.
## Shown only near reach. The segments differ in thickness and brightness too, not only in colour.

## How close (metres) someone has to be for the line to show, enough to plan the approach.
const SHOW := 3.0
const LANDS := Color("ffb43a")
const ORDERS := Color("3d8fd6")
const FAR := Color(0.75, 0.75, 0.75, 0.6)
const LIFT := Vector3(0, 0.05, 0)

## Both ends in the world, or null for no line.
var from: Variant = null
var to: Variant = null


static func gap(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## The segments for a gap: [start, end, colour, width].
static func segments(length: float) -> Array:
	var out := []
	var start := 0.0
	for s in [[Actions.hit_range("unarmed"), LANDS, 5.0], [Actions.order_range("unarmed"), ORDERS, 3.0], [INF, FAR, 1.5]]:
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
	var at := func(d: float) -> Vector2: return WorldView.project(from.lerp(to, d / length) + LIFT)
	var parts := segments(length)
	for s in parts:
		draw_line(at.call(s[0]), at.call(s[1]), Color(0, 0, 0, 0.6), s[3] + 2.0)
		draw_line(at.call(s[0]), at.call(s[1]), s[2], s[3])
	var across: Vector2 = (at.call(length) - at.call(0.0)).orthogonal().normalized() * 5.0
	for s in parts.slice(0, -1):
		draw_line(at.call(s[1]) - across, at.call(s[1]) + across, Color.WHITE, 1.5)
	# Rounded up, so the number never says an attack lands when it doesn't.
	var text := "%.1f m" % (ceilf(length * 10.0 - 0.01) / 10.0)
	var font := ThemeDB.fallback_font
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12) + Vector2(8, 4)
	var rect := Rect2(at.call(length / 2.0) + Vector2(-size.x / 2.0, 8), size)
	draw_rect(rect, Color(0.06, 0.06, 0.07, 0.85))
	draw_string(font, rect.position + Vector2(4, size.y - 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, parts[-1][2].lightened(0.3))
