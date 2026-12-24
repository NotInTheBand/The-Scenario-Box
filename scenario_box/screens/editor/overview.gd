extends Control
## The whole map, small, in a corner of the 3D view: where everything is, where the camera is, and a click or pull flies there.
## Knows nothing of the game and changes nothing. Whoever makes it says what is on the map and where the camera looks.

signal go(at: Vector2)

const EDGE := 3.0
const LOOK_AGAIN := 0.1          # seconds between two looks at where the camera is
const NARROW := 0.5              # half as wide as far: about what the camera sees

var look: RefCounted
var symbols: RefCounted
var map: Control                 # map_view.gd
## Gives {"at": [x, z] in the middle of the picture, "from": [x, z] of the camera}, or {}.
var where: Callable

var _there := {}
var _since := 0.0
var _pulling := false


## `map_`: a map_view.gd with everything it needs, apart from its place and size.
func setup(look_: RefCounted, symbols_: RefCounted, map_: Control, where_: Callable) -> void:
	look = look_
	symbols = symbols_
	where = where_
	map = map_
	map.plain = true
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.draw_over = _draw_camera
	add_child(map)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_fit)
	visibility_changed.connect(_fit)


## Something on the map has changed.
func refresh() -> void:
	if is_visible_in_tree():
		_fit()


func _fit() -> void:
	map.position = Vector2(EDGE, EDGE)
	map.size = size - Vector2(EDGE, EDGE) * 2.0
	if is_visible_in_tree():
		map.fit(map.whole(), 2.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), look.GLASS)
	draw_rect(Rect2(Vector2.ZERO, size).grow(-1.0), look.LINE, false, 1.0)


func _process(seconds: float) -> void:
	_since += seconds
	if _since < LOOK_AGAIN or not is_visible_in_tree():
		return
	_since = 0.0
	var now: Dictionary = where.call()
	if now != _there:
		_there = now
		map.refresh_over()


func _draw_camera(on: Control) -> void:
	if not _there.get("at") is Array or not _there.get("from") is Array:
		return
	var to: Transform2D = map.put()
	var at: Vector2 = to * Vector2(_there.at[0], _there.at[1])
	var from: Vector2 = to * Vector2(_there.from[0], _there.from[1])
	var side := from.direction_to(at).orthogonal() * maxf(from.distance_to(at) * NARROW, 5.0)
	if from.distance_to(at) > 1.0:          # from straight above there is nothing to fill
		on.draw_colored_polygon(PackedVector2Array([from, at + side, at - side]), Color(look.ACCENT, 0.35))
	on.draw_polyline(PackedVector2Array([at + side, from, at - side]), symbols.INK, 1.5, true)
	on.draw_circle(from, 4.0, symbols.INK, true, -1.0, true)
	on.draw_circle(from, 2.5, look.ACCENT, true, -1.0, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pulling = event.pressed
	if _pulling and event is InputEventMouse:
		go.emit(map.to_map(event.position - map.position).clamp(map.whole().position, map.whole().end))
	accept_event()
