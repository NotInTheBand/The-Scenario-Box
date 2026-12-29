extends RefCounted
## A match with others whose battle runs in a second program beside the host's window (docs/second-program.md, "With others").
## The lobby, the notes to the others and the question about Gods Eye View stay in the host's window, because only that one is in the
## lobby. So the window hands over who is in the match, and the battle answers what the window has to tell the others.
## One of these at each end. Steam numbers travel as text, because JSON has no whole numbers of that size.

signal called(message: Dictionary)   # in the window: what somebody with Gods Eye View wants done about a player's call

const EVERY := 1.0                   # seconds between two lists, if nothing has changed
const LOOK := 0.2                    # and how often the window looks whether something has
const OLD := 5.0                     # a list older than that counts for nobody but the player at the window
const PICTURE_EVERY := 2.0           # what somebody who joins later has to see
const FACTS_EVERY := 0.25            # one role at a time
const MOST_SINCE := 400              # messages kept since the last picture

var way                              # way_window.gd in the window, way_battle.gd at the battle

# In the window
var me := "0"                        # the number of the player at this window
var list: Callable                   # () -> {"people": {number: {...}}, "calls": {...}}, from online.gd
var _sent := {}
var _next := 0.0
var _look := 0.0
var _picture := []
var _since := []
var _facts := {}

# At the battle
var battle                           # battle.gd
var eye                              # gods_eye/mode.gd, null without it
var signs                            # online/gods_eye.gd, only for what the others don't have in their files
var send := func(_message: Dictionary) -> void: pass    # to the host's window, in one row with what battle.gd says (second_battle.gd)
var people := {}                     # number as text -> {"seat", "side", "name", "team", "in", "leader", "eye", "seal"}
var _calls := {}
var _age := 0.0
var _turn := 0
var _told := {}


# --- In the window --------------------------------------------------------------------------------------------------

func begin_window(way_) -> void:
	way = way_
	_sent = {}
	_next = 0.0
	_look = 0.0
	_picture = []
	_since = []
	_facts = {}


func tick_window(seconds: float) -> void:
	_next -= seconds
	_look -= seconds
	if _look > 0.0:
		return
	_look = LOOK
	var now: Dictionary = list.call()
	if now == _sent and _next > 0.0:
		return
	_sent = now
	_next = EVERY
	way.ask("battle.people", now, func(_answer: Dictionary) -> void: pass)


## What the battle says for this file. False if it is for somebody else.
func hear(message: Dictionary) -> bool:
	match message.get("m"):
		"match_picture":
			_picture = message.get("list", []).filter(func(x) -> bool: return x is Dictionary)
			_since = []
			return true
		"match_facts":
			_facts.merge(message, true)
			return true
		"match_call":
			called.emit(message)
			return true
	if _since.size() < MOST_SINCE:
		_since.append(message)
	return false


## As `picture` in battle.gd: the last one, and all that was said after it.
func picture() -> Array:
	return _picture + _since


func not_theirs(seat: String) -> Dictionary:
	var of = _facts.get("reins", {}).get(seat)
	return {"men": signs.in_full(str(of[0])), "vehicles": signs.in_full(str(of[1]))} if of is Array and of.size() == 2 else {"men": [], "vehicles": []}


func borrowed(seat: String) -> Dictionary:
	var of = _facts.get("borrowed", {}).get(seat)
	return of if of is Dictionary else {}


func used() -> bool:
	return _facts.get("used") == true


## Who has Gods Eye View open, and who has changed something with it.
func up() -> Array:
	return _facts.get("up", []).map(func(id) -> int: return int(str(id)))


func changed_by() -> Array:
	return _facts.get("by", []).map(func(id) -> int: return int(str(id)))


# --- At the battle ----------------------------------------------------------------------------------------------------

func begin_battle(way_, handed) -> void:
	way = way_
	_told = {}
	if handed is Dictionary:
		take(handed)
	else:
		battle.second.put_on_sides(_team_of)       # the game may have made its connection only now


## The list from the window. It decides who is in the match, what role they have and what they may do from above.
func take(now: Dictionary) -> void:
	if not now.get("people") is Dictionary:
		return
	_age = 0.0
	_calls = now.calls if now.get("calls") is Dictionary else {}
	people = {}
	for id in now.people:
		if now.people[id] is Dictionary:
			people[str(id)] = now.people[id]
	battle.second.put_on_sides(_team_of)


func _team_of(id: int) -> int:
	return int(people.get(str(id), {}).get("team", -1))


## For way_battle.gd. Over here nobody can ask Steam who somebody is. So each friend has a seal, "" until theirs has come.
func who_is(id: int, own: bool) -> Dictionary:
	var one: Dictionary = people.get(str(id), {})
	if own or one.is_empty() or one.get("in") != true or _age > OLD and one.get("leader") != true:
		return {}
	return {"seat": str(one.get("seat", "")), "side": str(one.get("side", "")), "name": str(one.get("name", "")), "leader": one.get("leader") == true, "seal": str(one.get("seal", ""))}


## The same two that online.gd has, for gods_eye/rights.gd. Nobody sits at this program, so 0 is the player at its window.
func is_playing() -> bool:
	return true


func eye_rights(who := 0) -> Dictionary:
	var id: int = way.person(who) if who != 0 else leader()
	var one: Dictionary = people.get(str(id), {}) if id != 0 else {}
	if one.get("eye") is Dictionary and one.eye.get("may") is Array and one.eye.get("why") is String and (_age <= OLD or one.get("leader") == true):
		return one.eye.merged({"can_ask": false})
	return {"why": "They aren't in this battle.", "may": [], "can_ask": false}


func leader() -> int:
	for id in people:
		if people[id].get("leader") == true:
			return int(id)
	return 0


## For Gods Eye View over here (`watch` in online.gd does the same where there is one program).
func others(units: int, heavy: int) -> Dictionary:
	return _calls.merged({"heavy": int(_calls.get("here", 0)) > 0 and units > heavy}, true)


func take_call(who: int, by := "") -> Dictionary:
	for one in _calls.get("calls", []):
		if one is Dictionary and int(one.get("who", -1)) == who:
			_calls.calls.erase(one)
			say({"m": "match_call", "do": "take", "who": who, "by": by})
			return one
	return {}


func mute(who: int, on: bool) -> void:
	say({"m": "match_call", "do": "mute", "who": who, "on": on})


func say(message: Dictionary) -> void:
	send.call(message)


func tick_battle(seconds: float) -> void:
	_age += seconds
	_next -= seconds
	_look -= seconds
	if _next <= 0.0:
		_next = PICTURE_EVERY
		_say_new("picture", {"m": "match_picture", "list": battle.picture()})
	if _look <= 0.0:
		_look = FACTS_EVERY
		_say_facts()


# Going through all men and vehicles takes a while, so one role gets its turn each time.
func _say_facts() -> void:
	var seats := []
	for id in people:
		if people[id].get("in") == true and people[id].get("leader") != true and people[id].get("seat", "") != "" and not people[id].seat in seats:
			seats.append(people[id].seat)
	if not seats.is_empty():
		_turn = (_turn + 1) % seats.size()
		var seat: String = seats[_turn]
		var not_: Dictionary = battle.not_theirs(seat)
		_facts.get_or_add("reins", {})[seat] = [signs.in_short(not_.men), signs.in_short(not_.vehicles)]
		_facts.get_or_add("borrowed", {})[seat] = battle.borrowed(seat)
	if eye != null and eye.desk != null:
		var there := people.keys().filter(func(id) -> bool:
			var n: int = way.number_of(int(id))
			return n > 0 and eye.desk.is_in(n))
		_facts["up"] = there
		_facts["used"] = eye.used
		_facts["by"] = eye.desk.changed_by.keys().map(func(n) -> String: return str(way.person(n)) if n is int else "").filter(func(id: String) -> bool: return not id in ["", "0"])
	_say_new("facts", _facts.merged({"m": "match_facts"}))


func _say_new(what: String, message: Dictionary) -> void:
	var now := hash(message)
	if _told.get(what) != now:
		_told[what] = now
		say(message)
