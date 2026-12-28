extends RefCounted
## Puts a mission on a map for which it wasn't made: a half-finished one from `starters`, an example, or one whose maker
## chose another map. Everything is turned and moved together, so that distances stay as they were. Then each spot looks for
## good ground close by.
##
## It knows only the plan of the map (a survey, docs/map.md), no window and no game, and it changes nothing: it gives the
## entries as they should be. The same mission on the same map always ends up in the same place.

const CELL := 20.0                # metres between two points of the fields
const EDGE := 25.0                # so far from the edge of the map at least
const ROOM := 40.0                # and so much farther if it can be, because a squad needs room around its spot
const TURNS := 16
const MOST_ANCHORS := 30
const MOST_TRIED := 6             # so many good places are looked at closely
const LAYERS := ["places", "groups", "works", "buildings", "props", "craters"]
const DETOUR := 1.7               # a way by road may be so much longer than the straight one
const NUDGE := 90.0
const FAR := 9999.0

var map_data: RefCounted
## What places want, from `lands.json`: [{"middle": "village", "places": {"village": "town", ...}}]
var lands := []

var _half := 0.0
var _wide := 0                    # cells in a row
var _road := PackedFloat32Array()        # metres to the nearest road, for each cell
var _river := PackedFloat32Array()
var _cover := PackedFloat32Array()
var _woods := []
var _towns := []                  # [{"at": Vector2, "radius": float}]
var _hills := []
var _houses := []                 # Rect2
var _by_cell := {}                # cell -> houses that touch it
var _rivers := []                 # [points, width]
var _lakes := []                  # marshes, too: vehicles stay out of them
var _bridges := []                # and fords
var _lines := []                  # roads and streets as points close together
var _net: AStar2D


## {"entries": {id: entry}, "missed": [ids]}. `missed` are the spots for which no good ground was found.
## Empty if there is nothing to put anywhere, or nobody knows the map.
func fit(scenario: Dictionary, survey: Dictionary) -> Dictionary:
	_half = map_data.half_of(_table(scenario.get("map")), survey)
	var all := _things(scenario)
	if _half <= 0.0 or all.is_empty() or survey.is_empty():
		return {}
	_read(_table(scenario.get("map")), survey)
	_find_sides(scenario, survey)
	var land := _land_for(scenario)
	var middle := _middle(scenario, land)
	var spots := _spots(all, land)
	var step := 90.0 if all.any(func(t: Array) -> bool: return t[1] == "buildings") else 360.0 / TURNS
	var best := []            # [cost, anchor, turned, mirrored], the best first
	for anchor in _anchors(str(_table(land.get("places")).get(land.get("middle", ""), "open"))):
		for mirrored in [false, true]:
			for i in roundi(360.0 / step):
				var limit: float = best[-1][0] if best.size() >= MOST_TRIED else INF
				var cost := _cost(spots, middle, anchor, deg_to_rad(i * step), mirrored, limit)
				if cost < limit:
					best.append([cost, anchor, i * step, mirrored])
					best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
					best.resize(mini(best.size(), MOST_TRIED))
	var out := {}
	for one in best:
		var made := _put(all, land, middle, one)
		if out.is_empty() or made.missed.size() < out.missed.size():
			out = made
		if out.missed.is_empty():
			break
	return out


# --- What the mission has ------------------------------------------------------------------------

# [[id, layer, entry]]: everything with a spot of its own.
func _things(scenario: Dictionary) -> Array:
	var out := []
	for layer in LAYERS:
		var there: Dictionary = map_data.layer_in(scenario, layer)
		for n in there:
			if there[n] is Dictionary and not map_data.points_of(layer, there[n]).is_empty():
				out.append(["%s.%s" % [layer, n], layer, there[n]])
	return out


func _land_for(scenario: Dictionary) -> Dictionary:
	var places := _table(scenario.get("places"))
	for land in lands:
		if land is Dictionary and _table(land.get("places")).has(land.get("middle")) and land.places.keys().all(func(n: Variant) -> bool: return places.get(n) is Dictionary):
			return land
	return {}


func _middle(scenario: Dictionary, land: Dictionary) -> Vector2:
	if not land.is_empty():
		return map_data.middle_of("places", scenario.places[land.middle])
	var sum := Vector2.ZERO
	var all := _things(scenario)
	for thing in all:
		sum += map_data.middle_of(thing[1], thing[2])
	return sum / all.size()


# Which way one side stands from the other, in the mission and by the starting places of the map. ZERO if nobody can tell.
func _find_sides(scenario: Dictionary, survey: Dictionary) -> void:
	_own_way = Vector2.ZERO
	_base_way = Vector2.ZERO
	var bases := {}
	var starts := _table(_table(map_data.land(_table(scenario.get("map")), survey)).get("starts"))
	for n in starts:
		var start := _table(starts[n])
		if start.get("side") is String and map_data.is_point(start.get("at")):
			bases[start.side] = map_data.point(start.at)
	var men := {}                 # side -> [sum of the points, how many]
	var groups: Dictionary = map_data.layer_in(scenario, "groups")
	var places := _table(scenario.get("places"))
	for n in groups:
		var group := _table(groups[n])
		var at: Variant = group.get("at")
		if at is String:
			at = _table(places.get(at)).get("at")
		if group.get("side") is String and bases.has(group.side) and map_data.is_point(at):
			var sum: Array = men.get(group.side, [Vector2.ZERO, 0])
			men[group.side] = [sum[0] + map_data.point(at), sum[1] + 1]
	if men.size() == 2:
		var both := men.keys()
		both.sort()
		_own_way = (men[both[0]][0] / men[both[0]][1] - men[both[1]][0] / men[both[1]][1]).normalized()
		_base_way = (bases[both[0]] - bases[both[1]]).normalized()

const WRONG_WAY := 100.0           # as bad as a spot 200 m from the town it wants
var _own_way := Vector2.ZERO
var _base_way := Vector2.ZERO


# [[point, what it wants]], for the first rough look. Of a path its ends and its middle count.
func _spots(all: Array, land: Dictionary) -> Array:
	var out := []
	for thing in all:
		var line: PackedVector2Array = map_data.points_of(thing[1], thing[2])
		var wants := _wants(thing[0], land)
		for i in [0, line.size() / 2, line.size() - 1] if line.size() > 2 else range(line.size()):
			out.append([line[i], wants])
		if out.size() > 60:
			break
	return out


static func _wants(id: String, land: Dictionary) -> String:
	return str(_table(land.get("places")).get(id.trim_prefix("places."), "open")) if id.begins_with("places.") else "open"


# --- What the map has ----------------------------------------------------------------------------

func _read(map: Dictionary, survey: Dictionary) -> void:
	# What the maker has drawn counts, also before the map was built with it.
	var land: Dictionary = map_data.land(map, survey)
	_wide = int(_half * 2.0 / CELL) + 1
	_towns = []
	for town in _table(land.get("towns")).values():
		if town is Dictionary and map_data.is_point(town.get("at")):
			_towns.append({"at": map_data.point(town.at), "radius": map_data.width_of("country.towns", town) * 0.5})
	_woods = _outlines(land, "woods")
	_hills = _outlines(land, "plateaus")
	_rivers = []
	for river in _table(land.get("rivers")).values():
		if river is Dictionary:
			_rivers.append([map_data.points_of("country.rivers", river), map_data.width_of("country.rivers", river)])
	_bridges = _list(survey.get("bridges")).filter(func(b: Variant) -> bool: return b is Dictionary and map_data.is_point(b.get("at"))).map(func(b: Dictionary) -> Vector2: return map_data.point(b.at))
	_bridges.append_array(map_data.fords_of(map, survey).map(func(ford: Dictionary) -> Vector2: return ford.at))
	_lakes = []
	for lake in _table(land.get("lakes")).values():
		var line: PackedVector2Array = map_data.points_of("country.lakes", _table(lake))
		if not line.is_empty():
			var half: float = map_data.width_of("country.lakes", lake) * 0.5
			var box := Rect2(line[0], Vector2.ZERO)
			for p in line:
				box = box.expand(p)
			_lakes.append([line, half, box.grow(half + 8.0)])
	_houses = []
	_by_cell = {}
	for house in _list(survey.get("houses")):
		var box: Rect2 = map_data.footprint(_table(house))
		if box.has_area():
			_houses.append(box)
			for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				for y in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
					_by_cell.get_or_add(Vector2i(x, y), []).append(box)
	_lines = []
	for road in _table(land.get("roads")).values() + _list(survey.get("streets")):
		var line := _close_together(map_data.points_of("country.roads", _table(road)))
		if line.size() > 1:
			_lines.append(line)
	_net = null
	_road = _field(_lines)
	_river = _field(_rivers.map(func(r: Array) -> PackedVector2Array: return _close_together(r[0])))
	var cover := _woods.map(func(line: PackedVector2Array) -> PackedVector2Array: return _close_together(line))
	cover.append(PackedVector2Array(_houses.map(func(box: Rect2) -> Vector2: return box.get_center())))
	_cover = _field(cover)


func _outlines(land: Dictionary, layer: String) -> Array:
	return _table(land.get(layer)).values().map(func(e: Variant) -> PackedVector2Array: return map_data.points_of("country." + layer, _table(e))).filter(
		func(line: PackedVector2Array) -> bool: return line.size() > 2)


# At most a cell apart, and only what lies on the map.
func _close_together(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var from := line[maxi(i - 1, 0)]
		var parts := clampi(ceili(from.distance_to(line[i]) / CELL), 1, 200)
		for k in range(1, parts + 1):
			var p := from.lerp(line[i], float(k) / parts)
			if _is_inside(p, 0.0):
				out.append(p)
	return out


# The distance to the nearest of these points, for every cell of the map. Two walks over all cells are close enough.
func _field(lines: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_wide * _wide)
	out.fill(FAR)
	for line in lines:
		for p in line:
			out[_cell(p)] = 0.0
	var slant := CELL * sqrt(2.0)
	for way in [1, -1]:
		for k in _wide * _wide:
			var i: int = k if way == 1 else _wide * _wide - 1 - k
			var x := i % _wide
			var y := i / _wide
			var best := out[i]
			var beside: int = x - way
			var above: int = y - way
			if beside >= 0 and beside < _wide:
				best = minf(best, out[i - way] + CELL)
			if above >= 0 and above < _wide:
				best = minf(best, out[i - way * _wide] + CELL)
				if beside >= 0 and beside < _wide:
					best = minf(best, out[i - way * _wide - way] + slant)
				if x + way >= 0 and x + way < _wide:
					best = minf(best, out[i - way * _wide + way] + slant)
			out[i] = best
	return out


func _cell(p: Vector2) -> int:
	return clampi(roundi((p.y + _half) / CELL), 0, _wide - 1) * _wide + clampi(roundi((p.x + _half) / CELL), 0, _wide - 1)


# Where the middle of the mission could go.
func _anchors(wants: String) -> Array:
	var out := []
	match wants:
		"town":
			out = _towns.map(func(t: Dictionary) -> Vector2: return t.at)
		"crossing":
			out = _crossings()
		"road":
			for line in _lines:
				for i in range(0, line.size(), 4):
					out.append(line[i])
		"cover":
			for line in _woods:
				out.append(line[0])
				out.append(line[line.size() / 2])
			for town in _towns:
				out.append(town.at + Vector2(town.radius, 0))
	out = out.filter(_is_inside.bind(EDGE + 60.0))
	if out.is_empty():
		for x in [-0.4, -0.2, 0.0, 0.2, 0.4]:
			for y in [-0.4, -0.2, 0.0, 0.2, 0.4]:
				out.append(Vector2(x, y) * _half)
	# What lies in the middle of the map has the most room around it.
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
	if out.size() > MOST_ANCHORS:
		var all := out
		out = range(MOST_ANCHORS).map(func(i: int) -> Vector2: return all[i * all.size() / MOST_ANCHORS])
	return out


# Where three or more ways lead out.
func _crossings() -> Array:
	_make_net()
	var out := []
	for id in _net.get_point_ids():
		var ways := []
		for other in _net.get_point_connections(id):
			var way := _net.get_point_position(id).direction_to(_net.get_point_position(other))
			if way != Vector2.ZERO and ways.all(func(w: Vector2) -> bool: return w.dot(way) < 0.7):
				ways.append(way)
		var p := _net.get_point_position(id)
		if ways.size() >= 3 and out.all(func(q: Vector2) -> bool: return q.distance_squared_to(p) > 3600.0):
			out.append(p)
	return out


# --- How good a place is -------------------------------------------------------------------------

static func _moved(p: Vector2, middle: Vector2, anchor: Vector2, turned: float, mirrored: bool) -> Vector2:
	return (Vector2(-p.x, p.y) if mirrored else p).rotated(turned) + anchor - (Vector2(-middle.x, middle.y) if mirrored else middle).rotated(turned)


# Less is better. Stops as soon as it is worse than `limit`.
func _cost(spots: Array, middle: Vector2, anchor: Vector2, turned: float, mirrored: bool, limit: float) -> float:
	var out := 0.0
	# Whoever begins in the west should have the west behind them.
	if _own_way != Vector2.ZERO and _base_way != Vector2.ZERO:
		out += WRONG_WAY * (1.0 - (Vector2(-_own_way.x, _own_way.y) if mirrored else _own_way).rotated(turned).dot(_base_way)) * 0.5
	for spot in spots:
		var p := _moved(spot[0], middle, anchor, turned, mirrored)
		var over := maxf(absf(p.x), absf(p.y)) - (_half - EDGE)
		if over > 0.0:
			out += 500.0 + over * 5.0
		else:
			out += maxf(over + ROOM, 0.0) * 1.5
			var i := _cell(p)
			if _river[i] < 40.0:
				out += 60.0
			if _is_in_lake(p):
				out += 80.0
			if not _hills.is_empty() and _is_in(_hills, p):
				out += 50.0
			match spot[1]:
				"town":
					out += _to_town(p) * 0.5
				"road", "crossing":
					out += minf(_road[i], 300.0) * 0.5
				"cover":
					out += minf(_cover[i], 300.0) * 0.3
				_:
					out += 25.0 if _to_town(p) <= 0.0 else 0.0
			# Nobody should have to look for a bridge first.
			if out < limit and p.distance_squared_to(anchor) > 400.0 and _is_across(anchor, p):
				out += 45.0
		if out >= limit:
			return INF
	return out


func _to_town(p: Vector2) -> float:
	var best := 400.0
	for town in _towns:
		best = minf(best, p.distance_to(town.at) - town.radius)
	return maxf(best, 0.0)


func _is_across(a: Vector2, b: Vector2) -> bool:
	for river in _rivers:
		var line: PackedVector2Array = river[0]
		for i in line.size() - 1:
			var hit = Geometry2D.segment_intersects_segment(a, b, line[i], line[i + 1])
			if hit != null and _bridges.all(func(at: Vector2) -> bool: return at.distance_to(hit) > 80.0):
				return true
	return false


# --- Putting it there ----------------------------------------------------------------------------

func _put(all: Array, land: Dictionary, middle: Vector2, how: Array) -> Dictionary:
	var out := {"entries": {}, "missed": []}
	var turned: float = how[2]
	var mirrored: bool = how[3]
	var zero: Vector2 = _moved(Vector2.ZERO, middle, how[1], deg_to_rad(turned), mirrored)
	# Ways by road come first, because what lies on them has to follow.
	var ways := []
	for thing in all:
		var e: Dictionary = map_data.placed(thing[1], thing[2], zero, turned, mirrored)
		var line: PackedVector2Array = map_data.points_of(thing[1], e)
		var wants := _wants(thing[0], land)
		if thing[1] == "places" and e.has("path"):
			if wants == "road" and line.size() > 1:
				var way := _by_road(line[0], line[-1])
				if way.size() > 1:
					ways.append(way)
					line = way
				else:
					out.missed.append(thing[0])
					line = _free_line(line)
			else:
				line = _free_line(line)
			e["path"] = Array(line).map(func(p: Vector2) -> Array: return map_data.to_data(p))
		out.entries[thing[0]] = e
	for thing in all:
		var e: Dictionary = out.entries[thing[0]]
		if e.get("at") is Array and thing[1] in ["places", "groups"]:
			var from: Vector2 = map_data.point(e.at)
			var to := _good_ground(from, _wants(thing[0], land), ways)
			if not to.is_finite():
				out.missed.append(thing[0])
				to = from.clamp(Vector2.ONE * (EDGE - _half), Vector2.ONE * (_half - EDGE))
			e["at"] = map_data.to_data(to)
		elif thing[1] in ["works", "buildings", "props", "craters"] and not Array(map_data.points_of(thing[1], e)).all(_is_inside.bind(0.0)):
			out.missed.append(thing[0])
		out.entries[thing[0]] = map_data.rounded(e)
	return out


func _free_line(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		var to := _good_ground(p, "open", [])
		out.append(to if to.is_finite() else p)
	return out


# The nearest good spot in rings around `p`, or INF.
func _good_ground(p: Vector2, wants: String, ways: Array) -> Vector2:
	if wants in ["road", "crossing"]:
		var best := Vector2.INF
		for line in ways if not ways.is_empty() else _lines:
			for q in line.size() - 1:
				var at := Geometry2D.get_closest_point_to_segment(p, line[q], line[q + 1])
				if at.distance_squared_to(p) < best.distance_squared_to(p) and _is_inside(at, EDGE):
					best = at
		return best if best.distance_to(p) < NUDGE * 2.0 else Vector2.INF
	for strict in [true, false]:
		for far in range(0, int(NUDGE) + 1, 10):
			for i in maxi(far / 5, 1):
				var at := p + Vector2.from_angle(TAU * i / maxi(far / 5, 1)) * far
				if _is_free(at) and (not strict or wants != "cover" or _cover[_cell(at)] <= CELL * 1.5):
					return at
	return Vector2.INF


func _is_free(p: Vector2) -> bool:
	if not _is_inside(p, EDGE):
		return false
	for box in _by_cell.get(Vector2i((p / CELL).floor()), []):
		if box.grow(2.0).has_point(p):
			return false
	if _river[_cell(p)] < 80.0:
		for river in _rivers:
			if map_data.distance_to_line(river[0], p) < river[1] * 0.5 + 8.0:
				return false
	return not _is_in_lake(p)


# In one, or on its shore.
func _is_in_lake(p: Vector2) -> bool:
	for lake in _lakes:
		if lake[2].has_point(p) and (lake[0][0].distance_to(p) if lake[0].size() == 1 else map_data.distance_to_line(lake[0], p)) < lake[1] + 8.0:
			return true
	return false


static func _is_in(outlines: Array, p: Vector2) -> bool:
	return outlines.any(func(line: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, line))


func _is_inside(p: Vector2, room: float) -> bool:
	return absf(p.x) <= _half - room and absf(p.y) <= _half - room


# --- Roads ---------------------------------------------------------------------------------------

func _make_net() -> void:
	if _net != null:
		return
	_net = AStar2D.new()
	var near := {}
	for line in _lines:
		var before := -1
		for i in line.size():
			var id := _net.get_point_count()
			_net.add_point(id, line[i])
			if before >= 0 and line[i].distance_to(line[i - 1]) < CELL * 2.0:
				_net.connect_points(before, id)
			before = id
			# Ways that meet: their points are close to each other, at an end a little less so.
			var reach := 30.0 if i == 0 or i == line.size() - 1 else CELL * 0.75
			var cell := Vector2i((line[i] / 30.0).floor())
			for x in 3:
				for y in 3:
					for other in near.get(cell + Vector2i(x - 1, y - 1), []):
						if other != id and _net.get_point_position(other).distance_to(line[i]) <= reach:
							_net.connect_points(other, id)
			near.get_or_add(cell, []).append(id)


# From the road near `a` to the road near `b`. Empty if there is none, or only a long way round.
func _by_road(a: Vector2, b: Vector2) -> PackedVector2Array:
	_make_net()
	if _net.get_point_count() == 0:
		return PackedVector2Array()
	var from := _net.get_closest_point(a)
	var to := _net.get_closest_point(b)
	if _net.get_point_position(from).distance_to(a) > NUDGE * 2.0 or _net.get_point_position(to).distance_to(b) > NUDGE * 2.0:
		return PackedVector2Array()
	var way := _net.get_point_path(from, to)
	var long := 0.0
	for i in way.size() - 1:
		long += way[i].distance_to(way[i + 1])
	if way.size() < 2 or long > a.distance_to(b) * DETOUR or long < a.distance_to(b) * 0.6 or not Array(way).all(_is_inside.bind(EDGE)):
		return PackedVector2Array()
	return _simple(way, 3.0)


# Without the points that a straight line leaves out by less than `room`.
static func _simple(line: PackedVector2Array, room: float) -> PackedVector2Array:
	var keep := {0: true, line.size() - 1: true}
	var open := [[0, line.size() - 1]]
	while not open.is_empty():
		var part: Array = open.pop_back()
		var worst := room
		var at := -1
		for i in range(part[0] + 1, part[1]):
			var off := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i], line[part[0]], line[part[1]]))
			if off > worst:
				worst = off
				at = i
		if at >= 0:
			keep[at] = true
			open.append([part[0], at])
			open.append([at, part[1]])
	var out := PackedVector2Array()
	for i in line.size():
		if keep.has(i):
			out.append(line[i])
	return out


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _list(value: Variant) -> Array:
	return value if value is Array else []
