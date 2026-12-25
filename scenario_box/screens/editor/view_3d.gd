extends Control
## Stands in for the map (map_view.gd) while the maker looks at the real battlefield in the walk view, so that hand.gd and the
## desk work there exactly as on the map: groups, areas and routes are chosen, placed, moved and turned with the same hand, and
## every change is the same step of undo. walk.gd gives it the camera and hands on what the mouse does. It never catches the
## mouse itself.

const UP := 30.0                 # pixels between a group's place and its sign
const RING := 40                 # points of a circle on the ground
const STEP := 12.0               # metres between two points of a line, so that it follows hills
const LEAST_ZOOM := 0.05

var look: RefCounted
var symbols: RefCounted
var map_data: RefCounted
var things: Callable             # as in map_view.gd
var names_of: Callable
var draw_arrows: Callable
var _ways := []
var draw_over: Callable
var chosen := {}                 # kept by the window

## Set by the window: what comes of an input event. Gives whether it was used.
var take: Callable

## The flat map, while it lies over the battlefield and the camera looks straight down for it. Otherwise null.
var flat: Control

var camera: Camera3D
var _ground_on_ray: Callable     # (from, way) -> Vector3 or INF
var _height: Callable            # Vector2 -> metres
var _pull: Callable              # (from, to) on the screen: moves the camera
## Pixels a metre is wide at the pointer.
var zoom := 1.0
var _signs := {}                 # id -> Rect2 of its sign
var _last := Vector2.ZERO        # the last spot on the ground under the pointer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	draw.connect(_draw_all)


## From walk.gd, when it opens.
func begin(camera_: Camera3D, ground_on_ray: Callable, height: Callable, pull: Callable) -> void:
	camera = camera_
	_ground_on_ray = ground_on_ray
	_height = height
	_pull = pull
	set_process(true)


func end() -> void:
	camera = null
	_signs = {}
	set_process(false)


## From walk.gd: the mouse did something over the battlefield. Whether it was ours.
func input(event: InputEvent) -> bool:
	if camera == null or not is_visible_in_tree() or not take.is_valid():
		return false
	var here := make_input_local(event)
	if here is InputEventMouse:
		_measure(here.position)
	return take.call(here)


## Where the camera is and what it looks at, for the small map.
func where() -> Dictionary:
	if camera == null:
		return {}
	var from := Vector2(camera.global_position.x, camera.global_position.z)
	var way := -camera.global_basis.z
	var hit: Vector3 = _ground_on_ray.call(camera.global_position, way)
	var ahead := Vector2(way.x, way.z).normalized() * 150.0
	var at := Vector2(hit.x, hit.z) if hit != Vector3.INF and Vector2(hit.x, hit.z).distance_to(from) < 400.0 else from + ahead
	return {"at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)], "from": [snappedf(from.x, 0.1), snappedf(from.y, 0.1)]}


## What the picture shows, for the flat map: the ground in its middle, and how many metres fit from top to bottom.
func shown() -> Dictionary:
	if camera == null:
		return {}
	var at: Array = where().at
	var away := camera.global_position.distance_to(Vector3(at[0], _height.call(Vector2(at[0], at[1])), at[1]))
	return {"at": Vector2(at[0], at[1]), "tall": 2.0 * away * tan(deg_to_rad(camera.fov * 0.5))}


func _process(seconds: float) -> void:
	_rested += seconds
	if camera != null and is_visible_in_tree() and (_rested > 0.2 or camera.global_transform != _seen_from):
		_rested = 0.0
		_seen_from = camera.global_transform
		queue_redraw()          # what changes otherwise calls refresh

var _rested := 0.0
var _seen_from := Transform3D()


# --- As map_view.gd ------------------------------------------------------------------------------

func to_map(at: Vector2) -> Vector2:
	if camera == null:
		return _last
	var on := get_global_transform() * at
	var hit: Vector3 = _ground_on_ray.call(camera.project_ray_origin(on), camera.project_ray_normal(on))
	if hit != Vector3.INF:
		_last = Vector2(hit.x, hit.z)
	return _last                # over the horizon there is no ground, so the last spot stays


func to_screen(p: Vector2) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	var at := Vector3(p.x, _height.call(p), p.y)
	# A point behind the camera is brought just in front of it, or lines to it would come out mirrored.
	var deep := (at - camera.global_position).dot(-camera.global_basis.z)
	if deep < 0.5:
		at += -camera.global_basis.z * (0.5 - deep)
	return get_global_transform().affine_inverse() * camera.unproject_position(at)


func on_screen(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		out.append(to_screen(p))
	return out


func area_on_screen(area: Rect2) -> Rect2:
	var corners := on_screen(PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]))
	var out := Rect2(corners[0], Vector2.ZERO)
	for p in corners:
		out = out.expand(p)
	return out


func seen(_spare := 0.0) -> Rect2:
	var out := Rect2(to_map(size * 0.5), Vector2.ZERO)
	for p in [Vector2(0, size.y), size, Vector2(0, size.y * 0.4), Vector2(size.x, size.y * 0.4)]:
		out = out.expand(to_map(p))
	return out


func pan(by: Vector2) -> void:
	var at := get_global_transform() * (size * 0.5)
	_pull.call(at, at + by)


## The wheel belongs to the camera of the walk view.
func zoom_by(_factor: float, _at: Vector2) -> void:
	pass


func refresh() -> void:
	queue_redraw()


func refresh_over() -> void:
	queue_redraw()


func write(on: Control, at: Vector2, text: String, big := 13, colour := Color("2a2622"), weight := 560) -> void:
	var font: Font = look.font(weight)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var from := (at + Vector2(-wide * 0.5, big * 0.36)).round()
	on.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color(symbols.PAPER.lightened(0.3), 0.95))
	on.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, colour)


## The group whose sign is there, or "". Signs hang above the ground, so where one is on the map doesn't help.
func sign_at(at: Vector2) -> String:
	for id in _signs:
		if _signs[id].grow(2.0).has_point(at):
			return id
	return ""


## How much higher the round mark has to be so that it isn't on a sign or a name.
func over_signs(ids: Array) -> float:
	return UP + 14.0 if ids.any(func(id: String) -> bool: return _signs.has(id)) else 0.0


## What lies in a frame on the screen as a whole, groups by their signs.
func inside(frame: Rect2) -> Array:
	var out := _signs.keys().filter(func(id: String) -> bool: return frame.has_point(_signs[id].get_center()))
	for thing in things.call():
		if thing[1] != "groups" and _is_ahead(map_data.middle_of(thing[1], thing[2])) and frame.encloses(area_on_screen(map_data.bounds_of(thing[1], thing[2]))):
			out.append(thing[0])
	return out


## One thing as it would lie there. `look_` as in symbols.draw.
func draw_thing(on: CanvasItem, layer: String, entry: Dictionary, look_ := "", by := Vector2.ZERO) -> void:
	var alpha := 0.6 if look_ == "ghost" else 1.0
	var points: PackedVector2Array = map_data.points_of(layer, entry)
	if points.is_empty():
		return
	for i in points.size():
		points[i] += by
	if layer == "groups":
		var at := to_screen(points[0])
		# Beside the camera a spot comes out millions of pixels away, where nothing can be drawn any more.
		if not _is_ahead(points[0]) or not Rect2(Vector2.ZERO, size).grow(300.0).has_point(at):
			return
		symbols.group(on, entry, at - Vector2(0, UP), 0.5, alpha)
		on.draw_line(at - Vector2(0, UP - 11.0), at, Color(symbols.INK, 0.6 * alpha), 1.4, true)
		if map_data._is_number(entry.get("facing")):
			_facing(on, points[0], entry.facing, Color(symbols.side_colour(entry.get("side")), alpha))
		return
	var colour := Color(LAND.get(layer, PLACE) if look_ != "chosen" else symbols.CHOSEN, 0.9 * alpha)
	var wide: float = map_data.width_of(layer, entry)
	if layer == "country.starts":
		wide = 24.0
	var step := STEP
	if layer.begins_with("country."):
		# A map has a lot of land, so nothing is worked out that can't be seen anyway.
		var from := Vector2(camera.global_position.x, camera.global_position.z)
		var area: Rect2 = map_data.bounds_of(layer, entry)
		var away := Vector2(from.distance_to(from.clamp(area.position + by, area.end + by)), camera.global_position.y).length()
		if _is_outside(Rect2(area.position + by, area.size)):
			return
		step = clampf(away * 0.15, STEP, 60.0)
		if points.size() > 1 and wide * size.y < away * 6.0 and map_data.shape_of(layer, entry) == "line":
			_line(on, points, colour, false, step)
			return
	if points.size() > 2 and map_data.shape_of(layer, entry) in ["area", "box"]:
		points.append(points[0])
		_line(on, points, colour, false, step)
	elif points.size() > 1 and layer != "places":
		# Both edges, so that one sees how much ground it takes.
		for side in [-0.5, 0.5]:
			_line(on, _beside(points, wide * side), colour, false, step)
	elif points.size() == 1:
		var r := maxf(wide * 0.5, 0.5)
		var round_ := PackedVector2Array()
		for i in RING + 1:
			round_.append(points[0] + Vector2.from_angle(TAU * i / RING) * r)
		_line(on, round_, colour, false)
	else:
		_line(on, points, colour, layer == "places")

const PLACE := Color(0.96, 0.97, 1.0)
const LAND := {"country.towns": Color("f0dcc0"), "country.roads": Color("e8d7a8"), "country.rivers": Color("8fc4ea"),
	"country.woods": Color("a8d08a"), "country.plateaus": Color("d9b08c")}


# True if all of it lies on one side of the picture, or behind the camera.
func _is_outside(area: Rect2) -> bool:
	var out := [true, true, true, true, true]
	for p in [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]:
		var at: Vector3 = camera.global_transform.affine_inverse() * Vector3(p.x, _height.call(p), p.y)
		var high := tan(deg_to_rad(camera.fov * 0.5)) * -at.z * 1.1
		var broad := high * camera.get_viewport().get_visible_rect().size.aspect()
		for i in 5:
			out[i] = out[i] and [at.z > 0.0, at.x < -broad, at.x > broad, at.y < -high, at.y > high][i]
	return out.has(true)


# The line moved to one side, for the edge of a road or river.
static func _beside(points: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size():
		var way := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		out.append(points[i] + way.orthogonal() * by)
	return out


# --- Drawing -------------------------------------------------------------------------------------

func _measure(at: Vector2) -> void:
	var p := to_map(at)
	zoom = maxf(to_screen(p).distance_to(to_screen(p + _aside())), LEAST_ZOOM)


# One metre to the right of the picture.
func _aside() -> Vector2:
	return Vector2(camera.global_basis.x.x, camera.global_basis.x.z).normalized()


func _is_ahead(p: Vector2) -> bool:
	return not camera.is_position_behind(Vector3(p.x, _height.call(p), p.y))


func _draw_all() -> void:
	_signs = {}
	if camera == null or not things.is_valid():
		return
	_ways = []
	if draw_arrows.is_valid():
		draw_arrows.call(self)
	var groups := []
	var names := _ways               # [what goes first, how far, its middle, the words], and for arrows [..., size, colour]
	for thing in things.call():
		if thing[1] != "groups":
			if map_data.points_of(thing[1], thing[2]).size() < 2 and not _is_ahead(map_data.middle_of(thing[1], thing[2])):
				continue
			draw_thing(self, thing[1], thing[2], "chosen" if chosen.has(thing[0]) else "")
			var middle: Vector2 = map_data.middle_of(thing[1], thing[2])
			if _is_ahead(middle) and names_of.call(thing[0]) != "":
				names.append([2, _far_to(middle), to_screen(middle), names_of.call(thing[0])])
		elif _is_ahead(map_data.point(thing[2].at)):
			groups.append(thing)
	# From far to near, so that the nearest sign is on top and is found first.
	groups.sort_custom(func(a: Array, b: Array) -> bool: return _far(a) > _far(b))
	var signs := {}
	for thing in groups:
		draw_thing(self, "groups", thing[2])
		var box: Rect2 = symbols.group_box(thing[2], 0.5)
		box.position += to_screen(map_data.point(thing[2].at)) - Vector2(0, UP)
		signs[thing[0]] = box
		if chosen.has(thing[0]):
			draw_rect(box.grow(3.5), symbols.CHOSEN, false, 3.0)
		if chosen.has(thing[0]) or _far(thing) < 250.0:
			names.append([0 if chosen.has(thing[0]) else 1, _far(thing), Vector2(box.get_center().x, box.position.y - 10.0), names_of.call(thing[0])])
	_write_names(names)
	var ids := signs.keys()
	ids.reverse()
	for id in ids:
		_signs[id] = signs[id]
	if draw_over.is_valid():
		draw_over.call(self)


# Seen flat, much lies in one line. A name that would run into another stays away, and comes when its thing is chosen or when
# the camera is somewhere else.
func _write_names(names: Array) -> void:
	names.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or a[0] == b[0] and a[1] < b[1])
	var font: Font = look.font(560)
	var taken: Array[Rect2] = []
	for x in names:
		var room := Vector2(font.get_string_size(x[3], HORIZONTAL_ALIGNMENT_LEFT, -1, x[4] if x.size() > 4 else 13).x + 4.0, 15.0)
		var box := Rect2(x[2] - room * 0.5, room)
		if not get_rect().grow(200.0).has_point(x[2]) or (x[0] > 0 and taken.any(func(t: Rect2) -> bool: return t.intersects(box))):
			continue
		taken.append(box)
		if x.size() > 4:
			write(self, x[2], x[3], x[4], x[5])
		else:
			write(self, x[2], x[3])


## What an arrow says, as in map_view.gd. Names go first.
func say_along(_on: Control, line: PackedVector2Array, text: String, colour: Color, strong: bool) -> void:
	_ways.append([1 if strong else 3, 0.0, line[0].lerp(line[1], 0.5), text, 12, colour])


func _far(thing: Array) -> float:
	return _far_to(map_data.point(thing[2].at))


func _far_to(p: Vector2) -> float:
	return camera.global_position.distance_to(Vector3(p.x, 0.0, p.y))


# A line along the ground. What lies behind the camera is left out.
func _line(on: CanvasItem, points: PackedVector2Array, colour: Color, head: bool, step := STEP) -> void:
	var out := PackedVector2Array()
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var from_window := get_global_transform().affine_inverse()
	for i in points.size() - 1:
		var steps := clampi(ceili(points[i].distance_to(points[i + 1]) / step), 1, 60)
		for k in steps + (1 if i == points.size() - 2 else 0):
			var p := points[i].lerp(points[i + 1], float(k) / steps)
			var at := Vector3(p.x, _height.call(p), p.y)
			if (at - eye).dot(ahead) > 0.5:
				out.append(from_window * camera.unproject_position(at))
			else:
				_stroke(on, out, colour)
				out = PackedVector2Array()
	_stroke(on, out, colour)
	if head and out.size() > 1:
		symbols.head(on, out[-1], (out[-1] - out[-2]).normalized(), colour, 11.0)


func _stroke(on: CanvasItem, line: PackedVector2Array, colour: Color) -> void:
	if line.size() > 1:
		on.draw_polyline(line, Color(symbols.INK, colour.a * 0.5), 4.0, true)
		on.draw_polyline(line, colour, 2.0, true)


func _facing(on: CanvasItem, p: Vector2, facing: float, colour: Color) -> void:
	var from := to_screen(p)
	var way: Vector2 = map_data.direction(facing)
	var to := to_screen(p + way * 10.0)
	if from.distance_to(to) > 4.0:
		on.draw_line(from, to, colour, 2.5, true)
		symbols.head(on, to, (to - from).normalized(), colour, 9.0)
