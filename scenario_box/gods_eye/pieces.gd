extends RefCounted
## The picture of a battle (`picture` in mode.gd) for a window that doesn't hold the battle: `cut` makes entries for the board
## "eye" of it, {key: {field: value}}, and `one` and `join` put a picture together again there. It knows no battle and no line.
## What a window finds out by itself isn't sent: where groups are, how many a side has, and which side is its own.
## What comes in was made by another computer, so `one` lets through only what has the right shape.

const FORM := 1                      # goes up when an older Box couldn't read it any more
const FAR := 20000.0                 # metres
const MOST_IDS := 700
## The parts of a picture with a name for each entry. On the board "groups.alpha".
const NAMED := {"groups": 1000, "events": 1000, "places": 600, "goals": 300, "sides": 12, "seats": 64, "people": 300, "waiting": 300}
## Every field with its kind. Whatever isn't here doesn't cross.
const FIELDS := {
	"groups": {"side": "name", "title": "text", "units": "names", "men": "count", "men_at_start": "count", "vehicles": "count", "vehicles_at_start": "count", "hurt": "count",
		"skill": "name", "safe": "yes", "people": "people", "seat": "name", "owner": "name", "players": "yes", "order": "order", "queue": "queue", "ai_by": "name", "aim": "spot", "why": "text",
		"sprung": "yes", "by_host": "yes", "needed": "yes", "ids": "ids"},
	"events": {"name": "text", "when": "text", "then": "text", "on": "yes", "runs": "count", "most": "count", "running": "yes", "by_host": "yes", "state": "name", "why": "text", "until": "number", "event": "event", "with": "with"},
	"places": {"at": "spot", "path": "spots", "radius": "number", "name": "text", "says": "text"},
	"goals": {"text": "text", "state": "name", "side": "name", "by_host": "yes", "ends": "ends"},
	"sides": {"ai": "yes", "aim": "name", "led_by": "name"},
	"seats": {"title": "text", "side": "name", "here": "yes"},
	"people": {"name": "text", "here": "yes"},
	"waiting": {"name": "text"},
	"all": {"form": "count", "skirmish": "yes", "paused": "yes", "men": "counts", "vehicles": "counts", "here": "count", "late": "texts", "heavy": "yes", "off": "texts_by_name", "no_types": "text", "calls": "calls"},
	"now": {"time": "number"},
	"log": {"lines": "lines"},
}
const ORDER := {"do": "name", "place": "place", "at": "spot", "to": "spot", "near": "name", "along": "name", "vehicle": "name", "radius": "number", "against": "spot", "seconds": "number", "rounds": "count",
	"for": "text", "cover": "yes", "together": "yes", "quiet": "yes", "facing": "number"}
## What a screen may count on in an entry, whatever came.
const ALWAYS := {
	"groups": {"side": "", "title": "", "units": [], "men": 0, "men_at_start": 0, "vehicles": 0, "vehicles_at_start": 0, "hurt": 0, "at": null, "owner": "story", "players": false, "order": {}, "queue": [], "people": {}, "seat": "",
		"ai_by": "", "why": "", "aim": [], "sprung": false, "by_host": false, "skill": "", "safe": false},
	"events": {"name": "", "when": "", "then": "", "on": true, "runs": 0, "running": false, "by_host": false, "state": "waiting", "why": "", "left": 0.0},
	"places": {},
	"goals": {"text": "", "state": "open", "side": "", "by_host": false},
	"sides": {"men": 0, "vehicles": 0, "ai": false, "aim": "", "led_by": "ai"},
	"seats": {"title": "", "side": "", "here": false},
	"people": {"name": "", "here": false},
	"waiting": {"name": ""},
}
const CALL := {"who": "count", "name": "text", "role": "text", "at": "yes", "when": "number"}
## What a trigger from above may name in the scenario, and what its sentence needs of it (quick.gd, `draft_of`).
const NAMES_IN := ["groups", "talks", "goals", "places"]
const MOST_IN_ONE := 600                  # values in one trigger
## Left out when it says nothing, so that five hundred groups stay small.
const NOTHING := ["", 0, 0.0, false, [], {}, null]


## `allowance` of a picture (screens/gods_eye/allowance.gd): the limits, with their names in the player's words, and what is left
## now. {} without limits, and then the picture needs none. `now`: {"resources": {name: number}, "can": {entry: {"left", "ready_at"}}}, also from another
## computer. `words`: (text) -> text, of the reader of this scenario.
static func allowance(limits: Dictionary, now: Dictionary, words: Callable) -> Dictionary:
	if limits.is_empty():
		return {}
	var named := limits.duplicate(true)
	for part in ["resources", "can"]:
		for one in named.get(part, {}).values():
			if one.has("name"):
				one["name"] = words.call(one.name)
	var out := {"limits": named, "resources": {}, "can": {}}
	var has = now.get("resources")
	for n in named.get("resources", {}):
		out.resources[n] = _finite(has.get(n)) if has is Dictionary else 0.0
	var can = now.get("can")
	for n in named.get("can", {}):
		var one = can.get(n) if can is Dictionary else null
		out.can[n] = {"left": int(clampf(_finite(one.get("left"), -1.0), -1.0, 100000.0)), "ready_at": _finite(one.get("ready_at"))} if one is Dictionary else {}
	return out


static func _finite(value, otherwise := 0.0) -> float:
	return float(value) if (value is int or value is float) and is_finite(value) else otherwise


## `more`: "ids": {group: the match numbers of its men and vehicles}, "needed": [groups that the mission names],
## "number_of": ("#412") -> the match number of that man or 0, and what `of_story` gives.
static func cut(picture: Dictionary, more := {}) -> Dictionary:
	var out := {}
	var time := float(picture.get("time", 0.0))
	for part in NAMED:
		var all: Dictionary = more.get(part, {}) if part in ["people", "waiting"] else picture.get(part, {})
		for n in all:
			var from: Dictionary = all[n]
			var to := {}
			for field in FIELDS[part]:
				if from.has(field) and not from[field] in NOTHING:
					to[field] = from[field]
			match part:
				"groups":
					to["ids"] = more.get("ids", {}).get(n, [])
					if n in more.get("needed", []):
						to["needed"] = true
					if to.has("people"):
						to["people"] = _with_match_numbers(to.people, more.get("number_of", Callable()))
				"events":
					# When it ends, not how long it takes: that stays the same while the time goes on.
					if float(from.get("left", 0.0)) > 0.0:
						to["until"] = snappedf(time + float(from.left), 0.5)
					if from.get("on", true) == false:
						to["on"] = false
					if more.get("with", {}).has(n):
						to["with"] = more["with"][n]
				"places":
					# "" says that nothing waits for this place any more. That isn't nothing.
					if from.has("says"):
						to["says"] = from.says
				"sides":
					to["led_by"] = from.get("led_by", "ai")
			out["%s.%s" % [part, n]] = to
	var others: Dictionary = picture.get("others", {})
	var limits: Dictionary = picture.get("limits", {})
	out["all"] = {"form": FORM, "skirmish": picture.get("skirmish", false), "paused": picture.get("paused", false), "men": limits.get("men", []), "vehicles": limits.get("vehicles", []),
		"here": others.get("here", 0), "late": others.get("late", []), "heavy": others.get("heavy", false), "off": picture.get("off", {}), "no_types": _why_no_types(picture.get("kinds", [])),
		"calls": others.get("calls", []).map(func(c: Dictionary) -> Dictionary: return {"who": c.who, "name": c.get("name", ""), "role": c.get("role", ""), "at": c.has("at"), "when": roundf(time - float(c.get("ago", 0.0)))})}
	out["now"] = {"time": floorf(time)}
	out["log"] = {"lines": picture.get("log", []).map(func(l: Dictionary) -> Dictionary: return {"t": floorf(l.get("t", 0.0)), "text": l.get("text", "")})}
	return out.duplicate(true)


## What the triggers of another window need to know of gods_eye/live_story.gd, for `more` of `cut`: who is in the story, who can
## still be sent in, and for each trigger from above the entries of the scenario that were made for it.
static func of_story(story) -> Dictionary:
	if story == null:
		return {}
	var out := {"people": story.people(), "waiting": {}, "with": {}}
	var waiting: Dictionary = story.waiting_groups()
	for n in waiting:
		out.waiting[n] = {"name": waiting[n]}
	var all: Dictionary = story.state()
	var events: Dictionary = story.events_of_the_scenario()
	for n in events:
		if not n.begins_with("eye_"):
			continue
		var named := {}
		_made_from_above(events[n], named)
		var with := {}
		for part in NAMES_IN:
			var there = all.get(part)
			for one_ in named if there is Dictionary else {}:
				if there.has(one_):
					with.get_or_add(part, {})[one_] = there[one_]
		if not with.is_empty():
			out["with"][n] = with
	return out


static func _made_from_above(x, into: Dictionary) -> void:
	if x is String and x.begins_with("eye_"):
		into[x] = true
	elif x is Array or x is Dictionary:
		for v in x if x is Array else x.values():
			_made_from_above(v, into)


static func _with_match_numbers(people: Dictionary, number_of: Callable) -> Dictionary:
	var out := {}
	for n in people:
		var number: int = number_of.call(n) if number_of.is_valid() else 0
		if number > 0:
			out["#%d" % number] = people[n]
	return out


static func _why_no_types(kinds: Array) -> String:
	for k in kinds:
		if k is Dictionary and k.get("type", false) and str(k.get("off", "")) != "":
			return k.off
	return ""


# --- In the window -----------------------------------------------------------------------------

## One entry of the board, looked through: [part, name, entry], or [] for what isn't one. `shown`: parcel.shown.
static func one(key: String, entry, shown: Callable) -> Array:
	var part := key.get_slice(".", 0)
	if not FIELDS.has(part) or not entry is Dictionary or NAMED.has(part) != ("." in key):
		return []
	var n := key.substr(part.length() + 1)
	if NAMED.has(part) and not _is_name(n):
		return []
	var out: Dictionary = ALWAYS.get(part, {}).duplicate(true)
	out.merge(_fields(entry, FIELDS[part], shown), true)
	return [part, n, out]


## The whole picture from what `one` gave: {part: {name: entry}}, with "all", "now" and "log" under the name "".
## `place_of`: (group) -> [x, z] or null, from the window's own game.
static func join(parts: Dictionary, place_of: Callable) -> Dictionary:
	var out := {}
	for part in NAMED:
		out[part] = {}
		var all: Dictionary = parts.get(part, {})
		for n in all.keys().slice(0, NAMED[part]):
			out[part][n] = all[n].duplicate(true)
	var whole: Dictionary = parts.get("all", {}).get("", {})
	out["time"] = float(parts.get("now", {}).get("", {}).get("time", 0.0))
	for n in out.groups:
		var g: Dictionary = out.groups[n]
		g["at"] = place_of.call(n)
		if out.sides.has(g.side):
			out.sides[g.side].men += g.men
			out.sides[g.side].vehicles += g.vehicles
	for e in out.events.values():
		if e.has("until"):
			e["left"] = maxf(0.0, e.until - out.time)
			e.erase("until")
	out.merge({"skirmish": whole.get("skirmish", false), "paused": whole.get("paused", false), "off": whole.get("off", {}), "log": parts.get("log", {}).get("", {}).get("lines", []), "limits": {},
		"others": {"here": whole.get("here", 0), "late": whole.get("late", []), "heavy": whole.get("heavy", false), "calls": [], "muted": [], "can_mute": false}})
	for c in whole.get("calls", []):
		var call := {"who": c.get("who", 0), "name": c.get("name", ""), "role": c.get("role", ""), "ago": maxf(0.0, out.time - c.get("when", 0.0))}
		if c.get("at", false):
			call["at"] = null                    # there is a place, and the battle says where to whoever goes
		out.others.calls.append(call)
	for what in ["men", "vehicles"]:
		if whole.get(what, []).size() == 3:
			out.limits[what] = whole[what].duplicate()
	return out


static func _fields(from: Dictionary, kinds: Dictionary, shown: Callable) -> Dictionary:
	var out := {}
	for field in kinds:
		if from.has(field):
			var value = like(from[field], kinds[field], shown)
			if value != null:
				out[field] = value
	return out


## The value if it is of this kind, as this kind has it, or null.
static func like(v, kind: String, shown: Callable) -> Variant:
	match kind:
		"yes":
			return v if v is bool else null
		"number":
			return clampf(v, -1e6, 1e6) if _is_number(v) else null
		"count":
			return clampi(int(v), 0, 1000000) if _is_number(v) and absf(v) < 1e9 else null
		"name":
			return v if v is String and (v == "" or _is_name(v)) else null
		"text":
			return shown.call(v, 400) if v is String else null
		"spot":
			return [float(v[0]), float(v[1])] if v is Array and v.size() == 2 and _is_number(v[0]) and _is_number(v[1]) and maxf(absf(v[0]), absf(v[1])) <= FAR else null
		"place":
			return like(v, "name" if v is String else "spot", shown)
		"order":
			return _fields(v, ORDER, shown) if v is Dictionary else null
		"event":
			var e = _plain(v, shown, [MOST_IN_ONE])
			return e if e is Dictionary and e.get("when") is Dictionary and _are(e.get("do"), TYPE_DICTIONARY) else null
		"with":
			return _good_with(_plain(v, shown, [MOST_IN_ONE]))
		"calls":
			return v.filter(func(c) -> bool: return c is Dictionary).slice(0, 16).map(func(c: Dictionary) -> Dictionary: return _fields(c, CALL, shown)) if v is Array else null
		"names", "texts", "spots", "counts", "queue", "ids":
			var each: String = {"names": "name", "texts": "text", "spots": "spot", "queue": "order"}.get(kind, "count")
			var out := []
			for x in v.slice(0, MOST_IDS if kind == "ids" else 200) if v is Array else []:
				var good = like(x, each, shown)
				if good != null:
					out.append(good)
			return out if v is Array else null
		"people":
			var out := {}
			for n in v.keys().slice(0, 64) if v is Dictionary else []:
				if n is String and n.begins_with("#") and v[n] is String:
					out[n.left(12)] = shown.call(v[n], 60)
			return out if v is Dictionary else null
		"texts_by_name":
			var out := {}
			for n in v.keys().slice(0, 20) if v is Dictionary else []:
				if _is_name(n) and v[n] is String:
					out[n] = shown.call(v[n], 200)
			return out if v is Dictionary else null
		"ends":
			var out := {}
			for step in ["finish", "fail"]:
				if v is Dictionary and v.get(step) is String and (v[step] == "" or _is_name(v[step])):
					out[step] = v[step]
			return out if v is Dictionary else null
		"lines":
			var out := []
			for l in v.slice(-60) if v is Array else []:
				if l is Dictionary and _is_number(l.get("t")) and l.get("text") is String:
					out.append({"t": clampf(l.t, 0.0, 1e6), "text": shown.call(l.text, 200)})
			return out if v is Array else null
	return null


static func _is_number(v) -> bool:
	return (v is float or v is int) and is_finite(v)


# Names of things stand in the scenario or were made by the battle. They are never shown as they are.
static func _is_name(n) -> bool:
	if not n is String or n == "" or n.length() > 80:
		return false
	for c in n:
		if c.unicode_at(0) < 32 or c.unicode_at(0) == 127:
			return false
	return true


# Any plain data, with a limit on how much there is in all (`left`) and on how deep it goes.
static func _plain(v, shown: Callable, left: Array, deep := 0) -> Variant:
	left[0] -= 1
	if left[0] < 0 or deep > 10:
		return null
	if v is bool or _is_number(v) and absf(v) <= 1e9:
		return v
	if v is String:
		return shown.call(v, 400)
	if v is Array:
		return v.slice(0, 200).map(func(x): return _plain(x, shown, left, deep + 1))
	if v is Dictionary:
		var out := {}
		for k in v.keys().slice(0, 200):
			if _is_name(k):
				out[k] = _plain(v[k], shown, left, deep + 1)
		return out
	return null


static func _are(v, type: int) -> bool:
	return v is Array and v.all(func(x) -> bool: return typeof(x) == type)


# Only entries of the shape in which quick.gd reads them.
static func _good_with(v) -> Variant:
	if not v is Dictionary:
		return null
	var out := {}
	for part in NAMES_IN:
		var good := {}
		for n in v[part] if v.get(part) is Dictionary else {}:
			var one_ = v[part][n]
			if not n.begins_with("eye_") or not one_ is Dictionary:
				continue
			match part:
				"groups":
					if not one_.get("side") is String or not _are(one_.get("units"), TYPE_STRING) or one_.units.is_empty() or not (one_.get("at") is String or one_.get("at") is Array) or not one_.get("players", true) is bool:
						continue
				"talks":
					if not _are(one_.get("lines"), TYPE_DICTIONARY) or one_.lines.any(func(l: Dictionary) -> bool: return not l.get("who", "") is String):
						continue
				"goals":
					if not one_.get("text", "") is String or not one_.get("side", "") is String:
						continue
			good[n] = one_
		if not good.is_empty():
			out[part] = good
	return out
