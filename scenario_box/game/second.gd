extends RefCounted
## The battle of a scenario in a program of its own, so that the window only has to draw. The only file that knows the game's own
## starter for that. The game starts the second program, joins the window to it and ends it. We only hand over which scenario it is.
## If there is no second program, for whatever reason, `begin` says so and the battle comes in the window as always.
## Not switched on for players yet: see `wanted` in battle.gd.

const NEEDS := {"core/solo_split.gd": ["i", "begin", "joined", "child_pid"],
	"core/net.gd": ["session", "is_client", "is_host", "clients", "stage", "last_reason"]}
const MARK := "the_scenario_box"             # what we hand over lies under this name in the game's own note for the second program
const NOTE := "DEFILADE_BATTLE"      # the game says there where that note is
const PATIENCE := 240.0              # seconds for the window to build the same map, once the battle is ready

var field                            # field.gd
var why_not := ""                    # why there is no second program, for the notes of the diary


## What the window handed over, if this program was started for a battle of ours. Otherwise {}.
static func handed() -> Dictionary:
	var path := OS.get_environment(NOTE)
	if path == "" or DisplayServer.get_name() != "headless" and not OS.has_environment("SCENARIO_BOX_TEST"):
		return {}
	var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	var note = f.get_var(false) if f != null else null
	return note[MARK] if note is Dictionary and note.get(MARK) is Dictionary else {}


func missing() -> Array:
	var out: Array = field.missing(NEEDS, {}, [])
	if out.is_empty() and not is_instance_valid(field.script("core/solo_split.gd").i):
		out.append("core/solo_split.gd: nobody there to start a second program")
	return out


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
	# The game may have started a program ahead of time. That one has read its mods already, before there was a scenario.
	var ahead = starter.get("ahead")
	if ahead != null and ahead.has_method("let_go"):
		ahead.let_go("a scenario begins")
	if not await starter.begin(c, picture, {MARK: hand}):
		why_not = "The game didn't start a second program. Its own log says why."
		return false
	# The starter is through as soon as the battle offers its match. Only then the window builds the map.
	var until := Time.get_ticks_msec() + int(PATIENCE * 1000)
	while is_linked() and not is_in() and Time.get_ticks_msec() < until:
		await field.tree.process_frame
	return true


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
