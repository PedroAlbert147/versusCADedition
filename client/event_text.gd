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
		"hears": return "%s hears %s%s" % [who, e.sound, " (muffled)" if e.muffled else ""]
	return "%s: %s" % [who, e.kind]


static func name_of(id: int, roster: Dictionary) -> String:
	return roster[id].name if roster.has(id) else "someone"
