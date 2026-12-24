extends RefCounted
## Triggers made in a few clicks. A draft is what the host puts together: when, then, and how often. It is nearly an event of
## a scenario, with blanks that are null, a few words of our own (`WORDS`), and "$them" for the units it was begun with.
## `actions` makes real actions of it, one trigger for each of them, and `draft_of` makes a draft of a trigger that is there.
## It knows no window and no battle.

const THEM := "$them"
const MOST := 40                 # units that get the same trigger at once
## What the word list of scenarios doesn't have, because there it takes several entries. Only drafts have these.
const WORDS := {
	"conditions": {
		"in": {"takes": "time", "sentence": "{in} from now", "menu": "After some time", "under": "Time"},
	},
	"steps": {
		"bring": {"takes": "units", "with": {"side": "side", "at": "place", "do": "order", "place": "place"}, "sentence": "{bring} of {side} come in at {at} and {do} {place}", "menu": "Reinforcements", "under": "Groups"},
		"say": {"takes": "text", "may": {"from": "text", "to": "hearer"}, "sentence": "{from|Command} says {say} on the radio[, only to {to}]", "menu": "Radio message", "under": "On the map"},
		"goal": {"takes": "text", "with": {"side": "side"}, "sentence": "give {side} a new goal: {goal}", "menu": "New goal", "under": "Goals"},
	},
}
## How the ready-made steps read in a trigger.
const READY_STEPS := {
	"fall_back": "{who} fall back to {to} under smoke",
	"raise_alarm": "{who} warn {other} of {enemy} after {after}",
	"counter_attack": "{first} or {second} attack {at}, whoever is nearer",
	"guard_person": "{who} stay at {near}",
}
## What is offered, most used first. "who" becomes the units it is about, "others" the side against them, "own" their side.
const WHENS := {
	"sees": {"notices": "who", "what": null},
	"enters": {"enters": null, "who": "others"},
	"shot_at": {"shot_at": "who"},
	"half": {"half": "who"},
	"gone": {"gone": "who"},
	"arrived": {"arrived": "who"},
	"dead": {"dead": null},
	"later": {"in": "1:00"},
	"low_ammo": {"low_ammo": "who"},
	"called": {"called": null},
	"done": {"done": null},
}
const THENS := {
	"attack": {"order": "who", "do": "attack", "place": null},
	"move": {"order": "who", "do": "move", "place": null},
	"hold": {"order": "who", "do": "hold", "place": null},
	"fall_back": {"use": "fall_back", "who": "who", "to": null},
	"search": {"order": "who", "do": "search", "place": null},
	"stop": {"order": "who", "do": "stop"},
	"ai": {"owner": "who", "to": "ai"},
	"bring": {"bring": "rifles", "side": "own", "at": null, "do": "attack", "place": null},
	"fire": {"fire": null, "size": "medium"},
	"smoke": {"smoke": null},
	"card": {"card": null},
	"say": {"say": null, "from": null},
	"goal": {"goal": null, "side": "players"},
	"finish": {"finish": null},
	"resupply": {"resupply": "who"},
	"wait": {"wait": "0:10"},
	"end": {"end": "won"},
}
## Whole triggers: the one press that most hosts want. `needs` "who": only for units.
const READY := {
	"ambush": {"needs": "who", "when": "sees", "do": [["attack", {"place": "$seen_at"}]], "again": "0:30"},
	"fall_back": {"needs": "who", "when": "half", "do": [["fall_back", {}]]},
	"help": {"needs": "who", "when": "shot_at", "do": [["bring", {"do": "attack", "place": "$where_they_are"}]]},
	"reserve": {"needs": "who", "when": "gone", "do": [["bring", {"do": "hold", "place": "$where_they_are"}]]},
	"trap": {"needs": "", "when": "enters", "do": [["fire", {"fire": "$there"}]]},
	"alarm": {"needs": "", "when": "enters", "do": [["bring", {"do": "attack", "place": "$there"}]]},
	"wave": {"needs": "", "when": "later", "do": [["bring", {}]]},
	"call": {"needs": "", "when": "called", "do": [["fire", {}]], "again": "3:00"},
	"message": {"needs": "", "when": "later", "do": [["say", {}]]},
}
## May stay empty, all other blanks have to be filled.
const MAY_BE_EMPTY := ["what", "from"]


## The word list with ours in it, for tell.gd.
static func with_our_words(words: Dictionary) -> Dictionary:
	var out := with_sentences(words)
	for part in WORDS:
		out[part] = words.get(part, {}).merged(WORDS[part])
	return out


## Only the sentences, for triggers that are there already.
static func with_sentences(words: Dictionary) -> Dictionary:
	var out := words.duplicate()
	out["ready"] = words.get("ready", {}).duplicate(true)
	for n in READY_STEPS:
		if out.ready.get("own_steps", {}).has(n):
			out.ready.own_steps[n]["sentence"] = READY_STEPS[n]
	return out


# --- Beginning one -------------------------------------------------------------------------------

## `about`: {"who": [groups], "at": point or null, "own": side of the units, "others": the side against it, "players": side of the players}
static func when_of(id: String, about: Dictionary) -> Dictionary:
	return _filled(WHENS[id], about)


static func then_of(id: String, about: Dictionary, more := {}) -> Dictionary:
	return _filled(THENS[id].merged(more, true), about)


static func ready_one(id: String, about: Dictionary) -> Dictionary:
	var one: Dictionary = READY[id]
	var draft := {"when": when_of(one.when, about), "do": one.do.map(func(x): return then_of(x[0], about, x[1])), "again": one.get("again"), "who": about.get("who", [])}
	if about.get("at") is Array and draft.when.has("enters"):
		draft.when.enters = about.at
	return draft


static func empty(about: Dictionary) -> Dictionary:
	return {"when": {}, "do": [], "again": null, "who": about.get("who", [])}


static func _filled(entry: Dictionary, about: Dictionary) -> Dictionary:
	var out := {}
	var who: Array = about.get("who", [])
	for key in entry:
		var v = entry[key]
		match v:
			"who":
				v = null if who.is_empty() else who[0] if who.size() == 1 else THEM
			"others", "own":
				v = about.get(v)
			"players":
				v = about.get("players") if about.get("players", "") != "" else about.get("own")
		out[key] = v
	return out


## The spots of blanks that still have to be filled: ["when.enters", "do.0.place"].
static func missing(draft: Dictionary) -> Array:
	var out := []
	if draft.when.is_empty():
		out.append("when")
	_find_empty(draft.when, "when", out)
	for i in draft.do.size():
		_find_empty(draft.do[i], "do.%d" % i, out)
	if draft.do.is_empty():
		out.append("do")
	return out


static func _find_empty(entry: Dictionary, spot: String, out: Array) -> void:
	for key in entry:
		if entry[key] == null and not key in MAY_BE_EMPTY or entry[key] is String and entry[key].strip_edges() == "":
			out.append("%s.%s" % [spot, key])


# --- Real triggers of a draft ----------------------------------------------------------------------

## The action that makes it. `groups` is the picture's: who leads them now. `name` is for changing one that is there.
## `led`: the sides that people lead. Their reinforcements listen to them as well.
static func action(draft: Dictionary, groups: Dictionary, name := "", led := []) -> Dictionary:
	var who: Array = draft.get("who", []).slice(0, MOST)
	if who.size() < 2 or not _has(draft, THEM):
		return _one(_put(draft, THEM, who[0] if not who.is_empty() else null), groups, name, led)
	return {"a": "many", "actions": who.map(func(n): return _one(_put(draft, THEM, n), groups, "", led)), "text": "%d triggers added" % who.size()}


static func _one(draft: Dictionary, groups: Dictionary, name: String, led: Array) -> Dictionary:
	var with := {}
	var do := []
	var when: Dictionary = _without_empty(draft.when)
	if when.has("in"):                       # `after` counts from the start of the battle, so the time is a pause in the steps
		do.append({"wait": when["in"]})
		when = {"after": "0:00"}
	# What a place that goes along with others needs.
	var there = draft.when.get("enters")
	var center = draft.when.get("half", draft.when.get("gone", draft.when.get("shot_at")))
	var again: bool = draft.get("again") != null
	for step in draft.do:
		step = _without_empty(step)
		if _has(step, "$there"):
			step = _put(step, "$there", there)
		if _has(step, "$where_they_are"):
			with.get_or_add("places", {})["new_near"] = {"around": center, "radius": 40}
			step = _put(step, "$where_they_are", "new_near")
		_add(do, step, with, groups, again, led)
	var event := {"when": when, "do": do}
	if again:
		event["repeat"] = {"rest": draft.again}
	var out := {"a": "trigger", "event": event}
	if not with.is_empty():
		out["with"] = with
	if name != "":
		out["name"] = name
	return out


static func _add(do: Array, step: Dictionary, with: Dictionary, groups: Dictionary, again: bool, led: Array) -> void:
	if step.has("bring"):
		var n := "new_group_%d" % with.get("groups", {}).size()
		var units: Array = step.bring if step.bring is Array else [step.bring]
		with.get_or_add("groups", {})[n] = {"side": step.side, "units": units, "at": step.at.slice(0, 2) if step.at is Array else step.at, "waits": true}
		if step.side in led:
			with.groups[n]["players"] = true
		do.append({"send": n, "anew": true} if again else {"send": n})
		if step["do"] != "stop":
			do.append({"order": n, "do": step["do"], "place": step.place})
	elif step.has("say"):
		var k := str(with.get("talks", {}).size())
		with.get_or_add("people", {})["new_person_" + k] = {"name": step.get("from", "Command")}
		with.get_or_add("talks", {})["new_talk_" + k] = {"kind": "story", "heard_by": step.get("to", "everyone"), "lines": [{"who": "new_person_" + k, "say": _plain(step.say), "by": "radio"}]}
		do.append({"talk": "new_talk_" + k})
	elif step.has("goal"):
		var n := "new_goal_%d" % with.get("goals", {}).size()
		with.get_or_add("goals", {})[n] = {"side": step.side, "do": "story", "text": _plain(step.goal), "waits": true}
		do.append({"start": n})
	else:
		if step.has("card"):
			step.card = _plain(step.card)
		# A group that a player or the AI leads takes no orders from a trigger before it is handed over.
		var n = step.get("order", step.get("who") if step.has("use") else null)
		if n is String and groups.get(n, {}).get("owner", "story") != "story" and not do.any(func(x): return x.get("owner") == n):
			do.append({"owner": n, "to": "story"})
			# Players may still overrule what a trigger tells their men, unless the host has said they can't lead them.
			if groups[n].owner == "player" and groups[n].get("players", true) != false:
				do.append({"may_lead": n, "on": true})
		do.append(step)


# --- A draft of a trigger -------------------------------------------------------------------------

## So that it can be changed. What our words stand for stays as it is: a talk stays a talk.
static func draft_of(event: Dictionary) -> Dictionary:
	var draft := {"when": event.get("when", {}).duplicate(true), "do": event.get("do", []).duplicate(true), "again": event.get("repeat", {}).get("rest") if event.get("repeat") is Dictionary else null, "who": []}
	if draft.when == {"after": "0:00"} and not draft.do.is_empty() and draft.do[0].keys() == ["wait"]:
		draft.when = {"in": draft.do.pop_front().wait}
	# Without the steps that `_add` puts before an order. It does so again.
	for i in range(draft.do.size() - 2, -1, -1):
		var one: Dictionary = draft.do[i]
		var whose = one.get("owner") if one.get("to") == "story" else one.get("may_lead") if one.get("on") == true else null
		if whose is String and draft.do[i + 1].get("order", draft.do[i + 1].get("who")) == whose:
			draft.do.remove_at(i)
	return draft


# --- Small things -----------------------------------------------------------------------------------

static func _has(x, what: String) -> bool:
	if x is Dictionary:
		x = x.values()
	if x is Array:
		return x.any(func(v): return _has(v, what))
	return x is String and x == what


static func _put(x, what: String, value):
	if x is Dictionary:
		var out := {}
		for key in x:
			out[key] = _put(x[key], what, value)
		return out
	if x is Array:
		return x.map(func(v): return _put(v, what, value))
	return value if x is String and x == what else x


static func _without_empty(x: Dictionary) -> Dictionary:
	var out := {}
	for key in x:
		if x[key] != null and not (x[key] is String and x[key] == ""):
			out[key] = x[key]
	return out


# A text that begins with @ would be the name of another text.
static func _plain(text) -> String:
	text = str(text).strip_edges()
	return " " + text if text.begins_with("@") else text
