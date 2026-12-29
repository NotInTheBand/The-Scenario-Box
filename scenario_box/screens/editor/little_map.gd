extends Control
## A picture of a scenario's map: small in the lists of scenarios, and below the sketch of a briefing (screens/plan.gd).
## It is drawn once, when it first comes into sight, and only one of
## them in a frame, so that a long list opens at once. What the game made of a map comes from the copies on this PC (format/atlas.gd).
## Without a copy there is only what the maker drew. Changes nothing, and knows no window.

signal made                      # it is there now, or there is nothing to show

const DOT := 2.6
const EDGE := 40.0               # metres from the edge at which a road counts as leaving the map
const LEAST := 700.0             # metres from side to side, however close together everything is

static var _busy_in := -1        # the frame in which one of them was made

var look: RefCounted
var symbols: RefCounted
var map_data: RefCounted
var view_script: GDScript
var hills_script: GDScript       # hills.gd. Without it hills are left out
var scenario := {}
## Gives the copy of a map, or {}. Not set without copies.
var find := Callable()
## Dots for the groups. Not for missions of others, or the list would give away where the enemy waits.
var with_groups := false
## The trenches and guns that the maker put there, and where the sides start. Players mustn't see that before the battle.
var with_works := true
## In a list a map that this PC never saw gets a sign. Below a sketch it would be in the way.
var says_unknown := false
## Whoever says beforehand what it shows: the middle, and pixels for each metre. Otherwise it is where something happens.
var at = null
var zoom := 0.0

var map: Control                 # map_view.gd, once it was in sight
var _things := []


func _ready() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
	if not says_unknown or is_processing() or map != null:
		return
	# Nobody on this PC has seen that map yet: a folded sheet instead of a black hole.
	var fold := minf(size.x, size.y) * 0.17
	var mid := size / 2.0
	var top := PackedVector2Array()
	var foot := PackedVector2Array()
	for i in 4:
		var down := fold * (0.25 if i % 2 == 1 else -0.25)
		top.append(mid + Vector2((i - 1.5) * fold, down - fold))
		foot.append(mid + Vector2((i - 1.5) * fold, down + fold))
		draw_line(top[i], foot[i], look.FAINT, 1.2, true)
	draw_polyline(top, look.FAINT, 1.2, true)
	draw_polyline(foot, look.FAINT, 1.2, true)


func _process(_seconds: float) -> void:
	if _busy_in == Engine.get_process_frames() or not is_in_sight():
		return
	_busy_in = Engine.get_process_frames()
	if map == null:
		_make()
		queue_redraw()
		made.emit()
	elif map.hills != null:
		map.hills.tick()             # they are worked out beside the window
		if not map.hills.is_busy():
			map.refresh_hills()
	set_process(map != null and map.hills != null and map.hills.is_busy())


## Does the player see any of it? The list it is in may be scrolled away from it.
func is_in_sight() -> bool:
	if not is_visible_in_tree():
		return false
	var above := get_parent_control()
	while above != null:
		if above.clip_contents and not above.get_global_rect().intersects(get_global_rect()):
			return false
		above = above.get_parent_control()
	return true


# In the order of their colours: the players' side first.
static func _sides(all: Dictionary) -> Array:
	var out := all.keys()
	for n in out:
		if all[n] is Dictionary and str(all[n].get("led_by", "")) == "players":
			out.erase(n)
			out.push_front(n)
			break
	return out


## Is there anything to show?
func is_empty() -> bool:
	return _things.is_empty()


## Is it known what the land looks like? Without that there are only the houses and things that the maker put there.
func knows_land() -> bool:
	return _things.any(func(thing: Array) -> bool: return thing[1].begins_with("country."))


## From one side of the map to the other, in metres.
func wide() -> float:
	return map.whole().size.x if map != null else 1.0


func _make() -> void:
	var of: Dictionary = scenario.map if scenario.get("map") is Dictionary else {}
	var survey: Dictionary = find.call(of) if find.is_valid() else {}
	var land: Dictionary = map_data.land(of, survey)
	if not with_works:
		_run_on(land, map_data.half_of(of, survey))
	for n in land:
		if n == "starts" and not with_works:
			continue                 # it would tell from where the enemy comes
		_add("country." + n, land[n])
	_add("props", of.get("props"))
	_add("buildings", of.get("buildings"))
	if with_works:
		_add("works", of.get("works"))
	if _things.is_empty() or says_unknown and not knows_land():
		return                       # no map yet, or one that this PC never saw. Two houses on empty paper would look like all of it
	map = view_script.new()
	map.look = look
	# Symbols of its own, because fords are drawn by the rivers of this map, not by those of the open one.
	map.symbols = symbols.get_script().new()
	for known in ["map_data", "sides", "game_look", "own_house"]:
		map.symbols.set(known, symbols.get(known))
	if scenario.get("sides") is Dictionary:
		map.symbols.sides = _sides(scenario.sides)        # not those of the open one, which may be called otherwise
	map.symbols.waters = map_data.waters(of, survey)
	map.map_data = map_data
	map.plain = true
	map.both = true
	map.endless = not with_works
	map.survey = survey if not survey.is_empty() else {"code": of.get("code", "")}
	map.half = map_data.half_of(of, survey)
	map.things = func() -> Array: return _things
	map.draw_over = _draw_groups
	map.mouse_filter = MOUSE_FILTER_IGNORE
	if hills_script != null and not land.get("hills", {}).is_empty():
		map.hills = hills_script.new()
		map.hills.map_data = map_data
		map.hills.want(of, survey)
	add_child(map)
	_look()


# A task that is still at work writes into what it was given, so it is waited for.
func _exit_tree() -> void:
	if map != null and map.hills != null:
		map.hills.finish()


func _look() -> void:
	if map == null:
		return
	map.size = size
	if at is Vector2:
		map.zoom = zoom
		map.centre = at
		map.refresh()
	else:
		# Where something happens. The whole of a large map is a smudge at this size.
		map.fit(_middle(), 0.0)


## Shows this part from now on.
func show_at(middle: Vector2, pixels: float) -> void:
	if at is Vector2 and at == middle and zoom == pixels and map != null and map.size == size:
		return
	at = middle
	zoom = pixels
	_look()


# Below a sketch the ground goes on past the edge of the map. So do the roads and rivers that reach it, or they would seem to end
# in the open.
func _run_on(land: Dictionary, half: float) -> void:
	if half <= 0.0:
		return
	for layer in ["roads", "rivers"]:
		var longer := {}
		for n in land.get(layer, {}):
			var entry: Variant = land[layer][n]
			var points: PackedVector2Array = map_data.points_of("country." + layer, entry) if entry is Dictionary else PackedVector2Array()
			if points.size() < 2:
				continue
			longer[n] = entry.duplicate()
			longer[n].points = entry.points.duplicate()
			if _reaches_edge(points[-1], half):
				var on := points[-1] + _outwards(points[-1], points[-2]) * half * 4.0
				longer[n].points.append([on.x, on.y])
			if _reaches_edge(points[0], half):
				var on := points[0] + _outwards(points[0], points[1]) * half * 4.0
				longer[n].points.push_front([on.x, on.y])
		if not longer.is_empty():
			land[layer] = land[layer].merged(longer, true)


func _reaches_edge(p: Vector2, half: float) -> bool:
	return maxf(absf(p.x), absf(p.y)) > half - EDGE


# On in the same direction, unless that leads back over the map.
func _outwards(end: Vector2, before: Vector2) -> Vector2:
	var out := Vector2(signf(end.x), 0) if absf(end.x) > absf(end.y) else Vector2(0, signf(end.y))
	var way := (end - before).normalized()
	return way if way.dot(out) > 0.3 else out


func _add(layer: String, entries: Variant) -> void:
	for n in entries if entries is Dictionary else {}:
		if entries[n] is Dictionary and not map_data.points_of(layer, entries[n]).is_empty():
			_things.append(["%s.%s" % [layer, n], layer, entries[n]])


func _middle() -> Rect2:
	var spots := PackedVector2Array()
	for thing in _things:
		if not thing[1].begins_with("country."):
			spots.append(map_data.middle_of(thing[1], thing[2]))
	for group in _groups():
		spots.append(group[0])
	if spots.is_empty():
		spots.append(Vector2.ZERO)
	var area := Rect2(spots[0], Vector2.ZERO)
	for p in spots:
		area = area.expand(p)
	# As wide as this control is, so that nothing but land is in it, and never past the edge of the map.
	var all: Rect2 = map.whole()
	var shape := size / size.x
	var wide := clampf(maxf(maxf(area.size.x, area.size.y / shape.y) + 120.0, LEAST), 1.0, all.size.x)
	var half := Vector2(wide, wide * shape.y) * 0.5
	var at := area.get_center().clamp(all.position + half, all.end - half)
	return Rect2(at - half, half * 2.0)


# [[where, side], ...]
func _groups() -> Array:
	var out := []
	var places: Dictionary = scenario.places if scenario.get("places") is Dictionary else {}
	for group in scenario.groups.values() if scenario.get("groups") is Dictionary else []:
		var at: Variant = group.get("at") if group is Dictionary else null
		if at is String and places.get(at) is Dictionary:
			at = places[at].get("at")
		if map_data.is_point(at):
			out.append([map_data.point(at), group.get("side")])
	return out


func _draw_groups(on: Control) -> void:
	if not with_groups:
		return
	var sides: Array = scenario.sides.keys() if scenario.get("sides") is Dictionary else []
	for group in _groups():
		var at: Vector2 = map.put() * (group[0] as Vector2)
		if symbols.shapes and sides.find(group[1]) > 0:
			on.draw_colored_polygon(symbols.diamond(at, DOT * 1.9 + 1.4), Color.WHITE)
			on.draw_colored_polygon(symbols.diamond(at, DOT * 1.9), symbols.side_colour(group[1]))
			continue
		on.draw_circle(at, DOT + 1.0, Color.WHITE, true, -1.0, true)
		on.draw_circle(at, DOT, symbols.BLUE if sides.find(group[1]) <= 0 else symbols.side_colour(group[1]), true, -1.0, true)
