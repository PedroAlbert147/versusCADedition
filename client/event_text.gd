class_name EventText

## Debug text for a presentation event. Animations and sounds will read the same events.

static func text(e: Dictionary, roster: Dictionary) -> String:
	var who := name_of(e.actor, roster)
	match e.kind:
		"walk": return "%s walks" % who
		"arrive": return "%s arrives" % who
		"cant_reach": return "%s can't get there" % who
		"blocked": return "%s is blocked" % who
		"wait": return "%s waits (decision timer)" % who
		"sees": return "%s sees %s" % [who, name_of(e.target, roster)]
		"loses_sight": return "%s loses sight of %s" % [who, name_of(e.target, roster)]
		"refused": return "%s can't go there" % who
		"interrupted":
			if e.why == "sight":
				return "%s stops: sees %s" % [who, name_of(e.target, roster)]
			return "%s is interrupted (%s)" % [who, e.why]
		"triggered": return "%s reacts: if %s" % [who, e.trigger]
		"acts": return "%s: %s %s" % [who, e.action, e.object] if e.object else "%s: %s" % [who, e.action]
		"attack":
			var whom := name_of(e.target, roster)
			match e.result:
				"hit": return "%s's %s hits %s: %s (%d)" % [who, e.action, whom, e.part, e.attack]
				"blocked": return "%s %s %s's %s (%d vs %d)%s" % [whom, e.defended_with + "s", who, e.action, e.defence, e.attack,
					", %s cut" % e.cut if e.has("cut") else ""]
				"missed": return "%s's %s misses %s (natural 1)" % [who, e.action, whom]
			return "%s's %s: %s out of reach" % [who, e.action, whom]
		"cant_act": return "%s can't %s %s: %s" % [who, e.action, e.object, e.why]
		"searched":
			var found: Array = e.found
			return "%s searches %s: %s" % [who, e.object, ", ".join(found) if found else "nothing"]
		"swapped":
			var parts := []
			if e.took: parts.append("takes " + ", ".join(e.took))
			if e.left: parts.append("leaves " + ", ".join(e.left))
			if e.no_room: parts.append("no room for " + ", ".join(e.no_room))
			if e.missing: parts.append("%d gone" % e.missing.size())
			return "%s %s" % [who, "; ".join(parts) if parts else "changes nothing"]
		"collapses": return "%s collapses" % who
		"wakes": return "%s comes round" % who
		"checked": return "%s checks %s: %s" % [who, _whom(e, roster), "; ".join(e.found)]
		"bandaged": return "%s bandages %s: %s" % [who, _whom(e, roster), e.part if e.part else "nothing to bandage"]
		"treated":
			var how: String = "nothing to treat" if not e.has("worked") else e.part + (", it holds" if e.worked else ", it got worse")
			return "%s treats %s: %s" % [who, _whom(e, roster), how]
		"hears": return "%s hears %s%s" % [who, e.sound, " (muffled)" if e.muffled else ""]
	return "%s: %s" % [who, e.kind]


static func _whom(e: Dictionary, roster: Dictionary) -> String:
	return "themselves" if e.target == e.actor else name_of(e.target, roster)


static func name_of(id: int, roster: Dictionary) -> String:
	return roster[id].name if roster.has(id) else "someone"
