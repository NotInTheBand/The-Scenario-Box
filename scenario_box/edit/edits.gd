extends RefCounted
## Every change to an open scenario, one after the other, with undo and redo. The windows and the walk view share one of these,
## and nothing changes the scenario in another way. docs/map.md has the list of calls.
##
## A step remembers, for each place in the scenario it touched, what was there before and what is there afterwards. It is plain
## data, so it can be kept while the scenario is tried in a battle.

## Ids that are new, different or gone. `entry(id)` is null for those that are gone. Other parts are named by their way: "map.code".
signal changed(ids: Array)
## Something goes by another name, also when that is undone or done again. For files beside the scenario that name it.
signal renamed(part: String, from: String, to: String)

const MOST_STEPS := 200
const ONE_NAME := ["groups", "sides", "seats", "people", "lists"]
const WHOLE := ["briefing", "lists", "radio", "gods_eye"]      # parts that mentions.gd names as a whole

var scenario := {}
var why := ""               # why the last call did nothing

var mentions                # mentions.gd, for used_by() and for renaming what others name. Set it after setup().

var _data                   # map_data.gd
var _done := []             # steps: {"id", "text", "by", "request", "touched": [{"path", "had", "was", "has", "now"}], "orders": [{"path", "was", "now", "before"}]}
var _undone := []
var _open := {}             # the step being made
var _open_text := ""        # what the first call inside it would have been called
var _own := false           # opened by a call of ours, not by begin()
var _count := 0
var _saved := 0             # the id of the step that was last when it was saved
var _base := 0              # the id of the last step that was forgotten, because there were too many
var _uses := {}             # id -> who names it, as mentions.gd says it. Only for the frame in which it was asked, and until something changes
var _uses_from := -1        # that frame


func setup(map_data, the_scenario: Dictionary) -> void:
	_uses_from = -1
	_data = map_data
	scenario = the_scenario
	_done = []
	_undone = []
	_open = {}
	_count = 0
	_saved = 0
	_base = 0


# --- Looking

func entry(id: String):
	return _data.entry_in(scenario, id)


func ids(layer := "") -> Array:
	var out := []
	for l in ([layer] if layer != "" else _data.layers()):
		for n in _data.layer_in(scenario, l):
			out.append(_data.id_of(l, str(n)))
	return out


## These, and everything that belongs to the same piece.
func with_parts(some: Array) -> Array:
	var parts := {}
	for id in some:
		var e = entry(id)
		if e != null and e.get("part_of") is String:
			parts[e.part_of] = true
	var out := some.duplicate()
	if not parts.is_empty():
		for id in ids():
			var e = entry(id)
			if e != null and not id in out and e.get("part_of") is String and parts.has(e.part_of):
				out.append(id)
	return out


## The smallest turn, in degrees, that all of these can make: buildings, cars and trucks stand square to the map.
func turn_step(some: Array) -> int:
	return 90 if some.any(func(id: String) -> bool:
		var e = entry(id)
		return e is Dictionary and _data.fields_of(_data.split(id)[0], e).get("facing", {}).get("step") == 90) else 1


# --- One thing

func add(layer: String, new_entry: Dictionary, name := "") -> String:
	if not _may_add(layer):
		return ""
	if name != "" and (not _is_name(name) or _data.layer_in(scenario, layer).has(name)):
		return _no("There is already something called \"%s\", or this can't be a name." % name.left(60), "")
	var e: Dictionary = _plain(new_entry)
	if name == "":
		name = _free_name(layer, e.get("kind") if e.get("kind") is String else "")
	var id: String = _data.id_of(layer, name)
	_step("Add: %s" % _called(layer, e).to_lower())
	_put(id, e)
	_step_over([id])
	return id


## null takes a field away.
func change(id: String, fields: Dictionary) -> bool:
	var e = _here(id)
	if e == null:
		return false
	_step("Change: %s" % _called(_data.split(id)[0], e).to_lower())
	e = e.duplicate(true)
	for f in fields:
		if fields[f] == null:
			e.erase(f)
		else:
			e[f] = _plain(fields[f])
	_put(id, e)
	_step_over([id])
	return true


func remove(some: Array) -> bool:
	var good := _movable(some)
	if good.is_empty():
		return false
	_step(_count_text("Delete", good))
	for id in good:
		_put(id, null)
	_step_over(good)
	return true


## Everything that names it is changed with it, in the same step.
func rename(id: String, name: String) -> String:
	if id.begins_with("lists."):
		return _rename_list(id.trim_prefix("lists."), name)
	var parts: Array = _data.split(id)
	var e = _here(id)
	if e == null or parts[1] == name:
		return "" if e == null else id
	if parts[0] in _data.SCENARIO_LAYERS and mentions == null:
		return _no("Other parts of the scenario use this name, so it can't be changed here.", "")
	if not _is_name(name):
		return _no("Names are small letters, digits and _, and begin with a letter.", "")
	var layer: Dictionary = _data.layer_in(scenario, parts[0])
	if layer.has(name):
		return _no("There is already something called \"%s\"." % name, "")
	if _is_shared(parts[0], name):
		return ""
	var to: String = _data.id_of(parts[0], name)
	var index := layer.keys().find(parts[1])
	_step("Rename to %s" % name)
	var others := _rename_mentions(id, name) if parts[0] in _data.SCENARIO_LAYERS else []
	e = entry(id)
	_put(id, null)
	_put(to, e, index)
	_rename_on_desk(id, to)
	_note_name(parts[0], parts[1], name)
	others.erase(id)
	_step_over([id, to] + others)
	return to


## Whatever names something that isn't there any more names this one of the same kind from now on. How many entries that changed.
func point_to(lost: String, other: String) -> int:
	if mentions == null or _here(lost) != null or _here(other) == null:
		return 0
	_step("Choose another for %s" % _data.split(lost)[1])
	var changed_ones := _rename_mentions(lost, _data.split(other)[1])
	_step_over(changed_ones)
	return changed_ones.size()


# An order or a condition says only "guard". So a group, a side, a seat, a person and a list may not come to share a name.
func _is_shared(part: String, name: String) -> bool:
	for other in ONE_NAME if part in ONE_NAME else []:
		if other != part and scenario.get(other) is Dictionary and scenario[other].has(name):
			_no("\"%s\" is already the name of something in \"%s\", and triggers couldn't tell the two apart." % [name, other], "")
			return true
	return false


# A list of groups is no entry with fields, so it has no layer.
func _rename_list(old: String, name: String) -> String:
	var lists = scenario.get("lists")
	if not lists is Dictionary or not lists.has(old):
		return _no("There is no list called \"%s\"." % old.left(60), "")
	if old == name:
		return "lists." + old
	if mentions == null:
		return _no("Other parts of the scenario use this name, so it can't be changed here.", "")
	if not _is_name(name):
		return _no("Names are small letters, digits and _, and begin with a letter.", "")
	if lists.has(name):
		return _no("There is already something called \"%s\"." % name, "")
	if _is_shared("lists", name):
		return ""
	_step("Rename to %s" % name)
	var others := _rename_mentions("lists." + old, name)
	var groups = lists[old]
	var index: int = lists.keys().find(old)
	_put_at(["lists", old], null)
	_put_at(["lists", name], groups, index)
	_note_name("lists", old, name)
	_step_over(["lists." + old, "lists." + name] + others)
	return "lists." + name


## Who names this one: [{"id", "spot"}], see mentions.gd.
func used_by(id: String) -> Array:
	if mentions == null:
		return []
	# A list asks for each of its entries, and going through the scenario anew each time took seconds with 70 talks.
	if _uses_from != Engine.get_process_frames():
		_uses_from = Engine.get_process_frames()
		_uses = {}
		for m: Dictionary in mentions.of(scenario):
			_uses.get_or_add(m.to, []).append(m)
	return _uses.get(id, []).duplicate()


func _rename_mentions(id: String, name: String) -> Array:
	var changed_ones := {}
	var all := used_by(id)
	all.reverse()                   # from the back, so that places inside a text stay right
	for m in all:
		if not changed_ones.has(m.id):
			changed_ones[m.id] = _own_copy(scenario.get(m.id) if m.id in WHOLE else entry(m.id))
		var spot := _spot_of(m.spot)
		var into = _inside(changed_ones[m.id], spot.slice(0, -1))
		if m.get("key") == true:
			var before: Dictionary = into.duplicate()
			into.clear()
			for key in before:
				into[name if key == spot[-1] else key] = before[key]
		elif m.has("from"):
			var text: String = into[spot[-1]]
			into[spot[-1]] = text.left(m.from) + name + text.substr(m.from + m.letters)
		else:
			into[spot[-1]] = name
	for other in changed_ones:
		if other in WHOLE:
			_put_at([other], changed_ones[other])
		else:
			_put(other, changed_ones[other])
	return changed_ones.keys()


# Where the maker put the nodes of a trigger.
func _rename_on_desk(id: String, to: String) -> void:
	var nodes = _get_at(["desk", "nodes"])
	if nodes is Dictionary and nodes.has(id):
		var spots = nodes[id]
		_put_at(["desk", "nodes", id], null)
		_put_at(["desk", "nodes", to], spots)
	# And which voice a person had in a voice program.
	var voice = _get_at(["desk", "voices", "names", id.get_slice(".", 1)]) if id.begins_with("people.") else null
	if voice != null:
		_put_at(["desk", "voices", "names", id.get_slice(".", 1)], null)
		_put_at(["desk", "voices", "names", to.get_slice(".", 1)], voice)
	# And whose clips are whose.
	var whose = _get_at(["desk", "voices", "who"]) if id.begins_with("people.") else null
	for file in whose if whose is Dictionary else {}:
		if whose[file] is String and whose[file] == id.get_slice(".", 1):
			_put_at(["desk", "voices", "who", file], to.get_slice(".", 1))


# --- Inside one entry. A spot is "do.1.then.0.place", with numbers for the lines of a list, from 0.

## Writes there. The number after the last line of a list adds one. With `insert`, what is there moves on instead of going.
func put_in(id: String, spot: String, value, insert := false) -> bool:
	return _in_entry(id, "Change: %s", func(e): return _write_in(e, _spot_of(spot), _plain(value), insert))


func take_out(id: String, spot: String) -> bool:
	return _in_entry(id, "Change: %s", func(e): return _take_from(e, _spot_of(spot)))


## Moves a line of a list to before what is at `to` now, also into another list.
func move_in(id: String, from: String, to: String) -> bool:
	var a := _spot_of(from)
	var b := _spot_of(to)
	return _in_entry(id, "Change: %s", func(e):
		var value = _inside(e, a)
		if value == null or not a[-1] is int or not b[-1] is int:
			return false
		if b.size() >= a.size() and b.slice(0, a.size()) == a:
			return a == b           # into itself
		if not _take_from(e, a):
			return false
		var level := a.size() - 1
		if b.size() > level and b.slice(0, level) == a.slice(0, -1) and b[level] is int and b[level] > a[-1]:
			b[level] -= 1
		return _write_in(e, b, value, true))


func _in_entry(id: String, text: String, how: Callable) -> bool:
	var e = _here(id)
	if e == null:
		return false
	var made: Dictionary = _own_copy(e)
	if not how.call(made):
		return _no("There is no such spot in %s." % id.left(80), false)
	_step(text % _called(_data.split(id)[0], e).to_lower())
	_put(id, made)
	_step_over([id])
	return true


func _spot_of(text: String) -> Array:
	return Array(text.split(".", false)).map(func(p: String): return int(p) if p.is_valid_int() else p)


func _inside(here, spot: Array):
	for step in spot:
		if here is Array and step is int:
			here = here[step] if step >= 0 and step < here.size() else null
		else:
			here = here.get(str(step)) if here is Dictionary else null
	return here


func _write_in(e: Dictionary, spot: Array, value, insert: bool) -> bool:
	if spot.is_empty():
		return false
	var into = _inside(e, spot.slice(0, -1))
	var last = spot[-1]
	if into is Dictionary and not into.is_read_only():
		into[str(last)] = value
		return true
	if not into is Array or not last is int or last < 0 or last > into.size():
		return false
	if insert or last == into.size():
		into.insert(last, value)
	else:
		into[last] = value
	return true


func _take_from(e: Dictionary, spot: Array) -> bool:
	if spot.is_empty() or _inside(e, spot) == null:
		return false
	var into = _inside(e, spot.slice(0, -1))
	if into is Array:
		into.remove_at(spot[-1])
	else:
		into.erase(str(spot[-1]))
	return true


# --- Several things

func move(some: Array, by: Vector2) -> bool:
	return _all("Move", some, func(layer, e): return _data.placed(layer, e, by))


## Clockwise. With buildings, cars or trucks among them, only by quarters.
func turn(some: Array, degrees: float, around: Vector2) -> bool:
	degrees = snappedf(degrees, turn_step(some))
	return _all("Turn", some, func(layer, e): return _data.placed(layer, _data.placed(layer, e, -around), around, degrees))


## Left and right change places.
func mirror(some: Array, around: Vector2) -> bool:
	return _all("Mirror", some, func(layer, e): return _data.placed(layer, _data.placed(layer, e, -around), around, 0.0, true))


# --- Points of a line or an outline

func set_point(id: String, i: int, p: Vector2) -> bool:
	return _points("Move a point", id, i, 0, func(list): list[i] = _data.to_data(p, false))


## Before point `i`. With `i` as large as the number of points, at the end.
func add_point(id: String, i: int, p: Vector2) -> bool:
	return _points("Add a point", id, i, 1, func(list): list.insert(i, _data.to_data(p, false)))


func remove_point(id: String, i: int) -> bool:
	var e = entry(id)
	var least := 3 if e != null and e.has("outline") else int(_data.about(_data.split(id)[0], e).get("least_points", 2)) if e != null else 2
	for key in _data.LINES:
		if e != null and e.get(key) is Array and e[key].size() <= least:
			return _no("It needs at least %d points. Delete the whole thing instead." % least, false)
	return _points("Delete a point", id, i, 0, func(list): list.remove_at(i))


# --- Layers of the land, and anything else

## The layer as the map code makes it becomes part of the scenario, so that it can be drawn on. Without a survey it begins empty.
func take_over(layer: String, survey := {}) -> bool:
	if not _is_country(layer):
		return _no("Only layers of the land come from the map code.", false)
	if _data.is_drawn(_map(), layer):
		return _no("This layer is drawn already.", false)
	var name := layer.trim_prefix("country.")
	var from = survey.get("country", {}).get(name, {}) if survey.get("country", {}) is Dictionary else {}
	_step("Draw %s" % str(_data.about(layer).get("many", name)).to_lower())
	if not _map().get("country") is Dictionary:
		_put_at(["map", "country"], {})
	var rounded := {}
	for n in from:
		rounded[n] = _data.rounded(from[n])
	_put_at(["map", "country", name], _plain(rounded))
	_step_over(ids(layer) + ["map.country." + name])
	return true


func give_back(layer: String) -> bool:
	if not _is_country(layer) or not _data.is_drawn(_map(), layer):
		return _no("This layer comes from the map code already.", false)
	var gone := ids(layer)
	var name := layer.trim_prefix("country.")
	_step("%s from the map code" % _data.about(layer).get("many", name))
	if _map().country.size() == 1:
		_put_at(["map", "country"], null)
	else:
		_put_at(["map", "country", name], null)
	_step_over(gone + ["map.country." + name])
	return true


## Any other part of the scenario, such as ["map", "code"] or ["title"]. null takes it away.
func set_part(path: Array, value) -> bool:
	var here = scenario
	for i in path.size() - 1:
		here = here.get(path[i]) if here is Dictionary else null
	if path.is_empty() or not here is Dictionary:
		return _no("There is no such part.", false)
	_step("Change: %s" % str(path[-1]).replace("_", " "))
	_put_at(path, _plain(value))
	_step_over([".".join(path.map(func(p): return str(p)))])
	return true


## Puts the entries of a part in this order. Those that aren't named come last, as they were.
func sort_part(part: String, names: Array) -> void:
	var all = scenario.get(part)
	if not all is Dictionary:
		return
	var wanted: Array = names.filter(func(n): return all.has(n))
	wanted += all.keys().filter(func(n): return not n in wanted)
	if wanted == all.keys():
		return
	var sorted := {}
	for n in wanted:
		sorted[n] = all[n]
	_step("Change: %s" % part.replace("_", " "))
	_open["sorted"] = true
	_put_at([part], sorted)
	_step_over([part])


# --- Pieces

## A copy of these as a piece, measured from their middle. The side that most of them belong to becomes "own".
func copy(some: Array) -> Dictionary:
	var area := Rect2()
	var sides := {}
	var good := []
	for id in some:
		var e = entry(id)
		var layer: String = _data.split(id)[0] if e != null else ""
		if e == null or layer in _data.SCENARIO_LAYERS or layer == "changes":
			continue
		var b: Rect2 = _data.bounds_of(layer, e)
		area = b if good.is_empty() else area.merge(b)
		good.append(id)
		if e.get("side") is String:
			sides[e.side] = sides.get(e.side, 0) + 1
	if good.is_empty():
		return _no("There is nothing here that a piece can hold.", {})
	var order := sides.keys()
	order.sort_custom(func(a, b): return sides[a] > sides[b])
	var piece := {"format": 1, "name": "Piece"}
	if not order.is_empty():
		piece["sides"] = {"own": order[0]}
		if order.size() > 1:
			piece.sides["enemy"] = order[1]
	for id in good:
		var parts: Array = _data.split(id)
		var e: Dictionary = _data.rounded(_data.placed(parts[0], entry(id), -area.get_center().round()))
		e.erase("part_of")
		e.erase("locked")
		if e.has("side"):
			e["side"] = "own" if order.is_empty() or _same(e.side, order[0]) else "enemy"
		var into := piece
		for step in parts[0].split("."):
			if not into.has(step):
				into[step] = {}
			into = into[step]
		into[parts[1]] = e
	return piece


## Puts the things of a piece on the map: mirrored first, then turned clockwise. `sides` says who "own" and "enemy" are here.
## Only for a piece that pieces.gd found good, or that copy() made.
func place(piece: Dictionary, at: Vector2, degrees := 0.0, mirrored := false, sides := {}) -> Array:
	var todo := []
	for layer in _data.layers():
		var things: Dictionary = _data.layer_in({"map": piece}, layer)
		if not things.is_empty() and not _may_add(layer):
			return []
		for n in things:
			todo.append([layer, n, things[n]])
	if todo.is_empty():
		return _no("This piece is empty.", [])
	if todo.any(func(t): return t[0] == "buildings"):
		degrees = snappedf(degrees, 90.0)
	var who := _sides_for(piece, sides)
	_step("Place: %s" % str(piece.get("name", "piece")).left(40))
	var part := ""
	if todo.size() > 1:
		var used := {}
		for id in ids():
			var e = entry(id)
			if e != null and e.has("part_of"):
				used[e.part_of] = true
		part = _numbered(_as_name(str(piece.get("name", "piece"))), used)
	var out := []
	for t in todo:
		var e: Dictionary = _data.placed(t[0], _plain(t[2]), at, degrees, mirrored)
		if part != "":
			e["part_of"] = part
		if e.has("side"):
			if who.has(e.side):
				e["side"] = who[e.side]
			else:
				e.erase("side")
		var id: String = _data.id_of(t[0], _free_name(t[0], e.get("kind") if e.get("kind") is String else "", str(t[1])))
		_put(id, e)
		out.append(id)
	_step_over(out)
	return out


# --- Steps

## Everything until finish() becomes one step. A step that is still open is finished first. `by` says who makes it, "maker" or
## "claude", and steps with the same `request` belong to one wish.
func begin(text := "", by := "maker", request := 0) -> void:
	if not _open.is_empty():
		finish()
	_own = false
	_open_text = ""
	_open = {"text": text, "touched": [], "orders": [], "by": by, "request": request}


## Whether a step is being made that isn't finished, as while something is dragged.
func is_under_way() -> bool:
	return not _open.is_empty() and not _own


func finish() -> void:
	if _open.is_empty():
		return
	var step := _open
	_open = {}
	_own = false
	# While something is dragged, nothing is rounded: many small steps would add up to a wrong place.
	for t in step.touched:
		var layer := _layer_of(t.path)
		var value = _get_at(t.path)
		if layer != "" and value is Dictionary:
			value = _data.rounded(value)
			_set_at(t.path, value)
	# Either all of it is kept or nothing: what looks unchanged may stand in what was remembered of a whole layer.
	var changes: bool = step.get("sorted", false)          # the same entries in another order are equal, but not unchanged
	for t in step.touched:
		t["has"] = _has_at(t.path)
		t["now"] = _own_copy(_get_at(t.path))
		changes = changes or t.has != t.had or not _same(t.now, t.was)
	for o in step.orders:
		o["now"] = _names_at(o.path)
	if not changes:
		for o in step.orders:
			_in_order(o.path, o.was)
		return
	_count += 1
	_done.append({"id": _count, "text": step.text if step.text != "" else _open_text, "touched": step.touched, "orders": step.orders,
		"by": step.get("by", "maker"), "request": step.get("request", 0)}.merged({"names": step.names} if step.has("names") else {}))
	if _done.size() > MOST_STEPS:
		_base = _done.pop_front().id
	_undone = []


## Back to how it was at begin().
func cancel() -> void:
	if _open.is_empty():
		return
	var step := _open
	_open = {}
	_own = false
	_go_back(step)
	changed.emit(_ids_of(step))


func undo() -> Array:
	finish()
	if _done.is_empty():
		return _no("There is nothing to undo.", [])
	var step: Dictionary = _done.pop_back()
	_go_back(step)
	_undone.append(step)
	changed.emit(_ids_of(step))
	return _ids_of(step)


func redo() -> Array:
	finish()
	if _undone.is_empty():
		return _no("There is nothing to do again.", [])
	var step: Dictionary = _undone.pop_back()
	for t in step.touched:
		_set_at(t.path, _own_copy(t.now), t.has)
	for o in step.orders:
		_in_order(o.path, o.now)
	for n in step.get("names", []):
		renamed.emit(n[0], n[1], n[2])
	_done.append(step)
	changed.emit(_ids_of(step))
	return _ids_of(step)


## The number of the last step, 0 when there is none. It stays the same when the step is undone and done again.
func last_step() -> int:
	return _done[-1].id if not _done.is_empty() else 0


## Is this step part of the scenario now? Not when it was undone.
func has_step(id: int) -> bool:
	return _done.any(func(step): return step.id == id)


## What was changed after this step, and who did it last: {"groups.guard": "maker"}.
func since(id: int) -> Dictionary:
	var out := {}
	for step in _done:
		if step.id > id:
			for one in _ids_of(step):
				out[one] = step.get("by", "maker")
	return out


## The steps that are part of the scenario now, oldest first: [{"id", "text", "by", "request", "ids"}].
func steps() -> Array:
	return _done.map(func(s): return {"id": s.id, "text": s.text, "by": s.get("by", "maker"), "request": int(s.get("request", 0)), "ids": _ids_of(s)})


## Takes back one step and leaves all that came after it. This is a new step, so it can be undone as well.
## What was changed again since stays as it is: {"ids": what is back, "kept": what stayed}.
func take_back(id: int) -> Dictionary:
	return take_all_back([id])


## Several steps at once, as one new step. Those that aren't there any more are left out.
func take_all_back(some: Array) -> Dictionary:
	finish()
	why = ""
	var there := _done.filter(func(step): return step.id in some)
	if there.is_empty():
		return _no("This step isn't there any more.", {})
	var kept := []
	begin("Take back: %s" % there[-1].text + (" (+%d)" % (there.size() - 1) if there.size() > 1 else ""))
	for step in _backwards(there):
		_reverse(step, kept)
	var ids := _ids_of(_open)
	finish()
	if ids.is_empty():
		return _no("All of it was changed again since, so nothing was taken back.", {"ids": [], "kept": kept})
	changed.emit(ids)
	return {"ids": ids, "kept": kept}


## Was this step made so long ago that nobody remembers how it was before?
func is_forgotten(id: int) -> bool:
	return id <= _base


func _reverse(step: Dictionary, kept: Array) -> void:
	var stayed := kept.size()
	for i in range(step.touched.size() - 1, -1, -1):
		var t: Dictionary = step.touched[i]
		var now = _get_at(t.path)
		var ours: bool = _has_at(t.path) == t.has and _written(now) == _written(t.now)
		# A part that this step began, such as the first group, goes when nothing is left in it.
		var emptied: bool = not t.was is Dictionary and now is Dictionary and now.is_empty()
		if not ours and not emptied:
			if not (now is Dictionary and step.touched.any(func(o): return o.path.size() > t.path.size() and o.path.slice(0, t.path.size()) == t.path)):
				kept.append(".".join(t.path.map(func(p): return str(p))))
			continue
		var index := -1
		for o in step.orders:
			if o.path == t.path.slice(0, -1) and o.was is Array:
				index = o.was.find(t.path[-1])
		_put_at(t.path, _own_copy(t.was), index)
		_set_at(t.path, _own_copy(t.was), t.had)
	if kept.size() == stayed:
		for n in _backwards(step.get("names", [])):
			_note_name(n[0], n[2], n[1])


func can_undo() -> bool:
	return not _done.is_empty() or not _open.get("touched", []).is_empty()


func can_redo() -> bool:
	return not _undone.is_empty() and _open.is_empty()


## What undo, or redo, would change.
func next_ids(back: bool) -> Array:
	finish()
	var steps := _done if back else _undone
	return _ids_of(steps[-1]) if not steps.is_empty() else []


func undo_text() -> String:
	return _done[-1].text if not _done.is_empty() else ""


func redo_text() -> String:
	return _undone[-1].text if not _undone.is_empty() else ""


func is_saved() -> bool:
	return _open.get("touched", []).is_empty() and _saved == _last()


func mark_saved() -> void:
	finish()
	_saved = _last()


## Everything that undo needs, as plain data.
func history() -> Dictionary:
	finish()
	return {"done": _done.duplicate(true), "undone": _undone.duplicate(true), "count": _count, "saved": _saved, "base": _base, "scenario": _print()}


## Only for the scenario it was made with, as it was then.
func take_history(h: Dictionary) -> bool:
	if h.get("scenario") != _print():
		return _no("The scenario has changed since, so its steps can't be undone any more.", false)
	_done = h.done.duplicate(true)
	_undone = h.undone.duplicate(true)
	_count = int(h.count)
	_saved = int(h.saved)
	_base = int(h.base)
	# JSON gives whole numbers back as decimals.
	for s in _done + _undone:
		s["id"] = int(s.id)
	return true


# --- Inside

func _last() -> int:
	return _done[-1].id if not _done.is_empty() else _base


func _step(text: String) -> void:
	why = ""
	if _open.is_empty():
		_open = {"text": text, "touched": [], "orders": []}
		_own = true
	elif _open_text == "":
		_open_text = text


func _step_over(some: Array) -> void:
	if _own:
		finish()
	changed.emit(some)


func _all(what: String, some: Array, how: Callable) -> bool:
	var good := _movable(some)
	if good.is_empty():
		return false
	_step(_count_text(what, good))
	for id in good:
		_put(id, how.call(_data.split(id)[0], entry(id)))
	_step_over(good)
	return true


func _points(text: String, id: String, i: int, more: int, how: Callable) -> bool:
	var e = _here(id)
	if e == null:
		return false
	for key in _data.LINES:
		if e.get(key) is Array:
			if i < 0 or i >= e[key].size() + more:
				return _no("There is no such point.", false)
			_step(text)
			e = e.duplicate(true)
			how.call(e[key])
			_put(id, e)
			_step_over([id])
			return true
	return _no("This has no points.", false)


func _here(id: String):
	var e = entry(id)
	if e == null:
		why = "There is nothing called %s." % id.left(80)
	return e


func _movable(some: Array) -> Array:
	var there := some.filter(func(id): return entry(id) != null)
	var good := there.filter(func(id): return not _same(entry(id).get("locked"), true))
	if good.is_empty():
		why = "It is locked." if not there.is_empty() else "Nothing is chosen."
	return good


func _may_add(layer: String) -> bool:
	if not layer in _data.layers() + _data.SCENARIO_LAYERS:
		return _no("There is no layer called \"%s\"." % layer, false)
	if _is_country(layer) and not layer in _data.ONLY_DRAWN and not _data.is_drawn(_map(), layer):
		return _no("%s still come from the map code. Take them over first." % _data.about(layer).get("many", layer), false)
	return true


func _is_country(layer: String) -> bool:
	return layer.begins_with("country.") and layer in _data.layers()


func _map() -> Dictionary:
	return scenario.map if scenario.get("map") is Dictionary else {}


func _sides_for(piece: Dictionary, sides: Dictionary) -> Dictionary:
	var here: Dictionary = scenario.sides if scenario.get("sides") is Dictionary else {}
	var out := {}
	var hint: Dictionary = piece.sides if piece.get("sides") is Dictionary else {}
	for who in ["own", "enemy"]:
		for from in [sides, hint]:
			if not out.has(who) and from.get(who) is String and here.has(from[who]):
				out[who] = from[who]
	for n in here:
		var ours: bool = here[n] is Dictionary and _same(here[n].get("led_by"), "players")
		if not out.has("own" if ours else "enemy") and not n in out.values():
			out["own" if ours else "enemy"] = n
	return out


func _called(layer: String, e: Dictionary) -> String:
	return str(_data.about(layer, e).get("one", layer.trim_suffix("s")))


func _count_text(what: String, some: Array) -> String:
	return "%s: %s" % [what, _called(_data.split(some[0])[0], entry(some[0])).to_lower()] if some.size() == 1 else "%s %d things" % [what, some.size()]


func _free_name(layer: String, kind: String, wanted := "") -> String:
	var used: Dictionary = _data.layer_in(scenario, layer)
	if wanted != "" and _is_name(wanted) and not used.has(wanted):
		return wanted
	if wanted != "" and _is_name(wanted):
		return _numbered(_without_number(wanted), used)
	return _numbered(_as_name(kind if kind != "" else str(_data.about(layer).get("one", layer.trim_suffix("s")))), used)


func _numbered(base: String, used: Dictionary) -> String:
	var n := 1
	while used.has("%s_%d" % [base, n]):
		n += 1
	return "%s_%d" % [base, n]


func _without_number(name: String) -> String:
	var parts := name.rsplit("_", true, 1)
	return parts[0] if parts.size() == 2 and parts[1].is_valid_int() and parts[0] != "" else name


func _as_name(text: String) -> String:
	var out := ""
	for c in text.to_lower().left(30):
		out += c if c in "abcdefghijklmnopqrstuvwxyz0123456789" else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	out = out.lstrip("_0123456789").rstrip("_")
	return out if out != "" else "thing"


func _is_name(text: String) -> bool:
	return text != "" and text.length() <= 48 and text[0] in "abcdefghijklmnopqrstuvwxyz" \
		and Array(text.split("")).all(func(c): return c in "abcdefghijklmnopqrstuvwxyz0123456789_")


func _no(text: String, answer):
	why = text
	return answer


func _print() -> String:
	return _written(scenario).sha256_text()


func _written(value) -> String:
	return JSON.stringify(_whole(value), "", true)


# The same number is 2 here and 2.0 after a file, and its last digits may differ.
func _whole(value):
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _whole(value[key])
		return out
	if value is Array:
		return value.map(_whole)
	return roundi(value * 1000.0) if (value is int or value is float) and absf(value) < 1e12 else value


# --- Reading and writing by path. A path is a list of names from the scenario down.

func _put(id: String, value, index := -1) -> void:
	var parts: Array = _data.split(id)
	var path: Array = _data.path_of(parts[0])
	for i in range(1, path.size() + 1):
		if not _get_at(path.slice(0, i)) is Dictionary:
			_put_at(path.slice(0, i), {})
	_put_at(path + [parts[1]], value, index)


func _put_at(path: Array, value, index := -1) -> void:
	var into: Array = path.slice(0, -1)
	if not _open.orders.any(func(o): return o.path == into):
		_open.orders.append({"path": into, "was": _names_at(into), "before": _open.touched.size()})
	if not _open.touched.any(func(t): return t.path == path):
		_open.touched.append({"path": path, "had": _has_at(path), "was": _own_copy(_get_at(path))})
	_set_at(path, value, value != null, index)


func _go_back(step: Dictionary) -> void:
	for i in range(step.touched.size() - 1, -1, -1):
		var t: Dictionary = step.touched[i]
		_set_at(t.path, _own_copy(t.was), t.had)
		for o in step.orders:
			if int(o.before) == i:
				_in_order(o.path, o.was)
	for n in _backwards(step.get("names", [])):
		renamed.emit(n[0], n[2], n[1])


static func _backwards(list: Array) -> Array:
	var out := list.duplicate()
	out.reverse()
	return out


func _note_name(part: String, from: String, to: String) -> void:
	if not _open.has("names"):
		_open["names"] = []
	_open.names.append([part, from, to])
	renamed.emit(part, from, to)


func _get_at(path: Array):
	var here = scenario
	for step in path:
		here = here.get(step) if here is Dictionary else null
	return here


func _has_at(path: Array) -> bool:
	var from = _get_at(path.slice(0, -1))
	return from is Dictionary and from.has(path[-1])


func _set_at(path: Array, value, there := true, index := -1) -> void:
	_uses_from = -1
	var into = _get_at(path.slice(0, -1))
	if not into is Dictionary:
		return
	var name = path[-1]
	if not there:
		into.erase(name)
		return
	var names: Array = into.keys()
	into[name] = value
	if index >= 0 and not name in names:
		names.insert(index, name)
		_in_order(path.slice(0, -1), names)


# A Dictionary keeps the order in which things came, and people read the file in that order. So undo brings that back, too.
func _names_at(path: Array):
	var here = _get_at(path)
	return here.keys() if here is Dictionary else null


func _in_order(path: Array, names) -> void:
	_uses_from = -1
	var here = _get_at(path)
	if not here is Dictionary or not names is Array or here.keys() == names:
		return
	var all: Dictionary = here.duplicate()
	here.clear()
	for n in names:
		if all.has(n):
			here[n] = all[n]
	here.merge(all)


func _layer_of(path: Array) -> String:
	for layer in _data.layers() + _data.SCENARIO_LAYERS:
		if _data.path_of(layer) == path.slice(0, -1):
			return layer
	return ""


func _ids_of(step: Dictionary) -> Array:
	var out := {}
	for t in step.touched:
		var layer := _layer_of(t.path)
		if layer != "":
			out[_data.id_of(layer, str(t.path[-1]))] = true
			continue
		out[".".join(t.path.map(func(p): return str(p)))] = true
		# A whole layer, or the whole land: everything in it before and after.
		for l in _data.layers():
			var way: Array = _data.path_of(l)
			if way.slice(0, t.path.size()) == t.path:
				for value in [t.was, t.get("now")]:
					var here = value
					for name in way.slice(t.path.size()):
						here = here.get(name) if here is Dictionary else null
					for n in here if here is Dictionary else {}:
						out[_data.id_of(l, str(n))] = true
	return out.keys()


func _own_copy(value):
	return value.duplicate(true) if value is Dictionary or value is Array else value


# Only what JSON can hold. A Vector2 becomes [x, z].
func _plain(value):
	if value is Dictionary:
		var out := {}
		for key in value:
			out[str(key)] = _plain(value[key])
		return out
	if value is Array or value is PackedVector2Array:
		return Array(value).map(_plain)
	if value is Vector2:
		return _data.to_data(value, false)
	return value if value is String or value is bool or value is int or value is float or value == null else str(value)


# Comparing two values of different types is an error in this language.
static func _same(a, b) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return a == b
	return typeof(a) == typeof(b) and a == b
