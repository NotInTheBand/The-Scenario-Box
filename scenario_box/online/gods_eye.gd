extends RefCounted
## Gods Eye View while others are in the battle (docs/gods-eye.md, "With others"). What the host does to units and ground the
## game itself brings to everybody. This file adds what the game doesn't know: that the host is in there, who may not be led
## by whom, and places that the others don't have in their file. It runs on the host and on guests, and knows neither the game
## nor Steam. A guest can only listen: nothing they send leads here.

const REINS_EVERY := 1.0             # seconds between two lists of who can't be led
const SAY_AGAIN := 20.0             # seconds before a guest reads once more that somebody isn't theirs to lead
const LATE := 5.0                    # seconds after which the host reads that somebody gets the story late
const HEAVY := 250                   # men and vehicles together from which joined players see the battle late
const MOST_NUMBERS := 2000

signal not_yours                     # on a guest: they chose only units that they can't lead now

var story                            # online/story.gd
var battle                           # game/battle.gd
var late_of := Callable()            # (id) -> seconds for which something has been on its way to them
var name_of := Callable()            # (id) -> name

var _on := false                     # the host is in there now
var _used := false
var _ever := false                   # the others have heard of it in this battle
var _written := {}                   # places and people as everybody has them in their file
var _due := {}                       # id -> seconds until the next look at whom they can't lead
var _told := {}                      # id -> the last list of units they can't lead
var _full := {}                      # id -> seconds for which more has been waiting for them than fits into a note
var _said := 0.0                     # on a guest: seconds until they may read it again
var _reins := {}                     # on a guest: {"men", "vehicles"}


## A battle begins. `scenario`: as in the file, the same for everybody.
func begin(scenario: Dictionary) -> void:
	end()
	_written = {"places": scenario.get("places", {}).duplicate(true), "people": scenario.get("people", {}).duplicate()}


func end() -> void:
	_on = false
	_used = false
	_ever = false
	_written = {}
	_due = {}
	_told = {}
	_full = {}
	_said = 0.0
	_reins = {}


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


func _sign() -> Dictionary:
	return {"m": "eye", "to": "everyone", "on": _on, "used": _used}


## What belongs to the whole picture for somebody who has just come in.
func whole(id: int) -> Array:
	_told.erase(id)                      # they get their list anew, with the next tick
	_due.erase(id)
	return [_sign()] if _ever else []


## `here`: id -> seat of everybody in the battle.
func tick_host(seconds: float, here: Dictionary) -> void:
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
	return {"here": here.size(), "late": late, "heavy": not here.is_empty() and units > HEAVY}


# --- Guest ---------------------------------------------------------------------------------------

## True if the message was only for this file, and not for the screens.
func hear(message: Dictionary) -> bool:
	if message.m != "reins":
		return false
	_reins = {"men": in_full(message.get("men", "")), "vehicles": in_full(message.get("vehicles", ""))}
	return true


## Every frame: whoever isn't this player's to lead leaves their selection.
func tick_guest(seconds: float) -> void:
	_said -= seconds
	if _reins.is_empty() or _reins.men.is_empty() and _reins.vehicles.is_empty():
		return
	var reins = battle.get("reins")
	if reins != null and reins.has_method("keep_off"):
		if reins.keep_off(_reins) == true and _said <= 0.0:
			_said = SAY_AGAIN
			not_yours.emit()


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
