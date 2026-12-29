extends RefCounted
## The battle of a scenario in a program of its own, so that the window only has to draw. The only file that knows the game's own
## starter for that. The game starts the second program, joins the window to it and ends it. We only hand over which scenario it is.
## If there is no second program, for whatever reason, `begin` says so and the battle comes in the window as always.
## Not switched on for players yet: see `wanted` in battle.gd.

const NEEDS := {"core/solo_split.gd": ["i", "begin", "joined", "child_pid"],
	"core/net.gd": ["session", "is_client", "is_host", "clients", "stage", "last_reason"]}
const MARK := "the_scenario_box"             # what we hand over lies under this name in the game's own note for the second program
const NOTE := "DEFILADE_BATTLE"      # the game says there where that note is
const EARLY := "DEFILADE_BATTLE_AHEAD"       # set in a program that was started before there was a battle for it
const AHEAD := ["pid", "line", "_look", "_from_ms", "_set", "_may", "_start", "let_go", "settings"]     # what `keep_ahead` needs of the game
const WAITS := 540.0                 # seconds that a program waits for a battle. The game itself gives up after 600
const PATIENCE := 240.0              # seconds for the window to build the same map, once the battle is ready

var field                            # field.gd
var runs := OS.is_process_running    # (pid) -> bool, tests give another
var _tried := false                  # one was started ahead already since the page opened
var why_not := ""                    # why there is no second program, for the notes of the diary


## What the window handed over, if this program was started for a battle of ours. Otherwise {}.
static func handed() -> Dictionary:
	var path := OS.get_environment(NOTE)
	if path == "" or DisplayServer.get_name() != "headless" and not OS.has_environment("SCENARIO_BOX_TEST"):
		return {}
	var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	var note = f.get_var(false) if f != null else null
	return note[MARK] if note is Dictionary and note.get(MARK) is Dictionary else {}


## Whether this program was started ahead of time and doesn't know yet what for.
static func is_early() -> bool:
	return OS.get_environment(EARLY) != "" and OS.get_environment(NOTE) != "" and not FileAccess.file_exists(OS.get_environment(NOTE))


func missing() -> Array:
	var out: Array = field.missing(NEEDS, {}, [])
	if out.is_empty() and not is_instance_valid(field.script("core/solo_split.gd").i):
		out.append("core/solo_split.gd: nobody there to start a second program")
	return out


## Whether a program that was started ahead is up and only waits for its battle. Without one, starting it is most of the loading.
func waits() -> bool:
	var starter = field.script("core/solo_split.gd")
	var ahead = starter.i.ahead if starter != null and missing().is_empty() else null
	return ahead != null and "pid" in ahead and ahead.pid > 0 and ahead.get("_up") == true


## In place of building the map in the window. `c`: the game's settings of the battle, `picture`: its loading picture, `hand`: plain data for `handed`.
## True once the window is in the battle. After false nothing has happened, and the map can be built here.
## `broke_off` in the answer of `is_in` tells whether it got in after all.
func begin(c, picture, hand: Dictionary) -> bool:
	why_not = ""
	var lost := missing()
	if not lost.is_empty():
		why_not = "This version of the game lacks " + ", ".join(lost)
		return false
	var starter = field.script("core/solo_split.gd").i
	# A program that waits already (`keep_ahead`) takes this battle, by the game's own way.
	if not await starter.begin(c, picture, {MARK: hand}):
		why_not = "The game didn't start a second program. Its own log says why."
		return false
	# The starter is through as soon as the battle offers its match. Only then the window builds the map.
	var until := Time.get_ticks_msec() + int(PATIENCE * 1000)
	while is_linked() and not is_in() and Time.get_ticks_msec() < until:
		await field.tree.process_frame
	return true


## Has the second program start while the player still reads our page: that takes 20 seconds of the loading (real game, December
## 2026). The game does the same for its own pages and ends the program when nobody asks for it any more. So this is called again
## and again, at least once a second, and simply not any more once the page is left. It starts one once for each time on the page.
func keep_ahead() -> void:
	if not missing().is_empty():
		return
	var split: GDScript = field.script("core/solo_split.gd")
	var ahead = split.i.get("ahead")
	if ahead == null or not AHEAD.all(func(n: String) -> bool: return n in ahead or ahead.has_method(n)):
		return
	if ahead.pid <= 0:
		if _tried:
			return
		_tried = true
		# DefiladeSE switches this off for the game's own battles while the Box is there. For ours it was asked before.
		var was: bool = split.on
		split.on = true
		if ahead._may():                 # enough memory, and nothing else is going on
			ahead._start("SCENARIOS")
		split.on = was
	if ahead.pid <= 0:
		return
	if not runs.call(ahead.pid) or ahead.settings(field.game()) != ahead._set or Time.get_ticks_msec() - ahead._from_ms > WAITS * 1000.0:
		ahead.let_go("it can't be used for a scenario any more")
		return
	ahead._look = 2.0                    # the game doesn't know our page and would end it at its next look
	if ahead.line != null:
		ahead.line.hold()                # by this it knows that the window is still there


## The page is left, or a battle has begun.
func forget_ahead() -> void:
	_tried = false


## Whether this window still has its battle, also while its map is being built.
func is_linked() -> bool:
	var net: GDScript = field.script("core/net.gd")
	return field.script("core/solo_split.gd").joined() and is_instance_valid(net.session) and net.is_client()


## Whether this window is in the battle, with the map in its place.
func is_in() -> bool:
	var net: GDScript = field.script("core/net.gd")
	var g = field.game()
	return is_linked() and net.session.stage == net.get_script_constant_map().Stage.LIVE and is_instance_valid(g) and is_instance_valid(g.sandbox) and g.arena != null


## Why the battle is gone, in the game's words, or "".
func last_words() -> String:
	var s = field.script("core/net.gd").session
	return str(s.last_reason) if is_instance_valid(s) else ""


## Whether the battle's program broke down, and nobody left on purpose. `why`: the game's words.
func has_died(why: String) -> bool:
	return why.begins_with("The battle stopped")


# --- In the second program ------------------------------------------------------------------------------------------

## Whether the map stands and the match is offered to the window.
func is_offered() -> bool:
	var net: GDScript = field.script("core/net.gd")
	var g = field.game()
	return is_instance_valid(net.session) and net.is_host() and is_instance_valid(g) and is_instance_valid(g.sandbox) and g.arena != null


## Whether the window is in, too.
func window_is_in() -> bool:
	if not is_offered():
		return false
	var net: GDScript = field.script("core/net.gd")
	var live: int = net.get_script_constant_map().Stage.LIVE
	return net.session.clients.values().any(func(c) -> bool: return c.get("stage") == live)
