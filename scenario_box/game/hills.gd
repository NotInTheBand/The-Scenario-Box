extends RefCounted
## Hills and hollows with smooth sides, on a map that is built from drawn land (`country.gd`).
## Where hills are drawn, `with_hills` makes the object that says how high the land is: it answers for the
## plateaus as before and adds the hills. `raise` then builds the ground that is seen, walked on
## and shot at. How high it is anywhere is the work of `format/relief.gd`.
## What the game puts on a map by itself keeps off a hill, as it does with plateaus. Only woods grow over it.

const NEEDS := {
	"world/terrace_set.gd": ["terraces", "ramps", "localize", "build_raster_over", "y_at", "level_at", "ramp_at", "ramp_near", "rock_near", "face_runs",
		"_r", "_px", "_lo", "_c", "_cpx", "_mark_coarse"],
	"world/terraces.gd": ["cur", "on", "body", "rock", "adopt", "build"],
	"world/arena.gd": ["terraces", "half", "ground_material"],
}
const PARTS := {"world/terrace_set.gd": ["Terrace", "Ramp", "CELL", "B_RAMP"]}

## Without these the hills stay bare.
const WOODS_NEED := {
	"world/terrain_props.gd": ["_placed", "_standing"],
	"world/arena.gd": ["growth", "boxes", "plan"],
	"world/farm_plan.gd": ["woods", "front_point"],
	"world/front_nature.gd:Wood": ["rect", "gap"],
}

const PIECE := 24               # squares along one side of a piece of ground
const SINK := 0.06              # how far the edge of a hill goes into the plain, so that the two don't flicker
const LAND := """extends "res://scripts/world/terrace_set.gd"
var relief                      # format/relief.gd
var middle := Vector2.ZERO      # where the middle of the map lies for us
var spare := -1                 # the number of a plateau that is only there so that our heights count
var is_built := false           # until then nothing asks for slopes
var _slope
var ground := Callable()        # () -> the arena
var plants := false             # whether woods may grow on hills
var _growing                    # what plants them
var _lifted := {}               # kind of plant -> how many of them stand at their height already
var _trunks := 0
var fords := []                 # as format/fords.gd finds them, with `shape`: there the land goes down to the water
var shape


func hill(p: Vector2) -> float:
	return relief.at(p - middle)


func localize(o: Vector2) -> TerraceSet:
	var plain = super(o)
	var c = get_script().new()
	for n in ["terraces", "ramps", "passes", "ridges", "sites", "tracks", "hamlets", "shut"]:
		c.get(n).assign(plain.get(n))
	c.origin = plain.origin
	c.relief = relief
	c.middle = middle - o
	c.spare = spare
	c.ground = ground
	c.plants = plants
	c.fords = fords
	c.shape = shape
	for key in get_meta_list():
		c.set_meta(key, get_meta(key))
	return c


func build_raster_over(lo: Vector2, size: float) -> void:
	super(lo, size)
	for k in relief.depth:
		for x in relief.width:
			if relief.heights[k * relief.width + x] <= relief.LEAST:
				continue
			var p: Vector2 = relief.from + Vector2(x, k) * relief.CELL + middle
			for dz in [-1.0, 1.0]:
				for dx in [-1.0, 1.0]:
					var i := int(floor((p.x + dx - _lo.x) / CELL))
					var j := int(floor((p.y + dz - _lo.y) / CELL))
					if i >= 0 and j >= 0 and i < _px and j < _px:
						_r[j * _px + i] |= B_RAMP
			_mark_coarse(Rect2(p, Vector2.ZERO))


func y_at(p: Vector2) -> float:
	var y := maxf(super(p), hill(p))
	return ford(p) if y <= 0.0 and not fords.is_empty() else y


## How far down the way through a ford is: 0 beside it.
func ford(p: Vector2) -> float:
	if not is_built:
		return 0.0
	for f in fords:
		if shape.share(f, p - middle) > 0.0:
			var arena = ground.call()
			return minf(arena.water.ground_y(p), 0.0) if is_instance_valid(arena) and is_instance_valid(arena.water) else 0.0
	return 0.0


## Only the plateaus have levels. Nobody has to look for a way up a hill, so men and vehicles march straight over it.
func level_at(p: Vector2) -> int:
	return super(p) if hill(p) <= 0.0 else int(floor(super.y_at(p) / STEP + 0.02))


func ramp_at(p: Vector2) -> Ramp:
	var r := super(p)
	return _any_slope() if r == null and is_built and (hill(p) > relief.LEAST or ford(p) < -relief.LEAST) else r


func ramp_near(p: Vector2, pad: float) -> bool:
	return relief.is_near(p - middle, pad) or super(p, pad) or is_built and _by_ford(p)


## Vehicles go down the banks of a ford as they go up a hill, without being stopped by the ground in front of them.
func _by_ford(p: Vector2) -> bool:
	return fords.any(func(f: Dictionary) -> bool: return not f.has("marsh") and shape.share(f, p - middle) > 0.0)


func rock_near(p: Vector2, pad := 0.0) -> bool:
	if not is_built and plants and hill(p) > 0.0 and _is_wood(p):
		return super(p, pad)
	return relief.is_near(p - middle, pad) or super(p, pad)


func face_runs() -> Array:
	return super().filter(func(r): return r[1] != spare)


## True while the woods are planted, for a spot inside of one. Whatever was planted since the last question is lifted
## here. That needs no frame in between, and so it comes out the same on every computer.
func _is_wood(p: Vector2) -> bool:
	var arena = ground.call()
	if not is_instance_valid(arena) or not is_instance_valid(arena.growth) or arena.plan == null or arena.plan.farm == null:
		return false
	if not is_same(_growing, arena.growth):
		_growing = arena.growth
		_lifted = {}
		_trunks = 0
	lift(arena)
	var there: Vector2 = p + arena.plan.farm.front_point(Vector2.ZERO)
	for wood in arena.plan.farm.woods:
		if wood.rect.has_point(there) and wood.gap(there) < 0.0:
			return true
	return false


func lift(arena) -> void:
	for kind in _growing._placed:
		var rows: Array = _growing._placed[kind]
		for i in range(_lifted.get(kind, 0), rows.size()):
			var at: Transform3D = rows[i]
			at.origin.y += hill(Vector2(at.origin.x, at.origin.z))
			rows[i] = at
		_lifted[kind] = rows.size()
	for i in range(_trunks, _growing._standing.size()):
		var tree: Dictionary = _growing._standing[i]
		var up := hill(Vector2(tree.at.x, tree.at.z))
		if up <= 0.0:
			continue
		tree.at.y += up
		var box = arena.boxes[tree.box] if tree.box >= 0 and tree.box < arena.boxes.size() else {}
		if box.has("center"):
			box.center.y += up
		if is_instance_valid(tree.get("shape")):
			tree.shape.position.y += up
		elif is_instance_valid(box.get("body")):
			box.body.position.y += up
	_trunks = _growing._standing.size()


## What the game gets when it asks which way up lies at a spot on a hill: a wide one.
func _any_slope():
	if _slope == null:
		_slope = Ramp.new()
		_slope.hw = 40.0
		_slope.hw_foot = 40.0
		_slope.id = -1
	return _slope
"""

var theirs: Callable            # path -> the game's script, as in country.gd
var why := ""

var _script: GDScript
var _game_of := Callable()
var _woods := false
var _pieces := []               # the nodes of the ground that was built


## `game_of` is () -> the game, and `woods` whether they can grow on hills.
func setup(get_script_of: Callable, game_of := Callable(), woods := true) -> void:
	theirs = get_script_of
	_game_of = game_of
	_woods = woods and game_of.is_valid()


func arena():
	var game = _game_of.call()
	return game.get("arena") if is_instance_valid(game) else null


## The object with the plateaus of `plain` (null if there are none) and the hills of `relief`. `middle` is where
## the middle of the map lies for the game. null if it can't be done, and `why` says so.
func with_hills(plain, relief, middle: Vector2):
	var kinds: GDScript = theirs.call("world/terrace_set.gd")
	if _script == null:
		_script = GDScript.new()
		_script.source_code = LAND
		if _script.reload() != OK:
			_script = null
			why = "The land of this version of the game works differently, so there are no hills."
			return null
	var out = _script.new()
	out.relief = relief
	out.middle = middle
	if _game_of.is_valid():
		# Never a lambda: the game may keep this object until it closes, and one of those crashed Godot then.
		out.ground = arena
		out.plants = _woods
	if plain != null:
		for n in ["terraces", "ramps", "passes", "ridges", "sites", "tracks", "hamlets", "shut"]:
			out.get(n).assign(plain.get(n))
		out.water = plain.water
		for key in plain.get_meta_list():
			out.set_meta(key, plain.get_meta(key))
	if out.terraces.is_empty():
		# There has to be one plateau, or our heights don't count. This one lies far outside the map, and nothing is built of it.
		var t = kinds.Terrace.new()
		t.kind = kinds.Kind.MESA
		t.outline = PackedVector2Array([Vector2(-9000, -9000), Vector2(-8990, -9000), Vector2(-8990, -8990)])
		t.open.resize(3)
		t.bounds = Rect2(-9000, -9000, 10, 10)
		out.terraces.append(t)
		out.spare = 0
		out.set_meta(&"no_sites", true)
	return out


## Builds the ground of the hills, once the map stands. Does nothing on a map without them, or a second time.
## Returns how many pieces it built.
func raise(arena) -> int:
	var where = arena.get("terraces") if arena != null else null
	var land = theirs.call("world/terraces.gd").cur
	if where == null or not is_instance_valid(where) or land == null or not "relief" in land or land.is_built:
		return 0
	land.is_built = true
	_pieces.clear()
	var relief = land.relief
	# The plain's own paint, so that a hill has no edge and shows roads and fields like the ground around it.
	var paint: Material = arena.ground_material()
	var built := 0
	for k in range(0, relief.depth - 1, PIECE):
		for x in range(0, relief.width - 1, PIECE):
			built += int(_piece(where, relief, land.middle, x, k, paint))
	return built


func _piece(where: Node3D, relief, middle: Vector2, x0: int, k0: int, paint: Material) -> bool:
	var wide: int = mini(PIECE, relief.width - 1 - x0) + 1
	var deep: int = mini(PIECE, relief.depth - 1 - k0) + 1
	var spots := PackedVector3Array()
	var ways := PackedVector3Array()
	var colours := PackedColorArray()
	var w: int = relief.width
	var h: PackedFloat32Array = relief.heights
	for k in range(k0, k0 + deep):
		for x in range(x0, x0 + wide):
			var i: int = k * w + x
			var p: Vector2 = relief.from + Vector2(x, k) * relief.CELL + middle
			spots.append(Vector3(p.x, h[i] if h[i] > 0.0 else -SINK, p.y))
			var left: float = h[i - 1] if x > 0 else 0.0
			var right: float = h[i + 1] if x < w - 1 else 0.0
			var north: float = h[i - w] if k > 0 else 0.0
			var south: float = h[i + w] if k < relief.depth - 1 else 0.0
			ways.append(Vector3(left - right, 2.0 * relief.CELL, north - south).normalized())
			# The same ground as on the plain around it. Bare stone would be the first and the third number.
			colours.append(Color(0.0, 0.0, 0.0, 1.0))
	var corners := PackedInt32Array()
	for k in deep - 1:
		for x in wide - 1:
			var a := k * wide + x
			if maxf(maxf(spots[a].y, spots[a + 1].y), maxf(spots[a + wide].y, spots[a + wide + 1].y)) <= 0.0:
				continue
			corners.append_array([a, a + 1, a + wide, a + 1, a + wide + 1, a + wide])
	if corners.is_empty():
		return false
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = spots
	parts[Mesh.ARRAY_NORMAL] = ways
	parts[Mesh.ARRAY_COLOR] = colours
	parts[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	var seen := MeshInstance3D.new()
	seen.name = "BoxHill_%d_%d" % [x0, k0]
	seen.mesh = mesh
	seen.material_override = paint
	where.add_child(seen)
	var faces := PackedVector3Array()
	for i in corners:
		faces.append(spots[i])
	var solid := ConcavePolygonShape3D.new()
	solid.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = solid
	where.body.add_child(shape)
	_pieces.append_array([seen, shape])
	return true


## Other hills on a map that already stands, for the walk view. `relief` is null if there are none any more.
## What the game put on the map stays where it is. Only trees go along, and `surface.gd` sees to that.
## False if it can't be done, and `why` says so.
func remake(arena, relief) -> bool:
	var kind = theirs.call("world/terraces.gd")
	var land = kind.cur
	if land != null and "relief" in land:
		if relief == null:
			relief = land.relief.get_script().new()
		land.relief = relief
	elif relief == null:
		return true
	else:
		land = with_hills(land, relief, Vector2.ZERO)
		if land == null:
			return false
	for piece in _pieces:
		if is_instance_valid(piece):
			piece.free()
	_pieces.clear()
	land.is_built = false
	if land != kind.cur:
		kind.adopt(land, arena.half)
	else:
		land.build_raster_over(Vector2.ONE * -(arena.half + 6.0), (arena.half + 6.0) * 2.0)
	var where = arena.get("terraces")
	if where == null or not is_instance_valid(where):
		where = kind.new()
		arena.terraces = where
		arena.add_child(where)
		await where.build(arena)
		if not is_instance_valid(arena):
			return false
	where.rock = land
	raise(arena)
	return true
