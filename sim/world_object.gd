class_name WorldObject
extends RefCounted

## A map piece in the simulation: its shape, its properties (from its type, plus a state that
## actions change) and its collision body.

var name: String
var type: String
## What players call it, unique within its type ("Neo"); empty for what nobody acts on.
var handle := ""
var centre: Vector2
var size: Vector2
var rotation: float
var base: float
var top: float
var state := {}
## A container's items, decided on its first search (null until then). Not part of the state:
## only those who search it learn what it holds.
var contents: Variant = null
var body: StaticBody3D


static func from_piece(piece: Piece) -> WorldObject:
	var o := WorldObject.new()
	o.name = piece.name
	o.type = piece.type
	o.centre = piece.metres()
	o.size = piece.size
	o.rotation = piece.rotation
	o.base = piece.base
	o.top = piece.top
	o.state = o.kind().get("state", {}).duplicate()
	return o


func kind() -> Dictionary:
	return WorldBuilder.piece_types()[type]


func props() -> Dictionary:
	var out := kind().duplicate()
	out.erase("state")
	out.merge(state, true)
	return out


func set_state(changes: Dictionary) -> void:
	state.merge(changes, true)
	if body:
		body.collision_layer = layer()


## Pieces with a state can change, so they stay out of the navmesh and block walking on their own layer.
func layer() -> int:
	var t := kind()
	var blocking: bool = not state.get("open", false)
	var stateful := usable()
	var out := WorldBuilder.LAYER_PICK if stateful else 0
	if stateful and t.blocks_movement:
		out |= WorldBuilder.LAYER_NAV_BLOCK
	if t.blocks_movement and blocking:
		out |= WorldBuilder.LAYER_DYNAMIC if stateful else WorldBuilder.LAYER_MOVEMENT
	if t.blocks_sight and blocking:
		out |= WorldBuilder.LAYER_SIGHT
	return out


## Distance from a point to the piece's footprint; out of its height range counts as far.
func distance_to(p: Vector3) -> float:
	if p.y < base - 1.0 or p.y > top:
		return INF
	var local := (Vector2(p.x, p.z) - centre).rotated(-rotation)
	return (local.abs() - size / 2).max(Vector2.ZERO).length()


## A point on the floor at the piece's centre, where its tags and looks go.
func point() -> Vector3:
	return Vector3(centre.x, base, centre.y)


## Two points on the floor, one on each side of a thin piece, `gap` metres from its faces.
func sides(gap: float) -> Array[Vector3]:
	var normal := Vector2(0, 1) if size.y <= size.x else Vector2(1, 0)
	var off := normal.rotated(rotation) * (minf(size.x, size.y) / 2 + gap)
	return [Vector3(centre.x + off.x, base, centre.y + off.y), Vector3(centre.x - off.x, base, centre.y - off.y)]


## The doors a walker can plan through: openable pieces that are open, after `changes`
## (object name: properties an earlier step in the queue or draft will set).
static func passable(objects: Dictionary, changes := {}) -> Array:
	var out := []
	for obj: WorldObject in objects.values():
		if not obj.kind().get("openable", false):
			continue
		var after := obj.props()
		after.merge(changes.get(obj.name, {}), true)
		if after.get("open", false):
			out.append(obj)
	return out


## Changes that open every door: for a conditional's branch, which can't know what is open when it runs.
static func all_open(objects: Dictionary) -> Dictionary:
	var out := {}
	for obj: WorldObject in objects.values():
		if obj.kind().get("openable", false):
			out[obj.name] = { open = true }
	return out


func label() -> String:
	return "%s %s" % [type, handle] if handle else type


## Whether players can act on it: it has a state (a door) or holds items.
func usable() -> bool:
	return kind().has("state") or kind().get("lootable", false)
