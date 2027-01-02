class_name Odds

## Rough chances that a character's rolls succeed, for the player's eyes. They use the real stats of
## both sides, but never what a player can't know: a rival's plans or hidden injuries. Only these
## percentages reach the client.

## Stands for someone unknown, with average stats.
const AVERAGE := -9
## How often an attack is assumed to meet a guard: half the time, since nobody knows.
const GUARDED := 0.5
## Chances are worked out for penalties from 0 to this.
const PENALTIES := 8
## All but a natural 1.
const UNGUARDED := 0.95


## The chance that d20 + `edge` beats another d20.
static func beats(edge: int) -> float:
	var wins := 0
	for d in range(1, 21):
		wins += clampi(d + edge - 1, 0, 20)
	return wins / 400.0


## { action: { id: [chance for each penalty] } } against everyone in view and an average person;
## for treatment, on them and on the character (their own id).
static func table(sim: Simulation, ch: SimCharacter) -> Dictionary:
	var out := {}
	for action in Actions.all():
		var data: Dictionary = Actions.all()[action]
		var by := {}
		if data.has("roll"):
			for id in ch.seen + [AVERAGE]:
				by[id] = range(PENALTIES + 1).map(func(p): return _roll(sim, ch, id, data, p))
		elif data.get("does") == "treat":
			for id in ch.seen + [ch.id]:
				by[id] = [Simulation.treat_chance(ch, id == ch.id and _looks_severe(ch))]
		if by:
			out[action] = by
	return out


static func _roll(sim: Simulation, ch: SimCharacter, id: int, data: Dictionary, penalty: int) -> float:
	var rival: SimCharacter = null if id == AVERAGE else sim.characters[id]
	var mine := sim.roll_bonus(ch, data.roll, data.limbs) - penalty
	if data.kind == "defence":
		return 1.0 - beats(_stat(rival, "fighting") - mine)
	if rival and rival.down:
		return UNGUARDED
	var guard: Dictionary = Actions.all().block.roll
	return lerpf(UNGUARDED, beats(mine - _stat(rival, guard.stat) - int(guard.dl)), GUARDED)


static func _stat(who: SimCharacter, stat: String) -> int:
	return int(who.stats[stat]) - 4 if who else 0


## As far as they can tell from the outside: bleeding inside doesn't show.
static func _looks_severe(ch: SimCharacter) -> bool:
	return Signs.marks(ch, ch).any(func(m): return m.bleeds == 3)
