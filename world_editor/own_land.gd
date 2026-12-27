extends RefCounted
## Makes land for the start of a map, without the game. All of it goes into the scenario as drawn land, so the game builds
## it as it stands. It has nothing to do with how Defilade makes its own maps.

const HALF := {1: 560.0, 2: 726.0, 3: 1118.0}
const TOWNS := {1: [1, 2, 3], 2: [2, 3, 5], 3: [3, 5, 8]}      # few, some, many
const PER_WOOD := [90000.0, 48000.0, 30000.0]                  # square metres of map for each wood
const MOST_HILLS := {1: 2, 2: 3, 3: 6}
const NAMES := ["Alder Mill", "Brackwater", "Corrin", "Dunmere", "Estwick", "Fallow End", "Greywell", "Harrowby", "Ivel", "Juniper Halt", "Kestrel Cross",
	"Lowfield", "Marrow Bridge", "Northwick", "Oakhollow", "Pinner's Gate", "Quarry Row", "Rushford", "Saltmarsh", "Thornley", "Upper Wend", "Vale End", "Westering", "Yarrow"]
const LETTERS := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const TRIES := 24                   # so many times the dice are thrown for a land without a warning

var checker: RefCounted             # map_check.gd

var _dice := RandomNumberGenerator.new()
var _half := 0.0
var _rivers := []                   # as lines of Vector2, like the roads
var _roads := []
var _spots := []                    # [[middle, radius], ...] of towns and starting places
var _hills := []                    # [[middle, radius], ...]


## `settings`: size 1 to 3, season "W", "A" or "D", dusk, and towns, rivers, hills and woods from 0 to 2.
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


## Nothing but two starting places and a road between them.
func empty(settings: Dictionary, seed_: int) -> Dictionary:
	_begin(settings, seed_)
	var land := _no_land()
	_starts(land)
	_road(land, _spots[0][0], _spots[1][0], 0.0)
	return _survey(settings, land, seed_)


func _begin(settings: Dictionary, seed_: int) -> void:
	_dice.seed = seed_
	_half = HALF[int(settings.size)]
	_rivers = []
	_roads = []
	_spots = []
	_hills = []


static func _no_land() -> Dictionary:
	return {"towns": {}, "roads": {}, "rivers": {}, "woods": {}, "plateaus": {}, "hills": {}, "lakes": {}, "fords": {}, "fields": {}, "starts": {}}


func _once(settings: Dictionary, seed_: int) -> Dictionary:
	_begin(settings, seed_)
	var land := _no_land()
	_starts(land)
	_water(land, int(settings.rivers))
	_places(land, TOWNS[int(settings.size)][int(settings.towns)])
	_net(land)
	_heights(land, ceili(MOST_HILLS[int(settings.size)] * int(settings.hills) / 2.0))
	_trees(land, PER_WOOD[int(settings.woods)])
	return _survey(settings, land, seed_)


func _survey(settings: Dictionary, land: Dictionary, seed_: int) -> Dictionary:
	return {"own": true, "code": code_of(settings, land.towns.size(), seed_), "game": "", "half": _half, "country": land, "streets": [], "bridges": bridges(land), "problems": []}


## A code that the game knows, for the size, the season and the light. The land it stands for is replaced by ours.
static func code_of(settings: Dictionary, towns: int, seed_: int) -> String:
	var rest := posmod(seed_, 60466175) + 1
	var tail := ""
	while rest > 0:
		tail = LETTERS[rest % 36] + tail
		rest /= 36
	return "%s%d-0C%dT-R0H0W1-F%s-%s" % [settings.season, int(settings.size), clampi(towns, 1, 3), "D" if int(settings.dusk) == 1 else "", tail]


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
	var a := Vector2(-_half * 0.84, _dice.randf_range(-0.45, 0.45) * _half)
	var b := Vector2(_half * 0.84, _dice.randf_range(-0.45, 0.45) * _half)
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
	for i in 19:
		var z := lerpf(-end, end, i / 18.0)
		main.append(Vector2(shift + z * lean + sin(z / wave * PI + phase) * swing, z))
	_river(land, main, _dice.randi_range(16, 23))
	if count < 2:
		return
	# The second one comes from the west or the east and ends in the first.
	var mouth := main[_dice.randi_range(6, 12)]
	var from := Vector2(end * (1.0 if _dice.randf() < 0.5 else -1.0), mouth.y + _dice.randf_range(-0.3, 0.3) * _half)
	var side := PackedVector2Array()
	for i in 9:
		var t := i / 8.0
		side.append(from.lerp(mouth, t) + Vector2(0, sin(t * PI * 3.0) * 22.0))
	_river(land, side, _dice.randi_range(12, 15))


func _river(land: Dictionary, line: PackedVector2Array, wide: int) -> void:
	land.rivers["river_%d" % (land.rivers.size() + 1)] = {"points": Array(line).map(_out), "width": wide}
	_rivers.append(line)


func _places(land: Dictionary, count: int) -> void:
	var names := NAMES.duplicate()
	for i in 400:
		if land.towns.size() == count:
			return
		var r := _dice.randi_range(10, 16) * 5.0
		var most := _half - r - 90.0
		var p := Vector2(_dice.randf_range(-most, most), _dice.randf_range(-most, most))
		if _from_all(p, _rivers) < r + 45.0 or _spots.any(func(s: Array) -> bool: return s[0].distance_to(p) < 340.0 - i * 0.12):
			continue
		var name: String = names.pop_at(_dice.randi() % names.size())
		land.towns["town_%d" % (land.towns.size() + 1)] = {"kind": "town", "at": _out(p), "radius": r, "name": name, "seed": _dice.randi_range(1, 99999)}
		_spots.append([p, r])


# The shortest net between all towns and starting places, one way round, and two ways out.
func _net(land: Dictionary) -> void:
	var joined := [0]
	var open := range(1, _spots.size())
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
	for s in [_spots[0][0], _spots[1][0]]:
		_road(land, s, Vector2(signf(s.x) * (_half + 160.0), s.y + _dice.randf_range(-60.0, 60.0)), 0.0)


func _road(land: Dictionary, a: Vector2, b: Vector2, bend: float) -> void:
	var line := PackedVector2Array()
	var steps := maxi(3, roundi(a.distance_to(b) / 90.0))
	for i in steps + 1:
		var t := float(i) / steps
		line.append(a.lerp(b, t) + (b - a).orthogonal() * bend * sin(t * PI))
	land.roads["road_%d" % (land.roads.size() + 1)] = {"points": Array(line).map(_out)}
	_roads.append(line)


func _heights(land: Dictionary, count: int) -> void:
	for i in 300:
		if _hills.size() == count:
			return
		var r := _dice.randf_range(65.0, 125.0) * (1.0 if i < 200 else 0.7)
		var most := _half - r - 30.0
		var p := Vector2(_dice.randf_range(-most, most), _dice.randf_range(-most, most))
		if _from_all(p, _roads) < r + 34.0 or _from_all(p, _rivers) < r + 48.0 or _hills.any(func(h: Array) -> bool: return h[0].distance_to(p) < h[1] + r + 60.0) \
				or _spots.any(func(s: Array) -> bool: return s[0].distance_to(p) < s[1] * 1.7 + r + 30.0):
			continue
		_hills.append([p, r])
		var line := _blob(p, r * 0.82, r, 12)
		var name := "plateau_%d" % _hills.size()
		# One way up from the nearest road and one from the other side.
		var way := (_nearest(p, _roads) - p).angle()
		land.plateaus[name] = {"outline": Array(line).map(_out), "level": 1, "ramps": [way, way + PI].map(func(a: float) -> Dictionary: return {"at": _out(_on_edge(line, p, a)), "width": 14})}
		if r > 105.0 and _dice.randf() < 0.5:
			var upper := _blob(p, (r * 0.82 - 40.0) * 0.85, r * 0.82 - 40.0, 9)
			land.plateaus[name + "_top"] = {"outline": Array(upper).map(_out), "level": 2, "ramps": [{"at": _out(_on_edge(upper, p, way)), "width": 12}]}


func _trees(land: Dictionary, room: float) -> void:
	var count := roundi(4.0 * _half * _half / room)
	for i in count * 8:
		if land.woods.size() >= count:
			return
		var r := _dice.randf_range(28.0, 85.0)
		var p := Vector2(_dice.randf_range(-_half, _half), _dice.randf_range(-_half, _half))
		if _from_all(p, _rivers) < r + 14.0 or _from_all(p, _roads) < r * 0.5 or _spots.any(func(s: Array) -> bool: return s[0].distance_to(p) < s[1] + r + 25.0) \
				or _hills.any(func(h: Array) -> bool: return absf(h[0].distance_to(p) - h[1]) < r + 12.0 and h[0].distance_to(p) > h[1] * 0.4):
			continue
		land.woods["wood_%d" % (land.woods.size() + 1)] = {"outline": Array(_blob(p, r * 0.6, r, _dice.randi_range(8, 12))).map(_out), "density": _dice.randi_range(10, 19) * 5}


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
