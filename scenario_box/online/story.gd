extends RefCounted
## The story of a battle for everyone in it. It runs on the host. The others get what their screens show, and send back
## only their answers. Knows neither the game nor Steam. What comes in was written by another computer: `clean` lets only
## known messages through, with values of the right kind.

const LATE := 30.0                   # seconds of battle until an expected player's seat counts as empty
const HERE_EVERY := 2.0              # nobody gets the whole picture more often than that
const ANSWERS := 4.0                 # of one player in a second. More would push other news out of the engine's list
const TEXT := 600
const MOST_IN_A_LIST := 100
const NUMBERS := 5000                # letters of a list of units
const MOST_WAITING := 200            # messages for one player besides the whole picture. A large picture may not start itself over
const MOST_MADE := 40                # goals, people and the like that a host may add to those of the scenario
## Messages about something that stays on the screen until it's taken away, and what names it.
const STAYS := {"goal": "goal", "sign": "who", "counter": "counter", "call": "call"}
const KINDS := {
	"stage": {"stage": "text"}, "card": {"text": "text", "sub": "text", "seconds": "number", "names": "names"},
	"line": {"talk": "text", "line": "number", "who": "text", "name": "text", "side": "text", "say": "text", "by": "text", "kind": "text", "seconds": "number", "gone": "number", "look": "text", "voice": "text", "noises": "yes"},
	"line_end": {"talk": "text", "line": "number", "cut": "yes"},
	"ask": {"ask": "number", "talk": "text", "text": "text", "choices": "texts", "default": "number", "until": "number", "seats": "texts"},
	"answered": {"ask": "number", "choice": "number", "by": "text"},
	"goal": {"goal": "text", "state": "text", "text": "text", "optional": "yes", "have": "number", "need": "number", "unit": "text", "spot": "spot"},
	"call": {"call": "text", "state": "text", "text": "text", "until": "number", "left": "number"},
	"achievement": {"achievement": "text", "for": "text", "text": "text", "sub": "text"},
	"counter": {"counter": "text", "state": "text", "text": "text", "have": "number", "need": "number", "unit": "text"},
	"mark": {"mark": "number", "text": "text", "place": "text", "at": "point", "radius": "number", "ink": "text", "spot": "spot", "t": "number", "known": "yes"},
	"look": {"place": "text", "at": "point", "radius": "number", "text": "text", "spot": "spot"},
	"music": {"music": "text", "fade": "number", "seed": "number", "turn": "number", "after": "yes", "back": "yes", "gone": "number"},
	"next_track": {"fade": "number", "gone": "number"}, "music_loudness": {"loudness": "number", "fade": "number", "gone": "number"},
	"radio_widget": {"is": "text"},
	"sound": {"sound": "text", "n": "number", "seed": "number", "starts": "number", "loudness": "number", "fade": "number", "place": "text", "at": "point", "radius": "number", "spot": "spot"},
	"sound_moves": {"n": "number", "spot": "spot"},
	"sound_end": {"sound": "text", "n": "number", "fade": "number", "place": "text", "at": "point"},
	"sign": {"who": "text", "name": "text", "side": "text", "on": "yes", "soldier": "number"},
	"end": {"result": "text", "results": "names", "ending": "text", "title": "text", "why": "text", "seconds": "number", "goals": "names", "people": "names", "losses": "losses", "achieved": "names", "above": "texts", "helped": "yes", "helped_by": "texts", "nobody_left": "text"},
	"eye": {"on": "yes", "used": "yes", "names": "texts"}, "reins": {"men": "units", "vehicles": "units"}, "eye_heard": {"name": "text"}, "eye_led": {"quiet": "yes"},
	"ruins": {"fell": "units"},
}

signal show(message: Dictionary)     # on a guest: for the screens
signal answer(message: Dictionary)   # on the host: for the engine, with the seat filled in
signal calls(id: int, at: Array)     # on the host: a player would like the host to look, at this point if it is known. Never for the engine

var post: Callable                   # (to, Dictionary) -> bool
var picture: Callable                # () -> Array, the engine's
var seat_of: Callable                # (id) -> seat, "" for none
var dress := func(message: Dictionary) -> Dictionary: return message      # fills in what the others don't have in their file
var more := func(_id: int) -> Array: return []                             # belongs to the whole picture besides the engine's
var sides := {}                      # seat -> side
var by_way := false                  # on the host: the story itself goes over the way (story_road.gd), and here only what concerns Gods Eye View
var host := 0                        # on a guest
var expected := []                   # seats whose players should be here soon, on the host

var _here := {}                      # id -> {"seat", "wait", "queue", "answers", "shown", "again", "picture": messages in the last whole one}: who is in the battle
var _signs := {}                     # [who, to] -> message: the signs that are on. The engine's picture doesn't have them
var _running := false
var _begins := 0.0                   # battle time at which it began here: later than 0 if it goes on from a save
var _known := {"goal": {}, "sign": {}}   # the goals and people of the scenario: nothing else is shown on a guest's screen
var _made := {}                      # the same kinds -> those the host added in Gods Eye View, on a guest


func begin(scenario: Dictionary, new_host := 0) -> void:
	end()
	_running = true
	host = new_host
	for n in scenario.get("seats", {}):
		sides[n] = scenario.seats[n].get("side", "")
	_known = {"goal": scenario.get("goals", {}), "sign": scenario.get("people", {})}


func end() -> void:
	_running = false
	_begins = 0.0
	host = 0
	sides = {}
	expected = []
	by_way = false
	_here = {}
	_signs = {}
	_known = {"goal": {}, "sign": {}}
	_made = {}


## Whether somebody in this seat sees it. Without a seat they see only what is for everyone. A role that is on no side leads
## from above, so it sees what any side sees, but nothing that is meant for one role.
func is_for(message: Dictionary, seat: String) -> bool:
	var to = message.get("to", "everyone")
	if to is String and sides.get(seat) == "" and to in sides.values():
		return true
	return to == "everyone" or seat != "" and (to == seat or to == sides.get(seat))


## The same for somebody who plays alone. They have every seat of their side, so only what is for the other side stays away.
static func is_for_side(message: Dictionary, seats: Dictionary, seat: String) -> bool:
	var to = message.get("to", "everyone")
	var own = seats.get(seat, {}).get("side", "")
	return to == "everyone" or own == "" or to == own or seats.get(to, {}).get("side", "") == own


# --- Host ------------------------------------------------------------------------------------------------

## What the engine says to the screens.
func pass_on(message: Dictionary) -> void:
	if message.get("m") == "continued":
		_begins = float(message.get("clock", 0.0))
	if not _running or host != 0 or not KINDS.has(message.get("m")):
		return
	if by_way and message.m != "eye":
		return
	if message.m == "sign":
		if message.get("on") == true:
			_signs[[message.get("who"), message.get("to")]] = message
		else:
			_signs.erase([message.get("who"), message.get("to")])
	for id in _here:
		# Somebody can have a sign for a side and one for everyone. On another screen both are one, so it stays while either is on.
		if message.m == "sign" and message.get("on") != true and _signs.values().any(func(x): return x.get("who") == message.get("who") and is_for(x, _here[id].seat)):
			continue
		if is_for(message, _here[id].seat):
			_send(id, {"m": "story", "show": clean(dress.call(message))})


## Only for this one. A list of units that is still waiting is out of date, so the new one takes its place.
func tell(id: int, message: Dictionary) -> void:
	if not _here.has(id):
		return
	_here[id].queue = _here[id].queue.filter(func(x): return x.show.m != message.m)
	_send(id, {"m": "story", "show": clean(message)})


## Everybody in the battle: id -> seat.
func present() -> Dictionary:
	var out := {}
	for id in _here:
		out[id] = _here[id].seat
	return out


## How many messages for them don't fit into their note yet.
func waiting(id: int) -> int:
	return _here[id].queue.size() if _here.has(id) else 0


## `present`: everybody who may talk to us now.
func tick_host(seconds: float, time: float, present: Array) -> void:
	for id in _here.keys():
		var g: Dictionary = _here[id]
		if not id in present:
			_here.erase(id)
			_leave_seat(g.seat)
			continue
		g.wait -= seconds
		if g.again and g.wait <= 0.0:
			hear(id, {"m": "answer", "do": "here"})
		g.answers = minf(g.answers + ANSWERS * seconds, ANSWERS)
		while not g.queue.is_empty() and post.call(id, g.queue[0]):
			_note(g.shown, g.queue.pop_front().show)
	if time > _begins + LATE and not expected.is_empty():
		for seat in expected:
			answer.emit({"m": "seat", "seat": seat, "state": "empty"})
		expected = []


func _leave_seat(seat: String) -> void:
	if seat != "" and not by_way and not _here.values().any(func(g): return g.seat == seat):
		answer.emit({"m": "seat", "seat": seat, "state": "empty"})


## Whether this computer tells the story of a battle now.
func tells() -> bool:
	return _running and host == 0


# A slow line loses nothing of the story, but it can't fill the memory either: then the whole picture comes anew.
func _send(id: int, message: Dictionary) -> void:
	if _here[id].queue.size() > MOST_WAITING + _here[id].picture:
		_whole(id)
	_here[id].queue.append(message)


# The picture says what there is, but not what has to go from a screen that saw the story before.
func _whole(id: int) -> void:
	var g: Dictionary = _here[id]
	var now := []
	var stays := {}
	for message in ([] if by_way else picture.call() + _signs.values()) + more.call(id):
		if is_for(message, g.seat):
			var show := clean(dress.call(message))
			if show.get("m") == "mark":          # on the map already, so nobody has to be told
				show["known"] = true
			_note(stays, show)
			now.append({"m": "story", "show": show})
	g.queue = []
	for what in g.shown:
		if not stays.has(what):
			g.queue.append({"m": "story", "show": g.shown[what]})
	g.queue.append_array(now)
	g.picture = g.queue.size()


# Writes into `shown` what stays on a screen after this message, together with the one that takes it away.
static func _note(shown: Dictionary, show: Dictionary) -> void:
	match show.get("m"):
		"goal", "counter", "call":
			_stays(shown, [show.m, show.get(show.m)], show.get("state") != "gone", {"m": show.m, show.m: show.get(show.m), "state": "gone"})
		"sign":
			_stays(shown, ["sign", show.get("who")], show.get("on") == true, {"m": "sign", "who": show.get("who"), "on": false})
		"line", "line_end":
			_stays(shown, ["line"], show.m == "line", {"m": "line_end", "talk": show.get("talk", ""), "line": show.get("line", 1), "cut": true})
		"ask", "answered":
			_stays(shown, ["ask"], show.m == "ask", {"m": "answered", "ask": show.get("ask", 0), "choice": 0, "by": "nobody"})


static func _stays(shown: Dictionary, what: Array, on: bool, end_: Dictionary) -> void:
	if on:
		shown[what] = end_
	else:
		shown.erase(what)


# --- Both ----------------------------------------------------------------------------------------------------

## Messages "story" and "answer" from somebody who may talk to us.
func hear(from: int, d: Dictionary) -> void:
	if not _running:
		return
	if host != 0:
		if from != host or d.m != "story":
			return
		var message := clean(d.get("show"))
		# Each goal and sign stays on the screen. With names that a host makes up there would be no end to them, until the game runs out of memory.
		if not message.is_empty() and (not STAYS.has(message.m) or _is_known(message.m, message.get(STAYS[message.m]))):
			if message.get("state") == "gone" or message.m == "sign" and message.get("on") != true:     # off the screen, so there is room for another
				_made.get(message.m, {}).erase(message.get(STAYS.get(message.m)))
			show.emit(message)
		return
	if d.m != "answer":
		return
	match d.get("do"):
		"here":
			var g: Dictionary = _here.get(from, {"seat": "", "wait": 0.0, "queue": [], "answers": ANSWERS, "shown": {}, "again": false, "picture": 0})
			if g.wait > 0.0:                    # out and in again at once: they wait for it, so they get it a little later
				g.again = true
				return
			g.again = false
			g.wait = HERE_EVERY
			var before: String = g.seat
			g.seat = seat_of.call(from)
			_here[from] = g
			if before != g.seat:
				_leave_seat(before)
			expected.erase(g.seat)
			if g.seat != "" and not by_way:
				answer.emit({"m": "seat", "seat": g.seat, "state": "player"})
			_whole(from)
		"choice":
			if _here.has(from) and _here[from].seat != "" and _is_number(d.get("ask")) and _is_number(d.get("choice")) and _here[from].answers >= 1.0:
				_here[from].answers -= 1.0
				answer.emit({"m": "answer", "ask": int(d.ask), "choice": int(d.choice), "seat": _here[from].seat})
		"call":
			if _here.has(from) and _here[from].seat != "" and d.get("call") is String and _here[from].answers >= 1.0:
				_here[from].answers -= 1.0
				answer.emit({"m": "call", "call": d.call, "seat": _here[from].seat})
		"host":
			if _here.has(from) and _here[from].answers >= 1.0:
				_here[from].answers -= 1.0
				calls.emit(from, d.at if d.has("at") and _fits(d.at, "point") else [])


# In the scenario, or one of the few that the host may add while the battle runs.
func _is_known(what: String, n) -> bool:
	var known: Dictionary = _known.get(what, {})
	var made: Dictionary = _made.get_or_add(what, {})
	if known.has(n) or made.has(n):
		return true
	# The scenario has a list of its goals and people, but not of the numbers and calls that its steps show.
	if not n is String or _known.has(what) and (not n.begins_with("eye_") or n.length() > 40) or made.size() >= MOST_MADE:
		return false
	made[n] = true
	return true


## The guest: in the battle now, or not sure whether everything came.
func here() -> bool:
	return host != 0 and post.call(host, {"m": "answer", "do": "here"})


func choose(ask: int, choice: int) -> void:
	if host != 0:
		post.call(host, {"m": "answer", "do": "choice", "ask": ask, "choice": choice})


func call_for(what: String) -> void:
	if host != 0:
		post.call(host, {"m": "answer", "do": "call", "call": what})


## Asks the host to have a look. `at`: [x, z] or []. False if it can't go out now.
func call_host(at: Array) -> bool:
	return host != 0 and post.call(host, {"m": "answer", "do": "host"}.merged({"at": at} if at.size() == 2 else {}))


## A message for the screens with only what they know, or {}.
static func clean(x) -> Dictionary:
	if not x is Dictionary or not x.get("m") is String or not KINDS.has(x.m):
		return {}
	var out := {"m": x.m}
	var kinds: Dictionary = KINDS[x.m]
	for key in kinds:
		if x.has(key) and _fits(x[key], kinds[key]):
			out[key] = x[key].left(TEXT) if x[key] is String and kinds[key] != "units" else x[key]
	if x.has("with") and _fits(x["with"], "values"):         # for the names between { and } in any text
		out["with"] = x["with"]
	return out


static func _fits(v, kind: String) -> bool:
	match kind:
		"text":
			return v is String
		"units":
			return v is String and v.length() <= NUMBERS
		"number":
			return _is_number(v)
		"point":
			return v is Array and v.size() == 2 and v.all(func(n): return _is_number(n))
		"spot":
			return v is Array and v.size() == 3 and v.all(func(n): return _is_number(n))
		"yes":
			return v is bool
		"texts":
			return v is Array and v.size() <= MOST_IN_A_LIST and v.all(func(t): return t is String and t.length() <= TEXT)
		"names":
			return v is Dictionary and v.size() <= MOST_IN_A_LIST and (v.keys() + v.values()).all(func(t): return t is String and t.length() <= TEXT)
		"values":
			return v is Dictionary and v.size() <= MOST_IN_A_LIST and v.keys().all(func(k): return k is String and k.length() <= 48) \
				and v.values().all(func(n): return _is_number(n) or n is bool or n is String and n.length() <= 48)
		"losses":
			return v is Dictionary and v.size() <= 8 and v.keys().all(func(k): return k is String) \
				and v.values().all(func(side): return side is Dictionary and side.size() <= 4 and side.values().all(func(n): return _is_number(n)))
	return false


static func _is_number(v) -> bool:
	return (v is int or v is float) and is_finite(v) and absf(v) < 1e9
