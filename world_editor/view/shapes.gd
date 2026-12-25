extends RefCounted
## Collects simple shapes and makes one mesh of them, coloured corner by corner.

var ground: Callable                     # Vector2 -> height

var _corners := PackedVector3Array()
var _normals := PackedVector3Array()
var _colours := PackedColorArray()

static var _paint: StandardMaterial3D


func mesh() -> ArrayMesh:
	var made := ArrayMesh.new()
	if _corners.is_empty():
		return made
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = _corners
	parts[Mesh.ARRAY_NORMAL] = _normals
	parts[Mesh.ARRAY_COLOR] = _colours
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	made.surface_set_material(0, paint())
	return made


func instance() -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.mesh = mesh()
	return made


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paint.roughness = 1.0
		_paint.metallic_specular = 0.1
	return _paint


# --- Single faces. `out` is a direction that the face looks in, roughly.

func face(a: Vector3, b: Vector3, c: Vector3, colour: Color, out := Vector3.UP) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-8:
		return
	normal = normal.normalized()
	if normal.dot(out) < 0.0:
		normal = -normal
		var x := b
		b = c
		c = x
	# Godot counts the corners the other way round.
	for p: Vector3 in [a, c, b]:
		_corners.append(p)
		_normals.append(normal)
		_colours.append(colour)


func four(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color, out := Vector3.UP) -> void:
	face(a, b, c, colour, out)
	face(a, c, d, colour, out)


## Four corners, one after the other round it, of ground that is round and not made of planes: each has its own colour and says
## itself which way it looks.
func soft(corners: Array, normals: Array, colours: Array) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		_corners.append(corners[i])
		_normals.append(normals[i])
		_colours.append(colours[i])


# --- Bodies

## A box around `middle`, turned by `at`. `colour` is lighter on top.
func box(at: Transform3D, size: Vector3, colour: Color, top := Color.TRANSPARENT) -> void:
	var h := size * 0.5
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD, Vector3.UP]:
		var u := Vector3.UP if way.y == 0.0 else Vector3.RIGHT
		var v := way.cross(u)
		var m := way * h
		var shade := top if way.y > 0.0 and top.a > 0.0 else colour
		four(at * (m + (u + v) * h), at * (m + (u - v) * h), at * (m - (u + v) * h), at * (m - (u - v) * h), shade, at.basis * way)


## A band along a line that follows the ground, `wide` metres across and `up` above it.
func band(line: PackedVector2Array, wide: float, up: float, colour: Color, end := -1.0) -> void:
	var points := fine(line, 5.0)
	for i in range(1, points.size()):
		var from := wide if end < 0.0 else lerpf(wide, end, float(i - 1) / (points.size() - 1))
		var to := wide if end < 0.0 else lerpf(wide, end, float(i) / (points.size() - 1))
		var a0 := _beside(points, i - 1, from * 0.5, up)
		var b0 := _beside(points, i - 1, -from * 0.5, up)
		var a1 := _beside(points, i, to * 0.5, up)
		var b1 := _beside(points, i, -to * 0.5, up)
		four(a0, b0, b1, a1, colour)


## A ridge along a line, `off` metres to its side: earth thrown up beside a trench, a wall of sandbags.
func ridge(line: PackedVector2Array, off: float, wide: float, high: float, colour: Color) -> void:
	var points := fine(line, 5.0)
	for i in range(1, points.size()):
		var a := [_beside(points, i - 1, off - wide * 0.5, 0.0), _beside(points, i - 1, off, high), _beside(points, i - 1, off + wide * 0.5, 0.0)]
		var b := [_beside(points, i, off - wide * 0.5, 0.0), _beside(points, i, off, high), _beside(points, i, off + wide * 0.5, 0.0)]
		four(a[0], a[1], b[1], b[0], colour)
		four(a[1], a[2], b[2], b[1], colour)


func disc(middle: Vector2, radius: float, up: float, colour: Color) -> void:
	for i in 16:
		var a := middle + Vector2.from_angle(TAU * i / 16.0) * radius
		var b := middle + Vector2.from_angle(TAU * (i + 1) / 16.0) * radius
		face(on(middle, up), on(a, up), on(b, up), colour)


func ring(middle: Vector2, radius: float, wide: float, high: float, colour: Color, from := 0.0, to := TAU) -> void:
	var line := PackedVector2Array()
	for i in 17:
		line.append(middle + Vector2.from_angle(lerpf(from, to, i / 16.0)) * radius)
	ridge(line, 0.0, wide, high, colour)


func area(outline: PackedVector2Array, y: float, colour: Color) -> void:
	var corners := Geometry2D.triangulate_polygon(outline)
	for i in range(0, corners.size(), 3):
		face(flat(outline[corners[i]], y), flat(outline[corners[i + 1]], y), flat(outline[corners[i + 2]], y), colour)


func edge(outline: PackedVector2Array, low: float, high: float, colour: Color) -> void:
	var middle := Vector2.ZERO
	for p in outline:
		middle += p / outline.size()
	for i in outline.size():
		var a := outline[i - 1]
		var b := outline[i]
		var out := (b - a).orthogonal()
		if out.dot((a + b) * 0.5 - middle) < 0.0:
			out = -out
		four(flat(a, low), flat(a, high), flat(b, high), flat(b, low), colour, Vector3(out.x, 0, out.y))


# --- Points

func on(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, (ground.call(p) if ground.is_valid() else 0.0) + up, p.y)


static func flat(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


func _beside(points: PackedVector2Array, i: int, off: float, up: float) -> Vector3:
	var way := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized().orthogonal()
	return on(points[i] + way * off, up)


## The same line with a point at least every `step` metres.
static func fine(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, line.size()):
		var pieces := clampi(ceili(line[i - 1].distance_to(line[i]) / step), 1, 1000)
		for k in pieces:
			out.append(line[i - 1].lerp(line[i], float(k) / pieces))
	if not line.is_empty():
		out.append(line[-1])
	return out
