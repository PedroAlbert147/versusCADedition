extends Node2D

## Every duration palette side by side: tags from 0.2 s to 12 s on a dark background.

const SECONDS := [0.2, 0.3, 0.5, 0.7, 1.0, 1.5, 2.0, 3.0, 4.5, 6.0, 9.0, 12.0]


func _ready() -> void:
	scale = Vector2(2, 2)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1200, 700), Color(0.12, 0.13, 0.12))
	var y := 22.0
	for palette in Durations.PALETTES:
		Durations.palette = palette
		draw_string(ThemeDB.fallback_font, Vector2(8, y + 26), palette, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		for i in SECONDS.size():
			Durations.draw_tag(self, Vector2(100 + i * 46, y + 22), SECONDS[i])
		y += 52
