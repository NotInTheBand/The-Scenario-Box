extends RefCounted
## Plans many buildings at once: a street of them along a line, or as many as fit into an area. It only says what could stand
## there, as entries for `map.buildings` or `map.props`, and changes nothing. What is in the way it asks the checker of the map, so nothing it
## plans gets a complaint. It knows no window and no game, and the same wish always gives the same houses.

const LANE := 4.0                    # from the middle of the way to the houses, where there is no road
const ROAD := 7.0                    # how wide a drawn road is, as in words.json
const BEFORE := 1.6                  # between a road and the houses
const STEP := 1.5                    # metres further along the line when something is in the way
const MOST_TRIES := 6000             # so many spots are looked at, and then it is enough
const GAPS := {"tight": 1.6, "usual": 5.0, "wide": 14.0}
## How often each kind comes when they are mixed, and how large it is: [front from, to, depth from, to].
const MIX := [["house", 5, [7.0, 9.5, 6.5, 8.5]], ["house", 4, [10.0, 13.0, 8.5, 10.0]], ["farm", 2, [9.0, 11.0, 8.5, 10.0]], ["barn", 1, [11.0, 13.0, 7.0, 8.0]]]

var map_data: RefCounted
var check: RefCounted                # map_check.gd, which has looked at this scenario just now

var _placed: RefCounted
var _tries := 0


## Houses along a line. `how`: "kind", "mixed" (bool), "sides" ("both", "left", "right"), "gap" (a key of GAPS), "seed", "most",
## and "road" (bool) if new roads come along with them, those that `ways` gives. "yard" is the kind of yard for each, "yards" how many can have one.
func along(line: PackedVector2Array, how: Dictionary) -> Array:
	_begin()
	return _along(line, how, _dice(how), Rect2(), int(how.get("most", 200)))


## Houses in an area, in rows with lanes between them.
func inside(area: Rect2, how: Dictionary) -> Array:
	_begin()
	var dice := _dice(how)
	var out := []
	var lanes := _lanes(area, how)
	if how.get("road") == true and lanes.size() > 1:
		var across := Rect2(lanes[0][0], Vector2.ZERO).expand(lanes[-1][0]).grow(ROAD * 0.5 + check.TO_ROAD)
		_placed.add(across, across)
	for line in lanes:
		var left := int(how.get("most", 200)) - out.size()
		if left <= 0:
			break
		var yards := int(how.get("yards", map_data.limits.get("yards", 0))) - out.filter(func(e: Dictionary) -> bool: return e.has("yard")).size()
		out.append_array(_along(line, how.merged({"sides": "both", "yards": yards}, true), dice, area, left))
	return out


## The middle of each lane in an area.
func _lanes(area: Rect2, how: Dictionary) -> Array:
	var long := area.size.x >= area.size.y
	var half: float = (LANE if how.get("road") != true else ROAD * 0.5 + check.TO_ROAD + BEFORE) + _depth(how) + _yard(how)[1]
	var apart: float = half * 2.0 + maxf(3.0, GAPS.get(how.get("gap"), GAPS.usual)) + _yard(how)[2] * 2.0
	var room := area.size.y if long else area.size.x
	var count := maxi(1, int(floorf((room + apart - half * 2.0) / apart)))
	var out := []
	for i in count:
		var at: float = (area.position.y if long else area.position.x) + room * 0.5 + (i - (count - 1) * 0.5) * apart
		out.append(PackedVector2Array([Vector2(area.position.x, at), Vector2(area.end.x, at)]) if long \
			else PackedVector2Array([Vector2(at, area.position.y), Vector2(at, area.end.y)]))
	return out


## The roads that belong to these houses, as lines: along the street, or down each lane with one that joins them. None where a
## road runs already.
func ways(line: PackedVector2Array) -> Array:
	for i in range(1, line.size()):
		if [0.2, 0.5, 0.8].any(func(part: float) -> bool: return check.road_at(line[i - 1].lerp(line[i], part), 3.0) == 0.0):
			return [line]
	return []


func ways_inside(area: Rect2, how: Dictionary) -> Array:
	var out := []
	var lanes := _lanes(area, how)
	for lane in lanes:
		out.append_array(ways(lane))
	if lanes.size() < 2:
		return out
	if out.size() < lanes.size():
		out.append(PackedVector2Array([lanes[0][0], lanes[-1][0]]))
		return out
	# The outer two and the one that joins them are a single road, so that its corners are round.
	return [PackedVector2Array([lanes[0][1], lanes[0][0], lanes[-1][0], lanes[-1][1]])] + out.slice(1, -1)


## Leads the nearest end or corner of these roads on to `road_near` (a point gives the nearest spot on a road, or null), if no
## house stands in between.
func joined(roads: Array, houses: Array, road_near: Callable) -> Array:
	var best := []                # [how far, which road, which of its points, to where]
	for i in roads.size():
		for k in roads[i].size():
			var from: Vector2 = roads[i][k]
			var to: Variant = road_near.call(from)
			if not to is Vector2 or not best.is_empty() and best[0] <= from.distance_to(to):
				continue
			if check.house_between(from, to, ROAD * 0.5 + check.TO_ROAD) or houses.any(func(house: Dictionary) -> bool: return check._touches([from, to, ROAD * 0.5 + check.TO_ROAD], map_data.footprint(house))):
				continue
			best = [from.distance_to(to), i, k, to]
	if best.is_empty() or best[0] < 1.0:
		return roads
	var out := roads.duplicate()
	var longer: PackedVector2Array = out[best[1]].duplicate()
	if best[2] == 0:
		longer.insert(0, best[3])
	elif best[2] == longer.size() - 1:
		longer.append(best[3])
	else:
		return out + [PackedVector2Array([longer[best[2]], best[3]])]
	out[best[1]] = longer
	return out


# --- Trees, cars and other things

const BESIDE := 3.0                  # from the middle of the way to what stands beside it, where there is no road
const APART := {"tight": 1.0, "usual": 1.8, "wide": 3.6}         # times the width of one


## Things in a row. `how`: "kind", "sides" ("on", "both", "left", "right"), "gap", "seed", "most". On a road only cars stand.
func row(line: PackedVector2Array, how: Dictionary) -> Array:
	_begin()
	var dice := _dice(how)
	var out := []
	var wide := _wide(how)
	var apart: float = wide * APART.get(how.get("gap"), APART.usual)
	for side in {"both": [-1.0, 1.0], "left": [-1.0], "right": [1.0]}.get(how.get("sides"), [0.0]):
		var rest := 0.0
		for i in range(1, line.size()):
			var long := line[i - 1].distance_to(line[i])
			if long < 0.5:
				continue
			var way := (line[i] - line[i - 1]) / long
			var away := 0.0
			if side != 0.0:
				var road := 0.0
				for part in [0.2, 0.5, 0.8]:
					road = maxf(road, check.road_at(line[i - 1].lerp(line[i], part), 3.0))
				away = maxf(BESIDE, road + wide * 0.5 + 1.0)
			while rest <= long and out.size() < int(how.get("most", 600)) and _tries < MOST_TRIES:
				_tries += 1
				_thing(out, line[i - 1] + way * rest + Vector2(-way.y, way.x) * side * away, how, dice, map_data.degrees(way), wide, how.kind in ["car", "truck"] or how.get("layer") == "craters")
				rest += apart
			rest -= long
	return out


## Things strewn over an area, never two on one spot.
func strewn(area: Rect2, how: Dictionary) -> Array:
	_begin()
	var dice := _dice(how)
	var out := []
	var wide := _wide(how)
	var apart: float = maxf(wide * APART.get(how.get("gap"), APART.usual), 2.0)
	var count := Vector2i(maxi(1, roundi(area.size.x / apart)), maxi(1, roundi(area.size.y / apart)))
	var cell := area.size / Vector2(count)
	# A large area gets as many as there may be, all over it and not only at its top.
	var step := maxf(1.0, sqrt(float(count.x) * count.y / MOST_TRIES))
	var share := minf(1.0, float(how.get("most", 600)) * step * step / (float(count.x) * count.y))
	var y := 0.0
	while y < count.y:
		var x := 0.0
		while x < count.x and out.size() < int(how.get("most", 600)):
			var loose := (cell - Vector2(wide, wide) * 0.8).max(Vector2.ZERO) * 0.5
			var at := area.position + (Vector2(floorf(x), floorf(y)) + Vector2(0.5, 0.5)) * cell + Vector2(dice.randf_range(-1.0, 1.0), dice.randf_range(-1.0, 1.0)) * loose
			if dice.randf() < share:
				_thing(out, at, how, dice, dice.randi_range(0, 3) * 90.0, wide, how.get("layer") == "craters")
			x += step
		y += step
	return out


# How much room one of them takes. Craters come in all sizes, so this is a usual one.
func _wide(how: Dictionary) -> float:
	return map_data.width_of("props", {"kind": how.kind}) if how.get("layer", "props") == "props" else 5.0


func _thing(out: Array, p: Vector2, how: Dictionary, dice: RandomNumberGenerator, facing: float, wide: float, on_roads: bool) -> void:
	var at := p.snapped(Vector2(0.1, 0.1))
	var layer: String = how.get("layer", "props")
	var made: Dictionary = map_data.fresh(layer, how.kind, at)
	var fields: Dictionary = map_data.fields_of(layer, made)
	if made.has("radius"):
		# Many small ones and a few large.
		made["radius"] = clampf(snappedf(lerpf(1.5, 6.0, pow(dice.randf(), 2.0)), 0.5), fields.radius.least, fields.radius.most)
	if made.has("seed"):
		made["seed"] = dice.randi_range(1, 999999)
	if made.has("facing"):
		made["facing"] = posmod(roundi(facing / 90.0) * 90, 360)
	if how.kind == "tree":
		made["tall"] = clampf(snappedf(fields.tall.usual * dice.randf_range(0.8, 1.25), 0.1), fields.tall.least, fields.tall.most)
	if check.is_clear(at, minf(wide, 3.0), on_roads) and _placed.at(Rect2(at, Vector2.ZERO).grow(wide * 0.4)).is_empty():
		_placed.add(Rect2(at, Vector2.ZERO).grow(wide * 0.4), at)
		out.append(made)


func _begin() -> void:
	_placed = check.Ground.new()
	_tries = 0


static func _dice(how: Dictionary) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = int(how.get("seed", 1))
	return dice


func _along(line: PackedVector2Array, how: Dictionary, dice: RandomNumberGenerator, area: Rect2, most: int) -> Array:
	var out := []
	var yard := _yard(how)
	var left := int(how.get("yards", map_data.limits.get("yards", 0)))
	var gap: float = maxf(GAPS.get(how.get("gap"), GAPS.usual), yard[0] * 2.0 + 1.0 if yard[0] > 0.0 else 0.0)
	for side in {"left": [-1.0], "right": [1.0]}.get(how.get("sides"), [-1.0, 1.0]):
		var rest := 0.0              # how much of the next piece the last house still takes
		for i in range(1, line.size()):
			var way := line[i] - line[i - 1]
			var long := way.length()
			if long < 0.5:
				continue
			way /= long
			var out_there: Vector2 = Vector2(-way.y, way.x) * side        # y points south, so this is the right hand for 1
			var facing := posmod(roundi(map_data.degrees(-out_there) / 90.0) * 90, 360)
			var clear: float = _clearance(line[i - 1], line[i], how.get("road") == true) + yard[1]
			var next := {}
			var t := rest
			while t < long and out.size() < most and _tries < MOST_TRIES:
				_tries += 1
				if next.is_empty():
					next = _one(how, dice, facing)
				var size: Vector2 = map_data.size_of(next)
				if facing % 180 != 0:
					size = Vector2(size.y, size.x)
				var half_along := (absf(way.x) * size.x + absf(way.y) * size.y) * 0.5
				var half_out := (absf(out_there.x) * size.x + absf(out_there.y) * size.y) * 0.5
				if t + half_along * 2.0 > long + 0.5 and (i == line.size() - 1 or half_along * 2.0 > long):
					break
				var middle := (line[i - 1] + way * (t + half_along) + out_there * (clear + half_out)).snapped(Vector2(0.5, 0.5))
				var here := Rect2(middle - size * 0.5, size)
				if (not area.has_area() or area.grow(0.6).encloses(here)) and check.has_room(here) and _placed.at(here.grow(maxf(gap - 0.4, check.TO_HOUSE))).is_empty():
					next["at"] = [middle.x, middle.y]
					if yard[0] > 0.0 and out.size() < left and map_data.fields_of("buildings", next).has("yard"):
						next["yard"] = how.yard
					_placed.add(here, here)
					out.append(next)
					next = {}
					t += half_along * 2.0 + gap
				else:
					t += STEP
			rest = maxf(0.0, t - long)
	return out


# Half the width of the road that the line follows, and what has to stay free beside it.
func _clearance(a: Vector2, b: Vector2, new_road: bool) -> float:
	var wide: float = LANE if not new_road else ROAD * 0.5 + check.TO_ROAD + BEFORE
	for part in [0.2, 0.5, 0.8]:
		var road: float = check.road_at(a.lerp(b, part), 3.0)
		if road > 0.0:
			wide = maxf(wide, road + check.TO_ROAD + BEFORE)
	return wide


# Metres that the yard of each house takes: to the sides, in front and behind.
func _yard(how: Dictionary) -> Array:
	return map_data.YARDS.get(how.get("yard"), {"room": [0.0, 0.0, 0.0]}).room


func _depth(how: Dictionary) -> float:
	if how.get("mixed") == true:
		return 10.0
	return map_data.size_of(map_data.fresh("buildings", str(how.get("kind", "house")), Vector2.ZERO)).y * 1.1


func _one(how: Dictionary, dice: RandomNumberGenerator, facing: int) -> Dictionary:
	var kind := str(how.get("kind", "house"))
	var size := []
	if how.get("mixed") == true:
		var at := dice.randi_range(1, MIX.reduce(func(sum: int, m: Array) -> int: return sum + m[1], 0))
		for m in MIX:
			at -= m[1]
			if at <= 0:
				kind = m[0]
				size = [dice.randf_range(m[2][0], m[2][1]), dice.randf_range(m[2][2], m[2][3])]
				break
	var made: Dictionary = map_data.fresh("buildings", kind, Vector2.ZERO)
	var fields: Dictionary = map_data.fields_of("buildings", made)
	made["facing"] = facing
	if made.has("seed"):
		made["seed"] = dice.randi_range(1, 999999)
	if fields.has("size"):
		if size.is_empty():
			size = [fields.size.usual[0] * dice.randf_range(0.88, 1.12), fields.size.usual[1] * dice.randf_range(0.92, 1.08)]
		made["size"] = [0, 1].map(func(k: int) -> float: return clampf(snappedf(size[k], 0.5), fields.size.least[k], fields.size.most[k]))
	if fields.has("sections"):
		made["sections"] = dice.randi_range(2, 4)
		made["floors"] = clampi(int(fields.floors.usual) + dice.randi_range(-1, 1), int(fields.floors.least), int(fields.floors.most))
	elif kind == "house" and fields.floors.most > 1 and not how.get("mixed") == true:
		made["floors"] = 1 + int(dice.randf() < 0.35)
	return made
