class_name LookOrder
extends Order

## Turns in place to face a point; the character keeps facing it until a later walk.

var look: Vector3


func _init(at: Vector3) -> void:
	look = at
	track = "move"


func start(_sim: Simulation, ch: SimCharacter) -> void:
	ch.look_target = look


func describe() -> String:
	return "turn to face x%.1f y%.1f" % [look.x, look.z]


func step(_sim: Simulation, ch: SimCharacter, _dt: float) -> bool:
	var d := look - ch.pos
	return Vector2(d.x, d.z).length() < 0.05 or absf(angle_difference(ch.facing, atan2(d.z, d.x))) < 0.01
