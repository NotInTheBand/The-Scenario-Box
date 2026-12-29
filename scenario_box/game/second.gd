extends RefCounted
## The battle of a scenario in a program of its own, so that the window only has to draw. The only file that knows the game's own
## starter for that. The game starts the second program, joins the window to it and ends it. We only hand over which scenario it is.
## If there is no second program, for whatever reason, `begin` says so and the battle comes in the window as always.
## Not switched on for players yet: see `wanted` in battle.gd.

const NEEDS := {"core/solo_split.gd": ["i", "begin", "joined", "child_pid"],
	"core/net.gd": ["session", "is_client", "is_host", "clients", "stage", "last_reason"]}
const MATCH_NEEDS := {"core/mp_split.gd": ["i", "ensure", "child", "owner_link", "waiting", "_seats_of", "_seats_on"],
	"core/net_lobby.gd": ["i"]}
const MATCH_HAS := ["_begin", "_steam_host", "_lobby_id", "_quick_match", "active", "game"]      # what the one that is made needs
const MARK := "the_scenario_box"             # what we hand over lies under this name in the game's own note for the second program
const NOTE := "DEFILADE_BATTLE"      # the game says there where that note is
const EARLY := "DEFILADE_BATTLE_AHEAD"       # set in a program that was started before there was a battle for it
const AHEAD := ["pid", "line", "_look", "_from_ms", "_set", "_may", "_start", "let_go", "settings"]     # what `keep_ahead` needs of the game
const WAITS := 540.0                 # seconds that a program waits for a battle. The game itself gives up after 600
const PATIENCE := 240.0              # seconds for the window to build the same map, once the battle is ready

var field                            # field.gd
var runs := OS.is_process_running    # (pid) -> bool, tests give another
var _team_of := Callable()
var _tried := false                  # one was started ahead already since the page opened
var _match := false                  # the battle over there is one with others
var why_not := ""                    # why there is no second program, for the notes of the diary


## What the window handed over, if this program was started for a battle of ours. Otherwise {}.
static func handed() -> Dictionary:
	var path := OS.get_environment(NOTE)
	if path == "" or DisplayServer.get_name() != "headless" and not OS.has_environment("SCENARIO_BOX_TEST"):
		return {}
	var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	var note = f.get_var(false) if f != null else null
	if note is Dictionary and note.get("mp") is Dictionary and note.mp.get(MARK) is Dictionary:     # a match with others: `begin_match`
		return note.mp[MARK]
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
	_match = false
	var starter = field.script("core/solo_split.gd").i
	# A program that waits already (`keep_ahead`) takes this battle, by the game's own way.
	if not await starter.begin(c, picture, {MARK: hand}):
		why_not = "The second program didn't come up, or it ended too early. The game's own log says why."
		return false
	await _get_in()
	return true


# The starter is through as soon as the battle offers its match. Only then the window builds the map.
func _get_in() -> void:
	var until := Time.get_ticks_msec() + int(PATIENCE * 1000)
	while is_linked() and not is_in() and Time.get_ticks_msec() < until:
		await field.tree.process_frame


## Whether this version of the game can do it for a match with others, too.
func missing_match() -> Array:
	var out: Array = missing() + field.missing(MATCH_NEEDS, {}, [])
	if out.is_empty():
		var starter = field.script("core/mp_split.gd").ensure(field.game())
		out = MATCH_HAS.filter(func(n: String) -> bool: return not (n in starter or starter.has_method(n))).map(func(n: String) -> String: return "core/mp_split.gd: " + n)
	return out


## The same as `begin` for the host of a match: the game's own starter for hosts opens the battle in a second program and passes on to it
## what those who join send, while the lobby stays with this window. `people`: how many are waited for, this window one of them.
## After false the map can be built here, and the lobby is as it was.
func begin_match(c, picture, hand: Dictionary, people: int) -> bool:
	why_not = ""
	var lost := missing_match()
	if not lost.is_empty():
		why_not = "This version of the game lacks " + ", ".join(lost)
		return false
	var script: GDScript = field.script("core/mp_split.gd")
	var starter = script.ensure(field.game())
	var s = field.script("core/net.gd").session
	var lobby = field.script("core/net_lobby.gd").i
	var in_lobby: bool = is_instance_valid(lobby) and int(lobby.lobby) != 0
	var match_ = field.game().net_game
	starter.game = field.game()
	var seats: Dictionary = script._seats_of(s)
	var ours := seats.duplicate()
	ours.merge({"people": maxi(1, people), "owner_sid": int(str(hand.get("me", "0"))), "owner_name": str(s.my_name), "qm": false, "first": true, MARK: hand}, true)
	starter._lobby_id = int(lobby.lobby) if in_lobby else 0
	starter._quick_match = false
	# Otherwise this window would open the match itself as soon as its own map stands.
	var pending = match_._lobby_host_pending
	match_._lobby_host_pending = false
	var here := func() -> void:
		if in_lobby and is_instance_valid(lobby) and int(lobby.lobby) == starter._lobby_id and str(lobby.state) == "starting":
			lobby.ready_to_join_now()
	_match = true
	if not await starter._begin(c, ours, picture, starter._steam_host, here):
		_match = false
		script._seats_on(s, seats)
		match_._lobby_host_pending = pending
		why_not = "The game didn't start a second program for this match. Its own log says why."
		return false
	await _get_in()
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
	if not is_instance_valid(net.session) or not net.is_client():
		return false
	if _match:
		var starter = field.script("core/mp_split.gd").i
		return is_instance_valid(starter) and starter.active == true
	return field.script("core/solo_split.gd").joined()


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
	return why.begins_with("The battle stopped") or why.begins_with("The match stopped working")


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
	if is_match():                       # others may be in before it
		return net.session.clients.get(field.script("core/mp_split.gd").owner_link, {}).get("stage") == live
	return net.session.clients.values().any(func(c) -> bool: return c.get("stage") == live)


## Whether others are in this battle, too, or are waited for.
func is_match() -> bool:
	var script: GDScript = field.script("core/mp_split.gd")
	return script != null and "child" in script and script.child == true


## Whether everybody is in, or the game doesn't wait any longer. It lets the battle stand still until then.
func others_are_in() -> bool:
	return not is_match() or field.script("core/mp_split.gd").waiting() != true


## Everybody plays on the side of their role, as `_put_on_their_sides` in lobby.gd has it in one program. `team_of`: (Steam number) ->
## the number of the side, -1 for somebody the list doesn't know. Who may come in at all is the game's decision alone.
func put_on_sides(team_of: Callable) -> void:
	_team_of = team_of
	var s = field.script("core/net.gd").session
	if not is_instance_valid(s):
		return
	if not s.peers_changed.is_connected(_sort):
		s.peers_changed.connect(_sort)
	_sort()


func _sort() -> void:
	var s = field.script("core/net.gd").session
	if not is_instance_valid(s) or not _team_of.is_valid():
		return
	for number in s.clients:
		var one: Dictionary = s.clients[number]
		var team: int = _team_of.call(int(one.get("steam_id", 0)))
		if int(one.get("steam_id", 0)) != 0 and team >= 0:
			one["team"] = team
			one["force"] = 0
			if team < s.human_sides.size():
				s.human_sides[team] = true
