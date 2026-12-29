extends RefCounted
## Whom a player can't lead: units on their own side that somebody else, the AI or the story leads get another colour and a
## frame on their signs, and another colour on the small map. Units of other sides keep what the game gives them.
## Each computer does it for itself, and it is only a picture: no unit, no order and no rule hears of it.
## What it needs from the game is in NEEDS. Without the small map's part only the small map stays as it was.

const NEEDS := {"ui/command.gd": ["_unit_marks"], "ui/unit_marks.gd": ["_nodes", "ours"]}
const LIST_NEEDS := {"ui/command.gd": ["_unit_roster"], "ui/unit_roster.gd": ["_items"]}
const MAP_NEEDS := {"ui/hud.gd": ["_radar"], "ui/field_radar.gd": ["radar"], "ui/rts_radar.gd": ["_layers", "_friend_squads", "_friend_vehicles", "_world_to_map",
	"_dir_to_map", "_units_version", "_view_center", "_view_zoom", "_ax_r", "expanded"]}
const EVERY := 0.2                    # real seconds between two looks. The game makes its signs anew that often
const FRIENDS := [1, 2, 3, 8, 4]      # the game's own colours for players, in the order in which they are tried: yellow first
const YELLOW := Color(1.0, 0.88, 0.1)
const APART := 0.35                   # so far from every side's colour, or somebody would take a friend for one of them
const PLATE := Rect2(-22.0, -30.0, 44.0, 30.0)      # a sign, around the point below which its unit stands

var colour := YELLOW

var _field
var _dressed := {}                    # what has our colour now -> its frame
var _dots                             # our layer on the small map
var _next := 0.0
var _is_theirs := Callable()


func setup(field: RefCounted) -> void:
	_field = field


func missing() -> Array:
	return _field.missing(NEEDS, {}, []) + _field.missing(LIST_NEEDS, {}, []) + _field.missing(MAP_NEEDS, {}, [])


## In every frame of a battle, also while it stands still. `is_theirs`: man or vehicle -> true if this player can't lead it.
func tick(seconds: float, is_theirs: Callable) -> void:
	_next -= seconds
	_is_theirs = is_theirs
	if _next > 0.0:
		return
	_next = EVERY
	var g = _field.game()
	if g == null or not is_instance_valid(g.command) or not _field._can(NEEDS):
		return
	if _dressed.is_empty():
		_choose(g)
	var now := {}
	var marks = g.command._unit_marks
	if is_instance_valid(marks):
		for id in marks._nodes:
			var m = marks._nodes[id]
			if is_instance_valid(m) and not m.is_queued_for_deletion() and theirs(m.e if m.show_e.is_empty() else m.show_e):
				now[m] = PLATE
	var list = g.command._unit_roster if _field._can(LIST_NEEDS) else null
	if is_instance_valid(list):
		for one in list._items:
			if is_instance_valid(one) and not one.is_queued_for_deletion() and theirs(one.e):
				now[one] = Rect2(Vector2.ZERO, one.size)
	for x in _dressed.keys():
		if not is_instance_valid(x):
			_dressed.erase(x)
		elif not now.has(x):
			_undress(x)
	for x in now:
		if not _dressed.has(x):
			var frame := OurFrame.new()
			frame.setup(now[x], colour)
			x.add_child(frame)
			x.self_modulate = colour
			_dressed[x] = frame
	_on_the_map(g)


## Whether a sign of the game stands only for units that this player can't lead. One for several units stays as it was
## while anybody in it can be led.
func theirs(sign_: Dictionary) -> bool:
	if sign_.is_empty() or sign_.get("theirs") == true:
		return false
	var several: Array = sign_.get("merged", sign_.get("units", []))
	if not several.is_empty():
		return several.all(theirs)
	var hull = sign_.get("hull")
	if is_instance_valid(hull):
		return _is_theirs.call(hull)
	var men: Array = sign_.get("men", []).filter(func(m): return is_instance_valid(m))
	return not men.is_empty() and men.all(_is_theirs)


## Everything as the game had it.
func let_go() -> void:
	for x in _dressed.keys():
		if is_instance_valid(x):
			_undress(x)
	_dressed.clear()
	if is_instance_valid(_dots):
		_dots.queue_free()
	_dots = null
	_next = 0.0


func _undress(x) -> void:
	x.self_modulate = Color.WHITE
	if is_instance_valid(_dressed[x]):
		_dressed[x].queue_free()
	_dressed.erase(x)


# The game's colour for the second player of a side, unless a side of this battle has nearly the same one.
func _choose(g) -> void:
	var sides = _field.script("core/game.gd").get("TEAM_ACCENT")
	var players: GDScript = _field.script("core/player_colour.gd")
	var rows = players.get_script_constant_map().get("COLOURS") if players != null else null
	var all := []
	for row in rows if rows is Array else []:
		all.append_array(row)
	colour = pick(FRIENDS.filter(func(i): return i < all.size() and all[i] is Color).map(func(i): return all[i]),
		sides.slice(0, maxi(2, int(g.cfg.teams))) if sides is Array else [])


static func pick(from: Array, sides: Array) -> Color:
	var best := YELLOW
	var most := -1.0
	for c: Color in from:
		var room := INF
		for s: Color in sides:
			room = minf(room, Vector3(c.r - s.r, c.g - s.g, c.b - s.b).length())
		if room >= APART:
			return c
		if room > most:
			most = room
			best = c
	return best


func _on_the_map(g) -> void:
	if not _field._can(MAP_NEEDS) or not is_instance_valid(g.hud) or not is_instance_valid(g.hud._radar):
		return
	var map = g.hud._radar.radar
	if not is_instance_valid(map):
		return
	var which: int = _field.value("ui/rts_radar.gd", "Layer", "UNITS")
	if which < 0 or which >= map._layers.size():
		return
	if not is_instance_valid(_dots) or _dots.get_parent() != map._layers[which]:
		if is_instance_valid(_dots):
			_dots.queue_free()
		_dots = OurDots.new()
		_dots.map = map
		map._layers[which].add_child(_dots)
	_dots.colour = colour
	_dots.squads = map._friend_squads.filter(func(q): return is_instance_valid(q.get("ref")) and _nobody_in(q.ref))
	_dots.vehicles = map._friend_vehicles.filter(func(v): return is_instance_valid(v.get("ref")) and _is_theirs.call(v.ref))


func _nobody_in(squad) -> bool:
	var men: Array = squad.alive().map(func(b): return b.body).filter(func(m): return is_instance_valid(m))
	return not men.is_empty() and men.all(_is_theirs)


## So that the colour isn't the only sign of it.
class OurFrame extends Node2D:
	var _around := Rect2()
	var _colour := Color.WHITE

	func setup(around: Rect2, colour_: Color) -> void:
		_around = around
		_colour = colour_

	func _draw() -> void:
		draw_rect(_around.grow(-0.5), _colour, false, 1.5)


## Lies over the game's own points for these units, as large as they are.
class OurDots extends Control:
	var map
	var colour := Color.WHITE
	var squads := []
	var vehicles := []
	var _was := []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_seconds: float) -> void:
		var now := [map.size, map.expanded, map._view_center, map._view_zoom, map._ax_r, map._units_version, squads, vehicles, colour]
		if now != _was:
			_was = now
			queue_redraw()

	func _draw() -> void:
		var r := 3.6 if map.expanded else 2.7
		for q in squads:
			var at: Vector2 = map._world_to_map(q.pos)
			draw_circle(at, r + 1.1, Color(0.0, 0.0, 0.0, 0.72), true, -1.0, true)
			draw_circle(at, r, colour, true, -1.0, true)
		var k := 5.0 if map.expanded else 3.2
		for v in vehicles:
			var at: Vector2 = map._world_to_map(v.pos)
			var ahead: Vector2 = v.get("heading", Vector2.UP)
			ahead = map._dir_to_map(ahead.normalized() if ahead.length() > 0.1 else Vector2.UP)
			var aside := ahead.orthogonal() * k * 0.62
			var corners := PackedVector2Array([at + ahead * k, at - ahead * k * 0.72 + aside, at - ahead * k * 0.72 - aside, at + ahead * k])
			draw_colored_polygon(corners.slice(0, 3), colour.darkened(0.5))
			draw_polyline(corners, colour, 1.6, true)
