extends RefCounted
## What the editor's window knows: the open scenario, what is chosen, which layer and tool are in hand,
## what is hidden or locked. It has no controls. The window shows it, and the hand and the details panel ask it.
##
## The scenario itself belongs to `edits`. Whatever changes it goes through there.

signal chosen_changed
signal layer_changed
signal tool_changed
signal brush_changed
signal seen_changed
signal told(text: String)
signal menu_wanted(at: Vector2, p: Vector2)
signal order_wanted(p: Vector2)
signal pointer_at(p: Vector2)

const SIGN_IN_AREA := 70.0         # pixels: an area smaller than this lies under the sign of a group
const MOST_RAMPS := 12           # as map_check.gd has it
const LAND := "country."
## From bottom to top on the paper, so from the last to the first when somebody points at something.
const ORDER := ["country.plateaus", "country.hills", "country.woods", "country.fields", "country.towns", "country.lakes", "country.rivers", "country.fords", "country.roads",
	"craters", "changes", "props", "buildings", "works", "country.starts"]
const FIRST_ROW := {"map": "works", "mission": "groups"}

var look: RefCounted
var map_data: RefCounted
var edits: RefCounted
var pieces: RefCounted
## The houses the map has by itself: map_houses.gd.
var houses: RefCounted
var street: RefCounted           # edit/street.gd: many buildings at once
var rolling: RefCounted          # edit/rolling.gd: hills all over the map
var detour: RefCounted           # edit/detour.gd: roads around a lake
var by_road: RefCounted          # edit/by_road.gd: the way along the roads for vehicles
var good_for: RefCounted         # edit/good_for.gd: what a map is good for
var ways: RefCounted             # edit/ways.gd: round bends, and a road to a town
var advice: RefCounted           # advice.gd: what the check says, in words for makers
var roll_amount := "some"        # few, some or many of them
## How the tool for buildings works: "way" ("one", "street", "area"), and for many at once "sides", "gap" and "mixed".
var many := {"way": "one", "sides": "both", "gap": "usual", "mixed": false, "road": false, "yard": "none"}
## The same for trees, cars and other things that stand on a spot.
var rows := {"way": "one", "sides": "on", "gap": "usual"}
## What the tool for the map's own houses does to them: "damage" or "gone".
var to_house := "damage"
## And to how many of those in a frame: "all", "half" or "few".
var to_share := "all"
var to_craters := false           # and craters around those that are ruined
var symbols: RefCounted
## What is in the mission: groups, areas, triggers and so on.
var mission: RefCounted
## "map" or "mission": what can be chosen and changed now. The other one is shown pale.
var work := "map"
## What the map looks like, from the game. It never goes into the scenario by itself.
var survey := {}
## The land that comes from the code, layer by layer. A survey shows what is drawn instead of it, so what
## the code gives is kept from the last survey in which the layer wasn't drawn.
var code_land := {}

var chosen := []
## Inside the one chosen thing: steps of a trigger, such as "do.1.then.0".
var spots := []
var layer := "works"
var tool := {"layer": "", "kind": ""}
var side := ""
## What the brush for hills is set to: kind -> {"width", "height", "top"}. Only what the maker has changed.
var brush := {}
var hidden := {}
var locked := {}
var snap_grid := true
var snap_things := true
const BESIDE := 14.0                 # as far as a new house gives way to a road
var grid := 5.0
var pointer_inside := false

var make_edits: Callable
## Called before something else is chosen: a field that is still being filled in belongs to what was chosen until now.
var before_choosing: Callable
## Turns "@bridge.title" into words. May be empty.
var words_of: Callable
## Pixels for a metre, as the map is shown now.
var zoom_of: Callable
var measured := Callable()          # the hand has put the ruler away
var _things := []
var _ground_things := []         # the first part of `_things`, without the mission
var _ground_things_known := false
var _places_in_things := {}      # id -> its place in `_things`, once it is asked for
var _things_known := false


func say(key: String, values := {}) -> String:
	return look.say("map." + key, values)


func tell(text: String) -> void:
	if text != "":
		told.emit(text)


func pointer_moved(p: Vector2) -> void:
	pointer_at.emit(p)


# --- Things --------------------------------------------------------------------------------------

## The part of the file a thing is in: "works", "country.roads", "places".
static func layer_of(id: String) -> String:
	return id.left(id.rfind("."))


static func name_of(id: String) -> String:
	return id.substr(id.rfind(".") + 1)


## The row on the left that shows it. For the map's own things that's their layer.
func row_of(id: String) -> String:
	if houses.is_one(id):
		return "buildings"
	var row: String = mission.row_of(id)
	return row if row != "" else layer_of(id)


func is_mission(row: String) -> bool:
	return mission.PARTS.has(row)


## Does this row belong to a sheet instead of the map?
func has_sheet(row: String) -> bool:
	return row in mission.SHEETS


func set_work(now: String) -> void:
	if now == work:
		return
	take_tool("", "")
	choose([])
	_last_row[work] = layer
	work = now
	layer = _last_row.get(now, FIRST_ROW[now])
	layer_changed.emit()

var _last_row := {}


static func is_land(which: String) -> bool:
	return which.begins_with(LAND)


## Can this layer of the land come from the map's code? Lakes only do on the maps that have some by themselves: L1 or L2 in
## the code. Asked of the code, because a saved scenario with lakes of its own is opened without knowing the map's.
func has_by_itself(which: String) -> bool:
	if not is_land(which):
		return false
	if which == LAND + "lakes":
		var rolled := str(edits.scenario.get("map", {}).get("code", "")).get_slice("-", 2)
		return rolled.contains("L") and not rolled.contains("L0")
	return not which in map_data.ONLY_DRAWN


## Is this layer of the land drawn by hand? Otherwise it comes from the map's code.
func is_drawn(which: String) -> bool:
	if not has_by_itself(which):
		return true
	var country = edits.scenario.get("map", {}).get("country")
	return country is Dictionary and country.get(which.substr(LAND.length())) is Dictionary


func _surveyed(which: String) -> Dictionary:
	return code_land.get(which.substr(LAND.length()), {}) if is_land(which) and not is_drawn(which) else {}


func take_survey(now: Dictionary) -> void:
	_ground_known = false
	_planned = []
	_planned_roads = []
	if now.get("code") != survey.get("code") and not is_other_light(now.get("code"), survey.get("code")):
		code_land = {}
	survey = now
	for n in now.country if now.get("country") is Dictionary else {}:
		if not is_drawn(LAND + n) and now.country[n] is Dictionary:
			code_land[n] = now.country[n]


## What a size means for a map, in words. "" for one that Defilade's own maps have, too.
func size_advice(across: int) -> String:
	var known := float(map_data.w.across.known)
	if across <= known:
		return ""
	return say("size.advice", {"times": ("%.1f" % pow(across / known, 2.0)).trim_suffix(".0"), "km": "%.1f" % (known / 1000.0)})


## Is it the same map, only at another time of day?
func is_other_light(a: Variant, b: Variant) -> bool:
	return map_data.in_light(a, false) != "" and map_data.in_light(a, false) == map_data.in_light(b, false)


## The map in daylight or at dusk. All of its land stays. False if its code has no light to choose.
func set_dusk(on: bool) -> bool:
	var code: String = map_data.in_light(edits.scenario.get("map", {}).get("code"), on)
	if code == "":
		return false
	edits.begin(say("do.light"))
	edits.set_part(["map", "code"], code)
	edits.finish()
	return true


## A thing by its id, also when it is part of the land that still comes from the code.
func entry(id: String) -> Variant:
	if mission.part_of(id) != "":
		return mission.entry(id)
	if houses.is_one(id):
		return houses.entry(id)
	var found = edits.entry(id)
	if found == null:
		found = _surveyed(layer_of(id)).get(name_of(id))
	return found


## As the map shows it: a group that stands in a place gets a point of its own.
func drawn(id: String) -> Dictionary:
	if mission.part_of(id) != "groups":
		var found: Variant = entry(id)           # a damaged file can name what isn't there
		return found if found is Dictionary else {}
	for thing in things():
		if thing[0] == id:
			return thing[2]
	return mission.drawn(id)


func ids(which: String) -> Array:
	if is_mission(which):
		return mission.ids(which)
	if is_drawn(which):
		return edits.ids(which)
	return _surveyed(which).keys().map(func(n: String) -> String: return which + "." + n)


## [[id, layer, entry], ...] from bottom to top, only what is to be seen.
func things() -> Array:
	if not _things_known and edits != null:
		if not _ground_things_known:
			_ground_things = _what_is_on_the_land()
			_ground_things_known = true
		_things = _ground_things.duplicate()
		_places_in_things = {}
		_things.append_array(mission.things(mission.ON_MAP.filter(func(row: String) -> bool: return not hidden.has(row))))
		_things_known = true
	return _things


# Only with the same things as before, no new ones and none gone.
func _put_anew(ids: Array) -> bool:
	if _places_in_things.is_empty():
		for i in _things.size():
			_places_in_things[_things[i][0]] = i
	for id in ids:
		var found: Variant = entry(id)
		if not _places_in_things.has(id) or not found is Dictionary or map_data.points_of(layer_of(id), found).is_empty():
			return false
		_things[_places_in_things[id]] = [id, layer_of(id), found]
		_ground_things[_places_in_things[id]] = _things[_places_in_things[id]]
	return true


func _what_is_on_the_land() -> Array:
	var out := []
	for which in ORDER:
		if hidden.has(which):
			continue
		for id in ids(which):
			var found = entry(id)
			if found is Dictionary and not map_data.points_of(which, found).is_empty():
				out.append([id, which, found])
	return out


## The chosen houses of the map, for the ring around them. They aren't among `things`, because the land shows them already.
func chosen_houses() -> Array:
	return chosen.filter(houses.is_one).map(func(id: String) -> Array: return [id, houses.ROW, entry(id)]) if work == "map" else []


## All of the land as in `things`, also what is hidden.
func land() -> Array:
	var out := []
	for which in ORDER:
		for id in ids(which) if is_land(which) else []:
			var found = entry(id)
			if found is Dictionary and not map_data.points_of(which, found).is_empty():
				out.append([id, which, found])
	return out


## Things that nothing else on the map depends on, so while they are pulled only they have to be looked at and drawn anew.
const ALONE := ["works", "buildings", "props", "craters"]

static func are_alone(ids: Array) -> bool:
	return not ids.is_empty() and ids.size() <= 60 and ids.all(func(id: Variant) -> bool: return str(id).get_slice(".", 0) in ALONE and str(id).contains("."))


## Parts of the land, each by its name. What stands on it isn't drawn differently because of them.
static func are_land(ids: Array) -> bool:
	return not ids.is_empty() and ids.size() <= 60 and ids.all(func(id: Variant) -> bool: return str(id).begins_with("country.") and str(id).count(".") == 2)


## Groups, areas and routes change nothing on the land and what stands on it.
static func are_mission(ids: Array) -> bool:
	return not ids.is_empty() and ids.all(func(id: Variant) -> bool: return str(id).begins_with("groups.") or str(id).begins_with("places."))


## Call this after every change, before anything is drawn. `ids` is what has changed, or nothing if that isn't known.
func forget(ids := []) -> void:
	_things_known = _things_known and (are_alone(ids) or are_land(ids)) and _put_anew(ids)
	_ground_things_known = _things_known or _ground_things_known and are_mission(ids)
	_ground_known = false
	_planned = []
	_planned_roads = []
	houses.forget()
	chosen = chosen.filter(func(id: String) -> bool: return entry(id) != null)
	if spots.any(func(spot: String) -> bool: return chosen.size() != 1 or mission.at_spot(entry(chosen[0]), spot) == null):
		spots = []


## The chosen steps are only numbers. Before somebody else changes the trigger, or a change is undone, this keeps what they were,
## and `follow_steps` finds them again afterwards. A step that isn't there any more isn't chosen any more, unless the maker's own
## change of it was undone: then its list is as long as before.
func held_steps() -> Dictionary:
	var out := {}
	for spot in spots if chosen.size() == 1 else []:
		var list: Variant = mission.at_spot(entry(chosen[0]), mission.parent_of(spot))
		out[spot] = [JSON.stringify(mission.at_spot(entry(chosen[0]), spot), "", true), list.size() if list is Array else -1]
	return {"id": chosen[0], "steps": out} if not out.is_empty() else {}


func follow_steps(held: Dictionary, own := false) -> void:
	if held.is_empty() or chosen != [held.id] or entry(held.id) == null:
		return
	var now := []
	for spot in held.steps:
		var list: String = mission.parent_of(spot)
		var there: Variant = mission.at_spot(entry(held.id), list)
		if JSON.stringify(mission.at_spot(entry(held.id), spot), "", true) == held.steps[spot][0]:
			now.append(spot)
		elif there is Array:
			var same: Array = range(there.size()).filter(func(i: int) -> bool: return JSON.stringify(there[i], "", true) == held.steps[spot][0])
			if same.size() == 1:
				now.append("%s.%d" % [list, same[0]])
			elif own and there.size() == held.steps[spot][1]:
				now.append(spot)
		elif own and mission.at_spot(entry(held.id), spot) != null:
			now.append(spot)
	if now != spots:
		spots = now
		chosen_changed.emit()


func points_of(id: String) -> PackedVector2Array:
	return map_data.points_of(layer_of(id), drawn(id))


## The point by which a thing is held while it moves: for a line its first point, so that it clicks into the grid.
func hold_of(id: String) -> Vector2:
	var line := points_of(id)
	return line[0] if shape_of(id) in ["line", "area"] and not line.is_empty() else map_data.middle_of(layer_of(id), drawn(id))


func shape_of(id: String) -> String:
	return map_data.shape_of(layer_of(id), entry(id))


func is_locked(id: String) -> bool:
	var found = entry(id)
	return locked.has(row_of(id)) or (found is Dictionary and is_same(found.get("locked"), true))


## The topmost thing at `p`. The layer in hand comes first. The land is only chosen while a layer of the
## land is in hand, because otherwise every click would find a wood.
func thing_at(p: Vector2, room: float) -> String:
	if work == "mission":
		return _mission_at(p, room)
	var found := ""
	var all := things()
	for i in range(all.size() - 1, -1, -1):
		var thing: Array = all[i]
		var land := is_land(thing[1])
		if mission.part_of(thing[0]) != "" or is_locked(thing[0]) or (land and not is_land(layer)):
			continue
		if _is_hit(thing, p, room):
			if thing[1] == layer:
				return thing[0]
			if found == "":
				found = thing[0]
	if found == "" and not is_land(layer) and not hidden.has("buildings") and not locked.has("buildings"):
		found = houses.at(p)
	return found


## Everything at `p` that this side of the work can choose, also what lies below something else and the land: the topmost first, and
## the smaller area before the larger.
func things_here(p: Vector2, room: float) -> Array:
	var out := []
	var areas := []
	var all := things()
	for i in range(all.size() - 1, -1, -1):
		var thing: Array = all[i]
		var row := row_of(thing[0])
		if (mission.part_of(thing[0]) != "") != (work == "mission") or is_locked(thing[0]):
			continue
		if row == "groups":
			if symbols.group_box(thing[2], zoom()).has_point((p - map_data.point(thing[2].at)) * zoom()):
				out.append(thing[0])
		elif row == "areas":
			if p.distance_to(map_data.point(thing[2].at)) <= map_data.width_of("places", thing[2]) * 0.5 + room:
				areas.append(thing)
		elif map_data.is_hit("places", thing[2], p, room) if work == "mission" else _is_hit(thing, p, room):
			out.append(thing[0])
	areas.sort_custom(func(a: Array, b: Array) -> bool: return map_data.width_of("places", a[2]) < map_data.width_of("places", b[2]))
	out.append_array(areas.map(func(thing: Array) -> String: return thing[0]))
	if work == "map" and not hidden.has("buildings") and not locked.has("buildings"):
		var house: String = houses.at(p)
		if house != "":
			out.push_front(house)
	return out


## The smallest area of the mission around a point, or "".
func area_at(p: Vector2) -> String:
	var found := ""
	var best := INF
	for thing in things() if work == "mission" else []:
		if mission.row_of(thing[0]) == "areas" and not is_locked(thing[0]):
			var wide: float = map_data.width_of("places", thing[2])
			if wide < best and p.distance_to(map_data.point(thing[2].at)) <= wide * 0.5:
				found = thing[0]
				best = wide
	return found


func is_in_area(p: Vector2, area: String) -> bool:
	var e: Variant = entry(area)
	return e is Dictionary and map_data.is_point(e.get("at")) and p.distance_to(map_data.point(e.at)) <= map_data.width_of("places", e) * 0.5


## Groups come first. An area is taken by its edge, so that a click inside it can begin a frame around several groups,
## or anywhere in it while areas are in hand. Even then the sign of a group in it is the group, unless it covers the area.
func _mission_at(p: Vector2, room: float) -> String:
	var found := ""
	var group := ""
	var wide := 0.0              # the area that was hit, in pixels
	var all := things()
	for i in range(all.size() - 1, -1, -1):
		var thing: Array = all[i]
		if mission.part_of(thing[0]) == "" or is_locked(thing[0]):
			continue
		var row := row_of(thing[0])
		var hit := false
		match row:
			"groups": hit = symbols.group_box(thing[2], zoom()).has_point((p - map_data.point(thing[2].at)) * zoom())
			"areas":
				var far: float = p.distance_to(map_data.point(thing[2].at))
				var r: float = map_data.width_of("places", thing[2]) * 0.5
				hit = far <= r + room and (layer == "areas" or far >= r - room)
			_: hit = map_data.is_hit("places", thing[2], p, room)
		if hit and row == "groups" and group == "":
			group = thing[0]
		if hit and (found == "" or row == layer and row_of(found) != layer):
			found = thing[0]
			wide = map_data.width_of("places", thing[2]) * zoom() if row == "areas" else 0.0
	return group if group != "" and wide > SIGN_IN_AREA else found


func zoom() -> float:
	return zoom_of.call() if zoom_of.is_valid() else 1.0


func _is_hit(thing: Array, p: Vector2, room: float) -> bool:
	if thing[1] == "changes":
		return map_data.footprint(symbols.stood(thing[2])).grow(room).has_point(p)
	if thing[1] == "country.hills":
		# By its middle, so that the ground between hills stays free for a frame.
		return map_data.distance_to_line(map_data.points_of(thing[1], thing[2]), p) <= maxf(map_data.width_of(thing[1], thing[2]) * 0.35, room)
	if thing[1] == "country.lakes":
		return map_data.distance_to_line(map_data.points_of(thing[1], thing[2]), p) <= map_data.width_of(thing[1], thing[2]) * 0.5
	if thing[1] == "country.starts":
		# All of its sign counts, as large as it is drawn. The road that begins below it is easy to reach everywhere else.
		return p.distance_to(map_data.point(thing[2].at)) <= maxf(room, START_SIGN / zoom())
	return map_data.is_hit(thing[1], thing[2], p, room)

const START_SIGN := 15.0             # pixels


## Beside the map. False as long as nobody knows how large it is.
func is_outside(p: Vector2) -> bool:
	var map: Variant = edits.scenario.get("map")
	if not map is Dictionary:
		return false
	# A survey of the map that was here before says nothing about this one.
	var half: float = map_data.half_of(map, survey if map_data.is_map_of(survey, map) else {})
	return half > 0.0 and maxf(absf(p.x), absf(p.y)) >= half


## The nearest spot at which a line of this layer may have a point. Roads, rivers, woods and fields may go on past the edge.
func kept_in(p: Vector2, layer: String) -> Vector2:
	var map: Variant = edits.scenario.get("map")
	var half: float = map_data.half_of(map, survey if map_data.is_map_of(survey, map) else {}) if map is Dictionary else 0.0
	if half <= 0.0:
		return p
	if layer in ["country.roads", "country.rivers", "country.woods", "country.fields"]:
		half += 390.0
	elif layer in ["works", "buildings"]:
		half -= 7.0
	return p.clampf(-half, half)


func house_at(p: Vector2) -> Dictionary:
	var found: String = houses.at(p)
	if found == "":
		found = houses.at(p, 2.0)
	return houses.entry(found) if found != "" else {}


# --- Choosing ------------------------------------------------------------------------------------

## `layer_changed` and `chosen_changed` often come together. While the first of the two is heard, this is true, so that a long sheet
## isn't made twice in a row.
var more_comes := false


func choose(which: Array) -> void:
	var now := which.filter(func(id: String) -> bool: return entry(id) != null)
	if now == chosen:
		return
	if before_choosing.is_valid():
		before_choosing.call()
		now = now.filter(func(id: String) -> bool: return entry(id) != null)
	chosen = now
	spots = []
	if not chosen.is_empty() and not chosen.any(func(id: String) -> bool: return row_of(id) == layer):
		layer = row_of(chosen[0])
		more_comes = true
		layer_changed.emit()
		more_comes = false
	chosen_changed.emit()


func choose_also(id: String) -> void:
	var with: Array = edits.with_parts([id])
	if with.is_empty():
		with = [id]
	var now := chosen.duplicate()
	for one in with:
		if id in chosen:
			now.erase(one)
		elif not one in now:
			now.append(one)
	choose(now)


## Everything that lies in the area as a whole.
func choose_in(area: Rect2, before: Array) -> void:
	var now := before.duplicate()
	for thing in things():
		if is_locked(thing[0]) or (mission.part_of(thing[0]) != "") != (work == "mission") or not is_framed(thing[1]):
			continue
		if not thing[0] in now and area.encloses(map_data.bounds_of(thing[1], thing[2])):
			now.append(thing[0])
	if has_houses_in_hand():
		for id in houses.inside(area):
			if not id in now:
				now.append(id)
	choose(now)


## Whether a frame and a pull take the houses of the map along. While other things are in hand only a click does, or every
## frame drawn around trenches in a village would take the village, too.
func has_houses_in_hand() -> bool:
	return work == "map" and layer in ["buildings", "changes"] and not hidden.has("buildings") and not locked.has("buildings")


## Of the land, a frame only takes what is of the layer in hand. Otherwise every frame would find a wood.
func is_framed(which: String) -> bool:
	return which == layer or not is_land(which) and not is_land(layer)


func choose_all() -> void:
	choose(ids(layer).filter(func(id: String) -> bool: return not is_locked(id)) if not hidden.has(layer) else [])


## Everything of the same kinds as what is chosen, in its layers: all the trees, all the wrecks. Houses that the map has by
## itself stay out, there are hundreds.
func choose_alike() -> void:
	var like := {}
	for id in chosen:
		like[_kind_mark(id)] = true
	choose(things().map(func(t: Array) -> String: return t[0]).filter(func(id: String) -> bool:
		return id in chosen or like.has(_kind_mark(id)) and not is_locked(id)))


func can_choose_alike() -> bool:
	return work == "map" and not chosen.is_empty() and not chosen.any(houses.is_one)


func _kind_mark(id: String) -> String:
	var e: Dictionary = entry(id)
	return "%s %s %s" % [layer_of(id), e.get("kind", ""), is_same(e.get("gone"), true)]


func bounds_of_chosen() -> Rect2:
	var out := Rect2()
	for id in chosen:
		var one: Rect2 = map_data.bounds_of(layer_of(id), drawn(id))
		out = one if id == chosen[0] else out.merge(one)
	return out


func chosen_locked() -> bool:
	return chosen.any(is_locked)


## What can be taken elsewhere. The mark on a house of the map that is gone or in ruins stays where that house was.
func movable() -> Array:
	return chosen.filter(func(id: String) -> bool: return layer_of(id) != "changes")


func can_turn() -> bool:
	if movable().is_empty() or chosen_locked() or not chosen.any(func(id: String) -> bool: return not points_of(id).is_empty()):
		return false
	if chosen.size() == 1 and shape_of(chosen[0]) == "line" and points_of(chosen[0]).size() < 2:
		return false
	return chosen.size() > 1 or layer_of(chosen[0]) == "groups" or shape_of(chosen[0]) in ["line", "area", "box"] or map_data.fields_of(layer_of(chosen[0]), entry(chosen[0])).has("facing")


## What the brush makes of one of its settings. `by` in steps, such as 1 or -1.
func turn_brush(f: String, by: int) -> void:
	var about: Dictionary = map_data.fields_of(tool.layer, {"kind": tool.kind}).get(f, {})
	if about.is_empty():
		return
	set_brush(f, clampf(brush_value(f) + by * float(about.get("step", 1)), about.get("least", 0), about.get("most", 100)))


## Whether the tool in hand is a brush.
func paints() -> bool:
	return tool.layer in map_data.BRUSHED


func set_brush(f: String, to: float) -> void:
	if not brush.has(tool.kind):
		brush[tool.kind] = {}
	brush[tool.kind][f] = int(to) if to == floorf(to) else to
	brush_changed.emit()


func brush_value(f: String, layer_ := "", kind := "") -> float:
	kind = tool.kind if kind == "" else kind
	return float(brush.get(kind, {}).get(f, map_data.fields_of(tool.layer if layer_ == "" else layer_, {"kind": kind}).get(f, {}).get("usual", 0)))


# --- Layers and tools ----------------------------------------------------------------------------

func take_layer(which: String) -> void:
	if which == layer:
		return
	layer = which
	if tool.layer != "":
		take_tool("", "")
	if chosen.any(func(id: String) -> bool: return row_of(id) != which):
		more_comes = true
		choose([])
		more_comes = false
	layer_changed.emit()


func take_tool(which: String, kind: String) -> void:
	if tool.layer == which and tool.kind == kind:
		return
	# Another unit is still for the same player.
	var for_role: bool = which == "groups" and tool.layer == "groups" and _like.has("seat")
	tool = {"layer": which, "kind": kind}
	_like = {"side": _like.side, "seat": _like.seat} if for_role else {}
	if which != "":
		if hidden.has(which):
			show_layer(which, true)
		if which != layer:
			layer = which
			layer_changed.emit()
		choose([])
	tool_changed.emit()


var _like := {}       # what the next ones take over from the thing that "Another like this" was asked for


## A unit in the hand, and whatever is placed now is led by this player role.
func place_for(role: String) -> void:
	side = mission.side_of(role)
	take_tool("", "")
	take_tool("groups", "rifles")
	_like = {"side": side, "seat": mission.name_of(role)}
	tell(say("seat.place_for", {"who": mission.title(role)}))


## Takes the tool that makes this thing, with its size, floors, side and the like, so that a click puts down one more.
func more_like(id: String) -> void:
	var found: Variant = entry(id)
	var which := row_of(id)
	if not found is Dictionary or not which in ["groups", "areas"] and is_mission(which):
		return
	if houses.is_one(id):
		found = houses.as_own(found)
	var kind := str(found.get("kind", ""))
	var like := {}
	if which == "groups":
		var units: Array = found.units if found.get("units") is Array else []
		if units.is_empty() or not mission.all_units().has(units[0]):
			return
		kind = units[0]
		like["units"] = units
		for f in ["side", "seat", "facing"]:
			if found.has(f):
				like[f] = found[f]
	else:
		if not kind in kinds(which):
			return
		var fields: Dictionary = map_data.fields_of("places" if which == "areas" else which, found)
		for f in fields:
			# Every house has a look of its own, and lists have places in them.
			if found.has(f) and not f in ["seed", "locked"] and not found[f] is Array and not found[f] is Dictionary:
				like[f] = found[f]
	take_tool("", "")
	if like.has("side"):
		side = str(like.side)
	many["way"] = "one"
	rows["way"] = "one"
	take_tool(which, kind)
	_like = like.duplicate(true)
	tool_changed.emit()


func show_layer(which: String, on: bool) -> void:
	if on:
		hidden.erase(which)
	else:
		hidden[which] = true
		choose(chosen.filter(func(id: String) -> bool: return row_of(id) != which))
	_things_known = false
	_ground_things_known = false
	seen_changed.emit()


func lock_layer(which: String, on: bool) -> void:
	if on:
		locked[which] = true
		choose(chosen.filter(func(id: String) -> bool: return row_of(id) != which))
	else:
		locked.erase(which)
	seen_changed.emit()


## [""] for a layer that has only one kind.
func kinds(which: String) -> Array:
	match which:
		"groups": return mission.all_units().keys()
		"areas", "routes": return [""]
	if is_mission(which):
		return []
	var all: Array = map_data.kinds(which)
	return all if not all.is_empty() else ([""] if map_data.about(which).has("one") else [])


func kind_name(which: String, kind: String) -> String:
	if which == "groups" and kind != "":
		return mission.unit_name(kind)
	if is_mission(which) or mission.ONES.has(which):
		return say("one." + mission.ONES.get(which, which.trim_suffix("s")))
	return called("kind." + (kind if kind != "" and map_data.kinds(which).has(kind) else which), str(map_data.about(which, {"kind": kind} if kind != "" else {}).get("one", say("layer." + which))))


## What else makers may type when they look for this kind in a list.
func other_words(which: String, kind: String) -> String:
	return str(look.words.get("map.also.%s%s" % [which.trim_prefix("country."), "." + kind if kind != "" else ""], ""))


## A name out of the list of words, in the maker's language if somebody has translated it.
func called(key: String, otherwise: String) -> String:
	return say(key) if look.words.has("map." + key) else otherwise


## The name of a thing for people: its own, or its kind and number.
func title_of(id: String) -> String:
	if mission.part_of(id) != "":
		return mission.title(id)
	var found = entry(id)
	if found is Dictionary and found.get("name") is String and found.name != "":
		return look.plain(words_of.call(found.name) if words_of.is_valid() else found.name, 60)
	if houses.is_one(id):
		return say("one.of_map", {"what": kind_name("buildings", str(found.get("kind", "house")))})
	# "comm_trench_2" got its name by itself, so it is called like its tool.
	var name := name_of(id)
	var kind := str(found.get("kind", "")) if found is Dictionary else ""
	if kind != "" and map_data.kinds(layer_of(id)).has(kind) and name.trim_prefix(kind).trim_prefix("_").is_valid_int() and name.begins_with(kind + "_"):
		return "%s %s" % [kind_name(layer_of(id), kind), name.trim_prefix(kind + "_")]
	return mission.readable(name)



const NEAR_TOWN := 250.0
const SIDES := ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]      # clockwise, as angles go

## Where a piece of land lies, for lists full of "Road 3" and "Wood 5": which towns a road joins, and near which town the rest is.
func where_is(id: String) -> String:
	var layer := layer_of(id)
	if not entry(id) is Dictionary or not layer.begins_with("country.") or layer in ["country.towns", "country.starts"]:
		return ""
	var towns := ids("country.towns")
	if layer in ["country.roads", "country.rivers"]:
		var passed := []
		for p in points_of(id):
			for town in towns:
				if town not in passed and entry(town) is Dictionary and hold_of(town).distance_to(p) < map_data.width_of("country.towns", entry(town)) * 0.5 + 30.0:
					passed.append(town)
		if passed.size() > 1:
			return say("where.joins", {"from": title_of(passed[0]), "to": title_of(passed[-1])})
		if passed.size() == 1:
			return say("where.near", {"town": title_of(passed[0])})
	var at: Vector2 = map_data.middle_of(layer, drawn(id)) if shape_of(id) != "line" else points_of(id)[points_of(id).size() / 2] if not points_of(id).is_empty() else Vector2.ZERO
	var best := ""
	var least := INF
	for town in towns:
		if not entry(town) is Dictionary:
			continue
		var far: float = hold_of(town).distance_to(at) - map_data.width_of("country.towns", entry(town)) * 0.5
		if far < least:
			best = town
			least = far
	if least < NEAR_TOWN:
		return say("where.near", {"town": title_of(best)})
	var half: float = map_data.half_of(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	if at.length() < half * 0.25:
		return say("where.middle")
	return say("where.side", {"side": say("sight.side." + SIDES[posmod(roundi(at.angle() / TAU * 8.0), 8)])})


func tool_shape() -> String:
	match tool.layer:
		"": return ""
		"groups": return "spot"
		"areas": return "circle"
		"routes": return "line"
		"changes": return "frame"
		"buildings", "props", "craters":
			if plans_many():
				return "line" if way_of_many() == "street" else "frame"
	return map_data.shape_of(tool.layer, {"kind": tool.kind} if tool.kind != "" else {})


## A new thing as the tool would make it, with these points.
func entry_with_tool(line: PackedVector2Array) -> Dictionary:
	if line.is_empty():
		return {}
	match tool.layer:
		"groups":
			var group := {"side": side, "units": [tool.kind], "at": map_data.to_data(line[0])}
			var seat: String = mission.first_seat(side)
			if seat != "":
				group["seat"] = seat
			if _like.get("side") == side:
				group.merge(_like.duplicate(true), true)
			return group
		"areas":
			var area: Dictionary = map_data.fresh("places", "", line[0])
			area.merge(_like, true)
			return area
		"routes": return {"path": Array(line).map(func(p: Vector2) -> Array: return map_data.to_data(p))}
	var made: Dictionary = map_data.fresh(tool.layer, tool.kind, line[0])
	if made.is_empty():
		return {}
	made.merge(_like, true)
	var points := []
	for p in line:
		points.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
	# One on its own looks at the road beside it, and a car stands along it. Pulling while placing turns it otherwise.
	if line.size() == 1 and (tool.layer == "buildings" or made.get("kind") in ["car", "truck"]) and made.has("facing"):
		var road: Dictionary = map_data.snap(line[0], edits.scenario, survey, {"to": ["road"], "room": 30.0 if tool.layer == "buildings" else 8.0})
		if road.to == "road":
			var way: float = map_data.degrees(road.at - line[0]) if tool.layer == "buildings" else road.facing
			if tool.layer != "buildings" or road.at.distance_to(line[0]) > 0.5:
				made["facing"] = posmod(roundi(way / 90.0) * 90, 360)
				# With "Snap", one that would stand a little on the road stands beside it.
				if tool.layer == "buildings" and snap_things:
					_know_ground()
					var back: Vector2 = road.at.direction_to(line[0])
					var by: float = street.check.off_the_road(map_data.footprint(made), back, BESIDE)
					if is_finite(by) and by > 0.0:
						made["at"] = map_data.to_data(line[0] + back * by)
	if tool.layer == "buildings" and many.yard != "none" and map_data.fields_of("buildings", made).has("yard"):
		made["yard"] = many.yard
	if crosses():
		points = Array(over_water(line)).map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
	match tool_shape():
		"line": made["points"] = points
		"area": made["outline"] = points
	if tool.layer in map_data.BRUSHED:
		made.merge(brush.get(tool.kind, {}), true)
	if tool.layer == "works" or tool.layer == "country.starts":
		made["side"] = side
	if tool.layer == "works" and map_data.about("works", made).get("faces", false) and not _like.has("facing"):
		_face_enemy(made, line)
	if tool.layer == "country.towns":
		made["name"] = _town_name()
	return made


## Works are built against somebody, so a new one looks to where the others are: their nearest group, or their starting place. A
## line only looks to one of its two sides.
func _face_enemy(made: Dictionary, line: PackedVector2Array) -> void:
	var from := line[0].lerp(line[-1], 0.5)
	var there := nearest_enemy(from)
	if not there.is_finite() or there.distance_to(from) < 1.0:
		return
	var way: float = map_data.degrees(there - from)
	if made.has("points"):
		var left: float = map_data.facing_of(made)
		if line.size() > 1 and absf(angle_difference(deg_to_rad(left), deg_to_rad(way))) > PI * 0.5:
			made["facing"] = posmod(roundi(left) + 180, 360)
	else:
		made["facing"] = posmod(roundi(way / 15.0) * 15, 360)


## Where the others are, seen from here: their nearest group, or their starting place. INF if they are nowhere yet.
func nearest_enemy(from: Vector2) -> Vector2:
	var there := Vector2.INF
	for which in ["groups", "country.starts"]:
		for id in ids(which):
			var other: Variant = entry(id)
			if other is Dictionary and other.get("side") is String and other.side != side and map_data.is_point(other.get("at")):
				if map_data.point(other.at).distance_to(from) < there.distance_to(from):
					there = map_data.point(other.at)
		if there.is_finite():
			break
	return there


## Which way trenches and guns look together, as a direction. ZERO if none does, or if they look all around.
func front_of(all: Array) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for e in all:
		if e is Dictionary and str(e.get("kind")) in FIGHTS:
			sum += map_data.direction(map_data.facing_of(e))
			count += 1
	return sum.normalized() if count > 0 and sum.length() > count * 0.7 else Vector2.ZERO


const FIGHTS := ["trench", "foxhole", "gun_nest"]       # men shoot from these. The way to them may run anywhere


func road_near(at: Vector2) -> Dictionary:
	return map_data.snap(at, edits.scenario, survey, {"to": ["road"], "room": 30.0})


## How far a piece has to be turned at this spot so that it stands right by itself: along a road it was made for (`road` is how
## that road runs in it), and with its front to the enemy.
func turn_for(piece: Dictionary, at: Vector2, road := -1) -> int:
	var things := []
	var quarters := false            # houses, cars and trucks only stand square to the map
	for layer in ["works", "buildings", "props"]:
		for e in piece.get(layer, {}).values() if piece.get(layer) is Dictionary else []:
			if e is Dictionary:
				things.append([layer, e])
				quarters = quarters or map_data.fields_of(layer, e).get("facing", {}).get("step") == 90
	var front := front_of(things.filter(func(t: Array) -> bool: return t[0] == "works").map(func(t: Array) -> Dictionary: return t[1]))
	var there := nearest_enemy(at)
	var way: float = map_data.degrees(there - at) if there.is_finite() and there.distance_to(at) > 1.0 else 0.0
	var turned: float = way - map_data.degrees(front) if front != Vector2.ZERO and there.is_finite() else 0.0
	if road >= 0:
		var near := road_near(at)
		if near.to == "road":
			var along: float = near.facing - road
			if front != Vector2.ZERO and absf(angle_difference(deg_to_rad(along), deg_to_rad(turned))) > PI * 0.5:
				along += 180.0
			turned = along
	var step := 90 if quarters else 15
	return posmod(roundi(turned / step) * step, 360)


# A name that no town here has yet. The next one stays the same until it is used.
func _town_name() -> String:
	var used := ids("country.towns").map(title_of)
	var free := TOWNS.filter(func(n: String) -> bool: return not n in used)
	return free[_look_of % free.size()] if not free.is_empty() else ""

const TOWNS := ["Aldercroft", "Birch End", "Cold Ash", "Dray Bridge", "Elmstead", "Fernley", "Goose Green", "Hollin", "Ivy Cross", "Kettle Hill", "Larkfield", "Marl Pit", "Nether Combe",
	"Old Ferry", "Pine Lodge", "Quarry Bank", "Rushmere", "Stone Barn", "Thornby", "Upper Mill", "Vine Court", "Westering", "Yarrow", "Millbrook", "Ashby Lane", "Red Gate"]


# --- Many houses at once -------------------------------------------------------------------------

var _ground_known := false       # `street.check` has looked at the map as it is now
const MOST_IN_HAND := 60
const AROUND_ONE := 25.0          # metres, an area no larger than this belongs to the building in it
var _ground_without := []        # [ids, step]: `street.check` has looked at the map without these
var ground_says := Callable()    # called with (layer, entry), gives why the standing map has no room for it. "" on the flat map
var _planned := []               # [what was asked, the answer]
var _planned_roads := []
var _look_of := randi_range(1, 999999)


func plans_many() -> bool:
	return tool.layer == "buildings" and many.way != "one" or can_strew() and rows.way != "one"


## How many buildings have a yard already.
func with_yards() -> int:
	return edits.ids("buildings").filter(func(id: String) -> bool: return str(entry(id).get("yard", "none")) != "none").size()


## Whether the tool lays a bridge or a causeway: a straight line from one bank to the other.
func crosses() -> bool:
	return tool.layer == "props" and map_data.about("props", {"kind": tool.kind}).get("crosses", false)


## A line over water as a bridge needs it, from dry ground to dry ground. From one point in the water, the shortest way across.
## `anew`: water may have been drawn in the step that is still under way.
func over_water(line: PackedVector2Array, anew := false) -> PackedVector2Array:
	_ground_known = _ground_known and not anew
	_know_ground()
	return street.check.across(line)


## Moves the ends of a bridge that is too short on to dry ground. False if that changes nothing.
func reach_over(id: String, only_ask := false) -> bool:
	var line := over_water(points_of(id))
	if line.size() != 2 or map_data.length_of(line) - map_data.length_of(points_of(id)) < 0.5 or map_data.length_of(line) > map_data.about("props", entry(id)).most:
		return false
	if not only_ask:
		edits.begin(say("do.reach_over"))
		edits.change(id, {"points": Array(line).map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)])})
		edits.finish()
	return true


const GAP_ROOM := 1.5             # metres beside a road that stay free, too
const LEAST_LEFT := 6.0           # a rest shorter than this isn't worth keeping

## Parts a trench or a ditch where roads cross it, so that vehicles get through. False if that changes nothing or leaves nothing.
func leave_gap(id: String, only_ask := false) -> bool:
	var before: Variant = entry(id)
	if not before is Dictionary or map_data.shape_of("works", before) != "line":
		return false
	var line := points_of(id)
	var land: Dictionary = map_data.land(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	var mine: float = map_data.width_of("works", before) * 0.5
	var roads := []              # [points, how far they reach]
	for road in land.roads.values() + (survey.streets if survey.get("streets") is Array else []):
		if road is Dictionary:
			roads.append([map_data.points_of("country.roads", road), map_data.width_of("country.roads", road) * 0.5 + mine + GAP_ROOM])
	var left := [PackedVector2Array()]
	var cut := false
	for i in line.size():
		var from := line[maxi(i - 1, 0)]
		var steps := maxi(1, ceili(from.distance_to(line[i]))) if i > 0 else 1
		for k in range(1, steps + 1):
			var p := from.lerp(line[i], float(k) / steps)
			if roads.any(func(road: Array) -> bool: return map_data.distance_to_line(road[0], p) < road[1]):
				cut = true
				if not left[-1].is_empty():
					left.append(PackedVector2Array())
			elif k == steps or left[-1].is_empty():
				left[-1].append(p)
			elif steps > 1 and roads.any(func(road: Array) -> bool: return map_data.distance_to_line(road[0], from.lerp(line[i], float(k + 1) / steps)) < road[1]):
				left[-1].append(p)
	left = left.filter(func(part: PackedVector2Array) -> bool: return part.size() > 1 and map_data.length_of(part) >= LEAST_LEFT)
	if not cut or left.is_empty():
		return false
	if not only_ask:
		edits.begin(say("do.leave_gap"))
		for i in left.size():
			var points := Array(left[i]).map(func(p: Vector2) -> Array: return map_data.to_data(p))
			if i == 0:
				edits.change(id, {"points": points})
			else:
				edits.add("works", before.duplicate(true).merged({"points": points}, true))
		edits.finish()
	return true


## Whether the tool puts something small on a spot, of which people want many.
func can_strew() -> bool:
	return tool.layer == "craters" or tool.layer == "props" and map_data.shape_of("props", {"kind": tool.kind}) == "spot"


## How the tool in hand lays many: "one", "street" or "area".
func way_of_many() -> String:
	return many.way if tool.layer == "buildings" else rows.way if can_strew() else "one"


func _know_ground() -> void:
	if not _ground_known:
		_ground_known = true
		_ground_without = []
		street.check.check(edits.scenario, survey)


## What the check would say about what is being moved, turned or pulled right now: id -> why. The things in the hand don't count
## for each other.
func troubles_in_hand() -> Dictionary:
	if chosen.size() > MOST_IN_HAND or not edits.is_under_way():
		return {}
	var now := [chosen.duplicate(), edits.last_step()]
	if _ground_without != now:
		_look_without(chosen)
		_ground_without = now
	var out := {}
	for id in chosen:
		var why: String = street.check.trouble(layer_of(id), entry(id)) if entry(id) != null else ""
		if why != "":
			out[id] = why
	return out


# `street.check` looks at the map as if these weren't there.
func _look_without(some: Array) -> void:
	var rest: Dictionary = edits.scenario.duplicate()
	rest["map"] = rest.get("map", {}).duplicate()
	for id in some:
		var at: Array = map_data.split(id)
		if at.size() == 2 and at[0] in ["buildings", "works", "props", "craters"]:
			rest.map[at[0]] = rest.map[at[0]].duplicate()
			rest.map[at[0]].erase(at[1])
		elif at.size() == 2 and at[0] == "country.towns" and entry(id) != null and edits.entry(id) != null:
			rest.map["country"] = rest.map.country.duplicate()
			rest.map.country["towns"] = rest.map.country.towns.duplicate()
			rest.map.country.towns.erase(at[1])
	street.check.check(rest, survey)
	_ground_known = false
	_ground_without = []


## Sets something down at the nearest spot where the check has nothing against it, in circles around where it is. False if there
## is none near enough: then nothing changes.
func to_free_spot(id: String) -> bool:
	if not entry(id) is Dictionary or not can_go_free(id) or is_locked(id):
		return false
	if layer_of(id) in AMONG_LAND:
		return _to_free_land(id)
	var whole := goes_free_with(id)
	if whole.size() > 1:
		return _whole_to_free_spot(whole)
	_look_without([id])
	var step := 20.0 if layer_of(id) == "country.towns" else 3.0
	var by := Vector2.INF
	for ring in range(1, RINGS + 1):
		var spots := 6 * ring
		for i in spots:
			var there := Vector2.from_angle(TAU * i / spots) * step * ring
			if street.check.trouble(layer_of(id), map_data.placed(layer_of(id), entry(id), there)) == "":
				by = there
				break
		if by != Vector2.INF:
			break
	if by == Vector2.INF:
		return false
	choose([id])
	nudge(by)
	return true


## What has to go along so that this one doesn't leave the piece it belongs to. Only this one if the piece brings land with it, or
## something of it is locked: then nobody can say where all of it fits.
func goes_free_with(id: String) -> Array:
	var whole: Array = edits.with_parts([id])
	return whole if whole.all(func(one: String) -> bool: return layer_of(one) in ["buildings", "works", "props", "craters"] and not is_locked(one)) else [id]


# In larger steps than one thing alone, because a piece is larger. What the parts say of each other stays as it was, so they don't count.
func _whole_to_free_spot(whole: Array) -> bool:
	_look_without(whole)
	var from := Time.get_ticks_msec()
	for ring in range(1, RINGS + 1):
		var spots := 6 * ring
		for i in spots:
			var there := Vector2.from_angle(TAU * i / spots) * 8.0 * ring
			if whole.all(func(one: String) -> bool: return street.check.trouble(layer_of(one), map_data.placed(layer_of(one), entry(one), there)) == ""):
				choose(whole)
				nudge(there)
				return true
			if Time.get_ticks_msec() - from > LONG_ENOUGH:
				return false
	return false

const RINGS := 14
const AMONG_LAND := ["country.lakes", "country.starts", "country.plateaus", "country.hills"]          # only a check of the whole map knows where these fit


func can_go_free(id: String) -> bool:
	return layer_of(id) in ["buildings", "works", "props", "country.towns"] or layer_of(id) in AMONG_LAND


# The nearest spot where the check has nothing to say that it wouldn't say without this thing. Each look goes through the whole map,
# so after `LONG_ENOUGH` this gives up: the maker waits for it. A plateau without a ramp has none anywhere.
func _to_free_land(id: String) -> bool:
	var at: Array = map_data.split(id)
	var moved: Dictionary = edits.scenario.duplicate()
	moved["map"] = moved.map.duplicate()
	moved.map["country"] = moved.map.country.duplicate()
	var layer: String = at[0].substr(LAND.length())
	moved.map.country[layer] = moved.map.country[layer].duplicate()
	var said := func() -> Array:
		return street.check.check(moved, survey, code_land).filter(func(f: Dictionary) -> bool: return f.level != "note").map(func(f: Dictionary) -> String: return str(f.text))
	var with_it := [id] + tops_of(id)
	for one in with_it:
		moved.map.country[layer].erase(name_of(one))
	var before: Array = said.call()
	_ground_known = false
	_ground_without = []
	var from := Time.get_ticks_msec()
	# Something large has to go further, and there isn't time to look everywhere.
	var step := clampf(map_data.bounds_of(at[0], entry(id)).size.length() * 0.2, 25.0, 60.0)
	for ring in range(1, RINGS + 1):
		for i in 12:
			var by := Vector2.from_angle(TAU * i / 12.0) * step * ring
			for one in with_it:
				moved.map.country[layer][name_of(one)] = map_data.placed(at[0], entry(one), by)
			if said.call().all(func(text: String) -> bool: return text in before or "has no ramp" in text):
				choose([id])
				nudge(by)
				return true
			if Time.get_ticks_msec() - from > LONG_ENOUGH:
				return false
	return false

const LONG_ENOUGH := 2500


## How far something outside the map has to go to be on it. ZERO if it is there, or too long for the map.
func way_onto_map(id: String) -> Vector2:
	var half: float = map_data.half_of(edits.scenario.get("map", {}), survey) - ONTO_MAP
	var points := points_of(id)
	if half <= 0.0 or points.is_empty():
		return Vector2.ZERO
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	if maxf(box.size.x, box.size.y) > half * 2.0:
		return Vector2.ZERO
	return box.position.clamp(Vector2(-half, -half), Vector2(half, half) - box.size) - box.position

const ONTO_MAP := 65.0               # metres from the edge, so that starting places are content, too


func bring_onto_map(id: String) -> void:
	choose([id])
	nudge(way_onto_map(id))


## Puts a ford onto the river that is nearest to it.
func ford_to_river(id: String) -> bool:
	var at: Vector2 = map_data.middle_of(layer_of(id), entry(id))
	var best := Vector2.INF
	for river in map_data.land(edits.scenario.get("map", {}), survey).rivers.values():
		var line: PackedVector2Array = map_data.points_of("country.rivers", river)
		for i in range(1, line.size()):
			var there := Geometry2D.get_closest_point_to_segment(at, line[i - 1], line[i])
			if at.distance_to(there) < at.distance_to(best):
				best = there
	if best == Vector2.INF or is_locked(id):
		return false
	choose([id])
	nudge(best - at)
	return true


## What all that is chosen was placed or put together as, such as "strongpoint_1". "" if there is more, or something else, too.
func one_part() -> String:
	var parts := {}
	for id in chosen:
		parts[str(entry(id).get("part_of", ""))] = true
	return parts.keys()[0] if parts.size() == 1 and chosen.size() > 1 else ""


## What the check says names things as the file does: "house_1". Here they are called as in the list, and in the maker's language.
func in_names(text: String) -> String:
	var better: Array = advice.on_land(text) if advice != null else []
	if not better.is_empty():
		for key in better[1]:
			better[1][key] = _named_by_check(better[1][key])
		return say("land_problem." + better[0], better[1])
	var pieces: PackedStringArray = text.split("\"")
	for i in range(1, pieces.size(), 2):
		pieces[i] = _named_by_check(pieces[i])
	return look.again("\"".join(pieces))


func _named_by_check(name: String) -> String:
	for which in NAMED_BY_CHECK:
		if entry(which + "." + name) is Dictionary:
			return title_of(which + "." + name)
	return name

const NAMED_BY_CHECK := ["buildings", "works", "props", "craters", "changes", "country.towns", "country.roads", "country.rivers", "country.lakes", "country.fords", "country.woods",
	"country.fields", "country.plateaus", "country.hills", "country.starts", "places", "groups"]


## What the check would say about this new thing, "" if nothing.
func trouble_with(which: String, new: Dictionary) -> String:
	if not which in ["buildings", "works", "props", "craters", "country.towns"]:
		return ""
	_know_ground()
	return street.check.trouble(which, new)


## Whether something stands in this area that can come down.
func has_building(area: String) -> bool:
	_know_ground()
	return entry(area) is Dictionary and street.check.has_building(entry(area))


## What the tool would build along this line, or in the area between its first and last point.
func plan(line: PackedVector2Array) -> Array:
	if line.size() < 2:
		return []
	var small := can_strew()
	var most: int = int(map_data.limits.get(tool.layer, 200)) - edits.ids(tool.layer).size()
	var ask := [line, tool.kind, (rows if small else many).duplicate(), _look_of, most]
	if not _planned.is_empty() and _planned[0] == ask:
		return _planned[1]
	_know_ground()
	var how := {"layer": tool.layer, "kind": tool.kind, "seed": _look_of, "most": most}
	how.merge(rows if small else many)
	how["yards"] = int(map_data.limits.get("yards", 0)) - with_yards()
	var out: Array = []
	if small:
		out = street.row(line, how) if rows.way == "street" else street.strewn(Rect2(line[0], Vector2.ZERO).expand(line[-1]), how)
		_planned = [ask, _that_fit(out)]
		return _planned[1]
	out = street.along(line, how) if many.way == "street" else street.inside(Rect2(line[0], Vector2.ZERO).expand(line[-1]), how)
	_planned = [ask, _that_fit(out)]
	return _planned[1]


# In 3D the ground itself is asked, too: it knows more than the plan of the map does.
func _that_fit(all: Array) -> Array:
	return all.filter(func(one: Dictionary) -> bool: return ground_says.call(tool.layer, one) == "") if ground_says.is_valid() else all


## The roads that come with the houses of `plan`, if the maker wants any.
func plan_roads(line: PackedVector2Array) -> Array:
	if tool.layer != "buildings" or not many.road or plan(line).is_empty():
		return []
	var ask := [_planned[0], survey.get("country", {}).get("roads", {}).size()]
	if not _planned_roads.is_empty() and _planned_roads[0] == ask:
		return _planned_roads[1]
	var roads: Array = street.ways(line) if many.way == "street" else street.ways_inside(Rect2(line[0], Vector2.ZERO).expand(line[-1]), many.merged({"kind": tool.kind}))
	roads = led_on(roads, plan(line))
	_planned_roads = [ask, roads]
	return roads


## These new roads, joined to one that is there already.
func led_on(roads: Array, beside: Array) -> Array:
	return street.joined(roads, beside, func(p: Vector2) -> Variant:
		var near: Dictionary = map_data.snap(p, edits.scenario, survey, {"to": ["road"], "room": 120.0})
		return near.at if near.to == "road" else null)


## All of them, as one step.
func add_many(line: PackedVector2Array) -> void:
	var all := plan(line)
	var layer_: String = tool.layer
	var words := "_things" if can_strew() else "_many"
	if all.is_empty():
		if has_room(layer_):
			edits.why = ""
			tell(say("hint.no_ground" + ("_things" if can_strew() else "")))
		return
	var roads := plan_roads(line)
	edits.begin(say("do.add" + words, {"count": all.size()}))
	var made := []
	if not roads.is_empty() and own("country.roads"):
		for road in roads:
			if edits.add("country.roads", {"points": Array(road).map(func(p: Vector2) -> Array: return map_data.to_data(p))}) == "":
				tell(edits.why)
	for house in all:
		var id: String = edits.add(layer_, house)
		if id == "":
			tell(edits.why)
			break
		made.append(id)
	edits.finish()
	_look_of = randi_range(1, 999999)
	choose(made)
	if all.size() + edits.ids(layer_).size() - made.size() >= int(map_data.limits.get(layer_, 200)):
		has_room(layer_)
	else:
		tell(say("hint.added" + words, {"count": made.size()}))


var _rolled := {}                # the hills of the last roll: id -> as they were made


## Hills all over the map, as wide and high as the brush says. Those of the roll before go, if the maker hasn't touched them.
func roll_hills() -> void:
	var which := "country.hills"
	if is_locked(which) or not own(which):
		return
	var before: Array = _rolled.keys().filter(func(id: String) -> bool: return entry(id) == _rolled[id])
	var map: Dictionary = edits.scenario.map.duplicate() if edits.scenario.get("map") is Dictionary else {}
	map["country"] = map.country.duplicate() if map.get("country") is Dictionary else {}
	map.country["hills"] = map.country.hills.duplicate() if map.country.get("hills") is Dictionary else {}
	for id in before:
		map.country.hills.erase(id.get_slice(".", 2))
	var most: int = int(map_data.limits.get("hills", 60)) - map.country.hills.size()
	var all: Array = rolling.roll(map, survey, {"seed": randi_range(1, 999999), "amount": roll_amount, "most": most,
		"width": brush_value("width", which, "hill"), "height": brush_value("height", which, "hill"), "top": brush_value("top", which, "hill")})
	if all.is_empty():
		tell(say("hint.no_hills"))
		return
	edits.begin(say("do.roll_hills", {"count": all.size()}))
	if not before.is_empty():
		edits.remove(before)
	_rolled = {}
	for hill in all:
		var id: String = edits.add(which, hill)
		if id == "":
			tell(edits.why)
			break
		_rolled[id] = entry(id).duplicate(true)
	edits.finish()
	tell(say("hint.rolled", {"count": _rolled.size()}))


## The roads that run into this lake, and how they would lead around it: road -> points.
func roads_around(id: String) -> Dictionary:
	var lake: Variant = entry(id)
	if is_locked("country.roads") or not lake is Dictionary:
		return {}
	var map: Dictionary = edits.scenario.map if edits.scenario.get("map") is Dictionary else {}
	var land: Dictionary = map_data.land(map, survey)
	var free := {}
	_know_ground()
	for n in land.roads:
		# A road that is on a bridge already stays there.
		if not is_locked("country.roads." + str(n)) and not street.check.is_carried(map_data.points_of("country.roads", land.roads[n]), points_of(id), map_data.width_of("country.lakes", lake) * 0.5):
			free[n] = land.roads[n]
	return detour.around(lake, free, map_data.half_of(map, survey), land.lakes.values().filter(func(other: Variant) -> bool: return other != lake))


func lead_around(id: String) -> void:
	edits.begin(say("do.lead_around"))
	if own("country.roads"):
		var ways := roads_around(id)
		for n in ways:
			var road := "country.roads." + str(n)
			if ways[n].size() < 2:
				edits.remove([road])
			else:
				edits.change(road, {"points": Array(ways[n]).map(func(p: Vector2) -> Array: return map_data.to_data(p))})
		tell(say("hint.led_around", {"count": ways.size()}))
	edits.finish()


## The bridges or causeways that would carry the roads over this lake: road -> {"span", "points"}. Only roads that go in on one
## side and come out on another.
func roads_over(id: String) -> Dictionary:
	var out := {}
	var most: int = int(map_data.limits.get("crossings", 0)) - edits.ids("props").filter(func(other: String) -> bool: return map_data.about("props", entry(other)).get("crosses", false)).size()
	var roads: Dictionary = map_data.land(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey).roads
	for n in roads_around(id):
		if out.size() >= most:
			break
		var road: PackedVector2Array = map_data.points_of("country.roads", roads[n])
		var ends: PackedVector2Array = detour.banks(entry(id), road)
		var span := over_water(ends) if ends.size() == 2 else PackedVector2Array()
		if span.size() == 2 and map_data.length_of(span) <= map_data.about("props", {"kind": "bridge"}).most:
			out[n] = {"span": span, "points": detour.over(road, span)}
	return out


## What the map is good for as it is now, with all that the maker has drawn and built (`edit/good_for.gd`).
func what_for() -> Array:
	if _good_step != edits.last_step() or not is_same(_good_survey, survey):
		_good_step = edits.last_step()
		_good_survey = survey
		var map: Dictionary = edits.scenario.map if edits.scenario.get("map") is Dictionary else {}
		var as_it_is := survey.duplicate()
		as_it_is["country"] = map_data.land(map, survey)
		as_it_is["half"] = map_data.half_of(map, survey)
		as_it_is["bridges"] = bridges()
		_good = good_for.read(as_it_is)
	return _good

var _good := []
var _good_step := -1
var _good_survey := {}


## How long a way of so many metres takes, in words: "2 to 3 min on foot".
func time_for(metres: float, drive := false, short := false) -> String:
	var both: Array = good_for.minutes(metres, drive)
	var unit := "min"
	if good_for.seconds(metres, drive)[1] < 100:
		both = good_for.seconds(metres, drive)
		unit = "s"
	var time: String = "%d %s" % [both[0], unit] if both[0] == both[1] else say("one.from_to", {"least": both[0], "most": "%d %s" % [both[1], unit]})
	return time if short else say("one.by_vehicle" if drive else "one.on_foot", {"time": time})


## The way for a vehicle along the roads, without where it begins. Empty if no road helps.
func road_way(from: Vector2, to: Vector2) -> PackedVector2Array:
	read_ways()
	return by_road.way(from, to)


func read_ways() -> void:
	by_road.read(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)


func _lines_of(which: String, land: Dictionary, without := "") -> Array:
	var out := []
	for n in land[which] if land.get(which) is Dictionary else {}:
		if str(n) != without and land[which][n] is Dictionary:
			out.append(map_data.points_of(LAND + which, land[which][n]))
	return out


# How this road, river or route would run with round bends. Where another one meets it, and on a bridge, it stays as it is.
func _with_round_bends(id: String) -> PackedVector2Array:
	var which := layer_of(id)
	var line := points_of(id)
	var stays := []
	if which.begins_with(LAND):
		var land: Dictionary = map_data.land(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
		stays = ways.meetings(line, _lines_of(which.trim_prefix(LAND), land, name_of(id)))
		for other in edits.ids("props"):
			if map_data.about("props", entry(other)).get("crosses", false):
				for end in points_of(other):
					for p in line:
						if p.distance_to(end) < 25.0:
							stays.append(p)
	return ways.rounded(line, stays, int(map_data.limits.get("line_points", 64)))


func can_round_off(id: String) -> bool:
	return layer_of(id) in ["country.roads", "country.rivers"] and shape_of(id) == "line" and not is_locked(id) and _with_round_bends(id) != points_of(id)


func round_off(id: String) -> void:
	do(say("do.round_off"), func(all: Array) -> void:
		for one in all:
			edits.change(one, {"points": Array(_with_round_bends(one)).map(func(p: Vector2) -> Array: return map_data.to_data(p))}))


## Whether a road leads to this town. Also true if nobody knows the roads.
func has_road(id: String) -> bool:
	var land: Dictionary = map_data.land(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	return ways.is_reached(hold_of(id), map_data.width_of("country.towns", entry(id)) * 0.5, _lines_of("roads", land))


## Leads a road from this town to the nearest one, or to the nearest town where there is none.
func lead_road_to(id: String) -> void:
	if not has_room("country.roads"):
		return
	var way := _way_to_road(hold_of(id), ids("country.towns").filter(func(other: String) -> bool: return other != id), "")
	if way.size() < 2:
		tell(say("hint.no_way"))
		return
	edits.begin(say("do.lead_road"))
	var made := ""
	if own("country.roads"):
		made = edits.add("country.roads", {"points": Array(way).map(func(p: Vector2) -> Array: return map_data.to_data(p))})
		tell(say("hint.road_led") if made != "" else edits.why)
	edits.finish()
	if made != "":
		choose([made])


# Straight from here to the nearest road, or to one of these towns if there is none.
func _way_to_road(from: Vector2, towns: Array, without: String) -> PackedVector2Array:
	var land: Dictionary = map_data.land(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	var closed := []
	for which in ["plateaus", "lakes"]:
		for n in land[which] if land.get(which) is Dictionary else {}:
			if land[which][n] is Dictionary:
				closed.append_array(map_data.rim("country.lakes", land.lakes[n], 5.0) if which == "lakes" else [map_data.points_of("country.plateaus", land.plateaus[n])])
	return ways.to_roads(from, _lines_of("roads", land, without), towns.map(hold_of), _lines_of("rivers", land), closed)


const JOINED := 12.0

## Which ends of a road lie in open land: [0], [-1], both or none. One that leaves the map leads somewhere, too.
func loose_ends(id: String) -> Array:
	var line := points_of(id)
	if line.size() < 2:
		return []
	var land: Dictionary = map_data.land(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	var others: Array = _lines_of("roads", land, name_of(id))
	var half: float = map_data.half_of(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	var starts := ids("country.starts").filter(func(one: String) -> bool: return not points_of(one).is_empty()).map(hold_of)
	var is_loose := func(end: int) -> bool:
		var p: Vector2 = line[end]
		if half > 0.0 and maxf(absf(p.x), absf(p.y)) > half - 20.0 or town_at(p) != "" or ways.is_reached(p, JOINED, others):
			return false
		return not starts.any(func(start: Vector2) -> bool: return start.distance_to(p) < 40.0)
	return [0, -1].filter(is_loose)


## Leads the loose end of a road on to the nearest other one. With two of them, the one that has the shorter way.
func join_road(id: String) -> void:
	var line := points_of(id)
	var best := PackedVector2Array()
	var at := 0
	for end in loose_ends(id):
		var way := _way_to_road(line[end], [], name_of(id))
		if way.size() > 1 and (best.is_empty() or map_data.length_of(way) < map_data.length_of(best)):
			best = way
			at = end
	if best.is_empty():
		tell(say("hint.no_way"))
		return
	# A road that would have to turn back on itself ends there from the start, instead of making a spike.
	var last := posmod(at, line.size())
	var before: Vector2 = line[1] if at == 0 else line[last - 1]
	if line.size() > 1 and absf((line[last] - before).angle_to(best[1] - best[0])) > deg_to_rad(110.0):
		line.remove_at(last)
	for p in best.slice(1):
		if at == 0:
			line.insert(0, p)
		else:
			line.append(p)
	do(say("do.join_road"), func(all: Array) -> void:
		for one in all:
			edits.change(one, {"points": Array(line).map(func(p: Vector2) -> Array: return map_data.to_data(p))}))
	tell(say("hint.joined"))


## Leads the ends of a river that lie within the map straight on past its edge, on the side that is nearest.
func lead_to_edge(id: String) -> void:
	var line := points_of(id)
	var half: float = map_data.half_of(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	if line.size() < 2 or half <= 0.0:
		return
	var land: Dictionary = map_data.land(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}, survey)
	var others: Array = _lines_of("rivers", land, name_of(id))
	for end in [0, -1]:
		var p := line[end]
		if maxf(absf(p.x), absf(p.y)) >= half or ways.is_reached(p, map_data.width_of("country.rivers", entry(id)), others):
			continue
		var out := Vector2(signf(p.x) * (half + PAST_EDGE), p.y) if absf(p.x) > absf(p.y) else Vector2(p.x, signf(p.y) * (half + PAST_EDGE))
		if end == 0:
			line.insert(0, out)
		else:
			line.append(out)
	do(say("do.to_the_edge"), func(all: Array) -> void:
		for one in all:
			edits.change(one, {"points": Array(line).map(func(p: Vector2) -> Array: return map_data.to_data(p))}))

const PAST_EDGE := 60.0


func bridge_over(id: String, kind := "bridge") -> void:
	edits.begin(say("do.bridge_over"))
	if own("country.roads") and own("props"):
		var ways := roads_over(id)
		for n in ways:
			edits.add("props", {"kind": kind, "points": Array(ways[n].span).map(func(p: Vector2) -> Array: return map_data.to_data(p))})
			edits.change("country.roads." + str(n), {"points": Array(ways[n].points).map(func(p: Vector2) -> Array: return map_data.to_data(p))})
		tell(say("hint.bridged", {"count": ways.size()}))
	edits.finish()


## The tool for the map's houses over a whole area. It takes the maker's own as well.
func change_houses_in(area: Rect2) -> void:
	var some := houses_in(area, {"half": 0.5, "few": 0.2}.get(to_share, 1.0))
	if some.is_empty():
		tell(why_no_house())
		return
	edits.begin(say("do.gone_many" if to_house == "gone" else "do.ruin_many", {"count": some.size()}))
	var struck := some.map(func(id: String) -> Rect2: return _ground_of(id))
	var made := change_these(some, to_house == "gone")
	if to_craters and to_house != "gone":
		for crater in craters_around(struck):
			edits.add("craters", crater)
	edits.finish()
	if made.size() == some.size():
		tell(say("hint.houses_gone" if to_house == "gone" else "hint.houses_ruined", {"count": some.size()}))


func _ground_of(id: String) -> Rect2:
	return map_data.footprint(entry(id))


## Two or three craters beside each of these, as shells leave them that were meant for the houses. None in what stands there.
func craters_around(struck: Array) -> Array:
	var room: int = int(map_data.limits.craters) - edits.ids("craters").size()
	if struck.is_empty() or room <= 0:
		return []
	_know_ground()
	var out := []
	for i in struck.size():
		var most := mini(3, room - out.size())
		if most > 0:
			out += street.strewn(struck[i].grow(9.0), {"layer": "craters", "kind": "", "seed": _look_of + i, "most": most, "gap": "usual"})
	return out


## The houses that stand whole in an area, the map's and the maker's, or only some of them. A second call over the same ones
## takes some of the rest.
func houses_in(area: Rect2, share := 1.0) -> Array:
	var some: Array = houses.inside(area)
	some += edits.ids("buildings").filter(func(id: String) -> bool: return area.encloses(map_data.footprint(entry(id))) and not is_locked(id) and (share >= 1.0 or entry(id).get("damage", 0) == 0))
	if share < 1.0:
		some.shuffle()
		some = some.slice(0, maxi(1, roundi(some.size() * share)))
	return some


## Gives the ids of what was written down for them.
func change_these(some: Array, gone: bool) -> Array:
	var made := _change_houses(some.filter(houses.is_one), {"gone": true} if gone else {"damage": 100})
	var own_ones := some.filter(func(id: String) -> bool: return not houses.is_one(id))
	if gone:
		edits.remove(own_ones)
	else:
		for id in own_ones:
			edits.change(id, {"damage": 100})
	return made + own_ones


## Says so and gives false when a layer can't hold that much more.
func has_room(which: String, more := 1) -> bool:
	if is_mission(which):
		return true         # `mission.add` counts for itself
	var n := which.trim_prefix(LAND)
	var most := int(map_data.w.starts[1]) if n == "starts" else int(map_data.limits.get(n, 100))
	if ids(which).size() + more <= most:
		return true
	edits.why = ""
	tell(say("hint.full", {"layer": say("layer." + which), "most": most}))
	return false


func add_with_tool(at: Vector2) -> String:
	if not has_room(tool.layer):
		return ""
	if is_mission(tool.layer):
		return _add_to_mission(entry_with_tool(PackedVector2Array([at])))
	if not own(tool.layer):
		return ""
	var made := entry_with_tool(PackedVector2Array([at]))
	if tool.layer == "country.fords":
		var ford: Dictionary = symbols.ford_of(made)
		if ford.is_empty():
			tell(say("hint.ford_river"))
			return ""
		made["at"] = [snappedf(ford.at.x, 0.1), snappedf(ford.at.y, 0.1)]
	return edits.add(tool.layer, made)


## The name of the area or town that a point lies in, "" for open land.
func place_at(p: Vector2) -> String:
	var area := area_at(p)
	return mission.title(area) if area != "" else town_at(p)


const NO_FIGHTERS := ["truck", "medic"]                 # of the enemy they stay where they are put until somebody orders them elsewhere

# A group is called after its unit, with a number from the second one on. One that players have to fight says so, because the
# first squad of the enemy would be "Rifle squad 2" otherwise.
func _add_to_mission(made: Dictionary) -> String:
	if tool.layer == "areas":
		return add_area(made)
	if tool.layer == "routes":
		return mission.add("places", made, say("one.route"))
	var called: String = mission.enemy_name(tool.kind) if mission.is_enemy(str(made.get("side", ""))) else mission.unit_name(tool.kind)
	made["name"] = called + mission.free_name("groups", called).trim_prefix(mission.as_name(called, "group")).replace("_", " ")
	var id: String = mission.add("groups", made, called)
	# Whoever is put beside somebody who has to be freed is there to guard them, and wouldn't by "Go for the enemy".
	if id != "" and mission.is_enemy(str(made.get("side", ""))) and mission.acts(mission.entry(id)) == "hunt":
		var whom := _somebody_to_guard(id)
		if whom != "":
			mission.change(id, {"owner": "story", "order": hold_there(id)})
			tell(say("acts.guards", {"who": mission.title(whom)}))
		elif tool.kind in NO_FIGHTERS:
			mission.change(id, {"owner": "story", "order": hold_there(id)})
			tell(say("acts.no_fighters", {"who": mission.title(id)}))
		else:
			_keep_place(id)
	return id


# Whoever is put into a village or an area is there to hold it. "Go for the enemy" would leave it empty.
func _keep_place(id: String) -> void:
	var at: Variant = mission.stands(id)
	if not at is Vector2:
		return
	if town_at(at) == "" and not mission.ids("areas").any(func(area: String) -> bool: return is_in_area(at, area)):
		return
	var order := hold_there(id)
	if order.has("place"):
		mission.change(id, {"owner": "story", "order": order})
		tell(say("acts.keeps", {"place": mission.title("places." + order.place)}))


func _somebody_to_guard(id: String) -> String:
	var at: Variant = mission.stands(id)
	for one in mission.ids("groups") if at is Vector2 else []:
		var there: Variant = mission.stands(one)
		if there is Vector2 and at.distance_to(there) <= BESIDE_THEM and mission.waits_for_help(one):
			return one
	return ""


## The order to hold the place where a group stands. On open land it gets an area of its own.
func hold_there(id: String) -> Dictionary:
	var at: Variant = mission.stands(id)
	var area := ""
	if at is Vector2:
		area = area_at(at)
		if area == "":
			area = area_on_town_at(at)
		if area == "":
			var post := {"at": [roundi(at.x), roundi(at.y)], "radius": POST}
			if name_near(at) != "":
				area = add_area(post)
			else:
				post["name"] = say("acts.post", {"who": mission.title(id)})
				area = mission.add("places", post, post.name)
	return {"do": "hold", "place": mission.name_of(area)} if area != "" else {"do": "hold"}


## A group of this unit at `at`, whatever tool and side are in hand. Gives its id, "" with `edits.why` when there is no more room.
func new_group(kind: String, of_side: String, at: Vector2, fields := {}) -> String:
	var before := [tool, side, _like]
	tool = {"layer": "groups", "kind": kind}
	side = of_side
	_like = {}
	var made: Dictionary = entry_with_tool(PackedVector2Array([at]))
	made.merge(fields, true)
	var id: String = _add_to_mission(made)
	tool = before[0]
	side = before[1]
	_like = before[2]
	return id


## An area on a town has the town's name, unless another place has it already.
func add_area(made: Dictionary) -> String:
	var town := town_at(map_data.point(made.at))
	if town == "" or mission.ids("areas").any(func(id: String) -> bool: return mission.title(id) == town):
		var near := name_near(map_data.point(made.at))
		if near == "":
			return mission.add("places", made, say("one.area"))
		made["name"] = near
		return mission.add("places", made, near)
	made["name"] = town
	return mission.add("places", made, town)


const POST := 40                       # metres around a group that stays where it is on open land
const BESIDE_THEM := 120.0             # metres from somebody who has to be freed, for those who guard them
const ON_BRIDGE := 50.0                  # metres around the middle of a bridge that count as being on it
const CALLED_AFTER := 300.0              # metres around a town in which a place is called after it
const WAYS := ["n", "ne", "e", "se", "s", "sw", "w", "nw"]

## What a place there is called after the nearest town: "East Weir", "North of Weir". "" far from every town with a name. Players
## read it in goals, so it has to say where.
func name_near(p: Vector2) -> String:
	var best := ""
	var near := INF
	for id in ids("country.towns"):
		var town: Variant = entry(id)
		if not town is Dictionary or not town.get("name") is String or town.name.strip_edges() == "" or not map_data.is_point(town.get("at")):
			continue
		var way: Vector2 = p - map_data.point(town.at)
		var room: float = map_data.width_of("country.towns", town) * 0.5
		if way.length() - room < minf(near, CALLED_AFTER):
			near = way.length() - room
			var side_ := _side_of(way)
			best = say("near.%s.%s" % ["in" if near <= 0.0 else "out", side_], {"town": mission.read(town.name)})
	if best == "":
		return ""
	var taken: Array = mission.ids("areas").map(mission.title)
	var called := best
	var n := 2
	while called in taken:
		called = "%s %d" % [best, n]
		n += 1
	return called


## Named towns without an area of their name, those next to `middle` first.
func towns_without_area(middle: Vector2) -> Array:
	var has: Array = mission.ids("areas").map(mission.title)
	var out := []
	for id in ids("country.towns"):
		var town: Variant = entry(id)
		if town is Dictionary and town.get("name") is String and town.name.strip_edges() != "" and not town.name in has and map_data.is_point(town.get("at")):
			has.append(town.name)
			out.append([middle.distance_to(map_data.point(town.at)), id])
	out.sort()
	return out.map(func(one: Array) -> String: return one[1])


## Every bridge there is, of the map and of the maker: [{"at"}, ...].
func bridges() -> Array:
	var out: Array = survey.bridges.duplicate() if survey.get("bridges") is Array else []
	for id in ids("props"):
		if map_data.about("props", entry(id)).get("crosses", false):
			out.append({"at": map_data.to_data(map_data.middle_of("props", entry(id)))})
	return out


## Bridges without an area yet, those next to `middle` first, each called after its town: "Weir bridge". Of two at one town each
## says on which side of it. [["bridge.<x>,<z>", name], ...]
func bridges_without_area(middle: Vector2) -> Array:
	var over := []
	for one in bridges():
		if one is Dictionary and map_data.is_point(one.get("at")):
			var p: Vector2 = map_data.point(one.at)
			# Two roads side by side over the same water are one place to hold.
			if not over.any(func(other: Vector2) -> bool: return other.distance_to(p) < ON_BRIDGE):
				over.append(p)
	over = over.slice(0, 40)
	var towns := over.map(_town_of_bridge)
	var out := []
	var used := []
	for i in over.size():
		var p: Vector2 = over[i]
		if mission.ids("areas").any(func(id: String) -> bool: return map_data.is_point(entry(id).get("at")) and map_data.point(entry(id).at).distance_to(p) < ON_BRIDGE * 0.5):
			continue
		var called := say("near.bridge")
		if towns[i] != "":
			var town: Dictionary = entry(towns[i])
			var where: String = mission.read(town.name)
			if towns.count(towns[i]) > 1:
				where = say("near.in." + _side_of(p - map_data.point(town.at)), {"town": where})
			called = say("near.bridge_of", {"town": where})
		var first := called
		var n := 2
		while called in used:
			called = "%s %d" % [first, n]
			n += 1
		used.append(called)
		out.append([middle.distance_to(p), "bridge.%.1f,%.1f" % [p.x, p.y], called])
	out.sort()
	return out.map(func(one: Array) -> Array: return [one[1], one[2]])


# The town that a bridge is called after, "" far from all of them.
func _town_of_bridge(p: Vector2) -> String:
	var best := ""
	var near := CALLED_AFTER
	for id in ids("country.towns"):
		var town: Variant = entry(id)
		if town is Dictionary and town.get("name") is String and town.name.strip_edges() != "" and map_data.is_point(town.get("at")):
			var far: float = p.distance_to(map_data.point(town.at)) - map_data.width_of("country.towns", town) * 0.5
			if far < near:
				near = far
				best = id
	return best


func _side_of(way: Vector2) -> String:
	return WAYS[posmod(roundi((way.angle() + PI * 0.5) / (PI * 0.25)), 8)]


## Places of the map that have a name and no area yet: [[id, name], ...], towns first, then bridges. `area_on_town` makes the area.
func spots_without_area(middle: Vector2) -> Array:
	return towns_without_area(middle).map(func(id: String) -> Array: return [id, mission.read(entry(id).name)]) + bridges_without_area(middle)


## Whether this area lies on a bridge and holds little else.
func is_on_bridge(area: String) -> bool:
	var e: Variant = entry(area)
	if not e is Dictionary or not map_data.is_point(e.get("at")) or map_data.width_of("places", e) > ON_BRIDGE * 2.5:
		return false
	return bridges().any(func(one: Variant) -> bool: return one is Dictionary and map_data.is_point(one.get("at")) and map_data.point(one.at).distance_to(map_data.point(e.at)) < ON_BRIDGE * 0.5)


## Where the bridge with such an id is.
func spot_at(id: String) -> Vector2:
	var at := id.trim_prefix("bridge.").split_floats(",")
	return Vector2(at[0], at[1]) if at.size() == 2 else Vector2.INF


## An area as large as this town, or on this bridge. Gives its id, "" with `edits.why` when there is no more room.
func area_on_town(id: String) -> String:
	if id.begins_with("bridge."):
		var called: String = (bridges_without_area(Vector2.ZERO).filter(func(one: Array) -> bool: return one[0] == id) + [[id, say("near.bridge")]])[0][1]
		var at := spot_at(id)
		return mission.add("places", {"name": called, "at": [snappedf(at.x, 0.5), snappedf(at.y, 0.5)], "radius": int(ON_BRIDGE)}, called)
	var town: Dictionary = entry(id)
	return add_area({"at": town.at.duplicate(), "radius": clampi(roundi(map_data.width_of("country.towns", town) * 0.5), 20, 150)})


## An area for the town around a point, the one that is there or a new one. "" outside of towns.
func area_on_town_at(p: Vector2) -> String:
	for id in ids("country.towns"):
		var town: Variant = entry(id)
		if town is Dictionary and town.get("name") is String and town_at(p) == town.name and town.name != "":
			for area in mission.ids("areas"):
				if mission.title(area) == town.name:
					return area
			return area_on_town(id)
	return ""


## The area of the town in whose middle a point lies, a new one if need be. "" anywhere else, or if the name is taken by a place
## somewhere in it.
func middle_of_town(p: Vector2) -> String:
	for id in towns_without_area(p).slice(0, 1):
		var town: Dictionary = entry(id)
		if p.distance_to(map_data.point(town.at)) <= map_data.width_of("country.towns", town) * 0.25:
			return area_on_town(id)
	return ""


## The building at `p`, one of the maker's own or of the map, or {}.
func building_at(p: Vector2) -> Dictionary:
	for id in ids("buildings"):
		if map_data.is_point(entry(id).get("at")) and map_data.footprint(entry(id)).grow(1.0).has_point(p):
			return entry(id)
	return house_at(p)


## Whether this is an area so small that it stands for one building.
func is_just_a_building(id: String) -> bool:
	return mission.row_of(id) == "areas" and map_data.is_point(entry(id).get("at")) and map_data.width_of("places", entry(id)) <= AROUND_ONE * 2.0


## An area just around this building, the one that is there or a new one. Gives its id, "" with `edits.why` when there is no more room.
func area_on_building(building: Dictionary) -> String:
	var box: Rect2 = map_data.footprint(building)
	for id in mission.ids("areas"):
		if is_just_a_building(id) and box.has_point(map_data.point(entry(id).at)):
			return id
	var kind: String = kind_name("buildings", str(building.get("kind", "house")))
	var town := town_at(box.get_center())
	var called: String = kind if town == "" else say("one.in_town", {"what": kind, "town": town})
	return mission.add("places", {"name": called, "at": [snappedf(box.get_center().x, 0.5), snappedf(box.get_center().y, 0.5)], "radius": clampi(ceili(box.size.length() * 0.5) + 1, 6, int(AROUND_ONE))}, called)


## The name of the town, village or farm here, or "".
func town_at(p: Vector2) -> String:
	var best := ""
	var near := INF
	for id in ids("country.towns"):
		var town: Variant = entry(id)
		if not town is Dictionary or not town.get("name") is String or town.name.strip_edges() == "" or not map_data.is_point(town.get("at")):
			continue
		var far := p.distance_to(map_data.point(town.at))
		if far < near and far <= map_data.width_of("country.towns", town) * 0.5:
			best = town.name
			near = far
	return best


func add_line_with_tool(line: PackedVector2Array) -> void:
	if not has_room(tool.layer):
		return
	var made := entry_with_tool(line)
	edits.begin(say("do.add", {"what": kind_name(tool.layer, tool.kind)}))
	if not own(tool.layer):
		edits.cancel()
		return
	var id: String = _add_to_mission(made) if is_mission(tool.layer) else edits.add(tool.layer, made)
	if id == "":
		tell(edits.why)
		edits.cancel()
		return
	if tool.layer == "country.plateaus" and not made.get("ramps"):
		edits.change(id, {"ramps": [_new_ramp(id, [], float(map_data.fields_of(tool.layer, made).get("ramps", {}).get("usual", 14.0)))]})      # or nobody gets up
	edits.finish()
	choose([id])


## While the mouse is still down after placing: pull to say where it looks, or how large it is.
func aim(id: String, p: Vector2, free: bool) -> void:
	var which := layer_of(id)
	var found: Dictionary = entry(id)
	var middle: Vector2 = map_data.middle_of(which, found)
	var way := p - middle
	if way.length() < 0.5:
		return
	if found.has("radius"):
		var about: Dictionary = map_data.fields_of(which, found).get("radius", {"least": 1, "most": 300})
		edits.change(id, {"radius": clampf(snappedf(way.length(), float(about.get("step", 1))), about.least, about.most)})
	elif which == "groups":
		edits.change(id, {"facing": posmod(roundi(snappedf(rad_to_deg(way.angle()) + 90.0, 1.0 if free else 15.0)), 360)})
	elif which == "buildings":
		edits.change(id, {"facing": posmod(roundi((rad_to_deg(way.angle()) + 90.0) / 90.0) * 90, 360)})
	elif which == "works" and map_data.fields_of(which, found).has("facing"):
		edits.change(id, {"facing": posmod(roundi(snappedf(rad_to_deg(way.angle()) + 90.0, 1.0 if free else 5.0)), 360)})


## Pulls the width or the height of what a brush drew to what fits its limits.
func shape_hill(id: String, f: String, to: float) -> void:
	var about: Dictionary = map_data.fields_of(layer_of(id), entry(id)).get(f, {})
	var now := clampf(snappedf(to, float(about.get("step", 1))), about.get("least", 1), about.get("most", 100))
	if not is_equal_approx(now, float(entry(id).get(f, 0))):
		edits.change(id, {f: now})


## Where the one chosen thing can be pulled larger: [[side, spot on the map]]. A circle has one such spot, in the east.
func edges_of(id: String) -> Array:
	var found: Variant = entry(id)
	if not found is Dictionary or not map_data.is_point(found.get("at")):
		return []
	var which := layer_of(id)
	if which == "buildings" and (houses.is_one(id) or edits.entry(id) != null):
		var r: Rect2 = map_data.footprint(houses.as_own(found) if houses.is_one(id) else found)
		if not r.has_area():
			return []
		var c := r.get_center()
		var all := [[0, Vector2(r.position.x, c.y)], [1, Vector2(r.end.x, c.y)], [2, Vector2(c.x, r.position.y)], [3, Vector2(c.x, r.end.y)]]
		# A block of flats only gets longer or shorter.
		if found.has("sections"):
			return all.slice(0, 2) if roundi(map_data.facing_of(found) / 90.0) % 2 == 0 else all.slice(2)
		return all
	if map_data._is_number(found.get("radius")) and shape_of(id) == "circle":
		return [[1, map_data.point(found.at) + Vector2(found.radius, 0.0)]]
	return []


## Pulls one side to `p`, from how it `was` when the hand took it. The other side stays where it is.
func resize(id: String, was: Dictionary, side_: int, p: Vector2, free := false) -> void:
	var which := layer_of(id)
	var fields: Dictionary = map_data.fields_of(which, was)
	if was.has("radius"):
		var about: Dictionary = fields.get("radius", {"least": 1, "most": 300})
		edits.change(id, {"radius": clampf(snappedf(p.distance_to(map_data.point(was.at)), float(about.get("step", 1))), about.least, about.most)})
		return
	var box: Rect2 = map_data.footprint(was)
	var flat := side_ < 2                       # west or east
	var k := _part_of_size(was, side_)
	var to := (p.x if flat else p.y)
	var long := to - (box.position.x if flat else box.position.y) if side_ % 2 == 1 else (box.end.x if flat else box.end.y) - to
	var change := {}
	if fields.has("sections"):
		var piece: float = map_data.about("buildings", was).section[0]
		change["sections"] = clampi(roundi(long / piece), int(fields.sections.least), int(fields.sections.most))
		long = change.sections * piece
	else:
		long = clampf(snappedf(long, 0.5 if free else 1.0), fields.size.least[k], fields.size.most[k])
		change["size"] = was.size.duplicate()
		change.size[k] = long
	var more := long - (box.size.x if flat else box.size.y)
	var by := (Vector2(more, 0.0) if flat else Vector2(0.0, more)) * (0.5 if side_ % 2 == 1 else -0.5)
	change["at"] = map_data.to_data(box.get_center() + by)
	edits.change(id, change)


## Whether a building can have more than one number of floors.
func can_grow(id: String) -> bool:
	if layer_of(id) != "buildings" or not entry(id) is Dictionary:
		return false
	var floors: Dictionary = map_data.fields_of("buildings", entry(id)).get("floors", {})
	return float(floors.get("most", 1)) > float(floors.get("least", 1))


## So many floors more than it had (`was`), as far as its kind goes.
func grow(id: String, was: Dictionary, by: int) -> void:
	var floors: Dictionary = map_data.fields_of("buildings", was).get("floors", {})
	var had := int(map_data._number(was.get("floors"), floors.get("usual", 1)))
	var now := clampi(had + by, int(floors.get("least", 1)), int(floors.get("most", 1)))
	if now != int(map_data._number(entry(id).get("floors"), floors.get("usual", 1))):
		edits.change(id, {"floors": now})


## Which of [along the front, depth] this side changes.
func _part_of_size(building: Dictionary, side_: int) -> int:
	return int((side_ < 2) == (roundi(map_data.facing_of(building) / 90.0) % 2 != 0))


## How large it is by now, and whether there is no more to be had, so that nobody goes on pulling for nothing.
func size_in_words(id: String, side_ := 1) -> String:
	var found: Dictionary = entry(id)
	var fields: Dictionary = map_data.fields_of(layer_of(id), found)
	if found.has("radius"):
		return _with_limit("%s m" % map_data._neat(found.radius), [[found.radius, fields.get("radius", {})]])
	if side_ == 4:
		var floors: Dictionary = fields.get("floors", {})
		var now: float = map_data._number(found.get("floors"), floors.get("usual", 1))
		return _with_limit("%s: %d" % [floors.get("text", "Floors"), int(now)], [[now, floors]])
	var size: Vector2 = map_data.size_of(found)
	var limits := []
	if found.has("sections"):
		limits = [[found.sections, fields.sections]]
	elif fields.has("size"):
		var k := _part_of_size(found, side_)
		limits = [[found.size[k], {"least": fields.size.least[k], "most": fields.size.most[k]}]]
	return _with_limit("%s × %s m" % [map_data._neat(size.x), map_data._neat(size.y)], limits)


func _with_limit(text: String, limits: Array) -> String:
	for word in ["most", "least"]:
		if limits.any(func(one: Array) -> bool: return one[1].has(word) and is_equal_approx(one[0], one[1][word])):
			return "%s, %s" % [text, say("size." + word)]
	return text


# On a map that only Defilade can fill, the houses in the drawing of a town stand for some that nobody knows yet.
func why_no_house() -> String:
	return say("hint.no_house" if survey.has("houses") or ids("country.towns").is_empty() else "hint.houses_unknown")


## A click with the tool that ruins houses.
func change_house_at(p: Vector2) -> void:
	var there: String = houses.change_at(p)
	if there != "":
		if to_house == "gone" and not is_same(entry(there).get("gone"), true):
			edits.change(there, {"gone": true, "damage": null})
	else:
		var house := house_at(p)
		if house.is_empty():
			tell(why_no_house())
			return
		there = _change_house(house, {"gone": true} if to_house == "gone" else {"damage": 100})
	if there != "":
		choose([there])


func _change_house(house: Dictionary, how: Dictionary) -> String:
	if not has_room("changes"):
		return ""
	var change := {"at": house.at.duplicate(), "was": houses.was(house)}
	change.merge(how)
	var id: String = edits.add("changes", change)
	if id == "":
		tell(edits.why)
	return id


## The houses of the map among these are gone or in ruins from now on. Gives the ids of the marks.
func _change_houses(some: Array, how: Dictionary) -> Array:
	var out := []
	for id in some:
		var house: Variant = entry(id)
		var made := _change_house(house, how) if house is Dictionary else ""
		if made == "":
			break
		out.append(made)
	return out


## A house of the map can't be changed there. So the old one goes, and one of the maker's own stands in its place. "" if there
## is no room for more.
func _own_house(id: String) -> String:
	var house: Dictionary = entry(id)
	if not has_room("buildings") or not has_room("changes"):
		return ""
	var made: String = edits.add("buildings", houses.as_own(house))
	if made == "":
		tell(edits.why)
		return ""
	_change_house(house, {"gone": true})
	return made


# --- Changing ------------------------------------------------------------------------------------

## Land that comes from the code can't be changed there. So the first change copies its layer into the scenario.
## False while nobody knows what the map's own land looks like, because then the copy would be empty and all of it gone.
func own(which: String) -> bool:
	if is_drawn(which) or is_mission(which):
		return true
	var n := which.substr(LAND.length())
	if not code_land.has(n) and str(edits.scenario.get("map", {}).get("code", "")) != "":
		edits.why = ""
		tell(say("hint.land_unknown"))
		return false
	edits.take_over(which, {"country": {n: code_land.get(n, {})}})
	tell(say("hint.now_yours", {"layer": say("layer." + which)}))
	return true


## Land from the code gives way to what is drawn: a new river makes the game lay the roads anew. Who wants
## to keep the land as it is takes all of it.
func own_all() -> void:
	edits.begin(say("land.all"))
	for n in code_land:
		if not is_drawn(LAND + n):
			edits.take_over(LAND + n, {"country": {n: code_land[n]}})
	edits.finish()
	tell(say("hint.all_yours"))


func is_all_drawn() -> bool:
	return code_land.keys().all(func(n: String) -> bool: return is_drawn(LAND + n))


func own_chosen() -> void:
	_now_called = {}
	var now := []
	for id in chosen:
		if not houses.is_one(id):
			own(layer_of(id))
			now.append(id)
			continue
		var made := _own_house(id)
		if made != "":
			_now_called[id] = made
			now.append(made)
	if not _now_called.is_empty() or now.size() < chosen.size():
		chosen = now
		chosen_changed.emit()

var _now_called := {}


## The id that something has since `own_chosen`: a house of the map is one of the maker's own then.
func now_called(id: String) -> String:
	return _now_called.get(id, id)


## A group that stands in a place, or beside others, gets a point of its own before it is moved. So nothing jumps.
func loosen_chosen(turning := false) -> void:
	for id in chosen:
		if layer_of(id) != "groups":
			continue
		var e := drawn(id)
		if e.get("rides", false):
			tell(say("hint.rides"))
		if not e.has("at") or e.rides:
			continue
		var fields := {}
		if turning and not e.has("facing"):
			fields["facing"] = 0
		if int(e.slot) > 0 or not map_data.is_point(entry(id).get("at")):
			fields["at"] = map_data.to_data(map_data.point(e.at) + symbols.beside(e) / zoom())
		if not fields.is_empty():
			edits.change(id, fields)
			_things_known = false
			_ground_things_known = false


## One step for undo: `how` gets the ids and does the work.
func do(text: String, how: Callable) -> void:
	if chosen.is_empty():
		return
	if chosen_locked():
		tell(say("hint.locked"))
		return
	edits.begin(text)
	own_chosen()
	how.call(chosen.duplicate())
	if edits.why != "":
		tell(edits.why)
	edits.finish()


func set_fields(fields: Dictionary, only := "") -> void:
	if fields.keys() == ["damage"] and chosen.any(houses.is_one):
		_set_damage(fields.damage)
		return
	do(say("do.change"), func(all: Array) -> void:
		for id in all:
			if only == "" or layer_of(id) == only:
				edits.change(id, fields))


# Houses of the map stay what they are and only get the damage. The maker's own have it as a field.
func _set_damage(damage: Variant) -> void:
	if chosen_locked():
		tell(say("hint.locked"))
		return
	var of_map := chosen.filter(houses.is_one)
	var others := chosen.filter(func(id: String) -> bool: return not houses.is_one(id))
	edits.begin(say("do.change"))
	for id in others:
		edits.change(id, {"damage": damage})
	if float(damage) > 0.0:
		others.append_array(_change_houses(of_map, {"damage": damage}))
	else:
		others.append_array(of_map)
	edits.finish()
	choose(others)


func remove() -> void:
	if chosen.any(houses.is_one):
		_remove_with_houses()
		return
	if work == "mission":
		if chosen_locked():
			tell(say("hint.locked"))
		elif not chosen.is_empty():
			mission.remove(chosen)
		return
	# Without the plateau below, its upper level would hang in the air.
	var tops := {}
	for id in chosen:
		for one in tops_of(id):
			if not one in chosen and not is_locked(one):
				tops[one] = true
	do(say("do.remove", {"count": chosen.size() + tops.size()}), func(all: Array) -> void: edits.remove(all + tops.keys()))
	if not tops.is_empty() and chosen.is_empty():
		tell(say("hint.top_gone"))


func _remove_with_houses() -> void:
	if chosen_locked():
		tell(say("hint.locked"))
		return
	var of_map := chosen.filter(houses.is_one)
	var others := chosen.filter(func(id: String) -> bool: return not houses.is_one(id))
	edits.begin(say("do.remove", {"count": chosen.size()}))
	for id in others:
		own(layer_of(id))
	if not others.is_empty():
		edits.remove(others)
	var gone := _change_houses(of_map, {"gone": true})
	edits.finish()
	choose([])
	if gone.size() == of_map.size():
		tell(say("hint.house_gone" if gone.size() == 1 else "hint.houses_gone", {"count": gone.size()}))


func turn(degrees: float) -> void:
	_do_moving(say("do.turn"), func(all: Array) -> void:
		loosen_chosen(true)
		edits.turn(all, degrees, bounds_of_chosen().get_center()))


func mirror() -> void:
	_do_moving(say("do.mirror"), func(all: Array) -> void:
		loosen_chosen()
		edits.mirror(all, bounds_of_chosen().get_center()))


# As `do`, for what takes things elsewhere.
var _roads_held := []            # [road, point, town or starting place, how far from its middle]

## Before a town or a starting place moves: which points of the maker's roads lie in it. `roads_follow` puts them there again, so that
## the roads still lead to it. Roads from the map's code are laid anew by the game.
func hold_roads() -> void:
	_roads_held = []
	_tops_held = []
	for id in chosen:
		for top in tops_of(id):
			if not top in chosen and not is_locked(top):
				_tops_held.append([top, id, hold_of(top) - hold_of(id)])
	if not is_drawn("country.roads"):
		return
	for id in chosen:
		if not layer_of(id) in ["country.towns", "country.starts"]:
			continue
		var middle := hold_of(id)
		var reach := maxf(HOLDS, float(entry(id).get("radius", 0.0)) if entry(id).get("radius") is float or entry(id).get("radius") is int else 0.0)
		for road in ids("country.roads"):
			if road in chosen or is_locked(road):
				continue
			var line := points_of(road)
			for i in line.size():
				if line[i].distance_to(middle) <= reach:
					_roads_held.append([road, i, id, line[i] - middle])

const HOLDS := 25.0
var _tops_held := []             # [upper plateau, the one it lies on, how far from it]


## The plateaus of the next levels that lie on this one. Without it they would have nothing below them, so they go where it goes.
func tops_of(id: String) -> Array:
	var outline := points_of(id) if layer_of(id) == "country.plateaus" else PackedVector2Array()
	if outline.size() < 3 or not is_drawn("country.plateaus"):
		return []
	var level: int = _level_of(id)
	return ids("country.plateaus").filter(func(one: String) -> bool:
		var line := points_of(one)
		return one != id and not line.is_empty() and _level_of(one) > level and Array(line).all(func(p: Vector2) -> bool: return Geometry2D.is_point_in_polygon(p, outline)))


func _level_of(plateau: String) -> int:
	var level: Variant = entry(plateau).get("level")
	return int(level) if level is int or level is float else 1


func roads_follow() -> void:
	for one in _tops_held:
		edits.move([one[0]], hold_of(one[1]) + one[2] - hold_of(one[0]))
	var lines := {}
	for one in _roads_held:
		if not lines.has(one[0]):
			lines[one[0]] = points_of(one[0])
		lines[one[0]][one[1]] = hold_of(one[2]) + one[3]
	for road in lines:
		edits.change(road, {"points": Array(lines[road]).map(func(p: Vector2) -> Array: return map_data.to_data(p))})


func _do_moving(text: String, how: Callable) -> void:
	if chosen.is_empty():
		return
	if movable().is_empty():
		tell(say("hint.ruin_stays"))
		return
	do(text, func(_all: Array) -> void: how.call(movable()))


func can_line_up() -> bool:
	return work == "map" and movable().size() > 2 and not chosen_locked()


## Puts everything chosen on one straight line with even gaps, from the first to the last. The two that lie furthest apart
## stay where they are.
func line_up() -> void:
	if not can_line_up():
		return
	_do_moving(say("do.line_up", {"count": movable().size()}), func(all: Array) -> void:
		var at := {}
		for id in all:
			at[id] = map_data.middle_of(layer_of(id), entry(id))
		# The one furthest from any of them, then the one furthest from that: good enough for the two ends.
		var first: String = _furthest(at, at[all[0]])
		var last: String = _furthest(at, at[first])
		var way: Vector2 = at[last] - at[first]
		if way.length() < 1.0:
			return
		all.sort_custom(func(a: String, b: String) -> bool: return at[a].dot(way) < at[b].dot(way))
		all.erase(first)
		all.erase(last)
		for i in all.size():
			edits.move([all[i]], at[first] + way * (i + 1.0) / (all.size() + 1.0) - at[all[i]]))


static func _furthest(at: Dictionary, from: Vector2) -> String:
	var best := ""
	for id: String in at:
		if best == "" or at[id].distance_squared_to(from) > at[best].distance_squared_to(from):
			best = id
	return best


func nudge(by: Vector2) -> void:
	_do_moving(say("do.move", {"count": movable().size()}), func(all: Array) -> void:
		loosen_chosen()
		hold_roads()
		edits.move(all, by)
		roads_follow())


## The enemy is on the other side: turns what a line or spot looks at by half a circle.
func swap_facing() -> void:
	do(say("do.swap"), func(all: Array) -> void:
		for id in all:
			if map_data.fields_of(layer_of(id), entry(id)).has("facing"):
				edits.change(id, {"facing": posmod(roundi(map_data.facing_of(entry(id))) + 180, 360)}))


func change_kind(kind: String) -> void:
	do(say("do.change"), func(all: Array) -> void:
		for id in all:
			if str(entry(id).get("kind")) != kind:
				edits.change(id, _as_kind(id, kind)))


func _as_kind(id: String, kind: String) -> Dictionary:
	var which := layer_of(id)
	var now: Dictionary = entry(id)
	var usual: Dictionary = map_data.fresh(which, kind, map_data.middle_of(which, now))
	var fields := {"kind": kind}
	# What the new kind doesn't know goes. What it needs, or has within other limits, starts as usual.
	var old: Dictionary = map_data.fields_of(which, now)
	var new: Dictionary = map_data.fields_of(which, usual)
	for f in old:
		if now.has(f) and not new.has(f):
			fields[f] = null
	for f in new:
		var differs: bool = not old.has(f) or old[f].get("least") != new[f].get("least") or old[f].get("most") != new[f].get("most") or old[f].get("step") != new[f].get("step")
		if differs and f != "side":
			fields[f] = usual.get(f)
		elif new[f].needed and not now.has(f):
			fields[f] = side if f == "side" else usual.get(f)
	return fields


## The same building in another of its many looks.
func roll_look() -> void:
	do(say("do.change"), func(all: Array) -> void:
		for id in all:
			edits.change(id, {"seed": randi_range(1, 999999)}))


func lock_thing(id: String, on: bool) -> void:
	if not edits.change(id, {"locked": true if on else null}):
		tell(edits.why)
	chosen_changed.emit()


## A new ramp goes to the middle of the longest side that has none yet.
func add_ramp(id: String, wide: float) -> void:
	var all: Array = entry(id).get("ramps", []).duplicate(true)
	if all.size() >= MOST_RAMPS:
		tell(say("hint.ramps", {"most": MOST_RAMPS}))
		return
	all.append(_new_ramp(id, all, wide))
	set_fields({"ramps": all})


# In the middle of the longest side that has none yet.
func _new_ramp(id: String, all: Array, wide: float) -> Dictionary:
	var line := points_of(id)
	var best := -1.0
	var at := Vector2.ZERO
	for i in line.size():
		var middle := line[i].lerp(line[(i + 1) % line.size()], 0.5)
		var long := line[i].distance_to(line[(i + 1) % line.size()])
		if all.any(func(r: Variant) -> bool: return r is Dictionary and r.get("at") is Array and Vector2(r.at[0], r.at[1]).distance_to(middle) < wide):
			long *= 0.01
		if long > best:
			best = long
			at = middle
	return {"at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)], "width": wide}


## On to the middle of the next side.
func move_ramp(id: String, i: int) -> void:
	var line := points_of(id)
	var all: Array = entry(id).get("ramps", []).duplicate(true)
	var at := Vector2(all[i].at[0], all[i].at[1])
	var near := 0
	var best := INF
	for k in line.size():
		var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[k], line[(k + 1) % line.size()]))
		if d < best:
			best = d
			near = k
	var next := (near + 1) % line.size()
	var middle := line[next].lerp(line[(next + 1) % line.size()], 0.5)
	all[i]["at"] = [snappedf(middle.x, 0.1), snappedf(middle.y, 0.1)]
	set_fields({"ramps": all})


func remove_point(id: String, i: int) -> bool:
	if is_locked(id):
		return false
	edits.begin(say("do.bend"))
	own(layer_of(id))
	var good: bool = edits.remove_point(id, i)
	edits.finish()
	if not good:
		tell(edits.why)
	return good


func give_back(which: String) -> void:
	edits.give_back(which)
	choose([])


# --- Copies and pieces ---------------------------------------------------------------------------

func copy() -> Dictionary:
	if chosen.is_empty():
		return {}
	if chosen.all(func(id: String) -> bool: return edits.entry(id) != null):
		return edits.copy(chosen)
	# Some of it comes from the code: take it from a scenario of its own in which that land is drawn, too.
	var map: Dictionary = edits.scenario.get("map", {}).duplicate()
	map["country"] = code_land.duplicate()
	map.country.merge(edits.scenario.map.country if edits.scenario.map.get("country") is Dictionary else {}, true)
	var some := chosen.duplicate()
	if chosen.any(houses.is_one):
		map["buildings"] = map.buildings.duplicate() if map.get("buildings") is Dictionary else {}
		for i in some.size():
			if houses.is_one(some[i]):
				map.buildings[name_of(some[i])] = houses.as_own(entry(some[i]))
				some[i] = "buildings." + name_of(some[i])
	return make_edits.call({"map": map, "sides": edits.scenario.get("sides", {})}).copy(some)


func sides_for_piece() -> Dictionary:
	var other := side
	for name in edits.scenario.get("sides", {}):
		if name != side:
			other = name
			break
	return {"own": side, "enemy": other}


func lay_out(piece: Dictionary, degrees: int, mirrored: bool) -> RefCounted:
	var country := {}                # land of its own, or none could be added
	for part in piece.get("country", {}) if piece.get("country") is Dictionary else {}:
		country[part] = {}
	var other = make_edits.call({"map": {"country": country}, "sides": edits.scenario.get("sides", {}).duplicate(true)})
	other.place(piece, Vector2.ZERO, degrees, mirrored, sides_for_piece())
	return other


func place_piece(piece: Dictionary, at: Vector2, degrees: int, mirrored: bool) -> Array:
	for which in map_data.layers():
		var more: int = map_data.layer_in({"map": piece}, which).size()
		if more > 0 and not has_room(which, more):
			return []
	edits.begin(say("do.place", {"what": look.plain(piece.get("name", ""), 40)}))
	for part in piece.get("country", {}) if piece.get("country") is Dictionary else {}:
		if not piece.country[part].is_empty() and not own(LAND + part):
			edits.cancel()
			return []
	var made: Array = edits.place(piece, at, degrees, mirrored, sides_for_piece())
	if made.is_empty():
		edits.cancel()
	else:
		edits.finish()
	return made


# --- Snapping ------------------------------------------------------------------------------------

func snap(p: Vector2, room: float, without: Array, reverse: bool) -> Dictionary:
	var to := []
	if snap_things != reverse:
		to = ["point", "trench", "road", "edge"]
	if snap_grid != reverse:
		to.append("grid")
	return map_data.snap(p, edits.scenario, survey, {"grid": grid, "room": room, "without": without, "to": to})


func open_menu(at: Vector2, p: Vector2) -> void:
	menu_wanted.emit(at, p)
