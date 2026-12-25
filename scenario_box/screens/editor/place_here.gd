extends RefCounted
## A right click on empty ground: what could stand there. It places with the same tools as the tiles above the map, so a new
## kind of thing is in here by itself.

const MOST_LAST := 2

var window
var desk
var mission
var _last := []                     # [layer, kind, side] of what was placed this way before, the newest first


func say(key: String, values := {}) -> String:
	return window._say(key, values)


## The rows for the menu. `add` is the menu's own: words, key, what it does. `near` is where a list may open.
func offer(add: Callable, near: Rect2, p: Vector2) -> void:
	if desk.work != "mission":
		add.call(say("here.build"), "", _list.bind(near, _all_for_map(), p))
		return
	for one in _last:
		if _still_there(one):
			add.call(say("here.again", {"what": desk.kind_name(one[0], one[1]), "side": _side(one[2])}), "", _put.bind(one, p))
	for side in desk.symbols.sides:
		add.call(say("here.units", {"side": _side(side)}), "", _list.bind(near, _all_of_side(side), p))
	add.call(say("here.area"), "", _put.bind(["areas", "", desk.side], p))
	add.call(say("here.goal"), "", func() -> void:
		var id: String = _put(["areas", "", desk.side], p)
		if id != "":
			window.quick.ask_goal(near, id))


func _side(side: String) -> String:
	for one in window.side_choices():
		if one[0] == side:
			return one[1]
	return side


func _still_there(one: Array) -> bool:
	return one[1] in desk.kinds(one[0]) and one[2] in desk.symbols.sides


func _all_of_side(side: String) -> Array:
	return desk.kinds("groups").map(func(kind: String) -> Array: return [["groups", kind, side], desk.kind_name("groups", kind), _side(side), "", null, ""])


func _all_for_map() -> Array:
	var out := []
	for group in window.GROUPS.map:
		for row in group[1]:
			if row == "changes":
				continue        # needs a house under it, and a right click on one has that
			for kind in desk.kinds(row):
				out.append([[row, kind, desk.side], desk.kind_name(row, kind), say("layer." + row), say("layer." + row), null, say("any.also.place")])
	return out


func _list(near: Rect2, all: Array, p: Vector2) -> void:
	window.blank.choose_from(near, all, say("here.search"), func(one: Array) -> void: _put(one, p))


## Places it there and chooses it. What takes more than one click begins there, and goes on with the mouse.
func _put(one: Array, p: Vector2) -> String:
	var side: String = desk.side
	desk.side = one[2]
	desk.take_tool(one[0], one[1])
	if desk.tool_shape() in ["line", "area"]:
		window.hand.draft.append(p)
		return ""
	desk.edits.begin(say("do.add", {"what": desk.kind_name(one[0], one[1])}))
	var id: String = desk.add_with_tool(p)
	if id == "":
		desk.edits.cancel()
	else:
		desk.edits.finish()
	desk.take_tool("", "")
	desk.side = side
	if id == "":
		if desk.edits.why != "":
			window.toast(desk.edits.why)
		return ""
	desk.choose([id])
	if one[0] == "groups":
		_last.erase(one)
		_last.push_front(one)
		_last.resize(mini(_last.size(), MOST_LAST))
	return id
