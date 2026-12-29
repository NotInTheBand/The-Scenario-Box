extends RefCounted
## What somebody at another window may ask of Gods Eye View, looked at before anything is done: is it an action, may this person
## do it, does it hold nothing that only the battle itself fills in, and have they any of the battle's time left. Whether there
## is room, or a group is still there, the parts of the mode know. docs/gods-eye-requests.md has all of it for people.
##
## Not switched on yet: nothing asks this file, and only the host changes the battle (December 2026).
##
## `who` is what the battle knows of a person, never what a message says: {"who": number, "seat", "side", "leader": bool, ...}.
## The leader is the one who decides, so for them only the questions about the action itself and their rights count.

## What nobody but the leader does: it writes to their disk, or holds the battle up for everybody.
const LEADER_ONLY := ["keep", "time"]
## Fields with which the mode says how something is taken back. The parts trust what stands in them, so they never come from a
## window. Taking back is a request of its own, without any of this.
const INNER := ["was", "gone", "were", "names", "back", "again"]
## The same for a field that means something else in other actions. Names for what is new are given by the battle: one that is
## there already would take the other's place.
const INNER_IN := {"place": ["name", "people"], "split": ["name"], "person": ["person"], "own": ["order", "lend"]}
const LOOSE := {"trigger": ["events", "event"], "goal": ["goals", "goal"], "place_mark": ["places", "place"]}      # these change what is there, by its name
const OURS := "eye_"                 # how names begin that the mode gave
const NEW := "new_"                  # and those for which it gives one, only within the same action
const FARTHEST := 100000.0           # no number in an action is larger
const LETTERS := 1000                # of a text inside of a trigger. The checker is stricter
const MOST_IN_MANY := 12             # all of them are done in one go, and each can take 50 ms in a large mission
const MOST_DEEP := 24                # as in actions.gd
## Entries of one person that stay in the mission, until they are taken out. Each trigger is work for the rest of the battle, and
## the others' screens take only so many goals.
const MOST_OF := {"events": 100, "goals": 40, "places": 100}

## A trigger costs a battle fifty times as much as a word to somebody, and in a large mission ten times what it does in a small
## one. So what counts is the time that requests take, not their number. Everybody has a purse of it.
const IN_HAND := 0.25                # seconds
const BACK := 0.05                   # seconds for each second that passes
const DEEPEST := -1.0                # one large request can't lock its sender out for longer than it takes to get this back
const IN_A_PICTURE := 0.008          # after this much, the next one waits for the next picture

var actions: GDScript                # gods_eye/actions.gd
var shown: Callable                  # (text, most) -> text without letters that can't be seen: send/parcel.gd
var scenario: Callable               # () -> the scenario as it is now, only to read

var _purse := {}                     # who -> seconds left
var _made := {}                      # who -> {"events": [names], ...}
var _now := 0.0                      # taken in this picture
var _before := {}                    # part -> what the mission had before the request that is being done
var _odd := RegEx.create_from_string("[^\\x20-\\x7e]")


func setup(actions_: GDScript, shown_: Callable, scenario_: Callable) -> void:
	actions = actions_
	shown = shown_
	scenario = scenario_


## A battle begins, or begins anew.
func begin() -> void:
	_purse = {}
	_made = {}
	_now = 0.0
	_before = {}


## Once in every picture, before any request is done.
func tick(seconds: float) -> void:
	_now = 0.0
	for n in _purse.keys():
		_purse[n] += BACK * seconds
		if _purse[n] >= IN_HAND:
			_purse.erase(n)              # full again, as for somebody who never asked


## Whether another request can be done in this picture. If not, it waits. That is no refusal.
func has_room() -> bool:
	return _now < IN_A_PICTURE


## Right before a request is done. `may`: the parts this person has now, from rights.gd.
## {"ok": true, "action": what to do in place of what was sent} or {"ok": false, "code", "why"}
func look(who: Dictionary, action, may: Array) -> Dictionary:
	var leads: bool = who.get("leader") == true
	_before = {}
	if not leads and left(int(who.get("who", -1))) <= 0.0:
		return _no("busy", "The battle is still busy with what you asked for. Try again in a moment.")
	# What comes with it is cleaned first, so that everything after this sees what is going to be done.
	var clean = _clean(action, 0)
	if clean == null:
		return _no("wrong", "Something in this request makes no sense.")
	var wrong: String = actions.wrong(clean)
	if wrong != "":
		return _no("wrong", wrong)
	if not leads and clean.a == "many" and clean.actions.size() > MOST_IN_MANY:
		return _no("wrong", "That is too much at once.")
	for x in clean.actions if clean.a == "many" else [clean]:
		var why := _inner(x)
		if why != "":
			return _no("wrong", why)
		if not leads and x.a in LEADER_ONLY:
			return _no("not_yours", "Only the host can do that.")
		if not leads and not _is_above(who) and _ends(x, {}):
			return _no("not_yours", "Only the host can end the battle.")
	for right in actions.rights_for(clean):
		if not right in may:
			return _no("not_yours", "You may not do that in this battle.")
	if not leads:
		var full := _too_many(int(who.get("who", -1)), clean)
		if full != "":
			return _no("no", full)
		var now: Dictionary = scenario.call()
		for part in MOST_OF:
			_before[part] = now.get(part, {}).duplicate()
	return {"ok": true, "action": clean}


## Right after a request, also one that was refused: how long it took, with `look`.
func took(who: Dictionary, seconds: float) -> void:
	_now += seconds
	if who.get("leader") == true:
		return
	var n := int(who.get("who", -1))
	_purse[n] = maxf(left(n) - seconds, DEEPEST)
	if _before.is_empty():
		return                       # it was refused here
	# Compared with before, because an answer doesn't name what came along with a trigger, or what was done before it went wrong.
	var now: Dictionary = scenario.call()
	for part in MOST_OF:
		for name in now.get(part, {}):
			if not _before[part].has(name):
				_made.get_or_add(n, {}).get_or_add(part, []).append(name)
	_before = {}


## Seconds of the battle's time that somebody has left.
func left(n: int) -> float:
	return _purse.get(n, IN_HAND)


func _no(code: String, why: String) -> Dictionary:
	return {"ok": false, "code": code, "why": why}


# What a window can't know, or may not decide. "" if there is nothing of it.
func _inner(x: Dictionary) -> String:
	for field in INNER + INNER_IN.get(x.a, []):
		if x.has(field):
			return "\"%s\" isn't for a request." % field
	# The numbers that a battle's own window gives to men mean somebody else, or nobody, at another one.
	for n in x.get("who", []) + [x.get("vehicle", ""), x.get("near", "")]:
		if str(n).begins_with("#"):
			return "Single men are named by their number in the match."
	var now: Dictionary = scenario.call()
	if LOOSE.has(x.a) and str(x.get("name", "")) != "" and not now.get(LOOSE[x.a][0], {}).has(x.name):
		return "This %s isn't there any more." % {"events": "trigger", "goals": "goal", "places": "place"}[LOOSE[x.a][0]]
	# What a trigger brings along is new, or was brought along before. It never changes what the mission has.
	for part in x.get("with", {}):
		for n in x["with"][part]:
			if not n.begins_with(NEW) and not (n.begins_with(OURS) and now.get(part, {}).has(n)):
				return "\"%s\" can't come along with this." % n.left(40)
	return ""


# A role that belongs to no side has nothing to win.
func _is_above(who: Dictionary) -> bool:
	return str(who.get("seat", "")) != "" and str(who.get("side", "")) == ""


# Whether the steps in it can end the battle, also those of the mission that it starts by name.
func _ends(v, seen: Dictionary) -> bool:
	if v is Array:
		return v.any(func(x): return _ends(x, seen))
	if not v is Dictionary:
		return false
	if v.has("end"):
		return true
	var named := []
	# "listen" and the step "event" let a trigger of the mission go off that was asleep.
	if v.get("event") is String and not is_same(v.get("on"), false) and v.get("a", "run") in ["run", "listen"]:
		named = ["events", v.event]
	elif v.get("use") is String:
		named = ["own_steps", v.use]
	if not named.is_empty() and not seen.has(named):
		seen[named] = true
		if _ends(scenario.call().get(named[0], {}).get(named[1]), seen):
			return true
	return v.values().any(func(x): return _ends(x, seen))


# Those of somebody that are still in the mission, together with what this would add.
func _too_many(n: int, action: Dictionary) -> String:
	var more := {}
	for x in action.actions if action.a == "many" else [action]:
		if LOOSE.has(x.a) and str(x.get("name", "")) == "" and x.get(LOOSE[x.a][1]) != null:
			more[LOOSE[x.a][0]] = more.get(LOOSE[x.a][0], 0) + 1
		for part in x.get("with", {}):
			if part in MOST_OF:
				more[part] = more.get(part, 0) + x["with"][part].keys().filter(func(m): return m.begins_with(NEW)).size()
	for part in more:
		# The names of those that are gone stay in the list: doing a step again brings them back.
		var there: Dictionary = scenario.call().get(part, {})
		var mine: int = _made.get(n, {}).get(part, []).filter(func(x): return there.has(x)).size()
		if mine + more[part] > MOST_OF[part]:
			return "You have %d %s in this battle already. Take one out first." % [mine, {"events": "triggers", "goals": "goals", "places": "places"}[part]]
	return ""


# A copy with nothing in it but plain data of a sensible size, or null.
func _clean(v, deep: int):
	if deep > MOST_DEEP:
		return null
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v if is_finite(v) and absf(v) <= FARTHEST else null
		TYPE_STRING:
			return _text(v)
		TYPE_ARRAY:
			var out := []
			for x in v:
				var one = _clean(x, deep + 1)
				if one == null and x != null:
					return null
				out.append(one)
			return out
		TYPE_DICTIONARY:
			var out := {}
			for key in v:
				if not key is String or _text(key) != key:
					return null              # a name that looks like another one
				var one = _clean(v[key], deep + 1)
				if one == null and v[key] != null:
					return null
				out[key] = one
			return out
	return null


func _text(text: String) -> String:
	if text.length() > LETTERS:
		text = text.left(LETTERS)
	return shown.call(text.replace("\n", " "), LETTERS) if _odd.search(text) != null else text
