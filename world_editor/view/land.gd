extends RefCounted
## In the place of game/land.gd: shows the works, buildings and craters of a scenario in our own view, and what stands on it. It
## answers what the walk view asks about the ground. Whether something really fits, only the game can say.

const Scenery := preload("res://view/scenery.gd")
const Shapes := preload("res://view/shapes.gd")
const LAYERS := ["changes", "buildings", "props", "works", "craters"]
const FLOOR := 3.0
const EARTH := Color("6b5a44")
const DARK := Color("37302a")
const BAGS := Color("9c8b68")
const STEEL := Color("5b6064")
const CONCRETE := Color("9b9b97")
const NET := Color(0.36, 0.42, 0.28)
const DUG := {"trench": [1.7, 0.7], "comm_trench": [1.4, 0.5], "sap": [1.3, 0.35], "ditch": [4.0, 0.6]}     # how wide, and how high its earth lies
const MOST_POSTS := 400
const MOST_NAMES := 200

## Set by main.gd before the view opens.
var follows := true                      # drawn land shows at once, not only after the map was built again
var look_at_map := Callable()            # () -> {"survey", "guesses"}, what the land looks like now
var things := Callable()                 # () -> the groups and places of the mission, as the map draws them
var named := true                        # the window writes them itself while the mission is worked on
var _names: Node3D
var name_of := Callable()                # id -> what people call it
var side_colour := Callable()            # side -> Color
var units_of := Callable()               # id of a group -> {"men", "vehicles"}

var field: Node
var map_data: RefCounted
var scenery: Node3D

var _parts := {}                         # id -> Node3D
var _entries := {}                       # id -> the entry that was built
var _people: Node3D


func setup(field_: Node, map_data_: RefCounted, _houses: RefCounted = null, _props: RefCounted = null) -> void:
	field = field_
	map_data = map_data_


func missing() -> Array:
	return []


func missing_for_looking() -> Array:
	return []


# --- Building

func lay(map: Dictionary, _teams: Dictionary, _each := Callable()) -> Array:
	give_back()
	build_land()
	var out := []
	_take_houses(map.get("changes"))
	for layer in LAYERS:
		var all: Variant = map.get(layer)
		for n in all if all is Dictionary else {}:
			if all[n] is Dictionary:
				out.append(_put(layer + "." + str(n), all[n]))
	_fell_trees()
	show_people()
	return out


## The land alone, also when it was changed. Works and buildings stand on it, so they are put up again.
func build_land() -> void:
	var now: Dictionary = look_at_map.call()
	if is_instance_valid(scenery):
		scenery.free()
	scenery = Scenery.new()
	scenery.map_data = map_data
	field.add_child(scenery)
	scenery.relief = now.get("relief")
	scenery.fords = now.get("fords", [])
	scenery.build(now.survey, now.guesses)
	field.arena.half = scenery.half
	var all := _entries
	_take_houses(all)
	_parts = {}
	_entries = {}
	for id in all:
		_put(id, all[id])
	_fell_trees()


func change(entries: Dictionary, _teams: Dictionary) -> Array:
	var out := []
	var changes := {}
	for id in _entries.keys() + entries.keys():
		if id.begins_with("changes."):
			changes[id] = entries.get(id, _entries.get(id))
	_take_houses(changes)
	for id in entries:
		_take(id)
		out.append(_put(id, entries[id]) if entries[id] is Dictionary else {"id": id, "state": "there", "why": ""})
	if entries.keys().any(func(id: String) -> bool: return id.begins_with("props.") or id.begins_with("buildings.")):
		_fell_trees()
	return out


# As in the game: none inside a clearing, none under a bridge, and none where a house was put.
func _fell_trees() -> void:
	var outlines := []
	var boxes := []
	for id: String in _entries:
		var entry: Dictionary = _entries[id]
		if id.begins_with("props.") and str(entry.get("kind")) == "clearing":
			var line: PackedVector2Array = map_data.points_of("props", entry)
			if line.size() > 2:
				outlines.append(line)
		elif id.begins_with("props.") and map_data.about("props", entry).get("crosses", false):
			var ends: PackedVector2Array = map_data.points_of("props", entry)
			if ends.size() == 2 and ends[0].distance_to(ends[1]) > 14.0:
				outlines.append(Geometry2D.offset_polyline(ends, 5.0, Geometry2D.JOIN_SQUARE, Geometry2D.END_BUTT)[0])
		elif id.begins_with("buildings.") and map_data.is_point(entry.get("at")):
			boxes.append(map_data.footprint(entry).grow(1.5))
	scenery.fell(outlines, boxes)


## As in game/land.gd: what doesn't stand here as this map says.
func unlike(map: Dictionary) -> Array:
	var said := {}
	for layer in LAYERS:
		if map.get(layer) is Dictionary:
			for n in map[layer]:
				if map[layer][n] is Dictionary:
					said[layer + "." + str(n)] = map[layer][n]
	return _entries.keys().filter(func(id: String) -> bool: return not said.has(id)) \
		+ said.keys().filter(func(id: String) -> bool: return _entries.get(id) != said[id])


# Houses of the map that the scenario takes away. All sorts of things may be among the entries.
func _take_houses(all: Variant) -> void:
	var spots := []
	for e in all.values() if all is Dictionary else []:
		if e is Dictionary and e.get("gone") is bool and e.gone and map_data.is_point(e.get("at")):
			spots.append(map_data.point(e.at))
	scenery.without(spots)


## As in game/land.gd. Here building anew costs nothing.
func carry(id: String, entry: Variant) -> String:
	if not id.begins_with("buildings.") or not entry is Dictionary or not _parts.has(id):
		return ""
	_take(id)
	_put(id, entry)
	return "moved"


func give_back() -> void:
	if is_instance_valid(scenery):
		scenery.queue_free()
	scenery = null
	_people = null
	_parts = {}
	_entries = {}


func _take(id: String) -> void:
	if _parts.has(id) and is_instance_valid(_parts[id]):
		_parts[id].queue_free()
	_parts.erase(id)
	_entries.erase(id)


# An entry without what is of the wrong kind, because a file can be damaged. The check names it, and here the usual counts.
static func _tidy(entry: Dictionary) -> Dictionary:
	var out := entry.duplicate()
	for key: String in ["rows", "tall", "damage", "floors", "slot"]:
		if out.has(key) and not (out[key] is int or out[key] is float):
			out.erase(key)
	for key: String in ["kind", "look"]:
		if out.has(key) and not out[key] is String:
			out.erase(key)
	if out.has("burnt") and not out.burnt is bool:
		out.erase("burnt")
	return out


func _put(id: String, entry: Dictionary) -> Dictionary:
	var parts: Array = map_data.split(id)
	_entries[id] = entry.duplicate(true)
	entry = _tidy(entry)
	var s := Shapes.new()
	s.ground = ground_at
	match parts[0]:
		"works":
			_work(s, entry)
		"buildings":
			scenery.building(s, entry, scenery._look.roof)
			for part in map_data.yard_of(entry):
				_prop(s, part)
		"craters":
			if map_data.is_point(entry.get("at")):
				var r: float = map_data.width_of("craters", entry) * 0.5
				s.disc(map_data.point(entry.at), r, 0.14, DARK)
				s.ring(map_data.point(entry.at), r, 0.9, 0.3, EARTH)
		"props":
			_prop(s, entry)
		"changes":
			_mark_change(s, entry)
	var made: MeshInstance3D = s.instance()
	scenery.add_child(made)
	_parts[id] = made
	var why := fits(parts[0], entry)
	return {"id": id, "state": "there" if why == "" else "refused", "why": why}


# The house itself is part of the land. A red cap says that it will be damaged.
func _mark_change(s: RefCounted, entry: Dictionary) -> void:
	if not map_data.is_point(entry.get("at")) or entry.get("gone") is bool and entry.gone:
		return
	var house: Dictionary = scenery.house_at(map_data.point(entry.at))
	if house.is_empty():
		return s.disc(map_data.point(entry.at), 2.0, 0.3, Color("b5503c"))
	var box: Rect2 = map_data.footprint(house)
	var tall := height_of(house) + 0.5
	s.box(Transform3D(Basis(), s.on(box.get_center(), tall)), Vector3(box.size.x + 0.6, 0.5, box.size.y + 0.6), Color("b5503c"))


func _work(s: RefCounted, entry: Dictionary) -> void:
	var kind := str(entry.get("kind", ""))
	var line: PackedVector2Array = map_data.points_of("works", entry)
	if line.is_empty():
		return
	var at := line[0]
	var way: Vector2 = map_data.direction(map_data.facing_of(entry))
	var turned := Transform3D(Basis(Vector3.UP, -way.angle()), s.on(at))           # x is to the front
	if DUG.has(kind):
		var wide: float = DUG[kind][0]
		s.band(line, wide, 0.3, DARK)
		for side: float in [-1.0, 1.0]:
			s.ridge(line, side * (wide * 0.5 + 0.5), 1.1, DUG[kind][1], EARTH)
		return
	match kind:
		"wire":
			for p in _posts(line, 3.0):
				s.box(Transform3D(Basis(), s.on(p, 0.55)), Vector3(0.12, 1.1, 0.12), DARK)
			for up: float in [0.35, 0.7, 1.0]:
				s.band(line, 0.09, up, STEEL)
			s.band(line, 1.2, 0.16, STEEL.lightened(0.15))
		"mines":
			var rows := clampi(int(entry.get("rows", 2)), 1, 5)
			for p in _posts(line, map_data.MINE_ROW):
				for row in rows:
					s.disc(p - way * row * map_data.MINE_ROW, 0.45, 0.28, Color("8a4035"))
		"tank_traps":
			for p in _posts(line, 3.0):
				for turn in 3:
					s.box(Transform3D(Basis(Vector3.UP, turn * TAU / 3.0) * Basis(Vector3.BACK, 0.9), s.on(p, 0.7)), Vector3(1.9, 0.16, 0.16), STEEL)
		"wall":
			for i in range(1, line.size()):
				var middle := (line[i - 1] + line[i]) * 0.5
				s.box(Transform3D(Basis(Vector3.UP, -(line[i] - line[i - 1]).angle()), s.on(middle, 0.6)), Vector3(line[i - 1].distance_to(line[i]) + 0.4, 1.2, 0.6), CONCRETE)
		"net":
			s.band(line, 4.0, 2.2, NET)
			for p in _posts(line, 6.0):
				s.box(Transform3D(Basis(), s.on(p, 1.1)), Vector3(0.12, 2.2, 0.12), DARK)
		"foxhole":
			s.disc(at, 0.9, 0.3, DARK)
			s.ring(at, 1.3, 0.7, 0.45, EARTH)
		"dugout":
			s.box(turned.translated_local(Vector3(0, 0.6, 0)), Vector3(4, 1.2, 4), EARTH)
			s.box(turned.translated_local(Vector3(2.02, 0.5, 0)), Vector3(0.1, 1.0, 1.4), DARK)
		"gun_nest":
			s.ring(at, 1.5, 0.8, 0.9, BAGS, way.angle() - 1.9, way.angle() + 1.9)
			s.box(turned.translated_local(Vector3(0.9, 1.0, 0)), Vector3(1.5, 0.12, 0.12), DARK)
		"sandbags":
			s.box(turned.translated_local(Vector3(0, 0.4, 0)), Vector3(0.7, 0.8, 3.0), BAGS)


# Plain shapes for what the game shows with its own trees and cars.
func _prop(s: RefCounted, entry: Dictionary) -> void:
	var line: PackedVector2Array = map_data.points_of("props", entry)
	if line.is_empty():
		return
	var at := line[0]
	var leaves := Color("5f7a45")
	match str(entry.get("kind")):
		"tree":
			var tall := clampf(float(entry.get("tall", 8.0)), 3.0, 14.0)
			s.box(Transform3D(Basis(), s.on(at, tall * 0.2)), Vector3(0.4, tall * 0.4, 0.4), Color("6a543d"))
			for turn in 3:
				s.box(Transform3D(Basis(Vector3.UP, turn * TAU / 12.0), s.on(at, tall * 0.65)), Vector3(tall * 0.42, tall * 0.7 - turn * 0.5, tall * 0.42), leaves.darkened(turn * 0.06))
		"bush":
			s.box(Transform3D(Basis(Vector3.UP, 0.4), s.on(at, 0.6)), Vector3(1.7, 1.2, 1.7), leaves)
		"clearing":
			for i in line.size():
				s.band(PackedVector2Array([line[i], line[(i + 1) % line.size()]]), 0.6, 0.06, leaves.lightened(0.3))
		"hedge":
			for p in _posts(line, 1.3):
				s.box(Transform3D(Basis(Vector3.UP, p.x), s.on(p, 0.7)), Vector3(1.6, 1.4, 1.6), leaves)
		"bridge", "causeway":
			_span(s, entry, line)
		"stone_wall", "fence":
			var stone: bool = entry.kind == "stone_wall"
			var tall := clampf(float(entry.get("tall", 1.1 if stone else 1.7)), 0.8, 2.5)
			for i in range(1, line.size()):
				s.box(Transform3D(Basis(Vector3.UP, -(line[i] - line[i - 1]).angle()), s.on((line[i - 1] + line[i]) * 0.5, tall * 0.5)),
					Vector3(line[i - 1].distance_to(line[i]) + 0.1, tall, 0.5 if stone else 0.12), CONCRETE if stone else Color("6d5a45"))
		"car", "truck":
			var truck: bool = entry.kind == "truck"
			var turned := Transform3D(Basis(Vector3.UP, -map_data.direction(map_data.facing_of(entry)).angle()), s.on(at))
			var paint := Color("4a443e") if entry.get("burnt") is bool and entry.burnt else Color("5c6b4c") if truck else Color("8a4a40")
			s.box(turned.translated_local(Vector3(0, 0.7, 0)), Vector3(7.2 if truck else 4.5, 0.9, 2.5 if truck else 1.8), paint)
			s.box(turned.translated_local(Vector3(-1.0 if truck else -0.2, 1.7 if truck else 1.3, 0)), Vector3(4.6 if truck else 2.4, 1.5 if truck else 0.6, 2.4 if truck else 1.6), paint.darkened(0.15))
		"bale":
			s.box(Transform3D(Basis(Vector3.UP, 0.5), s.on(at, 0.7)), Vector3(1.4, 1.4, 1.3), Color("c0a964"))
		"crates":
			for x: float in [-0.53, 0.53]:
				s.box(Transform3D(Basis(), s.on(at + Vector2(x, 0.0), 0.5)), Vector3.ONE, Color("8a7048"))
			s.box(Transform3D(Basis(Vector3.UP, 0.2), s.on(at, 1.4)), Vector3.ONE * 0.8, Color("8a7048"))


# It lies level with the plain, whatever is below it.
func _span(s: RefCounted, entry: Dictionary, line: PackedVector2Array) -> void:
	if line.size() < 2 or line[0].distance_to(line[1]) < 14.0:
		return
	var way := (line[1] - line[0]).normalized()
	var long := line[0].distance_to(line[1])
	var middle := (line[0] + line[1]) * 0.5
	var turned := Transform3D(Basis(Vector3.UP, -way.angle()), Vector3(middle.x, 0.0, middle.y))
	if entry.kind == "causeway":
		s.box(turned.translated_local(Vector3(0, -1.4, 0)), Vector3(long, 3.2, 8.8), EARTH)
		s.box(turned.translated_local(Vector3(0, -2.2, 0)), Vector3(long - 12.0, 2.8, 13.0), EARTH.darkened(0.1))
		return
	var stone := Color("a59a86") if entry.get("look") != "concrete" else CONCRETE
	s.box(turned.translated_local(Vector3(0, -0.2, 0)), Vector3(long, 0.8, 7.6), stone.darkened(0.12))
	for side: float in [-1.0, 1.0]:
		s.box(turned.translated_local(Vector3(0, 0.65, side * 3.95)), Vector3(long - 9.0, 0.95, 0.45), stone)
	var piers := maxi(1, roundi((long - 14.0) / 10.0))
	for i in range(1, piers):
		s.box(turned.translated_local(Vector3((float(i) / piers - 0.5) * (long - 14.0), -2.8, 0)), Vector3(1.6, 5.0, 7.8), stone.darkened(0.2))


static func _posts(line: PackedVector2Array, step: float) -> Array:
	var out := []
	var rest := 0.0
	for i in range(1, line.size()):
		var long := line[i - 1].distance_to(line[i])
		while rest <= long and long > 0.0 and out.size() < MOST_POSTS:
			out.append(line[i - 1].lerp(line[i], rest / long))
			rest += step
		rest -= long
	return out


# --- The mission: only to be seen here

func show_names(on: bool) -> void:
	named = on
	if is_instance_valid(_names):
		_names.visible = on


func show_people() -> void:
	if not is_instance_valid(scenery):
		return
	if is_instance_valid(_people):
		_people.queue_free()
	_people = Node3D.new()
	_names = Node3D.new()
	_names.visible = named
	_people.add_child(_names)
	scenery.add_child(_people)
	var s := Shapes.new()
	s.ground = ground_at
	var names := 0
	for thing in things.call():
		var entry := _tidy(thing[2])
		var line: PackedVector2Array = map_data.points_of(thing[1], entry)
		if line.is_empty():
			continue
		var at := line[0]
		if thing[1] == "groups":
			var side := int(entry.get("slot", 0))
			at += Vector2(ceilf(side / 2.0) * (1.0 if side % 2 == 1 else -1.0) * 14.0, 0.0)
			_group(s, thing[0], entry, at)
		elif entry.has("path"):
			s.band(line, 0.7, 0.4, Color("e0b85a"))
		else:
			var r: float = map_data.width_of("places", entry) * 0.5
			var ring := PackedVector2Array()
			for i in 41:
				ring.append(at + Vector2.from_angle(TAU * i / 40.0) * r)
			s.band(ring, 0.6, 0.4, Color("e0b85a"))
		if names < MOST_NAMES:
			names += 1
			_name(str(name_of.call(thing[0])), at, 5.0, thing[1] == "groups")
	_people.add_child(s.instance())
	_seen_from = Transform3D()


## Keeps the names apart as seen from here: one that would lie on another goes below it, and one without room there stays away
## until the camera is closer. Groups come first. To be called in every frame; it works only when the camera has moved.
func part_names(camera: Camera3D) -> void:
	if camera == null or not named or not is_instance_valid(_names) or camera.global_transform.is_equal_approx(_seen_from):
		return
	_seen_from = camera.global_transform
	var window: Vector2 = camera.get_viewport().get_visible_rect().size
	# How large one of the font's own pixels comes out.
	var one := NAME_PIXEL * window.y * 0.5 / tan(deg_to_rad(camera.fov * 0.5))
	var taken: Array[Rect2] = []
	for first: bool in [true, false]:
		for made: Label3D in _names.get_children():
			if made.get_meta("first") != first:
				continue
			made.visible = false
			if camera.is_position_behind(made.global_position):
				continue
			var at := camera.unproject_position(made.global_position)
			if not Rect2(Vector2.ZERO, window).grow(200.0).has_point(at):
				continue
			var size: Vector2 = made.get_meta("size") * one
			for down in LINES_DOWN:
				var box := Rect2(at - size * 0.5 + Vector2(0.0, down * NAME_LINE * one), size)
				if not taken.any(box.intersects):
					taken.append(box)
					made.offset.y = -NAME_LINE * down
					made.visible = true
					break

const NAME_PIXEL := 0.0011
const NAME_LINE := 24.0              # of the font's own pixels
const LINES_DOWN := 4
var _seen_from := Transform3D()


func _name(text: String, at: Vector2, up: float, first: bool) -> void:
	var made := Label3D.new()
	made.text = text.left(40)
	made.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	made.fixed_size = true
	made.pixel_size = NAME_PIXEL
	made.font_size = 20
	made.outline_size = 7
	made.set_meta("first", first)
	made.set_meta("size", Vector2(ThemeDB.fallback_font.get_string_size(made.text, HORIZONTAL_ALIGNMENT_LEFT, -1, made.font_size).x + 6.0, NAME_LINE - 2.0))
	made.no_depth_test = true
	made.position = Vector3(at.x, ground_at(at) + up, at.y)
	_names.add_child(made)


# Men in rows of four behind their first one, vehicles beside each other in front.
func _group(s: RefCounted, id: String, entry: Dictionary, at: Vector2) -> void:
	var count: Dictionary = units_of.call(id)
	var colour: Color = side_colour.call(entry.get("side"))
	var way: Vector2 = map_data.direction(map_data.facing_of(entry))
	var turn := Basis(Vector3.UP, -way.angle())
	for i in count.vehicles:
		var p: Vector2 = at + way.orthogonal() * (i - (count.vehicles - 1) * 0.5) * 6.0 + way * 5.0
		s.box(Transform3D(turn, s.on(p, 1.0)), Vector3(6.0, 1.5, 3.0), colour.darkened(0.35))
		s.box(Transform3D(turn, s.on(p, 2.1)), Vector3(2.6, 0.8, 2.0), colour.darkened(0.2))
	for i in count.men:
		var p: Vector2 = at + way.orthogonal() * ((i % 4) - 1.5) * 1.6 - way * (i / 4) * 1.8
		s.box(Transform3D(turn, s.on(p, 0.75)), Vector3(0.35, 1.5, 0.55), colour)
		s.box(Transform3D(turn, s.on(p, 1.65)), Vector3(0.28, 0.3, 0.28), colour.lightened(0.3))


# --- Questions of the walk view

func ground_at(p: Vector2) -> float:
	return scenery.ground_at(p) if is_instance_valid(scenery) else 0.0


func ground_on_ray(from: Vector3, way: Vector3) -> Vector3:
	return scenery.ground_on_ray(from, way) if is_instance_valid(scenery) else Vector3.INF


func follow(_p: Vector2, _wide: float) -> void:
	pass


func see_from(_camera: Vector3, _tall: float, _down := 0.0) -> void:
	pass


func see_as_before() -> void:
	pass


func house_at(p: Vector2) -> Dictionary:
	var house: Dictionary = scenery.house_at(p) if is_instance_valid(scenery) else {}
	return {"at": house.at, "size": house.size, "facing": house.get("facing", 0), "kind": house.get("kind", "house"), "floors": house.get("floors", 1)} if not house.is_empty() else {}


func is_same_house(a: Vector2, b: Vector2) -> bool:
	var one := house_at(a)
	return a.distance_to(b) < 2.0 or not one.is_empty() and one == house_at(b)


## "" if nothing speaks against it here. The game may still say no.
func fits(layer: String, entry: Dictionary) -> String:
	var most: float = field.arena.half - 6.0
	for p: Vector2 in map_data.points_of(layer, entry):
		if absf(p.x) > most or absf(p.y) > most:
			return "This is too close to the edge of the map."
	if layer == "buildings" and is_instance_valid(scenery):
		var box: Rect2 = map_data.footprint(entry)
		for house in scenery.houses:
			if box.intersects(map_data.footprint(house.merged({"kind": "house"}, false))):
				return "There is a building of the map in the way."
	return ""


static func height_of(entry: Dictionary) -> float:
	entry = _tidy(entry)
	if int(entry.get("damage", 0)) >= 100:
		return 2.0
	if entry.get("kind") == "church":
		return 13.0
	return FLOOR * clampi(int(entry.get("floors", 1)), 1, 16) + (0.0 if entry.get("kind") == "block" else 3.0)
