extends RefCounted
## The editor's map with the running battle on it, for the map window (second.gd) and for the small map in the corner of the
## 3D view (desk.gd): the land, once for the whole battle, and the units and places of each picture.

const EXTRA := ["craters", "changes", "buildings", "works"]      # what a scenario puts on the land, from bottom to top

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
	symbols = load_part.call("screens/editor/symbols.gd").new()
	symbols.map_data = map_data
	view = load_part.call("screens/editor/map_view.gd").new()
	view.look = kit.look
	view.symbols = symbols
	view.map_data = map_data
	view.work = "mission"
	view.half = 560.0
	view.things = func() -> Array: return _land + (units if not small else [])


## `there` is what the mode says about the land. False if there is nothing to draw.
func take_land(there: Dictionary) -> bool:
	var survey: Dictionary = there.get("survey", {})
	var map: Dictionary = there.get("map", {})
	view.survey = survey
	view.half = map_data.half_of(map, survey) if not survey.is_empty() else view.half
	var country: Dictionary = survey.get("country", {})
	_land = []
	for part in ["plateaus", "woods", "towns", "rivers", "roads"]:
		_add_land("country." + part, country.get(part, {}))
	for layer in EXTRA:
		_add_land(layer, map_data.layer_in({"map": map}, layer))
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
			on.draw_circle(at, 6.0 if chosen else 4.0, symbols.CHOSEN if chosen else symbols.PAPER, true, -1, true)
			on.draw_circle(at, 3.5 if chosen else 3.0, symbols.side_colour(u[2].side), true, -1, true)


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
