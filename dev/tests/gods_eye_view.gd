extends SceneTree
# Tests of the 3D view of Gods Eye View with a made-up battle on a flat field: what it says when somebody points, clicks,
# draws a frame and drags, and that everything it switches off comes back. No names from the game beyond those the view calls.
#   godot --headless --no-header --path . --script dev/tests/gods_eye_view.gd

const HOME := "res://scenario_box/"

var bad := 0
var view
var said := []


class Hears extends CanvasLayer:
	func _unhandled_input(_e) -> void: pass


class Unit extends Node3D:
	var team := 0
	var dead := false
	var carrier = null
	var brain = null
	func _init(t: int, group: String) -> void:
		team = t
		set_meta(&"scenario_group", group)


class Arena extends Node3D:
	var half := 500.0


# What only a match has: a list and a line to write in, both beside the game, on layers as high as those of whole pages.
class Beside extends CanvasLayer:
	var _chip := Button.new()
	var words := Label.new()
	func _init(at: int) -> void:
		layer = at
		for n in [_chip, words]: add_child(n)


class Match extends Node:
	var _roster = null
	var _chat = null


class Game extends Node3D:
	var net_game := Match.new()
	var arena := Arena.new()
	var camera := Camera3D.new()
	var hud := Hears.new()
	var command := Hears.new()
	var soldiers := []
	var vehicles := []
	var fog = null
	var _noinput := false
	var _cam_pivot := Node3D.new()
	var _cam_zoom := 40.0
	var _zoom_to := 40.0
	var _cam_yaw := 45.0
	func _init() -> void:
		for n in [arena, hud, command, _cam_pivot, net_game]: add_child(n)
		_cam_pivot.add_child(camera)
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	func _apply_camera() -> void:
		camera.size = _cam_zoom
		camera.rotation = Vector3(-0.8, deg_to_rad(_cam_yaw), 0)
	func _unhandled_input(_e) -> void: pass


class Field extends RefCounted:
	var g := Game.new()
	func game(): return g
	func is_open() -> bool: return g != null
	# No models here, so the view has to get along without see-through men and vehicles, and nobody is animated.
	func missing(needs, _b, _c) -> Array: return needs.keys().filter(func(n: String) -> bool: return n in ["ui/stance_ghosts.gd", "vehicles/vehicle.gd", "units/soldier.gd"] or "_sun" in needs[n])
	func script(_path: String) -> GDScript: return null          # no scopes and no drones either
	func is_man(u) -> bool: return not u.has_meta(&"hull")
	func there(units: Array) -> Array: return units.filter(func(u): return is_instance_valid(u))
	func flat(p: Vector3) -> Vector2: return Vector2(p.x, p.z)
	func average(units: Array) -> Vector3: return units.reduce(func(s, u): return s + u.global_position, Vector3.ZERO) / units.size()


class Land extends RefCounted:
	var map_data
	func missing_for_looking() -> Array: return []
	func ground_at(_p) -> float: return 0.0
	func ground_on_ray(from: Vector3, way: Vector3) -> Vector3: return from + way * (from.y / -way.y) if way.y < -0.001 else Vector3.INF
	func follow(_p: Vector2, _wide: float, _yaw := NAN) -> void: pass
	func follow_anew() -> void: pass
	func see_from(_camera: Vector3, _tall: float, _down := 0.0) -> void: pass
	func see_as_before() -> void: pass
	func house_at(_p) -> Dictionary: return {}


class Battle extends Node:
	var field := Field.new()
	var land := Land.new()
	var units := {"alpha": [], "bravo": []}
	func scenario() -> Dictionary: return {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "groups": {"alpha": {"units": ["rifles"]}, "bravo": {"units": ["tank"]}}}
	func group_of(n) -> Dictionary: return {"side": "west" if n == "alpha" else "east", "men": units[n].filter(field.is_man), "vehicles": units[n].filter(func(u): return not field.is_man(u))} if units.has(n) else {}
	func words(t) -> String: return str(t)
	static func teams_of(_s) -> Dictionary: return {"west": 0, "east": 1}


class Mode extends Node:
	var own := ""
	var own_side := func() -> String: return own
	var battle := Battle.new()
	var field: RefCounted
	var units = null
	var settings = null
	var home := ""
	var words_list := {}
	func load_part(path: String): return load(HOME + path)
	func unit_types() -> Dictionary: return {}


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	var mode := Mode.new()
	mode.words_list = JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json"))
	mode.field = mode.battle.field
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(mode.words_list)
	mode.battle.land.map_data = data
	var g: Game = mode.field.g
	root.add_child(g)
	g._cam_pivot.position = Vector3(20, 0, 10)
	g._apply_camera()
	for i in 6: _unit(mode, "alpha", 0, Vector3(i * 4.0, 0, 0))
	_unit(mode, "bravo", 1, Vector3(60, 0, 0)).set_meta(&"hull", true)
	root.add_child(mode)
	view = load(HOME + "game/live_view.gd").new()
	mode.add_child(view)
	_check("it is ready", view.setup(mode) and view.missing().is_empty())
	mode.own = "east"
	_check("whoever leads the second side of a scenario still sees their own men in our colour", view._own_first() == ["east", "west"])
	mode.own = ""
	_check("and without a team the order of the scenario stays", view._own_first() == ["west", "east"])
	view._picture = {"seats": {"god": {}, "first": {"side": "west", "here": false}, "second": {"side": "east"}}}
	_check("or the side comes first that somebody here plays", view._own_first() == ["east", "west"])
	view._picture = {}
	view.said.connect(func(m): said.append(m))

	var chat := Beside.new(60)
	g.net_game._chat = chat
	root.add_child(chat)
	_check("it opens", view.open() == "" and view._eye.current)
	_check("where the player looked", view._eye.aim().distance_to(Vector2(20, 10)) < 0.5)
	_check("the game rests", not g.hud.visible and not g.command.visible and not g.is_processing_unhandled_input() and not g.hud.is_processing_unhandled_input() and g._noinput)
	_check("the button of the chat is gone, but not what is written there", chat._chip.visibility_layer == 0 and chat._chip.visible and chat.visible and chat.offset == Vector2.ZERO and chat.words.visibility_layer == 1)
	var teams := Beside.new(45)
	teams.visible = false
	g.net_game._roster = teams
	root.add_child(teams)
	view._eye.look(Vector2(20, 0), 0.0, 60.0)
	await _frames(2)

	teams.visible = true
	_check("who is in which team stays away, also if the game makes and shows it only now", teams.offset.y > 10000.0)
	_point(_on(Vector3(8, 0.9, 0)))
	_check("a man under the pointer", _last("pointed").get("who") == "alpha")
	_click(_on(Vector3(30, 0, 12)))
	_check("a click on the ground", _last("clicked").button == "left" and _near(_last("clicked").at, 30, 12) and not _last("clicked").has("who"))
	_click(_on(Vector3(30, 0, 12)), MOUSE_BUTTON_RIGHT)
	_check("the right button", _last("clicked").button == "right")
	_drag(_on(Vector3(-6, 0, -6)), _on(Vector3(30, 0, 8)))
	_check("a frame holds one group", _last("boxed").who == ["alpha"])

	view.hear({"m": "chosen", "who": ["alpha"]})
	said.clear()
	await _frames(1)
	_drag(_on(Vector3(8, 0.9, 0)), _on(Vector3(8, 0.9, 20)))
	var d := _last("dragged")
	_check("the chosen are pulled", d.get("done") == true and _near(d.at, 10, 20, 2.0) and _last("boxed").is_empty())
	said.clear()
	_drag(_on(Vector3(60, 1.2, 0)), _on(Vector3(60, 1.2, 10)))
	_check("somebody who isn't chosen stays where they are", _last("dragged").is_empty())

	view.hear({"m": "hold", "action": {"a": "place", "units": ["rifles:8", "tank"], "side": "east"}, "text": "Riflemen"})
	_drag(_on(Vector3(30, 0, 12)), _on(Vector3(50, 0, 12)))
	_check("pulling gives a direction", _near(_last("clicked").at, 30, 12) and absi(_last("clicked").get("facing", 0) - 90) <= 1)
	_check("alone, nobody would see it", _last("pointed").get("seen") == false)
	view._picture = {"alone": false}
	_point(_on(Vector3(32, 0, 12)))
	_check("with others, a player would", _last("pointed").get("seen") == true)
	view.hear({"m": "hold"})

	view._mouse = Vector2(640, 0)
	view._eye.turn(Vector2(0, -2000))
	view._see()
	_check("the sky is nowhere", _last("pointed").at == null)
	view.close()
	_check("everything is back at once", g.hud.visible and g.command.visible and g.is_processing_unhandled_input() and g.hud.is_processing_unhandled_input() and not g._noinput
		and g._cam_pivot.position == Vector3(20, 0, 10))
	_check("chat and teams, too", chat._chip.visibility_layer == 1 and chat._chip.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_INHERITED and teams.offset == Vector2.ZERO and teams.visible)
	_check("only the picture is still on its way", view._leaving != null and view.get_child_count() == 1)
	var click := InputEventMouseButton.new()
	view._input(click)
	_check("and a click cuts that short", g.camera.current and view.get_child_count() == 0)
	view.open()
	_check("a second time as well", chat._chip.visibility_layer == 0 and teams.offset.y > 10000.0)
	teams.free()
	view._process(0.02)
	view.close()
	view.let_go()
	_check("one that the game has deleted meanwhile does no harm", chat._chip.visibility_layer == 1)
	_check("so does taking the mod out", g.camera.current and view.get_child_count() == 0)
	view.hands_off(true)
	_check("in another window: no keys, but the picture stays", g._noinput and not g.is_processing_unhandled_input() and g.hud.visible)
	view.hands_off(false)
	_check("and back", not g._noinput and g.is_processing_unhandled_input())
	print("All good." if bad == 0 else "%d failed." % bad)
	chat.free()
	g.free()
	mode.battle.free()
	mode.free()
	quit(mini(bad, 1))


func _unit(mode, group: String, team: int, at: Vector3) -> Unit:
	var u := Unit.new(team, group)
	mode.field.g.add_child(u)
	u.position = at
	mode.battle.units[group].append(u)
	(mode.field.g.soldiers if team == 0 else mode.field.g.vehicles).append(u)
	return u


func _check(what: String, good: bool) -> void:
	if not good: bad += 1
	print("%s  %s" % ["ok    " if good else "FAILED", what])


func _frames(n: int) -> void:
	for i in n: await process_frame


func _on(p: Vector3) -> Vector2: return view._eye.unproject_position(p)


func _near(at: Variant, x: float, y: float, room := 0.6) -> bool:
	return at is Array and Vector2(at[0], at[1]).distance_to(Vector2(x, y)) < room


func _last(m: String) -> Dictionary:
	var all := said.filter(func(x): return x.m == m)
	return all.back() if not all.is_empty() else {}


func _point(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	view._unhandled_input(e)
	view._see()


func _button(p: Vector2, down: bool, which: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.button_index = which
	e.pressed = down
	view._unhandled_input(e)


func _click(p: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	_point(p)
	_button(p, true, which)
	_button(p, false, which)


func _drag(from: Vector2, to: Vector2) -> void:
	_point(from)
	_button(from, true, MOUSE_BUTTON_LEFT)
	for i in 5: _point(from.lerp(to, (i + 1) / 5.0))
	_button(to, false, MOUSE_BUTTON_LEFT)
