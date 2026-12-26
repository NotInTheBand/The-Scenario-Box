extends RefCounted
## How high the land is where a maker drew hills and hollows. The editor, the checks and the battle all ask
## this one file, so that a hill has the same shape everywhere. Knows no window and no game.
##
## A hill is a line with a width and a height: highest along the line, down to nothing at its edge. Hills that
## overlap add up. A hollow takes away again, and stops at the plain. Towns, houses, water and starting
## places stay on the plain: the land comes down to them, never steeper than STEEPEST. Roads lead over hills: they are
## level from side to side, and cut in where it would be too steep for them.

const CELL := 4.0               # metres between two heights that are kept
const STEEPEST := 0.5           # metres up for each metre forward: about 27 degrees. Men and vehicles manage that
const ROAD_STEEPEST := 0.2      # the same along a road: about 11 degrees
const ROAD_HALF := 6.0          # metres from the middle of a road that lie level
const BRIDGE := 45.0            # metres around the middle of a bridge that stay flat, for its ways up
const SPAN := 14.0              # metres beside a bridge or causeway that the maker laid
const HIGHEST := 30.0
const LEAST := 0.1              # lower than this counts as the plain
const AROUND := {"river": 10.0, "house": 10.0, "street": 5.0, "start": 50.0, "work": 9.0}      # metres kept flat beside them
const NONE := 1.0e6
const GONE := 3.0               # a house of the map this close to the place of one that was taken away is that one
const PATIENCE := 4000000       # so many spots are worked out for hills and for what stays flat together. A stranger's file may not stop the game

var width := 0                  # how many heights in a row, 0 while there are no hills
var depth := 0
var from := Vector2.ZERO        # where the first of them lies
var heights := PackedFloat32Array()
var top := 0.0                  # the highest there is
var left_out := 0               # hills there was no patience for. All of them if there wasn't enough for what stays flat

var _spent := 0

var _away := PackedFloat32Array()    # metres from each spot to the nearest raised one


static func has_hills(country) -> bool:
	return country is Dictionary and country.get("hills") is Dictionary and not country.hills.is_empty()


## Works everything out. `land` has all layers as they will be, `survey` the houses and streets, `half` is metres
## from the middle of the map to its edge, and `own` is the part "map" of the scenario, for what the maker built and dug.
## False if nothing is raised.
func make(land: Dictionary, survey := {}, half := 1118.0, own := {}) -> bool:
	width = 0
	top = 0.0
	left_out = 0
	heights = PackedFloat32Array()
	_away = PackedFloat32Array()
	var hills := []
	var box := Rect2()
	for up in [true, false]:
		for n in land.get("hills", {}) if land.get("hills") is Dictionary else {}:
			var h := _hill(land.hills[n])
			if h.is_empty() or h.up != up:
				continue
			hills.append(h)
			if up:
				box = h.box if not box.has_area() else box.merge(h.box)
	box = box.intersection(Rect2(-half, -half, half * 2.0, half * 2.0))
	if not box.has_area():
		return false
	from = (box.position / CELL).floor() * CELL - Vector2(CELL, CELL)
	width = ceili(box.size.x / CELL) + 4
	depth = ceili(box.size.y / CELL) + 4
	heights.resize(width * depth)
	_spent = 0
	var flat := _plain(land, survey, half, own)
	if _spent > PATIENCE:
		left_out = hills.size()
		width = 0
		heights = PackedFloat32Array()
		return false
	for h in hills:
		if _spent > PATIENCE or not _add(h):
			left_out += 1
	for i in heights.size():
		heights[i] = minf(heights[i], HIGHEST)
	for i in flat:
		heights[i] = 0.0
	_lay_down(heights, STEEPEST * CELL)
	# Twice, because where two roads meet the second one may have made the first one's end lower.
	for i in 2:
		if not _roads_over(land):
			left_out = hills.size()
			width = 0
			heights = PackedFloat32Array()
			return false
	_lay_down(heights, STEEPEST * CELL)
	_soften(flat)
	for i in heights.size():
		if heights[i] < LEAST * 0.5:
			heights[i] = 0.0
		top = maxf(top, heights[i])
	if top < LEAST:
		width = 0
		heights = PackedFloat32Array()
		return false
	return true


## Metres above the plain.
func at(p: Vector2) -> float:
	if width == 0:
		return 0.0
	var x := (p.x - from.x) / CELL
	var z := (p.y - from.y) / CELL
	if x < 0.0 or z < 0.0 or x >= width - 1 or z >= depth - 1:
		return 0.0
	var i := int(x)
	var k := int(z)
	x -= i
	z -= k
	i += k * width
	# Every square is two triangles, exactly as `game/hills.gd` builds them.
	if x + z <= 1.0:
		var a := heights[i]
		return a + (heights[i + 1] - a) * x + (heights[i + width] - a) * z
	var d := heights[i + width + 1]
	return d + (heights[i + width] - d) * (1.0 - x) + (heights[i + 1] - d) * (1.0 - z)


## How much it goes up for each metre, at its steepest near `p`.
func steepness(p: Vector2) -> float:
	return Vector2(at(p + Vector2(2, 0)) - at(p - Vector2(2, 0)), at(p + Vector2(0, 2)) - at(p - Vector2(0, 2))).length() / 4.0


## Whether raised land is closer than `room` metres.
func is_near(p: Vector2, room := 0.0) -> bool:
	if width == 0:
		return false
	if _away.is_empty():
		_measure()
	var inside := p.clamp(from, from + Vector2(width - 1, depth - 1) * CELL)
	var spot := ((inside - from) / CELL).round()
	return _away[int(spot.y) * width + int(spot.x)] + inside.distance_to(p) <= room + CELL * 0.5


## The spot between two others that stands highest in the way of whoever looks from the first to the second.
func crest(a: Vector2, b: Vector2, eyes := 1.6) -> Vector2:
	var n := maxi(1, ceili(a.distance_to(b) / CELL))
	var best := -INF
	var out := a
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var rise := (at(p) - at(a) - eyes) * n / i
		if rise > best:
			best = rise
			out = p
	return out


## Whether the straight line between two spots runs into a hill. `eyes` is how high both ends are above their ground.
func hides(a: Vector2, b: Vector2, eyes := 1.6) -> bool:
	if width == 0:
		return false
	var n := maxi(1, ceili(a.distance_to(b) / CELL))
	var ya := at(a) + eyes
	var yb := at(b) + eyes
	for i in range(1, n):
		var t := float(i) / n
		if at(a.lerp(b, t)) > lerpf(ya, yb, t):
			return true
	return false


# --- Working it out

static func _is_number(v) -> bool:
	return (v is int or v is float) and is_finite(v)


static func _points(list) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in list if list is Array else []:
		if p is Array and p.size() == 2 and _is_number(p[0]) and _is_number(p[1]) and maxf(absf(p[0]), absf(p[1])) < 10000.0:
			out.append(Vector2(p[0], p[1]))
	return out


static func _hill(e) -> Dictionary:
	if not e is Dictionary:
		return {}
	var line := _points(e.get("points"))
	if line.is_empty() or line.size() > 64 or not _is_number(e.get("width")) or not _is_number(e.get("height")):
		return {}
	var reach := clampf(e.width, 8.0, 800.0) * 0.5
	# Points that lie much closer together than the hill is wide change nothing that can be seen.
	var few := PackedVector2Array([line[0]])
	for i in range(1, line.size()):
		if few[-1].distance_to(line[i]) > reach * 0.2 or i == line.size() - 1 and few[-1] != line[i]:
			few.append(line[i])
	line = few
	var r := Rect2(line[0], Vector2.ZERO)
	for p in line:
		r = r.expand(p)
	var level := float(e.top) if _is_number(e.get("top")) else 0.0
	return {"line": line, "reach": reach, "height": clampf(e.height, 0.0, HIGHEST), "up": not (e.get("kind") is String and e.kind == "hollow"),
		"top": clampf(level / 100.0, 0.0, 0.8), "box": r.grow(reach)}


## The rows of spots that can be closer than `room` to the piece from `a` to `b`: the first and the last.
func _rows(a: Vector2, b: Vector2, room: float) -> Vector2i:
	return Vector2i(maxi(0, ceili((minf(a.y, b.y) - room - from.y) / CELL)), mini(depth - 1, floori((maxf(a.y, b.y) + room - from.y) / CELL)))


## The spots of row `k` that can be: the first and the last. Only beside the part of the piece that comes near this row,
## so that a long piece costs as much as it is long, not as much as the land around it.
func _across(a: Vector2, b: Vector2, room: float, k: int) -> Vector2i:
	var z := from.y + k * CELL
	var x := Vector2(a.x, b.x)
	var down := b.y - a.y
	if absf(down) > 0.01:
		x = Vector2(lerpf(a.x, b.x, clampf((z - room - a.y) / down, 0.0, 1.0)), lerpf(a.x, b.x, clampf((z + room - a.y) / down, 0.0, 1.0)))
	var out := Vector2i(maxi(0, ceili((minf(x.x, x.y) - room - from.x) / CELL)), mini(width - 1, floori((maxf(x.x, x.y) + room - from.x) / CELL)))
	_spent += 1 + maxi(0, out.y - out.x + 1)
	return out


## False if the patience ran out on the way. Then nothing of this hill is there.
func _add(h: Dictionary) -> bool:
	var line: PackedVector2Array = h.line
	var reach: float = h.reach
	var level: float = h.top * reach
	var up: float = h.height if h.up else -h.height
	# Of a long line, each spot is only near a few pieces. So every piece looks at the spots around it.
	var near := {}
	for i in range(1, maxi(line.size(), 2)):
		var a := line[i - 1]
		var b := line[mini(i, line.size() - 1)]
		var way := b - a
		var long := maxf(way.length_squared(), 0.0001)
		var rows := _rows(a, b, reach)
		_spent += 1
		for k in range(rows.x, rows.y + 1):
			var z := from.y + k * CELL
			var across := _across(a, b, reach, k)
			if _spent > PATIENCE:
				return false
			for x in range(across.x, across.y + 1):
				var p := Vector2(from.x + x * CELL, z)
				var d := p.distance_squared_to(a + way * clampf((p - a).dot(way) / long, 0.0, 1.0))
				if d < reach * reach:
					var at_spot := k * width + x
					if d < near.get(at_spot, NONE):
						near[at_spot] = d
	for spot in near:
		heights[spot] = maxf(0.0, heights[spot] + up * (1.0 - smoothstep(level, reach, sqrt(near[spot]))))
	return true


## The spots that have to stay on the plain.
func _plain(land: Dictionary, survey: Dictionary, half: float, own: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for e in land.get("lakes", {}).values() if land.get("lakes") is Dictionary else []:
		if e is Dictionary:
			_near_line(_points(e.get("points")), (clampf(e.width, 0.0, 300.0) if _is_number(e.get("width")) else 100.0) * 0.5 + AROUND.river, out)
	var water := []
	for e in land.get("rivers", {}).values() if land.get("rivers") is Dictionary else []:
		if e is Dictionary:
			var line := _points(e.get("points"))
			_near_line(line, clampf(maxf(e.width, e.mouth if _is_number(e.get("mouth")) else 0.0), 0.0, 60.0) * 0.5 + AROUND.river if _is_number(e.get("width")) else 20.0, out)
			water.append(line)
	for e in land.get("roads", {}).values() if land.get("roads") is Dictionary and not water.is_empty() else []:
		if e is Dictionary:
			_bridges(_points(e.get("points")), water, out)
	for e in survey.get("bridges", []) if survey.get("bridges") is Array else []:
		if e is Dictionary:
			_near_line(_points([e.get("at")]), BRIDGE, out)
	for s in survey.get("streets", []) if survey.get("streets") is Array else []:
		if s is Dictionary:
			_near_line(_points(s.get("points")), (clampf(s.width, 0.0, 40.0) * 0.5 if _is_number(s.get("width")) else 3.0) + AROUND.street, out)
	var gone := {}              # houses of the map that the maker took away: square of 3 m -> places in it
	for e in own.changes.values() if own.get("changes") is Dictionary else []:
		if e is Dictionary and e.get("gone") is bool and e.gone:
			for p in _points([e.get("at")]):
				gone.get_or_add(Vector2i((p / GONE).floor()), []).append(p)
	for list in [survey.get("houses"), survey.get("grounds"), own.buildings.values() if own.get("buildings") is Dictionary else null]:
		for h in list if list is Array else []:
			if h is Dictionary:
				if is_same(list, survey.get("grounds")) and h.get("kind") == "quarter":
					continue        # it holds whole blocks, and those are among the houses
				var size := _points([h.get("size")])
				if _is_number(h.get("sections")):
					size = PackedVector2Array([Vector2(clampf(h.sections, 1.0, 8.0) * 15.0, 12.0)])
				var at := _points([h.get("at")])
				if is_same(list, survey.get("houses")) and not at.is_empty() and _is_gone(gone, at[0]):
					continue
				_near_line(at, (minf(size[0].length() * 0.5, 80.0) if not size.is_empty() else 8.0) + AROUND.house, out)
	for e in own.works.values() if own.get("works") is Dictionary else []:
		if e is Dictionary:
			_near_line(_points(e.points if e.get("points") is Array else [e.get("at")]), AROUND.work, out)
	for e in own.props.values() if own.get("props") is Dictionary else []:
		if e is Dictionary and e.get("kind") is String and e.kind in ["bridge", "causeway"]:
			var line := _points(e.get("points"))
			if line.size() == 2:
				_near_line(line, SPAN, out)
	for e in own.craters.values() if own.get("craters") is Dictionary else []:
		if e is Dictionary:
			_near_line(_points([e.get("at")]), clampf(e.radius, 0.0, 12.0) + 3.0 if _is_number(e.get("radius")) else 6.0, out)
	for e in land.get("starts", {}).values() if land.get("starts") is Dictionary else []:
		if e is Dictionary:
			_near_line(_points([e.get("at")]), AROUND.start, out)
	for e in land.get("towns", {}).values() if land.get("towns") is Dictionary else []:
		if e is Dictionary:
			_near_line(_points([e.get("at")]), clampf(e.radius, 0.0, 200.0) if _is_number(e.get("radius")) else 64.0, out)
	# The land around the map is flat.
	for k in depth:
		for x in width:
			var p := (from + Vector2(x, k) * CELL).abs()
			if k == 0 or x == 0 or k == depth - 1 or x == width - 1 or maxf(p.x, p.y) > half - CELL * 2.0:
				out.append(k * width + x)
	return out


# Where a road crosses a river, there is going to be a bridge.
func _bridges(road: PackedVector2Array, water: Array, out: PackedInt32Array) -> void:
	for i in range(1, road.size()):
		for line: PackedVector2Array in water:
			_spent += line.size()
			if _spent > PATIENCE:
				return
			for k in range(1, line.size()):
				var at = Geometry2D.segment_intersects_segment(road[i - 1], road[i], line[k - 1], line[k])
				if at != null:
					_near_line(PackedVector2Array([at]), BRIDGE, out)


## Lays the roads on the hills: as high as the lowest spot from one side to the other, and never up or down too steeply.
## The land only gets lower by this. False if the patience ran out.
func _roads_over(land: Dictionary) -> bool:
	for e in land.get("roads", {}).values() if land.get("roads") is Dictionary else []:
		var line := _points(e.get("points")) if e is Dictionary else PackedVector2Array()
		var spots := PackedVector2Array()
		var high := PackedFloat32Array()
		for i in range(1, line.size()):
			var n := maxi(1, ceili(line[i - 1].distance_to(line[i]) / CELL))
			_spent += n * 4
			if _spent > PATIENCE:
				return false
			var side := (line[i] - line[i - 1]).orthogonal().normalized() * ROAD_HALF
			for k in range(0 if i == 1 else 1, n + 1):
				var p := line[i - 1].lerp(line[i], float(k) / n)
				spots.append(p)
				high.append(minf(at(p), minf(minf(at(p + side), at(p - side)), minf(at(p + side * 0.5), at(p - side * 0.5)))))
		for i in range(1, spots.size()):
			high[i] = minf(high[i], high[i - 1] + spots[i].distance_to(spots[i - 1]) * ROAD_STEEPEST)
		for i in range(spots.size() - 2, -1, -1):
			high[i] = minf(high[i], high[i + 1] + spots[i].distance_to(spots[i + 1]) * ROAD_STEEPEST)
		for i in range(1, spots.size()):
			if at(spots[i]) <= 0.0 and at(spots[i - 1]) <= 0.0:
				continue
			if not _level(spots[i - 1], spots[i], high[i - 1], high[i]):
				return false
	return true


func _level(a: Vector2, b: Vector2, from_high: float, to_high: float) -> bool:
	var room := ROAD_HALF + CELL * 0.5
	var way := b - a
	var long := maxf(way.length_squared(), 0.0001)
	var rows := _rows(a, b, room)
	for k in range(rows.x, rows.y + 1):
		var across := _across(a, b, room, k)
		if _spent > PATIENCE:
			return false
		for x in range(across.x, across.y + 1):
			var p := from + Vector2(x, k) * CELL
			var t := (p - a).dot(way) / long
			# Beyond its ends the next piece knows better.
			if t >= -0.5 and t <= 1.5 and p.distance_squared_to(a + way * clampf(t, 0.0, 1.0)) <= room * room:
				var i := k * width + x
				heights[i] = minf(heights[i], maxf(lerpf(from_high, to_high, clampf(t, 0.0, 1.0)), 0.0))
	return true


static func _is_gone(gone: Dictionary, at: Vector2) -> bool:
	var square := Vector2i((at / GONE).floor())
	for x in [-1, 0, 1] if not gone.is_empty() else []:
		for y in [-1, 0, 1]:
			for p: Vector2 in gone.get(square + Vector2i(x, y), []).slice(0, 8):
				if p.distance_to(at) < GONE:
					return true
	return false


func _near_line(line: PackedVector2Array, room: float, out: PackedInt32Array) -> void:
	for i in range(1, maxi(line.size(), 2)) if not line.is_empty() else []:
		var a := line[i - 1]
		var b := line[mini(i, line.size() - 1)]
		var rows := _rows(a, b, room)
		_spent += 1
		for k in range(rows.x, rows.y + 1):
			var across := _across(a, b, room, k)
			if _spent > PATIENCE:
				return
			for x in range(across.x, across.y + 1):
				var p := from + Vector2(x, k) * CELL
				if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= room * room:
					out.append(k * width + x)


## Lowers whatever rises more than `step` from one spot to the next, in two sweeps.
func _lay_down(list: PackedFloat32Array, step: float) -> void:
	var slant := step * sqrt(2.0)
	for k in range(1, depth):
		for i in range(k * width + 1, k * width + width - 1):
			var h := list[i]
			if h > 0.0:
				list[i] = minf(minf(minf(h, list[i - 1] + step), list[i - width] + step), minf(list[i - width - 1], list[i - width + 1]) + slant)
	for k in range(depth - 2, -1, -1):
		for i in range(k * width + width - 2, k * width, -1):
			var h := list[i]
			if h > 0.0:
				list[i] = minf(minf(minf(h, list[i + 1] + step), list[i + width] + step), minf(list[i + width - 1], list[i + width + 1]) + slant)


## Takes the edge off where slopes meet. What has to stay flat does.
func _soften(flat: PackedInt32Array) -> void:
	var was := heights.duplicate()
	for k in range(1, depth - 1):
		for i in range(k * width + 1, k * width + width - 1):
			var beside := was[i - 1] + was[i + 1] + was[i - width] + was[i + width]
			if beside + was[i] > 0.0:
				heights[i] = was[i] * 0.4 + beside * 0.15
	for i in flat:
		heights[i] = 0.0


func _measure() -> void:
	_away.resize(heights.size())
	for i in heights.size():
		_away[i] = 0.0 if heights[i] > LEAST else NONE
	_lay_down(_away, CELL)
	# The sweeps leave out the outermost spots.
	for k in depth:
		for x in [0, width - 1]:
			_away[k * width + x] = _away[clampi(k, 1, depth - 2) * width + clampi(x, 1, width - 2)] + CELL
	for x in width:
		for k in [0, depth - 1]:
			_away[k * width + x] = _away[clampi(k, 1, depth - 2) * width + clampi(x, 1, width - 2)] + CELL
