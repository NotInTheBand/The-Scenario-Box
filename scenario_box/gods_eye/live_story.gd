extends RefCounted
## Gods Eye View: what the host adds to the story of a running mission, such as triggers, places, goals and messages.
## Everybody who changes the mission goes through here. It is written in a scenario's own words and checked like a
## scenario before anything happens, so a mistake changes nothing and never reaches the story engine.
##
## A place may be a point here: [x, z], or [x, z, radius]. In a trigger it becomes a place with a name.

const MOST_NOW := 200             # things at once that a save may have under way
const NEAR := 120.0               # metres from the edge of a named place, up to which a point is told as near it
const NOW := "eye_now"           # the name under which steps for the moment are checked. Nothing keeps it
const RADIUS := 30               # metres around a point that names none
## The limits of a scenario file count everything there ever was. During a battle only what lives costs time,
## so these are higher, and how many may live at once is asked where units are placed.
const LIMITS := {"groups": 1000, "men": 100000, "places": 2000, "talks": 1000}
const MOST_LETTERS := 300

var load_part: Callable
var battle                       # battle.gd, or what stands in for it: engine, live_source, live_lacks, live_parts, nudge
var new_name := _next_name       # gives a name that nothing has had in this battle: "eye_place_7"
var words := {}                  # words.json

var _engine = null               # the battle that `_raw` belongs to
var _raw := {}                   # the scenario as a file, with everything that was added
var _source                      # the reader of the pack
var _name := ""
var _before = null               # mistakes that the scenario had by itself, worked out when they matter
var _brought := {}               # event -> {part: names} of what came with it and goes with it
var _count := 0
var _tell
var _titling := false                   # working out what a trigger without a name is called
var _tell_ours                          # the same with the words of quick.gd, for what the host made
var _mentions
var _went_off := {}              # trigger of the host -> {known, quiet}: how often it had happened when the host last heard of it
const AGAIN_AFTER := 60.0        # seconds before the host hears once more of one that goes on repeating
var _told := {}                  # event -> its sentence, as long as it is the same


func setup(mode) -> void:
	start(mode.load_part, mode.battle, mode.words_list, mode.new_name)


func start(load_part_: Callable, battle_, words_: Dictionary, new_name_ := Callable()) -> void:
	load_part = load_part_
	battle = battle_
	words = words_
	if new_name_.is_valid():
		new_name = new_name_
	_tell = load_part.call("story/tell.gd").new()
	_tell.setup(load_part.call("gods_eye/quick.gd").with_sentences(words))
	_tell.names = _called
	_tell_ours = load_part.call("story/tell.gd").new()
	_tell_ours.setup(load_part.call("gods_eye/quick.gd").with_our_words(words))
	_tell_ours.names = _called
	var data = load_part.call("format/map_data.gd").new()
	data.setup(words)
	_mentions = load_part.call("edit/mentions.gd").new()
	_mentions.setup(words, data)


## A new battle, or the same one anew.
func begin() -> void:
	_engine = null


func missing() -> Array:
	return []


# --- For the other parts ------------------------------------------------------------------------

## Puts an entry into the running mission. "" or why not, in words for the host.
func add(part: String, n: String, entry: Dictionary) -> String:
	return add_all({part: {n: entry}})


## Takes an entry out. Refused while something else names it. Units leave the field with the step `remove` instead.
func take_out(part: String, n: String) -> String:
	return add_all({part: {n: null}})


## Several at once, or none: {"groups": {"eye_1": {...}}, "events": {"eye_2": null}}.
func add_all(parts: Dictionary) -> String:
	return _change(parts, [])


## Runs steps once, now. `with` has entries that they need, as for `add_all`.
func do(steps: Array, with := {}) -> String:
	return _change(with, steps)


## The scenario as a file, with everything the host has added.
func scenario() -> Dictionary:
	return _raw.duplicate(true) if _is_ready() else {}


## Another one after every change, so that others can tell with `is_same` whether what they worked out still holds.
func state() -> Dictionary:
	return _raw


## Only to read: {name: event}, without a copy of everything.
func events_of_the_scenario() -> Dictionary:
	return _raw.get("events", {}) if _is_ready() else {}


## Those that a step can still send in: {name: what people read for it}.
func waiting_groups() -> Dictionary:
	var out := {}
	if _is_ready():
		for n in _raw.get("groups", {}):
			if _raw.groups[n].get("waits", false) == true and _engine.is_waiting("groups", n):
				out[n] = _called("group", n)
	return out


## Everybody in the story, also those who belong to the whole pack: {name: {"name", "here"}}. `here`: a man on the field.
func people() -> Dictionary:
	var out := {}
	if _is_ready():
		var all = _engine.scenario().get("people", {})
		for n in all:
			var words_: String = _source.words(all[n].get("name", ""))
			out[n] = {"name": words_ if words_ != "" else n.replace("_", " "), "here": all[n].get("soldier", false) == true}
	return out


## What names this entry, in words: ["When they see somebody"].
func used_by(part: String, n: String) -> Array:
	var out := {}
	for id in _users(part, n):
		out[_title(id)] = true
	return out.keys()


func _users(part: String, n: String) -> Array:
	var out := {}
	if _is_ready():
		for m in _mentions.used_by(_raw, "%s.%s" % [part, n]):
			if m.id != m.to:
				out[m.id] = true
	return out.keys()


# --- Actions ------------------------------------------------------------------------------------

func act_run(action: Dictionary) -> Dictionary:
	return _steer(action)


func act_stop(action: Dictionary) -> Dictionary:
	return _steer(action)


func act_listen(action: Dictionary) -> Dictionary:
	return _steer(action)


## `with`: entries that the steps need, such as a talk.
func act_do(action: Dictionary) -> Dictionary:
	if not _is_ready():
		return _no_battle()
	action = _with_names(action)
	return _answer(do(action.steps, action.get("with", {})), [], null, _in_words(action.steps))


## `event` as in a scenario, or null to take it away. `with`: entries it needs, such as a talk. They go when it goes.
func act_trigger(action: Dictionary) -> Dictionary:
	if not _is_ready():
		return _no_battle()
	var n: String = action.get("name", "")
	var had = _raw.get("events", {}).get(n)
	if action.get("event") == null:
		if had == null:
			return {"ok": false, "why": "This trigger isn't there any more."}
		var said := _title("events." + n)
		var with := _goes_along(n)
		var parts := {"events": {n: null}}
		for part in with:
			parts[part] = with[part].duplicate()
			for x in parts[part]:
				parts[part][x] = null
		var undo := {"a": "trigger", "name": n, "event": had}
		if not with.is_empty():
			undo["with"] = with
		return _answer(add_all(parts), [], [undo], "Taken away: %s" % _begun(said))
	action = _with_names(action)
	if n == "":
		n = new_name.call("event")
	var made := _with_places(action.event)
	var parts: Dictionary = action.get("with", {}).duplicate()
	if not made[1].is_empty():
		parts["places"] = parts.get("places", {}).merged(made[1])
	var brought := {}
	for part in parts:
		brought[part] = parts[part].keys()
	parts["events"] = {n: made[0]}
	var why := add_all(parts)
	if why == "":
		var all: Dictionary = _brought.get_or_add(n, {})
		for part in brought:
			for x in brought[part]:
				if not x in all.get_or_add(part, []):
					all[part].append(x)
	var undo := {"a": "trigger", "name": n, "event": had}
	if why == "" and had != null:
		# What only the trigger before the change needed, such as the words of a message that were written anew.
		var left := _goes_along(n, false)
		var away := {}
		for part in left:
			away[part] = {}
			for x in left[part]:
				away[part][x] = null
		if not left.is_empty() and add_all(away) == "":
			undo["with"] = left
	return _answer(why, [n], [undo], "Added: %s" % _begun(_title("events." + n)) if had == null else "Changed: %s" % _begun(_title("events." + n)))


# What came with this trigger and is there for nothing else: its places, words, and groups that haven't come yet.
# With `also_event` false: what not even the trigger needs any more.
func _goes_along(n: String, also_event := true) -> Dictionary:
	var out := {}
	var users := ["events." + n] if also_event else []
	for x in _brought.get(n, {}).get("talks", []):
		if also_event or _users("talks", x).is_empty():
			users.append("talks." + x)
	for part in _brought.get(n, {}):
		for x in _brought[n][part]:
			if part != "values" and _raw.get(part, {}).has(x) and _users(part, x).all(func(u): return u in users) and _engine.is_waiting(part, x):
				out.get_or_add(part, {})[x] = _raw[part][x]
	return out


## Entries in `with` may be called "new_...". They get real names here, wherever they stand in the action.
func _with_names(action: Dictionary) -> Dictionary:
	var names := {}
	for part in action.get("with", {}):
		for n in action["with"][part]:
			if n.begins_with("new_"):
				names[n] = new_name.call({"people": "person"}.get(part, part.trim_suffix("s")))
	return _renamed(action, names) if not names.is_empty() else action


static func _renamed(x, names: Dictionary):
	if x is Dictionary:
		var out := {}
		for key in x:
			out[names.get(key, key)] = _renamed(x[key], names)
		return out
	if x is Array:
		return x.map(func(v): return _renamed(v, names))
	return names.get(x, x) if x is String else x


func act_place_mark(action: Dictionary) -> Dictionary:
	if not _is_ready():
		return _no_battle()
	var n: String = action.get("name", "")
	var had = _raw.get("places", {}).get(n)
	if n == "":
		n = new_name.call("place")
	return _answer(add_all({"places": {n: action.get("place")}}), [n], [{"a": "place_mark", "name": n, "place": had}],
		"Place taken away" if action.get("place") == null else "Place marked" if had == null else "Place changed")


## A goal as in a scenario, or null to take it away. Its state is told by the steps `finish` and `fail`.
func act_goal(action: Dictionary) -> Dictionary:
	if not _is_ready():
		return _no_battle()
	var n: String = action.get("name", "")
	var had = _raw.get("goals", {}).get(n)
	if action.goal == null and had == null:
		return {"ok": false, "why": "This goal isn't there any more."}
	if n == "":
		n = new_name.call("goal")
	var said := _title("goals." + n)
	var entry = null
	var with := {}
	if action.goal != null:
		var made := _with_places(action.goal)
		entry = made[0]
		# The host ends the battle, not a goal that somebody added on the way.
		if had == null and n.begins_with("eye_") and not entry.has("optional"):
			entry["optional"] = true
		if not made[1].is_empty():
			with["places"] = made[1]
	with["goals"] = {n: entry}
	var why := add_all(with)
	return _answer(why, [n], [{"a": "goal", "name": n, "goal": had}],
		"Goal \"%s\" taken away" % said if entry == null else "New goal: %s" % _title("goals." + n) if had == null else "Goal changed: %s" % _title("goals." + n))


func _steer(action: Dictionary) -> Dictionary:
	if not _is_ready():
		return _no_battle()
	var n: String = action.event
	if not events_of_the_scenario().has(n):
		return {"ok": false, "why": "This trigger isn't there any more."}
	var said := _title("events." + n)
	var on := _is_on(n)
	match action.a:
		"run":
			var why: String = _engine.live_run(n)
			battle.nudge()
			went_off(true)
			return _answer(why, [], null, "Set off: %s" % _begun(said))
		"stop":
			var why: String = _engine.live_stop(n)
			battle.nudge()
			return _answer(why, [], [{"a": "listen", "event": n, "on": true}] if on else null, "Stopped: %s" % _begun(said))
	if not action.on and _counts_down(n):
		_engine.live_stop(n)
		battle.nudge()
	return _answer(_engine.live_listen(n, action.on), [], [{"a": "listen", "event": n, "on": not action.on}] if on != action.on else null, "Turned %s: %s" % ["on" if action.on else "off", _begun(said)])


# "Some time from now" is a pause before the first step (quick.gd). Until it's over nothing has happened yet, so whoever turns
# such a trigger off expects that nothing will.
func _counts_down(n: String) -> bool:
	var steps = _raw.get("events", {}).get(n, {}).get("do")
	if not steps is Array or steps.is_empty() or not steps[0] is Dictionary or not steps[0].has("wait"):
		return false
	return _engine.live_events().any(func(e): return e.event == n and e.running and e.has("waits") and e.get("at_step", 0) == 1)          # it points at the next step


func _is_on(n: String) -> bool:
	return _engine.live_events().any(func(e): return e.event == n and e.on)


## "card": a title across the screen. "line": somebody on the radio, by the name `from`.
func act_say(action: Dictionary) -> Dictionary:
	if not _is_ready():
		return _no_battle()
	var text: String = str(action.get("text", "")).strip_edges()
	if text == "":
		return {"ok": false, "why": "There is nothing to say yet."}
	if text.length() > MOST_LETTERS:
		return {"ok": false, "why": "That is too long: %d letters, and %d fit." % [text.length(), MOST_LETTERS]}
	var to: String = action.get("to", "everyone")
	var made := saying(text, to, action.get("how", "line"), str(action.get("from", "")), new_name, _raw)
	if action.has("seconds") and made.steps[0].has("card"):
		made.steps[0]["for"] = "0:%02d" % clampi(roundi(action.seconds), 1, 59)
	return _answer(do(made.steps, made.with), [], null, "Told: %s" % text.left(60))


## The steps that say something, and the entries they need. Also for triggers. A line stays as long as it takes to read.
static func saying(text: String, to: String, how: String, from: String, name_: Callable, raw: Dictionary) -> Dictionary:
	text = _plain(text)
	if how == "card":
		return {"steps": [{"card": text, "to": to}], "with": {}}
	from = _plain(from) if from.strip_edges() != "" else "Command"
	var who := ""
	for n in raw.get("people", {}):
		if n.begins_with("eye_") and raw.people[n].get("name") == from:
			who = n
	var with := {}
	if who == "":
		who = name_.call("person")
		with["people"] = {who: {"name": from}}
	var talk: String = name_.call("talk")
	with["talks"] = {talk: {"kind": "story", "heard_by": to, "lines": [{"who": who, "say": text, "by": "radio"}]}}
	return {"steps": [{"talk": talk}], "with": with}


# A text that begins with @ would be the name of another text.
static func _plain(text: String) -> String:
	text = text.strip_edges()
	return " " + text if text.begins_with("@") else text


func _answer(why: String, made: Array, undo, text: String) -> Dictionary:
	return {"ok": true, "made": made, "undo": undo, "text": text} if why == "" else {"ok": false, "why": why}


static func _no_battle() -> Dictionary:
	return {"ok": false, "why": "No battle is running."}


# --- What the host sees -------------------------------------------------------------------------

## Every trigger: {name: {"name", "when", "then", "on", "runs", "running", "by_host", "state", "why"}}. `state`: "waiting",
## "running", "resting", "done" or "off".
func events() -> Dictionary:
	if not _is_ready():
		return {}
	var out := {}
	for one in _engine.live_events():
		var n: String = one.event
		var entry: Dictionary = _raw.get("events", {}).get(n, {})
		if entry.is_empty():
			continue
		if not _told.has(n) or not is_same(_told[n][0], entry):
			_tell.own_steps = _raw.get("own_steps", {})
			_tell_ours.own_steps = _raw.get("own_steps", {})
			var said := _event_in_words(entry, one.live)
			_told[n] = [entry, said.when, said.then, _title("events." + n)]
		var state := "waiting"
		if one.running:
			state = "running"
		elif not one.on:
			state = "off"
		elif one.used:
			state = "done"
		elif one.why != "" and one.runs > 0:
			state = "resting"
		out[n] = {"name": _told[n][3], "when": _told[n][1], "then": _told[n][2], "on": one.on, "runs": one.runs, "running": one.running, "by_host": one.live, "state": state, "why": one.why, "left": one.get("left", 0.0)}
		if one.has("most"):
			out[n]["most"] = one.most
		if one.live:
			out[n]["event"] = entry          # so that it can be changed
	return out


## The places that the host made on the way: {name: what the map says there}. "" is for those that nothing waits for any more,
## such as where shells fell, so that the map doesn't fill up with them.
func spots() -> Dictionary:
	var out := {}
	var places = _raw.get("places")
	for n in places if places is Dictionary else {}:
		if n.begins_with("eye_") and not places[n].has("name"):
			out[n] = ""
	if out.is_empty():
		return out
	for one in _engine.live_events():
		if not one.live or one.used and not one.running or not one.on:
			continue
		var entry: Dictionary = _raw.get("events", {}).get(one.event, {})
		var steps: Array = entry.get("do", []) if entry.get("do") is Array else []
		var first := ""
		for step in steps:
			var what := _menu_of(step)
			if first == "" and _tell.word_of(step, "steps") != "wait":
				first = what
			for n in _named_in(step):
				if out.get(n) == "":
					out[n] = what
		for n in _named_in(entry.get("when")):
			if out.has(n):
				out[n] = "Trigger: " + first
	return out


# A word or two for a step: "Attack", "Artillery".
func _menu_of(step) -> String:
	var word: String = _tell.word_of(step, "steps")
	var about: Dictionary = _tell.about(step.get("do", ""), "orders") if word == "order" and step.get("do") is String else _tell.own_step(step.get("use")) if word == "use" else _tell.about(word, "steps")
	return str(about.get("menu", word))


## What went off since the last look, without the host's own press: {"text", "who"} for a note, or {}. `who` has the names of
## the units and places it is about. `quietly` only counts, for as long as the host isn't there to read it.
func went_off(quietly := false) -> Dictionary:
	if not _is_ready():
		return {}
	var now: float = battle.time()
	var these := []
	for one in _engine.live_events():
		if not one.live:
			continue
		var steps = _raw.get("events", {}).get(one.event, {}).get("do")
		var count: int = one.runs
		# "In a minute" begins at once with its minute.
		if one.running and one.get("at_step", 0) <= 1 and one.get("waits", "") == "time" and steps is Array and not steps.is_empty() and steps[0] is Dictionary and steps[0].has("wait"):
			count -= 1
		var last: Dictionary = _went_off.get_or_add(one.event, {"known": count, "quiet": -INF})
		if count > last.known and not quietly and now >= last.quiet:
			these.append(one.event)
			last.quiet = now + AGAIN_AFTER
		last.known = maxi(count, 0)
	if these.is_empty():
		return {}
	var event: Dictionary = _raw.events[these[0]]
	return {"text": "Went off: %s" % _begun(_title("events." + these[0])) + (" and %d more" % (these.size() - 1) if these.size() > 1 else ""),
		"who": _named_in([event.get("do"), event.get("when")])}


func _named_in(x) -> Array:
	if x is Dictionary:
		x = x.values()
	if x is Array:
		var out := []
		for one in x:
			out.append_array(_named_in(one))
		return out
	return [x] if x is String else []


## The goals as they stand: {name: {"text", "state", "side", "by_host"}}. Those that nobody has seen yet are "waits".
func goals() -> Dictionary:
	if not _is_ready():
		return {}
	var out := {}
	var states: Dictionary = _engine.goal_states()
	for n in states:
		var entry: Dictionary = _raw.get("goals", {}).get(n, {})
		if not entry.is_empty():
			out[n] = {"text": _title("goals." + n), "state": states[n], "side": entry.get("side", ""), "by_host": n.begins_with("eye_")}
			if states[n] == "open":
				out[n]["ends"] = {"finish": _engine.would_end(n, "done"), "fail": _engine.would_end(n, "failed")}
	return out


## Why a trigger hasn't come true: [{"text", "met", "have", "need"}].
func why_not(n: String) -> Array:
	if not _is_ready() or not _raw.get("events", {}).has(n):
		return []
	return _engine.why_not(n).conditions.map(func(c):
		var one := {"text": _tell.plain(_tell.condition({"not": c.condition} if c["not"] else c.condition, "when")), "met": c.met}
		one.merge({"have": c.get("have"), "need": c.get("need")})
		return one)


# --- Checking -----------------------------------------------------------------------------------

func _is_ready() -> bool:
	var now = battle.engine() if battle != null else null
	if now == null:
		return false
	if not is_same(now, _engine):
		_engine = now
		var from: Array = battle.live_source()
		_source = from[0]
		_name = from[1]
		# In a battle that was saved and loaded, the host's changes are there already.
		_raw = _as_written(_with_changes(_source.scenarios[_name].duplicate(true), _engine.live_changes()))
		_brought = {}
		_before = null
		_told = {}
		_went_off = {}
	if battle.is_adopted():
		_take_in()
	return true


## For a save of the battle: what was made for which trigger. The changes themselves are in the engine's own save.
func save() -> Dictionary:
	return {"brought": _brought.duplicate(true)}


## A file can hold anything. What isn't there, or wasn't made from above, is passed over.
func load_state(saved: Dictionary) -> void:
	if not _is_ready() or not saved.get("brought") is Dictionary:
		return
	for n in saved.brought:
		if not saved.brought[n] is Dictionary or not _raw.get("events", {}).has(n) or not str(n).begins_with("eye_"):
			continue
		for part in saved.brought[n]:
			var names = saved.brought[n][part]
			if not part in _engine_parts() or not names is Array:
				continue
			for x in names:
				if x is String and x.begins_with("eye_") and _raw.get(part, {}).has(x) and not x in _brought.get_or_add(n, {}).get_or_add(part, []):
					_brought[n][part].append(x)


# The engine's entries have a little more in them than a file: what the reader works out by itself, and the Box's own steps.
func _as_written(s: Dictionary) -> Dictionary:
	for g in s.get("groups", {}).values():
		g.erase("counted_in")
	for talk in s.get("talks", {}).values():
		for line in talk.get("lines", []):
			line.erase("seconds")
			line.erase("heard")
	for line in s.get("briefing", []):
		line.erase("heard")
	var own: Dictionary = _source.scenarios[_name].get("own_steps", {})
	for n in s.get("own_steps", {}).keys():
		if not own.has(n):
			s.own_steps.erase(n)
	if s.get("own_steps", {}).is_empty():
		s.erase("own_steps")
	return s


static func _with_changes(s: Dictionary, changes: Dictionary) -> Dictionary:
	for part in changes["in"]:
		s[part] = s.get(part, {}).merged(changes["in"][part].duplicate(true), true)
	for part in changes.out:
		for n in changes.out[part]:
			s.get(part, {}).erase(n)
	return s


## What a saved battle says about changes from above, made safe. A file can hold anything, and the engine trusts what it gets.
## `live` is that part of the engine's own save. [the same for `load_state`, why not]: with a reason the battle can't be loaded.
## `from` is `live_source()` of the battle.
func check_saved(live, from: Array) -> Array:
	const DAMAGED := [{}, "The changes from Gods Eye View in this save are damaged."]
	if not live is Dictionary or not live.get("in") is Dictionary or not live.get("out") is Dictionary or not live.get("now") is Dictionary \
			or not (live.get("count") is float or live.get("count") is int) or live.now.size() > MOST_NOW:
		return DAMAGED
	for part in live["in"].keys() + live.out.keys():
		if not part in _engine_parts() or not live["in"].get(part, {}) is Dictionary or not live.out.get(part, {}) is Dictionary \
				or live["in"].get(part, {}).values().any(func(entry): return not entry is Dictionary):
			return DAMAGED
	_source = from[0]
	_name = from[1]
	var s: Dictionary = _with_changes(_source.scenarios[_name].duplicate(true), live)
	if live.now.values().any(func(steps): return not steps is Array):
		return DAMAGED
	var now: Dictionary = live.now.duplicate(true)
	var reader = _with_under_way(s, now.values())
	var found := _mistakes(reader)
	if not found.is_empty():
		# Steps under way may name a group that was taken away since. Such a step is left out, but keeps its place, because the
		# engine remembers how far it has come. What still has a mistake ends here, and everything else goes on.
		var gone := {}
		for part in live.out:
			gone.merge(live.out[part])
		for n in now:
			now[n] = now[n].map(func(step): return {"note": ""} if _names_any(step, gone) else step)
		for n in now.keys():
			if not _mistakes(_with_under_way(s, [now[n]])).is_empty():
				now.erase(n)
		reader = _with_under_way(s, now.values())
		found = _mistakes(reader)
	if not found.is_empty():
		return [{}, "The changes from Gods Eye View in this save can't be used: " + found[0].text]
	var ready: Dictionary = reader.for_play(_name)
	var out := {"in": {}, "out": live.out.duplicate(true), "now": now, "sums": reader.sums.duplicate(true), "count": int(live["count"])}
	for part in live["in"]:
		out["in"][part] = {}
		for n in live["in"][part]:
			if ready.get(part, {}).has(n):
				out["in"][part][n] = ready[part][n]
	return [out, ""]


# Whether one of these names stands anywhere in it.
func _names_any(value, names: Dictionary) -> bool:
	if value is Dictionary:
		return value.values().any(func(x): return _names_any(x, names))
	if value is Array:
		return value.any(func(x): return _names_any(x, names))
	return value is String and names.has(value)


# What was under way is looked at like triggers of its own. Points are allowed there.
func _with_under_way(s: Dictionary, all_steps: Array) -> RefCounted:
	var with_all: Dictionary = s.duplicate()
	with_all["places"] = s.get("places", {}).duplicate()
	with_all["events"] = s.get("events", {}).duplicate()
	for i in all_steps.size():
		var made := _with_places(all_steps[i])
		with_all.places.merge(made[1])
		with_all.events["eye_now_%d" % i] = {"when": {"after": "0:00"}, "do": made[0]}
	return _reader_for(with_all)


# The checker names what is missing. A host never gave those names, and what they point to is gone by now.
func _why_not(f: Dictionary) -> String:
	if f.text.begins_with("There is no ") and f.text.contains("called \"eye_"):
		return "Something it names has been taken away meanwhile."
	return f.text + (" Did you mean \"%s\"?" % f.near if f.has("near") else "")


func _engine_parts() -> Array:
	return load_part.call("story/engine.gd").LIVE


# In a skirmish that we didn't start, units come without us. A scenario can't have a group without units, so these stand for them.
func _take_in() -> void:
	var there: Dictionary = _engine.scenario().get("groups", {})
	for n in there:
		if not _raw.groups.has(n):
			_raw.groups[n] = there[n].duplicate()
			if there[n].units.is_empty():
				_raw.groups[n].units = ["tank" if there[n].get("counted_in") == "vehicles" else "rifles"]


## Everything in one go: check, hand it to the battle and the engine, and do what follows at once.
func _change(parts: Dictionary, steps: Array) -> String:
	if not _is_ready():
		return "No battle is running."
	var next := _raw.duplicate()
	var gone := []
	for part in parts:
		if not next.get(part, {}) is Dictionary:
			return "Something in the mission is damaged: %s" % part
		next[part] = next.get(part, {}).duplicate()
		for n in parts[part]:
			if parts[part][n] == null:
				next[part].erase(n)
				gone.append("%s.%s" % [part, n])
			else:
				next[part][n] = parts[part][n].duplicate(true)
	if not gone.is_empty():                    # what goes or changes in the same go doesn't count
		var by := {}
		for m in _mentions.of(next):
			if m.to in gone:
				by[_title(m.id)] = true
		if not by.is_empty():
			return "This is still used by: %s." % ", ".join(by.keys().slice(0, 3))
	var checked := next
	if not steps.is_empty():
		var made := _with_places(steps)
		checked = next.duplicate()
		checked["places"] = next.get("places", {}).merged(made[1])
		for step in steps:                     # one that was there from the start and is gone may come once more
			if step is Dictionary and step.get("send") is String and next.get("groups", {}).has(step.send) and not next.groups[step.send].get("waits", false):
				checked["groups"] = checked["groups"].merged({step.send: next.groups[step.send].merged({"waits": true})}, true)
		var now := {NOW: {"when": {"after": "0:00"}, "do": made[0]}}
		if parts.is_empty():
			checked = _only_for(checked, now)
		else:
			checked["events"] = next.get("events", {}).merged(now)
	var reader = _reader_for(checked)
	var why := _mistake(reader) if not parts.is_empty() else _mistake_now(reader)
	if why == "":
		why = battle.live_lacks([parts, steps])
	if why != "":
		return why
	# As the engine takes it: with own steps of the Box, the length of lines, and what groups are counted in.
	var ready: Dictionary = reader.for_play(_name)
	var ready_parts := {}
	for part in parts:
		ready_parts[part] = {}
		for n in parts[part]:
			ready_parts[part][n] = ready[part][n] if parts[part][n] != null else null
	for n in ready.get("own_steps", {}):
		if not _engine.s.get("own_steps", {}).has(n):
			ready_parts.get_or_add("own_steps", {})[n] = ready.own_steps[n]
	var sums := {}
	for text in reader.sums:
		if not _engine.s.get("sums", {}).has(text):
			sums[text] = reader.sums[text]
	if not ready_parts.is_empty():
		why = _engine.live_why_not()
		if why != "":
			return why
		battle.live_parts(ready_parts)
		why = _engine.live_change(ready_parts, sums)
	if why == "" and not steps.is_empty():
		why = _engine.live_do(steps, "host", sums)
	if why == "":
		_raw = next
		battle.nudge()
	return why


## The pack as the checker takes it, with this scenario alone.
func _reader_for(s: Dictionary) -> RefCounted:
	var reader = load_part.call("format/reader.gd").new()
	for key in ["folder", "language", "pack", "campaigns", "texts", "absent", "files"]:
		reader.set(key, _source.get(key))
	reader.words_list = words.duplicate()
	reader.words_list["limits"] = words.get("limits", {}).merged(LIMITS, true)
	reader.scenarios = {_name: s}
	return reader


## What is wrong with it that wasn't wrong before, in words for the host, or "".
func _mistake(reader) -> String:
	for f in _mistakes(reader):
		# A skirmish that was taken over has no ending of ours, for example. That's no reason to refuse a change.
		if _before == null:
			_before = _mistakes(_reader_for(_raw)).map(func(x): return [x.where, x.text])
		if not [f.where, f.text] in _before:
			return _why_not(f)
	return ""


# As much of the scenario as these steps speak of. The hosts of big battles give orders to dozens of groups at once, and each
# order looks at all of it again.
func _only_for(all: Dictionary, now: Dictionary) -> Dictionary:
	var out := all.duplicate()
	for part in ["desk", "briefing"]:
		out.erase(part)
	out["map"] = {"code": all.get("map", {}).get("code", "")}
	var few := {"events": now.duplicate(), "talks": {}, "groups": {}, "lists": {}}
	var look := [{"events": now}]
	while not look.is_empty():
		for m in _mentions.of(look.pop_back()):
			var part: String = m.to.get_slice(".", 0)
			var n: String = m.to.get_slice(".", 1)
			if few.has(part) and not few[part].has(n) and all.get(part, {}).has(n):
				few[part][n] = all[part][n]
				if part == "lists":
					look.append({"lists": {n: all.lists[n]}})
	var sides := {}
	for n in all.get("groups", {}):            # somebody of each side, and whoever has a name
		var g: Dictionary = all.groups[n]
		if not sides.has(g.get("side")) or g.has("people"):
			sides[g.get("side")] = true
			few.groups[n] = g
	out.merge(few, true)
	return out


# The same for steps alone. All the rest was looked at when it came, so it needs no second look with every order.
func _mistake_now(reader) -> String:
	reader.campaigns = {}
	for f in _mistakes(reader):
		if f.where.begins_with("events.%s." % NOW):
			return _why_not(f)
	return ""


func _mistakes(reader) -> Array:
	var checker = load_part.call("format/checker.gd").new()
	checker.setup(reader, load_part)
	checker.check()
	return checker.stops(_name).filter(func(f): return f.file == "scenarios/%s.json" % _name)


# Points become places with a name. [the same entry with these names, the places]
func _with_places(x) -> Array:
	var made := {}
	return [_named(x, made), made]


func _named(x, made: Dictionary):
	if x is Array and x.size() in [2, 3] and x.all(func(v): return v is float or v is int):
		var place := {"at": [x[0], x[1]], "radius": x[2] if x.size() > 2 else RADIUS}
		for n in made:
			if made[n] == place:
				return n
		var n: String = new_name.call("place")
		made[n] = place
		return n
	if x is Array:
		return x.map(func(v): return _named(v, made))
	if x is Dictionary:
		var out := {}
		for key in x:
			out[key] = _named(x[key], made)
		return out
	return x


# --- Words --------------------------------------------------------------------------------------

func _title(id: String) -> String:
	var part := id.get_slice(".", 0)
	var n := id.get_slice(".", 1)
	var entry = _raw.get(part, {}).get(n) if _raw.get(part) is Dictionary else null
	if entry is Dictionary:
		for key in ["name", "text", "title"]:
			if entry.get(key) is String and entry[key] != "":
				return _source.words(entry[key]).left(60)
		# Only one trigger without a name is told in the words of another. Two that turn each other on would never end.
		if part == "events" and not _titling:
			_titling = true
			var said := _event_in_words(entry, n.begins_with("eye_"))
			_titling = false
			return _short(said.then if said.when.ends_with(" it was added") or said.when.ends_with(" after the start") else said.when)
	return n.replace("_", " ") if n != "" else part


static func _begun(title: String) -> String:
	return title.left(1).to_upper() + title.substr(1)


static func _short(text: String) -> String:
	return text if text.length() <= 60 else text.left(58).rsplit(" ", true, 1)[0] + " …"


# `ours`: made by the host. Then it is told the way it was made, without the steps that the panel adds by itself.
func _event_in_words(entry: Dictionary, ours: bool) -> Dictionary:
	if not ours or not entry.get("do") is Array or not entry["do"].all(func(step): return step is Dictionary):
		return _tell.event(entry)
	var draft: Dictionary = load_part.call("gods_eye/quick.gd").draft_of(entry, _raw)
	var said: Dictionary = _tell_ours.event(entry.merged({"do": draft.do}, true))
	if draft.when.has("in"):
		said.when = "%s after it was added" % draft.when["in"]
	elif draft.when.keys() == ["after"]:
		said.when = "%s after the start" % draft.when.after
	return said


# What people read for a name in a sentence.
func _called(kind: String, value) -> String:
	if kind in ["text"]:
		return "\"%s\"" % _source.words(value).strip_edges().left(60)
	if kind == "point":
		return _point_in_words(value)
	if kind == "units":
		return _units_of({"units": [value]})
	# A switch or number may have the name of a trigger that asks for it. Looked up below, the two would go round in circles.
	if kind in ["value", "anything"]:
		return str(value).replace("_", " ")
	if value is String:
		if value.begins_with("near:"):       # NEAR in quick.gd
			return "the position of %s" % _called("group", value.trim_prefix("near:"))
		if kind in ["person", "who"] and not _raw.get("people", {}).has(value) and _engine.scenario().get("people", {}).has(value):
			return people()[value].name
		for part in ["groups", "sides", "people", "places", "goals", "talks", "events", "seats"]:
			var entry = _raw.get(part, {}).get(value) if _raw.get(part) is Dictionary else null
			if entry is Dictionary:
				if part == "places" and not entry.has("name") and value.begins_with("eye_"):
					if entry.get("around") is String:
						return "the position of %s" % _called("group", entry.around)
					return _point_in_words(entry.get("at"))
				if part == "talks" and value.begins_with("eye_") and not entry.get("lines", []).is_empty():
					return "\"%s\"" % _source.words(entry.lines[0].say).left(60)
				if part == "groups" and not entry.has("name"):
					return _units_of(entry)
				var title := _title("%s.%s" % [part, value])
				return title.capitalize() if part == "sides" and not entry.has("name") else title
	return str(value).replace("_", " ")


# "Bridge", "a place near Bridge" or "the marked place", never numbers.
func _point_in_words(at) -> String:
	var best := "the marked place"
	if not at is Array or at.size() < 2:
		return best
	var nearest := NEAR
	var places = _raw.get("places")
	for n in places if places is Dictionary else {}:
		var p = places[n]
		if n.begins_with("eye_") or not p is Dictionary or not p.get("at") is Array or p.at.size() < 2:
			continue
		var far := maxf(0.0, Vector2(at[0], at[1]).distance_to(Vector2(p.at[0], p.at[1])) - float(p.get("radius", 0.0)))
		if far < nearest:
			nearest = far
			best = _title("places." + n) if far == 0.0 else "a place near " + _title("places." + n)
	return best


func _units_of(group: Dictionary) -> String:
	var units: Array = group.get("units", [])
	if units.is_empty():
		return "a group"
	var first := str(units[0]).get_slice(":", 0)
	var says: String = str(_source.unit_types(_raw).get(first, words.get("units", {}).get(first, {})).get("says", first.replace("_", " ")))
	return _source.words(says) + (" and %d more" % (units.size() - 1) if units.size() > 1 else "")


func _in_words(steps: Array) -> String:
	var said: String = _tell.event({"do": steps}).then
	# Two numbers say nothing to the host, who has just clicked there.
	for step in steps:
		for value in step.values() if step is Dictionary else []:
			if value is Array and value.size() == 2 and value.all(func(x: Variant) -> bool: return x is float or x is int):
				said = said.replace(_tell.value_text("place", value), "the marked point")
	said = said.left(100)
	return said.left(1).to_upper() + said.substr(1)


func _next_name(kind := "group") -> String:
	_count += 1
	return "eye_%s_%d" % [kind, _count]
