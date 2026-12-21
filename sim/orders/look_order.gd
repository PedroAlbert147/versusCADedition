class_name LookOrder
extends Order

## Turns in place to face a point, or to track a character (by id); the look holds into later
## walks until one without a look.

var look: Variant
var look_name := ""


func _init(at: Variant, label := "") -> void:
	look = at
	look_name = label
	track = "move"


func start(_sim: Simulation, ch: SimCharacter) -> void:
	ch.set_look(look)


func describe() -> String:
	return "turn to " + Order.look_text(look, look_name)


func step(_sim: Simulation, ch: SimCharacter, _dt: float) -> bool:
	if ch.look_target == null:
		return ch.track_id < 0
	var d: Vector3 = ch.look_target - ch.pos
	return Vector2(d.x, d.z).length() < 0.05 or absf(angle_difference(ch.facing, atan2(d.z, d.x))) < 0.01


func estimate(_sim: Simulation, ch: SimCharacter, from: Vector3, facing: float) -> Array:
	var at: Variant = look
	if look is int:
		at = ch.look_target if started else null
	if at == null:
		return [0.0, from, facing]
	var t := Order.turn_time(facing, from, at)
	return [t[0], from, t[1]]
