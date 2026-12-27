extends Node3D
## Land that is drawn but not built yet, as see-through shapes in the walk view: roads, rivers, woods with their trees, high
## ground and towns. What was built and isn't drawn like that any more lies under red. The ground itself changes only when the
## map is built again. Knows nothing of the game: view_3d.gd says how high the ground is and what is drawn.

const LEVEL := 5.0               # metres from one level of high ground to the next, about
const OVER := 0.25               # metres above the ground, so that the two don't flicker
const STEP := 8.0                # a longer piece of a road is bent over hills in steps of this
const TREES := 700               # in one wood at most
const APART := 8.0               # metres between two of them
const TOWN_WALL := 5.0
const GONE := Color(0.95, 0.25, 0.2, 0.4)
const COLOURS := {"country.roads": Color(0.93, 0.84, 0.6, 0.65), "country.rivers": Color(0.35, 0.65, 0.95, 0.65), "country.lakes": Color(0.35, 0.65, 0.95, 0.65), "country.woods": Color(0.3, 0.62, 0.3, 0.55),
	"country.plateaus": Color(0.85, 0.66, 0.45, 0.6), "country.towns": Color(0.96, 0.86, 0.72, 0.4), "country.fields": Color(0.86, 0.8, 0.5, 0.45),
	"country.fords": Color(0.8, 0.92, 0.95, 0.6)}

var map_data: RefCounted
var ground: Callable             # Vector2 -> metres

var _built := {}                 # id -> {"layer", "entry"}: what the ground shows
var _shown := {}                 # id -> {"entry", "nodes"}. An empty entry: it was built and is gone
var _paint: StandardMaterial3D
var _tree: ArrayMesh


func _init() -> void:
	name = "ScenarioPlan"
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED


## The land the ground shows: [[id, layer, entry], ...] as in desk.gd. Everything is measured against it from now on.
func built(things: Array) -> void:
	_built = {}
	for thing in things:
		if COLOURS.has(thing[1]):
			_built[thing[0]] = {"layer": thing[1], "entry": thing[2].duplicate(true)}
	show_land(things)


## Shows what differs from that. Only what has changed since the last time is made anew. The ground itself already shows what is
## drawn on the layers in `done`.
func show_land(things: Array, done := []) -> void:
	var there := {}
	for thing in things:
		if not COLOURS.has(thing[1]) or thing[1] in done:
			continue
		var id: String = thing[0]
		there[id] = true
		if _built.has(id) and _is_same(_built[id].entry, thing[2]):
			_drop(id)
		elif not _shown.has(id) or _shown[id].entry != thing[2]:
			_drop(id)
			var made := _shape(thing[1], thing[2], COLOURS[thing[1]])
			if _built.has(id):
				made.append_array(_shape(_built[id].layer, _built[id].entry, GONE))
			_shown[id] = {"entry": thing[2].duplicate(true), "nodes": made}
	for id in _built:
		if not there.has(id) and not _built[id].layer in done and (not _shown.has(id) or not _shown[id].entry.is_empty()):
			_drop(id)
			_shown[id] = {"entry": {}, "nodes": _shape(_built[id].layer, _built[id].entry, GONE)}
	for id in _shown.keys():
		if not there.has(id) and (not _built.has(id) or _built[id].layer in done):
			_drop(id)


func is_empty() -> bool:
	return _shown.is_empty()


## The ids of what is see-through now. Those that were taken away have true.
func waiting() -> Dictionary:
	var out := {}
	for id in _shown:
		out[id] = _shown[id].entry.is_empty()
	return out


func _drop(id: String) -> void:
	for n in _shown.get(id, {}).get("nodes", []):
		n.queue_free()
	_shown.erase(id)


# Whether both give the same ground. A name or a lock changes nothing, and neither does the rounding when a step is done.
func _is_same(a: Dictionary, b: Dictionary) -> bool:
	if a == b:
		return true
	var tidy := func(entry: Dictionary) -> Dictionary:
		var e: Dictionary = map_data.rounded(entry)
		for n in ["name", "locked", "note", "part_of"]:
			e.erase(n)
		return e
	return tidy.call(a) == tidy.call(b)


# --- Shapes --------------------------------------------------------------------------------------

func _shape(layer: String, entry: Dictionary, colour: Color) -> Array:
	var points: PackedVector2Array = map_data.points_of(layer, entry)
	var gone := colour == GONE
	var s := {"at": PackedVector3Array(), "colour": PackedColorArray()}
	var out := []
	match layer:
		"country.roads", "country.rivers":
			var widths: PackedFloat32Array = map_data.widths_of(entry, points) if layer == "country.rivers" else PackedFloat32Array([map_data.width_of(layer, entry)])
			_ribbon(s, points, widths[0], OVER * (1.4 if gone else 1.0), colour, widths[-1])
		"country.fields":
			_top(s, points, 0.0, colour)
		"country.lakes":
			for edge in map_data.rim(layer, entry):
				_top(s, edge, 0.0, colour if str(entry.get("kind")) != "marsh" else Color(colour, colour.a * 0.6))
		"country.woods":
			_top(s, points, 0.0, Color(colour, colour.a * 0.5))
			if not gone:
				out.append(_trees(points, float(entry.get("density", 70)) if entry.get("density", 70) is float or entry.get("density", 70) is int else 70.0))
		"country.plateaus":
			var level: Variant = entry.get("level", 1)
			var high := LEVEL * (clampi(int(level), 1, 2) if level is int or level is float else 1)
			_wall(s, points, 0.0 if gone else high - LEVEL, 1.0 if gone else high, colour.darkened(0.25))
			_top(s, points, 0.0 if gone else high, colour, not gone)
			for ramp in entry.get("ramps", []) if entry.get("ramps") is Array and not gone else []:
				_ramp(s, points, ramp, high, colour.lightened(0.25))
		"country.towns":
			if not points.is_empty():
				var round_ := PackedVector2Array()
				for i in 48:
					round_.append(points[0] + Vector2.from_angle(TAU * i / 48) * maxf(map_data.width_of(layer, entry) * 0.5, 5.0))
				_top(s, round_, 0.0, Color(colour, colour.a * 0.6))
				_wall(s, round_, 0.0, TOWN_WALL, colour, true)
		"country.fords":
			if not points.is_empty():
				var half := maxf(map_data.width_of(layer, entry) * 0.5, 5.0)
				_top(s, PackedVector2Array(range(24).map(func(i: int) -> Vector2: return points[0] + Vector2.from_angle(TAU * i / 24) * half)), 0.0, colour)
	if not s.at.is_empty():
		var parts := []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = s.at
		parts[Mesh.ARRAY_COLOR] = s.colour
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		out.append(node)
	for node in out:
		node.material_override = _paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	return out


func _on(p: Vector2, high := 0.0) -> Vector3:
	return Vector3(p.x, maxf(ground.call(p), high) + OVER, p.y)


func _four(s: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, low: Color, high := low) -> void:
	s.at.append_array(PackedVector3Array([a, b, c, a, c, d]))
	s.colour.append_array(PackedColorArray([low, low, high, low, high, high]))


func _ribbon(s: Dictionary, points: PackedVector2Array, wide: float, up: float, colour: Color, end := -1.0) -> void:
	var line := PackedVector2Array()
	for i in range(1, points.size()):
		var steps := clampi(ceili(points[i - 1].distance_to(points[i]) / STEP), 1, 200)
		for k in steps:
			line.append(points[i - 1].lerp(points[i], float(k) / steps))
	if line.is_empty():
		return
	line.append(points[-1])
	var last := []
	for i in line.size():
		var side := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized().orthogonal() * (wide if end < 0.0 else lerpf(wide, end, float(i) / (line.size() - 1))) * 0.5
		var now := [_on(line[i] - side) + Vector3.UP * up, _on(line[i] + side) + Vector3.UP * up]
		if not last.is_empty():
			_four(s, last[0], last[1], now[1], now[0], colour)
		last = now


# `level`: flat at `high`, or else it follows the ground.
func _top(s: Dictionary, line: PackedVector2Array, high: float, colour: Color, level := false) -> void:
	if line.size() < 3:
		return
	for i in Geometry2D.triangulate_polygon(line):
		s.at.append(Vector3(line[i].x, high + OVER, line[i].y) if level else _on(line[i], high))
		s.colour.append(colour)


# With `fades` it vanishes towards the top.
func _wall(s: Dictionary, line: PackedVector2Array, low: float, high: float, colour: Color, fades := false) -> void:
	for i in line.size():
		var a := line[i - 1]
		var b := line[i]
		_four(s, Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, high + OVER, b.y), Vector3(a.x, high + OVER, a.y), colour, Color(colour, 0.0) if fades else colour)


func _ramp(s: Dictionary, line: PackedVector2Array, ramp: Variant, high: float, colour: Color) -> void:
	if not ramp is Dictionary or not map_data.is_point(ramp.get("at")) or line.size() < 3:
		return
	var at: Vector2 = map_data.point(ramp.at)
	var wide: float = clampf(ramp.width, 1.0, 40.0) if ramp.get("width") is float or ramp.get("width") is int else 14.0
	var best := INF
	var along := Vector2.RIGHT
	for i in line.size():
		var d := Geometry2D.get_closest_point_to_segment(at, line[i - 1], line[i]).distance_to(at)
		if d < best:
			best = d
			along = (line[i] - line[i - 1]).normalized()
	var out := along.orthogonal()
	if Geometry2D.is_point_in_polygon(at + out, line):
		out = -out
	var foot := at + out * LEVEL * 3.0
	var side := along * wide * 0.5
	var top := high + OVER * 2.0
	var low := high - LEVEL + OVER
	_four(s, Vector3(foot.x - side.x, low, foot.y - side.y), Vector3(foot.x + side.x, low, foot.y + side.y), Vector3(at.x + side.x, top, at.y + side.y), Vector3(at.x - side.x, top, at.y - side.y), colour)


# Trees stand in rows that are shaken a little. Where they will really stand, only the game knows.
func _trees(line: PackedVector2Array, density: float) -> MultiMeshInstance3D:
	var area := Rect2(line[0], Vector2.ZERO) if not line.is_empty() else Rect2()
	for p in line:
		area = area.expand(p)
	var apart := maxf(APART * sqrt(70.0 / clampf(density, 20.0, 100.0)), sqrt(area.get_area() / (TREES * 1.5)))
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var spots: Array[Transform3D] = []
	var y := area.position.y
	while y < area.end.y and line.size() > 2 and spots.size() < TREES:
		var x := area.position.x
		while x < area.end.x and spots.size() < TREES:
			var p := Vector2(x + dice.randf() * apart * 0.7, y + dice.randf() * apart * 0.7)
			if Geometry2D.is_point_in_polygon(p, line):
				spots.append(Transform3D(Basis.from_scale(Vector3.ONE * dice.randf_range(0.75, 1.15)), _on(p)))
			x += apart
		y += apart
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.mesh = _one_tree()
	many.multimesh.instance_count = spots.size()
	for i in spots.size():
		many.multimesh.set_instance_transform(i, spots[i])
	return many


func _one_tree() -> ArrayMesh:
	if _tree == null:
		var s := {"at": PackedVector3Array(), "colour": PackedColorArray()}
		var green: Color = COLOURS["country.woods"]
		for part in [[1.5, 2.6, 6.0], [4.5, 1.8, 9.0]]:
			for i in 7:
				var a: Vector2 = Vector2.from_angle(TAU * i / 7) * part[1]
				var b: Vector2 = Vector2.from_angle(TAU * (i + 1) / 7) * part[1]
				s.at.append_array(PackedVector3Array([Vector3(a.x, part[0], a.y), Vector3(b.x, part[0], b.y), Vector3(0, part[2], 0)]))
				var shade := green.darkened(0.12 * (i % 3))
				s.colour.append_array(PackedColorArray([shade.darkened(0.2), shade.darkened(0.2), shade.lightened(0.1)]))
		var parts := []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = s.at
		parts[Mesh.ARRAY_COLOR] = s.colour
		_tree = ArrayMesh.new()
		_tree.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	return _tree
