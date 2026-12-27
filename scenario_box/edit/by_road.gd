extends RefCounted
## How one gets from one place to another: `way` along the roads, for vehicles, because nobody keeps to a road by themselves, and
## `around` across country, around water and cliffs, for everybody. `read` once for each map or change of its land, then ask as often
## as one likes. The same land always gives the same answer. It knows no window and no game. Houses and woods count for nothing.

const STEP := 12.0              # metres between two points of a road
const JOINS := 30.0             # roads whose ends come this near to each other meet there
const TOUCHES := 14.0           # and any other points of theirs
const REACH := 260.0            # so far may a road be from where the way begins or ends
const GROUND := 2.0             # a metre of open ground counts as so many on a road
const MOST := 20000             # points of all roads together
const NEAREST := 60             # so many places to join the roads are tried
const CELL := 12.0              # of the grid for open ground
const MOST_CELLS := 250         # in a row
const START := 1000000
const END := 1000001

var map_data: RefCounted

var _net: OurNet
var _near := {}                 # cell -> numbers of the points in it
var _roads := []
var _spans := []                # the maker's bridges and causeways
var _rivers := []               # [line, half its width]
var _fords := []                # [the shallow stretch of a river as a line, half its width]
var _lakes := []                # [outline, is it a marsh]
var _cliffs := []               # [outline, its ramps as [place, half their width]]
var _half := 0.0
var _drive: AStarGrid2D
var _walk: AStarGrid2D


## The roads as a net. Off the road costs more.
class OurNet extends AStar2D:
	func _compute_cost(a: int, b: int) -> float:
		return get_point_position(a).distance_to(get_point_position(b)) * (GROUND if a >= START or b >= START else 1.0)

	func _estimate_cost(a: int, b: int) -> float:
		return get_point_position(a).distance_to(get_point_position(b))


## `map` is the scenario's own, `survey` what its code makes, or {}.
func read(map: Dictionary, survey := {}) -> void:
	var land: Dictionary = map_data.land(map, survey)
	_half = map_data.half_of(map, survey)
	if _half <= 0.0:
		_half = 560.0
	_drive = null
	_walk = null
	_rivers = _all(land.get("rivers")).map(func(e: Dictionary) -> Array: return [map_data.points_of("country.rivers", e), map_data.width_of("country.rivers", e) * 0.5])
	_fords = map_data.fords_of(map, survey).map(func(f: Dictionary) -> Array: return [f.line, float(f.half)])
	_lakes = []
	for lake in _all(land.get("lakes")):
		for outline in map_data.rim("country.lakes", lake, 2.0):
			_lakes.append([outline, lake.get("kind") == "marsh"])
	_cliffs = []
	for high in _all(land.get("plateaus")):
		var ramps := _all(high.get("ramps")).filter(func(r: Dictionary) -> bool: return map_data.is_point(r.get("at")))
		_cliffs.append([map_data.points_of("country.plateaus", high), ramps.map(func(r: Dictionary) -> Array: return [map_data.point(r.at), map_data._number(r.get("width"), 12.0) * 0.5])])
	_spans = _all(map.get("props")).filter(func(e: Dictionary) -> bool: return map_data.about("props", e).get("crosses", false)).map(
		func(e: Dictionary) -> PackedVector2Array: return _close_together(map_data.points_of("props", e)))
	_roads = (_all(land.get("roads")) + _all(survey.get("streets"))).map(func(e: Dictionary) -> PackedVector2Array: return _close_together(map_data.points_of("country.roads", e)))
	_net = null


func has_roads() -> bool:
	return not _roads.is_empty()


## From one place to another by road, without `from`: first where they join the road, then along it, last `to`. At most `most` points.
## Empty if no road helps.
func way(from: Vector2, to: Vector2, most := 64) -> PackedVector2Array:
	var none := PackedVector2Array()
	if not has_roads() or not from.is_finite() or not to.is_finite() or from.distance_to(to) < 40.0:
		return none
	_make_net()
	_net.add_point(START, from)
	_net.add_point(END, to)
	for one in [[START, from], [END, to]]:
		for id in _joins(one[1]):
			_net.connect_points(one[0], id)
	var line := _net.get_point_path(START, END)
	var ids := _net.get_id_path(START, END)
	var cost := 0.0
	for i in range(1, ids.size()):
		cost += _net._compute_cost(ids[i - 1], ids[i])
	_net.remove_point(START)
	_net.remove_point(END)
	if line.size() < 4 or cost >= from.distance_to(to) * GROUND and _is_clear(_grid(false), from, to):
		return none
	var room := 3.0
	var out := _simple(line, room)
	while out.size() > most + 1 and room < 200.0:
		room *= 1.5
		out = _simple(line, room)
	out.remove_at(0)
	return out if out.size() <= most else none


## The shortest way across country, without `from`. It crosses water only on roads, bridges and at fords, and climbs only by ramps. Men on
## foot wade through marshes. Just `to` if nothing is in the way, and empty if nothing leads there at all.
func around(from: Vector2, to: Vector2, on_foot := true) -> PackedVector2Array:
	var none := PackedVector2Array()
	if not from.is_finite() or not to.is_finite() or _half <= 0.0:
		return none
	var grid := _grid(on_foot)
	if _is_clear(grid, from, to):
		return PackedVector2Array([to])
	var a := _free_near(grid, from)
	var b := _free_near(grid, to)
	if a.x < 0 or b.x < 0:
		return none
	var path := grid.get_point_path(a, b)
	if path.is_empty():
		return none
	# As straight as one would walk.
	var out := PackedVector2Array()
	var at := path[0]
	for i in range(1, path.size()):
		if not _is_clear(grid, at, path[i]):
			at = path[i - 1]
			out.append(at)
	out.append(to)
	return out


const IN_SIGHT := 6.0          # a metre in sight counts as so many under cover
const WORTH_IT := 0.6          # a way has to have less than this much of the straight one in sight

## The way on foot that stays out of sight as long as it can, without `from`. `is_seen` tells of a point whether somebody who matters
## sees it. Empty if there is no way, or none that hides much more than the straight one.
func hidden(from: Vector2, to: Vector2, is_seen: Callable, most := 64) -> PackedVector2Array:
	var none := PackedVector2Array()
	var straight := around(from, to)
	if straight.is_empty():
		return none
	var grid := _grid(true)
	var a := _free_near(grid, from)
	var b := _free_near(grid, to)
	if a.x < 0 or b.x < 0:
		return none
	for x in grid.region.size.x:
		for y in grid.region.size.y:
			var c := Vector2i(x, y)
			if is_seen.call(grid.get_point_position(c)):
				grid.set_point_weight_scale(c, IN_SIGHT)
	var path := grid.get_point_path(a, b)
	grid.fill_weight_scale_region(grid.region, 1.0)
	if path.size() < 2:
		return none
	path[0] = from
	path[-1] = to
	var room := CELL
	var out := _simple(path, room)
	while out.size() > most + 1 and room < 200.0:
		room *= 1.5
		out = _simple(path, room)
	out.remove_at(0)
	if out.size() > most or in_sight(from, out, is_seen) >= in_sight(from, straight, is_seen) * WORTH_IT:
		return none
	return out


## So many metres of a way are in sight.
func in_sight(from: Vector2, way_: PackedVector2Array, is_seen: Callable) -> float:
	var line := way_.duplicate()
	line.insert(0, from)
	var out := 0.0
	var points := _close_together(line, 4.0)
	for i in range(1, points.size()):
		if is_seen.call((points[i - 1] + points[i]) * 0.5):
			out += points[i - 1].distance_to(points[i])
	return out


# --- Open ground ---------------------------------------------------------------------------------

func _grid(on_foot: bool) -> AStarGrid2D:
	var made := _walk if on_foot else _drive
	if made != null:
		return made
	made = AStarGrid2D.new()
	var across := clampi(ceili(_half * 2.0 / CELL), 4, MOST_CELLS)
	made.region = Rect2i(0, 0, across, across)
	made.cell_size = Vector2.ONE * (_half * 2.0 / across)
	made.offset = Vector2.ONE * -_half + made.cell_size * 0.5
	made.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	made.update()
	for river in _rivers:
		_mark_line(made, river[0], river[1] + CELL * 0.5, true)
	# Whatever leads over a river does so on a bridge, and up a plateau at a ramp.
	for road in _roads:
		_mark_line(made, road, 0.0, false)
	for ford in _fords:
		_mark_line(made, ford[0], ford[1] + CELL, false)
	for cliff in _cliffs:
		var edge: PackedVector2Array = cliff[0]
		if edge.size() > 2:
			edge = edge.duplicate()
			edge.append(edge[0])
			_mark_line(made, edge, CELL * 0.6, true)
			for ramp in cliff[1]:
				_mark(made, ramp[0], ramp[1] + CELL, false)
	for lake in _lakes:
		if not (on_foot and lake[1]):
			_fill(made, lake[0])
	for span in _spans:
		_mark_line(made, span, 0.0, false)
	if on_foot:
		_walk = made
	else:
		_drive = made
	return made


static func _cell(grid: AStarGrid2D, p: Vector2) -> Vector2i:
	return Vector2i(((p - grid.offset) / grid.cell_size).round())


static func _mark_line(grid: AStarGrid2D, line: PackedVector2Array, reach: float, solid: bool) -> void:
	for p in _close_together(line, CELL * 0.4):
		_mark(grid, p, reach, solid)


static func _mark(grid: AStarGrid2D, p: Vector2, reach: float, solid: bool) -> void:
	var middle := _cell(grid, p)
	if grid.is_in_boundsv(middle):
		grid.set_point_solid(middle, solid)
	var far := ceili(reach / grid.cell_size.x)
	for x in range(middle.x - far, middle.x + far + 1):
		for y in range(middle.y - far, middle.y + far + 1):
			var c := Vector2i(x, y)
			if grid.is_in_boundsv(c) and grid.get_point_position(c).distance_to(p) <= reach:
				grid.set_point_solid(c, solid)


static func _fill(grid: AStarGrid2D, outline: PackedVector2Array) -> void:
	if outline.size() < 3:
		return
	var frame := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		frame = frame.expand(p)
	var from := _cell(grid, frame.position).clamp(Vector2i.ZERO, grid.region.size)
	var to := (_cell(grid, frame.end) + Vector2i.ONE).clamp(Vector2i.ZERO, grid.region.size)
	for x in range(from.x, to.x):
		for y in range(from.y, to.y):
			if Geometry2D.is_point_in_polygon(grid.get_point_position(Vector2i(x, y)), outline):
				grid.set_point_solid(Vector2i(x, y))


static func _is_clear(grid: AStarGrid2D, a: Vector2, b: Vector2) -> bool:
	var parts := clampi(ceili(a.distance_to(b) / grid.cell_size.x * 2.0), 1, 1000)
	for k in range(1, parts):
		var c := _cell(grid, a.lerp(b, float(k) / parts))
		if grid.is_in_boundsv(c) and grid.is_point_solid(c):
			return false
	return true


# A place on the shore counts as beside it.
static func _free_near(grid: AStarGrid2D, p: Vector2) -> Vector2i:
	var middle := _cell(grid, p).clamp(Vector2i.ZERO, grid.region.size - Vector2i.ONE)
	for far in 5:
		var best := Vector2i(-1, -1)
		for x in range(middle.x - far, middle.x + far + 1):
			for y in range(middle.y - far, middle.y + far + 1):
				var c := Vector2i(x, y)
				if grid.is_in_boundsv(c) and not grid.is_point_solid(c) and (best.x < 0 or grid.get_point_position(c).distance_to(p) < grid.get_point_position(best).distance_to(p)):
					best = c
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


# --- Roads ---------------------------------------------------------------------------------------

func _make_net() -> void:
	if _net != null:
		return
	_net = OurNet.new()
	_near = {}
	for line in _spans + _roads:
		_add(line)


func _add(points: PackedVector2Array) -> void:
	var grid := _grid(false)
	var last := -1
	for i in points.size():
		# A road ends at a lake, unless a bridge carries it.
		var c := _cell(grid, points[i])
		if _net.get_point_count() >= MOST or not grid.is_in_boundsv(c) or grid.is_point_solid(c):
			last = -1
			continue
		var id := _net.get_point_count()
		_net.add_point(id, points[i])
		if last >= 0:
			_net.connect_points(last, id)
		last = id
		for other in _around(points[i], JOINS if i == 0 or i == points.size() - 1 else TOUCHES):
			if other != id:
				_net.connect_points(other, id)
		_near.get_or_add(Vector2i((points[i] / JOINS).floor()), []).append(id)


func _around(p: Vector2, reach: float) -> Array:
	var out := []
	var cell := Vector2i((p / JOINS).floor())
	for x in 3:
		for y in 3:
			for other in _near.get(cell + Vector2i(x - 1, y - 1), []):
				if _net.get_point_position(other).distance_to(p) <= reach:
					out.append(other)
	return out


# Where one gets onto the roads from here, or off them: the nearest places with nothing in between.
func _joins(p: Vector2) -> Array:
	var some := []
	var far := ceili(REACH / JOINS)
	var cell := Vector2i((p / JOINS).floor())
	for x in range(cell.x - far, cell.x + far + 1):
		for y in range(cell.y - far, cell.y + far + 1):
			for id in _near.get(Vector2i(x, y), []):
				some.append([_net.get_point_position(id).distance_to(p), id])
	some.sort()
	var grid := _grid(false)
	return some.slice(0, NEAREST).filter(func(one: Array) -> bool: return one[0] <= REACH and _is_clear(grid, p, _net.get_point_position(one[1]))).map(func(one: Array) -> int: return one[1])


static func _all(some: Variant) -> Array:
	var all: Array = some.values() if some is Dictionary else (some if some is Array else [])
	return all.filter(func(e: Variant) -> bool: return e is Dictionary)


static func _close_together(line: PackedVector2Array, step := STEP) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var before := line[maxi(i - 1, 0)]
		var parts := clampi(ceili(before.distance_to(line[i]) / step), 1, 600)
		for k in range(1, parts + 1):
			out.append(before.lerp(line[i], float(k) / parts))
	return out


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
