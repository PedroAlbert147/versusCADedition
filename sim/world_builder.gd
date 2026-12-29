class_name WorldBuilder

## Map (x, y) on the ground becomes 3D (x, z); height is 3D y.

const CHUNK_SIZE := 16.0
const LAYER_MOVEMENT := 1
const LAYER_SIGHT := 2
## Movement blockers that can change (doors): kept out of the navmesh.
const LAYER_DYNAMIC := 4
## Pieces that can be acted on, whatever their state.
const LAYER_PICK := 8
## Pieces that block movement in some state (doors): the navmesh always treats them as closed.
const LAYER_NAV_BLOCK := 16

## Names for objects a player can act on, one list per kind (see _give_names).
const HANDLES := ["Axel", "Berg", "Cypher", "Dozer", "Ellster", "Flux", "Ghost", "Hamann", "Ion", "Jax",
	"Kid", "Link", "Maggie", "Neo", "Onyx", "Proxy", "Quark", "Roland", "Soren", "Tyndall", "Umbra",
	"Vector", "Wick", "Xeno", "Yen", "Zee"]
const ROMAN := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

static var _types := {}


static func piece_types() -> Dictionary:
	if _types.is_empty():
		_types = JSON.parse_string(FileAccess.get_file_as_string("res://data/pieces.json"))
	return _types


## Builds the 3D collision world from a map's pieces, grouped by chunk; fills `objects` by name.
static func build(map: Node, parent: Node3D, objects := {}) -> Dictionary:
	var chunks := {}
	for piece in pieces(map):
		var m := piece.metres()
		var key := Vector2i(floori(m.x / CHUNK_SIZE), floori(m.y / CHUNK_SIZE))
		if not chunks.has(key):
			var chunk := Node3D.new()
			chunk.name = "Chunk_%d_%d" % [key.x, key.y]
			parent.add_child(chunk)
			chunks[key] = chunk
		var obj := WorldObject.from_piece(piece)
		obj.body = _body(piece, m)
		obj.body.collision_layer = obj.layer()
		obj.body.set_meta("object", obj.name)
		chunks[key].add_child(obj.body)
		objects[obj.name] = obj
	_give_names(objects)
	return chunks


## Names every object that can be acted on, the same for everyone since it depends only on the map.
## Handed out scrambled, so a name doesn't tell how many there are; repeats get a numeral.
static func _give_names(objects: Dictionary) -> void:
	var kinds := {}
	for obj: WorldObject in objects.values():
		if obj.usable():
			kinds.get_or_add(obj.type, []).append(String(obj.name))
	for kind in kinds:
		var list: Array = kinds[kind]
		list.sort()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:%s" % [kind, ",".join(list)])
		var pool := HANDLES.duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var other: String = pool[j]
			pool[j] = pool[i]
			pool[i] = other
		for i in list.size():
			var round_no := floori(float(i) / pool.size())
			var numeral: String = ROMAN[round_no] if round_no < ROMAN.size() else str(round_no)
			objects[list[i]].handle = (pool[i % pool.size()] + " " + numeral).strip_edges()


static func pieces(node: Node) -> Array[Piece]:
	var found: Array[Piece] = []
	for child in node.get_children():
		if child is Piece:
			found.append(child)
		found.append_array(pieces(child))
	return found


static func _body(piece: Piece, m: Vector2) -> StaticBody3D:
	var t: Dictionary = piece_types()[piece.type]
	var body := StaticBody3D.new()
	body.name = piece.name
	body.collision_mask = 0
	body.set_meta("type", piece.type)
	body.set_meta("material", t.get("material", ""))
	body.set_meta("base", piece.base)
	body.position = Vector3(m.x, piece.base, m.y)
	body.rotation.y = -piece.rotation
	var shape := CollisionShape3D.new()
	var h := piece.top - piece.base
	if t.get("shape") == "ramp":
		var hx := piece.size.x / 2
		var hz := piece.size.y / 2
		var ramp := ConvexPolygonShape3D.new()
		ramp.points = PackedVector3Array([
			Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(-hx, 0, hz), Vector3(hx, 0, hz),
			Vector3(hx, h, -hz), Vector3(hx, h, hz),
		])
		shape.shape = ramp
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(piece.size.x, h, piece.size.y)
		shape.shape = box
		shape.position.y = h / 2
	body.add_child(shape)
	return body
