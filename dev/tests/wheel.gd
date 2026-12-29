extends SceneTree
## The wheel at B gets its colours where they are plain black, and keeps every other. Needs nothing from the game: its parts are made up here.
## Run it after a change to `colour_wheel` in game/field.gd.

var failed := 0


func ok(what: String, yes: bool) -> void:
	failed += int(not yes)
	print("  %s  %s" % ["ok  " if yes else "FAIL", what])


func made(code: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = code
	ok("a made-up part compiles", s.reload() == OK)
	return s


func field(knows := true) -> Object:
	var f = made("""extends "res://scenario_box/game/field.gd"
var knows := true
func _can(_needs: Dictionary) -> bool: return knows
""").new()
	f.knows = knows
	return f


# A wheel with a colour of its own for each part, all of them shown as `shown`.
func wheel(names: Array, shown: Color) -> GDScript:
	var code := "extends RefCounted\n"
	var all := []
	for i in names.size():
		code += "static var %s := Color(0.5, 0.25, %f)\n" % [names[i], (i + 1) / 64.0]
		all.append("%s: Color(%f, %f, %f, %f)" % [names[i], shown.r, shown.g, shown.b, shown.a])
	return made(code + "static var _look_cols := {%s}\n" % ", ".join(all))


func _init() -> void:
	var smoke := Color(0.1, 0.1, 0.1, 0.5)
	var look := made("extends RefCounted\nstatic var SMOKE := Color(0.1, 0.1, 0.1, 0.5)\nstatic var GOLD := Color(1.0, 0.75, 0.5)\n")
	var words := made("extends RefCounted\nstatic var INK := Color(1.0, 1.0, 0.75)\nstatic var DIM := Color(0.75, 0.75, 0.75)\nstatic var MUTE := Color(0.5, 0.5, 0.5)\n")
	var f = field()
	var names: Array = f.WHEEL.keys()
	var black := wheel(names, Color.BLACK)
	f._scripts = {"ui/build_ring.gd": black, "ui/hud_look.gd": look, "ui/dossier.gd": words}
	f.colour_wheel()
	var now: Dictionary = black.get("_look_cols")
	ok("the disc can be seen through again", now[black.get("COL_BACK")] == smoke)
	ok("its words are bright", now[black.get("COL_TEXT")] == Color(1.0, 1.0, 0.75))
	ok("a line keeps how solid it is", now[black.get("COL_CURRENT")] == Color(1.0, 0.75, 0.5, 0.85))
	ok("a colour that is gone changes nothing", now[black.get("COL_COST_POOR")] == Color.BLACK and now.size() == names.size())

	var fine := wheel(names, Color(0.0, 0.5, 0.0))
	f._scripts["ui/build_ring.gd"] = fine
	f.colour_wheel()
	ok("a wheel that has its colours stays as it is", fine.get("_look_cols").values().all(func(c): return c == Color(0.0, 0.5, 0.0)))

	var other := made("extends RefCounted\nstatic var _look_cols := []\n")
	f._scripts["ui/build_ring.gd"] = other
	f.colour_wheel()
	ok("another kind of list is left alone", other.get("_look_cols") == [])

	var old = field(false)
	var left := wheel(names, Color.BLACK)
	old._scripts = {"ui/build_ring.gd": left, "ui/hud_look.gd": look, "ui/dossier.gd": words}
	old.colour_wheel()
	ok("without the game's part nothing happens", left.get("_look_cols").values().all(func(c): return c == Color.BLACK))

	# Where it is open, so that the goals can make way.
	var ring_script := made("extends Control\nvar open := false\nvar _centre := Vector2(900, 300)\nvar _r_out := 180.0\n")
	var command := made("extends Node\nvar _build_ring\n")
	var game: Node = made("extends Node\nvar command\n").new()
	f.get_game = func(): return game
	ok("no wheel before the battle has one", f.wheel_place() == Vector3.ZERO)
	game.command = command.new()
	ok("nor without one", f.wheel_place() == Vector3.ZERO)
	var ring: Control = ring_script.new()
	root.add_child(ring)
	game.command._build_ring = ring
	ok("nor while it is shut", f.wheel_place() == Vector3.ZERO)
	ring.open = true
	ok("open, it says where", f.wheel_place() == Vector3(900, 300, 180))
	f.knows = false
	ok("without the game's part there is none", f.wheel_place() == Vector3.ZERO)
	f.knows = true
	ring.free()
	ok("one that was deleted does no harm", f.wheel_place() == Vector3.ZERO)
	game.command.free()
	game.free()
	print("%d failed" % failed if failed > 0 else "all good")
	quit(1 if failed else 0)
