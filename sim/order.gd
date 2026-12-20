class_name Order
extends RefCounted

## Every input becomes an Order. It runs on one track ("move" or "act") until step() returns true.

var track := "act"
var started := false


func start(_sim: Simulation, _ch: SimCharacter) -> void:
	pass


func step(_sim: Simulation, _ch: SimCharacter, _dt: float) -> bool:
	return true


func describe() -> String:
	return "order"


## Points still ahead of the character, for debug display.
func plan(_ch: SimCharacter) -> PackedVector3Array:
	return PackedVector3Array()
