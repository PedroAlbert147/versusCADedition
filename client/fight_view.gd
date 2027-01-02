class_name FightView
extends Node2D

## Fight feedback, drawn over the world from fight events instead of floating text.
## An attack's wind-up: a line from the attacker and a ring around the target that closes on the
## moment of impact. A guard: an arc in front of the defender, solid while up. Results burst at the
## target (hit: orange, blocked: cyan, miss: grey) and go to the fight feed.

const RING_START := 1.2
const RING_END := 0.3
const BURST_LIFE := 1.0
## Result labels sit this far (pixels) out from the target, away from the attacker, so two
## fighters' labels don't overlap.
const PUSH := 30.0
const FEED_LINES := 6
const HIT := Color(1.0, 0.56, 0.18)
const GUARD := Color(0.35, 0.85, 1.0)
const MISS := Color(0.7, 0.7, 0.7)

signal own_hit

var world: WorldView
var feed: RichTextLabel
var clock := 0.0
var me := -1
var swings := []
var guards := []
var bursts := []
var stuns := []
var lines: Array[String] = []


## Takes a fight event; returns false for anything else, which then gets plain floating text.
func add(e: Dictionary, roster: Dictionary) -> bool:
	match e.kind:
		"acts":
			match Actions.all().get(e.action, {}).get("kind"):
				"attack":
					swings.append({ attacker = e.actor, target = e.target, action = e.action,
						start = e.t, lands = e.lands, ends = e.ends })
				"defence":
					guards.append({ id = e.actor, start = e.t, up = e.lands, ends = e.ends })
				_:
					return false
			return true
		"attack":
			swings = swings.filter(func(s): return not (s.attacker == e.actor and s.target == e.target))
			var kind: String = e.result
			var text := ""
			var sub := ""
			match kind:
				"hit":
					text = "CUT" if e.harm == "cut" else "HIT"
					sub = e.part
					if e.has("defence"):
						kind = "broken"
						sub = "guard broken %d vs %d · %s" % [e.defence, e.attack, e.part]
					if e.has("stun"):
						stuns = stuns.filter(func(s): return s.id != e.target)
						stuns.append({ id = e.target, start = e.t, until = e.t + e.stun })
						swings = swings.filter(func(s): return s.attacker != e.target)
						guards = guards.filter(func(g): return g.id != e.target)
					if e.target == me:
						own_hit.emit()
				"blocked":
					text = "BLOCKED"
					sub = "%d vs %d" % [e.defence, e.attack] + (" · %s cut" % e.cut if e.has("cut") else "")
					guards = guards.filter(func(g): return g.id != e.target)
				"missed":
					text = "MISS"
				_:
					text = "OUT OF REACH"
			bursts.append({ id = e.target, from = e.actor, pos = e.pos, kind = kind, text = text, sub = sub, born = _now() })
			_log(e, roster)
			return true
		"interrupted":
			if e.why != "hit":
				return false
			bursts.append({ id = e.actor, from = -1, pos = e.pos, kind = "stagger", text = "!", sub = "", born = _now() })
			return true
	return false


func _log(e: Dictionary, roster: Dictionary) -> void:
	var col := { hit = HIT, blocked = GUARD }.get(e.result, MISS) as Color
	var result: String = { hit = ("GUARD BROKEN, " if e.has("defence") else "") + "HIT " + e.get("part", ""),
		blocked = "BLOCKED" + (", %s cut" % e.cut if e.has("cut") else ""), missed = "MISS", }.get(e.result, "OUT OF REACH")
	var rolls := "%d vs %d" % [e.defence, e.attack] if e.has("defence") else ("%d" % e.attack if e.has("attack") else "")
	lines.push_front("[color=#888]%.1f[/color]  %s [color=#aaa]%s[/color] %s  [color=#%s]%s[/color]  [color=#888]%s[/color]" % [
		e.t, _name(e.actor, roster), e.action, _name(e.target, roster), col.to_html(false), result, rolls])
	lines.resize(mini(lines.size(), FEED_LINES))
	if feed:
		feed.text = "\n".join(lines)


func _name(id: int, roster: Dictionary) -> String:
	if not roster.has(id):
		return "someone"
	var c: Color = roster[id].color
	return "[color=#%s]%s[/color]" % [c.lightened(0.3).to_html(false), roster[id].name]


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(_delta: float) -> void:
	swings = swings.filter(func(s): return clock < s.lands + 0.3)
	guards = guards.filter(func(g): return clock < g.ends)
	bursts = bursts.filter(func(b): return _now() - b.born < BURST_LIFE)
	stuns = stuns.filter(func(s): return clock < s.until)
	queue_redraw()


func _char(id: int) -> Variant:
	for c in world.characters:
		if c.id == id:
			return c
	return null


func _at(id: int, fallback: Vector3, height: float) -> Vector2:
	var c: Variant = _char(id)
	return WorldView.project((c.pos if c else fallback) + Vector3(0, height, 0))


func _draw() -> void:
	if world == null or world.characters.is_empty():
		return
	for g in guards:
		_draw_guard(g)
	for s in swings:
		_draw_swing(s)
	for s in stuns:
		_draw_stun(s)
	for b in bursts:
		_draw_burst(b)


## Hitstun: three stars circling over the head and a ring that drains as the stun runs out.
func _draw_stun(s: Dictionary) -> void:
	var c: Variant = _char(s.id)
	if c == null:
		return
	var head := WorldView.project(c.pos + Vector3(0, 2.0, 0))
	var left := clampf((s.until - clock) / maxf(s.until - s.start, 0.01), 0.0, 1.0)
	draw_arc(head, 11, -PI / 2, -PI / 2 + TAU * left, 32, Color(1, 0.85, 0.3, 0.9), 3.0)
	var spin := _now() * 5.0
	for i in 3:
		var p := head + Vector2.from_angle(spin + TAU * i / 3.0) * Vector2(18, 6)
		draw_circle(p, 2.5, Color(1, 0.9, 0.4))
	_label(head + Vector2(0, -16), "STUNNED %.1f" % maxf(s.until - clock, 0.0), 11, Color(1, 0.9, 0.4))


## Wind-up: the ring closes from RING_START to RING_END metres as impact nears.
func _draw_swing(s: Dictionary) -> void:
	var a: Variant = _char(s.attacker)
	var t: Variant = _char(s.target)
	if a == null or t == null:
		return
	var col: Color = a.color.lightened(0.25)
	var p := clampf((clock - s.start) / maxf(s.lands - s.start, 0.01), 0.0, 1.0)
	var from := WorldView.project(a.pos + Vector3(0, 1.2, 0))
	var to := WorldView.project(t.pos + Vector3(0, 1.0, 0))
	draw_line(from, from.lerp(to, p), Color(col, 0.9), 3.0)
	draw_circle(to, RING_END * WorldView.SCALE, Color(col, 0.15))
	draw_arc(to, RING_END * WorldView.SCALE, 0, TAU, 24, Color(1, 1, 1, 0.6), 1.0)
	var r := lerpf(RING_START, RING_END, p) * WorldView.SCALE
	draw_arc(to, r, 0, TAU, 40, Color(col, 0.4 + 0.6 * p), 2.0 + 2.0 * p)
	var left := maxf(s.lands - clock, 0.0)
	draw_string(ThemeDB.fallback_font, to + Vector2(r + 4, 4), "%s %.1f" % [s.action, left],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col, 0.9))


## Guard: a 120 degree arc in front of the defender, dashed while rising, solid while up.
func _draw_guard(g: Dictionary) -> void:
	var c: Variant = _char(g.id)
	if c == null:
		return
	var up: bool = clock >= g.up
	var pts := PackedVector2Array()
	for i in 13:
		var ang: float = c.facing - PI / 3 + (2 * PI / 3) * i / 12.0
		pts.append(WorldView.project(c.pos + Vector3(cos(ang) * 0.6, 1.0, sin(ang) * 0.6)))
	if up:
		draw_polyline(pts, Color(GUARD, 0.25), 9.0)
		draw_polyline(pts, GUARD, 3.5)
	else:
		for i in range(0, pts.size() - 1, 2):
			draw_line(pts[i], pts[i + 1], Color(GUARD, 0.6), 2.0)


func _draw_burst(b: Dictionary) -> void:
	var age: float = _now() - b.born
	var k: float = age / BURST_LIFE
	var fade: float = 1.0 - k * k
	var font := ThemeDB.fallback_font
	var centre := _at(b.id, b.pos, 1.0)
	var rise := Vector2(0, -28.0 * k)
	var away := Vector2.ZERO
	if b.from >= 0 and _char(b.from) != null:
		away = (centre - _at(b.from, b.pos, 1.0)).normalized() * PUSH
	var text_at := centre + away
	match b.kind:
		"hit", "broken":
			if b.kind == "broken":
				draw_arc(centre, (0.6 + 0.4 * k) * WorldView.SCALE, -PI * 0.8, -PI * 0.2, 12, Color(GUARD, fade * 0.8), 3.0)
				draw_arc(centre, (0.6 + 0.4 * k) * WorldView.SCALE, PI * 0.2, PI * 0.8, 12, Color(GUARD, fade * 0.8), 3.0)
			var r := lerpf(0.25, 0.7, minf(age / 0.25, 1.0)) * WorldView.SCALE
			var star := PackedVector2Array()
			for i in 20:
				var ang := TAU * i / 20.0 + 0.3
				star.append(centre + Vector2.from_angle(ang) * (r if i % 2 == 0 else r * 0.45))
			if age < 0.35:
				draw_colored_polygon(star, Color(HIT, 0.85 * (1.0 - age / 0.35)))
				draw_circle(centre, r * 0.3, Color(1, 1, 1, 1.0 - age / 0.35))
			_label(text_at + Vector2(0, -34) + rise, b.text, 26, Color(HIT, fade))
			_label(text_at + Vector2(0, -14) + rise, b.sub, 12, Color(1, 0.85, 0.7, fade))
		"blocked":
			draw_arc(centre, (0.55 + 0.3 * k) * WorldView.SCALE, 0, TAU, 32, Color(GUARD, fade), 3.0)
			_label(text_at + Vector2(0, -34) + rise, b.text, 18, Color(GUARD, fade))
			_label(text_at + Vector2(0, -18) + rise, b.sub, 12, Color(0.8, 0.95, 1, fade))
		"stagger":
			_label(_at(b.id, b.pos, 2.0) + Vector2(18, -4) + rise * 0.3, b.text, 24, Color(1, 0.9, 0.3, fade))
		_:
			_label(text_at + Vector2(0, -30) + rise, b.text, 16, Color(MISS, fade))


func _label(at: Vector2, text: String, size: int, col: Color) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := at - Vector2(w / 2, 0)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, col.a * 0.8))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
