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
const PICTURE := Color(0.94, 0.94, 0.94)      # a little darker than it was taken, so that signs stand out
const MISSION := ["places", "groups"]
const NAMED := ["country.starts", "places", "groups"]
const LAND := ["country.plateaus", "country.hills", "country.woods", "country.fields", "country.towns", "country.lakes", "country.rivers", "country.fords", "country.roads"]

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
## Called with a sheet between the land and the things.
var draw_light: Callable
## The same for one that is see-through as a whole, however much of it lies one over the other.
var draw_fans: Callable
var names_of: Callable
## Is the land being worked out anew? Then what belongs to the old one is faint.
var stale := false
## For small previews: no grid, no numbers.
var plain := false
## The ground goes on past the edge of the map, for a picture that is wider than the map.
var endless := false
## For a picture that shows both: neither is pale.
var both := false
## What is being worked on: "map" or "mission". The other one is pale.
var work := "map"
## Called with the sheet above the things, for the arrows that show what triggers do.
var draw_arrows: Callable

## The map shows the real battlefield, so it draws no land of its own. Only what is chosen, the edges of what `marked` names, and
## what isn't there yet. With `live` the battlefield itself lies behind the map, or else `picture` is drawn, a square of the whole map.
var on_ground := false
var small := false               # the map in the corner: groups are dots
var live := false
var picture: Texture2D
var houses := Callable()        # the houses of the map that are still there. Without it, all of the survey
var left_out := {}               # layers that aren't to be seen
var picture_land := {}           # the drawn land that the picture shows, as "country" in a survey. {} if nobody knows
var marked := "":
	set(layer):
		if layer != marked and _high != null:
			_land.queue_redraw()
			_high.queue_redraw()
		marked = layer

## hills.gd, or null where hills are only drawn as signs.
var hills: RefCounted

var zoom := 0.6
var centre := Vector2.ZERO

## The ground lies somewhere else on this control now: by how much, in pixels.
var slipped: Callable
var gone_along := Vector2.ZERO   # how far `centre` moved because panels came and went, not because the maker went elsewhere
var _lay := Rect2()              # where this control was on the screen
var _window := Vector2.ZERO
var _land: Control
var _high: Control              # the hills, over the land and under everything that stands on it
var _fans: Control              # what is yellow, drawn in a picture of its own: see-through as a whole, not one over the other
var _yellow: SubViewport
var _light: Control             # what somebody sees, over the land and below everything that stands on it
var _upon: Control
var _mission: Control
var _words: Control              # every name, so that none lies on another
var _over: Control
var _held: Control              # what is being pulled, so that the rest of `_upon` can stay as it is
var held := {}                  # id -> true. `_upon` leaves these out
var _ways := []                 # what the arrows say: [line, words, colour, chosen]
var _spots := {}                # id -> which of its spots a name took, so that it doesn't jump while things move
var _taken := {}                # Vector2i -> [Rect2, ...]: where words and signs are already
var _written := []              # [[words, Rect2, id], ...]: what is on the map now
var _due := true                # it is drawn anew with the next picture
var _drawn_at := {}
var _houses := PackedVector2Array()
var _compared := {}             # id -> [entry of the picture, entry of the map, whether they are the same]
var _houses_of := []            # which survey they are from


func _ready() -> void:
	clip_contents = true
	_land = _layer(_draw_land)
	_high = _layer(_draw_hills)
	_light = _layer(func() -> void:
		if _yellow != null and draw_fans.is_valid():
			_light.draw_texture_rect(_yellow.get_texture(), Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.36))
		if draw_light.is_valid():
			draw_light.call(_light))
	_upon = _layer(_draw_things.bind(false))
	_held = _layer(_draw_held)
	_mission = _layer(_draw_things.bind(true))
	_words = _layer(_draw_words)
	_over = _layer(func() -> void:
		if draw_over.is_valid():
			draw_over.call(_over))
	resized.connect(_keep_ground)
	resized.connect(refresh)


# When a panel beside the map grows or goes, the ground stays where it is on the screen. Otherwise it would slip away under a
# hand that has just pressed on something, and the thing would be pulled along.
func _keep_ground() -> void:
	var window := get_viewport_rect().size
	var now := get_global_rect()
	if window == _window and _lay.has_area() and now.has_area():
		var far := get_global_transform().get_scale().x
		var by := (now.get_center() - _lay.get_center()) / (zoom * far)
		centre += by
		gone_along += by
		if slipped.is_valid():
			slipped.call((_lay.position - now.position) / far)
	_window = window
	_lay = now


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
	symbols.draw(on, layer, entry, put() * Transform2D(0.0, by), "ghost" if how == "bad" else how)
	if how == "bad":                                 # it wouldn't be right there
		var line: PackedVector2Array = map_data.points_of(layer, entry)
		if line.size() > 1 and map_data.shape_of(layer, entry) == "line":
			on.draw_polyline(put() * Transform2D(0.0, by) * line, symbols.RED, 2.5, true)
			return
		var frame := area_on_screen(Rect2(map_data.bounds_of(layer, entry).position + by, map_data.bounds_of(layer, entry).size)).grow(5.0)
		on.draw_rect(frame, Color(symbols.RED, 0.16))
		on.draw_rect(frame, symbols.RED, false, 2.0)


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


## Only these have moved. The first time everything is drawn without them, and then only they are.
func refresh_held(ids: Array) -> void:
	if held.size() == ids.size() and held.has_all(ids) and not _due and _drawn_at.get("zoom", 0.0) == zoom:
		_held.queue_redraw()
		_over.queue_redraw()
		return
	var now := {}
	for id in ids:
		now[id] = true
	refresh(now)


## Something changed: draw it all anew with the next picture.
func refresh(pulled := {}) -> void:
	held = pulled
	_drawn_at = {"centre": centre, "zoom": zoom}
	_due = true
	_spots = {}
	_draw_fans_anew()
	for sheet in [_land, _high, _light, _upon, _held, _mission, _words, _over]:
		if sheet != null:
			sheet.position = Vector2.ZERO
			sheet.queue_redraw()


## Only the land has changed, not what stands on it.
func refresh_land() -> void:
	if _due or _land.position != Vector2.ZERO or _drawn_at.get("zoom", 0.0) != zoom:
		refresh()
		return
	for sheet in [_land, _high, _words, _over]:
		sheet.queue_redraw()


## Only the groups and areas have moved.
func refresh_mission() -> void:
	if _mission != null and _mission.position == Vector2.ZERO:
		_mission.queue_redraw()
		_words.queue_redraw()
		_over.queue_redraw()
	else:
		refresh()


## Only what stands on the land, for a map on which much of it moves all the time.
func refresh_units() -> void:
	if _mission != null and _drawn_at.get("zoom", 0.0) == zoom and _drawn_at.get("centre", centre) == centre:
		_mission.queue_redraw()
		_words.queue_redraw()
	else:
		refresh()


var _had_hills := false


## Only the hills have changed.
func refresh_hills() -> void:
	var has: bool = hills != null and hills.relief != null
	if has != _had_hills:
		_had_hills = has
		refresh()          # the height lines of the land come or go
	elif _high != null and _drawn_at.get("zoom", 0.0) == zoom and _drawn_at.get("centre", centre) == centre:
		_high.queue_redraw()
	else:
		refresh()


func refresh_light() -> void:
	if _light != null:
		_light.position = Vector2.ZERO
		_light.queue_redraw()
		_draw_fans_anew()


# The picture is made when somebody looks, and only then drawn.
func _draw_fans_anew() -> void:
	if not draw_fans.is_valid():
		return
	if _yellow == null:
		_yellow = SubViewport.new()
		_yellow.transparent_bg = true
		_yellow.disable_3d = true
		_yellow.gui_disable_input = true
		_yellow.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_yellow)
		_fans = Control.new()
		_fans.draw.connect(func() -> void:
			if draw_fans.is_valid():          # sight may be off again when the window changes its size
				draw_fans.call(_fans))
		_yellow.add_child(_fans)
	_yellow.size = Vector2i(size.max(Vector2(2, 2)))
	_yellow.render_target_update_mode = SubViewport.UPDATE_ONCE
	_fans.queue_redraw()


func refresh_over() -> void:
	if _over != null:
		_over.queue_redraw()


func _shift() -> void:
	if _land == null:
		return
	var by: Vector2 = (_drawn_at.get("centre", centre) - centre) * zoom
	# What is only about to be drawn will be drawn for the new middle already.
	if _due or _drawn_at.get("zoom", 0.0) != zoom or absf(by.x) > SPARE or absf(by.y) > SPARE:
		refresh(held)
		return
	_land.position = by
	_high.position = by
	refresh_light()
	_upon.position = by
	_held.position = by
	_mission.position = by
	_words.position = by
	_over.queue_redraw()


# --- Drawing -------------------------------------------------------------------------------------

func _draw_land() -> void:
	_due = false
	var area := Rect2(Vector2.ZERO, size).grow(SPARE)
	var to := put()
	_tell_season()
	if on_ground:
		if not live:
			_draw_picture(area, to)
		_draw_on_ground(to)
		if not plain:
			_grid(area, to)
		_frame(area, to)
		return
	_land.draw_rect(area, symbols.paper())
	var view := seen(SPARE)
	var land: Array = (things.call() if things.is_valid() else []).filter(func(thing: Array) -> bool: return thing[1] in LAND and _is_seen(thing, view))
	if symbols.game_look:
		_draw_game_land(land, to, view)
	else:
		for thing in land:
			_draw_one(_land, thing, to)
	symbols.survey(_land, survey, to, view.grow(30.0), 0.35 if stale else 1.0, houses.call() if houses.is_valid() and not stale else null)
	if work == "mission" and not both:
		_land.draw_rect(area, Color(symbols.paper(), 0.4))
	if not plain:
		_grid(area, to)
	_frame(area, to)


# As the game's own maps do it: height lines, woods below high ground, and every edge of a road below every road.
func _draw_game_land(land: Array, to: Transform2D, view: Rect2) -> void:
	# On a map with hills, the only height lines are those that somebody can climb.
	if hills == null or hills.relief == null:
		symbols.relief(_land, survey, to, view)
	_draw_new_land(land, to)


func _draw_new_land(land: Array, to: Transform2D, with_signs := false) -> void:
	var roads := []
	for layer in ["country.woods", "country.fields", "country.plateaus", "country.hills", "country.towns", "country.lakes", "country.rivers", "country.fords", "country.roads"]:
		for thing in land:
			if thing[1] != layer or (layer == "country.towns" and _has_houses(thing[2]) and not stale and not with_signs):
				if thing[1] == layer and chosen.has(thing[0]):
					symbols.glow(_land, layer, thing[2], to)
				continue
			var line: PackedVector2Array = to * symbols.shape(layer, thing[2])[0]
			if layer == "country.roads" and line.size() > 1:
				if chosen.has(thing[0]):
					symbols.glow(_land, layer, thing[2], to)
				roads.append([line, symbols.road_width(thing[2], zoom), 0.55 if thing.size() > 3 and thing[3] == "ghost" else 1.0])
			else:
				_draw_one(_land, thing, to)
	for road in roads:
		symbols.road_edge(_land, road[0], road[1], road[2])
	for road in roads:
		symbols.road_middle(_land, road[0], road[1], road[2])


# What was drawn since the picture was taken lies over it as on the map, and what is gone is covered.
func _draw_picture(area: Rect2, to: Transform2D) -> void:
	_land.draw_rect(area, symbols.paper())
	if half <= 0.0 or picture == null:
		return
	_land.draw_texture_rect(picture, to * Rect2(-half, -half, half * 2.0, half * 2.0), false, PICTURE)
	if picture_land.is_empty():
		return
	var known := {}
	var all: Array = things.call() if things.is_valid() else []
	var new_: Array = []
	for thing in all:
		if not thing[1] in LAND or thing[1] == "country.hills":
			continue                 # hills have a sheet of their own, over this one
		var there: Variant = picture_land.get(str(thing[1]).trim_prefix("country."), {})
		var before: Variant = there.get(str(thing[0]).get_slice(".", 2)) if there is Dictionary else null
		if before is Dictionary and _is_same(thing[0], before, thing[2]):
			known[thing[0]] = true
		else:
			new_.append(thing)
	for layer in picture_land:
		for n in picture_land[layer] if picture_land[layer] is Dictionary else {}:
			if not left_out.has("country." + layer) and not known.has("country.%s.%s" % [layer, n]) and "country." + layer in LAND and layer != "hills":
				_cover("country." + layer, picture_land[layer][n], to)
	_draw_new_land(new_, to, true)


# Asked for every road and wood at every zoom, so the answers are kept until something is another one.
func _is_same(id: String, before: Dictionary, entry: Dictionary) -> bool:
	var last: Array = _compared.get(id, [])
	if last.size() == 3 and is_same(last[0], before) and is_same(last[1], entry):
		return last[2]
	var tidy := func(e: Dictionary) -> String:
		var out: Dictionary = map_data.rounded(e)
		for n in ["name", "locked", "note", "part_of"]:
			out.erase(n)
		return JSON.stringify(out, "", true).replace(".0,", ",").replace(".0]", "]").replace(".0}", "}")
	var same: bool = tidy.call(before) == tidy.call(entry)
	_compared[id] = [before, entry, same]
	return same


# Land that the picture shows and that is gone.
func _cover(layer: String, entry: Dictionary, to: Transform2D) -> void:
	var line: PackedVector2Array = to * map_data.points_of(layer, entry)
	var colour := Color(symbols.paper(), 0.93)
	match map_data.shape_of(layer, entry):
		"line":
			if line.size() > 1:
				_land.draw_polyline(line, colour, maxf(map_data.width_of(layer, entry) * zoom * 1.5, 2.0), true)
		"area":
			if line.size() > 2 and not Geometry2D.triangulate_polygon(line).is_empty():
				_land.draw_colored_polygon(line, colour)
		_:
			if not line.is_empty():
				_land.draw_circle(line[0], map_data.width_of(layer, entry) * 0.5 * zoom, colour, true, -1.0, true)


# The land is there already. Lines show where its parts lie, so that they can be taken hold of.
func _draw_on_ground(to: Transform2D) -> void:
	var view := seen(SPARE)
	for thing in things.call() if things.is_valid() else []:
		if not thing[1] in LAND or not _is_seen(thing, view):
			continue
		if chosen.has(thing[0]):
			symbols.glow(_land, thing[1], thing[2], to)
		elif thing[1] == marked:
			var line: PackedVector2Array = to * map_data.points_of(thing[1], thing[2])
			if map_data.shape_of(thing[1], thing[2]) == "circle" and not line.is_empty():
				symbols.town_edge(_land, line[0], map_data.width_of(thing[1], thing[2]) * 0.5 * zoom, Color(1, 1, 1, 0.85))
				continue
			if thing[1] in map_data.BRUSHED:
				for edge in symbols.hill_edges(thing[1], thing[2], 1.0):
					_land.draw_polyline(to * edge, Color(symbols.INK, 0.5), 4.0, true)
					_land.draw_polyline(to * edge, Color(1, 1, 1, 0.9), 1.8, true)
				continue
			if map_data.shape_of(thing[1], thing[2]) == "area" and line.size() > 2:
				line.append(line[0])
			if line.size() > 1:
				_land.draw_polyline(line, Color(symbols.INK, 0.5), 4.0, true)
				_land.draw_polyline(line, Color(1, 1, 1, 0.9), 1.8, true)


# A town whose houses are known needs no sign of its own.
func _has_houses(town: Dictionary) -> bool:
	var spots: PackedVector2Array = map_data.points_of("country.towns", town)
	var key := [survey.get("code"), survey.get("houses", []).size() if survey.get("houses") is Array else 0]
	if key != _houses_of:
		_houses_of = key
		_houses = PackedVector2Array()
		for house in survey.houses if key[1] > 0 else []:
			if house is Dictionary and symbols.is_point(house.get("at")):
				_houses.append(Vector2(house.at[0], house.at[1]))
	var far: float = map_data.width_of("country.towns", town) * 0.5
	for p in _houses:
		if not spots.is_empty() and p.distance_to(spots[0]) < far:
			return true
	return false


# Maps side by side share the symbols, so each says its own before it draws.
func _tell_season() -> void:
	symbols.season = symbols.season_of(survey.get("code"))


func _draw_things(mission: bool) -> void:
	_tell_season()
	var sheet := _mission if mission else _upon
	sheet.modulate.a = _strength(mission)
	if mission:
		_ways = []
	if mission and draw_arrows.is_valid() and not plain:
		draw_arrows.call(sheet)
	var to := put()
	var view := seen(SPARE)
	for thing in things.call() if things.is_valid() else []:
		if not thing[1] in LAND and (thing[1] in MISSION) == mission and not held.has(thing[0]) and _is_seen(thing, view):
			_draw_one(sheet, thing, to)


func _draw_held() -> void:
	if held.is_empty():
		return
	_tell_season()
	_held.modulate.a = _strength(false)
	var to := put()
	for thing in things.call() if things.is_valid() else []:
		if held.has(thing[0]):
			_draw_one(_held, thing, to)


func _draw_hills() -> void:
	# The battlefield itself has them, and so has its picture, as long as they are the same as then.
	if on_ground and (live or picture_land.get("hills", {}) == _hills_now()):
		if hills != null and marked == "country.hills":
			hills.draw(_high, put(), 1.0, true)
		return
	if hills != null:
		hills.draw(_high, put(), 0.6 if work == "mission" and not both else 1.0)


func _hills_now() -> Dictionary:
	var out := {}
	for thing in things.call() if things.is_valid() else []:
		if thing[1] == "country.hills":
			out[str(thing[0]).get_slice(".", 2)] = thing[2]
	return out


# How strong the one half of the work is drawn, while the maker is at this or the other one.
func _strength(mission: bool) -> float:
	if live and on_ground and not mission:
		return 0.6                    # the trenches themselves are there, too
	return 1.0 if mission == (work == "mission") or plain or both else 0.42


func _draw_one(on: Control, thing: Array, to: Transform2D) -> void:
	if small and thing[1] in MISSION:
		_draw_small(on, thing, to)
		return
	if chosen.has(thing[0]):
		if small and not thing[1] in LAND:
			on.draw_circle(to * map_data.middle_of(thing[1], thing[2]), 3.0, symbols.CHOSEN, true, -1.0, true)
			return
		symbols.glow(on, thing[1], thing[2], to, symbols.CHOSEN, chosen.size() > 1)
	if thing[1] == "country.hills" and hills != null:
		return
	symbols.draw(on, thing[1], thing[2], to, thing[3] if thing.size() > 3 else "")


# On a map as small as a stamp the signs of groups would cover everything. So there a group is a dot, and areas and routes stay away.
func _draw_small(on: Control, thing: Array, to: Transform2D) -> void:
	var line: PackedVector2Array = map_data.points_of(thing[1], thing[2])
	if line.is_empty() or thing[1] != "groups" and not chosen.has(thing[0]):
		return
	var at: Vector2 = to * line[0]
	if chosen.has(thing[0]):
		on.draw_circle(at, 6.0, symbols.CHOSEN, true, -1.0, true)
	if thing[1] == "groups":
		symbols.dot_edge(on, at, 2.8, 0.8, thing[2].get("side"), Color.WHITE)
		symbols.dot(on, at, 2.8, thing[2].get("side"))
		return
	on.draw_circle(at, 3.6, Color.WHITE, true, -1.0, true)
	on.draw_circle(at, 2.8, symbols.INK, true, -1.0, true)


func _is_seen(thing: Array, view: Rect2) -> bool:
	var box: Rect2 = symbols.shape(thing[1], thing[2])[1] if thing[1] in LAND else map_data.bounds_of(thing[1], thing[2])
	return view.intersects(box.grow((130.0 if thing[1] == "groups" else 12.0) / zoom + 1.0), true)


# --- Names ---------------------------------------------------------------------------------------

const CELL := 64.0

## What an arrow says, somewhere along the first piece of its `line`. It is written once all names have their place.
func say_along(_on: Control, line: PackedVector2Array, text: String, colour: Color, strong: bool) -> void:
	_ways.append([line, text, colour, strong])


# Names keep clear of each other and of the signs of groups. What matters most chooses first: what is chosen, groups, areas and
# routes, then the land, then what arrows say. A name without room stays away until its thing is chosen or the map is closer.
# This is always asked for after the mission's own sheet, so `_ways` is there by then.
func _draw_words() -> void:
	_tell_season()
	_taken = {}
	_written = []
	if plain:
		return
	var to := put()
	var view := seen(SPARE)
	var all := []                   # [what goes first, id, words, [spots], size, colour, weight]
	for thing in things.call() if things.is_valid() else []:
		if (thing[1] in NAMED or thing[1] in ["country.towns", "country.plateaus", "country.hills"]) and _is_seen(thing, view):
			if thing[1] == "groups":
				_take(_sign(thing, to))
			var one := _name(thing, to)
			if not one.is_empty():
				all.append(one)
	for way in _ways:
		var spots := []
		for by in [0.0, -14.0, 14.0]:
			for part in [0.5, 0.35, 0.65, 0.2, 0.8]:
				spots.append(way[0][0].lerp(way[0][1], part) + Vector2(0, by))
		all.append([1 if way[3] else 6, "", way[1], spots, 12, way[2], 560])
	for first in 7:
		for one in all:
			if one[0] == first:
				_find_room(one)


func _find_room(one: Array) -> void:
	var font: Font = look.font(one[6])
	var room := Vector2(font.get_string_size(one[2], HORIZONTAL_ALIGNMENT_LEFT, -1, one[4]).x + 6.0, one[4] + 3.0)
	# An area is often called like the town it lies on. Once is enough.
	if one[0] == 4 and _written.any(func(w: Array) -> bool: return w[0] == one[2] and w[1].get_center().distance_to(one[3][0]) < 90.0):
		return
	var order := range(one[3].size())
	if _spots.has(one[1]) and _spots[one[1]] < order.size():
		order.push_front(_spots[one[1]])
	# Rather on another side of its thing than cut off by the edge of the window.
	var window := Rect2(Vector2.ZERO, size)
	for whole_: bool in [true, false]:
		for i in order:
			var box := Rect2(_middle_at(one, i, room) - room * 0.5, room)
			if (window.encloses(box) or not whole_) and _is_free(box):
				_put_words(one, box, i)
				return
	# The one thing somebody chose always says what it is.
	if one[0] == 0 and chosen.size() == 1:
		_put_words(one, Rect2(_middle_at(one, 0, room) - room * 0.5, room), 0)


# A spot is the middle of the words, or [the edge they begin at, 1.0 to the right of it or -1.0 to the left].
func _middle_at(one: Array, i: int, room: Vector2) -> Vector2:
	var spot: Variant = one[3][i]
	return spot if spot is Vector2 else spot[0] + Vector2(room.x * 0.5 * spot[1], 0.0)


func _put_words(one: Array, box: Rect2, i: int) -> void:
	_take(box)
	_written.append([one[2], box, one[1]])
	if one[1] != "":
		_spots[one[1]] = i
	write(_words, box.get_center(), one[2], one[4], one[5], one[6])


func _cells(box: Rect2) -> Array:
	var out := []
	var from := Vector2i((box.position / CELL).floor())
	var till := Vector2i((box.end / CELL).floor())
	for x in range(from.x, till.x + 1):
		for y in range(from.y, till.y + 1):
			out.append(Vector2i(x, y))
	return out


func _take(box: Rect2) -> void:
	for cell in _cells(box):
		if not _taken.has(cell):
			_taken[cell] = []
		_taken[cell].append(box)


func _is_free(box: Rect2) -> bool:
	for cell in _cells(box):
		for other in _taken.get(cell, []):
			if box.intersects(other):
				return false
	return true


# Where a group's sign is, with the number of others beside it.
func _sign(thing: Array, to: Transform2D) -> Rect2:
	var box: Rect2 = symbols.group_box(thing[2], zoom)
	box.position += to * map_data.middle_of(thing[1], thing[2])
	if int(thing[2].get("more", 0)) > 0:
		box.size.x += 18.0
	return box


# [] if it has none.
func _name(thing: Array, to: Transform2D) -> Array:
	var id: String = thing[0]
	var text: String = names_of.call(id) if names_of.is_valid() else ""
	if text == "" or (zoom < 0.3 and thing[1] in MISSION and not chosen.has(id)):
		return []
	var at: Vector2 = to * map_data.middle_of(thing[1], thing[2])
	var town: bool = thing[1] == "country.towns"
	var first := 4 if town else 5
	var spots := [at]
	var strength := 1.0
	if thing[1] == "groups":
		first = 2
		strength = _strength(true)
		var box: Rect2 = symbols.group_box(thing[2], zoom)
		box.position += at
		var c := box.get_center()
		var right := box.end.x + (20.0 if int(thing[2].get("more", 0)) > 0 else 2.0)
		spots = [Vector2(c.x, box.end.y + 10.0), Vector2(c.x, box.position.y - 10.0), [Vector2(right, c.y), 1.0], [Vector2(box.position.x - 2.0, c.y), -1.0],
			Vector2(c.x, box.end.y + 26.0), Vector2(c.x, box.position.y - 26.0)]
	elif thing[1] == "country.hills":
		spots = [at + Vector2(0, 13), at + Vector2(0, -13), at + Vector2(0, 28)]
	elif thing[1] == "country.starts":
		strength = _strength(false)
		spots = [at + Vector2(0, 20), at + Vector2(0, -22)] if symbols.game_look else [at + Vector2(0, 16), at + Vector2(0, -34)]
	elif thing[1] == "places" and thing[2].has("path"):
		first = 3
		strength = _strength(true)
		spots = [at, at + Vector2(0, -14), at + Vector2(0, 14)]
		var line: PackedVector2Array = to * map_data.points_of(thing[1], thing[2])
		for i in mini(line.size() - 1, 6):
			spots.append(line[i].lerp(line[i + 1], 0.5))
	elif town or thing[1] == "places":
		# Above it, so that the houses of a town stay in view.
		var by: float = maxf(map_data.width_of(thing[1], thing[2]) * 0.5 * zoom, 0.0 if town else 5.0) + 11.0
		if not town:
			first = 3
			strength = _strength(true)
		spots = [at + Vector2(0, -by), at + Vector2(0, by), at + Vector2(0, -by - 16.0), at + Vector2(0, by + 16.0)]
	if chosen.has(id):
		first = 0
	# On the ground itself pale words can't be told from grass and earth.
	if on_ground:
		strength = maxf(strength, 0.85)
	return [first, id, text, spots, 15 if town else 13, Color(symbols.INK, strength), 620 if town else 560 if thing[1] == "groups" else 520]


## Words on the map, with a light edge so that they can be read on anything. `at` is their middle.
func write(on: Control, at: Vector2, text: String, big := 13, colour := Color("2a2622"), weight := 560) -> void:
	var font: Font = look.font(weight)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var from := (at + Vector2(-wide * 0.5, big * 0.36)).round()
	on.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 5, Color(symbols.paper(), 0.9 * colour.a))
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
			_land.draw_line((to * a).round(), (to * b).round(), Color(symbols.INK, 0.2 if strong else 0.05 if symbols.game_look else 0.075), 1.0)
			i += 1


func _frame(area: Rect2, to: Transform2D) -> void:
	if endless:
		return
	if half <= 0.0:
		return
	var box: Rect2 = to * whole()
	var dark := Color(0.1, 0.115, 0.125, 0.45 if on_ground else 1.0)
	for strip in [
		Rect2(area.position, Vector2(area.size.x, box.position.y - area.position.y)),
		Rect2(Vector2(area.position.x, box.end.y), Vector2(area.size.x, area.end.y - box.end.y)),
		Rect2(area.position, Vector2(box.position.x - area.position.x, area.size.y)),
		Rect2(Vector2(box.end.x, area.position.y), Vector2(area.end.x - box.end.x, area.size.y)),
	]:
		if strip.size.x > 0.0 and strip.size.y > 0.0:
			_land.draw_rect(strip, dark)
	_land.draw_rect(box, symbols.INK, false, 2.0)
