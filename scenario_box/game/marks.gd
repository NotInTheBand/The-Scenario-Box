extends MeshInstance3D
## Draws lines, points and rings into the map, for Gods Eye View. Lines are flat bands that face the
## camera and stay equally thick, however far away they are. Knows nothing of the game.

const LIFT := 0.12               # metres above the ground
const LONG := 8.0                # a longer piece of a line is bent over hills in steps of this

var camera: Camera3D
var ground: Callable             # Vector2 -> height

var _mesh := ArrayMesh.new()
var _kept := MeshInstance3D.new()       # what `keep` drew, which stays until it is drawn anew
var _lines := {}                        # the points of a line on the ground, bent over its hills
var _lines_since := 0
var _corners := PackedVector3Array()
var _colours := PackedColorArray()
var _frame := -1
var _from := Vector3.ZERO        # where the camera is, where it looks, and how large a pixel is a metre away
var _ahead := Vector3.FORWARD
var _share := 0.002
var _rings := MultiMeshInstance3D.new()


func _init() -> void:
	name = "ScenarioMarks"
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	extra_cull_margin = 16384.0
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.no_depth_test = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.disable_fog = true
	paint.render_priority = 100
	material_override = paint
	_rings.multimesh = MultiMesh.new()
	_rings.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_rings.multimesh.use_colors = true
	_rings.multimesh.mesh = _one_ring()
	_rings.material_override = paint
	_rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rings.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rings.extra_cull_margin = 16384.0
	add_child(_rings)
	_kept.mesh = ArrayMesh.new()
	_kept.material_override = paint
	_kept.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kept.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_kept.extra_cull_margin = 16384.0
	add_child(_kept)


func wipe() -> void:
	_look_at_camera()
	_corners.clear()
	_colours.clear()
	_rings.multimesh.visible_instance_count = 0


func show_all() -> void:
	_fill(_mesh)


## Whatever `draw` draws stays through `wipe`, until the next call. For what only changes with the camera or a few times a second.
func keep(draw: Callable) -> void:
	var corners := _corners
	var colours := _colours
	_corners = PackedVector3Array()
	_colours = PackedColorArray()
	draw.call()
	_fill(_kept.mesh)
	_corners = corners
	_colours = colours


func _fill(into: ArrayMesh) -> void:
	into.clear_surfaces()
	if _corners.is_empty():
		return
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = _corners
	parts[Mesh.ARRAY_COLOR] = _colours
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)


func on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, (ground.call(p) if ground.is_valid() else 0.0) + LIFT, p.y)


# --- Many small ones --------------------------------------------------------------------------

## A ring under each man and vehicle: [[Vector3, radius, colour], ...]. The graphics card draws them, so hundreds cost little.
## From far away they stay large enough to be seen.
func rings(list: Array) -> void:
	var many := _rings.multimesh
	if many.instance_count < list.size():
		many.instance_count = maxi(64, nearest_po2(list.size()))
	for i in list.size():
		var r := maxf(list[i][1], pixel(list[i][0]) * 5.0)
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), list[i][0] + Vector3.UP * LIFT))
		many.set_instance_color(i, list[i][2])
	many.visible_instance_count = list.size()


static func _one_ring() -> ArrayMesh:
	var corners := PackedVector3Array()
	var white := PackedColorArray()
	for i in 24:
		var a := Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0))
		var b := Vector3(cos(TAU * (i + 1) / 24.0), 0.0, sin(TAU * (i + 1) / 24.0))
		for p in [a, b, b * 0.8, a, b * 0.8, a * 0.8]:
			corners.append(p)
			white.append(Color.WHITE)
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = corners
	parts[Mesh.ARRAY_COLOR] = white
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	return made


# --- Shapes ------------------------------------------------------------------------------------

func line(points: PackedVector2Array, colour: Color, thick := 2.5, closed := false) -> void:
	var on := _bent(points, closed)
	for i in range(1, on.size()):
		_band(on[i - 1], on[i], colour, thick)


# Asking for the height of the ground is what costs, and the same lines are drawn again and again while the camera moves. The
# ground can change, so they are asked for anew every second.
func _bent(points: PackedVector2Array, closed: bool) -> PackedVector3Array:
	var now := Time.get_ticks_msec()
	if now - _lines_since > 1000 or _lines.size() > 300:
		_lines_since = now
		_lines = {}
	var key := [points, closed]
	if _lines.has(key):
		return _lines[key]
	var out := PackedVector3Array()
	for i in range(0 if closed else 1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var steps := maxi(1, ceili(a.distance_to(b) / LONG))
		if out.is_empty():
			out.append(on_ground(a))
		for k in steps:
			out.append(on_ground(a.lerp(b, float(k + 1) / steps)))
	_lines[key] = out
	return out


func ring(middle: Vector2, radius: float, colour: Color, thick := 2.5) -> void:
	var points := PackedVector2Array()
	var many := clampi(int(radius / maxf(pixel(on_ground(middle)), 0.001) * 0.5), 12, 40)
	for i in many:
		points.append(middle + Vector2.from_angle(TAU * i / many) * radius)
	line(points, colour, thick, true)


## A line with a head at its end.
func arrow(points: PackedVector2Array, colour: Color, thick := 2.5) -> void:
	if points.size() < 2 or points[-1].distance_to(points[-2]) < 0.1:
		return
	line(points, colour, thick)
	var way := (points[-1] - points[-2]).normalized()
	var long := maxf(1.6, pixel(on_ground(points[-1])) * 12.0)
	line([points[-1] - way.rotated(0.5) * long, points[-1], points[-1] - way.rotated(-0.5) * long], colour, thick)


## A square knob, `size` pixels wide.
func knob(p: Vector2, size: float, colour: Color) -> void:
	var at := on_ground(p)
	if camera.is_position_behind(at):
		return
	for x in [[size + 4.0, Color(0, 0, 0, 0.75)], [size, colour]]:
		var half: float = pixel(at) * x[0] * 0.5
		var right := camera.global_basis.x * half
		var up := camera.global_basis.y * half
		_quad(at - right - up, at + right - up, at + right + up, at - right + up, x[1])


func _band(a: Vector3, b: Vector3, colour: Color, thick: float) -> void:
	var side := (b - a).cross(_from - (a + b) * 0.5).normalized()
	var wa := side * pixel(a) * thick * 0.5
	var wb := side * pixel(b) * thick * 0.5
	_quad(a - wa, b - wb, b + wb, a + wa, colour)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color) -> void:
	_corners.append_array(PackedVector3Array([a, b, c, a, c, d]))
	_colours.append_array(PackedColorArray([colour, colour, colour, colour, colour, colour]))


## How many metres one pixel is, that far away.
func pixel(at: Vector3) -> float:
	if _frame != Engine.get_process_frames():
		_look_at_camera()
	return maxf((at - _from).dot(_ahead), camera.near) * _share


# The same for all marks of one frame, and there can be thousands.
func _look_at_camera() -> void:
	_frame = Engine.get_process_frames()
	_from = camera.global_position
	_ahead = -camera.global_basis.z
	_share = 2.0 * tan(deg_to_rad(camera.fov * 0.5)) / maxf(camera.get_viewport().get_visible_rect().size.y, 1.0)
