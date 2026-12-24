extends RefCounted
## Who in a lobby of ours has agreed to Gods Eye View. The host switches it on in the lobby, everybody reads what the host may
## do with it and answers, and only then the host has it in the battle. Knows neither the game nor Steam: `lobby` is
## game/lobby.gd. docs/together.md, "Gods Eye View", has the marks.
##
## An answer belongs to one question. With another scenario, or once the host has switched on something else, it doesn't
## count any more, and everybody is asked anew. The same once the host plays for a side against others, who had agreed to
## somebody who only leads from above. So nobody has ever agreed to something they haven't read.

const MOST := 300                    # letters of a mark that are read
const AGAIN := 120.0                 # seconds until the host may ask once more in the same battle
const TIMES := 3                     # how often the host may ask in one battle
const COMMANDER := "commander"       # an AI program of the host's leads, too. Never part of "all of it": the host switches it on by itself
const COMMANDER_NEEDS := ["units", "control"]
const ANSWER := 60.0                 # seconds that everybody has for an answer in the battle

var lobby                            # game/lobby.gd
var known := []                      # every part there is, from rights.gd
var may := []                        # what the scenario lets the host do. Only on the host
var refused_by := []                 # why it is off in this match: names, for the host

var _wanted := []                    # what the host has switched on, also while a scenario forbids some of it
var _of := ""                        # the scenario
var _plays := ""                     # the side the host plays for, if there is somebody else's
var _told := ""                      # the one that the question names
var _count := 0                      # rises with every question
var _wait := 0.0
var _given_up := false               # it was on in this battle, until somebody took back their yes
var _asked := 0                      # how often in this battle
var _before := ""                    # the question that all had agreed to, while the host asks for more in the battle


## The host has chosen a scenario, or it isn't known any more.
func begin(may_: Array, scenario: String) -> void:
	may = may_
	if scenario == _of:
		return
	_of = scenario
	if scenario == "":
		_wanted = []
		_wait = 0.0
		refused_by = []
	else:
		_ask()


## The host, before there is a scenario: what they would like to have, as far as it allows that.
func wish(parts: Array) -> void:
	_wanted = parts.duplicate()


## The host: what they want to have in the battle, [] for nothing. Before the match.
func want(parts: Array) -> void:
	_wanted = parts.duplicate()
	if _fit(parts) != on():
		_ask()


## The host: which side they play for, "" for none or if there is only one. Before the match. What everybody reads names it,
## so another side is another question, and so is none.
func plays_for(side: String) -> void:
	_plays = side
	if side != _told and not on().is_empty():
		_ask()


# What the scenario lets the host do of these.
func _fit(parts: Array) -> Array:
	return _of_these(may, parts)


func _of_these(all: Array, parts: Array) -> Array:
	var out := all.filter(func(p): return p in parts)
	return out + [COMMANDER] if COMMANDER in parts and COMMANDER_NEEDS.all(func(p): return p in out) else out


func _ask() -> void:
	_told = _plays
	var parts := _fit(_wanted)
	if not parts.is_empty():
		_count += 1
	lobby.set_mark("sbx_eye", "%d.%s;%s;%s" % [_count, _of, ",".join(parts), _told] if not parts.is_empty() else "")


# --- For everybody ---------------------------------------------------------------------------------------

## What the host has switched on. Read from the lobby, so it is the same on every computer.
func on() -> Array:
	return read(lobby.mark("sbx_eye"))


func read(mark: String) -> Array:
	var parts := mark.left(MOST).get_slice(";", 1).split(",") if ";" in mark.left(MOST) else PackedStringArray()
	return _of_these(known, Array(parts))


## What the host may do in the battle at this moment, if `why_not` has nothing against it. While they ask for more, that is
## what everybody had agreed to before.
func granted() -> Array:
	return read(_before) if _before != "" else on()


## The side the host plays for against others, as the question names it, or "".
func side_in_question() -> String:
	return lobby.mark("sbx_eye").left(MOST).get_slice(";", 2) if on() != [] and lobby.mark("sbx_eye").left(MOST).count(";") > 1 else ""


## "yes", "no", or "" while they haven't answered this question.
func answer_of(id: int) -> String:
	return _answer_to(id, question())


func _answer_to(id: int, asked: String) -> String:
	if asked == "":
		return ""
	var said: String = lobby.mark_of(id, "sbx_eye_ok")
	if said == "no." + asked:
		return "no"
	return "yes" if said == "yes." + asked or asked in lobby.mark_of(id, "sbx_eye_had").left(MOST * (TIMES + 1)).split("|") else ""


## Whether they have answered something here before that isn't what is asked now.
func has_changed(id: int) -> bool:
	return not on().is_empty() and answer_of(id) == "" and lobby.mark_of(id, "sbx_eye_ok") != ""


## What the lobby asks now, "" for nothing.
func question() -> String:
	return lobby.mark("sbx_eye").left(MOST)


## The player at this computer answers. `shown` is the question they had on the screen: the host may have changed something in
## the very moment in which they pressed. Then a yes counts for nothing.
func answer(yes: bool, shown: Variant = null) -> void:
	var now := question()
	if yes and shown != null and str(shown) != now:
		return
	if now != "":
		# If the host asks for more and somebody doesn't want that, what was agreed to before goes on. So those yeses stay.
		var had := Array(lobby.mark_of(lobby.me(), "sbx_eye_had").split("|", false)).filter(func(q): return q != now)
		if yes:
			had.append(now)
		lobby.set_my_mark("sbx_eye_had", "|".join(had.slice(-TIMES - 1)))
		lobby.set_my_mark("sbx_eye_ok", ("yes." if yes else "no.") + now)


## "" before a match, "on" or "off" for this one, "asked" while the host asks in the middle of it.
func in_match() -> String:
	return {"1": "on", "0": "off", "?": "asked", "+": "asked"}.get(lobby.mark("sbx_eye_on"), "")


## Whether the host has it and asks for more. With a no, everything stays as it was.
func is_more() -> bool:
	return lobby.mark("sbx_eye_on") == "+"


## On a guest: this match has it, and they haven't said yes. So they are asked before they go in.
func holds(me: int) -> bool:
	return in_match() == "on" and not on().is_empty() and answer_of(me) != "yes"


# --- The match, on the host -------------------------------------------------------------------------------

## Before the game hears of the start. `going`: {id: name} of all who will be in the battle, also those without the Box.
func settle(going: Dictionary) -> void:
	refused_by = going.keys().filter(func(id): return answer_of(id) != "yes").map(func(id): return going[id])
	_wait = 0.0
	_asked = 0
	_before = ""
	_given_up = false
	lobby.set_mark("sbx_eye_on", "" if on().is_empty() else "1" if refused_by.is_empty() else "0")


func end_match() -> void:
	_before = ""
	_given_up = false
	refused_by = []
	lobby.set_mark("sbx_eye_on", "")


## The host asks in the middle of a battle: for `parts`, or for [], which is what they wanted in the lobby, or else all. If
## they have it already, for what comes on top of that. "" or why not.
func ask_now(parts: Array) -> String:
	var more := in_match() == "on"
	if more and parts.all(func(p): return p in on()):
		return ""
	if may.is_empty():
		return "The maker of this scenario doesn't want Gods Eye View in it."
	if in_match() == "asked":
		return "The others are being asked."
	if more and _fit(on() + parts) == on():
		return "The maker of this scenario doesn't want that in it."
	if _asked >= TIMES:
		return "They have been asked %d times in this battle. That is enough. Ask again in the lobby." % TIMES
	if _wait > 0.0:
		return "They have only just been asked. Try again in a while."
	_wait = AGAIN
	_asked += 1
	_given_up = false
	if more:
		_before = question()
	var wanted := _fit(on() + parts if more else parts)
	if wanted.is_empty():
		wanted = may.filter(func(p): return p in _wanted)
	_wanted = wanted if not wanted.is_empty() else may.duplicate()
	_ask()
	lobby.set_mark("sbx_eye_on", "+" if more else "?")
	return ""


func tick(seconds: float) -> void:
	_wait = maxf(_wait - seconds, 0.0)


## Looks at the answers during the battle: to what was asked in it, and whether somebody has taken back their yes. `here`:
## {id: name} of the others in it.
func look(here: Dictionary) -> void:
	# Whoever took it back may give it again by themselves. It is the same question, and they have read it.
	if in_match() == "off" and _given_up and here.keys().all(func(id): return answer_of(id) == "yes"):
		_given_up = false
		refused_by = []
		lobby.set_mark("sbx_eye_on", "1")
	if not in_match() in ["asked", "on"]:
		return
	var no := here.keys().filter(func(id): return answer_of(id) == "no")
	if not no.is_empty():
		_wait = maxf(_wait, AGAIN) if in_match() == "on" else _wait
		_given_up = in_match() == "on"
		refused_by = no.map(func(id): return here[id])
		_refused(here)
	elif in_match() == "on":
		return
	elif here.keys().all(func(id): return answer_of(id) == "yes"):
		refused_by = []
		_before = ""
		lobby.set_mark("sbx_eye_on", "1")
	elif _wait <= AGAIN - ANSWER:          # somebody doesn't answer
		refused_by = here.keys().filter(func(id): return answer_of(id) == "").map(func(id): return here[id])
		_refused(here)


# Off, or back to what all had agreed to before the host asked for more. Whoever has come since then hasn't.
func _refused(here: Dictionary) -> void:
	if _before != "":
		lobby.set_mark("sbx_eye", _before)
		_wanted = read(_before)
		refused_by = here.keys().filter(func(id): return _answer_to(id, _before) != "yes").map(func(id): return here[id])
		_before = ""
		if refused_by.is_empty():
			lobby.set_mark("sbx_eye_on", "1")
			return
	lobby.set_mark("sbx_eye_on", "0")


## Whether the host has it at this moment: "" or why not. `here` as in `look`, but with those who can't be asked, too.
func why_not(here: Dictionary) -> String:
	match in_match():
		"asked" when _before == "":
			return "The others are being asked whether they agree."
		"off":
			return "Gods Eye View is off in this battle. It needs a yes from: %s" % ", ".join(refused_by)
		"":
			return "Gods Eye View wasn't switched on in the lobby."
	var agreed_to := _before if _before != "" else question()
	var without := here.keys().filter(func(id): return _answer_to(id, agreed_to) != "yes").map(func(id): return here[id])
	return "" if without.is_empty() else "Gods Eye View waits until everybody in the battle has agreed. Not yet: %s" % ", ".join(without)
