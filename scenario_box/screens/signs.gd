extends CanvasLayer
## What stands on the battlefield itself while a battle runs: the names above people of the story, and signs at places
## for goals, for words on the map and for "look here". Which names, and for whom, comes from the game layer as `sign`.
## Where somebody is, `where` is asked in every frame, on the player's own computer. A place stays where it was put.

const HEAD := 2.3            # metres above the ground
const NEAR := 60.0           # from here on a sign gets smaller, until it is FAR away
const FAR := 260.0
const SMALLEST := 0.8
const JUMP := 12.0           # metres. Whoever moves further at once didn't walk, so the sign jumps as well
const WIDEST := 280.0
const GAP := 3.0
const ASIDE := 90.0          # of the game's signs only those as near as this, in pixels, count for one of ours
const CLIMB := 110.0
const POLE := 34.0           # how high the sign of a place stands above it
const MOST_PLACES := 100     # signs at places. Then the oldest goes, or a host could fill the screens of others without end
const INSIDE := Rect2(0.14, 0.18, 0.61, 0.52)     # part of the window in which a sign that leads somewhere stays, clear of the panels, ours and the game's

var look: RefCounted
## ("person", name) -> [x, y, z], or null while there is nobody.
var where: Callable
## What lies there already and isn't ours, as a list of Rect2: the signs of Gods Eye View. May be empty.
var others: Callable
## The same for the game's own signs of units, which lie above ours. There can be many of them.
var marks: Callable
var goals_left := false      # the list of goals stands at the left (`at_left` in talk.gd)

var _signs := {}             # name, or [kind, name] of a place -> {"words", "sign", "for": {who sees it: true}, "at": Vector3 or null, "lift", "place", "leads"}


func _ready() -> void:
	# Behind all that the game shows on the screen, and before the battle.
	layer = -1
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After the camera has moved.
	process_priority = 1000


## `to`: for whom it is. The same person can have one for the own side and one for the enemy.
func turn_on(who: String, words: String, colour: Color, to: String) -> void:
	if not _signs.has(who):
		var made := _sign(words, colour)
		_signs[who] = {"sign": made, "for": {}, "at": null, "lift": 0.0}
	_signs[who]["for"][to] = true


func _sign(words: String, colour: Color, kind := "", key := "") -> Sign:
	var made := Sign.new()
	made.colour = colour
	made.glass = look.GLASS
	var line: HBoxContainer = look.row(7)
	made.add_child(line)
	if kind != "":
		var mark: Control = look.mark(kind, colour, 13)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(mark)
	var text: Label = look.label(words.replace("\n", " "), 14, look.INK, 620)
	# A label that may be cut says it needs no room.
	var wide: float = text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(14)).x
	text.custom_minimum_size.x = ceilf(minf(wide + 1.0, WIDEST * look.big))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(text)
	if key != "":
		line.add_child(look.label(key, 12, look.ACCENT, 700))
	made.set_meta("made_of", [words, colour, kind, key])
	made.modulate.a = 0.0
	made.hide()
	add_child(made)
	return made


## After the player has set another size of text.
func restyle() -> void:
	for who in _signs:
		var old: Sign = _signs[who].sign
		_signs[who].sign = _sign.callv(old.get_meta("made_of"))
		old.queue_free()


## A sign at a place: `id` is [kind, name]. The same one again only moves it. `leads`: when the place is outside of the
## window, the sign waits at its edge and points there. `mark` as in look.gd, `key` stands at its end.
func put(id: Array, words: String, colour: Color, at: Vector3, leads := false, mark := "", key := "") -> void:
	if _signs.has(id) and _signs[id].words != words:
		take(id)
	if not _signs.has(id):
		var there := _signs.keys().filter(func(n) -> bool: return _signs[n].has("place"))
		if there.size() >= MOST_PLACES:
			take(there[0])
		_signs[id] = {"words": words, "sign": _sign(words, colour, mark, key), "for": {}, "at": at, "lift": 0.0, "place": true, "leads": leads}
	_signs[id].at = at


func has(id: Array) -> bool:
	return _signs.has(id)


## What stands on the sign at a place, "" if there is none.
func says(id: Array) -> String:
	return _signs[id].words if _signs.has(id) else ""


func take(id: Array) -> void:
	if _signs.has(id):
		_signs[id].sign.queue_free()
		_signs.erase(id)


func turn_off(who: String, to: String) -> void:
	if not _signs.has(who):
		return
	_signs[who]["for"].erase(to)
	if _signs[who]["for"].is_empty():
		_signs[who].sign.queue_free()
		_signs.erase(who)


func _process(seconds: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var seen := []
	for who in _signs:
		var s: Dictionary = _signs[who]
		var points := Vector2.ZERO
		if s.has("place"):
			if camera == null:
				s.sign.hide()
				continue
			var there: Vector2 = camera.unproject_position(s.at)
			var behind := camera.is_position_behind(s.at)
			if s.leads:
				var free := get_viewport().get_visible_rect()
				var half: Vector2 = s.sign.get_combined_minimum_size() * 0.5
				free = Rect2(free.position + free.size * INSIDE.position, free.size * INSIDE.size)
				# With large text the list of goals at the right is wider (GOALS_WIDE in talk.gd).
				var more := 180.0 * maxf(look.big - 1.0, 0.0)
				if goals_left:
					more += maxf(330.0 - free.position.x, 0.0)
					free.position.x += more
				free.size.x -= more
				half = half.min(free.size * 0.5)      # a long name in a small window
				free = free.grow_individual(-half.x, -half.y, -half.x, -half.y)
				if behind or not free.has_point(there):
					there = _at_edge(camera.global_transform.affine_inverse() * s.at, there, behind, free)
					points = there - free.get_center()
			elif behind:
				s.sign.hide()
				continue
			s.sign.points = points          # once, or it would be drawn anew in every frame
			seen.append([camera.global_position.distance_to(s.at), there, s])
			continue
		var spot = where.call("person", who) if where.is_valid() else null
		if camera == null or not spot is Array or spot.size() != 3:
			s.sign.hide()
			s.at = null
			continue
		var at := Vector3(spot[0], spot[1] + HEAD, spot[2])
		# A man moves in steps of the battle, the camera in every frame. This takes the jerks out.
		s.at = at if s.at == null or s.at.distance_to(at) > JUMP else s.at.lerp(at, 1.0 - exp(-14.0 * seconds))
		if camera.is_position_behind(s.at):
			s.sign.hide()
			continue
		seen.append([camera.global_position.distance_to(s.at), camera.unproject_position(s.at), s])
	# The nearest keeps its place, the others make way upwards.
	seen.sort_custom(func(a, b): return a[0] < b[0])
	var taken: Array[Rect2] = []
	if others.is_valid():
		taken.assign(others.call())
	if marks.is_valid() and not seen.is_empty():
		_add_marks(taken, seen)
	if not taken.is_empty():
		taken.sort_custom(func(a, b): return a.position.y > b.position.y)
	var window := get_viewport().get_visible_rect()
	for x in seen:
		var s: Dictionary = x[2]
		var made: Sign = s.sign
		var size: float = remap(clampf(x[0], NEAR, FAR), NEAR, FAR, 1.0, SMALLEST) if made.points == Vector2.ZERO else 1.0
		var wide: Vector2 = made.get_combined_minimum_size() * size
		var place := Rect2(x[1] - Vector2(wide.x * 0.5, wide.y + Sign.TIP * size), wide)
		var pole := 0.0
		if made.points != Vector2.ZERO:
			place.position = x[1] - wide * 0.5
		elif s.has("place"):
			pole = POLE * size
		if not window.grow(20.0).intersects(place):
			made.hide()
			continue
		var lift := pole
		for other in taken:
			var here := Rect2(place.position - Vector2(0, lift), place.size)
			if here.grow(GAP).intersects(other):
				lift = place.end.y - other.position.y + GAP
		var is_new := not made.visible
		s.lift = lift if is_new else lerpf(s.lift, lift, 1.0 - exp(-12.0 * seconds))
		# Counted with where it will come to rest, so that two don't push each other to and fro.
		var rests := Rect2(place.position - Vector2(0, lift), place.size)
		var row := 0                    # from the lowest up, as above. Quicker than sorting anew for each sign
		while row < taken.size() and taken[row].position.y > rests.position.y:
			row += 1
		taken.insert(row, rests)
		# Nearer ones lie on top, so that no line crosses a name.
		made.z_index = -taken.size()
		if is_new:
			made.modulate.a = 0.0
			made.show()
		made.modulate.a = 1.0 if look.calm else move_toward(made.modulate.a, 1.0, seconds * 4.0)
		made.stem = s.lift / size
		made.foot = s.has("place")
		made.scale = Vector2(size, size)
		made.position = (place.position - Vector2(0, s.lift)).round()


# Only those near a sign of ours, so that no name climbs up a whole crowd.
func _add_marks(taken: Array[Rect2], seen: Array) -> void:
	var near: Array[Rect2] = []
	for x in seen:
		near.append(Rect2(x[1], Vector2.ZERO).grow_individual(ASIDE, CLIMB, ASIDE, 0.0))
	for mark: Rect2 in marks.call():
		for place in near:
			if place.intersects(mark):
				taken.append(mark)
				break


# Where a sign waits for a place that isn't in the window: on the way there from the middle.
static func _at_edge(seen: Vector3, there: Vector2, behind: bool, free: Rect2) -> Vector2:
	var middle := free.get_center()
	var way := Vector2(seen.x, -seen.y) if behind else there - middle
	if way.length() < 0.001:
		way = Vector2.DOWN
	return middle + way * minf(free.size.x * 0.5 / maxf(absf(way.x), 0.0001), free.size.y * 0.5 / maxf(absf(way.y), 0.0001))


class Sign extends PanelContainer:
	const TIP := 7.0
	var colour := Color.WHITE
	var glass := Color.BLACK
	var stem := 0.0:         # how far it had to make way
		set(value):
			if absf(value - stem) > 0.2:
				stem = value
				queue_redraw()

	var foot := false        # a place has a dot on the ground, a person needs none
	## Where the place lies that isn't in the window, seen from its middle. ZERO while it is.
	var points := Vector2.ZERO:
		set(value):
			if value != points:
				points = value
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var free := StyleBoxEmpty.new()
		free.content_margin_left = 9
		free.content_margin_right = 9
		free.content_margin_top = 3
		free.content_margin_bottom = 5
		add_theme_stylebox_override("panel", free)

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(glass, 0.86))
		draw_rect(Rect2(0, size.y - 2, size.x, 2), colour)
		var middle := size.x * 0.5
		if points != Vector2.ZERO:
			var way := points.normalized()
			var half := size * 0.5
			var tip := half + way * (minf(half.x / maxf(absf(way.x), 0.0001), half.y / maxf(absf(way.y), 0.0001)) + 16.0)
			var aside := way.orthogonal() * 8.0
			draw_colored_polygon(PackedVector2Array([tip, tip - way * 12.0 + aside, tip - way * 12.0 - aside]), colour)
			return
		if foot:
			draw_circle(Vector2(middle, size.y + stem + TIP), 3.5, colour, true, -1, true)
			draw_line(Vector2(middle, size.y), Vector2(middle, size.y + stem + TIP), Color(colour, 0.8), 1.5, true)
		elif stem > 1.0:
			draw_line(Vector2(middle, size.y), Vector2(middle, size.y + stem), Color(colour, 0.7), 1.5, true)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(middle - 5, size.y), Vector2(middle + 5, size.y), Vector2(middle, size.y + TIP - 1)]), colour)
