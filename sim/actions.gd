class_name Actions

## Actions are data (data/actions.json): what they act on (an object, a character or the actor),
## how close, what the target must be (requires) and what changes (effects), plus timing from the
## tabletop rules: cost is the whole time and priority how soon it lands (5 priority = 1 cost).

const COST_SECONDS := 1.0
const PRIORITY_SECONDS := 0.2
## Melee attacks take their reach from a class, never their own number, in small steps: a big gap
## would let the longer weapon hit again before the other gets close.
const MELEE_REACH := { unarmed = 0.8, short = 1.0, long = 1.2 }
## A melee attack lands if the target is at most this much beyond its reach at impact.
const LEEWAY := 0.5
## An attack can be ordered, and its wind-up started, this much beyond reach plus leeway; it only
## has to be within reach plus leeway when it lands.
const ORDER_SLACK := 0.5

static var _data := {}


static func all() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/actions.json"))
	return _data


static func seconds(action: String) -> float:
	return all()[action].get("cost", 1) * COST_SECONDS


## How long a hit from this action stuns: by default the rest of its cost after it lands, so
## attacker and target are free at the same moment.
static func stun(action: String) -> float:
	return all()[action].get("stun", seconds(action) - lands(action))


## When the action takes effect after it starts: an impact, a guard going up, a door moving.
static func lands(action: String) -> float:
	return all()[action].get("priority", 1) * PRIORITY_SECONDS


static func fits(action: String, props: Dictionary) -> bool:
	var reqs: Dictionary = all()[action].get("requires", {})
	for key in reqs:
		if props.get(key) != reqs[key]:
			return false
	return true


## Whether an action could ever fit an object, whatever its state is by then.
static func could_fit(action: String, obj: WorldObject) -> bool:
	var reqs: Dictionary = all()[action].get("requires", {})
	return reqs.keys().all(func(key): return obj.state.has(key) or obj.props().get(key) == reqs[key])


static func in_reach(action: String, obj: WorldObject, pos: Vector3) -> bool:
	return obj.distance_to(pos) <= all()[action].get("reach", 1.0) + 0.01


static func reaches(action: String, from: Vector3, to: Vector3, slack := 0.0) -> bool:
	return _within(MELEE_REACH[all()[action].reach] + slack, from, to)


## How far away a target can be when a melee hit of this reach class lands.
static func hit_range(reach: String) -> float:
	return MELEE_REACH[reach] + LEEWAY


## How far away a target can be when that attack is ordered or started.
static func order_range(reach: String) -> float:
	return hit_range(reach) + ORDER_SLACK


## Whether a melee hit of this reach class would land now.
static func connects(reach: String, from: Vector3, to: Vector3) -> bool:
	return _within(hit_range(reach), from, to)


static func _within(distance: float, from: Vector3, to: Vector3) -> bool:
	return Vector2(to.x - from.x, to.z - from.z).length() <= distance + 0.001 and absf(to.y - from.y) < 1.5


## Whether an attack on a character at `to` can be ordered or started from `from`.
static func can_order(action: String, from: Vector3, to: Vector3) -> bool:
	return reaches(action, from, to, LEEWAY + ORDER_SLACK)


## Actions on an object that fit these properties and reach it from a position; `anywhere`: every one
## that could fit, for a conditional's branch.
static func available(obj: WorldObject, props: Dictionary, pos: Vector3, anywhere := false) -> Array[String]:
	var out: Array[String] = []
	for a in all():
		if all()[a].get("on") == "object" and (could_fit(a, obj) if anywhere else fits(a, props) and in_reach(a, obj, pos)):
			out.append(a)
	return out


## Actions on a character standing at `target`, from a position; `anywhere`: all of them.
static func on_character(from: Vector3, target: Vector3, anywhere := false) -> Array[String]:
	var out: Array[String] = []
	for a in all():
		if all()[a].get("on") == "character" and (anywhere or can_order(a, from, target)):
			out.append(a)
	return out


static func on_self() -> Array[String]:
	var out: Array[String] = []
	for a in all():
		if all()[a].get("on") == "self":
			out.append(a)
	return out
