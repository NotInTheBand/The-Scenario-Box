extends Control
## Stands in for the map (map_view.gd) while the maker looks at the real battlefield in the walk view, so that hand.gd and the
## desk work there exactly as on the map: everything is chosen, placed, moved and turned with the same hand, and every change is
## the same step of undo. walk.gd gives it the camera and the ground, and hands on what the mouse does. It never catches the
## mouse itself. Trenches, buildings and craters are really there, so only what is chosen, under the pointer or in trouble gets
## a line around it.

const UP := 30.0                 # pixels between a group's place and its sign
const RING := 40                 # points of a circle on the ground
const STEP := 12.0               # metres between two points of a line, so that it follows hills
const LEAST_ZOOM := 0.05
const LOOKS := 0.1               # seconds between two looks at what is under the pointer
const BAD := Color("ff6a5c")

var look: RefCounted
var symbols: RefCounted
var map_data: RefCounted
var things: Callable             # as in map_view.gd
var names_of: Callable
var draw_arrows: Callable
var _ways := []
var draw_over: Callable
var marks := true                # signs, names, arrows and outlines. Without them only of what is chosen or under the pointer
var in_hand := []                # groups at the pointer that nobody has put down yet, for troops.gd
var chosen := {}                 # kept by the window

## Set by the window: what comes of an input event. Gives whether it was used.
var take: Callable
## Set by the window: id -> {"state", "why"} of what was built, {} while it isn't. As `built` in docs/walk-view.md.
var built_as: Callable
var houses: Callable             # the houses of the map itself, as in a survey
var working_on: Callable         # the layer in the hand's reach. Of other land only names are written, because the ground shows it
var land_of: Callable            # a layer of the land -> its things, also while it is hidden
var _towns := []
var over_of: Callable            # a spot on the control -> the id there, or "" also while something is in hand
var over := ""
## The drawn land, as in `things`, whatever is in hand. Null while the ground shows it anyway.
var land: Variant = null
var plan_script: GDScript
var _plan: Node3D                # plan.gd

## hills.gd, whose height lines lie on the slopes while `with_lines` is set.
var hills: RefCounted
var with_lines := false:
	set(on):
		if on != with_lines:
			with_lines = on
			show_lines()
var _lines: MeshInstance3D

## The flat map, while it lies over the battlefield and the camera looks straight down for it. Otherwise null.
var flat: Control

## The flat map lies beside this view, so the camera has only a part of the window.
var beside := false
var has_arrows := true           # the arrow keys move this camera, and not something on the map beside it

var camera: Camera3D             # game/eye.gd
var _land                        # game/land.gd, or what stands in for it
var _pull: Callable              # (from, to) on the screen: moves the camera
## Pixels a metre is wide at the pointer.
var zoom := 1.0
var _over := Control.new()
var _signs := {}                 # id -> Rect2 of its sign
var _last := Vector2.ZERO        # the last spot on the ground under the pointer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	draw.connect(_draw_all)
	# What follows the mouse is drawn apart, so that the whole map isn't drawn anew for every bit it moves.
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)


## From walk.gd, when it opens.
func begin(camera_: Camera3D, land, pull: Callable) -> void:
	camera = camera_
	_land = land
	_pull = pull
	set_process(true)
	show_lines()


## The height lines as they are now. A slope is hard to see from above, and on snow it can't be seen at all.
func show_lines() -> void:
	if camera == null or hills == null:
		return
	if not is_instance_valid(_lines):
		_lines = MeshInstance3D.new()
		_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		camera.get_parent().add_child(_lines)
	_lines.mesh = hills.lines() if with_lines else null


func end() -> void:
	in_hand = []
	camera = null
	_land = null
	land = null
	if is_instance_valid(_plan):
		_plan.queue_free()
	_plan = null
	if is_instance_valid(_lines):
		_lines.queue_free()
	_lines = null
	_signs = {}
	_held = INF
	over = ""
	set_process(false)


## From walk.gd: the mouse did something over the battlefield. Whether it was ours.
func input(event: InputEvent) -> bool:
	if camera == null or not is_visible_in_tree() or not take.is_valid():
		return false
	var here := make_input_local(event)
	if here is InputEventMouse:
		_pointer = here.position
		_measure(here.position)
	return take.call(here)


## The ground shows this land now. What is drawn from here on is shown as a plan over it (`land_changed`).
func land_built(land_: Callable) -> void:
	land = land_
	if camera == null or plan_script == null:
		return
	_plan = plan_script.new()
	_plan.map_data = map_data
	_plan.ground = _land.ground_at
	camera.get_parent().add_child(_plan)
	var things: Array = land.call()
	if _land.get("surface") != null:
		_land.surface.begin(things)
	_plan.built(things)


func land_changed() -> void:
	if is_instance_valid(_plan):
		var things: Array = land.call()
		_plan.show_land(things, _land.surface.show(things) if _land.get("surface") != null else [])


## Whether the ground itself shows everything that is drawn, so that no see-through shape is left.
func ground_shows_all() -> bool:
	return is_instance_valid(_plan) and _plan.is_empty()


## What the ground doesn't show yet, by id, with true for what was taken away.
func land_waits() -> Dictionary:
	return _plan.waiting() if is_instance_valid(_plan) else {}


## Where the middle of this view lies across the window: -1 at its left edge, 0 in the middle, 1 at the right.
func middle() -> float:
	return (get_global_transform_with_canvas() * (size * 0.5)).x / get_viewport_rect().size.x * 2.0 - 1.0 if beside else 0.0


## Where the camera is and what it looks at, for the small map.
func where() -> Dictionary:
	if camera == null:
		return {}
	var from := Vector2(camera.global_position.x, camera.global_position.z)
	var way := -camera.global_basis.z
	var hit: Vector3 = _land.ground_on_ray(camera.global_position, way)
	var ahead := Vector2(way.x, way.z).normalized() * 150.0
	var at := Vector2(hit.x, hit.z) if hit != Vector3.INF and Vector2(hit.x, hit.z).distance_to(from) < 400.0 else from + ahead
	return {"at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)], "from": [snappedf(from.x, 0.1), snappedf(from.y, 0.1)]}


## What the picture shows, for the flat map: the ground in its middle, and how many metres fit from top to bottom.
func shown() -> Dictionary:
	if camera == null:
		return {}
	var at: Array = where().at
	var away := camera.global_position.distance_to(Vector3(at[0], _land.ground_at(Vector2(at[0], at[1])), at[1]))
	return {"at": Vector2(at[0], at[1]), "tall": 2.0 * away * tan(deg_to_rad(camera.fov * 0.5))}


func _process(seconds: float) -> void:
	_rested += seconds
	_looks -= seconds
	if _looks <= 0.0 and camera != null and is_visible_in_tree() and over_of.is_valid():
		_looks = LOOKS
		var now: String = over_of.call(_pointer)
		if now != over:
			over = now
			refresh()
	if camera != null and is_visible_in_tree() and (_rested > 0.2 or camera.global_transform != _seen_from):
		_rested = 0.0
		_seen_from = camera.global_transform
		refresh()               # what changes otherwise calls it, too

var _looks := 0.0
var _pointer := Vector2.ZERO
var _rested := 0.0
var _seen_from := Transform3D()


# --- As map_view.gd ------------------------------------------------------------------------------

func to_map(at: Vector2) -> Vector2:
	if camera == null:
		return _last
	var on := get_global_transform_with_canvas() * at
	var hit := _on_held(camera.project_ray_origin(on), camera.ray(on))
	if hit != Vector3.INF:
		_last = Vector2(hit.x, hit.z)
	return _last                # over the horizon there is no ground, so the last spot stays


# While something is held, the pointer moves over the level at which it was taken. Whoever pulls a house by its roof has it under the
# pointer all the way, and not where the ground behind it is.
func _on_held(from: Vector3, way: Vector3) -> Vector3:
	if is_inf(_held):
		return _land.ground_on_ray(from, way)
	var far := (_held - from.y) / way.y if absf(way.y) > 0.001 else INF
	return from + way * far if far > 0.0 and far < 3000.0 else Vector3.INF

var _held := INF                 # metres


## The hand takes hold of something at this spot, until `let_go`.
func grab(id: String, at: Vector2) -> void:
	_held = INF
	if camera == null:
		return
	var on := get_global_transform_with_canvas() * at
	var from := camera.project_ray_origin(on)
	var way: Vector3 = camera.ray(on)
	var hit: Vector3 = _land.ground_on_ray(from, way)
	var high := INF
	for thing in things.call():
		if thing[0] != id:
			continue
		if thing[1] == "buildings":
			hit = _on_box(_box_of(thing[2]), from, way)
			high = hit.y
		elif thing[1] == "groups" and _signs.has(id):
			# How high the ray passes the place under the sign.
			var there: Vector2 = map_data.point(thing[2].at)
			var flat := Vector2(way.x, way.z)
			if flat.length() > 0.01:
				high = from.y + way.y * (there - Vector2(from.x, from.z)).dot(flat) / flat.length_squared()
	if is_inf(high):
		return
	# Close to the height of the eyes, a small movement would lead over the whole map.
	_held = minf(high, maxf(camera.global_position.y - 2.0, 0.0))


func let_go() -> void:
	_held = INF


func to_screen(p: Vector2) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	return _at_screen(Vector3(p.x, _land.ground_at(p), p.y))


func _at_screen(at: Vector3) -> Vector2:
	# A point behind the camera is brought just in front of it, or lines to it would come out mirrored.
	var deep := (at - camera.global_position).dot(-camera.global_basis.z)
	if deep < 0.5:
		at += -camera.global_basis.z * (0.5 - deep)
	return get_global_transform_with_canvas().affine_inverse() * camera.unproject_position(at)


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


## The way on the map that an arrow key means for somebody who looks through this camera: north, east, south or west.
func way_of(arrow: Vector2) -> Vector2:
	if camera == null or not is_instance_valid(camera):
		return arrow
	var ahead: Vector3 = -camera.global_basis.z
	# Straight down, the top of the picture is ahead.
	if absf(ahead.y) > 0.99:
		ahead = camera.global_basis.y
	var turned := roundi(Vector2(ahead.x, ahead.z).angle_to(Vector2.UP) / (PI * 0.5))
	return arrow.rotated(-turned * PI * 0.5).round()


func pan(by: Vector2) -> void:
	var at := get_global_transform_with_canvas() * (size * 0.5)
	_pull.call(at, at + by)


## The wheel belongs to the camera of the walk view.
func zoom_by(_factor: float, _at: Vector2) -> void:
	pass


func refresh() -> void:
	queue_redraw()
	_over.queue_redraw()


func refresh_over() -> void:
	_over.queue_redraw()


func write(on: Control, at: Vector2, text: String, big := 13, colour := Color("2a2622"), weight := 560) -> void:
	var font: Font = look.font(weight)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var from := (at + Vector2(-wide * 0.5, big * 0.36)).round()
	on.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color(symbols.PAPER.lightened(0.3), 0.95))
	on.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, colour)


## What stands up there: a group's sign or a building, or "". Where that is on the map doesn't help.
func sign_at(at: Vector2) -> String:
	for id in _signs:
		if _signs[id].grow(2.0).has_point(at):
			return id
	var on := get_global_transform_with_canvas() * at
	var from := camera.project_ray_origin(on)
	var way: Vector3 = camera.ray(on)
	var found := ""
	var best := _far_ground(from, way)
	for thing in things.call():
		if thing[1] == "buildings":
			var hit := _on_box(_box_of(thing[2]), from, way)
			if from.distance_to(hit) < best:
				best = from.distance_to(hit)
				found = thing[0]
	return found


## The house of the map itself that is seen there, as in a survey, or {}.
func house_at(at: Vector2) -> Dictionary:
	if camera == null or not houses.is_valid():
		return {}
	var on := get_global_transform_with_canvas() * at
	var from := camera.project_ray_origin(on)
	var way: Vector3 = camera.ray(on)
	var found := {}
	var best := _far_ground(from, way) + 2.0
	for house in houses.call():
		if not house is Dictionary:
			continue
		var hit := _on_box(_box_of(house), from, way)
		if from.distance_to(hit) < best:
			best = from.distance_to(hit)
			found = house
	return found


func _far_ground(from: Vector3, way: Vector3) -> float:
	var hit: Vector3 = _land.ground_on_ray(from, way)
	return from.distance_to(hit) if hit != Vector3.INF else 10000.0


# Where a building stands, up to its roof.
func _box_of(entry: Dictionary, high := NAN) -> AABB:
	var r: Rect2 = map_data.footprint(entry)
	if not r.has_area():
		return AABB()
	return AABB(Vector3(r.position.x, _land.ground_at(r.get_center()), r.position.y), Vector3(r.size.x, _land.height_of(entry) if is_nan(high) else high, r.size.y))


## Where the roof of a building is pulled up or down, or INF if it isn't in the picture.
func roof_of(entry: Dictionary) -> Vector2:
	var box := _box_of(entry)
	var at := Vector3(box.get_center().x, box.end.y + 0.5, box.get_center().z)
	return _at_screen(at) if camera != null and box.has_volume() and not camera.is_position_behind(at) else Vector2.INF


## How many pixels one floor more is, there.
func floor_on_screen(entry: Dictionary) -> float:
	var box := _box_of(entry)
	var at := Vector3(box.get_center().x, box.end.y, box.get_center().z)
	return maxf(_at_screen(at).y - _at_screen(at + Vector3.UP * _land.FLOOR).y, 6.0)


static func _on_box(box: AABB, from: Vector3, way: Vector3) -> Vector3:
	var hit: Variant = box.intersects_ray(from, way) if box.has_volume() else null
	return hit if hit != null else Vector3.INF


## How much higher the round mark has to be so that it isn't on a sign, a name or a wall.
func over_signs(ids: Array) -> float:
	var asked := {}
	for id in ids:
		asked[id] = true
	var more := UP + 14.0 if ids.any(func(id: String) -> bool: return _signs.has(id)) else 0.0
	for thing in things.call() if camera != null else []:
		if thing[1] == "buildings" and asked.has(thing[0]) and _is_ahead(map_data.middle_of(thing[1], thing[2])):
			var box := _box_of(thing[2])
			more = maxf(more, to_screen(Vector2(box.get_center().x, box.get_center().z)).y - _at_screen(box.get_center() + Vector3.UP * box.size.y * 0.5).y)
	return more


## Whether the ground that stands there takes this. "" without a land, too.
func ground_says(layer: String, entry: Dictionary) -> String:
	return _land.fits(layer, entry) if _land != null and layer in _land.LAYERS else ""


## Why this wouldn't fit where it is now, or "". Only the game knows, and it isn't asked more often than ten times a second.
func why_not(layer: String, entry: Dictionary) -> String:
	if layer.contains(".") or not layer in _land.LAYERS:
		return ""
	var now := Time.get_ticks_msec()
	if now - _asked > 100 or _asked_layer != layer:
		_asked = now
		_asked_layer = layer
		_answer = _land.fits(layer, entry)
	return _answer

var _asked := 0
var _asked_layer := ""
var _answer := ""


## What lies in a frame on the screen as a whole, groups by their signs.
func inside(frame: Rect2) -> Array:
	var out := _signs.keys().filter(func(id: String) -> bool: return frame.has_point(_signs[id].get_center()))
	for thing in things.call():
		if thing[1] != "groups" and _is_ahead(map_data.middle_of(thing[1], thing[2])) and frame.encloses(area_on_screen(map_data.bounds_of(thing[1], thing[2]))):
			out.append(thing[0])
	return out


## One thing as it would lie there. `look_` as in symbols.draw, and "bad" if it doesn't fit there, "over" under the pointer.
func draw_thing(on: CanvasItem, layer: String, entry: Dictionary, look_ := "", by := Vector2.ZERO) -> void:
	var alpha := 0.9 if look_ == "ghost" else 0.25 if look_ == "hint" else 0.8 if look_ == "over" else 1.0
	var points: PackedVector2Array = map_data.points_of(layer, entry)
	if points.is_empty():
		return
	for i in points.size():
		points[i] += by
	if layer == "groups":
		if look_ == "ghost":
			var held := entry.duplicate()
			held["at"] = [points[0].x, points[0].y]
			in_hand.append(held)
		var at := to_screen(points[0])
		# Beside the camera a spot comes out millions of pixels away, where nothing can be drawn any more.
		if not _is_ahead(points[0]) or not Rect2(Vector2.ZERO, size).grow(300.0).has_point(at):
			return
		symbols.group(on, entry, at - Vector2(0, UP), 0.5, alpha)
		on.draw_line(at - Vector2(0, UP - 11.0), at, Color(symbols.INK, 0.6 * alpha), 1.4, true)
		if map_data._is_number(entry.get("facing")):
			_facing(on, points[0], entry.facing, Color(symbols.side_colour(entry.get("side")), alpha))
		return
	var colour := Color(BAD if look_ == "bad" else symbols.CHOSEN if look_ == "chosen" else LAND.get(layer, PLACE), 0.9 * alpha)
	if layer in ["buildings", "changes"]:
		var ruined := layer == "changes"
		var box := _box_of(symbols.stood(entry) if ruined else entry, 2.5 if ruined else NAN)
		box.position += Vector3(by.x, 0.0, by.y)
		if look_ in ["ghost", "bad"] and not ruined:
			_draw_body(on, box, str(entry.get("kind")) != "block", colour)
			for part in map_data.yard_of(entry):
				var there: PackedVector2Array = map_data.points_of("props", part)
				for i in there.size():
					there[i] += by
				_draw_upright(on, part, there, map_data.width_of("props", part), Color(colour, colour.a * 0.7))
		else:
			_draw_box(on, box, colour)
		if not ruined:
			_facing(on, map_data.middle_of(layer, entry) + by, map_data.facing_of(entry), colour, map_data.size_of(entry).y * 0.5 + 5.0)
		return
	if look_ in ["ghost", "bad"] and (layer == "props" and str(entry.get("kind")) != "clearing" or layer == "works" and str(entry.get("kind")) == "wall"):
		_draw_upright(on, entry, points, map_data.width_of(layer, entry), colour)
		if layer == "props":
			return
	if layer == "works" and map_data.fields_of(layer, entry).has("facing") and _is_ahead(map_data.middle_of(layer, entry) + by):
		_facing(on, map_data.middle_of(layer, entry) + by, map_data.facing_of(entry), colour, maxf(map_data.width_of(layer, entry) * 0.5 + 4.0, 5.0))
	var wide: float = map_data.width_of(layer, entry)
	if layer == "country.starts":
		wide = 24.0
	if layer in map_data.BRUSHED:
		# Lines further up show how it rises, because plain ground looks the same at every height.
		for share in [1.0, 0.75, 0.5, 0.25] if look_ in ["chosen", "ghost"] and layer == "country.hills" else [1.0]:
			for edge in symbols.hill_edges(layer, entry, share):
				_line(on, edge, Color(colour, colour.a * (1.0 if share == 1.0 else 0.5)), false)
		if points.size() > 1:
			_line(on, points, Color(colour, colour.a * 0.6), false)
		return
	if layer == "country.fords":
		var ford: Dictionary = symbols.ford_of(entry)
		if not ford.is_empty():
			for edge in symbols.ford_edges(ford):
				_line(on, edge, colour, false)
			_line(on, map_data.fords.way(ford, 8.0), Color(colour, colour.a * 0.6), false)
			return
	var step := STEP
	# Nothing is worked out that can't be seen anyway.
	var from := Vector2(camera.global_position.x, camera.global_position.z)
	var area: Rect2 = map_data.bounds_of(layer, entry)
	var away := Vector2(from.distance_to(from.clamp(area.position + by, area.end + by)), camera.global_position.y).length()
	if _is_outside(Rect2(area.position + by, area.size).grow(wide * 0.5)):
		return
	step = clampf(away * 0.05, STEP, 60.0)
	if layer.begins_with("country."):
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
	"country.woods": Color("a8d08a"), "country.plateaus": Color("d9b08c"), "country.hills": Color("e6c79c"), "country.lakes": Color("8fc4ea"), "country.fields": Color("dccf8e"), "country.fords": Color("cfe6ee")}


# True if all of it lies on one side of the picture, or behind the camera.
func _is_outside(area: Rect2) -> bool:
	var out := [true, true, true, true, true]
	for p in [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]:
		var at: Vector3 = camera.global_transform.affine_inverse() * Vector3(p.x, _land.ground_at(p), p.y)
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


## Whether a spot on the ground can be in the picture at all.
func is_ahead(p: Vector2) -> bool:
	return camera != null and _is_ahead(p)


func _is_ahead(p: Vector2) -> bool:
	return not camera.is_position_behind(Vector3(p.x, _land.ground_at(p), p.y))


func _draw_all() -> void:
	_signs = {}
	if camera == null or not things.is_valid():
		return
	_ways = []
	if draw_arrows.is_valid() and marks:
		draw_arrows.call(self)
	var groups := []
	_towns = land_of.call("country.towns") if marks and land_of.is_valid() and working_on.is_valid() and working_on.call() == "country.roads" else []
	var names := _ways               # [what goes first, how far, its middle, the words], and for arrows [..., size, colour]
	for thing in things.call():
		if thing[1] != "groups":
			if map_data.points_of(thing[1], thing[2]).size() < 2 and not _is_ahead(map_data.middle_of(thing[1], thing[2])):
				continue
			var middle: Vector2 = map_data.middle_of(thing[1], thing[2])
			var state := {}
			if thing[1] in _land.LAYERS:
				state = built_as.call(thing[0]) if built_as.is_valid() else {}
				var lost: bool = state.get("state") in ["refused", "later"]
				if not (lost or state.is_empty() or thing[0] == over or chosen.has(thing[0])):
					continue
				draw_thing(self, thing[1], thing[2], "bad" if lost and not chosen.has(thing[0]) else "chosen" if chosen.has(thing[0]) else "over")
				if _is_ahead(middle) and str(state.get("why", "")) != "" and (thing[0] == over or chosen.has(thing[0])):
					names.append([0, _far_to(middle), to_screen(middle) + Vector2(0, 16), look.again(state.why), 13, BAD.darkened(0.45)])
			elif marks and thing[1].begins_with("country.") and working_on.is_valid() and working_on.call() != thing[1] and thing[0] != over and not chosen.has(thing[0]):
				pass
			elif marks and thing[1] == "country.roads" and thing[0] != over and not chosen.has(thing[0]):
				_draw_road(thing[2])
			elif marks or thing[0] == over or chosen.has(thing[0]):
				draw_thing(self, thing[1], thing[2], "chosen" if chosen.has(thing[0]) else "")
			else:
				continue
			if _is_ahead(middle) and names_of.call(thing[0]) != "":
				names.append([2, _far_to(middle), to_screen(middle), names_of.call(thing[0])])
		elif _is_ahead(map_data.point(thing[2].at)):
			groups.append(thing)
	# From far to near, so that the nearest sign is on top and is found first.
	groups.sort_custom(func(a: Array, b: Array) -> bool: return _far(a) > _far(b))
	var signs := {}
	for thing in groups:
		var shown: bool = marks or thing[0] == over or chosen.has(thing[0])
		if shown:
			draw_thing(self, "groups", thing[2])
		var box: Rect2 = symbols.group_box(thing[2], 0.5)
		box.position += to_screen(map_data.point(thing[2].at)) - Vector2(0, UP)
		signs[thing[0]] = box
		if chosen.has(thing[0]):
			draw_rect(box.grow(3.5), symbols.CHOSEN, false, 3.0)
		if shown and (chosen.has(thing[0]) or _far(thing) < 250.0):
			names.append([0 if chosen.has(thing[0]) else 1, _far(thing), Vector2(box.get_center().x, box.position.y - 10.0), names_of.call(thing[0])])
	_write_names(names)
	var ids := signs.keys()
	ids.reverse()
	for id in ids:
		_signs[id] = signs[id]


# A road leads to the middle of a town, but on the ground it turns into the town's own streets. So in there its line is only a hint.
func _draw_road(entry: Dictionary) -> void:
	var line: PackedVector2Array = map_data.points_of("country.roads", entry)
	var outside := [line]
	for thing in _towns:
		if not thing[2] is Dictionary:
			continue
		var reach: float = map_data.width_of("country.towns", thing[2]) * 0.5
		var middle: Vector2 = map_data.middle_of("country.towns", thing[2])
		if reach <= 0.0 or not map_data.bounds_of("country.roads", entry).grow(reach).has_point(middle):
			continue
		var ring := PackedVector2Array()
		for i in RING:
			ring.append(middle + Vector2.from_angle(TAU * i / RING) * reach)
		var left := []
		for part in outside:
			left.append_array(Geometry2D.clip_polyline_with_polygon(part, ring))
			for inner in Geometry2D.intersect_polyline_with_polygon(part, ring):
				draw_thing(self, "country.roads", _with_points(entry, inner), "hint")
		outside = left
	for part in outside:
		draw_thing(self, "country.roads", _with_points(entry, part))


func _with_points(entry: Dictionary, line: PackedVector2Array) -> Dictionary:
	return entry.merged({"points": Array(line).map(func(p: Vector2) -> Array: return [p.x, p.y])}, true)


func _draw_over() -> void:
	in_hand = []
	if camera != null and draw_over.is_valid():
		draw_over.call(_over)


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
	var from_window := get_global_transform_with_canvas().affine_inverse()
	for i in points.size() - 1:
		var steps := clampi(ceili(points[i].distance_to(points[i + 1]) / step), 1, 60)
		for k in steps + (1 if i == points.size() - 2 else 0):
			var p := points[i].lerp(points[i + 1], float(k) / steps)
			var at := Vector3(p.x, _land.ground_at(p), p.y)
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
		# The dark edge is what shows on snow.
		on.draw_polyline(line, Color(symbols.INK, colour.a * 0.75), 4.5, true)
		on.draw_polyline(line, colour, 2.0, true)


# A building as a box of lines. What is behind the camera is left out.
func _draw_box(on: CanvasItem, box: AABB, colour: Color) -> void:
	if not box.has_volume():
		return
	var out := []
	for i in 8:
		var at := box.position + box.size * Vector3([0, 1, 1, 0][i % 4], floorf(i / 4.0), [0, 0, 1, 1][i % 4])
		if camera.is_position_behind(at):
			return
		out.append(_at_screen(at))
	var room := Rect2(out[0], Vector2.ZERO)
	for at in out:
		room = room.expand(at)
	if not Rect2(Vector2.ZERO, size).grow(20.0).intersects(room.abs().grow(1.0)) or not Rect2(Vector2.ZERO, size).grow(2000.0).encloses(room):
		return
	var walls := PackedVector2Array()
	var ground := PackedVector2Array()
	for i in 4:
		walls.append_array([out[i], out[i + 4], out[i + 4], out[(i + 1) % 4 + 4]])
		ground.append_array([out[i], out[(i + 1) % 4]])
	on.draw_multiline(walls, Color(symbols.INK, colour.a * 0.35), 4.0, true)
	on.draw_multiline(ground, Color(symbols.INK, colour.a * 0.5), 4.0, true)
	on.draw_multiline(walls, Color(colour, colour.a * 0.7), 2.0, true)
	on.draw_multiline(ground, colour, 2.0, true)


# A see-through house: walls and a pitched roof along its longer side, or a flat one. Only the sides that can be seen.
func _draw_body(on: CanvasItem, box: AABB, pitched: bool, colour: Color) -> void:
	if not box.has_volume():
		return
	var low := box.position
	var top := box.end
	var eaves := lerpf(low.y, top.y, 0.6) if pitched else top.y
	var a := [Vector3(low.x, low.y, low.z), Vector3(top.x, low.y, low.z), Vector3(top.x, low.y, top.z), Vector3(low.x, low.y, top.z)]
	var b := a.map(func(p: Vector3) -> Vector3: return Vector3(p.x, eaves, p.z))
	var faces := []
	if pitched:
		var along := 0 if box.size.x >= box.size.z else 1          # which wall the roof slopes down to first
		var ridge := []
		for i in [along + 3, along + 1]:                             # over the middle of the two gables
			var m: Vector3 = (b[i % 4] + b[(i + 1) % 4]) * 0.5
			ridge.append(Vector3(m.x, top.y, m.z))
		faces.append([b[along], b[along + 1], ridge[1], ridge[0]])
		faces.append([b[along + 2], b[(along + 3) % 4], ridge[0], ridge[1]])
		faces.append([a[along + 1], a[along + 2], b[along + 2], ridge[1], b[along + 1]])
		faces.append([a[(along + 3) % 4], a[along], b[along], ridge[0], b[(along + 3) % 4]])
		faces.append([a[along], a[along + 1], b[along + 1], b[along]])
		faces.append([a[along + 2], a[(along + 3) % 4], b[(along + 3) % 4], b[along + 2]])
	else:
		faces.append(b)
		for i in 4:
			faces.append([a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]])
	var eye := camera.global_position
	var middle := box.get_center()
	for face in faces:
		if face.any(camera.is_position_behind):
			continue
		var flat := Plane(face[0], face[1], face[2])
		if flat.is_point_over(middle):
			flat = -flat
		if not flat.is_point_over(eye):
			continue
		var line := PackedVector2Array(face.map(_at_screen))
		if Rect2(Vector2.ZERO, size).grow(2000.0).has_point(line[0]) and not Geometry2D.triangulate_polygon(line).is_empty():
			on.draw_colored_polygon(line, Color(colour.darkened(0.4 - 0.4 * flat.normal.dot(Vector3(0.35, 0.85, 0.4).normalized())), 0.5))
			line.append(line[0])
			_stroke(on, line, Color(colour, 0.9))


const TALL := {"bush": 1.2, "hedge": 1.5, "stone_wall": 1.1, "fence": 1.7, "wall": 1.4, "car": 1.5, "truck": 2.7, "bale": 1.45, "crates": 1.8}
const LANE := 4.0                 # half as wide as a bridge
const LONG := {"car": Vector2(1.9, 4.5), "truck": Vector2(2.6, 7.2), "bale": Vector2(1.4, 1.4), "crates": Vector2(2.1, 1.1)}      # across and along


# Trees, walls, cars and the like, see-through and as high as they are going to be.
func _draw_upright(on: CanvasItem, entry: Dictionary, points: PackedVector2Array, wide: float, colour: Color) -> void:
	var kind := str(entry.get("kind"))
	var tall: float = clampf(symbols._number(entry.get("tall"), 8.0 if kind == "tree" else TALL.get(kind, 1.5)), 0.5, 14.0)
	if map_data.about("props", entry).get("crosses", false):
		if points.size() == 2 and points[0].distance_to(points[1]) > 1.0:
			var side := (points[1] - points[0]).normalized().orthogonal() * LANE
			for hand in [-1.0, 1.0]:
				_fence_off(on, PackedVector2Array([points[0] + side * hand, points[1] + side * hand]), 1.1 if kind == "bridge" else 0.4, colour, true)
	elif LONG.has(kind):
		var size_: Vector2 = LONG[kind]
		if kind in ["car", "truck"] and posmod(roundi(map_data.facing_of(entry) / 90.0), 2) == 1:
			size_ = Vector2(size_.y, size_.x)
		var at := points[0] - size_ * 0.5
		_draw_body(on, AABB(Vector3(at.x, _land.ground_at(points[0]), at.y), Vector3(size_.x, tall, size_.y)), false, colour)
		if kind in ["car", "truck"]:
			_facing(on, points[0], map_data.facing_of(entry), colour, 6.0)
	elif points.size() == 1:
		if not _is_ahead(points[0]):
			return
		var foot := Vector3(points[0].x, _land.ground_at(points[0]), points[0].y)
		var crown := foot + Vector3(0.0, tall * (0.66 if kind == "tree" else 0.5), 0.0)
		if camera.is_position_behind(crown):
			return
		var r := _at_screen(crown).distance_to(_at_screen(crown + camera.global_basis.x * (tall * 0.34 if kind == "tree" else wide * 0.45)))
		if r > 4000.0 or not Rect2(Vector2.ZERO, size).grow(r).has_point(_at_screen(crown)):
			return
		if kind == "tree":
			_stroke(on, PackedVector2Array([_at_screen(foot), _at_screen(crown)]), colour)
		on.draw_circle(_at_screen(crown), maxf(r, 2.0), Color(colour, colour.a * 0.45), true, -1, true)
		on.draw_arc(_at_screen(crown), maxf(r, 2.0), 0.0, TAU, 28, Color(colour, 0.9), 1.6, true)
	else:
		_fence_off(on, points, tall, colour)


# A line that stands up from the ground, and goes up and down with it. What is behind the camera cuts it into several.
# `level`: not the ground below, but as high as the plain.
func _fence_off(on: CanvasItem, points: PackedVector2Array, tall: float, colour: Color, level := false) -> void:
	var step := maxf(STEP, map_data.length_of(points) / 200.0)
	var runs := [[]]
	for i in range(1, points.size()):
		var count := maxi(1, ceili(points[i - 1].distance_to(points[i]) / step))
		for k in range(0 if i == 1 else 1, count + 1):
			var p := points[i - 1].lerp(points[i], float(k) / count)
			var foot := Vector3(p.x, 0.0 if level else _land.ground_at(p), p.y)
			var top := foot + Vector3(0.0, tall, 0.0)
			if camera.is_position_behind(foot) or camera.is_position_behind(top):
				runs.append([])
			else:
				runs[-1].append([_at_screen(foot), _at_screen(top)])
	for run in runs:
		for i in range(1, run.size()):
			var face := PackedVector2Array([run[i - 1][0], run[i][0], run[i][1], run[i - 1][1]])
			if not Geometry2D.triangulate_polygon(face).is_empty():
				on.draw_colored_polygon(face, Color(colour, colour.a * 0.45))
		if run.size() > 1:
			_stroke(on, PackedVector2Array(run.map(func(x: Array) -> Vector2: return x[0])), Color(colour, 0.6))
			_stroke(on, PackedVector2Array(run.map(func(x: Array) -> Vector2: return x[1])), Color(colour, 0.9))


func _facing(on: CanvasItem, p: Vector2, facing: float, colour: Color, long := 10.0) -> void:
	if not _is_ahead(p):
		return
	var from := to_screen(p)
	var way: Vector2 = map_data.direction(facing)
	var to := to_screen(p + way * long)
	if from.distance_to(to) > 4.0:
		var way_there := (to - from).normalized()
		on.draw_line(from, to, Color(symbols.INK, colour.a * 0.75), 5.0, true)
		symbols.head(on, to + way_there * 2.0, way_there, Color(symbols.INK, colour.a * 0.75), 13.0)
		on.draw_line(from, to, colour, 2.5, true)
		symbols.head(on, to, way_there, colour, 9.0)
