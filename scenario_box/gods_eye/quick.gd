extends RefCounted
## Triggers made in a few clicks. A draft is what the host puts together: when, then, and how often. It is nearly an event of
## a scenario, with blanks that are null, a few words of our own (`WORDS`), and "$them" for the units it was begun with.
## `actions` makes real actions of it, one trigger for each of them, and `draft_of` makes a draft of a trigger that is there.
## It knows no window and no battle.

const THEM := "$them"
const NEAR := "near:"           # with a group behind it: wherever that group is then
const TEXTS := ["card", "say", "from", "goal", "called", "text", "mark", "name"]      # what somebody writes is never a place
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
	"lie_in_wait": {"order": "who", "do": "hold", "place": null, "quiet": true},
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


## What a step can only take from what happened: null again if something else has to happen now.
static func fit(draft: Dictionary, sides: Array) -> void:
	var gone := []
	if not draft.when.has("notices"):
		gone.append("$seen_at")
	if not draft.when.has("enters"):
		gone.append("$there")
	if not knows_where(draft.when, sides):
		gone.append("$where_they_are")
	for step in draft.do:
		for key in step:
			if step[key] is String and step[key] in gone:
				step[key] = null


## Whether it is about units, so that something can happen where they are.
static func knows_where(when: Dictionary, sides: Array) -> bool:
	return ["half", "gone", "shot_at"].any(func(w: String) -> bool: return when.has(w) and not when[w] in sides)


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
## `led`: the sides that people lead. Their reinforcements listen to them as well. `now`: the time of the battle.
static func action(draft: Dictionary, groups: Dictionary, name := "", led := [], now := 0.0) -> Dictionary:
	var who: Array = draft.get("who", []).slice(0, MOST)
	if who.size() < 2 or not _has(draft, THEM):
		return _one(_put(draft, THEM, who[0] if not who.is_empty() else null), groups, name, led, now)
	return {"a": "many", "actions": who.map(func(n): return _one(_put(draft, THEM, n), groups, "", led, now)), "text": "%d triggers added" % who.size()}


static func _one(draft: Dictionary, groups: Dictionary, name: String, led: Array, now: float) -> Dictionary:
	var with := {}
	var do := []
	var when: Dictionary = _without_empty(draft.when)
	if when.has("in") and draft.get("again") != null and _seconds(when["in"]) > _seconds(draft.again):
		# As a pause it would come between all of them, although the host wants them closer together.
		var at := ceili(now + _seconds(when["in"]))
		when = {"after": "%d:%02d" % [at / 60, at % 60]}
	elif when.has("in"):                     # `after` counts from the start of the battle, so the time is a pause in the steps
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
		step = _near(step, with)
		_add(do, step, with, groups, again, led, draft.get("lead", true))
	if when.get("called") is String:
		when.called = _plain(when.called)
	var event := {"when": _near(when, with), "do": do}
	if again:
		event["repeat"] = {"rest": draft.again}
		if draft.get("most") != null:
			event.repeat["most"] = draft.most
	var out := {"a": "trigger", "event": event}
	if not with.is_empty():
		out["with"] = with
	if name != "":
		out["name"] = name
	return out


# A place that moves with a group is one of the scenario. Two of the same group share it.
static func _near(entry: Dictionary, with: Dictionary) -> Dictionary:
	for key in entry:
		if entry[key] is String and entry[key].begins_with(NEAR) and not key in TEXTS:
			var n: String = "new_near_" + entry[key].trim_prefix(NEAR)
			with.get_or_add("places", {})[n] = {"around": entry[key].trim_prefix(NEAR), "radius": 40}
			entry[key] = n
	return entry


static func _add(do: Array, step: Dictionary, with: Dictionary, groups: Dictionary, again: bool, led: Array, lead: bool) -> void:
	if step.has("bring"):
		var n := "new_group_%d" % with.get("groups", {}).size()
		var units: Array = step.bring if step.bring is Array else [step.bring]
		with.get_or_add("groups", {})[n] = {"side": step.side, "units": units, "at": step.at.slice(0, 2) if step.at is Array else step.at, "waits": true}
		if step.side in led:
			with.groups[n]["players"] = lead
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
		with.get_or_add("goals", {})[n] = {"side": step.side, "do": "story", "text": _plain(step.goal), "waits": true, "optional": true}
		do.append({"start": n})
	else:
		if step.has("card"):
			step.card = _plain(step.card)
		# A group that a player or the AI leads takes no orders from a trigger before it is handed over.
		var n = step.get("order", step.get("who") if step.has("use") else null)
		if n is String and groups.get(n, {}).get("owner", "story") != "story" and not do.any(func(x): return x.get("owner") == n):
			# On loan: players may still overrule what a trigger tells their men, unless the host has said they can't lead them by then.
			do.append({"owner": n, "to": "story"}.merged({"lend": true} if lead and groups[n].owner == "player" else {}))
		# Only a group that players may lead can be theirs.
		if str(step.get("to")) == "player" and step.get("owner") is String and groups.get(step.owner, {}).get("side") in led:
			do.append({"may_lead": step.owner, "on": true})
		do.append(step)


# --- A draft of a trigger -------------------------------------------------------------------------

## So that it can be changed. `now` is the time of the battle. With `scenario`, what was made for it (units that come, a message, a goal) can be, too.
static func draft_of(event: Dictionary, scenario := {}, now := -1.0) -> Dictionary:
	var draft := {"when": event.get("when", {}).duplicate(true), "do": event.get("do", []).duplicate(true), "again": event.get("repeat", {}).get("rest") if event.get("repeat") is Dictionary else null, "who": [], "lead": true}
	if event.get("repeat") is Dictionary and event.repeat.has("most"):
		draft["most"] = event.repeat.most
	if draft.when == {"after": "0:00"} and not draft.do.is_empty() and draft.do[0].keys() == ["wait"]:
		draft.when = {"in": draft.do.pop_front().wait}
	# `_one` made a time of the battle out of "from now". A copy of it, or a change, counts from now again.
	if now >= 0.0 and draft.again is String and draft.when.keys() == ["after"] and draft.when.after is String:
		var left := ceili(_seconds(draft.when.after) - now)
		draft.when = {"in": "%d:%02d" % [left / 60, left % 60] if left > 0 else draft.again}
	# Without the steps that `_add` puts before an order. It does so again.
	for i in range(draft.do.size() - 2, -1, -1):
		var one: Dictionary = draft.do[i]
		if one.get("may_lead") is String and str(one.get("on")) == "true" and str(draft.do[i + 1].get("to")) == "player" and str(draft.do[i + 1].get("owner")) == one.may_lead:
			draft.do.remove_at(i)
			continue
		var whose = one.get("owner") if str(one.get("to")) == "story" else null
		if whose is String and draft.do.slice(i + 1).any(func(x: Dictionary) -> bool: return x.get("order", x.get("who")) == whose):
			draft.lead = one.get("lend", false)
			draft.do.remove_at(i)
	for i in range(draft.do.size() - 1, -1, -1):
		var ours := _in_our_words(draft.do, i, scenario)
		if ours.is_empty():
			continue
		if ours.has("bring") and scenario.groups[draft.do[i].send].has("players"):
			draft.lead = scenario.groups[draft.do[i].send].players
		if ours.has("bring") and ours["do"] != "stop":
			draft.do.remove_at(i + 1)
		draft.do[i] = ours
	# A place that was made for it is a point again, so that a copy doesn't lose it with the first one.
	var places = scenario.get("places")
	var center = draft.when.get("half", draft.when.get("gone", draft.when.get("shot_at")))
	for entry in [draft.when] + draft.do if places is Dictionary else []:
		for key in entry:
			if not entry[key] is String or not entry[key].begins_with("eye_") or not places.get(entry[key]) is Dictionary:
				continue
			var p: Dictionary = places[entry[key]]
			if p.get("at") is Array and p.at.size() == 2 and not p.has("name"):
				entry[key] = p.at + [p.get("radius", 30)]
			elif p.get("around") is String and not p.has("name"):
				entry[key] = "$where_they_are" if center is String and p.around == center and not is_same(entry, draft.when) else NEAR + p.around
	return draft


# What `_add` made this step of, or {}.
static func _in_our_words(do: Array, i: int, scenario: Dictionary) -> Dictionary:
	var step: Dictionary = do[i]
	var n = step.get("send", step.get("talk", step.get("start")))
	if not n is String or not n.begins_with("eye_") or step.keys().any(func(k: String) -> bool: return not k in ["send", "anew", "talk", "start"]):
		return {}
	var one = scenario.get("groups" if step.has("send") else "talks" if step.has("talk") else "goals", {}).get(n)
	if not one is Dictionary:
		return {}
	if step.has("send"):
		var order: Dictionary = do[i + 1] if i + 1 < do.size() else {}
		if order.get("order") != n:
			order = {"do": "stop"}
		if one.keys().any(func(k: String) -> bool: return not k in ["side", "units", "at", "waits", "players"]) or order.keys().any(func(k: String) -> bool: return not k in ["order", "do", "place"]):
			return {}
		var out := {"bring": one.units if one.units.size() != 1 else one.units[0], "side": one.side, "at": one.at, "do": order["do"]}
		if order.has("place"):
			out["place"] = order.place
		return out
	if step.has("talk"):
		if one.get("kind") != "story" or one.get("lines", []).size() != 1 or one.lines[0].get("by") != "radio" or not one.lines[0].get("say") is String:
			return {}
		var from: String = scenario.get("people", {}).get(one.lines[0].get("who"), {}).get("name", "Command")
		var said := {"say": one.lines[0].say, "from": null if from == "Command" else from}
		if one.get("heard_by", "everyone") != "everyone":
			said["to"] = one.heard_by
		return said
	return {"goal": one.text, "side": one.side} if one.get("do") == "story" and one.has("text") and one.has("side") else {}


## Whether it tells something to units that a player leads, so that somebody has to say whose word goes first.
static func leads_players(draft: Dictionary, groups: Dictionary, led: Array) -> bool:
	return draft.do.any(func(step: Dictionary) -> bool:
		if step.has("bring"):
			return step.side in led
		var n = step.get("order", step.get("who") if step.has("use") else null)
		return (draft.get("who", []) if n is String and n == THEM else [n]).any(func(g) -> bool: return g is String and groups.get(g, {}).get("owner") == "player" and groups[g].get("players", true) != false))


## Whether this entry names a group, wherever that is in it.
static func names(entry, group: String) -> bool:
	return _has(entry, group)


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


static func _seconds(time: String) -> int:
	return int(time.get_slice(":", 0)) * 60 + int(time.get_slice(":", 1))


# A text that begins with @ would be the name of another text.
static func _plain(text) -> String:
	text = str(text).strip_edges()
	return " " + text if text.begins_with("@") else text
