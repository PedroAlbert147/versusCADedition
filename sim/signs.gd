class_name Signs

## What shows of a body: words and marks for one viewer, never the numbers behind them. A wound can
## look one step better or worse than it is: less often for a viewer who is calm or has a high
## Intellect, never once they have checked it.

const DOUBT := 0.35
const BLEEDS := ["", "bleeding a little", "bleeding badly", "blood pouring out"]
const FLOWS := [5.0, 80.0, 300.0]


## The wounds as one viewer sees them: { part, x, h, back, kind, look, bleeds, bandaged }.
static func marks(viewer: SimCharacter, ch: SimCharacter) -> Array:
	var out := []
	for w in ch.body.wounds:
		var off := _error(viewer, ch, w)
		var flow: float = 0.0 if w.internal else w.now
		var level := FLOWS.filter(func(f): return flow > f).size()
		out.append({ part = w.part, x = w.x, h = w.h, back = w.back, kind = w.kind, bandaged = w.bandaged or w.treated,
			look = Body.data().looks[w.kind][clampi(int(w.look) + off, 0, 3)],
			bleeds = clampi(level + off, 1, 3) if level > 0 else 0 })
	return out


## -1, 0 or 1. Fixed for each viewer and wound, so signs don't flicker.
static func _error(viewer: SimCharacter, ch: SimCharacter, w: Dictionary) -> int:
	if viewer.checked.get(ch.id, -1.0) >= w.at:
		return 0
	if not w.has("doubt"):
		w.doubt = {}
	if not w.doubt.has(viewer.id):
		w.doubt[viewer.id] = randf_range(-1.0, 1.0)
	var chance := maxf(DOUBT - 0.05 * (viewer.stats.intellect - 4), 0.05)
	if viewer.body.adrenaline < 0.3:
		chance *= 0.5
	var u: float = w.doubt[viewer.id]
	return int(signf(u)) if absf(u) < chance else 0


static func text(mark: Dictionary) -> String:
	return "%s on the %s%s%s" % [mark.look, "back of the head" if mark.back and mark.part == "head" else "back" if mark.back and mark.part == "torso" else mark.part,
		", " + BLEEDS[mark.bleeds] if mark.bleeds > 0 else "", ", bandaged" if mark.bandaged else ""]


## How it feels from inside.
static func feelings(b: Body) -> Array:
	var out := []
	if b.pulse > 140.0:
		out.append("your heart is pounding")
	elif b.pulse > 100.0:
		out.append("your heart is beating fast")
	if b.daze > 0.45:
		out.append("the room is spinning")
	elif b.daze > 0.15:
		out.append("your ears are ringing")
	if b.shock > 0.4:
		out.append("your body won't obey you")
	elif b.shock > 0.15:
		out.append("you can't catch your breath")
	if b.supply < 0.7:
		out.append("you're cold and everything is going dark")
	elif b.blood < Body.data().blood * 0.75:
		out.append("you feel light-headed")
	if b.skull > 15.0:
		out.append("your head is splitting")
	if b.limb("left leg") < 0.75 or b.limb("right leg") < 0.75:
		out.append("your leg won't take your weight")
	if b.limb("left arm") < 0.75 or b.limb("right arm") < 0.75:
		out.append("your arm is weak")
	return out


## What anyone who sees them can tell.
static func outside(ch: SimCharacter) -> Array:
	var b := ch.body
	if ch.down:
		return ["on the ground, moving"] if b.awake else ["on the ground, not moving"]
	var out := []
	if minf(b.limb("left leg"), b.limb("right leg")) < 0.75:
		out.append("limping")
	if b.shock > 0.3:
		out.append("doubled over")
	if b.vigor() < 0.6:
		out.append("unsteady")
	if b.blood < Body.data().blood * 0.75:
		out.append("pale")
	return out


## What checking tells, on top of a clear look at the wounds.
static func checkup(b: Body) -> Array:
	if b.dead:
		return ["no pulse, not breathing"]
	var speed := "racing" if b.pulse > 140.0 else "fast" if b.pulse > 100.0 else "steady"
	var out := ["%s, %s pulse" % ["weak" if b.pressure < 65.0 else "strong", speed]]
	if b.blood < Body.data().blood * 0.65:
		out.append("cold, grey skin: a lot of blood lost")
	elif b.blood < Body.data().blood * 0.85:
		out.append("pale skin: some blood lost")
	if b.skull > 15.0:
		out.append("pupils of different sizes")
	return out
