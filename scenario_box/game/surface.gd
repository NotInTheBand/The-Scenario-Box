extends RefCounted
## Drawn roads and woods on a map that already stands: the ground gets the road, and trees come and go, while the maker draws.
## It is what they will look like, not more: paths, bridges, fences and towns that follow a road come when the map is built again,
## and so does the kind of tree. Nothing of the game's own plan is changed, so a battle never sees any of this.
## land.gd has one of these. What the game no longer has is said by `missing`; then plan.gd shows the shapes instead.

const LAYERS := ["country.roads", "country.woods", "country.fields"]
const NEEDS := {
	"world/arena.gd": ["field", "plan", "growth", "skin", "flags", "half", "ground_material", "dress_ok", "_planting_keep", "_planting_ready", "_deck_rects"],
	"world/road_field.gd": ["rebake_owed", "rebake_out", "rebake_pay", "apply_to", "distance_at"],
	"world/town_plan.gd": ["roads", "farm"],
	"world/town_plan.gd:Road": ["a", "b", "width", "highway"],
	"world/terrain_props.gd": ["_nodes", "_all", "_standing", "_dirty", "_near_of", "recull_within", "flush", "_solid"],
	"world/ground_style.gd": ["recull_shrubs_within", "cull_shrubs_flush", "shrubs_culled"],
	"world/farm_plan.gd": ["nature", "front_point"],
	"world/front_nature.gd": ["wood_trees"],
}
const ROW := 16                  # numbers for each plant: where it stands and its colour
const BESIDE := 6.0              # metres from a drawn road to where the game may have laid it
const TREES_OFF := 3.0           # metres from the edge of a road to the nearest tree
const EDGE := 3.5                # the bushes around a wood stand this far outside of it
const HIGHEST := 40.0            # metres that a plant may be lifted at most, so that it is still seen up there
const POINTS := 400              # corners of a wood at most
const PAUSE := 6.0               # times what one round took, until the next one

var field                        # field.gd
var country                      # country.gd, for the shape of roads and woods
var map_data
var fields                       # fields.gd, or null
var height: Callable             # Vector2 -> metres
var planted := []                # the nodes of our own trees, for land.gd, which draws them simply from far away

var _arena
var _able := []                  # the layers that this ground can show
var _was := {}                   # layer -> id -> entry: how the ground was built
var _now := {}                   # the same as it is drawn
var _roads := []                 # the game's own list as the map was built
var _wide := 7.0
var _owed := {}                  # layer -> true: drawn, but not on the ground yet
var _areas := []                 # where plants were looked at last
var _new_roads := []             # [from, to, half its width] for each piece
var _bare := []                  # outlines where a wood was
var _green := []                 # outlines of all woods that are drawn
var _thin := {}                  # outline's place in `_green` -> how many of its trees stay, 0 to 1
var _open := {}                  # id -> outline: the fields as they are drawn, without a tree
var _shown_open := {}            # the same, when the plants were looked at last
var _trees := {}                 # id -> {"entry", "node"...}: our own trees in a wood
var _kinds := []                 # [name of a tree, a patch of the game's with such trees], the most common first
var _levels := {}                # kind of plant -> how high each of them stood above its ground when the map was built
var _trunks := []                # the same for the trees that a man can bump into: [how high, its shape]
var _new_hills := false          # hills have changed since then
var _rest := 0.0


func missing() -> Array:
	return field.missing(NEEDS, {}, [])


## The ground shows this land: [[id, layer, entry], ...]. From here on `show` changes it.
func begin(things: Array) -> void:
	let_go()
	var arena = field.game().get("arena")
	if not is_instance_valid(arena) or country == null or not missing().is_empty():
		return
	var plan = arena.plan
	if plan == null or plan.farm == null or plan.farm.nature == null or arena.field == null:
		return
	_arena = arena
	_was = _sorted(things)
	_now = _was
	if arena.ground_material() != null:
		_able.append("country.roads")
		_roads = plan.roads.duplicate()
		for r in _roads:
			if r.highway:
				_wide = r.width
				break
	if is_instance_valid(arena.growth) and is_instance_valid(arena.skin):
		_able.append("country.woods")
		_find_kinds()
		# The map came with its fields laid, but with the trees on them, because only those can come back.
		if fields != null:
			_able.append("country.fields")
			if not _was["country.fields"].is_empty():
				_owed["country.fields"] = true


func let_go() -> void:
	for n in planted:
		if is_instance_valid(n):
			n.queue_free()
	planted.clear()
	_arena = null
	for list in [_able, _roads, _areas, _new_roads, _bare, _green, _kinds]:
		list.clear()
	for list in [_owed, _thin, _trees, _open, _shown_open, _levels]:
		list.clear()
	_trunks.clear()
	_new_hills = false
	_was = {}
	_now = {}
	_rest = 0.0


## What is drawn now, in the same shape. Gives the layers that the ground shows by itself.
func show(things: Array) -> Array:
	if not is_instance_valid(_arena):
		return []
	var now := _sorted(things)
	for layer in _able:
		if now[layer] != _now[layer]:
			_owed[layer] = true
	_now = now
	return _able.duplicate()


func is_done() -> bool:
	return not is_instance_valid(_arena) or _owed.is_empty() and not _arena.field.rebake_out()


func _sorted(things: Array) -> Dictionary:
	var out := {}
	for layer in LAYERS:
		out[layer] = {}
	for t in things:
		if out.has(t[1]):
			out[t[1]][t[0]] = map_data.rounded(t[2])
	return out


## Once in every frame.
func tick(seconds: float) -> void:
	if not is_instance_valid(_arena):
		return
	# This takes a few frames.
	if _arena.field.rebake_out() and _arena.field.rebake_pay():
		_arena.field.apply_to(_arena.ground_material())
		# The hills (hills.gd) have a paint of their own.
		if is_instance_valid(_arena.get("terraces")):
			for piece in _arena.terraces.get_children():
				if piece is MeshInstance3D and str(piece.name).begins_with("BoxHill") and piece.material_override is ShaderMaterial:
					_arena.field.apply_to(piece.material_override)
					break
	_rest -= seconds
	if _owed.is_empty() or _rest > 0.0 or _arena.field.rebake_out():
		return
	var t0 := Time.get_ticks_usec()
	var roads: bool = _owed.has("country.roads")
	var sown: bool = _owed.has("country.fields")
	_owed.clear()
	if roads:
		_lay_roads()
	if sown:
		_open.clear()
		for id in _now["country.fields"]:
			var line: PackedVector2Array = map_data.points_of("country.fields", _now["country.fields"][id])
			if line.size() > 2 and line.size() <= POINTS:
				_open[id] = line
		fields.paint(_arena, _now["country.fields"])
	if "country.woods" in _able:
		_plant()
	_rest = (Time.get_ticks_usec() - t0) / 1e6 * PAUSE


# --- Roads -------------------------------------------------------------------------------------------

# The entries of a layer that aren't as they were built: [as built or null, as drawn or null].
func _changed(layer: String) -> Array:
	var out := []
	for id in _was[layer]:
		if _now[layer].get(id) == null or not _is_same(layer, _was[layer][id], _now[layer][id]):
			out.append([_was[layer][id], _now[layer].get(id), id])
	for id in _now[layer]:
		if not _was[layer].has(id):
			out.append([null, _now[layer][id], id])
	return out


func _is_same(layer: String, a: Dictionary, b: Dictionary) -> bool:
	return map_data.points_of(layer, a) == map_data.points_of(layer, b) and a.get("density") == b.get("density")


func _lay_roads() -> void:
	var gone: Array[PackedVector2Array] = []
	var stay: Array[PackedVector2Array] = []
	_new_roads.clear()
	var changed := _changed("country.roads")
	for x in changed:
		if x[0] != null:
			gone.append(map_data.points_of("country.roads", x[0]))
	for id in _was["country.roads"]:
		if not changed.any(func(x): return x[2] == id):
			stay.append(map_data.points_of("country.roads", _was["country.roads"][id]))
	var all := []
	for r in _roads:
		if gone.is_empty() or not r.highway or not gone.any(func(l): return _lies_on(r, l)) or stay.any(func(l): return _lies_on(r, l, 1.5)):
			all.append(r)
	var piece: GDScript = field.script("world/town_plan.gd:Road")
	for x in changed:
		if x[1] == null:
			continue
		var line: PackedVector2Array = map_data.points_of("country.roads", x[1])
		if line.size() < 2:
			continue
		line = country._even(line)
		for i in range(1, line.size()):
			if line[i - 1].distance_to(line[i]) > 0.3:
				all.append(piece.new(line[i - 1], line[i], _wide, true))
				_new_roads.append([line[i - 1], line[i], _wide * 0.5])
	_arena.field.rebake_owed(all)


# Whether a piece of the game's road belongs to this line: near it at both ends, and going the same way.
static func _lies_on(r, line: PackedVector2Array, near := BESIDE) -> bool:
	return _off(r.a, line) < near and _off(r.b, line) < near and _off((r.a + r.b) * 0.5, line) < near and _goes_along(r.b - r.a, (r.a + r.b) * 0.5, line)


static func _off(p: Vector2, line: PackedVector2Array) -> float:
	var out := INF
	for i in range(1, line.size()):
		out = minf(out, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])))
	return sqrt(out)


static func _goes_along(way: Vector2, at: Vector2, line: PackedVector2Array) -> bool:
	var best := INF
	var along := Vector2.ZERO
	for i in range(1, line.size()):
		var d := at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at, line[i - 1], line[i]))
		if d < best:
			best = d
			along = line[i] - line[i - 1]
	return absf(way.normalized().dot(along.normalized())) > 0.7


# --- Hills that rise under the trees -------------------------------------------------------------------

## To be called before the hills change, for as long as the plants still stand where the map put them.
func before_hills() -> void:
	if not is_instance_valid(_arena) or not "country.woods" in _able or not _levels.is_empty():
		return
	var all: Dictionary = _arena.growth._all
	for kind in all:
		var rows: PackedFloat32Array = all[kind]
		var level := PackedFloat32Array()
		level.resize(int(rows.size() / float(ROW)))
		for i in level.size():
			level[i] = rows[i * ROW + 7] - height.call(Vector2(rows[i * ROW + 3], rows[i * ROW + 11]))
		_levels[kind] = level
	_trunks.clear()
	for tree in _arena.growth._standing:
		var up: float = height.call(Vector2(tree.at.x, tree.at.z))
		_trunks.append([tree.at.y - up, tree.shape.position.y - up if is_instance_valid(tree.get("shape")) else 0.0])


## The hills are others now. Every plant goes up or down with its ground, and what the map would leave out there goes.
func after_hills() -> void:
	if not is_instance_valid(_arena) or _levels.is_empty():
		return
	_new_hills = true
	var growth = _arena.growth
	var area := Rect2()
	for kind in _levels:
		var rows: PackedFloat32Array = growth._all.get(kind, PackedFloat32Array())
		var level: PackedFloat32Array = _levels[kind]
		if rows.size() != level.size() * ROW:
			continue
		var near = growth._near_of.get(kind)
		var moved := false
		for i in level.size():
			var p := Vector2(rows[i * ROW + 3], rows[i * ROW + 11])
			var y: float = level[i] + height.call(p)
			var by := y - rows[i * ROW + 7]
			if absf(by) < 0.005:
				continue
			rows[i * ROW + 7] = y
			if near is Array and i < near.size() and is_instance_valid(near[i]):
				near[i].position.y += by
			area = area.expand(p) if area.has_area() else Rect2(p, Vector2.ONE)
			moved = true
		if moved:
			growth._all[kind] = rows
			growth._dirty[kind] = false
			for patch in growth._nodes.get(kind, []):
				_can_be_seen_up_there(patch.node)
	for i in mini(_trunks.size(), growth._standing.size()):
		var tree: Dictionary = growth._standing[i]
		var up: float = height.call(Vector2(tree.at.x, tree.at.z))
		tree.at.y = _trunks[i][0] + up
		if is_instance_valid(tree.get("shape")):
			tree.shape.position.y = _trunks[i][1] + up
	if area.has_area():
		_look_at([area.grow(1.0)])
	for id in _trees:
		_lift(_trees[id])


static func _can_be_seen_up_there(node: Variant) -> void:
	if is_instance_valid(node) and node.custom_aabb.has_volume() and node.custom_aabb.size.y < HIGHEST:
		node.custom_aabb.size.y += HIGHEST


func _lift(wood: Dictionary) -> void:
	for i in wood.nodes.size():
		var rows: PackedFloat32Array = wood.rows[i]
		var moved := false
		for at in range(0, rows.size(), ROW):
			var y: float = height.call(Vector2(rows[at + 3], rows[at + 11])) - 0.02
			moved = moved or absf(rows[at + 7] - y) > 0.005
			rows[at + 7] = y
		if moved:
			wood.rows[i] = rows
			_fill(wood.nodes[i], PackedFloat32Array())       # so that `_clear_roads` lays all of them anew
	_clear_roads(wood)


# Only woods grow over hills (hills.gd). A single tree would be gone once the map is built again.
func _on_a_bare_slope(p: Vector2) -> bool:
	if height.call(p) < 0.3:
		return false
	for id in _now["country.woods"]:
		var line: PackedVector2Array = map_data.points_of("country.woods", _now["country.woods"][id])
		if line.size() > 2 and (Geometry2D.is_point_in_polygon(p, line) or _off_edge(p, line) < EDGE):
			return false
	return true


# --- Trees and bushes --------------------------------------------------------------------------------

func _plant() -> void:
	var areas := []
	_bare.clear()
	_green.clear()
	_thin.clear()
	var changed := _changed("country.woods")
	for id in _now["country.woods"]:
		_green.append(map_data.points_of("country.woods", _now["country.woods"][id]))
		var was = _was["country.woods"].get(id)
		if was != null and _dense(was) > _dense(_now["country.woods"][id]):
			_thin[_green.size() - 1] = _dense(_now["country.woods"][id]) / _dense(was)
	var there := {}
	for x in changed:
		if x[0] != null:
			_bare.append(map_data.points_of("country.woods", x[0]))
			areas.append(_around(_bare[-1]).grow(EDGE))
		if x[1] != null:
			there[x[2]] = true
			if _trees.get(x[2], {}).get("entry") != x[1]:
				_fell(x[2])
				_grow(x[2], x[1], x[0])
	for id in _trees.keys():
		if not there.has(id):
			_fell(id)
	for r in _new_roads:
		areas.append(Rect2(r[0], Vector2.ZERO).expand(r[1]).grow(r[2] + TREES_OFF + 0.1))
	for id in _open:
		if _shown_open.get(id) != _open[id]:
			areas.append(_around(_open[id]).grow(0.1))
	for id in _shown_open:
		if _open.get(id) != _shown_open[id]:
			areas.append(_around(_shown_open[id]).grow(0.1))
	_shown_open = _open.duplicate()
	# Where something was changed the last time, too: it may have been taken back.
	var all := areas.duplicate()
	for a in _areas:
		if not a in areas:
			all.append(a)
	_areas = areas
	_look_at(all)
	# A road or a field laid through a wood that was only drawn, too.
	for id in _trees:
		_clear_roads(_trees[id])


## The game has looked at the plants here anew, after a trench or a building. It knows nothing of our changes.
func again(area: Rect2) -> void:
	if is_instance_valid(_arena) and (_areas.any(func(a): return a.intersects(area)) or _open.values().any(func(line): return _around(line).intersects(area))):
		_look_at([area])


func _look_at(areas: Array) -> void:
	if areas.is_empty():
		return
	var theirs := Callable()
	if _arena._planting_ready():
		theirs = _arena._planting_keep(_arena._deck_rects)
	var keep := func(p: Vector3) -> bool:
		return _may_stand(Vector2(p.x, p.z)) and (not theirs.is_valid() or theirs.call(p))
	for a in areas:
		_arena.growth.recull_within(a, keep)
		if _arena.skin.shrubs_culled():
			_arena.skin.recull_shrubs_within(a, keep)
	_arena.growth.flush()
	_arena.skin.cull_shrubs_flush()


func _may_stand(p: Vector2) -> bool:
	if _on_road(p) or _in_field(p) or _new_hills and _on_a_bare_slope(p):
		return false
	for i in _thin:
		if Geometry2D.is_point_in_polygon(p, _green[i]) and _dice(p) > _thin[i]:
			return false
	for line in _bare:
		if (Geometry2D.is_point_in_polygon(p, line) or _off_edge(p, line) < EDGE) and not _green.any(func(g): return Geometry2D.is_point_in_polygon(p, g) or _off_edge(p, g) < EDGE):
			return false
	return true


func _in_field(p: Vector2) -> bool:
	for id in _open:
		if Geometry2D.is_point_in_polygon(p, _open[id]):
			return true
	return false


func _on_road(p: Vector2) -> bool:
	for r in _new_roads:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, r[0], r[1])) < r[2] + TREES_OFF:
			return true
	return false


static func _off_edge(p: Vector2, line: PackedVector2Array) -> float:
	var out := INF
	for i in line.size():
		out = minf(out, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])))
	return sqrt(out)


static func _around(line: PackedVector2Array) -> Rect2:
	var out := Rect2(line[0], Vector2.ZERO) if not line.is_empty() else Rect2()
	for p in line:
		out = out.expand(p)
	return out


static func _dense(entry: Dictionary) -> float:
	var d = entry.get("density", 70)
	return clampf(float(d), 20.0, 100.0) if d is float or d is int else 70.0


# The same number for the same spot every time, 0 to 1.
static func _dice(p: Vector2, turn := 0) -> float:
	return (hash(Vector3i(roundi(p.x * 4.0), roundi(p.y * 4.0), turn)) & 0xffff) / 65535.0


# Which trees this map has, from the game's own. Ours are copies of them.
func _find_kinds() -> void:
	var many := {}
	for t in _arena.growth._standing:
		if t.get("down") != true:
			many[t.id] = many.get(t.id, 0) + 1
	var names := many.keys()
	names.sort_custom(func(a, b): return many[a] > many[b])
	for n in names:
		var patches = _arena.growth._nodes.get(n)
		if patches is Array and not patches.is_empty() and is_instance_valid(patches[0].get("node")) and _arena.growth._all.get(n, PackedFloat32Array()).size() >= ROW:
			_kinds.append([n, patches[0]])
		if _kinds.size() >= 6:
			break


# New trees for a wood. Where it was a wood before, the old ones stay, unless it gets denser.
func _grow(id: String, entry: Dictionary, was: Variant) -> void:
	_trees[id] = {"entry": entry, "nodes": [], "rows": []}
	var nature = _arena.plan.farm.nature
	var o: Vector2 = _arena.plan.farm.front_point(Vector2.ZERO)
	# A damaged file can hold anything, so only what the map data makes of it goes on.
	var line := []
	for p in map_data.points_of("country.woods", entry):
		line.append([p.x, p.y])
	var wood = country.a_wood(id.get_slice(".", 2), {"outline": line, "density": _dense(entry)}, o) if line.size() <= POINTS else null
	if wood == null or _kinds.is_empty():
		return
	var old := PackedVector2Array()
	var more := 1.0
	if was != null:
		old = map_data.points_of("country.woods", was)
		more = clampf(1.0 - _dense(was) / _dense(entry), 0.0, 1.0)
	var half: float = _arena.half
	var rows := {}
	var first: int = absi(hash(id)) % _kinds.size()
	for at in nature.wood_trees(wood, Rect2(o - Vector2(half, half), Vector2(half, half) * 2.0)):
		var p: Vector2 = at - o
		if not old.is_empty() and Geometry2D.is_point_in_polygon(p, old) and _dice(p, 1) >= more:
			continue
		if not _is_free(p):
			continue
		var kind: Array = _kinds[first if _dice(p, 2) < 0.7 else (first + 1) % _kinds.size()]
		rows.get_or_add(kind[0], []).append(p)
	for kind in _kinds:
		if rows.has(kind[0]):
			_put(_trees[id], kind, rows[kind[0]])


func _is_free(p: Vector2) -> bool:
	var at := Vector3(p.x, 0.0, p.y)
	if maxf(absf(p.x), absf(p.y)) > _arena.half - 1.0 or not _arena.dress_ok(at) or _arena.growth._solid(at, 0.6) or _arena.field.distance_at(at) < 7.5:
		return false
	var water = _arena.get("water")
	if is_instance_valid(water) and water.has_method("wet") and water.wet(p, 2.5):
		return false
	return not _arena.flags.any(func(f): return Vector2(f.x, f.z).distance_to(p) < 9.0)


# Each tree is a copy of one of the game's, with its own size, turn and colour, set down somewhere else.
func _put(wood: Dictionary, kind: Array, spots: Array) -> void:
	var source: PackedFloat32Array = _arena.growth._all[kind[0]]
	var there := int(source.size() / float(ROW))
	var data := PackedFloat32Array()
	for p in spots:
		var from := int(_dice(p, 3) * (there - 1)) * ROW
		var row := source.slice(from, from + ROW)
		row[3] = p.x
		row[7] = height.call(p) - 0.02
		row[11] = p.y
		data.append_array(row)
	var model: MultiMeshInstance3D = kind[1].node
	var node := MultiMeshInstance3D.new()
	node.name = "ScenarioWood"
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors = model.multimesh.use_colors
	node.multimesh.use_custom_data = model.multimesh.use_custom_data
	node.multimesh.mesh = model.multimesh.mesh
	node.material_override = model.material_override
	node.layers = model.layers
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_arena.growth.add_child(node)
	wood.nodes.append(node)
	wood.rows.append(data)
	planted.append(node)
	_fill(node, data)


func _fill(node: MultiMeshInstance3D, data: PackedFloat32Array) -> void:
	node.multimesh.instance_count = int(data.size() / float(ROW))
	if data.is_empty():
		return
	node.multimesh.buffer = data
	node.multimesh.custom_aabb = AABB()
	node.custom_aabb = node.multimesh.get_aabb().grow(1.0)


func _clear_roads(wood: Dictionary) -> void:
	for i in wood.nodes.size():
		var all: PackedFloat32Array = wood.rows[i]
		var data := PackedFloat32Array()
		for at in range(0, all.size(), ROW):
			var p := Vector2(all[at + 3], all[at + 11])
			if not _on_road(p) and not _in_field(p):
				data.append_array(all.slice(at, at + ROW))
		if data.size() != wood.nodes[i].multimesh.instance_count * ROW:
			_fill(wood.nodes[i], data)


func _fell(id: String) -> void:
	for n in _trees.get(id, {}).get("nodes", []):
		planted.erase(n)
		if is_instance_valid(n):
			n.queue_free()
	_trees.erase(id)
