@tool
class_name Piece
extends Node2D

## Editor display scale only; the art scale is not decided.
const PX := 16.0

@export var type := "wall":
	set(v):
		type = v
		queue_redraw()
@export var size := Vector2(1, 0.2):
	set(v):
		size = v
		queue_redraw()
@export var base := 0.0:
	set(v):
		base = v
		queue_redraw()
@export var top := 3.0:
	set(v):
		top = v
		queue_redraw()


func metres() -> Vector2:
	return position / PX


func _draw() -> void:
	var rect := Rect2(-size * PX / 2, size * PX)
	var shade := clampf(0.3 + base / 8.0, 0.3, 1.0)
	draw_rect(rect, Color(shade, shade, shade, 0.35))
	draw_rect(rect, Color(shade, shade, shade), false, 1.0)
