extends Control
## The picture of a scenario that brings none: a sketch made from its own places and groups.
##
## Only what the player may know beforehand is on it: places, routes and their own groups.
## Below it lies the land, if the maker drew it or this PC has seen the map (`land`). Otherwise there are height lines, always the
## same for the same scenario, which don't show the real ground.

const PAPER := Color(0.07, 0.1, 0.135)
const STEP := 16.0
# The land in the colours of the sketch, whatever ground it is: what is as bright as the ground becomes paper, all else a light line or
# surface on it. Water stays blue.
const AS_SKETCH := "shader_type canvas_item;
uniform vec3 paper;
uniform vec3 ground;
uniform vec3 ink;
uniform vec3 water;
void fragment() {
	const vec3 WEIGHT = vec3(0.3, 0.59, 0.11);
	float other = abs(dot(ground, WEIGHT) - dot(COLOR.rgb, WEIGHT));
	float blue = smoothstep(0.06, 0.16, (COLOR.b - COLOR.r) - (ground.b - ground.r));
	COLOR.rgb = mix(mix(paper, ink, clamp(other * 0.75, 0.0, 0.55)), water, blue);
}"
const WATER := Color(0.13, 0.27, 0.4)
const MOST_SIGNS := 3                        # for the groups at one place. More are counted
const CLOSE := 46.0                         # pixels: closer groups share a row of signs, or they would hide what is there
const CLOSEST := 1.4                       # pixels for a metre of land. Closer, there would be nothing but grass

var look: RefCounted
## Gives a little_map.gd, ready but for `scenario`, or null. Not set where there is none.
var land := Callable()
## `id` (text), `places` and `groups` as in a scenario file, `side` and `seat` (the player's), `goals` (names of places), `names` (what stands at a place, ready to show), `map` as in the file.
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
		_land.made.connect(_land_is_made)
		_land.show_behind_parent = true
		_land.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_land)
	resized.connect(func() -> void:
		_lines.clear()
		queue_redraw())


func _land_is_made() -> void:
	if _has_land():
		var shader := Shader.new()
		shader.code = AS_SKETCH
		var drawn := ShaderMaterial.new()
		drawn.shader = shader
		var tones := {"paper": PAPER, "ground": _land.map.symbols.paper(), "ink": Color(0.6, 0.77, 0.95), "water": WATER}
		for tone in tones:
			drawn.set_shader_parameter(tone, Vector3(tones[tone].r, tones[tone].g, tones[tone].b))
		_land.map.material = drawn
		for part in _land.map.find_children("*", "CanvasItem", true, false):
			part.use_parent_material = true
	queue_redraw()


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	if not _has_land():
		draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	elif _land.knows_land():
		_grid()
		_draw_places()
		return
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
	# Somebody who builds a scenario puts groups down anywhere, not only at places.
	var standing := {}
	for name in groups:
		var at: Variant = _table(groups[name]).get("at")
		if standing.size() < 60 and _is_ours(_table(groups[name])) and _is_point(at):
			standing[name] = Vector2(at[0], at[1])
			var around := Rect2(standing[name], Vector2.ZERO).grow(20.0)
			bounds = around if bounds == Rect2() else bounds.merge(around)
	_unknown.visible = spots.is_empty() and standing.is_empty() and not _has_land()
	if spots.is_empty() and standing.is_empty():
		if _has_land():
			_land.show_at(Vector2.ZERO, minf(size.x, size.y) / _land.wide())
		return
	var room := (size - Vector2(150, 110)).max(size * 0.4)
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
	var names := _table(content.get("names"))
	for name in spots:
		# Where somebody only starts, their sign is enough.
		if spots[name].wide <= 0.0 or not (name in goals or name in content.get("spots", []) or names.has(name)):
			continue
		var at: Vector2 = put.call(spots[name].at)
		var wide := maxf(spots[name].wide * scale_by, 14.0)
		var tone: Color = look.GOLD if name in goals else look.SOFT
		draw_circle(at, wide, Color(tone, 0.1), true, -1, true)
		_dashes(at, wide, Color(tone, 0.85 if name in goals else 0.4))
	var here := []                   # {at, own, count}: who starts side by side is one row of signs
	for name in groups if size.y > 110.0 else {}:          # in a flat picture they would cover everything
		var group := _table(groups[name])
		var place = group.get("at")
		if _is_ours(group) and (standing.has(name) or place is String and spots.has(place)):
			# Whoever leads them is a sign that is filled, friends are only an outline.
			# What the story leads belongs to nobody, apart from the men of a role, who are handed over later.
			var of := str(group.get("seat", ""))
			var mine: Array = _list(content.get("leads")) if content.has("leads") else [content.get("seat", of)]
			var own: bool = of in mine and str(group.get("owner", "")) != "ai" if of != "" else not group.has("owner") and (str(content.get("seat", "")) == "" or group.get("players") == true)
			var at: Vector2 = put.call(standing[name] if standing.has(name) else spots[place].at)
			var near := here.filter(func(h: Dictionary) -> bool: return h.own == own and h.at.distance_to(at) < CLOSE)
			if near.is_empty():
				here.append({at = at, own = own, count = 1})
			else:
				near[0].at += (at - near[0].at) / (near[0].count + 1.0)
				near[0].count += 1
	var signs: Array = here.map(func(h: Dictionary) -> Rect2:
		var wide: float = 42.0 * h.count if h.count <= MOST_SIGNS else 74.0
		return Rect2(h.at - Vector2(wide, 28) * 0.5, Vector2(wide, 28)))
	var numbers := _list(content.get("spots")).filter(func(name: Variant) -> bool: return spots.has(name))
	var dot: float = look.px(14) * 0.86                # half as wide as the ring around a number
	for name in numbers:
		signs.append(Rect2(put.call(spots[name].at) - Vector2(dot + 1.0, clampf(spots[name].wide * scale_by, 14.0, 400.0) + 5.0 + dot * 2.0), Vector2.ONE * (dot * 2.0 + 2.0)))
	signs = _apart(signs)
	for n in here.size():
		var count: int = here[n].count
		var left: Vector2 = signs[n].position + Vector2(21, 14)
		for i in count if count <= MOST_SIGNS else 1:
			_group(left + Vector2(i * 42.0, 0), here[n].own)
		if count > MOST_SIGNS:
			draw_string_outline(look.font(700), left + Vector2(22, 6), "×%d" % count, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(16), 8, PAPER)
			draw_string(look.font(700), left + Vector2(22, 6), "×%d" % count, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(16), look.OURS)
	for raw in _list(content.get("drawings")):
		_drawing(_table(raw), spots, put, scale_by)
	for i in numbers.size():
		var at: Vector2 = signs[here.size() + i].get_center()
		draw_circle(at, dot, Color(PAPER, 0.95), true, -1, true)
		draw_arc(at, dot, 0, TAU, 28, look.GOLD, 1.6, true)
		draw_string(look.font(700), at + Vector2(-dot, look.px(14) * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, dot * 2.0, look.px(14), look.GOLD)
	_names(names, spots, put, scale_by, signs)
	if not here.is_empty():
		_legend(here.any(func(h: Dictionary) -> bool: return h.own), here.any(func(h: Dictionary) -> bool: return not h.own),
			spots.keys().any(func(name: Variant) -> bool: return name in goals and spots[name].wide > 0.0))


# Whoever is there from the start on the player's side.
func _is_ours(group: Dictionary) -> bool:
	return str(group.get("side")) == str(content.get("side")) and not group.get("waits", false)


# What stands at the places, as on the map in battle. A name without room stays away.
func _names(names: Dictionary, spots: Dictionary, put: Callable, scale_by: float, taken: Array) -> void:
	var high: int = look.px(14)
	# The briefing's own words at a place are there already.
	var written := _list(content.get("drawings")).filter(func(d: Variant) -> bool: return str(_table(d).get("text", "")) != "").map(func(d: Dictionary) -> Variant: return d.get("at"))
	taken = taken.duplicate()
	taken.append(Rect2(0, size.y - 26 - high, size.x * 0.5, 26 + high))          # what the signs mean
	for name in names:
		if not spots.has(name) or name in written:
			continue
		var text := str(names[name]).left(40)
		var wide: float = look.font(600).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x
		var at: Vector2 = put.call(spots[name].at)
		var away := maxf(spots[name].wide * scale_by, 14.0)
		for middle in [at + Vector2(0, away + high), at - Vector2(0, away + high * 0.8), at + Vector2(away + 10 + wide * 0.5, 0), at - Vector2(away + 10 + wide * 0.5, 0)]:
			var box := Rect2(middle - Vector2(wide * 0.5 + 4, high * 0.7), Vector2(wide + 8, high * 1.4))
			if Rect2(Vector2.ZERO, size).encloses(box) and not taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
				taken.append(box)
				var from := Vector2(box.position.x + 4, middle.y + high * 0.36)
				draw_string_outline(look.font(600), from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, 8, PAPER)
				draw_string(look.font(600), from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, look.INK)
				break


# What the signs mean, at the bottom.
func _legend(own: bool, friends: bool, goal: bool) -> void:
	var high: int = look.px(13)
	var at := Vector2(16, size.y - 14 - high * 0.4)
	for part in [["own", own], ["friends", friends], ["goal", goal]]:
		if not part[1]:
			continue
		var text: String = look.say("plan." + part[0])
		var wide: float = look.font(560).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x
		if at.x + 34 + wide > size.x - 12:
			return
		if part[0] == "goal":
			_dashes(at + Vector2(12, 0), 8.0, look.GOLD)
		else:
			_group(at + Vector2(12, 0), part[0] == "own", 0.7)
		draw_string_outline(look.font(560), at + Vector2(32, high * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, 6, PAPER)
		draw_string(look.font(560), at + Vector2(32, high * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, look.SOFT)
		at.x += wide + 60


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
		# Whole, and inside the picture, however large the player has the text.
		var text := str(what.text).left(60)
		var high: int = look.px(15)
		var wide: float = look.font(600).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x
		var from := under + Vector2(-wide * 0.5, 13 + high)
		from.x = clampf(from.x, 6.0, maxf(size.x - wide - 6.0, 6.0))
		from.y = minf(from.y, size.y - high * 0.4 - 4.0)
		draw_string_outline(look.font(600), from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, 8, PAPER)
		draw_string(look.font(600), from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, tone)


# Signs of places that lie close together, moved until none covers another.
static func _apart(signs: Array) -> Array:
	for turn in 12:
		var moved := false
		for i in signs.size():
			for j in i:
				var both: Rect2 = signs[i].grow(3.0).intersection(signs[j].grow(3.0))
				if both.size.x <= 0.0 or both.size.y <= 0.0:
					continue
				moved = true
				# The shorter way, half of it for each. Exactly on one another, one goes up and one down.
				var way: Vector2 = signs[i].get_center() - signs[j].get_center()
				var step := Vector2(both.size.x * (1.0 if way.x > 0.0 else -1.0), 0) if both.size.x < both.size.y else Vector2(0, both.size.y * (1.0 if way.y >= 0.0 else -1.0))
				signs[i].position += step * 0.5
				signs[j].position -= step * 0.5
		if not moved:
			break
	return signs


func _dashes(at: Vector2, wide: float, colour: Color) -> void:
	var count := clampi(int(wide * 0.45), 10, 60)
	for i in count:
		var from := TAU * i / count
		draw_arc(at, wide, from, from + TAU / count * 0.55, 5, colour, 1.6, true)


func _group(at: Vector2, own: bool, big := 1.0) -> void:
	var frame := Rect2(at - Vector2(17, 11) * big, Vector2(34, 22) * big)
	# Friends are darker and thinner, too, so that one's own men stand out among many.
	var line: Color = look.OURS if own else look.OURS.darkened(0.42)
	draw_rect(frame, look.OURS if own else Color(0.07, 0.1, 0.15, 0.95))
	var inside: Color = PAPER if own else line
	draw_line(frame.position, frame.end, inside, 1.4, true)
	draw_line(Vector2(frame.end.x, frame.position.y), Vector2(frame.position.x, frame.end.y), inside, 1.4, true)
	draw_rect(frame, line, false, 1.8 if own else 1.4)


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
