extends Control
## The picture of a scenario that brings none: a sketch made from its own places and groups.
##
## Only what the player may know beforehand is on it: places, routes and their own groups.
## Below it lies the land, if the maker drew it or this PC has seen the map (`land`). Otherwise there are height lines, always the
## same for the same scenario, which don't show the real ground.

const PAPER := Color(0.07, 0.1, 0.135)
const STEP := 16.0
const DIM := Color(0.4, 0.46, 0.54)         # the land, so that the sketch stands out on it
const CLOSEST := 1.4                       # pixels for a metre of land. Closer, there would be nothing but grass

var look: RefCounted
## Gives a little_map.gd, ready but for `scenario`, or null. Not set where there is none.
var land := Callable()
## `id` (text), `places` and `groups` as in a scenario file, `side` (the player's), `goals` (names of places), `map` as in the file.
## From a briefing: `drawings` as in the file, with `text` ready to show, and `spots` (names of places that get a number, in order).
var content := {}:
	set(value):
		content = value
		_lines.clear()
		queue_redraw()
var _lines := {}
var _land: Control            # little_map.gd
var _unknown: Control        # our box, where nothing is known about the map


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unknown = look.box_sign(true)
	_unknown.modulate.a = 0.5
	_unknown.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_unknown.offset_left = -55
	_unknown.offset_right = 55
	_unknown.offset_top = -55
	_unknown.offset_bottom = 55
	_unknown.hide()
	add_child(_unknown)
	if land.is_valid() and content.get("map") is Dictionary:
		_land = land.call()
	if _land != null:
		_land.scenario = {"map": content.map}
		_land.with_works = false
		_land.show_behind_parent = true
		_land.modulate = DIM
		_land.set_anchors_preset(Control.PRESET_FULL_RECT)
		_land.made.connect(queue_redraw)
		add_child(_land)
	resized.connect(func() -> void:
		_lines.clear()
		queue_redraw())


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	if _has_land():
		_grid()
		_draw_places()
		return
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	if _lines.is_empty():
		_lines = _heights()
	for level in _lines:
		if _lines[level].size() > 1:
			draw_multiline(_lines[level], Color(0.6, 0.77, 0.95, 0.2 if int(level) % 3 == 0 else 0.09), 1.0, true)
	_grid()
	_draw_places()


func _grid() -> void:
	for x in range(0, int(size.x), 80):
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.035))
	for y in range(0, int(size.y), 80):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.035))


func _has_land() -> bool:
	return _land != null and not _land.is_empty()


func _draw_places() -> void:
	var places: Dictionary = _table(content.get("places"))
	var groups: Dictionary = _table(content.get("groups"))
	var spots := {}
	var bounds := Rect2()
	for name in places:
		var place := _table(places[name])
		var line := PackedVector2Array()
		for raw in _list(place.get("path")).slice(0, 64):
			if _is_point(raw):
				line.append(Vector2(raw[0], raw[1]))
		if _is_point(place.get("at")):
			spots[name] = {at = Vector2(place.at[0], place.at[1]), wide = clampf(_number(place.get("radius")), 0, 5000), line = line}
		elif line.size() > 1:
			spots[name] = {at = line[0], wide = 0.0, line = line}
		else:
			continue
		for p in line if line.size() else [spots[name].at]:
			var around := Rect2(p, Vector2.ZERO).grow(spots[name].wide)
			bounds = around if bounds == Rect2() else bounds.merge(around)
	_unknown.visible = spots.is_empty() and not _has_land()
	if spots.is_empty():
		if _has_land():
			_land.show_at(Vector2.ZERO, minf(size.x, size.y) / _land.wide())
		return
	var room := size - Vector2(150, 110)
	var scale_by := minf(room.x / maxf(bounds.size.x, 60.0), room.y / maxf(bounds.size.y, 60.0))
	if _has_land():
		scale_by = minf(scale_by, CLOSEST)
		_land.show_at(bounds.get_center() + Vector2(0, 10) / scale_by, scale_by)
	var put := func(p: Vector2) -> Vector2: return (p - bounds.get_center()) * scale_by + size * 0.5 + Vector2(0, -10)

	for name in spots:
		if spots[name].line.size() > 1:
			var way := Curve2D.new()
			var points: PackedVector2Array = spots[name].line
			for i in points.size():
				var bend := Vector2.ZERO
				if i > 0 and i < points.size() - 1:
					bend = (points[i + 1] - points[i - 1]) * scale_by * 0.16
				way.add_point(put.call(points[i]), -bend, bend)
			var line := way.tessellate(4, 4)
			draw_polyline(line, Color(0.78, 0.84, 0.9, 0.2), 9.0, true)
			draw_polyline(line, Color(0.78, 0.84, 0.9, 0.5), 1.5, true)
	var goals := _list(content.get("goals"))
	for name in spots:
		if spots[name].wide <= 0.0:
			continue
		var at: Vector2 = put.call(spots[name].at)
		var wide := maxf(spots[name].wide * scale_by, 14.0)
		var tone: Color = look.GOLD if name in goals else look.SOFT
		draw_circle(at, wide, Color(tone, 0.1), true, -1, true)
		_dashes(at, wide, Color(tone, 0.85 if name in goals else 0.4))
	var here := {}
	for name in groups:
		var group := _table(groups[name])
		var place = group.get("at")
		if str(group.get("side")) == str(content.get("side")) and not group.get("waits", false) and place is String and spots.has(place):
			here[place] = here.get(place, 0) + 1
	for place in here:
		# Several groups at one place stand in rows of three.
		var count := mini(here[place], 9)
		for i in count:
			var in_row := mini(count - i / 3 * 3, 3)
			_group(put.call(spots[place].at) + Vector2((i % 3 - (in_row - 1) * 0.5) * 42.0, i / 3 * 30))
	for raw in _list(content.get("drawings")):
		_drawing(_table(raw), spots, put, scale_by)
	var numbers := _list(content.get("spots"))
	for i in numbers.size():
		if spots.has(numbers[i]):
			var up := clampf(spots[numbers[i]].wide * scale_by, 14.0, 400.0) + 16.0
			var at: Vector2 = put.call(spots[numbers[i]].at) - Vector2(0, up)
			draw_circle(at, 12.0, Color(PAPER, 0.95), true, -1, true)
			draw_arc(at, 12.0, 0, TAU, 28, look.GOLD, 1.6, true)
			draw_string(look.font(700), at + Vector2(-12, 5), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 24, 14, look.GOLD)


func _drawing(what: Dictionary, spots: Dictionary, put: Callable, scale_by: float) -> void:
	var tone: Color = {"blue": look.OURS, "red": look.THEIRS}.get(what.get("ink"), look.INK)
	var under := Vector2.ZERO
	var kind := str(what.get("draw", ""))
	if kind == "arrow":
		if not spots.has(what.get("from")) or not spots.has(what.get("to")):
			return
		var from: Vector2 = put.call(spots[what.from].at)
		var to: Vector2 = put.call(spots[what.to].at)
		var along := (to - from).normalized()
		# From edge to edge, so that it hides neither the place nor who stands there.
		if along == Vector2.ZERO:
			return
		if from.distance_to(to) > 90.0:
			from += along * minf(maxf(spots[what.from].wide * scale_by, 26.0), from.distance_to(to) * 0.3)
			to -= along * minf(maxf(spots[what.to].wide * scale_by, 14.0), from.distance_to(to) * 0.3)
		draw_line(from, to - along * 10.0, tone, 4.0, true)
		draw_colored_polygon(PackedVector2Array([to, to - along * 20.0 + along.orthogonal() * 9.0, to - along * 20.0 - along.orthogonal() * 9.0]), tone)
		under = (from + to) * 0.5
	elif spots.has(what.get("at")):
		under = put.call(spots[what.at].at)
		var wide := maxf(spots[what.at].wide * scale_by, 16.0)
		if kind == "circle":
			draw_arc(under, wide + 5.0, 0, TAU, 64, tone, 3.0, true)
		else:
			for d in [Vector2(14, 14), Vector2(14, -14)]:
				draw_line(under - d, under + d, tone, 4.0, true)
		under.y += wide
	else:
		return
	if str(what.get("text", "")) != "":
		var from := under + Vector2(-150, 28)
		draw_string_outline(look.font(600), from, str(what.text).left(60), HORIZONTAL_ALIGNMENT_CENTER, 300, 15, 8, PAPER)
		draw_string(look.font(600), from, str(what.text).left(60), HORIZONTAL_ALIGNMENT_CENTER, 300, 15, tone)


func _dashes(at: Vector2, wide: float, colour: Color) -> void:
	var count := clampi(int(wide * 0.45), 10, 60)
	for i in count:
		var from := TAU * i / count
		draw_arc(at, wide, from, from + TAU / count * 0.55, 5, colour, 1.6, true)


func _group(at: Vector2) -> void:
	var frame := Rect2(at - Vector2(17, 11), Vector2(34, 22))
	draw_rect(frame, Color(0.07, 0.1, 0.15, 0.95))
	draw_line(frame.position, frame.end, look.OURS, 1.4, true)
	draw_line(Vector2(frame.end.x, frame.position.y), Vector2(frame.position.x, frame.end.y), look.OURS, 1.4, true)
	draw_rect(frame, look.OURS, false, 1.8)


## Height lines through a made-up landscape: for each square, where each level crosses its edges.
func _heights() -> Dictionary:
	var noise := FastNoiseLite.new()
	noise.seed = hash(content.get("id", ""))
	noise.frequency = 0.0032
	noise.fractal_octaves = 3
	var wide := int(size.x / STEP) + 2
	var tall := int(size.y / STEP) + 2
	var height := PackedFloat32Array()
	for y in tall:
		for x in wide:
			height.append(noise.get_noise_2d(x * STEP, y * STEP) * 14.0)
	var out := {}
	for y in tall - 1:
		for x in wide - 1:
			var corner := [height[y * wide + x], height[y * wide + x + 1], height[(y + 1) * wide + x + 1], height[(y + 1) * wide + x]]
			for level in range(ceili(corner.min()), floori(corner.max()) + 1):
				var cut := PackedVector2Array()
				for i in 4:
					var a: float = corner[i]
					var b: float = corner[(i + 1) % 4]
					if (a < level) != (b < level):
						var ends := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
						cut.append((Vector2(x, y) + ends[i].lerp(ends[(i + 1) % 4], (level - a) / (b - a))) * STEP)
				if cut.size() >= 2:
					if not out.has(level):
						out[level] = PackedVector2Array()
					out[level].append_array(cut.slice(0, cut.size() / 2 * 2))
	return out if not out.is_empty() else {0: PackedVector2Array()}


# A scenario can hold anything where a list or number should be, so nothing is taken for granted.
static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _list(value: Variant) -> Array:
	return value if value is Array else []


static func _number(value: Variant) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else 0.0


static func _is_point(value: Variant) -> bool:
	return value is Array and value.size() == 2 and (value as Array).all(func(n: Variant) -> bool:
		return (n is float or n is int) and is_finite(n) and absf(n) < 100000.0)
