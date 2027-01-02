class_name Commands
extends RefCounted

## The terminal's language: turns a typed line into the same draft steps clicks make, or into an
## error that says what is wrong and offers a way out. It never guesses: a shortened word must match
## one thing only. Every place a word could go also records what would fit there, which gives the
## suggestions.

const NOBODY := -99
## Verb by word. Those in ALSO work too but aren't suggested.
const VERBS := { "walk": "walk", "look": "look", "wait": "wait", "open": "open", "close": "close",
	"search": "search", "take": "take", "leave": "leave", "punch": "punch", "kick": "kick", "stab": "stab", "block": "block",
	"check": "check", "bandage": "bandage", "treat": "treat", "draw": "draw", "stow": "stow" }
const ALSO := { "go": "walk", "move": "walk", "face": "look", "turn": "look", "stay": "wait", "shut": "close",
	"loot": "search", "put": "leave", "guard": "block", "examine": "check", "patch": "bandage", "equip": "draw", "sheathe": "stow" }
## Words people try for actions that exist under other names, or as several.
const MEANT := { "attack": ["punch", "kick"], "hit": ["punch", "kick"], 
	"fight": ["punch", "kick"], "strike": ["punch", "kick"], "grab": ["take"], "get": ["take"], "pick": ["take"],
	"drop": ["leave"], "heal": ["bandage", "treat"], "cut": ["stab"], "use": ["bandage", "treat", "draw"], "defend": ["block"], "run": ["walk"], "see": ["look"], "watch": ["look"] }
const KINDS := ["door", "crate"]
const HELP := {
	"walk": ["walk to <place, object or person>\nwalk into reach of <person>\nwalk <distance> <direction>\nwalk <distance> toward/past <object or person>\nadd: while looking at <target>", "walk to crate Neo while looking at door Kid"],
	"look": ["look at <person, object or place>\nlook <direction>", "look at 3 o'clock"],
	"wait": ["wait [<duration>]\nwait until <condition> [for <duration>]", "wait until Bruno is in reach then punch him"],
	"open": ["open <door>\nopen each door", "walk to door Kid then open it"],
	"close": ["close <door>\nclose each door", "close door Kid"],
	"search": ["search <container>\nsearch each crate [within <distance>]", "walk to nearest crate then search it"],
	"take": ["take <items> [from <container>]\ntake <items>, leave <items> [in <container>]", "take knife and 2 bandage, leave cloth"],
	"leave": ["leave <items> [in <container>]", "leave scrap metal in crate Neo"],
	"punch": ["punch <person>", "walk to Bruno then punch him"],
	"kick": ["kick <person>", "if someone is in reach: kick them"],
	"stab": ["stab <person>, with a knife in hand", "draw knife then stab Bruno"],
	"check": ["check yourself\ncheck <person>", "walk into reach of Bruno then check him"],
	"bandage": ["bandage yourself\nbandage <person>", "bandage yourself"],
	"treat": ["treat yourself\ntreat <person>, with a medic kit", "treat Bruno"],
	"draw": ["draw <item you carry>", "draw knife"],
	"stow": ["stow, to put away what you hold", "stow"],
	"block": ["block", "block then punch Bruno"],
	"if": ["if <condition>: <orders> [if ...] [otherwise: <orders>] [.]", "if someone attacks me: block otherwise: search crate Neo"],
}
const TRIGGERS := { "attacks me": "attacks", "hits me": "hits", "is in reach": "reach",
	"is out of reach": "out_of_reach", "is out of sight": "unseen" }

var client: GameClient
var error := ""
## Ways out of the error: [label, the whole line that does it].
var fixes := []
## What to show after a line that isn't an order (help).
var reply := ""

var _text := ""
## [{ s (lower case), kind (word, num, coord, sign), at, end }]
var _tokens := []
var _pos := 0
## Only looking for suggestions: nothing is drafted, and only the grammar can stop it.
var _dry := false
## Token position: { word that fits: whether it is only an example }.
var _expected := {}
var _it := ""
var _them := NOBODY
## Where orders go: "" at the top, "branch" or "otherwise" inside a conditional.
var _section := ""
## The action steps drafted by this line: [step, token position of its verb].
var _written := []
## Where the order being read starts, as Foresight sees it.
var _worlds := []


func _init(for_client: GameClient) -> void:
	client = for_client


## Drafts a line. False if it can't be: then the draft is as before, and `error` and `fixes` are set.
func run(line: String) -> bool:
	_start(line, false)
	var before := client.draft.copy()
	var old := _parts(client.draft.steps)
	_line()
	if error == "":
		_foresee(old)
	if error == "" and client.queue_room() < 0:
		_refuse("That's too long: a queue holds %d orders." % GameServer.MAX_QUEUE)
	if error:
		client.draft.restore(before)
	return error == ""


## Every step and branch in a list of steps, at any depth.
static func _parts(steps: Array) -> Array:
	var out := []
	for st in steps:
		out.append(st)
		if st.type == "if":
			out.append_array(_parts(st.otherwise))
			for b in st.branches:
				out.append(b)
				out.append_array(_parts(b.steps))
	return out


## Refuses a line that adds something bound to fail.
func _foresee(old: Array) -> void:
	for p in Foresight.problems(client):
		if old.any(func(st): return is_same(st, p.step)):
			continue
		var ways := []
		for w in _written:
			if is_same(w[0], p.step) and p.why == "no blade in hand" and Foresight.carried(p.worlds).any(func(i): return Items.info(i).has("blade")):
				ways = [["draw knife first", _swap(w[1], w[1] + 1, "draw knife then stab")]]
		_refuse(Foresight.text(p, client), ways)
		return


## What can come next: [{ word, line (with the word filled in), example (not to be filled in) }].
func suggest(line: String) -> Array:
	_start(line, true)
	_line()
	var n := _tokens.size()
	var typed := ""
	if n > 0 and _tokens[-1].kind == "word" and _tokens[-1].end == line.length():
		typed = _tokens[-1].s
	var out := _fitting(n - 1 if typed else n, typed, line)
	if typed and (out.is_empty() or out.size() == 1 and out[0].word.to_lower() == typed):
		out = _fitting(n, "", line)
	return out


func _fitting(pos: int, typed: String, line: String) -> Array:
	var out := []
	var words: Dictionary = _expected.get(pos, {})
	var head := line.left(_tokens[pos].at) if typed else line
	for word: String in words:
		if not word.to_lower().begins_with(typed):
			continue
		var gap := "" if head == "" or head.ends_with(" ") or word in [":", ",", "."] else " "
		out.append({ word = word, line = head + gap + word + " ", example = words[word] })
	return out


func _start(line: String, dry: bool) -> void:
	_text = line
	_dry = dry
	_pos = 0
	_tokens.clear()
	_expected.clear()
	error = ""
	fixes = []
	reply = ""
	_it = ""
	_them = NOBODY
	_written = []
	_section = ""
	if client.draft.is_open():
		_section = "branch" if client.draft.in_branch() else "otherwise"
	var find := RegEx.create_from_string("[xyhXYH]-?\\d+(?:\\.\\d+)?|\\d+(?:\\.\\d+)?|\\p{L}[\\p{L}'’]*|\\S")
	for m in find.search_all(line):
		var s := m.get_string().to_lower().replace("’", "'")
		if s == "the":
			continue
		var kind := "sign"
		if s.is_valid_float():
			kind = "num"
		elif s.length() > 1 and s[0] in "xyh" and s.substr(1).is_valid_float():
			kind = "coord"
		elif s.to_upper() != s:
			kind = "word"
		_tokens.append({ s = s, kind = kind, at = m.get_start(), end = m.get_end() })


## Stops with an error in the grammar.
func _fail(message: String, ways := []) -> void:
	if error == "":
		error = message
		fixes = ways


## Stops with an error in what the line means. Suggestions go on without it.
func _refuse(message: String, ways := []) -> bool:
	if not _dry:
		_fail(message, ways)
	return not _dry


# Words

func _tok(ahead := 0) -> Dictionary:
	return _tokens[_pos + ahead] if _pos + ahead < _tokens.size() else { s = "", kind = "end", at = _text.length(), end = _text.length() }


func _ended() -> bool:
	return _pos >= _tokens.size()


func _expect(pos: int, word: String, example := false) -> void:
	if not _expected.has(pos):
		_expected[pos] = {}
	if not _expected[pos].has(word):
		_expected[pos][word] = example


## The value of the phrase that comes next, or null. Each word may be shortened. `also`: phrases
## that work but aren't suggested, and give way to the main ones. Several matches ask which.
func _phrase(options: Dictionary, also := {}) -> Variant:
	for group: Dictionary in [options, also]:
		var best := 0
		var found := {}
		var exact := {}
		for phrase: String in group:
			var words := phrase.split(" ")
			var n := 0
			var whole := true
			for i in words.size():
				if group == options:
					_expect(_pos + i, " ".join(words.slice(i)))
				var t := _tok(i)
				var word := words[i].to_lower()
				if t.kind in ["end", "sign"] or not word.begins_with(t.s):
					break
				whole = whole and word == t.s
				n += 1
			if n < words.size() or n < best:
				continue
			if n > best:
				best = n
				found = {}
				exact = {}
			found[group[phrase]] = phrase
			if whole:
				exact[group[phrase]] = phrase
		if group == options and exact.is_empty() and _has_exact(also):
			continue
		if not exact.is_empty():
			found = exact
		if found.size() == 1:
			_pos += best
			return found.keys()[0]
		if found.size() > 1:
			_ask_which(found.values(), _pos, _pos + best)
			return null
	return null


func _has_exact(options: Dictionary) -> bool:
	return options.keys().any(func(p): return p.to_lower() == _tok().s)


func _word(word: String) -> bool:
	return _phrase({ word: true }) != null


func _sign(s: String) -> bool:
	_expect(_pos, s)
	if _tok().s != s:
		return false
	_pos += 1
	return true


## The line with some of its tokens replaced.
func _swap(from: int, to: int, by: String) -> String:
	var start: int = _tokens[from].at if from < _tokens.size() else _text.length()
	var end: int = _tokens[to - 1].end if to > from else start
	var gap := " " if to == from and not _text.left(start).ends_with(" ") else ""
	return _text.left(start) + gap + by + _text.substr(end)


func _ask_which(choices: Array, from: int, to: int) -> void:
	_fail("Which: %s?" % _either(choices), choices.map(func(c): return [c, _swap(from, to, c)]))


static func _either(list: Array) -> String:
	return list[0] if list.size() == 1 else ", ".join(list.slice(0, -1)) + " or " + list[-1]


## The number and unit that come next, or null (with an error once a number was written).
func _measure(unit: String, also: Array, example: String) -> Variant:
	_expect(_pos, example, true)
	if _tok().kind != "num":
		return null
	var value := float(_tok().s)
	_pos += 1
	var words := {}
	for w in also:
		words[w] = true
	if _phrase({ unit: true }, words) == null:
		_fail("Write the unit: %s %s." % [_tokens[_pos - 1].s, unit], [["%s %s" % [_tokens[_pos - 1].s, unit], _swap(_pos, _pos, unit)]])
		return null
	if value <= 0.0:
		_fail("It must be more than 0.")
		return null
	return value


func _distance() -> Variant:
	return _measure("m", ["metres", "meters", "metre", "meter"], "3 m")


func _duration() -> Variant:
	return _measure("s", ["seconds", "second", "secs"], "2 s")


# The line

func _line() -> void:
	if _ended():
		for w in ["undo", "clear", "confirm", "stop waiting"]:
			_expect(0, w)
	if _tokens.size() <= 2 and _tok().kind == "word":
		var plan: Variant = _plan_word()
		if plan != null:
			if not _dry:
				client._on_button(plan)
			return
	if _word("help"):
		_help()
		return
	while error == "":
		if _if():
			_conditional()
		else:
			_order()
			if error == "" and _section == "":
				_until()
		if error:
			return
		if _ended():
			_expect(_pos, "then")
			return
		if not (_then() or _sign(".")):
			_unexpected()
			return
		if _ended():
			if _tokens[-1].s != ".":
				_fail("What comes after `%s`?" % _tokens[-1].s)
			_verbs_expected()
			return


func _plan_word() -> Variant:
	var words := { "undo": "undo", "clear": "clear", "confirm": "confirm", "stop waiting": "stop" }
	for w: String in words:
		_expect(0, w)
	if "stop".begins_with(_tok().s):
		_expect(1, "waiting")
	var fits := words.keys().filter(func(w):
		var parts: PackedStringArray = w.split(" ")
		return parts.size() == _tokens.size() and range(parts.size()).all(func(i): return parts[i].begins_with(_tokens[i].s)))
	if fits.size() != 1 or (VERBS.keys() + ALSO.keys()).any(func(v): return v.begins_with(_tok().s)):
		return null
	_pos = _tokens.size()
	return words[fits[0]]


func _if() -> bool:
	_expect(_pos, "if")
	var s: String = _tok().s
	if s == "" or not ("if".begins_with(s) or s.length() > 1 and "when".begins_with(s)):
		return false
	_pos += 1
	return true


func _then() -> bool:
	return _word("then") or _tok().s == ";" and _sign(";")


func _verbs_expected() -> void:
	for v in VERBS:
		_expect(_pos, v)
	if _section == "":
		_expect(_pos, "if")


func _unexpected() -> void:
	var t := _tok()
	var before := _swap(_pos, _pos, "then ") if t.kind == "word" else ""
	if t.s in ["while", "whilst"]:
		_fail("Only looking can happen during a walk. Chain orders with `then`.")
	elif t.s in ["if", "when"]:
		_fail("Put `then` or a period before `%s`." % t.s, [["then %s" % t.s, before]])
	elif t.s == "until":
		_fail("`until` can't go inside an `if`.")
	elif t.s == "otherwise":
		_fail("`otherwise` needs an `if` before it.")
	elif t.s == "and" or t.s == ",":
		_fail("Chain orders with `then`.", [["then", _swap(_pos, _pos + 1, "then")]])
	elif VERBS.has(t.s) or ALSO.has(t.s):
		_fail("Put `then` before `%s`." % t.s, [["then %s" % t.s, before]])
	else:
		var fits: Array = _expected.get(_pos, {}).keys().map(func(w): return "`%s`" % w)
		_fail("I don't understand `%s` here.%s" % [t.s, " It could be %s." % _either(fits) if fits else ""])


func _help() -> void:
	var words := {}
	for v in HELP:
		words[v] = v
	var verb: Variant = _phrase(words, ALSO)
	if error:
		return
	if verb == null:
		if _ended() and not _dry:
			reply = "Commands: %s, if.\nType `help` and one of them. Chain orders with `then`." % ", ".join(VERBS.keys())
		elif not _ended():
			_fail("No command called `%s`. There are: %s." % [_tok().s, ", ".join(HELP.keys())])
		return
	reply = "%s\nExample: %s" % HELP[verb]


# Orders

## Orders joined by `then`, inside a conditional.
func _orders() -> void:
	if _ended() or _tok().s in ["otherwise", "."]:
		_verbs_expected()
		_fail("What should happen then? Write an order after the colon.")
		return
	while error == "":
		_order()
		if error or not _then():
			return
		if _ended():
			_verbs_expected()
			_fail("What comes after `%s`?" % _tokens[-1].s)


func _order() -> void:
	var from := _pos
	var t := _tok()
	_verbs_expected()
	if t.s in ["if", "when"]:
		_fail("An `if` can't go inside another. End the first one with a period.")
		return
	if MEANT.has(t.s):
		var ways: Array = MEANT[t.s]
		var ask := "Which attack: %s?" % _either(ways) if t.s in ["attack", "hit"] else \
			"No action called `%s`. Closest: %s." % [t.s, ", ".join(ways)]
		_fail(ask, ways.map(func(w): return [w, _swap(from, from + 1, w)]))
		return
	var verb: Variant = _phrase(VERBS, ALSO)
	if error:
		return
	if verb == null:
		if t.kind == "end":
			_fail("Write an order.")
			return
		var near := VERBS.keys().filter(func(v): return v.similarity(t.s) >= 0.5)
		_fail("No action called `%s`. %s: %s." % [t.s, "Closest" if near else "There are", ", ".join(near if near else VERBS.keys())],
			near.map(func(w): return [w, _swap(from, from + 1, w)]))
		return
	match verb:
		"walk": _walk()
		"look": _look(t.s)
		"wait": _wait()
		"take", "leave": _take(verb)
		"punch", "kick", "stab": _attack(verb, from)
		"check", "bandage", "treat": _care(verb, from)
		"draw": _draw()
		"stow": _add({ type = "action", action = "stow", at = client._draft_end() } if not _dry else {})
		"block": _add({ type = "action", action = "block", at = client._draft_end() } if not _dry else {})
		_: _act(verb, from)
	if not _dry and error == "" and not client.draft.current().is_empty():
		_written.append([client.draft.current()[-1], from])


func _add(step: Dictionary) -> void:
	if not _dry:
		client.draft.add(step)


func _walk() -> void:
	var to: Variant = null
	var about: Variant = null
	var from := client._draft_end() if not _dry else Vector3.ZERO
	var start := _pos
	if _word("into reach of"):
		var who: Variant = _person("Walk into reach of whom?")
		if error or _dry and who == null:
			return
		var at: Variant = _where(who)
		if at == null:
			return
		if not _dry:
			to = client._into_reach(at)
			if to == null:
				_refuse("You already are in reach of %s." % _name(who) if Actions.connects("unarmed", from, at)
					else "There's no way to %s." % _name(who))
				return
	elif _tok().kind == "num":
		var length: Variant = _distance()
		if error:
			return
		var side: Variant = _phrase({ "toward": "toward", "past": "past" }, { "towards": "toward" })
		if side != null:
			var mark := _thing("Walk %s what?" % side, true, KINDS)
			if error or _dry and mark.is_empty():
				pass
			else:
				to = _beyond(from, mark, length, side == "past")
		else:
			var way: Variant = _direction("Walk which way? North, for example, or at 3 o'clock.")
			if not error and not _dry:
				to = from + way.step * length
	else:
		if not _word("to"):
			_expect(_pos, "3 m", true)
			_fail("Walk where? Write `walk to` a place, an object or a person, or `walk 3 m north`.",
				[["walk to", _swap(start, start, "to ")]] if not _ended() else [])
			return
		var spot := _target("Walk to where?")
		if error:
			return
		if not _dry:
			about = spot.get("about")
			if spot.has("object"):
				to = client._beside(client.objects[spot.object])
				if to == null:
					_refuse("There's no way to %s from there.%s" % [client.objects[spot.object].label(), _shut()])
					return
			elif spot.has("who"):
				var at: Variant = _where(spot.who)
				if at == null:
					return
				to = client._approach(at)
			else:
				to = spot.at
	if error:
		return
	if _word("while"):
		if _phrase({ "looking at": true }, { "facing": true, "looking": true }) == null:
			var t := _tok()
			var verb: String = VERBS.keys().filter(func(v): return t.s.begins_with(v)).reduce(func(_a, b): return b, "") if t.s else ""
			_fail("Only looking can happen during a walk.", [["then %s" % verb, _swap(_pos - 1, _pos + 1, "then " + verb)]] if verb else [])
			return
		_look_at("Look at what?")
	if error or _dry:
		return
	if not client._try_walk(to, about):
		_refuse("There's no way there.%s" % _shut(to))


## Why a route may be missing: a door believed closed, if opening doors would help.
func _shut(to: Variant = null) -> String:
	if to != null and not Nav.reachable(client.world, client._draft_end(), to, WorldObject.passable(client.objects, WorldObject.all_open(client.objects))):
		return ""
	var closed := client.known.keys().filter(func(n): return client._predicted(client.objects[n]).get("open") == false)
	return " Closed: %s." % ", ".join(closed.map(func(n): return client.objects[n].label())) if closed else ""


## `length` metres toward a landmark (no further than it), or beyond it. Past a door means through it.
func _beyond(from: Vector3, mark: Dictionary, length: float, past: bool) -> Variant:
	if mark.has("object"):
		var obj: WorldObject = client.objects[mark.object]
		if past and obj.kind().get("openable", false):
			var sides := obj.sides(length)
			return sides[0] if sides[0].distance_to(from) > sides[1].distance_to(from) else sides[1]
	var at: Variant = client.objects[mark.object].point() if mark.has("object") else _where(mark.who)
	if at == null:
		return null
	var d := Vector3(at.x - from.x, 0, at.z - from.z)
	if past:
		return at + d.normalized() * length
	return from + d.normalized() * minf(length, d.length())


func _look(verb: String) -> void:
	if verb == "turn":
		_word("to")
	if _tok(1).kind != "num":
		_word("at")
	_look_at("Look at what?")


func _look_at(ask: String) -> void:
	var hour: bool = _tok().kind == "num"
	_expect(_pos, "3 o'clock", true)
	if hour or _tok(1).kind == "num" and _tok().kind == "word" and "at".begins_with(_tok().s) or _is_compass():
		var way: Variant = _direction(ask, hour)
		if not error and not _dry:
			client.draft.add({ type = "look", at = client._draft_end() + way.step * Places.FAR, about = way.about })
		return
	if error:
		return
	var spot := _target(ask)
	if error or _dry:
		return
	if spot.has("object"):
		client.draft.add({ type = "look", at = client.objects[spot.object].point(), about = spot.object })
	elif spot.has("who"):
		if spot.who >= 0 and not client.sees(spot.who) and not client._unchecked():
			_refuse("You can't see %s." % _name(spot.who))
			return
		client.draft.add({ type = "look", at = client.last_seen.get(spot.who, client._draft_end()), target = spot.who })
	else:
		client.draft.add({ type = "look", at = spot.at })


## Whether a compass direction comes next. It may be shortened, except after `at`, where things go.
func _is_compass() -> bool:
	if "at".begins_with(_tokens[_pos - 1].s):
		return Places.COMPASS.has(_tok().s)
	for d in Places.COMPASS:
		_expect(_pos, d)
	if _tok().kind != "word":
		return false
	var starts := func(w: String) -> bool: return w.to_lower().begins_with(_tok().s)
	var sides := Places.COMPASS.keys().filter(starts)
	var things := (_people().keys() + KINDS + ["nearest"]).filter(starts)
	if not sides.is_empty() and not things.is_empty():
		_ask_which(things + sides, _pos, _pos + 1)
	return not sides.is_empty() and things.is_empty()


## { step (one metre that way), about }, or null.
func _direction(ask: String, no_at := false) -> Variant:
	var words := {}
	for d in Places.COMPASS:
		words[d] = d
	var side: Variant = _phrase(words)
	if error:
		return null
	if side != null:
		return { step = Places.compass(side), about = side }
	if no_at or _word("at"):
		_expect(_pos, "3 o'clock", true)
		var hour := int(_tok().s) if _tok().kind == "num" else 0
		if hour >= 1 and hour <= 12 and not "." in _tok().s:
			_pos += 1
			if _phrase({ "o'clock": true }, { "oclock": true }) != null:
				return { step = Places.clock(hour, client._draft_facing()) if not _dry else Vector3.ZERO, about = Places.CLOCK[hour - 1] }
		_fail("Clock directions go from 1 o'clock to 12 o'clock: 12 is ahead, 3 is right.")
		return null
	_fail(ask)
	return null


func _wait() -> void:
	if _word("until"):
		if _section:
			_fail("`until` can't go inside an `if`.")
			return
		var when: Variant = _condition()
		if error:
			return
		var limit := INF
		if _word("for"):
			var s: Variant = _duration()
			if s == null:
				_fail("For how long? For example `for 10 s`.")
				return
			limit = s
		_add({ type = "if", branches = [{ when = [when], steps = [] }], otherwise = [{ type = "wait", seconds = limit }] })
		return
	var seconds: Variant = _duration()
	if not error:
		_add({ type = "wait", seconds = seconds if seconds != null else INF if _section == "otherwise" else 1.0 })


func _until() -> void:
	if not _word("until"):
		return
	var steps := client.draft.steps
	var when: Variant = _condition()
	if error or _dry:
		return
	if steps[-1].type == "if":
		_fail("`until` can't follow this order.")
		return
	var wrapped := [steps.pop_back()]
	if wrapped[0].type == "walk" and not steps.is_empty() and steps[-1].type == "look" and _walk_looks:
		wrapped.push_front(steps.pop_back())
	steps.append({ type = "if", branches = [{ when = [when], steps = [] }], otherwise = wrapped })


## Whether the last walk was written with `while looking at`.
var _walk_looks: bool:
	get:
		return _tokens.slice(_last_order).any(func(t): return t.s.begins_with("whi"))
var _last_order: int:
	get:
		for i in range(_pos - 1, -1, -1):
			if _tokens[i].s in ["then", ";", "."]:
				return i
		return 0


func _attack(action: String, from: int) -> void:
	var who: Variant = _person("%s whom?" % action.capitalize())
	if error or _dry:
		return
	_aim(action, who, from)


## Check, bandage or treat someone, or oneself.
func _care(action: String, from: int) -> void:
	var me := { "me": true, "myself": true }
	if client.roster.has(client.me_id):
		me[client.roster[client.me_id].name] = true
	var self_too := _phrase({ "yourself": true }, me) != null
	if error:
		return
	var who: Variant = null if self_too else _person("%s whom? A person, or `yourself`." % action.capitalize())
	if error or _dry:
		return
	if self_too:
		_add({ type = "action", action = action, at = client._draft_end() })
	else:
		_aim(action, who, from)


func _draw() -> void:
	var labels := {}
	for item in _carried():
		labels[Items.label(item).to_lower()] = item.id
	for w in _worlds:
		# What is in the hand in every world can't be drawn, unless there is another like it.
		if _worlds.all(func(o): return o.who.hands.get("id") == w.who.hands.get("id")) and not w.who.hands.is_empty():
			var label := Items.label(w.who.hands).to_lower()
			var other := _carried().filter(func(i): return i.id != w.who.hands.id and Items.label(i).to_lower() == label)
			if other:
				labels[label] = other[0].id
			else:
				labels.erase(label)
	var item: Variant = _phrase(labels)
	if error:
		return
	if item == null:
		_fail("Draw what?%s" % (" You carry: %s." % ", ".join(labels.keys()) if labels else " You carry nothing else."))
		return
	if not _dry:
		_add({ type = "action", action = "draw", item = item, at = client._draft_end() })


## What the character may carry when the next order starts; while only suggesting, also what they
## could have taken.
func _carried() -> Array:
	_worlds = Foresight.here(client)
	var out := Foresight.carried(_worlds)
	if _dry:
		for box in client.containers:
			out.append_array(client.containers[box])
	return out


## Drafts an action on someone, who must be in view and close enough.
func _aim(action: String, who: int, from: int) -> void:
	# A missing item matters more than the place: Foresight will say so.
	if who >= 0 and not client._unchecked() and client.lacks(action) == "":
		if not client.sees(who):
			_refuse("You can't see %s." % _name(who))
			return
		if not Actions.can_order(action, client._draft_end(), client.last_seen[who]):
			var fix := "walk into reach of %s then %s them" % [_name(who), action]
			_refuse("%s is too far to %s: %.1f m away, you need %.1f m." % [_name(who), action,
				ReachLine.gap(client._draft_end(), client.last_seen[who]), Actions.order_range(Actions.all()[action].reach)], [[fix, _swap(from, _pos, fix)]])
			return
	_add({ type = "action", action = action, target = who, at = client._draft_end() })


## Open, close or search one object, or each of a kind.
func _act(action: String, from: int) -> void:
	var fitting := KINDS.filter(func(k): return _kind_fits(action, k))
	if _word("each"):
		_each(action, fitting)
		return
	var ask := "%s what?" % action.capitalize()
	var thing := _thing(ask, false, fitting)
	if error or thing.is_empty():
		return
	var obj: WorldObject = client.objects[thing.object]
	if not Actions.could_fit(action, obj):
		_refuse("You can't %s a %s. It works on: %s." % [action, obj.type, ", ".join(fitting)])
		return
	if not client._unchecked() and not _dry:
		if not Actions.fits(action, client._predicted(obj)):
			_refuse("%s is already %s." % [obj.label(), "open" if action == "open" else "closed"])
			return
		if not Actions.in_reach(action, obj, client._draft_end()):
			var fix := "walk to %s then %s it" % [obj.label(), action]
			_refuse("%s is too far to %s: %.1f m away, you need %.1f m." % [obj.label(), action, _gap(obj), Actions.all()[action].reach],
				[[fix, _swap(from, _pos, fix)]])
			return
	if not _dry:
		client.draft.add({ type = "action", action = action, object = thing.object, at = obj.point() })


static func _kind_fits(action: String, kind: String) -> bool:
	var type: Dictionary = WorldBuilder.piece_types()[kind]
	return Actions.all()[action].get("requires", {}).keys().all(func(r): return type.has(r) or type.get("state", {}).has(r))


## Metres from the end of the draft to an object.
func _gap(obj: WorldObject) -> float:
	var at := client._draft_end()
	return Vector2(at.x - obj.centre.x, at.z - obj.centre.y).length()


## The nearest next, by route, until none is left; those already done are skipped.
func _each(action: String, fitting: Array) -> void:
	var words := {}
	for k in fitting:
		words[k] = k
	var kind: Variant = _phrase(words)
	if error:
		return
	if kind == null:
		_fail("%s each what? It works on: %s." % [action.capitalize(), ", ".join(fitting)])
		return
	var limit: Variant = null
	if _word("within"):
		limit = _distance()
		if limit == null:
			_fail("Within what distance? For example `within 10 m`.")
			return
	if _tok().s == "until":
		_fail("`until` can't follow `each`: it stops one order.")
		return
	if _dry:
		return
	var left: Array = (client.in_sight if limit == null else client.known.keys()).filter(func(n):
		var obj: WorldObject = client.objects[n]
		return obj.type == kind and (limit == null or obj.distance_to(client.state.me.pos) <= limit) \
			and Actions.fits(action, client._predicted(obj)) and not (action == "search" and client.searched.has(n)))
	var added := 0
	while not left.is_empty():
		var best := ""
		var spot: Variant = null
		var shortest := INF
		for n in left:
			var to: Variant = client._beside(client.objects[n])
			if to != null and client._route(to) < shortest:
				shortest = client._route(to)
				best = n
				spot = to
		if spot == null:
			break
		left.erase(best)
		var obj: WorldObject = client.objects[best]
		if client._try_walk(spot, best):
			client.draft.add({ type = "action", action = action, object = best, at = obj.point() })
			_it = best
			added += 1
	if added == 0:
		_refuse("There's no %s %s left to %s." % [kind, "in sight" if limit == null else "that you know within %s m" % str(limit), action])


# Swaps

func _take(verb: String) -> void:
	var boxes := client.containers.keys().filter(func(n): return client.searched.has(n))
	var inside := []
	var mine := _carried()
	for n in boxes:
		inside.append_array(Foresight.inside(_worlds, n))
	var takes := []
	var leaves := []
	if verb == "take":
		takes = _items(inside, "take")
		if error:
			return
	if verb == "leave" or _sign(",") or _word("and"):
		if verb == "take":
			_phrase({ "leave": true }, { "put": true })
		leaves = _items(mine, "leave")
		if error:
			return
	var box := ""
	var named := _phrase({ "from": true } if verb == "take" and leaves.is_empty() else { "in": true }, { "from": true, "in": true }) != null
	if error:
		return
	if named:
		var thing := _thing("Which container?", false, ["crate"])
		if error or thing.is_empty():
			return
		box = thing.object
		if not client.objects[box].kind().get("lootable", false):
			_refuse("A %s holds nothing." % client.objects[box].type)
			return
	if _dry:
		return
	if box == "":
		var near := boxes.filter(func(n): return client._unchecked() or Actions.in_reach("swap", client.objects[n], client._draft_end()))
		if near.size() > 1:
			var labels := near.map(func(n): return client.objects[n].label())
			_refuse("Which container: %s?" % _either(labels), labels.map(func(l): return [l, _swap(_pos, _pos, "%s %s" % ["from" if leaves.is_empty() else "in", l])]))
			return
		if near.is_empty():
			_refuse("No container you have searched is within reach. Search one first.")
			return
		box = near[0]
	var obj: WorldObject = client.objects[box]
	if not client.searched.has(box):
		_refuse("Search %s first, to see what it holds." % obj.label())
		return
	if not client._unchecked() and not Actions.in_reach("swap", obj, client._draft_end()):
		_refuse("%s is too far: %.1f m away, you need %.1f m." % [obj.label(), _gap(obj), Actions.all().swap.reach])
		return
	var take: Variant = _pick(takes, _worlds.map(func(w): return w.boxes.get(box, [])), obj.label() + " has")
	var leave: Variant = _pick(leaves, _worlds.map(func(w): return w.who.carried()), "You carry")
	if error:
		return
	client.draft.add({ type = "action", action = "swap", object = box, at = obj.point(), take = take, leave = leave })


## [[count (-1 for all), label], ...] from a list like `knife, cloth and 2 bandage`.
func _items(there: Array, verb: String) -> Array:
	var labels := {}
	for item in there:
		labels[Items.label(item).to_lower()] = Items.label(item)
	var out := []
	while error == "":
		var count := 1
		_expect(_pos, "2", true)
		if verb == "take" and not out.is_empty():
			_expect(_pos, "leave")
		if _tok().kind == "num":
			count = int(_tok().s)
			if count < 1 or "." in _tok().s:
				_fail("How many? Write a whole number, or `all`.")
				return out
			_pos += 1
		elif _word("all"):
			count = -1
		var label: Variant = _phrase(labels)
		if error:
			return out
		if label == null:
			var what: String = _tok().s
			if labels.is_empty():
				_fail("You carry nothing." if verb == "leave" else "You don't know of anything to take. Search a container first.")
				return out
			var place := "in what you have searched" if verb == "take" else "on you"
			_fail(("%s what?" % verb.capitalize() if what == "" else "There's no `%s` %s." % [what, place]) + (
				" There: %s." % ", ".join(labels.keys())))
			return out
		out.append([count, label])
		var next: String = _tok(1).s
		var swaps: bool = next in ["leave", "put"] or next != "" and "leave".begins_with(next) \
			and not labels.keys().any(func(l): return l.begins_with(next))
		if verb == "take" and _tok().s in [",", "and"] and swaps:
			return out
		if _sign(","):
			_word("and")
		elif not _word("and"):
			return out
	return out


## Item ids for a written list, from what is there: in the first world that has it all.
func _pick(wanted: Array, worlds: Array, has: String) -> Variant:
	var enough := worlds.filter(func(there): return wanted.all(func(w):
		return there.filter(func(i): return Items.label(i) == w[1]).size() >= maxi(w[0], 1)))
	var there: Array = (enough if enough else worlds)[0]
	var out := []
	for w in wanted:
		var ids := there.filter(func(i): return Items.label(i) == w[1] and not out.has(i.id)).map(func(i): return i.id)
		if ids.size() < maxi(w[0], 1):
			_refuse("%s %s %s." % [has, "only %d" % ids.size() if ids else "no", w[1].to_lower()])
			return null
		out.append_array(ids if w[0] < 0 else ids.slice(0, w[0]))
	return out


# Conditionals

func _conditional() -> void:
	if _section:
		_fail("Finish the open conditional first: `confirm` closes it.")
		return
	var outer := _them
	while error == "":
		_section = "branch"
		var events := 0
		var first := true
		while error == "":
			var c: Variant = _condition()
			if error:
				return
			if c != null:
				events += 1 if IfOrder.EVENTS.has(c.on) else 0
				if events > 1:
					_fail("Only one of `attacks me`, `hits me` and `I spot` fits in one `if`: two never happen at the same moment.")
					return
				if not _dry:
					if first:
						client.draft.add_if(c)
					else:
						client.draft.add_and(c)
			first = false
			if not _word("and"):
				break
		if not _sign(":"):
			_fail("Put a colon after the condition.", [["add `:`", _swap(_pos, _pos, ":").replace(" :", ": ")]])
			return
		_orders()
		if _them == Order.THEM:
			_them = outer
		if error or not _if():
			break
	if error:
		return
	_section = "otherwise"
	if _word("otherwise"):
		if not _sign(":"):
			_fail("Put a colon after `otherwise`.", [["add `:`", _swap(_pos, _pos, ":").replace(" :", ": ")]])
			return
		if not _dry:
			client.draft.cursor = Draft.OTHERWISE
		_orders()
	if error:
		return
	if not _dry:
		client.draft.done()
	_section = ""
	if not _ended() and _tok().s != ".":
		if _tok().s in ["if", "when"]:
			_fail("`otherwise` comes last. End the conditional with a period first.")
		else:
			_unexpected()


## { on, who }, or null.
func _condition() -> Variant:
	var people := { "I spot": "spot", "I see": "see", "someone": IfOrder.SOMEONE }
	people.merge(_people())
	var who: Variant = _phrase(people, { "them": "them", "him": "them", "her": "them" })
	if error:
		return null
	var on := ""
	if who is String and who in ["spot", "see"]:
		on = who
		who = _person("%s whom?" % ("Spot" if on == "spot" else "See"), true)
	elif who is String:
		who = _referred("Who?")
	elif who == null:
		_fail("Which condition? For example `someone attacks me`, `Bruno is in reach` or `I spot someone`." if _ended()
			else _nobody(_tok().s))
	if error:
		return null
	if on == "":
		var states := TRIGGERS.duplicate()
		if who is int and who == IfOrder.SOMEONE:
			states.erase("is out of sight")
		var found: Variant = _phrase(states)
		if error:
			return null
		if found == null:
			_fail("What about %s? It can be: %s." % ["someone" if who == IfOrder.SOMEONE else _name(who) if who != null else "them",
				", ".join(states.keys())])
			return null
		on = found
	if who == null:
		return null
	if who == Order.THEM:
		_refuse("Use a name here: nobody knows yet who `them` will be.")
		return null
	_them = Order.THEM if who == IfOrder.SOMEONE else who
	return { on = on, who = who }


# People, objects and places

func _people() -> Dictionary:
	var out := {}
	for id in client.roster:
		if id != client.me_id:
			out[client.roster[id].name] = id
	return out


func _name(who: Variant) -> String:
	return client.roster[who].name if client.roster.has(who) else "them"


func _nobody(word: String) -> String:
	return "No one called %s is in this match. In the match: %s." % [word.capitalize(), ", ".join(client.roster.values().map(func(r): return r.name))]


## Whom `them` means, or null.
func _referred(ask: String) -> Variant:
	if _them == NOBODY:
		_refuse(ask + " Name the person first.")
		return null
	return _them


func _person(ask: String, anyone := false) -> Variant:
	var thing := _thing(ask, true, [], anyone)
	return thing.get("who")


## Where someone is, or was when last seen; null, with an error, if that isn't known.
func _where(who: Variant) -> Variant:
	if who != null and client.last_seen.has(who):
		return client.last_seen[who]
	_refuse("You can't walk to `them` here: nobody knows yet who or where they'll be." if who == Order.THEM
		else "You haven't seen %s yet." % _name(who))
	return null


## A person, object or place: { who } or { object } (either with `about`), or { at }.
func _target(ask: String) -> Dictionary:
	_expect(_pos, "x12 y4", true)
	if _tok().kind == "coord":
		return _place()
	var thing := _thing(ask, true, KINDS)
	if thing.has("object"):
		thing.about = thing.object
	elif thing.has("who") and thing.who >= 0:
		thing.about = thing.who
	return thing


func _place() -> Dictionary:
	var at := {}
	for letter in ["x", "y", "h"]:
		if _tok().kind == "coord" and _tok().s[0] == letter:
			at[letter] = float(_tok().s.substr(1))
			_pos += 1
		elif letter != "h":
			_expect(_pos, letter + "4", true)
			_fail("A place needs x and y, like x12 y4.")
			return {}
	return { at = Vector3(at.x, at.get("h", client.floor_height()), at.y) }


## The person or object named next: { who } or { object }, empty with an error (or while only
## suggesting). `kinds`: the kinds of object that fit.
func _thing(ask: String, people: bool, kinds: Array, anyone := false) -> Dictionary:
	var main := {}
	var other := {}
	if people:
		main.merge(_people())
		if _them != NOBODY:
			main["them"] = "them"
		else:
			other["them"] = "them"
		other.merge({ "him": "them", "her": "them" })
	else:
		other.merge(_people())
	(main if anyone else other)["someone"] = IfOrder.SOMEONE
	for k in KINDS:
		(main if kinds.has(k) else other)[k] = k
	if not kinds.is_empty():
		(main if _it else other)["it"] = "it"
		main["nearest"] = "nearest"
	var start := _pos
	var found: Variant = _phrase(main, other)
	if error:
		return {}
	if found == null:
		_unknown(ask, people, kinds)
		return {}
	if found is int:
		if found == IfOrder.SOMEONE and not anyone:
			_fail("`someone` only works in a condition. %s" % ask)
			return {}
		if not people:
			_fail("%s That's a person." % ask)
			return {}
		_them = found if found >= 0 else _them
		return { who = found }
	if found == "them":
		var who: Variant = _referred(ask)
		return { who = who } if who != null else {}
	if found == "it":
		if _it == "":
			_refuse("%s Name the object first." % ask)
			return {}
		return { object = _it }
	if kinds.is_empty():
		_fail("%s That's an object." % ask)
		return {}
	return _object(found, start, kinds)


func _unknown(ask: String, people: bool, kinds: Array) -> void:
	var t := _tok()
	if t.kind != "word":
		_fail(ask)
		return
	if people and client.roster.has(client.me_id) and t.s in [client.roster[client.me_id].name.to_lower(), "me", "myself"]:
		_fail("%s That's you." % ask)
		return
	if kinds.is_empty():
		_fail(_nobody(t.s))
		return
	var named := client.known.keys().filter(func(n): return client.objects[n].handle.to_lower().begins_with(t.s) and client.objects[n].type in kinds) \
		.map(func(n): return client.objects[n].label())
	if named:
		_fail("Say what it is too: %s." % _either(named), named.map(func(l): return [l, _swap(_pos, _pos + 1, l)]))
		return
	var there := client.known.keys().filter(func(n): return client.objects[n].type in kinds).map(func(n): return client.objects[n].label())
	if people:
		there = _people().keys() + there
	_fail("Nothing called `%s` that you know of. %s" % [t.s, "You know: %s." % ", ".join(there) if there else "You haven't seen anything to name yet."])


## The object of a kind (or `nearest` and a kind) that is named next.
func _object(kind: String, start: int, kinds: Array) -> Dictionary:
	var nearest := kind == "nearest"
	if nearest:
		var words := {}
		for k in kinds:
			words[k] = k
		var which: Variant = _phrase(words)
		if error:
			return {}
		if which == null:
			_fail("Nearest what? %s, for example." % kinds[0].capitalize())
			return {}
		kind = which
	var mine := client.known.keys().filter(func(n): return client.objects[n].type == kind)
	var by_label := func(names: Array) -> Array: return names.map(func(n): return client.objects[n].label())
	if nearest:
		if mine.is_empty():
			_refuse("You haven't seen a %s yet." % kind)
			return {}
		mine.sort_custom(func(a, b): return _gap(client.objects[a]) < _gap(client.objects[b]))
		_it = mine[0]
		return { object = _it }
	var after_kind := _pos
	var names := {}
	for n in mine:
		names[client.objects[n].handle] = n
	if _tok(1).kind == "num" and _tok().kind == "word":
		var i := int(_tok(1).s)
		if i > 0 and i < WorldBuilder.ROMAN.size():
			_tokens[_pos + 1].s = WorldBuilder.ROMAN[i].to_lower()
			_tokens[_pos + 1].kind = "word"
	var named: Variant = _phrase(names)
	if error:
		return {}
	if named != null:
		_it = named
		return { object = named }
	var t := _tok()
	var goes_on := ["then", "while", "until", "from", "in", "within", "if", "when", "otherwise", "and", "leave", "put"]
	if t.kind == "word" and not goes_on.any(func(w): return w.begins_with(t.s)):
		_fail("You don't know a %s called `%s`.%s" % [kind, t.s, " You know: %s." % ", ".join(by_label.call(mine)) if mine else ""],
			by_label.call(mine).map(func(l): return [l, _swap(start, _pos + 1, l)]))
		return {}
	var seen := mine.filter(func(n): return client.in_sight.has(n))
	if seen.size() == 1:
		_it = seen[0]
		return { object = _it }
	var choices := seen if seen else mine
	choices.sort_custom(func(a, b): return _gap(client.objects[a]) < _gap(client.objects[b]))
	var labels: Array = by_label.call(choices)
	if labels.is_empty():
		_refuse("You haven't seen a %s yet." % kind)
	else:
		_refuse("%s %s?" % ["Which %s:" % kind if seen else "No %s in sight. Do you mean" % kind,
			_either(choices.map(func(n): return "%s (%.0f m)" % [client.objects[n].label(), _gap(client.objects[n])]))],
			labels.map(func(l): return [l, _swap(start, after_kind, l)]))
	return {}
