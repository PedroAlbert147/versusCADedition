class_name WorldView
extends Node2D

## Draws pieces and characters in the top-down 3/4 projection.
## Characters are dictionaries: name, pos (Vector3: x, height, y in metres), facing (radians), fov (degrees), color.

const SCALE := 32.0
const K := 0.7
const CUTOFF := 2.5
## The most see-through circles at once, as in the shader.
const MAX_HOLES := 16
## Radii in metres, and the seconds a circle takes to open or close.
const PERSON_HOLE := 1.3
const MOUSE_HOLE := 1.0
const HOLE_TIME := 0.15
const BLOOD := Color(0.45, 0.05, 0.05)
## Out of view, where the darkness drawn over it would hide the normal colour.
const BLOOD_REMEMBERED := Color(0.95, 0.12, 0.12)
const COLORS := {
	"ground": Color(0.22, 0.25, 0.2), "wall": Color(0.6, 0.6, 0.62), "slab": Color(0.45, 0.38, 0.3),
	"stairs": Color(0.55, 0.45, 0.32), "window": Color(0.6, 0.8, 0.95, 0.5), "crate": Color(0.5, 0.35, 0.2),
	"door": Color(0.62, 0.42, 0.24),
}

var pieces: Array[Piece] = []
var objects := {}
var characters: Array[Dictionary] = []
var focus := 0
var space: PhysicsDirectSpaceState3D
## Names of the objects to label: those the player has seen.
var known := {}
var draft := {}
var preview: Variant = null
var ghosts: Array[Dictionary] = []
var show_collision := false
var nav_polys: Array[PackedVector3Array] = []
## Drops of blood found on the floor.
var blood: Array[Vector3] = []
var _holes := {}
var _shader := ShaderMaterial.new()


static func project(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z - p.y * K) * SCALE


func _ready() -> void:
	_shader.shader = preload("res://client/see_through.gdshader")
	material = _shader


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
			var fp := _footprint(p)
			for v in fp:
				front = maxf(front, v.y)
			items.append([p.base, front, p, fp, _faces(p, fp)])
	for drop in blood:
		if drop.y < limit:
			items.append([drop.y + 0.01, drop.z, drop])
	for ch in characters:
		if ch.pos.y < limit and (ch.id == f.id or f.seen.has(ch.id)):
			items.append([ch.pos.y, ch.pos.z, ch])
	items.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	_update_holes(items)
	var outline := Perception.cone_outline(space, f.pos, f.facing, f.fov, int(f.fov)) if space else PackedVector3Array()
	var lit := _cone(f, outline)
	for it in items:
		if it[2] is Piece:
			_draw_piece(it[2], it[3], it[4])
		elif it[2] is Vector3:
			var at := project(it[2])
			var seen := lit.is_empty() or Geometry2D.is_point_in_polygon(at, lit)
			draw_circle(at, 2.5, BLOOD if seen else BLOOD_REMEMBERED)
		else:
			_draw_character(it[2])
	_draw_darkness(f, outline)
	_draw_plans(f)
	_draw_draft()
	_draw_looks(f)
	_draw_cone(f, outline)
	if show_collision:
		_draw_collision(limit)
	for g in ghosts:
		_draw_ghost(g)
	_draw_names(limit)
	_draw_tags(f)


## What players call each object they have seen, over it.
func _draw_names(limit: float) -> void:
	for object_name in known:
		var obj: WorldObject = objects[object_name]
		if obj.base >= limit:
			continue
		var at := project(Vector3(obj.centre.x, minf(obj.top, obj.base + 1.0), obj.centre.y)) + Vector2(-40, -4)
		draw_string_outline(Terminal.font(), at, obj.handle.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 80, 10, 4, Color(0, 0, 0, 0.8))
		draw_string(Terminal.font(), at, obj.handle.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 80, 10, Color(0.85, 0.95, 0.85))


## When each queued, then drafted, step ends, at each walk's end, look's point and action's object.
func _draw_tags(ch: Dictionary) -> void:
	for step in ch.get("steps", []):
		if step.at != null:
			Durations.draw_tag(self, project(step.at), step.ends, false, false, step.get("chance", -1.0))
	for tag in draft.get("tags", []):
		Durations.draw_tag(self, project(tag[0]), tag[1], true, tag[2], tag[3])


## A character the followed one can't see (dev "show everyone"): an outline and its route.
func _draw_ghost(ch: Dictionary) -> void:
	var col: Color = ch.color
	var feet := project(ch.pos)
	var head := project(ch.pos + Vector3(0, 1.7, 0))
	draw_arc(feet, 0.3 * SCALE, 0, TAU, 20, Color(col, 0.7), 1.5)
	draw_dashed_line(feet, head, Color(col, 0.7), 2.0, 4.0)
	draw_arc(head, 0.16 * SCALE, 0, TAU, 12, Color(col, 0.7), 1.5)
	var dir := Vector2.from_angle(ch.facing)
	draw_line(feet, project(ch.pos + Vector3(dir.x, 0, dir.y) * 0.8), Color(col, 0.7), 2.0)
	draw_string(ThemeDB.fallback_font, head + Vector2(-50, -12), "%s (unseen)" % ch.name, HORIZONTAL_ALIGNMENT_CENTER, 100, 12, Color(col, 0.8))
	for plan: PackedVector3Array in ch.get("plans", []):
		var line := PackedVector2Array([feet])
		for p in plan:
			line.append(project(p))
		for i in range(1, line.size()):
			draw_dashed_line(line[i - 1], line[i], Color(col, 0.5), 1.5, 5.0)


## Collision boxes (magenta: block movement and sight; cyan: movement only) and the navmesh (white).
func _draw_collision(limit: float) -> void:
	for p in pieces:
		if p.base >= limit:
			continue
		var t: Dictionary = WorldBuilder.piece_types()[p.type]
		var col := Color(1, 0.3, 1, 0.9) if t.blocks_sight else Color(0.3, 1, 1, 0.9)
		var fp := _footprint(p)
		var ramp: bool = t.get("shape") == "ramp"
		var tops := [p.base if ramp else p.top, p.top, p.top, p.base if ramp else p.top]
		for i in 4:
			var j := (i + 1) % 4
			var a := fp[i]
			var b := fp[j]
			draw_line(project(Vector3(a.x, p.base, a.y)), project(Vector3(b.x, p.base, b.y)), col, 1.0)
			draw_line(project(Vector3(a.x, tops[i], a.y)), project(Vector3(b.x, tops[j], b.y)), col, 1.0)
			draw_line(project(Vector3(a.x, p.base, a.y)), project(Vector3(a.x, tops[i], a.y)), col, 1.0)
	for poly in nav_polys:
		if poly[0].y >= limit:
			continue
		var line := PackedVector2Array()
		for v in poly:
			line.append(project(v))
		line.append(line[0])
		draw_polyline(line, Color(1, 1, 1, 0.35), 1.0)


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
		_dashed_look(draft.get("end", from), preview, Color(1, 1, 1, 0.3))


## Steps sketched but not confirmed: faded white routes and looks; a conditional's branches dashed.
func _draw_draft() -> void:
	var col := Color(1, 1, 1, 0.45)
	for plan: PackedVector3Array in draft.get("plans", []):
		if plan.size() > 1:
			var line := PackedVector2Array()
			for p in plan:
				line.append(project(p))
			draw_polyline(line, col, 2.0)
		if not plan.is_empty():
			draw_arc(project(plan[-1]), 0.3 * SCALE, 0, TAU, 20, col, 2.0)
	for plan: PackedVector3Array in draft.get("branch_plans", []):
		for i in range(1, plan.size()):
			draw_dashed_line(project(plan[i - 1]), project(plan[i]), col, 1.5, 5.0)
		if not plan.is_empty():
			draw_arc(project(plan[-1]), 0.2 * SCALE, 0, TAU, 16, col, 1.5)
	for pair in draft.get("looks", []):
		_dashed_look(pair[0], pair[1], Color(1, 0.9, 0.4, 0.4))


func _dashed_look(from: Vector3, to: Vector3, col: Color) -> void:
	var a := project(from)
	# A look in a direction has a far point: only the way matters.
	var b := project(to if from.distance_to(to) < 100.0 else from + (to - from).normalized() * 2.0)
	draw_dashed_line(a, b, col, 1.5, 6.0)
	draw_circle(b, 4.0, col)


func _footprint(p: Piece) -> PackedVector2Array:
	var h := p.size / 2
	var out := PackedVector2Array()
	for l in [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]:
		out.append(p.metres() + l.rotated(p.rotation))
	return out


## A piece's visible faces: [polygon, colour, whether it is the top].
func _faces(p: Piece, fp: PackedVector2Array) -> Array:
	var ramp: bool = WorldBuilder.piece_types()[p.type].get("shape") == "ramp"
	var tops := [p.base if ramp else p.top, p.top, p.top, p.base if ramp else p.top]
	var col: Color = COLORS.get(p.type, Color.GRAY)
	var center := p.metres()
	var out := []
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
		if side.size() >= 3:
			out.append([side, col.darkened(0.35), false])
	out.append([_poly([0, 1, 2, 3].map(func(i): return Vector3(fp[i].x, tops[i], fp[i].y))), col, true])
	return out


func _draw_piece(p: Piece, fp: PackedVector2Array, faces: Array) -> void:
	var obj: WorldObject = objects.get(p.name)
	if obj and obj.state.get("open", false):
		_draw_open(p, fp)
		return
	var bits := 0
	var circles := []
	var keys := _holes.keys()
	for i in mini(keys.size(), MAX_HOLES):
		var hole: Dictionary = _holes[keys[i]]
		if hole.size > 0.0 and _in_front(p, fp, hole):
			bits |= 1 << i
			circles.append(hole)
	for f in faces:
		var uvs := PackedVector2Array()
		uvs.resize(f[0].size())
		uvs.fill(Vector2(10 + bits, 0))
		draw_colored_polygon(f[0], f[1], uvs)
		if not f[2]:
			continue
		var edges := [f[0] + PackedVector2Array([f[0][0]])]
		for hole in circles:
			var left := []
			for e in edges:
				left.append_array(Geometry2D.clip_polyline_with_polygon(e, _circle(hole)))
			edges = left
		for e in edges:
			draw_polyline(e, f[1].darkened(0.5), 1.0)


static func _circle(hole: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 24:
		out.append(hole.at + Vector2.from_angle(TAU * i / 24) * hole.radius * hole.size * SCALE)
	return out


static func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Whether a piece is drawn over a hole's spot because it stands nearer the viewer, or above it.
func _in_front(p: Piece, fp: PackedVector2Array, hole: Dictionary) -> bool:
	if p.type == "ground" or hole.mouse and not WorldBuilder.piece_types()[p.type].get("upright", false):
		return false
	var back := INF
	for v in fp:
		back = minf(back, v.y)
	return back >= hole.pos.z or p.base > hole.pos.y + 0.5


func _covers(item: Array, hole: Dictionary) -> bool:
	var p: Piece = item[2]
	if not _in_front(p, item[3], hole) or objects.has(p.name) and objects[p.name].state.get("open", false):
		return false
	var body := _corners(hole.body)
	return item[4].any(func(face): return not Geometry2D.intersect_polygons(face[0], body).is_empty())


## See-through circles in what covers a person in view, or floor the mouse points at. They open and
## close smoothly.
func _update_holes(items: Array) -> void:
	var f := characters[focus]
	var wanted := {}
	for ch in characters:
		if ch.id == f.id or f.seen.has(ch.id):
			var feet := project(ch.pos)
			wanted[ch.id] = { pos = ch.pos, at = project(ch.pos + Vector3(0, 0.85, 0)), radius = PERSON_HOLE, mouse = false,
				body = Rect2(feet - Vector2(0.23, 1.35) * SCALE, Vector2(0.46, 1.35) * SCALE) }
	if preview != null:
		var spot := project(preview)
		wanted["mouse"] = { pos = preview, at = spot, radius = MOUSE_HOLE, mouse = true, body = Rect2(spot, Vector2.ZERO).grow(1.0) }
	var step := get_process_delta_time() / HOLE_TIME
	for key in _holes.keys():
		if not wanted.has(key):
			_holes[key].size = move_toward(_holes[key].size, 0.0, step)
			if _holes[key].size <= 0.0:
				_holes.erase(key)
	for key in wanted:
		var hole: Dictionary = wanted[key]
		var covered := items.any(func(it): return it[2] is Piece and _covers(it, hole))
		hole.size = move_toward(_holes[key].size if _holes.has(key) else 0.0, 1.0 if covered else 0.0, step)
		_holes[key] = hole
	var circles := PackedVector3Array()
	for hole in _holes.values().slice(0, MAX_HOLES):
		circles.append(Vector3(hole.at.x, hole.at.y, hole.radius * hole.size * SCALE))
	circles.resize(MAX_HOLES)
	_shader.set_shader_parameter("holes", circles)


## An open door, as last known: a faint outline on the floor where it stood.
func _draw_open(p: Piece, fp: PackedVector2Array) -> void:
	var line := PackedVector2Array()
	for v in fp:
		line.append(project(Vector3(v.x, p.base, v.y)))
	line.append(line[0])
	draw_polyline(line, Color(COLORS.get(p.type, Color.GRAY), 0.7), 1.5)


func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		var s := project(p)
		if out.is_empty() or not out[-1].is_equal_approx(s):
			out.append(s)
	if out.size() > 1 and out[0].is_equal_approx(out[-1]):
		out.remove_at(out.size() - 1)
	return out


## A point of a character's body: metres right of its middle, up from the feet and forward. Someone
## down lies face up, head the way they faced.
static func body_point(ch: Dictionary, right: float, up: float, forward := 0.0) -> Vector3:
	var ahead := Vector3(cos(ch.facing), 0, sin(ch.facing))
	var across := Vector3(-ahead.z, 0, ahead.x)
	if ch.get("down", false):
		return ch.pos + ahead * (up - 0.85) + across * right + Vector3(0, 0.15 + maxf(forward, 0.0), 0)
	return ch.pos + across * right + ahead * forward + Vector3(0, up, 0)


## Wounds where they landed, on the side of the body that faces the viewer: red cuts, wider the more
## they bleed, purple bruises, white bandages.
func _draw_marks(ch: Dictionary) -> void:
	for m in ch.get("marks", []):
		var hidden: bool = m.back if ch.down else sin(ch.facing) * (-1.0 if m.back else 1.0) < -0.3
		if hidden:
			continue
		var at := project(body_point(ch, m.x, m.h, -0.1 if m.back else 0.1))
		var col := Color(0.45, 0.2, 0.5) if m.kind == "blunt" else Color(0.75, 0.05, 0.05)
		draw_line(at - Vector2(3, 1.5), at + Vector2(3, -1.5), col, 2.0)
		if m.bandaged:
			draw_rect(Rect2(at - Vector2(4, 2.5), Vector2(8, 5)), Color(0.95, 0.95, 0.9))
		elif m.bleeds > 0:
			draw_line(at, at + Vector2(0, 3 + 4 * m.bleeds), Color(0.7, 0.03, 0.03), m.bleeds)


func _draw_character(ch: Dictionary) -> void:
	var feet := project(body_point(ch, 0.0, 0.0))
	var head := project(body_point(ch, 0.0, 1.7))
	if not ch.get("down", false):
		draw_circle(feet, 0.3 * SCALE, Color(0, 0, 0, 0.35))
	draw_line(feet, head, Color(0.55, 0.55, 0.55), 0.45 * SCALE)
	draw_circle(head, 0.16 * SCALE, Color(0.68, 0.68, 0.68))
	_draw_marks(ch)
	var dir := Vector2.from_angle(ch.facing)
	if not ch.get("down", false):
		draw_line(feet, project(ch.pos + Vector3(dir.x, 0, dir.y) * 0.8), ch.color, 1.5)
	if ch.get("holding", ""):
		var hand := project(body_point(ch, 0.25, 0.9, 0.2))
		draw_line(hand, hand + Vector2(5, -6), Color(0.9, 0.95, 1.0), 2.5)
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


## What the character sees, as an area on the screen; empty when there is no outline.
func _cone(ch: Dictionary, outline: PackedVector3Array) -> PackedVector2Array:
	if outline.is_empty():
		return PackedVector2Array()
	var pts := PackedVector2Array([project(ch.pos)])
	for p in outline:
		pts.append(project(Vector3(p.x, ch.pos.y, p.z)))
	return pts


func _draw_cone(ch: Dictionary, outline: PackedVector3Array) -> void:
	var pts := _cone(ch, outline)
	if pts.is_empty():
		return
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 0.9, 0.4, 0.8), 1.5)
