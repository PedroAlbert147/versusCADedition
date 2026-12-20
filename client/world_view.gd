class_name WorldView
extends Node2D

## Draws pieces and characters in the top-down 3/4 projection.
## Characters are dictionaries: name, pos (Vector3: x, height, y in metres), facing (radians), fov (degrees), color.

const SCALE := 32.0
const K := 0.7
const CUTOFF := 2.5
const COLORS := {
	"ground": Color(0.22, 0.25, 0.2), "wall": Color(0.6, 0.6, 0.62), "slab": Color(0.45, 0.38, 0.3),
	"stairs": Color(0.55, 0.45, 0.32), "window": Color(0.6, 0.8, 0.95, 0.5), "crate": Color(0.5, 0.35, 0.2),
}

var pieces: Array[Piece] = []
var characters: Array[Dictionary] = []
var focus := 0


static func project(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z - p.y * K) * SCALE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if characters.is_empty():
		return
	var f := characters[focus]
	var limit: float = f.pos.y + CUTOFF
	var items := []
	for p in pieces:
		if p.base < limit:
			var front := -INF
			for v in _footprint(p):
				front = maxf(front, v.y)
			items.append([p.base, front, p])
	for ch in characters:
		if ch.pos.y < limit:
			items.append([ch.pos.y, ch.pos.z, ch])
	items.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var focus_point := project(f.pos + Vector3(0, 1.0, 0))
	for it in items:
		if it[2] is Piece:
			_draw_piece(it[2], focus_point)
		else:
			_draw_character(it[2])
	for ch in characters:
		_draw_plans(ch)
	_draw_cone(f)


func _draw_plans(ch: Dictionary) -> void:
	var col: Color = ch.color
	col.a = 0.8
	for plan: PackedVector3Array in ch.get("plans", []):
		if plan.size() > 1:
			var line := PackedVector2Array()
			for p in plan:
				line.append(project(p))
			draw_polyline(line, col, 2.0)
		if not plan.is_empty():
			draw_arc(project(plan[-1]), 0.3 * SCALE, 0, TAU, 20, col, 2.0)


func _footprint(p: Piece) -> PackedVector2Array:
	var h := p.size / 2
	var out := PackedVector2Array()
	for l in [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]:
		out.append(p.metres() + l.rotated(p.rotation))
	return out


func _draw_piece(p: Piece, focus_point: Vector2) -> void:
	var fp := _footprint(p)
	var ramp: bool = WorldBuilder.piece_types()[p.type].get("shape") == "ramp"
	var tops := [p.base if ramp else p.top, p.top, p.top, p.base if ramp else p.top]
	var col: Color = COLORS.get(p.type, Color.GRAY)
	var center := p.metres()
	for i in 4:
		var j := (i + 1) % 4
		var a := fp[i]
		var b := fp[j]
		var n := Vector2(a.y - b.y, b.x - a.x)
		if n.dot((a + b) / 2 - center) < 0:
			n = -n
		if n.y <= 0.01:
			continue
		var side := _poly([Vector3(a.x, p.base, a.y), Vector3(b.x, p.base, b.y), Vector3(b.x, tops[j], b.y), Vector3(a.x, tops[i], a.y)])
		if side.size() < 3:
			continue
		var shade := col.darkened(0.35)
		if Geometry2D.is_point_in_polygon(focus_point, side):
			shade.a = 0.3
		draw_colored_polygon(side, shade)
	var top := _poly([0, 1, 2, 3].map(func(i): return Vector3(fp[i].x, tops[i], fp[i].y)))
	draw_colored_polygon(top, col)
	draw_polyline(top + PackedVector2Array([top[0]]), col.darkened(0.5), 1.0)


func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		var s := project(p)
		if out.is_empty() or not out[-1].is_equal_approx(s):
			out.append(s)
	if out.size() > 1 and out[0].is_equal_approx(out[-1]):
		out.remove_at(out.size() - 1)
	return out


func _draw_character(ch: Dictionary) -> void:
	var feet := project(ch.pos)
	var head := project(ch.pos + Vector3(0, 1.7, 0))
	draw_circle(feet, 0.3 * SCALE, Color(0, 0, 0, 0.35))
	draw_line(feet, head, Color(0.55, 0.55, 0.55), 0.45 * SCALE)
	draw_circle(head, 0.16 * SCALE, Color(0.68, 0.68, 0.68))
	var dir := Vector2.from_angle(ch.facing)
	draw_line(feet, project(ch.pos + Vector3(dir.x, 0, dir.y) * 0.8), ch.color, 3.0)
	draw_string(ThemeDB.fallback_font, head + Vector2(-50, -12), ch.name, HORIZONTAL_ALIGNMENT_CENTER, 100, 14, ch.color)


func _draw_cone(ch: Dictionary) -> void:
	var half := deg_to_rad(ch.fov) / 2
	var pts := PackedVector2Array([project(ch.pos)])
	for i in 17:
		var a: float = ch.facing - half + 2 * half * i / 16.0
		pts.append(project(ch.pos + Vector3(cos(a), 0, sin(a)) * 6.0))
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 0.9, 0.4, 0.8), 1.5)
