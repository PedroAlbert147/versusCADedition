class_name Simulation
extends Node3D

## One clock for the match. Ticks run at 1 in-game second per real second,
## and the clock waits while a character has nothing to do and its decision timer runs.

signal event(e: Dictionary)

const TICK := 0.1
const WALK_SPEED := 1.4
const DECISION_TIME := 3.0
const BODY_RADIUS := 0.3
const NAV_CELL := 0.1
const TURN_SPEED := TAU
const STEP_INTERVAL := 1.0
const FOOTSTEP_LOUDNESS := 45.0
const HEAR_REPEAT := 3.0

var characters: Array[SimCharacter] = []
var time := 0.0
var running := false
var _carry := 0.0


func load_map(map: Node) -> void:
	WorldBuilder.build(map, self)
	var nav_map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, NAV_CELL)
	NavigationServer3D.map_set_cell_height(nav_map, NAV_CELL)
	var nav := NavigationMesh.new()
	nav.cell_size = NAV_CELL
	nav.cell_height = NAV_CELL
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = WorldBuilder.LAYER_MOVEMENT
	nav.agent_radius = BODY_RADIUS
	nav.agent_height = 1.7
	nav.agent_max_climb = 0.2
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, source, self)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	add_child(region)
	var probe := nav.vertices[0]
	while NavigationServer3D.map_get_iteration_id(nav_map) == 0 \
			or not NavigationServer3D.map_get_closest_point_owner(nav_map, probe).is_valid():
		await get_tree().physics_frame


func add_character(char_name: String, pos: Vector3, color: Color) -> SimCharacter:
	var ch := SimCharacter.new()
	ch.id = characters.size()
	ch.name = char_name
	ch.pos = pos
	ch.color = color
	characters.append(ch)
	return ch


func order(ch: SimCharacter, o: Order) -> void:
	ch.tracks[o.track].append(o)


func waiting_for() -> Array[SimCharacter]:
	return characters.filter(func(c): return c.idle())


func _process(delta: float) -> void:
	if not running:
		return
	for ch in waiting_for():
		ch.timer -= delta
		if ch.timer <= 0:
			say(ch, "%s waits (decision timer)" % ch.name)
			order(ch, WaitOrder.new(1.0))
	if not waiting_for().is_empty():
		return
	_carry += delta
	while _carry >= TICK:
		_carry -= TICK
		_tick()


func _tick() -> void:
	time += TICK
	for ch in characters:
		var before := ch.pos
		for track in ["move", "act"]:
			var queue: Array = ch.tracks[track]
			if queue.is_empty():
				continue
			var o: Order = queue[0]
			if not o.started:
				o.started = true
				o.start(self, ch)
			if o.step(self, ch, TICK):
				queue.pop_front()
				if ch.idle():
					ch.timer = DECISION_TIME
		ch.update_facing(TICK)
		if ch.pos != before:
			ch.step_clock += TICK
			if ch.step_clock >= STEP_INTERVAL:
				ch.step_clock -= STEP_INTERVAL
				sound(ch, "footsteps", FOOTSTEP_LOUDNESS)
	_update_sight()


func _update_sight() -> void:
	var space := get_world_3d().direct_space_state
	for a in characters:
		var fov: float = 30.0 * a.stats.perception
		var now: Array[int] = []
		for b in characters:
			if b != a and Perception.can_see(space, a.pos, a.facing, fov, b.pos):
				now.append(b.id)
		for id in now:
			if not a.seen.has(id):
				tell(a, "%s sees %s" % [a.name, characters[id].name], characters[id].pos)
		for id in a.seen:
			if not now.has(id):
				tell(a, "%s loses sight of %s" % [a.name, characters[id].name], characters[id].pos)
		a.seen = now


## A sound made by a character; everyone who hears it and can't see the source is told.
func sound(source: SimCharacter, what: String, loudness: float) -> void:
	var space := get_world_3d().direct_space_state
	for l in characters:
		if l == source or l.seen.has(source.id) or time - l.heard.get(source.id, -INF) < HEAR_REPEAT:
			continue
		var h := Perception.hearing_level(space, source.pos + Vector3(0, 0.1, 0), loudness, l.pos + Vector3(0, Perception.EYE, 0))
		if h.level >= Perception.HEARING_THRESHOLD - 2.0 * (l.stats.perception - 4):
			l.heard[source.id] = time
			tell(l, "%s hears %s%s" % [l.name, what, " (muffled)" if h.muffled else ""], source.pos)


## An event seen by the actor and everyone who sees the actor.
func say(ch: SimCharacter, text: String) -> void:
	var to := [ch.id]
	for c in characters:
		if c.seen.has(ch.id):
			to.append(c.id)
	event.emit({ t = time, actor = ch.id, text = text, pos = ch.pos, to = to })


## An event only one character perceives.
func tell(ch: SimCharacter, text: String, pos: Vector3) -> void:
	event.emit({ t = time, actor = ch.id, text = text, pos = pos, to = [ch.id] })


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var map := get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(map, from, NavigationServer3D.map_get_closest_point(map, to), true)


func blocked(ch: SimCharacter, pos: Vector3) -> bool:
	for other in characters:
		if other != ch and absf(other.pos.y - pos.y) < 1.5 \
				and Vector2(other.pos.x - pos.x, other.pos.z - pos.z).length() < BODY_RADIUS * 2:
			return true
	return false
