extends RefCounted
## What a host can do in Gods Eye View, as data: which part does it, which right it needs, and what has to be in it.
## Every action goes through `wrong` first. It looks at the shape only. Whether a group or an event is there, the part knows.
## docs/gods-eye.md explains them.

const MOST_WHO := 700            # more than can be on the field, because undo names every man
const MOST_IN_MANY := 60
const MOST_DEEP := 24
const MOST_SIZE := 5000          # values in one action, so that a pasted trigger can't hold up the battle

## "?" at the end of a kind: may be left out.
const LIST := {
	"place": {"part": "units", "may": "units", "with": {"units": "units", "side": "name", "at": "point", "facing": "number?", "owner": "owner?", "players": "bool?", "order": "data?", "name": "name?", "people": "data?", "seat": "name?", "was": "data?"}},
	"arrive": {"part": "units", "may": "units", "with": {"units": "units", "side": "name", "at": "point", "by": "name?", "from": "point?", "stay": "bool?", "owner": "owner?", "gone": "who?", "names": "who?", "were": "who?"}},
	"put": {"part": "units", "may": "units", "with": {"who": "who", "at": "point", "facing": "number?", "back": "data?"}},
	"turn": {"part": "units", "may": "units", "with": {"who": "who", "facing": "number"}},
	"copy": {"part": "units", "may": "units", "with": {"who": "who", "at": "point"}},
	"heal": {"part": "units", "may": "units", "with": {"who": "who"}},
	"remove": {"part": "units", "may": "units", "with": {"who": "who"}},
	"refill": {"part": "units", "may": "units", "with": {"who": "who"}},
	"board": {"part": "units", "may": "units", "with": {"who": "who", "vehicle": "name", "again": "bool?"}},
	"change": {"part": "units", "may": "units", "with": {"who": "who", "skill": "name?", "safe": "bool?", "ammo": "bool?", "name": "text?"}},
	"person": {"part": "units", "may": "units", "with": {"who": "who", "name": "text", "person": "name?"}},
	"kill": {"part": "units", "may": "units", "with": {"who": "who"}},
	"split": {"part": "units", "may": "units", "with": {"who": "who", "name": "name?"}},
	"join": {"part": "units", "may": "units", "with": {"who": "who"}},
	"order": {"part": "control", "may": "control", "with": {"who": "who", "do": "name", "queue": "bool?", "place": "name?", "at": "point?", "near": "name?", "radius": "number?", "cover": "bool?", "against": "point?", "along": "name?", "vehicle": "name?", "rounds": "number?", "for": "text?", "seconds": "number?", "together": "bool?", "quiet": "bool?"}},
	"clear_queue": {"part": "control", "may": "control", "with": {"who": "who"}},
	"unqueue": {"part": "control", "may": "control", "with": {"who": "who", "behind": "number", "back": "data?"}},
	"own": {"part": "control", "may": "control", "with": {"who": "who", "owner": "owner", "seat": "name?", "order": "data?", "lend": "bool?"}},
	"players": {"part": "control", "may": "control", "with": {"who": "who", "on": "bool"}},
	"side_ai": {"part": "control", "may": "control", "with": {"side": "name", "on": "bool", "aim": "name?"}},
	"trigger": {"part": "story", "may": "triggers", "with": {"name": "name?", "event": "data_or_null", "with": "entries?"}},
	"place_mark": {"part": "story", "may": "triggers", "with": {"name": "name?", "place": "data_or_null"}},
	"goal": {"part": "story", "may": "messages", "with": {"name": "name?", "goal": "data_or_null"}},
	"run": {"part": "story", "may": "triggers", "with": {"event": "name"}},
	"stop": {"part": "story", "may": "triggers", "with": {"event": "name"}},
	"listen": {"part": "story", "may": "triggers", "with": {"event": "name", "on": "bool"}},
	"do": {"part": "story", "may": "", "with": {"steps": "steps", "with": "entries?"}},
	"say": {"part": "story", "may": "messages", "with": {"text": "text", "to": "text?", "how": "name?", "seconds": "number?", "from": "text?"}},
	"keep": {"part": "keep", "may": "", "with": {"how": "name", "title": "text?"}},
	"time": {"part": "", "may": "", "with": {"paused": "bool"}},
	"many": {"part": "", "may": "", "with": {"actions": "actions", "text": "text?"}},
}
const RIGHTS := ["units", "control", "triggers", "effects", "messages"]
const OWNERS := ["player", "ai", "story", "frozen"]
## What an action may bring along that its trigger or steps need.
## Each with the right it needs. "" for none of its own.
const ENTRIES := {"groups": "units", "places": "", "goals": "triggers", "talks": "messages", "people": "messages", "values": "triggers"}
## The right that a step needs, by its word. Every other step needs "triggers".
const STEPS := {
	"explode": "effects", "fire": "effects", "smoke": "effects", "collapse": "effects", "lay_mines": "effects",
	"card": "messages", "mark": "messages", "look": "messages", "talk": "messages", "sound": "messages", "stop_sound": "messages", "start": "messages", "finish": "messages", "fail": "messages", "drop": "messages",
	"order": "control", "owner": "control", "may_lead": "control", "resume": "control", "warn": "control", "use": "control",
	"send": "units", "put": "units", "remove": "units", "kill": "units", "surrender": "units", "protect": "units",
}


## Why this isn't an action, in words for whoever wrote the call. "" if it is one.
static func wrong(action, inside := false) -> String:
	if not action is Dictionary or not action.get("a") is String or not LIST.has(action.a):
		return "There is no such action."
	if _size(action, 0) > MOST_SIZE:
		return "That is too much at once."
	if inside and action.a == "many":
		return "Several at once can't be inside of several at once."
	var with: Dictionary = LIST[action.a]["with"]
	for key in with:
		var kind: String = with[key]
		if not action.has(key):
			if not kind.ends_with("?"):
				return "\"%s\" needs \"%s\"." % [action.a, key]
			continue
		if not _fits(action[key], kind.trim_suffix("?")):
			return "\"%s\" in \"%s\" isn't right." % [key, action.a]
	for key in action:
		if key != "a" and not with.has(key):
			return "\"%s\" doesn't know \"%s\"." % [action.a, str(key).left(40)]
	return ""


## The rights this action needs, each once. What a trigger does later counts like doing it now, or it would be a way around
## what the maker or the players allow. `as_it_was`: for undo, which only brings back a trigger that was there.
static func rights_for(action: Dictionary, as_it_was := false) -> Array:
	var out := {}
	match action.a:
		"many":
			for x in action.actions:
				for right in rights_for(x, as_it_was):
					out[right] = true
		"do":
			for right in _rights_of(action.steps):
				out[right] = true
		_:
			if LIST[action.a].may != "":
				out[LIST[action.a].may] = true
			if action.a == "trigger" and not as_it_was and action.event is Dictionary and action.event.get("do") is Array:
				for right in _rights_of(action.event["do"].filter(func(x): return x is Dictionary)):
					out[right] = true
	for part in action.get("with", {}):
		if ENTRIES[part] != "":
			out[ENTRIES[part]] = true
	return out.keys()


# Steps can have steps inside of them.
static func _rights_of(steps: Array) -> Array:
	var out := {}
	for step in steps:
		var found := false
		for word in STEPS:
			if step.has(word):
				out[STEPS[word]] = true
				found = true
				break
		if found:
			continue
		var inner := false
		for value in step.values():
			if value is Array and value.any(func(x): return x is Dictionary):
				inner = true
				for right in _rights_of(value.filter(func(x): return x is Dictionary)):
					out[right] = true
		if not inner:
			out["triggers"] = true
	return out.keys()


## Only undo uses these. A window that sends one could write over what somebody else has made.
const INSIDE := {"place": ["name", "was", "people"], "arrive": ["gone", "names", "were"], "put": ["back"], "board": ["again"], "person": ["person"], "split": ["name"], "unqueue": ["back"], "own": ["order"]}
## And these only the player at the battle itself does: one writes a file there, the other holds up everybody.
const ONLY_THERE := ["keep", "time"]
const NEW := "new_"               # how a window calls what it brings along. The battle gives it a name of its own
const MADE := {"trigger": ["events", "event"], "place_mark": ["places", "place"], "goal": ["goals", "goal"]}


## Why an action that `wrong` lets through can't come from another window. "" if it can.
static func not_from_outside(action: Dictionary, scenario: Dictionary) -> String:
	if action.a == "many":
		for x in action.actions:
			var why := not_from_outside(x, scenario)
			if why != "":
				return why
		return ""
	if action.a in ONLY_THERE:
		return "Only the host can do that."
	for key in INSIDE.get(action.a, []):
		if action.has(key):
			return "\"%s\" in \"%s\" isn't for others to say." % [key, action.a]
	if MADE.has(action.a) and action.has("name") and not scenario.get(MADE[action.a][0], {}).has(action.name):
		return "This isn't there any more."
	for part in action.get("with", {}):
		for n in action["with"][part]:
			if not n.begins_with(NEW):
				return "What comes along has to be called \"%s...\"." % NEW
	return ""


static func is_list(v) -> bool:
	return _fits(v, "units")


static func is_point(v) -> bool:
	return v is Array and v.size() == 2 and v.all(func(x): return _is_number(x) and absf(x) <= 100000.0)


static func _is_number(v) -> bool:
	return (v is int or v is float) and is_finite(v)


static func _fits(v, kind: String) -> bool:
	match kind:
		"name":
			return v is String and v != "" and v.length() <= 80
		"text":
			return v is String and v.length() <= 600
		"number":
			return _is_number(v) and absf(v) <= 100000.0         # larger ones break the drawing
		"bool":
			return v is bool
		"point":
			return is_point(v)
		"owner":
			return v in OWNERS
		"who":
			return v is Array and not v.is_empty() and v.size() <= MOST_WHO and v.all(func(x): return _fits(x, "name"))
		"units":
			return v is Array and v.size() <= 40 and v.all(func(x): return _fits(x, "name"))
		"data":
			return v is Dictionary or v is Array
		"entries":
			return v is Dictionary and v.keys().all(func(part): return part in ENTRIES and v[part] is Dictionary and v[part].values().all(func(x): return x == null or x is Dictionary))
		"data_or_null":
			return v == null or v is Dictionary
		"steps":
			return v is Array and not v.is_empty() and v.all(func(x): return x is Dictionary)
		"actions":
			return v is Array and not v.is_empty() and v.size() <= MOST_IN_MANY and v.all(func(x): return wrong(x, true) == "")
	return false


# Only what survives JSON, and not too deep. Anything else is too much.
static func _size(v, deep: int) -> int:
	if deep > MOST_DEEP:
		return MOST_SIZE + 1
	if v is Dictionary or v is Array:
		var sum := 1
		for x in (v.values() if v is Dictionary else v):
			sum += _size(x, deep + 1)
			if sum > MOST_SIZE:
				return sum
		if v is Dictionary and not v.keys().all(func(k): return k is String):
			return MOST_SIZE + 1
		return sum
	return 1 if v == null or v is bool or v is String or _is_number(v) else MOST_SIZE + 1
