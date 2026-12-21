class_name Timeline
extends Control

## Every queued order of each character as blocks along the clock, one lane per track.
## Block width is the estimated duration; its colour, like the tags, shows when it finishes; outlined blocks are the
## player's own draft, not yet confirmed. Rows: {name, color, steps, draft, idle}. Characters that
## are only waiting share one line instead of rows.

const LANE := 18
const NAME_W := 130
const GAP := 8

var rows: Array = []
var waiting := ""


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if rows.is_empty() and waiting == "":
		return
	var view := get_viewport_rect().size
	size = Vector2(view.x - 16, 26 + rows.size() * (2 * LANE + GAP) + (LANE if waiting != "" else 0))
	position = Vector2(8, view.y - size.y - 44)
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.78))
	var span := 20.0
	for r in rows:
		for st in r.steps + r.draft:
			span = maxf(span, st.ends)
	span = ceilf(span / 10.0) * 10.0
	var px := (size.x - NAME_W - 10) / span
	var step := 5.0 if span <= 40 else (10.0 if span <= 120 else 30.0)
	var t := 0.0
	while t <= span:
		var x := NAME_W + t * px
		draw_line(Vector2(x, 18), Vector2(x, size.y - 4), Color(1, 1, 1, 0.12))
		draw_string(font, Vector2(x - 20, 13), "+%d s" % t, HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(1, 1, 1, 0.6))
		t += step
	var y := 22.0
	for r in rows:
		draw_string(font, Vector2(6, y + LANE - 4), r.name, HORIZONTAL_ALIGNMENT_LEFT, NAME_W - 38, 13, r.color.lightened(0.3))
		for track in ["move", "act"]:
			draw_string(font, Vector2(NAME_W - 34, y + LANE - 5), track, HORIZONTAL_ALIGNMENT_LEFT, 32, 10, Color(1, 1, 1, 0.5))
			var empty := true
			for st in r.steps:
				if st.track == track:
					_block(y, st, px, false)
					empty = false
			for st in r.draft:
				if st.track == track:
					_block(y, st, px, true)
					empty = false
			if empty and track == "move" and r.idle != "":
				draw_string(font, Vector2(NAME_W + 4, y + LANE - 5), r.idle, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.7))
			y += LANE
		y += GAP
	if waiting != "":
		draw_string(font, Vector2(6, y + LANE - 6), "Waiting: " + waiting, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, 11, Color(1, 1, 1, 0.6))


## A block from when the step starts to when it ends; a step waiting for another leaves a gap.
func _block(y: float, st: Dictionary, px: float, draft: bool) -> void:
	var ends: float = st.ends
	var w: float = maxf(st.seconds * px, 3.0)
	var x: float = NAME_W + (ends - st.seconds) * px
	var rect := Rect2(x + 1, y + 1, w - 2, LANE - 2)
	var col := Durations.color(ends)
	if draft:
		draw_rect(rect, Color(col, 0.25))
		draw_rect(rect, col, false, 1.5)
	else:
		draw_rect(rect, col)
		draw_rect(rect, Durations.border(ends), false, 1.5)
	var label := "%s %s" % [String(st.text).get_slice(" ", 0), Durations.text(st.seconds)]
	var font := ThemeDB.fallback_font
	if font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x < w - 6:
		draw_string(font, rect.position + Vector2(3, LANE - 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color.WHITE if draft else Durations.ink(col))
