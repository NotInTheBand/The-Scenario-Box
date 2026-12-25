extends RefCounted
## Plans many buildings at once: a street of them along a line, or as many as fit into an area. It only says what could stand
## there, as entries for `map.buildings` or `map.props`, and changes nothing. What is in the way it asks the checker of the map, so nothing it
## plans gets a complaint. It knows no window and no game, and the same wish always gives the same houses.

const LANE := 4.0                    # from the middle of the way to the houses, where there is no road
const STEP := 1.5                    # metres further along the line when something is in the way
const MOST_TRIES := 6000             # so many spots are looked at, and then it is enough
const GAPS := {"tight": 1.6, "usual": 5.0, "wide": 14.0}
## How often each kind comes when they are mixed, and how large it is: [front from, to, depth from, to].
const MIX := [["house", 5, [7.0, 9.5, 6.5, 8.5]], ["house", 4, [10.0, 13.0, 8.5, 10.0]], ["farm", 2, [9.0, 11.0, 8.5, 10.0]], ["barn", 1, [11.0, 13.0, 7.0, 8.0]]]

var map_data: RefCounted
var check: RefCounted                # map_check.gd, which has looked at this scenario just now

var _placed: RefCounted
var _tries := 0


## Houses along a line. `how`: "kind", "mixed" (bool), "sides" ("both", "left", "right"), "gap" (a key of GAPS), "seed", "most".
func along(line: PackedVector2Array, how: Dictionary) -> Array:
	_begin()
	return _along(line, how, _dice(how), Rect2(), int(how.get("most", 200)))


## Houses in an area, in rows with lanes between them.
func inside(area: Rect2, how: Dictionary) -> Array:
	_begin()
	var dice := _dice(how)
	var out := []
	var long := area.size.x >= area.size.y
	var deep := _depth(how)
	var apart := (LANE + deep) * 2.0 + maxf(3.0, GAPS.get(how.get("gap"), GAPS.usual))
	var room := area.size.y if long else area.size.x
	var rows := maxi(1, int(floorf((room + apart - (LANE + deep) * 2.0) / apart)))
	for i in rows:
		var at := (area.position.y if long else area.position.x) + room * 0.5 + (i - (rows - 1) * 0.5) * apart
		var line := PackedVector2Array([Vector2(area.position.x, at), Vector2(area.end.x, at)]) if long \
			else PackedVector2Array([Vector2(at, area.position.y), Vector2(at, area.end.y)])
		var left := int(how.get("most", 200)) - out.size()
		if left <= 0:
			break
		out.append_array(_along(line, how.merged({"sides": "both"}, true), dice, area, left))
	return out


# --- Trees, cars and other things

const BESIDE := 3.0                  # from the middle of the way to what stands beside it, where there is no road
const APART := {"tight": 1.0, "usual": 1.8, "wide": 3.6}         # times the width of one


## Things in a row. `how`: "kind", "sides" ("on", "both", "left", "right"), "gap", "seed", "most". On a road only cars stand.
func row(line: PackedVector2Array, how: Dictionary) -> Array:
	_begin()
	var dice := _dice(how)
	var out := []
	var wide: float = map_data.width_of("props", {"kind": how.kind})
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
				_thing(out, line[i - 1] + way * rest + Vector2(-way.y, way.x) * side * away, how, dice, map_data.degrees(way), wide, how.kind in ["car", "truck"])
				rest += apart
			rest -= long
	return out


## Things strewn over an area, never two on one spot.
func strewn(area: Rect2, how: Dictionary) -> Array:
	_begin()
	var dice := _dice(how)
	var out := []
	var wide: float = map_data.width_of("props", {"kind": how.kind})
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
				_thing(out, at, how, dice, dice.randi_range(0, 3) * 90.0, wide, false)
			x += step
		y += step
	return out


func _thing(out: Array, p: Vector2, how: Dictionary, dice: RandomNumberGenerator, facing: float, wide: float, on_roads: bool) -> void:
	var at := p.snapped(Vector2(0.1, 0.1))
	var made: Dictionary = map_data.fresh("props", how.kind, at)
	var fields: Dictionary = map_data.fields_of("props", made)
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
	var gap: float = GAPS.get(how.get("gap"), GAPS.usual)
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
			var clear := _clearance(line[i - 1], line[i])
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
					_placed.add(here, here)
					out.append(next)
					next = {}
					t += half_along * 2.0 + gap
				else:
					t += STEP
			rest = maxf(0.0, t - long)
	return out


# Half the width of the road that the line follows, and what has to stay free beside it.
func _clearance(a: Vector2, b: Vector2) -> float:
	var wide := LANE
	for part in [0.2, 0.5, 0.8]:
		var road: float = check.road_at(a.lerp(b, part), 3.0)
		if road > 0.0:
			wide = maxf(wide, road + check.TO_ROAD + 1.6)
	return wide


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
