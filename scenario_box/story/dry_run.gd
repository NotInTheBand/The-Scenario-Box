extends RefCounted
# Plays a scenario without a battle, from a file in the pack's dry/ folder. It stands in for the game layer: groups do what
# they are ordered after a while, and nobody fights, so the file says who dies and when. See docs/format.md.

const STEP := 0.1
const HEARD := 9.0         # seconds until they forget what a warning told them
const UNDER_FIRE := 3.0
const ON_FOOT := 2.5       # metres in a second, for whoever a player leads somewhere. A guess, and in a battle fire slows them down
const ON_WHEELS := 7.0
## With "travel": "distance", an order takes as long as its way: between a squad that hurries and men who walk, as on the ruler of the
## editor (edit/good_for.gd). Older dry runs keep what they were made with.
const ON_FOOT_ALL_THE_WAY := 2.2
const ON_WHEELS_ALL_THE_WAY := 5.6
const FLYING := ["gunship", "helicopter"]
const LEAST := 5.0           # seconds that an order takes, however near it is
const LOOK_AROUND := 2.0     # seconds after which the game's AI looks for the nearest enemies again
const FIGHTS_AT := 60.0      # metres between two groups at which a fight begins. A guess
const HAPPENS := ["kill", "put", "walk", "die", "wound", "capture", "notice", "shoot_at", "call", "run_low", "ruin", "above"]
## What a line for somebody above has to say for each word under `do`, and what else it may.
const ABOVE := {"bring": [["units", "place"], ["side", "as"]], "order": [["group", "place"], []], "move": [["group", "place"], []], "heal": [["group"], []], "refill": [["group"], []],
	"remove": [["group"], []], "smoke": [["place"], []], "explode": [["place"], []], "fire": [["place"], []], "lay_mines": [["place"], []], "say": [[], []]}

var s := {}
var units := {}
var engine
var t := 0.0
var groups := {}            # name -> {men, vehicles, men_at_start, vehicles_at_start, at: [x, z], in: group or ""}
var dead := {}              # people
var wounded := {}
var _down := []            # [middle, radius] of places where the buildings came down
var captured := {}          # people and groups
var protected := {}         # people nothing can hurt
var _noticed := []          # {who, what, how, count, until, at}: what each group knows, the newest last
var _last_seen := {}        # group -> where it last saw an enemy
var _shot := {}             # group or person -> until when
var _follows := {}          # group -> the moving place it holds
var _watch := []            # what the engine wants to be told about
var _watched_last := []
var told := []              # {t, text}
var _low := {}              # who is short of ammunition
## The same for a window that shows it: {t, text} and what it was about, for example "runs", "you", "order" or "line".
var seen := []
## Gets every message that the screens would get, for who wants to hear the run.
var listener := Callable()
var expected := {}
var _by_plan := false       # what happens now stands in the plan
var _walks := {}             # group -> {way, from, at, to}: where players take it
var _hunts := {}             # group -> {way, from, at, what}: whom the game's AI leads goes for the nearest enemies
var _hunted := {}            # group -> true, once it was told
var _looked := 0.0           # when the hunters last looked around
var _due := []              # orders under way: {at, message}
var _shown := []
var _fought := false         # whether the plan lets anybody be lost, shot at or noticed
var _last_note = null
var _then := []              # what still happens by plan
var _end := 0.0
var _travel := 30.0
var _by_distance := false
## How somebody gets from one place to another: (from, to: Vector2, on_foot: bool) -> PackedVector2Array without `from`, empty if nothing
## leads there. Without it everybody walks straight ahead, also through water.
var find_way := Callable()
## story/from_above.gd, for scenarios with limits in Gods Eye View. `know_limits` puts it there.
var above: RefCounted
var _answers := {}
var _words: Callable
var _seats := {}             # seat -> who has it
var _not_done := false       # somebody above was to do something, and nobody here knows the limits
var _brought := []          # names of the values that the plan says are remembered from before


## Checks the shape of a dry run. A list of what is wrong, empty if it can be played.
## `everybody`: the people of the pack.
static func mistakes(plan: Dictionary, scenarios: Dictionary, everybody := {}) -> Array:
	var wrong := []
	var is_time := func(x) -> bool: return x is String and RegEx.create_from_string("^\\d{1,3}:[0-5]\\d$").search(x) != null
	if not scenarios.has(plan.get("scenario")):
		return ["\"scenario\" has to name a scenario of this pack, not %s. It can be \"%s\"." % [JSON.stringify(plan.get("scenario")).left(60), "\" or \"".join(scenarios.keys())]]
	var s_: Dictionary = scenarios[plan.scenario]
	var people: Dictionary = everybody.merged(s_.get("people", {}))
	for key in plan:
		if not key in ["scenario", "seed", "minutes", "travel", "seats", "chosen", "remember", "gone", "then", "answers", "expect", "note"]:
			wrong.append("\"%s\" isn't known here." % str(key))
	if plan.has("travel") and not is_time.call(plan.travel) and not (plan.travel is String and plan.travel == "distance"):
		wrong.append("\"travel\" is a time, like \"0:30\", or \"distance\".")
	for key in ["minutes", "seed"]:
		if plan.has(key) and not (plan[key] is float or plan[key] is int):
			wrong.append("\"%s\" is a number." % key)
	for key in ["answers", "expect", "seats", "chosen", "remember"]:
		if plan.has(key) and not plan[key] is Dictionary:
			wrong.append("\"%s\" has entries with names, inside { }." % key)
			return wrong
	var known := {}               # groups, also those that somebody above brings in under a name
	for n in s_.groups if s_.get("groups") is Dictionary else {}:
		known[n] = true
	for x in plan.then if plan.get("then") is Array else []:
		if x is Dictionary and x.has("above") and x.get("as") is String:
			known[x["as"]] = true
	var offered := {}
	for seat in s_.seats.values() if s_.get("seats") is Dictionary else []:           # may still have mistakes
		for choice in seat.choices.values() if seat is Dictionary and seat.get("choices") is Dictionary else []:
			if choice is Dictionary and choice.get("of") is Dictionary:
				offered[choice.get("value")] = choice.of
	if not (s_.get("difficulty") is String and s_.difficulty == "none"):
		offered["difficulty"] = {"easy": 1, "normal": 1, "hard": 1}
	for n in plan.get("chosen", {}):
		if not offered.has(n):
			wrong.append("chosen: no role lets anybody pick \"%s\"." % str(n))
		elif not plan.chosen[n] is String or not offered[n].has(plan.chosen[n]):
			wrong.append("chosen: \"%s\" can be \"%s\"." % [n, "\" or \"".join(offered[n].keys())])
	if not plan.get("gone", []) is Array:
		wrong.append("\"gone\" is a list of people.")
	else:
		for p in plan.get("gone", []):
			if not people.has(p):
				wrong.append("gone: There is no person called \"%s\" in this scenario." % str(p))
	if not plan.get("then", []) is Array:
		return wrong + ["\"then\" is a list."]
	for i in plan.get("then", []).size():
		var x = plan.then[i]
		var at := "then[%d]: " % i
		if not x is Dictionary or not is_time.call(x.get("at")):
			wrong.append(at + "It needs \"at\", a time like \"3:00\".")
			continue
		var words: Array = x.keys().filter(func(k): return k in HAPPENS)
		if words.size() != 1:
			wrong.append(at + "It needs one of \"%s\"." % "\", \"".join(HAPPENS))
			continue
		if words[0] == "above":
			for text in _wrong_above(x, s_, known, plan.then.slice(0, i)):
				wrong.append(at + text)
			continue
		for key in x:
			if not key in ["at", "note", words[0]] + {"kill": ["leave"], "put": ["place"], "walk": ["to"], "notice": ["what", "how", "count"], "shoot_at": ["for"]}.get(words[0], []):
				wrong.append(at + "\"%s\" isn't known here." % str(key))
		if words[0] in ["die", "wound"]:
			if not people.has(x[words[0]]):
				wrong.append(at + "There is no person called \"%s\" in this scenario." % str(x[words[0]]))
		elif words[0] == "call":
			if not JSON.stringify(s_.get("events", {}).get(x.call, {}).get("when")).contains("\"called\""):
				wrong.append(at + "There is no event called \"%s\" that waits for a call." % str(x.call))
		elif words[0] in ["capture", "shoot_at", "run_low"]:
			if not people.has(x[words[0]]) and not known.has(x[words[0]]):
				wrong.append(at + "There is no group or person called \"%s\"." % str(x[words[0]]))
			if x.has("for") and not is_time.call(x["for"]):
				wrong.append(at + "\"for\" is a time, like \"0:10\".")
		elif words[0] == "ruin":
			if not s_.get("places", {}).has(x.ruin):
				wrong.append(at + "There is no place called \"%s\"." % str(x.ruin))
		elif not known.has(x[words[0]]):
			wrong.append(at + "There is no group called \"%s\"." % str(x[words[0]]))
		if x.has("notice"):
			if not known.has(x.get("what")):
				wrong.append(at + "\"what\" is the group that is noticed. There is none called \"%s\"." % str(x.get("what")))
			if not x.get("how", "seen") in ["seen", "heard", "no"]:
				wrong.append(at + "\"how\" is \"seen\", \"heard\" or \"no\".")
			if x.has("count") and not (x["count"] is float or x["count"] is int):
				wrong.append(at + "\"count\" is a number of men or vehicles.")
		if x.has("leave") and not (x.leave is float or x.leave is int):
			wrong.append(at + "\"leave\" is a number.")
		if x.has("put") and not s_.get("places", {}).has(x.get("place")):
			wrong.append(at + "There is no place called \"%s\"." % str(x.get("place")))
		if x.has("walk"):
			var to = x.get("to")
			if to is Array:
				if to.size() != 2 or not to.all(func(c): return (c is float or c is int) and absf(c) <= 20000.0):
					wrong.append(at + "\"to\" is a place, a group, or two numbers.")
			elif not (to is String and (s_.get("places", {}).has(to) or known.has(to))):
				wrong.append(at + "There is no place or group called \"%s\"." % str(to))
	for n in plan.get("answers", {}):
		if not s_.get("talks", {}).get(n, {}).has("then_ask"):
			wrong.append("answers: \"%s\" isn't a talk with a question." % str(n))
		elif not (plan.answers[n] is float or plan.answers[n] is int):
			wrong.append("answers: the answer to \"%s\" is a number, from 1." % str(n))
	var expect: Dictionary = plan.get("expect", {})
	for key in expect:
		if not key in ["ending", "ran", "never", "within", "done", "failed", "achieved", "winner", "remember", "note"]:
			wrong.append("expect: \"%s\" isn't known here." % str(key))
	if expect.has("winner") and not (expect.winner is String and (expect.winner == "nobody" or s_.get("sides", {}).has(expect.winner))):
		wrong.append("expect: \"winner\" is a side, or \"nobody\".")
	if expect.has("remember") and not expect.remember is Dictionary:
		wrong.append("expect: \"remember\" has entries with names, inside { }.")
	if expect.has("within") and not is_time.call(expect.within):
		wrong.append("expect: \"within\" is a time.")
	for key in ["ran", "never", "done", "failed", "achieved"]:
		var among := "events" if key in ["ran", "never"] else "achievements" if key == "achieved" else "goals"
		if expect.has(key) and not expect[key] is Array:
			wrong.append("expect: \"%s\" is a list." % key)
			continue
		for n in expect.get(key, []):
			if not s_.get(among, {}).has(n):
				wrong.append("expect: there is no %s called \"%s\"." % [among.trim_suffix("s"), str(n)])
	return wrong


# { "at": "2:00", "above": "squads", "by": "god", "units": ["rifles"], "place": "wall" }
static func _wrong_above(x: Dictionary, s_: Dictionary, known: Dictionary, before_it: Array) -> Array:
	var roles := _roles_with(s_, x.above)
	if x.has("by") and not x.by in roles:
		return ["The role \"%s\" has no \"%s\" under \"can\" of its \"gods_eye\"." % [str(x.by), str(x.above)]]
	if roles.is_empty():
		return ["There is no \"%s\" under \"can\" in any \"gods_eye\" of this scenario." % str(x.above)]
	if not x.has("by") and not "" in roles and roles.size() > 1:
		return ["Several roles have \"%s\", so say with \"by\" who does it: \"%s\"." % [x.above, "\" or \"".join(roles)]]
	var wrong := []
	var e: Dictionary = _can_of(s_, role_above(s_, x))[x.above]
	var about: Array = ABOVE.get(e.get("do"), [[], []])
	for key in about[0]:
		if not x.has(key):
			wrong.append("For \"%s\" it needs \"%s\"." % [x.above, key])
	for key in x:
		if not key in ["at", "note", "above", "by", "refused"] + about[0] + about[1]:
			wrong.append("\"%s\" isn't known here." % str(key))
	if not wrong.is_empty():
		return wrong
	if x.has("refused") and not x.refused is bool:
		wrong.append("\"refused\" is true or false.")
	if x.has("group") and not known.has(x.group):
		wrong.append("There is no group called \"%s\"." % str(x.group))
	if x.get("place") is Array:
		if x.place.size() != 2 or not x.place.all(func(c): return (c is float or c is int) and absf(c) <= 20000.0):
			wrong.append("\"place\" is a place or two numbers.")
	elif x.has("place") and not s_.get("places", {}).has(x.place):
		wrong.append("There is no place called \"%s\"." % str(x.place))
	if x.has("side") and not s_.get("sides", {}).has(x.side):
		wrong.append("There is no side called \"%s\"." % str(x.side))
	if x.has("units"):
		if not x.units is Array or x.units.is_empty() or x.units.size() > 40:
			wrong.append("\"units\" is a list, as in [\"rifles\"].")
		else:
			for u in x.units:
				var number: String = str(u).get_slice(":", 1) if ":" in str(u) else "1"
				if not u is String or not e.get("units") is Array or not u.get_slice(":", 0) in e.units or not number.is_valid_int() or int(number) < 1 or int(number) > 100:
					wrong.append("\"%s\" isn't one of \"units\" in \"%s\"." % [str(u).left(60), x.above])
	if x.has("as"):
		if not x["as"] is String or RegEx.create_from_string("^[a-z][a-z0-9_]{0,47}$").search(x["as"]) == null:
			wrong.append("\"as\" is a name of small letters, digits and _.")
		elif s_.get("groups", {}).has(x["as"]) or before_it.any(func(y): return y is Dictionary and y.get("as") is String and y["as"] == x["as"]):
			wrong.append("There is another group called \"%s\", so \"as\" needs a new name." % x["as"])
	return wrong


static func _can_of(s_: Dictionary, role: String) -> Dictionary:
	var own = s_ if role == "" else s_.get("seats", {}).get(role)
	var eye = own.get("gods_eye") if own is Dictionary else null
	return eye.can if eye is Dictionary and eye.get("can") is Dictionary else {}


## Who has limits of their own: "" for the scenario, and roles.
static func roles_above(s_: Dictionary) -> Array:
	return ([""] + (s_.seats.keys() if s_.get("seats") is Dictionary else [])).filter(func(n): return not _can_of(s_, n).is_empty())


static func _roles_with(s_: Dictionary, entry) -> Array:
	return roles_above(s_).filter(func(n): return _can_of(s_, n).get(entry) is Dictionary)


## Whose limits a line of a plan goes by. Without "by" it is the scenario, or else the only role that has such an entry.
static func role_above(s_: Dictionary, x: Dictionary) -> String:
	return x.by if x.has("by") else _roles_with(s_, x.above)[0]


## What the missions before left behind, for `for_play` in the reader.
static func before(plan: Dictionary) -> Dictionary:
	var gone := {}
	for p in plan.get("gone", []):
		gone[p] = "gone"
	return {"remember": plan.get("remember", {}), "gone": gone}


## Plays it. `words` turns "@key" into text. Gives the engine's report, with what was told and what didn't come true.
func play(new_engine, scenario: Dictionary, plan: Dictionary, words_list: Dictionary, words: Callable) -> Dictionary:
	begin(new_engine, scenario, plan, words_list, words)
	while is_running():
		step()
	return finish()


## Before `begin`: how limits in Gods Eye View are counted, story/from_above.gd and gods_eye/limits.gd. Without it nobody above can do
## anything here, and nothing comes back.
func know_limits(from_above: GDScript, limits: GDScript) -> void:
	above = from_above.new()
	above.limits = limits


## The same bit by bit, for a window: `begin`, then `step` as long as `is_running`, and `finish` at the end or in the middle.
func begin(new_engine, scenario: Dictionary, plan: Dictionary, words_list: Dictionary, words: Callable) -> void:
	s = scenario
	engine = new_engine
	_brought = plan.get("remember", {}).keys()
	units = scenario.get("unit_types", {}).merged(words_list.get("units", {}), true)
	for p in s.get("people", {}):
		var how = "full" if s.people[p].get("if_dead") == "protected" else s.people[p].get("protected", "no")
		if how != "no":
			protected[p] = how
	var chosen: Dictionary = engine.chosen_in(s, plan.get("chosen", {}))
	for n in s.get("groups", {}):
		if s.groups[n].get("waits", false) != true and not engine.is_left_out(s.groups[n], chosen):
			_place(n)
	var seats: Dictionary = plan.get("seats", {})
	if seats.is_empty():
		for n in s.get("seats", {}):
			seats[n] = "player"
	engine.setup(s, self, {"seed": plan.get("seed", 1), "seats": seats, "chosen": plan.get("chosen", {}), "remember": plan.get("remember", {}), "test": true})
	engine.hear({"m": "placed", "missing": []})
	_then = plan.get("then", []).duplicate()
	_then.sort_custom(func(a, b): return _seconds(a.at) < _seconds(b.at))
	_end = float(plan.get("minutes", s.get("minutes", 30) * 2)) * 60.0
	_by_distance = plan.get("travel") is String and plan.get("travel") == "distance"
	_travel = 30.0 if _by_distance else _seconds(plan.get("travel", "0:30"))
	_answers = plan.get("answers", {})
	_words = words
	_seats = seats
	expected = plan.get("expect", {})
	if above != null:
		above.begin(self, above.limits)


func is_running() -> bool:
	return t < _end and not engine.ended()


## Whether it goes on past its time until the countdowns that are running have run out, with a minute for what comes of it.
## Never past `most` seconds in all.
func wait_for_clocks(most: float) -> bool:
	if engine.ended():
		return false
	var left := 0.0
	for n in engine._m.falling:
		var now: Variant = engine._value(n)
		if now is int or now is float:
			left = maxf(left, float(now))
	if left <= 0.0 or t + left > most:
		return false
	_end = t + left + 60.0
	return true


func step() -> void:
	while not _then.is_empty() and _seconds(_then[0].at) <= t:
		_happens(_then.pop_front())
	if _by_distance and t >= _looked:
		_looked = t + LOOK_AROUND
		_hunt()
	_walk()
	_carry_out()
	_tell_changes()
	if above != null:
		above.tick(self, STEP)
	engine.tick(STEP)
	t += STEP
	var orders: Array = engine.for_game()
	var notes := _new_notes()
	for note in notes:
		if note.event != "" and note.step == "" and note.text.begins_with("runs"):
			_see({"runs": note.event})
	for message in engine.for_screens():
		if listener.is_valid():
			listener.call(message)
		_show(message, _answers, _words)
	_tell_dropped(notes + _new_notes())       # an answer may have set off something at once
	for message in orders:
		_ordered(message, _travel)


func finish() -> Dictionary:
	var report: Dictionary = engine.report()
	if report.winner != "" and not _fought:
		_tell("(Nobody fights in a dry run, so this doesn't show that the battle can be won.)")
	report["told"] = told
	report["wrong"] = _compare(report, expected)
	engine.let_go()
	engine = null
	return report


## Where the groups under way still have to go: {group: [[x, z], ...]}, from where they are now.
func ways() -> Dictionary:
	var out := {}
	for d in _due:
		if not d.has("way") or not groups.has(d.message.group):
			continue
		out[d.message.group] = [_where(d.message.group)] + _along(d.way, _part(d))[1]
	for n in _hunts:
		if groups.has(n):
			out[n] = [_where(n)] + _along(_hunts[n].way, _part(_hunts[n]))[1]
	for n in _walks:
		if groups.has(n):
			out[n] = [_where(n)] + _along(_walks[n].way, _part(_walks[n]))[1]
	return out


## Whether an order takes this group somewhere at the moment.
func is_under_way(n: String) -> bool:
	return groups.has(n) and (_hunts.has(n) or _due.any(func(d: Dictionary) -> bool: return d.has("way") and d.message.get("group") == n))


## Whether players are taking this group somewhere at the moment.
func is_walking(n: String) -> bool:
	return _walks.has(n)


## This moment, for a battle that begins with it: how far the story is, and who stands where with how many men.
func moment() -> Dictionary:
	var there := {}
	for n in groups:
		var g: Dictionary = groups[n]
		if g.men > 0 or g.vehicles > 0:
			var on: String = g["in"]
			there[n] = {"at": _where(n).duplicate(), "in": on if groups.has(on) else "", "men": g.men, "vehicles": g.vehicles, "men_at_start": g.men_at_start, "vehicles_at_start": g.vehicles_at_start}
	return {"clock": t, "engine": engine.save(), "groups": there, "dead": dead.keys(), "protected": protected.duplicate()}


# --- What the engine asks

func group(n: String):
	if not groups.has(n):
		return {"men": 0, "vehicles": 0, "men_at_start": 0, "vehicles_at_start": 0}
	return groups[n]


func watch(list: Array) -> void:
	_watch = list
	_watched_last = list.map(func(_q): return null)


func watched(i: int):
	var q: Dictionary = _watch[i]
	match q.what:
		"group":
			return group(q.who)
		"person":
			return person(q.who)
		"inside":
			return side_inside(q.who, q.place) if s.sides.has(q.who) and not s.groups.has(q.who) else inside(q.who, q.place)
		"shot_at":
			return [q.who, _group_of(q.who)].any(func(n): return _shot.get(n, -1.0) > t)
		"hears":
			return _hears(q.who, q.get("sound", ""))
		"low_ammo":
			return [q.who, _group_of(q.who)].any(func(n): return _low.has(n))
		"captured":
			return captured.has(q.who)
		"ruined":
			return ruined(q.place)
		"notices":
			return _notices(q)
	return null


# Groups stand at one spot here, so all of them hear a sound or none.
func _hears(who: String, sound: String) -> bool:
	for one in engine.noises():
		if not sound in ["", one.sound]:
			continue
		var at := _spot(one.get("place", one.get("at")))
		var far: float = one.carries + (float(s.places[one.place].get("radius", 0.0)) if s.places.has(one.get("place")) else 0.0)
		for n in groups if s.sides.has(who) and not s.groups.has(who) else [who]:
			var there: bool = person(n) == "well" if not s.groups.has(n) else groups.has(n) and groups[n].men > 0 and (n == who or s.groups[n].side == who)
			var spot = where(n) if there else null
			if spot != null and Vector2(spot[0] - at[0], spot[1] - at[1]).length() <= far:
				return true
	return false


## Where a group, person or place is. null if it is nowhere.
func where(n: String):
	if s.get("places", {}).has(n):
		return _middle(n)
	var g := n if s.get("groups", {}).has(n) else _group_of(n)
	return _where(g) if groups.has(g) else null


func inside(n: String, place: String) -> int:
	var p: Dictionary = s.places[place]
	if not s.groups.has(n) and s.get("people", {}).has(n):
		for g in groups:
			if n in s.groups[g].get("people", []):
				return int(person(n) == "well" and inside(g, place) > 0)
	var middle = _middle(place)
	if not groups.has(n) or p.has("path") or middle == null:
		return 0
	if _apart(_where(n), middle) > p.get("radius", 30):
		return 0
	return groups[n].vehicles if s.groups[n].get("counted_in") == "vehicles" else groups[n].men


func side_inside(side: String, place: String) -> int:
	var sum := 0
	for n in groups:
		if s.groups[n].side == side and inside(n, place) > 0:
			sum += groups[n].men
	return sum


func person(n: String) -> String:
	if dead.has(n):
		return "dead"
	if wounded.has(n):
		return "wounded"
	for g in groups:
		if n in s.groups[g].get("people", []):
			return "well"
	return "away"


func _notices(q: Dictionary) -> Dictionary:
	var most := {}
	var last := {}
	for x in _noticed:
		if not groups.has(x.what) or x.until < t or not groups.has(x.who) or groups[x.who].men + groups[x.who].vehicles == 0:
			continue
		if q.how == "seen" and x.how != "seen" or not q.who in [x.who, s.groups[x.who].side] + s.groups[x.who].get("people", []):
			continue
		if q.has("of") and not q.of in [x.what, s.groups[x.what].side] + s.groups[x.what].get("people", []):
			continue
		var g: Dictionary = groups[x.what]
		var rides: bool = s.groups[x.what].get("counted_in") == "vehicles"
		var there: int = {"men": 0 if rides else g.men, "vehicles": g.vehicles, "any": g.vehicles if rides else g.men}[q.kind]
		var known := mini(there, int(x["count"]))
		if known > 0:
			most[x.what] = maxi(most.get(x.what, 0), known)
			last = {"by": x.who, "seen": x.what, "at": x.at}
	return {"count": most.values().reduce(func(a, b): return a + b, 0)}.merged(last)


## The game layer says so when an answer has changed, so the stand-in does as well.
func _tell_changes() -> void:
	for x in _noticed:
		if x.how == "seen" and groups.has(x.what) and groups[x.what].men + groups[x.what].vehicles > 0:
			x.at = _where(x.what).duplicate()
			_last_seen[x.who] = x.at
	for i in _watch.size():
		var now = watched(i)
		var tells = now.count if _watch[i].what == "notices" else now
		if tells is Dictionary:
			tells = [now.men, now.vehicles, now.men_at_start, now.vehicles_at_start]
		if typeof(tells) != typeof(_watched_last[i]) or tells != _watched_last[i]:
			_watched_last[i] = tells
			engine.hear({"m": "changed", "watch": i})


# --- The stand-in battle

func _group_of(person_: String) -> String:
	for g in s.get("groups", {}):
		if person_ in s.groups[g].get("people", []):
			return g
	return ""


## The middle of a place, also of one that moves. null while it is nowhere.
func _middle(place: String):
	var p: Dictionary = s.places[place]
	if p.has("around"):
		return where(p.around)
	if p.has("seen_by"):
		return _last_seen.get(p.seen_by)
	return p.at if p.has("at") else p.path[-1]


func _place(n: String, there = null) -> void:
	var g := {"men": 0, "vehicles": 0, "in": s.groups[n].get("rides", "") if there == null else "", "at": there if there != null else _spot(s.groups[n].get("at", ""), true)}
	for u in s.groups[n].units:
		var unit: Dictionary = units.get(u.get_slice(":", 0), {})
		if unit.get("vehicle", false):
			g.vehicles += 1
			g.men += 2
		else:
			g.men += int(u.get_slice(":", 1)) if u.contains(":") else int(unit.get("men", 1))
	for p in s.groups[n].get("people", []):
		g.men += int(s.get("people", {}).get(p, {}).has("class"))
	g["men_at_start"] = g.men
	g["vehicles_at_start"] = g.vehicles
	groups[n] = g


func _spot(place, first := false) -> Array:
	if place is Array:
		return place
	if not s.places.has(place):
		return [1e6, 1e6]
	var middle = s.places[place].path[0] if first and s.places[place].has("path") else _middle(place)
	return middle if middle != null else [1e6, 1e6]


func _where(n: String) -> Array:
	var on: String = groups[n]["in"]
	return groups[on].at if on != "" and groups.has(on) else groups[n].at


## What a player could call for at this moment: [{event, text}, ...].
func calls() -> Array:
	var out := []
	for c in engine.picture():
		if c.m != "call" or c.state != "ready":
			continue
		for seat in s.get("seats", {}):
			if _seats.get(seat) == "player" and c.to in [seat, s.seats[seat].side, "everyone"]:
				out.append({"event": c.call, "text": engine.filled(_words.call(c.text), c.get("with", {}))})
				break
	return out


func _happens(x: Dictionary) -> void:
	if x.has("call"):
		_tell("(the player calls: %s)" % x.call, {"you": x})
		for seat in s.get("seats", {}):
			engine.hear({"m": "call", "call": x.call, "seat": seat})
		return
	_fought = _fought or not (x.has("put") or x.has("walk") or x.has("above"))
	_see({"you": x})
	_by_plan = true
	_make_happen(x)
	_by_plan = false


## Something more for the plan, while it runs. It happens once its time has come, and at once if that is past.
func add(x: Dictionary) -> void:
	_then.append(x)
	_then.sort_custom(func(a, b): return _seconds(a.at) < _seconds(b.at))


func _make_happen(x: Dictionary) -> void:
	if x.has("above"):
		if above != null:
			above.do(self, x)
		else:
			_not_done = true
			_tell("(nobody here knows the limits, so nothing is done from above)")
		return
	if x.has("die"):
		if protected.has(x.die):
			_tell("(%s is protected and lives)" % x.die, {"protected": x.die})
		else:
			_falls(x.die, dead, "dies")
		return
	if x.has("wound"):
		if protected.has(x.wound) and protected[x.wound] == "full":
			_tell("(%s is protected and isn't hurt)" % x.wound, {"protected": x.wound})
		else:
			_falls(x.wound, wounded, "is badly wounded")
		return
	if x.has("capture"):
		_gives_up(x.capture)
		return
	if x.has("run_low"):
		_low[x.run_low] = true
		_tell("(%s is running out of ammunition)" % x.run_low)
		return
	if x.has("ruin"):
		_falls_down(x.ruin, _middle(x.ruin))
		return
	if x.has("shoot_at"):
		_shot[x.shoot_at] = t + _seconds(x.get("for", "0:00")) + UNDER_FIRE
		_tell("(%s is being shot at)" % x.shoot_at)
		return
	if x.has("notice"):
		_learns(x.notice, x.what, x.get("how", "seen"), int(x.get("count", 1000)) if x.get("how") != "no" else 0, INF)
		return
	var n: String = x.get("kill", x.get("put", x.get("walk", "")))
	if not groups.has(n):
		_tell("(%s isn't on the field, so nothing happens to it)" % n, {"away": n})
	elif x.has("walk"):
		lead(n, x.to)
	elif x.has("put"):
		_walks.erase(n)
		groups[n].at = _spot(x.place)
		groups[n]["in"] = ""
		_follows.erase(n)
		for d in _due:
			if d.message.get("group") == n:
				d.erase("way")
		_tell("(%s is now at %s)" % [n, x.place])
	else:
		var leave := maxi(0, int(x.get("leave", 0)))
		var g: Dictionary = groups[n]
		if s.groups[n].get("counted_in") == "vehicles":
			g.vehicles = mini(leave, g.vehicles)
			g.men = mini(g.men, g.vehicles * 2)
		else:
			g.men = mini(leave, g.men)
			if leave == 0:
				g.vehicles = 0
		if leave == 0:
			for p in s.groups[n].get("people", []):
				dead[p] = true
		_tell("(%s: %s)" % [n, "nobody is left" if leave == 0 else "%d left" % leave])


## A player takes a group somewhere: to a place, a group or a point.
func lead(n: String, to) -> void:
	var from: Array = _where(n).duplicate()
	var goal = to if to is Array else where(to)
	groups[n].at = from
	groups[n]["in"] = ""
	_follows.erase(n)
	_walks.erase(n)
	if goal == null or goal[0] > 1e5 or from[0] > 1e5:
		_tell("(%s can't find a way there)" % n)
		return
	for d in _due:
		if d.message.get("group") == n:
			d.erase("way")
	var way := _around([from, goal.duplicate()], n)
	if way.is_empty():
		_tell("(%s can't get there: nothing leads across the water)" % n, {"no_way": n, "to": to})
		return
	_walks[n] = {"way": way, "from": t, "at": t + _length(way) / _pace(n)}
	_tell("(%s goes to %s)" % [n, to if to is String else "%d, %d" % to])


## Those whom a group has lost are there again, but nobody who has a name.
func fill_up(n: String) -> void:
	var g: Dictionary = groups[n]
	g.vehicles = g.vehicles_at_start
	g.men = g.men_at_start - s.groups[n].get("people", []).filter(func(p): return person(p) != "well").size()


func _falls_down(place: String, middle: Variant, what := {}) -> void:
	if middle != null:
		_down.append([middle, float(s.get("places", {}).get(place, {}).get("radius", 30))])
	_tell("(the buildings %s come down)" % ("at " + place if place != "" else "there"), what)


## Whether the buildings in a place are down. It knows no buildings, so there is one in the middle of every place.
func ruined(place: String) -> bool:
	var middle = _middle(place)
	return middle != null and _down.any(func(x: Array) -> bool: return _apart(x[0], middle) <= x[1])


func _falls(who: String, how: Dictionary, text: String) -> void:
	if dead.has(who) or how.has(who):
		return
	_tell("(%s %s)" % [who, text], {"fell": who, "dead": how == dead})
	var g := _group_of(who)
	if groups.has(g) and not wounded.has(who) and not captured.has(who):
		groups[g].men = maxi(0, groups[g].men - 1)
	wounded.erase(who)
	captured.erase(who)
	how[who] = true


## False if there is nobody who could.
func _gives_up(who: String) -> bool:
	if s.groups.has(who):
		if not groups.has(who) or groups[who].men == 0 or groups[who].vehicles > 0:
			return false
		groups[who].men = 0
		captured[who] = true
		for p in s.groups[who].get("people", []):
			if person(p) == "well":
				captured[p] = true
	else:
		var g := _group_of(who)
		if not groups.has(g) or person(who) != "well" or captured.has(who):
			return false
		groups[g].men = maxi(0, groups[g].men - 1)
		captured[who] = true
		if groups[g].men == 0:
			captured[g] = true
	_tell("(%s: gives up)" % who, {"does": {"surrender": who}})
	return true


func _learns(who: String, what: String, how: String, number: int, until: float) -> void:
	if not groups.has(who) or not groups.has(what):
		_tell("(%s can't notice %s, because one of them isn't on the field)" % [who, what], {"away": who if not groups.has(who) else what})
		return
	_noticed = _noticed.filter(func(x): return x.who != who or x.what != what or how == "heard" and x.how == "seen" and number > 0)
	if number > 0:
		_noticed.append({"who": who, "what": what, "how": how, "count": number, "until": until, "at": _where(what).duplicate()})
	_tell("(%s %s %s)" % [who, "sees" if how == "seen" else "hears of", what] if number > 0 else "(%s knows nothing of %s any more)" % [who, what],
		{"learned": who, "what": what, "how": how if number > 0 else "no"})


func _sees_enemy(n: String) -> bool:
	return _notices({"who": n, "how": "seen", "kind": "any"}).count > 0


func _ordered(message: Dictionary, travel: float) -> void:
	var n: String = message.get("group", "")
	match message.m:
		"order":
			_stops(n)
			if message["do"] == "stop":
				_tell("%s: stop" % n, {"order": message})
				engine.hear({"m": "done", "id": message.id})
				return
			_tell("%s: %s %s" % [n, message["do"], message.get("along", message.get("vehicle", _place_text(message)))], {"order": message})
			if message.has("place") and _middle(message.place) == null:
				engine.hear({"m": "failed", "id": message.id, "why": "unknown", "text": "\"%s\" isn't anywhere yet." % message.place})
				return
			var d := {"at": t + (travel if message["do"] != "unload" else 5.0), "message": message}
			if groups.has(n) and not message["do"] in ["ride", "unload"]:
				var path: Array = s.places[message.along].path if message.has("along") else [_spot(message.get("place", message.get("at")))]
				if message["do"] == "patrol" and not message.has("along"):
					path = [_where(n)] + path
				d["way"] = [_where(n)] + (_rest_of(path, _where(n)) if message.has("along") and message["do"] != "patrol" else path)
				if message["do"] == "patrol":
					var back: Array = path.duplicate()
					back.reverse()
					var rounds := int(message.get("rounds", 0))
					for i in maxi(1, rounds):
						d.way += back.slice(1) + (path.slice(1) if i < rounds - 1 else [])
					d["again"] = rounds == 0
					d.at = t + travel * 2.0 * maxi(1, rounds)
				elif message["do"] == "search":
					d["look_for"] = message.seconds
				d.way = _around(d.way, n)
				if d.way.is_empty():
					_tell("(%s can't get there: nothing leads across the water)" % n, {"no_way": n, "to": message.get("along", message.get("place", message.get("at")))})
					engine.hear({"m": "failed", "id": message.id, "why": "stuck", "text": "Nothing leads there."})
					return
				if _by_distance:
					d.at = t + maxf(LEAST, _length(d.way) / _pace(n))
				d["from"] = t
				groups[n]["at"] = d.way[0]
				groups[n]["in"] = ""
			_due.append(d)
			return
		"send":
			var there = message.get("at", _middle(message.place) if message.has("place") else null)
			captured.erase(n)
			_shot.erase(n)
			_follows.erase(n)
			_walks.erase(n)
			_place(n, there)
			_tell("%s comes onto the field%s" % [n, " at %s" % _place_text(message) if there != null else ""], {"does": {"send": n}})
		"put":
			var to = message.get("at", _middle(message.place) if message.has("place") else null)
			if to == null or not groups.has(n):
				engine.hear({"m": "failed", "id": message.id, "why": "unknown", "text": "\"%s\" isn't anywhere yet." % message.get("place", n)})
				return
			_stops(n)
			groups[n].at = [to[0], to[1]]
			groups[n]["in"] = ""
			_tell("%s stands at %s at once" % [n, _place_text(message)], {"does": {"put": n, "at": message.get("place", message.get("at"))}})
		"lay_mines":
			_tell("%d mines of %s lie at %s" % [message.count, message.side, _place_text(message)], {"does": {"lay_mines": message.get("place", message.get("at")), "side": message.side, "count": message.count}})
		"remove":
			groups.erase(n)
			_walks.erase(n)
			_tell("%s leaves the field" % n, {"does": {"remove": n}})
		"owner":
			_tell("%s is led by: %s" % [n, message.who], {"does": {"owner": n, "to": message.who}})
		"may_lead":
			_tell("Players may give %s orders: %s" % [n, "yes" if message.on else "no"])
		"warn":
			var knows := _noticed.filter(func(x): return x.who == message.from and x.until > t and message.about in [x.what, s.groups[x.what].side] + s.groups[x.what].get("people", []))
			for x in knows:
				_learns(n, x.what, "heard", x["count"], t + HEARD)
			if knows.is_empty():
				_tell("(%s is warned, but %s knows nothing of %s any more)" % [n, message.from, message.about])
		"protect":
			_tell("%s is protected: %s" % [message.who, message.how], {"does": {"protect": message.who, "how": message.how}})
			protected.erase(message.who)
			if message.how != "no":
				protected[message.who] = message.how
		"kill":
			if person(message.who) in ["dead", "away"]:
				engine.hear({"m": "failed", "id": message.id, "why": "unknown", "text": "\"%s\" isn't on the field." % message.who})
				return
			_falls(message.who, dead, "dies")
		"resupply":
			_tell("%s gets new ammunition" % message.who)
			for one in _low.keys():
				if message.who in [one, _group_of(one), s.groups.get(one, s.groups.get(_group_of(one), {})).get("side")]:
					_low.erase(one)
		"revive":
			var up := wounded.keys().filter(func(p): return message.who in [p, _group_of(p), s.groups.get(_group_of(p), {}).get("side")])
			_tell("%s: the wounded get up%s" % [message.who, " (%s)" % ", ".join(up) if not up.is_empty() else ""])
			for p in up:
				wounded.erase(p)
				if groups.has(_group_of(p)):
					groups[_group_of(p)].men += 1
		"collapse":
			_falls_down(message.get("place", ""), message.get("at", _middle(message.place) if message.has("place") else null),
				{"does": {"collapse": message.get("place", message.get("at"))}})
		"surrender":
			if not _gives_up(message.who):
				engine.hear({"m": "failed", "id": message.id, "why": "unknown", "text": "\"%s\" can't do that now." % message.who})
				return
		"end":
			return
		_:
			_tell("%s at %s" % [message.m, _place_text(message)], {"does": {message.m: message.get("place", message.get("at"))}})
			_due.append({"at": t + message.seconds, "message": message})
			return
	engine.hear({"m": "done", "id": message.id})


# Whatever they were doing is over.
func _stops(n: String) -> void:
	_walks.erase(n)
	_hunts.erase(n)
	for d in _due.duplicate():
		if d.message.m == "order" and d.message.group == n:
			_due.erase(d)
			engine.hear({"m": "failed", "id": d.message.id, "why": "replaced"})
	_follows.erase(n)


## What is left of a path from where they are: it begins at the end of the stretch they are nearest to.
static func _rest_of(path: Array, from: Array) -> Array:
	var at := Vector2(from[0], from[1])
	var least := INF
	var next := 0
	for i in path.size() - 1:
		var a := Vector2(path[i][0], path[i][1])
		var on_it := Geometry2D.get_closest_point_to_segment(at, a, Vector2(path[i + 1][0], path[i + 1][1]))
		if at.distance_to(on_it) < least - 0.01:
			least = at.distance_to(on_it)
			next = i if on_it.is_equal_approx(a) else i + 1
	return path.slice(next)


## Groups under way move evenly along their way, so they also pass the places in between.
func _walk() -> void:
	for n in _follows:
		if groups.has(n) and _middle(_follows[n]) != null:
			groups[n].at = _middle(_follows[n]).duplicate()
	for n in _hunts.keys():
		if groups.has(n):
			groups[n].at = _along(_hunts[n].way, _part(_hunts[n]))[0]
		if _part(_hunts[n]) >= 1.0 or not groups.has(n):
			_hunts.erase(n)
	for n in _walks.keys():
		var w: Dictionary = _walks[n]
		var part := _part(w)
		if groups.has(n):
			groups[n].at = _along(w.way, part)[0]
		if part >= 1.0 or not groups.has(n):
			_walks.erase(n)
	for d in _due:
		if not d.has("way") or not groups.has(d.message.group):
			continue
		groups[d.message.group].at = _along(d.way, _part(d))[0]


# Whom the game's AI leads and who has no order goes for the nearest enemies, as in the battle, and stops where the fight begins.
func _hunt() -> void:
	for n in groups:
		var g: Dictionary = groups[n]
		var about: Dictionary = engine.about_group(n)
		if g.men + g.vehicles == 0 or g["in"] != "" or not g.at is Array or about.get("is") != "here" or about.get("owner") != "ai" or about.id != 0 or captured.has(n):
			_hunts.erase(n)
			continue
		var nearest := ""
		var least := INF
		for other in groups:
			if s.groups[other].side == s.groups[n].side or groups[other].men + groups[other].vehicles == 0 or captured.has(other) or not _where(other) is Array or engine.about_group(other).get("is") != "here":
				continue
			var far := _apart(_where(n), _where(other))
			if far < least:
				least = far
				nearest = other
		if nearest == "" or least <= FIGHTS_AT:
			_hunts.erase(n)
			continue
		var to: Array = _where(nearest)
		if _hunts.has(n) and _hunts[n].what == nearest and _apart(_hunts[n].to, to) < FIGHTS_AT * 0.5:
			continue
		var way := _around([_where(n), to], n)
		if way.size() < 2:
			_hunts.erase(n)
			continue
		var long := _length(way)
		way = _along_until(way, maxf(1.0, long - FIGHTS_AT))
		g.at = way[0].duplicate()
		_hunts[n] = {"way": way, "from": t, "at": t + maxf(0.5, _length(way) / _pace(n)), "what": nearest, "to": to.duplicate()}
		if not _hunted.has(n):
			_hunted[n] = true
			_tell("(%s goes for %s)" % [n, nearest], {"hunts": n, "what": nearest})


static func _along_until(way: Array, far: float) -> Array:
	var whole := _length(way)
	var cut: Array = _along(way, clampf(far / maxf(0.001, whole), 0.0, 1.0))
	return way.slice(0, way.size() - cut[1].size()) + [cut[0]]


# How far a way is done, from 0 to 1.
func _part(under_way: Dictionary) -> float:
	return clampf((t - under_way.from) / maxf(0.1, under_way.at - under_way.from), 0.0, 1.0)


## [where one is after this part of a way, the points that are still ahead]
static func _along(way: Array, part: float) -> Array:
	var left := _length(way) * part
	var i := 0
	while i < way.size() - 2 and left > _apart(way[i], way[i + 1]):
		left -= _apart(way[i], way[i + 1])
		i += 1
	if way.size() < 2:
		return [way[0].duplicate(), []]
	var here := clampf(left / maxf(0.001, _apart(way[i], way[i + 1])), 0.0, 1.0)
	return [[lerpf(way[i][0], way[i + 1][0], here), lerpf(way[i][1], way[i + 1][1], here)], way.slice(i + 1)]


func _flies(n: String) -> bool:
	for u: String in s.groups[n].get("units", []):
		var kind := u.get_slice(":", 0)
		if not str(s.get("unit_types", {}).get(kind, {}).get("unit", kind)) in FLYING:
			return false
	return groups[n].vehicles > 0


func _pace(n: String) -> float:
	var wheels: bool = groups[n].vehicles > 0
	if _by_distance:
		return ON_WHEELS_ALL_THE_WAY if wheels else ON_FOOT_ALL_THE_WAY
	return ON_WHEELS if wheels else ON_FOOT


## The same way around whatever is in it, or [] if nothing leads on somewhere.
func _around(way: Array, n: String) -> Array:
	if not find_way.is_valid() or _flies(n) or way.any(func(p: Array) -> bool: return absf(p[0]) > 1e5 or absf(p[1]) > 1e5):
		return way
	var out := [way[0]]
	for i in range(1, way.size()):
		var led: PackedVector2Array = find_way.call(Vector2(way[i - 1][0], way[i - 1][1]), Vector2(way[i][0], way[i][1]), groups[n].vehicles == 0)
		if led.is_empty():
			return []
		for p in led:
			out.append([p.x, p.y])
	return out


static func _length(way: Array) -> float:
	var length := 0.0
	for i in way.size() - 1:
		length += _apart(way[i], way[i + 1])
	return length


static func _apart(a: Array, b: Array) -> float:
	return Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1]))


func _carry_out() -> void:
	for d in _due.duplicate():
		if t < d.at:
			continue
		var m: Dictionary = d.message
		if m.m == "order":
			var g = groups.get(m.group)
			if g == null or (g.men == 0 and g.vehicles == 0):
				_due.erase(d)
				engine.hear({"m": "failed", "id": m.id, "why": "group_gone"})
				continue
			if d.get("again", false):        # the patrol goes on. The way back ends where the path begins
				var length: float = d.at - d.from
				if not d.has("begun") and d.has("way"):          # without one if a dry run put them somewhere
					d.way = d.way.slice(1)
					d["begun"] = true
					if _by_distance:
						length = maxf(LEAST, _length(d.way) / _pace(m.group))
				d.from = d.at
				d.at += length
				continue
			if d.has("look_for") and not _sees_enemy(m.group) and t < d.at + d.look_for:
				continue
			if m["do"] == "hold" and m.has("place") and (s.places[m.place].has("around") or s.places[m.place].has("seen_by")):
				_follows[m.group] = m.place
			match m["do"]:
				"ride":
					if not groups.has(m.vehicle) or groups[m.vehicle].vehicles == 0:
						_due.erase(d)
						engine.hear({"m": "failed", "id": m.id, "why": "no_room"})
						continue
					g["in"] = m.vehicle
				"unload":
					g.at = _where(m.group)
					g["in"] = ""
			if m["do"] == "attack" and m.has("place") and _enemies_at(m.group, m.place):
				continue
		_due.erase(d)
		engine.hear({"m": "done", "id": m.id})


func _enemies_at(n: String, place: String) -> bool:
	return s.sides.keys().any(func(side): return side != s.groups[n].side and side_inside(side, place) > 0)


# --- What a player would see

func _show(m: Dictionary, answers: Dictionary, look_up: Callable) -> void:
	var values: Dictionary = m.get("with", {}).duplicate()
	for n in m.get("names", {}):
		values[n] = look_up.call(m.names[n])
	var words := func(text) -> String: return engine.filled(look_up.call(text), values)
	match m.m:
		"stage":
			_tell("Stage: %s" % m.stage, {"does": {"stage": m.stage}})
		"card":
			_tell("TITLE%s  %s%s" % [_for_whom(m), words.call(m.text), "  /  " + words.call(m.sub) if m.has("sub") else ""], {"card": words.call(m.text)})
		"line":
			_tell("%s%s: \"%s\"" % [words.call(s.people[m.who].name), _for_whom(m), words.call(m.say)], {"line": words.call(m.say), "by": words.call(s.people[m.who].name), "talk": m.talk})
		"ask":
			_tell("QUESTION%s  %s  [%s]" % [_for_whom(m), words.call(m.text), " | ".join(m.choices.map(words))], {"ask": words.call(m.text), "talk": m.talk, "choices": m.choices.map(words), "answer": answers.get(m.talk)})
			if answers.has(m.talk):
				for seat in m.seats:
					engine.hear({"m": "answer", "ask": m.ask, "choice": int(answers[m.talk]), "seat": seat})
		"answered":
			_tell("ANSWER %d, by %s" % [m.choice, m.by], {"answered": m.choice})
		"goal":
			var now := [m.goal, m.state]
			if not now in _shown:
				_shown.append(now)
				_tell("GOAL%s %s: %s" % [_for_whom(m), m.state, words.call(m.text)], {"goal": m.goal, "state": m.state})
		"achievement":
			_tell("ACHIEVEMENT%s  %s%s" % ["" if m["for"] == "everyone" else " for " + m["for"], words.call(m.text), "  /  " + words.call(m.sub) if m.has("sub") else ""], {"does": {"award": m.achievement, "text": words.call(m.text)}})
		"counter":
			var now := [m.counter, m.state]
			_shown = _shown.filter(func(x): return x[0] != m.counter or x[1] == m.state)
			if not now in _shown:
				_shown.append(now)
				_tell("NUMBER%s %s" % [_for_whom(m), "%s: %s" % [words.call(m.text), str(m.have)] if m.state == "open" else m.counter + " isn't shown any more"],
					{"does": {"show": m.counter, "text": words.call(m.text), "like": "time" if m.unit == "seconds" else "count"} if m.state == "open" else {"hide": m.counter}})
		"call":
			var now := ["call " + m.call, m.state]
			if m.state in ["ready", "gone"] and not now in _shown:
				_shown.append(now)
				_tell("CALL%s  %s" % [_for_whom(m), words.call(m.text) if m.state == "ready" else m.call + " is gone"], {"call": words.call(m.get("text", "")), "event": m.call, "state": m.state})
		"mark":
			_tell("MAP%s  \"%s\" at %s" % [_for_whom(m), words.call(m.text), _place_text(m)], {"does": {"mark": words.call(m.text), "place": m.get("place", m.get("at"))}})
		"music":
			var does := {"music": m.music if m.music != "" else "none"}
			for key in ["after", "back"]:
				if m.has(key):
					does[key] = true
			_tell("MUSIC%s  %s%s%s" % [_for_whom(m), does.music, " when the track is over" if m.has("after") else "", ", then back" if m.has("back") else ""], {"does": does})
		"next_track":
			_tell("MUSIC%s  next track" % _for_whom(m), {"does": {"next_track": true}})
		"radio_widget":
			_tell("RADIO%s  %s" % [_for_whom(m), m["is"]], {"does": {"radio_widget": m["is"]}})
		"music_loudness":
			_tell("MUSIC%s  loudness %d%%" % [_for_whom(m), roundi(m.loudness)], {"does": {"music_loudness": m.loudness}})
		"sound":
			var where_ := " at " + _place_text(m) if m.has("place") or m.has("at") else ""
			var does := {"sound": m.sound}
			if where_ != "":
				does["at"] = m.get("place", m.get("at"))
			_tell("SOUND%s  %s%s%s" % [_for_whom(m), m.sound, where_, " in %d s" % roundi(m.starts - m.t) if m.starts > m.t + 0.5 else ""], {"does": does})
		"sound_end":
			_tell("SOUND%s  %s stops" % [_for_whom(m), m.sound if m.sound != "" else "every sound"], {"does": {"stop_sound": m.sound if m.sound != "" else "all"}})
		"look":
			_tell("LOOK%s  %s" % [_for_whom(m), _place_text(m)], {"does": {"look": m.get("place", m.get("at"))}})
		"trouble":
			_tell("TROUBLE in %s: %s" % [m.event, m.text], {"trouble": m.text, "event": m.event})
		"end":
			var won = m.results.find_key("won")
			_tell("END  %s%s%s" % [m.ending, ": " + words.call(m.why) if m.why != "" else "",
				"" if m.results.size() < 2 else "  (nobody has won)" if won == null else "  (%s has won)" % won], {"end": m.ending, "why": words.call(m.why), "winner": won})


# Between two sides it counts who sees what: " for west".
func _for_whom(m: Dictionary) -> String:
	return " for " + m.to if m.to != "everyone" and s.sides.values().filter(func(x): return x.get("led_by") == "players").size() > 1 else ""


# Talks that were never said and lines that nobody could say. A player doesn't see them, so the maker has to.
func _tell_dropped(notes: Array) -> void:
	for note in notes:
		if note.step == "talk" or note.step == "line" and note.text.contains(" is left out"):
			var about := {"dropped": note.event == ""}
			if note.step == "line":       # "<talk> <which line> is left out, because ..."
				var of: PackedStringArray = note.text.split(" ", false, 2)
				var lines: Array = s.talks.get(of[0], {}).get("lines", []) if of.size() > 2 else []
				if of.size() > 2 and int(of[1]) in range(1, lines.size() + 1):
					about = {"unsaid": lines[int(of[1]) - 1].say, "by": s.people.get(lines[int(of[1]) - 1].who, {}).get("name", lines[int(of[1]) - 1].who)}
			_tell("(%s)" % note.text, about)


# What the engine has written down since the last time.
func _new_notes() -> Array:
	var notes: Array = engine.what_happened()
	var i := notes.size()
	while i > 0 and not is_same(notes[i - 1], _last_note):
		i -= 1
	if not notes.is_empty():
		_last_note = notes[-1]
	return notes.slice(i)


static func _place_text(m: Dictionary) -> String:
	return str(m.get("place", "%d, %d" % m.at if m.has("at") else ""))


func _tell(text: String, about := {}) -> void:
	if told.size() < 5000:
		told.append({"t": snappedf(t, 0.1), "text": text})
		_see({"text": text}.merged(about))


func _see(what: Dictionary) -> void:
	# What the plan itself says needn't be said twice, only why it came to nothing.
	if _by_plan and not what.has("protected") and not what.has("away") and not what.has("above"):
		return
	if seen.size() < 5000:
		what["t"] = t
		seen.append(what)


func _compare(report: Dictionary, expect: Dictionary) -> Array:
	var wrong := []
	if expect.has("ending") and report.ending != expect.ending:
		wrong.append("It should end with \"%s\", but %s." % [expect.ending, "it ended with \"%s\"" % report.ending if report.ended else "it hasn't ended"])
	if expect.has("winner") and (not report.ended or report.winner != ("" if expect.winner == "nobody" else expect.winner)):
		wrong.append("\"%s\" should have won, but %s." % [expect.winner, "it hasn't ended" if not report.ended else "it was " + (report.winner if report.winner != "" else "nobody")])
	for n in expect.get("remember", {}):
		if not report.remember.has(n) or not _is_same(report.remember[n], expect.remember[n]):
			wrong.append("\"%s\" should be remembered as %s, and is: %s." % [n, str(expect.remember[n]), str(report.remember.get(n))])
	for n in expect.get("ran", []):
		if report.events.get(n, 0) == 0:
			wrong.append("The event \"%s\" should have run. %s" % [n, _why(n)])
	for n in expect.get("never", []):
		if report.events.get(n, 0) > 0:
			wrong.append("The event \"%s\" shouldn't have run." % n)
	for state in ["done", "failed"]:
		for n in expect.get(state, []):
			if report.goals.get(n) != state:
				wrong.append("The goal \"%s\" should be %s, and is: %s." % [n, state, report.goals.get(n)])
	for n in expect.get("achieved", []):
		if not n in report.achieved:
			wrong.append("The achievement \"%s\" should be earned, and isn't." % n)
	if expect.has("within") and report.seconds > _seconds(expect.within):
		wrong.append("It should be over within %s, and took %d seconds." % [expect.within, report.seconds])
	for x in report.expected:
		if x.result == "failed":
			wrong.append("In the event \"%s\" this was expected and didn't happen: %s" % [x.event, JSON.stringify(x.what)])
	for n in _brought:
		if not report.remember.has(n):
			wrong.append("remember: No campaign with this scenario remembers \"%s\"." % n)
	if above != null:
		wrong.append_array(above.wrong)
	if _not_done:
		wrong.append("Whoever plays this doesn't know the limits of Gods Eye View, so nothing was done from above.")
	if report.stopped != "":
		wrong.append(report.stopped)
	return wrong


# A number is the same whether it was written 3 or 3.0.
static func _is_same(a, b) -> bool:
	return is_equal_approx(a, b) if (a is float or a is int) and (b is float or b is int) else typeof(a) == typeof(b) and a == b


func _why(n: String) -> String:
	var w: Dictionary = engine.why_not(n)
	if w.why != "":
		return w.why
	var missing: Array = w.conditions.filter(func(c): return not c.met)
	return "Missing: " + "; ".join(missing.map(func(c): return "%s%s%s" % ["not " if c["not"] else "", JSON.stringify(c.condition),
		" (there is: %s)" % str(c.have) if c.has("have") else ""])) if not missing.is_empty() else ""


static func _seconds(text: String) -> float:
	return int(text.get_slice(":", 0)) * 60.0 + int(text.get_slice(":", 1))
