class_name Chances

## Chances of success as the player sees them: a percentage whose colour shifts from high through
## middling to low. The green is paler than the red, so they stay apart with colour blindness.

const STOPS := [[0.25, Color("ff4a4a")], [0.55, Color("f5cf45")], [0.85, Color("62e6a8")]]


static func color(chance: float) -> Color:
	if chance <= STOPS[0][0]:
		return STOPS[0][1]
	for i in range(1, STOPS.size()):
		if chance <= STOPS[i][0]:
			return STOPS[i - 1][1].lerp(STOPS[i][1], inverse_lerp(STOPS[i - 1][0], STOPS[i][0], chance))
	return STOPS[-1][1]


static func text(chance: float) -> String:
	return "%d%%" % roundi(chance * 100.0)


## Notes on each step that can fail its chance, and returns the chance that they all work. Of a
## conditional's sections only one runs in the end, so it counts as their average. `penalty`: of the
## conditional these steps are in. `who`: whom its condition names, for `them` and for blocks.
static func rate(steps: Array, client: GameClient, penalty := 0, who := Order.THEM) -> float:
	var all := 1.0
	for st in steps:
		if st.get("type") == "if":
			all *= _rate_if(st, client)
		elif st.has("action"):
			var chance := client.chance_of(st, maxi(penalty, st.get("penalty", 0)), who)
			if chance >= 0.0 and not st.get("past", false):
				st.chance = chance
				all *= chance
			else:
				st.erase("chance")
	return all


static func _rate_if(st: Dictionary, client: GameClient) -> float:
	var conditions := 0
	for b in st.branches:
		conditions += b.when.size()
	var penalty := IfOrder.PENALTY * conditions
	var sum := rate(st.otherwise, client, penalty)
	if Draft.is_until(st):
		return sum
	for b in st.branches:
		sum += rate(b.steps, client, penalty, b.when[-1].who)
	return sum / (st.branches.size() + 1)
