extends RefCounted
## Makes land for the start of a map, without the game: for the World Editor, and in the game for maps with a size of their
## own, which no code of the game has. All of it goes into the scenario as drawn land, so the game builds it as it stands. It
## has nothing to do with how Defilade makes its own maps.

const TOWNS := {1: [1, 2, 3], 2: [2, 3, 5], 3: [3, 5, 8]}      # few, some, many
const PER_WOOD := [90000.0, 48000.0, 30000.0]                  # square metres of map for each wood
const MOST_HILLS := {1: 2, 2: 3, 3: 6}
const LARGE := 1118.0               # half of the game's largest map. On a larger one there is more of everything, by its area
const MOST_TOWNS := 20
const MOST_PLATEAUS := 12           # half as many as a map can have, because some get a second storey
const MOST_WOODS := 420
const START := 1200.0               # metres. Starting places lie no further from the middle, or nobody would ever meet
const SEASONS := {"W": "Winter", "A": "Autumn", "D": "Desert"}
const FEW := ["Few", "Some", "Many"]
const NAMES := ["Alder Mill", "Brackwater", "Corrin", "Dunmere", "Estwick", "Fallow End", "Greywell", "Harrowby", "Ivel", "Juniper Halt", "Kestrel Cross",
	"Lowfield", "Marrow Bridge", "Northwick", "Oakhollow", "Pinner's Gate", "Quarry Row", "Rushford", "Saltmarsh", "Thornley", "Upper Wend", "Vale End", "Westering", "Yarrow"]
const LETTERS := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const TRIES := 24                   # so many times the dice are thrown for a land without a warning
const TRIES_AROUND := 6

var checker: RefCounted             # map_check.gd
var map_data: RefCounted            # map_data.gd, for how large a map can be

var _dice := RandomNumberGenerator.new()
var _half := 0.0
var _inner := 0.0                   # half of the map that is there already, if only land around it is made
var _rivers := []                   # as lines of Vector2, like the roads
var _roads := []
var _spots := []                    # [[middle, radius], ...] of towns and starting places
var _hills := []                    # [[middle, radius], ...]


## The rows for a new map in "Choosing a map" besides its size, which whoever shows them puts in place.
static func rows(empty_land: bool) -> Array:
	var out := [row("season", "Season", "W", SEASONS.keys().map(func(n: String) -> Array: return [n, SEASONS[n]])),
		row("dusk", "Time of day", 0, [[0, "Day"], [1, "Dusk"]])]
	if not empty_land:
		out.append(row("towns", "Towns", 1, _numbered(FEW)))
		out.append(row("rivers", "Rivers", 1, _numbered(["None", "One", "Two"])))
		out.append(row("hills", "High ground", 1, _numbered(["None", "Some", "Much"])))
		out.append(row("woods", "Woods", 1, _numbered(FEW)))
	return out


static func row(name: String, text: String, usual: Variant, choices: Array) -> Dictionary:
	return {"name": name, "text": text, "usual": usual, "choices": choices.map(func(c: Array) -> Dictionary: return {"value": c[0], "text": c[1]})}


static func _numbered(texts: Array) -> Array:
	return range(texts.size()).map(func(i: int) -> Array: return [i, texts[i]])


## Land for what was chosen in these rows, all of it or empty. What is missing is as usual.
func roll(chosen: Dictionary, size: int, seed_: int) -> Dictionary:
	var is_empty: bool = chosen.get("land", "own") == "empty"
	var full := {"size": size, "towns": 0, "rivers": 0, "hills": 0, "woods": 0}
	for one in rows(is_empty):
		var fits: bool = one.choices.any(func(c: Dictionary) -> bool: return typeof(c.value) == typeof(chosen.get(one.name)) and c.value == chosen[one.name])
		full[one.name] = chosen[one.name] if fits else one.usual
	return empty(full, seed_) if is_empty else make(full, seed_)


## `settings`: size 1 to 3 or a number of metres from edge to edge, season "W", "A" or "D", dusk, and towns, rivers, hills and woods from 0 to 2.
## The answer is a survey, as in docs/map.md, with "own".
func make(settings: Dictionary, seed_: int) -> Dictionary:
	var best := {}
	var fewest := 1 << 30
	for i in TRIES:
		var one := _once(settings, seed_ + i * 7919)
		var wrong: Array = checker.check({"map": {"code": one.code, "country": one.country}, "sides": {"west": {}, "east": {}}}, one)
		var sum: int = wrong.reduce(func(n: int, f: Dictionary) -> int: return n + (100 if f.level == "error" else 1), 0)
		sum += one.country.rivers.values().filter(func(r: Dictionary) -> bool: return bridges({"roads": one.country.roads, "rivers": {"r": r}}).is_empty()).size()
		if sum < fewest:
			fewest = sum
			best = one
		if sum == 0:
			break
	return best


## The same land with more of everything around it, for a map that became larger: `from` is half of it before, `to` now. What is
## there stays, but rivers go on to the new edge.
func around(country: Dictionary, map: Dictionary, from: float, to: float, seed_: int) -> Dictionary:
	var best := {}
	var fewest := 1 << 30
	for i in TRIES_AROUND:
		var one := _more(country, from, to, seed_ + i * 7919)
		var wrong: Array = checker.check({"map": map.merged({"country": one}, true)}, {}) if checker != null else []
		var sum: int = wrong.reduce(func(n: int, f: Dictionary) -> int: return n + (100 if f.level == "error" else int(f.level == "warning")), 0)
		if sum < fewest:
			fewest = sum
			best = one
		if sum == 0:
			break
	return best


func _more(country: Dictionary, from: float, to: float, seed_: int) -> Dictionary:
	_dice.seed = absi(seed_)
	_half = to
	_inner = from
	_rivers = []
	_roads = []
	_spots = []
	_hills = []
	var land := _no_land()
	for layer in land:
		if country.get(layer) is Dictionary:
			land[layer] = country[layer].duplicate(true)
	for n in land.rivers:
		_flow_on(land.rivers[n])
	_rivers.append_array(land.rivers.values().map(_line))
	_roads.append_array(land.roads.values().map(_line))
	for layer in ["towns", "starts"]:
		for e in land[layer].values():
			if map_data.is_point(e.get("at")):
				_spots.append([map_data.point(e.at), map_data.width_of("country." + layer, e) * 0.5])
	for layer in ["plateaus", "lakes", "hills"]:
		for e in land[layer].values():
			var box: Rect2 = map_data.bounds_of("country." + layer, e)
			_hills.append([box.get_center(), box.size.length() * 0.5])
	var old := _spots.size()
	var ring := (to * to - from * from) / (LARGE * LARGE)
	_places(land, mini(land.towns.size() + maxi(1, roundi(TOWNS[3][1] * ring)), MOST_TOWNS))
	_net(land, old)
	_heights(land, mini(_hills.size() + roundi(MOST_HILLS[3] * 0.5 * ring), _hills.size() + maxi(0, int(map_data.limits.get("plateaus", 24)) - land.plateaus.size()) / 2))
	_trees(land, PER_WOOD[1])
	_inner = 0.0
	return land


# A river that left the map goes on until it leaves it again.
func _flow_on(river: Dictionary) -> void:
	for last in [true, false]:
		var line := _line(river)
		if line.size() < 2:
			return
		if not last:
			line.reverse()
		var end := line[-1]
		var room: int = int(map_data.limits.get("line_points", 64)) - line.size()
		if maxf(absf(end.x), absf(end.y)) < _inner - 5.0 or room < 1:
			continue
		# Away from the middle, a little the way it came.
		var out := Vector2(signf(end.x), 0) if absf(end.x) > absf(end.y) else Vector2(0, signf(end.y))
		var way := ((end - line[-2]).normalized() + out * 1.5).normalized()
		var left := (_half + 200.0 - absf(end.dot(out))) / maxf(way.dot(out), 0.3)
		var steps := mini(ceili(left / 150.0), room)
		var phase := _dice.randf() * TAU
		for i in steps:
			line.append(end + way * left * (i + 1.0) / steps + way.orthogonal() * (sin(phase + (i + 1.0) * 1.3) - sin(phase)) * 30.0)
		if not last:
			line.reverse()
		river["points"] = Array(line).map(_out)


# In the part of the map that is wanted. That is all of it, or only what is new around an older one.
func _is_new(p: Vector2, room: float) -> bool:
	return _inner <= 0.0 or maxf(absf(p.x), absf(p.y)) > _inner + room


## What is left of a line or an outline within `edge` metres from the middle, piece by piece in the order in which it was drawn.
## Pieces that never come onto the map, which ends at `half`, aren't in it.
static func within(points: PackedVector2Array, edge: float, half: float, closed: bool) -> Array:
	var box := Rect2(-edge, -edge, edge * 2.0, edge * 2.0)
	var map := Rect2(-half, -half, half * 2.0, half * 2.0)
	var pieces := []
	if closed:
		pieces = Geometry2D.intersect_polygons(points, _corners(box))
		return pieces.filter(func(p: PackedVector2Array) -> bool: return p.size() > 2 and not Geometry2D.intersect_polygons(p, _corners(map)).is_empty())
	for i in range(1, points.size()):
		var part := _inside(points[i - 1], points[i], box)
		if part.is_empty():
			continue
		if pieces.is_empty() or not pieces[-1][-1].is_equal_approx(part[0]):
			pieces.append(PackedVector2Array([part[0]]))
		if not part[1].is_equal_approx(part[0]):
			pieces[-1].append(part[1])
	return pieces.filter(func(p: PackedVector2Array) -> bool: return range(1, p.size()).any(func(i: int) -> bool: return not _inside(p[i - 1], p[i], map).is_empty()))


static func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


# The part of a straight line that lies in there, as its two ends. Empty if there is none.
static func _inside(a: Vector2, b: Vector2, r: Rect2) -> PackedVector2Array:
	var from := 0.0
	var to := 1.0
	for axis in 2:
		var way := b[axis] - a[axis]
		if is_zero_approx(way):
			if a[axis] < r.position[axis] or a[axis] > r.end[axis]:
				return PackedVector2Array()
			continue
		var one := (r.position[axis] - a[axis]) / way
		var other := (r.end[axis] - a[axis]) / way
		from = maxf(from, minf(one, other))
		to = minf(to, maxf(one, other))
	return PackedVector2Array() if from > to else PackedVector2Array([a if from == 0.0 else a.lerp(b, from), b if to == 1.0 else a.lerp(b, to)])


static func _free(there: Dictionary, name: String) -> String:
	var i := there.size() + 1
	while there.has("%s_%d" % [name, i]):
		i += 1
	return "%s_%d" % [name, i]


## Nothing but two starting places and a road between them.
func empty(settings: Dictionary, seed_: int) -> Dictionary:
	_begin(settings, seed_)
	var land := _no_land()
	_starts(land)
	_road(land, _spots[0][0], _spots[1][0], 0.0)
	return _survey(settings, land, seed_)


func _begin(settings: Dictionary, seed_: int) -> void:
	_inner = 0.0
	_dice.seed = seed_
	_half = half_for(int(settings.size))
	_rivers = []
	_roads = []
	_spots = []
	_hills = []


## 1 to 3 are the game's own sizes, anything larger is a number of metres from edge to edge.
func half_for(size: int) -> float:
	return map_data.half_across(size) if size > 3 else float(map_data.w.halves[str(size)])


## The game's own size whose code goes with such a map.
static func code_size(size: int) -> int:
	return size if size <= 3 else (1 if size <= 1120 else (2 if size <= 1452 else 3))


# How much there is of something. Beyond the game's largest map as much on each square kilometre as there.
func _by_size(of: Dictionary, size: int, most: int) -> Array:
	var some: Variant = of[code_size(size)]
	var more := maxf(1.0, _half * _half / (LARGE * LARGE)) if size > 3 else 1.0
	return (some if some is Array else [some]).map(func(n: int) -> int: return mini(roundi(n * more), most))


static func _no_land() -> Dictionary:
	return {"towns": {}, "roads": {}, "rivers": {}, "woods": {}, "plateaus": {}, "hills": {}, "lakes": {}, "fords": {}, "fields": {}, "starts": {}}


func _once(settings: Dictionary, seed_: int) -> Dictionary:
	_begin(settings, seed_)
	var land := _no_land()
	_starts(land)
	_water(land, int(settings.rivers))
	_places(land, _by_size(TOWNS, int(settings.size), MOST_TOWNS)[int(settings.towns)])
	_net(land)
	_heights(land, ceili(_by_size(MOST_HILLS, int(settings.size), MOST_PLATEAUS)[0] * int(settings.hills) / 2.0))
	_trees(land, PER_WOOD[int(settings.woods)])
	return _survey(settings, land, seed_)


func _survey(settings: Dictionary, land: Dictionary, seed_: int) -> Dictionary:
	var out := {"own": true, "code": code_of(settings, land.towns.size(), seed_), "game": "", "half": _half, "country": land, "streets": [], "bridges": bridges(land), "problems": []}
	if int(settings.size) > 3:
		out["across"] = int(settings.size)
	return out


## A code that the game knows, for the size, the season and the light. The land it stands for is replaced by ours.
static func code_of(settings: Dictionary, towns: int, seed_: int) -> String:
	var rest := posmod(seed_, 60466175) + 1
	var tail := ""
	while rest > 0:
		tail = LETTERS[rest % 36] + tail
		rest /= 36
	return "%s%d-0C%dT-R0H0W1-F%s-%s" % [settings.season, code_size(int(settings.size)), clampi(towns, 1, 3), "D" if int(settings.dusk) == 1 else "", tail]


## The same land in another season or light. {} if its code isn't one of these.
static func in_light(survey: Dictionary, season: String, dusk: bool) -> Dictionary:
	var parts := RegEx.create_from_string("^[WAD]([1-3]-.*-F)D?(-[^-]+)\\z").search(str(survey.get("code", "")))
	if parts == null or not season in ["W", "A", "D"]:
		return {}
	var out := survey.duplicate(true)
	out["code"] = season + parts.get_string(1) + ("D" if dusk else "") + parts.get_string(2)
	return out


# --- Layer by layer

func _starts(land: Dictionary) -> void:
	var far := minf(_half * 0.84, START)
	var a := Vector2(-far, _dice.randf_range(-0.45, 0.45) * minf(_half, START))
	var b := Vector2(far, _dice.randf_range(-0.45, 0.45) * minf(_half, START))
	land.starts["west_start"] = {"at": _out(a), "side": "west"}
	land.starts["east_start"] = {"at": _out(b), "side": "east"}
	_spots = [[a, 60.0], [b, 60.0]]


func _water(land: Dictionary, count: int) -> void:
	if count == 0:
		return
	# From the north to the south, so that both sides have to cross it.
	var wave := _dice.randf_range(260.0, 420.0)
	var swing := _dice.randf_range(25.0, 60.0)
	var shift := _dice.randf_range(-0.25, 0.25) * _half
	var lean := _dice.randf_range(-0.2, 0.2)
	var phase := _dice.randf() * TAU
	var main := PackedVector2Array()
	var end := _half + 200.0
	var bends := maxi(18, ceili(end * 2.0 / 150.0))
	for i in bends + 1:
		var z := lerpf(-end, end, float(i) / bends)
		main.append(Vector2(shift + z * lean + sin(z / wave * PI + phase) * swing, z))
	_river(land, main, _dice.randi_range(16, 23))
	if count < 2:
		return
	# The second one comes from the west or the east and ends in the first.
	var mouth := main[_dice.randi_range(bends / 3, bends * 2 / 3)]
	var from := Vector2(end * (1.0 if _dice.randf() < 0.5 else -1.0), mouth.y + _dice.randf_range(-0.3, 0.3) * _half)
	var side := PackedVector2Array()
	var parts := maxi(8, ceili(from.distance_to(mouth) / 150.0))
	for i in parts + 1:
		var t := float(i) / parts
		side.append(from.lerp(mouth, t) + Vector2(0, sin(t * PI * 3.0) * 22.0))
	_river(land, side, _dice.randi_range(12, 15))


func _river(land: Dictionary, line: PackedVector2Array, wide: int) -> void:
	land.rivers[_free(land.rivers, "river")] = {"points": Array(line).map(_out), "width": wide}
	_rivers.append(line)


func _places(land: Dictionary, count: int) -> void:
	var names := NAMES.filter(func(n: String) -> bool: return not land.towns.values().any(func(t: Dictionary) -> bool: return t.get("name") == n))
	for i in 400:
		if land.towns.size() == count:
			return
		var r := _dice.randi_range(10, 16) * 5.0
		var most := _half - r - 90.0
		var p := Vector2(_dice.randf_range(-most, most), _dice.randf_range(-most, most))
		if not _is_new(p, r) or _from_all(p, _rivers) < r + 45.0 or _hills.any(func(h: Array) -> bool: return h[0].distance_to(p) < h[1] + r + 40.0) or _spots.any(func(s: Array) -> bool: return s[0].distance_to(p) < 340.0 - i * 0.12):
			continue
		var name: String = names.pop_at(_dice.randi() % names.size())
		land.towns[_free(land.towns, "town")] = {"kind": "town", "at": _out(p), "radius": r, "name": name, "seed": _dice.randi_range(1, 99999)}
		_spots.append([p, r])


# The shortest net between all towns and starting places, one way round, and two ways out.
# If the first `old` of them have their roads already, only the others get some.
func _net(land: Dictionary, old := 1) -> void:
	var joined := range(old)
	if _inner > 0.0:
		# Only those that have a road themselves, or the new towns would hang on a place that leads nowhere.
		joined = joined.filter(func(i: int) -> bool: return _from_all(_spots[i][0], _roads) < _spots[i][1] + 30.0)
		if joined.is_empty():
			joined = range(mini(old, 1))
	var open := range(old, _spots.size())
	if joined.is_empty() or open.is_empty():
		return
	var ways := []
	while not open.is_empty():
		var best := [INF, 0, 0]
		for a in joined:
			for b in open:
				var far: float = _spots[a][0].distance_to(_spots[b][0])
				if far < best[0]:
					best = [far, a, b]
		ways.append([best[1], best[2]])
		joined.append(best[2])
		open.erase(best[2])
	for i in 30:
		var a := _dice.randi() % _spots.size()
		var b := _dice.randi() % _spots.size()
		if a != b and not [a, b] in ways and not [b, a] in ways and _spots[a][0].distance_to(_spots[b][0]) < _half * 1.1:
			ways.append([a, b])
			break
	for w in ways:
		_road(land, _spots[w[0]][0], _spots[w[1]][0], _dice.randf_range(-0.11, 0.11))
	if _inner > 0.0:
		return
	for s in [_spots[0][0], _spots[1][0]]:
		_road(land, s, Vector2(signf(s.x) * (_half + 160.0), s.y + _dice.randf_range(-60.0, 60.0)), 0.0)


func _road(land: Dictionary, a: Vector2, b: Vector2, bend: float) -> void:
	var line := PackedVector2Array()
	var steps := maxi(3, roundi(a.distance_to(b) / 90.0))
	for i in steps + 1:
		var t := float(i) / steps
		line.append(a.lerp(b, t) + (b - a).orthogonal() * bend * sin(t * PI))
	land.roads[_free(land.roads, "road")] = {"points": Array(line).map(_out)}
	_roads.append(line)


func _heights(land: Dictionary, count: int) -> void:
	for i in 300:
		if _hills.size() == count:
			return
		var r := _dice.randf_range(65.0, 125.0) * (1.0 if i < 200 else 0.7)
		var most := _half - r - 30.0
		var p := Vector2(_dice.randf_range(-most, most), _dice.randf_range(-most, most))
		if not _is_new(p, r) or _from_all(p, _roads) < r + 34.0 or _from_all(p, _rivers) < r + 48.0 or _hills.any(func(h: Array) -> bool: return h[0].distance_to(p) < h[1] + r + 60.0) \
				or _spots.any(func(s: Array) -> bool: return s[0].distance_to(p) < s[1] * 1.7 + r + 30.0):
			continue
		_hills.append([p, r])
		var line := _blob(p, r * 0.82, r, 12)
		var name := _free(land.plateaus, "plateau")
		# One way up from the nearest road and one from the other side.
		var way := (_nearest(p, _roads) - p).angle()
		land.plateaus[name] = {"outline": Array(line).map(_out), "level": 1, "ramps": [way, way + PI].map(func(a: float) -> Dictionary: return {"at": _out(_on_edge(line, p, a)), "width": 14})}
		if r > 105.0 and _dice.randf() < 0.5:
			var upper := _blob(p, (r * 0.82 - 40.0) * 0.85, r * 0.82 - 40.0, 9)
			land.plateaus[name + "_top"] = {"outline": Array(upper).map(_out), "level": 2, "ramps": [{"at": _out(_on_edge(upper, p, way)), "width": 12}]}


func _trees(land: Dictionary, room: float) -> void:
	var count := roundi(4.0 * (_half * _half - _inner * _inner) / room)
	# A map can have so many woods, and so many points in all its lines.
	var points: int = land.values().reduce(func(n: int, all: Dictionary) -> int: return n + all.values().reduce(func(m: int, e: Dictionary) -> int: return m + _count(e), 0), 0)
	var most := clampi((int(map_data.limits.get("map_points", 16000)) - points - 400) / 12, 0, mini(MOST_WOODS, int(map_data.limits.get("woods", 500)) - land.woods.size() - 20))
	var larger := 1.0
	if count > most:                    # fewer, and each larger, so that just as much of the land is wooded
		larger = minf(sqrt(float(count) / maxi(most, 1)), 2.5)
		count = most
	var there: int = land.woods.size()
	for i in count * 8:
		if land.woods.size() - there >= count:
			return
		var r := _dice.randf_range(28.0, 85.0) * larger
		var p := Vector2(_dice.randf_range(-_half, _half), _dice.randf_range(-_half, _half))
		if not _is_new(p, 0.0) or _from_all(p, _rivers) < r + 14.0 or _from_all(p, _roads) < r * 0.5 or _spots.any(func(s: Array) -> bool: return s[0].distance_to(p) < s[1] + r + 25.0) \
				or _hills.any(func(h: Array) -> bool: return absf(h[0].distance_to(p) - h[1]) < r + 12.0 and h[0].distance_to(p) > h[1] * 0.4):
			continue
		land.woods[_free(land.woods, "wood")] = {"outline": Array(_blob(p, r * 0.6, r, _dice.randi_range(8, 12))).map(_out), "density": _dice.randi_range(10, 19) * 5}


static func _count(entry: Dictionary) -> int:
	for f in ["points", "outline"]:
		if entry.get(f) is Array:
			return entry[f].size()
	return 0


# --- Shapes

func _blob(p: Vector2, least: float, most: float, corners: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var far := _dice.randf_range(least, most)
	for i in corners:
		far = lerpf(far, _dice.randf_range(least, most), 0.7)
		out.append(p + Vector2.from_angle(TAU * i / corners) * far)
	return out


# The middle of the side that lies in this direction, so that a ramp has a straight edge.
static func _on_edge(line: PackedVector2Array, middle: Vector2, angle: float) -> Vector2:
	var best := INF
	var out := line[0]
	for i in line.size():
		var p := (line[i - 1] + line[i]) * 0.5
		var off := absf(angle_difference((p - middle).angle(), angle))
		if off < best:
			best = off
			out = p
	return out


static func _nearest(p: Vector2, lines: Array) -> Vector2:
	var out := Vector2.INF
	for line in lines:
		for i in range(1, line.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
			if q.distance_to(p) < out.distance_to(p):
				out = q
	return out


static func _from_all(p: Vector2, lines: Array) -> float:
	return p.distance_to(_nearest(p, lines))


static func _out(p: Vector2) -> Array:
	return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)]


## Where the roads of a land cross its rivers, about as the game puts its bridges.
static func bridges(land: Dictionary) -> Array:
	var out := []
	for road in land.get("roads", {}).values():
		var a := _line(road)
		for river in land.get("rivers", {}).values():
			var b := _line(river)
			for i in range(1, a.size()):
				for k in range(1, b.size()):
					var hit: Variant = Geometry2D.segment_intersects_segment(a[i - 1], a[i], b[k - 1], b[k])
					if hit != null and out.size() < 200:
						out.append({"at": _out(hit), "facing": posmod(roundi(rad_to_deg((a[i] - a[i - 1]).angle())) + 90, 360)})
	return out


static func _line(entry: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	var points: Variant = entry.get("points") if entry is Dictionary else null
	for p in points.slice(0, 400) if points is Array else []:
		if p is Array and p.size() == 2 and (p[0] is float or p[0] is int) and (p[1] is float or p[1] is int):
			out.append(Vector2(p[0], p[1]))
	return out
