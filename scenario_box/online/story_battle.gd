extends RefCounted
## The story of a battle for every window that looks at it, wherever that is (docs/networked-story.md). This is the battle's half.
## Not switched on yet: matches go through story.gd and the lobby's notes, unless `STORY` in way_switch.gd is on (story_road.gd).
##
## What stands on a screen until it is taken away (goals, counters, calls, marks, name signs) lies on the board "story". What
## is over in a moment (cards, lines, questions, music, sounds, the end) goes out as news, each with a number. Whoever comes
## in or comes back asks for `story.here` and gets what is under way, with the number up to which that is true.
## Knows neither the game nor what the messages travel on.

const STANDS := {"goal": "goal", "counter": "counter", "call": "call", "mark": "mark", "sign": "who"}
const MOST_SAID := 300               # lines of talk that are kept, as many as the pause shows
const SAID_AT_ONCE := 100            # and that somebody who comes in gets
const HERE_EVERY := 1.0              # seconds between two whole pictures for the same person
const GONE := 15.0                   # seconds of battle after which somebody whose line broke counts as gone
const LATE := 30.0                   # seconds of battle until an expected player's seat counts as empty

signal to_engine(message: Dictionary)
signal music_ran(so_far: Dictionary)  # name -> seconds that it has gone on since the briefing, from the window of the leader

var way                              # the battle's side of the way: door, put_board, look_soon, tell, windows
var rules: GDScript                  # story.gd: which messages there are and what may be in them
var picture: Callable                # () -> Array, the engine's
var dress := func(message: Dictionary) -> Dictionary: return message      # fills in what the windows don't have in their file
var own_soldier := Callable()         # (seat) -> int: the match number of the soldier whom that seat's player leads as their person, or -1
var expected := []                   # seats whose players should be here soon

var _on := false
var _alone := false                  # one player, who has every seat of their side
var _seats := {}
var _sides := {}
var _n := 0                          # number of the last news
var _stands := {}                    # key -> {"to": who may see it: true, "show": message}. A sign can be there for several
var _ask := {}                       # the question that is open, as the engine sent it
var _said := []
var _here := {}                      # who -> {"seat", "wait", "gone", "since": when their line broke, -1 while they are here}
var _begins := 0.0


func begin(scenario: Dictionary, alone := false) -> void:
	end()
	_on = true
	_alone = alone
	_seats = scenario.get("seats", {})
	for n in _seats:
		_sides[n] = _seats[n].get("side", "")
	way.door("story", _asked)
	if way.has_signal("left") and not way.is_connected("left", _left):
		way.connect("left", _left)
	way.put_board("story", {"from": board, "every": 0.25})


func end() -> void:
	_on = false
	_seats = {}
	_sides = {}
	_n = 0
	_stands = {}
	_ask = {}
	_said = []
	_here = {}
	_begins = 0.0
	expected = []


## Everything that the engine and the game layer say to the screens.
func pass_on(message: Dictionary) -> void:
	if not _on:
		return
	if message.get("m") == "continued":          # from a save: the engine tells nothing again by itself
		_begins = float(message.get("clock", 0.0))
		return look_anew()
	var m: String = str(message.get("m", ""))
	if STANDS.has(m):
		# A number that runs can wait for the next look.
		if _note(message) and m != "counter":
			way.look_soon("story")
		return
	if m == "ask":
		_ask = message
	elif m == "answered":
		_keep_answer(message)
		_ask = {}
	elif m == "line":
		_keep({"t": message.get("t", 0.0), "who": message.get("who", ""), "say": message.get("say", ""), "to": message.get("to", "everyone")}, message)
	_n += 1
	var windows: Dictionary = way.windows()
	for number in windows:                       # whoever hasn't asked yet gets it with the whole picture
		if _here.has(windows[number].get("who")) and _is_for(message, windows[number]):
			var show := _for_window(message, windows[number])
			if not show.is_empty():
				way.tell(number, "story.show", {"n": _n, "show": show})


## What stands on the screens, worked out from the engine's picture.
func look_anew() -> void:
	var signs := {}
	for key in _stands:                          # the engine knows nothing of name signs
		if key.begins_with("sign "):
			signs[key] = _stands[key]
	_stands = signs
	_ask = {}
	for message in picture.call():
		if STANDS.has(message.get("m")):
			_note(message)
		elif message.get("m") == "ask":
			_ask = message
	way.look_soon("story")


## The board for one person: key -> message.
func board(who: Dictionary) -> Dictionary:
	var out := {}
	for key in _stands:
		for to in _stands[key]:
			if _is_for({"to": to}, who):
				out[key] = _stands[key][to]
				break
	if own_soldier.is_valid() and who.get("seat", "") != "":
		var number: int = own_soldier.call(who.seat)
		if number >= 0:
			out["you"] = {"soldier": number}
	return out


## What was said, to be saved with the battle, and back again.
func said() -> Array:
	return _said.duplicate(true)


func take_said(all: Array) -> void:
	_said = all.filter(func(x: Variant) -> bool: return x is Dictionary and x.get("say") is String and x.get("to") is String).slice(-MOST_SAID).duplicate(true)


## `time`: of the battle. Notices who is there and who isn't any more.
func tick(seconds: float, time: float) -> void:
	if not _on:
		return
	var there := {}
	for who in way.windows().values():
		there[who.get("who")] = true
	for who in _here.keys():
		_here[who].wait = maxf(_here[who].wait - seconds, 0.0)
		if there.has(who):
			_here[who].since = -1.0
		elif _here[who].since < 0.0:
			_here[who].since = time
		elif not _here[who].gone and time - _here[who].since >= GONE:
			_here[who].gone = true
			_leave_seat(_here[who].seat)
	if time > _begins + LATE and not expected.is_empty():
		for seat in expected:
			to_engine.emit({"m": "seat", "seat": seat, "state": "empty"})
		expected = []


# --- What the windows ask ---------------------------------------------------------------------------------------------------

func _asked(who: Dictionary, what: String, with: Dictionary, _ticket: Variant) -> Variant:
	if not _on:
		return _no("over", "The battle is over.")
	match what:
		"story.here":
			return _come_in(who, with)
		"story.choose":
			return _choose(who, with)
		"story.call":
			return _call_for(who, with)
		"story.skip":
			if not _alone or who.get("leader") != true:
				return _no("not_yours", "With others nobody can skip a line for everybody.")
			if not with.get("talk") is String or not rules._is_number(with.get("line")):
				return _no("wrong", "That request makes no sense.")
			to_engine.emit({"m": "skip", "talk": with.talk, "line": int(with.line), "seat": who.get("seat", "")})
			return {"ok": true}
		"story.pace":
			if who.get("leader") != true:
				return _no("not_yours", "Only the one who leads the battle can change that.")
			if not rules._is_number(with.get("times")):
				return _no("wrong", "That request makes no sense.")
			to_engine.emit({"m": "pace", "times": clampf(with.times, 1.0, 5.0)})
			return {"ok": true}
	return _no("no_door", "The battle doesn't know this request.")


func _come_in(who: Dictionary, with: Dictionary) -> Dictionary:
	var id: Variant = who.get("who")
	var before: Dictionary = _here.get(id, {"seat": "", "wait": 0.0, "gone": true, "since": -1.0})
	if before.wait > 0.0:
		return _no("busy", "That was too fast. Try it again in a moment.")
	var seat: String = who.get("seat", "")
	_here[id] = {"seat": seat, "wait": HERE_EVERY, "gone": false, "since": -1.0}
	if before.seat != seat:
		_leave_seat(before.seat)
	expected.erase(seat)
	if seat != "" and not _alone and (before.gone or before.seat != seat):
		to_engine.emit({"m": "seat", "seat": seat, "state": "player"})
	if who.get("leader") == true and with.get("music") is Dictionary:
		var ran := {}
		for n in with.music.keys().slice(0, 10):
			if n is String and rules._is_number(with.music[n]):
				ran[n] = clampf(with.music[n], 0.0, 36000.0)
		if not ran.is_empty():
			music_ran.emit(ran)
	var now := []
	for message in picture.call():
		if not STANDS.has(message.get("m")) and _is_for(message, who):
			var show := _for_window(message, who)
			if not show.is_empty():
				now.append(show)
	var told := []
	for one in _said:
		if _is_for(one, who):
			var bare: Dictionary = one.duplicate()
			bare.erase("to")
			told.append(bare)
	return {"ok": true, "n": _n, "now": now, "said": told.slice(-SAID_AT_ONCE)}


func _choose(who: Dictionary, with: Dictionary) -> Dictionary:
	if not rules._is_number(with.get("ask")) or not rules._is_number(with.get("choice")):
		return _no("wrong", "That request makes no sense.")
	if _ask.is_empty() or int(_ask.ask) != int(with.ask) or not _is_for(_ask, who):
		return _no("gone", "This question is closed already.")
	if who.get("seat", "") == "" or not _ask.get("seats", []).is_empty() and not who.seat in _ask.seats:
		return _no("not_yours", "This question is for somebody else.")
	if int(with.choice) < 1 or int(with.choice) > _ask.get("choices", []).size():
		return _no("wrong", "That request makes no sense.")
	to_engine.emit({"m": "answer", "ask": int(with.ask), "choice": int(with.choice), "seat": who.seat})
	return {"ok": true}


func _call_for(who: Dictionary, with: Dictionary) -> Dictionary:
	if not with.get("call") is String:
		return _no("wrong", "That request makes no sense.")
	var offer: Dictionary = board(who).get("call " + with.call, {})
	if offer.is_empty() or who.get("seat", "") == "":
		return _no("gone", "Nobody can be called for that now.")
	if offer.get("state") != "ready":
		return _no("no", "That isn't ready yet.")
	to_engine.emit({"m": "call", "call": with.call, "seat": who.seat})
	return {"ok": true}


static func _no(code: String, why: String) -> Dictionary:
	return {"ok": false, "code": code, "why": why}


# They went by their own will, so nobody waits for them.
func _left(who: Variant) -> void:
	if _on and _here.has(who) and not _here[who].gone:
		_here[who].gone = true
		_leave_seat(_here[who].seat)


func _leave_seat(seat: String) -> void:
	if seat != "" and not _alone and not _here.values().any(func(h: Dictionary) -> bool: return h.seat == seat and not h.gone):
		to_engine.emit({"m": "seat", "seat": seat, "state": "empty"})


# --- What the windows get ------------------------------------------------------------------------------------------------------

# Whoever plays alone has every seat of their side, so only what is for another side stays away.
func _is_for(message: Dictionary, who: Dictionary) -> bool:
	var seat: String = who.get("seat", "")
	if _alone:
		return rules.is_for_side(message, _seats, seat)
	var to: Variant = message.get("to", "everyone")
	if to is String and _sides.get(seat) == "" and to in _sides.values():      # from above one sees what any side sees
		return true
	return to == "everyone" or seat != "" and (to == seat or to == _sides.get(seat))


# Only what windows know, with the time at which it happened. The leader gets a little more, because their campaign goes on from it.
func _for_window(message: Dictionary, who: Dictionary) -> Dictionary:
	var leads: bool = who.get("leader") == true
	if message.get("m") == "trouble":
		return {"m": "trouble", "text": str(message.get("text", "")).left(600)} if leads else {}
	var show: Dictionary = rules.clean(dress.call(message))
	if show.is_empty():
		return {}
	if message.has("t"):
		show["t"] = message.t
	if leads and message.m == "end":
		for key in ["remember", "warning"]:
			if message.has(key):
				show[key] = message[key]
	return show


# True if anything is different now.
func _note(message: Dictionary) -> bool:
	var key := "%s %s" % [message.m, message.get(STANDS[message.m])]
	var to: Variant = message.get("to", "everyone")
	var on: bool = message.get("on") == true if message.m == "sign" else message.get("state") != "gone"
	if not on:
		if not _stands.has(key) or not _stands[key].has(to):
			return false
		_stands[key].erase(to)
		if _stands[key].is_empty():
			_stands.erase(key)
		return true
	if message.m == "mark":                      # the engine puts new words at the same place in the stead of the old ones
		_forget_old_marks(message)
	var show: Dictionary = rules.clean(dress.call(message))
	if message.has("t"):
		show["t"] = message.t
	var before: Dictionary = _stands.get_or_add(key, {})
	# The time alone is no news, or a goal that is told again would go out for nothing.
	if before.has(to) and before[to].merged({"t": 0.0}, true) == show.merged({"t": 0.0}, true):
		return false
	# Somebody else reads it now, for example because its player has left. Only signs are there for several at once.
	if message.m != "sign":
		before.clear()
	if message.m == "mark":                      # it counts as the newest again, as in the engine
		_stands.erase(key)
		_stands[key] = before
	before[to] = show
	return true


func _forget_old_marks(message: Dictionary) -> void:
	var marks: Array = _stands.keys().filter(func(key: String) -> bool: return key.begins_with("mark "))
	while marks.size() >= 100 and not _stands.has("mark %s" % message.get("mark")):
		_stands.erase(marks.pop_front())


func _keep_answer(message: Dictionary) -> void:
	var choice := int(message.get("choice", 0))
	if int(_ask.get("ask", -1)) == int(message.get("ask", -2)) and choice >= 1 and choice <= _ask.get("choices", []).size():
		_keep({"t": message.get("t", 0.0), "by": message.get("by", ""), "say": _ask.choices[choice - 1], "asked": _ask.get("text", ""), "to": message.get("to", "everyone")}, _ask)


# In the scenario's own words, so that each window can say it in its language. `from`: the message with the values in it.
func _keep(one: Dictionary, from: Dictionary) -> void:
	var whole: Dictionary = dress.call(from)
	for key in ["name", "side", "with"]:
		if whole.has(key):
			one[key] = whole[key]
	_said.append(one)
	if _said.size() > MOST_SAID:
		_said.pop_front()
