extends RefCounted
## Builds the fords and marshes of drawn land (`format/fords.gd`): the bed comes up to under the knees and the banks slope gently,
## so that men and vehicles go through. For that our own water takes the place of the game's before it is filled.

const NEEDS := {
	"world/water.gd": ["_rasterise", "ground_y", "_mesh_blocks", "_bridge_near", "_mesh_cells", "_cell_world", "edge_at", "depth_at", "_cx", "_cz",
		"_n", "_sd", "_dep", "_blocks_ok", "_bank_cache", "open_edge", "generate", "_belt_along", "_belt_at", "_lay_plant", "_lay_rock", "_lay_rock_cover", "_rock_clump", "_resample", "half_width_at"],
	"world/arena.gd": ["water"],
}
## Without these, vehicles cross a ford at the height of its banks, above the water.
const RIDE_NEEDS := {
	"core/game.gd": ["vehicles"],
	"vehicles/vehicle.gd": ["heli", "pit", "_pose_live"],
}
const PARTS := {"world/water.gd": ["WADE_DEPTH", "HULL_KEEP", "SHORE_Y", "LIP_Y", "HOLE_PAD", "STEP", "River"]}

## Takes vehicles down into a ford, at the end of each step of the battle and on every computer in a match for itself. What stands on a bridge is higher than the plain and left alone.
const RIDE := """extends Node
const LEAST := 0.02             # metres

var fords := []
var hulls := Callable()         # () -> the vehicles of the battle
var water                       # answers how high the bed is


func _init() -> void:
	process_physics_priority = 100


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(water) or not hulls.is_valid():
		return
	for hull in hulls.call():
		if not is_instance_valid(hull) or not hull.is_inside_tree() or hull.heli != null or hull.pit != null:
			continue
		var at: Vector3 = hull.global_position
		if at.y > LEAST:
			continue
		var p := Vector2(at.x, at.z)
		for ford in fords:
			if ford.box.has_point(p) and water.belongs(ford, p):
				var bed: float = minf(water.ground_y(p), 0.0)
				if bed < -LEAST:
					hull.global_position.y = bed
					hull._pose_live = true          # so that it leans on the banks
				break
"""

const WATER := """extends "res://scripts/world/water.gd"
const SHALLOW := 0.3            # metres of water over the bed
const BLOCK := 4                # cells
const MOST_REEDS := 2500.0
const OPEN := 0.8               # so much has to belong to a ford before vehicles may drive there

# Names of ours begin with `our_`, because the game gives its water new ones and nothing compiles if two are the same.
var our_fords := []             # as format/fords.gd finds them
var our_lakes := []             # [{line, half, marsh}]
var our_banks := []             # [{line, look}]: rivers and lakes whose banks were chosen
var _look := ""                 # of the water whose banks are being made
var our_shape                   # format/fords.gd
var _bog := PackedByteArray()   # 1 in a marsh and on its banks
var _way := PackedByteArray()   # 1 where vehicles go through


func _rasterise() -> void:
	super()
	_way.resize(_sd.size())
	_way.fill(0)
	_bog.resize(_sd.size())
	_bog.fill(0)
	for ford in our_fords:
		if ford.has("marsh"):
			_soak(ford)
			continue
		for j in range(_cz(ford.box.position.y), _cz(ford.box.end.y) + 1):
			for i in range(_cx(ford.box.position.x), _cx(ford.box.end.x) + 1):
				var part: float = our_shape.share(ford, _cell_world(i, j))
				if part <= 0.0:
					continue
				var k := j * _n + i
				if part >= OPEN:
					_way[k] = 1
				if _dep[k] > SHALLOW:
					_dep[k] = lerpf(_dep[k], SHALLOW, part)
				# Whoever asks where the land ends gets the answer that it goes on.
				if _sd[k] <= 0.0 and part >= OPEN and _dep[k] <= WADE_DEPTH:
					_sd[k] = 0.01


## A marsh is large, so whether a spot belongs to it is asked once for each square of BLOCK by BLOCK cells and kept.
func _soak(marsh: Dictionary) -> void:
	var j := _cz(marsh.box.position.y)
	while j <= _cz(marsh.box.end.y):
		var i := _cx(marsh.box.position.x)
		while i <= _cx(marsh.box.end.x):
			if our_shape.share(marsh, _cell_world(i + BLOCK / 2, j + BLOCK / 2)) > 0.0:
				for b in range(j, mini(j + BLOCK, _n)):
					for k in range(b * _n + i, b * _n + mini(i + BLOCK, _n)):
						_bog[k] = 1
						if _dep[k] > SHALLOW:
							_dep[k] = SHALLOW
						if _sd[k] <= 0.0:
							_sd[k] = 0.01
			i += BLOCK
		j += BLOCK


func ground_y(p: Vector2) -> float:
	var y := super(p)
	if not _bog.is_empty() and _bog[_cz(p.y) * _n + _cx(p.x)] == 1:
		return SHORE_Y - depth_at(p) + (LIP_Y - SHORE_Y) * clampf((edge_at(p) - 0.3) / (HOLE_PAD - 0.6), 0.0, 1.0)
	for ford in our_fords:
		if ford.has("marsh"):
			continue
		var part: float = our_shape.share(ford, p)
		if part > 0.0:
			var up := clampf((edge_at(p) - 0.3) / (HOLE_PAD - 0.6), 0.0, 1.0)
			y = lerpf(y, SHORE_Y - depth_at(p) + (LIP_Y - SHORE_Y) * up, part)
	return y


func belongs(ford: Dictionary, p: Vector2) -> bool:
	return our_shape.share(ford, p) > 0.0


func _mesh_blocks() -> void:
	if _blocks_ok:
		return
	super()
	if _way.has(1):
		_bank_cache = _mesh_cells(func(k: int) -> bool: return _sd[k] < HULL_KEEP and _dep[k] <= WADE_DEPTH and _way[k] == 0)


func _bridge_near(p: Vector2, crossings: Array, pad: float) -> bool:
	for ford in our_fords:
		if not ford.has("marsh") and our_shape.share(ford, p) > 0.0:
			return true
	return super(p, crossings, pad)


## What grows and lies along the water. A lake is only a few points long, so its shore is walked instead of its line.
func _belt_along(r: River, crossings: Array, arena, bins: Dictionary) -> void:
	_look = _look_of(r.pts)
	for lake in our_lakes:
		if r.pts.size() > 1 and r.pts[0].distance_to(lake.line[0]) < 4.0 and absf(r.hw[0] - lake.half) < 0.1:
			_shore(lake, crossings, arena, bins)
			return
	await super(r, crossings, arena, bins)


# The maker's line and the river as it came out aren't quite the same, so the closest one counts.
func _look_of(points: PackedVector2Array) -> String:
	var best := 20.0
	var out := ""
	for one in our_banks:
		var sum := 0.0
		for i in 9:
			var p := points[(points.size() - 1) * i / 8]
			var far := p.distance_to(one.line[0])
			for k in range(1, one.line.size()):
				far = minf(far, p.distance_to(Geometry2D.get_closest_point_to_segment(p, one.line[k - 1], one.line[k])))
			sum += far / 9.0
		if sum < best:
			best = sum
			out = one.look
	return out


func _belt_at(c: Vector2, out: Vector2, hw: float, crossings: Array, arena, bins: Dictionary, step: float) -> void:
	if not _look in ["bare", "reeds", "stones"]:
		super(c, out, hw, crossings, arena, bins, step)
		return
	if absf(c.x) > half - 2.0 or absf(c.y) > half - 2.0:
		return
	var some := 0.3 + 0.7 * _rock_clump(c)          # thicker here and thinner there, but never nothing
	match _look:
		"bare":
			_lay_rock(bins["shingle"], c, out, hw, crossings, 0.25 * step * some, 3.0, false, step)
			_lay_plant(bins["turf"], c, out, hw, crossings, 0.25 * step * some, -0.9, 6.0, 0.6, 1.0, -0.03, step)
		"reeds":
			_lay_plant(bins["reed"], c, out, hw, crossings, 2.6 * step * some, -1.5, 4.0, 1.0, 2.05, -0.06, step)
			_lay_plant(bins["sedge"], c, out, hw, crossings, 0.4 * step * some, -1.1, 3.0, 0.8, 1.3, -0.04, step)
			_lay_plant(bins["turf"], c, out, hw, crossings, 0.6 * step * some, -0.9, 6.8, 0.75, 1.55, -0.03, step)
		"stones":
			_lay_rock(bins["shingle"], c, out, hw, crossings, 2.2 * step * some, 3.0, false, step)
			_lay_rock(bins["boulder"], c, out, hw, crossings, 0.9 * step * some, 5.0, true, step)
			_lay_rock(bins["slab"], c, out, hw, crossings, 0.1 * step * some, 7.0, true, step)
			_lay_rock_cover(bins["cover"], c, out, hw, crossings, arena, 0.11 * step * some)


func _shore(lake: Dictionary, crossings: Array, arena, bins: Dictionary) -> void:
	var line: PackedVector2Array = lake.line
	if line.size() == 1:
		line = PackedVector2Array([line[0] - Vector2(2, 0), line[0] + Vector2(2, 0)])
	for edge in Geometry2D.offset_polyline(line, lake.half, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
		edge.append(edge[0])
		for p in _resample(edge, STEP):
			var foot := line[0]
			var way := Vector2.RIGHT
			for i in range(1, line.size()):
				var q := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
				if q.distance_squared_to(p) <= foot.distance_squared_to(p):
					foot = q
					way = line[i] - line[i - 1]
			var out := (p - foot).normalized()
			_belt_at(foot, out, half_width_at(foot, lake.half, signf(way.cross(out))), crossings, arena, bins, STEP)
	if not lake.get("marsh", false):
		return
	# Reeds stand all over a marsh, thicker here and thinner there.
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	box = box.grow(lake.half)
	var gap := maxf(5.0, sqrt(box.get_area() / MOST_REEDS))
	var at := box.position
	while at.y < box.end.y:
		at.x = box.position.x
		while at.x < box.end.x:
			var p := at + Vector2(sin(at.y * 1.7), cos(at.x * 1.3)) * gap * 0.4
			var far := INF
			for i in range(1, line.size()):
				far = minf(far, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])))
			if far < lake.half and absf(p.x) < half - 2.0 and absf(p.y) < half - 2.0:
				_lay_plant(bins["reed"], p, Vector2.DOWN, 0.0, crossings, 2.0 * _rock_clump(p), -1.5, 1.5, 0.85, 2.05, -0.06, gap)
			at.x += gap
		at.y += gap
"""

var theirs: Callable            # path -> the game's script, as in country.gd
var shape                       # format/fords.gd
var why := ""

var _game_of := Callable()
var _script: GDScript
var _arena
var _fords := []
var _lakes := []
var _banks := []


## `game_of` is () -> the game, if its vehicles can be taken down into fords (`RIDE_NEEDS`).
func setup(get_script_of: Callable, shape_, game_of := Callable()) -> void:
	theirs = get_script_of
	shape = shape_
	_game_of = game_of


func _hulls() -> Array:
	var game = _game_of.call()
	return game.vehicles if is_instance_valid(game) else []


## What takes vehicles down into `fords`, or null if there is nothing to do.
func ride(water, fords: Array) -> Node:
	fords = fords.filter(func(f: Dictionary) -> bool: return not f.has("marsh"))
	if fords.is_empty() or not _game_of.is_valid():
		return null
	var script := GDScript.new()
	script.source_code = RIDE
	if script.reload() != OK:
		return null
	var out: Node = script.new()
	out.name = "BoxFordRide"
	out.fords = fords
	out.water = water
	# Never a lambda, as in hills.gd.
	out.hulls = _hulls
	return out


## From now on, the water of `arena` gets these fords, its lakes their shores and `banks` the look that was chosen. Has to come before the game fills it.
func wait_for(arena: Node, fords: Array, lakes := [], banks := []) -> bool:
	let_go()
	if fords.is_empty() and lakes.is_empty() and banks.is_empty():
		return true
	if _script == null:
		_script = GDScript.new()
		_script.source_code = WATER
		if _script.reload() != OK:
			_script = null
	if _script == null or arena == null or arena.get("water") != null:
		why = "The rivers of this version of the game work differently, so there are no fords and marshes, and their banks look as usual."
		return false
	_arena = arena
	_fords = fords
	_lakes = lakes
	_banks = banks
	arena.child_entered_tree.connect(_look)
	return true


func let_go() -> void:
	if is_instance_valid(_arena) and _arena.child_entered_tree.is_connected(_look):
		_arena.child_entered_tree.disconnect(_look)
	_arena = null
	_fords = []
	_lakes = []
	_banks = []


func _look(node: Node) -> void:
	if node != _arena.get("water") or node.get_script() == _script:
		return
	var ours = _script.new()
	ours.our_fords = _fords
	ours.our_lakes = _lakes
	ours.our_banks = _banks
	ours.our_shape = shape
	ours.open_edge = node.open_edge
	if "lakes" in node:
		ours.lakes = node.lakes                 # those that the map has by itself
	node.name = "WaterBefore"
	ours.name = "Water"
	var arena = _arena
	let_go()
	var down := ride(ours, ours.our_fords)
	if down != null:
		ours.add_child(down)
	arena.water = ours
	arena.add_child(ours)
	node.queue_free()
