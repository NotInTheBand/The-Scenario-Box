extends Control
## The map from above: where the camera is, and everything that is drawn. It changes nothing.
## What a mouse does with the things on it is in `hand.gd`.
##
## Moving the camera only shifts what is already drawn. It is drawn anew when something changed, when the
## zoom changed, or when the camera went further than SPARE.

signal camera_moved

const SPARE := 260.0
const LEAST_ZOOM := 0.12
const MOST_ZOOM := 12.0
const MISSION := ["places", "groups"]
const NAMED := ["country.starts", "places", "groups"]
const LAND := ["country.plateaus", "country.woods", "country.towns", "country.rivers", "country.roads"]

var look: RefCounted
var symbols: RefCounted
var map_data: RefCounted
var survey := {}
## Half the width of the map in metres. 0: not known yet.
var half := 0.0
## Called without anything, gives [[id, layer, entry], ...] from bottom to top, only what is to be seen. "ghost" as a fourth makes it pale.
var things: Callable
## id -> true
var chosen := {}
## Called with the topmost sheet, to draw handles, a line in the making and the like.
var draw_over: Callable
var names_of: Callable
## Is the land being worked out anew? Then what belongs to the old one is faint.
var stale := false
## For small previews: no grid, no numbers.
var plain := false
## For a picture that shows both: neither is pale.
var both := false
## What is being worked on: "map" or "mission". The other one is pale.
var work := "map"
## Called with the sheet above the things, for the arrows that show what triggers do.
var draw_arrows: Callable

var zoom := 0.6
var centre := Vector2.ZERO

var _land: Control
var _upon: Control
var _mission: Control
var _over: Control
var _due := true                # it is drawn anew with the next picture
var _drawn_at := {}


func _ready() -> void:
	clip_contents = true
	_land = _layer(_draw_land)
	_upon = _layer(_draw_things.bind(false))
	_mission = _layer(_draw_things.bind(true))
	_over = _layer(func() -> void:
		if draw_over.is_valid():
			draw_over.call(_over))
	resized.connect(refresh)


func _layer(how: Callable) -> Control:
	var made := Control.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.set_anchors_preset(Control.PRESET_FULL_RECT)
	made.draw.connect(how)
	add_child(made)
	return made


# --- Camera --------------------------------------------------------------------------------------

## From metres to this control.
func put() -> Transform2D:
	return Transform2D(0.0, Vector2(zoom, zoom), 0.0, size * 0.5 - centre * zoom)


func to_map(at: Vector2) -> Vector2:
	return (at - size * 0.5) / zoom + centre


func to_screen(p: Vector2) -> Vector2:
	return put() * p


## A line, a whole area, or a thing as it would lie there. view_3d.gd has the same for the walk view.
func on_screen(line: PackedVector2Array) -> PackedVector2Array:
	return put() * line


func area_on_screen(area: Rect2) -> Rect2:
	return put() * area


func draw_thing(on: CanvasItem, layer: String, entry: Dictionary, how := "", by := Vector2.ZERO) -> void:
	symbols.draw(on, layer, entry, put() * Transform2D(0.0, by), how)


func seen(spare := 0.0) -> Rect2:
	return Rect2(to_map(-Vector2(spare, spare)), (size + Vector2(spare, spare) * 2.0) / zoom)


func pan(by: Vector2) -> void:
	go_to(centre - by / zoom)


func go_to(p: Vector2) -> void:
	var most := half if half > 0.0 else 1200.0
	centre = p.clamp(Vector2(-most, -most), Vector2(most, most))
	_shift()
	camera_moved.emit()


## The spot under `at` stays where it is.
func zoom_by(factor: float, at: Vector2) -> void:
	var before := to_map(at)
	zoom = clampf(zoom * factor, LEAST_ZOOM, MOST_ZOOM)
	centre += before - to_map(at)
	refresh()
	go_to(centre)


func fit(area: Rect2, room := 60.0) -> void:
	var space := (size - Vector2(room, room) * 2.0).max(Vector2(40, 40))
	var wide := area.size.max(Vector2(30, 30))
	zoom = clampf(minf(space.x / wide.x, space.y / wide.y), 0.01 if plain else LEAST_ZOOM, 4.0)
	refresh()
	go_to(area.get_center())


func whole() -> Rect2:
	var h := half if half > 0.0 else 560.0
	return Rect2(-h, -h, h * 2.0, h * 2.0)


## Something changed: draw it all anew with the next picture.
func refresh() -> void:
	_drawn_at = {"centre": centre, "zoom": zoom}
	_due = true
	for sheet in [_land, _upon, _mission, _over]:
		if sheet != null:
			sheet.position = Vector2.ZERO
			sheet.queue_redraw()


## Only the groups and areas have moved.
func refresh_mission() -> void:
	if _mission != null and _mission.position == Vector2.ZERO:
		_mission.queue_redraw()
		_over.queue_redraw()
	else:
		refresh()


## Only what stands on the land, for a map on which much of it moves all the time.
func refresh_units() -> void:
	if _mission != null and _drawn_at.get("zoom", 0.0) == zoom and _drawn_at.get("centre", centre) == centre:
		_mission.queue_redraw()
	else:
		refresh()


func refresh_over() -> void:
	if _over != null:
		_over.queue_redraw()


func _shift() -> void:
	if _land == null:
		return
	var by: Vector2 = (_drawn_at.get("centre", centre) - centre) * zoom
	# What is only about to be drawn will be drawn for the new middle already.
	if _due or _drawn_at.get("zoom", 0.0) != zoom or absf(by.x) > SPARE or absf(by.y) > SPARE:
		refresh()
		return
	_land.position = by
	_upon.position = by
	_mission.position = by
	_over.queue_redraw()


# --- Drawing -------------------------------------------------------------------------------------

func _draw_land() -> void:
	_due = false
	var area := Rect2(Vector2.ZERO, size).grow(SPARE)
	var to := put()
	_land.draw_rect(area, symbols.PAPER)
	var view := seen(SPARE)
	var late := []
	for thing in things.call() if things.is_valid() else []:
		if thing[1] in LAND and _is_seen(thing, view):
			_draw_one(_land, thing, to)
			if thing[1] == "country.towns" or thing[1] == "country.plateaus":
				late.append(thing)
	symbols.survey(_land, survey, to, view.grow(30.0), 0.35 if stale else 1.0)
	if work == "mission" and not both:
		_land.draw_rect(area, Color(symbols.PAPER, 0.4))
	if not plain:
		_grid(area, to)
		for thing in late:
			_name(_land, thing, to)
	_frame(area, to)


func _draw_things(mission: bool) -> void:
	var sheet := _mission if mission else _upon
	sheet.modulate.a = 1.0 if mission == (work == "mission") or plain or both else 0.42
	if mission and draw_arrows.is_valid() and not plain:
		draw_arrows.call(sheet)
	var to := put()
	var view := seen(SPARE)
	for thing in things.call() if things.is_valid() else []:
		if not thing[1] in LAND and (thing[1] in MISSION) == mission and _is_seen(thing, view):
			_draw_one(sheet, thing, to)
			if thing[1] in NAMED and not plain:
				_name(sheet, thing, to)


func _draw_one(on: Control, thing: Array, to: Transform2D) -> void:
	if chosen.has(thing[0]):
		symbols.glow(on, thing[1], thing[2], to)
	symbols.draw(on, thing[1], thing[2], to, thing[3] if thing.size() > 3 else "")


func _is_seen(thing: Array, view: Rect2) -> bool:
	return view.intersects(map_data.bounds_of(thing[1], thing[2]).grow((130.0 if thing[1] == "groups" else 12.0) / zoom + 1.0), true)


func _name(on: Control, thing: Array, to: Transform2D) -> void:
	var text: String = names_of.call(thing[0]) if names_of.is_valid() else ""
	if text == "" or (zoom < 0.3 and thing[1] in MISSION and not chosen.has(thing[0])):
		return
	var at: Vector2 = to * map_data.middle_of(thing[1], thing[2])
	if thing[1] == "country.starts":
		at += Vector2(0, 16)
	elif thing[1] == "groups":
		var box: Rect2 = symbols.group_box(thing[2], zoom)
		write(on, at + Vector2(box.get_center().x, box.end.y + 10.0), text, 13, symbols.INK, 560)
		return
	elif thing[1] == "places" and not thing[2].has("path"):
		at.y -= maxf(map_data.width_of(thing[1], thing[2]) * 0.5 * zoom, 5.0) + 11.0
	elif thing[1] == "country.towns":
		# Above the town, so that its houses stay in view.
		at.y -= map_data.width_of(thing[1], thing[2]) * 0.5 * zoom + 11.0
	write(on, at, text, 15 if thing[1] == "country.towns" else 13, symbols.INK, 620 if thing[1] == "country.towns" else 520)


## Words on the map, with a light edge so that they can be read on anything. `at` is their middle.
func write(on: Control, at: Vector2, text: String, big := 13, colour := Color("2a2622"), weight := 560) -> void:
	var font: Font = look.font(weight)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var from := (at + Vector2(-wide * 0.5, big * 0.36)).round()
	on.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 5, Color(symbols.PAPER, 0.9))
	on.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, colour)


func grid_step() -> float:
	for step in [5.0, 10.0, 25.0, 50.0, 100.0, 250.0]:
		if step * zoom >= 38.0:
			return step
	return 500.0


func _grid(area: Rect2, to: Transform2D) -> void:
	var step := grid_step()
	var view := seen(SPARE).intersection(whole())
	if view.size.x <= 0.0 or view.size.y <= 0.0:
		return
	for way in 2:
		var i := ceili(view.position[way] / step)
		while i * step <= view.end[way]:
			var a := view.position
			var b := view.end
			a[way] = i * step
			b[way] = i * step
			var strong := i == 0 or i % 5 == 0
			_land.draw_line((to * a).round(), (to * b).round(), Color(symbols.INK, 0.2 if strong else 0.075), 1.0)
			i += 1


func _frame(area: Rect2, to: Transform2D) -> void:
	if half <= 0.0:
		return
	var box: Rect2 = to * whole()
	var dark := Color(0.1, 0.115, 0.125)
	for strip in [
		Rect2(area.position, Vector2(area.size.x, box.position.y - area.position.y)),
		Rect2(Vector2(area.position.x, box.end.y), Vector2(area.size.x, area.end.y - box.end.y)),
		Rect2(area.position, Vector2(box.position.x - area.position.x, area.size.y)),
		Rect2(Vector2(box.end.x, area.position.y), Vector2(area.end.x - box.end.x, area.size.y)),
	]:
		if strip.size.x > 0.0 and strip.size.y > 0.0:
			_land.draw_rect(strip, dark)
	_land.draw_rect(box, symbols.INK, false, 2.0)
