extends Node3D
## The land in 3D, from a survey: ground, high ground, water, roads, houses and trees. Our own plain shapes, nothing from the
## game. Where things lie is true, how they look isn't.

const Shapes := preload("res://view/shapes.gd")
const LEVEL := 5.0                       # metres that a level of high ground is higher than the one below, about
const SLOPE := 4.0                       # metres that a ramp goes out for each metre up
const FLOOR := 3.0
const TREE_ROOM := 95.0                  # square metres for a tree in the thickest wood
const MOST_TREES := 9000
const SQUARE := 24.0                     # metres, to find the trees of a place quickly
const BEYOND := 700.0                    # metres of plain land around the map

const LOOKS := {
	"W": {"ground": "d9dee1", "beyond": "b9c0c5", "road": "a39f98", "roof": "aeb4ba", "cliff": "8d8a83", "sky": "aebac4", "leaf": "6d6a58", "pine": "4d6052"},
	"A": {"ground": "8c8a58", "beyond": "76754e", "road": "6d6152", "roof": "8a4f3e", "cliff": "75694f", "sky": "a9b9c6", "leaf": "a8803c", "pine": "46583c"},
	"D": {"ground": "c9ad7c", "beyond": "b0976c", "road": "9c8561", "roof": "b59a74", "cliff": "a3865c", "sky": "c5cbd0", "leaf": "7f8450", "pine": "6c7648"},
}
const WATER := Color("4c6675")
const FIELDS := {"ploughed": Color("6b5642"), "stubble": Color("a8925a"), "green": Color("6d8a4a"), "sunflowers": Color("b0913a"), "fallow": Color("85825f")}
const BRIDGE := Color("8f8c86")
const WALLS := {"house": "cfc3a8", "farm": "c6b596", "barn": "7d614a", "church": "d8d2c4", "block": "aeb0ae", "": "c6bba4"}
const GUESS := Color(0.75, 0.78, 0.8)
const WINDOW := Color("39434c")
const RUBBLE := Color("7f7a72")

var map_data: RefCounted
var half := 560.0
var relief                               # format/relief.gd with the hills, or null
var fords := []                         # as format/fords.gd finds them
var houses := []                         # of the map, as in the survey, without those that are taken away

var _all_houses := []
var _standing: MeshInstance3D

var _tops := []                          # [{"line", "box", "y", "low", "ramps"}, ...], the lowest first
var _look := {}
var _trees := []                         # [[MultiMesh, its number in there, where, Transform3D], ...]
var _trees_near := {}                    # square of the map -> [numbers in _trees]
var _felled := {}                        # numbers in _trees


func build(survey: Dictionary, guesses: Array) -> void:
	half = survey.half
	_all_houses = survey.get("houses", [])
	houses = _all_houses
	_look = {}
	var looks: Dictionary = LOOKS.get(str(survey.get("code", "")).left(1), LOOKS.A)
	for part in looks:
		_look[part] = Color(str(looks[part]))
	_light()
	_find_tops(survey.country.get("plateaus", {}))
	_lay(survey)
	_standing = _stand(houses, false)
	_stand(guesses, true)
	_plant(survey)


# --- High ground

func _find_tops(plateaus: Dictionary) -> void:
	_tops = []
	for entry in plateaus.values():
		var line: PackedVector2Array = map_data.points_of("country.plateaus", entry)
		if line.size() < 3 or Geometry2D.triangulate_polygon(line).is_empty():
			continue
		var level := clampi(int(entry.get("level", 1)), 1, 2)
		var top := {"line": line, "box": map_data.bounds_of("country.plateaus", entry), "y": level * LEVEL, "low": (level - 1) * LEVEL, "ramps": []}
		for ramp in entry.get("ramps", []):
			var made := _ramp(line, map_data.point(ramp.at), clampf(float(ramp.width), 4.0, 60.0))
			if not made.is_empty():
				top.ramps.append(made)
		_tops.append(top)
	_tops.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.y < b.y)


# From the edge outwards.
static func _ramp(line: PackedVector2Array, at: Vector2, wide: float) -> Dictionary:
	var best := INF
	var out := {}
	for i in line.size():
		var a := line[i - 1]
		var b := line[i]
		var p := Geometry2D.get_closest_point_to_segment(at, a, b)
		if p.distance_to(at) < best and a.distance_to(b) > 0.1:
			best = p.distance_to(at)
			var way := (b - a).normalized().orthogonal()
			if Geometry2D.is_point_in_polygon(p + way * 0.5, line):
				way = -way
			out = {"at": p, "way": way, "half": wide * 0.5}
	return out


func ground_at(p: Vector2) -> float:
	var y: float = relief.at(p) if relief != null else 0.0
	for top in _tops:
		if top.box.has_point(p) and Geometry2D.is_point_in_polygon(p, top.line):
			y = maxf(y, top.y)
			continue
		for ramp in top.ramps:
			var by: Vector2 = p - ramp.at
			var out: float = by.dot(ramp.way)
			if out >= -0.5 and out <= LEVEL * SLOPE and absf(by.dot(ramp.way.orthogonal())) <= ramp.half:
				y = maxf(y, top.y - maxf(out, 0.0) / SLOPE)
	return y


## Where a line of sight meets the ground, or INF.
func ground_on_ray(from: Vector3, way: Vector3) -> Vector3:
	if way.y > -0.002:
		return Vector3.INF
	if relief != null and from.y > 0.0:
		var at := maxf((relief.top - from.y) / way.y, 0.0)
		while from.y + way.y * at > 0.0:
			var p := from + way * at
			if relief.at(Vector2(p.x, p.z)) >= p.y:
				return p
			at += 0.5
	for i in range(_tops.size() - 1, -1, -1):
		var hit: Vector3 = from + way * ((from.y - _tops[i].y) / -way.y)
		if from.y > _tops[i].y and _tops[i].box.has_point(Vector2(hit.x, hit.z)) and Geometry2D.is_point_in_polygon(Vector2(hit.x, hit.z), _tops[i].line):
			return hit
	return from + way * (from.y / -way.y) if from.y > 0.0 else Vector3.INF


# --- What lies on the ground

func _shapes() -> RefCounted:
	var made := Shapes.new()
	made.ground = ground_at
	return made


func _lay(survey: Dictionary) -> void:
	var s := _shapes()
	var far := half + BEYOND
	s.area(PackedVector2Array([Vector2(-far, -far), Vector2(far, -far), Vector2(far, far), Vector2(-far, far)]), -0.4, _look.beyond)
	s.area(PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]), 0.0, _look.ground)
	if relief != null:
		_hills(s)
	for top in _tops:
		s.area(top.line, top.y, _look.ground.lightened(0.05))
		s.edge(top.line, top.low - 0.5, top.y, _look.cliff)
		for ramp in top.ramps:
			var a: Vector2 = ramp.at + ramp.way.orthogonal() * ramp.half
			var b: Vector2 = ramp.at - ramp.way.orthogonal() * ramp.half
			var down: Vector2 = ramp.way * LEVEL * SLOPE
			s.four(s.flat(a, top.y), s.flat(b, top.y), s.flat(b + down, top.low), s.flat(a + down, top.low), _look.road.lerp(_look.ground, 0.5))
			for side in [a, b]:
				s.face(s.flat(side, top.y), s.flat(side, top.low), s.flat(side + down, top.low), _look.cliff, Vector3(side.x - ramp.at.x, 0, side.y - ramp.at.y))
	var land: Dictionary = survey.country
	for river in land.get("rivers", {}).values():
		var line: PackedVector2Array = map_data.points_of("country.rivers", river)
		var wide: PackedFloat32Array = map_data.widths_of(river, line)
		if line.size() < 2:
			continue
		s.band(line, wide[0] + 5.0, 0.05, _look.ground.darkened(0.22), wide[-1] + 5.0)
		s.band(line, wide[0], 0.12, WATER, wide[-1])
	for field in land.get("fields", {}).values():
		var rows: PackedVector2Array = map_data.points_of("country.fields", field)
		if FIELDS.has(field.get("kind")) and rows.size() > 2:
			s.area(rows, 0.03, _look.ground.lerp(FIELDS[field.kind], 0.6))
			_rows(s, rows, _look.ground.lerp(FIELDS[field.kind].darkened(0.25), 0.75))
	for lake in land.get("lakes", {}).values():
		var edges := func(more: float) -> Array: return map_data.rim("country.lakes", lake, more)
		for edge in edges.call(3.0):
			s.area(edge, 0.05, _look.ground.darkened(0.22))
		for edge in edges.call(0.0):
			s.area(edge, 0.11, WATER.lerp(_look.ground, 0.55) if lake.get("kind") == "marsh" else WATER)
	for ford in fords:
		s.band(ford.line, ford.half * 2.0 + 14.0, 0.14, _look.road.lerp(_look.ground, 0.5))
		s.band(ford.line, ford.half * 2.0, 0.16, WATER.lerp(_look.road, 0.45))
	for road in land.get("roads", {}).values():
		s.band(map_data.points_of("country.roads", road), 6.0, 0.2, _look.road)
	for street in survey.get("streets", []):
		s.band(PackedVector2Array(street.points.map(map_data.point)), clampf(float(street.get("width", 5.0)), 2.0, 20.0), 0.24, _look.road)
	for bridge in survey.get("bridges", []):
		var way: Vector2 = map_data.direction(float(bridge.get("facing", 0.0)))
		s.box(Transform3D(Basis(Vector3.UP, -way.angle()), s.on(map_data.point(bridge.at), 0.45)), Vector3(34, 0.5, 8), BRIDGE)
	add_child(s.instance())


# --- Houses

## The houses of the map at these spots are gone, all others stand.
func without(spots: Array) -> void:
	var left := _all_houses.filter(func(house: Dictionary) -> bool:
		var box: Rect2 = map_data.footprint(house.merged({"kind": "house"}, false))
		return not spots.any(func(p: Vector2) -> bool: return box.has_point(p)))
	if left.size() == houses.size() and left == houses:
		return
	houses = left
	if is_instance_valid(_standing):
		_standing.free()
	_standing = _stand(houses, false)


func _stand(all: Array, guessed: bool) -> MeshInstance3D:
	if all.is_empty():
		return null
	var s := _shapes()
	for house in all:
		building(s, house, _look.roof, guessed)
	var made: MeshInstance3D = s.instance()
	add_child(made)
	return made


## One building in the words of a scenario. A guessed one is a pale box, so that nobody takes it for the real one.
func building(s: RefCounted, entry: Dictionary, roof: Color, guessed := false) -> void:
	var size: Vector2 = map_data.size_of(entry)
	if not map_data.is_point(entry.get("at")) or size == Vector2.ZERO or size.x > 200.0 or size.y > 200.0:
		return
	var kind := str(entry.get("kind", ""))
	var floors := clampi(int(entry.get("floors", 1)), 1, 16)
	var damage := clampf(float(entry.get("damage", 0.0)), 0.0, 100.0)
	var at := Transform3D(Basis(Vector3.UP, PI - deg_to_rad(map_data.facing_of(entry))), s.on(map_data.point(entry.at)))
	if damage >= 100.0:
		s.box(at.translated_local(Vector3(0, 0.6, 0)), Vector3(size.x, 1.2, size.y), RUBBLE)
		s.box(at.translated_local(Vector3(size.x * 0.12, 1.5, 0)), Vector3(size.x * 0.5, 1.0, size.y * 0.5), RUBBLE.darkened(0.1))
		return
	var tall: float = 8.0 if kind == "church" else floors * FLOOR
	if guessed:
		s.box(at.translated_local(Vector3(0, tall * 0.5, 0)), Vector3(size.x, tall, size.y), GUESS, GUESS.lightened(0.2))
		return
	var wall := Color(str(WALLS.get(kind, WALLS[""])))
	if kind == "block":
		# What is broken is missing at its left end.
		var whole := size.x * (1.0 - damage / 100.0)
		s.box(at.translated_local(Vector3((size.x - whole) * 0.5, tall * 0.5, 0)), Vector3(whole, tall, size.y), wall, wall.darkened(0.25))
		if damage > 0.0:
			s.box(at.translated_local(Vector3(-whole * 0.5, 0.9, 0)), Vector3(size.x - whole, 1.8, size.y), RUBBLE)
		_windows(s, at.translated_local(Vector3((size.x - whole) * 0.5, 0, 0)), Vector2(whole, size.y), floors, tall)
		return
	s.box(at.translated_local(Vector3(0, tall * 0.5, 0)), Vector3(size.x, tall, size.y), wall)
	_windows(s, at, size, 1 if kind == "church" else floors, tall)
	_roof(s, at.translated_local(Vector3(0, tall, 0)), size, roof, wall)
	if kind == "church":
		s.box(at.translated_local(Vector3(-size.x * 0.5, 8.0, 0)), Vector3(5, 16, 5), wall)
		_roof(s, at.translated_local(Vector3(-size.x * 0.5, 16.0, 0)), Vector2(5, 5), roof, wall)


func _roof(s: RefCounted, at: Transform3D, size: Vector2, colour: Color, wall: Color) -> void:
	if size.y > size.x:
		at = at * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
		size = Vector2(size.y, size.x)
	var x := size.x * 0.5 + 0.4
	var z := size.y * 0.5 + 0.4
	var top := z * 0.72
	for side: float in [-1.0, 1.0]:
		s.four(at * Vector3(-x, -0.1, z * side), at * Vector3(x, -0.1, z * side), at * Vector3(x, top, 0), at * Vector3(-x, top, 0), colour, at.basis * Vector3(0, 1, side))
		var end := size.x * 0.5 * side
		s.face(at * Vector3(end, 0, -size.y * 0.5), at * Vector3(end, 0, size.y * 0.5), at * Vector3(end, top - 0.3, 0), wall, at.basis * Vector3(side, 0, 0))


# Dark panes, and a door in the front.
func _windows(s: RefCounted, at: Transform3D, size: Vector2, floors: int, tall: float) -> void:
	for side: float in [-1.0, 1.0]:
		var count := clampi(int(size.x / 3.0), 1, 40)
		for floor_ in floors:
			for i in count:
				var x := (i + 0.5) / count * size.x - size.x * 0.5
				var door := side > 0.0 and floor_ == 0 and i == count / 2
				_pane(s, at, Vector3(x, floor_ * tall / floors + (1.05 if door else 1.6), (size.y * 0.5 + 0.04) * side), Vector3(0.5, 0, 0), 1.05 if door else 0.6, Vector3(0, 0, side))
		if size.y > 6.0:
			for floor_ in floors:
				_pane(s, at, Vector3((size.x * 0.5 + 0.04) * side, floor_ * tall / floors + 1.6, 0), Vector3(0, 0, 0.5), 0.6, Vector3(side, 0, 0))


func _pane(s: RefCounted, at: Transform3D, middle: Vector3, wide: Vector3, tall: float, out: Vector3) -> void:
	var up := Vector3(0, tall, 0)
	s.four(at * (middle - wide - up), at * (middle + wide - up), at * (middle + wide + up), at * (middle - wide + up), WINDOW, at.basis * out)


## The house of the map at this spot, or {}.
func house_at(p: Vector2) -> Dictionary:
	for house in houses:
		if map_data.footprint(house.merged({"kind": "house"}, false)).has_point(p):
			return house
	return {}


# The rows in a field, along its longest side.
func _rows(s: RefCounted, line: PackedVector2Array, colour: Color) -> void:
	var way := Vector2.ZERO
	for i in line.size():
		if (line[i] - line[i - 1]).length_squared() > way.length_squared():
			way = line[i] - line[i - 1]
	way = way.normalized()
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	var reach := box.size.length() * 0.5
	var gap := maxf(4.0, box.size.length() / 100.0)
	for i in int(reach * 2.0 / gap):
		var at := box.get_center() + way.orthogonal() * (i * gap - reach)
		for part in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([at - way * reach, at + way * reach]), line):
			if part.size() > 1:
				s.band(part, gap * 0.4, 0.05, colour)


func _hills(s: RefCounted) -> void:
	var w: int = relief.width
	var h: PackedFloat32Array = relief.heights
	var ways := {}               # number of a grid point -> [its normal, its colour]
	for k in relief.depth - 1:
		for x in w - 1:
			var i: int = k * w + x
			if maxf(maxf(h[i], h[i + 1]), maxf(h[i + w], h[i + w + 1])) <= 0.0:
				continue
			var corners := []
			var normals := []
			var colours := []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var n := i + step.y * w + step.x
				if not ways.has(n):
					ways[n] = _slope(n)
				corners.append(s.flat(relief.from + Vector2(x + step.x, k + step.y) * relief.CELL, h[n] + 0.02))
				normals.append(ways[n][0])
				colours.append(ways[n][1])
			s.soft(corners, normals, colours)


# Which way the ground looks at a grid point, and its colour: lighter towards the light and darker away from it, more than the
# light alone does, or a green hill on green land can't be told from the plain.
func _slope(n: int) -> Array:
	var w: int = relief.width
	var h: PackedFloat32Array = relief.heights
	var x := n % w
	var k := n / w
	var east: float = h[n + 1 if x < w - 1 else n] - h[n - 1 if x > 0 else n]
	var south: float = h[n + w if k < relief.depth - 1 else n] - h[n - w if k > 0 else n]
	var shade := clampf((east + south) * 0.08, -0.3, 0.1)
	return [Vector3(-east, 2.0 * relief.CELL, -south).normalized(), _look.ground.lightened(shade) if shade > 0.0 else _look.ground.darkened(-shade)]


# --- Trees

func _plant(survey: Dictionary) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var ways := []
	for road in survey.country.get("roads", {}).values():
		ways.append(map_data.points_of("country.roads", road))
	_trees = []
	_trees_near = {}
	_felled = {}
	var bare := []
	for field in survey.country.get("fields", {}).values():
		bare.append(map_data.points_of("country.fields", field))
	var spots := [[], []]
	var inside := Rect2(-half, -half, half * 2.0, half * 2.0)
	# A wide map may want more trees than there can be. Then every wood gets fewer, so that none stands without any.
	var wanted := 0.0
	for wood in survey.country.get("woods", {}).values():
		wanted += _area(map_data.points_of("country.woods", wood)) / TREE_ROOM * _density(wood)
	var share := minf(1.0, MOST_TREES * 0.97 / maxf(wanted, 1.0))
	for wood in survey.country.get("woods", {}).values():
		var line: PackedVector2Array = map_data.points_of("country.woods", wood)
		if line.size() < 3:
			continue
		var box: Rect2 = map_data.bounds_of("country.woods", wood)
		var near := ways.filter(func(w: PackedVector2Array) -> bool: return w.size() > 1 and map_data._around(w).grow(6.0).intersects(box))
		for i in mini(int(box.get_area() / TREE_ROOM * _density(wood) * share), MOST_TREES):
			var p := box.position + Vector2(dice.randf(), dice.randf()) * box.size
			if spots[0].size() + spots[1].size() < MOST_TREES and inside.has_point(p) and Geometry2D.is_point_in_polygon(p, line) \
					and not bare.any(func(f: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, f)) \
					and not near.any(func(w: PackedVector2Array) -> bool: return map_data.distance_to_line(w, p) < 5.5):
				spots[0 if dice.randf() < 0.55 else 1].append(p)
	for kind in 2:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _tree(kind == 0)
		many.instance_count = spots[kind].size()
		for i in spots[kind].size():
			var p: Vector2 = spots[kind][i]
			var size := dice.randf_range(0.75, 1.3)
			var stands := Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(size, size, size)), Vector3(p.x, ground_at(p), p.y))
			many.set_instance_transform(i, stands)
			_trees_near.get_or_add(Vector2i((p / SQUARE).floor()), []).append(_trees.size())
			_trees.append([many, i, p, stands])
		var made := MultiMeshInstance3D.new()
		made.multimesh = many
		add_child(made)


static func _density(wood: Dictionary) -> float:
	return clampf(float(wood.get("density", 70.0)), 0.0, 100.0) / 100.0


static func _area(line: PackedVector2Array) -> float:
	var twice := 0.0
	for i in line.size():
		twice += line[i - 1].cross(line[i])
	return absf(twice) * 0.5


## Takes away the trees inside these outlines and rectangles. All others stand (again).
func fell(outlines: Array, boxes: Array) -> void:
	var now := {}
	for line: PackedVector2Array in outlines:
		for i in _trees_in(map_data._around(line)):
			if Geometry2D.is_point_in_polygon(_trees[i][2], line):
				now[i] = true
	for box: Rect2 in boxes:
		for i in _trees_in(box):
			now[i] = true
	for i in _felled:
		if not now.has(i):
			_trees[i][0].set_instance_transform(_trees[i][1], _trees[i][3])
	for i in now:
		if not _felled.has(i):
			_trees[i][0].set_instance_transform(_trees[i][1], Transform3D(Basis().scaled(Vector3.ZERO), _trees[i][3].origin))
	_felled = now


func _trees_in(box: Rect2) -> Array:
	var out := []
	box = box.intersection(Rect2(-half, -half, half * 2.0, half * 2.0))
	if not box.has_area():
		return out
	var last := Vector2i((box.end / SQUARE).floor())
	for x in range(floori(box.position.x / SQUARE), last.x + 1):
		for y in range(floori(box.position.y / SQUARE), last.y + 1):
			out.append_array(_trees_near.get(Vector2i(x, y), []).filter(func(i: int) -> bool: return box.has_point(_trees[i][2])))
	return out


func _tree(pine: bool) -> ArrayMesh:
	var s := Shapes.new()
	s.box(Transform3D(Basis(), Vector3(0, 1.2, 0)), Vector3(0.35, 2.4, 0.35), Color("55463a"))
	if pine:
		for i in 3:
			_cone(s, 1.6 + i * 1.9, 4.6 + i * 1.9, 2.1 - i * 0.5, 0.0, _look.pine.lightened(0.07 * i))
	else:
		_cone(s, 2.2, 3.8, 1.2, 2.2, _look.leaf.darkened(0.15))
		_cone(s, 3.8, 6.0, 2.2, 1.7, _look.leaf)
		_cone(s, 6.0, 7.2, 1.7, 0.0, _look.leaf.lightened(0.1))
	return s.mesh()


static func _cone(s: RefCounted, low: float, high: float, wide: float, narrow: float, colour: Color) -> void:
	for i in 6:
		var a := Vector2.from_angle(TAU * i / 6.0)
		var b := Vector2.from_angle(TAU * (i + 1) / 6.0)
		s.four(s.flat(a * wide, low), s.flat(b * wide, low), s.flat(b * narrow, high), s.flat(a * narrow, high), colour, Vector3(a.x + b.x, 0.6, a.y + b.y))


# --- Light

func _light() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = _look.sky
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.72, 0.78, 0.88)
	air.ambient_light_energy = 0.3
	air.fog_enabled = true
	air.fog_light_color = _look.sky
	air.fog_density = 0.00035
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -130, 0)
	sun.light_energy = 0.42
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 420.0
	add_child(sun)
