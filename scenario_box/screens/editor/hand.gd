extends RefCounted
## What the mouse does on the map: choosing, moving, turning, bending lines, drawing new things, placing copies.
## Everything it changes goes through the window's `edits`, one step for one movement of the hand.

const NEAR := 9.0          # pixels
const A_METRE := 3.0         # pixels the mouse goes up for one metre of a hill
const HAND_HELD := 5.0     # pixels before a press counts as a drag
const DARK := Color("2a2622")

var desk                   # the window: what is open, chosen and visible
var view: Control
var look: RefCounted
var symbols: RefCounted

const ROOF := 4                  # beside the four sides: pulled up or down, a building gets more or fewer floors (3D view)

## What the mouse is doing: "", "pan", "band", "move", "point", "turn", "wide", "high", "size", "aim", "free" (drawing by hand), "press"
var doing := ""
var draft := PackedVector2Array()        # the line or outline being drawn
var placing := {}                        # a copy at the pointer: {piece, turn, mirrored, edits}
var measuring := false                   # clicks set points of `tape`, and nothing is chosen or changed
var tape := PackedVector2Array()
var point := -1                          # the chosen point of the one chosen line
var pointer := Vector2.ZERO              # on the control
var snapped := {}

var _from := Vector2.ZERO                # where the press was, on the control
var _from_map := Vector2.ZERO
var _grabbed := ""
var _offset := Vector2.ZERO
var _around := Vector2.ZERO
var _turned := 0.0
var _new := ""
var _between := 0
var _side := 0                           # the side of a building that is pulled: 0 west, 1 east, 2 north, 3 south
var _was := {}                           # and how it was before
var _was_chosen := false
var _band_before := []
var _space := false
var _right_moved := false


func busy() -> bool:
	return doing != "" or not draft.is_empty() or not placing.is_empty()


## The map has another place in the window, with the same ground under the mouse.
func slipped(by: Vector2) -> void:
	_from += by
	pointer += by


## Everything unfinished is dropped. Says whether there was anything.
func stop() -> bool:
	var had := busy() or measuring
	if doing in ["move", "point", "turn", "wide", "high", "aim", "size"]:
		desk.edits.cancel()
	doing = ""
	draft.clear()
	measuring = false
	tape.clear()
	placing = {}
	_new = ""
	_free_hand = false
	_let_go()
	view.refresh_over()
	return had


func input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		pointer = event.position
		if desk.paints() and event.pressed and (event.shift_pressed or event.ctrl_pressed):
			var by: int = {MOUSE_BUTTON_WHEEL_UP: 1, MOUSE_BUTTON_WHEEL_LEFT: 1, MOUSE_BUTTON_WHEEL_DOWN: -1, MOUSE_BUTTON_WHEEL_RIGHT: -1}.get(event.button_index, 0)
			if by != 0:
				desk.turn_brush("height" if event.ctrl_pressed else "width", by)
				return true
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					view.zoom_by(1.18, event.position)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					view.zoom_by(1.0 / 1.18, event.position)
				return true
			MOUSE_BUTTON_MIDDLE:
				if event.pressed and doing == "":
					doing = "pan"
				elif not event.pressed and doing == "pan":
					doing = ""
				return true
			MOUSE_BUTTON_RIGHT:
				_right(event)
				return true
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_press(event)
				else:
					_release(event)
				view.refresh_over()
				return true
	elif event is InputEventMouseMotion:
		var by: Vector2 = event.position - pointer
		pointer = event.position
		_motion(event, by)
		view.refresh_over()
		return true
	return false


## How far it is: every click sets a point, until Esc or a right click.
func measure(from: Variant = null) -> void:
	stop()
	desk.take_tool("", "")
	measuring = true
	if from is Vector2:
		tape.append(from)
	view.refresh_over()


func hold_space(down: bool) -> void:
	_space = down


# --- Pressing ------------------------------------------------------------------------------------

func _press(event: InputEventMouseButton) -> void:
	_from = event.position
	_from_map = view.to_map(event.position)
	if _space:
		doing = "pan"
		return
	if doing != "":
		return
	if measuring:
		if tape.is_empty() or view.to_screen(tape[-1]).distance_to(event.position) > 3.0:
			tape.append(_from_map)
		return
	if not placing.is_empty():
		_place_copy(event)
		return
	if desk.tool.layer != "":
		_press_with_tool(event)
		return
	point = -1
	var handle := _handle_at(event.position)
	if handle.begins_with("turn"):
		doing = "turn"
		_around = _middle_of_chosen()
		_turned = 0.0
		desk.edits.begin(desk.say("do.turn"))
		desk.own_chosen()
		desk.loosen_chosen(true)
		return
	if handle in ["wide", "high"]:
		doing = handle
		_was_high = desk.map_data._number(desk.entry(desk.chosen[0]).get("height"), 0.0)
		desk.edits.begin(desk.say("do.shape"))
		desk.own_chosen()
		return
	if handle.begins_with("size:"):
		_side = int(handle.get_slice(":", 1))
		doing = "size"
		desk.edits.begin(desk.say("do.size"))
		desk.own_chosen()
		if desk.chosen.is_empty():
			doing = ""
			desk.edits.cancel()
			return
		_was = desk.entry(desk.chosen[0]).duplicate(true)
		return
	if handle.begins_with("point:"):
		point = int(handle.get_slice(":", 1))
		if event.double_click and desk.remove_point(desk.chosen[0], point):
			point = -1
			return
		doing = "point"
		desk.edits.begin(desk.say("do.bend"))
		desk.own_chosen()
		return
	if handle.begins_with("between:"):
		# Pulling at the small mark between two points makes a new one there.
		_between = int(handle.get_slice(":", 1))
		doing = "between"
		return
	var id := thing_under(event.position)
	_above = desk.chosen[0] if event.alt_pressed and desk.chosen.size() == 1 else ""
	if id == "":
		doing = "band"
		_band_before = desk.chosen.duplicate() if event.shift_pressed or event.ctrl_pressed else []
		_was_chosen = not desk.chosen.is_empty()
		desk.choose(_band_before)
		return
	if event.shift_pressed or event.ctrl_pressed:
		desk.choose_also(id)
		return
	if desk.houses.is_one(id) and not id in desk.chosen and not desk.has_houses_in_hand():
		_house = id
		doing = "band"
		_band_before = []
		return
	if not id in desk.chosen:
		# Double click reaches one thing inside a placed piece.
		desk.choose([id] if event.double_click or event.alt_pressed else desk.edits.with_parts([id]))
	elif event.double_click:
		desk.choose([id])
	_grabbed = id
	if view.has_method("grab"):
		view.grab(id, event.position)
		_from_map = view.to_map(event.position)
	_offset = desk.hold_of(id) - _from_map
	doing = "press"


func _press_with_tool(event: InputEventMouseButton) -> void:
	var at := _snap(event.position, event)
	var layer: String = desk.tool.layer
	if desk.is_land(layer) and desk.map_data.half_of(desk.edits.scenario.get("map", {}), desk.survey) <= 0.0:
		desk.tell(desk.say("problem.no_map"))           # the map would lie across it once it is chosen
		return
	if desk.tool_shape() in ["line", "area"]:
		at = desk.kept_in(at, layer)
	match desk.tool_shape():
		"frame":
			doing = "frame"
		"line", "area":
			if event.double_click and draft.size() > 1:
				finish_draft()
				return
			if draft.size() > 2 and desk.tool_shape() == "area" and view.to_screen(draft[0]).distance_to(event.position) < NEAR + 2.0:
				finish_draft()
				return
			if draft.is_empty() or draft[-1].distance_to(at) * view.zoom > 3.0:
				draft.append(at)
			if draft.size() > 1 and desk.crosses():
				finish_draft()
				return
			doing = "free"
		_:
			# Zoomed out, there is room beside the map, and nothing can stand there.
			if desk.is_outside(at):
				desk.tell(desk.say("hint.outside"))
				return
			# The second half of a double click would put another one on top of the first.
			if event.double_click and _just != "" and _just_at.distance_to(event.position) < STILL:
				return
			desk.edits.begin(desk.say("do.add", {"what": desk.kind_name(layer, desk.tool.kind)}))
			_new = desk.add_with_tool(at)
			if _new == "":
				desk.edits.cancel()
				if desk.edits.why != "":
					desk.tell(desk.edits.why)
				return
			doing = "aim"


func finish_draft() -> void:
	var line := draft.duplicate()
	draft.clear()
	doing = ""
	var least := 3 if desk.tool_shape() == "area" else 1 if desk.paints() or desk.crosses() else 2
	if desk.plans_many() and line.size() >= least:
		desk.add_many(line)
	elif line.size() >= least:
		desk.add_line_with_tool(line)
	view.refresh_over()


## The house of the map itself under the pointer, or {}.
func house_under(at: Vector2) -> Dictionary:
	return view.house_at(at) if view.has_method("house_at") else desk.house_at(view.to_map(at))


## What the pointer is on. In the walk view a group's sign hangs above its place and a building stands up. Those count first.
func thing_under(at: Vector2) -> String:
	var found: String = view.sign_at(at) if view.has_method("sign_at") else ""
	if found != "" and not desk.is_locked(found):
		return found
	# A house of the map is hit by its walls and roof, too. What lies on the ground in front of it counts first.
	var there: String = desk.thing_at(view.to_map(at), NEAR / view.zoom)
	if (there == "" or desk.is_land(desk.layer_of(there))) and view.has_method("house_at") and desk.work == "map":
		var house := house_under(at)
		var id: String = desk.houses.at(desk.map_data.point(house.at)) if not house.is_empty() else ""
		if id != "" and not desk.is_locked(id):
			return id
	return there


func undo_draft() -> void:
	if not draft.is_empty():
		draft.remove_at(draft.size() - 1)
		view.refresh_over()


# --- Moving --------------------------------------------------------------------------------------

func _motion(event: InputEventMouseMotion, by: Vector2) -> void:
	desk.pointer_moved(view.to_map(event.position))
	if doing == "pan":
		view.pan(by)
		return
	if event.button_mask & MOUSE_BUTTON_MASK_RIGHT and not _right_moved:
		_right_moved = _from.distance_to(event.position) > HAND_HELD
	if event.button_mask & MOUSE_BUTTON_MASK_RIGHT and _right_moved:
		view.pan(by)
		return
	if doing == "press" and _from.distance_to(event.position) > HAND_HELD:
		var able: Array = desk.movable()
		if able.is_empty():
			doing = ""
			desk.tell(desk.say("hint.ruin_stays"))
			return
		if not _grabbed in able:
			_grabbed = able[0]
			_offset = desk.hold_of(_grabbed) - _from_map
		doing = "move"
		desk.edits.begin(desk.say("do.move_one" if desk.chosen.size() == 1 else "do.move", {"count": desk.chosen.size()}))
		desk.own_chosen()
		if desk.chosen.is_empty():
			doing = ""
			desk.edits.cancel()
			return
		if desk.now_called(_grabbed) != _grabbed:
			_grabbed = desk.now_called(_grabbed)
			_offset = desk.hold_of(_grabbed) - _from_map
		desk.loosen_chosen()
		desk.hold_roads()
	if doing == "between" and _from.distance_to(event.position) > HAND_HELD:
		doing = "point"
		point = _between
		desk.edits.begin(desk.say("do.bend"))
		desk.own_chosen()
		desk.edits.add_point(desk.chosen[0], point, _from_map)
	match doing:
		"move":
			var target: Vector2 = _snap(event.position, event, desk.chosen, _offset)
			var step: Vector2 = target - desk.hold_of(_grabbed)
			if step.length() > 0.04:
				desk.edits.move(desk.movable(), step)
				desk.roads_follow()
		"point":
			var line: PackedVector2Array = desk.points_of(desk.chosen[0])
			var at := _snap(event.position, event, desk.chosen)
			if event.shift_pressed and line.size() > 1:
				at = _straight(line[point - 1 if point > 0 else 1], at)
			desk.edits.set_point(desk.chosen[0], point, desk.kept_in(at, desk.layer_of(desk.chosen[0])))
		"turn":
			var now := rad_to_deg((view.to_map(event.position) - _around).angle()) + 90.0
			var step: float = desk.edits.turn_step(desk.movable())
			if step < 90 and not event.alt_pressed:
				step = 15.0
			now = snappedf(now, step)
			var more := wrapf(now - _turned, -180.0, 180.0)
			if absf(more) >= 0.99:
				desk.edits.turn(desk.movable(), more, _around)
				_turned = now
		"wide":
			var line: PackedVector2Array = desk.points_of(desk.chosen[0])
			desk.shape_hill(desk.chosen[0], "width", 2.0 * desk.map_data.distance_to_line(line, view.to_map(event.position)))
		"high":
			desk.shape_hill(desk.chosen[0], "height", _was_high + (_from.y - event.position.y) / A_METRE)
		"size":
			if _from.distance_to(event.position) > HAND_HELD:
				if _side == ROOF:
					desk.grow(desk.chosen[0], _was, roundi((_from.y - event.position.y) / view.floor_on_screen(_was)))
				else:
					desk.resize(desk.chosen[0], _was, _side, view.to_map(event.position), event.alt_pressed)
		"aim":
			if _from.distance_to(event.position) > HAND_HELD * 2.0:
				desk.aim(_new, view.to_map(event.position), event.alt_pressed)
		"free":
			if _from.distance_to(event.position) > HAND_HELD * 2.0:
				var p: Vector2 = desk.kept_in(view.to_map(event.position), desk.tool.layer)
				if desk.tool.layer == "country.fields" and (draft.size() == 1 or _box):
					# Fields have corners.
					p = desk.kept_in(_snap(event.position, event), desk.tool.layer)
					draft = PackedVector2Array([draft[0], Vector2(p.x, draft[0].y), p, Vector2(draft[0].x, p.y)])
					_box = true
					_free_hand = true
				elif draft[-1].distance_to(p) * view.zoom > 6.0:
					draft.append(p)
					_free_hand = true
		_:
			if desk.tool.layer != "" or not placing.is_empty():
				var there := _snap(event.position, event)
				if not placing.is_empty():
					_aim_copy(there, event)
			else:
				snapped = {}


const STILL := 14.0              # pixels: so far may the mouse move after a click and still mean the same spot
var _just := ""                  # what was placed last, as long as the mouse is still on it
var _just_at := Vector2.ZERO
var _free_hand := false
var _box := false                # and it is a rectangle
var _was_high := 0.0
## The house of the map under the button. While other things are in hand, only a click takes it, and a pull is a frame.
var _above := ""                 # chosen when Alt was pressed with the mouse
var _house := ""


func _release(event: InputEventMouseButton) -> void:
	# Alt while pulling is for moving without snapping. Without a pull it is a click, which goes on to what lies below.
	if _above != "" and doing in ["press", "band"] and _from.distance_to(event.position) <= HAND_HELD:
		var here: Array = desk.things_here(_from_map, NEAR / view.zoom)
		if here.size() > 1 and _above in here:
			desk.choose([here[(here.find(_above) + 1) % here.size()]])
			_above = ""
			_house = ""
			doing = ""
			_let_go()
			return
	_above = ""
	match doing:
		"band":
			var area := Rect2(_from_map, Vector2.ZERO).expand(view.to_map(event.position))
			var on_a_house := _house != "" and _from.distance_to(event.position) <= HAND_HELD
			if on_a_house:
				desk.choose([_house])
			_house = ""
			if _from.distance_to(event.position) > HAND_HELD:
				if view.has_method("inside"):
					var there: Array = view.inside(Rect2(_from, event.position - _from).abs())
					if desk.has_houses_in_hand():
						var frame := Rect2(_from, event.position - _from).abs()
						there.append_array(desk.houses.ids().filter(func(id: String) -> bool: return frame.has_point(view.to_screen(desk.map_data.point(desk.entry(id).at)))))
					desk.choose(_band_before + there.filter(func(id: String) -> bool: return not id in _band_before and not desk.is_locked(id) and desk.is_framed(desk.layer_of(id))))
				else:
					desk.choose_in(area, _band_before)
			elif _band_before.is_empty() and not on_a_house:
				# A press inside an area could have been the beginning of a frame. It wasn't, so it means the area.
				var area_here: String = desk.area_at(_from_map)
				if area_here != "":
					desk.choose([area_here])
				elif desk.work == "map" and not _was_chosen:
					# While something is chosen, a click beside it only lets go. Otherwise whoever clicks a wood or a road means that,
					# whatever layer is in hand.
					desk.choose(desk.things_here(_from_map, NEAR / view.zoom).slice(0, 1))
		"frame":
			doing = ""
			var pulled := _from.distance_to(event.position) > HAND_HELD
			var to: Vector2 = view.to_map(event.position)
			if desk.plans_many():
				if pulled:
					desk.add_many(PackedVector2Array([_from_map, to]))
				else:
					desk.tell(desk.say("hint.pull_area"))
			elif pulled:
				desk.change_houses_in(Rect2(_from_map, Vector2.ZERO).expand(to))
			else:
				var house := house_under(_from)
				desk.change_house_at(desk.map_data.point(house.at) if not house.is_empty() else _from_map)
		"move", "point", "turn", "wide", "high", "size":
			desk.edits.finish()
		"press":
			# A click without a drag on one of several: now only this one.
			if desk.chosen.size() > 1 and not event.double_click:
				desk.choose(desk.edits.with_parts([_grabbed]))
		"aim":
			desk.edits.finish()
			desk.choose([_new])
			_just = _new
			_just_at = event.position
			_new = ""
		"free":
			if _free_hand:
				_free_hand = false
				doing = ""
				if _box:
					_box = false
					var wide := (draft[2] - draft[0]).abs()
					if minf(wide.x, wide.y) < 5.0:
						draft.clear()
					finish_draft()
					return
				draft = _whole(draft)
				draft = _simple(draft, maxf(5.0 / view.zoom, desk.brush_value("width") * 0.03 if desk.paints() else 0.0))
				# One long pull is a whole line. For an outline it has to come round again.
				finish_draft()
				return
			if desk.paints() or draft.size() == 1 and desk.crosses() and desk.over_water(draft).size() == 2:
				# One click is a round hill or lake, or a bridge if it was on water.
				finish_draft()
				return
	if doing != "":
		doing = ""
	_let_go()


func _let_go() -> void:
	if view.has_method("let_go"):
		view.let_go()


func _right(event: InputEventMouseButton) -> void:
	if event.pressed:
		_from = event.position
		_right_moved = false
		return
	if _right_moved:
		return
	if measuring:
		stop()
		desk.measured.call()
	elif not draft.is_empty():
		finish_draft()
	elif not placing.is_empty():
		stop()
	elif desk.tool.layer != "" and not (desk.tool.layer == "groups" and desk.chosen.size() == 1 and desk.row_of(desk.chosen[0]) == "groups"):
		desk.take_tool("", "")
	elif doing == "" and event.shift_pressed and desk.work == "mission" and not desk.chosen.is_empty() and desk.chosen.all(func(one: String) -> bool: return desk.row_of(one) == "groups"):
		desk.order_wanted.emit(view.to_map(event.position))
	elif doing == "":
		var at: Vector2 = view.to_map(event.position)
		# A group that was just put down is still chosen, and says where it goes without another click in between.
		if desk.tool.layer != "":
			var just: Array = desk.chosen.duplicate()
			desk.take_tool("", "")
			desk.choose(just)
		var id := thing_under(event.position)
		# With groups chosen, a right click on an area or a route sends them there.
		var sends: bool = desk.work == "mission" and not desk.chosen.is_empty() and (desk.chosen + [id]).all(func(one: String) -> bool: return desk.row_of(one) == "groups" or one == id and desk.row_of(id) in ["areas", "routes"])
		if id != "" and not id in desk.chosen and not sends:
			desk.choose(desk.edits.with_parts([id]))
		desk.open_menu(event.position, at)


# --- Copies --------------------------------------------------------------------------------------

## With `by_itself` it turns to the enemy while it is carried over the map, until the maker turns it. `road` says how a road runs in
## a piece that is made for one, in degrees.
func hold_copy(piece: Dictionary, by_itself := false, road := -1) -> void:
	stop()
	desk.take_tool("", "")
	placing = {"piece": piece, "turn": 0, "mirrored": false, "by_itself": by_itself, "road": road}
	_lay_out()


func turn_copy(degrees: int) -> void:
	placing["by_itself"] = false
	placing.turn = posmod(placing.turn + degrees, 360)
	_lay_out()


func mirror_copy() -> void:
	placing.mirrored = not placing.mirrored
	_lay_out()


# The copy lies on a map of its own first, so what is shown is what will be placed.
func _lay_out() -> void:
	placing.edits = desk.lay_out(placing.piece, placing.turn, placing.mirrored)
	view.refresh_over()


# Gives where it goes: what is made for a road lies on it once it is near, unless Alt is held.
func _aim_copy(at: Vector2, event: InputEventWithModifiers) -> Vector2:
	if placing.get("road", -1) >= 0 and not event.alt_pressed:
		var road: Dictionary = desk.road_near(at)
		if road.to == "road":
			snapped = road
			at = road.at
	if not placing.get("by_itself", false):
		return at
	var turn: int = desk.turn_for(placing.piece, at, placing.road)
	if turn != placing.turn:
		placing.turn = turn
		_lay_out()
	return at


func _place_copy(event: InputEventMouseButton) -> void:
	var at := _snap(event.position, event)
	at = _aim_copy(at, event)
	var ids: Array = desk.place_piece(placing.piece, at, placing.turn, placing.mirrored)
	if ids.is_empty():
		if desk.edits.why != "":
			desk.tell(desk.edits.why)
	elif not event.shift_pressed:
		placing = {}
		desk.choose(ids)


# --- Snapping ------------------------------------------------------------------------------------

func _snap(at: Vector2, event: InputEventWithModifiers, without := [], offset := Vector2.ZERO) -> Vector2:
	var p: Vector2 = view.to_map(at) + offset
	if event.shift_pressed and not draft.is_empty():
		snapped = {}
		return _straight(draft[-1], p)
	snapped = desk.snap(p, NEAR / view.zoom, without, event.alt_pressed)
	return snapped.at


# In steps of 15 degrees from the last point.
func _straight(from: Vector2, to: Vector2) -> Vector2:
	var way := to - from
	return from + Vector2.from_angle(snappedf(way.angle(), PI / 12.0)) * way.length()


## Leaves out points that lie almost on the line between their neighbours.
const FLAT := 0.07               # less than so much of the square of its length inside is a stroke, not an outline

## Whoever pulls a wood or a plateau straight across the land draws no outline. They mean one that lies along there.
func _whole(line: PackedVector2Array) -> PackedVector2Array:
	if desk.tool_shape() != "area" or line.size() < 2:
		return line
	var end := line[0]
	for p in line:
		if p.distance_to(line[0]) > end.distance_to(line[0]):
			end = p
	var long := end.distance_to(line[0])
	var inside := 0.0
	for i in line.size():
		inside += (line[i] - line[0]).cross(line[(i + 1) % line.size()] - line[0]) * 0.5
	if absf(inside) > long * long * FLAT:
		return line
	var out := PackedVector2Array()
	for k in OVAL:
		var a := TAU * k / OVAL
		var uneven := 1.0 + 0.07 * sin(a * 3.0 + 1.0) + 0.05 * cos(a * 5.0)
		out.append(((line[0] + end) * 0.5 + (Vector2(cos(a) * 0.5, sin(a) * 0.32) * long * uneven).rotated((end - line[0]).angle())).snappedf(0.1))
	return out

const OVAL := 14


static func _simple(line: PackedVector2Array, room: float) -> PackedVector2Array:
	if line.size() < 3:
		return line
	while true:
		var out := _thin(line, room)
		if out.size() <= 60:
			return out
		room *= 1.5
	return line


static func _thin(line: PackedVector2Array, room: float) -> PackedVector2Array:
	var keep := {0: true, line.size() - 1: true}
	var open := [[0, line.size() - 1]]
	while not open.is_empty():
		var part: Array = open.pop_back()
		var far := 0.0
		var which := -1
		for i in range(part[0] + 1, part[1]):
			var d := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i], line[part[0]], line[part[1]]))
			if d > far:
				far = d
				which = i
		if far > room:
			keep[which] = true
			open.append([part[0], which])
			open.append([which, part[1]])
	var out := PackedVector2Array()
	for i in line.size():
		if keep.has(i):
			out.append(line[i])
	return out


# --- Handles -------------------------------------------------------------------------------------

func _middle_of_chosen() -> Vector2:
	return desk.bounds_of_chosen().get_center()


func _turn_handle() -> Vector2:
	var area: Rect2 = view.area_on_screen(desk.bounds_of_chosen())
	var over: float = view.over_signs(desk.chosen) if view.has_method("over_signs") else 0.0
	return Vector2(area.get_center().x, area.position.y - 34.0 - over).round()


func _bends() -> bool:
	return desk.chosen.size() == 1 and desk.shape_of(desk.chosen[0]) in ["line", "area"]


# For the one chosen hill or lake: where its width and its height are pulled.
func _hill_handles() -> Dictionary:
	if desk.chosen.size() != 1 or not desk.layer_of(desk.chosen[0]) in desk.map_data.BRUSHED or desk.tool.layer != "":
		return {}
	var id: String = desk.chosen[0]
	var line: PackedVector2Array = desk.points_of(id)
	if line.is_empty():
		return {}
	var layer: String = desk.layer_of(id)
	var middle: Vector2 = desk.map_data.middle_of(layer, desk.entry(id))
	var way := Vector2.DOWN
	for i in range(1, line.size()):
		if Geometry2D.get_closest_point_to_segment(middle, line[i - 1], line[i]).distance_to(middle) < 0.5:
			way = (line[i] - line[i - 1]).normalized()
	var reach: float = desk.map_data.width_of(layer, desk.entry(id)) * 0.5
	var foot: Vector2 = view.to_screen(middle) + Vector2(18, 0)
	var out := {"wide": view.to_screen(middle + way.orthogonal() * reach), "other": view.to_screen(middle - way.orthogonal() * reach)}
	if layer != "country.hills":
		return out
	return {"wide": out.wide, "other": out.other, "foot": foot, "high": foot - Vector2(0, 16.0 + desk.map_data._number(desk.entry(id).get("height"), 0.0) * A_METRE)}


func _handle_at(at: Vector2) -> String:
	if desk.chosen.is_empty() or desk.chosen_locked():
		return ""
	var hill := _hill_handles()
	for which in hill:
		if which == "foot":
			continue
		if hill[which].distance_to(at) < NEAR + 2.0:
			return "high" if which == "high" else "wide"
	if _bends():
		var line: PackedVector2Array = view.on_screen(desk.points_of(desk.chosen[0]))
		for i in line.size():
			if line[i].distance_to(at) < NEAR:
				return "point:%d" % i
		for i in line.size() if desk.shape_of(desk.chosen[0]) == "area" else line.size() - 1:
			var next := line[(i + 1) % line.size()]
			if line[i].distance_to(next) > 44.0 and line[i].lerp(next, 0.5).distance_to(at) < NEAR - 1.0:
				return "between:%d" % (i + 1)
	if desk.can_turn() and _turn_handle().distance_to(at) < NEAR + 3.0:
		return "turn"
	for edge in _edges():
		if edge[1].distance_to(at) < NEAR:
			return "size:%d" % edge[0]
	return ""


# Where a building or a circle can be pulled larger: [[which side, where on the screen]]. Nothing for one that is too small on
# the screen, or there would be no room left for taking it.
func _edges() -> Array:
	if desk.chosen.size() != 1 or doing == "move" or doing == "turn":
		return []
	var out := []
	for edge in desk.edges_of(desk.chosen[0]):
		if not edge[1].is_finite():                  # a damaged file can hold any number
			return []
		out.append([edge[0], view.to_screen(edge[1])])
	var roof: Vector2 = view.roof_of(desk.entry(desk.chosen[0])) if view.has_method("roof_of") and desk.can_grow(desk.chosen[0]) else Vector2.INF
	if roof.is_finite():
		out.append([ROOF, roof])
	if out.size() >= 4 and (out[0][1].distance_to(out[1][1]) < 34.0 or out[2][1].distance_to(out[3][1]) < 34.0):
		return []
	return out


# --- Drawing -------------------------------------------------------------------------------------

func draw(on: Control) -> void:
	if measuring:
		_draw_tape(on)
		return
	if not desk.chosen.is_empty() and not doing in ["aim"]:
		_draw_handles(on)
	if not draft.is_empty():
		_draw_draft(on)
	elif desk.tool.layer != "" and doing == "" and desk.pointer_inside:
		_draw_next(on)
	if not placing.is_empty() and placing.edits != null and desk.pointer_inside:
		var at: Vector2 = snapped.get("at", view.to_map(pointer))
		var lost := []
		for id in placing.edits.ids():
			var entry: Dictionary = placing.edits.entry(id)
			var why: String = desk.trouble_with(desk.layer_of(id), desk.map_data.placed(desk.layer_of(id), entry, at))
			if why != "":
				lost.append("%s: %s" % [desk.mission.readable(desk.name_of(id)), desk.in_names(why)])
			view.draw_thing(on, desk.layer_of(id), entry, "bad" if why != "" else "ghost", at)
		_draw_front_of(on, placing.edits.ids("works").map(placing.edits.entry), _reach_of(placing.edits, at))
		if not lost.is_empty():
			_warn(on, view.to_screen(at) + Vector2(0, 44), lost[0] if lost.size() == 1 else desk.say("hint.piece_wrong", {"count": lost.size(), "all": placing.edits.ids().size()}))
	if doing in ["move", "size", "turn", "point"]:
		var wrong: Dictionary = desk.troubles_in_hand()
		for id in wrong:
			view.draw_thing(on, desk.layer_of(id), desk.entry(id), "bad")
		if not wrong.is_empty():
			_warn(on, pointer + Vector2(0, 44), desk.in_names(wrong.values()[0]) if desk.chosen.size() == 1 else desk.say("hint.piece_wrong", {"count": wrong.size(), "all": desk.chosen.size()}))
	if doing == "band":
		var box := Rect2(_from, Vector2.ZERO).expand(pointer)
		on.draw_rect(box, Color(symbols.CHOSEN, 0.12))
		on.draw_rect(box, symbols.CHOSEN, false, 1.0)
	if doing == "frame" and _from.distance_to(pointer) > HAND_HELD:
		_draw_frame(on)
	if doing == "turn":
		view.write(on, pointer + Vector2(0, -22), "%d°" % roundi(wrapf(_turned, 0, 360)))
	if snapped.get("to", "") in ["road", "point", "edge", "trench"] and (desk.tool.layer != "" or doing in ["move", "point"] or not placing.is_empty()):
		on.draw_arc(view.to_screen(snapped.at), 8.0, 0, TAU, 24, symbols.CHOSEN, 2.0, true)


## The same in the view beside the one that the mouse is over: what is chosen, drawn or held shows there at the same place on the
## ground. Frames that are pulled open belong to one view alone.
func draw_beside(on: Control, other: Control) -> void:
	if doing in ["band", "frame", "pan"]:
		return
	var was := [view, pointer, _from]
	pointer = other.to_screen(view.to_map(pointer))
	_from = other.to_screen(_from_map)
	view = other
	draw(on)
	view = was[0]
	pointer = was[1]
	_from = was[2]


# Each piece has its own length, and the pointer the whole way. A single piece needs only that.
func _draw_tape(on: Control) -> void:
	var line := tape.duplicate()
	if desk.pointer_inside:
		line.append(view.to_map(pointer))
	if line.size() > 1:
		var shown: PackedVector2Array = view.on_screen(line)
		on.draw_polyline(shown, Color(DARK, 0.7), 4.0, true)
		on.draw_polyline(shown, symbols.CHOSEN, 2.0, true)
		var whole := 0.0
		for i in range(1, line.size()):
			var long: float = line[i - 1].distance_to(line[i])
			whole += long
			if line.size() > 2 and long * view.zoom > 60.0:
				view.write(on, view.to_screen(line[i - 1].lerp(line[i], 0.5)) + Vector2(0, -12), "%d m" % roundi(long), 12)
		view.write(on, view.to_screen(line[-1]) + Vector2(0, -24), "%d m" % roundi(whole), 16)
		view.write(on, view.to_screen(line[-1]) + Vector2(0, -44), desk.time_for(whole), 13)
	for p in tape:
		var at: Vector2 = view.to_screen(p)
		on.draw_circle(at, 4.0, Color.WHITE, true, -1, true)
		on.draw_arc(at, 4.0, 0, TAU, 16, DARK, 1.4, true)


func _draw_frame(on: Control) -> void:
	var box := Rect2(_from, Vector2.ZERO).expand(pointer)
	var text := ""
	if desk.plans_many():
		text = _draw_plan(on, PackedVector2Array([_from_map, view.to_map(pointer)]))
	else:
		var area := Rect2(_from_map, Vector2.ZERO).expand(view.to_map(pointer))
		var all: Array = desk.houses.inside(area)
		for id in all:
			on.draw_rect(view.area_on_screen(desk.map_data.footprint(desk.entry(id))).grow(2.0), symbols.CHOSEN, false, 2.0)
		text = str(all.size()) if not all.is_empty() else ""
	on.draw_rect(box, Color(symbols.CHOSEN, 0.08))
	on.draw_rect(box, symbols.CHOSEN, false, 1.0)
	if text != "":
		view.write(on, pointer + Vector2(18, -18), text)


# Gives how many there are.
func _draw_plan(on: Control, line: PackedVector2Array) -> String:
	var all: Array = desk.plan(line)
	for road in desk.plan_roads(line):
		view.draw_thing(on, "country.roads", {"points": Array(road).map(func(p: Vector2) -> Array: return [p.x, p.y])}, "ghost")
	for house in all:
		view.draw_thing(on, desk.tool.layer, house, "ghost")
	return str(all.size())


# Which way a trench or a gun looks, as an arrow. What stands up shows that in 3D by itself.
func _draw_front(on: Control, layer: String, entry: Variant) -> void:
	if layer != "works" or not entry is Dictionary or not desk.map_data.about("works", entry).get("faces", false):
		return
	var middle: Vector2 = desk.map_data.middle_of(layer, entry)
	var line: PackedVector2Array = desk.map_data.points_of(layer, entry)
	if line.size() > 1:
		var half: float = desk.map_data.length_of(line) * 0.5
		for i in range(1, line.size()):
			var long := line[i - 1].distance_to(line[i])
			if half <= long and long > 0.0:
				middle = line[i - 1].lerp(line[i], half / long)
				break
			half -= long
	_draw_way(on, middle, desk.map_data.direction(desk.map_data.facing_of(entry)), 14.0 if line.size() > 1 else 20.0)


# Several things at once have one arrow, at the edge of all of them.
func _draw_front_of(on: Control, works: Array, around: Rect2) -> void:
	var way: Vector2 = desk.front_of(works)
	if way == Vector2.ZERO:
		return
	var middle := around.get_center()
	var out := minf(around.size.x * 0.5 / maxf(absf(way.x), 0.001), around.size.y * 0.5 / maxf(absf(way.y), 0.001))
	_draw_way(on, middle + way * out, way, 10.0)


func _reach_of(all: RefCounted, at: Vector2) -> Rect2:
	var out := Rect2()
	for id in all.ids():
		var one: Rect2 = desk.map_data.bounds_of(desk.layer_of(id), all.entry(id))
		out = one if out.size == Vector2.ZERO else out.merge(one)
	return Rect2(out.position + at, out.size)


func _draw_way(on: Control, middle: Vector2, way: Vector2, gap: float) -> void:
	var from: Vector2 = view.to_screen(middle)
	var ahead: Vector2 = view.to_screen(middle + way * 5.0) - from
	if ahead.length() < 0.5:
		return
	ahead = ahead.normalized()
	from += ahead * gap
	var tip := from + ahead * 26.0
	for stroke in [[DARK, 5.0], [symbols.CHOSEN, 2.4]]:
		on.draw_line(from, tip, stroke[0], stroke[1], true)
		on.draw_polyline(PackedVector2Array([tip - ahead.rotated(0.6) * 10.0, tip, tip - ahead.rotated(-0.6) * 10.0]), stroke[0], stroke[1], true)


func _draw_handles(on: Control) -> void:
	if desk.chosen_locked():
		return
	if _bends():
		var line: PackedVector2Array = view.on_screen(desk.points_of(desk.chosen[0]))
		for i in line.size() if desk.shape_of(desk.chosen[0]) == "area" else line.size() - 1:
			var next := line[(i + 1) % line.size()]
			if line[i].distance_to(next) > 44.0:
				on.draw_circle(line[i].lerp(next, 0.5), 3.6, Color.WHITE, true, -1, true)
				on.draw_arc(line[i].lerp(next, 0.5), 3.6, 0, TAU, 16, DARK, 1.2, true)
		for i in line.size():
			var box := Rect2(line[i] - Vector2(4.5, 4.5), Vector2(9, 9))
			on.draw_rect(box, symbols.CHOSEN if i == point else Color.WHITE)
			on.draw_rect(box, DARK, false, 1.4)
	if desk.chosen.size() == 1 and doing != "turn":
		_draw_front(on, desk.layer_of(desk.chosen[0]), desk.entry(desk.chosen[0]))
	var hill := _hill_handles()
	if not hill.is_empty() and not doing in ["move", "point"]:
		var e: Dictionary = desk.entry(desk.chosen[0])
		if hill.has("high"):
			on.draw_line(hill.foot, hill.high, Color.WHITE, 4.0, true)
			on.draw_line(hill.foot, hill.high, DARK, 1.6, true)
			_arrow(on, hill.high, Vector2.UP if str(e.get("kind")) != "hollow" else Vector2.DOWN, doing == "high")
			view.write(on, hill.high + Vector2(26, 0), "%d m" % roundi(desk.map_data._number(e.get("height"), 0.0)), 14)
		for which in ["wide", "other"]:
			var out: Vector2 = (hill[which] - (hill.wide + hill.other) * 0.5).normalized()
			_arrow(on, hill[which], out, doing == "wide")
		if doing == "wide":
			view.write(on, hill.wide + Vector2(0, -16), "%d m" % roundi(desk.map_data._number(e.get("width"), 0.0)), 14)
	for edge in _edges():
		if edge[0] == ROOF:                          # this one goes up and down
			on.draw_line(edge[1] - Vector2(0, 13), edge[1] + Vector2(0, 13), DARK, 5.0, true)
			on.draw_line(edge[1] - Vector2(0, 12), edge[1] + Vector2(0, 12), Color.WHITE, 2.4, true)
		on.draw_circle(edge[1], 4.6, Color.WHITE, true, -1, true)
		on.draw_arc(edge[1], 4.6, 0, TAU, 18, DARK, 1.4, true)
	if doing == "size":
		view.write(on, pointer + Vector2(18, -18), desk.size_in_words(desk.chosen[0], _side))
	if desk.chosen.size() > 1:
		# On whole pixels, or some of its sides would nearly vanish.
		var frame: Rect2 = view.area_on_screen(desk.bounds_of_chosen()).grow(12.0)
		on.draw_rect(Rect2(frame.position.round() + Vector2(0.5, 0.5), frame.size.round()), Color(symbols.CHOSEN, 0.8), false, 1.0)
		if doing != "turn" and desk.chosen.all(func(id: String) -> bool: return desk.layer_of(id) in ["works", "buildings", "props", "craters"]):
			_draw_front_of(on, desk.chosen.filter(func(id: String) -> bool: return desk.layer_of(id) == "works").map(desk.entry), desk.bounds_of_chosen())
	if desk.can_turn() and doing != "move":
		var at := _turn_handle()
		on.draw_line(at, at + Vector2(0, 22), DARK, 1.2, true)
		on.draw_circle(at, 7.0, Color.WHITE, true, -1, true)
		on.draw_arc(at, 7.0, 0, TAU, 24, DARK, 1.4, true)
		on.draw_arc(at, 3.2, -0.5, 3.8, 12, DARK, 1.4, true)


func _arrow(on: Control, at: Vector2, way: Vector2, held: bool) -> void:
	var side := way.orthogonal() * 7.0
	var line := PackedVector2Array([at + way * 9.0, at - way * 4.0 + side, at - way * 4.0 - side])
	on.draw_colored_polygon(line, symbols.CHOSEN if held else Color.WHITE)
	line.append(line[0])
	on.draw_polyline(line, DARK, 1.4, true)


func _draw_draft(on: Control) -> void:
	var line := draft.duplicate()
	var next: Vector2 = snapped.get("at", view.to_map(pointer))
	if doing != "free" and desk.pointer_inside:
		line.append(next)
	if line.size() > 1:
		if desk.tool_shape() == "area":
			if _free_hand and not _box:
				line = _whole(line)
			var out: PackedVector2Array = view.on_screen(line)
			if out.size() > 2:
				out.append(out[0])
			on.draw_polyline(out, symbols.CHOSEN, 2.0, true)
		elif desk.plans_many():
			var many := _draw_plan(on, line)
			on.draw_polyline(view.on_screen(line), Color(symbols.CHOSEN, 0.8), 1.6, true)
			view.write(on, view.to_screen(line[-1]) + Vector2(18, 18), many)
		else:
			if desk.paints():
				symbols.glow(on, desk.tool.layer, desk.entry_with_tool(line), view.put()) if view.has_method("put") else view.draw_thing(on, desk.tool.layer, desk.entry_with_tool(line), "ghost")
			else:
				view.draw_thing(on, desk.tool.layer if not desk.tool.layer in ["areas", "routes"] else "places", desk.entry_with_tool(line), "ghost")
			on.draw_polyline(view.on_screen(line), Color(symbols.CHOSEN, 0.8), 1.2, true)
	if not _free_hand:
		for p in draft:
			var box := Rect2(view.to_screen(p) - Vector2(4, 4), Vector2(8, 8))
			on.draw_rect(box, Color.WHITE)
			on.draw_rect(box, DARK, false, 1.4)
		if line.size() > draft.size():
			var long := draft[-1].distance_to(next)
			if long * view.zoom > 30.0:
				view.write(on, view.to_screen(draft[-1].lerp(next, 0.5)) + Vector2(0, -14), "%d m" % roundi(long))
		if desk.tool.layer == "routes" and line.size() > 1:
			var whole: float = desk.map_data.length_of(line)
			view.write(on, view.to_screen(line[-1]) + Vector2(0, -26), "%d m, %s" % [roundi(whole), desk.time_for(whole)], 14)


# On a ground of its own, because it is read over houses and trees.
func _warn(on: Control, at: Vector2, text: String) -> void:
	write_on_dark(on, at, text, symbols.RED)


## Text in the middle of a dark box, so that it can be read above anything.
func write_on_dark(on: Control, at: Vector2, text: String, edge: Color) -> void:
	var font: Font = look.font(560)
	var big: int = look.px(13)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big)
	if wide.x > view.size.x - 32.0 and text.contains(". "):          # the first sentence says what is wrong
		text = text.get_slice(". ", 0) + "."
		wide = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big)
	var box := Rect2(at - wide * 0.5, wide).grow_individual(10, 5, 10, 5)
	box.position.x = clampf(box.position.x, 6.0, maxf(6.0, view.size.x - box.size.x - 6.0))
	on.draw_rect(box, Color(DARK, 0.94))
	on.draw_rect(box, edge, false, 1.5)
	on.draw_string(font, box.position + Vector2(10, 5 + font.get_ascent(big)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color.WHITE)


func _draw_next(on: Control) -> void:
	var at: Vector2 = snapped.get("at", view.to_map(pointer))
	# What was just placed is in the way of the next one until the mouse moves on. That isn't a mistake, so nobody hears of it.
	if _just != "":
		if desk.entry(_just) != null and (_just_at.distance_to(pointer) < STILL or thing_under(pointer) == _just):
			return
		_just = ""
	match desk.tool_shape():
		"line", "area":
			if desk.paints():
				at = view.to_map(pointer)
				for edge in symbols.hill_edges(desk.tool.layer, desk.entry_with_tool(PackedVector2Array([at])), 1.0):
					on.draw_polyline(view.on_screen(edge), DARK, 3.0, true)
					on.draw_polyline(view.on_screen(edge), symbols.CHOSEN, 1.6, true)
				if desk.tool.layer != "country.hills":
					view.write(on, pointer + Vector2(0, -20), "%d m" % roundi(desk.brush_value("width")), 14)
					return
				view.write(on, pointer + Vector2(0, -20), "%s%d m" % ["-" if desk.tool.kind == "hollow" else "+", roundi(desk.brush_value("height"))], 14)
				return
			on.draw_arc(view.to_screen(at), 4.0, 0, TAU, 16, symbols.CHOSEN, 1.6, true)
		"frame" when desk.plans_many():
			on.draw_arc(view.to_screen(at), 4.0, 0, TAU, 16, symbols.CHOSEN, 1.6, true)
		_:
			if desk.tool.layer == "changes":
				var house := house_under(pointer)
				if view.has_method("house_at") and not house.is_empty():
					view.draw_thing(on, "buildings", house, "chosen")
				elif not house.is_empty():
					on.draw_rect(view.area_on_screen(desk.map_data.footprint(house)).grow(3.0), symbols.CHOSEN, false, 2.0)
				return
			var entry: Dictionary = desk.entry_with_tool(PackedVector2Array([at]))
			if not entry.is_empty():
				var why: String = view.why_not(desk.tool.layer, entry) if view.has_method("why_not") else ""
				if desk.tool.layer == "country.fords" and symbols.ford_of(entry).is_empty():
					why = desk.say("hint.ford_river")
				if why == "":
					why = desk.trouble_with(desk.tool.layer, entry)
				view.draw_thing(on, desk.tool.layer if not desk.tool.layer in ["areas", "routes"] else "places", entry, "ghost" if why == "" else "bad")
				if why != "":
					_warn(on, view.to_screen(at) + Vector2(0, 44), desk.in_names(why))
