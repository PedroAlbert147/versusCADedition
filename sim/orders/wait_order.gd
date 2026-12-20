class_name WaitOrder
extends Order

var left: float


func _init(seconds: float) -> void:
	left = seconds


func describe() -> String:
	return "wait %.1f s" % maxf(left, 0)


func step(_sim: Simulation, _ch: SimCharacter, dt: float) -> bool:
	left -= dt
	return left <= 0
