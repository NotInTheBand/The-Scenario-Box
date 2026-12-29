extends RefCounted
## Who in a lobby of ours has Gods Eye View, and who has agreed to that. The host switches it on in the lobby and says who has
## it: the host, players, or both. Everybody reads the names and what each may do, and answers, and only then they have it in
## the battle. Knows neither the game nor Steam: `lobby` is game/lobby.gd. docs/together.md, "Gods Eye View", has the marks.
##
## An answer belongs to one question. With another scenario, somebody more who would have it, or something else that is
## switched on, it doesn't count any more, and everybody is asked anew. The same once one of them plays for a side against
## others, who had agreed to somebody who only leads from above. So nobody has ever agreed to something they haven't read.
## Fewer people than were asked about need no new yes, so the host can take it from somebody at any time.

const MOST := 1200                   # letters of a mark that are read
const MOST_PEOPLE := 10              # who can have it
const LONG := 100                    # letters of a question that are kept as they are among the old ones
const AGAIN := 120.0                 # seconds until the host may ask once more in the same battle
const SOON := 5.0                    # the same after everybody said yes
const TIMES := 3                     # how often the host may ask in one battle, without what everybody agreed to
const COMMANDER := "commander"       # an AI program of the host's leads, too. Never part of "all of it": the host switches it on by itself
const COMMANDER_NEEDS := ["units", "control"]
const ALONE := 15.0                  # seconds of battle without any of those who have it, until the host may do it for them
const ANSWER := 60.0                 # seconds that everybody has for an answer in the battle

var lobby                            # game/lobby.gd
var known := []                      # every part there is, from rights.gd
var may := []                        # what the scenario lets the host do. Only on the host
var refused_by := []                 # why it is off in this match: names, for the host

var _wanted := []                    # what the host has switched on, also while a scenario forbids some of it
var _of := ""                        # the scenario
var _next_of := ""                   # the scenario since then, while an old yes goes on for it
var _on_the_way := false             # between two maps: nothing is asked before everybody has their role again
var _plays := ""                     # the side the host plays for, if there is somebody else's
var _people = null                   # who should have it: id -> {"side", "role": what their role has by itself, [] if it says nothing, "limits": a mark of the limits that count for them (`told` in rights.gd)}. null: only the host
var _taken := {}                     # those of the question from whom the host took it. Only on the host
var _in_roles := []                  # what roles of this scenario have by themselves, all together
var _by_itself := false              # switched on only because of such a role
var _count := 0                      # rises with every question
var _wait := 0.0
var _alone := 0.0                    # seconds of battle since one of them was last there, or since it began. Only on the host
var _clock := 0.0                    # the battle's time when that was counted
var _given_up := false               # it was on in this battle, until somebody took back their yes
var _asked := 0                      # how often in this battle
var _before := ""                    # the question that all had agreed to, while the host asks for more in the battle
var _people_before = null            # and who should have it then


## The host has chosen a scenario, or it isn't known any more. `in_roles`: what roles of it have by themselves, all together.
## With such a role the lobby begins with it switched on.
func begin(may_: Array, scenario: String, in_roles := []) -> void:
	may = may_
	if scenario == (_next_of if _next_of != "" else _of):
		return
	if _on_the_way and scenario != "":
		_next_of = scenario
		_in_roles = in_roles
		return
	_of = scenario
	_next_of = ""
	_on_the_way = false
	_in_roles = in_roles
	if _by_itself:
		_wanted = []
	_by_itself = not in_roles.is_empty() and _wanted.is_empty()
	if _by_itself:
		_wanted = in_roles.duplicate()
	if scenario == "":
		_wanted = []
		_by_itself = false
		_wait = 0.0
		refused_by = []
		_people = null
		_taken = {}
	else:
		_ask()


## The host, before a match goes on to another map of the same pack. Nothing is asked until `arrives`.
func sets_out() -> void:
	_on_the_way = in_match() == ""


## Everybody has their role again. If the same people would have the same as before, word for word, or fewer of them, everybody has agreed to that
## already, and what they said goes on counting. Otherwise it's a new question.
func arrives() -> void:
	if not _on_the_way:
		return
	_on_the_way = false
	if _next_of != "":
		_look_anew()                   # somebody less than before needs no new yes here either


## The host, before there is a scenario: what they would like to have, as far as it allows that.
func wish(parts: Array) -> void:
	_wanted = parts.duplicate()


## The host: what they want to have in the battle, [] for nothing. Before the match.
func want(parts: Array) -> void:
	_wanted = parts.duplicate()
	_by_itself = false
	_look_anew()


## What the host can switch on here: what the scenario allows, and what its roles have by themselves.
func choices() -> Array:
	return _of_these(known, may + _in_roles)


## What the host has switched on, also while nobody has it.
func switched_on() -> Array:
	return _of_these(choices(), _wanted)


## The host: who should have it, as `_people`, and which side the host plays for, "" for none or if there is only one. Before
## the match. What everybody reads names both, so somebody more is another question, and so is another side.
func give_to(people: Dictionary, plays: String) -> void:
	_people = people.duplicate(true)
	_plays = plays
	_look_anew()


func _look_anew() -> void:
	if _on_the_way:
		return
	var now := _list()
	if not now.is_empty() and _is_less(now, who(question())):
		_taken = {}
		for id in who(question()):
			if not now.has(id):
				_taken[id] = true
		_tell_taken()
	elif _in_words(now) != question().substr(question().find(".") + 1):
		_ask()


# Whether nobody in `now` has more than they were agreed to. Then it needs no new yes.
func _is_less(now: Dictionary, asked: Dictionary) -> bool:
	return question().substr(question().find(".") + 1).get_slice(";", 0) == _of and now.keys().all(func(id): return asked.get(id) == now[id])


# Who would have it, with the parts that come out for each: id -> {"side", "parts"}.
func _list() -> Dictionary:
	var host: int = lobby.host()
	var out := {}
	var from: Dictionary = _people if _people != null else {host: {"side": _plays, "role": []}}
	for id in from:
		# The smaller of two: what the lobby has switched on, and what the maker allows. A role's own list goes before the scenario's.
		var parts := _fit(_wanted) if from[id].role.is_empty() else _of_these(from[id].role, _wanted)
		if id != host:
			parts.erase(COMMANDER)       # that is a program on the host's computer
		if not parts.is_empty() and out.size() < MOST_PEOPLE:
			out[id] = {"side": _plays if id == host else from[id].side, "parts": parts, "limits": from[id].get("limits", "")}
	return out


# The question without its number. Mostly only the host has it, and then nothing is said of who.
func _in_words(list: Dictionary) -> String:
	if list.is_empty():
		return ""
	var host: int = lobby.host()
	var all := []
	for id in list:
		all += list[id].parts
	all = _of_these(known, all)
	var names := PackedStringArray()
	if not list.has(host):
		names.append("-")
	for id in list:
		var same: Array = all if id == host else all.filter(func(p): return p != COMMANDER)
		var parts: String = "" if list[id].parts == same else "+".join(list[id].parts)
		var limits: String = list[id].limits
		# Other limits are another question, or a yes to a little would count for a lot.
		if id != host or parts != "" or limits != "":
			names.append("%d:%s:%s" % [id, "" if id == host else list[id].side, "+".join(list[id].parts) if limits != "" else parts] + (":" + limits if limits != "" else ""))
	return ";".join([_of, ",".join(all), list[host].side if list.has(host) else ""] + ([",".join(names)] if not names.is_empty() else []))


# What the scenario lets the host do of these.
func _fit(parts: Array) -> Array:
	return _of_these(may, parts)


func _of_these(all: Array, parts: Array) -> Array:
	var out := all.filter(func(p): return p in parts)
	return out + [COMMANDER] if COMMANDER in parts and COMMANDER_NEEDS.all(func(p): return p in out) else out


func _ask() -> void:
	if _next_of != "":
		_of = _next_of
		_next_of = ""
	var list := _list()
	if in_match() == "":
		_taken = {}
	for id in _taken:                  # in a battle: not without the host's word
		list.erase(id)
	var text := _in_words(list)
	if text != "":
		_count += 1
	lobby.set_mark("sbx_eye", "%d.%s" % [_count, text] if text != "" else "")
	_tell_taken()


func _tell_taken() -> void:
	lobby.set_mark("sbx_eye_off", ",".join(_taken.keys()))


# --- For everybody ---------------------------------------------------------------------------------------

## What can be done with it in this lobby, by anybody. Read from the lobby, so it is the same on every computer.
func on() -> Array:
	return read(lobby.mark("sbx_eye"))


func read(mark: String) -> Array:
	var parts := mark.left(MOST).get_slice(";", 1).split(",") if ";" in mark.left(MOST) else PackedStringArray()
	return _of_these(known, Array(parts))


## Who would have it by this question: id -> {"side" they play for against others, "parts", "limits": "" for none}, the host too if they are among them.
func who(mark: String) -> Dictionary:
	var all := read(mark)
	var bits := mark.left(MOST).split(";")
	if all.is_empty():
		return {}
	var host: int = lobby.host()
	var others := all.filter(func(p): return p != COMMANDER)
	var out := {host: {"side": bits[2] if bits.size() > 2 else "", "parts": all, "limits": ""}}
	for one in (bits[3].split(",", false) if bits.size() > 3 else PackedStringArray()).slice(0, MOST_PEOPLE + 1):
		if one == "-":
			out.erase(host)
			continue
		var about := one.split(":")
		var id := about[0].to_int()
		if not about.size() in [3, 4] or id <= 0:
			continue
		var parts := _of_these(known, Array(about[2].split("+", false))).filter(func(p): return id == host or p != COMMANDER)
		var limits: String = about[3].left(20) if about.size() == 4 else ""
		if id == host:
			out[id] = {"side": bits[2], "parts": parts, "limits": limits}
		else:
			out[id] = {"side": about[1], "parts": parts if about[2] != "" else others, "limits": limits}
	return out


## From whom the host has taken it since everybody was asked. It counts at once.
func taken() -> Array:
	return _taken.keys() if lobby.i_am_host() else Array(lobby.mark("sbx_eye_off").left(MOST).split(",", false)).map(func(t): return t.to_int())


## The question that counts in the battle at this moment: while the host asks for more, the one that everybody had agreed to
## before.
func agreed_to() -> String:
	if lobby.i_am_host():
		return _before if _before != "" else question()
	return lobby.mark("sbx_eye_was").left(MOST) if is_more() else question()


## What this person, 0 for the host, may do in the battle at this moment, if `why_not` has nothing against it. `here`: as there.
func granted(id := 0, here := {}) -> Array:
	id = id if id != 0 else lobby.host()
	if stands_in(here, id):
		return read(agreed_to()).filter(func(p): return p != COMMANDER)
	return who(agreed_to()).get(id, {}).get("parts", []) if not id in taken() else []


## Whether the host does it for others: everybody agreed to those, not to the host, and none of them is in the battle. The
## question says so, which makes a yes to them one to this, too. Only after a while: they may still be loading, or their line
## may have broken for a moment, and a host who plays against others would see everybody meanwhile.
func stands_in(here: Dictionary, id := 0) -> bool:
	var named := who(agreed_to())
	return _alone >= ALONE and (id == 0 or id == lobby.host()) and not named.is_empty() and not named.has(lobby.host()) and not named.keys().any(func(x): return here.has(x))


## The side the host plays for against others, as the question names it, or "".
func side_in_question() -> String:
	return who(question()).get(lobby.host(), {}).get("side", "")


## "yes", "no", or "" while they haven't answered this question.
func answer_of(id: int) -> String:
	return _answer_to(id, question())


func _answer_to(id: int, asked: String) -> String:
	if asked == "":
		return ""
	var said: String = lobby.mark_of(id, "sbx_eye_ok")
	if said == "no." + asked:
		return "no"
	return "yes" if said == "yes." + asked or _short(asked) in lobby.mark_of(id, "sbx_eye_had").left((LONG + 1) * (TIMES + 1)).split("|") else ""


# Steam has little room for what belongs to one player, so of a long question only a fingerprint is kept.
static func _short(asked: String) -> String:
	return asked if asked.length() <= LONG else asked.sha256_text().left(32)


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
		var had := Array(lobby.mark_of(lobby.me(), "sbx_eye_had").split("|", false)).filter(func(q): return q != _short(now))
		if yes:
			had.append(_short(now))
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
	_alone = 0.0
	_forget_before()
	_given_up = false
	lobby.set_mark("sbx_eye_on", "" if on().is_empty() else "1" if refused_by.is_empty() else "0")


## The battle goes on. `now`: its own time, so a pause doesn't count. `here`: as in `look`. `in_lobby`: ids of those who are
## still in the lobby. Whoever has left that isn't coming back by themselves, so they aren't waited for.
func passes(now: float, here: Dictionary, in_lobby: Array) -> void:
	var on_ := clampf(now - _clock, 0.0, 1.0)      # loading a battle sets its clock
	_clock = now
	var named := who(agreed_to()).keys()
	if named.any(func(id): return here.has(id)):
		_alone = 0.0
	elif not named.any(func(id): return id in in_lobby):
		_alone = ALONE
	else:
		_alone += on_


func end_match() -> void:
	_alone = 0.0
	_forget_before()
	_given_up = false
	refused_by = []
	lobby.set_mark("sbx_eye_on", "")


## The host asks in the middle of a battle: for `parts`, or for [], which is what they wanted in the lobby, or else all. If
## they have it already, for what comes on top of that. `people`: who should have it besides, as in `_people`. "" or why not.
func ask_now(parts: Array, people := {}) -> String:
	var more := in_match() == "on"
	if more and people.is_empty() and parts.all(func(p): return p in on()):
		return ""
	if may.is_empty():
		return "The maker of this scenario doesn't want Gods Eye View in it."
	if in_match() == "asked":
		return "The others are being asked."
	if more and people.is_empty() and _fit(on() + parts) == on():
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
		_people_before = _people
		lobby.set_mark("sbx_eye_was", _before)
	var wanted := _fit(_wanted + parts if more else parts)
	if wanted.is_empty():
		wanted = may.filter(func(p): return p in _wanted)
	_wanted = wanted if not wanted.is_empty() or more else may.duplicate()
	if not people.is_empty():
		_people = (_people if _people != null else {lobby.host(): {"side": _plays, "role": []}}).merged(people, true)
		for id in people:
			_taken.erase(id)
	_ask()
	lobby.set_mark("sbx_eye_on", "+" if more else "?")
	return ""


## The host takes it from somebody. Nobody is asked, and it counts at once.
func take(id: int) -> void:
	_taken[id] = true
	_tell_taken()


## The host gives it back to somebody of whom everybody has read. False if they have to be asked first.
func give_back(id: int) -> bool:
	if not who(agreed_to()).has(id) or in_match() == "off" and not _given_up:
		return false
	_taken.erase(id)
	_tell_taken()
	return true


func _forget_before() -> void:
	_before = ""
	_people_before = null
	lobby.set_mark("sbx_eye_was", "")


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
		# Both limits are there so that nobody is pestered. Nobody was, so the host can name a friend soon.
		_wait = SOON
		_asked = maxi(_asked - 1, 0)
		lobby.set_mark("sbx_eye_on", "1")      # before the old question goes, or the others would have nothing for a moment
		_forget_before()
	elif _wait <= AGAIN - ANSWER:          # somebody doesn't answer
		refused_by = here.keys().filter(func(id): return answer_of(id) == "").map(func(id): return here[id])
		_refused(here)


# Off, or back to what all had agreed to before the host asked for more. Whoever has come since then hasn't.
func _refused(here: Dictionary) -> void:
	if _before != "":
		lobby.set_mark("sbx_eye", _before)
		_wanted = read(_before)
		_people = _people_before
		refused_by = here.keys().filter(func(id): return _answer_to(id, _before) != "yes").map(func(id): return here[id])
		if refused_by.is_empty():
			lobby.set_mark("sbx_eye_on", "1")
			return _forget_before()
		_forget_before()
	lobby.set_mark("sbx_eye_on", "0")


## Whether this person, 0 for the host, has it at this moment: "" or why not. `here` as in `look`, but with those who can't be
## asked, too. Only on the host this is what counts. Elsewhere it says what a window shows.
func why_not(here: Dictionary, id := 0) -> String:
	var why := why_off(here)
	if why != "":
		return why
	id = id if id != 0 else lobby.host()
	if stands_in(here, id):
		return ""
	if not who(agreed_to()).has(id) or id in taken():
		return "You have given Gods Eye View away in this battle." if id == lobby.host() else "The host has taken Gods Eye View back for now." if id in taken() else "The host hasn't given you Gods Eye View."
	return ""


## Whether this match has it at this moment, whoever uses it: "" or why not.
func why_off(here: Dictionary) -> String:
	match in_match():
		"asked" when not is_more():
			return "The others are being asked whether they agree."
		"off":
			return "Gods Eye View is off in this battle. It needs a yes from: %s" % ", ".join(refused_by)
		"":
			return "Gods Eye View wasn't switched on in the lobby."
	var asked := agreed_to()
	var without := here.keys().filter(func(x): return _answer_to(x, asked) != "yes").map(func(x): return here[x])
	return "" if without.is_empty() else "Gods Eye View waits until everybody in the battle has agreed. Not yet: %s" % ", ".join(without)
