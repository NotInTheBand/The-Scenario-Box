extends Node
## The walk view of the map editor: builds the map of a scenario in the game, moves the camera over it, and lets
## land.gd build whatever changes. What the maker does with things is the work of the window's own hand, the same
## as on the flat map: this only hands the mouse on to it (view_3d.gd).
## Messages from and to the window: docs/walk-view.md. Nobody fights here: the battle never begins.

signal told(message: Dictionary)      # to the window
signal pictured(map: Dictionary, picture: Image)     # the battlefield from above, before the maker's works were built
signal log_line(text: String)

enum Is { IDLE, LOADING, OPEN, LEAVING }

const REST := 0.3                # seconds without another change before a building is really built where it was moved to
## Everything else is built while it is still being moved, as often as the computer can: a pause of this many times what
## building took last, between these two.
const BREATH := 6.0
const PAUSES := [0.05, 0.3]
const CLICK := 5.0               # pixels the mouse may move in a click

var is_ := Is.IDLE
var land                         # land.gd
var edits                        # edit/edits.gd, shared with the window
var map_data                     # format/map_data.gd
var wants_picture := Callable()  # gets the map, says whether one is needed
var may_start := Callable()      # gives a sentence if now is no time for this, or ""

var _field
var _maps                        # maps.gd
var _war
var _teams_of: Callable
var _load_part: Callable
var _eye_script: GDScript
var _troops_script: GDScript     # null where there is no game to show anybody, as in the World Editor program
var _ghosts_script: GDScript
var _troops: Node3D
var _eye: Camera3D
var _run := 0
var _teams := {}
var _stage: Control              # the editor's view_3d.gd
var _press_at: InputEventMouseButton     # the right button, until it is clear whether it was a click
var _middle_at := Vector2.INF
var _above                       # above.gd: the camera as a map, while the maker is on the flat map over the battlefield
var _photo                       # photo.gd
var _aside                       # aside.gd: the game's own keys and screen rest meanwhile
var _wait := {}                  # ids that have to be built again
var _pause := 0.0                # until then
var _carried := {}               # ids of buildings that were only moved: shown there already, built once the hand rests
var _rest := 0.0
var _hills_later := false        # something beside them is in the hand
var _hills_wait := false         # hills have changed. They are the one part of the land that a standing map can follow
var _survey := {}                # what the land of this map looks like, from the window
var _building := false

var _on_foot := false             # what the window was told last
var _theirs := Vector3.ZERO      # how the game's own camera stood
var _look := {}                  # what the right button holds
var _mouse := Vector2.ZERO


func setup(load_part: Callable, field_, map_data_, teams_of: Callable, maps) -> bool:
	_field = field_
	_maps = maps
	map_data = map_data_
	_teams_of = teams_of
	_eye_script = load_part.call("game/eye.gd")
	var aside_script = load_part.call("game/aside.gd")
	if _field.has_method("hull_number"):
		_troops_script = load_part.call("game/troops.gd")
		_ghosts_script = load_part.call("game/ghosts.gd")
	var above_script = load_part.call("game/above.gd")
	var photo_script = load_part.call("game/photo.gd")
	var war_script = load_part.call("game/war.gd")
	var land_script = load_part.call("game/land.gd")
	var houses_script = load_part.call("game/houses.gd")
	var props_script = load_part.call("game/props.gd")
	if not (_eye_script is GDScript and aside_script is GDScript and above_script is GDScript and photo_script is GDScript and war_script is GDScript and land_script is GDScript and houses_script is GDScript and props_script is GDScript):
		return false
	_war = war_script.new()          # a copy of its own: the one of the last battle can still be put back
	_above = above_script.new()
	_photo = photo_script.new()
	_aside = aside_script.new()
	land = land_script.new()
	land.setup(_field, map_data, houses_script.new(), props_script.new())
	_load_part = load_part
	return true


## Only this view needs it, so it isn't loaded before the main menu.
func _add_surface() -> void:
	if not "surface" in land or land.surface != null:          # the World Editor's land has none
		return
	var surface_script = _load_part.call("game/surface.gd")
	var country_script = _load_part.call("game/country.gd")
	if surface_script is GDScript and country_script is GDScript:
		land.surface = surface_script.new()
		land.surface.field = _field
		land.surface.map_data = map_data
		land.surface.height = land.ground_at
		land.surface.fields = _maps.fields
		land.surface.country = country_script.new()
		land.surface.country.setup(_field.script)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_unhandled_input(false)


func is_open() -> bool:
	return is_ != Is.IDLE


## The window shares its edits before it sends "walk".
## `stage` is the editor's view_3d.gd. It gets what the mouse does, and draws.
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
			if is_ == Is.OPEN:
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
		"lens":
			if is_ == Is.OPEN and not _above.is_on():
				if _theirs.x < deg_to_rad(-15.0):
					_eye.like_the_game(message.get("game") == true, _theirs.y, _theirs.x)
				else:
					_eye.like_the_game(message.get("game") == true)
		"foot":
			if is_ == Is.OPEN and not _above.is_on():
				var at: Vector2 = map_data.point(message.at) if map_data.is_point(message.get("at")) else _eye.aim()
				if message.get("into") == true and land.has_method("into_trench"):
					at = land.into_trench(at)
				var facing = message.get("facing")
				_eye.on_foot(message.get("on") == true, at, float(facing) if facing is float or facing is int else NAN)
		"show":
			if message.get("ids") is Array:
				_changed(message.ids)


# Between the real view and the map over the battlefield. `at` and `tall` (metres from top to bottom) say what was on the map.
func _show_flat(message: Dictionary) -> void:
	var on: bool = message.get("on", false) == true and is_instance_valid(_stage.flat)
	if on == _above.is_on():
		return
	_let_go_of_camera()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if on:
		_eye.aside(0.0)
		_above.begin(_field, _eye)
	else:
		_above.end()
		var tall := float(message.get("tall", 40.0))
		_eye.look(map_data.point(message.at) if map_data.is_point(message.get("at")) else _eye.aim(), NAN,
			clampf(tall * 0.5 / tan(deg_to_rad(_eye.fov * 0.5)), 8.0, 600.0 / _eye.lens()))
	if _troops != null:
		_troops.visible = true
	if land.has_method("follow_anew"):
		land.follow_anew()


# --- Start and end -----------------------------------------------------------------------------

func start(message: Dictionary) -> void:
	if is_ != Is.IDLE:
		return
	var why := _why_not(message)
	if why != "":
		return _problem(why)
	_add_surface()
	is_ = Is.LOADING
	_survey = message.get("survey", {}) if message.get("survey") is Dictionary else {}
	_hills_wait = false
	_hills_later = false
	_run += 1
	var run := _run
	var scenario: Dictionary = edits.scenario
	told.emit({"m": "loading", "part": "map", "share": 0.1})
	var title := str(scenario.get("title", "")).left(80)
	if "only_look" in _maps:
		_maps.only_look = land.get("surface") != null and land.surface.missing().is_empty()
	var wrong: String = await _maps.load_map(scenario, title)
	if "only_look" in _maps:
		_maps.only_look = false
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
	if wants_picture.is_valid() and wants_picture.call(scenario.map):
		var of: Dictionary = scenario.map.duplicate(true)
		var picture: Image = await _photo.take(_field)
		if run != _run:
			return
		if not _field.is_open():
			return _gone()
		if picture != null:
			pictured.emit(of, picture)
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
	_theirs = g.camera.global_rotation
	_eye = _eye_script.new()
	_eye.half = g.arena.half
	_eye.ground = land.ground_at
	if land.has_method("floor_at"):          # the World Editor has no trenches to climb into
		_eye.floor_ = land.floor_at
	add_child(_eye)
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
		_stage.begin(_eye, land, _eye.pull)


# Whether somebody is there for what the mouse does.
func _is_stage() -> bool:
	return _stage != null and _stage.is_visible_in_tree()


func _leave() -> void:
	is_ = Is.LEAVING
	_run += 1
	_let_go_of_camera()
	_above.end()
	var last := {"at": map_data.to_data(_eye.aim()), "facing": _eye.facing(), "away": roundi(_eye.distance() * _eye.lens()), "tilt": _eye.leans()}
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
	_let_go_of_camera()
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
	_let_go_of_camera()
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
	for x in [_eye, _troops]:
		if is_instance_valid(x):
			x.queue_free()
	_eye = null
	_troops = null
	_above.end()
	_aside.end()
	land.see_as_before()
	if land.get("surface") != null:
		land.surface.let_go()
	land.give_back()


func _end() -> void:
	_put_back()
	_look = {}
	_wait.clear()
	_carried.clear()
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
		if _troops != null:
			_troops.visible = now.tall <= _above.MEN_UP_TO
			if _troops.visible:
				_troops.show_groups(edits.scenario, seconds)
		_build_when_still(seconds)
		return
	_eye.aside(_stage.middle() if _is_stage() else 0.0)
	if not _types():
		_eye.hold_keys(seconds, not _is_stage() or _stage.has_arrows)
	if _eye.is_on_foot() != _on_foot:
		_on_foot = _eye.is_on_foot()
		told.emit({"m": "foot", "on": _on_foot})
	var aim: Vector2 = _eye.aim()
	land.follow(aim, clampf(_eye.position.distance_to(Vector3(aim.x, land.ground_at(aim), aim.y)) * _eye.lens(), 20.0, 120.0))
	land.see_from(_eye.global_position, 2.0 * tan(deg_to_rad(_eye.fov * 0.5)), -rad_to_deg(_eye.global_rotation.x))
	if land.get("surface") != null:
		land.surface.tick(seconds)
	_aside.keep(seconds)
	if _troops != null:
		_troops.show_groups(edits.scenario, seconds, _stage.in_hand if _is_stage() and _stage.get("in_hand") is Array else [])
	_build_when_still(seconds)


func _build_when_still(seconds: float) -> void:
	if _building:
		return
	_pause -= seconds
	_rest -= seconds
	if not _carried.is_empty() and _rest <= 0.0 and not edits.is_under_way():
		_wait.merge(_carried)
		_carried.clear()
	if _hills_later and not edits.is_under_way():
		_hills_later = false
		_hills_wait = _survey.has("country") and _maps.has_method("shape")
	if (_hills_wait or not _wait.is_empty()) and _pause <= 0.0:
		_build()


# A building clears away the trees where it is put up. So that waits until the hand lets go of it.
func _can_wait(id: String) -> bool:
	return id.begins_with("buildings.") and edits.is_under_way()


# Hills come down to what has to stay flat, so they follow that, too, once the hand has let go of it.
func _moves_hills(id: String) -> bool:
	if id.begins_with("country.hills"):
		return true
	var country = edits.scenario.map.get("country") if edits.scenario.get("map") is Dictionary else null
	if not country is Dictionary or not country.get("hills") is Dictionary or country.hills.is_empty():
		return false
	if id.begins_with("props."):              # one that was deleted could have been a bridge, too
		var e = edits.entry(id)
		return not e is Dictionary or map_data.about("props", e).get("crosses", false)
	return id.get_slice(".", 0) in ["buildings", "changes", "works", "craters"] or id.get_slice(".", 1) in ["roads", "towns", "rivers", "lakes", "starts"] and id.begins_with("country.")


func _changed(ids: Array) -> void:
	if is_ == Is.IDLE:
		return
	if ids.any(func(id): return str(id) == "map" or str(id).begins_with("map.")):
		# The file was changed outside, and nobody can tell what in it.
		ids = ids + land.unlike(edits.scenario.map if edits.scenario.get("map") is Dictionary else {}) + ["country.hills"]
	for id in ids:
		if _moves_hills(id) and edits.is_under_way() and not id.begins_with("country.hills"):
			_hills_later = true
		elif _moves_hills(id) and _survey.has("country") and _maps.has_method("shape"):
			if _wait.is_empty() and not _hills_wait:
				_pause = maxf(_pause, PAUSES[0])
			_hills_wait = true
		if map_data.split(id) == [] or not id.get_slice(".", 0) in land.LAYERS:
			continue
		_carried.erase(id)
		match land.carry(id, edits.entry(id)) if not _wait.has(id) else "":
			"moved":
				_carried[id] = true
				_rest = REST
			"home":
				pass                    # back where it was built
			_:
				if _wait.is_empty():
					_pause = maxf(_pause, PAUSES[0])
				_wait[id] = true


func _build() -> void:
	_building = true
	var run := _run
	var began := Time.get_ticks_msec()
	if _hills_wait:
		_hills_wait = false
		var plants = land.get("surface")
		if plants != null:
			plants.before_hills()
		var wrong: String = await _maps.shape(edits.scenario.map, _survey)
		if run != _run:
			_building = false
			return
		if plants != null:
			plants.after_hills()
		if wrong != "":
			_problem(wrong)
	var todo := {}
	for id in _wait:
		if not _can_wait(id):
			todo[id] = edits.entry(id)
	for id in todo:
		_wait.erase(id)
	if todo.is_empty():
		_building = false
		_pause = clampf((Time.get_ticks_msec() - began) * 0.001 * BREATH, PAUSES[0], PAUSES[1])
		return
	_teams = _teams_of.call(_sides(edits.scenario))
	var all: Array = await land.change(todo, _teams)
	_building = false
	_pause = clampf((Time.get_ticks_msec() - began) * 0.001 * BREATH, PAUSES[0], PAUSES[1])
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


# --- Mouse and keys ----------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _above.is_on():
		return                       # the map over the battlefield has the mouse and the keys
	if event is InputEventMouseMotion:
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
	elif event is InputEventMouseButton:
		_mouse = event.position if _look.is_empty() else _mouse
		_button(event)
	elif event is InputEventKey and event.pressed and not _types():
		if not _eye.is_mine(event):
			return
		if _eye.is_on_foot() and event.physical_keycode in [KEY_Q, KEY_E] and not event.echo:
			_eye.stoop(1 if event.physical_keycode == KEY_E else -1)
	else:
		return
	get_viewport().set_input_as_handled()


func _button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if (event.shift_pressed or event.ctrl_pressed) and _is_stage() and _stage.input(event):
				return              # it changes the brush in the hand
			if event.pressed:
				var hit: Vector3 = land.ground_on_ray(_eye.project_ray_origin(_mouse), _eye.ray(_mouse))
				if hit == Vector3.INF:
					hit = _eye.position + _eye.ray(_mouse) * 60.0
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
		MOUSE_BUTTON_LEFT when _is_stage():
			_stage.input(event)


func _let_go_of_camera() -> void:
	if is_instance_valid(_eye):
		_eye.on_foot(false)          # so that coming back begins where one was before
	_on_foot = false
	_look = {}
	_middle_at = Vector2.INF
