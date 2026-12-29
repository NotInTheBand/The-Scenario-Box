extends RefCounted
## Makes the game step aside while the player looks through a camera of ours, and puts everything back exactly as it was.
## Its keys, its mouse and its screen rest. In a running battle, also its camera and the fog of war of this player's own picture:
## the battle itself goes on, and other players notice nothing. Used by the walk view and by the live view.

## Only a running battle needs these. Without them the live view stays shut. The walk view gets along without.
const NEEDS := {"core/game.gd": ["_cam_pivot", "_cam_zoom", "_zoom_to", "_cam_yaw", "_apply_camera", "camera", "hud", "command", "soldiers", "vehicles"]}
const FOG_NEEDS := {"ui/fog_of_war.gd": ["_show_man", "team"]}
const DEEP := 5                  # how far below the game's own node its listeners are looked for
const MOST := 3000               # and below how many nodes
const WINDOWS := 40              # layers from here on are whole pages: the pause menu, the end of a battle, somebody has left
const AWAY := Vector2(0, 100000) # where a layer rests that the game goes on showing and hiding by itself
## Effects over the picture of the battle. They aren't the game's screen and stay.
const PICTURE := ["film", "bokeh", "turn_blur", "men_mask", "net_outline", "snowfall"]
const LOADER := "DefiladeSE_ModMenu"
## What hears a key without hanging below the game's own node. F8 moves the game's camera, which would no longer be put back as it was.
const BESIDE := ["res://scripts/fx/tiltshift/tiltshift.gd"]
## What a match shows beside the game's own node, by the names on `net_game`. Who is in which team drops down by itself, too, so all
## of it rests. Of the chat only the button does: it lies on the map, while lines still come up and Enter still opens it.
const OF_MATCH := {"_roster": "", "_chat": "_chip"}
const LISTENS := [["is_processing_input", "set_process_input"], ["is_processing_unhandled_input", "set_process_unhandled_input"],
	["is_processing_unhandled_key_input", "set_process_unhandled_key_input"], ["is_processing_shortcut_input", "set_process_shortcut_input"]]

var field
var _held := []                  # [node, how to put it back, what it was]
var _blurs := []                 # what softens the game's own picture
var _hud = null                  # the game's own switch for its screen is on it
var _hud_was := true             # what that was, or what the game has last wanted
var _new := []                   # what the game has put on the screen since. It is looked at in the next frame, once it's complete
var _tree: SceneTree = null
var _mouse_was := -1
var _camera := {}
var _fog = null
var _fog_wait := 0.0
var _roofs = null                # what opens houses over this player's own men
var _roofs_for := -1             # whose men that were


## What a running battle needs and this version of the game doesn't have.
func missing(field_) -> Array:
	return field_.missing(NEEDS, {}, []) + field_.missing(FOG_NEEDS, {}, [])


## `live`: a battle is running, so camera and fog have to come back as well.
func begin(field_, live := false) -> void:
	end()
	field = field_
	var g: Node = field.game()
	if live:
		_step_out(g)
	_quiet(g)
	_hide(g.get("hud"))
	_hud = g.get("hud")
	if is_instance_valid(_hud) and _hud.get("ui_on") is bool:
		_hud_was = _hud.ui_on
		_hud.ui_on = false
	else:
		_hud = null
	_clear_screen(g)
	_no_blur(g)
	if not live:
		return
	var command = g.get("command")
	if is_instance_valid(command):
		_hide(command)
		for n in command.get_children():
			_hide(n)
	_remember_camera(g)
	_lift_fog(g)
	_roofs = g.get("roof_view")
	_open_roofs()


## Only keys and mouse, while the player looks at another window of ours. Picture, camera and fog stay theirs.
func begin_hands(field_) -> void:
	end()
	field = field_
	_quiet(field.game())
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _quiet(g: Node) -> void:
	var beside := g.get_tree().root.get_children().filter(func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path in BESIDE)
	for n in _listeners(g) + beside:
		for x in LISTENS:
			if n.call(x[0]):
				_hold(n, n.get(x[1]), true, false)
	# The game also asks for some keys by itself in every frame. It has a switch of its own against that.
	if g.get("_noinput") is bool:
		_hold(g, func(on: bool) -> void: g.set("_noinput", on), g.get("_noinput"), true)
	# It remembers where the mouse was last. At the edge of the screen that would go on moving its camera.
	if g.get("_mouse_seen") is bool:
		_hold(g, func(on: bool) -> void: g.set("_mouse_seen", on), g.get("_mouse_seen"), false)


func is_on() -> bool:
	return field != null


## Every frame, in real seconds. Who arrives meanwhile isn't hidden either.
func keep(seconds: float) -> void:
	# The game works them out anew whenever its own camera comes along with ours.
	for n in _blurs:
		if is_instance_valid(n) and n.visible:
			n.visible = false
	if is_instance_valid(_hud) and _hud.ui_on:
		_hud_was = true
		_hud.ui_on = false
	if not _new.is_empty():
		var came := _new
		_new = []
		for n in came:
			# A whole page that comes up now has something to say, so it keeps its buttons.
			if is_instance_valid(n) and n.is_inside_tree() and not (n is CanvasLayer and n.layer >= WINDOWS):
				_rest(n)
	_rest_match(field.game())
	_fog_wait -= seconds
	if _fog != null and _fog_wait <= 0.0:
		_fog_wait = 0.25
		_show_everybody()
		_open_roofs()


## At once, also when the battle or the whole game is already gone.
func end() -> void:
	if field == null:
		return
	var g = field.game()
	if is_instance_valid(_tree) and _tree.node_added.is_connected(_came):
		_tree.node_added.disconnect(_came)
	_tree = null
	_new = []
	for i in range(_held.size() - 1, -1, -1):
		if is_instance_valid(_held[i][0]):
			_held[i][1].call(_held[i][2])
	_held.clear()
	if is_instance_valid(_hud):
		_hud.ui_on = _hud_was
	_hud = null
	_blurs = []
	if _mouse_was >= 0:
		Input.mouse_mode = _mouse_was as Input.MouseMode
		_mouse_was = -1
	if is_instance_valid(_fog):
		# It works out at once whom this player sees, so nobody shows for a moment who shouldn't.
		_fog.set("_t", 1000.0)
	_fog = null
	if is_instance_valid(_roofs) and _roofs_for >= 0:
		_roofs.set("watcher", _roofs_for)
	_roofs_for = -1
	_roofs = null
	if is_instance_valid(g) and not _camera.is_empty() and is_instance_valid(g.get("_cam_pivot")):
		g._cam_pivot.position = _camera.at
		for n in ["_cam_zoom", "_zoom_to", "_cam_yaw"]:
			g.set(n, _camera[n])
		g.set("_pan_vel", Vector3.ZERO)
		g._apply_camera()
		if is_instance_valid(_camera.follows):
			g.set("_follow_target", _camera.follows)
	_camera = {}
	field = null


## Where the player was looking, for a view of ours that begins there: {"at", "wide", "yaw", "pitch"}.
func looked() -> Dictionary:
	if _camera.is_empty():
		return {}
	return {"at": Vector2(_camera.at.x, _camera.at.z), "wide": _camera.wide, "yaw": _camera.yaw, "pitch": _camera.pitch}


## The same for this very moment, while the game has its camera to itself. {} when it's gone.
static func looks_now(g) -> Dictionary:
	if not is_instance_valid(g) or not is_instance_valid(g.get("camera")) or not g.camera.is_inside_tree() or not is_instance_valid(g.get("_cam_pivot")):
		return {}
	var camera: Camera3D = g.camera
	return {"at": Vector2(g._cam_pivot.position.x, g._cam_pivot.position.z), "yaw": camera.global_rotation.y, "pitch": camera.global_rotation.x,
		"wide": camera.size if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else float(g._cam_zoom)}


func _hold(n: Object, put: Callable, was: Variant, now: Variant) -> void:
	_held.append([n, put, was])
	put.call(now)


func _hide(n) -> void:
	if is_instance_valid(n) and n is CanvasLayer and n.visible:
		_hold(n, n.set_visible, true, false)


# The game's own screen, wherever its parts hang. Most of it follows the game's own switch (`_hud`), but not all. What the game
# shows and hides by itself meanwhile must neither come back in between nor be wrong afterwards, so `visible` stays the game's
# and only the place changes.
func _clear_screen(g: Node) -> void:
	for n in _on_screen(g):
		_rest(n)
	# The button of the mod loader lies where our own bar is. Its menu still opens with its key.
	for n in g.get_tree().root.get_children():
		var menu: Node = n if n.name == LOADER else n.get_node_or_null(LOADER)
		if menu is CanvasLayer:
			_rest_buttons(menu)
	_rest_match(g)
	_tree = g.get_tree()
	_tree.node_added.connect(_came)


func _came(n: Node) -> void:
	if (n is CanvasLayer or n is CanvasItem) and _begins_screen(n) and field.game() != null and field.game().is_ancestor_of(n) and not _is_picture(n):
		_new.append(n)


# Everything of the game near its own node, without men, vehicles and the ground: `leave_out` says what else to pass by.
# A battle can have thousands of nodes directly below the game. What takes the player's orders and draws the panels has to be
# found all the same, so it is searched first and by itself.
func _parts(g: Node, leave_out: Callable) -> Array:
	var starts := []
	for x in ["command", "hud"]:
		if is_instance_valid(g.get(x)) and g.get(x) is Node and g.is_ancestor_of(g.get(x)):
			starts.append(g.get(x))
	var out := [g]
	for start: Node in starts + [g]:
		if not is_same(start, g):
			out.append(start)
		var next := [[start, 0]]
		var at := 0
		while at < next.size() and at < MOST:
			var x: Array = next[at]
			at += 1
			for n: Node in x[0].get_children():
				if n is Node3D and "team" in n or is_same(n, g.get("arena")) or n is GeometryInstance3D or n in starts or leave_out.call(n):
					continue
				out.append(n)
				if x[1] < DEEP:
					next.append([n, x[1] + 1])
	return out


# Layers, and what is drawn without one. Whatever hangs below such a thing goes with it, apart from further layers.
func _on_screen(g: Node) -> Array:
	return _parts(g, func(n: Node) -> bool: return n is Viewport or _is_picture(n)).filter(func(n: Node) -> bool: return not is_same(n, g) and _begins_screen(n))


func _begins_screen(n: Node) -> bool:
	return n is CanvasLayer or n is CanvasItem and not n.get_parent() is CanvasItem and not n.get_parent() is CanvasLayer and not n.get_parent() is Viewport


func _is_picture(n: Node) -> bool:
	var g: Node = field.game()
	return PICTURE.any(func(x: String) -> bool: return is_same(g.get(x), n) or is_instance_valid(g.get(x)) and g.get(x) is Node and g.get(x).is_ancestor_of(n))


func _rest(n: Node) -> void:
	if n is CanvasLayer:
		if n.layer >= WINDOWS:
			_rest_buttons(n)
		elif n.offset != AWAY:
			_hold(n, n.set_offset, n.offset, AWAY)
	else:
		_rest_item(n)


# The game makes these when it first needs them, perhaps only while we are up here, so this is asked in every frame.
func _rest_match(g) -> void:
	var its = g.get("net_game") if is_instance_valid(g) else null
	if not is_instance_valid(its):
		return
	for x: String in OF_MATCH:
		var n = its.get(x)
		if OF_MATCH[x] != "" and is_instance_valid(n):
			n = n.get(OF_MATCH[x])
		if not is_instance_valid(n):
			continue
		if n is CanvasLayer:
			if n.offset != AWAY:
				_hold(n, n.set_offset, n.offset, AWAY)
		elif n is CanvasItem:
			_rest_item(n)


# A page can still open over us, but its small buttons for that are gone. While one is open already, its buttons are needed.
func _rest_buttons(page: CanvasLayer) -> void:
	if not page.visible:
		return
	var found := []
	var next := page.get_children()
	while not next.is_empty() and found.size() < 20:
		var n: Node = next.pop_front()
		if not n is Control or not n.visible:
			continue
		# Some of the game's buttons are drawn by hand and only have the signal of one.
		if n is BaseButton or n.has_signal("pressed"):
			found.append(n)
			continue
		if n.mouse_filter == Control.MOUSE_FILTER_STOP:
			var all: Vector2 = n.get_viewport_rect().size
			if n.size.x > all.x * 0.9 and n.size.y > all.y * 0.9:
				return
		next.append_array(n.get_children())
	for n in found:
		_rest_item(n)


# Neither seen nor in the way of the mouse.
func _rest_item(n: CanvasItem) -> void:
	if n.visibility_layer == 0:
		return
	_hold(n, n.set_visibility_layer, n.visibility_layer, 0)
	if n is Control:
		_hold(n, n.set_mouse_behavior_recursive, n.mouse_behavior_recursive, Control.MOUSE_BEHAVIOR_DISABLED)


# A player who looks through a scope, out of a unit's eyes or from a drone leaves that first, by the game's own way out. Each of
# them would go on taking the mouse and the picture for itself. The drone goes back to its operator.
func _step_out(g: Node) -> void:
	for x in [["weapons/scope_view.gd", "close"], ["weapons/fpv_pilot.gd", "leave"]]:
		var script = field.script(x[0])
		var n = script.get("current") if script != null else null
		if is_instance_valid(n) and n.has_method(x[1]):
			n.call(x[1])
	var eyes = g.get("_unit_cam")
	if is_instance_valid(eyes) and eyes.has_method("stop"):
		eyes.stop()


# The game softens the edges of its picture and what moves by while it turns. That is made for its own flat view, and here one
# also points at things near the edge. A version of the game without them has nothing to switch off.
func _no_blur(g: Node) -> void:
	for x in ["bokeh", "turn_blur"]:
		var n = g.get(x)
		if not is_instance_valid(n) or not n is Node:
			continue
		for one in [n] + n.get_children():
			if one is CanvasLayer or one is CanvasItem or one is Node3D:
				_blurs.append(one)
				_hold(one, one.set_visible, one.visible, false)


# Everything of the game that listens to keys and mouse. Men, vehicles and the ground don't, and there are thousands of them.
func _listeners(g: Node) -> Array:
	return _parts(g, func(_n: Node) -> bool: return false).filter(func(n: Node) -> bool: return LISTENS.any(func(l: Array) -> bool: return n.call(l[0])))


func _remember_camera(g: Node) -> void:
	# From a view out of a unit's eyes there is no way back to exactly there. The game's own view from above comes back instead.
	var follows = g.get("_follow_target")
	if g.has_method("stop_follow_camera"):
		g.stop_follow_camera()
	var camera: Camera3D = g.camera
	_camera = {"at": g._cam_pivot.position, "_cam_zoom": g._cam_zoom, "_zoom_to": g._zoom_to, "_cam_yaw": g._cam_yaw, "follows": follows,
		"yaw": camera.global_rotation.y if camera.is_inside_tree() else 0.0, "pitch": camera.global_rotation.x if camera.is_inside_tree() else -0.7,
		"wide": camera.size if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else float(g._cam_zoom)}


func _lift_fog(g: Node) -> void:
	var fog = g.get("fog")
	if not is_instance_valid(fog):
		return
	_fog = fog
	_hold(fog, fog.set_process, fog.is_processing(), false)
	var shroud = g.get("shroud")
	if is_instance_valid(shroud) and "visible" in shroud:
		_hold(shroud, func(on: bool) -> void: shroud.visible = on, shroud.visible, false)
	_show_everybody()


# The game takes the roof off a house in which men of this player are. It can do that for everybody's men, too, and somebody
# who sees everything wants to see who is in there. A version of the game without it keeps its roofs on.
func _open_roofs() -> void:
	if not is_instance_valid(_roofs) or not _roofs.get("watcher") is int or _roofs.watcher < 0:
		return
	_roofs_for = _roofs.watcher
	_roofs.set("watcher", -1)


func _show_everybody() -> void:
	if not is_instance_valid(_fog):
		return
	var g: Node = field.game()
	var fog_script: GDScript = field.script("ui/fog_of_war.gd")
	for m in g.soldiers:
		if is_instance_valid(m) and not m.visible and m.team != _fog.team and m.get("below") != true:
			fog_script._show_man(m, true)
	for v in g.vehicles:
		if is_instance_valid(v) and not v.visible and v.team != _fog.team:
			v.visible = true
