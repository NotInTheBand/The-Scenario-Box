extends Node
## Our own lobbies, through the game's own lobby and connection. The only file that knows the game's lobby.
## The game stays in charge of who gets in: passwords, removed and blocked players, versions, seats and joining are its
## own work, and nothing here goes around it. A lobby of ours carries another label, so neither list shows the other's.
##
## The game takes every lobby that opens on this computer for one of its own. So it doesn't hear of ours until ours has its
## label, and then gets it as one that was joined. Whatever is switched for that is switched back in `_give_back`, on every
## way out: a normal lobby afterwards has to be exactly as without this mod.
## After an update of the game, this is the file to mend. `missing` says what is no longer there.

signal changed                       # anybody or anything in our lobby
signal entered                       # we are in one of our lobbies now, opened or joined, also by an invitation
signal left(why: String)             # "" if the player wanted it
signal failed(why: String)           # opening or joining didn't work
signal match_is_open                 # to those who joined: the host's map is up, `go_in` leads there

const LABEL := "scenario_box"
const MOST_LISTED := 100
const NO_ANSWER := 20.0              # seconds until opening a lobby counts as failed
const LOST := 60.0                   # after that, no answer will come any more
const NEEDS := {
	"core/net_lobby.gd": ["i", "link", "lobby", "owner_id", "seats", "members", "state", "lines", "changed", "starting", "ready_to_join", "failed", "_pending", "_on_created",
		"_on_joined", "_making", "_quick_let_go", "_read_members", "_arbitrate", "set_map_word", "map_word", "take_seat", "seat_of", "set_ready", "is_ready", "can_start", "start",
		"join", "leave", "invite", "say", "in_lobby", "i_am_owner", "name_of", "joinable_now", "reopen"],
	"core/steam_link.gd": ["api", "on", "my_id", "my_name", "lobby_created", "create_room", "ask_lobbies", "lobby_data", "set_lobby_data", "member_data", "set_member_data",
		"member_count", "leave_lobby", "lobby_joined", "set_member_limit"],
	"core/lobby_door.gd": ["lets_sit", "at_door", "listed_lock", "listed_out", "kick", "kicked"],
	"core/net_game.gd": ["_lobby_starting", "_lobby_ready", "_lobby_host_pending", "_lobby_seats_wanted", "_check_schema"],
	"core/net.gd": ["session", "stop", "my_team", "my_force", "human_sides", "side_forces", "host_versus", "is_client", "is_host", "stage", "Stage", "clients",
		"peers_changed"],
	"core/build_stamp.gd": ["label"],
	"modes/sandbox_lobby.gd": ["WORD", "SEATS"],
}

var field                            # field.gd, for the game's scripts
var ours := 0                        # our lobby, 0 when there is none

var _lb: Node                        # the game's lobby
var _link: Node                      # its line to Steam
var _opening := {}                   # what the lobby is to carry, while Steam opens it
var _wait := 0.0
var _late := false                   # given up, but Steam may still answer
var _held := []                      # [signal, the game's own function] that don't hear anything for now
var _owner := 0
var _wanted := false                 # leaving was the player's wish
var _said_open := false
var _started := false                # the match was started here
var _connected := false              # the match connection of this computer is one of ours, or on its way
var _before := {}                    # what the start of a match changed in the game's session: name -> as it was
var _joining := false
var _join_wait := 0.0             # seconds until Steam should have answered
var _look_again := 0.0
var _checked := false
var _places := 0                     # how many our lobby holds
var _team_for := Callable()          # during a match of ours, on the host: (Steam number) -> number of the side
var _sides := []                     # and on which sides people play


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_give_back()


## What this needs and the game doesn't have. Without all of it there is no multiplayer of ours, and nothing is touched.
func missing() -> Array:
	var out: Array = field.missing(NEEDS, {}, [])
	if field.game() == null or not "net_game" in field.game():
		out.append("game: net_game")
	for path in NEEDS:
		var s: GDScript = field.script(path)
		if s == null:
			continue
		var has: Array = s.get_script_signal_list().map(func(x): return x.name) + s.get_script_constant_map().keys()
		for n in NEEDS[path]:
			if path + ": " + n in out and n in has:
				out.erase(path + ": " + n)
	return out


## Finds the game's lobby. False while there is none, for example without Steam.
func ready_to_use() -> bool:
	if _lb != null and is_instance_valid(_lb) and _link != null and is_instance_valid(_link):
		return _link.on
	_lb = null
	var script: GDScript = field.script("core/net_lobby.gd")
	var lb = script.i if script != null else null
	if lb == null or not is_instance_valid(lb) or lb.link == null or not is_instance_valid(lb.link):
		return false
	_lb = lb
	_link = lb.link
	_lb.changed.connect(_look)
	_lb.failed.connect(_game_failed)
	return _link.on


func _game_failed(why: String) -> void:
	if not _opening.is_empty() or ours != 0 or _joining:
		_joining = false
		failed.emit(why)


## Lets go of the game's lobby altogether, and looks for none any more. Not while one of ours is open or on its way: false.
func rest() -> bool:
	if ours != 0 or not _opening.is_empty() or _late or _joining:
		return false
	set_process(false)
	_checked = false
	_give_back()
	if _lb != null and is_instance_valid(_lb):
		_lb.changed.disconnect(_look)
		_lb.failed.disconnect(_game_failed)
	_lb = null
	_link = null
	return true


# --- Finding, opening, joining, leaving ----------------------------------------------------------

## Asks Steam for our lobbies. `done` gets a list of Dictionaries, whose texts come from strangers.
func find(done: Callable) -> void:
	if not ready_to_use():
		done.call([])
		return
	_link.ask_lobbies(LABEL, [["str", "game", LABEL], ["dist", 3], ["count", MOST_LISTED]], func(ids: Array) -> void:
		done.call(ids.slice(0, MOST_LISTED).map(_row)))


func _row(raw) -> Dictionary:
	var id := int(raw)
	var door: GDScript = field.script("core/lobby_door.gd")
	var out := {"lobby": id, "host": _link.lobby_data(id, "host"), "people": _link.member_count(id), "state": _link.lobby_data(id, "state"),
		"same_game": _link.lobby_data(id, "build") == _build(), "locked": door.listed_lock(_link, id) == true, "removed": door.listed_out(_link, id) == true, "marks": {}}
	for key in ["sbx", "sbx_id", "sbx_title", "sbx_print", "sbx_seats", "sbx_kind", "sbx_open", "sbx_about", "sbx_minutes", "sbx_needs", "sbx_roles", "sbx_eye", "sbx_saved"]:
		out.marks[key] = _link.lobby_data(id, key)
	return out


## Why no lobby can be opened or joined now, or "".
func why_not() -> String:
	if not ready_to_use():
		return "Steam isn't there. Start Steam, then start Defilade again."
	if not _opening.is_empty() or _late:
		return "Steam is still opening a lobby. Try again in a moment."
	if _lb.in_lobby():
		return "Leave the lobby you are in first."
	if _lb._making():
		return "The game is opening a lobby. Try again in a moment."
	return ""


## `marks`: what our lobby carries for others to read. `places`: how many it holds, the host included.
func open(marks: Dictionary, places: int) -> void:
	var why := why_not()
	if why == "" and not _lb._quick_let_go():
		why = "Leave the quick match first."
	if why != "":
		failed.emit(why)
		return
	_opening = {"marks": marks}
	_places = places
	_wait = NO_ANSWER
	_hold(_link.lobby_created, _lb._on_created)
	_hold(_link.lobby_joined, _lb._on_joined)
	_link.lobby_created.connect(_opened)
	# Search finds this kind of lobby, but Steam shows friends no button for it. So nobody without the Box walks in by it.
	_link.create_room(places)


func _opened(result: int, id: int) -> void:
	var marks: Dictionary = _opening.get("marks", {})
	var too_late := _late
	_opening = {}
	_late = false
	_link.lobby_created.disconnect(_opened)
	if result == 1 and not too_late:
		_link.set_lobby_data(id, "game", LABEL)
		_link.set_lobby_data(id, "build", _build())
		_link.set_lobby_data(id, "host", _link.my_name)
		_link.set_lobby_data(id, "state", "open")
		for key in marks:
			_link.set_lobby_data(id, key, marks[key])
	_give_back()
	if result != 1:
		if not too_late:
			failed.emit("Steam couldn't open a lobby (%d)." % result)
		return
	if too_late:
		_link.leave_lobby(id)
		return
	# From here on it is an ordinary lobby that was joined, with all of the game's own rules.
	_lb._pending = id
	_lb._on_joined(id, 0, false, 1)
	if _lb.lobby != id:
		failed.emit("The game didn't take the lobby.")
		return
	_lb.set_map_word(field.script("modes/sandbox_lobby.gd").WORD, true)
	_link.set_member_limit(id, _places)      # the kind of game brings a number of its own
	_link.set_member_data(id, "want", "w1")
	_lb._read_members()
	_lb._arbitrate()
	_look()


func join(id: int) -> void:
	var why := why_not()
	if why != "":
		failed.emit(why)
		return
	_joining = true
	_join_wait = NO_ANSWER
	_lb.join(id)


func leave() -> void:
	if ours == 0:
		return
	_wanted = true
	_lb.leave()
	_look()


# The game told that something changed. Is it our lobby, a new one, or none any more?
func _look() -> void:
	if ours != 0 and _lb.lobby != ours:
		var why := "" if _wanted else "The lobby is closed, or you are no longer in it."
		_out(why)
	if _lb.lobby != 0:
		_joining = false
	if ours == 0 and _lb.lobby != 0 and _link.lobby_data(_lb.lobby, "game") == LABEL:
		ours = _lb.lobby
		_owner = _lb.owner_id
		_wanted = false
		_started = false
		_said_open = false
		# In our lobby, our own code leads into the match: the host's map comes from the scenario, and nobody goes in
		# before they have it.
		var net = field.game().net_game
		if _lb.owner_id == me():
			_hold(_lb.starting, net._lobby_starting)
		_hold(_lb.ready_to_join, net._lobby_ready)
		_lb.ready_to_join.connect(_match_up)
		# Since version 0.1.275 the game leads to its own lobby page when the host leaves. Ours closes the lobby and says why.
		if net.has_method("_host_left"):
			_hold(_lb.changed, net._host_left)
		entered.emit()
	if ours == 0:
		return
	# The story runs on the host's computer. With another owner there is nobody to run it.
	if _lb.owner_id != _owner and _owner != 0 and _lb.owner_id != 0:
		var was := ours
		_out("The host has left, so the lobby is closed.")
		if _lb.lobby == was:
			_lb.leave()
		return
	# Start on the game's own page would load the game's battle, not the scenario.
	if i_am_host() and _lb.state == "starting" and not _started:
		_lb.reopen()
		failed.emit("Start from The Scenario Box's page. The game's own page doesn't know the scenario.")
		return
	if not i_am_host() and not _said_open and _lb.joinable_now():
		_match_up()
	if _lb.state in ["open", "starting"]:       # Steam may leave out "open" between two matches
		_said_open = false
	if _lb.state == "open":
		_started = false
	changed.emit()


func _out(why: String) -> void:
	if ours == 0:
		return
	ours = 0
	_owner = 0
	_wanted = false
	_give_back()
	left.emit(why)


func _match_up() -> void:
	# At the game's own door, nobody can go in yet. `_look` asks again.
	if not _said_open and ours != 0 and not i_am_host() and _lb.joinable_now():
		_said_open = true
		match_is_open.emit()


# --- What the room wants to know --------------------------------------------------------------------

func me() -> int:
	return _link.my_id if _link != null else 0


func host() -> int:
	return _owner


func i_am_host() -> bool:
	return ours != 0 and _owner == me()


## [{"id", "name", "seat", "ready"}]. Names come from strangers.
func people() -> Array:
	var out := []
	for id in _lb.members if ours != 0 else {}:
		out.append({"id": int(id), "name": _lb.name_of(id), "seat": _lb.seat_of(id), "ready": _lb.is_ready(id)})
	return out


## Whether the game itself lets this person take part.
func lets_in(id: int) -> bool:
	return ours != 0 and _lb.members.has(id) and field.script("core/lobby_door.gd").lets_sit(_lb, id) == true


## The host removes somebody from the lobby, with the game's own function. The game tells them, and keeps them out of this
## lobby for good. Not while a match runs: the game has no way to take one player out of a battle.
func remove(id: int) -> String:
	if not can_remove() or id == me() or not _lb.members.has(id):
		return "Players can only be removed by the host, and before the match begins."
	var door: GDScript = field.script("core/lobby_door.gd")
	door.kick(_lb, id)
	return "" if door.kicked(_lb, id) == true else "The game didn't remove this player. Try it on the game's own page."


func can_remove() -> bool:
	return i_am_host() and state() == "open"


## True while the game wants a password from this player. Its own page asks for it.
func at_the_door() -> bool:
	return ours != 0 and field.script("core/lobby_door.gd").at_door(_lb) == true


func mark(key: String) -> String:
	return _link.lobby_data(ours, key) if ours != 0 else ""


func set_mark(key: String, value: String) -> void:
	if i_am_host() and mark(key) != value:
		_link.set_lobby_data(ours, key, value)


## The host: how many our lobby holds from now on. Nobody has to leave when it holds fewer than before.
func set_places(places: int) -> void:
	if i_am_host() and places != _places:
		_places = places
		_link.set_member_limit(ours, places)


func mark_of(id: int, key: String) -> String:
	return _link.member_data(ours, id, key) if ours != 0 else ""


func set_my_mark(key: String, value: String) -> void:
	if ours != 0 and mark_of(me(), key) != value:
		_link.set_member_data(ours, key, value)


func seats() -> Array:
	return Array(field.script("modes/sandbox_lobby.gd").SEATS)


func take_seat(seat: String) -> void:
	if ours != 0:
		_lb.take_seat(seat)


## The game's own ready mark. Its rule is that a match starts only when everyone seated has it.
func set_ready(yes: bool) -> void:
	if ours != 0:
		_lb.set_ready(yes)


func lines() -> Array:
	return _lb.lines if ours != 0 else []


func say(text: String) -> void:
	if ours != 0:
		_lb.say(text)


func invite() -> void:
	if ours != 0:
		_lb.invite()


## The state of the match: "open", "starting", "ready" or "playing".
func state() -> String:
	return _lb.state if ours != 0 else ""


func same_game() -> bool:
	return ours == 0 or mark("build") == _build()


## False if somebody picked another kind of game on the game's own lobby page.
func still_ours() -> bool:
	return ours == 0 or _lb.map_word() == field.script("modes/sandbox_lobby.gd").WORD


func steam() -> Object:
	return _link.api if _link != null else null


func _build() -> String:
	return str(field.script("core/build_stamp.gd").label())


# --- Into the match -----------------------------------------------------------------------------------

## The host, before the map is loaded. "" if the game agrees, otherwise its reason. Once the map stands, the game opens it
## for the others and waits until `others` of them are in, two minutes at most.
## `team_for`: (Steam number) -> the side on which somebody plays, from 0 on, of `sides`. It counts for whoever comes later, too, and not
## the seat in the game's lobby, of which there are only three on a side.
func start_match(others: int, team_for: Callable, sides := 2) -> String:
	if not i_am_host():
		return "Only the host starts."
	var why: String = _lb.can_start()
	if why != "":
		return why
	var net = field.game().net_game
	var s = field.script("core/net.gd").session
	if net == null or s == null:
		return "The game isn't ready to host."
	net._check_schema()
	s.stop("")
	_connected = true
	for n in ["my_team", "my_force", "human_sides", "side_forces", "host_versus"]:
		_before[n] = s.get(n).duplicate() if s.get(n) is Array else s.get(n)
	_team_for = team_for
	_sides = []
	_sides.resize(maxi(sides, 2))
	_sides.fill(false)
	for id in _lb.members:
		_sides[team_for.call(int(id))] = true
	s.my_team = team_for.call(me())
	s.my_force = 0
	s.human_sides = _sides.duplicate()
	s.side_forces = _sides.map(func(_yes): return 1)
	s.host_versus = _sides.count(true) > 1
	s.peers_changed.connect(_put_on_their_sides)
	net._lobby_seats_wanted = others
	net._lobby_host_pending = true
	# Tells the others that the map is being built.
	_started = true
	why = _lb.start()
	if why != "":
		_started = false
		end_match()
	return why


# Everybody who comes into the match plays on the side of their role. Whether they may come in at all is decided by the game
# alone, and nothing here touches that.
func _put_on_their_sides() -> void:
	var s = field.script("core/net.gd").session
	if not _team_for.is_valid() or s == null or not is_instance_valid(s):
		return
	for number in s.clients:
		var one: Dictionary = s.clients[number]
		var id := int(one.get("steam_id", 0))
		if id != 0:
			one["team"] = _team_for.call(id)
			one["force"] = 0
			_sides[one.team] = true
	s.human_sides = _sides.duplicate()


## Those who joined: whether they are in the battle.
func is_in() -> bool:
	var net: GDScript = field.script("core/net.gd")
	return net.is_client() and net.session != null and net.session.stage == net.get_script_constant_map().Stage.LIVE


## The host: whether the game has stopped waiting for the others.
func match_runs() -> bool:
	return state() == "playing"


## The match is over on this computer, or didn't begin. The game keeps the connection for a next match, also after the lobby
## was left, and as long as it is open this computer counts as online: no battle alone could start. The next match opens a
## new one. A connection that isn't from a match of ours is left alone. Also needed when our lobby is gone already.
## Also puts back what start_match changed, whether the match opened or not.
func end_match() -> void:
	if not _connected:
		return
	_connected = false
	_team_for = Callable()
	var before := _before
	_before = {}
	if not before.is_empty() and field.game() != null:
		var match_ = field.game().net_game
		if is_instance_valid(match_):
			match_._lobby_host_pending = false
			match_._lobby_seats_wanted = 0
	var net: GDScript = field.script("core/net.gd")
	if net == null or net.session == null or not is_instance_valid(net.session):
		return
	if net.session.peers_changed.is_connected(_put_on_their_sides):
		net.session.peers_changed.disconnect(_put_on_their_sides)
	if net.is_host() or net.is_client():
		net.session.stop("The match is over.")
	for n in before:
		net.session.set(n, before[n])


## The host, if the map couldn't be loaded or the battle is over.
func reopen() -> void:
	if i_am_host():
		field.game().net_game._lobby_host_pending = false
		_lb.reopen()


## Whether the host's match takes somebody in now.
func can_go_in() -> bool:
	return ours != 0 and not i_am_host() and _lb.joinable_now() == true


## Those who joined: into the host's match, by the game's own way.
func go_in() -> void:
	if ours == 0 or i_am_host() or not _lb.joinable_now():
		return
	_connected = true
	var s = field.script("core/net.gd").session
	if s != null and "last_reason" in s:
		s.last_reason = ""           # an older one would be told as the reason of this match
	field.game().net_game._lobby_ready()


## Those who joined: whether there is a connection to the host's match, or one is being made.
func is_linked() -> bool:
	return field.script("core/net.gd").is_client() == true


## Why the connection of the last match ended, in the words of the game or the host, or "". Not if this player left.
## Can come from another computer, so whoever shows it cleans it first.
func why_ended() -> String:
	var s = field.script("core/net.gd").session
	if s == null or not "last_reason" in s or not s.last_reason is String:
		return ""
	return "" if "my_name" in s and s.last_reason == "%s left the match." % s.my_name else s.last_reason


# While our lobby is there, only our own code leads into its match: the story, the houses and the copy of the saved war
# belong to it. A connection from elsewhere is closed, and the player reads which way works.
func _only_our_way() -> void:
	if ours == 0 or _connected or i_am_host() or not is_linked():
		return
	field.script("core/net.gd").session.stop("The match is over.")
	failed.emit("Use \"Join the battle\" in The Scenario Box. The game's own way in doesn't bring the scenario along.")


# --- Holding back and giving back --------------------------------------------------------------------

func _hold(from: Signal, theirs: Callable) -> void:
	if from.is_connected(theirs):
		from.disconnect(theirs)
		_held.append([from, theirs])


func _give_back() -> void:
	for h in _held:
		var from: Signal = h[0]
		if is_instance_valid(from.get_object()) and h[1].is_valid() and not from.is_connected(h[1]):
			from.connect(h[1])
	_held = []
	if _lb != null and is_instance_valid(_lb) and _lb.ready_to_join.is_connected(_match_up):
		_lb.ready_to_join.disconnect(_match_up)


func _process(seconds: float) -> void:
	_only_our_way()
	if _joining:
		_join_wait -= seconds
		if _join_wait <= 0.0:
			_joining = false
			failed.emit("Steam doesn't answer. Try again in a moment.")
	# Somebody may be invited before our menu was ever opened.
	if _lb == null:
		_look_again -= seconds
		if _look_again <= 0.0:
			_look_again = 1.0
			# After an update of the game, nothing here may stumble in a normal lobby either.
			if not _checked and field.game() != null and field.menu_is_up():
				_checked = true
				if not missing().is_empty():
					set_process(false)
					return
			if _checked and ready_to_use():
				_look()
	if not _opening.is_empty() or _late:
		_wait -= seconds
		if _wait <= -LOST and _late:
			_late = false
			_link.lobby_created.disconnect(_opened)
			_give_back()
		elif _wait <= 0.0 and not _late:
			# The game still doesn't hear of it: a lobby that opens after all would get the game's normal label.
			_late = true
			_opening = {}
			failed.emit("Steam doesn't answer. Try again in a moment.")
