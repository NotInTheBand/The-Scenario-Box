extends RefCounted
## What happens in one of our lobbies: who has the Box, who has the scenario, how the host sends it, what differs, who sits
## where, and the way into the match. It knows neither the game nor Steam: `lobby` (game/lobby.gd) and `line`
## (send/steam_line.gd) do. It draws nothing either: `view` says what the window shows.
## It advises and refuses nothing. The game's own rules on who gets in come first, always.

signal changed
signal said(message: Dictionary)      # to main.gd: "play_host", "play_guest", "heard", "gone"

const RULES := "1"                    # version of the marks and messages in docs/sending.md
const SETTLING := 6.0                 # seconds for the marks of somebody new to arrive
const LOOK := 0.5                     # seconds between two looks at the lobby
const FEWEST_PLACES := 6              # of a lobby, also for a scenario with fewer roles
const TRIP := 60.0                    # seconds for which a match on its way to the next map waits for everybody
const REST := 3.0                     # seconds after a match until our own connection may open again
const MOST_WORDS := 200               # of a line in the chat that we show
const MOST_READ := 600                # of each text about a role
const ABOUT := 300                    # letters about the scenario in the list of lobbies
const TELLS := "This is a Scenario Box game. You need the free mod The Scenario Box to play it."

var lobby                             # game/lobby.gd
var line                              # send/steam_line.gd, only while nobody is in a match
var notes                             # online/notes.gd, during one
var giver                             # send/giver.gd, on the host
var taker                             # send/taker.gd, for those who join
var parcels                           # send/parcel.gd
var letters                           # send/letters.gd
var same                              # online/same.gd
var cast                              # online/cast.gd: who has which role
var eye                               # gods_eye/agreement.gd: who agrees to Gods Eye View
var eye_of: Callable                  # (scenario) -> what it lets the host do with that
var eye_role: Callable                # (scenario, role) -> what that role has of it by itself
var eye_limits: Callable              # (scenario, role) -> the limits that count for it, as `told` in gods_eye/rights.gd
var others_too := false               # whether players who joined can have it
var manager                           # manager/link.gd, only for how a lobby names the mods it needs
var page_of: Callable                 # (id of a mod) -> its page on Nexus Mods, or 0
var again := func(text): return text  # the player's language for what words.json says in English
var open_pack: Callable               # (folder) -> reader, or null
var mine_with: Callable               # (id) -> [folder] of packs on this computer with this id
var sides_of: Callable                # (scenario's sides) -> {side: its number in the game}
var box_version := ""

var role := ""                        # "", host, guest
var pack := ""                        # folder of the scenario on this computer, "" until it is here
var scenario := ""
var level := "normal"                 # the difficulty, which the host picks
var running := false                  # this computer is in the match, or on its way

var _reader
var _parcel := {}
var _stopped := ""                    # why the scenario can't be sent, for the host
var _left_out := []                    # its sounds and pictures that are too large to be sent, for the host
var _next := 0.0
var _line_open := false
var _rest := 0.0
var _trip := {}                       # the host, between two maps: {"left": seconds, "start": what the next battle gets, "tried": reason of the game}
var _people := {}                     # id -> {"box", "seat", "ready", "state", "why", "mods"} from the last look
var _numbers := {}                    # id -> number for the window
var _greeted := {}
var _share_mods := false
var _their_mods := {}                 # id -> list, only after both said yes
var _ready := false
var _age := 0.0                       # seconds in this lobby
var _cast_is := []                    # the scenario that `cast` is about
var _roles := []                      # its roles in words, for the window
var saved_of := func(_folder: String, _scenario: String, _slot: String) -> Dictionary: return {}   # what main.gd knows of a save, {} if nobody can go on from it
var level_for := func(_folder: String, _scenario: String, _reader_) -> String: return level        # which level main.gd says is chosen for a scenario
var _saved := {}                      # on the host: the save from which this lobby goes on, {slot, time, level, seats}, or {}
var _my_wish := ""                    # the last one, for the host and until Steam has it
var _since := {}                      # Steam number -> _age when they came into the lobby
var _eye_first := false               # the lobby was opened with Gods Eye View
var _eye_say := {}                    # Steam number -> whether the host wants them to have it. It goes before what a role says
var _eye_roles := {}                  # role -> true: whoever has it has Gods Eye View
var _eye_asked := []                  # Steam numbers of those for whom the host asks in this battle
var _asked := ""                      # what the lobby asked about Gods Eye View at the last look
var _given := []                      # [role I wished for, role the host gave me], until I pick again
var _chose := false                 # I picked a role and don't have it yet
var _moved := ""                    # the role that the host moved me to, until I pick again or the match begins
var _played := false                # a match of this lobby is over
var _was := []                       # my role at the last look, and whether the host gave it
var _looks := false                   # one of my own packs is being checked
var _looked_for := []                 # what my own packs were searched for last, and the one that was found
var _match_open := false
var _mods_seen := ""
var _received_for := {}               # {"print", "folder"} of `_received_with`, looked up once for each scenario
var _print_of := {}                   # id -> {folder: fingerprint} of my packs, for this lobby
var _version_of := {}                 # folder -> its version in words
var _mods_sent := {}


# --- In and out -----------------------------------------------------------------------------------------

## The host: opens a lobby for a scenario. `kind`: "everyone" or "invited". `with_eye`: with Gods Eye View from the start.
## `slot`: a save of it, to go on from there.
func open(folder: String, name_: String, kind := "everyone", with_eye := false, slot := "") -> void:
	if role != "":                        # the one that is open keeps its scenario. Another goes through `choose`
		return
	_eye_first = with_eye
	var why := _choose(folder, name_, slot)
	if why != "":
		said.emit({"m": "problem", "text": why})
		return
	var marks := _marks()
	marks["sbx_open"] = "" if kind == "everyone" else "invited"
	lobby.open(marks, _places())


## The host: another scenario, or the same one after a change.
func choose(folder: String, name_: String, slot := "") -> void:
	if role != "host" or running:
		return
	_trip = {}
	var why := _choose(folder, name_, slot)
	if why != "":
		said.emit({"m": "problem", "text": why})
		return
	var marks := _marks()
	for key in marks:
		lobby.set_mark(key, marks[key])
	lobby.set_places(_places())
	giver.setup(_parcel)
	_look()


## The host: from one map to the next, both in the same pack. Everybody keeps their role if it is there, too. The match begins by
## itself once everybody has come back, or after a minute without them: they can come in later. `start`: what goes along for the battle.
func travel(folder: String, name_: String, start_: Dictionary) -> void:
	if role != "host" or running:
		return
	var had: Dictionary = {}
	for n in cast.roles:
		had[n] = cast.roles[n].duplicate(true)
	var by_host: bool = cast.by_host
	eye.sets_out()
	choose(folder, name_)
	if scenario != name_ or pack != folder:
		eye.arrives()
		return
	for n in had:
		if _people.has(had[n].id) and cast.role_of(had[n].id) != n and cast.give(had[n].id, n):
			cast.keep(had[n].id, had[n].kept)
	cast.by_host = by_host
	_look()
	eye.arrives()
	_trip = {"left": TRIP, "start": start_, "tried": ""}


func is_travelling() -> bool:
	return _trip.get("left", 0.0) > 0.0


# In every frame between two maps.
func _travel_on(seconds: float) -> void:
	if not is_travelling() or running or _rest > 0.0:
		return
	_trip.left -= seconds
	var here := others().filter(func(id): return seat_of(id) != "" and _people[id].box)
	if _trip.left > 0.0 and not here.all(func(id): return _people[id].state == "ready"):
		return
	var why := start()
	if why == "":
		return
	_trip.tried = why
	if _trip.left <= 0.0:                 # now the host presses Start, and what goes along is still there
		said.emit({"m": "problem", "text": "The next map couldn't be started by itself. " + why})


## The host: from the start after all.
func from_the_start() -> void:
	if role == "host" and not running:
		_go_on_from("")
		_next = 0.0


## The host's battle was saved in this place, so the next one goes on from there. "" if there is nothing left to go on with.
func saved_in(slot: String) -> void:
	if role == "host":
		_go_on_from(slot)


func _go_on_from(slot: String) -> void:
	if slot != "":
		_trip = {}
	_saved = saved_of.call(pack, scenario, slot) if slot != "" else {}
	lobby.set_mark("sbx_saved", _saved_mark())
	lobby.set_mark("sbx_level", _level())


func _saved_mark() -> String:
	return "" if _saved.is_empty() else str(int(_saved.time))


# As it was when that battle was saved.
func _level() -> String:
	return level if _saved.is_empty() else _saved.level if _saved.level != "" else "normal"


func _choose(folder: String, name_: String, slot: String) -> String:
	var r = open_pack.call(folder)
	if r == null or not r.scenarios.has(name_):
		return "This scenario can't be read any more."
	var from: Dictionary = saved_of.call(folder, name_, slot) if slot != "" else {}
	if slot != "" and from.is_empty():
		return "The saved battle isn't there any more."
	_saved = from
	_reader = r
	pack = folder
	scenario = name_
	level = level_for.call(folder, name_, r)
	_parcel = parcels.list_of(r, name_)
	_stopped = parcels.why_not_send(r, _parcel)
	_left_out = parcels.left_out(r, name_)
	return ""


func _marks() -> Dictionary:
	var s: Dictionary = _reader.scenarios[scenario]
	var sides := {}
	for seat in s.get("seats", {}).values():
		sides[seat.get("side", "")] = true
	var seats := mini(s.get("seats", {}).size(), cast.MOST_PLAYERS)      # there may be more roles, but not more players
	return {"sbx": RULES, "sbx_id": _parcel.id, "sbx_scenario": scenario, "sbx_title": _parcel.title, "sbx_print": _parcel.print.left(16), "sbx_seats": str(seats),
		"sbx_kind": "versus" if sides.size() > 1 else "together", "sbx_about": parcels.shown(_reader.words(s.get("about", "")), ABOUT),
		"sbx_minutes": str(int(s.get("minutes", 0))), "sbx_level": _level(), "sbx_saved": _saved_mark(), "sbx_needs": manager.needs_text(_parcel.needs + _plays_with().filter(func(n): return not n in _parcel.needs), page_of)}


# How many the lobby holds: everybody who can have a role, and one more, because the host may lead from above without one.
func _places() -> int:
	return clampi(_reader.scenarios[scenario].get("seats", {}).size() + 1, FEWEST_PLACES, cast.MOST_PLAYERS)


## lobby.entered leads here.
func enter() -> void:
	var was_pack := pack
	var was_name := scenario
	var was_saved := _saved
	_forget()
	role = "host" if lobby.i_am_host() else "guest"
	line.may_talk = may_talk
	line.heard = _hear
	notes.may_talk = may_talk
	notes.heard = _hear_note
	if role == "host":
		pack = was_pack
		scenario = was_name
		_saved = was_saved
		eye.wish(eye.known if _eye_first else [])
		_reader = open_pack.call(pack)
		giver.bytes_of_file = func(path: String) -> PackedByteArray: return _reader.bytes(path)
		giver.post = line.post
		giver.setup(_parcel)
	else:
		taker.post = line.post
		taker.host = lobby.host()
	lobby.set_my_mark("sbx", "%s:%s" % [RULES, box_version.left(20)])
	# The game waits until everyone seated is ready in its own sense. Whether somebody wants to begin is shown beside
	# their name, and the host decides. So the Box of each player gives the game's mark for them.
	lobby.set_ready(true)
	_look()


## lobby.left leads here.
func leave() -> void:
	if running:
		_rest = REST
	notes.end()
	_close_line()
	if role == "guest":
		taker.leave()
	for id in giver.guests.keys():
		giver.leave(id)
	_forget()
	changed.emit()


func _forget() -> void:
	role = ""
	pack = ""
	scenario = ""
	running = false
	_saved = {}
	_trip = {}
	_reader = null
	_people = {}
	_since = {}
	_numbers = {}
	_greeted = {}
	_their_mods = {}
	_mods_sent = {}
	_share_mods = false
	_ready = false
	_age = 0.0
	_cast_is = []
	_roles = []
	_my_wish = ""
	_given = []
	_was = []
	_chose = false
	_moved = ""
	_played = false
	cast.begin({}, {}, "")
	cast.by_host = false
	eye.begin([], "")
	_eye_say = {}
	_eye_roles = {}
	_eye_asked = []
	_asked = ""
	_looked_for = []
	_looks = false
	_match_open = false
	_mods_seen = ""
	_print_of = {}
	_received_for = {}
	_next = 0.0


## Who may exchange messages with us. Asked again for every message.
func may_talk(id: int) -> bool:
	if role == "" or id == lobby.me() or not lobby.lets_in(id) or not _has_box(id):
		return false
	return role == "host" or id == lobby.host()


func _has_box(id: int) -> bool:
	return lobby.mark_of(id, "sbx").get_slice(":", 0) == RULES


# --- Every frame ----------------------------------------------------------------------------------------

func tick(seconds: float, in_battle := false) -> void:
	if role == "":
		return
	if not same.done and not in_battle:
		same.step()
	_rest -= seconds
	_age += seconds
	eye.tick(seconds)
	if _line_open:
		line.tick(seconds)
		if role == "guest":
			taker.tick(seconds)
		elif _stopped == "":
			giver.tick(seconds)
	if running:
		notes.tick(seconds, others())
	_travel_on(seconds)
	_next -= seconds
	if _next <= 0.0:
		_next = LOOK
		_look()


func _look() -> void:
	if role == "":
		return
	_keep_line()
	if same.done and _mods_seen == "":
		_mods_seen = same.code
		lobby.set_my_mark("sbx_mods", same.code)
	var now := {}
	for p in lobby.people():
		var id: int = p.id
		_since.get_or_add(id, _age)
		now[id] = {"name": parcels.shown(str(p.name), 40), "seat": p.seat, "box": _has_box(id), "version": parcels.shown(lobby.mark_of(id, "sbx").get_slice(":", 1), 20),
			"state": _state_of(id), "ready": lobby.mark_of(id, "sbx_ready") == "1" and (eye.on().is_empty() or eye.answer_of(id) != ""), "mods": lobby.mark_of(id, "sbx_mods")}
		if role == "host" and id != lobby.me():
			_look_after(id, now[id])
	for id in _people:
		if not now.has(id):
			line.leave(id)
			giver.leave(id)
			_since.erase(id)
			_greeted.erase(id)
			_their_mods.erase(id)
			_mods_sent.erase(id)
	_people = now
	if role == "guest":
		_look_at_mine()
	if _share_mods:
		_send_mods()
	_look_at_roles()
	_look_at_eye()
	_sit()
	# Only now, because the role isn't known before the scenario is here: whoever got it while the match began would play without one.
	# The game has the last word on who gets in: somebody may still have to give the password.
	if role == "guest" and pack != "" and _match_open and not running and lobby.can_go_in() and not eye.holds(lobby.me()):
		_go_in()
	changed.emit()


# What somebody has. "ready" counts only for what the lobby plays now, or a match could begin with two scenarios.
func _state_of(id: int) -> String:
	var state: String = lobby.mark_of(id, "sbx_state")
	return "" if state == "ready" and lobby.mark_of(id, "sbx_have") != _wanted() else state


# The scenario of this lobby, as a mark: two scenarios of one pack have the same fingerprint.
func _wanted() -> String:
	return "%s.%s" % [lobby.mark("sbx_print"), lobby.mark("sbx_scenario")]


# Our own connection and a match never run beside each other: Steam tells the whole game about every connection, and
# whether one of ours could throw somebody out of a match isn't known. So everybody closes theirs before the match, and
# the host calls only those who say that theirs is open again.
func _keep_line() -> void:
	if running or lobby.state() != "open":
		_close_line()
	elif not _line_open and _rest <= 0.0 and _can_send():
		_line_open = true
		line.open(lobby.steam(), role == "guest")
		if role == "guest":
			taker.again()
	if role == "guest":
		lobby.set_my_mark("sbx_line", "1" if _line_open else "0")


func _close_line() -> void:
	if not _line_open:
		return
	_line_open = false
	line.close()
	for id in giver.guests.keys():
		giver.leave(id)


# The host's look at one of the others.
func _look_after(id: int, p: Dictionary) -> void:
	if not p.box:
		# Never contacted. One line in the lobby's own chat, once, after a moment in which their mark may still come.
		_greeted[id] = _greeted.get(id, 0) + 1
		if _greeted[id] == 10 and lobby.lets_in(id):
			lobby.say(TELLS)
		return
	if not may_talk(id):
		return
	if _line_open and lobby.mark_of(id, "sbx_line") == "1":
		line.call_player(id)
		if not giver.guests.has(id):
			giver.offer(id)
	else:
		line.leave(id)
		giver.leave(id)


func _look_at_mine() -> void:
	var state: String = taker.state
	var wanted := _wanted()
	# The host has picked another one, and it isn't here yet.
	if state == "ready" and "%s.%s" % [taker.parcel.print.left(16), taker.parcel.scenario] != wanted:
		state = ""
	# Without a connection nothing can come, but the right scenario may be here already.
	if state == "" and not _line_open:
		var own := _own_with(lobby.mark("sbx_print"))
		if own == "":
			own = _received_with(lobby.mark("sbx_print"))
		if [wanted, own] != _looked_for:
			_looked_for = [wanted, own]
			_find_own(own)
		state = "checking" if _looks else "ready" if scenario != "" else "missing"
	elif state == "ready":
		_received_for = {}             # it may have come just now
		pack = taker.folder
		scenario = taker.parcel.scenario
	else:
		pack = ""
		scenario = ""
		_looked_for = []
		_received_for = {}
		_looks = false
	if pack == "":
		_reader = null
	elif _reader == null or _reader.folder != pack:
		_reader = open_pack.call(pack)
	if state == "ready":
		lobby.set_my_mark("sbx_have", wanted)
	lobby.set_my_mark("sbx_state", state if state in ["getting", "checking", "ready", "refused", "missing"] else "asked" if state in ["offered"] else "no" if state in ["no", "lost"] else "")
	if lobby.state() == "open":           # that match is over
		_match_open = false


func _can_send() -> bool:
	return line.missing(lobby.steam()).is_empty()


# A pack on this computer with this fingerprint, "" if there is none.
func _own_with(short: String) -> String:
	for folder in _own():
		if _own()[folder].left(16) == short and short.length() == 16:
			return folder
	return ""


# The same among what came from hosts, "" if it isn't there. Somebody who got it here and dropped out comes back with that.
# Its files are read anew, because the folder's name alone proves nothing.
func _received_with(short: String) -> String:
	if _received_for.get("print") != short:
		_received_for = {"print": short, "folder": ""}
		for e in taker.store.list():
			if e.key == short and e.id == lobby.mark("sbx_id"):
				var r = open_pack.call(e.folder)
				if r != null and not r.scenarios.is_empty() and parcels.list_of(r, r.scenarios.keys()[0]).print.left(16) == short:
					_received_for.folder = e.folder
	return _received_for.folder


# Fingerprints of my packs with the id that the lobby names.
func _own(id := "") -> Dictionary:
	if id == "":
		id = lobby.mark("sbx_id")
	if not parcels.is_name(id):
		return {}
	if not _print_of.has(id):
		_print_of[id] = {}
		for folder in mine_with.call(id):
			var r = open_pack.call(folder)
			if r != null and not r.scenarios.is_empty():
				_print_of[id][folder] = parcels.list_of(r, r.scenarios.keys()[0]).print
				var mod = JSON.parse_string(r.bytes("mod.json").get_string_from_utf8()) if r.files.has("mod.json") else null
				_version_of[folder] = parcels.shown(str(mod.get("version", "?")), 24) if mod is Dictionary else "?"
	return _print_of[id]


## The player was outside the game, perhaps to put the missing scenario into the mods folder. So look for it once more.
func look_anew() -> void:
	if role == "guest" and view().question.get("state") == "missing":
		_print_of = {}
		_received_for = {}
		_looked_for = []
		_next = 0.0


# Not one with mistakes in it: a stranger's lobby may not start what the Scenarios page wouldn't. The check may take many frames.
func _find_own(folder: String) -> void:
	scenario = ""
	pack = ""
	_looks = false
	var r = open_pack.call(folder) if folder != "" else null
	var name_: String = lobby.mark("sbx_scenario")
	if r == null or not r.scenarios.has(name_):
		return
	_looks = true
	var asked := _looked_for
	var good: bool = await taker.check.call(folder, name_, parcels.media_named(r, name_)) == ""
	if not is_same(asked, _looked_for):          # another scenario by now, or another lobby
		return
	_looks = false
	if good:
		scenario = name_
		pack = folder
	_next = 0.0


# --- Messages over our own line --------------------------------------------------------------------------

func _hear(from: int, bytes: PackedByteArray) -> void:
	var d: Dictionary = letters.read(bytes)
	match str(d.get("m", "")):
		"offer", "piece":
			if role == "guest":
				taker.take(from, d, _have)
				_next = 0.0
		"want", "got", "state":
			if role == "host":
				giver.take(from, d)
		"mods":
			var list: Array = same.read(d.get("list"))
			if not list.is_empty():
				_their_mods[from] = list
				_next = 0.0


# During a match, from the notes in the lobby.
func _hear_note(from: int, message: Dictionary) -> void:
	if message.m in ["story", "answer"]:
		said.emit({"m": "heard", "from": from, "message": message})


# My packs by fingerprint, for the taker. They may have changed since the last offer.
func _have() -> Dictionary:
	_print_of = {}
	_received_for = {}
	var have := {}
	var own := _own()
	for folder in own:
		have[own[folder]] = folder
	return have


func post(to: int, message: Dictionary) -> bool:
	return line.post(to, letters.text(message))


## The player lets the others see which mods are on: names, versions and fingerprints.
func share_mods() -> void:
	if not same.done or _share_mods:
		return
	_share_mods = true
	lobby.set_my_mark("sbx_share", "1")
	_send_mods()
	_look()


# Only to those who show theirs as well.
func _send_mods() -> void:
	for id in _people:
		if id != lobby.me() and lobby.mark_of(id, "sbx_share") == "1" and not _mods_sent.has(id) and may_talk(id):
			if post(id, {"m": "mods", "list": same.list()}):
				_mods_sent[id] = true


# --- Roles ------------------------------------------------------------------------------------------------

# The host decides and writes it on the lobby, the others read it. Once the match begins, nothing changes any more: whoever
# comes back finds their role again.
func _look_at_roles() -> void:
	# All scenarios of a pack have the same fingerprint, so the name belongs to it.
	var is_ := [pack, scenario, "%s.%s" % [lobby.mark("sbx_print"), scenario]] if _reader != null and _reader.scenarios.has(scenario) else []
	if is_ != _cast_is:
		_cast_is = is_
		_given = []
		_was = []
		_chose = false
		_moved = ""
		_played = false
		var s: Dictionary = _reader.scenarios[scenario] if not is_.is_empty() else {}
		cast.begin(s, sides_of.call(s.get("sides", {})), is_[2] if not is_.is_empty() else "")
		_roles = _in_words(s)
		_eye_roles = {}
		if role == "host":
			eye.begin(eye_of.call(s) if not is_.is_empty() else [], is_[2] if not is_.is_empty() else "", _in_eye_roles())
	if role == "host":
		if running:
			return
		var wishes := {}
		for id in _people:
			if id == lobby.me() or may_talk(id):
				wishes[id] = _my_wish if id == lobby.me() else lobby.mark_of(id, "sbx_wish")
		cast.others_above = others_too
		cast.look(wishes, lobby.me(), _age)
		_write_roles()
		eye.give_to(_who_has_eye(), _host_plays().side)
		lobby.set_mark("sbx_trip", "1" if _goes_on() else "")
		return
	cast.others_above = others_too
	cast.by_host = lobby.mark("sbx_pick") == "host"
	cast.read(lobby.mark("sbx_cast"))
	var mine: String = cast.role_of(lobby.me())
	var kept: bool = cast.roles.get(mine, {}).get("kept", false)
	var wished: String = cast.read_wish(_my_wish).get("role", "")
	if kept and _was != [mine, kept] and wished != "" and wished != mine:
		_given = [wished, mine]
	elif not kept:
		_given = []
	if not _was.is_empty() and mine != _was[0]:
		_moved = mine if _was[0] != "" and not (_chose and wished == mine) else ""
		_chose = _chose and wished != mine
	_was = [mine, kept]


# Whether this match is on its way to the next map. The part for that (`travel`) comes with the door for mods.
func _goes_on() -> bool:
	return has_method("is_travelling") and call("is_travelling")


func _write_roles() -> void:
	lobby.set_mark("sbx_cast", cast.text())
	lobby.set_mark("sbx_pick", "host" if cast.by_host else "all")
	var names := {}
	for r in _roles.filter(func(x): return not x.above):          # there is room for two sides
		names[r.seat] = [r.side_name, r.name]
	lobby.set_mark("sbx_roles", cast.list_text(names))


# Everything about the roles that stays the same.
func _in_words(s: Dictionary) -> Array:
	var out := []
	var types: Dictionary = _reader.pack.get("unit_types", {}).merged(s.get("unit_types", {}), true) if _reader != null else {}
	for n in s.get("seats", {}):
		var x: Dictionary = s.seats[n]
		var one := {"seat": n, "side": str(x.get("side", "")), "side_name": parcels.shown(str(x.get("side", "")).capitalize(), 30), "about": [], "choices": [], "empty": "other",
			"picture": "", "face": false, "unit": ""}
		for key in ["name", "kind", "troops", "wins", "strong", "weak"]:
			one[key] = _reader.words(x.get(key, "")).left(MOST_READ)
		for a in x.about if x.get("about") is Array else [x.get("about", "")]:
			if _reader.words(a) != "":
				one.about.append(_reader.words(a).left(MOST_READ))
		one.eye = eye_role.call(s, n) if eye_role.is_valid() else []
		one.above = not one.eye.is_empty() and one.side == ""
		one.only_above = not one.eye.is_empty() and cast.only_from_above(s, n)
		if one.above:
			one.empty = "above"
		if x.get("if_empty") in ["ai", "leave_out"]:
			one.empty = x.if_empty
		var who: Dictionary = s.get("people", {}).get(x.get("person", ""), _reader.pack.get("people", {}).get(x.get("person", ""), {}))
		one.face = not who.is_empty()
		one.picture = str(x.get("picture", who.get("picture", "")))
		var units := {}
		for g in s.get("groups", {}).values():
			if g.get("seat", "") == n:
				for u in g.get("units", []):
					var sort: String = str(u).get_slice(":", 0)
					var from: String = types.get(sort, {}).get("from", sort)
					if one.unit == "":
						one.unit = from
					if not g.has("with"):
						var says: String = _reader.words(types.get(sort, {}).get("name", _reader.words_list.get("units", {}).get(sort, {}).get("says", sort)))
						says = again.call(says)
						units[says] = units.get(says, 0) + 1
		if one.troops == "":
			one.troops = ", ".join(units.keys().map(func(u): return u if units[u] == 1 else "%d x %s" % [units[u], u])).left(MOST_READ)
		for c in x.get("choices", {}):
			var choice: Dictionary = x.choices[c]
			one.choices.append({"choice": c, "name": _reader.words(choice.get("name", c)), "of": choice.of.keys().map(func(a):
				return {"answer": a, "name": _reader.words(choice.of[a].get("name", a)), "about": _reader.words(choice.of[a].get("about", ""))})})
		out.append(one)
	return out


## The role of this person, "" for none. The same for the whole match.
func seat_of(id: int) -> String:
	return cast.role_of(id)


## What the player here wants to be. `picks`: {choice: answer}, for what they pick inside of it.
func sit(seat: String, picks := {}) -> void:
	if running or not _roles.any(func(r): return r.seat == seat):
		return
	_my_wish = cast.wish(seat, picks)
	_given = []
	_chose = cast.role_of(lobby.me()) != seat
	_moved = ""
	lobby.set_my_mark("sbx_wish", _my_wish)
	_next = 0.0


## The host's word on somebody's role: "give" with `seat`, "pick" with `choice` and `answer`, "keep" with `on`, or "turn" for all.
func cast_do(d: Dictionary) -> String:
	if d.get("do") == "turn" and role == "host" and not running:
		cast.turn()
		_next = 0.0
		return ""
	var id = _numbers.find_key(d.get("number", -1))
	if role != "host" or running or id == null or not _people.has(id) or id != lobby.me() and not may_talk(id):
		return ""
	var why := ""
	match d.get("do"):
		"give":
			if id != lobby.me() and not others_too and cast.has_eye(str(d.get("seat", ""))):
				why = "Only the host can use Gods Eye View."
			elif not cast.give(id, str(d.get("seat", ""))):
				why = "All places are taken. At most %d people can play in a match." % cast.MOST_PLAYERS
		"pick":
			cast.set_pick(id, str(d.get("choice", "")), str(d.get("answer", "")))
		"keep":
			cast.keep(id, d.get("on") == true)
	_next = 0.0
	return why


## The host: whether only they give out roles.
## The host: how difficult the match will be.
func set_level(to: String) -> void:
	if role == "host" and not running and _saved.is_empty() and to in _levels():
		level = to
		lobby.set_mark("sbx_level", level)
		_next = 0.0


## The levels of the scenario in this lobby. Empty if it has only one, or isn't here yet.
func _levels() -> Array:
	return _reader.levels(_reader.scenarios[scenario]).keys() if _reader != null and _reader.scenarios.has(scenario) else []


func pick_by_host(yes: bool) -> void:
	if role == "host" and not running:
		cast.by_host = yes
		_next = 0.0


# The side of a role counts (`team_for`), not the game's own seat. But the game's own pages show its seats, so everyone's Box
# takes a free one on the side of their role while there is one: the game has three on each side.
func _sit() -> void:
	if running or not _people.has(lobby.me()) or _is_in_place(lobby.me()) or cast.role_of(lobby.me()) == "":
		return
	var taken: Array = _people.values().map(func(p): return p.seat)
	for seat in lobby.seats():
		if _team(seat) == cast.team_of(cast.role_of(lobby.me())) and not seat in taken:
			lobby.take_seat(seat)
			return


# Whether the game has them on the side of their role.
func _is_in_place(id: int) -> bool:
	var role_: String = cast.role_of(id)
	return cast.is_above(role_) or role_ != "" and _team(_people[id].seat) == cast.team_of(role_)


## The side on which the game has to have this person in the match, from 0 on. Their role decides, whatever seat the game gave them.
func team_for(id: int) -> int:
	var role_: String = cast.role_of(id)
	return cast.team_of(role_) if role_ != "" and not cast.is_above(role_) else cast.team_to_watch(_team(_people.get(id, {}).get("seat", "")))


static func _team(game_seat: String) -> int:
	return 0 if game_seat.begins_with("w") else 1 if game_seat.begins_with("e") else -1


## `with_eye`: whether they agree to Gods Eye View, if the host has switched it on.
## `shown`: the question that was on the screen. If the host has just changed it, nobody is ready for something they haven't read.
func set_ready(yes: bool, with_eye := false, shown: Variant = null) -> void:
	if yes and shown != null and str(shown) != eye.question():
		_next = 0.0
		return
	_ready = yes
	if yes:
		eye.answer(with_eye)
	lobby.set_my_mark("sbx_ready", "1" if yes else "0")
	_next = 0.0


# --- Gods Eye View -------------------------------------------------------------------------------------------

## The host: what they would like to have in the battle.
func want_eye(parts: Array) -> void:
	if role == "host" and not running:
		eye.want(parts)
		_next = 0.0


# Who should have it, for agreement.gd: whoever has a role with it, whoever the host gave it to, and the host, unless they gave
# it away or the maker has made a role for it.
func _who_has_eye() -> Dictionary:
	var out := {}
	for id in _people:
		if id != lobby.me() and not (others_too and may_talk(id)):
			continue
		var own := _own_eye(seat_of(id))
		if _eye_say.get(id, id == lobby.me() and _in_eye_roles().is_empty() or _eye_roles.has(seat_of(id)) or not own.is_empty()):
			out[id] = {"side": _side_against(id), "role": own, "limits": _limits_of(id).get("print", "")}
	return out


# What a role has of it by itself.
func _own_eye(seat: String) -> Array:
	return eye_role.call(_reader.scenarios[scenario], seat) if seat != "" and eye_role.is_valid() and _reader != null and _reader.scenarios.has(scenario) else []


# The limits that count for this person by what is known here: {} for none.
func _limits_of(id: int) -> Dictionary:
	return eye_limits.call(_reader.scenarios[scenario], seat_of(id)) if eye_limits.is_valid() and _reader != null and _reader.scenarios.has(scenario) else {}


# For the screens: null for none, {} if there are some that can't be read here, because the scenario hasn't arrived or
# the question is about others. Only what they may do goes in.
func _limits_in_words(id: int, named: Dictionary):
	if named.get("limits", "") == "":
		return null
	var all := _limits_of(id)
	if all.get("print", "") != named.limits:
		return {}
	return {"have": all.have.map(func(h): return h.merged({"name": parcels.shown(_reader.words(h.name), 30)}, true)),
		"do": all.do.filter(func(d): return d.part in named.parts).map(func(d): return d.merged({"name": parcels.shown(_reader.words(d.name), 40)}, true))}


# What all roles together have of it by themselves. Nothing while only the host can have it.
func _in_eye_roles() -> Array:
	var out := []
	for r in _roles if others_too else []:
		out += _own_eye(r.seat)
	return out


# The side they play for, if somebody can play for another one.
func _side_against(id: int) -> String:
	var sides := {}
	for r in _roles.filter(func(x): return not x.above):
		sides[r.side] = true
	return cast.side_of(seat_of(id)) if sides.size() > 1 else ""


## The host gives it to somebody, or takes it from them: before the match and in the middle of it. "" or why not. Giving it to
## somebody new in the battle asks everybody. Taking it asks nobody.
func give_eye(number: int, on: bool) -> String:
	var id = _numbers.find_key(number)
	if role != "host" or id == null or not _people.has(id) or on and id != lobby.me() and not (others_too and may_talk(id)):
		return ""
	_next = 0.0
	if running and on and not eye.give_back(id):
		var why: String = eye.ask_now([], {id: {"side": _side_against(id), "role": _own_eye(seat_of(id)), "limits": _limits_of(id).get("print", "")}})
		if why == "" and not id in _eye_asked:
			_eye_asked.append(id)
		return why
	if running and not on:
		eye.take(id)
	_eye_say[id] = on
	return ""


## The host: whoever has this role has it, too, or no longer. Before the match.
func give_eye_to_role(seat: String, on: bool) -> void:
	if role != "host" or running or not others_too or not _roles.any(func(r): return r.seat == seat):
		return
	if on:
		_eye_roles[seat] = true
		_eye_say.erase(cast.roles.get(seat, {}).get("id", 0))
	else:
		_eye_roles.erase(seat)
	_next = 0.0


## A player answers in the lobby or in the battle. Before the match, "ready" goes with it (`set_ready`).
func answer_eye(yes: bool, shown: Variant = null) -> void:
	if role == "guest":
		eye.answer(yes, shown)
		_next = 0.0


# What the host is besides: {"how": "against" somebody, "above" without a role, or "with" the others, "side", "side_name"}.
# The side is only there if somebody else can play on another one.
func _host_plays() -> Dictionary:
	# Whoever is asked reads what the question says, so that a yes is to just that. It's also there before the scenario is.
	if role == "guest" and eye.side_in_question() != "":
		return {"how": "against", "side": eye.side_in_question(), "side_name": parcels.shown(eye.side_in_question().capitalize(), 30)}
	var sides := {}
	for r in _roles.filter(func(x): return not x.above):
		sides[r.side] = r.side_name
	var mine: String = seat_of(lobby.host())
	for r in _roles:
		if r.seat == mine and not r.above and sides.size() > 1 and (role == "host" or eye.on().is_empty()):
			return {"how": "against", "side": r.side, "side_name": r.side_name}
	return {"how": "above" if mine == "" and not _roles.is_empty() or cast.is_above(mine) else "with", "side": "", "side_name": ""}


func _look_at_eye() -> void:
	if role == "host":
		if running:
			eye.look(_in_it())
			if not _eye_asked.is_empty() and eye.in_match() != "asked":
				for id in _eye_asked:          # what everybody agreed to holds for the next match, too
					if eye.in_match() == "on" and eye.who(eye.agreed_to()).has(id):
						_eye_say[id] = true
				_eye_asked = []
		return
	# Whoever was ready was so for something else. Switched off, it takes nothing from anybody, so then they stay ready.
	var question: String = lobby.mark("sbx_eye")
	if question != _asked and not eye.on().is_empty() and eye.answer_of(lobby.me()) == "" and _ready:
		set_ready(false)
	_asked = question


# Everybody whom the game takes along when the host starts now: those who have the scenario, and those without the Box,
# who can't be asked.
func _going_in() -> Dictionary:
	var out := {}
	for id in _people:
		if id != lobby.me() and lobby.lets_in(id) and (_people[id].state == "ready" or not _people[id].box):
			out[id] = _people[id].name
	return out


# Everybody who is in the battle. Whether somebody without the Box is in it isn't known, so they count. Whoever has only just
# come into the lobby may have it: their marks take a moment, and nobody is through the loading that fast.
func _in_it() -> Dictionary:
	var out := {}
	var here := in_battle()
	for id in _people:
		if id in here or id != lobby.me() and not _people[id].box and lobby.lets_in(id) and _age - _since[id] > SETTLING:
			out[id] = _people[id].name
	return out


## The host's battle goes on. `now`: its own time.
func battle_goes_on(now: float) -> void:
	if role == "host" and running:
		eye.passes(now, _in_it(), _people.keys())


## For gods_eye/rights.gd, during a match. `who`: Steam number, 0 for whoever sits here. On the host it is asked for each
## request, so somebody who isn't in the battle, or from whom it was taken a moment ago, gets nothing.
func eye_rights(who := 0) -> Dictionary:
	who = who if who != 0 else lobby.me()
	if role != "host" and who != lobby.me():
		return {"why": "Only the host knows that.", "may": [], "can_ask": false}
	if who != lobby.host():
		var why := "Only the host can use Gods Eye View."
		if others_too:
			why = "They aren't in this battle." if role == "host" and not who in in_battle() else eye.why_not(_in_it() if role == "host" else {who: name_of(who)}, who)
			why = _other_limits(who) if why == "" and role == "host" else why
		return {"why": why, "seat": seat_of(who), "may": eye.granted(who) if why == "" else [], "of_role": _own_eye(seat_of(who)) if others_too else [], "can_ask": false}
	var here := _in_it()
	var in_place: bool = eye.stands_in(here)
	var as_who := who
	var may: Array = eye.granted(0, here)
	if in_place:
		# With the limits of whoever isn't there, or the host could do more than anybody has agreed to.
		var named: Dictionary = eye.who(eye.agreed_to())
		var limited := named.keys().filter(func(id): return named[id].limits != "")
		as_who = limited[0] if not limited.is_empty() else named.keys()[0]
		may = named[as_who].parts if not limited.is_empty() else may
	var why_: String = eye.why_not(here)
	why_ = _other_limits(as_who) if why_ == "" else why_
	return {"why": why_, "seat": seat_of(as_who), "may": may, "of_role": may if in_place else _own_eye(seat_of(who)) if others_too else [], "can_ask": eye.in_match() in ["", "off"], "can_ask_more": eye.in_match() == "on"}


# "" if the limits that count for them now are the ones that everybody agreed to.
func _other_limits(id: int) -> String:
	var agreed: Dictionary = eye.who(eye.agreed_to())
	return "" if not agreed.has(id) or agreed[id].limits == _limits_of(id).get("print", "") else "Its limits aren't the ones that everybody agreed to."


## Whether this match has it now, whoever it is that uses it.
func eye_is_on() -> bool:
	return role == "host" and running and eye.why_off(_in_it()) == ""


## The host asks everybody in the battle. "" or why not.
func ask_eye(parts: Array) -> String:
	if role != "host" or not running:
		return "Only the host can use Gods Eye View."
	var why: String = eye.ask_now(parts)
	_next = 0.0
	return why


func _eye_view() -> Dictionary:
	var out := {"on": eye.on(), "may": eye.choices() if role == "host" else [], "switched": not eye.switched_on().is_empty(), "mine": eye.answer_of(lobby.me()), "in_match": eye.in_match(), "more": eye.is_more(), "holds": role == "guest" and not running and eye.holds(lobby.me()) and _match_open, "missing": [], "plays": _host_plays(), "question": eye.question(), "again": role == "guest" and eye.has_changed(lobby.me())}
	if role == "host" and not running and not out.on.is_empty():
		var going := _going_in()
		out.missing = going.keys().filter(func(id): return eye.answer_of(id) != "yes").map(func(id): return {"name": going[id], "why": "no_box" if not _people[id].box else "no" if eye.answer_of(id) == "no" else "open"})
	out.who = _who_in_view()
	if not out.who.is_empty() and out.question != "" and not out.who.any(func(w): return w.host and w.named):
		out.plays = {"how": "none", "side": "", "side_name": ""}      # others have it, the host doesn't
	out.others_too = others_too
	out.refused = _people.keys().any(func(id): return id != lobby.host() and eye.answer_of(id) == "no")
	if role == "host":
		out.wants = eye.switched_on()
		out.roles = _roles.map(func(r): return {"seat": r.seat, "name": r.name, "on": _eye_roles.has(r.seat), "maker": not _own_eye(r.seat).is_empty()})
	return out


# Everybody whom the question names, and on the host everybody to whom it could be given: [{"number", "name", "me", "host", "on":
# they have it or would have it, "named": by the question, "parts", "how", "side_name"}]. "how" as in `_host_plays`.
func _who_in_view() -> Array:
	var named: Dictionary = eye.who(eye.question())
	var counts: Dictionary = eye.who(eye.agreed_to())
	var off: Array = eye.taken()
	var out := []
	for id in _people:
		if not named.has(id) and not (role == "host" and (id == lobby.me() or others_too and may_talk(id))):
			continue
		var side: String = named.get(id, {}).get("side", "")
		var plays: Dictionary = _host_plays() if id == lobby.host() else {"how": "against" if side != "" else "above" if seat_of(id) == "" and not _roles.is_empty() or cast.is_above(seat_of(id)) else "with", "side_name": parcels.shown(side.capitalize(), 30)}
		out.append({"number": number_of(id), "name": name_of(id), "me": id == lobby.me(), "host": id == lobby.host(), "on": counts.has(id) and not id in off, "named": named.has(id),
			"parts": named.get(id, {}).get("parts", []), "limits": _limits_in_words(id, named.get(id, {})), "how": plays.how, "side_name": plays.side_name, "role": _role_name(seat_of(id)) if seat_of(id) != "" else ""})
	return out


# --- Into the match -----------------------------------------------------------------------------------------

## The host starts. "" or the game's own reason why it doesn't.
func start() -> String:
	if role != "host" or running:
		return ""
	# If the file changed on the disk, everybody has to have the new one first.
	var now = open_pack.call(pack)
	if now == null or not now.scenarios.has(scenario):
		return "This scenario can't be read any more."
	if parcels.list_of(now, scenario).print != _parcel.print:
		choose(pack, scenario)
		return "The scenario has changed since the lobby was opened. The others get the new one now. Start again in a moment."
	if not _saved.is_empty():
		_go_on_from(_saved.slot)       # it may have been deleted meanwhile
		if _saved.is_empty():
			_next = 0.0
			return "The saved battle isn't there any more."
	# Nobody waits for those who don't have the scenario yet. They get it after the match.
	var others_ := others().filter(func(id): return _people[id].state == "ready" and seat_of(id) != "")
	eye.give_to(_who_has_eye(), _host_plays().side)  # a role from this very moment counts, too
	eye.settle(_going_in())
	_close_line()                      # before the game begins with its own connections. If it doesn't, _look opens it again
	var why: String = lobby.start_match(others_.size(), team_for, now.scenarios[scenario].get("sides", {}).size())
	if why != "":
		eye.end_match()
		return why
	running = true
	notes.begin_host()
	said.emit({"m": "play_host", "pack": pack, "scenario": scenario, "seat": seat_of(lobby.me()), "seats": others_.map(seat_of), "chosen": cast.chosen() if _levels().is_empty() else cast.chosen().merged({"difficulty": level}), "slot": _saved.get("slot", ""), "along": _trip.get("start", {})})
	_trip = {}
	return ""


## lobby.match_is_open leads here: the host's map is up.
func match_open() -> void:
	_match_open = true
	_next = 0.0


## A guest who left the battle, or lost it, goes in again. Never by itself, because they may have wanted to leave.
func go_in() -> void:
	if can_go_in():
		match_open()


func can_go_in() -> bool:
	return role == "guest" and not running and not _match_open and pack != "" and lobby.can_go_in()


## Those of the others who are in the battle, on the host.
func in_battle() -> Array:
	return others().filter(notes.has)


# The game would go in at once. We wait until the scenario is here, because this computer builds the map from it.
func _go_in() -> void:
	_close_line()
	running = true
	notes.begin_guest(lobby.host())
	said.emit({"m": "play_guest", "pack": pack, "scenario": scenario, "seat": seat_of(lobby.me())})


## The match is over, or this computer left it.
func match_over() -> void:
	if role == "":
		return
	if running:
		_rest = REST
		_played = true
		_moved = ""
	notes.end()
	running = false
	_match_open = false
	if role == "host":
		eye.end_match()
		lobby.reopen()
	_next = 0.0


## The lobbies there are, for the window. `rows` as from lobby.find: every text in them was written by a stranger.
func listed(rows: Array) -> Array:
	if role == "":
		_print_of = {}
		_received_for = {}
	var out := []
	for r in rows:
		var m: Dictionary = r.marks
		if m.sbx_open == "invited" or m.sbx == "":
			continue
		out.append({"lobby": r.lobby, "title": parcels.shown(m.sbx_title, 80), "host": parcels.shown(r.host, 40), "people": r.people, "roles": cast.read_list(m.get("sbx_roles", ""), parcels.shown), "seats": clampi(m.sbx_seats.left(6).to_int(), 0, cast.MOST_PLAYERS),
			"about": parcels.shown(m.get("sbx_about", ""), ABOUT), "minutes": clampi(m.get("sbx_minutes", "").left(6).to_int(), 0, 600),
			"eye": not eye.read(m.get("sbx_eye", "")).is_empty(), "needs": manager.needs_of(m.get("sbx_needs", "")).filter(func(n): return parcels.is_name(n.id)),
			"versus": m.sbx_kind == "versus", "saved": _seconds(m.get("sbx_saved", "")), "state": r.state if r.state in ["open", "starting", "ready", "playing"] else "open", "same_game": r.same_game,
			"locked": r.locked, "removed": r.removed, "box": m.sbx == RULES,
			"have": parcels.is_name(m.sbx_id) and _own(m.sbx_id).values().any(func(p): return p.left(16) == m.sbx_print)})
	return out


## Everybody who has the Box and may take part, apart from this computer.
func others() -> Array:
	return _people.keys().filter(func(id): return id != lobby.me() and may_talk(id))


# --- What the window shows ------------------------------------------------------------------------------------

func view() -> Dictionary:
	if role == "":
		return {}
	var out := {"role": role, "title": parcels.shown(lobby.mark("sbx_title"), 80), "about": "", "can_brief": false, "invited": lobby.mark("sbx_open") == "invited",
		"people": [], "seats": [], "lines": [], "advice": [], "question": {}, "door": lobby.at_the_door(), "running": running, "can_go_in": can_go_in(), "begun": role == "guest" and not running and pack != "" and lobby.can_go_in(), "state": lobby.state(), "travels": _goes_on() if role == "host" else lobby.mark("sbx_trip") == "1",
		"ready": _ready, "can_media": false, "can_remove": role == "host" and not running and lobby.can_remove(), "mods": _mods_view(), "print": lobby.mark("sbx_print"), "saved": {}}
	var time := _seconds(lobby.mark("sbx_saved"))
	if time >= 0:
		out.saved = {"time": time}
	if _reader != null and _reader.scenarios.has(scenario):
		out.about = _reader.words(_reader.scenarios[scenario].get("about", ""))
		out.can_brief = _reader.scenarios[scenario].get("briefing") is Array and not _reader.scenarios[scenario].briefing.is_empty()
	for l in lobby.lines():
		if l is Array and l.size() == 2:
			out.lines.append([parcels.shown(str(l[0]), 40), parcels.shown(str(l[1]), MOST_WORDS)])
	for id in _people:
		out.people.append(_person(id))
	for r in _roles:
		var id: int = cast.roles.get(r.seat, {}).get("id", 0)
		out.seats.append(r.merged({"who": _people.get(id, {}).get("name", "?") if id != 0 else "", "number": number_of(id) if _people.has(id) else -1, "mine": id == lobby.me(), "free": id == 0, "for_host": cast.is_hosts(r.seat),
			"full": not cast.has_room(r.seat, lobby.me()) or not cast.is_open_to(r.seat, lobby.me(), lobby.host()), "choices": r.choices if out.saved.is_empty() else [], "picks": cast.picks_of(r.seat), "kept": cast.roles.get(r.seat, {}).get("kept", false)}, true))
	out.by_host = cast.by_host
	out.eye = _eye_view()
	out.levels = _levels()
	out.levels_say = _reader.levels_say(_reader.scenarios[scenario]) if not out.levels.is_empty() else {}
	var now: String = _level() if role == "host" else lobby.mark("sbx_level")
	out.level = now if now in out.levels else "normal"
	out.may_pick = not running and cast.may_pick(lobby.me(), lobby.host())
	out.given = _given.map(_role_name)
	out.moved = _role_name(_moved) if _moved != "" and not running else ""
	out.played = _played
	out.turns = cast.turns() if role == "host" and not running else ""
	if role == "guest":
		out.question = _question()
		out.can_media = taker.state == "ready" and taker.media_missing and taker.share() >= 1.0
	out.advice = _advice(out)
	return out


## How somebody in this lobby is called, for the host's screen.
func name_of(id: int) -> String:
	return str(_people.get(id, {}).get("name", "?"))


## In a match: each role that somebody has -> what the screen may call them. The same on every computer.
func names() -> Dictionary:
	var out := {}
	for r in _roles if running else []:
		var id: int = cast.roles.get(r.seat, {}).get("id", 0)
		if _people.has(id):
			out[r.seat] = name_of(id)
	return out


## 0 for a number that nobody has.
func id_of(number: int) -> int:
	var id = _numbers.find_key(number)
	return id if id != null else 0


# The window never sees a Steam number. This one stays with a person, so that a click never means somebody else.
func number_of(id: int) -> int:
	if not _numbers.has(id):
		_numbers[id] = _numbers.size()
	return _numbers[id]


## The host removes somebody. The game does it and keeps them out. "" or why it didn't work.
func remove(number: int) -> String:
	var id = _numbers.find_key(number)
	if role != "host" or id == null or id == lobby.me() or not _people.has(id):
		return ""
	var why: String = lobby.remove(id)
	_next = 0.0
	return why


## Who had which role, for the closing screen: [{side, side_name, role, who, me}].
func who_played() -> Array:
	return _roles.filter(func(r): return _people.has(cast.roles.get(r.seat, {}).get("id", 0))).map(func(r):
		var id: int = cast.roles[r.seat].id
		return {"side": r.side, "side_name": r.side_name, "role": r.name, "who": _people[id].name, "me": id == lobby.me()})


func _role_name(seat: String) -> String:
	for r in _roles:
		if r.seat == seat:
			return r.name
	return ""


func host_name() -> String:
	return _people.get(lobby.host(), {}).get("name", "") if role != "" else ""


## A picture of the scenario in this lobby, for the window.
func reader():
	return _reader


func _person(id: int) -> Dictionary:
	var p: Dictionary = _people[id]
	var state: String = p.state
	var share := 0.0
	if id == lobby.host():
		state = "host"
	elif not p.box:
		state = "no_box"
	elif role == "host" and giver.guests.has(id):
		share = giver.share(id)
	elif id == lobby.me() and role == "guest":
		share = taker.share()
	if not state in ["host", "no_box", "asked", "getting", "checking", "ready", "no", "refused", "missing"]:
		state = "coming"
	return {"number": number_of(id), "name": p.name, "me": id == lobby.me(), "state": state, "share": share, "ready": p.ready, "eye": eye.answer_of(id), "seat": seat_of(id), "wish": _wish_of(id)}


# The name of a role they would like and don't have.
func _wish_of(id: int) -> String:
	var w: Dictionary = cast.read_wish(_my_wish if id == lobby.me() else lobby.mark_of(id, "sbx_wish"))
	return _role_name(w.role) if not w.is_empty() and w.role != seat_of(id) else ""


func _question() -> Dictionary:
	if _can_send() and taker.state in ["offered", "checking", "no", "refused", "lost"] and not taker.parcel.is_empty() or taker.state == "refused":
		var p: Dictionary = taker.parcel
		var q := {"state": taker.state, "why": taker.why, "title": p.get("title", ""), "version": p.get("version", ""), "host": _people.get(lobby.host(), {}).get("name", ""),
			"data": 0, "media": 0, "have": "", "needs": _missing_mods(p.get("needs", [])), "print": p.get("print", "")}
		if not p.is_empty():
			q.data = parcels.bytes_of(p, false)
			q.media = parcels.bytes_of(p, true)
			q.have = _my_version()
		return q
	if not _can_send() and not _looks and pack == "" and lobby.mark("sbx_id") != "":
		return {"state": "missing", "why": "", "title": parcels.shown(lobby.mark("sbx_title"), 80), "version": "", "host": _people.get(lobby.host(), {}).get("name", ""),
			"data": 0, "media": 0, "have": _my_version(), "needs": []}
	return {}


# The version of the same pack on this computer, for "You have version 1.3".
func _my_version() -> String:
	for folder in _own():
		return _version_of[folder]
	return ""


# The mods that this scenario plays with (docs/companions.md).
func _plays_with() -> Array:
	var with_ = _reader.scenarios.get(scenario, {}).get("with_mods") if _reader != null else null
	return with_.keys().slice(0, 8) if with_ is Dictionary else []


## What mods that play along hear on a guest's computer about the match.
func about_match() -> Dictionary:
	var mine := seat_of(lobby.me())
	var taken: Array = _roles.map(func(r): return r.seat).filter(func(n): return n != mine and cast.roles.get(n, {}).get("id", 0) != 0)
	return {"scenario": scenario, "seat": mine, "seats": [mine] + taken, "difficulty": lobby.mark("sbx_level") if lobby.mark("sbx_level") in _levels() else "normal", "players": 1 + taken.size()}


func _missing_mods(needs: Array) -> Array:
	if not same.done:
		return []
	var here: Array = same.list().map(func(m): return m[0])
	return needs.filter(func(n): return not n in here)


# {"mine": shown or not, "wants": names of those who show theirs, "differs": names of those with another code,
# "with": [{"name", "list": what differs, "all": every mod of theirs in load order}]}
func _mods_view() -> Dictionary:
	var out := {"done": same.done, "shared": _share_mods, "wants": [], "differs": [], "with": []}
	for id in _people:
		var p: Dictionary = _people[id]
		if id == lobby.me() or not p.box or p.mods == "" or not same.done or (role == "guest" and id != lobby.host()):
			continue
		if p.mods != same.code:
			out.differs.append(p.name)
			if lobby.mark_of(id, "sbx_share") == "1":
				out.wants.append(p.name)
			if _share_mods and _their_mods.has(id):
				var list: Array = same.differences(same.list(), _their_mods[id])
				for d in list:
					d.name = parcels.shown(d.name, 60)
					d.mine = parcels.shown(d.mine, 24)
					d.theirs = parcels.shown(d.theirs, 24)
				var whole: Array = _their_mods[id].map(func(m): return [parcels.shown(m[0], 64), parcels.shown(m[1], 80), parcels.shown(m[2], 24)])
				out.with.append({"name": p.name, "list": list, "all": whole})
	return out


# Keys of texts with their values, most important first. Nothing here stops anybody.
# If people lead several sides: the ones whose every role would be left out now. They would be out at once.
func _sides_with_nobody() -> Array:
	var s: Dictionary = _reader.scenarios[scenario] if _reader != null and _reader.scenarios.has(scenario) else {}
	var seats: Dictionary = s.get("seats", {})
	var led: Array = s.get("sides", {}).keys().filter(func(n): return s.sides[n].get("led_by") == "players")
	if led.size() < 2:
		return []
	return led.filter(func(side):
		var here: Array = seats.keys().filter(func(n): return seats[n].get("side", "") == side)
		return not here.is_empty() and here.all(func(n): return _is_left_out(n, seats))).map(func(side): return parcels.shown(side.capitalize(), 30))


func _is_left_out(seat: String, seats: Dictionary) -> bool:
	for k in seats.size():               # one may stand in for the other in a ring
		if cast.roles.has(seat):
			return false
		var next: String = seats[seat].get("if_empty", "")
		if not seats.has(next):
			return next == "leave_out"
		seat = next
	return false


# A battle time that another computer wrote, -1 for none.
static func _seconds(text: String) -> int:
	return clampi(text.to_int(), 0, 360000) if text.length() <= 6 and text.is_valid_int() else -1


func _advice(v: Dictionary) -> Array:
	var out := []
	if not lobby.still_ours():
		out.append(["together.advice.other_game", {}])
	if role == "guest" and pack == "" and _can_send() and lobby.state() != "open":
		out.append(["together.advice.after_match", {}])
	if role == "guest" and not lobby.same_game():
		out.append(["together.advice.game_version", {}])
	var host_version: String = _people.get(lobby.host(), {}).get("version", "")
	if role == "guest" and host_version != "" and host_version != box_version:
		out.append(["together.advice.box_version", {"host": host_version, "mine": box_version}])
	var gone := _missing_mods(_plays_with())
	if not gone.is_empty():
		out.append(["together.advice.no_mod", {"mods": ", ".join(gone)}])
	if role == "host":
		if _stopped != "":
			out.append(["together.advice.not_sent", {"why": _stopped}])
		elif not _can_send():
			out.append(["together.advice.cant_send", {}])
		elif not _left_out.is_empty() and v.people.size() > 1:
			out.append(["together.advice.left_out", {"count": _left_out.size(), "first": _left_out[0].get_file().left(40)}])
		var waiting := 0
		var strangers := []
		for p in v.people:
			waiting += int(p.state in ["coming", "asked", "getting", "checking"])
			if p.state == "no_box":
				strangers.append(p.name)
		if waiting > 0:
			out.append(["together.advice.waiting_one" if waiting == 1 else "together.advice.waiting", {"count": waiting}])
		# They could begin, but a song or some voices are still on their way, and nothing is sent during a match.
		var late: Array = v.people.filter(func(p): return p.state == "ready" and p.share > 0.0 and p.share < 1.0).map(func(p): return p.name)
		if not late.is_empty() and not running:
			out.append(["together.advice.sounds_coming", {"names": ", ".join(late)}])
		if not strangers.is_empty():
			out.append(["together.advice.no_box", {"names": ", ".join(strangers)}])
	var unseated: Array = v.people.filter(func(p): return p.seat == "" and (p.state == "ready" or p.state == "host" and v.eye.on.is_empty())).map(func(p): return p.name)
	if not unseated.is_empty() and not v.seats.is_empty():
		out.append(["together.advice.no_seat", {"names": ", ".join(unseated)}])
	if _reader != null and _reader.scenarios.has(scenario) and role == "host":
		var map = _reader.scenarios[scenario].get("map", {})
		if map is Dictionary and (not map.get("buildings", {}).is_empty() if map.get("buildings") is Dictionary else false):
			out.append(["together.advice.buildings", {}])
	if role == "host" and not running and not _saved.is_empty():
		# Nobody played it then, so its men were left out of that battle and aren't in the save.
		var without: Array = v.seats.filter(func(x): return not x.free and x.empty == "leave_out" and not x.seat in _saved.seats).map(func(x): return x.name)
		if not without.is_empty():
			out.append(["together.advice.not_in_save", {"names": ", ".join(without)}])
	if role == "host" and not running:
		for kind in ["ai", "leave_out", "other"]:
			var empty: Array = v.seats.filter(func(x): return x.free and x.empty == kind).map(func(x): return x.name)
			if not empty.is_empty():
				out.append(["together.advice.empty_" + kind, {"roles": ", ".join(empty)}])
		for side in _sides_with_nobody():
			out.append(["together.advice.empty_side", {"side": side}])
	return out
