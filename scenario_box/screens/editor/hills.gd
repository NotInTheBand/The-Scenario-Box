extends RefCounted
## The picture of the hills on the flat map: light and shade, and a line for every step of height. How high the land is comes from
## `format/relief.gd`; here it is only made visible.
##
## Working it out takes longer than one frame on a large map, so it is done beside the window. Until a new picture is ready,
## the one before stays, so a hill follows the brush a moment later.

signal ready_now

const ABOVE := 0.25              # metres over the ground, so that it doesn't swallow them in 3D
const LINE_EVERY := 2.0         # metres of height between two lines
const STRONG_EVERY := 5         # every so many lines, a strong one
const LIGHT := Vector3(-0.55, 0.62, -0.55)      # from the north-west, as on printed maps
const DARK := Color(0.23, 0.15, 0.07)
const BRIGHT := Color(1.0, 0.96, 0.82)
const EARTH := Color(0.66, 0.5, 0.3)

var map_data: RefCounted
var relief: RefCounted          # null without hills
var texture: ImageTexture
var area := Rect2()             # where the picture lies, in metres
var thin := PackedVector2Array()        # height lines, as pairs of points
var strong := PackedVector2Array()

var _asked := 0                 # what the newest picture was, or will be, made of
var _next := []
var _job := -1
var _made := {}


## `also` are entries that aren't in the scenario yet: what is under the brush.
func want(map: Dictionary, survey: Dictionary, also := {}) -> void:
	var hills := {}
	if map.get("country") is Dictionary and map.country.get("hills") is Dictionary:
		hills = map.country.hills
	if hills.is_empty() and also.is_empty():
		_next = []
		_asked = 0
		if relief != null:
			_take({})
		return
	var land: Dictionary = map_data.land(map, survey)
	var parts := {"buildings": map.get("buildings"), "works": map.get("works"), "craters": map.get("craters"), "changes": map.get("changes"), "props": _crossings(map.get("props"))}
	var key := hash([hills, also, land.roads, land.rivers, land.lakes, land.towns, land.starts, parts, survey.get("code"), survey.get("houses", []).size()])
	if key == _asked:
		return
	_asked = key
	var half: float = map_data.half_of(map, survey)
	var some := {"hills": hills.merged(also).duplicate(true)}
	for n in ["roads", "rivers", "lakes", "towns", "starts"]:
		some[n] = land[n].duplicate(true)
	_next = [some, survey, half if half > 0.0 else 1118.0, parts.duplicate(true)]
	_go_on()


# The land is flat along bridges and causeways. Trees and the like change nothing, so they don't have it worked out anew.
func _crossings(props: Variant) -> Dictionary:
	var out := {}
	for n in props if props is Dictionary else {}:
		if props[n] is Dictionary and map_data.about("props", props[n]).get("crosses", false):
			out[n] = props[n]
	return out


## In every frame. Takes what is done and begins what is next.
func tick() -> void:
	if _job >= 0 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_take(_made)
		_go_on()


## Waits for it. For tests, and before the window goes.
func finish() -> void:
	while _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		_take(_made)
		_go_on()


func is_busy() -> bool:
	return _job >= 0


func height(p: Vector2) -> float:
	return relief.at(p) if relief != null else 0.0


## With `only_lines` over the battlefield itself, where straight from above nobody can tell how high something is.
func draw(on: CanvasItem, put: Transform2D, strength := 1.0, only_lines := false) -> void:
	if relief == null or texture == null:
		return
	var s := put.get_scale().x
	if not only_lines:
		on.draw_texture_rect(texture, put * area, false, Color(1, 1, 1, strength))
	on.draw_set_transform_matrix(put)
	if only_lines and s > 0.16:
		for lines: PackedVector2Array in [strong, thin if s > 0.35 else PackedVector2Array()]:
			if not lines.is_empty():
				on.draw_multiline(lines, Color(1, 1, 1, 0.5), 3.0 / s)
	if s > 0.35 and not thin.is_empty():
		on.draw_multiline(thin, Color(DARK, 0.34 * strength), 1.0 / s)
	if s > 0.16 and not strong.is_empty():
		on.draw_multiline(strong, Color(DARK, 0.6 * strength), 1.5 / s)
	on.draw_set_transform_matrix(Transform2D.IDENTITY)


## The same height lines for the 3D view, lying on the slopes. Null where there is no hill.
func lines() -> ArrayMesh:
	if _lines == null:
		for i in _raised_lines.size():
			if _raised_lines[i].is_empty():
				continue
			_lines = ArrayMesh.new() if _lines == null else _lines
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = _raised_lines[i]
			_lines.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
			var paint := StandardMaterial3D.new()
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			paint.albedo_color = Color(DARK, [0.6, 0.95][i])
			_lines.surface_set_material(_lines.get_surface_count() - 1, paint)
	return _lines

var _raised_lines := []          # PackedVector3Array of the thin ones, then of the strong ones
var _lines: ArrayMesh


static func _raised(line: PackedVector2Array, shape: RefCounted) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(line.size())
	for i in line.size():
		out[i] = Vector3(line[i].x, shape.at(line[i]) + ABOVE, line[i].y)
	return out


func _go_on() -> void:
	if _job >= 0 or _next.is_empty() or map_data.relief == null:
		return
	var from := _next
	_next = []
	var made := {}
	_made = made
	_job = WorkerThreadPool.add_task(_work.bind(map_data.relief.new(), from, made))


func _take(made: Dictionary) -> void:
	relief = made.get("relief")
	texture = ImageTexture.create_from_image(made.picture) if relief != null else null
	area = made.get("area", Rect2())
	thin = made.get("thin", PackedVector2Array())
	strong = made.get("strong", PackedVector2Array())
	_raised_lines = made.get("raised", [])
	_lines = null
	ready_now.emit()


# Beside the window: touches only what it was given.
static func _work(shape: RefCounted, from: Array, made: Dictionary) -> void:
	if not shape.make(from[0], from[1], from[2], from[3]):
		return
	var w: int = shape.width
	var d: int = shape.depth
	var h: PackedFloat32Array = shape.heights
	var bytes := PackedByteArray()
	bytes.resize(w * d * 4)
	var light := LIGHT.normalized()
	var flat := light.y
	for k in range(1, d - 1):
		for i in range(k * w + 1, k * w + w - 1):
			if h[i] + h[i - 1] + h[i + 1] + h[i - w] + h[i + w] <= 0.0:
				continue
			var way := Vector3(h[i - 1] - h[i + 1], 2.0 * shape.CELL, h[i - w] - h[i + w]).normalized()
			var lit := (way.dot(light) - flat) * 1.6
			var colour := EARTH.lerp(DARK if lit < 0.0 else BRIGHT, minf(absf(lit) * 1.5, 1.0))
			var alpha := clampf(0.1 + h[i] * 0.012 + absf(lit) * 0.75, 0.0, 0.72) * minf(h[i] / 0.6, 1.0)
			var at := i * 4
			bytes[at] = int(colour.r * 255.0)
			bytes[at + 1] = int(colour.g * 255.0)
			bytes[at + 2] = int(colour.b * 255.0)
			bytes[at + 3] = int(alpha * 255.0)
	# Where nothing is raised, the colour still counts at the rim, because the picture is drawn smoothly.
	for i in w * d:
		if bytes[i * 4 + 3] == 0:
			bytes[i * 4] = int(EARTH.r * 255.0)
			bytes[i * 4 + 1] = int(EARTH.g * 255.0)
			bytes[i * 4 + 2] = int(EARTH.b * 255.0)
	var thin_ := PackedVector2Array()
	var strong_ := PackedVector2Array()
	for k in d - 1:
		for i in range(k * w, k * w + w - 1):
			var a := h[i]
			var b := h[i + 1]
			var c := h[i + w]
			var e := h[i + w + 1]
			var high := maxf(maxf(a, b), maxf(c, e))
			if high <= 0.0:
				continue
			var n := floori(minf(minf(a, b), minf(c, e)) / LINE_EVERY) + 1
			# The lowest line lies a little above the plain, so that it shows where a hill begins.
			if n == 1 and minf(minf(a, b), minf(c, e)) < 0.3:
				n = 0
			while n * LINE_EVERY < high:
				var y := maxf(n * LINE_EVERY, 0.3)
				if y < high:
					var p: Vector2 = shape.from + Vector2(i - k * w, k) * shape.CELL
					_cross(strong_ if n % STRONG_EVERY == 0 and n > 0 else thin_, p, shape.CELL, a, b, c, e, y)
				n += 1
	made["area"] = Rect2(shape.from - Vector2.ONE * shape.CELL * 0.5, Vector2(w, d) * shape.CELL)
	made["picture"] = Image.create_from_data(w, d, false, Image.FORMAT_RGBA8, bytes)
	made["thin"] = thin_
	made["strong"] = strong_
	made["raised"] = [_raised(thin_, shape), _raised(strong_, shape)]
	made["relief"] = shape


# Where the height `y` runs through one square, in the two triangles the ground is made of.
static func _cross(out: PackedVector2Array, p: Vector2, cell: float, a: float, b: float, c: float, d: float, y: float) -> void:
	_cut(out, p, a, p + Vector2(cell, 0), b, p + Vector2(0, cell), c, y)
	_cut(out, p + Vector2(cell, cell), d, p + Vector2(cell, 0), b, p + Vector2(0, cell), c, y)


static func _cut(out: PackedVector2Array, p: Vector2, a: float, q: Vector2, b: float, r: Vector2, c: float, y: float) -> void:
	var over := int(a >= y) + int(b >= y) + int(c >= y)
	if over == 0 or over == 3:
		return
	if (a >= y) != (b >= y):
		out.append(p.lerp(q, (y - a) / (b - a)))
	if (b >= y) != (c >= y):
		out.append(q.lerp(r, (y - b) / (c - b)))
	if (a >= y) != (c >= y):
		out.append(p.lerp(r, (y - a) / (c - a)))
