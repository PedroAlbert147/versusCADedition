class_name WaitOrder
extends Order

var left: float
## The player asked for it, so an interrupt hands it back in the draft; automatic waits are dropped.
var asked := false


func _init(seconds: float) -> void:
	left = seconds


func describe() -> String:
	return "wait %.1f s" % maxf(left, 0) if left < INF else "wait"


func step(_sim: Simulation, _ch: SimCharacter, dt: float) -> bool:
	left -= dt
	spare = maxf(-left, 0.0)
	return left <= 0.0001


func estimate(_sim: Simulation, _ch: SimCharacter, from: Vector3, facing: float) -> Array:
	return [maxf(left, 0.0) if left < INF else 0.0, from, facing]
