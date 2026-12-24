extends CanvasLayer
## Signs over groups in a 3D view, with the same symbols as on the editor's map, so that a squad is found from far away and can
## be clicked. Also words beside the pointer. Knows nothing of the game: walk.gd and live_view.gd say what stands where.

const UP := 16.0                 # pixels between the men and their sign
const GAP := 2.0
const SMALL := 11                # sizes of text, before what the player set
const BIG := 13
const FULL := Color(0.55, 0.85, 0.6)
const LOW := Color(0.9, 0.25, 0.18)
const MOST_AWAY := 5             # signs for what happens outside of the picture
const FIRE := Color(0.95, 0.55, 0.12)
const TIGHT := 0.5               # as `zoom` in symbols.gd: how large the box is

var camera: Camera3D
var symbols: RefCounted          # screens/editor/symbols.gd
var look: RefCounted             # screens/look.gd

var frame := Rect2():            # the rectangle that is being drawn, or none
	set(value):
		frame = value
		_board.queue_redraw()

var middle := Vector2.INF:       # a cross there, for whoever points with the keys alone
	set(value):
		if value != middle:
			middle = value
			_board.queue_redraw()

var taken: Array[Rect2] = []      # the room that each sign takes, with its words

var _all := []
var quiet := true                 # nothing hangs at the pointer that wants to be put down
var _away := []                 # who isn't in the picture and has just lost somebody, is shot at, or is the nearest to empty ground
var _words := []
var _hint := {}
var _widths := {}
var _large := 1.0               # what the player set for text
var _board := Control.new()
var _last := []                 # what was last put, and how the camera stood


func _init() -> void:
	name = "ScenarioTags"
	layer = -1                   # behind every window, before the battle
	process_mode = Node.PROCESS_MODE_ALWAYS
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.draw.connect(_draw)
	add_child(_board)


## `list`: [{"id", "entry": as symbols.gd draws a group, "at": Vector3, "text", "below", "chosen", "over", "pale",
## "left": how much of the group is left, 0 to 1, "hit": it has just lost somebody, "fire": it is shot at, "gone": nobody is left, so it can't be clicked}]. Every frame.
## `words`: [{"at": Vector3, "text"}], names on the ground.
func put(list: Array, words := []) -> void:
	# The same lists seen by a camera that stands still: everything stays as it's drawn.
	if _last.size() == 2 and is_same(_last[0][0], list) and is_same(_last[0][1], words) and _last[1] == _sight():
		return
	_last = [[list, words], _sight()]
	_large = look.big
	_all = []
	_words = words.filter(func(x: Dictionary) -> bool: return not camera.is_position_behind(x.at))
	for x in _words:
		x["spot"] = camera.unproject_position(x.at)
	var window := get_viewport().get_visible_rect()
	_away = []
	var outside := []
	for x in list:
		var behind := camera.is_position_behind(x.at)
		var spot := camera.unproject_position(x.at) if not behind else Vector2.INF
		if (x.get("hit", false) or x.get("fire", false)) and (behind or not window.has_point(spot)):
			outside.append([x, spot])
		if not behind and window.grow(40.0).has_point(spot):
			_all.append(x.merged({"spot": spot, "far": camera.global_position.distance_squared_to(x.at)}))
	# Empty ground all around: whoever is nearest shows the way, so that nobody has to search for the battle.
	if quiet and _all.is_empty() and outside.is_empty():
		var near := {}
		for x in list:
			if not x.get("gone", false) and (near.is_empty() or camera.global_position.distance_squared_to(x.at) < camera.global_position.distance_squared_to(near.at)):
				near = x
		if not near.is_empty():
			outside.append([near, camera.unproject_position(near.at) if not camera.is_position_behind(near.at) else Vector2.INF])
	outside.sort_custom(func(a: Array, b: Array) -> bool: return a[0].get("hit", false) and not b[0].get("hit", false))
	for o in outside.slice(0, MOST_AWAY):
		_put_away(o[0], window, o[1])
	# The nearest keeps its place, the others make way upwards.
	_all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.far < b.far)
	taken = []
	for x in _all:
		var box: Rect2 = symbols.group_box({}, TIGHT)
		box = Rect2(box.position * _large, box.size * _large)
		box.position += x.spot - Vector2(0, UP + box.size.y * 0.5)
		# The number beside a sign and the name over it need their room as well.
		var room := _room(x, box)
		var left := room.position - box.position
		for i in 12:
			var hit := taken.find_custom(func(other: Rect2) -> bool: return other.grow(GAP).intersects(room))
			if hit < 0:
				break
			room.position.y = taken[hit].position.y - room.size.y - GAP - 0.5
			box.position.y = room.position.y - left.y
		taken.append(room)
		x["box"] = box
	_board.queue_redraw()


func _sight() -> Array:
	return [camera.global_transform, camera.fov, get_viewport().get_visible_rect(), quiet, look.big]


# On an oval around the middle, so that no panel at the edge hides it.
func _put_away(x: Dictionary, window: Rect2, spot: Vector2) -> void:
	var there := camera.to_local(x.at)
	var way := spot - window.get_center() if spot != Vector2.INF else Vector2(there.x, there.z)
	way = (way / window.size).normalized() if way.length() > 0.01 else Vector2.DOWN
	var at_ := window.get_center() + way * window.size * Vector2(0.23, 0.3)
	# A few that lie in one direction stand beside each other.
	for i in 8:
		if _away.all(func(o: Dictionary) -> bool: return o.at.distance_to(at_) > 44.0 * _large):
			break
		at_ += way.orthogonal() * 46.0 * _large
	_away.append({"id": x.id, "at": at_, "way": (way * window.size).normalized(), "colour": LOW if x.get("hit", false) else FIRE if x.get("fire", false) else symbols.PAPER, "entry": x.entry})


## The group outside of the picture whose sign is under the mouse, or "".
func away_at(mouse: Vector2) -> String:
	for x in _away:
		if x.at.distance_to(mouse) < 24.0 * _large:
			return x.id
	return ""


## Words beside the pointer, or "".
func hint(at: Vector2, text: String, bad := false) -> void:
	var now := {"at": at, "text": text, "bad": bad} if text != "" else {}
	if now != _hint:
		_hint = now
		_board.queue_redraw()


## The id of the sign under the mouse, or "".
func at(mouse: Vector2) -> String:
	for x in _all:
		if x.box.grow(2.0).has_point(mouse) and not x.get("gone", false):
			return x.id
	return ""


## The ids of all signs in a frame.
func inside(box: Rect2) -> Array:
	return _all.filter(func(x: Dictionary) -> bool: return box.has_point(x.box.get_center()) and not x.get("gone", false)).map(func(x: Dictionary) -> String: return x.id)


func _is_named(x: Dictionary) -> bool:
	return (x.get("chosen", false) or x.get("over", false) or x.get("named", false)) and str(x.get("text", "")) != ""


func _room(x: Dictionary, box: Rect2) -> Rect2:
	var out := box
	if str(x.get("below", "")) != "":
		out = out.grow_side(SIDE_LEFT, _wide(str(x.below), SMALL) + 5.0)
	if _is_named(x):
		var half := _wide(str(x.text), BIG) * 0.5
		var middle := box.get_center().x
		var high := 19.0 * _large
		out = out.merge(Rect2(middle - half, box.position.y - high, half * 2.0, high))
	return out


# Asked for every sign in every frame, and the words hardly ever change.
func _wide(text: String, big: int) -> float:
	big = roundi(big * _large)
	var key := "%d %s" % [big, text]
	if not _widths.has(key):
		if _widths.size() > 500:
			_widths.clear()
		_widths[key] = look.font(600).get_string_size(look.plain(text, 80), HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	return _widths[key]


func _draw() -> void:
	for x in _words:
		_write(x.spot, x.text, 12, 0.5)
	for i in range(_all.size() - 1, -1, -1):
		var x: Dictionary = _all[i]
		var box: Rect2 = x.box
		var alpha: float = 0.5 if x.get("pale", false) else 1.0
		var foot := Vector2(x.spot.x, x.spot.y - 2.0)
		if foot.y - box.end.y > 3.0:
			_board.draw_line(Vector2(box.get_center().x, box.end.y), foot, Color(symbols.INK, 0.65 * alpha), 1.4, true)
		if x.get("chosen", false):
			_board.draw_rect(box.grow(4.0), symbols.CHOSEN, false, 3.0)
		elif x.get("over", false):
			_board.draw_rect(box.grow(3.0), Color.WHITE, false, 2.0)
		_board.draw_set_transform(box.get_center(), 0.0, Vector2(_large, _large))
		symbols.group(_board, x.entry, Vector2.ZERO, TIGHT, alpha)
		_board.draw_set_transform(Vector2.ZERO)
		var left: float = x.get("left", 1.0)
		if left < 0.995:
			var bar := Rect2(box.position.x, box.end.y + 1.0, box.size.x, 4.0 * _large)
			_board.draw_rect(bar.grow(1.0), Color(symbols.INK, 0.85))
			_board.draw_rect(Rect2(bar.position, Vector2(bar.size.x * left, bar.size.y)), LOW if left < 0.4 else FULL)
		if x.get("hit", false) or x.get("fire", false):
			# A burst at the corner, full for a loss and hollow for shots, so that it doesn't hang on a colour alone.
			var corner := box.position + Vector2(1.0, 1.0)
			var points := PackedVector2Array()
			for k in 16:
				points.append(corner + Vector2.from_angle(TAU * k / 16.0) * (9.0 if k % 2 == 0 else 4.0) * _large)
			var lost: bool = x.get("hit", false)
			_board.draw_colored_polygon(points, LOW if lost else symbols.PAPER)
			points.append(points[0])
			_board.draw_polyline(points, Color.WHITE if lost else FIRE, 1.5 if lost else 2.0, true)
		if str(x.get("below", "")) != "":
			_write(Vector2(box.position.x - 3.0, box.get_center().y), str(x.below), SMALL, 1.0)
		if _is_named(x):
			_write(Vector2(box.get_center().x, box.position.y - 11.0 * _large), str(x.get("text", "")), BIG, 0.5)
	for x in _away:
		var tip: Vector2 = x.at + x.way * 42.0 * _large
		var side: Vector2 = x.way.orthogonal() * 15.0 * _large
		_board.draw_circle(x.at, 24.0 * _large, Color(symbols.INK, 0.75), true, -1.0, true)
		_board.draw_colored_polygon(PackedVector2Array([tip, x.at + x.way * 21.0 * _large + side, x.at + x.way * 21.0 * _large - side]), x.colour)
		_board.draw_arc(x.at, 24.0 * _large, 0.0, TAU, 40, x.colour, 2.5, true)
		_board.draw_set_transform(x.at, 0.0, Vector2(_large, _large))
		symbols.group(_board, x.entry, Vector2.ZERO, TIGHT)
		_board.draw_set_transform(Vector2.ZERO)
	if frame.has_area():
		_board.draw_rect(frame, Color(1, 1, 1, 0.12))
		_board.draw_rect(frame, Color(1, 1, 1, 0.9), false, 1.5)
	if middle != Vector2.INF:
		for way in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			_board.draw_line(middle + way * 5.0, middle + way * 15.0 * _large, symbols.INK, 5.0)
			_board.draw_line(middle + way * 6.0, middle + way * 14.0 * _large, Color.WHITE, 2.5)
	if not _hint.is_empty():
		_write(_hint.at + Vector2(20.0, 22.0), _hint.text, BIG, 0.0, Color("8c1f14") if _hint.bad else symbols.INK)


# Dark words with a light edge, so that they can be read on anything. `share`: how much of them is left of the spot.
func _write(spot: Vector2, text: String, big: int, share: float, colour: Color = symbols.INK) -> void:
	text = look.plain(text, 80)
	big = roundi(big * _large)
	var font: Font = look.font(600)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var from := (spot + Vector2(-wide * share, big * 0.36)).round()
	_board.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color(symbols.PAPER.lightened(0.3), 0.95))
	_board.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, colour)
