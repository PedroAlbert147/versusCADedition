class_name Body
extends RefCounted

## A simulated body (numbers in data/body.json). Wounds bleed by blood pressure and clot; lost blood
## makes the heart race, then the pressure fall; blows daze the brain, and a bleed inside the skull
## presses on it. Every wound adds to the shock. Passing out, waking and dying are what comes of that. Only the server has it.

## What losing blood down to a share of the normal amount does, for the report.
const STAGES := [[0.85, "turned pale from blood loss"], [0.7, "lost nearly a third of their blood, heart racing"], [0.6, "critically low on blood"]]
const SIDES := ["left", "right"]

static var _data := {}

## Litres.
var blood: float = data().blood
## How well the heart pumps, 0 to 1.
var heart := 1.0
var pulse: float = data().pulse
var pressure: float = data().pressure
var adrenaline := 0.0
var daze := 0.0
## The body's reaction to being hurt: every wound adds to it, and it fades. Winded, weak, then out.
var shock := 0.0
## All the harm done, which hardly fades. Past a limit the heart wears out, faster the more there is.
var trauma := 0.0
## Died because the heart wore out, not from any one wound.
var gave_out := false
var failing := false
var skull := 0.0
## How conscious, 0 to 1 (a bit more with adrenaline), and how much blood the brain gets, 0 to 1.
var mind := 1.0
var supply := 1.0
## Seconds the brain has gone without blood.
var starved := 0.0
var awake := true
var dead := false
var died_at := 0.0
var clock := 0.0
## Each: name, kind, part, look, x and h (metres, right of the middle and up), back, flow (ml/min),
## internal, loss, fades, swelling, clot, press, lost, now (ml/min), at, by, with.
var wounds := []
## What happened to it: [seconds, text].
var history := []
## The same, and each wound and worsening, with the vital signs then, for the report: t, text, wound
## (its index or -1), care (whether it is treatment), blood, pulse.
var events := []
var _holding := 0.0


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/body.json"))
	return _data


## Which part an attack lands on, from the move's odds by part. `side`: where it comes from.
static func pick_part(rng: RandomNumberGenerator, aims: Dictionary, side: String) -> String:
	var odds := aims.duplicate()
	if odds.has("arm"):
		odds.arm *= 3.0 if side in SIDES else 0.5 if side == "back" else 1.0
	var part: String = odds.keys()[_weighted(rng, odds.values())]
	if part == "arm" and side in SIDES:
		return side + " arm"
	return "%s %s" % [SIDES[rng.randi_range(0, 1)], part] if part in ["arm", "leg"] else part


## Adds the injury a hit does to a part. `force` scales a blow's daze and, with `luck` (the
## attacker's minus the target's), how likely it is to damage something serious.
func hurt(rng: RandomNumberGenerator, kind: String, part: String, side := "front", force := 1.0, luck := 0, tough := 4) -> Dictionary:
	var from := "back" if side == "back" else "front"
	var pool: Array = data().harm[kind][part.get_slice(" ", 1) if " " in part else part].filter(func(o): return o.get("side", from) == from)
	var odds := pool.map(func(o): return o.weight * (force * maxf(1.0 + 0.15 * luck, 0.2) if o.get("grave", false) else 1.0))
	return injure(rng, pool[_weighted(rng, odds)], kind, part, from == "back", force / (1.0 + 0.1 * (tough - 4)))


## The entry of data/body.json for a wound, by name.
static func harm_named(kind: String, part: String, name: String) -> Dictionary:
	return data().harm[kind][part].filter(func(h): return h.name == name)[0]


func injure(rng: RandomNumberGenerator, harm: Dictionary, kind: String, part: String, back := false, force := 1.0) -> Dictionary:
	var spot: Dictionary = data().spots[part.get_slice(" ", 1) if " " in part else part]
	var w := { kind = kind, part = part, back = back, x = rng.randf_range(spot.x[0], spot.x[1]) * (-1 if part.begins_with("left") else 1),
		h = rng.randf_range(spot.h[0], spot.h[1]), flow = 0.0, internal = false, loss = 0.0, fades = false, swelling = 0.0,
		clot = 0.0, press = 0.0, lost = 0.0, now = 0.0, at = clock, by = "", with = "", defence = false, bandaged = false, treated = false }
	w.merge(harm, true)
	wounds.append(w)
	_record("", wounds.size() - 1)
	daze += harm.get("daze", 0.0) * force
	shock += harm.get("shock", 0.0) * force
	trauma += (harm.get("daze", 0.0) + harm.get("shock", 0.0)) * force
	heart *= harm.get("heart", 1.0)
	adrenaline = 1.0
	return w


static func _weighted(rng: RandomNumberGenerator, odds: Array) -> int:
	var at: float = rng.randf() * odds.reduce(func(a, b): return a + b)
	for i in odds.size():
		at -= odds[i]
		if at < 0.0:
			return i
	return odds.size() - 1


## `active`: moving or fighting, which opens fresh clots.
func step(dt: float, active := false) -> void:
	clock += dt
	if dead:
		return
	var d := data()
	var before: float = blood / d.blood
	var stroke := maxf(pow(maxf((blood / d.blood - d.collapse_fill) / (1.0 - d.collapse_fill), 0.0), 1.5) * heart, 0.01)
	pressure = d.pressure * stroke * minf(1.0 / stroke, 3.22) * (1.0 + 0.1 * adrenaline)
	pulse = minf(d.pulse * clampf(1.0 / stroke / 1.3, 1.0, 2.3) * (1.0 + 0.25 * adrenaline), d.max_pulse)
	for w in wounds:
		_step_wound(w, dt, active)
	blood = minf(blood + d.regrow * dt / 60.0, d.blood)
	for stage in STAGES:
		if before >= stage[0] and blood / d.blood < stage[0]:
			_record(stage[1])
	daze *= exp(-dt / d.concussion_fades)
	shock *= exp(-dt / d.shock_fades)
	adrenaline *= exp(-dt / d.adrenaline_fades)
	supply = clampf((pressure - skull - d.faint_pressure) / (d.clear_pressure - d.faint_pressure), 0.0, 1.0)
	mind = supply * maxf(0.0, 1.0 - daze - shock) + (0.1 * adrenaline if supply > 0.0 else 0.0)
	if awake and mind < d.out_below:
		awake = false
		note("passed out")
	elif not awake and mind > d.awake_above:
		awake = true
		note("came round")
	_wear_heart(dt)
	if dead:
		return
	_holding = maxf(_holding - dt, 0.0)
	if supply > 0.0:
		starved = maxf(starved - dt, 0.0)
	else:
		if starved == 0.0:
			_record("no blood reaching the brain")
		starved += dt * (d.hold_slows if _holding > 0.0 else 1.0)
	if starved > d.brain_lasts:
		_die()


func _die() -> void:
	awake = false
	dead = true
	pulse = 0.0
	died_at = clock
	note("died")


func _wear_heart(dt: float) -> void:
	var d := data()
	var over: float = trauma - d.trauma_limit
	if over > 0.0:
		if not failing:
			failing = true
			_record("heart failing under so many wounds")
		heart -= over * d.trauma_wears * dt
	trauma *= exp(-dt / d.trauma_fades)
	if heart < d.heart_stops:
		gave_out = over > 0.0
		_die()


func _step_wound(w: Dictionary, dt: float, active: bool) -> void:
	var d := data()
	if w.fades:
		w.loss *= exp(-dt / d.bruise_fades)
	skull += w.swelling * dt
	w.now = w.flow * pressure / d.pressure * (1.0 - w.clot) * (1.0 - w.press)
	if w.flow <= 0.0:
		return
	var rate: float = (1.0 - w.clot) / d.clot_seconds / (1.0 + pow(w.now / d.clot_flow, 2))
	if active and w.clot < 0.8 and w.press == 0.0:
		rate -= d.clot_reopen
	w.clot = clampf(w.clot + rate * dt, 0.0, 1.0)
	w.lost += w.now / 60000.0 * dt
	blood -= w.now / 60000.0 * dt


func note(text: String, care := false) -> void:
	history.append([clock, text])
	_record(text, -1, care)


func _record(text: String, wound := -1, care := false) -> void:
	events.append({ t = clock, text = text, wound = wound, care = care, blood = blood, pulse = pulse })


## The same body, to run ahead without touching this one.
func copy() -> Body:
	var out := Body.new()
	for p in get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name != "_data":
			var value: Variant = get(p.name)
			out.set(p.name, value.duplicate(true) if value is Array else value)
	return out


## How steady they are, 0 (about to pass out) to 1.
func vigor() -> float:
	var d := data()
	return clampf((mind - d.out_below) / (d.steady_above - d.out_below), 0.0, 1.0)


## How well a limb works, 0.1 to 1.
func limb(part: String) -> float:
	var left := 1.0
	for w in wounds:
		if w.part == part:
			left -= w.loss
	return maxf(left, 0.1)


func walking() -> float:
	return maxf(minf(limb("left leg"), limb("right leg")) * lerpf(0.4, 1.0, vigor()), 0.15)


## How well they strike and guard with `limbs` ("arm" or "leg").
func striking(limbs: String) -> float:
	return (limb("left " + limbs) + limb("right " + limbs)) / 2.0 * lerpf(0.5, 1.0, vigor())


## Unconscious and dying: the brain gets no blood.
func near_death() -> bool:
	return not awake and not dead and starved > 0.0


func hold_on() -> void:
	if near_death():
		_holding = data().hold_window


## What an unconscious player gets: their heartbeat, and nothing on whether it gets better or worse.
func senses() -> Dictionary:
	return { pulse = roundi(pulse), strength = snappedf(clampf(pressure / data().pressure, 0.0, 1.0), 0.1),
		dying = near_death(), dead = dead, glimpse = glimpsing() }


## Close to waking: brief glimpses of the world.
func glimpsing() -> bool:
	return not awake and not dead and mind > data().awake_above - 0.1 and fmod(clock, 2.5) < 0.6


func bleeding(external_only := false) -> float:
	return wounds.reduce(func(sum, w): return sum + (0.0 if external_only and w.internal else w.now), 0.0)


## The open wound a bandage would help most, or empty.
func to_bandage() -> Dictionary:
	return _worst(wounds.filter(func(w): return not w.internal and not w.bandaged and not w.treated and w.now > 1.0))


## What a medic kit would help most: a bleed, then pressure in the skull, then a damaged limb.
func to_treat() -> Dictionary:
	return _worst(wounds.filter(func(w): return not w.treated and (w.now > 1.0 or w.swelling > 0.0 or w.loss > 0.2)))


static func _worst(some: Array) -> Dictionary:
	var best := {}
	for w in some:
		if best.is_empty() or _harm(w) > _harm(best):
			best = w
	return best


static func _harm(w: Dictionary) -> float:
	return w.now + w.swelling * 3000.0 + w.loss


func bandage(w: Dictionary) -> void:
	w.bandaged = true
	w.press = maxf(w.press, data().bandage)


## Too bad to treat on oneself with any safety.
static func severe(w: Dictionary) -> bool:
	return w.internal or w.swelling > 0.0 or w.flow >= data().severe_flow


func treat(w: Dictionary, worked: bool) -> void:
	if not worked:
		w.flow = maxf(w.flow * 1.4, 60.0)
		w.clot = 0.0
		w.press = 0.0
		adrenaline = 1.0
		return
	w.treated = true
	w.press = data().surgery
	w.swelling = 0.0
	w.loss *= 0.5
	trauma *= 0.7
	blood = minf(blood + data().fluids, data().blood)
