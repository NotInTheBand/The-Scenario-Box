extends SceneTree
# The battle clock of ours, on top of a game whose own never goes back:
#   godot --headless --no-header --path . --script dev/tests/clock.gd

class Game extends Node:
	var sim_time := 1000.0

var _bad := 0


func _init() -> void:
	var game := Game.new()
	var field = load("res://scenario_box/game/field.gd").new()
	field.get_game = func(): return game
	field.set_clock(0.0)
	_check("a battle begins at zero, however long the game has been running", field.clock() == 0.0)
	game.sim_time += 30.0
	_check("and goes on with the game", is_equal_approx(field.clock(), 30.0))
	field.set_clock(0.0)
	_check("once more on the same ground: at zero again", field.clock() == 0.0)
	field.set_clock(412.5)
	game.sim_time += 2.0
	_check("after loading: from where the save was", is_equal_approx(field.clock(), 414.5))
	game.free()
	print("All good." if _bad == 0 else "%d failed." % _bad)
	quit(1 if _bad > 0 else 0)


func _check(what: String, good: bool) -> void:
	print("%s  %s" % ["ok    " if good else "FAILED", what])
	if not good:
		_bad += 1
