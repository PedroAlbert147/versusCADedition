class_name Autopsy

## The medical record of one character, for the reveal when a match ends: how they are, what killed
## them, each wound and what happened when.

static func report(ch: SimCharacter) -> String:
	var b := ch.body
	var normal: float = Body.data().blood
	var lines := ["%s: %s" % [ch.name.to_upper(), "dead at %s" % _time(b.died_at) if b.dead else "alive" + ("" if b.awake else ", unconscious")]]
	if b.dead:
		lines.append("Cause of death: " + cause(b))
	lines.append("Blood: %.1f of %.1f L left. Pulse %d, pressure %d." % [b.blood, normal, roundi(b.pulse), 0 if b.dead else roundi(b.pressure)])
	lines.append("Wounds:" if b.wounds else "No wounds.")
	for i in b.wounds.size():
		var w: Dictionary = b.wounds[i]
		var facts := []
		if w.by:
			facts.append("%s by %s at %s" % [w.with, w.by, _time(w.at)])
		if w.lost >= 0.01:
			facts.append("%s %.2f L" % ["bled inside" if w.internal else "bled", w.lost])
		if w.treated:
			facts.append("treated")
		elif w.bandaged:
			facts.append("bandaged")
		lines.append("  %d. %s, %s%s%s" % [i + 1, w.name, w.part, " (from behind)" if w.back else "", ": " + ", ".join(facts) if facts else ""])
	if b.history:
		lines.append("Course:")
		for h in b.history:
			lines.append("  %s  %s" % [_time(h[0]), h[1]])
	return "\n".join(lines)


static func cause(b: Body) -> String:
	var worst := {}
	for w in b.wounds:
		if worst.is_empty() or w.lost > worst.lost:
			worst = w
	if b.skull > 30.0:
		for w in b.wounds:
			if w.has("daze") and w.name.contains("skull"):
				return "pressure on the brain from a %s" % w.name
	if b.heart < 1.0:
		return "heart failure from a stab wound to the heart"
	return "blood loss, mostly from a %s (%s)" % [worst.name, worst.part] if worst else "unknown"


static func _time(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]
