extends RefCounted
## Begins and ends the way between windows and battle (docs/way.md) and everything that uses it. Only while the switch in way_switch.gd is on.
## One of these for each process, whether the battle is here, at a friend's, or in a second program. Knows neither the game nor Steam.
##
## A part that uses the way adds itself once with `add`, and gets what it has of these:
##   battle_begins(way, scenario)   the battle is in this process: doors and boards go in here. `way` is way_battle.gd
##   battle_ends()
##   window_begins(way, scenario)   this window belongs to a battle, wherever that is. `way` is way_window.gd
##   window_ends(why)
##   tick(seconds)                  in every frame, whether there is a battle or not, before the way itself
## Each end comes exactly once for each beginning, on every way out, and while the line may still stand.

var battle                           # way_battle.gd, always the same one
var window                           # way_window.gd
var log_line := Callable()
var cost := 0                        # microseconds that the last frame took in here, for whoever measures

var _new_wire: Callable              # () -> a wire of its own, game/wire.gd or one like it
var _parts := []
var _battle_with := []               # the parts that have begun, so that one that is added later isn't ended
var _window_with := []


func setup(load_part: Callable, new_wire: Callable) -> bool:
	var of := {}
	for n in ["way_battle", "way_window", "way_line"]:
		of[n] = load_part.call("online/%s.gd" % n)
		if not of[n] is GDScript:
			return false
	_new_wire = new_wire
	battle = of.way_battle.new()
	window = of.way_window.new()
	for end in [battle, window]:
		end.line_script = of.way_line
		end.log_line = func(text: String) -> void: if log_line.is_valid(): log_line.call(text)
	return true


func add(part: Object) -> void:
	if not part in _parts:
		_parts.append(part)


## The battle is in this process. `who_is`: see way_battle.gd. `own_window`: the player sits here, too, and isn't in another program.
## `beside`: for a battle in a second program, by what it knows the player's own window: {"seal", "who"}, see way_battle.gd.
func begin_battle(scenario: Dictionary, who_is: Callable, own_window := true, beside := {}) -> void:
	end()
	battle.who_is = who_is
	battle.beside = beside
	battle.wire = _new_wire.call()
	battle.begin()
	for part in _parts.duplicate():
		if part.has_method("battle_begins"):
			_battle_with.append(part)
			part.battle_begins(battle, scenario)
	if own_window and battle.is_on():
		_begin_window(scenario, battle)


## The battle is in another process: a friend's, or the second program beside this one.
## `beside`: it is that second program, which got `window.seal()` and takes nobody else for its window.
func begin_window(scenario: Dictionary, beside := false) -> void:
	end()
	window.wire = _new_wire.call()
	_begin_window(scenario, null, beside)


func _begin_window(scenario: Dictionary, here, beside := false) -> void:
	window.begin(here, beside)
	for part in _parts.duplicate():
		if part.has_method("window_begins"):
			_window_with.append(part)
			part.window_begins(window, scenario)


## Out of the battle, whichever way. Twice does no harm.
func end(why := "") -> void:
	var parts := _window_with
	_window_with = []
	for part in parts:
		if is_instance_valid(part) and part.has_method("window_ends"):
			part.window_ends(why)
	if window != null:
		window.end()
	parts = _battle_with
	_battle_with = []
	for part in parts:
		if is_instance_valid(part) and part.has_method("battle_ends"):
			part.battle_ends()
	if battle != null:
		battle.end()


## For good: the mod is being taken out.
func let_go() -> void:
	end()
	_parts = []
	battle = null                    # both know us, and otherwise none of the three would ever go
	window = null


## In every frame, also while the battle is paused.
func tick(seconds: float) -> void:
	var from := Time.get_ticks_usec()
	for part in _parts:
		if part.has_method("tick"):
			part.tick(seconds)
	if battle != null:
		battle.tick(seconds)
	if window != null:               # one of the parts may have ended all of it just now
		window.tick(seconds)
	cost = Time.get_ticks_usec() - from


## How somebody is known outside of the way (their id in `who_is`), by their number in the battle. 0 for nobody.
func person(who: int) -> int:
	return battle.person(who) if battle != null else 0
