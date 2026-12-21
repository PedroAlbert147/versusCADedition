class_name Items

## Items are data (data/items.json). An item in the world is { id, type }. A character carries
## items in the pockets of what they wear and in their hands (one item, any size). A pocket has
## room by its size; an item takes room by its size and fits no pocket smaller than itself.
## Weight is capped by Force.

const KG_PER_FORCE := 5.0

static var _data := {}
static var _next_id := 1


static func all() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	return _data


static func info(item: Dictionary) -> Dictionary:
	return all().items[item.type]


static func label(item: Dictionary) -> String:
	return info(item).label


static func room(size: String) -> int:
	return int(all().room[size])


static func make(type: String) -> Dictionary:
	_next_id += 1
	return { id = _next_id, type = type }


## Loot found in a container on its first search (the rulebook's rule): the number of items is
## round((Luck modifier + d20 / 2) / 2); each is drawn by a d9 from a tier, then evenly in it.
static func generate(rng: RandomNumberGenerator, luck: int) -> Array:
	var n := roundi(((luck - 4) + rng.randi_range(1, 20) / 2.0) / 2.0)
	var out := []
	for i in maxi(n, 0):
		var roll := rng.randi_range(1, 9)
		var tier := ""
		for t in all().tiers:
			if roll >= all().tiers[t][0] and roll <= all().tiers[t][1]:
				tier = t
		var pool: Array = all().items.keys().filter(func(k): return all().items[k].tier == tier)
		out.append(make(pool[rng.randi_range(0, pool.size() - 1)]))
	return out


## The pockets of a set of worn clothes, empty.
static func pockets_of(worn: Array) -> Array:
	var out := []
	for c in worn:
		for p in all().clothing[c].pockets:
			out.append({ name = p.name, size = p.size, items = [] })
	return out


static func used(pocket: Dictionary) -> int:
	var n := 0
	for item in pocket.items:
		n += room(info(item).size)
	return n


static func weight(items: Array) -> float:
	var kg := 0.0
	for item in items:
		kg += info(item).weight
	return kg
