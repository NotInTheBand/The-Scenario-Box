extends RefCounted
## Every change to an open scenario, one after the other, with undo and redo. The windows and the walk view share one of these,
## and nothing changes the scenario in another way. docs/map.md has the list of calls.
##
## A step remembers, for each place in the scenario it touched, what was there before and what is there afterwards. It is plain
## data, so it can be kept while the scenario is tried in a battle.

## Ids that are new, different or gone. `entry(id)` is null for those that are gone. Other parts are named by their way: "map.code".
signal changed(ids: Array)

const MOST_STEPS := 200

var scenario := {}
var why := ""               # why the last call did nothing

var _data                   # map_data.gd
var _done := []             # steps: {"id", "text", "touched": [{"path", "had", "was", "has", "now"}], "orders": [{"path", "was", "now", "before"}]}
var _undone := []
var _open := {}             # the step being made
var _open_text := ""        # what the first call inside it would have been called
var _own := false           # opened by a call of ours, not by begin()
var _count := 0
var _saved := 0             # the id of the step that was last when it was saved
var _base := 0              # the id of the last step that was forgotten, because there were too many


func setup(map_data, the_scenario: Dictionary) -> void:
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


## The smallest turn, in degrees, that all of these can make: buildings stand square to the map.
func turn_step(some: Array) -> int:
	return 90 if some.any(func(id): return id.begins_with("buildings.")) else 1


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


## Only for things of the map: events and groups may name the others.
func rename(id: String, name: String) -> String:
	var parts: Array = _data.split(id)
	var e = _here(id)
	if e == null or parts[1] == name:
		return "" if e == null else id
	if parts[0] in _data.SCENARIO_LAYERS:
		return _no("Other parts of the scenario use this name, so it can't be changed here.", "")
	if not _is_name(name):
		return _no("Names are small letters, digits and _, and begin with a letter.", "")
	var layer: Dictionary = _data.layer_in(scenario, parts[0])
	if layer.has(name):
		return _no("There is already something called \"%s\"." % name, "")
	var to: String = _data.id_of(parts[0], name)
	var index := layer.keys().find(parts[1])
	_step("Rename to %s" % name)
	_put(id, null)
	_put(to, e, index)
	_step_over([id, to])
	return to


# --- Several things

func move(some: Array, by: Vector2) -> bool:
	return _all("Move", some, func(layer, e): return _data.placed(layer, e, by))


## Clockwise. With buildings among them, only by quarters.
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
	var least := 3 if e != null and e.has("outline") else 2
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

## Everything until finish() becomes one step. A step that is still open is finished first.
func begin(text := "") -> void:
	if not _open.is_empty():
		finish()
	_own = false
	_open_text = ""
	_open = {"text": text, "touched": [], "orders": []}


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
	var changes := false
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
	_done.append({"id": _count, "text": step.text if step.text != "" else _open_text, "touched": step.touched, "orders": step.orders})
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
	_done.append(step)
	changed.emit(_ids_of(step))
	return _ids_of(step)


func can_undo() -> bool:
	return not _done.is_empty() or not _open.get("touched", []).is_empty()


func can_redo() -> bool:
	return not _undone.is_empty() and _open.is_empty()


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
	if not layer in _data.layers() + ["places"]:
		return _no("There is no layer called \"%s\"." % layer, false)
	if _is_country(layer) and not _data.is_drawn(_map(), layer):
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
	return JSON.stringify(_whole(scenario), "", true).sha256_text()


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


func _get_at(path: Array):
	var here = scenario
	for step in path:
		here = here.get(step) if here is Dictionary else null
	return here


func _has_at(path: Array) -> bool:
	var from = _get_at(path.slice(0, -1))
	return from is Dictionary and from.has(path[-1])


func _set_at(path: Array, value, there := true, index := -1) -> void:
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
	for layer in _data.layers() + ["places"]:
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
