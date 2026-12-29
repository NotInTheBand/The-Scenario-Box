extends RefCounted

const PAPER := Color("d6d1bd")
const INK := Color("2a2622")
const WATER := Color("8fb0bd")
const BANK := Color("5f8494")
const SHALLOW := Color("cfe0e0")
const WOOD := Color("a9b48c")
const TREE := Color("7d8f62")
const HIGH := [Color("cbbf9c"), Color("bdab82")]
const FIELDS := {"ploughed": Color("a08463"), "stubble": Color("d9c078"), "green": Color("9dbb70"), "sunflowers": Color("e3b93f"), "fallow": Color("b9b58a")}
const SLOPE := Color("8a7650")
const TOWN := Color("c4b8a2")
const ROAD := Color("f2ecd8")
const ROAD_EDGE := Color("85775c")
const HOUSE := Color("8b7d6e")
const BLUE := Color("1d4f91")
const RED := Color("a83226")
const MORE := [Color("3f7a2c"), Color("9a6a00"), Color("6f3f9c"), Color("12706e")]       # a third side and those after it
const CHOSEN := Color("ff7a1a")

# The land as Defilade's own small maps show it, in winter, autumn and the desert. The colours are ours, picked by eye.
const SEASONS := "WAD"                 # how a map code begins
const GROUND := [Color("e6e9ec"), Color("e7e4d8"), Color("ece3d0")]
const RAISED := [Color("cdd2d6"), Color("cdc9ba"), Color("d6c8ae")]
const FOREST := [Color("97a59a"), Color("8f9a76"), Color("b3a985")]
const WAY := Color("78736b")
const STREET := Color("9a958e")
const RIVER := Color("6988a5")
const ROCK := Color("a9a9ab")
const ROCK_LINE := Color("868689")
const ROOF := Color("434140")
const BAND := 0.09                     # from one height line to the next
const YARD := 7.0                      # metres of open ground around a plot

var map_data: RefCounted
var look: RefCounted            # the look of the screens, or null. It says whether the player wants our newer pictures
var sides := []
var waters := []                # the rivers, as map_data.waters gives them, for the fords
## Is the land drawn as on Defilade's own maps? If not, as a drawing on paper.
var game_look := true
var season := 1
## Enemies are known by their shape, too: signs get a point at each side, dots become diamonds. The player's wish (`shapes` in look.gd).
var shapes := false
var _trees := {}
var _relief := {}                      # what was worked out from the last few surveys
## A house of a survey -> the building that most likely stands on its plot.
var own_house := Callable()
var _shapes := {}
var _triangles := {}             # of a filled outline: hash -> [its points, the triangles]
var _hatch: ImageTexture


func season_of(code: Variant) -> int:
	var found := SEASONS.find(code[0]) if code is String and code != "" else -1
	return found if found >= 0 else 1


## The colour under everything.
func paper() -> Color:
	return GROUND[season] if game_look else PAPER


func side_colour(side: Variant) -> Color:
	var i := -1
	if side is String:
		i = ["own", "enemy"].find(side) if side in ["own", "enemy"] and not side in sides else sides.find(side)
	return INK if i < 0 else BLUE if i == 0 else RED if i == 1 else MORE[(i - 2) % MORE.size()]


## Does this side have a shape of its own? Never without the player's wish.
func is_pointed(side: Variant) -> bool:
	return shapes and not side_colour(side) in [BLUE, INK]


## Somebody seen from so far away that only a dot is left.
func dot(on: CanvasItem, at: Vector2, r: float, side: Variant) -> void:
	if is_pointed(side):
		on.draw_colored_polygon(diamond(at, r * 1.9), side_colour(side))
	else:
		on.draw_circle(at, r, side_colour(side), true, -1.0, true)


## What lies behind such a dot, `edge` pixels wider.
func dot_edge(on: CanvasItem, at: Vector2, r: float, edge: float, side: Variant, colour: Color) -> void:
	if is_pointed(side):
		on.draw_colored_polygon(diamond(at, r * 1.9 + edge * 1.4), colour)
	else:
		on.draw_circle(at, r + edge, colour, true, -1.0, true)


static func diamond(at: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])


## The edge of a sign, closed: a box, or for enemies with a point at each side.
static func frame(box: Rect2, pointed: bool) -> PackedVector2Array:
	var a := box.position
	var b := box.end
	var out := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), a])
	if pointed:
		var middle := box.get_center().y
		var far := box.size.y * POINT
		out = PackedVector2Array([a, Vector2(b.x, a.y), Vector2(b.x + far, middle), b, Vector2(a.x, b.y), Vector2(a.x - far, middle), a])
	return out


func place(points: PackedVector2Array, put: Transform2D) -> PackedVector2Array:
	return put * points


## The points of a thing of the land, and the box around them. Kept by what is in the entry, because a wood has dozens of points
## and a map hundreds of woods.
func shape(layer: String, entry: Dictionary) -> Array:
	var key := [layer, entry.hash()]
	if not _shapes.has(key):
		if _shapes.size() > 4000:
			_shapes.clear()
		_shapes[key] = [map_data.points_of(layer, entry), map_data.bounds_of(layer, entry)]
	return _shapes[key]


func draw(on: CanvasItem, layer: String, entry: Dictionary, put: Transform2D, look := "") -> void:
	var points: PackedVector2Array = shape(layer, entry)[0] if layer.begins_with("country.") else map_data.points_of(layer, entry)
	if points.is_empty():
		return
	var line := place(points, put)
	var s := put.get_scale().x
	var alpha := 0.55 if look == "ghost" else 1.0
	if line.size() < 2 and map_data.shape_of(layer, entry) in ["line", "area"] and not layer in map_data.BRUSHED:
		# Half a line can come from a damaged file. It has to be seen to be mended.
		on.draw_circle(line[0], 5.0, Color(RED, alpha), true, -1, true)
		return
	match layer:
		"works": _work(on, entry, line, s, alpha)
		"buildings": _building(on, entry, put, alpha)
		"changes": _change(on, entry, put, alpha)
		"props": _prop(on, entry, line, s, alpha)
		"houses": pass              # one of the map that is chosen. It is drawn with the land
		"craters": _crater(on, line[0], maxf(_number(entry.get("radius"), 3.0) * s, 3.0), alpha)
		"country.towns": _town(on, entry, line[0], s, alpha)
		"country.roads": _road(on, line, maxf(_number(entry.get("width"), 7.0) * s, 2.4), alpha)
		"country.rivers":
			_river(on, line, map_data.widths_of(entry, points), s, alpha)
			_banks(on, entry, points, put, alpha)
		"country.fords": _ford(on, entry, line[0], put, alpha)
		"country.woods": _wood(on, entry, points, line, put, alpha)
		"country.plateaus": _plateau(on, entry, line, put, alpha)
		"country.hills": _hill(on, entry, points, put, alpha)
		"country.fields": _field(on, entry, points, line, put, alpha)
		"country.lakes": _lake(on, entry, put, alpha)
		"country.starts": _start(on, entry, line[0], s, alpha)
		"places": _place(on, entry, line, s, alpha)
		"groups": group(on, entry, line[0], s, alpha)
		_:
			on.draw_circle(line[0], 5.0, Color(INK, alpha), true, -1, true)



func _town(on: CanvasItem, entry: Dictionary, at: Vector2, s: float, alpha: float) -> void:
	var r := _number(entry.get("radius"), 60.0) * s
	if game_look:
		on.draw_circle(at, r, Color(GROUND[season].lightened(0.4), 0.8 * alpha), true, -1, true)
		_dashed_circle(on, at, r, Color(STREET, alpha))
		if r > 12.0:
			town_plan(on, at, r * 0.8, str(entry.get("kind", "town")), 0.45 * alpha)
		return
	on.draw_circle(at, r, Color(TOWN, 0.75 * alpha), true, -1, true)
	if str(entry.get("kind")) == "industry":
		on.draw_arc(at, r - 2.0, 0, TAU, 64, Color(HOUSE, 0.5 * alpha), 4.0, true)


## How such a town looks in general: a few houses along a street, blocks between streets, or large halls. Which houses it really gets,
## only the game knows.
func town_plan(on: CanvasItem, at: Vector2, r: float, kind: String, alpha: float) -> void:
	var rows: int = 2 if kind == "industry" else 4
	var step := r * 2.0 / rows
	var street := Color(STREET, alpha)
	var wide := maxf(r * 0.09, 1.0)
	for i in range(1, rows):
		if kind == "town" and i != 2:
			continue
		var by := -r + step * i
		on.draw_line(at + Vector2(by, -r), at + Vector2(by, r), street, wide)
		on.draw_line(at + Vector2(-r, by), at + Vector2(r, by), street, wide)
	for x in rows:
		for z in rows:
			if kind == "town" and x in [0, 3] and z in [0, 3]:
				continue
			var middle := at + Vector2(-r + step * (x + 0.5), -r + step * (z + 0.5))
			var size := Vector2(step, step) * (0.62 if kind != "town" else 0.5)
			if kind == "industry":
				size = Vector2(step * 0.72, step * 0.4)
			on.draw_rect(Rect2(middle - size * 0.5, size), Color(ROOF if game_look else HOUSE, alpha))


func town_edge(on: CanvasItem, at: Vector2, r: float, colour: Color) -> void:
	_dashed_circle(on, at, r, colour)


func _road(on: CanvasItem, line: PackedVector2Array, wide: float, alpha: float) -> void:
	if line.size() < 2:
		return
	if game_look:
		road_edge(on, line, wide, alpha)
		road_middle(on, line, wide, alpha)
		return
	on.draw_polyline(line, Color(ROAD_EDGE, alpha), wide + 2.0, true)
	_joints(on, line, (wide + 2.0) * 0.5, Color(ROAD_EDGE, alpha))
	on.draw_polyline(line, Color(ROAD, alpha), wide, true)
	_joints(on, line, wide * 0.5, Color(ROAD, alpha))


# All edges are drawn before the first road, so that none cuts through another road where they meet.
func road_edge(on: CanvasItem, line: PackedVector2Array, wide: float, alpha := 1.0) -> void:
	on.draw_polyline(line, Color(GROUND[season].lightened(0.35), alpha), wide + 2.4, true)
	_joints(on, line, wide * 0.5 + 1.2, Color(GROUND[season].lightened(0.35), alpha))


func road_middle(on: CanvasItem, line: PackedVector2Array, wide: float, alpha := 1.0) -> void:
	on.draw_polyline(line, Color(WAY, alpha), wide, true)
	_joints(on, line, wide * 0.5, Color(WAY, alpha))


func road_width(entry: Dictionary, s: float) -> float:
	return maxf(_number(entry.get("width"), 7.0) * s, 2.0)


func _river(on: CanvasItem, line: PackedVector2Array, widths: PackedFloat32Array, s: float, alpha: float) -> void:
	if line.size() < 2:
		return
	var wide := maxf(widths[0] * s, 2.5)
	if absf(widths[0] - widths[-1]) > 0.1:
		if not game_look:
			_water(on, line, widths, s, 1.25, Color(BANK, alpha))
		_water(on, line, widths, s, 0.0, Color(RIVER if game_look else WATER, alpha))
		if alpha == 1.0 and wide > 9.0:
			_flow(on, line, Color(RIVER.lightened(0.3), 0.75) if game_look else Color(BANK, 0.8))
		return
	if game_look:
		on.draw_polyline(line, Color(RIVER, alpha), wide, true)
		_joints(on, line, wide * 0.5, Color(RIVER, alpha))
		if alpha == 1.0 and wide > 9.0:
			_flow(on, line, Color(RIVER.lightened(0.3), 0.75))
		return
	on.draw_polyline(line, Color(BANK, alpha), wide + 2.5, true)
	_joints(on, line, (wide + 2.5) * 0.5, Color(BANK, alpha))
	on.draw_polyline(line, Color(WATER, alpha), wide, true)
	_joints(on, line, wide * 0.5, Color(WATER, alpha))
	if alpha == 1.0 and wide > 9.0:
		_flow(on, line, Color(BANK, 0.8))


# Water that isn't as wide everywhere, `more` pixels wider on both sides.
func _water(on: CanvasItem, line: PackedVector2Array, widths: PackedFloat32Array, s: float, more: float, colour: Color) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in line.size():
		var before := (line[i] - line[maxi(i - 1, 0)]).normalized()
		var after := (line[mini(i + 1, line.size() - 1)] - line[i]).normalized()
		var way := (before + after).normalized() if (before + after).length() > 0.01 else after
		var bend := maxf(way.dot(after if i == 0 else before), 0.5)
		var side := way.orthogonal() * (maxf(widths[i] * s, 2.5) * 0.5 + more) / bend
		left.append(line[i] + side)
		right.append(line[i] - side)
	for i in range(1, line.size()):
		for half in [[left[i - 1], right[i - 1], right[i]], [left[i - 1], right[i], left[i]]]:
			if absf((half[1] - half[0]).cross(half[2] - half[0])) > 0.01:
				on.draw_colored_polygon(PackedVector2Array(half), colour)


# Small arrows that show which way the water runs.
func _flow(on: CanvasItem, line: PackedVector2Array, colour: Color) -> void:
	_along(line, 90.0, func(at: Vector2, way: Vector2) -> void:
		var side := way.orthogonal() * 3.2
		on.draw_polyline(PackedVector2Array([at - way * 4.0 + side, at + way * 3.0, at - way * 4.0 - side]), colour, 1.3, true))


## The ford an entry makes, as format/fords.gd finds it, or {} if there is no river near it.
func ford_of(entry: Dictionary) -> Dictionary:
	var found: Array = map_data.fords.find({"it": entry}, waters) if map_data.fords != null else []
	return found[0] if not found.is_empty() else {}


## The two ends of a ford, across the river and up both banks.
func ford_edges(ford: Dictionary) -> Array:
	var line: PackedVector2Array = ford.line
	var a: Vector2 = (line[1] - line[0]).normalized().orthogonal() * (ford.half + 8.0)
	var b: Vector2 = (line[-1] - line[-2]).normalized().orthogonal() * (ford.half + 8.0)
	return [PackedVector2Array([line[0] - a, line[0] + a]), PackedVector2Array([line[-1] - b, line[-1] + b])]


func _ford(on: CanvasItem, entry: Dictionary, at: Vector2, put: Transform2D, alpha: float) -> void:
	var ford := ford_of(entry)
	if ford.is_empty():
		on.draw_circle(at, 7.0, Color(RED, alpha), false, 2.0, true)
		on.draw_line(at + Vector2(-5, 5), at + Vector2(5, -5), Color(RED, alpha), 2.0, true)
		return
	var s := put.get_scale().x
	var wide := maxf(ford.half * 2.0 * s, 4.0)
	var line: PackedVector2Array = put * ford.line
	var ends := ford_edges(ford)
	var land := PackedVector2Array([ends[0][0], ends[0][1], ends[1][1], ends[1][0]])
	on.draw_colored_polygon(put * land, Color(ROAD, 0.7 * alpha))
	on.draw_polyline(line, Color(SHALLOW, alpha), wide, true)
	for edge in ends:
		on.draw_polyline(put * edge, Color(BANK, alpha), 1.4, true)
	# Dots across, like stepping stones, so that it can't be taken for a bridge.
	var way: Array = map_data.fords.way(ford, 4.0)
	var steps := clampi(int(way[0].distance_to(way[1]) * s / 7.0), 2, 12)
	for i in steps + 1:
		on.draw_circle(put * way[0].lerp(way[1], float(i) / steps), 1.6, Color(BANK, alpha), true, -1, true)


func _joints(on: CanvasItem, line: PackedVector2Array, r: float, colour: Color) -> void:
	if r < 2.5 or colour.a < 1.0:
		return
	for i in range(1, line.size() - 1):
		on.draw_circle(line[i], r, colour, true, -1, true)


func _wood(on: CanvasItem, entry: Dictionary, points: PackedVector2Array, line: PackedVector2Array, put: Transform2D, alpha: float) -> void:
	var s := put.get_scale().x
	var density := _number(entry.get("density"), 60.0)
	var tree_colour := Color(TREE, 0.62 * alpha)
	if game_look:
		_fill(on, points, line, Color(GROUND[season].lerp(FOREST[season], lerpf(0.55, 1.0, clampf(density, 0.0, 100.0) / 100.0)), alpha))
		# Single trees only where there is room to see them.
		tree_colour = Color(FOREST[season].darkened(0.22), smoothstep(0.7, 1.6, s) * 0.55 * alpha)
		if tree_colour.a < 0.02:
			return
	else:
		_fill(on, points, line, Color(WOOD, 0.85 * alpha))
		_outline(on, line, Color(TREE, alpha), 1.4)
		if s < 0.18:
			return
	for tree in _trees_in(points, density):
		on.draw_circle(put * Vector2(tree.x, tree.y), maxf(tree.z * s, 1.2), tree_colour, true, -1, true)


# A field: its colour, and rows along its longest side. A kind that nobody knows is only an outline.
func _field(on: CanvasItem, entry: Dictionary, points: PackedVector2Array, line: PackedVector2Array, put: Transform2D, alpha: float) -> void:
	var kind := str(entry.get("kind"))
	var ground := paper()
	if not FIELDS.has(kind):
		_fill(on, points, line, Color(ground, alpha))
		_dashes(on, _closed(line), Color(TREE, 0.8 * alpha), 1.4, 5.0, 4.0)
		return
	_fill(on, points, line, Color(ground.lerp(FIELDS[kind], 0.55), alpha))
	_outline(on, line, Color(FIELDS[kind].darkened(0.2), 0.7 * alpha), 1.2)
	var s := put.get_scale().x
	var way := Vector2.RIGHT
	for i in points.size():
		if (points[i] - points[i - 1]).length() > way.length() + 0.01:
			way = points[i] - points[i - 1]
	way = way.normalized()
	var across := way.orthogonal()
	var box: Rect2 = map_data.bounds_of("country.fields", entry)
	var gap := maxf(maxf(6.0, 5.0 / s), box.size.length() / 120.0)
	var reach := box.size.length() * 0.5
	var middle := box.get_center()
	var first: float = snappedf(middle.dot(across) - reach, gap) - middle.dot(across)
	var rows := PackedVector2Array()
	for i in int(reach * 2.0 / gap) + 1:
		var at := middle + across * (first + i * gap)
		for part in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([at - way * reach, at + way * reach]), points):
			if part.size() > 1:
				rows.append(put * part[0])
				rows.append(put * part[-1])
	if not rows.is_empty():
		on.draw_multiline(rows, Color(FIELDS[kind].darkened(0.25), 0.5 * alpha), 1.0, true)


static func _closed(line: PackedVector2Array) -> PackedVector2Array:
	var out := line.duplicate()
	out.append(line[0])
	return out


func _trees_in(points: PackedVector2Array, density: float) -> PackedVector3Array:
	var key := hash([points, density])
	if _trees.has(key):
		return _trees[key]
	if _trees.size() > 1000:
		_trees.clear()
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	# A spacing that gives a small wood its trees and keeps a large one affordable.
	var step := maxf(lerpf(17.0, 9.0, clampf(density, 0, 100) / 100.0), sqrt(box.get_area() / 420.0))
	var out := PackedVector3Array()
	var dice := RandomNumberGenerator.new()
	dice.seed = key
	var y := box.position.y
	while y < box.end.y:
		var x := box.position.x
		while x < box.end.x:
			var p := Vector2(x + dice.randf() * step, y + dice.randf() * step)
			if Geometry2D.is_point_in_polygon(p, points):
				out.append(Vector3(p.x, p.y, dice.randf_range(0.2, 0.34) * step))
			x += step
		y += step
	_trees[key] = out
	return out


func _plateau(on: CanvasItem, entry: Dictionary, line: PackedVector2Array, put: Transform2D, alpha: float) -> void:
	var level := clampi(int(_number(entry.get("level"), 1.0)), 1, 2)
	var edge := SLOPE
	if game_look:
		_fill(on, shape("country.plateaus", entry)[0], line, Color(ROCK.darkened(0.08 * (level - 1)), alpha))
		_hatched(on, line, put.origin, Color(ROCK_LINE, alpha))
		edge = ROCK_LINE
	else:
		_fill(on, shape("country.plateaus", entry)[0], line, Color(HIGH[level - 1], 0.9 * alpha))
	_outline(on, line, Color(edge, alpha), 1.6 if not game_look else 1.0)
	var ramps := []
	var s := put.get_scale().x
	for ramp in entry.get("ramps", []) if entry.get("ramps") is Array else []:
		if ramp is Dictionary and is_point(ramp.get("at")):
			ramps.append([put * Vector2(ramp.at[0], ramp.at[1]), _number(ramp.get("width"), 14.0) * s * 0.5])
	var around := line.duplicate()
	around.append(line[0])
	var turn := -1.0 if Geometry2D.is_polygon_clockwise(line) else 1.0
	if not game_look or s > 1.0:
		_along(around, 7.0, func(at: Vector2, way: Vector2) -> void:
			for ramp in ramps:
				if at.distance_to(ramp[0]) < ramp[1]:
					return
			on.draw_line(at, at + way.orthogonal() * turn * (7.0 if level == 1 else 10.0), Color(edge, 0.8 * alpha), 1.2, true))
	for ramp in ramps:
		on.draw_circle(ramp[0], maxf(ramp[1], 4.0 if not game_look else 2.5), Color(ROAD if not game_look else paper(), 0.9 * alpha), true, -1, true)
		on.draw_arc(ramp[0], maxf(ramp[1], 4.0 if not game_look else 2.5), 0, TAU, 24, Color(edge, alpha), 1.2, true)


# Where nobody works out the shape, such as in a small picture: rings that say "high" or, for a hollow, "deep".
func _hill(on: CanvasItem, entry: Dictionary, points: PackedVector2Array, put: Transform2D, alpha: float) -> void:
	var deep := str(entry.get("kind")) == "hollow"
	for share in [1.0, 0.66, 0.33]:
		for edge in hill_edges("country.hills", entry, share):
			var line: PackedVector2Array = put * edge
			if line.size() > 3:
				if not Geometry2D.triangulate_polygon(line.slice(0, -1)).is_empty():
					on.draw_colored_polygon(line.slice(0, -1), Color(PAPER.lightened(0.25) if deep else HIGH[1], 0.4 * alpha))
				on.draw_polyline(line, Color(SLOPE, 0.8 * alpha), 1.3, true)
	if deep:
		return
	var top: Vector2 = put * points[points.size() / 2]
	on.draw_circle(top, 2.0, Color(SLOPE, alpha), true, -1, true)


## Closed lines around what a brush drew, at a share of the way from its middle to its edge.
func hill_edges(layer: String, entry: Dictionary, share: float) -> Array:
	return map_data.rim(layer, entry, 0.0, share).map(func(edge: PackedVector2Array) -> PackedVector2Array:
		edge.append(edge[0])
		return edge)


# Standing water. A marsh is the same with ground showing through, and reeds.
func _lake(on: CanvasItem, entry: Dictionary, put: Transform2D, alpha: float) -> void:
	var is_marsh := str(entry.get("kind")) == "marsh"
	var water: Color = RIVER if game_look else WATER
	var shore: Color = GROUND[season].lightened(0.35) if game_look else BANK
	var fill := water.lerp(paper(), 0.55) if is_marsh else water
	var all: Array = map_data.rim("country.lakes", entry)
	for rim: PackedVector2Array in all:
		var edge: PackedVector2Array = put * rim
		if Geometry2D.is_polygon_clockwise(rim) != Geometry2D.is_polygon_clockwise(all[0]):
			_fill(on, rim, edge, Color(paper(), alpha))        # an island, where the line comes round again
		else:
			_fill(on, rim, edge, Color(fill, alpha))
		edge.append(edge[0])
		on.draw_polyline(edge, Color(shore, alpha), 2.0, true)
	var s := put.get_scale().x
	if not is_marsh or all.is_empty():
		return
	# The marks stand still on the land while the marsh is drawn or moved over them.
	var gap := maxf(24.0, 16.0 / s)
	var box: Rect2 = map_data.bounds_of("country.lakes", entry)
	gap = maxf(gap, sqrt(box.get_area() / 400.0))
	var line: PackedVector2Array = map_data.points_of("country.lakes", entry)
	var reach: float = map_data.width_of("country.lakes", entry) * 0.5 - minf(6.0, gap * 0.3)
	var colour := Color(water.darkened(0.35), 0.8 * alpha)
	for z in range(floori(box.position.y / gap), ceili(box.end.y / gap) + 1):
		for x in range(floori(box.position.x / gap), ceili(box.end.x / gap) + 1):
			var p := Vector2(x + (0.5 if posmod(z, 2) == 1 else 0.0), z) * gap
			if map_data.distance_to_line(line, p) > reach:
				continue
			var at := put * p
			on.draw_line(at + Vector2(-5, 2), at + Vector2(5, 2), colour, 1.2, true)
			for way in [-3.0, 0.0, 3.0]:
				on.draw_line(at + Vector2(way * 0.6, 2), at + Vector2(way, -4 + absf(way) * 0.5), colour, 1.2, true)


func _hatched(on: CanvasItem, line: PackedVector2Array, from: Vector2, colour: Color) -> void:
	if line.size() < 3 or Geometry2D.triangulate_polygon(line).is_empty():
		return
	if _hatch == null:
		var tile := Image.create(8, 8, false, Image.FORMAT_LA8)
		for y in 8:
			for x in 8:
				var off := posmod(x + y, 8)
				tile.set_pixel(x, y, Color(1, 1, 1, [1.0, 0.45, 0.0, 0.0, 0.0, 0.0, 0.0, 0.45][off]))
		_hatch = ImageTexture.create_from_image(tile)
	var uvs := PackedVector2Array()
	for p in line:
		uvs.append((p - from) / 8.0)
	on.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	on.draw_colored_polygon(line, colour, uvs, _hatch)


func _start(on: CanvasItem, entry: Dictionary, at: Vector2, s: float, alpha: float) -> void:
	var colour := Color(side_colour(entry.get("side")), alpha)
	if game_look:
		var up := -1.0 if colour.r > colour.b and colour.r > 0.4 else 1.0
		var small := clampf(s * 1.6 + 0.25, 0.35, 1.0)
		for big in [[16.0, Color(0.97, 0.97, 0.96, alpha)], [12.5, colour]]:
			big[0] *= small
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -up * big[0]), at + Vector2(big[0], up * big[0] * 0.72), at + Vector2(-big[0], up * big[0] * 0.72)]), big[1])
		return
	on.draw_circle(at, 4.0, colour, true, -1, true)
	on.draw_line(at, at + Vector2(0, -26), colour, 2.0, true)
	on.draw_colored_polygon(PackedVector2Array([at + Vector2(1, -26), at + Vector2(20, -21), at + Vector2(1, -14)]), colour)


## `houses_`: only these of its houses, because others may be gone. All without it.
func survey(on: CanvasItem, survey_: Dictionary, put: Transform2D, seen: Rect2, fade := 1.0, houses_: Variant = null) -> void:
	var s := put.get_scale().x
	var houses := _list(houses_ if houses_ is Array else survey_.get("houses")).filter(func(h: Dictionary) -> bool: return is_point(h.get("at")) and seen.has_point(Vector2(h.at[0], h.at[1])))
	if game_look:
		var open := Color(GROUND[season].lightened(0.4), fade)
		for ground in _list(survey_.get("grounds")):
			if ground.get("kind") == "garden":
				continue
			var area: Rect2 = map_data.footprint(ground)
			on.draw_rect(put * area.grow(YARD), open)
		if s >= 0.12:
			for house in houses:
				on.draw_rect(put * map_data.footprint(house).grow(YARD), open)
	for street in _list(survey_.get("streets")):
		var points := points_in(street.get("points"))
		if points.size() > 1:
			on.draw_polyline(put * points, Color(STREET if game_look else ROAD, (1.0 if game_look else 0.95) * fade), maxf(_number(street.get("width"), 6.0) * s, 1.2), true)
	for bridge in _list(survey_.get("bridges")):
		if is_point(bridge.get("at")) and (not game_look or s > 0.35):
			var at: Vector2 = put * Vector2(bridge.at[0], bridge.at[1])
			var way := Vector2.UP.rotated(deg_to_rad(_number(bridge.get("facing"), 0.0)))
			var side := way.orthogonal() * maxf(5.0 * s, 4.0)
			for d in [-1.0, 1.0]:
				var a: Vector2 = at + side * d
				var long := way * maxf(14.0 * s, 7.0)
				on.draw_polyline(PackedVector2Array([a - long + side * d * 0.6, a - long * 0.7, a + long * 0.7, a + long + side * d * 0.6]), Color(INK, fade), 1.6, true)
	if s < 0.12:
		return
	for house in houses:
		var box: Rect2 = put * (map_data.footprint(house) if not game_look else roof_of(house))
		on.draw_rect(box, Color(HOUSE if not game_look else ROOF, fade))
		if s > 0.5 and not game_look:
			on.draw_rect(box, Color(INK, 0.45 * fade), false, 1.0)


## A survey gives whole plots. On Defilade's maps the house stands small in the middle of its own.
func roof_of(house: Dictionary) -> Rect2:
	var plot: Rect2 = map_data.footprint(house)
	if house.get("kind") == "block":
		return plot
	if own_house.is_valid():
		var key := ["house", house.hash()]
		if not _shapes.has(key):
			_shapes[key] = map_data.footprint(own_house.call(house))
		return _shapes[key]
	var size := plot.size.min(Vector2(12, 9))
	return Rect2(plot.get_center() - size * 0.5, size)


# --- Height lines, as the game's maps have them --------------------------------------------------

## The shade of the land and its height lines. A survey without them, such as one of our own land, stays plain.
func relief(on: CanvasItem, survey_: Dictionary, put: Transform2D, seen: Rect2) -> void:
	var half := _number(survey_.get("half"), 0.0)
	var one := _relief_in(survey_)
	if one.is_empty() or half <= 0.0:
		return
	if not one.pictures.has(season):
		one.pictures[season] = _shade(one)
	on.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	on.draw_texture_rect(one.pictures[season], put * Rect2(-half, -half, half * 2.0, half * 2.0), false)
	var wide := clampf(half * put.get_scale().x / one.across, 1.2, 4.0)
	var to := put * Transform2D(0.0, Vector2(half, half), 0.0, Vector2.ZERO)
	var view := Rect2(seen.position / half, seen.size / half)
	for line in one.lines:
		if view.intersects(line[1]):
			on.draw_polyline(to * line[0], Color(RAISED[season].darkened(0.12), 0.3), wide, true)


func _relief_in(survey_: Dictionary) -> Dictionary:
	var from: Variant = survey_.get("relief")
	if not from is String or from.length() > 40000:
		return {}
	var key := hash(from)
	if not _relief.has(key):
		var heights := Marshalls.base64_to_raw(from) if from != "" else PackedByteArray()
		var across := int(sqrt(heights.size()))
		if _relief.size() > 7:
			_relief.clear()
		_relief[key] = {} if across < 8 or across * across != heights.size() else \
			{"across": across, "heights": heights, "lines": height_lines(heights, across), "pictures": {}}
	return _relief[key]


func _shade(one: Dictionary) -> ImageTexture:
	var image := Image.create(one.across, one.across, false, Image.FORMAT_RGB8)
	for i in one.heights.size():
		var high := pow(clampf((one.heights[i] / 255.0 - 0.25) / 0.75, 0.0, 1.0), 1.3)
		image.set_pixel(i % one.across, i / one.across, GROUND[season].lerp(RAISED[season], high * 0.9))
	image.resize(384, 384, Image.INTERPOLATE_CUBIC)
	return ImageTexture.create_from_image(image)


## The lines between one height and the next: [[points from -1 to 1, the box around them], ...].
static func height_lines(heights: PackedByteArray, across: int) -> Array:
	var spots := {}                    # an edge of the grid, with its step -> where the line crosses it
	var ways := {}                     # the same -> the crossings beside it, one or two
	var every := across * across * 2
	for y in across - 1:
		for x in across - 1:
			var i := y * across + x
			var a := heights[i] / 255.0
			var b := heights[i + 1] / 255.0
			var c := heights[i + across + 1] / 255.0
			var d := heights[i + across] / 255.0
			for step in range(floori(minf(minf(a, b), minf(c, d)) / BAND) + 1, floori(maxf(maxf(a, b), maxf(c, d)) / BAND) + 1):
				var level := step * BAND
				var crossed := []
				# Top, right, bottom, left. An edge has the same number in both of its cells.
				if (a >= level) != (b >= level):
					crossed.append(step * every + i * 2)
					spots[crossed[-1]] = Vector2(x + (level - a) / (b - a), y)
				if (b >= level) != (c >= level):
					crossed.append(step * every + (i + 1) * 2 + 1)
					spots[crossed[-1]] = Vector2(x + 1, y + (level - b) / (c - b))
				if (d >= level) != (c >= level):
					crossed.append(step * every + (i + across) * 2)
					spots[crossed[-1]] = Vector2(x + (level - d) / (c - d), y + 1)
				if (a >= level) != (d >= level):
					crossed.append(step * every + i * 2 + 1)
					spots[crossed[-1]] = Vector2(x, y + (level - a) / (d - a))
				for n in range(0, crossed.size() - 1, 2):
					ways.get_or_add(crossed[n], []).append(crossed[n + 1])
					ways.get_or_add(crossed[n + 1], []).append(crossed[n])
	var out := []
	# Open lines first, from one of their ends. What is left are rings.
	for ends in [1, 2]:
		for start in ways.keys():
			if not ways.has(start) or ways[start].size() != ends:
				continue
			var line := PackedVector2Array()
			var here: int = start
			while ways.has(here):
				line.append((spots[here] + Vector2(0.5, 0.5)) * 2.0 / across - Vector2.ONE)
				var beside_: Array = ways[here]
				ways.erase(here)
				for next in beside_:
					if ways.has(next):
						here = next
						break
			if ends == 2:
				line.append(line[0])
			if line.size() > 1:
				var box := Rect2(line[0], Vector2.ZERO)
				for p in line:
					box = box.expand(p)
				out.append([line, box.grow(0.001)])
	return out


func _work(on: CanvasItem, entry: Dictionary, line: PackedVector2Array, s: float, alpha: float) -> void:
	var colour := Color(side_colour(entry.get("side")), alpha)
	var facing := deg_to_rad(map_data.facing_of(entry))
	var ahead := Vector2(sin(facing), -cos(facing))
	# Signs grow a little when somebody comes closer, but they never vanish.
	var big := clampf(s * 1.6, 3.2, 9.0)
	var kind := str(entry.get("kind", ""))
	match kind:
		"trench":
			line = _shaped(line, big * 1.6, str(entry.get("shape")))
			_teeth(on, line, ahead, big, colour)
		"comm_trench":
			line = _shaped(line, big * 1.6, str(entry.get("shape")))
			on.draw_polyline(line, colour, 2.2, true)
		"sap":
			_dashes(on, line, colour, 2.2, 9.0, 5.0)
		"ditch":
			on.draw_polyline(line, colour, 2.0, true)
			_along(line, big * 2.6, func(at: Vector2, way: Vector2) -> void:
				var out := way.orthogonal()
				on.draw_colored_polygon(PackedVector2Array([at - way * big * 0.8, at + way * big * 0.8, at + out * big * 1.1]), colour))
		"wire":
			on.draw_polyline(line, Color(colour, 0.5 * alpha), 1.0, true)
			_along(line, big * 2.0, func(at: Vector2, way: Vector2) -> void:
				for d in [Vector2(0.6, 0.6), Vector2(0.6, -0.6)]:
					var leg: Vector2 = (way * d.x + way.orthogonal() * d.y) * big
					on.draw_line(at - leg, at + leg, colour, 1.5, true))
		"mines":
			var rows := clampi(int(_number(entry.get("rows"), 2.0)), 1, 5)
			on.draw_polyline(line, Color(colour, 0.35 * alpha), 1.0, true)
			for row in rows:
				var back := -ahead * maxf(4.0 * s, big * 1.3) * row
				var shifted := PackedVector2Array()
				for p in line:
					shifted.append(p + back)
				_along(shifted, big * 2.2, func(at: Vector2, _way: Vector2) -> void:
					on.draw_circle(at, big * 0.42, colour, true, -1, true))
		"tank_traps":
			_along(line, big * 2.2, func(at: Vector2, _way: Vector2) -> void:
				var up := Vector2(0, -big * 0.9)
				on.draw_polyline(PackedVector2Array([at + up, at + up.rotated(TAU / 3), at - up.rotated(TAU / 6), at + up]), colour, 1.5, true))
		"wall":
			on.draw_polyline(line, colour, 6.0, true)
			on.draw_polyline(line, Color(PAPER, alpha), 2.6, true)
		"sandbags":
			for i in 3:
				on.draw_arc(line[0] + Vector2((i - 1) * big * 0.95, big * 0.35), big * 0.5, -PI, 0, 8, colour, 1.9, true)
			for i in 2:
				on.draw_arc(line[0] + Vector2((i - 0.5) * big * 0.95, -big * 0.2), big * 0.5, -PI, 0, 8, colour, 1.9, true)
		"net":
			_dashes(on, line, colour, 1.4, 3.0, 3.0)
			_along(line, big * 2.4, func(at: Vector2, way: Vector2) -> void:
				var across := way.orthogonal() * big
				on.draw_polyline(PackedVector2Array([at - way * big, at + across, at + way * big, at - across, at - way * big]), colour, 1.2, true))
		"foxhole":
			on.draw_arc(line[0], big, facing - PI, facing, 14, colour, 2.4, true)
		"dugout":
			var side := ahead.orthogonal()
			var c := line[0]
			on.draw_colored_polygon(PackedVector2Array([c + (ahead + side) * big, c + (ahead - side) * big, c - (ahead + side) * big, c + (side - ahead) * big]), Color(colour, 0.35 * alpha))
			on.draw_polyline(PackedVector2Array([c - (ahead - side) * big, c + (ahead + side) * big, c + (ahead - side) * big, c - (ahead + side) * big]), colour, 2.2, true)
		"gun_nest":
			var c := line[0]
			var side := ahead.orthogonal()
			on.draw_arc(c, big * 1.1, facing - PI, facing, 16, colour, 2.4, true)
			on.draw_line(c - ahead * big * 0.6, c + ahead * big * 2.5, colour, 2.0, true)
			on.draw_polyline(PackedVector2Array([c + ahead * big * 1.7 + side * big * 0.6, c + ahead * big * 2.5, c + ahead * big * 1.7 - side * big * 0.6]), colour, 2.0, true)
		_:
			on.draw_polyline(line, colour, 2.0, true) if line.size() > 1 else on.draw_circle(line[0], 5.0, colour, true, -1, true)


func _teeth(on: CanvasItem, line: PackedVector2Array, ahead: Vector2, big: float, colour: Color) -> void:
	var out := PackedVector2Array()
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var long := a.distance_to(b)
		if long < 0.5:
			continue
		var way := (b - a) / long
		var up := way.orthogonal()
		if up.dot(ahead) < 0.0:
			up = -up
		up *= big * 0.75
		var count := maxi(1, roundi(long / (big * 3.0)))
		var step := long / count
		out.append(a)
		for k in count:
			var from := a + way * step * k
			out.append_array([from + way * step * 0.28, from + way * step * 0.28 + up, from + way * step * 0.72 + up, from + way * step * 0.72])
		out.append(b)
	if out.size() > 1:
		on.draw_polyline(out, colour, 2.4, true)


# Zigzag goes from side to side. Bays stand out squarely, one after the other.
func _shaped(line: PackedVector2Array, big: float, shape: String) -> PackedVector2Array:
	if not shape in ["zigzag", "bays"]:
		return line
	var out := PackedVector2Array([line[0]])
	var side := [1.0]
	_along(line, big * (2.2 if shape == "zigzag" else 2.8), func(at: Vector2, way: Vector2) -> void:
		var up := way.orthogonal() * big * 0.5
		if shape == "bays":
			out.append(at - up * side[0])
		out.append(at + up * side[0])
		side[0] = -side[0])
	out.append(line[-1])
	return out


func _building(on: CanvasItem, entry: Dictionary, put: Transform2D, alpha: float) -> void:
	var box: Rect2 = put * map_data.footprint(entry)
	if box.size.x < 5.0 or box.size.y < 5.0:
		box = box.grow_individual(maxf(0, 2.5 - box.size.x * 0.5), maxf(0, 2.5 - box.size.y * 0.5), maxf(0, 2.5 - box.size.x * 0.5), maxf(0, 2.5 - box.size.y * 0.5))
	var s := put.get_scale().x
	for part in map_data.yard_of(entry) if s > 0.4 else []:
		_prop(on, part, put * map_data.points_of("props", part), s, alpha * 0.85)
	var damage := _number(entry.get("damage"), 0.0)
	on.draw_rect(box, Color(INK, (0.78 if damage < 100.0 else 0.25) * alpha))
	on.draw_rect(box, Color(INK, alpha), false, 1.6)
	var ahead := Vector2.UP.rotated(deg_to_rad(_number(entry.get("facing"), 0.0)))
	var c := box.get_center()
	var front := c + ahead * box.size * 0.5
	if damage > 0.0:
		_rubble(on, box, damage, Color(PAPER if damage < 100.0 else INK, 0.9 * alpha))
	match entry.get("kind"):
		"church":
			var r := minf(box.size.x, box.size.y) * 0.3
			on.draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(PAPER, alpha), 2.0, true)
			on.draw_line(c + Vector2(-r * 0.7, -r * 0.3), c + Vector2(r * 0.7, -r * 0.3), Color(PAPER, alpha), 2.0, true)
		"barn":
			on.draw_line(box.position, box.end, Color(PAPER, 0.7 * alpha), 1.2, true)
			on.draw_line(Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), Color(PAPER, 0.7 * alpha), 1.2, true)
	# The door shows where the front is.
	if minf(box.size.x, box.size.y) > 9.0:
		var side := ahead.orthogonal() * 3.0
		on.draw_colored_polygon(PackedVector2Array([front + side, front + ahead * 5.0, front - side]), Color(INK, alpha))


func _rubble(on: CanvasItem, box: Rect2, damage: float, colour: Color) -> void:
	var count := clampi(int(damage / 14.0), 2, 7)
	for i in count:
		var t := (i + 0.5) / count
		var a := box.position + Vector2(box.size.x * t, 0)
		var b := box.position + Vector2(box.size.x * maxf(t - 0.25, 0.0), box.size.y)
		on.draw_line(a, b, colour, 1.2, true)


func stood(entry: Dictionary) -> Dictionary:
	var out := {"size": [12, 10], "facing": 0}
	if entry.get("was") is Dictionary:
		out.merge(entry.was, true)
	out["at"] = entry.get("at")
	if not map_data.footprint(out).has_area():
		out = {"size": [12, 10], "at": entry.get("at")}
	return out


func _change(on: CanvasItem, entry: Dictionary, put: Transform2D, alpha: float) -> void:
	var box: Rect2 = put * map_data.footprint(stood(entry))
	box = box.grow(maxf(0.0, 4.0 - minf(box.size.x, box.size.y) * 0.5))
	if entry.get("gone") is bool and entry.gone:
		on.draw_rect(box.grow(1.0), Color(paper(), alpha))
		var round_it := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), box.position])
		_dashes(on, round_it, Color(INK, 0.55 * alpha), 1.3, 5.0, 4.0)
		return
	var damage := _number(entry.get("damage"), 100.0)
	on.draw_rect(box, Color(paper().darkened(0.12), alpha))
	_rubble(on, box, maxf(damage, 30.0), Color(RED, 0.9 * alpha))
	on.draw_rect(box, Color(RED, alpha), false, 1.8)


func _crater(on: CanvasItem, at: Vector2, r: float, alpha: float) -> void:
	on.draw_circle(at, r, Color(SLOPE.darkened(0.25), 0.55 * alpha), true, -1, true)
	on.draw_arc(at, r, 0, TAU, 24, Color(INK, 0.85 * alpha), 1.3, true)
	for i in 8:
		var way := Vector2.RIGHT.rotated(TAU * i / 8.0)
		on.draw_line(at + way * r, at + way * (r + minf(r * 0.45, 4.0)), Color(INK, 0.7 * alpha), 1.1, true)



# Small things. They keep a size that can still be seen and clicked when the map is far away.
func _prop(on: CanvasItem, entry: Dictionary, line: PackedVector2Array, s: float, alpha: float) -> void:
	var ink := Color(INK, 0.85 * alpha)
	var at := line[0]
	# Close up a small thing is never too small to be clicked. From far away it may not cover the land.
	var least := clampf(s / 0.8, 0.3, 1.0)
	if line.size() == 1:
		if s < 0.3:
			return
		ink.a *= least * least
	match str(entry.get("kind")):
		"tree", "bush":
			var r := maxf((clampf(_number(entry.get("tall"), 8.0), 3.0, 14.0) * 0.33 if entry.kind == "tree" else 1.2) * s, (3.4 if entry.kind == "tree" else 2.4) * least)
			on.draw_circle(at, r, Color(TREE.darkened(0.12), 0.9 * alpha), true, -1, true)
			on.draw_arc(at, r, 0, TAU, 20, Color(ink, 0.6 * alpha), 1.0, true)
			if entry.kind == "tree":
				on.draw_circle(at, maxf(r * 0.16, 1.0), ink, true, -1, true)
		"clearing":
			if line.size() > 2 and not Geometry2D.triangulate_polygon(line).is_empty():
				on.draw_colored_polygon(line, Color(paper(), 0.75 * alpha))
			var closed := line.duplicate()
			closed.append(line[0])
			_dashes(on, closed, Color(TREE.darkened(0.3), alpha), 1.6, 6.0, 4.0)
		"hedge":
			var wide := maxf(1.8 * s, 3.6 * least)
			on.draw_polyline(line, Color(TREE.darkened(0.12), 0.9 * alpha), wide, true)
			_along(line, wide * 1.1, func(p: Vector2, _way: Vector2) -> void: on.draw_circle(p, wide * 0.68, Color(TREE.darkened(0.12), alpha), true, -1, true))
		"bridge", "causeway":
			_span(on, entry, line, s, alpha)
		"stone_wall":
			var wide := maxf(0.5 * s, 2.2 * least)
			on.draw_polyline(line, ink, wide + 1.8, true)
			on.draw_polyline(line, Color(Color("a59a86"), alpha), wide, true)
		"fence":
			on.draw_polyline(line, ink, 1.2, true)
			_along(line, maxf(3.0 * s, 7.0), func(p: Vector2, way: Vector2) -> void: on.draw_line(p - way.orthogonal() * 2.6, p + way.orthogonal() * 2.6, ink, 1.2, true))
		"car", "truck":
			var long := maxf((7.2 if entry.kind == "truck" else 4.5) * s, (11.0 if entry.kind == "truck" else 8.0) * least)
			var way: Vector2 = map_data.direction(map_data.facing_of(entry)) * long * 0.5
			var side := way.orthogonal() * (0.36 if entry.kind == "truck" else 0.42)
			var burnt: bool = is_same(entry.get("burnt"), true)
			var body := PackedVector2Array([at + way + side, at + way - side, at - way - side, at - way + side])
			on.draw_colored_polygon(body, Color(Color("5a5148") if burnt else Color("b9ae98"), alpha))
			_outline(on, body, ink, 1.2)
			on.draw_line(at + way * 0.4 + side, at + way * 0.4 - side, ink, 1.2, true)
			if burnt:
				on.draw_line(at + way + side, at - way - side, ink, 1.0, true)
				on.draw_line(at + way - side, at - way + side, ink, 1.0, true)
		"bale":
			var r := maxf(0.75 * s, 3.0 * least)
			on.draw_circle(at, r, Color(Color("cdb673"), alpha), true, -1, true)
			on.draw_arc(at, r, 0, TAU, 18, ink, 1.0, true)
			on.draw_arc(at, r * 0.5, 0, TAU, 12, Color(ink, 0.6 * alpha), 0.9, true)
		_:
			var half := maxf(0.55 * s, 2.6 * least)
			for x in [-1.0, 1.0]:
				var box := Rect2(at + Vector2(x * half, 0.0) - Vector2(half, half), Vector2(half, half) * 2.0)
				on.draw_rect(box, Color(Color("a58a5c"), alpha))
				on.draw_rect(box, ink, false, 1.0)


# Small signs along the water, when one is close enough: reeds as strokes, stones as dots.
func _banks(on: CanvasItem, entry: Dictionary, points: PackedVector2Array, put: Transform2D, alpha: float) -> void:
	var s := put.get_scale().x
	if s < 0.8 or not entry.get("banks") in ["reeds", "stones"] or points.size() < 2 or map_data.length_of(points) > 4000.0:
		return
	var widths: PackedFloat32Array = map_data.widths_of(entry, points)
	var along := 0.0
	for i in range(1, points.size()):
		var way := (points[i] - points[i - 1]).normalized()
		var long := points[i - 1].distance_to(points[i])
		var at := 0.0
		while at < long:
			for hand in [-1.0, 1.0]:
				var p: Vector2 = put * (points[i - 1] + way * at + way.orthogonal() * hand * (lerpf(widths[mini(i - 1, widths.size() - 1)], widths[mini(i, widths.size() - 1)], at / long) * 0.5 + 1.5 + sin(along + at) * 0.8))
				if entry.banks == "reeds":
					on.draw_line(p, p - Vector2(0, maxf(2.4 * s, 4.0)), Color("6f7f45", 0.8 * alpha), 1.2, true)
				else:
					on.draw_circle(p, maxf(0.7 * s, 1.5), Color("8d8a80", 0.9 * alpha), true, -1.0, true)
			at += maxf(4.0, 7.0 / s)
		along += long


# Seen from above: the road on it with an edge on each side that opens at the ends, or a dam with its slopes.
func _span(on: CanvasItem, entry: Dictionary, line: PackedVector2Array, s: float, alpha: float) -> void:
	if line.size() < 2 or line[0].distance_to(line[-1]) < 1.0:
		return
	var way := (line[-1] - line[0]).normalized()
	var half := maxf(4.0 * s, 3.0)
	var side := way.orthogonal() * half
	var ink := Color(INK, 0.9 * alpha)
	if entry.kind == "causeway":
		on.draw_line(line[0], line[-1], Color(SLOPE.darkened(0.15), alpha), half * 3.2, true)
		_along(line, maxf(4.0 * s, 6.0), func(p: Vector2, _way: Vector2) -> void:
			for hand in [-1.0, 1.0]:
				on.draw_line(p + side * hand, p + side * hand * 1.6, Color(INK, 0.45 * alpha), 1.0, true))
	on.draw_line(line[0], line[-1], Color(ROAD if entry.kind == "causeway" or str(entry.get("look")) != "concrete" else Color("d3d2cc"), alpha), half * 2.0, true)
	var out := minf(6.0 * s, line[0].distance_to(line[-1]) * 0.2)
	for hand in [-1.0, 1.0]:
		var edge := PackedVector2Array([line[0] + way * out + side * hand, line[-1] - way * out + side * hand])
		if entry.kind == "bridge":
			edge = PackedVector2Array([line[0] + side * hand * 1.7, edge[0], edge[1], line[-1] + side * hand * 1.7])
		on.draw_polyline(edge, ink, 1.8 if entry.kind == "bridge" else 1.0, true)


func _place(on: CanvasItem, entry: Dictionary, line: PackedVector2Array, s: float, alpha: float) -> void:
	var colour := Color(INK, 0.75 * alpha)
	if line.size() > 1:
		_dashes(on, line, colour, 1.8, 8.0, 6.0)
		var way := line[-1] - line[-2]
		if way.length() > 1.0:
			head(on, line[-1], way.normalized(), colour, 11.0)
	else:
		_dashed_circle(on, line[0], maxf(_number(entry.get("radius"), 10.0) * s, 5.0), colour)



# --- Groups --------------------------------------------------------------------------------------

const GROUP_BOX := Vector2(36, 26)
const POINT := 0.36                    # how far the point of an enemy's sign reaches out, of the height of the sign

## Several groups in one spot stand side by side: how far this one is from the spot, in pixels.
static func beside(entry: Dictionary) -> Vector2:
	var i := int(entry.get("slot", 0))
	var side := i % 5
	return Vector2((ceilf(side / 2.0) * (1.0 if side % 2 == 1 else -1.0)) * 46.0, (i / 5) * 44.0)


## The box around a group's spot, in pixels. Small when the map is seen from far away.
static func group_box(entry: Dictionary, zoom: float) -> Rect2:
	var size := GROUP_BOX * clampf(0.62 + zoom * 0.7, 0.62, 1.0)
	return Rect2(beside(entry) - size * 0.5, size)


func group(on: CanvasItem, entry: Dictionary, at: Vector2, zoom: float, alpha := 1.0) -> void:
	var colour := Color(side_colour(entry.get("side")), alpha)
	var box := group_box(entry, zoom)
	box.position += at
	var c := box.get_center()
	var clear := is_clear()
	var pointed := is_pointed(entry.get("side"))
	var around := frame(box, pointed)
	var halo := Color(1, 1, 1, 0.8 * alpha)
	if clear:
		# A bright edge all around, or the box would drown on a road, in a wood or beside another one.
		on.draw_colored_polygon(frame(box.grow(2.6), pointed).slice(0, -1), halo)
	if map_data._is_number(entry.get("facing")):
		var way: Vector2 = map_data.direction(entry.facing)
		var edge := c + way * (box.size.length() * 0.5 + (box.size.y * 0.2 if pointed else 1.0))
		if clear:
			on.draw_line(edge, edge + way * 7.0, halo, 5.0, true)
			head(on, edge + way * 14.0, way, halo, 12.0)
		on.draw_line(edge, edge + way * 7.0, colour, 2.0, true)
		head(on, edge + way * 11.0, way, colour, 7.0)
	var ground := Color(PAPER.lightened(0.35) if not clear else Color.WHITE.lerp(colour, 0.12), alpha)
	if pointed:
		on.draw_colored_polygon(around.slice(0, -1), ground)
	else:
		on.draw_rect(box, ground)
	unit(on, str(entry.get("base" if clear and entry.has("base") else "kind", "")), box, colour)
	if entry.get("waits", false):
		_dashes(on, around, colour, 2.2, 5.0, 3.5)
	elif pointed:
		on.draw_polyline(around, colour, 2.2, true)
	else:
		on.draw_rect(box, colour, false, 2.2)
	if int(entry.get("more", 0)) > 0:
		var beside_it := Vector2(box.end.x + (box.size.y * POINT * 0.6 if pointed else 0.0) + (4 if clear else 3), box.end.y - 1)
		if clear:
			on.draw_string_outline(ThemeDB.fallback_font, beside_it, "+%d" % int(entry.more), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, halo)
		on.draw_string(ThemeDB.fallback_font, beside_it, "+%d" % int(entry.more), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, colour)
	if entry.get("star", false):
		var star := Vector2(box.end.x, box.position.y)
		on.draw_circle(star, 8.0, colour, true, -1, true)
		_star(on, star, 5.6, Color(1, 1, 1, alpha))


func _star(on: CanvasItem, at: Vector2, r: float, colour: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		points.append(at + Vector2.UP.rotated(TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.42))
	on.draw_colored_polygon(points, colour)


func head(on: CanvasItem, tip: Vector2, way: Vector2, colour: Color, long := 12.0) -> void:
	# Two points at the same place have no way between them, and nothing can be drawn there.
	if way.is_zero_approx():
		return
	var side := way.orthogonal() * long * 0.45
	on.draw_colored_polygon(PackedVector2Array([tip, tip - way * long + side, tip - way * long - side]), colour)


## The sign of a unit inside its box. Drawn, so that no picture file is needed. A unit without a sign gets a dot.
func unit(on: CanvasItem, kind: String, box: Rect2, colour: Color) -> void:
	if is_clear():
		_clear_unit(on, kind, box, colour)
		return
	var a := box.position
	var b := box.end
	var c := box.get_center()
	var h := box.size.y
	var wide := 1.7
	var cross := func() -> void:
		on.draw_line(a, b, colour, wide, true)
		on.draw_line(Vector2(a.x, b.y), Vector2(b.x, a.y), colour, wide, true)
	var hull := func() -> void:
		var points := PackedVector2Array()
		for i in 25:
			points.append(c + Vector2(cos(TAU * i / 24.0) * h * 0.46, sin(TAU * i / 24.0) * h * 0.24))
		on.draw_polyline(points, colour, wide, true)
	match kind:
		"rifles": cross.call()
		"recon": on.draw_line(Vector2(a.x, b.y), Vector2(b.x, a.y), colour, wide, true)
		"at": on.draw_polyline(PackedVector2Array([Vector2(a.x, b.y), Vector2(c.x, a.y), b]), colour, wide, true)
		"mg":
			on.draw_line(c + Vector2(0, h * 0.32), c - Vector2(0, h * 0.32), colour, wide, true)
			on.draw_polyline(PackedVector2Array([c + Vector2(-h * 0.16, -h * 0.14), c - Vector2(0, h * 0.34), c + Vector2(h * 0.16, -h * 0.14)]), colour, wide, true)
			on.draw_line(c + Vector2(-h * 0.2, h * 0.32), c + Vector2(h * 0.2, h * 0.32), colour, wide, true)
		"mortar":
			on.draw_arc(c + Vector2(0, h * 0.2), h * 0.13, 0, TAU, 16, colour, wide, true)
			on.draw_line(c + Vector2(0, h * 0.07), c - Vector2(0, h * 0.34), colour, wide, true)
			on.draw_polyline(PackedVector2Array([c + Vector2(-h * 0.14, -h * 0.17), c - Vector2(0, h * 0.35), c + Vector2(h * 0.14, -h * 0.17)]), colour, wide, true)
		"engineers":
			on.draw_polyline(PackedVector2Array([c + Vector2(-h * 0.4, h * 0.2), c + Vector2(-h * 0.4, -h * 0.18), c + Vector2(h * 0.4, -h * 0.18), c + Vector2(h * 0.4, h * 0.2)]), colour, wide, true)
			on.draw_line(c + Vector2(0, -h * 0.18), c + Vector2(0, h * 0.2), colour, wide, true)
		"medic":
			on.draw_line(Vector2(c.x, a.y), Vector2(c.x, b.y), colour, wide, true)
			on.draw_line(Vector2(a.x, c.y), Vector2(b.x, c.y), colour, wide, true)
		"snipers":
			on.draw_arc(c, h * 0.2, 0, TAU, 20, colour, wide, true)
			for way in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				on.draw_line(c + way * h * 0.1, c + way * h * 0.36, colour, wide, true)
		"truck":
			on.draw_rect(Rect2(c + Vector2(-h * 0.45, -h * 0.26), Vector2(h * 0.9, h * 0.38)), colour, false, wide)
			for x in [-0.26, 0.26]:
				on.draw_circle(c + Vector2(h * x, h * 0.22), h * 0.09, colour, true, -1, true)
		"tank": hull.call()
		"apc":
			hull.call()
			cross.call()
		"ifv":
			hull.call()
			cross.call()
			on.draw_line(Vector2(a.x + 5, a.y), Vector2(a.x + 5, b.y), colour, wide, true)
		"artillery":
			on.draw_circle(c, h * 0.17, colour, true, -1, true)
			hull.call()
		"air_defence":
			on.draw_arc(Vector2(c.x, b.y), h * 0.62, PI * 1.18, PI * 1.82, 20, colour, wide, true)
			on.draw_line(c + Vector2(0, h * 0.3), c - Vector2(0, h * 0.12), colour, wide, true)
		"gunship", "helicopter":
			for way in [-1.0, 1.0]:
				var blade := PackedVector2Array([c, c + Vector2(way * h * 0.44, -h * 0.2), c + Vector2(way * h * 0.44, h * 0.2), c])
				if kind == "gunship":
					on.draw_colored_polygon(blade.slice(0, 3), colour)
				on.draw_polyline(blade, colour, wide, true)
		_: on.draw_circle(c, h * 0.16, colour, true, -1, true)


## Are units drawn the newer way, which is easier to tell apart when small? The same switch as for all our pictures.
func is_clear() -> bool:
	return look != null and look.art and look.art_home != ""


# The same signs, for the size at which they are really seen: 22 by 16 pixels on a far map. So lines grow with the box, whatever
# drives has its hull filled thinly, and each has one feature that is still there when the rest melts together.
func _clear_unit(on: CanvasItem, kind: String, box: Rect2, colour: Color) -> void:
	var c := box.get_center()
	var h := box.size.y
	var wide := clampf(h * 0.085, 1.5, 2.6)
	var tint := Color(colour, 0.32 * colour.a)
	var line := func(points: Array) -> void:
		var out := PackedVector2Array()
		for p in points:
			out.append(c + Vector2(p[0], p[1]) * h)
		on.draw_polyline(out, colour, wide, true)
	var solid := func(points: Array) -> void:
		var out := PackedVector2Array()
		for p in points:
			out.append(c + Vector2(p[0], p[1]) * h)
		on.draw_colored_polygon(out, colour)
	var half := box.size.x * 0.5 / h
	var cross := func() -> void:
		line.call([[-half, -0.5], [half, 0.5]])
		line.call([[-half, 0.5], [half, -0.5]])
	var hull := func(filled: Color) -> void:
		var points := PackedVector2Array()
		for i in 32:
			points.append(c + Vector2(cos(TAU * i / 32.0) * h * 0.52, sin(TAU * i / 32.0) * h * 0.3))
		on.draw_colored_polygon(points, filled)
		points.append(points[0])
		on.draw_polyline(points, colour, wide, true)
	match kind:
		"rifles": cross.call()
		"recon": line.call([[-half, 0.5], [half, -0.5]])
		"at": line.call([[-half, 0.5], [0, -0.46], [half, 0.5]])
		"mg":
			line.call([[0, 0.3], [0, -0.1]])
			solid.call([[0, -0.4], [0.2, -0.06], [-0.2, -0.06]])
			line.call([[-0.24, 0.3], [0.24, 0.3]])
		"mortar":
			on.draw_circle(c + Vector2(0, h * 0.2), h * 0.17, colour, true, -1, true)
			line.call([[0, 0.1], [0, -0.32]])
			line.call([[-0.19, -0.14], [0, -0.35], [0.19, -0.14]])
		"engineers":
			line.call([[-0.44, 0.24], [-0.44, -0.2], [0.44, -0.2], [0.44, 0.24]])
			line.call([[0, -0.2], [0, 0.24]])
		"medic":
			line.call([[0, -0.5], [0, 0.5]])
			line.call([[-half, 0], [half, 0]])
		"snipers":
			on.draw_arc(c, h * 0.24, 0, TAU, 24, colour, wide, true)
			on.draw_circle(c, h * 0.07, colour, true, -1, true)
			for way in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				on.draw_line(c + way * h * 0.24, c + way * h * 0.4, colour, wide, true)
		"truck":
			solid.call([[-0.5, -0.28], [0.12, -0.28], [0.12, 0.14], [-0.5, 0.14]])
			line.call([[0.12, 0.1], [0.12, -0.12], [0.34, -0.12], [0.48, 0.02], [0.48, 0.1], [0.12, 0.1]])
			for x in [-0.28, 0.28]:
				on.draw_circle(c + Vector2(h * x, h * 0.22), h * 0.12, colour, true, -1, true)
		"tank": hull.call(tint)
		"apc":
			hull.call(tint)
			cross.call()
		"ifv":
			hull.call(tint)
			cross.call()
			on.draw_rect(Rect2(box.position, Vector2(h * 0.2, h)), colour)
		"artillery":
			hull.call(Color(colour, 0.0))
			on.draw_circle(c, h * 0.17, colour, true, -1, true)
		"air_defence":
			on.draw_arc(c + Vector2(0, h * 0.5), h * 0.62, PI * 1.12, PI * 1.88, 24, colour, wide, true)
			line.call([[0, 0.32], [0, 0.0]])
			solid.call([[0, -0.38], [0.15, 0.02], [-0.15, 0.02]])
		"gunship", "helicopter":
			for way in [-1.0, 1.0]:
				if kind == "gunship":
					solid.call([[0, 0], [way * 0.5, -0.25], [way * 0.5, 0.25]])
				line.call([[0, 0], [way * 0.5, -0.25], [way * 0.5, 0.25], [0, 0]])
		_: on.draw_circle(c, h * 0.18, colour, true, -1, true)


func glow(on: CanvasItem, layer: String, entry: Dictionary, put: Transform2D, colour := CHOSEN, one_of_many := false) -> void:
	var line: PackedVector2Array = put * map_data.points_of(layer, entry)
	if layer == "groups" and not line.is_empty():
		var box := group_box(entry, put.get_scale().x)
		on.draw_rect(Rect2(line[0] + box.position, box.size).grow(4.0), colour, false, 3.0)
		return
	var shape: String = "box" if layer == "changes" else map_data.shape_of(layer, entry)
	if layer in map_data.BRUSHED and not line.is_empty():
		for edge in hill_edges(layer, entry, 1.0):
			_dashes(on, put * edge, Color(colour, 0.95), 2.4, 9.0, 6.0)
		return
	if layer == "country.fords":
		var ford := ford_of(entry)
		if not ford.is_empty():
			var ends := ford_edges(ford)
			on.draw_polyline(put * PackedVector2Array([ends[0][0], ends[0][1], ends[1][1], ends[1][0], ends[0][0]]), Color(colour, 0.95), 5.0, true)
			return
	if line.is_empty() or (line.size() < 2 and shape in ["line", "area"]):
		return
	var s := put.get_scale().x
	match shape:
		"line":
			var wide := maxf(_number(entry.get("width"), 0.0) * s, 6.0) + (4.0 if one_of_many else 9.0)
			on.draw_polyline(line, Color(colour, 0.35 if one_of_many else 0.5), wide, true)
		"area":
			_outline(on, line, Color(colour, 0.9), 3.0)
		"box":
			on.draw_rect((put * map_data.footprint(stood(entry) if layer == "changes" else entry)).grow(5.0), Color(colour, 0.9), false, 3.0)
		"circle":
			on.draw_arc(line[0], maxf(_number(entry.get("radius"), 4.0) * s, 4.0) + 3.0, 0, TAU, 48, Color(colour, 0.9), 3.0, true)
		_:
			if not one_of_many:                      # or the signs would lie under each other's
				on.draw_circle(line[0], 17.0, Color(colour, 0.35), true, -1, true)
			on.draw_arc(line[0], 17.0, 0, TAU, 32, Color(colour, 0.9), 1.6, true)



# `points` is the same in metres. Its triangles are kept, because a map can have hundreds of woods and is drawn anew at every zoom.
func _fill(on: CanvasItem, points: PackedVector2Array, line: PackedVector2Array, colour: Color) -> void:
	# An outline that crosses itself can't be filled. Its line is still shown, and the checker says why.
	if line.size() < 3:
		return
	var key := hash(points)
	if not _triangles.has(key):
		if _triangles.size() > 2000:
			_triangles.clear()
		_triangles[key] = [points, Geometry2D.triangulate_polygon(points)]
	var known: Array = _triangles[key]
	var triangles: PackedInt32Array = known[1] if known[0] == points else Geometry2D.triangulate_polygon(points)
	if not triangles.is_empty():
		RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), triangles, line, PackedColorArray([colour]))


func _outline(on: CanvasItem, line: PackedVector2Array, colour: Color, wide: float) -> void:
	var closed := line.duplicate()
	closed.append(line[0])
	on.draw_polyline(closed, colour, wide, true)


func _dashed_circle(on: CanvasItem, at: Vector2, r: float, colour: Color) -> void:
	var count := clampi(int(r * 0.45), 10, 90)
	for i in count:
		var from := TAU * i / count
		on.draw_arc(at, r, from, from + TAU / count * 0.55, 4, colour, 1.6, true)


func _dashes(on: CanvasItem, line: PackedVector2Array, colour: Color, wide: float, dash: float, room: float) -> void:
	_along(line, dash + room, func(at: Vector2, way: Vector2) -> void:
		on.draw_line(at - way * dash * 0.5, at + way * dash * 0.5, colour, wide, true))


func _along(line: PackedVector2Array, step: float, each: Callable) -> void:
	var long := 0.0
	for i in line.size() - 1:
		long += line[i].distance_to(line[i + 1])
	if long < 0.5:
		return
	step = maxf(step, long / 600.0)
	var next := minf(step * 0.5, long * 0.5)
	var gone := 0.0
	for i in line.size() - 1:
		var part := line[i].distance_to(line[i + 1])
		if part <= 0.0:
			continue
		var way := (line[i + 1] - line[i]) / part
		while next <= gone + part:
			each.call(line[i] + way * (next - gone), way)
			next += step
		gone += part


static func is_point(value: Variant) -> bool:
	return value is Array and value.size() == 2 and (value as Array).all(func(n: Variant) -> bool: return (n is float or n is int) and is_finite(n))


static func points_in(value: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in value if value is Array else []:
		if is_point(p):
			out.append(Vector2(p[0], p[1]))
	return out


static func _list(value: Variant) -> Array:
	return (value as Array).filter(func(x: Variant) -> bool: return x is Dictionary) if value is Array else []


static func _number(value: Variant, otherwise: float) -> float:
	return clampf(value, -5000.0, 5000.0) if (value is float or value is int) and is_finite(value) else otherwise
