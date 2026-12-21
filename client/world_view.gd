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
var space: PhysicsDirectSpaceState3D
var preview: Variant = null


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
		if ch.pos.y < limit and (ch.id == f.id or f.seen.has(ch.id)):
			items.append([ch.pos.y, ch.pos.z, ch])
	items.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var focus_point := project(f.pos + Vector3(0, 1.0, 0))
	for it in items:
		if it[2] is Piece:
			_draw_piece(it[2], focus_point)
		else:
			_draw_character(it[2])
	var outline := Perception.cone_outline(space, f.pos, f.facing, f.fov, int(f.fov)) if space else PackedVector3Array()
	_draw_darkness(f, outline)
	_draw_plans(f)
	_draw_looks(f)
	_draw_cone(f, outline)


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


## Planned looks as dashed lines from where they start, and the mouse preview from the last waypoint.
func _draw_looks(ch: Dictionary) -> void:
	var col := Color(1, 0.9, 0.4, 0.9)
	for pair in ch.get("looks", []):
		_dashed_look(pair[0], pair[1], col)
	if preview != null:
		var from: Vector3 = ch.pos
		for plan: PackedVector3Array in ch.get("plans", []):
			if not plan.is_empty():
				from = plan[-1]
		_dashed_look(from, preview, Color(1, 1, 1, 0.3))


func _dashed_look(from: Vector3, to: Vector3, col: Color) -> void:
	var a := project(from)
	var b := project(Vector3(to.x, from.y, to.z))
	draw_dashed_line(a, b, col, 1.5, 6.0)
	draw_circle(b, 4.0, col)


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


## Darkens everything outside what the character sees at eye level.
func _draw_darkness(ch: Dictionary, outline: PackedVector3Array) -> void:
	if outline.is_empty():
		return
	var dark := Color(0, 0, 0, 0.6)
	var h: float = ch.pos.y
	var far := func(a: float) -> Vector2: return project(ch.pos + Vector3(cos(a), 0, sin(a)) * 200.0)
	var at := func(p: Vector3) -> Vector2: return project(Vector3(p.x, h, p.z))
	var half := deg_to_rad(ch.fov) / 2
	var n := outline.size() - 1
	for i in n:
		var a: float = ch.facing - half + 2 * half * i / n
		var b: float = ch.facing - half + 2 * half * (i + 1) / n
		draw_colored_polygon(PackedVector2Array([at.call(outline[i]), at.call(outline[i + 1]), far.call(b), far.call(a)]), dark)
	var eye := project(ch.pos)
	var rest := TAU - 2 * half
	var steps := ceili(rest / deg_to_rad(10))
	for i in steps:
		var a: float = ch.facing + half + rest * i / steps
		var b: float = ch.facing + half + rest * (i + 1) / steps
		draw_colored_polygon(PackedVector2Array([eye, far.call(a), far.call(b)]), dark)


func _draw_cone(ch: Dictionary, outline: PackedVector3Array) -> void:
	if outline.is_empty():
		return
	var h: float = ch.pos.y
	var pts := PackedVector2Array([project(ch.pos)])
	for p in outline:
		pts.append(project(Vector3(p.x, h, p.z)))
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 0.9, 0.4, 0.8), 1.5)
