class_name Autopsy

## The medical record of one character, for the reveal when a match ends, written like a doctor's
## report: conclusion, opinion, vital signs, wounds by region, treatment and what happened when.
## Texts are BBCode; the wounds also go as data for the body chart.

const HEADING := "7a1f1a"
const FAINT := "756b5c"
const REGIONS := [["Head and neck", ["head"]], ["Torso", ["torso"]], ["Arms", ["left arm", "right arm"]], ["Legs", ["left leg", "right leg"]]]
const DONE := { punch = "Punched", kick = "Kicked", stab = "Stabbed" }
## How far ahead the outlook for the living is worked out, in seconds.
const OUTLOOK := 900.0


static func report(ch: SimCharacter) -> Dictionary:
	var b := ch.body
	var marks := []
	for w in b.wounds:
		marks.append({ x = w.x, h = w.h, back = w.back, kind = w.kind })
	return { id = ch.id, name = ch.name, head = _head(ch), text = "\n\n".join([_opinion(ch), _vitals(b), _external(b),
		_internal(b), _treatment(b), _course(b)].filter(func(s): return s != "")), marks = marks }


## The whole report without formatting, for logs.
static func plain(ch: SimCharacter) -> String:
	var r := report(ch)
	var tags := RegEx.create_from_string("\\[/?[a-z_]+[^\\]]*\\]")
	return tags.sub((r.head + "\n\n" + r.text).replace("[/cell]", "  "), "", true)


static func _head(ch: SimCharacter) -> String:
	var b := ch.body
	var lines := ["[font_size=19][b]%s[/b][/font_size]" % ("Post-mortem examination" if b.dead else "Medical examination"),
		"[color=#%s]Examined at %s[/color]" % [FAINT, _time(b.clock)], "",
		"[b]Name[/b]  %s" % ch.name,
		"[b]Condition[/b]  %s" % ("deceased, %s" % _time(b.died_at) if b.dead else "alive, conscious" if b.awake else "alive, unconscious")]
	if not b.dead:
		return "\n".join(lines)
	var c := cause(b)
	lines.append("")
	lines.append(_heading("Cause of death"))
	lines.append("[b]%s[/b]" % _cap(c.what))
	if c.wound:
		lines.append("due to: %s, %s" % [c.wound.name, place(c.wound)])
		if c.wound.by:
			lines.append("due to: %s" % _origin(c.wound))
	if c.others > 0:
		lines.append("[color=#%s]Contributing: %s[/color]" % [FAINT, _count(c.others, "other bleeding wound")])
	return "\n".join(lines)


## What killed them: { what, wound (the main one, or empty), others (wounds that added to it) }.
static func cause(b: Body) -> Dictionary:
	if b.gave_out:
		return { what = "heart failure from %s" % _count(b.wounds.size(), "wound"), wound = {}, others = 0 }
	for w in b.wounds:
		if b.skull > 30.0 and w.swelling > 0.0 or b.skull > 30.0 and w.treated and w.name.contains("skull"):
			return { what = "pressure on the brain", wound = w, others = 0 }
	for w in b.wounds:
		if w.get("heart", 1.0) < 1.0:
			return { what = "heart failure", wound = w, others = 0 }
	var worst := _worst(b)
	if worst.is_empty():
		return { what = "undetermined", wound = {}, others = 0 }
	return { what = "blood loss", wound = worst,
		others = b.wounds.filter(func(w): return not is_same(w, worst) and w.lost >= 0.05).size() }


static func _worst(b: Body) -> Dictionary:
	var worst := {}
	for w in b.wounds:
		if w.lost >= 0.01 and (worst.is_empty() or w.lost > worst.lost):
			worst = w
	return worst


static func _opinion(ch: SimCharacter) -> String:
	var b := ch.body
	var said := []
	var lost: float = b.wounds.reduce(func(sum, w): return sum + w.lost, 0.0)
	var main: Dictionary = cause(b).wound
	if b.dead:
		var out := -1.0
		for e in b.events:
			if e.text == "passed out":
				out = e.t
		said.append("%s died at %s%s%s." % [ch.name, _time(b.died_at),
			", %s after the wound that killed them" % _span(b.died_at - main.at) if main else "",
			"%s %s after losing consciousness" % [" and" if main else ",", _span(b.died_at - out)] if out >= 0.0 else ""])
		if b.gave_out:
			said.append("No single wound did it: there were too many for the heart to take.")
	elif b.wounds.is_empty():
		return _heading("Opinion") + "\n%s is unhurt." % ch.name
	if lost >= 0.1:
		said.append("In all they bled %.1f L, %s of a healthy body's blood." % [lost, _percent(lost / Body.data().blood)])
		if main and main.lost >= 0.01:
			var share: float = main.lost / lost
			said.append("%s of it came from one wound: %s, %s." % ["Nearly all" if share > 0.95 else _percent(share), main.name, place(main)])
	if main:
		if main.treated:
			said.append("That wound was treated.")
		elif main.internal:
			said.append("It bled inside, where a bandage can't reach; only surgery could stop it.")
		elif main.flow > 0.0:
			said.append("It was bandaged." if main.bandaged else "Nobody bandaged it.")
	var defence := b.wounds.filter(func(w): return w.defence).size()
	if defence > 0:
		said.append("%s on the arms show they held off a blade with bare hands." % _cap(_count(defence, "defence wound")) if defence > 1
			else "A defence wound on the arm shows they held off a blade with bare hands.")
	if not b.dead:
		said.append(_outlook(b))
	return _heading("Opinion") + "\n" + " ".join(said)


## What would happen with no more wounds or treatment, from running a copy of the body ahead.
static func _outlook(b: Body) -> String:
	var copy := b.copy()
	var turned := -1.0
	while copy.clock < b.clock + OUTLOOK and not copy.dead:
		copy.step(0.5)
		if turned < 0.0 and copy.awake != b.awake:
			turned = copy.clock - b.clock
	if copy.dead:
		return "[b]Left like this they will be dead in about %s.[/b]" % _span(copy.died_at - b.clock)
	if turned >= 0.0:
		return "Left like this they should %s in about %s." % ["pass out" if b.awake else "come round", _span(turned)]
	return "Left like this they should live."


static func _vitals(b: Body) -> String:
	var d := Body.data()
	var full: float = b.blood / d.blood
	var rows := [["", "Found", "Healthy", ""],
		["Blood", "%.1f L" % b.blood, "%.1f L" % d.blood, "normal" if full > 0.95 else "some loss" if full > 0.85 else "heavy loss" if full > 0.7 else "critical loss"]]
	if b.dead:
		rows.append(["Pulse", "none", "%d" % d.pulse, "heart stopped"])
		rows.append(["Pressure", "none", "%d" % d.pressure, ""])
	else:
		rows.append(["Pulse", "%d" % roundi(b.pulse), "%d" % d.pulse, "racing" if b.pulse > 140.0 else "fast" if b.pulse > 100.0 else "normal"])
		rows.append(["Pressure", "%d" % roundi(b.pressure), "%d" % d.pressure,
			"too low to stay conscious" if b.pressure < 50.0 else "low" if b.pressure < 75.0 else "normal"])
		rows.append(["Mind", _percent(clampf(b.mind, 0.0, 1.0)), "100%", "unconscious" if not b.awake else "clear" if b.mind > d.steady_above else "clouded"])
	return _heading("Vital signs") + "\n" + _table(rows)


static func _external(b: Body) -> String:
	var out := _heading("External examination")
	if b.wounds.is_empty():
		return out + "\nNo marks on the body."
	for region in REGIONS:
		var found := []
		for i in b.wounds.size():
			if b.wounds[i].part in region[1]:
				found.append(_outside(b, i))
		if found:
			out += "\n[b]%s[/b]\n%s" % [region[0], "\n".join(found)]
	return out


static func _outside(b: Body, i: int) -> String:
	var w: Dictionary = b.wounds[i]
	var inside: bool = w.internal or w.swelling > 0.0
	var facts := ["%s, %s" % [Body.data().looks[w.kind][int(w.look)], place(w)],
		"%d cm above the heel" % roundi(w.h * 100.0)]
	if w.part in ["head", "torso"]:
		facts.append("%d cm %s of the midline" % [roundi(absf(w.x) * 100.0), "right" if w.x > 0.0 else "left"] if absf(w.x) >= 0.01 else "on the midline")
	var title: String = "Entry wound" if inside and w.kind == "cut" else "Blow with damage inside" if inside else _cap(w.name)
	if w.defence:
		title += " (defence wound)"
	var end := "See internal examination." if inside else _bleeding(b, w)
	return "[b]%d.[/b] %s. %s. %s%s" % [i + 1, title, _cap(", ".join(facts)), _cap(_origin(w)) + ". " if w.by else "", end]


static func _internal(b: Body) -> String:
	var found := []
	for i in b.wounds.size():
		var w: Dictionary = b.wounds[i]
		if w.internal or w.swelling > 0.0 or w.name.contains("skull"):
			found.append("[b]%d.[/b] %s. %s" % [i + 1, _cap(w.name), _bleeding(b, w)])
	if b.skull > 5.0:
		found.append("Blood inside the skull presses on the brain%s." % (", badly" if b.skull > 30.0 else ""))
	return _heading("Internal examination") + "\n" + "\n".join(found) if found else ""


static func _bleeding(b: Body, w: Dictionary) -> String:
	var said := []
	if w.lost >= 0.01:
		said.append("bled %.2f L" % w.lost)
	if w.treated:
		said.append("closed by surgery")
	elif w.bandaged:
		said.append("bandaged")
	if not b.dead and w.now > 1.0:
		said.append("still bleeding, %d ml a minute" % roundi(w.now))
	elif w.flow > 0.0 and w.clot > 0.8:
		said.append("clotted")
	if w.loss >= 0.1:
		said.append("limb weakened by %s" % _percent(w.loss))
	return _cap(", ".join(said)) + "." if said else "No bleeding."


static func _treatment(b: Body) -> String:
	var done := b.events.filter(func(e): return e.care).map(func(e): return "%s  %s." % [_time(e.t), _cap(e.text)])
	if b.wounds.is_empty():
		return ""
	return _heading("Treatment") + "\n" + ("\n".join(done) if done else "None.")


static func _course(b: Body) -> String:
	if b.events.is_empty():
		return ""
	var rows := [["Time", "What happened", "Blood", "Pulse"]]
	for e in b.events:
		var text: String = e.text
		if e.wound >= 0:
			var w: Dictionary = b.wounds[e.wound]
			text = "%s%s (no. %d)" % [_origin(w).get_slice(" at ", 0) + ": " if w.by else "", w.name, e.wound + 1]
		rows.append([_time(e.t), _cap(text), _percent(e.blood / Body.data().blood), "%d" % roundi(e.pulse) if e.pulse > 0.0 else "none"])
	return _heading("Reconstruction") + "\n" + _table(rows, 1)


## `wide`: the column that takes the room left.
static func _table(rows: Array, wide := 3) -> String:
	var out := "[table=%d]" % rows[0].size()
	for r in rows.size():
		for i in rows[r].size():
			var cell: String = rows[r][i]
			if r == 0:
				cell = "[color=#%s]%s[/color]" % [FAINT, cell]
			out += "[cell%s padding=0,1,14,1]%s[/cell]" % [" expand=1" if i == wide else "", cell]
		if r < rows.size() - 1:
			out += "\n"
	return out.replace("[/cell]\n[cell", "[/cell][cell") + "[/table]"


static func _heading(text: String) -> String:
	return "[color=#%s][b]%s[/b][/color]" % [HEADING, text.to_upper()]


static func place(w: Dictionary) -> String:
	return "back" if w.part == "torso" and w.back else "front of the torso" if w.part == "torso" \
		else "back of the head" if w.part == "head" and w.back else "%s%s" % [w.part, ", from behind" if w.back else ""]


static func _origin(w: Dictionary) -> String:
	return "%s by %s at %s" % ["cut while blocking a stab" if w.defence else DONE.get(w.with, w.with).to_lower(), w.by, _time(w.at)]


static func _count(n: int, what: String) -> String:
	return "%d %s%s" % [n, what, "" if n == 1 else "s"]


static func _percent(part: float) -> String:
	return "%d%%" % roundi(part * 100.0)


static func _cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


static func _span(seconds: float) -> String:
	return "%d s" % roundi(seconds) if seconds < 90.0 else "%d min %02d s" % [int(seconds) / 60, int(seconds) % 60]


static func _time(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]
