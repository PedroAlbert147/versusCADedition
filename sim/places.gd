class_name Places

## Directions as players name them. North is up on the map; clock hours are relative to a facing,
## 12 straight ahead.

const COMPASS := { "north": -90.0, "northeast": -45.0, "east": 0.0, "southeast": 45.0,
	"south": 90.0, "southwest": 135.0, "west": 180.0, "northwest": -135.0 }
const CLOCK := ["at 1 o'clock", "at 2 o'clock", "at 3 o'clock", "at 4 o'clock", "at 5 o'clock", "at 6 o'clock",
	"at 7 o'clock", "at 8 o'clock", "at 9 o'clock", "at 10 o'clock", "at 11 o'clock", "at 12 o'clock"]
const ALL := ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"] + CLOCK
## A look in a direction faces a point this far off, so it stays right wherever the character walks.
const FAR := 1000.0


static func compass(direction: String) -> Vector3:
	return _towards(deg_to_rad(COMPASS[direction]))


static func clock(hour: int, facing: float) -> Vector3:
	return _towards(facing + deg_to_rad(30.0 * hour))


static func _towards(angle: float) -> Vector3:
	return Vector3(cos(angle), 0, sin(angle))
