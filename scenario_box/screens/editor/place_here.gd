extends RefCounted
## A right click on empty ground: what could stand there. It places with the same tools as the tiles above the map, so a new
## kind of thing is in here by itself.

const MOST_LAST := 2
const SOUND := 15                   # metres around the spot of a sound in which it is heard fully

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
		# Soldiers belong to the other side of the editor. Who looks for them here is taken there.
		for side in desk.symbols.sides:
			add.call(say("here.units", {"side": _side(side)}), "", func() -> void:
				window.set_work("mission")
				_list(near, _all_of_side(side), p))
		return
	for one in _last:
		if _still_there(one):
			add.call(say("here.again", {"what": desk.kind_name(one[0], one[1]), "side": _side(one[2])}), "", _put.bind(one, p))
	for side in desk.symbols.sides:
		add.call(say("here.units", {"side": _side(side)}), "", _list.bind(near, _all_of_side(side), p))
	offer_building(add, near, p)
	add.call(say("here.area"), "", _put.bind(["areas", "", desk.side], p))
	add.call(say("here.sound"), "", put_sound.bind(p))
	add.call(say("here.goal"), "", func() -> void:
		var id: String = _put(["areas", "", desk.side], p)
		if id != "":
			window.quick.ask_goal(near, id))


## A sound that comes from this spot: its file is chosen, and an area for it stands here. It goes on from the start, because
## whoever puts one down wants to hear it. The area stays chosen, so that the map stays in view.
func put_sound(p: Vector2, place := "") -> void:
	window._mission_sheet.around.ask_files(func(some: Array, more: Dictionary) -> void:
		mission._as_one(say("do.add", {"what": say("one.sound")}), func() -> void:
			var at := place
			if at == "":
				at = mission.add("places", {"at": [roundi(p.x), roundi(p.y)], "radius": SOUND}, window._mission_sheet.around.named(some[0]))
			var id: String = window._mission_sheet.around.make(some, more.merged({"at": mission.name_of(at), "repeat": true, "for": "battle"}, true)) if at != "" else ""
			if id != "":
				if place == "":
					mission.change(at, {"name": mission.title(id)})
				desk.choose([at])
				window.toast(say("around.put", {"what": mission.title(id)}))))


## What can be done with the building here, if there is one. Also in the menu of an area that it stands in.
func offer_building(add: Callable, near: Rect2, p: Vector2) -> void:
	var building: Dictionary = desk.building_at(p)
	if building.is_empty():
		return
	var what := {"what": desk.kind_name("buildings", str(building.get("kind", "house")))}
	add.call(say("here.goal_building", what), "", _with_area.bind(building, func(id: String) -> void: window.quick.ask_goal(near, id)))
	add.call(say("here.when_building", what), "", _with_area.bind(building, func(id: String) -> void:
		desk.choose([id])
		window.quick.when_this(near)))


func _with_area(building: Dictionary, go_on: Callable) -> void:
	var id: String = desk.area_on_building(building)
	if id == "":
		window.toast(desk.edits.why)
	else:
		go_on.call(id)


func _side(side: String) -> String:
	for one in window.side_choices():
		if one[0] == side:
			return one[1]
	return side


func _still_there(one: Array) -> bool:
	return one[1] in desk.kinds(one[0]) and one[2] in desk.symbols.sides


func _all_of_side(side: String) -> Array:
	return [[["person", "", side], say("here.person"), _side(side), "", null, say("any.also.person")]] + desk.kinds("groups").map(func(kind: String) -> Array: return [["groups", kind, side], desk.kind_name("groups", kind), _side(side), "", null, desk.other_words("groups", kind)])


func _all_for_map() -> Array:
	var out := []
	for group in window.GROUPS.map:
		for row in group[1]:
			if row == "changes":
				continue        # needs a house under it, and a right click on one has that
			for kind in desk.kinds(row):
				out.append([[row, kind, desk.side], desk.kind_name(row, kind), say("layer." + row), say("layer." + row), null, say("any.also.place") + " " + desk.other_words(row, kind)])
	for one in window.all_pieces():
		out.append([["piece", one.file, desk.side], one.name, say("list.pieces"), say("list.pieces"), null, say("any.also.place") + " " + str(one.get("about", ""))])
	return out


func _list(near: Rect2, all: Array, p: Vector2) -> void:
	window.blank.choose_from(near, all, say("here.search"), func(one: Array) -> void:
		if one[0] == "person":
			_ask_name(one[2], p)
		elif one[0] == "piece":
			window.hold_piece(one[1])
		else:
			_put(one, p))


# A prisoner, an officer, somebody to meet: one man with a name, in a group of his own that is called like him.
func _ask_name(side: String, p: Vector2) -> void:
	window.ask_for_text(say("here.person_name"), "", say("ok"), func(called: String) -> void:
		mission._as_one(say("do.add", {"what": say("one.person")}), func() -> void:
			var person: String = mission.add("people", {"name": called, "side": side, "soldier": true}, called)
			if person == "":
				window.toast(desk.edits.why)
				return
			_stand(person, side, p)))


## Somebody who is only in the list of people gets a place on the map.
func put_person(id: String) -> void:
	window.pick_on_map("spot", say("person.click"), func(p: Vector2) -> void:
		if mission.entry(id) is Dictionary:
			mission._as_one(say("person.put"), func() -> void:
				mission.change(id, {"soldier": true})
				_stand(id, mission.side_of(id), p)))


# Alone in a group. Triggers lead it, or the player could walk off with somebody who is to be found somewhere.
func _stand(person: String, side: String, p: Vector2) -> void:
	var group := _put(["groups", "rifles", side], p)
	_last.pop_front()
	if group == "":
		return
	mission.change(group, {"units": ["rifles:1"], "people": [mission.name_of(person)], "owner": "story", "seat": null})
	desk.choose([mission.call_it(group, mission.title(person))])


## Places it there and chooses it. What takes more than one click begins there, and goes on with the mouse.
func _put(one: Array, p: Vector2) -> String:
	var side: String = desk.side
	desk.side = one[2]
	desk.take_tool(one[0], one[1])
	if desk.tool_shape() in ["line", "area"]:
		window.hand.draft.append(p)
		return ""
	# Somebody with a name is more than the group, and all of it is one step.
	var inside: bool = desk.edits.is_under_way()
	if not inside:
		desk.edits.begin(say("do.add", {"what": desk.kind_name(one[0], one[1])}))
	var id: String = desk.add_with_tool(p)
	if not inside:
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
