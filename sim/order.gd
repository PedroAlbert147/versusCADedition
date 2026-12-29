class_name Order
extends RefCounted

## Every input becomes an Order. Orders run one at a time from the character's queue, each until
## step() returns true, leaving in `spare` the part of dt it didn't use.

## As a target or look inside a conditional's branch: whoever fired its trigger.
const THEM := -2

var started := false
var done := false
var cancelled := false
## Placement order.
var seq := 0
## The match time when it started.
var began := 0.0
## Seconds of the last step left for the next order.
var spare := 0.0
## What the player named as its place or direction (object name, character id or words), only for showing it.
var about: Variant = null


func start(_sim: Simulation, _ch: SimCharacter) -> void:
	pass


func step(_sim: Simulation, _ch: SimCharacter, dt: float) -> bool:
	spare = dt
	return true


func describe() -> String:
	return "order"


## Seconds left, starting from a position and facing (where the order before it ends);
## returns [seconds, end position, end facing]. Estimates only: other characters can get in the way.
func estimate(_sim: Simulation, _ch: SimCharacter, from: Vector3, facing: float) -> Array:
	return [0.0, from, facing]


## Points still ahead of the character, for debug display.
func plan(_ch: SimCharacter) -> PackedVector3Array:
	return PackedVector3Array()


static func look_text(look: Variant, label: String) -> String:
	if look is int:
		return "track %s" % label
	return "face x%.1f y%.1f" % [look.x, look.z]


static func path_length(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


static func turn_time(facing: float, from: Vector3, to: Vector3) -> Array:
	var d := to - from
	if Vector2(d.x, d.z).length() < 0.05:
		return [0.0, facing]
	var want := atan2(d.z, d.x)
	return [absf(angle_difference(facing, want)) / Simulation.TURN_SPEED, want]
