extends RefCounted
## The editor's map with the running battle on it, for the map window (second.gd) and for the small map in the corner of the
## 3D view (desk.gd): the land, once for the whole battle, and the units and places of each picture.

const EXTRA := ["craters", "changes", "props", "buildings", "works"]      # what a scenario puts on the land, from bottom to top

var kit: RefCounted
var map_data: RefCounted
var symbols: RefCounted
var view: Control                      # map_view.gd of the editor
var small := false                     # units are dots, because their signs would cover the whole map
var units := []                        # [[id, layer, entry], ...]

var _land := []


func setup(kit_: RefCounted, load_part: Callable) -> void:
	kit = kit_
	map_data = load_part.call("format/map_data.gd").new()
	map_data.setup(kit.words_list)
	map_data.relief = load_part.call("format/relief.gd")
	map_data.fords = load_part.call("format/fords.gd")
	symbols = load_part.call("screens/editor/symbols.gd").new()
	symbols.map_data = map_data
	symbols.look = kit.look
	symbols.shapes = kit.look.shapes
	view = load_part.call("screens/editor/map_view.gd").new()
	view.look = kit.look
	view.symbols = symbols
	view.map_data = map_data
	view.work = "mission"
	view.both = true                    # the land isn't drawn paler, because here nobody works on one of the two
	view.half = 560.0
	view.things = func() -> Array: return _land + (units if not small else [])


## `there` is what the mode says about the land. False if there is nothing to draw.
func take_land(there: Dictionary) -> bool:
	var survey: Dictionary = there.get("survey", {})
	var map: Dictionary = there.get("map", {})
	view.survey = survey
	view.half = map_data.half_of(map, survey) if not survey.is_empty() else view.half
	# What only a maker can draw isn't in a survey of the land.
	var country: Dictionary = survey.get("country", {}).duplicate()
	var drawn: Dictionary = map_data.land(map, survey)
	for layer in map_data.ONLY_DRAWN:
		country[layer.trim_prefix("country.")] = drawn[layer.trim_prefix("country.")]
	_land = []
	for part in ["plateaus", "hills", "woods", "fields", "towns", "lakes", "rivers", "fords", "roads"]:
		_add_land("country." + part, country.get(part, {}))
	for layer in EXTRA:
		_add_land(layer, map_data.layer_in({"map": map}, layer))
	symbols.waters = map_data.waters({}, survey)
	view.refresh()
	return not survey.is_empty()


func _add_land(layer: String, entries) -> void:
	for n in entries if entries is Dictionary else {}:
		if entries[n] is Dictionary and not map_data.points_of(layer, entries[n]).is_empty():
			_land.append([layer + "." + n, layer, entries[n]])


## The units as dots, the chosen ones larger and on top.
func draw_dots(on: Control) -> void:
	var to: Transform2D = view.put()
	for chosen in [false, true]:
		for u in units:
			if u[1] != "groups" or view.chosen.has(u[0]) != chosen:
				continue
			var at: Vector2 = to * Vector2(u[2].at[0], u[2].at[1])
			var r := 3.5 if chosen else 3.0
			symbols.dot_edge(on, at, r, 2.5 if chosen else 1.0, u[2].side, symbols.CHOSEN if chosen else symbols.PAPER)
			symbols.dot(on, at, r, u[2].side)


## Where players who call the host were looking. That comes from their computers, so it is looked at once more.
func draw_calls(on: Control, now: Dictionary) -> void:
	var calls = now.others.get("calls") if now.get("others") is Dictionary else null
	var to: Transform2D = view.put()
	for c in calls if calls is Array else []:
		var at = c.get("at") if c is Dictionary else null
		if not (at is Array and at.size() == 2 and (at[0] is float or at[0] is int) and (at[1] is float or at[1] is int)):
			continue
		var there: Vector2 = to * Vector2(at[0], at[1])
		for ring in [[7.0, symbols.INK, 4.0], [7.0, symbols.CHOSEN, 2.2], [13.0, symbols.CHOSEN, 1.6]]:
			on.draw_circle(there, ring[0], ring[1], false, ring[2], true)
		if not small:
			var says: String = kit.look.plain(c.get("name", ""), 24)
			for line in [[4, symbols.PAPER], [0, symbols.INK]]:
				if line[0] > 0:
					on.draw_string_outline(kit.look.font(), there + Vector2(17, 5), says, HORIZONTAL_ALIGNMENT_LEFT, -1, kit.look.px(14), line[0], line[1])
				else:
					on.draw_string(kit.look.font(), there + Vector2(17, 5), says, HORIZONTAL_ALIGNMENT_LEFT, -1, kit.look.px(14), line[1])


## `now` is the picture, with only those groups that may be seen here.
func take_units(now: Dictionary, chosen: Array) -> void:
	var own: String = kit.own_side()
	symbols.sides = [own] + now.get("sides", {}).keys().filter(func(s: String) -> bool: return s != own)
	units = []
	for n in now.get("places", {}) if now.get("places") is Dictionary else {}:
		if now.places[n] is Dictionary and not map_data.points_of("places", now.places[n]).is_empty():
			units.append(["places." + n, "places", now.places[n]])
	for n in now.get("groups", {}):
		var g: Dictionary = now.groups[n]
		if g.get("at") is Array and g.at.size() >= 2:
			var who: Array = g.get("units", []) if g.get("units") is Array else []
			units.append(["groups." + n, "groups", {"at": [g.at[0], g.at[-1]], "side": g.get("side", ""), "kind": kit.sign_of(kit.kind_of(who)), "more": who.size() - 1, "facing": g.get("facing")}])
	view.chosen = {}
	for n in chosen:
		view.chosen["groups." + n] = true
