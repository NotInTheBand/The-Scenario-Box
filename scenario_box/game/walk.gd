extends Node
## The walk view of the map editor: builds the map of a scenario in the game and lets the maker move through
## it, choose, place, move and turn things there. Every change goes through the shared `edits`, so undo is the
## same as in the map view. land.gd builds what has changed, as soon as the hand rests.
## Messages from and to the window: docs/walk-view.md. Nobody fights here: the battle never begins.

signal told(message: Dictionary)      # to the window
signal log_line(text: String)

enum Is { IDLE, LOADING, OPEN, LEAVING }

const REST := 0.3                # seconds without another change before the game builds
const CLICK := 5.0               # pixels the mouse may move in a click
const CHOSEN := Color(1.0, 0.78, 0.25)
const OVER := Color(1.0, 1.0, 1.0, 0.7)
const NEW := Color(0.45, 0.9, 0.55)
const BAD := Color(1.0, 0.35, 0.3)
const LOCKED := Color(0.65, 0.68, 0.7)

var is_ := Is.IDLE
var land                         # land.gd
var edits                        # edit/edits.gd, shared with the window
var map_data                     # format/map_data.gd
var may_start := Callable()      # gives a sentence if now is no time for this, or ""

var _field
var _maps                        # maps.gd
var _war
var _teams_of: Callable
var _eye_script: GDScript
var _marks_script: GDScript
var _troops_script: GDScript     # null where there is no game to show anybody, as in the World Editor program
var _ghosts_script: GDScript
var _troops: Node3D
var _eye: Camera3D
var _marks: MeshInstance3D
var _run := 0
var _teams := {}
var _stage: Control              # the editor's view_3d.gd, for the mission side. Null without
var _press_at: InputEventMouseButton     # the right button, until it is clear whether it was a click
var _middle_at := Vector2.INF
var _above                       # above.gd: the camera as a map, while the maker is on the flat map over the battlefield
var _aside                       # aside.gd: the game's own keys and screen rest meanwhile
var _wait := {}                  # ids that have to be built again
var _rest := 0.0
var _building := false

var _tool := {}                  # {"layer", "kind", "fields"}, or {} for choosing
var _line := PackedVector2Array()     # the line being drawn
var _chosen := []
var _drag := {}                  # what the left button holds
var _frame: Control              # while a frame is drawn
var _look := {}                  # what the right button holds
var _mouse := Vector2.ZERO
var _inside := false             # the mouse is over the map, not over the window
var _over := ""                  # the id under the mouse
var _at := Vector2.INF           # the ground under the mouse
var _why := ""                   # why the thing in hand doesn't fit there
var _asked := 0.0


func setup(load_part: Callable, field_, map_data_, teams_of: Callable, maps) -> bool:
	_field = field_
	_maps = maps
	map_data = map_data_
	_teams_of = teams_of
	_eye_script = load_part.call("game/eye.gd")
	_marks_script = load_part.call("game/marks.gd")
	var aside_script = load_part.call("game/aside.gd")
	if _field.has_method("hull_number"):
		_troops_script = load_part.call("game/troops.gd")
		_ghosts_script = load_part.call("game/ghosts.gd")
	var above_script = load_part.call("game/above.gd")
	var war_script = load_part.call("game/war.gd")
	var land_script = load_part.call("game/land.gd")
	if not (_eye_script is GDScript and _marks_script is GDScript and aside_script is GDScript and above_script is GDScript and war_script is GDScript and land_script is GDScript):
		return false
	_war = war_script.new()          # a copy of its own: the one of the last battle can still be put back
	_above = above_script.new()
	_aside = aside_script.new()
	land = land_script.new()
	land.setup(_field, map_data)
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_unhandled_input(false)


func is_open() -> bool:
	return is_ != Is.IDLE


## The window shares its edits before it sends "walk".
## `stage` is the editor's view_3d.gd. While the maker works on the mission it gets what the mouse does, and draws.
func use(edits_, stage = null) -> void:
	_stage = stage
	if edits != null and edits.changed.is_connected(_changed):
		edits.changed.disconnect(_changed)
	edits = edits_
	if edits != null:
		edits.changed.connect(_changed)


## From the window.
func hear(message: Dictionary) -> void:
	match str(message.get("m", "")):
		"walk":
			start(message)
		"back":
			if is_ != Is.OPEN:
				return
			if message.get("esc", false) == true and drop():
				return
			_leave()
		"flat":
			if is_ == Is.OPEN and _stage != null:
				_show_flat(message)
		"go":
			if is_ == Is.OPEN and not _above.is_on() and map_data.is_point(message.get("at")):
				if message.get("as_high", false) == true:
					_eye.go(map_data.point(message.at))
				else:
					_eye.look(map_data.point(message.at))
		"show":
			if message.get("ids") is Array:
				_changed(message.ids)
		"tool":
			drop()
			_tool = {} if str(message.get("layer", "")) == "" else {"layer": message.layer, "kind": str(message.get("kind", "")),
				"fields": message.fields if message.get("fields") is Dictionary else {}}
		"chosen":
			if message.get("ids") is Array:
				_stop_drag()
				_chosen = message.ids.duplicate()


# Between the real view and the map over the battlefield. `at` and `tall` (metres from top to bottom) say what was on the map.
func _show_flat(message: Dictionary) -> void:
	var on: bool = message.get("on", false) == true and is_instance_valid(_stage.flat)
	if on == _above.is_on():
		return
	drop()
	_stop_drag()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if on:
		_above.begin(_field, _eye)
	else:
		_above.end()
		var tall := float(message.get("tall", 40.0))
		_eye.look(map_data.point(message.at) if map_data.is_point(message.get("at")) else _eye.aim(), NAN,
			clampf(tall * 0.5 / tan(deg_to_rad(_eye.fov * 0.5)), 8.0, 600.0))
	_marks.visible = not on
	if _troops != null:
		_troops.visible = not on
	if land.has_method("follow_anew"):
		land.follow_anew()


## Lets go of a line that is half drawn, or of what is being dragged. False if there was nothing.
func drop() -> bool:
	if not _line.is_empty():
		_line.clear()
		return true
	if _drag.has("moved") and (_drag.moved or _drag.has("placed")):
		if _drag.what == "frame":
			_end_frame()
			return true
		_drag = {}
		edits.cancel()
		return true
	return false


# --- Start and end -----------------------------------------------------------------------------

func start(message: Dictionary) -> void:
	if is_ != Is.IDLE:
		return
	var why := _why_not(message)
	if why != "":
		return _problem(why)
	is_ = Is.LOADING
	_run += 1
	var run := _run
	var scenario: Dictionary = edits.scenario
	told.emit({"m": "loading", "part": "map", "share": 0.1})
	var title := str(scenario.get("title", "")).left(80)
	var wrong: String = await _maps.load_map(scenario, title)
	if wrong != "":
		if run == _run:
			_field.leave()
			await _wait_for_menu()
			_end()
			_problem(wrong)
		return
	if run != _run:
		return
	told.emit({"m": "loading", "part": "works", "share": 0.8})
	_aside.begin(_field)
	_teams = _teams_of.call(_sides(scenario))
	_wait.clear()
	_building = true
	var all: Array = await land.lay(scenario.map, _teams, func(share): told.emit({"m": "loading", "part": "works", "share": 0.8 + 0.2 * share}))
	_building = false
	if run != _run:
		return
	if not _field.is_open():
		return _gone()
	_open_eyes(message)
	is_ = Is.OPEN
	set_process(true)
	set_process_unhandled_input(true)
	told.emit({"m": "walking", "half": float(_field.game().arena.half), "follows": land.get("follows") == true})
	for x in all:
		_built(x)


func _why_not(message: Dictionary) -> String:
	if edits == null:
		return "There is no scenario open."
	if may_start.is_valid() and may_start.call() != "":
		return may_start.call()
	if not _field.menu_is_up():
		return "The map can only be opened from the main menu."
	var lost: Array = _field.missing() + land.missing() + land.missing_for_looking()
	if not lost.is_empty():
		log_line.emit("Missing in this version of the game: " + ", ".join(lost))
		return "This version of Defilade has changed, and The Scenario Box can't build maps in it yet. An update of the mod is needed."
	var map = edits.scenario.get("map")
	if not map is Dictionary or not map.get("code") is String or not _field.knows_code(map.code):
		return "This version of Defilade doesn't know the map code of this scenario."
	if not _war.remember():
		return "Your saved war couldn't be copied first, so nothing was started."
	return ""


# Only those that are finished enough to be read.
static func _sides(scenario: Dictionary) -> Dictionary:
	var out := {}
	if scenario.get("sides") is Dictionary:
		for n in scenario.sides:
			if scenario.sides[n] is Dictionary:
				out[n] = scenario.sides[n]
	return out


func _open_eyes(message: Dictionary) -> void:
	var g: Node = _field.game()
	_eye = _eye_script.new()
	_eye.half = g.arena.half
	_eye.ground = land.ground_at
	_marks = _marks_script.new()
	_marks.camera = _eye
	_marks.ground = land.ground_at
	_marks.map_data = map_data
	add_child(_eye)
	add_child(_marks)
	if _troops_script != null and _ghosts_script != null:
		_troops = _troops_script.new()
		_troops.camera = _eye
		_troops.field = _field
		_troops.map_data = map_data
		_troops.ground = land.ground_at
		_troops.ghosts_script = _ghosts_script
		_troops.teams = _teams
		add_child(_troops)
	_eye.cull_mask = g.camera.cull_mask
	var at: Vector2 = map_data.point(message.at) if map_data.is_point(message.get("at")) else Vector2.ZERO
	_eye.look(at, float(message.get("facing", 0)), clampf(float(message.get("away", 55)), 5.0, 600.0), float(message.get("tilt", -40)))
	_eye.make_current()
	if _stage != null:
		_stage.begin(_eye, land.ground_on_ray, land.ground_at, _eye.pull)


# The maker works on the mission: groups, areas and routes. Then our own hand rests.
func _is_stage() -> bool:
	return _stage != null and _stage.is_visible_in_tree()


func _leave() -> void:
	if _line.size() > 1:
		_finish_line()            # whoever draws a trench and goes back to the map wants to have it
	is_ = Is.LEAVING
	_run += 1
	_stop_drag()
	_above.end()
	var last := {"at": map_data.to_data(_eye.aim()), "facing": _eye.facing(), "away": roundi(_eye.distance()), "tilt": _eye.leans()}
	_put_back()
	_field.leave()
	await _wait_for_menu()
	_all_left(last)


## The mod is being taken out while the game runs on. We are freed right afterwards, so nothing can wait for the menu.
func let_go() -> void:
	if is_ == Is.IDLE:
		return
	is_ = Is.LEAVING
	_run += 1
	_stop_drag()
	_put_back()
	_field.leave()
	if _war.can_put_back():
		log_line.emit("Your saved war isn't what it was before. A copy is in %s." % ProjectSettings.globalize_path(_war.copies))


# The player left through the game's own menu.
func _gone() -> void:
	if is_ in [Is.IDLE, Is.LEAVING]:
		return
	is_ = Is.LEAVING
	_run += 1
	log_line.emit("The walk view was ended from outside.")
	var last := {"at": map_data.to_data(_eye.aim()), "facing": _eye.facing()} if is_instance_valid(_eye) else {"at": [0, 0], "facing": 0}
	_stop_drag()
	_put_back()
	_field.give_back()
	await _wait_for_menu()
	_all_left(last)


func _all_left(last: Dictionary) -> void:
	_end()
	var message := {"m": "left"}
	message.merge(last)
	if _war.can_put_back():
		message["warning"] = "Your saved war isn't what it was before. A copy is in %s." % ProjectSettings.globalize_path(_war.copies)
		log_line.emit(message.warning)
	told.emit(message)


func _wait_for_menu() -> void:
	for i in 600:
		if _field.menu_is_up():
			return
		await get_tree().process_frame


# Everything that was switched, switched back. The order counts: first the camera, while ours still exists.
func _put_back() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var g: Node = _field.game()
	if g != null and is_instance_valid(g.camera):
		g.camera.make_current()
	if is_instance_valid(_stage):
		_stage.end()
	for x in [_eye, _marks, _troops]:
		if is_instance_valid(x):
			x.queue_free()
	_eye = null
	_marks = null
	_troops = null
	_above.end()
	_aside.end()
	land.see_as_before()
	land.give_back()


func _end() -> void:
	_put_back()
	_tool = {}
	_line.clear()
	_chosen = []
	_drag = {}
	_look = {}
	_wait.clear()
	is_ = Is.IDLE


func _problem(text: String) -> void:
	log_line.emit(text)
	told.emit({"m": "problem", "text": text})


# --- Every frame -------------------------------------------------------------------------------

func _process(seconds: float) -> void:
	if not _field.is_open():
		return _gone()
	if _above.is_on():
		var now: Dictionary = _above.keep(_stage.flat)
		land.follow(now.at, clampf(now.tall, 20.0, 120.0))
		land.see_from(_above.for_trees(now), 1.0, 90.0)
		_aside.keep(seconds)
		_build_when_still(seconds)
		return
	if not _types():
		_eye.hold_keys(seconds)
	land.follow(_eye.aim(), clampf(_eye.position.distance_to(_marks.on_ground(_eye.aim())), 20.0, 120.0))
	land.see_from(_eye.global_position, 2.0 * tan(deg_to_rad(_eye.fov * 0.5)), -rad_to_deg(_eye.global_rotation.x))
	_aside.keep(seconds)
	# Over a part of the window, the map has nothing to show under the mouse.
	_inside = _inside and get_viewport().gui_get_hovered_control() == null
	_asked -= seconds
	if _asked <= 0.0:
		_asked = 0.1
		_see()
	_draw()
	if _troops != null:
		_troops.show_groups(edits.scenario, seconds)
	_build_when_still(seconds)


func _build_when_still(seconds: float) -> void:
	if _wait.is_empty() or _building or not _drag.is_empty():
		return
	_rest -= seconds
	if _rest <= 0.0:
		_build()


func _changed(ids: Array) -> void:
	if is_ == Is.IDLE:
		return
	for id in ids:
		if map_data.split(id) != [] and id.get_slice(".", 0) in land.LAYERS:
			_wait[id] = true
			_rest = REST
	_chosen = _chosen.filter(func(id): return edits.entry(id) is Dictionary)


func _build() -> void:
	_building = true
	var run := _run
	var todo := {}
	for id in _wait:
		todo[id] = edits.entry(id)
	_wait.clear()
	_teams = _teams_of.call(_sides(edits.scenario))
	var all: Array = await land.change(todo, _teams)
	_building = false
	if run == _run:
		for x in all:
			_built(x)


func _built(x: Dictionary) -> void:
	var message := {"m": "built"}
	message.merge(x)
	told.emit(message)


# Somebody writes in the window.
func _types() -> bool:
	var on := get_viewport().gui_get_focus_owner()
	return on is LineEdit or on is TextEdit


# --- What is under the mouse -------------------------------------------------------------------

func _see() -> void:
	if _is_stage():
		_over = ""
		return
	if not _inside or not _look.is_empty():
		return
	var from := _eye.project_ray_origin(_mouse)
	var way := _eye.project_ray_normal(_mouse)
	var hit: Vector3 = land.ground_on_ray(from, way)
	_at = Vector2(hit.x, hit.z) if hit != Vector3.INF else Vector2.INF
	var was := _over
	_over = _thing_on(from, way, hit) if _tool.is_empty() and _drag.is_empty() else ""
	_why = ""
	if _at == Vector2.INF:
		return
	if not _tool.is_empty() and _tool.layer != "changes" and _line.is_empty():
		_why = land.fits(_tool.layer, _in_hand())
	var message := {"m": "pointed", "at": map_data.to_data(_at)}
	if _over != "":
		message["id"] = _over
	else:
		var house: Dictionary = land.house_at(_at)
		if not house.is_empty():
			message["house"] = house
	if _over != was or _over == "" or _drag.is_empty():
		told.emit(message)


# The thing the mouse is on. Buildings stand up, so they are met before the ground behind them.
func _thing_on(from: Vector3, way: Vector3, hit: Vector3) -> String:
	var best := INF
	var found := ""
	for id in _ids("buildings"):
		var e: Dictionary = edits.entry(id)
		var r: Rect2 = map_data.footprint(e)
		var low: float = land.ground_at(r.get_center())
		var met = AABB(Vector3(r.position.x, low, r.position.y), Vector3(r.size.x, land.height_of(e), r.size.y)).intersects_ray(from, way)
		if met != null and from.distance_to(met) < best and r.has_area():
			best = from.distance_to(met)
			found = id
	if found != "" or hit == Vector3.INF:
		return found
	var p := Vector2(hit.x, hit.z)
	var room := clampf(from.distance_to(hit) * 0.012, 0.3, 4.0)
	for layer in ["works", "changes", "craters"]:
		for id in _ids(layer):
			var d: float = map_data.distance_to(layer, edits.entry(id), p)
			if d <= room and d < best:
				best = d
				found = id
		if found != "":
			return found
	return ""


# --- Mouse and keys ----------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _above.is_on():
		return                       # the map over the battlefield has the mouse and the keys
	if event is InputEventMouseMotion:
		_inside = true
		if not _look.is_empty():
			_look.far += event.relative.length()
			if _look.far > CLICK:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				if event.alt_pressed:
					_eye.around(event.relative)
				else:
					_eye.turn(event.relative)
		else:
			_mouse = event.position
			if _middle_at != Vector2.INF:
				_eye.pull(_middle_at, _mouse)
				_middle_at = _mouse
			elif _is_stage():
				_stage.input(event)
			else:
				_pull()
	elif event is InputEventMouseButton:
		_mouse = event.position if _look.is_empty() else _mouse
		_button(event)
	elif event is InputEventKey and event.pressed and not _types():
		if not _key(event):
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var hit: Vector3 = land.ground_on_ray(_eye.project_ray_origin(_mouse), _eye.project_ray_normal(_mouse))
				if hit == Vector3.INF:
					hit = _eye.position + _eye.project_ray_normal(_mouse) * 60.0
				_eye.nearer(hit, 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
		MOUSE_BUTTON_MIDDLE:
			_middle_at = _mouse if event.pressed else Vector2.INF
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_look = {"far": 0.0}
				_press_at = event
				return
			var clicked: bool = _look.get("far", INF) <= CLICK
			_look = {}
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if clicked and _is_stage():
				_stage.input(_press_at)
				_stage.input(event)
			elif clicked and not _line.is_empty():
				_finish_line()
		MOUSE_BUTTON_LEFT when _is_stage():
			_stage.input(event)
		MOUSE_BUTTON_LEFT:
			_see()
			if not event.pressed:
				_let_go()
			elif _tool.is_empty():
				_grab(event.shift_pressed or event.ctrl_pressed)
			elif _at != Vector2.INF:
				_put(event.double_click)


# Gives whether the key was one of ours.
func _key(event: InputEventKey) -> bool:
	if _eye.is_mine(event):
		return true
	if _is_stage():
		return false
	match event.keycode:
		KEY_R:
			if event.ctrl_pressed or _chosen.is_empty() or not _drag.is_empty():
				return false
			var step := maxi(edits.turn_step(_chosen), 15)
			_say_if_not(edits.turn(_chosen, -step if event.shift_pressed else step, _middle()))
			return true
		KEY_ENTER, KEY_KP_ENTER:
			if not _line.is_empty():
				_finish_line()
				return true
		KEY_BACKSPACE:
			if not _line.is_empty():
				_line.remove_at(_line.size() - 1)
				return true
	return false


# --- Choosing and dragging ---------------------------------------------------------------------

func _grab(more: bool) -> void:
	if _chosen.size() == 1 and edits.entry(_chosen[0]) is Dictionary and not _is_locked(_chosen[0]):
		var layer: String = map_data.split(_chosen[0])[0]
		var h: Dictionary = _marks.handle_at(_marks.handles(layer, edits.entry(_chosen[0])), _mouse)
		if not h.is_empty():
			_drag = {"what": h.what, "i": h.i, "id": _chosen[0], "from": _mouse, "last": h.at, "moved": false}
			return
	if _over == "":
		if not more:
			_choose([])
		_drag = {"what": "frame", "from": _mouse, "moved": false}
		return
	var ids: Array = edits.with_parts([_over])
	if more:
		_choose(_chosen.filter(func(id): return not id in ids) if _over in _chosen else _chosen + ids.filter(func(id): return not id in _chosen))
		return
	if not _over in _chosen:
		_choose(ids)
	if _at != Vector2.INF and not _is_locked(_over):
		_drag = {"what": "move", "from": _mouse, "last": _at, "moved": false}


func _choose(ids: Array) -> void:
	_chosen = ids
	told.emit({"m": "chosen", "ids": ids.duplicate()})


# The mouse moves with something in hand.
func _pull() -> void:
	if _drag.is_empty():
		return
	if not _drag.moved:
		if _mouse.distance_to(_drag.from) <= (CLICK * 4.0 if _drag.has("placed") else CLICK):
			return
		_drag.moved = true
		if _drag.what == "frame":
			_begin_frame()
			return
		if not _drag.has("placed"):
			edits.begin()
		if _drag.what == "new":
			edits.add_point(_drag.id, _drag.i, _drag.last)
			_drag.what = "point"
	if _drag.what == "frame":
		_frame.queue_redraw()
		return
	var hit: Vector3 = land.ground_on_ray(_eye.project_ray_origin(_mouse), _eye.project_ray_normal(_mouse))
	if hit == Vector3.INF:
		return
	var p := Vector2(hit.x, hit.z)
	match _drag.what:
		"move":
			edits.move(_chosen, p - _drag.last)
		"point":
			edits.set_point(_drag.id, _drag.i, p)
		"turn":
			var layer: String = map_data.split(_drag.id)[0]
			var way: Vector2 = p - map_data.middle_of(layer, edits.entry(_drag.id))
			if way.length() > 0.5:
				edits.change(_drag.id, {"facing": posmod(roundi(snappedf(map_data.degrees(way), edits.turn_step([_drag.id]))), 360)})
	_drag.last = p


# A frame drawn from empty ground chooses everything in it, as on the flat map.
func _begin_frame() -> void:
	var sheet := CanvasLayer.new()
	var made := Control.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.set_anchors_preset(Control.PRESET_FULL_RECT)
	made.draw.connect(func() -> void:
		var box := Rect2(_drag.get("from", _mouse), Vector2.ZERO).expand(_mouse)
		made.draw_rect(box, Color(CHOSEN, 0.12))
		made.draw_rect(box, CHOSEN, false, 1.5))
	sheet.add_child(made)
	add_child(sheet)
	_frame = made


func _end_frame() -> Rect2:
	var box := Rect2(_drag.from, Vector2.ZERO).expand(_mouse)
	_drag = {}
	if is_instance_valid(_frame):
		_frame.get_parent().queue_free()
	_frame = null
	return box


func _choose_in(box: Rect2) -> void:
	var found := []
	for layer in ["works", "buildings", "changes", "craters"]:
		for id in _ids(layer):
			var at: Vector3 = _marks.on_ground(map_data.middle_of(layer, edits.entry(id)))
			if not id in _chosen and not _is_locked(id) and not _eye.is_position_behind(at) and box.has_point(_eye.unproject_position(at)):
				found.append(id)
	if not found.is_empty():
		_choose(_chosen + found)


func _let_go() -> void:
	if _drag.get("what") == "frame":
		var moved: bool = _drag.moved
		var box := _end_frame()
		if moved:
			_choose_in(box)
		return
	if _drag.get("moved", false) or _drag.has("placed"):
		_drag = {}
		edits.finish()
	_drag = {}


func _stop_drag() -> void:
	if _drag.get("what") == "frame":
		_end_frame()
	_let_go()
	_look = {}
	_middle_at = Vector2.INF


func _middle() -> Vector2:
	var all := Rect2()
	for id in _chosen:
		if edits.entry(id) is Dictionary:
			var r: Rect2 = map_data.bounds_of(map_data.split(id)[0], edits.entry(id))
			all = r if all == Rect2() else all.merge(r)
	return all.get_center()


# Without what a damaged file holds in their place.
func _ids(layer: String) -> Array:
	return edits.ids(layer).filter(func(id: String) -> bool: return edits.entry(id) is Dictionary)


func _is_locked(id: String) -> bool:
	return edits.entry(id) is Dictionary and edits.entry(id).get("locked") is bool and edits.entry(id).locked


func _say_if_not(good: bool) -> void:
	if not good:
		told.emit({"m": "problem", "text": edits.why})


# --- Placing -----------------------------------------------------------------------------------

# The thing in hand, as it would be placed at the mouse.
func _in_hand() -> Dictionary:
	var e: Dictionary = map_data.fresh(_tool.layer, _tool.kind, _at)
	e.merge(_tool.fields.duplicate(true), true)
	if e.has("points") and not _line.is_empty():
		e.points = Array(_line).map(map_data.to_data)
	return e


func _put(double: bool) -> void:
	if _tool.layer == "changes":
		return _change_house()
	var e := _in_hand()
	# The land belongs to the window's hand, which first copies what the map's code made. Without that, one drawn road would take
	# the place of all others.
	if str(_tool.layer).begins_with("country."):
		told.emit({"m": "problem", "text": "Go back to the map to draw this."})
		return
	if map_data.shape_of(_tool.layer, e) != "line":
		return _place(e)
	if _line.size() > 1 and (double or _line[0].distance_to(_at) < _pixels(10.0)):
		if not double:
			_line.append(_line[0])        # back at its beginning: a ring
		return _finish_line()
	if _line.is_empty() or _line[-1].distance_to(_at) > 0.5:
		_line.append(_at)


func _pixels(n: float) -> float:
	return n * _marks.pixel(_marks.on_ground(_at))


func _finish_line() -> void:
	if _line.size() < 2:
		_line.clear()
		return
	var e := _in_hand()
	_line.clear()
	_add(e)


# What has a front looks to where the button is pulled before it's let go. Both together are one step of undo.
func _place(e: Dictionary) -> void:
	if not e.has("facing"):
		return _add(e)
	edits.begin()
	var before := _chosen
	_chosen = []
	_add(e)
	if _chosen.size() == 1:
		_drag = {"what": "turn", "id": _chosen[0], "from": _mouse, "last": _at, "moved": false, "placed": true}
	else:
		_chosen = before
		edits.cancel()


func _add(e: Dictionary) -> void:
	var most := int(map_data.limits.get(_tool.layer, 100))
	if map_data.layer_in(edits.scenario, _tool.layer).size() >= most:
		told.emit({"m": "problem", "text": "There is no more room: a map can have at most %d of these." % most})
		return
	var id: String = edits.add(_tool.layer, e)
	if id == "":
		return _say_if_not(false)
	_choose([id])


# A building of the map itself gets a change, or the one it has is changed again.
func _change_house() -> void:
	var damage: int = int(_tool.fields.get("damage", 100))
	for id in _ids("changes"):
		var e: Dictionary = edits.entry(id)
		if map_data.is_point(e.get("at")) and land.is_same_house(map_data.point(e.at), _at):
			edits.change(id, {"damage": damage})
			return _choose([id])
	var house: Dictionary = land.house_at(_at)
	if house.is_empty():
		told.emit({"m": "problem", "text": "Click a building of the map to damage it."})
		return
	_add({"at": house.at, "damage": damage, "was": {"kind": house.kind, "size": house.size}})


# --- Drawing -----------------------------------------------------------------------------------

func _draw() -> void:
	_marks.wipe()
	if _is_stage():
		_marks.show_all()
		return
	if _over != "" and not _over in _chosen and edits.entry(_over) is Dictionary:
		_thing(_over, OVER)
	for id in _chosen:
		if edits.entry(id) is Dictionary:
			_thing(id, LOCKED if _is_locked(id) else CHOSEN)
	if _chosen.size() == 1 and edits.entry(_chosen[0]) is Dictionary and not _is_locked(_chosen[0]):
		for h in _marks.handles(map_data.split(_chosen[0])[0], edits.entry(_chosen[0])):
			_marks.knob(h.at, {"point": 11.0, "new": 7.0, "turn": 11.0}[h.what], OVER if h.what == "new" else CHOSEN)
	if not _tool.is_empty() and _inside and _at != Vector2.INF:
		if not _line.is_empty():
			_marks.line(_line + PackedVector2Array([_at]), NEW, 3.0)
			for p in _line:
				_marks.knob(p, 9.0, NEW)
		elif _tool.layer == "changes":
			_marks.ring(_at, 2.0, BAD)
		else:
			var e := _in_hand()
			if map_data.shape_of(_tool.layer, e) == "line":
				_marks.knob(_at, 9.0, NEW)
			else:
				_marks.thing(_tool.layer, e, NEW if _why == "" else BAD, land.height_of(e))
	_marks.show_all()


func _thing(id: String, colour: Color) -> void:
	var e: Dictionary = edits.entry(id)
	_marks.thing(map_data.split(id)[0], e, colour, land.height_of(e))
