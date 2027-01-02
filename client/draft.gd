class_name Draft
extends RefCounted

## The orders being sketched, as steps the server understands. A conditional is one step holding its
## branches and `otherwise`; while one is open (always the last step), new steps go into the section
## at the cursor.

const OTHERWISE := -1

var steps: Array[Dictionary] = []
## The conditional being written, or empty.
var open := {}
## The section new steps go into: a branch index, or OTHERWISE.
var cursor := OTHERWISE


func is_open() -> bool:
	return not open.is_empty()


func in_branch() -> bool:
	return is_open() and cursor != OTHERWISE


## The list new steps go into.
func current() -> Array:
	if not is_open():
		return steps
	return open.otherwise if cursor == OTHERWISE else open.branches[cursor].steps


func add(step: Dictionary) -> void:
	current().append(step)


## Opens a branch, and the conditional if none is open.
func add_if(condition: Dictionary) -> void:
	if not is_open():
		open = { type = "if", branches = [], otherwise = [] }
		steps.append(open)
	open.branches.append({ when = [condition], steps = [] })
	cursor = open.branches.size() - 1


func add_and(condition: Dictionary) -> void:
	open.branches[cursor].when.append(condition)


## Closes the conditional. With no `otherwise`, the character waits for a trigger.
func done() -> void:
	if open.otherwise.is_empty():
		open.otherwise.append({ type = "wait", seconds = INF })
	open = {}


## Erases the last thing sketched. A closed conditional opens again and loses its last piece; an
## empty section loses its conditions, then goes.
func undo() -> void:
	if not is_open():
		if steps.is_empty() or steps[-1].type != "if" or is_until(steps[-1]):
			steps.pop_back()
			return
		open = steps[-1]
		cursor = OTHERWISE
	if not current().is_empty():
		current().pop_back()
		return
	if cursor == OTHERWISE:
		cursor = open.branches.size() - 1
		if not current().is_empty():
			current().pop_back()
			return
	var branch: Dictionary = open.branches[cursor]
	if branch.when.size() > 1:
		branch.when.pop_back()
		return
	open.branches.remove_at(cursor)
	cursor = open.branches.size() - 1
	if open.branches.is_empty():
		steps.pop_back()
		open = {}


## A step that runs orders until something happens, and does nothing about it.
static func is_until(st: Dictionary) -> bool:
	return st.type == "if" and st.branches.size() == 1 and st.branches[0].steps.is_empty()


## The draft as it is now, for restore().
func copy() -> Dictionary:
	return { steps = steps.duplicate(true), is_open = is_open(), cursor = cursor }


func restore(from: Dictionary) -> void:
	steps.assign(from.steps)
	open = steps[-1] if from.is_open else {}
	cursor = from.cursor


func clear() -> void:
	steps.clear()
	open = {}


## The steps that run before the next one added, as if no trigger fires.
func before() -> Array:
	return flat(steps.slice(0, -1)) + current() if is_open() else flat(steps)


static func flat(list: Array) -> Array:
	var out := []
	for st in list:
		if st.type == "if":
			out.append_array(st.otherwise)
		else:
			out.append(st)
	return out


## The steps to send, without what only the view uses.
func message() -> Array:
	return _clean(steps)


static func _clean(list: Array) -> Array:
	var out := []
	for st in list:
		var copy: Dictionary = st.duplicate()
		for key in ["path", "ends", "plus", "chance"]:
			copy.erase(key)
		if st.type == "if":
			copy.otherwise = _clean(st.otherwise)
			copy.branches = st.branches.map(func(b): return { when = b.when, steps = _clean(b.steps) })
		out.append(copy)
	return out
