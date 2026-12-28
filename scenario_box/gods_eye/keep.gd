extends RefCounted
## Remembers what the host did from above, tells it as a diary, and keeps what was built as a scenario of the host's own.
## Two ways to keep it:
##   "start"  the scenario from its beginning. What the host added comes at the minute the host brought it.
##   "now"    a battle that begins with everybody where they stand at this moment.
## A kept scenario is saved with the editor's own files.gd, so it lies where the maker's scenarios lie, and no file is ever
## written over. Before that the checker sees it. What can't come along is left out and named, never passed over.

const HOWS := ["start", "now"]
const AT_ONCE := 10.0           # what the host brings in the first seconds stands there from the start
const MOST := 2000              # entries of the diary
const MOST_LINES := 40
const MEDIA := ["ogg", "mp3", "wav", "qoa", "png"]     # as in reader.gd
const FOLDER := "Gods Eye View" # where the maker finds the new events in the editor
const MEND := 30                # rounds of leaving out what the checker refuses
const LATEST := 5999            # seconds, the longest time a scenario writes

var mode
var _log := []                  # {"t", "a", "text", "action", "made", "undone", "back"}
var _units := {}               # in a skirmish: group -> its units in the words of a scenario


func setup(the_mode) -> void:
	mode = the_mode


func missing() -> Array:
	return []


# --- The diary -----------------------------------------------------------------------------------

## After every step that worked: what the host asked for, as a whole. For "undo" and "redo" `answer` is what came of it.
## `by`: who did it, if it wasn't the host. Undo of the host passes over that.
func did(action: Dictionary, answer: Dictionary, time: float, by := "") -> void:
	var what := str(action.get("a", ""))
	match what:
		"undo", "redo":
			var turned := _log.filter(func(e): return e.back and e.by == "" and e.undone == (what == "redo"))
			if not turned.is_empty():
				var one: Dictionary = turned.back() if what == "undo" else turned.front()
				one.undone = what == "undo"
				if what == "redo" and not answer.get("made", []).is_empty():
					one.made = answer.made.duplicate()       # they may have come back under another name
		"many":
			# One step of undo, so one entry. Its parts are read when it is kept.
			_add(action, answer, time, by)
		"keep", "time", "":
			pass
		_:
			_add(action, answer, time, by)


## Somebody else than the host took back what they had done.
func took_back(action: Dictionary) -> void:
	for i in range(_log.size() - 1, -1, -1):
		if not _log[i].undone and _log[i].by != "" and _log[i].action == action:
			_log[i].undone = true
			return


func _add(action: Dictionary, answer: Dictionary, time: float, by: String) -> void:
	# Whoever does something new has given up on what was taken back.
	if by == "":
		_log = _log.filter(func(e): return not e.undone)
	if _log.size() >= MOST:
		_log.pop_front()
	_note_units()
	_log.append({"t": time, "a": str(action.a), "by": by, "text": _large(str(answer.get("text", ""))), "action": action.duplicate(true), "made": answer.get("made", []).duplicate(), "steps": answer.get("steps", []).duplicate(true), "ended": answer.get("ended", []).duplicate(true),
		"undone": false, "back": answer.get("undo") is Array and not answer.undo.is_empty()})


static func _large(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


## What the host did, in words, the first thing first: [{"t", "text"}]. The same thing several times in a row is one line.
func diary() -> Array:
	var out := []
	for e in _log:
		if e.undone or e.text == "":
			continue
		if not out.is_empty() and out.back().text == e.text:
			out.back()["times"] = out.back().get("times", 1) + 1
		else:
			out.append({"t": e.t, "text": e.text})
	return out


## The same as lines for a screen, the last ones if there are many.
func lines() -> Array:
	return diary().slice(-MOST_LINES).map(func(e): return ("%s  %s%s" % [time_text(e.t), e.text, "" if not e.has("times") else " (%d times)" % e.times]).left(120))


## Whether there is anything worth keeping.
func has_work() -> bool:
	return _log.any(func(e): return not e.undone)


func begin() -> void:
	_log = []
	_units = {}
	_note_units()


func save() -> Dictionary:
	return {"log": _log.duplicate(true)}


## It may come from a file, which can hold anything. The checker looks at whatever is kept later, so here only the shape counts.
func load_state(saved: Dictionary) -> void:
	const SHAPE := {"t": TYPE_FLOAT, "a": TYPE_STRING, "text": TYPE_STRING, "action": TYPE_DICTIONARY, "made": TYPE_ARRAY, "undone": TYPE_BOOL, "back": TYPE_BOOL}
	var had = saved.get("log")
	_log = had.filter(func(e): return e is Dictionary and SHAPE.keys().all(func(key): return typeof(e.get(key)) == SHAPE[key]) \
		and e.made.all(func(n): return n is String) and (mode == null or mode._actions.wrong(e.action) == "" and e.a == e.action.a)).slice(-MOST).duplicate(true) if had is Array else []
	for e in _log:
		e.back = false             # nothing from before the save can be taken back
		e["ended"] = e.ended.filter(func(x): return x is Dictionary and x.get("cars") is String and (x.get("later") in ["player", "ai", "story"] or x.get("to") in ["player", "ai", "story"] \
			and (x.get("left") is int or x.get("left") is float) and x.get("there") is Array and x.there.all(func(n): return n is String))) if e.get("ended") is Array else []


# --- Keeping ---------------------------------------------------------------------------------------

## {"a": "keep", "how": "start", "title": "..."}
func act_keep(action: Dictionary) -> Dictionary:
	var how := str(action.get("how", "now"))
	if not how in HOWS:
		return {"ok": false, "why": "There is no such way to keep it."}
	var battle = mode.battle
	if battle._engine == null or battle._reader == null:
		return {"ok": false, "why": "There is no battle to keep."}
	# As it stands in a file. The engine has sums and comments in a shape of its own.
	var live: Dictionary = mode.story.scenario() if mode.story != null else {}
	if live.is_empty():
		live = battle._engine.s
	# What a campaign remembers is known only to the running story.
	live["remember"] = battle._engine.s.get("remember", {}).duplicate(true)
	var made := write(battle._reader, str(battle._start.get("scenario", "")), live, state_of(battle), how, str(action.get("title", "")), battle.load_part, battle.words_list)
	if made.why != "":
		return {"ok": false, "why": made.why}
	var text := "Kept as \"%s\". It's under Scenarios, with your own." % made.title
	if not made.left.is_empty():
		text += " Not in it: %s." % ", ".join(made.left)
	return {"ok": true, "made": [], "undo": null, "text": text, "folder": made.folder, "scenario": made.name, "left": made.left}


## What the battle looks like now, as plain data.
func state_of(battle) -> Dictionary:
	var engine: Dictionary = battle._engine._m
	var groups := {}
	for n in battle._groups:
		var g: Dictionary = battle._groups[n]
		var men: Array = battle.field.able(g.men)
		var one := {"sent": g.sent, "owner": g.owner, "men": men.size(), "vehicles": battle.field.able(g.vehicles).size(), "at": battle.where(n), "people": [], "rides": ""}
		for p in battle._s.groups[n].get("people", []) if battle._s.get("groups", {}).has(n) else []:
			if battle.person(p) in ["well", "wounded"]:
				one.people.append(p)
		if not men.is_empty() and battle.field.aboard(men).size() == men.size():
			for other in battle._groups:
				if other != n and not battle._groups[other].vehicles.is_empty() and battle.field.aboard(men, battle._groups[other].vehicles).is_empty():
					one.rides = other
		groups[n] = one
	var out := {"groups": groups, "time": battle.time(), "remembered": battle._start.get("remember", {}), "remember": engine.get("remember", {}).duplicate(true), "values": engine.get("values", {}).duplicate(true), "stage": str(engine.get("stage", "")),
		"goals": _each(engine.get("goals", {}), "state"), "events": engine.get("events", {}).duplicate(true)}
	# What has begun and only waits for its time goes on afterwards. Whatever waits for something else has no such end.
	out["waiting"] = engine.get("runs", []).filter(func(run): return run.stack.size() == 1 and run.stack[0].own == "" and run.stack[0]["in"].is_empty() \
			and run.wait is Dictionary and run.wait.get("for", "") == "time" and run.wait.has("until")).map(
			func(run): return {"event": run.event, "next": int(run.stack[0].pc), "left": run.wait.until - battle.time()})
	if battle.is_adopted():
		_note_units()
		out["skirmish"] = {"code": battle.field.map_code(), "side": battle._reader.scenarios.skirmish.seats.host.side, "units": _units}
	return out


# The groups of a skirmish have no words for what they are, so they are noted before anybody falls.
func _note_units() -> void:
	if mode == null or not mode.battle.is_adopted() or mode.units == null:
		return
	for n in mode.battle._groups:
		if not _units.has(n):
			var there: Array = mode.units._of(n)
			if not there.is_empty():
				_units[n] = mode.units.words_for(mode.units.hand.what_is_left(there, {}, mode.units._type_name))


static func _each(of: Dictionary, key: String) -> Dictionary:
	var out := {}
	for n in of:
		out[n] = of[n][key]
	return out


## Writes it. {"why", "folder", "name", "title", "left"}. `live` is the running scenario with what the host added.
func write(reader, scenario: String, live: Dictionary, state: Dictionary, how: String, title: String, load_part: Callable, words_list: Dictionary) -> Dictionary:
	var raw: Dictionary = reader.scenarios.get(scenario, {})
	if state.has("skirmish"):
		raw = _own_scenario(raw, state.skirmish)
		live = live.duplicate(true)
		for n in live.get("groups", {}):
			if live.groups[n].get("units", []).is_empty():
				live.groups[n]["units"] = state.skirmish.units.get(n, ["rifles"])
			if live.groups[n].side != state.skirmish.side:
				live.groups[n].erase("players")
	var left := []
	var made := from_the_start(raw, live, _log, left) if how == "start" else from_now(raw, live, state, words_list, left)
	_take_changed(made, raw, live)
	# A copy has no campaign. What that remembers becomes a value of the scenario itself.
	for n in live.get("remember", {}):
		if not made.get("values") is Dictionary:
			made["values"] = {}
		made["values"][n] = live.remember[n].duplicate(true)
		var was: Dictionary = state.get("remembered" if how == "start" else "remember", {})
		if was.has(n):
			made["values"][n]["start"] = was[n]
	title = title.strip_edges().left(int(words_list.get("limits", {}).get("name_letters", 48)))
	made["title"] = title if title != "" else ("%s, %s" % [reader.words(raw.get("title", scenario)), "with changes" if how == "start" else "from %s on" % clock_text(state.get("time", 0.0))])
	var files: RefCounted = load_part.call("screens/editor/files.gd").new()
	files.load_part = load_part
	files.words_list = words_list
	files.writer = load_part.call("format/writer.gd").new()
	files.copy_of(reader)
	if state.has("skirmish") and state.skirmish.code == "":
		left.append("the map, because it is one of the game's own. Choose one in the editor")
	if _without_media(made):
		left.append("voices, music, sounds and pictures")
	made = _mended(files, made, left)
	var wrong: Array = files.to_play(made).wrong
	if not wrong.is_empty():
		return {"why": "It couldn't be kept: %s" % wrong[0].text}
	if not files.save(made):
		return {"why": "It couldn't be saved. Is the disk full?"}
	return {"why": "", "folder": files.folder, "name": files.name, "title": made.title, "left": left}


# A skirmish ends by the game's own rules. A scenario needs a goal, and a map that everybody can load.
static func _own_scenario(raw: Dictionary, about: Dictionary) -> Dictionary:
	var made: Dictionary = raw.duplicate(true)
	made.erase("ends_by")
	made.erase("wiped_out")
	made["map"] = {"code": about.code}
	for side in made.sides:
		if side != about.side:
			made.sides[side] = {"led_by": "ai"}
			made["goals"] = {"win": {"do": "destroy", "group": side, "text": "Defeat the other side"}}
	return made


# A copy has no sound and no picture files.
static func _without_media(made: Dictionary) -> bool:
	var had := false
	for part in ["talks", "people", "seats", "briefing", "endings"]:
		had = _mute(made.get(part)) or had
	for one in [["music", ["music", "next_track", "music_loudness", "radio_widget"]], ["sounds", ["sound", "stop_sound"]]]:
		if made.erase(one[0]):
			had = true
			for part in ["events", "own_steps"]:
				_silence(made.get(part), one[1])
	made.erase("radio")
	return had


static func _mute(x) -> bool:
	var had := false
	if x is Dictionary:
		for key in ["voice", "picture"]:
			if x.get(key) is String and x[key].get_extension() in MEDIA:      # a person's "voice" is a word
				x.erase(key)
				had = true
	if x is Array or x is Dictionary:
		for one in x if x is Array else x.values():
			had = _mute(one) or had
	return had


# Takes out the steps that play something, wherever they stand.
static func _silence(x, words: Array) -> void:
	if x is Array:
		for i in range(x.size() - 1, -1, -1):
			if x[i] is Dictionary and words.any(func(w: String) -> bool: return x[i].has(w)):
				x.remove_at(i)
	if x is Array or x is Dictionary:
		for one in x if x is Array else x.values():
			_silence(one, words)


# What the checker refuses goes, one entry after the other: an event about somebody who is dead, for example.
func _mended(files: RefCounted, made: Dictionary, left: Array) -> Dictionary:
	var gone := {}
	for i in MEND:
		var wrong: Array = files.to_play(made).wrong
		var again := false
		for f in wrong:
			var way: PackedStringArray = str(f.where).get_slice("[", 0).split(".")
			if way.size() < 2 or not made.get(way[0]) is Dictionary or not made[way[0]].has(way[1]):
				continue
			if way[0] == "groups" and way.size() > 2 and way[2] in ["order", "owner", "facing"]:
				made.groups[way[1]].erase(way[2])
			elif way[0] in ["events", "goals", "talks", "posts", "own_steps"]:
				# Whoever ran and wouldn't run again isn't missed.
				if made[way[0]][way[1]].get("off", false) != true:
					gone[way[0]] = gone.get(way[0], 0) + 1
				made[way[0]].erase(way[1])
			else:
				continue
			again = true
			mode_log("Left out of what was kept: %s, %s" % [f.where, f.text])
		if not again:
			break
	for part in gone:
		left.append("%d %s that need somebody or something no longer there" % [gone[part], {"events": "triggers", "own_steps": "steps"}.get(part, part)])
	return made


func mode_log(text: String) -> void:
	if mode != null:
		mode.battle.log_line.emit(text)


# --- From the start ------------------------------------------------------------------------------

## The scenario as its maker wrote it. What the host brought, ordered, said and did comes at the same time as in this battle.
static func from_the_start(raw: Dictionary, live: Dictionary, diary_: Array, left: Array) -> Dictionary:
	var made: Dictionary = raw.duplicate(true)
	made.erase("desk")
	_take_new(made, raw, live)
	var moments := {}              # second -> steps
	var chains := []               # {"t", "group", "steps"}: orders one behind the other
	var brought := {}              # groups that come in one of the moments, or stand there from the start
	for n in made.get("groups", {}):
		if raw.get("groups", {}).has(n):
			brought[n] = true
	var skipped := {}
	for e in diary_:
		if not e.undone:
			for action in e.action.get("actions", []) if e.a == "many" else [e.action]:
				_replay(action, e.merged({"later": diary_}) if action.get("a") == "arrive" else e, made, moments, chains, brought, skipped)
	for n in made.get("groups", {}):
		if not brought.has(n):         # nobody noted when it came
			made.groups[n].erase("waits")
	for c in chains:
		if c.steps.size() == 1:
			_moment(moments, c.t).append(c.steps[0])
		else:
			for step in c.steps.slice(0, -1):
				step["and_wait"] = true
			_event(made, c.t, c.steps)
	var times := moments.keys()
	times.sort()
	for t in times:
		_event(made, t, moments[t])
	if not skipped.is_empty():
		left.append("%s" % ", ".join(skipped.keys()))
	return made


# What the maker's file doesn't have.
static func _take_new(made: Dictionary, raw: Dictionary, live: Dictionary) -> void:
	for part in ["places", "groups", "events", "goals", "talks", "people", "values"]:
		for n in live.get(part, {}):
			# Every battle has values that no maker wrote, the difficulty for one.
			if not raw.get(part, {}).has(n) and (part != "values" or n.begins_with("eye_")):
				if not made.get(part) is Dictionary:
					made[part] = {}
				made[part][n] = live[part][n].duplicate(true)
				if part == "events" and not made.events[n].has("folder"):
					made.events[n]["folder"] = FOLDER
				if part == "groups":
					made.groups[n].erase("counted_in")
					_name_points(made, made.groups[n].get("order"))
			elif part == "groups":           # somebody in it got a name
				var named: Array = live.groups[n].get("people", []).filter(func(p): return not p in raw.groups[n].get("people", []))
				if not named.is_empty() and made.groups.has(n):
					made.groups[n]["people"] = made.groups[n].get("people", []) + named
		# What the host took away stays away.
		for n in raw.get(part, {}):
			if part == "events" and live.has(part) and not live[part].has(n) and made[part].has(n):
				made[part][n]["off"] = true


# What the maker had written and the host changed. It is as the host left it, from the start.
func _take_changed(made: Dictionary, raw: Dictionary, live: Dictionary) -> void:
	for e in _log:
		if e.undone:
			continue
		for action in e.action.get("actions", []) if e.a == "many" else [e.action]:
			var part: String = {"trigger": "events", "goal": "goals", "place_mark": "places"}.get(str(action.get("a", "")), "")
			var n := str(action.get("name", ""))
			if part == "" or not raw.get(part, {}).has(n) or not made.get(part, {}).has(n) or not live.get(part, {}).has(n):
				continue
			var is_off: bool = made[part][n].get("off", false)
			made[part][n] = live[part][n].duplicate(true)
			if part == "events" and is_off:
				made[part][n]["off"] = true


static func _replay(action: Dictionary, e: Dictionary, made: Dictionary, moments: Dictionary, chains: Array, brought: Dictionary, skipped: Dictionary) -> void:
	var who: Array = action.who.filter(func(n): return made.get("groups", {}).has(n)) if action.get("who") is Array else []
	match str(action.get("a", "")):
		"place", "copy", "split":
			for n in e.made:
				if made.get("groups", {}).has(n) and not brought.has(n):
					brought[n] = true
					if e.t <= AT_ONCE:
						made.groups[n].erase("waits")
					else:
						made.groups[n]["waits"] = true
						_moment(moments, e.t).append({"send": n})
		"arrive":
			if e.made.size() in [1, 2] and e.made.all(func(n): return made.get("groups", {}).has(n)):
				var steps := [{"send": e.made[1]}, {"send": e.made[0]}] if e.made.size() == 2 else [{"send": e.made[0]}]
				for n in e.made:
					brought[n] = true
					made.groups[n]["waits"] = true
				for step in e.get("steps", []).duplicate(true):
					_name_points(made, step)
					steps.append(step)
				_cut_short(steps, e, moments)
				_event(made, e.t, steps)         # of its own, because it takes a while
		"order":
			for n in who:
				var step := {"order": n}
				for key in ["do", "place", "at", "radius", "along", "vehicle", "for", "seconds", "rounds", "forced", "spread", "quiet"]:
					if action.has(key):
						step[key] = action[key]
				if str(step.get("do", "")) == "wait":
					step = {"wait": time_text(float(action.get("seconds", 10.0)))}
				if action.has("near"):
					step["place"] = "eye_near_" + str(action.near)
				_name_points(made, step)
				var before: Array = chains.filter(func(c): return c.group == n)
				if action.get("queue", false) == true and not before.is_empty():
					before.back().steps.append(step)
				else:
					# A new order ends what was still queued behind the last one.
					if not before.is_empty():
						before.back().steps = before.back().steps.slice(0, 1)
					chains.append({"t": e.t, "group": n, "steps": [step]})
		"clear_queue":
			for c in chains:
				if c.group in who:
					c.steps = c.steps.slice(0, 1)
		"unqueue":
			for c in chains:
				var at: int = c.steps.size() - 1 - int(action.behind)
				if c.group in who and at > 0 and not action.has("back"):
					c.steps.remove_at(at)
		"own":
			for n in _not_for_later(who, e):
				var to := str(action.get("owner", "story"))
				# Without a seat a group belongs to a player only if players may lead it.
				if to == "player" and not made.groups[n].has("seat"):
					made.groups[n]["players"] = true
				_moment(moments, e.t).append({"owner": n, "to": to})
		"players":
			for n in _not_for_later(who, e):
				if e.t <= AT_ONCE:
					made.groups[n]["players"] = action.on
				else:
					_moment(moments, e.t).append({"may_lead": n, "on": action.on})
		"remove":
			for n in who:
				_moment(moments, e.t).append({"remove": n})
		"do":
			_take_with(made, action.get("with"))
			for step in action.steps if action.get("steps") is Array else []:
				step = step.duplicate(true)
				_name_points(made, step)
				_moment(moments, e.t).append(step)
		"trigger":
			# One that is made later listens only from then on.
			for n in e.made if e.t > AT_ONCE else []:
				if n.begins_with("eye_") and made.get("events", {}).has(n) and not made.events[n].get("off", false):
					made.events[n]["off"] = true
					_moment(moments, e.t).append({"event": n, "on": true})
		"say":
			if str(action.get("how", "line")) != "card":
				_moment(moments, e.t).append({"talk": _radio(made, action)})
				return
			var card := {"card": str(action.get("text", "")), "to": str(action.get("to", "everyone"))}
			if action.has("seconds"):
				card["for"] = time_text(float(action.seconds))
			_moment(moments, e.t).append(card)
		"goal":
			# It opens when the host made it, not at the beginning.
			for n in e.made if e.t > AT_ONCE and action.get("goal") is Dictionary else []:
				if made.get("goals", {}).has(n) and not made.goals[n].get("waits", false) and not made.goals[n].has("after"):
					made.goals[n]["waits"] = true
					_moment(moments, e.t).append({"start": n})
		"run":
			skipped["triggers set off by hand"] = true
		"stop", "listen":
			if made.get("events", {}).has(action.get("event")):
				_moment(moments, e.t).append({"event": action.event, "on": action.a == "listen" and action.get("on", true) == true})
		"side_ai":
			skipped["the AI for a whole side"] = true
		"put", "turn":
			skipped["units moved by hand"] = true
		"heal", "kill":
			skipped["units healed or killed by hand"] = true
		"refill", "board", "join":
			skipped["units filled up, put into vehicles or joined by hand"] = true


# The entries that a step brought along, as far as they aren't there.
static func _take_with(made: Dictionary, with) -> void:
	for part in with if with is Dictionary else {}:
		for n in with[part] if with[part] is Dictionary else {}:
			if with[part][n] is Dictionary and not made.get(part, {}).has(n):
				if not made.get(part) is Dictionary:
					made[part] = {}
				made[part][n] = with[part][n].duplicate(true)


# The talk for something the host said by radio. The battle made one, so it is among the new entries already.
static func _radio(made: Dictionary, action: Dictionary) -> String:
	var text := str(action.get("text", ""))
	var to := str(action.get("to", "everyone"))
	for n in made.get("talks", {}):
		var t: Dictionary = made.talks[n]
		if n.begins_with("eye_") and t.get("heard_by", "everyone") == to and t.lines.size() == 1 and str(t.lines[0].get("say", "")).strip_edges() == text.strip_edges():
			return n
	var who := _free(made.get("people", {}), "eye_person")
	var talk := _free(made.get("talks", {}), "eye_talk")
	var from := str(action.get("from", ""))
	_take_with(made, {"people": {who: {"name": from if from != "" else "Command"}}, "talks": {talk: {"kind": "story", "heard_by": to, "lines": [{"who": who, "say": text, "by": "radio"}]}}})
	return talk


static func _moment(moments: Dictionary, t: float) -> Array:
	var second := clampi(int(t), 1, LATEST)
	if not moments.has(second):
		moments[second] = []
	return moments[second]


static func _event(made: Dictionary, t: float, steps: Array) -> void:
	if not made.get("events") is Dictionary:
		made["events"] = {}
	var second := clampi(int(t), 1, LATEST)
	var n := _free(made.events, "eye_%02d_%02d" % [second / 60, second % 60])
	made.events[n] = {"name": time_text(second), "folder": FOLDER, "when": {"after": time_text(second)}, "do": steps}


static func _free(among: Dictionary, wanted: String) -> String:
	var out := wanted
	var i := 2
	while among.has(out):
		out = "%s_%d" % [wanted, i]
		i += 1
	return out


# A step or order in a file names its places. So a point that the host clicked becomes a place, one for each spot.
# The host said who leads them once they have ridden in. That is in the steps of the ride already.
static func _not_for_later(who: Array, e: Dictionary) -> Array:
	return who.filter(func(n): return not e.get("ended", []).any(func(x): return x.has("later") and x.get("men") == n))


# Somebody rides in, and later the host decided otherwise: the steps go no further than they came, and whoever was to lead them
# in the end leads them from that moment on.
static func _cut_short(steps: Array, arrived: Dictionary, moments: Dictionary) -> void:
	for e in arrived.get("later", []):
		if e.undone or e.t < arrived.t:
			continue
		for x in e.get("ended", []):
			if x.cars != arrived.made[-1]:
				continue
			if x.has("later"):
				for step in steps:
					if step.has("owner"):
						step["to"] = x.later
						step.erase("seat")
						step.merge(_whose(x))
				continue
			steps.resize(clampi(steps.size() - int(x.left) + 1, arrived.made.size(), steps.size()))
			for key in ["and_wait", "give_up"]:
				steps.back().erase(key)
			for n in x.there:
				if e.a != "order" or not n in e.action.get("who", []):
					_moment(moments, e.t).append({"order": n, "do": "stop"})
				_moment(moments, e.t).append({"owner": n, "to": x.to}.merged(_whose(x)))
			return


static func _whose(x: Dictionary) -> Dictionary:
	return {"seat": x.seat} if x.get("seat") is String else {}


static func _name_points(made: Dictionary, step) -> void:
	if not step is Dictionary:
		return
	if ["send", "put", "sound", "stop_sound"].any(func(w: String) -> bool: return step.has(w)):        # these say themselves where `at` is
		if step.get("at") is Array:
			step["at"] = _place_at(made, step.at, float(step.get("radius", 0.0)))
	else:
		if step.get("at") is Array and not step.has("place"):
			step["place"] = step.at
		step.erase("at")
	for key in ["place", "look", "fire", "smoke", "explode", "collapse", "lay_mines", "warn_at"]:
		if step.get(key) is Array:
			step[key] = _place_at(made, step[key], float(step.get("radius", 0.0)))
	step.erase("radius")
	for key in ["then", "else", "do", "repeat"]:
		if step.get(key) is Array:
			for inner in step[key]:
				_name_points(made, inner)


static func _place_at(made: Dictionary, at: Array, radius: float) -> String:
	if not made.get("places") is Dictionary:
		made["places"] = {}
	var spot := [roundf(at[0]), roundf(at[1])]
	for n in made.places:
		if n.begins_with("eye_spot_") and made.places[n].at == spot and is_equal_approx(made.places[n].get("radius", 0.0), radius):
			return n
	var n := _free(made.places, "eye_spot_1")
	made.places[n] = {"at": spot}
	if radius > 0.0:
		made.places[n]["radius"] = radius
	return n


# --- From now on ----------------------------------------------------------------------------------

## The battle as it stands: who fell is gone, what was reached is behind us, and what ran once doesn't run again.
static func from_now(raw: Dictionary, live: Dictionary, state: Dictionary, words: Dictionary, left: Array) -> Dictionary:
	var made: Dictionary = raw.duplicate(true)
	made.erase("desk")
	_take_new(made, raw, live)
	var people: Dictionary = live.get("people", {})
	var types: Dictionary = live.get("unit_types", {})
	for n in made.get("groups", {}):
		var g: Dictionary = made.groups[n]
		var now: Dictionary = state.groups.get(n, {})
		if not now.get("sent", false):
			g["waits"] = true            # not there yet, or left out
			continue
		for p in g.get("people", []).filter(func(p): return not p in now.people):
			g.people.erase(p)
		if now.men + now.vehicles == 0 or not now.at is Array:
			g["waits"] = true
			if g.get("units", []).is_empty() and g.get("people", []).is_empty():
				g["units"] = ["rifles:1"]        # it had only people. If it comes again, it isn't one of them
			continue
		g.erase("waits")
		g.erase("order")                 # what they were told belongs to the battle before
		g.erase("facing")
		if now.owner in ["ai", "story", "frozen"]:
			g["owner"] = now.owner
		if now.rides != "":
			g["rides"] = now.rides
			g.erase("at")
		else:
			g.erase("rides")
			g["at"] = [snappedf(now.at[0], 0.1), snappedf(now.at[1], 0.1)]
		var own: int = g.get("people", []).filter(func(p): return people.get(p, {}).has("class")).size()
		g["units"] = shrunk(g.get("units", []), now.men - own, now.vehicles, words, types)
	# Who was to come in a vehicle that is gone comes on foot, to where it was.
	for n in made.get("groups", {}):
		var by = made.groups[n].get("rides", "")
		if by != "" and state.groups.get(by, {}).get("sent", false) and state.groups[by].vehicles == 0:
			made.groups[n].erase("rides")
			if not made.groups[n].has("at"):
				made.groups[n]["at"] = state.groups[by].at if state.groups[by].at is Array else [0, 0]
	for n in made.get("events", {}):
		var e: Dictionary = state.events.get(n, {})
		if e.is_empty():
			continue
		if not e.get("on", true) or (e.get("runs", 0) > 0 and not made.events[n].get("repeat") is Dictionary):
			made.events[n]["off"] = true
		else:
			made.events[n].erase("off")
			_shift(made.events[n].get("when"), state)
			if e.get("runs", 0) > 0:
				_go_on_repeating(made.events[n], e, n, state)
	for run in state.get("waiting", []):
		var steps = made.get("events", {}).get(run.event, {}).get("do")
		if steps is Array and int(run.next) < steps.size():
			var rest: Dictionary = made.events[run.event].duplicate(true)
			for key in ["off", "repeat", "stage"]:
				rest.erase(key)
			rest["when"] = {"after": time_text(maxf(1.0, run.left))}
			rest["do"] = rest["do"].slice(int(run.next))
			made.events[_free(made.events, ("%s_rest" % run.event).left(32))] = rest
	for n in made.get("goals", {}).keys():
		match str(state.goals.get(n, "waits")):
			"done", "failed":
				made.goals.erase(n)
			"open":
				made.goals[n].erase("waits")
				made.goals[n].erase("after")
	for n in made.get("goals", {}):
		if not made.goals.has(made.goals[n].get("after", n)):
			made.goals[n].erase("after")
	for n in made.get("values", {}):
		if state.values.has(n):
			made["values"][n]["start"] = state["values"][n]
	if made.get("stages") is Array and state.stage in made.stages:
		made.stages.erase(state.stage)
		made.stages.push_front(state.stage)
	made.erase("briefing")               # it speaks of the beginning
	return made


# Its clock begins anew, so "after five minutes" comes nearer by the time that has passed.
static func _shift(when, state: Dictionary) -> void:
	if when is Array:
		for one in when:
			_shift(one, state)
	if not when is Dictionary:
		return
	for key in when:
		if key != "after":
			_shift(when[key], state)
	if not when.get("after") is String or not when.after.replace(":", "").is_valid_int():
		return
	var from := 0.0
	if when.has("since"):
		var e: Dictionary = state.events.get(when.since, {})
		if e.get("runs", 0) == 0 or not e.has("last"):
			return                       # it counts from something that is still to come
		from = e.last
		when.erase("since")
	when.after = time_text(maxf(1.0, from + _seconds(when.after) - state.get("time", 0.0)))


# What has happened counts towards "three times", and what comes by the clock alone waits for its next time. Its run under
# way becomes an event of its own (`waiting`), so it would come twice otherwise.
static func _go_on_repeating(event: Dictionary, e: Dictionary, n: String, state: Dictionary) -> void:
	event["repeat"] = event.repeat.duplicate()
	if event.repeat.has("most"):
		if int(event.repeat.most) <= int(e.runs):
			event["off"] = true
			return
		event.repeat.most = int(event.repeat.most) - int(e.runs)
	if not event.get("when") is Dictionary or event.when.keys() != ["after"] or not event.repeat.get("rest") is String or not e.has("last"):
		return
	var next: float = float(e.last) + _seconds(event.repeat.rest) - state.get("time", 0.0)
	for run in state.get("waiting", []):
		if run.event == n and event.get("do") is Array:
			var through: float = run.left
			for step in event["do"].slice(int(run.next)):
				if step is Dictionary and step.get("wait") is String:
					through += _seconds(step.wait)
			next = maxf(next, through)
	event.when = {"after": time_text(maxf(_seconds(event.when.after), next))}


static func _seconds(time: String) -> int:
	var seconds := 0
	for x in time.split(":"):
		seconds = seconds * 60 + int(x)
	return seconds


# How many men a unit has and whether it is a vehicle, also for a type of the scenario's own, which is made from another.
static func _about_unit(word: String, words: Dictionary, types: Dictionary) -> Dictionary:
	var men := 0
	for i in types.size() + 1:
		if not types.get(word) is Dictionary:
			break
		if men == 0 and types[word].get("men") is Array:
			men = types[word].men.size()
		word = str(types[word].get("from", ""))
	var about: Dictionary = words.get("units", {}).get(word, {}).duplicate()
	if men > 0:
		about["men"] = men
	return about


## The units of a group with so many men and vehicles left. Nobody knows which squad a fallen man belonged to, so all of them
## shrink alike, and the last ones go first.
static func shrunk(units: Array, men: int, vehicles: int, words: Dictionary, types: Dictionary) -> Array:
	var list := []
	var all := 0
	for u in units:
		var word := str(u).get_slice(":", 0)
		var about := _about_unit(word, words, types)
		var count := int(str(u).get_slice(":", 1)) if str(u).contains(":") else 0
		if about.get("vehicle", false):
			list.append({"word": word, "vehicle": true, "count": maxi(1, count)})
		else:
			count = count if count > 0 else int(about.get("men", 8))
			list.append({"word": word, "vehicle": false, "count": count, "pair": about.get("pair", false)})
			all += count
	var out := []
	var share := float(men) / maxf(all, 1.0)
	for x in list:
		var n: int = mini(x.count, vehicles) if x.vehicle else mini(ceili(x.count * share), men)
		if not x.vehicle and x.pair:
			n = mini(n + n % 2, x.count)  # they work in twos
		if n <= 0:
			continue
		if x.vehicle:
			vehicles -= n
		else:
			men -= n
		out.append(x.word if x.vehicle and n == 1 else "%s:%d" % [x.word, n])
	if out.is_empty() and men > 0:
		out.append("rifles:%d" % men)
	return out


static func clock_text(seconds: float) -> String:
	return time_text(seconds)


static func time_text(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]
