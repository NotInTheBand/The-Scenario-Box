extends RefCounted
## Gods Eye View while others are in the battle (docs/gods-eye.md, "With others"). What the host does to units and ground the
## game itself brings to everybody. This file adds what the game doesn't know: that the host is in there, who may not be led
## by whom, and places that the others don't have in their file. It runs on the host and on guests, and knows neither the game
## nor Steam. A guest can only listen, and call the host. A call is a message and never
## becomes an action.

const REINS_EVERY := 1.0             # seconds between two lists of who can't be led
const CHOSE_FOR := 0.5              # seconds after a click in which the game shows what was chosen by it
const SAY_AGAIN := 20.0             # seconds before a guest reads once more that somebody isn't theirs to lead
const LED_EVERY := 20.0             # seconds until the same player reads again that the host leads units of theirs
const LATE := 5.0                    # seconds after which the host reads that somebody gets the story late
const HEAVY := 250                   # men and vehicles together from which joined players see the battle late
const MOST_NUMBERS := 2000
const CALL_EVERY := 20.0             # seconds until the same player can call the host again
const FAR := 20000.0                 # metres. Nobody looks farther out than that
const CALL_STAYS := 60.0             # seconds for which a call is shown to the host

signal called(message: Dictionary)   # on the host: a player asks them to look
signal not_yours                     # on a guest: they chose only units that they can't lead now

var story                            # online/story.gd
var battle                           # game/battle.gd
var late_of := Callable()            # (id) -> seconds for which something has been on its way to them
var name_of := Callable()            # (id) -> name
var host_name := func() -> String: return ""
var number_of := Callable()          # (id) -> the number that a screen gets instead of Steam's
var agreed := func() -> bool: return false     # on the host: whether this match has the mode now

var _on := false                     # the host is in there now
var _up := {}                        # id -> true: who else is
var _used := false
var _ever := false                   # the others have heard of it in this battle
var _written := {}                   # places and people as everybody has them in their file
var _due := {}                       # id -> seconds until the next look at whom they can't lead
var _told := {}                      # id -> the last list of units they can't lead
var _led := {}                       # id -> {"units", "wait": [seconds, seconds]}: groups of theirs that the host leads now, as they have heard it
var _full := {}                      # id -> seconds for which more has been waiting for them than fits into a note
var _said := 0.0                     # on a guest: seconds until they may read it again
var looks_down := func() -> bool: return false      # whether Gods Eye View is open here. What is clicked there chooses nothing in the game
var chooses := func() -> bool:       # whether the player is choosing units right now, with the mouse or a number
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or range(KEY_0, KEY_9 + 1).any(Input.is_key_pressed)
var _chose := 0.0                    # on a guest: seconds in which what is chosen counts as their own doing
var _reins := {}                     # on a guest: {"men", "vehicles"}
var _above := false                  # whoever sits here has a role without a side, so no unit is anybody else's to them
var _theirs := {}                    # on a guest: number of a unit -> true, the same list for the colours
var _calls := {}                     # on the host: id -> {"who", "name", "role", "at", "ago"}, only the last one of each
var _called := {}                    # id -> seconds until they can call again. On a guest there is only 0, for themselves
var _muted := {}                     # id -> true, for this battle


## A battle begins. `scenario`: as in the file, the same for everybody.
## `seat`: the role of whoever sits here, on a guest.
func begin(scenario: Dictionary, seat := "") -> void:
	var role: Dictionary = scenario.get("seats", {}).get(seat, {})
	_above = role.has("gods_eye") and str(role.get("side", "")) == ""
	end()
	_written = {"places": scenario.get("places", {}).duplicate(true), "people": scenario.get("people", {}).duplicate(), "colours": scenario.get("colours")}


func end() -> void:
	_on = false
	_up = {}
	_used = false
	_ever = false
	_written = {}
	_due = {}
	_told = {}
	_led = {}
	_full = {}
	_said = 0.0
	_reins = {}
	_theirs = {}
	if battle != null and battle.get("shades") != null and not (story != null and story.tells()):
		battle.shades.let_go()
	_calls = {}
	_called = {}
	_muted = {}


# --- Host ----------------------------------------------------------------------------------------

## The host went in, or out again. `used`: something was changed in this battle.
func showed(on: bool, used: bool) -> void:
	if _on == on and _used == used:
		return
	_on = on
	_used = used
	_ever = true
	if story.tells():
		story.pass_on(_sign())


## The same for somebody who joined.
func showed_for(id: int, on: bool, used: bool) -> void:
	if _up.has(id) == on and _used == (used or _used):
		return
	if on:
		_up[id] = true
	else:
		_up.erase(id)
	_used = used or _used
	_ever = true
	if story.tells():
		story.pass_on(_sign())


# The names are only there if it isn't the host alone.
func _sign() -> Dictionary:
	var out := {"m": "eye", "to": "everyone", "on": _on or not _up.is_empty(), "used": _used}
	if not _up.is_empty():
		out["names"] = ([host_name.call()] if _on else []) + _up.keys().map(func(id): return name_of.call(id))
	return out


## What belongs to the whole picture for somebody who has just come in.
func whole(id: int) -> Array:
	_told.erase(id)                      # they get their list anew, with the next tick
	_due.erase(id)
	return [_sign()] if _ever else []


## `here`: id -> seat of everybody in the battle.
func tick_host(seconds: float, here: Dictionary) -> void:
	_pass(seconds)
	for id in _up.keys():
		if not here.has(id):
			showed_for(id, false, _used)
	for id in _calls.keys():
		_calls[id].ago += seconds
		if _calls[id].ago > CALL_STAYS or not here.has(id):
			_calls.erase(id)
	for id in _full.keys():
		if not here.has(id):
			_full.erase(id)
	for id in here:
		_full[id] = _full.get(id, 0.0) + seconds if story.waiting(id) > 0 else 0.0
	if not battle.has_method("not_theirs"):
		return
	for id in _due.keys():
		if not here.has(id):
			_due.erase(id)
			_told.erase(id)
			_led.erase(id)
	# Going through 500 men and vehicles takes half a millisecond, so only one player gets their turn in a frame.
	var turn := 0
	for id in here:
		_due[id] = _due.get(id, 0.0) - seconds
		if _due[id] <= 0.0 and (turn == 0 or _due[id] < _due[turn]):
			turn = id
	if turn == 0:
		return
	_due[turn] = REINS_EVERY
	var list: Dictionary = battle.not_theirs(here[turn])
	var message := {"m": "reins", "men": in_short(list.get("men", [])), "vehicles": in_short(list.get("vehicles", []))}
	# Nobody has to hear of an empty list who never had another.
	if message != _told.get(turn, {"m": "reins", "men": "", "vehicles": ""}):
		story.tell(turn, message)
		_told[turn] = message
	if _used and battle.has_method("borrowed"):
		_tell_led(turn, battle.borrowed(here[turn]))


# Otherwise their men seem to walk off by themselves, or not to shoot any more. `now`: group -> whether it holds its fire.
func _tell_led(id: int, now: Dictionary) -> void:
	var l: Dictionary = _led.get_or_add(id, {"units": {}, "wait": [0.0, 0.0]})
	for i in 2:
		l.wait[i] -= REINS_EVERY
	var fresh := now.keys().filter(func(n): return not l.units.has(n) or now[n] and not l.units[n])
	if not fresh.is_empty():
		var quiet := fresh.any(func(n): return now[n])
		if l.wait[int(quiet)] > 0.0:
			return                       # said when the time is up, if it is still so
		story.tell(id, {"m": "eye_led", "quiet": quiet})
		l.wait[int(quiet)] = LED_EVERY
	l.units = now


## Who may lead what isn't what it was. Several changes at once make one list.
func look_soon() -> void:
	for id in _due:
		_due[id] = minf(_due[id], 0.1)


## What the others don't have in their file is put into the message itself: where a place is, and who speaks.
func dress(message: Dictionary) -> Dictionary:
	var out := message
	var now: Dictionary = battle.scenario()
	var place = message.get("place")
	if place is String and not message.has("at") and now.get("places", {}).get(place) != _written.get("places", {}).get(place):
		out = message.duplicate()
		var at = battle.where("place", place)
		if at != null:
			out["at"] = [at[0], at[2]]
			out["radius"] = float(now.places[place].get("radius", 30.0)) if now.places.has(place) else 30.0
	var who = message.get("who")
	if who is String and not _written.get("people", {}).has(who) and now.get("people", {}).has(who):
		out = out.duplicate()
		out["name"] = battle.words(now.people[who].get("name", who))
		out["side"] = str(now.people[who].get("side", ""))
	if message.get("m") == "end" and _used:              # also for somebody who comes in when it is over
		out = out.duplicate()
		out["helped"] = true
	return out


## For the host's screen. `units`: men and vehicles in the battle.
func others(units: int) -> Dictionary:
	var here: Dictionary = story.present() if story.tells() else {}
	var late := []
	for id in here:
		if late_of.call(id) > LATE or _full.get(id, 0.0) > LATE:
			late.append(name_of.call(id))
	return {"here": here.size(), "late": late, "heavy": not here.is_empty() and units > HEAVY, "calls": _calls.values().map(func(c): return c.duplicate()),
		"muted": _muted.keys().filter(func(id): return here.has(id)).map(func(id): return {"who": number_of.call(id), "name": name_of.call(id)})}


## A player would like the host to look. It is only a message: what to do about it is the host's business.
func hear_call(id: int, at: Array) -> void:
	if _muted.has(id) or _called.get(id, 0.0) > 0.0 or not agreed.call():
		return
	_called[id] = CALL_EVERY
	var seat: Dictionary = battle.scenario().get("seats", {}).get(story.present().get(id, ""), {})
	var one := {"who": number_of.call(id), "name": name_of.call(id), "role": battle.words(str(seat.get("name", ""))), "ago": 0.0}
	if at.size() == 2 and at.all(func(v): return absf(v) < FAR):
		one["at"] = [float(at[0]), float(at[1])]
	_calls[id] = one
	called.emit({"m": "called"}.merged(one))


## Somebody who has the mode looks after a call. The player reads that, and it leaves the list for everybody who has the mode, so
## that only one goes there. `by`: their name, if it isn't the host. Returns the call, or {} if somebody else was quicker.
func take_call(who: int, by := "") -> Dictionary:
	for id in _calls:
		if _calls[id].who == who:
			var one: Dictionary = _calls[id]
			_calls.erase(id)
			story.tell(id, {"m": "eye_heard"} if by == "" else {"m": "eye_heard", "name": by})
			return one
	return {}


## No more calls from this player, or again. They aren't told.
func mute(who: int, on: bool) -> void:
	for id in story.present():
		if number_of.call(id) == who:
			if on:
				_muted[id] = true
				_calls.erase(id)
			else:
				_muted.erase(id)


func _pass(seconds: float) -> void:
	for id in _called.keys():
		_called[id] -= seconds
		if _called[id] <= 0.0:
			_called.erase(id)


# --- Guest ---------------------------------------------------------------------------------------

## True if the message was only for this file, and not for the screens.
func hear(message: Dictionary) -> bool:
	if message.m != "reins":
		return false
	_reins = {"men": in_full(message.get("men", "")), "vehicles": in_full(message.get("vehicles", ""))}
	_theirs = {}
	for i in _reins.men + _reins.vehicles:
		_theirs[i] = true
	return true


## Every frame: whoever isn't this player's to lead leaves their selection.
func tick_guest(seconds: float) -> void:
	_pass(seconds)
	_said -= seconds
	# The game chooses units by itself, too, as a battle begins and after coming down. Nobody has to read about that.
	_chose = 0.0 if _above or looks_down.call() else CHOSE_FOR if chooses.call() else _chose - seconds
	if not _above and battle.get("shades") != null and _written.get("colours") != "by_side":
		battle.shades.tick(seconds, func(u) -> bool: return _theirs.has(battle.reins.number(u)))
	if _reins.is_empty() or _reins.men.is_empty() and _reins.vehicles.is_empty():
		return
	var reins = battle.get("reins")
	if reins != null and reins.has_method("keep_off"):
		if reins.keep_off(_reins) == true and _said <= 0.0 and _chose > 0.0:
			_said = SAY_AGAIN
			not_yours.emit()


## Whether this player leads the man or vehicle, by what the host said last.
func may_choose(u) -> bool:
	var reins = battle.get("reins")
	return reins == null or not reins.has_method("may_choose") or reins.may_choose(_reins, u)


## Asks the host to look, at [x, z] if that is known. 0 if it went out, otherwise the seconds until it can.
func call_host(at: Array) -> int:
	if _called.has(0):
		return ceili(_called[0])
	if not story.call_host(at):
		return 1
	_called[0] = CALL_EVERY + 1.0       # a little longer than the host counts, so that none is lost
	return 0


## The units that aren't this player's to lead.
func not_mine() -> Dictionary:
	return _reins


# --- Numbers in few letters ------------------------------------------------------------------------

## [4, 5, 6, 9] -> "4-6,9"
static func in_short(numbers: Array) -> String:
	var all := numbers.map(func(n): return int(n))
	all.sort()
	var parts := PackedStringArray()
	var i := 0
	while i < all.size():
		var from: int = all[i]
		var to := from
		while i + 1 < all.size() and all[i + 1] <= to + 1:
			i += 1
			to = all[i]
		parts.append(str(from) if from == to else "%d-%d" % [from, to])
		i += 1
	return ",".join(parts)


## Back again. The text comes from another computer, so there is an end to what it can ask for.
static func in_full(text: String) -> Array:
	var out := []
	for part in text.split(",", false):
		var ends := part.split("-")
		if ends.size() > 2 or not Array(ends).all(func(e): return e.length() in range(1, 10) and e.is_valid_int()):
			continue
		var from := ends[0].to_int()
		var to := ends[-1].to_int()
		if from < 0 or to < from or out.size() + to - from + 1 > MOST_NUMBERS:
			continue
		out.append_array(range(from, to + 1))
	return out
