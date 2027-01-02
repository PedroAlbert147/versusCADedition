extends Node

## The simulated body on its own: how long typical injuries take to knock out and kill, and what
## treatment changes. Prints each course so the numbers can be judged.

var rng := RandomNumberGenerator.new()
var failed := 0
var total := 0


func _ready() -> void:
	rng.seed = 1
	var b := _course("Nothing", [])
	_check("A healthy body stays healthy", b.awake and b.vigor() == 1.0 and b.walking() == 1.0 and b.striking("arm") == 1.0)
	b = _course("Shallow arm cut", ["shallow arm cut"])
	_check("A shallow cut closes by itself", b.awake and b.bleeding() < 1.0 and b.wounds[0].lost < 0.2)
	b = _course("Arm vein", ["cut arm vein"])
	_check("A cut arm vein costs blood but doesn't kill", not b.dead and b.wounds[0].lost > 0.4)
	b = _course("Thigh vein", ["cut thigh vein"])
	_check("A thigh vein kills in 8 to 12 min untreated", b.dead and b.died_at > 480 and b.died_at < 720)
	b = _course("Thigh artery", ["cut thigh artery"])
	_check("A thigh artery kills in 3 to 4.5 min untreated", b.dead and b.died_at > 180 and b.died_at < 270)
	b = _course("Thigh artery, bandaged at 60 s", ["cut thigh artery"], { 60: _bandage })
	_check("Bandaged at 60 s they never pass out", b.history.is_empty())
	b = _course("Liver, bandaged at 30 s", ["punctured liver"], { 30: _bandage })
	_check("A bandage doesn't stop internal bleeding", b.dead)
	b = _course("Liver, treated at 120 s", ["punctured liver"], { 120: func(x): x.treat(x.to_treat(), true) })
	_check("A medic kit does", not b.dead and b.awake)
	b = _course("Heart", ["stab wound to the heart"])
	_check("A stab to the heart drops them in under a minute", b.dead and b.history[0][0] < 60.0)
	b = _course("Five quick punches", [], _blows(5, 1))
	_check("Five quick punches to the head: out, then awake", b.awake and b.history.size() == 2 and b.history[1][0] < 45.0)
	b = _course("Five slow punches", [], _blows(5, 6))
	_check("The same punches spread out don't knock out", b.history.is_empty())
	b = _course("Cracked skull", ["cracked skull with bleeding inside"])
	_check("A bleed in the skull: a lucid spell, then death", b.dead and b.died_at > 240.0)
	var held := _course("Thigh artery, holding on", ["cut thigh artery"], {}, true)
	b = _course("Thigh artery", ["cut thigh artery"])
	_check("Holding on buys time", held.died_at > b.died_at + 40.0)
	print("\n" + _report(held) + "\n")

	var parts := {}
	for i in 2000:
		var p := Body.pick_part(rng, { "head": 40, "torso": 45, "arm": 15 }, "left")
		parts[p] = parts.get(p, 0) + 1
	print("Punch from the left: ", parts)
	_check("From the left, only the left arm is in the way", parts.has("left arm") and not parts.has("right arm"))
	_check("Hits to the back never reach the heart", range(3000).all(func(_i):
		return Body.new().hurt(rng, "cut", "torso", "back").name != "stab wound to the heart"))
	for move in ["punch", "kick", "stab"]:
		var hits := _hits_to_drop(move)
		print("%s, one a second: half are down after %d, 1 in 10 by %d, 9 in 10 by %d; %d%% by the first" % [
			move.capitalize(), hits[500], hits[100], hits[900], hits.filter(func(n): return n == 1).size() / 10])
		_check("Regular people go down after a few %s hits, seldom after one" % move, hits[500] in range(3, 7) and hits[900] <= 10 and hits[80] > 1)
	var deaths := []
	for i in 200:
		var x := Body.new()
		var n := 0
		while not x.dead and n < 200:
			n += 1
			x.hurt(rng, "cut", Body.pick_part(rng, Actions.all().stab.down.aims, "front"), "front", Actions.all().stab.down.force)
			for k in 10:
				x.step(0.1)
		deaths.append(n)
	deaths.sort()
	print("Stabbed on the ground, one a second: half are dead by %d, 9 in 10 by %d" % [deaths[100], deaths[180]])
	_check("Nobody lives through stab after stab", deaths[100] in range(6, 12) and deaths[180] <= 14)
	var outcomes := [0, 0]
	for i in 300:
		var x := Body.new()
		for k in 3:
			x.hurt(rng, "cut", Body.pick_part(rng, Actions.all().stab.aims, "front"))
		while x.clock < 900.0 and not x.dead:
			x.step(0.1)
		outcomes[0 if x.dead else 1] += 1
	print("Three stabs, untreated for 15 min: %d%% die" % (outcomes[0] / 3))
	_check("Three stabs often kill, not always", outcomes[0] > 100 and outcomes[1] > 20)
	print("Body test: %d/%d passed" % [total - failed, total])


func _course(title: String, harms: Array, then := {}, hold := false) -> Body:
	var b := Body.new()
	for name in harms:
		for kind in Body.data().harm:
			for part in Body.data().harm[kind]:
				for h in Body.data().harm[kind][part]:
					if h.name == name:
						b.injure(rng, h, kind, ("left " if part in ["arm", "leg"] else "") + part)
	for i in 12000:
		if then.has(i / 10) and i % 10 == 0:
			then[i / 10].call(b)
		if hold:
			b.hold_on()
		b.step(0.1)
	print("%-32s %.2f L left, pulse %3d, %s" % [title, b.blood, b.pulse, b.history.map(func(h): return "%s %d s" % [h[1], h[0]])])
	return b


## How many hits in a row from the front it takes to drop someone, over 1000 tries, sorted.
func _hits_to_drop(move: String) -> Array:
	var out := []
	var data: Dictionary = Actions.all()[move]
	for i in 1000:
		var x := Body.new()
		var n := 0
		while x.awake and n < 40:
			n += 1
			x.hurt(rng, data.harm, Body.pick_part(rng, data.aims, "front"), "front", data.force)
			for k in 10:
				x.step(0.1, true)
		out.append(n)
	out.sort()
	return out


func _bandage(b: Body) -> void:
	var w := b.to_bandage()
	if w:
		b.bandage(w)


func _blows(n: int, gap: int) -> Dictionary:
	var out := {}
	for i in n:
		out[i * gap] = func(b): b.injure(rng, Body.data().harm.blunt.head[0], "blunt", "head")
	return out


func _report(b: Body) -> String:
	var ch := SimCharacter.new()
	ch.name = "Bruno"
	ch.body = b
	return Autopsy.plain(ch)


func _check(text: String, ok: bool) -> void:
	total += 1
	failed += 0 if ok else 1
	print("%s  %s" % ["PASS" if ok else "FAIL", text])
