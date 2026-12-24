extends Window
## Gods Eye View on a second monitor: the running battle on the map that the editor draws, in a window of its own. The battle
## in 3D stays the main thing. This window can be open beside it, and also while the host leads their team.
##
## It has its own keys and mouse: nothing here reaches the game (`hands`), and what is done in the game doesn't reach it.
## What a click means is decided by the same hand as in 3D (hand.gd). This file only says what the mouse did, as the view does.

signal said(message: Dictionary)

const LEAST := Vector2i(900, 600)
const TITLE_BAR := 32                  # pixels that have to stay on a monitor, or nobody could move the window back
const PULL := 6.0                      # pixels. Less is a click
const EXTRA := ["craters", "changes", "buildings", "works"]      # what a scenario puts on the land, from bottom to top
const FLY := 700.0                     # pixels a second with W A S D
const FLY_KEYS := {KEY_W: Vector2.UP, KEY_UP: Vector2.UP, KEY_S: Vector2.DOWN, KEY_DOWN: Vector2.DOWN, KEY_A: Vector2.LEFT, KEY_LEFT: Vector2.LEFT, KEY_D: Vector2.RIGHT, KEY_RIGHT: Vector2.RIGHT}

var panel                              # panel.gd
var eye                                # gods_eye/mode.gd
var desk: Control
var view: Control                      # map_view.gd of the editor

var _look: RefCounted
var _symbols: RefCounted
var _map_data: RefCounted
var _land := []                        # [[id, layer, entry], ...], once for the whole battle
var _units := []
var _drawn := {}                       # what of the picture is on the map now
var _shown := {}                       # the picture as this window shows it
var _everyone = null                   # also those the own side doesn't see. null: as usual
var _see: Button
var _from := Vector2.INF               # where the left button went down
var _on := ""                          # and on whom
var _right := Vector2.INF
var _moved := false                    # the button that is down has pulled something
var _twice := false
var _mouse := Vector2.ZERO
var _inside := false                   # the mouse is over the map
var _keys := {}                        # those of FLY_KEYS that are down
var _hands_off := false


func _init() -> void:
	# A window of the system, also where the game keeps small windows inside of its picture.
	visible = false
	force_native = true
	disable_3d = true
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_look = panel.look
	title = "%s - Defilade" % _look.say("eye.window.name")
	min_size = LEAST
	_find_place()
	close_requested.connect(func() -> void: said.emit({"m": "window", "on": false}))
	focus_entered.connect(_take_hands.bind(true))
	focus_exited.connect(_take_hands.bind(false))
	_make_map()
	desk = panel.make_desk(true)
	add_child(desk)
	_see = desk.kit.button("", _look.say("eye.window.see.tip"))
	_see.set_meta("id", "see")
	_see.pressed.connect(func() -> void:
		_everyone = not _sees_all()
		show_picture(panel.picture))
	desk.bar.add_beside(_see)
	show()
	# Two windows that both wait for their monitor could halve the pictures of the game.
	if get_window_id() > DisplayServer.MAIN_WINDOW_ID:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED, get_window_id())
	_look_at_land.call_deferred()


## Before it is taken down: gives the game its keys back, and remembers where it was.
func put_away() -> void:
	_take_hands(false)
	if panel.settings == null or not mode in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED]:
		return
	var big := mode == Window.MODE_MAXIMIZED
	var kept: Array = panel.settings.value("eye_window")
	# A window as large as its monitor doesn't say how large it is otherwise.
	var large: Vector2i = Vector2i(kept[2], kept[3]) if big and kept.size() == 5 else LEAST if big else size
	panel.settings.put("eye_window", [position.x, position.y, large.x, large.y, int(big)])


# --- Its place ---------------------------------------------------------------------------------

func _find_place() -> void:
	var screens := []
	for i in DisplayServer.get_screen_count():
		screens.append(DisplayServer.screen_get_usable_rect(i))
	var kept: Array = panel.settings.value("eye_window") if panel.settings != null else []
	var found := place(kept, screens, DisplayServer.window_get_current_screen())
	initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	position = found.position
	size = found.size
	# On a monitor with small pixels everything would be tiny.
	var at := DisplayServer.get_screen_from_rect(found)
	content_scale_factor = clampf(DisplayServer.screen_get_dpi(at) / 96.0, 1.0, 2.0) if at >= 0 else 1.0
	if kept.size() == 5 and kept[4] == 1:
		mode = Window.MODE_MAXIMIZED


## Where the window goes. `kept` is [x, y, width, height, ...] from last time, or []. `screens` are the free parts of all
## monitors, `game` the number of the one with the game. If its monitor is gone, it begins anew: on another one than the
## game, best on the right, and with a single one at its right edge.
static func place(kept: Array, screens: Array, game: int) -> Rect2i:
	if screens.is_empty():
		return Rect2i(Vector2i(60, 60), LEAST)
	if kept.size() >= 4:
		var was := Rect2i(kept[0], kept[1], maxi(kept[2], LEAST.x), maxi(kept[3], LEAST.y))
		for s in screens:
			# Enough of its upper edge has to be there to take hold of it.
			var held: Rect2i = s.intersection(Rect2i(was.position, Vector2i(was.size.x, TITLE_BAR * 2)))
			if held.size.x >= 200 and held.size.y >= TITLE_BAR:
				var large := Vector2i(mini(was.size.x, s.size.x), mini(was.size.y, s.size.y - TITLE_BAR))
				return Rect2i(Vector2i(was.position.x, maxi(was.position.y, s.position.y + TITLE_BAR)), large)
	var home: Rect2i = screens[clampi(game, 0, screens.size() - 1)]
	var others := screens.filter(func(s: Rect2i) -> bool: return s != home)
	if others.is_empty():
		var half := Vector2i(clampi(home.size.x / 2, mini(LEAST.x, home.size.x), home.size.x), clampi(home.size.y * 3 / 4, mini(LEAST.y, home.size.y), home.size.y))
		return Rect2i(Vector2i(home.end.x - half.x, home.position.y + mini(TITLE_BAR, home.size.y - half.y)), half)
	others.sort_custom(func(a: Rect2i, b: Rect2i) -> bool: return _far(a, home) < _far(b, home))
	var there: Rect2i = others[0]
	return Rect2i(there.position + Vector2i(0, TITLE_BAR), there.size - Vector2i(0, TITLE_BAR))


# A monitor on the right counts before all others, and a near one before a far one.
static func _far(s: Rect2i, home: Rect2i) -> int:
	var by := s.position - home.position
	return absi(by.x) + absi(by.y) + (0 if by.x >= home.size.x / 2 else 100000)


# --- The map -----------------------------------------------------------------------------------

func _make_map() -> void:
	_map_data = panel.load_part.call("format/map_data.gd").new()
	_map_data.setup(eye.words_list)
	_symbols = panel.load_part.call("screens/editor/symbols.gd").new()
	_symbols.map_data = _map_data
	view = panel.load_part.call("screens/editor/map_view.gd").new()
	view.look = _look
	view.symbols = _symbols
	view.map_data = _map_data
	view.work = "mission"
	view.half = 560.0
	view.things = func() -> Array: return _land + _units
	view.names_of = _name_of
	view.draw_arrows = _draw_orders
	view.draw_over = _draw_over
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.gui_input.connect(_map_input)
	view.mouse_entered.connect(func() -> void: _inside = true)
	view.mouse_exited.connect(func() -> void:
		_inside = false
		view.refresh_over())
	add_child(view)


# From far away only those have their names who have one of their own, or are chosen. Their signs say the rest.
func _name_of(id: String) -> String:
	if id.begins_with("places."):
		var says = panel.picture.get("places", {}).get(id.trim_prefix("places."), {}).get("says")
		if says is String:
			return _look.plain(says, 40)
		return _look.plain(id.trim_prefix("places.").capitalize(), 40)
	var n := id.trim_prefix("groups.")
	var named: bool = view.zoom >= 2.2 or n in panel.hand.chosen or _shown.get("groups", {}).get(n, {}).get("named", false)
	return desk.kit.group_name(n) if named else ""


# What the land looks like. It is worked out once, when the window opens, and that can take a moment.
func _look_at_land() -> void:
	var there: Dictionary = eye.land() if eye.has_method("land") else {}
	var survey: Dictionary = there.get("survey", {})
	var map: Dictionary = there.get("map", {})
	view.survey = survey
	view.half = _map_data.half_of(map, survey) if not survey.is_empty() else view.half
	var country: Dictionary = survey.get("country", {})
	_land = []
	for part in ["plateaus", "woods", "towns", "rivers", "roads"]:
		_add_land("country." + part, country.get(part, {}))
	for layer in EXTRA:
		_add_land(layer, _map_data.layer_in({"map": map}, layer))
	if survey.is_empty():
		desk.tell_did({"ok": false, "why": _look.say("eye.window.no_land")})
	view.refresh()
	_show_everything()


func _add_land(layer: String, entries) -> void:
	for n in entries if entries is Dictionary else {}:
		if entries[n] is Dictionary and not _map_data.points_of(layer, entries[n]).is_empty():
			_land.append([layer + "." + n, layer, entries[n]])


# At first where the men are, not the whole land.
func _show_everything() -> void:
	var all := Rect2()
	for u in _units:
		if u[1] == "groups":
			var one := Rect2(Vector2(u[2].at[0], u[2].at[1]), Vector2.ZERO)
			all = one if all == Rect2() else all.merge(one)
	all = all.grow(50.0) if all != Rect2() else view.whole()
	# Between the panels, which lie over the map.
	var above: float = desk.TOP + 40.0
	var below: float = 210.0 * _look.big
	var room := Vector2(view.size.x - (desk._wide() + desk.GAP * 3.0) * 2.0, view.size.y - above - below).max(Vector2(200, 200))
	view.zoom = clampf(minf(room.x / all.size.x, room.y / all.size.y), view.LEAST_ZOOM, 4.0)
	view.refresh()
	view.go_to(all.get_center() + Vector2(0, (below - above) * 0.5 / view.zoom))


## Somebody looks for a group or a point: the map goes there as well.
func go(message: Dictionary) -> void:
	var at = message.get("at")
	if message.get("who") is Array and not message.who.is_empty():
		at = panel.picture.get("groups", {}).get(message.who[0], {}).get("at")
	if at is Array and at.size() >= 2:
		view.go_to(Vector2(at[0], at[1]))


# --- The picture -------------------------------------------------------------------------------

func show_picture(now: Dictionary) -> void:
	_shown = _filtered(now)
	desk.show_picture(_shown)
	var knows: bool = now.get("groups", {}).values().any(func(g: Dictionary) -> bool: return g.has("seen"))
	_see.visible = knows
	_see.text = _look.say("eye.window.everyone" if _sees_all() else "eye.window.seen")
	var own: String = desk.kit.own_side()
	_symbols.sides = [own] + now.get("sides", {}).keys().filter(func(s: String) -> bool: return s != own)
	_units = []
	for n in now.get("places", {}) if now.get("places") is Dictionary else {}:
		if now.places[n] is Dictionary and now.places[n].get("says") != "" and not _map_data.points_of("places", now.places[n]).is_empty():
			_units.append(["places." + n, "places", now.places[n]])
	for n in _shown.get("groups", {}):
		var g: Dictionary = _shown.groups[n]
		if g.get("at") is Array and g.at.size() >= 2:
			var units: Array = g.get("units", []) if g.get("units") is Array else []
			_units.append(["groups." + n, "groups", {"at": [g.at[0], g.at[-1]], "side": g.get("side", ""), "kind": desk.kit.sign_of(desk.kit.kind_of(units)), "more": units.size() - 1, "facing": g.get("facing")}])
	view.chosen = {}
	for n in panel.hand.chosen:
		view.chosen["groups." + n] = true
	var drawn := {"units": _units, "chosen": view.chosen, "orders": panel.hand.chosen.map(func(n: String) -> Array: return [_shown.groups.get(n, {}).get("order"), _shown.groups.get(n, {}).get("queue")])}
	if drawn != _drawn:
		_drawn = drawn
		view.refresh_units()
	view.refresh_over()


func _sees_all() -> bool:
	return _everyone if _everyone != null else _shown_inside()


# Whoever leads their team in 3D plays against somebody. So the map keeps to what that team sees, until its player wants more.
func _shown_inside() -> bool:
	return panel.picture.get("inside", true)


func _filtered(now: Dictionary) -> Dictionary:
	if _sees_all():
		return now
	var out := now.duplicate()
	out.groups = {}
	out.sides = now.sides.duplicate(true)
	for n in now.groups:
		var g: Dictionary = now.groups[n]
		if g.get("side") == now.get("own_side") or g.get("seen", true):
			out.groups[n] = g
		elif out.sides.has(g.get("side")):
			out.sides[g.side].men -= int(g.get("men", 0))
			out.sides[g.side].vehicles -= int(g.get("vehicles", 0))
	return out


# The way of the chosen ones: the order they have, and then those that wait.
func _draw_orders(on: Control) -> void:
	var to: Transform2D = view.put()
	for n in panel.hand.chosen.slice(0, 40):
		var g: Dictionary = _shown.get("groups", {}).get(n, {})
		if not g.get("at") is Array:
			continue
		var colour: Color = _symbols.side_colour(g.get("side"))
		var from: Vector2 = to * Vector2(g.at[0], g.at[-1])
		for order in [g.get("order")] + (g.queue if g.get("queue") is Array else []):
			var at = order.get("to", order.get("at")) if order is Dictionary else null
			if at is String:
				at = _shown.get("places", {}).get(at, {}).get("at")
			if not at is Array or at.size() < 2:
				continue
			var there: Vector2 = to * Vector2(at[0], at[-1])
			if from.distance_to(there) > 14.0:
				on.draw_line(from, there, Color(colour, 0.85), 2.4, true)
				_symbols.head(on, there, from.direction_to(there), colour, 13.0)
			from = there
		# Where the AI of its side sends it. Thinner, because it isn't an order of the host's.
		if g.get("aim") is Array and g.aim.size() == 2:
			var there: Vector2 = to * Vector2(g.aim[0], g.aim[1])
			if from.distance_to(there) > 14.0:
				on.draw_dashed_line(from, there, Color(colour, 0.7), 1.6, 7.0, true, true)
				_symbols.head(on, there, from.direction_to(there), colour, 10.0)


# What is in the hand, the frame being pulled, and where the camera of the 3D battle looks.
func _draw_over(on: Control) -> void:
	var to: Transform2D = view.put()
	var there: Dictionary = eye.view.where() if eye.view != null and eye.view.has_method("where") else {}
	if there.get("at") is Array and there.get("from") is Array:
		var at: Vector2 = to * Vector2(there.at[0], there.at[1])
		var from: Vector2 = to * Vector2(there.from[0], there.from[1])
		on.draw_circle(from, 5.0, _symbols.INK, true, -1, true)
		var side := from.direction_to(at).orthogonal() * maxf(from.distance_to(at) * 0.55, 12.0)
		on.draw_polyline(PackedVector2Array([at + side, from, at - side]), Color(_symbols.INK, 0.8), 1.6, true)
	if _from != Vector2.INF and _moved:
		if _on == "":
			on.draw_rect(Rect2(_from, _mouse - _from).abs(), Color(_symbols.CHOSEN, 0.14))
			on.draw_rect(Rect2(_from, _mouse - _from).abs(), _symbols.CHOSEN, false, 1.6)
		else:
			on.draw_line(_from, _mouse, _symbols.CHOSEN, 2.0, true)
			on.draw_circle(_mouse, 6.0, _symbols.CHOSEN, false, 2.0, true)
	for s in panel.spots:
		var at: Vector2 = to * Vector2(s.at[0], s.at[1])
		on.draw_circle(at, maxf(s.radius * view.zoom, 6.0), _symbols.CHOSEN, false, 1.8, true)
		on.draw_string(_look.font(), at + Vector2(8, -8), s.says, HORIZONTAL_ALIGNMENT_LEFT, -1, _look.px(13), _symbols.INK)
	var held: Dictionary = panel.hand.held
	if held.is_empty() or not _inside:
		return
	var at := _from if _from != Vector2.INF else _mouse
	var colour: Color = _symbols.INK if panel.hand.good else _symbols.RED
	if held.a == "place":
		var units: Array = held.get("units", [])
		var ghost := {"side": held.get("side", ""), "kind": desk.kit.sign_of(desk.kit.kind_of(units)), "more": units.size() - 1, "facing": _pulled_to(at) if _moved else held.get("facing")}
		_symbols.group(on, ghost, at, view.zoom, 0.75)
		if not panel.hand.good:
			on.draw_line(at - Vector2(12, 12), at + Vector2(12, 12), _symbols.RED, 3.0, true)
			on.draw_line(at + Vector2(-12, 12), at + Vector2(12, -12), _symbols.RED, 3.0, true)
	else:
		on.draw_circle(at, maxf(panel.hand.REACH * view.zoom, 8.0) if held.a in ["order", "do"] else 9.0, colour, false, 1.8, true)
		on.draw_circle(at, 2.5, colour, true, -1, true)


# --- The mouse ---------------------------------------------------------------------------------

func _group_at(p: Vector2) -> String:
	for i in range(_units.size() - 1, -1, -1):
		var u: Array = _units[i]
		if u[1] == "groups":
			var box: Rect2 = _symbols.group_box(u[2], view.zoom)
			box.position += view.to_screen(Vector2(u[2].at[0], u[2].at[1]))
			if box.grow(2.0).has_point(p):
				return u[0].trim_prefix("groups.")
	return ""


func _pulled_to(from: Vector2) -> float:
	return fposmod(rad_to_deg((_mouse - from).angle()) + 90.0, 360.0)


# A message as the 3D view sends it.
func _tell(m: String, event: InputEventMouse, with := {}) -> void:
	var at: Vector2 = view.to_map(event.position)
	var out := {"m": m, "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)] if absf(at.x) <= view.half and absf(at.y) <= view.half else null,
		"shift": event.shift_pressed, "ctrl": event.is_command_or_control_pressed(), "alt": event.alt_pressed}
	panel._by = desk
	panel.hear(out.merged(with, true))


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_moved(event)
	elif event is InputEventMouseButton:
		_mouse = event.position
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					view.zoom_by(1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15, event.position)
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_from = event.position
					_on = _group_at(event.position)
					_moved = false
					_twice = event.double_click
				elif _from != Vector2.INF:
					_let_go(event)
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_right = event.position
					# While something is pulled, the right button takes it back.
					if _from != Vector2.INF:
						drop()
						_right = Vector2.INF
				elif _right != Vector2.INF:
					var short := _right.distance_to(event.position) < PULL
					_right = Vector2.INF
					if short:
						_tell("clicked", event, {"button": "right", "who": _group_at(event.position)})
		view.refresh_over()


func _mouse_moved(event: InputEventMouseMotion) -> void:
	_mouse = event.position
	if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE or (event.button_mask & MOUSE_BUTTON_MASK_RIGHT and _right != Vector2.INF and _right.distance_to(event.position) >= PULL):
		view.pan(event.relative)
		_right = Vector2(-10000, -10000) if _right != Vector2.INF else _right
	elif _from != Vector2.INF:
		# Only what is chosen can be pulled, as in 3D. From anything else it is a frame.
		if not _moved and _from.distance_to(event.position) >= PULL:
			_moved = true
			if not _on in panel.hand.chosen:
				_on = ""
	else:
		_tell("pointed", event, {"who": _group_at(event.position)})
	view.refresh_over()


func _let_go(event: InputEventMouseButton) -> void:
	var from := _from
	_from = Vector2.INF
	if not panel.hand.held.is_empty():
		# The place is where the button went down. Pulling says where they look.
		var with := {"button": "left", "who": _on if _on != "" else _group_at(from)}
		if _moved and panel.hand.held.get("a") == "place":
			with["facing"] = _pulled_to(from)
		var there: InputEventMouseButton = event.duplicate()
		there.position = from
		_tell("clicked", there, with)
	elif not _moved:
		if _twice and _on == "":
			var at: Vector2 = view.to_map(event.position)
			said.emit({"m": "go", "at": [at.x, at.y]})
		else:
			_tell("clicked", event, {"button": "left", "who": _on, "double": _twice})
	elif _on != "":
		_tell("dragged", event, {"who": panel.hand.chosen.duplicate(), "done": true})
	else:
		var box := Rect2(from, event.position - from).abs()
		_tell("boxed", event, {"who": _units.filter(func(u: Array) -> bool: return u[1] == "groups" and box.has_point(view.to_screen(Vector2(u[2].at[0], u[2].at[1])))).map(func(u: Array) -> String: return u[0].trim_prefix("groups."))})
	_moved = false


## Whatever is being pulled stays where it was. True if there was something.
func drop() -> bool:
	if _from == Vector2.INF:
		return false
	_from = Vector2.INF
	_moved = false
	view.refresh_over()
	return true


# --- Keys --------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not FLY_KEYS.has(event.keycode):
		return
	if event.pressed and not event.is_command_or_control_pressed() and gui_get_focus_owner() == null:
		_keys[event.keycode] = true
	else:
		_keys.erase(event.keycode)


func _process(seconds: float) -> void:
	if _keys.is_empty():
		return
	var way := Vector2.ZERO
	for key in _keys:
		way += FLY_KEYS[key]
	view.pan(-way.limit_length(1.0) * FLY * seconds)


# The game asks the keyboard and the mouse itself, whichever window they are used in. So it is told to look away while
# somebody works here.
func _take_hands(here: bool) -> void:
	_keys = {}
	if not here:
		drop()
	if here != _hands_off:
		_hands_off = here
		said.emit({"m": "hands", "on": not here})
