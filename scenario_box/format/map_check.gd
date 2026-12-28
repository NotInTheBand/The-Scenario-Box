extends RefCounted
## Finds what is wrong with the map part of a scenario. docs/map.md says what may be in it.
## Nothing here trusts the shape of the data, because the file may come from a stranger.
##
## Without a look at the map (a "survey") it checks what the file itself tells. With one, also against the roads, houses, water
## and cliffs that are there already. It complains only about what the maker has drawn, never about the game's own land.

const PARTS := ["code", "across", "game", "land", "works", "buildings", "changes", "props", "craters", "country"]
const TAGS := ["note", "part_of", "locked"]
const OWN_LAYERS := ["works", "buildings", "changes", "props", "craters"]
const ORDER := {"error": 0, "warning": 1, "note": 2}
const MOST_FOUND := 300
const MOST_LOOKED := 20000         # parts of the story looked through for buildings that should come down
const MOST_DEEP := 24

# Metres
const BESIDE_EDGE := 6.0            # what is built keeps this far from the edge of the map
const PAST_EDGE := 400.0            # how far a road or river may go on outside
const FLYING := ["gunship", "helicopter"]
const MOST_WATER := 0.5         # of the map may be lakes and marshes
const CARRIED_WORK := 1.2e7     # spots of roads in lakes, each times the points and bridges it is compared with: about two seconds
const FIELD_WORK := 1.0e8       # square metres around all fields, each times its corners: about three seconds
const LONGEST := {"country.rivers": 3.0, "country.roads": 6.0, "country.hills": 3.0, "country.lakes": 3.0}      # times the way from the middle to where they have to stop
const TO_ROAD := 0.6
const TO_HOUSE := 1.3
const TO_START := 8.0
const TO_LAST_HOUSE := 16.0         # a road that ends this close to a building leads there
const TO_TRENCH := 3.4              # sandbags and nets catch a trench this close
const JOINS := 30.0                 # the end of a road this close to another road joins it
const TO_VILLAGE_STREET := 50.0     # a road this close to a town: the street of the town leads out to it
const TOWN_TO_EDGE := 60.0
const TOWN_TO_WATER := 20.0
const START_TO_EDGE := 60.0
const START_TO_WATER := 90.0
const START_TO_HILL := 40.0
const HILL_TO_ROAD := 9.0           # from the middle of the road
const HILL_TO_WATER := 26.0
const BRIDGE_TO_FORK := 75.0      # where two rivers meet
const LEVELS_APART := 28.0        # from the edge of a plateau to the edge of the one it lies on
const TOUCHING := 0.1            # two plateaus that share less than this part of the smaller one only touch
const NARROW_RAMP := 30.0        # the widest one between level 1 and 2
const STARTS_APART := 400.0
const ON_OUTLINE := 4.0
const MOST_BRIDGES := 12           # one road over one river
const BANK := 6.6                   # a bridge needs this much between the water and where it begins to lie on the ground
const BANK_WISHED := 10.0           # with this much it does so for sure: the shore isn't exactly where it was drawn
const ON_GROUND := 7.0              # metres of a bridge that lie on the ground, at each end
const STRETCH := 80.0               # so far the ends of a new bridge look for dry ground

var _d                      # map_data.gd
var _found := []
var _wrong := 0             # errors, also those there was no room for
var _s := {}
var _map := {}
var _half := 0.0
var _land := {}
var _survey := {}
var _by_code := {}          # layer -> name -> entry: the land as the map's code made it, as far as the editor knows it
var _plots := []                 # the ground of each house in the survey, worked out once
var _root := "map."         # what goes before an id to say where it is
var _good := {}             # layer -> name -> entry: what has a usable shape
var _is_name := RegEx.create_from_string("^[a-z][a-z0-9_]{0,47}\\z")


func setup(map_data) -> void:
	_d = map_data


## What is wrong, worst first: [{"level", "text", "where", and perhaps "id", "at", "near"}].
## `by_code`: the land before the maker changed any, because `survey` shows it as it is now.
func check(scenario: Dictionary, survey := {}, by_code := {}) -> Array:
	_by_code = by_code
	_found = []
	_wrong = 0
	_root = "map."
	_s = scenario
	_survey = survey
	_plots = []
	_carried_work = 0.0
	_good = {}
	_map = scenario.map if scenario.get("map") is Dictionary else {}
	_half = _d.half_of(_map, survey)
	for key in _map:
		if not key in PARTS and not key in TAGS:
			_say("note", "", "\"%s\" isn't known here. It is kept but does nothing." % str(key).left(60), "map", null, _near(str(key), PARTS))
	_size()
	for key in ["game", "land"]:
		if _map.has(key) and not _map[key] is String:
			_say("error", "", "This has to be text.", "map." + key)
	if _map.get("country") != null and not _map.country is Dictionary:
		_say("error", "", "This has to be null, or layers with names inside { }.", "map.country")
	elif _map.get("country") is Dictionary:
		for key in _map.country:
			if not key in _d.COUNTRY and not key in TAGS:
				_say("error", "", "There is no layer of the land called \"%s\"." % str(key).left(60), "map.country", null, _near(str(key), _d.COUNTRY))
	var points := 0
	for layer in _d.layers():
		points += _layer(layer)
	if points > _limit("map_points"):
		_say("error", "", "All lines and outlines together have %d points, at most %d." % [points, _limit("map_points")], "map")
		return _sorted()
	_amounts()
	_land = _d.land(_map, survey)
	_things_together()
	_changes()
	_places()
	_ruins()
	_groups()
	_routes()
	_country()
	_same_map()
	if _carried_work > CARRIED_WORK or [_houses, _roads, _water, _pools, _cliffs, _trenches].any(func(g): return g.spent > Ground.PATIENCE):
		_found.push_front({"level": "error", "text": "There is so much in one place that it can't be checked. Spread it out, or use fewer lines and points.", "where": "map"})
	return _sorted()


## After `check`: whether a building could stand here without a word from us. For who plans many at once.
func has_room(r: Rect2) -> bool:
	if _houses == null or _half > 0.0 and not Rect2(-_half, -_half, _half * 2.0, _half * 2.0).grow(-8.0).encloses(r):
		return false
	if _laid == null:
		_laid = Ground.new()
		for n in _good.works:
			var line: PackedVector2Array = _d.points_of("works", _good.works[n])
			var wide: float = maxf(2.0, _d.width_of("works", _good.works[n]))
			if line.size() == 1:
				line.append(line[0] + Vector2(0.1, 0.0))
				wide = maxf(wide, 5.0)
			_laid.add_line(line, wide, n)
		for n in _spans:
			_laid.add_line(_spans[n], 14.0, n)
	for ground in [_houses, _roads, _water, _pools, _cliffs, _laid]:
		ground.spent = 0
	return _houses.at(r.grow(TO_HOUSE)).is_empty() and not _roads.at(r.grow(TO_ROAD)).any(func(s): return _touches(s, r.grow(TO_ROAD))) \
		and not (_water.at(r.grow(1.0)) + _pools.at(r.grow(1.0)) + _cliffs.at(r.grow(1.0)) + _laid.at(r.grow(1.0))).any(func(s): return _touches(s, r.grow(1.0))) \
		and not _land.starts.values().any(func(e): return e is Dictionary and _d.is_point(e.get("at")) and r.grow(TO_START).has_point(_d.point(e.at)))


## After `check`: whether something small could stand here: beside houses, water, trenches and, if asked, roads.
func is_clear(p: Vector2, wide: float, on_roads := false) -> bool:
	var r := Rect2(p, Vector2.ZERO).grow(wide * 0.5)
	if not has_room(Rect2(p, Vector2.ZERO)) and _laid == null or _half > 0.0 and not Rect2(-_half, -_half, _half * 2.0, _half * 2.0).grow(-8.0).encloses(r):
		return false
	if _strewn == null:
		_strewn = Ground.new()
		for n in _good.get("props", {}):
			var line: PackedVector2Array = _d.points_of("props", _good.props[n])
			if _good.props[n].kind != "clearing" and not line.is_empty():
				_strewn.add_line(line if line.size() > 1 else PackedVector2Array([line[0], line[0] + Vector2(0.1, 0.0)]), minf(_d.width_of("props", _good.props[n]), 3.0), n)
	for ground in [_houses, _roads, _water, _pools, _cliffs, _laid, _strewn]:
		ground.spent = 0
	if _strewn.at(r).any(func(s): return _touches(s, r)):
		return false
	return _houses.at(r.grow(0.5)).is_empty() and not (_water.at(r) + _pools.at(r) + _cliffs.at(r) + _laid.at(r) + ([] if on_roads else _roads.at(r))).any(func(s): return _touches(s, r))


## After `check`: whether a building stands on a strip from here to there.
func house_between(a: Vector2, b: Vector2, half_wide: float) -> bool:
	if _houses == null:
		return false
	_houses.spent = 0
	return _houses.at(Rect2(a, Vector2.ZERO).expand(b).grow(half_wide)).any(func(h): return _touches([a, b, half_wide, ""], h[0]))


## After `check`: how far a building has to go this way until it is far enough from every road, NAN if `most` isn't enough.
func off_the_road(r: Rect2, way: Vector2, most: float) -> float:
	if _roads == null:
		return 0.0
	_roads.spent = 0
	var by := 0.0
	while by <= most:
		var there := Rect2(r.position + way * by, r.size).grow(TO_ROAD)
		if not _roads.at(there).any(func(s): return _touches(s, there)):
			return by
		by += 0.2
	return NAN


## After `check`: half the width of the road that runs through here, 0 if there is none.
func road_at(p: Vector2, room: float) -> float:
	if _roads == null:
		return 0.0
	_roads.spent = 0
	var wide := 0.0
	for s in _roads.at(Rect2(p, Vector2.ZERO).grow(room)):
		if Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p) <= room:
			wide = maxf(wide, s[2])
	return wide


## After `check`: what would be said first about this new thing if it stood on the map, "" if nothing. For the picture under the
## pointer, so that nobody has to place it first.
func trouble(layer: String, e: Dictionary) -> String:
	if _houses == null or _d.points_of(layer, e).is_empty():
		return ""
	for ground in [_houses, _roads, _water, _cliffs, _trenches]:
		ground.spent = 0
	var before := [_found, _wrong]
	_found = []
	_wrong = 0
	# Without a name it is told about every other thing, also about those that would have named it themselves.
	match layer:
		"buildings":
			_building("", e)
		"works":
			_work("", e)
		"props":
			_prop("props.", e)
		"craters":
			_crater("", e)
		"country.towns":
			_new_town(e)
	var said := _found.filter(func(f: Dictionary) -> bool: return f.level != "note")
	_found = before[0]
	_wrong = before[1]
	return "" if said.is_empty() else str(said[0].text)


## Entries of a piece, or of anything else with the same layers: only their shape, not what lies around them.
func check_entries(holder: Dictionary, sides: Array) -> Array:
	_found = []
	_wrong = 0
	_root = ""
	_s = {"sides": _set_of(sides)}
	_survey = {}
	_plots = []
	_good = {}
	_half = 0.0
	_map = holder
	if _map.get("country") != null and not _map.country is Dictionary:
		_say("error", "", "This has to be layers with names, inside { }.", "country")
	for layer in _d.layers():
		_layer(layer)
	return _sorted()


# --- Each thing by itself

# Every few metres of a wall, a fence or a hedge are a thing of their own in the game, and all clearings are gone through again after
# each change. So what counts here is how much of them there is, not only how many. props.gd keeps the same limits.
func _amounts() -> void:
	var long := 0.0
	var bare := 0
	var spans := 0
	var yards := 0
	for e: Dictionary in _good.get("buildings", {}).values():
		yards += int(e.get("yard", "none") != "none")
	for e: Dictionary in _good.get("props", {}).values():
		if e.kind == "clearing":
			bare += 1
		elif _d.about("props", e).get("crosses", false):
			spans += 1
		elif _d.shape_of("props", e) == "line":
			long += _d.length_of(_d.points_of("props", e))
	if long > _limit("props_metres"):
		_say("error", "", "All walls, fences and hedges together are %d m long, at most %d." % [long, _limit("props_metres")], "map.props")
	if bare > _limit("clearings"):
		_say("error", "", "There are %d clearings, at most %d." % [bare, _limit("clearings")], "map.props")
	if spans > _limit("crossings"):
		_say("error", "", "There are %d bridges and causeways, at most %d." % [spans, _limit("crossings")], "map.props")
	if yards > _limit("yards"):
		_say("error", "", "%d buildings have a yard, at most %d can." % [yards, _limit("yards")], "map.buildings")


func _layer(layer: String) -> int:
	_good[layer] = {}
	var where := _root + layer
	var from = _map
	for step in layer.split("."):
		if not from is Dictionary or not from.has(step) or from[step] == null and step == "country":
			return 0
		from = from[step]
	if not from is Dictionary:
		_say("error", "", "This has to be entries with names, inside { }.", where)
		return 0
	var most := _limit(layer.trim_prefix("country.")) if layer != "country.starts" else int(_d.w.starts[1])
	if from.size() > most:
		_say("error", "", "There are %d %s, at most %d." % [from.size(), str(_d.about(layer).many).to_lower(), most], where)
		return 0
	var points := 0
	for n in from:
		var id: String = _d.id_of(layer, str(n).left(60))
		if not n is String or _is_name.search(n) == null:
			_say("error", id, "This isn't a name. Names are small letters, digits and _, and begin with a letter.")
		elif not from[n] is Dictionary:
			_say("error", id, "This has to be an entry with { }.")
		else:
			var before := _errors()
			points += _entry(layer, id, from[n])
			if _errors() == before:
				_good[layer][n] = from[n]
	return points


func _errors() -> int:
	return _wrong


func _entry(layer: String, id: String, e: Dictionary) -> int:
	var kinds: Array = _d.kinds(layer)
	if not kinds.is_empty() and not (e.get("kind") is String and e.kind in kinds):
		_say("error", id, "The kind is missing here. It can be %s." % _or(kinds) if not e.has("kind") else
			"There is no kind called %s here. It can be %s." % [JSON.stringify(e.kind).left(60), _or(kinds)], "", null, _near(str(e.get("kind", "")), kinds))
		return 0
	var shape: String = _d.shape_of(layer, e)
	var fields: Dictionary = _d.fields_of(layer, e)
	var place := {"line": "points", "area": "outline"}.get(shape, "at") as String
	for key in e:
		if not key in TAGS and not fields.has(key) and not key in [place, "kind"] and not (layer == "changes" and key == "was"):
			var near := _near(str(key), fields.keys() + [place])
			_say("warning" if near != "" else "note", id, "\"%s\" isn't known here. It is kept but does nothing." % str(key).left(60), "", null, near)
	if e.has("part_of") and not (e.part_of is String and _is_name.search(e.part_of) != null):
		_say("error", id, "\"part_of\" has to be a name.")
	if e.has("locked") and not e.locked is bool:
		_say("error", id, "\"locked\" has to be true or false, without quotes.")
	var points := 1
	if place == "at":
		if not _d.is_point(e.get("at")):
			_say("error", id, "It needs \"at\", a position written as [x, z] in metres.")
			return 1
	else:
		points = _line(id, layer, e, place, shape == "area")
		if points == 0:
			return 0
	for f in fields:
		if e.has(f):
			_field(id, f, fields[f], e[f], e)
		elif fields[f].needed:
			_say("error", id, "This needs \"%s\"." % f)
	var one_of: Array = _d.about(layer, e).get("one_of", [])
	if not one_of.is_empty() and not one_of.any(func(f): return e.has(f)):
		_say("error", id, "This needs \"%s\"." % "\" or \"".join(one_of))
	if layer == "changes" and _is_gone(e) and _number(e.get("damage")) and e.damage > 0:
		_say("warning", id, "This building is taken away, so its \"damage\" does nothing.")
	if e.get("damage") is float or e.get("damage") is int:
		if layer == "buildings" and not _d.about(layer, e).has("section") and not is_zero_approx(fmod(e.damage, 100.0)):
			_say("error", id, "Only a block of flats can be partly damaged. For this it is 0, or 100 for a collapsed one.")
	if layer == "changes" and e.has("was") and not e.was is Dictionary:
		_say("error", id, "\"was\" has to be an entry with { }.")
	_on_the_map(id, layer, e, place)
	return points


static func _is_gone(e: Dictionary) -> bool:
	return e.get("gone") is bool and e.gone


# The houses of the map that the maker has taken away: their ground is free.
func _gone_houses() -> Dictionary:
	var out := {}
	for n in _good.changes:
		if _is_gone(_good.changes[n]):
			var i := _house_of_map(_d.point(_good.changes[n].at))[0] as int
			if i >= 0:
				out[i] = true
	return out


# [which house of the survey is meant by this spot, how far away it is]
func _house_of_map(at: Vector2) -> Array:
	if _plots.is_empty():
		for h in _survey.get("houses", []):
			_plots.append(_d.footprint(h.merged({"kind": ""}, true)) if _d.is_point(h.get("at")) and _d.is_point(h.get("size")) else null)
	var best := -1
	var far := INF
	for i in _plots.size():
		if _plots[i] != null:
			var here := at.distance_squared_to(at.clamp(_plots[i].position, _plots[i].end))
			if here < far:
				far = here
				best = i
	far = sqrt(far)
	return [best if far <= 3.0 else -1, far]


func _line(id: String, layer: String, e: Dictionary, place: String, closed: bool) -> int:
	var list = e.get(place)
	var least := 3 if closed else int(_d.about(layer, e).get("least_points", 2))
	if not list is Array:
		_say("error", id, "It needs \"%s\", a list of positions like [[0, 0], [10, 5]]." % place)
		return 0
	var most := int(_d.about(layer, e).get("most_points", _limit("line_points")))
	if list.size() < least or list.size() > most:
		_say("error", id, "It has %d points. It needs %d to %d." % [list.size(), least, most])
		return 0
	for i in list.size():
		if not _d.is_point(list[i]):
			_say("error", id, "Point %d isn't a position. It is written as [x, z] in metres." % (i + 1))
			return 0
	var points: PackedVector2Array = _d._points(list)
	if closed:
		if _crosses_itself(points):
			_say("warning" if layer in ["country.woods", "country.fields"] else "error", id, "The outline crosses itself.")
		elif absf(_area(points)) < 25.0:
			_say("error", id, "This is too small to be anything.")
		return points.size()
	var length: float = _d.length_of(points)
	var shortest := float(_d.about(layer, e).get("least", 1.0))
	if length < shortest:
		_say("error", id, "It is only %.1f m long, and needs %d." % [length, ceili(shortest)])
	elif layer in ["works", "props"] and length > float(_d.about(layer, e).get("most", _limit("line_metres"))):
		_say("error", id, "It is %d m long, at most %d." % [length, _d.about(layer, e).get("most", _limit("line_metres"))])
	elif _half > 0.0 and LONGEST.has(layer) and length > LONGEST[layer] * (_half + PAST_EDGE):
		_say("error", id, "It is %d m long. On a map of this size it can be %d." % [length, LONGEST[layer] * (_half + PAST_EDGE)])
	return points.size()


func _field(id: String, f: String, about: Dictionary, value, e: Dictionary) -> void:
	match about.type:
		"side":
			var sides: Dictionary = _s.sides if _s.get("sides") is Dictionary else {}
			if not (value is String and sides.has(value)):
				_say("error", id, "There is no side called %s.%s" % [JSON.stringify(value).left(60), " It can be %s." % _or(sides.keys()) if sides.size() in range(1, 5) else ""],
					"", null, _near(str(value), sides.keys()))
		"choice":
			if not (value is String and about.choices.has(value)):
				_say("error", id, "\"%s\" can be %s, not %s." % [f, _or(about.choices.keys()), JSON.stringify(value).left(60)], "", null, _near(str(value), about.choices.keys()))
		"text":
			if not value is String or value.length() > 60:
				_say("error", id, "\"%s\" has to be a short text." % f)
		"yes_no":
			if not value is bool:
				_say("error", id, "\"%s\" has to be true or false, without quotes." % f)
		"size":
			if not _d.is_point(value):
				_say("error", id, "\"size\" is written as [front, depth] in metres.")
			elif value[0] < about.least[0] or value[1] < about.least[1] or value[0] > about.most[0] or value[1] > about.most[1]:
				_say("error", id, "This is %s by %s m. The front can be %s to %s m, the depth %s to %s." % [str(value[0]), str(value[1]), str(about.least[0]), str(about.most[0]), str(about.least[1]), str(about.most[1])])
		"ramps":
			_ramps(id, about, value, e)
		_:
			if not _number(value):
				_say("error", id, "\"%s\" has to be a number." % f)
			elif value < about.get("least", -INF) or value > about.get("most", INF):
				_say("error", id, "\"%s\" is %s. It can be %s to %s." % [f, str(value).left(20), str(int(about.least)), str(about.most) if about.most != int(about.most) else str(int(about.most))])
			elif f in ["rows", "sections", "floors", "seed", "level"] and value != floorf(value):
				_say("error", id, "\"%s\" has to be a whole number." % f)
			elif f == "facing" and about.step == 90 and fmod(value, 90.0) != 0.0:
				_say("error", id, ("Buildings stand" if id.begins_with("buildings.") else "This stands") + " square to the map, so \"facing\" is 0, 90, 180 or 270.")


func _ramps(id: String, about: Dictionary, value, e: Dictionary) -> void:
	if not value is Array or value.size() > 12:
		_say("error", id, "\"ramps\" has to be a list of at most 12.")
		return
	var outline: PackedVector2Array = _d._points(e.get("outline"))
	for i in value.size():
		var ramp = value[i]
		if not ramp is Dictionary or not _d.is_point(ramp.get("at")) or not _number(ramp.get("width")):
			_say("error", id, "Ramp %d has to be written as { \"at\": [x, z], \"width\": 14 }." % (i + 1))
		elif ramp.width < about.least or ramp.width > about.most:
			_say("error", id, "Ramp %d is %s m wide. It can be %d to %d." % [i + 1, str(ramp.width), about.least, about.most], "", ramp.at)
		elif outline.size() > 2 and _d.distance_to_line(outline, _d.point(ramp.at), true) > ON_OUTLINE:
			_say("error", id, "Ramp %d isn't on the edge of the plateau." % (i + 1), "", ramp.at)


func _on_the_map(id: String, layer: String, e: Dictionary, place: String) -> void:
	if _half <= 0.0:
		return
	var points: PackedVector2Array = _d.points_of(layer, e)
	var room := _half
	if layer in ["country.roads", "country.rivers", "country.woods", "country.fields"]:
		room = _half + PAST_EDGE
	elif layer in ["works", "buildings"]:
		room = _half - BESIDE_EDGE
	for i in points.size():
		if maxf(absf(points[i].x), absf(points[i].y)) > room:
			var which := " Point %d" % (i + 1) if place == "points" else " It"
			_say("error", id, "%s lies outside the map, which ends %d m from the middle%s." % [which.strip_edges(), _half,
				", and what is built stays %d m away from the edge" % BESIDE_EDGE if room < _half else ""], "", [points[i].x, points[i].y])
			return


# --- Things on the same ground

# Boxes and lines, filed by squares of the map, so that not everything has to be compared with everything.
class Ground:
	const SQUARE := 60.0
	const MOST_SQUARES := 400
	const PATIENCE := 600000    # so many looks, and then it finds nothing any more: a stranger's file may not stop the game
	var spent := 0
	var _all := []              # [area, what]
	var _squares := {}
	var _large := []
	func add(area: Rect2, what) -> void:
		var a := Vector2i((area.position / SQUARE).floor())
		var b := Vector2i((area.end / SQUARE).floor())
		_all.append([area, what])
		if (b.x - a.x + 1) * (b.y - a.y + 1) > MOST_SQUARES:
			_large.append(_all.size() - 1)
			return
		spent += (b.x - a.x + 1) * (b.y - a.y + 1)
		if spent > PATIENCE:
			return
		for x in range(a.x, b.x + 1):
			for y in range(a.y, b.y + 1):
				_squares.get_or_add(Vector2i(x, y), []).append(_all.size() - 1)
	## A line, piece by piece: [from, to, half its width, what].
	func add_line(points: PackedVector2Array, wide: float, what, closed := false) -> void:
		for i in range(0 if closed else 1, points.size()):
			add(Rect2(points[i - 1], Vector2.ZERO).expand(points[i]).grow(wide * 0.5), [points[i - 1], points[i], wide * 0.5, what])
	func at(area: Rect2) -> Array:
		var a := Vector2i((area.position / SQUARE).floor())
		var b := Vector2i((area.end / SQUARE).floor())
		var some := {}
		if spent > PATIENCE:
			return []
		if (b.x - a.x + 1) * (b.y - a.y + 1) > MOST_SQUARES:
			for i in _all.size():
				some[i] = true
		else:
			for x in range(a.x, b.x + 1):
				for y in range(a.y, b.y + 1):
					for i in _squares.get(Vector2i(x, y), []):
						some[i] = true
			for i in _large:
				some[i] = true
		spent += some.size() + 4
		var out := []
		for i in some:
			if _all[i][0].intersects(area, true):
				out.append(_all[i][1])
		return out


var _houses: Ground         # [rect, id or ""]
var _roads: Ground
var _water: Ground
var _pools: Ground          # lakes and marshes
var _shallow: Variant       # the fords, once somebody has asked for them
var _cliffs: Ground
var _trenches: Ground       # fire trenches of the maker
var _laid: Ground           # everything they dug or laid, only for has_room
var _spans := {}            # bridges and causeways of the maker: name -> from one end to the other
var _rounded: Ground         # the maker's rivers as the game rounds them, once somebody has asked for them
var _carried_work := 0.0    # by the last `check`
var _strewn: Ground         # and the small things, only for is_clear


func _things_together() -> void:
	_houses = Ground.new()
	_roads = Ground.new()
	_water = Ground.new()
	_pools = Ground.new()
	_cliffs = Ground.new()
	_trenches = Ground.new()
	_laid = null
	_strewn = null
	_shallow = null
	for n in _land.roads:
		if _usable("country.roads", n):
			_roads.add_line(_d.points_of("country.roads", _land.roads[n]), _d.width_of("country.roads", _land.roads[n]), n)
	for n in _land.rivers:
		if _usable("country.rivers", n):
			_water.add_line(_d.points_of("country.rivers", _land.rivers[n]), _d.width_of("country.rivers", _land.rivers[n]), n)
	for n in _land.lakes:
		if _usable("country.lakes", n):
			var shore: PackedVector2Array = _d.points_of("country.lakes", _land.lakes[n])
			if shore.size() == 1:
				shore.append(shore[0] + Vector2(0.1, 0.0))
			_pools.add_line(shore, _d.width_of("country.lakes", _land.lakes[n]), n)
	for n in _land.plateaus:
		if _usable("country.plateaus", n):
			_cliffs.add_line(_d.points_of("country.plateaus", _land.plateaus[n]), 2.0, n, true)
	for s in _survey.get("streets", []):
		_roads.add_line(_d._points(s.get("points")), float(s.get("width", 6.0)), "")
	var gone := _gone_houses()
	var of_map = _survey.get("houses", [])
	for i in of_map.size():
		var h = of_map[i]
		if gone.has(i):
			continue
		if _d.is_point(h.get("at")) and _d.is_point(h.get("size")):
			var r: Rect2 = _d.footprint(h.merged({"kind": ""}, true))
			_houses.add(r, [r, ""])
	for n in _good.buildings:
		var r: Rect2 = _d.footprint(_good.buildings[n])
		_houses.add(r, [r, "buildings." + n])
	_spans = {}
	_rounded = null
	for n in _good.props:
		if _d.about("props", _good.props[n]).get("crosses", false):
			_spans[n] = _d.points_of("props", _good.props[n])
	for n in _good.works:
		if _good.works[n].kind == "trench":
			_trenches.add_line(_d.points_of("works", _good.works[n]), 2.0, n)
	for n in _good.buildings:
		_building(n, _good.buildings[n])
	for n in _good.works:
		_work(n, _good.works[n])
	for n in _good.props:
		_prop("props." + n, _good.props[n])
	for n in _good.craters:
		_crater(n, _good.craters[n])


func _crater(n: String, e: Dictionary) -> void:
	var at: Vector2 = _d.point(e.at)
	if _houses.at(Rect2(at, Vector2.ZERO)).any(func(h): return h[0].has_point(at)):
		_say("warning", "craters." + n, "This crater is under a building.")


# Whether an entry of the land can be looked at: the maker's own only if it has no mistakes.
func _usable(layer: String, n) -> bool:
	return _good[layer].has(n) if _d.is_drawn(_map, layer) else _land[layer.trim_prefix("country.")][n] is Dictionary


func _building(n: String, e: Dictionary) -> void:
	var id := "buildings." + n
	var r: Rect2 = _d.footprint(e)
	for h in _houses.at(r.grow(TO_HOUSE)):
		# Two of the maker's own are named once.
		if h[1] == id or h[1] != "" and h[1] < id:
			continue
		var other: String = "another building" if h[1] == "" else "\"%s\"" % h[1].trim_prefix("buildings.")
		if r.intersects(h[0]):
			_say("error", id, "This building stands in %s." % other)
		else:
			_say("error", id, "This building is too close to %s. Leave %.1f m between them." % [other, TO_HOUSE])
		break
	if _roads.at(r.grow(TO_ROAD)).any(func(s): return _touches(s, r.grow(TO_ROAD))):
		_say("error", id, "This building stands on a road, or too close to one.")
	if (_water.at(r) + _pools.at(r)).any(func(s): return _touches(s, r)):
		_say("error", id, "This building stands in the water.")
	if _cliffs.at(r).any(func(s): return _touches(s, r)):
		_say("error", id, "This building stands on the edge of a plateau.")
	if _spans.values().any(func(s: PackedVector2Array) -> bool: return _touches([s[0], s[1], 7.0, ""], r)):
		_say("error", id, "This building stands in the way of a bridge.")
	_yard(id, r, e)
	for start in _land.starts:
		if _usable("country.starts", start) and _d.is_point(_land.starts[start].get("at")) and r.grow(TO_START).has_point(_d.point(_land.starts[start].at)):
			_say("error", id, "This building is in the way of the starting place \"%s\"." % str(start).left(48))


# What of its yard has no room. Its own house never counts.
func _yard(id: String, own: Rect2, e: Dictionary) -> void:
	for part in _d.yard_of(e):
		var line: PackedVector2Array = _d.points_of("props", part)
		if line.size() == 1:
			line.append(line[0])
		for i in range(1, line.size()):
			var mine := [line[i - 1], line[i], 0.3, ""]
			var area := Rect2(line[i - 1], Vector2.ZERO).expand(line[i]).grow(0.3)
			if _houses.at(area).any(func(h): return h[0] != own and _touches(mine, h[0])) \
					or (_water.at(area) + _pools.at(area) + _roads.at(area)).any(func(s): return _touches_line(mine, s)):
				_say("note", id, "Part of its yard is left out, because a building, a road or water is there.")
				return


# --- Bridges and causeways

func _is_wet(p: Vector2, more := 0.0) -> bool:
	return (_water.at(Rect2(p, Vector2.ZERO).grow(more)) + _pools.at(Rect2(p, Vector2.ZERO).grow(more))).any(func(s: Array) -> bool:
		return Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p) < s[2] + more)


# Whether the way up to a bridge can lie here. `out` leads away from the water, `room` is how far the water has to be from it.
func _is_landing(end: Vector2, out: Vector2, room: float) -> bool:
	for far in [0.0, ON_GROUND]:
		for side in [-4.2, 0.0, 4.2]:
			if _is_wet(end - out * far + out.orthogonal() * side, room):
				return false
	return true


func _is_over_water(a: Vector2, b: Vector2) -> bool:
	var count := maxi(1, ceili(minf(a.distance_to(b), 400.0) / 4.0))
	return range(count + 1).any(func(i: int) -> bool: return _is_wet(a.lerp(b, float(i) / count)))


## After `check`: a line over the water, with its ends moved out until both lie on dry ground. From one point in the water, the
## shortest way across. Gives the line as it is if there is no water, or no other side.
func across(line: PackedVector2Array) -> PackedVector2Array:
	if _houses == null or line.is_empty():
		return line
	_water.spent = 0
	_pools.spent = 0
	if line.size() == 1:
		if not _is_wet(line[0]):
			return line
		var best := PackedVector2Array()
		for i in 24:
			var way := Vector2.from_angle(PI * i / 24.0)
			var ends := PackedVector2Array()
			for out: Vector2 in [-way, way]:
				var far := 0.0
				while far <= 340.0 and _is_wet(line[0] + out * far):
					far += 2.0
				ends.append(line[0] + out * far)
			if best.is_empty() or ends[0].distance_to(ends[1]) < best[0].distance_to(best[1]):
				best = ends
		line = best
	var a := line[0]
	var b := line[-1]
	if a.distance_to(b) < 1.0 or not _is_over_water(a, b):
		return PackedVector2Array([a, b])
	var way := (b - a).normalized()
	for i in 2:
		var out := way if i == 1 else -way
		var from := b if i == 1 else a
		var more := 0.0
		while more < STRETCH and not _is_landing(from + out * more, out, BANK_WISHED):
			more += 1.0
		if more < STRETCH and i == 1:
			b += out * more
		elif more < STRETCH:
			a += out * more
	return PackedVector2Array([a, b])


## After `check`: whether this spot is on a bridge or causeway of the maker.
func is_on_span(p: Vector2, more := 0.0) -> bool:
	return _spans.values().any(func(s: PackedVector2Array) -> bool: return Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p) < 3.7 + more)


## After `check`: whether all of a road that lies in this water is on a bridge or causeway.
func is_carried(road: PackedVector2Array, water: PackedVector2Array, half: float) -> bool:
	if _spans.is_empty():
		return false
	var near := Rect2(water[0], Vector2.ZERO)
	for p in water:
		near = near.expand(p)
	near = near.grow(half + 2.0)
	for i in range(1, road.size()):
		if not near.intersects(Rect2(road[i - 1], Vector2.ZERO).expand(road[i]), true):
			continue
		var close := Geometry2D.get_closest_points_between_segments(road[i - 1], road[i], water[0], water[-1])
		if water.size() < 3 and close[0].distance_to(close[1]) > half + 4.0:
			continue
		var count := _spots(road[i - 1], road[i])
		for k in count + 1:
			var p := road[i - 1].lerp(road[i], float(k) / count)
			if _d.distance_to_line(water, p) < half + 2.0 and not is_on_span(p, 3.0):
				return false
	return true


static func _spots(from: Vector2, to: Vector2) -> int:
	return clampi(ceili(from.distance_to(to) / 3.0), 1, 400)


func _span(id: String, points: PackedVector2Array) -> void:
	var way := (points[1] - points[0]).normalized()
	if not _is_over_water(points[0], points[1]):
		_say("warning", id, "There is no water under this, so it is left out.")
	elif not _is_landing(points[0], -way, BANK) or not _is_landing(points[1], way, BANK):
		_say("warning", id, "This doesn't reach far enough over the water, so it may be left out. Both ends need 14 m of dry ground.")
	var mine := [points[0], points[1], 4.6, ""]
	var area := Rect2(points[0], Vector2.ZERO).expand(points[1]).grow(4.6)
	for h in _houses.at(area):
		if _touches(mine, h[0]):
			_say("warning", id, "A building is in the way of this, so it is left out.", "", _middle_in([points[0], points[1]], h[0]))
			break
	for list in [_cliffs, _trenches]:
		if list.at(area).any(func(s): return _touches_line(mine, s)):
			_say("warning", id, "%s is in the way of this, so it is left out." % ("The edge of a plateau" if list == _cliffs else "A trench"))
	for n in _spans:
		if id != "props." + str(n) and (id == "props." or str(n) < id.trim_prefix("props.")) and _touches_line(mine, [_spans[n][0], _spans[n][1], 4.6]):
			_say("warning", id, "Another bridge is in the way of this, so it is left out.")
			break
	for bridge in _survey.get("bridges", []):
		if bridge is Dictionary and _d.is_point(bridge.get("at")) and _d.distance_to_line(points, _d.point(bridge.at)) < 8.0:
			_say("warning", id, "Another bridge is in the way of this, so it is left out.")
			break
	if not _survey.has("bridges") and _has_road_bridge(points):
		_say("warning", id, "A road crosses the river here and gets a bridge by itself, so this is left out.")


# Where a road crosses a river, there is going to be a bridge. Only asked while nobody knows what the map looks like, because a
# survey names all bridges, and also knows which the game leaves out.
func _has_road_bridge(line: PackedVector2Array) -> bool:
	if not _d.is_drawn(_map, "roads") or not _d.is_drawn(_map, "rivers"):
		return false
	if _rounded == null:
		_rounded = Ground.new()
		for river in _all_of("rivers").values():
			var course: PackedVector2Array = _d.points_of("country.rivers", river)
			_rounded.add_line(_d.fords.soft(course) if _d.fords != null else course, 1.0, "")
	var area := Rect2(line[0], Vector2.ZERO).expand(line[1]).grow(8.0)
	var roads := _roads.at(area)
	for w in _rounded.at(area) if not roads.is_empty() else []:
		_rounded.spent += roads.size()
		if _rounded.spent > Ground.PATIENCE:       # a stranger's file may have thousands of both in one spot
			return false
		for r in roads:
			var at = Geometry2D.segment_intersects_segment(r[0], r[1], w[0], w[1])
			if at != null and _d.distance_to_line(line, at) < 8.0:
				return true
	return false


func _work(n: String, e: Dictionary) -> void:
	var id := "works." + n
	var about: Dictionary = _d.about("works", e)
	var points: PackedVector2Array = _d.points_of("works", e)
	var half_wide: float = _d.width_of("works", e) * 0.5
	var digs: bool = about.get("digs", false)
	var pieces := []            # [from, to]
	for i in range(1, points.size()):
		pieces.append([points[i - 1], points[i]])
	if pieces.is_empty():
		pieces.append([points[0], points[0]])
	var hits := {}              # what -> where
	for p in pieces:
		var area := Rect2(p[0], Vector2.ZERO).expand(p[1]).grow(half_wide)
		var mine := [p[0], p[1], half_wide if e.kind != "mines" else 0.5, ""]
		for h in _houses.at(area):
			if not hits.has("house") and _touches(mine, h[0]):
				hits["house"] = _middle_in(p, h[0])
		for list in [["water", _water], ["water", _pools], ["cliff", _cliffs], ["road", _roads]]:
			if hits.has(list[0]):
				continue
			for s in list[1].at(area):
				var close := Geometry2D.get_closest_points_between_segments(p[0], p[1], s[0], s[1])
				if close[0].distance_to(close[1]) < s[2] + mine[2]:
					hits[list[0]] = close[0]
					break
	if hits.has("house"):
		_say("error", id, "This goes through a building.", "", hits.house)
	if hits.has("water"):
		_say("error", id, "This is in the water.", "", hits.water)
	if hits.has("cliff") and digs:
		_say("error", id, "This crosses the edge of a plateau. Dig above it or below it.", "", hits.cliff)
	if hits.has("road") and digs:
		_say("warning", id, "This cuts through a road, so vehicles can't use it any more.", "", hits.road)
	if about.get("at_trench", false) and not pieces.any(func(p):
			return _trenches.at(Rect2(p[0], Vector2.ZERO).expand(p[1]).grow(TO_TRENCH)).any(func(s):
				var close := Geometry2D.get_closest_points_between_segments(p[0], p[1], s[0], s[1])
				return close[0].distance_to(close[1]) <= TO_TRENCH)):
		_say("warning", id, "This only holds on a fire trench, and none of yours is within %.1f m." % TO_TRENCH)
	if e.kind == "trench" and pieces.any(func(p): return _runs_along(n, p)):
		_say("warning", id, "This runs along another trench. Trenches may cross or meet, but not lie on each other.")


# Trees and fences are small, so only what would look like a mistake is named, and what keeps men and vehicles out.
func _prop(id: String, e: Dictionary) -> void:
	if e.kind == "clearing":
		return
	var points: PackedVector2Array = _d.points_of("props", e)
	if _d.about("props", e).get("crosses", false):
		return _span(id, points)
	var solid: bool = _d.about("props", e).get("solid", false) or e.kind == "tree"
	var half_wide := 0.4 if e.kind in ["tree", "bush", "hedge"] else minf(_d.width_of("props", e) * 0.5, 1.2)
	var spot := points.size() == 1
	if spot:
		points.append(points[0])
	var hits := {}
	for i in range(1, points.size()):
		var mine := [points[i - 1], points[i], half_wide, ""]
		var area := Rect2(points[i - 1], Vector2.ZERO).expand(points[i]).grow(half_wide)
		for list in [["house", _houses], ["water", _water], ["water", _pools], ["road", _roads]]:
			if not hits.has(list[0]):
				for s in list[1].at(area):
					if _touches(mine, s[0]) if list[0] == "house" else _touches_line(mine, s):
						hits[list[0]] = _middle_in([points[i - 1], points[i]], area)
						break
	if hits.has("house"):
		_say("warning", id, "This stands in a building, so it is left out." if spot else "This goes through a building, so part of it is left out.", "", hits.house)
	if hits.has("water"):
		_say("warning", id, "This is in the water, so %s left out." % ("it is" if spot else "part of it is"), "", hits.water)
	if hits.has("road") and solid and not e.kind in ["car", "truck"]:
		_say("note", id, "This stands on a road, and vehicles have to go around it.", "", hits.road)


static func _touches_line(mine: Array, s: Array) -> bool:
	var close := Geometry2D.get_closest_points_between_segments(mine[0], mine[1], s[0], s[1])
	return close[0].distance_to(close[1]) < s[2] + mine[2]


func _runs_along(n: String, p: Array) -> bool:
	var way: Vector2 = p[1] - p[0]
	if way.length() < 6.0:
		return false
	for s in _trenches.at(Rect2(p[0], Vector2.ZERO).expand(p[1]).grow(1.0)):
		if s[3] == n or s[3] < n or s[0].distance_to(s[1]) < 6.0 or absf(way.normalized().cross((s[1] - s[0]).normalized())) > 0.17:
			continue
		# How much of the other one lies on this one.
		var a := Geometry2D.get_closest_point_to_segment(s[0], p[0], p[1])
		var b := Geometry2D.get_closest_point_to_segment(s[1], p[0], p[1])
		if a.distance_to(b) > 6.0 and Geometry2D.get_closest_point_to_segment((a + b) * 0.5, s[0], s[1]).distance_to((a + b) * 0.5) < 1.6:
			return true
	return false


# --- Changes to what is there

func _changes() -> void:
	var houses: Array = _survey.get("houses", [])
	var taken := {}
	for n in _good.changes:
		var id: String = "changes." + n
		var e: Dictionary = _good.changes[n]
		var at: Vector2 = _d.point(e.at)
		for h in _houses.at(Rect2(at, Vector2.ZERO)):
			if h[1] != "" and h[0].has_point(at) and not _is_gone(e):
				_say("warning", id, "This is a building you added yourself. Give \"%s\" its own \"damage\" instead." % h[1].trim_prefix("buildings."))
		if not _survey.has("houses"):
			continue
		var found := _house_of_map(at)
		var best: int = found[0]
		var far: float = found[1]
		if best < 0:
			_say("warning", id, "There is no building here%s." % (", the nearest is %d m away" % roundi(far) if far < 200.0 else ""))
			continue
		if taken.has(best):
			_say("warning", id, "\"%s\" already changes this building." % taken[best])
		taken[best] = n
		var h: Dictionary = houses[best]
		if not _is_gone(e) and not _same(h.get("kind"), "block") and fmod(e.damage, 100.0) != 0.0:
			_say("error", id, "Only a block of flats can be partly damaged. Here it is 0, or 100 to let it collapse.")
		var was: Dictionary = e.was if e.get("was") is Dictionary else {}
		if was.has("kind") and not _same(was.kind, h.get("kind")) or _d.is_point(was.get("size")) and _d.point(was.size).distance_to(_d.point(h.size)) > 1.5:
			_say("warning", id, "Another building stood here when this was made. The map may have changed since.")


# --- Places of the story. The checker looks at their shape.

func _places() -> void:
	if _half <= 0.0 or not _s.get("places") is Dictionary:
		return
	for n in _s.places:
		if not _s.places[n] is Dictionary:
			continue
		for p in _d.points_of("places", _s.places[n]):
			if _outside(p):
				_say("warning", "places." + str(n), "This place lies outside the map, which ends %d m from the middle." % _half, "places." + str(n), [p.x, p.y])
				break


# A size that no code of the game has. Larger ones are advised about, never refused.
func _size() -> void:
	var size: Dictionary = _d.w.get("across", {})
	if not _map.has("across") or size.is_empty():
		return
	if not (_map.across is int or _map.across is float and _map.across == floorf(_map.across)) or _d.across_of(_map) == 0:
		_say("error", "", "\"across\" is how wide the map is from edge to edge, in whole metres from %d to %d." % [size.least, size.most], "map.across")
	elif _d.across_of(_map) > size.known:
		_say("note", "", "This map is %.1f km across, and the largest map of Defilade itself is %.1f km. It takes longer to load and more memory, for everybody who plays it." % [_map.across / 1000.0, size.known / 1000.0], "map.across")


# Who waits for buildings to be down where none stand waits for ever, and nothing tells the maker. Only with a look at the
# map, and not where the maker has drawn the towns, because nobody knows their houses before the map is built.
func _ruins() -> void:
	if _houses == null or not _survey.get("houses") is Array or not _s.get("places") is Dictionary or _d.is_drawn(_map, "country.towns") \
			or _survey.get("code") is String and not _d.is_map_of(_survey, _map):
		return
	var left := [MOST_LOOKED]
	var bare := {}      # name of a place -> whether nothing stands there
	for part in ["events", "steps", "goals"]:
		if _s.get(part) is Dictionary:
			for n in _s[part]:
				_ruins_in(_s[part][n], part + "." + str(n), bare, left, 0)


func _ruins_in(what, where: String, bare: Dictionary, left: Array, deep: int) -> void:
	left[0] -= 1
	if left[0] < 0 or deep > MOST_DEEP:
		return
	if what is Array:
		for x in what:
			_ruins_in(x, where, bare, left, deep + 1)
	elif what is Dictionary:
		for word in ["ruined", "collapse"]:
			var place = what.get(word)
			if place is String and _s.places.get(place) is Dictionary:
				if not bare.has(place):
					bare[place] = _is_bare(_s.places[place])
				if bare[place]:
					_say("warning", "", ("No building stands in \"%s\", so this never comes true." if word == "ruined" else "No building stands in \"%s\", so nothing comes down.") % place, where, _s.places[place].at)
		for key in what:
			if what[key] is Array or what[key] is Dictionary:
				_ruins_in(what[key], where, bare, left, deep + 1)


## After `check`: whether a building surely stands in this place. Where nobody has looked at the map only the maker's own count.
func has_building(place: Dictionary) -> bool:
	return _houses != null and _d.is_point(place.get("at")) and not _is_bare(place) and _houses.spent <= Ground.PATIENCE


# The same buildings as `at` in game/buildings.gd counts.
func _is_bare(place: Dictionary) -> bool:
	var wide = place.get("radius", 30.0)      # as NEAR in game/battle.gd
	if not _d.is_point(place.get("at")) or not (wide is float or wide is int):
		return false
	wide = clampf(wide, 4.0, 10000.0)
	var at: Vector2 = _d.point(place.at)
	return not _houses.at(Rect2(at, Vector2.ZERO).grow(wide)).any(func(h): return h[0].has_point(at) or h[0].get_center().distance_to(at) <= wide) \
		and _houses.spent <= Ground.PATIENCE


# Where the map ends there is no ground. The checker looks at everything else about groups.
func _groups() -> void:
	if _half <= 0.0 or not _s.get("groups") is Dictionary:
		return
	for n in _s.groups:
		var at: Variant = _s.groups[n].get("at") if _s.groups[n] is Dictionary else null
		if _d.is_point(at) and _outside(_d.point(at)):
			_say("warning", "groups." + str(n), "This group stands outside the map, which ends %d m from the middle." % _half, "groups." + str(n), at)
		elif _d.is_point(at):
			var why := _in_water(_d.point(at), _s.groups[n].get("units"))
			if why != "":
				_say("warning", "groups." + str(n), why, "groups." + str(n), at)


# A corner in deep water is one that nobody on foot or on wheels ever reaches.
func _routes() -> void:
	if not _s.get("places") is Dictionary:
		return
	for n in _s.places:
		var path: Variant = _s.places[n].get("path") if _s.places[n] is Dictionary else null
		if not path is Array:
			continue
		for i in mini(path.size(), 200):
			var why := _in_water(_d.point(path[i]), []) if _d.is_point(path[i]) else ""
			if why != "":
				_say("warning", "places." + str(n), "Point %d of this route lies%s Only helicopters get there." % [i + 1, why.trim_prefix("This group stands")], "places." + str(n), path[i])
				break


# Why these units can't stand here, or "". What flies can be anywhere.
func _in_water(p: Vector2, units: Variant) -> String:
	var kinds: Array = units.filter(func(u: Variant) -> bool: return u is String).map(func(u: String) -> String: return u.get_slice(":", 0)) if units is Array else []
	if not kinds.is_empty() and kinds.all(func(k: String) -> bool: return k in FLYING):
		return ""
	var spot := Rect2(p, Vector2.ZERO)
	if is_on_span(p):
		return ""
	var over := func(s: Array, less: float) -> bool: return Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p) < s[2] - less
	for s in _pools.at(spot):
		if not over.call(s, 0.0):
			continue
		if _land.lakes[s[3]].get("kind") != "marsh":
			return "This group stands in the lake \"%s\"." % s[3]
		if kinds.any(func(k: String) -> bool: return _d.units.get(k, {}).get("vehicle", false) and not k in FLYING):
			return "This group stands in the marsh \"%s\", where vehicles don't get through." % s[3]
	# On a bridge or in a ford they are fine.
	if _water.at(spot).any(over.bind(2.0)) and not _roads.at(spot).any(over.bind(-2.0)):
		if _shallow == null:
			_shallow = _d.fords_of(_map, _survey)
		if not _shallow.any(func(ford: Dictionary) -> bool: return _d.fords.share(ford, p) > 0.0):
			return "This group stands in the river."
	return ""


# --- The land

func _country() -> void:
	if not _map.get("country") is Dictionary:
		return
	_towns()
	_rivers()
	_plateaus()
	_lakes()
	_fields()
	_hills()
	_fords()
	_starts()
	_road_net()
	for p in _survey.get("problems", []):
		_say("warning", str(p.get("id", "")), str(p.get("text", "")).left(200), "" if p.has("id") else "map.country", p.get("at"))


func _all_of(layer: String) -> Dictionary:
	var out := {}
	for n in _land[layer]:
		if _usable("country." + layer, n):
			out[n] = _land[layer][n]
	return out


# Something is worth saying only if the maker drew at least one of the layers it is about. Then it is pinned to that one.
func _about_land(level: String, ids: Array, text: String, at = null) -> void:
	for id in ids:
		if _d.is_drawn(_map, _d.split(id)[0]):
			_say(level, id, text, "", at)
			return


func _towns() -> void:
	var towns := _all_of("towns")
	var names := towns.keys()
	for i in names.size():
		var a: Dictionary = towns[names[i]]
		var id := "country.towns." + str(names[i])
		var at: Vector2 = _d.middle_of("country.towns", a)
		var radius: float = _d.width_of("country.towns", a) * 0.5
		if _half > 0.0 and maxf(absf(at.x), absf(at.y)) + radius + TOWN_TO_EDGE > _half:
			_about_land("warning", [id], "This town is too close to the edge of the map. Its middle has to be %d m away from it." % (radius + TOWN_TO_EDGE))
		if at.length() < 40.0 and names.slice(0, i).any(func(n): return _d.middle_of("country.towns", towns[n]).length() < 40.0):
			_about_land("error", [id], "Only one town can be within 40 m of the middle of the map.")
		for k in range(i + 1, names.size()):
			var b: Dictionary = towns[names[k]]
			var apart := _towns_apart(a, b)
			var far: float = at.distance_to(_d.middle_of("country.towns", b))
			if far < apart:
				_about_land("warning", [id], "\"%s\" and \"%s\" are %d m apart. They need at least %d." % [names[i], names[k], far, apart])
		for s in _water.at(Rect2(at, Vector2.ZERO).grow(radius + TOWN_TO_WATER)):
			if Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) < s[2] + radius + TOWN_TO_WATER:
				_about_land("warning", [id, "country.rivers." + str(s[3])], "The river \"%s\" runs through the town \"%s\", or too close to it." % [s[3], names[i]], [at.x, at.y])
				break
		for n in _all_of("plateaus"):
			var far: float = _d.distance_to("country.plateaus", _land.plateaus[n], at)
			if far == 0.0:
				_about_land("warning", [id, "country.plateaus." + str(n)], "The town \"%s\" and the plateau \"%s\" are in the same place. Towns lie on low ground." % [names[i], n], [at.x, at.y])
			elif far < radius * 1.3 + TOWN_TO_WATER:
				_about_land("warning", [id, "country.plateaus." + str(n)], "The town \"%s\" is too close to the plateau \"%s\"." % [names[i], n], [at.x, at.y])


func _towns_apart(a: Dictionary, b: Dictionary) -> float:
	var one: Dictionary = _d.about("country.towns", a)
	var two: Dictionary = _d.about("country.towns", b)
	if one.has("apart_large") and two.has("apart_large"):
		return maxf(one.apart_large, two.apart_large)
	return maxf(one.get("apart", 300.0), two.get("apart", 300.0))


## The same rules for a town that is still in the maker's hand.
func _new_town(e: Dictionary) -> void:
	if not _d.is_point(e.get("at")):
		return
	var at: Vector2 = _d.middle_of("country.towns", e)
	var radius: float = _d.width_of("country.towns", e) * 0.5
	if _half > 0.0 and maxf(absf(at.x), absf(at.y)) + radius + TOWN_TO_EDGE > _half:
		_say("warning", "", "This town is too close to the edge of the map. Its middle has to be %d m away from it." % (radius + TOWN_TO_EDGE))
	var towns := _all_of("towns")
	for n in towns:
		var far: float = at.distance_to(_d.middle_of("country.towns", towns[n]))
		if far < _towns_apart(e, towns[n]):
			_say("warning", "", "\"%s\" is %d m away. A town needs at least %d m to the next one." % [n, far, _towns_apart(e, towns[n])])
	for s in _water.at(Rect2(at, Vector2.ZERO).grow(radius + TOWN_TO_WATER)):
		if Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) < s[2] + radius + TOWN_TO_WATER:
			_say("warning", "", "This town is too close to the river.")
			break
	var plateaus := _all_of("plateaus")
	for n in plateaus:
		if _d.distance_to("country.plateaus", plateaus[n], at) < radius * 1.3 + TOWN_TO_WATER:
			_say("warning", "", "This town is too close to the plateau \"%s\". Towns lie on low ground." % n)


func _rivers() -> void:
	var rivers := _all_of("rivers")
	for n in rivers:
		var id := "country.rivers." + str(n)
		var points: PackedVector2Array = _d.points_of("country.rivers", rivers[n])
		if _crosses_itself(points, false):
			_about_land("error", [id], "This river crosses itself.")
		if _half <= 0.0:
			continue
		for i in [0, points.size() - 1]:
			if _outside(points[i]):
				continue
			var joins := false
			for m in rivers:
				joins = joins or m != n and _d.distance_to_line(_d.points_of("country.rivers", rivers[m]), points[i]) < _d.width_of("country.rivers", rivers[m])
			if not joins:
				_about_land("error", [id], "This river %s in the middle of the land. Let it %s." % (["begins", "begin past the edge of the map"] if i == 0
					else ["ends", "end past the edge of the map or in another river"]), [points[i].x, points[i].y])
	var names := rivers.keys()
	for i in names.size():
		for k in range(i + 1, names.size()):
			var a: PackedVector2Array = _d.points_of("country.rivers", rivers[names[i]])
			var b: PackedVector2Array = _d.points_of("country.rivers", rivers[names[k]])
			for x in _crossings(a, b):
				var room: float = maxf(_d.width_of("country.rivers", rivers[names[i]]), _d.width_of("country.rivers", rivers[names[k]]))
				if minf(minf(x.distance_to(a[0]), x.distance_to(a[-1])), minf(x.distance_to(b[0]), x.distance_to(b[-1]))) > room:
					_about_land("warning", ["country.rivers." + str(names[i])], "\"%s\" and \"%s\" cross. One river can only end in another." % [names[i], names[k]], [x.x, x.y])
					break


func _plateaus() -> void:
	var all := _all_of("plateaus")
	var names := all.keys()
	for i in names.size():
		var id := "country.plateaus." + str(names[i])
		var e: Dictionary = all[names[i]]
		var outline: PackedVector2Array = _d.points_of("country.plateaus", e)
		var level := int(_number_or(e.get("level"), 1))
		if not e.get("ramps") is Array or e.ramps.is_empty():
			_about_land("warning", [id], "This plateau has no ramp, so nobody can get up.")
		var carried := level == 1
		for k in names.size():
			if k == i:
				continue
			var other: PackedVector2Array = _d.points_of("country.plateaus", all[names[k]])
			var other_level := int(_number_or(all[names[k]].get("level"), 1))
			var cut := _outlines_cross(outline, other)
			if other_level == level - 1 and not cut and _lies_in(outline, other):
				carried = true
				if _nearest(outline, other) < LEVELS_APART:
					_about_land("warning", [id], "The edge of \"%s\" is too close to the edge of \"%s\" below it. It needs %d m, or the game cuts it back." % [names[i], names[k], LEVELS_APART])
			elif other_level == level and k > i and (cut or _lies_in(outline, other) or _lies_in(other, outline)):
				if cut and _shared(outline, other) < TOUCHING * minf(absf(_area(outline)), absf(_area(other))):
					_about_land("warning", [id], "\"%s\" and \"%s\" touch each other." % [names[i], names[k]])
					continue
				_about_land("error", [id], "\"%s\" and \"%s\" lie on each other. Make one of them, or give the upper one the level 2." % [names[i], names[k]])
		if not carried:
			_about_land("error", [id], "A plateau of level %d has to lie on one of level %d, with its whole outline." % [level, level - 1])
		if level > 1 and e.get("ramps") is Array:
			for ramp in e.ramps:
				if _number_or(ramp.get("width") if ramp is Dictionary else null, 0.0) > NARROW_RAMP:
					_about_land("warning", [id], "A ramp to level %d is at most %d m wide." % [level, NARROW_RAMP])
					break
		for list in [[_water, "rivers", "river", HILL_TO_WATER], [_roads, "roads", "road", HILL_TO_ROAD]]:
			_along_hill(id, str(names[i]), outline, list[0], list[1], list[2], list[3])


# Lakes and marshes come into the land last, so roads, towns and starting places don't make room for them.
func _lakes() -> void:
	if not _d.is_drawn(_map, "lakes"):
		return
	var wide := 0.0
	for e in _good["country.lakes"].values():
		var half: float = _d.width_of("country.lakes", e) * 0.5
		wide += _d.length_of(_d.points_of("country.lakes", e)) * half * 2.0 + PI * half * half
	var side := (_half if _half > 0.0 else 1118.0) * 2.0
	if wide > side * side * MOST_WATER:
		_say("error", "", "Lakes and marshes cover more than half of the map. Use fewer, or make them smaller.", "map.country.lakes")
	for n in _good["country.lakes"]:
		var id := "country.lakes." + str(n)
		var e: Dictionary = _good["country.lakes"][n]
		var line: PackedVector2Array = _d.points_of("country.lakes", e)
		var half: float = _d.width_of("country.lakes", e) * 0.5
		var what: String = "marsh" if e.kind == "marsh" else "lake"
		var pieces := []
		for i in range(1, line.size()):
			pieces.append([line[i - 1], line[i]])
		if pieces.is_empty():
			pieces.append([line[0], line[0]])
		var wet: Variant = null
		var asked := {}             # a road beside many pieces of this lake has one answer for all of them
		for p in pieces:
			for s in _roads.at(Rect2(p[0], Vector2.ZERO).expand(p[1]).grow(half)) if wet == null else []:
				var close := Geometry2D.get_closest_points_between_segments(p[0], p[1], s[0], s[1])
				if asked.has(s) or close[0].distance_to(close[1]) >= half + s[2]:
					continue
				asked[s] = true
				if not _spans.is_empty():
					_carried_work += _spots(s[0], s[1]) * (line.size() + _spans.size())
				if _carried_work > CARRIED_WORK:
					break
				if not is_carried(PackedVector2Array([s[0], s[1]]), line, half):
					wet = [close[1].x, close[1].y]
					break
		if wet != null:
			_say("warning", id, "A road runs into this %s, and no bridge leads over it. Move it off the road, lead the roads around it, or lay a bridge or causeway." % what, "", wet)
		for list in [["towns", "town", TOWN_TO_WATER], ["starts", "starting place", START_TO_WATER], ["plateaus", "plateau", HILL_TO_WATER]]:
			for m in _all_of(list[0]):
				var other: Dictionary = _land[list[0]][m]
				var far := INF
				if list[0] == "plateaus":
					var edge: PackedVector2Array = _d.points_of("country.plateaus", other)
					far = 0.0 if Geometry2D.is_point_in_polygon(line[0], edge) else _come_close(line, _closed(edge)) - half
				else:
					far = _d.distance_to_line(line, _d.middle_of("country." + list[0], other)) - half - (_d.width_of("country.towns", other) * 0.5 if list[0] == "towns" else 0.0)
				if far < list[2]:
					_say("error" if list[0] == "starts" and far < 5.0 else "warning", id, "This %s is %s the %s \"%s\". It needs %d m of room." % [what, "in" if far <= 0.0 else "too close to", list[1], m, list[2]])


# How long it takes to lay fields depends on how large they are and how many corners they have.
func _fields() -> void:
	if not _d.is_drawn(_map, "fields"):
		return
	var work := 0.0
	for e in _good["country.fields"].values():
		var line: PackedVector2Array = _d.points_of("country.fields", e)
		var box := Rect2(line[0], Vector2.ZERO)
		for p in line:
			box = box.expand(p)
		work += (box.size.x + 25.0) * (box.size.y + 25.0) * line.size()
	if work > FIELD_WORK:
		_say("error", "", "The fields are too large together for the corners they have. Use fewer, make them smaller, or draw them with fewer corners.", "map.country.fields")


# A ford needs its river, and a bridge beside it makes no sense of it.
func _fords() -> void:
	if not _d.is_drawn(_map, "fords"):
		return
	var lonely := []
	var found: Array = _d.fords_of(_map, _survey, lonely)
	for n in lonely:
		_say("warning", "country.fords." + str(n), "There is no river here, so there won't be a ford. Move it onto the water.")
	for ford in found:
		var id := "country.fords." + str(ford.id)
		for bridge in _survey.get("bridges", []):
			if bridge is Dictionary and _d.is_point(bridge.get("at")) and _d.fords.share(ford, _d.point(bridge.at)) > 0.0:
				_say("warning", id, "A bridge stands in this ford. Leave some room between them, or the way down to the water ends at the bridge.")
				break
		for other in found:
			if other.id != ford.id and str(other.id) < str(ford.id) and _d.fords.share(other, ford.at) > 0.0:
				_say("note", id, "This ford and \"%s\" are the same stretch of the river. One of them is enough." % other.id)


# Hills give way by themselves to what has to lie flat, so nothing here is an error. What is left of each is worth knowing.
func _hills() -> void:
	if not _d.is_drawn(_map, "hills") or _map.country.hills.is_empty():
		return
	# What is wrong with a layer was told already, and it may be far too much to work with.
	for layer in ["hills", "rivers", "roads", "lakes"]:
		if _d.is_drawn(_map, layer) and _good["country." + layer].size() < _map.country[layer].size():
			return
	var relief = _d.relief_of(_map, _survey)
	if _d.hills_left_out > 0:
		_say("error", "", "The hills and what has to stay flat beside them are too much together, so %d of the hills are left out. Use fewer, or make them smaller." % _d.hills_left_out, "map.country.hills")
		return
	var hills: Dictionary = _good["country.hills"]
	var hollows := []
	if _points_in(hills.values()) > 700:
		return
	for n in hills:
		if hills[n].kind == "hollow":
			hollows.append([_d.points_of("country.hills", hills[n]), _d.width_of("country.hills", hills[n]) * 0.5])
	for n in hills:
		var id := "country.hills." + str(n)
		var e: Dictionary = hills[n]
		var line: PackedVector2Array = _d.points_of("country.hills", e)
		var reach: float = _d.width_of("country.hills", e) * 0.5
		if e.kind == "hollow":
			if not hills.values().any(func(h): return h.kind == "hill" and _come_close(line, _d.points_of("country.hills", h)) < reach + _d.width_of("country.hills", h) * 0.5):
				_say("warning", id, "There is no hill here. A hollow only takes away from hills, because the plain is the lowest ground there is.")
			continue
		if relief == null and _d.relief == null:
			continue
		var flat: float = clampf(_number_or(e.get("top"), 0.0) / 100.0, 0.0, 0.8)
		var most: float = reach * (1.0 - flat) * _d.relief.STEEPEST / 1.5
		if e.height > most + 0.5:
			_say("note", id, "Its sides would be too steep to walk up, so it gets lower or loses its round shape. With this width, %d m of height is good." % maxi(1, floori(most)))
		if hollows.any(func(h): return _come_close(line, h[0]) < h[1] + reach * 0.5):
			continue
		var want: float = minf(e.height, reach * _d.relief.STEEPEST)
		var got := 0.0
		for i in line.size():
			got = maxf(got, relief.at(line[i]) if relief != null else 0.0)
			if i > 0:
				got = maxf(got, relief.at((line[i] + line[i - 1]) * 0.5) if relief != null else 0.0)
		if got < want * 0.6:
			_say("warning", id, "Only %d of %d m are left of this hill, because something beside it has to lie flat (houses, water, a starting place, a trench, the edge of the map), or a road needs a gentle way over it." % [roundi(got), roundi(e.height)])
		for m in _all_of("plateaus"):
			var edge: PackedVector2Array = _d.points_of("country.plateaus", _land.plateaus[m])
			if _come_close(line, _closed(edge)) < reach * 0.8 or Geometry2D.is_point_in_polygon(line[0], edge):
				_say("warning", id, "This hill lies on the plateau \"%s\". The cliff still stands in the way there, so leave some room between them." % m)


static func _points_in(lines: Array) -> int:
	return lines.reduce(func(sum: int, e: Dictionary) -> int: return sum + e.points.size(), 0)


static func _come_close(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best := INF
	for i in range(1, maxi(a.size(), 2)):
		for k in range(1, maxi(b.size(), 2)):
			var two := Geometry2D.get_closest_points_between_segments(a[i - 1], a[mini(i, a.size() - 1)], b[k - 1], b[mini(k, b.size() - 1)])
			best = minf(best, two[0].distance_to(two[1]))
	return best


# Rivers and roads keep off the edge of a plateau. A road may lie on top of one, but nothing leads it over the edge.
func _along_hill(id: String, name: String, outline: PackedVector2Array, ground: Ground, layer: String, what: String, room: float) -> void:
	var worst := {}             # name -> [metres, where]
	for i in outline.size():
		var a := outline[i - 1]
		var b := outline[i]
		for s in ground.at(Rect2(a, Vector2.ZERO).expand(b).grow(room)):
			if str(s[3]) == "":
				continue
			var x = Geometry2D.segment_intersects_segment(a, b, s[0], s[1])
			var close := Geometry2D.get_closest_points_between_segments(a, b, s[0], s[1])
			var far: float = 0.0 if x != null else maxf(0.1, close[0].distance_to(close[1]) - (s[2] if layer == "rivers" else 0.0))
			if far < room and (not worst.has(s[3]) or far < worst[s[3]][0]):
				worst[s[3]] = [far, x if x != null else close[0]]
	for n in worst:
		var at := [worst[n][1].x, worst[n][1].y]
		if worst[n][0] == 0.0:
			_about_land("error", ["country.%s.%s" % [layer, n], id], "The %s \"%s\" runs over the edge of the plateau \"%s\". The cliff would stand in its way." % [what, n, name], at)
		else:
			_about_land("warning", ["country.%s.%s" % [layer, n], id], "The %s \"%s\" is too close to the plateau \"%s\". It needs %d m." % [what, n, name, room], at)
	if layer == "rivers":
		for n in _all_of("rivers"):
			if not worst.has(n) and Geometry2D.is_point_in_polygon(_d.points_of("country.rivers", _land.rivers[n])[0], outline):
				_about_land("error", ["country.rivers." + str(n), id], "The river \"%s\" lies on the plateau \"%s\"." % [n, name])


func _starts() -> void:
	var starts := _all_of("starts")
	if _d.is_drawn(_map, "starts") and starts.size() < int(_d.w.starts[0]):
		_say("error", "", "There are %d starting places. A map needs at least %d." % [starts.size(), _d.w.starts[0]], "map.country.starts")
	var names := starts.keys()
	for i in names.size():
		var id := "country.starts." + str(names[i])
		var at: Vector2 = _d.middle_of("country.starts", starts[names[i]])
		if _half > 0.0 and maxf(absf(at.x), absf(at.y)) > _half - START_TO_EDGE:
			_about_land("warning", [id], "This starting place is too close to the edge of the map. It needs %d m." % START_TO_EDGE)
		for s in _water.at(Rect2(at, Vector2.ZERO).grow(START_TO_WATER)):
			var far: float = Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) - s[2]
			if far < START_TO_WATER:
				_about_land("error" if far < 5.0 else "warning", [id, "country.rivers." + str(s[3])], "The starting place \"%s\" is %s the river \"%s\". It needs %d m." % [
					names[i], "in" if far < 0.0 else "too close to", s[3], START_TO_WATER], [at.x, at.y])
				break
		for n in _all_of("plateaus"):
			var far: float = _d.distance_to("country.plateaus", _land.plateaus[n], at)
			if far > 0.0 and far < START_TO_HILL:
				_about_land("warning", [id, "country.plateaus." + str(n)], "The starting place \"%s\" is too close to the plateau \"%s\". It needs %d m." % [names[i], n, START_TO_HILL], [at.x, at.y])
			elif far == 0.0:
				_about_land("error", [id, "country.plateaus." + str(n)], "The starting place \"%s\" is on the plateau \"%s\". It has to be on low ground." % [names[i], n], [at.x, at.y])
		for k in range(i + 1, names.size()):
			var far: float = at.distance_to(_d.middle_of("country.starts", starts[names[k]]))
			if far < STARTS_APART:
				_about_land("warning", [id], "\"%s\" and \"%s\" are only %d m apart, so the fight begins at once." % [names[i], names[k], far])


## Roads: do their ends lead anywhere, and can one drive from every town and start to every other? What was already so before the
## maker drew anything is the map's own, and nobody hears of it.
func _road_net() -> void:
	var roads := _all_of("roads")
	var towns := _all_of("towns")
	var starts := _all_of("starts")
	if towns.is_empty() and starts.is_empty() and roads.is_empty() or not _survey.has("country") and not (_d.is_drawn(_map, "roads") and _d.is_drawn(_map, "towns")):
		return                  # some of it comes from the code, and nobody knows how it looks
	var net := _net(roads, towns, starts, _roads)
	var before := {"dead": [], "cut": []}
	# A survey of a map with drawn roads has those, too. So what the code alone made counts, where the editor still knows it.
	var is_own := is_same(_survey.get("own"), true) and not _by_code.has("roads")
	if _survey.has("country") and not is_own and not (net.dead.is_empty() and net.cut.is_empty()):
		var old: Dictionary = _d.land({}, {"country": _survey.country.merged(_by_code, true)} if _survey.country is Dictionary else _survey)
		var ground := Ground.new()
		for n in old.roads:
			ground.add_line(_d.points_of("country.roads", old.roads[n]), _d.width_of("country.roads", old.roads[n]), n)
		before = _net(old.roads, old.towns, old.starts, ground)
	var is_new := func(p: Vector2, some: Array) -> bool: return not some.any(func(x: Array) -> bool: return x[1].distance_to(p) < 0.5)
	for x in net.dead:
		# A street of the maker's may end at its last house.
		var at_house: bool = _houses.at(Rect2(x[1], Vector2.ZERO).grow(TO_LAST_HOUSE)).any(func(h): return h[1] != "")
		if not at_house and is_new.call(x[1], before.dead):
			_about_land("warning", [x[0]], "One end of this road leads nowhere.", [x[1].x, x[1].y])
	for n in _all_of("rivers"):
		for road in roads:
			_bridges("country.roads." + str(road), _d.points_of("country.roads", roads[road]), n)
	for x in net.cut:
		if is_new.call(x[1], before.cut):
			_about_land("warning", [x[0], "country.roads.x"], "No road leads from the %s \"%s\" to the others." % [x[2], _d.split(x[0])[1]], [x[1].x, x[1].y])


# "dead": the ends of roads that lead nowhere, [id, where]. "cut": places that no road joins to most of the others, [id, where, what
# people call it]. `ground` holds the same roads.
func _net(roads: Dictionary, towns: Dictionary, starts: Dictionary, ground: Ground) -> Dictionary:
	var names := roads.keys()
	var places := []            # [id, middle, radius, what people call it]
	for n in towns:
		places.append(["country.towns." + str(n), _d.middle_of("country.towns", towns[n]), _d.width_of("country.towns", towns[n]) * 0.5 + TO_VILLAGE_STREET, "town"])
	for n in starts:
		places.append(["country.starts." + str(n), _d.middle_of("country.starts", starts[n]), 60.0, "starting place"])
	var lines := names.map(func(n): return _d.points_of("country.roads", roads[n]))
	var boxes := lines.map(func(l): return _d._around(l).grow(JOINS))
	var number := {}
	for i in names.size():
		number[names[i]] = i
	var up := range(names.size() + places.size())      # who belongs together
	var root := func(i: int) -> int:
		while up[i] != i:
			i = up[i]
		return i
	var out := {"dead": [], "cut": []}
	var ends := {}              # ends of roads that lead somewhere
	for i in names.size():
		var line: PackedVector2Array = lines[i]
		for e in [0, 1]:
			for s in ground.at(Rect2(line[-e], Vector2.ZERO).grow(JOINS)):
				if number.has(s[3]) and number[s[3]] != i and Geometry2D.get_closest_point_to_segment(line[-e], s[0], s[1]).distance_to(line[-e]) <= JOINS:
					ends[[i, e]] = true
					up[root.call(i)] = root.call(number[s[3]])
		for q in range(1, line.size()):
			for s in ground.at(Rect2(line[q - 1], Vector2.ZERO).expand(line[q])):
				if number.has(s[3]) and number[s[3]] > i and Geometry2D.segment_intersects_segment(line[q - 1], line[q], s[0], s[1]) != null:
					up[root.call(i)] = root.call(number[s[3]])
		for p in places.size():
			if boxes[i].grow(places[p][2]).has_point(places[p][1]) and _d.distance_to_line(line, places[p][1]) <= places[p][2]:
				up[root.call(i)] = root.call(names.size() + p)
				for e in [0, 1]:
					if line[-e].distance_to(places[p][1]) <= places[p][2]:
						ends[[i, e]] = true
		for e in [0, 1]:
			if not ends.has([i, e]) and not (_half > 0.0 and _outside(line[-e])):
				out.dead.append(["country.roads." + str(names[i]), line[-e]])
	if places.size() < 2:
		return out
	var groups := {}
	for p in places.size():
		var r: int = root.call(names.size() + p)
		groups[r] = groups.get(r, []) + [p]
	if groups.size() < 2:
		return out
	var largest: Array = groups.values().reduce(func(a, b): return a if a.size() >= b.size() else b)
	for g in groups.values():
		if g != largest:
			out.cut.append_array(g.map(func(p: int) -> Array: return [places[p][0], places[p][1], places[p][3]]))
	return out


func _bridges(id: String, road: PackedVector2Array, n) -> void:
	var river: PackedVector2Array = _d.points_of("country.rivers", _land.rivers[n])
	var both := [id, "country.rivers." + str(n)]
	var last := Vector2.INF
	var over := _crossings(road, river)
	if over.size() > MOST_BRIDGES:
		_about_land("error", both, "This road crosses the river \"%s\" %d times." % [str(n), over.size()], over[0])
		return
	for x in over:
		if x.distance_to(last) > 1.0:
			var at := [x.x, x.y]
			if last != Vector2.INF and x.distance_to(last) < 40.0:
				_about_land("warning", both, "This road crosses the river \"%s\" twice in a short distance." % str(n), at)
			if _half > 0.0 and maxf(absf(x.x), absf(x.y)) > _half - 80.0 and not _outside(x):
				_about_land("warning", both, "This bridge is too close to the edge of the map.", at)
			for m in _all_of("rivers"):
				if m != n:
					var other: PackedVector2Array = _d.points_of("country.rivers", _land.rivers[m])
					for fork in [river[0], river[-1], other[0], other[-1]]:
						if fork.distance_to(x) < BRIDGE_TO_FORK and _d.distance_to_line(other, fork) < 30.0 and _d.distance_to_line(river, fork) < 30.0:
							_about_land("error", both, "This road crosses the river \"%s\" where it meets another. Keep %d m away from there." % [str(n), BRIDGE_TO_FORK], at)
							break
			last = x


func _same_map() -> void:
	# What was drawn is in the survey, too. So only a map without drawn land can be compared.
	if _map.get("land") is String and _map.land != "" and _survey.has("country") and not _map.get("country") is Dictionary and _map.land != _d.fingerprint(_survey):
		_say("warning", "", "This map looks different from when the scenario was made%s. Look over everything that was placed." % (
			", with version %s of the game" % _map.game.left(20) if _map.get("game") is String else ""), "map.land")


# --- Geometry

static func _touches(piece: Array, r: Rect2) -> bool:
	var wide := r.grow(piece[2])
	if wide.has_point(piece[0]) or wide.has_point(piece[1]):
		return true
	var c := [wide.position, Vector2(wide.end.x, wide.position.y), wide.end, Vector2(wide.position.x, wide.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(piece[0], piece[1], c[i - 1], c[i]) != null:
			return true
	return false


static func _middle_in(piece: Array, r: Rect2) -> Vector2:
	return Geometry2D.get_closest_point_to_segment(r.get_center(), piece[0], piece[1])


static func _crossings(a: PackedVector2Array, b: PackedVector2Array) -> Array:
	var out := []
	var boxes := []
	for k in range(1, b.size()):
		boxes.append(Rect2(b[k - 1], Vector2.ZERO).expand(b[k]).grow(0.01))
	for i in range(1, a.size()):
		var box := Rect2(a[i - 1], Vector2.ZERO).expand(a[i]).grow(0.01)
		for k in boxes.size():
			if box.intersects(boxes[k]):
				var x = Geometry2D.segment_intersects_segment(a[i - 1], a[i], b[k], b[k + 1])
				if x != null:
					out.append(x)
	return out


static func _closed(outline: PackedVector2Array) -> PackedVector2Array:
	var out := outline.duplicate()
	out.append(outline[0])
	return out


static func _outlines_cross(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	return not _crossings(_closed(a), _closed(b)).is_empty()


# Most corners count, because a single one on the edge, or in line with a corner of the other, can be told wrongly.
static func _lies_in(inner: PackedVector2Array, outer: PackedVector2Array) -> bool:
	var inside := 0
	for p in inner:
		inside += int(Geometry2D.is_point_in_polygon(p, outer))
	return inside * 2 > inner.size()


# How many square metres two outlines have in common.
static func _shared(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var sum := 0.0
	for part in Geometry2D.intersect_polygons(a, b):
		sum += absf(_area(part))
	return sum


static func _crosses_itself(points: PackedVector2Array, closed := true) -> bool:
	var line := _closed(points) if closed else points
	var n := line.size() - 1
	for i in n:
		var box := Rect2(line[i], Vector2.ZERO).expand(line[i + 1]).grow(0.01)
		for k in range(i + 2, n):
			if closed and i == 0 and k == n - 1:
				continue        # the last piece ends where the first begins
			if box.intersects(Rect2(line[k], Vector2.ZERO).expand(line[k + 1]).grow(0.01)) and Geometry2D.segment_intersects_segment(line[i], line[i + 1], line[k], line[k + 1]) != null:
				return true
	return false


## From the corners of one outline to the edge of the other, in metres.
func _nearest(corners: PackedVector2Array, outline: PackedVector2Array) -> float:
	var out := INF
	for p in corners:
		out = minf(out, _d.distance_to_line(outline, p, true))
	return out


static func _area(points: PackedVector2Array) -> float:
	var sum := 0.0
	for i in points.size():
		sum += points[i - 1].cross(points[i])
	return sum * 0.5


func _outside(p: Vector2) -> bool:
	return maxf(absf(p.x), absf(p.y)) >= _half


# --- Small things

func _limit(what: String) -> int:
	return int(_d.limits.get(what, 100))


func _say(level: String, id: String, text: String, where := "", at = null, near := "") -> void:
	_wrong += int(level == "error")
	if _found.size() >= MOST_FOUND and (level != "error" or _wrong > 1):       # remarks can't push out the first mistake
		return
	var f := {"level": level, "text": text, "where": where if where != "" else _root + id}
	if id != "":
		f["id"] = id
		if at == null:
			var e = _d.entry_in({"map": _map}, id)
			if e != null and not _d.points_of(_d.split(id)[0], e).is_empty():
				at = _d.middle_of(_d.split(id)[0], e)
	if at != null:
		f["at"] = _d.to_data(at if at is Vector2 else _d.point(at))
	if near != "":
		f["near"] = near
	_found.append(f)


func _sorted() -> Array:
	var out := []
	for level in ORDER:
		out.append_array(_found.filter(func(f): return f.level == level))
	return out


static func _or(names: Array) -> String:
	return " or ".join(names.map(func(n): return "\"%s\"" % str(n).left(40)))


static func _near(value: String, among: Array) -> String:
	var best := 0.6
	var near := ""
	for a in among:
		var s := value.left(60).similarity(str(a))
		if s > best and s < 1.0:
			best = s
			near = str(a)
	return near


static func _set_of(list: Array) -> Dictionary:
	var out := {}
	for x in list:
		out[x] = {}
	return out


static func _number(value) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _number_or(value, otherwise: float) -> float:
	return float(value) if _number(value) else otherwise


static func _same(a, b) -> bool:
	return typeof(a) == typeof(b) and a == b
