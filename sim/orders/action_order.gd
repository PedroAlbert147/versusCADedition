class_name ActionOrder
extends Order

## An action from data, on a world object, a character (by id) or the actor itself. Checked when
## it starts; it lands (impact, guard up, door moves) after its priority time and ends after its cost.

var action: String
var object := ""
var target := -1
var target_name := ""
## The object as players call it, for display.
var object_label := ""
var elapsed := 0.0
var landed := false
## For an attack: its impact has been resolved (until then a hit on the attacker still stops it).
var struck := false
var failed := false
## Ends at the next step: a guard that has stopped an attack frees its user at once.
var ended := false
## For a swap: item ids to take from the container and to leave in it.
var take := []
var leave := []
## For a draw: the item's id, and its name for display.
var item := -1
var item_label := ""
## How much longer it takes than usual: weakness, or treating oneself.
var slow := 1.0
## Taken off its roll: the cost of the conditional it belongs to.
var penalty := 0


## on: an object name, a character id, or null for the actor itself.
func _init(action_name: String, on: Variant = null) -> void:
	action = action_name
	if on is String:
		object = on
	elif on is int:
		target = on


func data() -> Dictionary:
	return Actions.all()[action]


func lands() -> float:
	return Actions.lands(action) * slow


func seconds() -> float:
	return Actions.seconds(action) * slow


func start(sim: Simulation, ch: SimCharacter) -> void:
	slow = ch.slowness() * (data().get("self_slow", 1.0) if target < 0 else 1.0)
	var why := ""
	var what := ""
	if target == THEM:
		what = "them"
		why = "nobody set it off"
	elif object:
		var obj: WorldObject = sim.objects[object]
		what = obj.label()
		if not Actions.in_reach(action, obj, ch.pos):
			why = "too far"
		elif not Actions.fits(action, obj.props()):
			why = "can't now"
		elif action == "swap" and not ch.searched.has(object):
			why = "search it first"
	elif target >= 0:
		what = sim.characters[target].name
		target_name = what
		if not ch.seen.has(target):
			why = "can't see them"
		elif not Actions.can_order(action, ch.pos, sim.characters[target].pos):
			why = "too far"
		else:
			ch.set_look(target)
	if why == "":
		why = Actions.lacks(action, ch.hands, ch.carried())
	if why:
		failed = true
		sim.emit_event("cant_act", ch, { action = action, object = what, why = why })
		return
	var e := { t = began, action = action, object = what, lands = began + lands(),
		ends = began + seconds() }
	if target >= 0:
		e.target = target
	sim.emit_event("acts", ch, e, _audience(sim, ch))
	if data().get("kind") == "attack":
		sim.happened.append({ to = target, on = "attacks", who = ch.id, ago = sim.time - began })


func _audience(sim: Simulation, ch: SimCharacter) -> Array:
	var to := [ch.id]
	for c in sim.characters:
		if c.seen.has(ch.id) or c.id == target:
			to.append(c.id)
	return to


func step(sim: Simulation, ch: SimCharacter, dt: float) -> bool:
	if failed or ended:
		spare = dt
		return true
	elapsed += dt
	if not landed and elapsed >= lands() - 0.0001:
		landed = true
		if data().has("does"):
			if target >= 0 and not Actions.connects(data().reach, ch.pos, sim.characters[target].pos):
				sim.emit_event("cant_act", ch, { action = action, object = target_name, why = "too far" })
			else:
				sim.call("do_" + data().does, ch, self)
		elif object:
			sim.objects[object].set_state(data().get("effects", {}))
		elif data().get("kind") == "attack":
			sim.impacts.append([ch, self])
	spare = maxf(elapsed - seconds(), 0.0)
	return elapsed >= seconds() - 0.0001


## Whether this order is a defence that is up now and stops this type of attack.
func guards(type: String) -> bool:
	return landed and not done and not failed and data().get("kind") == "defence" \
		and data().get("stops", []).has(type)


## Landed, so it keeps its recovery when the queue stops (an attack only once its impact is resolved).
func recovering() -> bool:
	return landed and (struck or data().get("kind") != "attack")


func describe() -> String:
	if object:
		return "%s %s" % [action, object_label if object_label else object]
	if item >= 0:
		return "%s %s" % [action, item_label]
	if target == THEM:
		return action + " them"
	if target >= 0:
		return "%s %s" % [action, target_name]
	return action


func estimate(_sim: Simulation, _ch: SimCharacter, from: Vector3, facing: float) -> Array:
	return [0.0 if failed else maxf(seconds() - elapsed, 0.0), from, facing]
