extends RefCounted
# The story engine: runs a scenario's events, talks and goals, and decides how it ends. It knows nothing about the game.
# It asks `facts` what is going on, and puts what should happen into two lists: for_game() and for_screens().
# What it says and hears is fixed in docs/messages.md. It expects a scenario from reader.for_play() without errors.
# Everything it has to remember is in `_m`, as plain data, so it can be saved at any moment between two ticks.

const NO_REASON := {"group_gone": "Nobody of them is left.", "stuck": "They got no further.", "no_room": "There was no room for them.", "unknown": "It wasn't possible now."}
const LOOK := 0.25              # seconds between two looks at each condition
const STEPS_IN_MOMENT := 500
const LOOK_AHEAD := 12            # links in a chain of events, beyond which anything counts as possible
const PARTS_AHEAD := 20000       # parts of steps and conditions that one look ahead goes through, then the same
const EVENTS_IN_MOMENT := 256
const WORK_IN_MOMENT := 200000      # conditions, parts of sums and groups looked at, about 0.15 s. One step can ask for more than 500 steps do
const WAITING := 256            # lists of steps that may be under way at once
const OWN_STEP_DEPTH := 8
const ROUNDS := 100             # of one repeat
const WHILE_ROUNDS := 1000
const WHILE_RESTS := 0.25       # seconds from the beginning of one round of a while to the next
const MOST := 1000000.0         # no sum gives more, or less than minus this
const TEXTS := ["note", "card", "mark", "sub", "text", "why", "say", "called"]      # a text may begin with =, and isn't a sum then
const INNER := ["if", "repeat", "each", "while", "let", "return", "break", "aside"]
const WATCHES := 2000           # questions to the game layer, beyond which blanks aren't followed any more
const FOLLOWS := 50000         # how much work it may be to follow blanks, because they can multiply without end
const MOST_MUSIC := 60           # what is kept about the music for those who come later
const LOG := 4000               # entries kept
const BARE := 20.0              # seconds without anybody to lead until others share their men, on a side that `shares`
const COMING := 10.0            # seconds in which everybody comes into the battle, and nobody is told about it
const LATE := 10.0              # a battle line is dropped when it is this late
const LONG_WAIT := 60.0
const LAST_WORDS := 60.0        # the longest wait for steps and talks before the goals end the battle
const WIPED_OUT := 10.0
const RETAKEN := 30.0
const ALL_ASIDE := ["gone", "half", "alive", "men", "vehicles"]      # conditions that count, and take a list or a side as well
const COUNTS := ["men", "vehicles", "men_at_start", "vehicles_at_start", "men_lost", "vehicles_lost"]       # what sums can count
const TOLD := ["text", "sub", "say", "title", "why"]         # texts for players in messages to the screens
const MOST_SOUNDS := 100        # kept for those who come later
const SOUND_OVER := 600.0       # seconds after which a sound that ends by itself is surely over
const IN_THE_EAR := 3.0             # seconds for which `hears` stays true, as long as `shot_at`
const MOST_NOISES := 12             # places of one sound at which it can be heard at once, the newest. Another sound never takes their room
const POINT := 30.0             # radius of a point that is no place, in metres

## Goals for as long as it takes: whoever wins before the time is up has reached them.
const LASTING := ["hold", "survive", "keep_alive"]

var s := {}                     # the scenario
var facts                       # answers group(), inside(), side_inside(), person()
var test := false

var _m := {}                    # everything that is saved
var _game := []
var _screens := []
var _heard := []
var _log := []
var _there := {}            # the scenario without what the host took away. Empty: the host changed nothing
var _lists := {}            # of the scenario: names for several groups
var _seconds := {}              # "2:30" -> 150.0
var _answers := {}              # facts asked since the last lap
var _known := {}                # answers that hold until the game layer says otherwise
var _unanswered := {}
var _dice := RandomNumberGenerator.new()
var _steps := 0                 # in this moment
var _events := 0
var _work := 0
var _walked := {}               # own steps gone through in this round of it, and whether they come to their end
var _ahead := 0                 # parts this look ahead may still go through
var _order_of_events := []
var _led := []                  # the sides that people lead, up to six
var _players := ""              # the first of them: whose goals count if a goal doesn't say
var _events_ := {}              # events and own steps, made ready: sums read, comments out
var _own_steps_ := {}
# An event sleeps until something it asks about has changed, or a time it waits for has come.
var _awake := PackedByteArray() # by place in _order_of_events: 1 if it is looked at, at its next turn
var _due := PackedFloat64Array()      # when it wakes in any case
var _alarms := []               # [when, place] for all of them, in order. Old ones only wake an event for nothing
var _asks := {}                 # "value alarm" -> the places of the events that ask about it
var _sleeps := {}               # number of a run that waits for a condition -> when it wakes in any case
var _run_asks := {}             # number of such a run -> what it asks about
var _runs_that_ask := {}        # the other way round
var _watched := {}              # "group us" -> its number in the list given to facts.watch
var _watches := []              # number -> "group us"
var _to_follow := 0         # what is left of FOLLOWS
var _never_sleep := false       # for the tests, which compare both
var _calls := {}               # event -> its condition "called"
var _once_more := false       # judge for an event that has run before and repeats
var _presume := false          # judge as if the player had just called
var _names_told := {}          # text -> the values that stand in it
var _on_side := {}              # side -> all of its groups
var _comes_again := false       # whether any step sends a group again
var _ours := {}                 # side -> its groups with a seat
var _polled := []               # facts that nobody watches, so events that ask about them are looked at in every lap


## A sum such as "=waves * 2". Its tree comes from format/script.gd, through the checker.
class Sum extends RefCounted:
	var text := ""
	var tree := {}
	func _to_string() -> String:
		return text


func setup(scenario: Dictionary, facts_, start := {}) -> void:
	s = scenario
	facts = facts_
	test = start.get("test", false)
	_game = []
	_screens = []
	_heard = []
	_log = []
	_seconds = {}
	_answers = {}
	_known = {}
	_ours = {}
	_on_side = {}
	_names_told = s.get("told", {}).duplicate()
	_comes_again = false
	_sleeps = {}
	_run_asks = {}
	_runs_that_ask = {}
	_unanswered = {}
	_dice.seed = int(start.get("seed", 1))
	_lists = _part("lists")
	_order_of_events = _part("events").keys()
	_events_ = {}
	_calls = {}
	for n in _order_of_events:
		_events_[n] = _ready_event(s.events[n])
		_find_call(_events_[n].when, n)
	_own_steps_ = {}
	for n in _part("own_steps"):
		_own_steps_[n] = {"do": _ready_steps(s.own_steps[n].do)}
	_sort_by_side()
	_led = _part("sides").keys().filter(func(n): return s.sides[n].get("led_by") == "players")
	if _led.is_empty() and not _part("seats").is_empty():
		_led = [s.seats.values()[0].side]          # nobody leads: a battle to watch
	_players = _led[0] if not _led.is_empty() else ""
	_m = {"t": 0.0, "begun": false, "last": 0.0, "lap": 0.0, "next": 0, "goals_at": 0.0, "stage": "", "values": {}, "remember": {}, "events": {}, "groups": {}, "goals": {},
		"seats": {}, "runs": [], "run": 0, "id": 0, "orders": {}, "queue": [], "speaking": null, "ask": null, "said": {}, "marks": [], "number": 0,
		"expects": [], "verdict": null, "left": {}, "end": null, "stopped": "", "posts": {},
		"falling": {}, "ran_out": {}, "counters": {}, "calls": {}, "called": {}, "pace": 1.0, "music": [], "music_turns": {}, "widget": [], "sounds": [], "sound": 0,
		"live": {"in": {}, "out": {}, "sums": {}, "now": {}, "count": 0}}
	_set_pace(start.get("pace", 1.0))
	_m["achieved"] = {}                  # achievement -> who earned it: "everyone", or sides and seats
	_m["out"] = {}                       # side -> when it was out, with more than two sides that people lead
	for side in _led:
		_m.left[side] = {"led": false, "wiped": -1.0, "quiet": 0.0, "hope": false, "hope_at": -1.0}
	for n in _part("posts"):
		_m.posts[n] = {"holder": "", "out": {}, "hurt": -1.0, "until": 0.0, "stopped": {}}
	var stages: Array = s.get("stages", [])
	_m.stage = start["stage"] if start.get("stage", "") in stages else (stages[0] if not stages.is_empty() else "")
	for n in _part("values"):
		_m["values"][n] = s["values"][n].get("start", _nothing(s["values"][n]))
	for n in s.get("remember", {}):
		_m.remember[n] = s.remember[n].get("start", _nothing(s.remember[n]))
		if start.get("remember", {}).has(n):
			_m.remember[n] = _within(s.remember[n], start.remember[n])
	var chosen := chosen_in(s, start.get("chosen", {}))
	_m["values"].merge(chosen, true)
	for n in _order_of_events:
		_m.events[n] = _new_event(s.events[n])
	for n in _part("groups"):
		var g: Dictionary = s.groups[n]
		_m.groups[n] = _new_group("left_out" if is_left_out(g, chosen) else "waits" if g.get("waits", false) else "here")
	for n in _part("goals"):
		_m.goals[n] = _new_goal()
	var seats: Dictionary = start.get("seats", {})
	for n in _part("seats"):
		_m.seats[n] = seats.get(n, "empty")
	_m["host"] = start.get("host")
	if not _m.seats.values().has("player") and not _m.seats.is_empty():
		_m.seats[_m.seats.keys()[0]] = "player"
	_never_sleep = start.get("never_sleep", false)
	_lay_to_sleep()
	_watch()


## What the players picked inside of their roles, as value -> word. Whatever isn't one of the answers counts as not picked,
## and then the value has its start. The game layer and the dry run ask here as well, so that all three leave out the same groups.
static func chosen_in(scenario: Dictionary, picked: Dictionary) -> Dictionary:
	var out := {}
	for seat in scenario.get("seats", {}).values():
		for choice in seat.get("choices", {}).values():
			var word = picked.get(choice.value)
			out[choice.value] = word if word is String and choice.of.has(word) else scenario["values"][choice.value].start
	if scenario.get("levels") is Dictionary:           # from `for_play` in reader.gd. Empty if there is only one
		var level = picked.get("difficulty")
		out["difficulty"] = level if level is String and scenario.levels.has(level) else "normal"
	return out


## Whether a group isn't in this battle, because something else was picked or because nobody of it is left. `chosen` comes from chosen_in.
static func is_left_out(group: Dictionary, chosen: Dictionary) -> bool:
	if group.has("left_out"):          # everybody in it died in an earlier mission (reader.for_play)
		return true
	var needs: Dictionary = group.get("with", {})
	return needs.keys().any(func(n): return not chosen.get(n) in (needs[n] if needs[n] is Array else [needs[n]]))


# --- Making steps and conditions ready, once

static func _new_event(e: Dictionary) -> Dictionary:
	return {"on": e.get("off", false) != true, "runs": 0, "last": -1.0, "held": -1.0, "dice": {}, "dice_at": -1.0}


static func _new_group(is_: String) -> Dictionary:
	return {"is": is_, "owner": "", "place": "", "order": 0, "went": ""}


static func _new_goal() -> Dictionary:
	return {"state": "waits", "since": 0.0, "held": 0.0, "lost": 0.0, "had": false, "shown": -1, "shown_at": -10.0}


func _sort_by_side() -> void:
	_ours = {}
	_on_side = {}
	for n in _part("sides"):
		_on_side[n] = _part("groups").keys().filter(func(g): return s.groups[g].side == n)


func _ready_event(e: Dictionary) -> Dictionary:
	var out := {"when": _with_paths(_ready(e.when, "")), "do": _ready_steps(e.do)}
	out["fixed"] = _is_fixed(out.when)
	out["rest"] = _time(e.repeat.rest) if e.get("repeat") != null else INF
	out["most"] = int(e.repeat.get("most", 1 << 40)) if e.get("repeat") != null else 1
	out["stays"] = _time(e.get("stays_true", "0:00"))
	out["times"] = _has_times(out.when)
	return out


func _ready_steps(steps: Array) -> Array:
	return steps.map(func(step): return _ready_step(step))


## A step with its sums read. "fixed" means that it is the same each time, "inner" that it steers other steps.
## A comment becomes an empty entry, so that the places of the others stay the same.
func _ready_step(step: Dictionary) -> Dictionary:
	var out := {}
	for key in step:
		if key == "note":
			continue
		if key in ["then", "else", "do", "repeat", "aside"] and step[key] is Array:
			out[key] = _ready_steps(step[key]) if key != "aside" else []
		elif key in ["nearest", "pick", "warn"] and step[key] is String:
			out[key] = _all_in(step[key])
		elif step.has("use") and _part("own_steps").get(step.use, {}).get("blanks", {}).get(key) == "text":
			out[key] = step[key]
		else:
			out[key] = _ready(step[key], key)
			if key in ["if", "while", "wait_until", "expect"]:
				out[key] = _with_paths(out[key])
	_comes_again = _comes_again or step.has("send") and step.has("anew")
	if not out.is_empty():
		if INNER.any(func(k): return out.has(k)):
			out["inner"] = true
			if step.has("if"):
				out["short"] = JSON.stringify(step["if"])
		else:
			out["fixed"] = _is_fixed(out)
			var words := out.keys().filter(func(k): return has_method("_step_" + k))
			out["word"] = words[0] if not words.is_empty() else ""
			if out.fixed and out.word != "":
				out["short"] = _in_short(step, out.word)
	return out


## Notes in every dice condition where it stands, because what was thrown is kept under that name.
static func _with_paths(c: Dictionary, path := "") -> Dictionary:
	for word in ["all", "any"]:
		if c.has(word):
			for i in c[word].size():
				_with_paths(c[word][i], "%s/%d" % [path, i])
	if c.has("not"):
		_with_paths(c["not"], path + "/n")
	if c.has("chance"):
		c["path"] = path
	return c


func _ready(value, key: String):
	if value is String and value.begins_with("=") and not key in TEXTS and s.get("sums", {}).has(value):
		var sum := Sum.new()
		sum.text = value
		sum.tree = s.sums[value]
		return sum
	if value is Dictionary:
		var out := {}
		for k in value:
			if k != "note":
				out[k] = _ready(value[k], k)
		return out
	if value is Array:
		return value.map(func(x): return _ready(x, key))
	return value


static func _is_fixed(value) -> bool:
	if value is Dictionary:
		return value.values().all(_is_fixed)
	if value is Array:
		return value.all(_is_fixed)
	return not value is Sum and not (value is String and value.begins_with("$"))


## From the game layer or the screens. Kept until the next tick.
func hear(message: Dictionary) -> void:
	if message.get("m") == "changed":
		var i = message.get("watch")
		if (i is int or i is float) and i >= 0 and i < _watches.size():
			_known.erase(_watches[int(i)])
			_wake(_watches[int(i)])
		return
	if _heard.size() < 1000:
		_heard.append(message)


func tick(seconds: float) -> void:
	if _m.is_empty() or _m.end != null:
		_heard.clear()
		return
	_m.t = snappedf(_m.t + maxf(seconds, 0.0), 0.000001)
	_steps = 0
	_events = 0
	_work = 0
	if not _m.begun:
		_begin()
	for message in _heard:
		_take(message)
	_heard.clear()
	_count_down()
	_talks()
	_carry_on()
	_look_around()
	_told_again()
	if test:
		_expectations()


func for_game() -> Array:
	var list := _game
	_game = []
	return list


func for_screens() -> Array:
	var list := _screens
	_screens = []
	return list


## Call this when the battle is over for good. Engine and game layer hold each other, and would never be freed.
func let_go() -> void:
	facts = null


func ended() -> bool:
	return _m.get("end") != null


func seat_is_taken(seat: String) -> bool:
	return _m.get("seats", {}).get(seat) == "player"


## Everything an empty screen needs to show the present state.
func picture() -> Array:
	var list := []
	if _m.stage != "":
		list.append({"m": "stage", "t": _m.t, "to": "everyone", "stage": _m.stage})
	for n in _m.goals:
		if not _m.goals[n].state in ["waits", "gone"]:
			list.append(_goal_message(n))
	for n in _m.counters:
		list.append(_counter_message(n))
	for n in _m.calls:
		list.append(_m.calls[n].duplicate(true))
	list.append_array(_m.marks.duplicate(true))
	# In the order in which it was asked. Whoever comes later goes through it, and is at the same track then.
	for playing in _m.music:
		list.append(playing.merged({"gone": snappedf(maxf(_m.t - playing.get("t", _m.t), 0.0), 0.01)}, true))
	list.append_array(_m.get("widget", []).duplicate(true))
	for one in _m.sounds:
		if not _is_long_over(one):
			list.append(one.duplicate(true))
			for to in one.get("hushed", []):
				list.append({"m": "sound_end", "t": _m.t, "to": to, "sound": one.sound, "n": one.n, "fade": 0.0})
	if _m.speaking != null and _m.speaking.has("shown"):
		var line: Dictionary = _m.speaking.shown.duplicate(true)
		line["seconds"] = maxf(0.0, _m.speaking.until - _m.t)
		line["gone"] = snappedf(maxf(0.0, _m.speaking.shown.seconds - line.seconds), 0.01)
		list.append(line)
	if _m.ask != null:
		list.append(_m.ask.shown.duplicate(true))
	if _m.end != null:
		list.append(_m.end.duplicate(true))
	return list


## Every time is compared with a little room, because JSON gives a number back a hair different.
func save() -> Dictionary:
	var all := _m.duplicate(true)
	all["dice"] = [str(_dice.seed), str(_dice.state)]
	all["log"] = _log.slice(-200)
	all["heard"] = _heard.duplicate(true)
	all["screens"] = _screens.duplicate(true)
	return all


## Whether this looks like something that `save` gave. A file on the disk can hold anything.
func is_whole(saved: Dictionary) -> bool:
	var kinds := {TYPE_INT: TYPE_FLOAT}
	for key in _m:
		var had := typeof(_m[key])
		var has := typeof(saved.get(key))
		# What is empty now may be filled in the save, and the other way round.
		if saved.has(key) and _m[key] != null and saved[key] != null and kinds.get(had, had) != kinds.get(has, has):
			return false
	for key in ["values", "events", "groups", "goals", "seats", "posts", "left"]:
		for n in saved.get(key, {}):
			if _m[key].has(n) and (_m[key][n] is Dictionary) != (saved[key][n] is Dictionary):
				return false
			if _m[key].get(n) is Dictionary and not saved[key][n].has_all(_m[key][n].keys()):
				return false
	return saved.get("dice") is Array and saved.dice.size() == 2 and saved.dice.all(func(x): return x is String) \
		and ["log", "heard", "screens"].all(func(key): return saved.get(key) is Array and saved[key].all(func(x): return x is Dictionary)) \
		and saved.get("orders", {}).values().all(func(x): return x is Dictionary) \
		and saved.get("runs", []).all(func(x): return x is Dictionary)


## After setup() with the same scenario. Orders under way are given again with their old ids.
## `who_is_here`: the seats stay as setup() was told, because others may play now than when it was saved. Without it they are as saved.
func load_state(saved: Dictionary, who_is_here := false) -> void:
	var all := saved.duplicate(true)
	var others: bool = who_is_here and all.seats != _m.seats
	if who_is_here:
		all["seats"] = _m.seats
		all["host"] = _m.host
	_dice.seed = int(all.dice[0])
	_dice.state = int(all.dice[1])
	_log = all.log
	# What was heard since setup() is about those who are here now. What was still waiting in the save may be about others.
	var over := ["pace", "seat", "answer", "call", "skip"] if who_is_here else ["pace"]
	_heard = all.heard.filter(func(message): return not message.get("m") in over) + _heard
	_screens = all.screens
	for key in ["dice", "log", "heard", "screens"]:
		all.erase(key)
	all["pace"] = _pace()            # what the player wants now, not what they wanted then
	_live_again(all.get("live", {}))
	# A newer version of the scenario may have more entries than the save.
	for key in _m:
		if not all.has(key):
			all[key] = _m[key]
		elif key in ["values", "remember", "events", "groups", "goals", "seats", "posts", "left"]:
			for n in all[key].keys():
				if not _m[key].has(n):
					all[key].erase(n)
			all[key].merge(_m[key])
	_m = _whole(all)
	_m.runs = _m.runs.filter(func(run): return _events_.has(run.event))
	# The host may have taken a talk away while it was said or waited for its turn. The save doesn't know its lines any more.
	_m.queue = _m.queue.filter(func(q): return _part("talks").has(q.talk))
	for key in ["speaking", "ask"]:
		if _m[key] != null and not _part("talks").has(_m[key].talk):
			_m[key] = null
	_answers.clear()
	_known.clear()
	_run_asks.clear()
	_runs_that_ask.clear()
	_sleeps.clear()
	_wake_all()
	_game = []
	# An order whose answer was already on its way when it was saved has been carried out.
	var answered := {}
	for message in _heard:
		if message.get("m") in ["done", "failed"]:
			answered[int(message.get("id", 0))] = true
	for id in _m.orders:
		if not answered.has(int(id)):
			_game.append(_m.orders[id].duplicate(true))
	if others:
		_seats_are_new()


# Everybody gets the men of the role they have now, and nobody waits for an answer of somebody who isn't here. Nobody is told about
# those who are missing: they didn't leave this battle.
func _seats_are_new() -> void:
	for n in _m.groups:
		if _seat_of_group(n) != "" and _m.groups[n].owner == "player" and _m.groups[n]["is"] == "here":
			_give_to_player(n)
	if _m.ask != null:
		_m.ask.shown["seats"] = _asked_seats(_m.ask.shown.to)
		_count_votes(false)


# JSON makes 2.0 of every 2, and the numbers of orders and lines have to stay whole.
static func _whole(value):
	if value is float and value == floorf(value) and absf(value) < 1e15:
		return int(value)
	if value is Dictionary:
		for key in value:
			value[key] = _whole(value[key])
	elif value is Array:
		for i in value.size():
			value[i] = _whole(value[i])
	return value


func what_happened() -> Array:
	return _log


# --- What the others say

func _take(message: Dictionary) -> void:
	match message.get("m"):
		"placed":
			for n in message.get("missing", []):
				_note("", "", "The group \"%s\" couldn't be placed in full." % str(n))
		"done", "failed":
			_order_is_over(str(int(message.get("id", 0))), message)
		"seat":
			if _m.seats.has(message.get("seat")) and message.get("state") in ["player", "empty"]:
				var before: String = _m.seats[message.seat]
				_m.seats[message.seat] = message.state
				if before != message.state:
					_tell_of_seat(message.seat)
				_wake("seats")
				_note("", "", "The seat \"%s\" is now %s." % [message.seat, "taken" if message.state == "player" else "empty"])
				for g in _m.groups:
					if _seat_of_group(g) != "" and _m.groups[g].owner == "player" and _m.groups[g]["is"] == "here":
						_give_to_player(g)
				# Whoever left can't answer any more, so nobody waits for them.
				if _m.ask != null and not _m.ask.votes.is_empty():
					_count_votes(false)
		"taken":
			_taken(str(message.get("group", "")))
		"lent":
			if _m.groups.has(message.get("group")):
				_m.groups[message.group]["lent"] = true
		"pace":
			_set_pace(message.get("times"))
		"answer":
			_answer(message)
		"call":
			_call(message)
		"skip":
			var now = _m.speaking
			if now != null and message.get("talk") == now.talk and int(message.get("line", 0)) == now.line and _m.seats.values().count("player") <= 1:
				now.until = _m.t
				now["cut"] = true
		_:
			_once("message " + str(message.get("m")), "A message that the engine doesn't know: %s" % str(message.get("m")))


## Who leads a group and what it is doing, for those who give orders by hand: `is`, `owner`, `id` (of its order), `went`, and
## `order`, the one under way as in the scenario, or {}. Whoever has got to where they hold goes on holding: that is `holds`.
func about_group(n: String) -> Dictionary:
	var state: Dictionary = _m.groups.get(n, {})
	if state.is_empty():
		return {}
	var busy: bool = state["is"] == "here" and int(state.order) > 0 and state.went == ""
	return {"is": state["is"], "owner": state.owner, "seat": _seat_of_group(n), "id": int(state.order), "went": state.went, "order": state.get("current", {}).duplicate(true) if busy else {},
		"holds": state.current.duplicate(true) if state["is"] == "here" and state.owner == "story" and state.went == "done" and state.get("current", {}).get("do") == "hold" else {},
		"players": state.get("players", s.groups[n].get("players"))}


## Where the open goals are: `side` it belongs to, and `place` or `group`.
func open_aims() -> Array:
	var out := []
	for n in _m.goals:
		var g: Dictionary = s.goals[n]
		if _m.goals[n].state == "open" and (g.has("place") or g.get("do") == "destroy" and g.has("group")):
			out.append({"goal": n, "side": _side_of_goal(n), "do": g["do"]}.merged({"place": g.place} if g.has("place") else {"group": g.group}))
	return out


# A player gave a group an order of their own, so it is theirs now. That isn't the end of a story's order: they
# neither arrived nor gave up.
func _taken(n: String) -> void:
	if not _m.groups.has(n) or _m.groups[n]["is"] != "here":
		return
	var state: Dictionary = _m.groups[n]
	_note("", "", "A player leads \"%s\" now." % n)
	state.owner = "player"
	state.erase("lent")
	state["aim"] = ""
	state.order = 0
	state.went = ""
	state["current"] = {}
	_m.left[_own_side(s.groups[n].side)].led = true
	_wake("group " + n)


func _order_is_over(id: String, message: Dictionary) -> void:
	if not _m.orders.has(id):
		return
	var order: Dictionary = _m.orders[id]
	_m.orders.erase(id)
	var good: bool = message.m == "done"
	var n: String = order.get("group", "")
	if not good and message.get("why") != "replaced":
		var why := str(message.get("why", ""))
		var text := str(message.get("text", ""))
		_note("", order.m, "\"%s\" couldn't do this: %s" % [n if n != "" else order.get("place", ""), text if text != "" else NO_REASON.get(why, why if why != "" else "no reason given")])
	if order.m == "send":
		if _m.groups[n]["is"] != "comes" or int(_m.groups[n].get("sent", int(id))) != int(id):        # removed on the way
			return
		_m.groups[n]["is"] = "here" if good else "lost"
		_forget(n)
		if good:
			_settle(n)
	elif order.m == "warn":
		if good:
			_m.groups[n]["warned"] = true
			_wake("warned " + n)
	elif order.m == "put":
		if good and _m.groups[n].order < int(id):        # no newer order. Where they had arrived they aren't any more
			_m.groups[n].order = 0
			_m.groups[n].went = ""
			_wake("group " + n)
	elif order.m == "order":
		if _m.groups[n].order == int(id) and (message.get("why") == "replaced" or _m.groups[n]["is"] != "here"):
			_m.groups[n].order = 0           # somebody else leads them now, or they were taken away: they didn't give up
			_wake("group " + n)
		elif _m.groups[n].order == int(id):
			_m.groups[n].went = ("stopped" if order["do"] == "stop" else "done") if good else "failed"       # a stop is no arrival
			_wake("group " + n)
		for run in _m.runs:
			if run.wait != null and run.wait.has("as") and int(run.wait.n) == int(id):
				run.stack.back().fill[run.wait["as"]] = good


# --- The beginning

func _begin() -> void:
	_m.begun = true
	if _m.stage != "":
		_show({"m": "stage", "stage": _m.stage})
	for n in _part("music"):
		if music_for(s, n, "battle"):
			_keep_music({"m": "music", "to": "everyone", "music": n, "fade": 0.0})
			break
	for n in _part("sounds"):
		if begins_at(s.sounds[n], "battle"):
			_play_sound({"sound": n})
	for n in _m.groups:
		if _m.groups[n]["is"] == "here":
			_settle(n)
	for n in _m.goals:
		var g: Dictionary = s.goals[n]
		if not g.has("after") and g.get("waits", false) != true:
			_open(n)
	_posts()


## Owner and first order of a group that has just come onto the field.
func _settle(n: String) -> void:
	var g: Dictionary = s.groups[n]
	var side: String = s.sides[g.side].get("led_by", "ai")
	var owner: String = g.get("owner", "player" if g.has("seat") else ("ai" if side == "ai" else "story"))
	if owner == "player":
		_give_to_player(n)
	else:
		_own(n, owner)
	if g.has("order") and _m.groups[n]["is"] == "here":
		_command(n, _fill(_ready(g.order, "order"), {}))


func _own(n: String, who: String, place = "", seat := "", lend := false) -> void:
	if who == "player" and _side_is_out(s.groups[n].side):
		who = "ai"
		seat = ""
	_m.groups[n].owner = who
	_m.groups[n]["aim"] = place
	if who == "player":
		_m.groups[n].erase("lent")
		_m.left[_own_side(s.groups[n].side)].led = true
	var message := {"m": "owner", "group": n, "who": who}
	if place is Array or place != "":
		_put_place(message, place)
	if seat != "":
		message["seat"] = seat
	if lend:                               # its player may take it back with an order
		_m.groups[n]["lent"] = true
		message["lent"] = true
	_order(message)


# To the player of its seat, or whoever stands in for an empty one.
func _give_to_player(n: String) -> void:
	var seat := _who_has(_seat_of_group(n))
	if _side_is_out(s.groups[n].side):
		_own(n, "ai")
		return
	if seat == "leave_out" and not s.seats.has(seat):
		_note("", "", "Nobody has the seat \"%s\", so \"%s\" is left out." % [_seat_of_group(n), n])
		_remove(n)
		return
	if seat == "" and _seat_of_group(n) == "" and _players_may(n):
		_own(n, "player")                  # nobody's in particular, so everybody's on this side
	elif seat == "":
		_own(n, "ai")
		_m.groups[n].owner = "player"      # goes back to the player when someone takes the seat
	else:
		_own(n, "player", "", seat)


# Who plays for this seat: itself, or whoever stands in for an empty one. "" for nobody, "leave_out" if it says so.
func _who_has(seat: String) -> String:
	var seen := {}
	while seat != "" and _m.seats.get(seat) != "player":
		seen[seat] = true
		var next: String = s.seats[seat].get("if_empty", "")
		if next == "leave_out":
			return next
		if next == "" or seen.has(next):       # two that stand in for each other, and somebody else plays
			next = _with_fewest_groups(s.seats[seat].side)
		seat = "" if next == "" or next == "ai" or seen.has(next) else next
	return seat


# The player on this side who has the least to look after already, by the groups of their own role. "" without a player.
func _with_fewest_groups(side: String) -> String:
	var out := ""
	var fewest := INF
	for seat in _m.seats:
		if _m.seats[seat] == "player" and s.seats[seat].side == side:
			var count: int = s.groups.values().filter(func(g): return g.get("seat") == seat).size()
			if count < fewest:
				fewest = count
				out = seat
	return out


# On a side that `shares`, whoever has nobody left while the others fight on gets a group: first one that the AI leads for
# an empty seat, or else one from the player with the most. Everybody keeps their last one, and the people of the story.
func _share_men() -> void:
	if _m.t < _m.get("share_at", COMING):
		return
	_m["share_at"] = _m.t + 2.0
	for side in s.sides:
		if s.sides[side].get("shares") != true or _playing(side) == 0 or _side_is_out(side):
			continue
		var with := {}                     # who leads them now, "" for the AI -> groups with somebody left
		var had := {}
		for n in _m.groups:
			var seat := _seat_of_group(n)
			if seat == "" or s.groups[n].side != side:
				continue
			var who := _who_has(seat)
			if _m.groups[n]["is"] == "here" and (_group(n) == null or _strength(n) > 0):
				if _m.groups[n].owner == "player":
					with[who] = with.get(who, []) + [n]
				else:
					had.erase(who)             # the story has them for a moment, so they aren't lost
					with[who] = with.get(who, [])
			elif _m.groups[n]["is"] in ["here", "comes"]:
				had[who] = true
		var bare: Dictionary = _m.get_or_add("bare", {})
		for seat in _m.seats:
			if s.seats[seat].side != side:
				continue
			if _m.seats[seat] != "player" or with.has(seat) or not had.has(seat):
				bare.erase(seat)
			elif not bare.has(seat):
				bare[seat] = _m.t
			elif _m.t - bare[seat] >= BARE:
				var from := ""
				var some: Array = _to_share(with.get("", []))
				if some.is_empty():
					for other in with:
						if with[other].size() > 1 and not _to_share(with[other]).is_empty() and with[other].size() > with.get(from, []).size():
							from = other
							some = _to_share(with[other])
				if some.is_empty():
					continue
				bare.erase(seat)
				var n: String = some.back()
				with[from].erase(n)
				with[seat] = [n]
				_m.groups[n]["seat"] = seat
				_give_to_player(n)
				_note("", "", "The seat \"%s\" has nobody left, so it gets \"%s\"." % [seat, n])
				_show({"m": "card", "text": "%s has nobody left" % "{_who}", "sub": "Some of %s's men listen to them now." % "{_other}" if from != "" else "Some of the AI's men listen to them now.",
					"names": _seat_names(seat, from), "seconds": 6.0 * _pace(), "to": side})


func _to_share(groups: Array) -> Array:
	return groups.filter(func(n): return not s.groups[n].has("people"))


# What stands for `{_who}` and `{_other}` in our own sentences about seats. A name can be the key of a text ("@mill.left"), which
# every screen looks up in its own language. No value of a scenario can be called like that, because their names begin with a letter.
func _seat_names(who: String, other := "") -> Dictionary:
	var out := {"_who": s.seats[who].get("name", who)}
	if other != "":
		out["_other"] = s.seats[other].get("name", other)
	return out


# Somebody left in the middle, or came back: the others on that side hear who leads those men now.
func _tell_of_seat(seat: String) -> void:
	var side: String = s.seats[seat].side
	if _m.end != null or _m.t < COMING or _playing(side) == 0 or _side_is_out(side):
		return                             # at the start everybody comes in one after the other
	var who: String = s.seats[seat].get("name", seat)
	var message := {"m": "card", "text": "%s has left the battle" % "{_who}", "sub": "The AI leads their men now.", "names": _seat_names(seat), "seconds": 6.0 * _pace(), "to": side}
	if _m.seats[seat] == "player":
		message.text = "%s is back in the battle" % "{_who}"
		message.sub = "They lead their own men again."
		# Who has just come in needs something else first: who they are here, and what to do.
		var about = s.seats[seat].get("about", "")
		_show(message.merged({"to": seat, "text": who, "sub": about[0] if about is Array and not about.is_empty() else about if about is String else "", "seconds": 9.0 * _pace()}, true))
		for other in _m.seats:
			if other != seat and _m.seats[other] == "player" and s.seats[other].side == side:
				_show(message.merged({"to": other}, true))
		return
	else:
		var next := _who_has(seat)
		if next == "leave_out":
			message.sub = "Their men leave with them."
		elif s.seats.has(next):
			message.sub = "Their men listen to %s now." % "{_other}"
			message.names = _seat_names(seat, next)
	_show(message)


# Whom something for this seat, side or everyone reaches. Whoever leads the men of an empty seat also hears and
# decides what is meant for it.
func _ears(to: String) -> String:
	if not _part("seats").has(to):
		return to
	var seat := _who_has(to)
	return seat if _m.seats.has(seat) else to


# Whose a group is: what a step said last, or else the scenario.
func _seat_of_group(n: String) -> String:
	return _m.groups[n].get("seat", s.groups[n].get("seat", ""))


# Whether players may lead this group although it says nothing about whose it is.
func _players_may(n: String) -> bool:
	return _m.groups[n].get("players", s.groups[n].get("players")) == true and s.sides[s.groups[n].side].get("led_by") == "players"


# --- Orders to the game layer

func _order(message: Dictionary) -> int:
	_m.id += 1
	message["id"] = _m.id
	message["t"] = snappedf(_m.t, 0.01)
	if message.m != "end":
		_m.orders[str(_m.id)] = message
	_game.append(message.duplicate(true))
	return _m.id


## Gives an order. The id, or 0 if there is nobody to give it to.
func _command(n: String, o: Dictionary) -> int:
	var state: Dictionary = _m.groups[n]
	if state["is"] != "here" or _strength(n) == 0:
		_note("", "order", "\"%s\" %s, so the order does nothing." % [n, "isn't on the field" if state["is"] != "here" else "has nobody left"])
		state.order = 0
		state.went = "failed"
		state["in_vain"] = state["is"] != "waits"        # whoever only waits may still come
		_wake("group " + n)
		return 0
	state.erase("in_vain")
	var message := {"m": "order", "group": n, "do": o.do}
	for key in ["along", "vehicle", "forced", "spread", "rounds", "quiet"]:
		if o.has(key):
			message[key] = o[key]
	if o.has("place"):
		_put_place(message, o.place)
	if o.do == "search":
		message["seconds"] = _time(o.get("for", "0:45"))
	if o.do != "stop" or state.get("current", {}).get("do") != "stop":        # twice "stop" still leads back to what was before
		state["before"] = state.get("current", {})
	state["current"] = {}
	for key in ["do", "place", "along", "vehicle", "forced", "spread", "rounds", "for", "quiet"]:
		if o.has(key):
			state.current[key] = o[key]
	state.went = ""
	state.order = _order(message)
	_wake("group " + n)
	return state.order


## A place by its name, or a point such as "$seen_at": [x, z], or [x, z, radius] from the host.
static func _put_place(message: Dictionary, place) -> void:
	if place is Array:
		message["at"] = place.slice(0, 2)
		message["radius"] = place[2] if place.size() > 2 else POINT
	else:
		message["place"] = place


func _remove(n: String) -> void:
	if _m.groups[n]["is"] in ["here", "comes"]:
		_order({"m": "remove", "group": n})
	if _m.groups[n]["is"] == "here":
		_m.groups[n]["fell"] = [_lost([n], "men"), _lost([n], "vehicles")]
	_m.groups[n]["is"] = "removed"
	_forget(n)


# --- Events and their steps

func _look_around() -> void:
	# The look is spread over a lap, so that no single tick carries all of it.
	if _m.end != null:
		return
	var share := ceili(_order_of_events.size() * _tick_share() - 0.0001)
	if _m.next > _order_of_events.size():
		if _m.t < _m.lap - 0.001:
			return
		_m.next = 0
	if _m.next == 0:
		_m.lap = _m.t + LOOK
		_live_over()
		_forget()
		_goals()
		if _m.end != null:
			return
		_offer_calls()
		_long_waits()
		_share_men()
		_posts()
		_m.next = 1
	while not _alarms.is_empty() and _m.t >= _alarms[0][0] - 0.002:
		var i: int = _alarms.pop_front()[1]
		_awake[i] = 1
		_due[i] = INF                    # it may be a moment too early, and then needs a new one
	var to := mini(_m.next - 1 + maxi(share, 0), _order_of_events.size())
	while _m.next <= to and _m.end == null and _m.stopped == "":
		var i := _awake.find(1, _m.next - 1)
		if i < 0 or i >= to:
			_m.next = to + 1
			break
		_m.next = i + 2
		if not _never_sleep:
			_awake[i] = 0
		_look(_order_of_events[i])
		_m.called.erase(_order_of_events[i])      # a call counts once, also if something else kept the event from running
		var next := _next_time(_order_of_events[i])
		if next <= _m.t:
			_awake[i] = 1
		elif next != _due[i]:
			_due[i] = next
			if next < INF:
				_alarms.insert(_alarms.bsearch([next, i]), [next, i])
	if _m.stopped != "":
		_m.next = _order_of_events.size() + 1


func _tick_share() -> float:
	var passed: float = clampf(_m.t - _m.last, 0.0, LOOK)
	_m.last = _m.t
	return passed / LOOK if passed > 0.0 else 1.0


func _look(n: String) -> void:
	var state: Dictionary = _m.events[n]
	if not _listens(n):
		state.held = -1.0
		return
	if not state.dice.is_empty() and _m.t - state.dice_at >= _events_[n].rest - 0.001:
		state.dice = {}
	_once_more = state.runs > 0
	var met := _is(_when_of(n), state)
	_once_more = false
	if _too_much(n):
		return
	if not met:
		state.held = -1.0
		return
	if state.held < 0.0:
		state.held = _m.t
	if _m.t - state.held < _events_[n].stays - 0.001:
		return
	_events += 1
	if _events > EVENTS_IN_MOMENT:
		_stop(n, "Too many events ran in one moment.")
		return
	_once_more = state.runs > 0                  # the same question as above, or a group that is no more counts again
	var cause := _cause(_when_of(n), state)      # with the dice as they were thrown
	_once_more = false
	state.runs += 1
	state.last = _m.t
	_wake("event " + n)
	state.held = -1.0
	state.dice = {}
	_note(n, "", "runs" if state.runs == 1 else "runs again (%d)" % state.runs)
	_log[-1]["run"] = state.runs
	_begin_run(n, [{"own": "", "in": [], "pc": 0, "fill": cause}])


func _when_of(n: String) -> Dictionary:
	return _events_[n].when if _events_[n].fixed else _fill(_events_[n].when, {})


func _listens(n: String) -> bool:
	var state: Dictionary = _m.events[n]
	if not state.on or _m.stopped != "":
		return false
	if state.runs > 0 and (state.runs >= _events_[n].most or _m.t - state.last < _events_[n].rest - 0.001 or _is_under_way(n)):
		return false
	return not s.events[n].has("stage") or s.events[n].stage == _m.stage


## Whether steps of this event still run. A repeating event doesn't begin again before they are through.
func _is_under_way(n: String) -> bool:
	return _m.runs.any(func(run): return run.event == n)


## Why an event isn't listening now, or "".
func _why_deaf(n: String) -> String:
	var e: Dictionary = s.events[n]
	var state: Dictionary = _m.events[n]
	if _m.stopped != "":
		return "All events are stopped: %s" % _m.stopped
	if not state.on:
		return "It is turned off."
	var repeat = e.get("repeat")
	if state.runs > 0:
		if repeat == null:
			return "It has run, and doesn't repeat."
		if repeat.has("most") and state.runs >= int(repeat.most):
			return "It has run %d times, the most it may." % state.runs
		if _m.t - state.last < _time(repeat.rest) - 0.001:
			return "It rests for another %d seconds." % ceili(_time(repeat.rest) - (_m.t - state.last))
		if _is_under_way(n):
			return "Its last run isn't through yet."
	if e.has("stage") and e.stage != _m.stage:
		return "It listens in the stage \"%s\", and this is \"%s\"." % [e.stage, _m.stage]
	return ""


func _begin_run(event: String, stack: Array) -> void:
	if _m.stopped != "":
		return
	if _m.runs.size() >= WAITING:
		_stop(event, "Too many lists of steps are under way at once.")
		return
	_m.run += 1
	var run := {"n": _m.run, "event": event, "began": _m.t, "stack": stack, "wait": null, "dice": {}}
	_m.runs.append(run)
	_go(run)
	if run.stack.is_empty():
		_m.runs.erase(run)


func _carry_on() -> void:
	for run in _m.runs.duplicate():
		if _m.end != null or _m.stopped != "":
			return
		if run.stack.is_empty():         # ended by another one in this round
			continue
		if _m.t < _sleeps.get(run.n, 0.0) - 0.002:
			continue
		var may := _may_go_on(run)
		if _too_much(run.event):
			continue
		if may:
			_wait_is_over(run)
			run.wait = null
			_go(run)
		if run.stack.is_empty():
			_m.runs.erase(run)
			if s.events.get(run.event, {}).has("repeat"):
				_wake("event " + run.event)      # it may begin again


func _may_go_on(run: Dictionary) -> bool:
	var w = run.wait
	if w == null:
		return true
	if w.has("until") and _m.t >= w.until - 0.001:
		if w["for"] != "time":
			_note(run.event, "", "doesn't wait any longer")
		return true
	match w["for"]:
		"talk":
			return not _talk_is_open(int(w.n))
		"order":
			return not _m.orders.has(str(int(w.n)))
		"condition":
			return _has_come_true(run)
	return false


## Whether what a run waits for is true now. If not, it sleeps like an event, until something it asks about has changed.
func _has_come_true(run: Dictionary) -> bool:
	var frame: Dictionary = run.stack.back()
	var step := _filled_at(run.event, frame, frame.pc - 1)
	if not step.has("wait_until") or _is(step.wait_until, run):
		return true
	if _never_sleep:
		return false
	if not _run_asks.has(run.n):
		var about := {}
		_asked_by(_list_of(run.event, frame)[int(frame.pc) - 1].wait_until, about, frame.fill)
		if about.keys().any(func(key): return _is_fact(key) and not _watched.has(key)):
			about["lap"] = true
		_run_asks[run.n] = about.keys()
		for key in about:
			if not _runs_that_ask.has(key):
				_runs_that_ask[key] = {}
			_runs_that_ask[key][run.n] = true
	_sleeps[run.n] = _next_after(step.wait_until, run.wait.get("until", INF))
	return false


func _wait_is_over(run: Dictionary) -> void:
	_sleeps.erase(run.n)
	for key in _run_asks.get(run.n, []):
		_runs_that_ask[key].erase(run.n)
	_run_asks.erase(run.n)


## Says once for each run of a repeating event that it waits without an end, because the event can't begin again meanwhile.
func _long_waits() -> void:
	for run in _m.runs:
		if run.wait == null or run.wait["for"] != "condition" or run.wait.has("until") or run.has("told"):
			continue
		if _m.t - run.began >= LONG_WAIT - 0.001 and s.events.get(run.event, {}).has("repeat"):
			run["told"] = true
			_note(run.event, "wait_until", "It still waits after a minute, and the event can't run again before that is over. \"give_up\" would end it.")


# The list that a frame goes through. Its way there is kept as numbers and names, so that it can be saved: [[2, "then"], [0, "do"]].
func _list_of(event: String, frame: Dictionary) -> Array:
	var from: Dictionary = _events_ if frame.own == "" else _own_steps_
	var list = from.get(event if frame.own == "" else frame.own, {}).get("do", [])
	for way in frame.get("in", []):
		if int(way[0]) >= list.size() or not list[int(way[0])].get(way[1]) is Array:
			return []                    # the scenario was changed since it was saved
		list = list[int(way[0])][way[1]]
	return list


func _filled_at(event: String, frame: Dictionary, at: int, only := []) -> Dictionary:
	var list := _list_of(event, frame)
	if at < 0 or at >= list.size():
		return {}
	var step: Dictionary = list[at]
	if not only.is_empty():              # not the steps inside of it
		step = {}
		for key in only:
			if list[at].has(key):
				step[key] = list[at][key]
	return step if step.get("fixed", false) else _fill(step, frame.fill)


# Runs the steps until one has to be waited for.
func _go(run: Dictionary) -> void:
	while not run.stack.is_empty() and run.wait == null and _m.end == null and _m.stopped == "":
		var frame: Dictionary = run.stack.back()
		var list := _list_of(run.event, frame)
		if frame.has("one") and frame.pc > frame.one:
			run.stack.pop_back()
			continue
		_steps += 1
		if _steps > STEPS_IN_MOMENT:
			_stop(run.event, "Too many steps in one moment.")
			run.stack = []
			return
		if _too_much(run.event):
			run.stack = []
			return
		if frame.pc >= list.size():
			if not _next_round(run, frame):
				run.stack.pop_back()
			continue
		var step: Dictionary = list[int(frame.pc)]
		if step.is_empty():
			frame.pc += 1
			continue
		if step.get("meanwhile", false) and not frame.has("one"):
			var copy: Array = [frame.duplicate(true)]
			for key in ["times", "list", "while", "round", "began", "as"]:
				copy[0].erase(key)
			copy[0]["one"] = frame.pc
			frame.pc += 1
			_begin_run(run.event, copy)
			continue
		frame.pc += 1
		if step.has("inner"):
			_steer(run, frame, step)
		else:
			var full: Dictionary = step if step.fixed else _fill(step, frame.fill)
			if _too_much(run.event):
				run.stack = []
				return
			_do(run, full, step.fixed)


## If, repeats and results. They begin a list inside of the list, or leave one.
func _steer(run: Dictionary, frame: Dictionary, step: Dictionary) -> void:
	var at: int = frame.pc - 1
	if step.has("if"):
		run.dice = {}
		var yes := _is(_fill(step["if"], frame.fill), run)
		_note(run.event, "if", step.short + (": yes" if yes else ": no"))
		if step.has("then" if yes else "else"):
			_go_into(run, frame, at, "then" if yes else "else", {})
	elif step.has("repeat"):
		var times := clampi(int(_number_of(_fill(step.times, frame.fill))), 0, ROUNDS)
		_note(run.event, "repeat", "%d times" % times)
		if times > 0:
			_go_into(run, frame, at, "repeat", {"times": times, "as": step.get("as", "")})
	elif step.has("each"):
		var list := []
		if step.each is Dictionary:
			list = _all_in(step.each.list) if step.each.has("list") else _side_groups(_fill(step.each.of, frame.fill))
			list = list.filter(func(n): return _strength(n) > 0)
		else:
			list = _fill(step.each, frame.fill).filter(func(n): return n is String and n != "")
		_note(run.event, "each", ", ".join(list))
		if not list.is_empty():
			_go_into(run, frame, at, "do", {"list": list, "as": step["as"]})
	elif step.has("while"):
		run.dice = {}
		if _is(_fill(step["while"], frame.fill), run):
			_go_into(run, frame, at, "do", {"while": true, "began": _m.t})
	elif step.has("let"):
		var to = _fill(step.to, frame.fill)
		frame.fill[step["let"]] = "" if to is String and to.begins_with("$") else to      # "$it", and no group set the event off
		_note(run.event, "let", "%s = %s" % [step["let"], str(frame.fill[step["let"]])])
	elif step.has("return"):
		while not run.stack.is_empty() and not run.stack.pop_back()["in"].is_empty():
			pass
	elif step.has("break"):
		while not run.stack.is_empty():
			var left: Dictionary = run.stack.pop_back()
			if left.has("round"):
				break


# What is noted inside of a list is gone when the list is over.
func _go_into(run: Dictionary, frame: Dictionary, at: int, key: String, loop: Dictionary) -> void:
	var inside := {"own": frame.own, "in": frame["in"] + [[at, key]], "pc": 0, "fill": frame.fill.duplicate()}
	if not loop.is_empty():
		inside.merge(loop)
		inside["round"] = 1
		_name_the_round(inside)
	run.stack.append(inside)


func _name_the_round(frame: Dictionary) -> void:
	if frame.get("as", "") != "":
		frame.fill[frame["as"]] = frame.list[int(frame.round) - 1] if frame.has("list") else frame.round


## At the end of a list. True if it begins again, or has to rest before that.
func _next_round(run: Dictionary, frame: Dictionary) -> bool:
	if not frame.has("round") or run.stack.size() < 2:
		return false
	var around: Dictionary = run.stack[-2]
	if frame.has("while"):
		if frame.round >= WHILE_ROUNDS:
			_note(run.event, "while", "It is left after %d rounds." % WHILE_ROUNDS)
			return false
		if _m.t - frame.began < WHILE_RESTS - 0.001:
			run.wait = {"for": "time", "until": frame.began + WHILE_RESTS}
			return true
		run.dice = {}
		var step := _filled_at(run.event, around, int(frame["in"].back()[0]), ["while"])
		if not step.has("while") or not _is(step["while"], run):
			return false
		frame.began = _m.t
	elif frame.round >= (frame.list.size() if frame.has("list") else frame.times):
		return false
	frame.round += 1
	frame.pc = 0
	frame.fill = around.fill.duplicate()
	_name_the_round(frame)
	return true


## A step or condition with its blanks filled in and its sums worked out. With `sums` false, the sums stay.
func _fill(step, fill: Dictionary, sums := true):
	if step is String:
		return fill.get(step.substr(1), step) if step.begins_with("$") else step
	if step is Sum:
		return _work_out(step.tree, fill) if sums else step
	_work += 1
	if step is Dictionary:
		var full := {}
		for key in step:
			full[key] = _fill(step[key], fill, sums)
		return full
	if step is Array:
		return step.map(func(x): return _fill(x, fill, sums))
	return step


func _do(run: Dictionary, step: Dictionary, fixed: bool) -> void:
	var word: String = step.word
	if word == "":
		_note(run.event, "", "A step that this version doesn't know: %s" % JSON.stringify(step).left(80))
		return
	if not fixed:
		for cause in ["it", "seen", "seen_at"]:
			if not run.stack.back().fill.has(cause) and JSON.stringify(step).contains("\"$%s\"" % cause):
				_note(run.event, word, "Nothing set this event off that \"$%s\" could be, so the step is left out." % cause)
				return
		if step.values().has(""):
			_note(run.event, word, "The step before it found nobody, so this one is left out.")
			return
	_note(run.event, word, step.short if fixed else _in_short(step, word))
	_log[-1]["did"] = true         # nothing but the step itself
	call("_step_" + word, run, step)


# --- Sums

func _work_out(e: Dictionary, fill: Dictionary):
	_work += 1
	if _work > WORK_IN_MOMENT:
		return 0
	match e.k:
		"number", "text", "bool":
			return e.v
		"name":
			if fill.has(e.v):
				return fill[e.v]
			var known = _value(e.v)
			return known if known != null else ""      # "it" or "seen", and no group set the event off
		"minus":
			return _tidy(-_number_of(_work_out(e.e, fill)))
		"not":
			return not _yes(_work_out(e.e, fill))
		"call":
			if e.f == "notices":
				var known = _noticed({"notices": _work_out(e.args[0], fill), "what": _work_out(e.args[1], fill)} if e.args.size() > 1 else {"notices": _work_out(e.args[0], fill)})
				return known.count if known != null else 0
			if e.f in COUNTS:
				var n = _work_out(e.args[0], fill)
				if not n is String:
					return 0
				return _lost(_all_under(n), e.f.trim_suffix("_lost")) if e.f.ends_with("_lost") else _added_up(_all_under(n), e.f)
			if e.f == "players":
				var side = _work_out(e.args[0], fill)
				return _playing(side) if side is String else 0
			var with: Array = e.args.map(func(a): return _number_of(_work_out(a, fill)))
			match e.f:
				"math.min": return minf(with[0], with[1]) if with[0] is float or with[1] is float else mini(with[0], with[1])
				"math.max": return maxf(with[0], with[1]) if with[0] is float or with[1] is float else maxi(with[0], with[1])
				"math.floor": return int(floorf(with[0]))
				"math.abs": return absf(with[0]) if with[0] is float else absi(with[0])
				"math.random": return _dice.randi_range(ceili(minf(with[0], with[1])), floori(maxf(with[0], with[1])))
			return 0
	var a = _work_out(e.l, fill)
	if e.op == "and":
		return _work_out(e.r, fill) if _yes(a) else a
	if e.op == "or":
		return a if _yes(a) else _work_out(e.r, fill)
	var b = _work_out(e.r, fill)
	if e.op in ["==", "~="]:
		var same: bool = _same(a, b) if a is String == b is String else _same(_number_of(a), _number_of(b))
		return same == (e.op == "==")
	var x = _number_of(a)
	var y = _number_of(b)
	match e.op:
		"<": return x < y - 0.000001
		"<=": return x <= y + 0.000001
		">": return x > y + 0.000001
		">=": return x >= y - 0.000001
		"+": return _tidy(x + y)
		"-": return _tidy(x - y)
		"*": return _tidy(x * y)
	if is_zero_approx(y):
		_once("divided", "A sum divides by zero. That gives 0.")
		return 0
	return _tidy(float(x) / y if e.op == "/" else x - floorf(float(x) / y) * y)


# Whole numbers stay whole and long fractions are cut, so that a saved battle goes on the same way.
static func _tidy(x):
	x = clampf(x, -MOST, MOST)
	return int(x) if x == floorf(x) else snappedf(x, 0.000001)


func _number_of(v):
	if v is int or v is float:
		return v
	if v is String and v.contains(":"):
		return _time(v)
	return int(v) if v is bool else 0


## What counts as yes: true, any number but 0, and a result that isn't empty.
static func _yes(v) -> bool:
	return v if v is bool else (v != 0 if v is int or v is float else v is String and v != "")


func _step_wait(run, step) -> void:
	var seconds := _time(step.wait)
	if step.has("up_to"):
		seconds = _dice.randf_range(seconds, _time(step.up_to))
	run.wait = {"for": "time", "until": _m.t + seconds}


func _step_wait_until(run, step) -> void:
	run.dice = {}
	if _is(step.wait_until, run):
		return
	run.wait = {"for": "condition"}
	if step.has("give_up"):
		run.wait["until"] = _m.t + _time(step.give_up)


func _step_talk(run, step) -> void:
	var n := _say(step.talk)
	if n > 0:
		run.wait = {"for": "talk", "n": n}


func _step_card(_run, step) -> void:
	var message := {"m": "card", "text": step.card, "seconds": _time(step.get("for", "0:05")) * _pace()}
	if step.has("sub"):
		message["sub"] = step.sub
	if step.has("to"):
		message["to"] = _ears(step.to)
	_show(message)


func _step_music(_run, step) -> void:
	var message := {"m": "music", "to": step.get("to", "everyone"), "music": "" if step.music == "none" else step.music, "fade": _time(step.get("fade", "0:02"))}
	for key in ["after", "back"]:
		if step.get(key, false):
			message[key] = true
	_keep_music(message)


func _step_next_track(_run, step) -> void:
	_keep_music({"m": "next_track", "to": step.get("to", "everyone"), "fade": _time(step.get("fade", "0:02"))})


func _step_music_loudness(_run, step) -> void:
	_keep_music({"m": "music_loudness", "to": step.get("to", "everyone"), "loudness": clampf(_number_of(step.music_loudness), 0.0, 100.0), "fade": _time(step.get("fade", "0:02"))})


func _step_radio_widget(_run, step) -> void:
	var message := {"m": "radio_widget", "to": step.get("to", "everyone"), "is": step.radio_widget}
	_show(message)
	_m.widget = _m.get("widget", []).filter(func(x): return not message.to in ["everyone", x.to])
	_m.widget.append(message)


## Shows it, and keeps what matters for those who come later: how loud it is, and everything since the last music that began at once.
func _keep_music(message: Dictionary) -> void:
	var plain := func(x): return x.m == "music" and not x.has("after") and not x.has("back")
	if message.m == "music" and _part("music").get(message.music, {}).get("shuffle", false):
		# Not from the dice of the story, or a mission would go another way because of its music.
		message["seed"] = absi(hash("%s %s %s" % [message.music, _m.t, _dice.seed])) % 1000000
	elif message.m == "music" and not (plain.call(message) and _just_goes_on(message, plain)):
		_give_turn(message)
	_show(message)
	var over := func(x): return message.to in ["everyone", x.to] and (x.m == "music_loudness") == (message.m == "music_loudness")
	if message.m == "music_loudness":
		_m.music = _m.music.filter(func(x): return not over.call(x))
	elif plain.call(message):
		# The same once more just goes on, so it still counts from when it began.
		var before: Array = _m.music.filter(over)
		var first: int = before.find_custom(plain)
		if first >= 0 and before[first].to == message.to and before[first].music == message.music:
			if _just_goes_on(message, plain):
				return
		elif not before.any(func(x): return x.m == "music" and (x.music == message.music or _shares_a_file(x.music, message.music))):
			# Otherwise it may play already, because it waited for the end of another or was put in between. Then it goes on.
			_m.music = _m.music.filter(func(x): return not over.call(x))
	_m.music.append(message)
	if _m.music.size() > MOST_MUSIC:
		# Never a loudness, nor the piece with which it began for somebody, or whoever comes later hears no music at all.
		var began := {}
		for i in _m.music.size():
			var x: Dictionary = _m.music[i]
			if plain.call(x) and not began.has(x.to):
				began[x.to] = true
			elif x.m != "music_loudness":
				_m.music.remove_at(i)
				break


# Whether two pieces have a file in common. Then the new one may go on in the middle of it, where only the one before says.
func _shares_a_file(a: String, b: String) -> bool:
	var files := func(n: String): return _part("music").get(n, {}).get("files", [_part("music").get(n, {}).get("file")])
	return a != b and files.call(a) is Array and files.call(b) is Array and files.call(a).any(func(f): return f is String and f in files.call(b))


# Whether the last that was asked is the very same.
func _just_goes_on(message: Dictionary, plain: Callable) -> bool:
	var before: Array = _m.music.filter(func(x): return x.m != "music_loudness" and message.to in ["everyone", x.to])
	return not before.is_empty() and plain.call(before[-1]) and before[-1].to == message.to and before[-1].music == message.music


# A queue that begins once more, such as after a fight, does so with its next track. Otherwise nobody would ever hear more than the
# beginning of the first. What plays only once always begins at the front.
func _give_turn(message: Dictionary) -> void:
	var e = _part("music").get(message.music, {})
	if e.get("once", false) or not e.get("files") is Array or e.files.size() < 2:
		return
	var turn = _m.music_turns.get(message.music, 0)
	turn = int(turn) if turn is int or turn is float else 0
	if turn > 0 and not message.has("back"):
		message["turn"] = turn
	_m.music_turns[message.music] = (turn + 1) % e.files.size()


func _step_sound(_run, step) -> void:
	_play_sound(step)


## A sound of the surroundings. The screens work out by themselves which of its files plays when, all from `seed` and `starts`,
## so that everybody hears the same, also who comes later. So the message is kept and nothing has to be told again.
func _play_sound(step: Dictionary) -> void:
	var e: Dictionary = s.get("sounds", {}).get(step.sound, {})
	if e.is_empty():
		return
	var message := {"m": "sound", "sound": step.sound, "to": _ears(step.get("to", "everyone")), "starts": snappedf(_m.t + _time(step.get("delay", "0:00")), 0.01),
		"loudness": step.get("loudness", e.get("loudness", 100)), "fade": _time(step.get("fade", "0:00"))}
	var place = step.get("at", e.get("at"))
	if place != null and not _show_place(message, place):
		return                           # it moves, and is nowhere yet
	if _goes_on_for_ever(message):
		for old in _m.sounds:
			if old.sound == message.sound and old.to == message.to and _is_same_place(old, message):
				message.merge({"n": old.n, "seed": old.seed, "starts": old.starts if old.starts <= _m.t else message.starts}, true)
				_show(message)
				if old.has("hushed"):
					message["hushed"] = old.hushed.filter(func(x): return x != message.to)
				_m.sounds[_m.sounds.find(old)] = message
				return
	if not message.has("n"):
		_m.sound += 1
		message["n"] = _m.sound
		message["seed"] = absi(hash([_m.sound, message.sound, str(_dice.seed)])) % 1000000
	_show(message)
	_m.sounds = _m.sounds.filter(func(x): return not _is_long_over(x))
	_m.sounds.append(message)
	if _m.sounds.size() > MOST_SOUNDS:       # rather one that ends by itself anyway
		var ends: int = _m.sounds.find_custom(func(x): return not _goes_on_for_ever(x))
		_m.sounds.remove_at(maxi(ends, 0))


## The messages of the sounds that aren't over, for the game layer.
func sounds_that_go_on() -> Array:
	return _m.sounds.filter(func(x): return not _is_long_over(x))


## What people on the battlefield can hear now: [{"sound", "place" or "at", "carries"}], the newest first. That is what `carries`, and
## began a moment ago or goes on without end. The same one at the same place counts once. It never asks whether a player heard it, because that differs from screen to screen.
func noises() -> Array:
	var out := []
	var places := {}        # sound -> [where it is heard], those without end apart from the others
	for i in range(_m.sounds.size() - 1, -1, -1):
		var one: Dictionary = _m.sounds[i]
		var carries: float = s.get("sounds", {}).get(one.sound, {}).get("carries", 0.0)
		if carries > 0.0 and (one.has("place") or one.has("at")) and one.starts <= _m.t and (_goes_on_for_ever(one) or _m.t - one.starts < IN_THE_EAR):
			var there = one.get("place", one.get("at"))
			var known: Array = places.get_or_add([one.sound, _goes_on_for_ever(one)], [])
			if there in known or known.size() >= MOST_NOISES:
				continue
			known.append(there)
			out.append({"sound": one.sound, "carries": carries, ("place" if one.has("place") else "at"): there})
	return out


func _step_stop_sound(_run, step) -> void:
	var message := {"m": "sound_end", "sound": "" if step.stop_sound == "all" else step.stop_sound, "to": _ears(step.get("to", "everyone")), "fade": _time(step.get("fade", "0:02"))}
	if step.has("at") and not _show_place(message, step.at):
		return
	_show(message)
	for one in _m.sounds.duplicate():
		if message.sound in ["", one.sound] and (not step.has("at") or _is_same_place(one, message)):
			if message.to in ["everyone", one.to, _part("seats").get(one.to, {}).get("side")]:
				_m.sounds.erase(one)
			elif not message.to in one.get("hushed", []):       # the others go on hearing it
				one["hushed"] = one.get("hushed", []) + [message.to]


func _goes_on_for_ever(sound: Dictionary) -> bool:
	return is_same(s.get("sounds", {}).get(sound.sound, {}).get("repeat"), true)


static func _is_same_place(a: Dictionary, b: Dictionary) -> bool:
	return a.get("place") == b.get("place") and str(a.get("at")) == str(b.get("at"))


# One that ends by itself. How long its files are is known only to the screens, so this is far more than any of them needs.
func _is_long_over(sound: Dictionary) -> bool:
	var times = s.get("sounds", {}).get(sound.sound, {}).get("repeat", false)
	return not _goes_on_for_ever(sound) and _m.t > sound.starts + SOUND_OVER * (1 if times is bool else int(times))


## Whether a piece of music starts by itself at this moment: "briefing", "battle" or the name of an ending.
static func music_for(scenario: Dictionary, n: String, moment: String) -> bool:
	return begins_at(scenario.music[n], moment)


## The same for an entry of `music` or `sounds`.
static func begins_at(entry: Dictionary, moment: String) -> bool:
	var when = entry.get("for", [])
	return moment in when if when is Array else when == moment


func _step_mark(_run, step) -> void:
	_m.number += 1
	var message := {"m": "mark", "mark": _m.number, "text": step.mark, "ink": step.get("ink", "blue"), "to": _ears(step.get("to", _everybody()))}
	if not _show_place(message, step.place):
		return
	for old in _m.marks:                 # new words at the same place take the place of the old ones
		if old.to == message.to and old.get("place") == message.get("place") and str(old.get("at")) == str(message.get("at")):
			message.mark = old.mark
			_m.marks.erase(old)
			break
	_show(message)
	_m.marks.append(message)
	if _m.marks.size() > 100:
		_m.marks.pop_front()


func _step_look(_run, step) -> void:
	var message := {"m": "look", "to": _ears(step.get("to", _everybody()))}
	if not _show_place(message, step.look):
		return
	if step.has("text"):
		message["text"] = step.text
	_show(message)


func _step_send(run, step) -> void:
	var state: Dictionary = _m.groups[step.send]
	var why := ""
	if state["is"] == "left_out":
		why = "\"%s\" isn't in this battle"         # as the maker wanted it, so no whole sentence
	elif state["is"] == "comes":
		why = "\"%s\" is on its way already."
	elif state["is"] != "waits" and not step.get("anew", false):
		why = "\"%s\" was sent before."
	elif state["is"] != "waits" and not s.groups[step.send].get("people", []).is_empty():
		why = "\"%s\" has people with a name, and they come only once."
	elif state["is"] == "here" and (_group(step.send) == null or _strength(step.send) > 0):
		why = "\"%s\" still has somebody on the field."
	if why != "":
		_note(run.event, "send", why % step.send)
		return
	if state["is"] != "waits":           # everything about those before them is over, except how many fell
		if state["is"] == "here":
			state["fell"] = [_lost([step.send], "men"), _lost([step.send], "vehicles")]
		state.merge({"went": "", "order": 0, "before": {}, "current": {}, "warned": false}, true)
		state.erase("lent")              # nobody has lent out the new ones
		_wake("warned " + step.send)
	state["is"] = "comes"
	_wake("group " + step.send)
	var message := {"m": "send", "group": step.send, "by": step.get("by", "appear")}
	if step.has("at"):
		_put_place(message, step.at)
	var id := _order(message)
	state["sent"] = id
	run.wait = {"for": "order", "n": id, "until": _m.t + 60.0}


func _step_order(run, step) -> void:
	var id := _command(step.order, step)
	if step.has("as"):
		run.stack.back().fill[step["as"]] = false
	if id > 0 and step.get("and_wait", false):
		run.wait = {"for": "order", "n": id, "until": _m.t + _time(step.get("give_up", "3:00"))}
		if step.has("as"):
			run.wait["as"] = step["as"]


func _step_owner(run, step) -> void:
	if _m.groups[step.owner]["is"] != "here":
		_note(run.event, "owner", "\"%s\" isn't on the field." % step.owner)
	elif step.to == "player":
		if step.has("seat"):
			if s.seats[step.seat].side != s.groups[step.owner].side:
				_note(run.event, "owner", "The seat \"%s\" is on another side than \"%s\"." % [step.seat, step.owner])
				return
			_m.groups[step.owner]["seat"] = step.seat
		_give_to_player(step.owner)
	else:
		var lend: bool = step.get("lend", false) and _m.groups[step.owner].owner == "player"
		_own(step.owner, step.to, step.get("place", ""), "", lend)


func _step_may_lead(run, step) -> void:
	var state: Dictionary = _m.groups[step.may_lead]
	if state["is"] != "here":
		_note(run.event, "may_lead", "\"%s\" isn't on the field." % step.may_lead)
		return
	state["players"] = step.on
	_order({"m": "may_lead", "group": step.may_lead, "on": step.on})


func _step_put(run, step) -> void:
	var state: Dictionary = _m.groups[step.put]
	if state["is"] != "here" or _strength(step.put) == 0:
		_note(run.event, "put", "\"%s\" %s." % [step.put, "isn't on the field" if state["is"] != "here" else "has nobody left"])
		return
	var message := {"m": "put", "group": step.put}
	if step.has("facing"):
		message["facing"] = fposmod(step.facing, 360.0)
	_put_place(message, step.at)
	if not state.get("current", {}).is_empty():        # `resume` leads back to what they did
		state["before"] = state.current
	state["current"] = {}
	_order(message)


func _step_remove(_run, step) -> void:
	_remove(step.remove)


func _step_explode(_run, step) -> void:
	_on_place("explode", step.explode, step.get("size", "medium"), 0.0)


func _step_fire(_run, step) -> void:
	_on_place("fire", step.fire, step.get("size", "medium"), _time(step.get("for", "0:20")))


func _step_collapse(_run, step) -> void:
	var message := {"m": "collapse"}
	_put_place(message, step.collapse)
	_order(message)


func _step_lay_mines(_run, step) -> void:
	var message := {"m": "lay_mines", "side": step.side, "count": clampi(roundi(step.get("count", 12)), 1, 60)}
	_put_place(message, step.lay_mines)
	_order(message)


func _step_smoke(_run, step) -> void:
	_on_place("smoke", step.smoke, "medium", _time(step.get("for", "0:20")))


func _on_place(what: String, place, size: String, seconds: float) -> void:
	var message := {"m": what}
	_put_place(message, place)
	message.merge({"size": size, "seconds": seconds})
	_order(message)


func _step_warn(run, step) -> void:
	var from: String = run.stack.back().fill.get("it", "")
	if from == "":
		_note(run.event, "warn", "No group set this event off, so nobody can tell the others.")
		return
	for n in step.warn:
		if n != "" and n != from:
			if _m.groups[n]["is"] == "here" and _strength(n) > 0:
				_order({"m": "warn", "group": n, "about": step.about, "from": from})
			else:
				_note(run.event, "warn", "\"%s\" isn't there to be told." % n)


func _step_resume(run, step) -> void:
	var before: Dictionary = _m.groups[step.resume].get("before", {})
	if before.is_empty():
		_note(run.event, "resume", "\"%s\" had no order before this one." % step.resume)
		return
	_command(step.resume, before)
	_m.groups[step.resume]["before"] = {}


func _step_nearest(run, step) -> void:
	var to = step.to if step.to is Array else _where(step.to)
	var best := ""
	var least := INF
	for n in step.nearest:
		if n == "" or _strength(n) < maxi(1, int(step.get("at_least", 1))) or (step.get("calm", false) and _is_shot_at(n) == true):
			continue
		var at = _where(n)
		var far := 1e9 if at == null or to == null else Vector2(at[0], at[1]).distance_to(Vector2(to[0], to[1]))
		if far < least:
			best = n
			least = far
	if best != "" and least >= 1e9:
		_note(run.event, "nearest", "The game can't tell how far they are, so the first one is taken.")
	run.stack.back().fill[step["as"]] = best
	_note(run.event, "nearest", "%s = %s" % [step["as"], best if best != "" else "nobody"])


func _step_pick(run, step) -> void:
	var only: String = step.get("only", "there")
	var able: Array = step.pick.filter(func(n):
		if not _m.groups.has(n) or _m.groups[n]["is"] in ["left_out", "comes"]:
			return false
		var there := _strength(n) > 0
		return there if only == "there" else _m.groups[n]["is"] == "waits" if only == "waiting" else not there)
	_picked(run, "pick", step["as"], able)


func _step_pick_place(run, step) -> void:
	_picked(run, "pick_place", step["as"], step.pick_place.filter(func(p): return not p is String or p != ""))


func _picked(run: Dictionary, word: String, name: String, able: Array) -> void:
	var one = able[_dice.randi_range(0, able.size() - 1)] if not able.is_empty() else ""
	run.stack.back().fill[name] = one
	_note(run.event, word, "%s = %s" % [name, str(one) if not one is String or one != "" else "nobody"])


func _step_protect(_run, step) -> void:
	_order({"m": "protect", "who": step.protect, "how": step.how})


func _step_kill(_run, step) -> void:
	_order({"m": "kill", "who": step.kill})


func _step_surrender(_run, step) -> void:
	_order({"m": "surrender", "who": step.surrender})


func _step_resupply(_run, step) -> void:
	_order({"m": "resupply", "who": step.resupply})


func _step_revive(_run, step) -> void:
	_order({"m": "revive", "who": step.revive})


func _step_start(_run, step) -> void:
	if _m.goals[step.start].state == "waits":
		_open(step.start)


func _step_finish(_run, step) -> void:
	_close(step.finish, "done")


func _step_fail(_run, step) -> void:
	_close(step.fail, "failed")


func _step_award(_run, step) -> void:
	_earn(step.award, _ears(step.get("to", "everyone")))


## Nobody has to do this goal any more. It counts for nothing from here on, neither as done nor as failed.
func _step_drop(_run, step) -> void:
	var g: Dictionary = _m.goals[step.drop]
	if g.state in ["done", "failed", "gone"]:
		return
	var seen: bool = g.state == "open"
	g.state = "gone"
	g["never_open"] = not seen
	_wake("goal " + step.drop)
	_note("", "goal", "\"%s\" is gone" % step.drop)
	if seen:                                # whoever never heard of it needn't hear that it's gone
		_show(_goal_message(step.drop))


func _step_set(_run, step) -> void:
	_set_value(step.set, step.to)


func _step_countdown(_run, step) -> void:
	var n: String = step.countdown
	if step.has("for"):
		_set_value(n, roundi(_time(step["for"])))
		_m.ran_out.erase(n)
	if not step.get("on", true):
		_m.falling.erase(n)
	elif not _m.falling.has(n) or step.has("for"):
		if _m.ran_out.has(n):
			return                       # it is over, and only another one brings it back
		_m.falling[n] = snappedf(_m.t + 1.0, 0.000001)
		if _value(n) <= 0:
			_run_out(n)
	_wake("value " + n)


func _step_show(_run, step) -> void:
	var to: String = step.get("to", _everybody())
	_m.counters[step.show] = {"text": step.text, "to": _ears(to), "for": to, "unit": "seconds" if step.get("like") == "time" else "count", "of": step.get("of"), "told": null}


func _step_hide(_run, step) -> void:
	if _m.counters.has(step.hide):
		_show({"m": "counter", "to": _m.counters[step.hide].to, "counter": step.hide, "state": "gone"})
		_m.counters.erase(step.hide)


func _step_add(_run, step) -> void:
	_set_value(step.add, _value(step.add) + step.by)


func _step_event(_run, step) -> void:
	_m.events[step.event].on = step.on
	_wake("event " + step.event)


## Ends what this event has under way, apart from the list this step stands in.
func _step_cancel(run, step) -> void:
	for other in _m.runs.duplicate():
		if other.event == step.cancel and other.n != run.n:
			_wait_is_over(other)
			other.stack = []
			other.wait = null
			_m.runs.erase(other)
	_wake("event " + step.cancel)


func _step_stage(_run, step) -> void:
	if _m.stage != step.stage:
		_m.stage = step.stage
		_wake("stage")
		_show({"m": "stage", "stage": step.stage})


func _step_use(run, step) -> void:
	if run.stack.reduce(func(sum, frame): return sum + int(frame["in"].is_empty()), 0) > OWN_STEP_DEPTH:
		_stop(run.event, "Own steps are nested too deeply.")
		return
	var fill := {}
	for cause in ["it", "seen", "seen_at"]:
		if run.stack.back().fill.has(cause):
			fill[cause] = run.stack.back().fill[cause]
	var blanks: Dictionary = s.own_steps[step.use].get("blanks", {})
	for b in blanks:         # a time in seconds, because it may go into a number as well
		fill[b] = _tidy(_time(step[b])) if blanks[b] == "time" else step[b]
	run.stack.append({"own": step.use, "in": [], "pc": 0, "fill": fill})


func _step_expect(run, step) -> void:
	if not test:
		return
	var frame: Dictionary = run.stack.back()
	_m.expects.append({"event": run.event, "own": frame.own, "in": frame["in"], "pc": frame.pc - 1, "fill": frame.fill.duplicate(), "what": JSON.parse_string(JSON.stringify(step.expect)), "until": _m.t + _time(step.get("within", "0:00")), "at": _m.t, "result": "open", "dice": {}})


func _step_end(_run, step) -> void:
	var n: String = step.end
	var about: Dictionary = s.get("endings", {}).get(n, {})
	_end(n, about.get("result", n if n in ["won", "lost"] else "won"), step.get("why", ""), step.get("side", about.get("side", "")))


## Whether this event had more worked out than there is time for in one moment. Then what came out doesn't count, and it is stopped.
func _too_much(event: String) -> bool:
	if _work <= WORK_IN_MOMENT:
		return false
	_stop(event, "Too much to work out in one moment.")
	return true


func _stop(event: String, why: String) -> void:
	if _live_stops(event, why):
		return
	_m.stopped = why
	_m.runs = []
	_note(event, "", why + " The events are stopped, the battle goes on.")
	_show({"m": "trouble", "text": why, "event": event})


# --- Conditions

func _is(c: Dictionary, dice: Dictionary) -> bool:
	return _judge(c, dice)[0]


## [is it met, what there is, what is needed]
func _judge(c: Dictionary, dice: Dictionary) -> Array:
	_work += 1
	if _work > WORK_IN_MOMENT:
		return [false, null, null]
	if c.has("all"):
		for i in c.all.size():
			if not _judge(c.all[i], dice)[0]:
				return [false, null, null]
		return [true, null, null]
	if c.has("any"):
		for i in c.any.size():
			if _judge(c.any[i], dice)[0]:
				return [true, null, null]
		return [false, null, null]
	if c.has("not"):
		var before := _once_more
		_once_more = false
		var inner := _judge(c["not"], dice)
		_once_more = before
		return [not inner[0], inner[1], inner[2]]
	if c.has("after"):
		var from := 0.0
		if c.has("since"):
			var e: Dictionary = _m.events[c.since]
			if e.runs == 0:
				return [false, 0, _time(c.after)]
			from = e.last
		return [_m.t - from >= _time(c.after) - 0.001, floorf(_m.t - from + 0.001), _time(c.after)]
	if c.get("enters", c.get("holds")) is Array:
		_once("point", "A condition asks about a point. Only a place with a name can be asked about.")
		return [false, null, null]
	if c.has("enters"):
		var have := 0
		var need := int(c.get("at_least", 1))
		if _m.groups.has(c.who) or _is_list(c.who):
			var left := 0
			for n in _all_in(c.who):
				if _m.groups[n]["is"] == "here":
					have += _inside(n, c.enters)
					left += _strength(n) if c.get("share", "any") != "any" else 0
			if c.get("share", "any") != "any":
				need = maxi(1, left if c.share == "all" else ceili(left / 2.0))
		elif s.sides.has(c.who):
			have = _side_near(c.who, c.enters)
		else:
			have = _inside(c.who, c.enters)
		return [have >= need, have, need]
	if c.has("holds"):
		var others := 0
		for side in s.sides:
			if side != c.side:
				others += _side_inside(side, c.holds)
		var ours := _side_inside(c.side, c.holds)
		return [ours > 0 and others == 0, ours, "nobody else there (%d are)" % others if others > 0 else 1]
	for word in ["gone", "half", "alive", "men", "vehicles", "arrived", "gave_up", "warned"]:
		if c.has(word) and not _m.groups.has(c[word]) and not (_is_many(c[word]) if word in ALL_ASIDE else _is_list(c[word])):
			return [false, "nobody", null]       # a result that found no group, or "$it" when no group set the event off
	for word in ALL_ASIDE:
		if c.has(word):
			return _count(word, c)
	for word in ["dead", "wounded"]:
		if c.has(word):
			var how = _person(c[word])
			return [how == word, how, word]
	if c.has("notices"):
		var known = _noticed(c)
		var need := int(c.get("at_least", 1))
		return [known != null and known.count >= need, known.count if known != null else "can't tell", need]
	if c.has("shot_at"):
		var shot = null
		for n in _all_under(c.shot_at):
			var now = _is_shot_at(n)
			shot = now if shot == null or now == true else shot
		return [shot == true, shot, true]
	if c.has("hears"):
		var heard = null
		for n in _all_under(c.hears):
			var now = _hears(n, c.get("sound", "-"))
			heard = now if heard == null or now == true else heard
		return [heard == true, heard, true]
	if c.has("low_ammo"):
		var low = null
		for n in _all_under(c.low_ammo):
			var now = _is_low(n)
			low = now if low == null or now == true else low
		return [low == true, low, true]
	if c.has("ruined"):
		var down = _is_ruined(c.ruined)
		return [down == true, down, true]
	if c.has("captured"):
		var up = _has_given_up(c.captured) if not _is_many(c.captured) else _have_given_up(_all_under(c.captured))
		return [up == true, up, true]
	if c.has("vacant"):
		var now: String = _m.posts[c.vacant].holder
		return [now == "", now if now != "" else "nobody", "nobody"]
	if c.has("held"):
		var now: String = _m.posts[c.held].holder
		return [now != "" and now == c.get("by", now), now if now != "" else "nobody", c.get("by", "anybody")]
	if c.has("warned"):
		return [_m.groups[c.warned].get("warned", false), _m.groups[c.warned].get("warned", false), true]
	if c.has("arrived"):
		return [_m.groups[c.arrived].went == "done", _went(c.arrived), "done"]
	if c.has("gave_up"):
		# A round ends with its group. The last order went to nobody, so another one would do the same for ever.
		return [_m.groups[c.gave_up].went == "failed" and not (_once_more and _m.groups[c.gave_up].get("in_vain", false)), _went(c.gave_up), "failed"]
	if c.has("called"):
		return [_presume or _m.called.has(c.event), "called" if _m.called.has(c.event) else "not called", "called"]
	if c.has("played"):
		return [_m.seats[c.played] == "player", _m.seats[c.played], "player"]
	if c.has("players"):
		var have := _playing(c.players)
		if c.has("at_least") and have < c.at_least:
			return [false, have, c.at_least]
		return [have <= c.get("at_most", have), have, c.get("at_most", c.get("at_least"))]
	if c.has("started"):
		var state: String = _m.goals[c.started].state
		return [state != "waits" and not _m.goals[c.started].get("never_open", false), state, "open"]
	if c.has("done"):
		return [_m.goals[c.done].state == "done", _m.goals[c.done].state, "done"]
	if c.has("failed"):
		return [_m.goals[c.failed].state == "failed", _m.goals[c.failed].state, "failed"]
	if c.has("said"):
		return [_m.said.has(c.said), "over" if _m.said.has(c.said) else "not over", "over"]
	if c.has("ran_out"):
		return [_m.ran_out.has(c.ran_out), _value(c.ran_out), 0]
	if c.has("value"):
		var v = _value(c.value)
		if c.has("equals"):
			return [_same(v, c.equals), v, c.equals]
		if c.has("at_least") and v < c.at_least:
			return [false, v, c.at_least]
		if c.has("at_most"):
			return [v <= c.at_most, v, c.at_most]
		return [true, v, c.at_least] if c.has("at_least") else [v is bool and v, v, true]
	if c.has("is"):
		return [_yes(c["is"]), c["is"], null]
	if c.has("chance"):
		if _presume:
			return [c.chance > 0, null, null]     # whether they come is only known after the call
		var thrown: Dictionary = dice.dice
		var path: String = c.get("path", "")
		if not thrown.has(path):
			thrown[path] = _dice.randf() * 100.0
			dice["dice_at"] = _m.t
		return [thrown[path] < c.chance, "thrown", "%d in a hundred" % c.chance]
	return [false, null, null]


func _count(word: String, c: Dictionary) -> Array:
	var all := []
	var left := 0
	for n in _all_under(c[word]):
		if _m.groups[n]["is"] == "here":
			if _group(n) == null:
				return [false, "can't tell", null]
			all.append(n)
			left += _strength(n)
	if all.is_empty():
		return [false, "not on the field", null]
	match word:
		"gone":
			return [left == 0, left, 0]
		"alive":
			return [left > 0, left, 1]
		"half":
			var start := 0
			for n in all:
				start += int(_group(n).get("vehicles_at_start" if s.groups[n].get("counted_in") == "vehicles" else "men_at_start", 0))
			return [left * 2 <= start, left, start / 2]
	var have := _added_up(all, word)
	if c.has("at_least") and have < c.at_least:
		return [false, have, c.at_least]
	if c.has("at_most"):
		return [have <= c.at_most, have, c.at_most]
	return [true, have, c.at_least]


func _went(n: String) -> String:
	return _m.groups[n].went if _m.groups[n].went != "" else ("on the way" if _m.groups[n].order > 0 else "no order")


static func _same(a, b) -> bool:
	return is_equal_approx(a, b) if (a is float or a is int) and (b is float or b is int) else typeof(a) == typeof(b) and a == b


## What set the event off: `it`, and for something noticed also `seen` and `seen_at`.
func _cause(c: Dictionary, dice: Dictionary) -> Dictionary:
	var known := _what_was_noticed(c, dice)
	if not known.is_empty():
		return known
	var it := _it(c, dice)
	return {"it": it} if it != "" else {}


func _what_was_noticed(c: Dictionary, dice: Dictionary) -> Dictionary:
	for key in ["all", "any"]:
		for x in c.get(key, []):
			var known := _what_was_noticed(x, dice) if _judge(x, dice)[0] else {}
			if not known.is_empty():
				return known
	if not c.has("notices") or not _judge(c, dice)[0]:
		return {}
	var got: Dictionary = _noticed(c)
	if got.has("asked"):             # one of a list
		c = got.asked
		got = _noticed(c)
	var key := _notice_key(c)
	if _watched.has(key):            # nobody says so when they only move, so look again where they are
		var now = facts.watched(_watched[key])
		if now != null:
			_known[key] = now
			if now.count != got.count:
				_wake(key)
			if now.count > 0:
				got = now
	var out := {}
	if _m.groups.has(got.get("by")):
		out["it"] = got.by
	if _m.groups.has(got.get("seen")):
		out["seen"] = got.seen
	if got.get("at") is Array:
		out["seen_at"] = [snappedf(got.at[0], 0.1), snappedf(got.at[1], 0.1)]
	return out


## The group that set the event off: the one in the first condition that is met.
func _it(c: Dictionary, dice: Dictionary) -> String:
	for key in ["all", "any"]:
		if c.has(key):
			for i in c[key].size():
				if _judge(c[key][i], dice)[0]:
					var found := _it(c[key][i], dice)
					if found != "":
						return found
			return ""
	if c.has("enters"):
		if _m.groups.has(c.who):
			return c.who
		if _is_list(c.who):
			return _first_of(_all_in(c.who), func(n): return _m.groups[n]["is"] == "here" and _inside(n, c.enters) > 0)
		for n in _m.groups:
			if s.groups[n].side == c.who and n != _goes_with(c.enters) and _m.groups[n]["is"] == "here" and _inside(n, c.enters) > 0:
				return n
			if c.who in s.groups[n].get("people", []):
				return n
	for word in ["gone", "half", "alive", "men", "vehicles", "arrived", "gave_up", "warned"]:
		if c.has(word):
			if not _is_many(c[word]):
				return c[word]
			var there := _all_under(c[word]).filter(func(n): return _m.groups[n]["is"] == "here")
			var one := _first_of(there, func(n): return _strength(n) > 0)
			return one if one != "" else _first_of(there, func(_n): return true)
	if c.has("hears") and _is_many(c.hears):
		return _first_of(_all_under(c.hears), _hears.bind(c.get("sound", "-")))
	for word in ["shot_at", "low_ammo", "captured", "wounded", "hears"]:
		if c.has(word) and _is_many(c[word]):
			return _first_of(_all_under(c[word]), _is_shot_at if word == "shot_at" else _is_low if word == "low_ammo" else _has_given_up)
		if c.has(word):
			return c[word] if _m.groups.has(c[word]) else _group_of(c[word])
	return ""


func _group_of(person: String) -> String:
	for n in _m.groups:
		if person in s.groups[n].get("people", []):
			return n
	return ""


## Why an event hasn't run: whether it listens, and each condition with what there is and what is needed.
func why_not(event: String) -> Dictionary:
	if not _m.events.has(event):
		return {}
	var e: Dictionary = s.events[event]
	var state: Dictionary = _m.events[event].duplicate(true)       # asking mustn't throw dice
	var before := _dice.state
	var list := []
	_work = 0                            # nobody may have ticked since the last question
	_each(_when_of(event), state, false, list)
	_dice.state = before
	var out := {"event": event, "runs": state.runs, "listens": _why_deaf(event) == "", "why": _why_deaf(event), "conditions": list}
	if e.has("stays_true"):
		out["held"] = snappedf(maxf(0.0, _m.t - state.held), 0.1) if state.held >= 0.0 else 0.0
		out["held_needs"] = _time(e.stays_true)
	return out


func _each(c: Dictionary, dice: Dictionary, turned: bool, list: Array) -> void:
	for key in ["all", "any"]:
		if c.has(key):
			for i in c[key].size():
				_each(c[key][i], dice, turned, list)
			return
	if c.has("not"):
		_each(c["not"], dice, not turned, list)
		return
	var j := _judge(c, dice)
	c = c.duplicate()
	c.erase("path")
	var one := {"condition": c, "not": turned, "met": j[0] != turned}
	if j[1] != null:
		one["have"] = j[1]
	if j[2] != null:
		one["need"] = j[2]
	list.append(one)


# --- Sleeping

## Finds out what each event asks about, so that it is looked at only when that has changed.
func _lay_to_sleep() -> void:
	_asks = {}
	_wake_all()
	for i in _order_of_events.size():
		var n: String = _order_of_events[i]
		var about := {"event " + n: true}
		if s.events[n].has("stage"):
			about["stage"] = true
		_asked_by(_events_[n].when, about)
		for key in about:
			if not _asks.has(key):
				_asks[key] = []
			_asks[key].append(i)


## Everything a condition or sum asks about, as keys. Those of facts are the same as in _ask_fact.
func _asked_by(c, about: Dictionary, fill := {}) -> void:
	if c is Sum:
		_asked_by_sum(c.tree, about, fill)
	elif c is Array:
		for x in c:
			_asked_by(x, about, fill)
	elif c is Dictionary:
		for word in ["all", "any", "not"]:
			if c.has(word):
				_asked_by(c[word], about, fill)
				return
		if not fill.is_empty():
			c = _fill(c, fill, false)
		for word in ["gone", "half", "alive", "men", "vehicles", "arrived", "gave_up"]:
			if c.has(word):
				for n in _all_under(c[word]):
					about["group %s" % n] = true
		for word in ["started", "done", "failed"]:
			if c.has(word):
				about["goal %s" % c[word]] = true
		if c.has("enters"):
			for n in _all_in(c.who):
				about["%s %s %s" % ["side" if s.sides.has(n) and not _m.groups.has(n) else "inside", n, c.enters]] = true
				if s.sides.has(n) and _goes_with(c.enters) != "":
					about["inside %s %s" % [_goes_with(c.enters), c.enters]] = true
					if s.groups[_goes_with(c.enters)].get("counted_in") == "vehicles":
						about["group " + _goes_with(c.enters)] = true
				if _m.groups.has(n):
					about["group " + n] = true
		if c.has("holds"):
			for side in s.sides:
				about["side %s %s" % [side, c.holds]] = true
		if c.has("ruined"):
			about["ruined %s" % c.ruined] = true
		for word in ["dead", "wounded"]:
			if c.has(word):
				about["person %s" % c[word]] = true
		if c.has("notices"):
			for one in _questions(c):
				about[_notice_key(one)] = true
		if c.has("hears"):
			for n in _all_under(c.hears):
				about["hears %s %s" % [n, c.get("sound", "-")]] = true
		for word in ["shot_at", "low_ammo", "captured"]:
			if c.has(word):
				for n in _all_under(c[word]):
					about["%s %s" % [word, n]] = true
					if word == "captured" and _is_many(c[word]):
						about["group %s" % n] = true
		for word in ["vacant", "held"]:
			if c.has(word):
				about["post %s" % c[word]] = true
		if c.has("called"):
			about["call %s" % c.event] = true
		if c.has("played") or c.has("players"):
			about["seats"] = true
		if c.has("warned"):
			about["warned %s" % c.warned] = true
		if c.has("said"):
			about["said %s" % c.said] = true
		for word in ["value", "ran_out"]:
			if c.has(word):
				about["value %s" % c[word]] = true
		if c.has("since"):
			about["event %s" % c.since] = true
		for key in c:
			if c[key] is Sum:
				_asked_by_sum(c[key].tree, about, fill)


func _asked_by_sum(e: Dictionary, about: Dictionary, fill: Dictionary) -> void:
	if e.k == "name":
		about["value %s" % e.v] = true
	if e.k == "call" and e.f == "players":
		about["seats"] = true
	if e.k == "call" and e.f in COUNTS:
		var n = e.args[0].get("v", "")
		for one in _all_under(fill.get(n, n) if e.args[0].k == "name" else n):
			about["group %s" % one] = true
	if e.k == "call" and e.f == "notices":
		var names: Array = e.args.map(func(a): return fill.get(a.v, a.v) if a.k == "name" else a.v)
		for one in _questions({"notices": names[0], "what": names[1]} if names.size() > 1 else {"notices": names[0]}):
			about[_notice_key(one)] = true
	for part in [e.get("l"), e.get("r"), e.get("e")] + e.get("args", []):
		if part is Dictionary:
			_asked_by_sum(part, about, fill)


static func _notice_key(c: Dictionary) -> String:
	return "notices %s %s %s %s" % [c.notices, c.get("what", "-"), c.get("how", "seen"), c.get("kind", "any")]


static func _is_fact(key: String) -> bool:
	return key.get_slice(" ", 0) in ["group", "inside", "side", "person", "notices", "shot_at", "low_ammo", "captured", "ruined", "hears"]


static func _has_times(c) -> bool:
	return c is Dictionary and (c.has("after") or c.values().any(_has_times)) or c is Array and c.any(_has_times)


func _wake(key: String) -> void:
	for n in _runs_that_ask.get(key, {}):
		_sleeps[n] = 0.0
	for i in _asks.get(key, []):
		_awake[i] = 1


func _wake_all() -> void:
	_alarms = []
	_awake.resize(_order_of_events.size())
	_awake.fill(1)
	_due.resize(_order_of_events.size())
	_due.fill(INF)


## The next moment at which an event may change its mind although nothing has happened.
func _next_time(n: String) -> float:
	var state: Dictionary = _m.events[n]
	var about: Dictionary = _events_[n]
	var next := INF
	if not state.on or state.runs >= about.most:
		return next                      # only another step can change that
	if state.runs > 0 and _m.t - state.last < about.rest - 0.001:
		return state.last + about.rest   # it doesn't listen before that
	if state.runs > 0 and _is_under_way(n):
		return next                      # it is woken when its steps are through
	if not state.dice.is_empty():
		next = state.dice_at + about.rest
	if state.held >= 0.0:
		next = minf(next, state.held + about.stays)
	return _next_after(_when_of(n), next) if about.times else next


func _next_after(c: Dictionary, next: float) -> float:
	for word in ["all", "any"]:
		for x in c.get(word, []):
			next = _next_after(x, next)
	if c.has("not"):
		next = _next_after(c["not"], next)
	if c.has("after") and (not c.has("since") or _m.events[c.since].runs > 0):
		var at: float = (_m.events[c.since].last if c.has("since") else 0.0) + _time(c.after)
		if _m.t < at - 0.001:
			next = minf(next, at)
	return next


## Tells the game layer once which facts this scenario will ask about, so that it can say when one changes.
func _watch() -> void:
	_watched = {}
	_watches = []
	_polled = _asks.keys().filter(_is_fact)
	if facts == null or not facts.has_method("watch"):
		return
	var about := {}
	for key in _asks:
		about[key] = true
	var seen := {}
	_to_follow = FOLLOWS
	for n in _events_:
		if _m.live.out.get("events", {}).has(n):
			continue
		_asked_by_steps(_events_[n].do, about, _may_have_caused(_events_[n].when), seen)
	for n in _part("goals"):
		var g: Dictionary = s.goals[n]
		if g.do in ["take", "hold"]:
			_asked_by({"holds": g.place}, about)
		elif g.do == "reach":
			_asked_by({"enters": g.place, "who": g.get("group", _side_of_goal(n))}, about)
			if g.get("share", "any") != "any" and not g.has("group"):
				for one in _part("groups"):
					if s.groups[one].side == _side_of_goal(n):
						_asked_by({"enters": g.place, "who": one}, about)
		elif g.has("group"):
			for one in _all_under(g.group):
				about["group " + one] = true
		elif g.has("person"):
			about["person " + g.person] = true
	for n in _part("posts"):
		for person in s.posts[n].held_by:
			about["person " + person] = true
			about["captured " + person] = true
	for n in _part("groups"):
		if s.groups[n].has("seat") or s.groups[n].side in _led:
			about["group " + n] = true
	var list := []
	for key in about:
		var words: PackedStringArray = key.split(" ")
		if key.contains("$") or not _is_fact(key):
			continue
		var one := {"what": "inside" if words[0] == "side" else words[0], "who": words[1]}
		if words[0] == "notices":
			if words[2] != "-":
				one["of"] = words[2]
			one["how"] = words[3]
			one["kind"] = words[4]
		elif words[0] == "ruined":
			one = {"what": "ruined", "place": words[1]}
		elif words[0] == "hears":
			if words[2] != "-":
				one["sound"] = words[2]
		elif words.size() > 2:
			one["place"] = words[2]
		_watched[key] = _watches.size()
		_watches.append(key)
		list.append(one)
	_polled = _polled.filter(func(key): return not _watched.has(key))
	if not list.is_empty():
		facts.watch(list)


# The conditions among steps. `can` has all groups that each blank may stand for, because the game layer has to know
# before the battle what it will be asked. `seen` are the own steps gone through, with what was filled in.
func _asked_by_steps(steps: Array, about: Dictionary, can: Dictionary, seen: Dictionary) -> void:
	can = can.duplicate()
	for step in steps:
		_to_follow -= 1
		var inside := can
		if step.has("each"):
			inside = can.duplicate()
			inside[step["as"]] = _may_be_groups(step.each, can)
		for key in step:
			if key in ["then", "else", "do", "repeat"] and step[key] is Array:
				_asked_by_steps(step[key], about, inside, seen)
			elif key in ["if", "while", "wait_until", "expect"] or step[key] is Sum:
				_asked_with(step[key], about, can)
			elif key == "nearest" and step.has("calm"):
				for n in _may_be_groups(step.nearest, can):
					about["shot_at %s" % n] = true
		if step.has("nearest"):
			can[step["as"]] = _may_be_groups(step.nearest, can)
		elif step.has("pick"):
			can[step["as"]] = _may_be_groups(step.pick, can)
		elif step.has("let") and step.to is String:
			can[step["let"]] = _may_be_groups([step.to], can)
		elif step.has("use") and _own_steps_.has(step.use):
			var blanks := {}
			for cause in ["it", "seen"]:
				if can.has(cause):
					blanks[cause] = can[cause]
			for b in s.own_steps[step.use].get("blanks", {}):
				blanks[b] = _may_stand_for(step[b], can)
				_to_follow -= 1 + blanks[b].size()
			if _to_follow <= 0:          # from here on every own step is looked through once more, without its blanks
				_too_much_to_watch()
				blanks = {}
			var way: String = step.use + JSON.stringify(blanks)
			if not seen.has(way):
				seen[way] = true
				_asked_by_steps(_own_steps_[step.use].do, about, blanks, seen)


## The same condition or sum with every group that its blanks may stand for.
func _asked_with(c, about: Dictionary, can: Dictionary) -> void:
	if c is Dictionary:
		for word in ["all", "any", "not"]:
			if c.has(word):
				for x in c[word] if c[word] is Array else [c[word]]:
					_asked_with(x, about, can)
				return
	var named := {}
	_blanks_in(c, named)
	var count := 1.0
	for b in named:
		count *= maxi(1, can.get(b, []).size())
	if count > maxi(1, _to_follow):
		_too_much_to_watch()
		_asked_by(c, about)
		return
	_to_follow -= int(count)
	var fills := [{}]
	for b in named:
		var more := []
		for fill in fills:
			for n in can.get(b, []):
				more.append(fill.merged({b: n}))
		if not more.is_empty():
			fills = more
	for fill in fills:
		if about.size() < WATCHES or fill.is_empty():
			_asked_by(c, about, fill)
		else:
			_too_much_to_watch()
			return


func _too_much_to_watch() -> void:
	_once("watches", "There is too much to watch, so some conditions about results and blanks may never be met.")


static func _blanks_in(x, named: Dictionary) -> void:
	if x is Sum:
		_blanks_in(x.tree, named)
	elif x is Dictionary:
		if x.get("k") == "name":
			named[x.v] = true
		for key in x:
			_blanks_in(x[key], named)
	elif x is Array:
		for part in x:
			_blanks_in(part, named)
	elif x is String and x.begins_with("$"):
		named[x.substr(1)] = true


## The groups that these names may mean: groups, a list, all of a side, or what a blank stands for.
func _may_be_groups(names, can: Dictionary) -> Array:
	if names is Dictionary:
		names = [names.get("list", names.get("of"))]
	var out := {}
	for n in names:
		if not n is String:
			continue
		for one in can.get(n.substr(1), []) if n.begins_with("$") else _all_under(n):
			out[one] = true
	return out.keys().filter(func(n): return _m.groups.has(n))


## What is asked about when this stands in a blank of an own step: groups, or a side or person by its own name.
func _may_stand_for(x, can: Dictionary) -> Array:
	if not x is String:
		return []
	if x.begins_with("$"):
		return can.get(x.substr(1), [])
	if not _m.groups.has(x) and not _is_list(x) and (_part("sides").has(x) or _part("people").has(x)):
		return [x]
	return _may_be_groups([x], can)


## Every group that could be "$it" or "$seen" in an event with this condition.
func _may_have_caused(when: Dictionary) -> Dictionary:
	var it := {}
	var seen := {}
	var open := [when]
	while not open.is_empty():
		var c: Dictionary = open.pop_back()
		for key in ["all", "any"]:
			open.append_array(c.get(key, []))
		for key in ["who", "gone", "half", "alive", "men", "vehicles", "arrived", "gave_up", "warned", "notices", "shot_at", "low_ammo", "captured", "wounded", "hears"]:
			if c.get(key) is String:
				for n in _all_under(c[key]) if not _is_somebody(c[key]) else [_group_of(c[key])]:
					it[n] = true
		if c.has("notices"):
			for n in _m.groups.keys() if not c.has("what") else [_group_of(c.what)] if _is_somebody(c.what) else _all_under(c.what):
				seen[n] = true
	return {"it": it.keys().filter(func(n): return _m.groups.has(n)), "seen": seen.keys().filter(func(n): return _m.groups.has(n))}


func _is_somebody(n: String) -> bool:
	return not _m.groups.has(n) and not _is_many(n)


# --- Facts. Those the game layer watches are asked again when it says so, the others at most once in a lap.

## Forgets the answers of the last lap, or everything about one group that has come or gone.
func _forget(group := "") -> void:
	_answers.clear()
	_wake("lap")
	if group == "":
		for key in _polled:
			_wake(key)
		return
	for key in _known.keys():
		if key in ["group " + group, "shot_at " + group, "captured " + group] or key.begins_with("inside %s " % group) or key.begins_with("hears %s " % group):
			_known.erase(key)
	_wake("group " + group)


func _ask_fact(key: String, call_: Callable):
	var answers := _known if _watched.has(key) else _answers
	if not answers.has(key):
		var answer = facts.watched(_watched[key]) if _watched.has(key) else call_.call()
		answers[key] = answer
		if answer == null and not _unanswered.has(key):
			_unanswered[key] = true
			_note("", "", "The game can't tell: %s" % key)
	return answers[key]


func _group(n: String):
	return _ask_fact("group " + n, func(): return facts.group(n))


func _strength(n: String) -> int:
	if _m.groups[n]["is"] != "here":
		return 0
	var f = _group(n)
	return int(f.get("vehicles" if s.groups[n].get("counted_in") == "vehicles" else "men", 0)) if f != null else 0


# These three exist only for a game layer that watches. null: it can't tell.
func _noticed(c: Dictionary):
	if not _is_list(c.notices) and not _is_list(c.get("what", "")):
		return _ask_fact(_notice_key(c), func(): return null)
	# The game tells how many each group has in sight, not which. So a list sees as many as the one of them that sees the most.
	var best = null
	for who in _all_in(c.notices):
		var sum := {"count": 0}
		for one in _questions(c.merged({"notices": who}, true)):
			var known = _ask_fact(_notice_key(one), func(): return null)
			if known == null:
				continue
			if known.count > 0 and sum.count == 0:
				sum["asked"] = one
			sum.count += known.count
			best = sum if best == null or sum.count > best.count else best
	return best


func _is_shot_at(n: String):
	return _ask_fact("shot_at " + n, func(): return null)


func _hears(n: String, sound: String):
	return _ask_fact("hears %s %s" % [n, sound], func(): return null)


func _is_low(n: String):
	return _ask_fact("low_ammo " + n, func(): return null)


func _is_ruined(place: String):
	return _ask_fact("ruined " + place, func(): return facts.ruined(place) if facts.has_method("ruined") else null)


func _has_given_up(n: String):
	return _ask_fact("captured " + n, func(): return null)


# --- Lists of groups, and all groups of a side

func _is_list(n) -> bool:
	return not _lists.is_empty() and n is String and _lists.has(n)


## The groups of a list. Of anything else only itself.
func _all_in(n) -> Array:
	if not _is_list(n):
		return [n]
	_work += _lists[n].size()
	return _lists[n]


func _side_groups(side) -> Array:
	var all: Array = _on_side.get(side, [])
	_work += all.size()
	return all


## Whether it is asked group by group: a list or a side.
func _is_many(n) -> bool:
	return _is_list(n) or not _m.groups.has(n) and _part("sides").has(n)


func _all_under(n) -> Array:
	return _side_groups(n) if _is_many(n) and not _is_list(n) else _all_in(n)


func _first_of(all: Array, which: Callable) -> String:
	for n in all:
		if which.call(n) == true:
			return n
	return ""


## "men", "vehicles", "men_at_start" or "vehicles_at_start" of all that are on the field.
func _added_up(all: Array, what: String) -> int:
	var sum := 0
	for n in all:
		var g = _group(n) if _m.groups.has(n) and _m.groups[n]["is"] == "here" else null
		sum += int(g.get(what, 0)) if g != null else 0
	return sum


## How many "men" or "vehicles" of these are lost, also of those who came before the ones that are there now.
func _lost(all: Array, what: String) -> int:
	var sum := 0
	for n in all:
		if not _m.groups.has(n):
			continue
		sum += int(_m.groups[n].get("fell", [0, 0])[0 if what == "men" else 1])
		var g = _group(n) if _m.groups[n]["is"] == "here" else null
		if g != null:
			sum += maxi(0, int(g.get(what + "_at_start", 0)) - int(g.get(what, 0)))
	return sum


## How many seats of a side have a player.
func _playing(side: String) -> int:
	return _m.seats.keys().filter(func(n): return _m.seats[n] == "player" and s.seats[n].side == side).size()


## Whether everybody who is left has given up. null if the game can't tell.
func _have_given_up(all: Array):
	var some = null
	for n in all:
		var up = _has_given_up(n)
		if up != true and _strength(n) > 0:
			return up
		some = up if some == null or up == true else some
	return some


## The questions about single groups that make up one about lists.
func _questions(c: Dictionary) -> Array:
	var out := []
	for who in _all_in(c.notices):
		for what in _all_in(c.what) if c.has("what") else [""]:
			var one: Dictionary = c.duplicate()
			one.notices = who
			if c.has("what"):
				one.what = what
			out.append(one)
	return out


## Where a group, person or place is, as [x, z]. null if it is nowhere, or the game layer can't tell.
func _where(n: String):
	return facts.where(n) if facts.has_method("watch") and facts.has_method("where") else null


func _inside(n: String, place: String) -> int:
	var a = _ask_fact("inside %s %s" % [n, place], func(): return facts.inside(n, place))
	return int(a) if a != null else 0


func _side_inside(side: String, place: String) -> int:
	var a = _ask_fact("side %s %s" % [side, place], func(): return facts.side_inside(side, place))
	return int(a) if a != null else 0


## How many of a side have come to a place. Whoever a place goes along with is always in it, so they don't count themselves:
## "West is around Tomas" asks for others, also when Tomas is of West.
func _side_near(side: String, place: String) -> int:
	var own := _goes_with(place)
	return maxi(0, _side_inside(side, place) - (_men_inside(own, place) if own != "" and s.groups[own].side == side else 0))


## The same as `_inside`, but always in men, as a side is counted. Of a group that is counted in vehicles the game layer
## tells only how many vehicles are in the place, so as large a part of their crews counts.
func _men_inside(n: String, place: String) -> int:
	var there := _inside(n, place)
	if there == 0 or s.groups[n].get("counted_in") != "vehicles":
		return there
	var f = _group(n)
	return ceili(float(f.get("men", 0)) * there / maxi(there, int(f.get("vehicles", 0)))) if f != null else there


## The group that a place goes along with, also as the group of a person. "" for places that don't.
func _goes_with(place: String) -> String:
	var who = s.get("places", {}).get(place, {}).get("around", "")
	if who == "" or s.groups.has(who):
		return who
	for n in s.groups:
		if who in s.groups[n].get("people", []):
			return n
	return ""


func _person(n: String):
	if s.get("people", {}).get(n, {}).has("gone"):          # died in an earlier mission of the campaign
		return "dead"
	return _ask_fact("person " + n, func(): return facts.person(n))


# --- Posts: who takes over a command

func _posts() -> void:
	for n in _m.posts:
		var post: Dictionary = _m.posts[n]
		if post.holder != "" and _is_out(post, s.posts[n]):
			_note("", "", "Nobody holds \"%s\" now, because %s is out." % [n, post.holder])
			post.out[post.holder] = true
			post.holder = ""
			post.hurt = -1.0
			post.until = _m.t + _time(s.posts[n].get("takes", "0:20"))
			_wake("post " + n)
		if post.holder == "" and _m.t >= post.until - 0.001:
			for person in s.posts[n].held_by:
				if not post.out.has(person) and _can_command(person):
					post.holder = person
					_note("", "", "%s holds \"%s\" now." % [person, n])
					_wake("post " + n)
					break
		if s.posts[n].get("while_vacant") == "hold":
			_stop_or_go_on(post, s.posts[n].get("leads", []))


func _can_command(person: String) -> bool:
	return _person(person) in ["well", null] and _has_given_up(person) != true


## Whoever is badly wounded is out only after a while: a medic may bring them back.
func _is_out(post: Dictionary, about: Dictionary) -> bool:
	if _can_command(post.holder):
		post.hurt = -1.0
		return false
	if _person(post.holder) != "wounded":
		return true
	if post.hurt < 0.0:
		post.hurt = _m.t
	return _m.t - post.hurt >= _time(about.get("takes", "0:20")) - 0.001


## Groups that the AI leads stop while nobody commands them. Each is stopped once, so that the story can take it back.
func _stop_or_go_on(post: Dictionary, leads: Array) -> void:
	for g in leads:
		var group_: Dictionary = _m.groups[g]
		if post.holder == "":
			if group_["is"] == "here" and group_.owner == "ai" and not post.stopped.has(g) and _strength(g) > 0:
				var at = _where(g)
				if at == null:
					_once("stop " + g, "The game can't tell where \"%s\" is, so it doesn't stop." % g)
					continue
				var aim = group_.get("aim", "")
				_own(g, "story")
				post.stopped[g] = [_command(g, {"do": "hold", "place": at}), aim]
		elif post.stopped.has(g):
			if group_["is"] == "here" and group_.owner == "story" and group_.order == post.stopped[g][0]:
				_own(g, "ai", post.stopped[g][1])
			post.stopped.erase(g)


# --- Values

func _value(n: String):
	return _m["values"][n] if _m["values"].has(n) else _m.remember.get(n)


func _set_value(n: String, to) -> void:
	if _m["values"].has(n):
		_m["values"][n] = _within(s["values"][n], to)
		_wake("value " + n)
	elif _m.remember.has(n):
		_m.remember[n] = _within(s.remember[n], to)
		_wake("value " + n)


static func _within(v: Dictionary, to):
	match v.get("type"):
		"switch":
			return to if to is bool else false
		"number":
			if not (to is float or to is int):
				return v.get("start", 0)
			return v.least if v.has("least") and to < v.least else (v.most if v.has("most") and to > v.most else to)
	return to if to in v.get("of", []) else v.get("start", "")


static func _nothing(v: Dictionary):
	return false if v.get("type") == "switch" else 0


func _count_down() -> void:
	for n in _m.falling.keys():
		while _m.falling.has(n) and _m.t >= _m.falling[n] - 0.002:
			_m.falling[n] = snappedf(_m.falling[n] + 1.0, 0.000001)
			_set_value(n, maxf(0.0, _value(n) - 1) if _value(n) is float else maxi(0, _value(n) - 1))
			if _value(n) <= 0:
				_run_out(n)


func _run_out(n: String) -> void:
	_m.falling.erase(n)
	_m.ran_out[n] = true
	_wake("value " + n)
	_note("", "countdown", "\"%s\" has run out" % n)


## Numbers on the screen, and goals with a value in their text, are told once more when they have changed.
func _told_again() -> void:
	for n in _m.counters:
		var c: Dictionary = _m.counters[n]
		var to := _ears(c.get("for", c.to))
		if to != c.to:                     # somebody left or came back, so somebody else reads it now
			_show({"m": "counter", "to": c.to, "counter": n, "state": "gone"})
			c.to = to
			c.told = null
		var now := [_value(n), _values_in(c.text)]
		if c.told == null or JSON.stringify(_whole(now)) != c.told:
			c.told = JSON.stringify(_whole(now))
			_show(_counter_message(n))
	for n in _m.goals:
		var g: Dictionary = _m.goals[n]
		if g.state == "open" and g.has("with") and _values_in(s.goals[n].text) != g.with:
			_show_goal(n)


func _counter_message(n: String) -> Dictionary:
	var c: Dictionary = _m.counters[n]
	var message := {"m": "counter", "to": c.to, "counter": n, "text": c.text, "have": _value(n), "unit": c.unit, "state": "open"}
	if c.of != null:
		message["need"] = c.of
	return _with_values(message)


## The values whose names stand in a text between { and }, with what they are now.
func _values_in(text) -> Dictionary:
	if not text is String:
		return {}
	if not _names_told.has(text):
		_names_told[text] = names_in(text)
	var out := {}
	for n in _names_told[text]:
		if _value(n) != null:
			out[n] = _value(n)
	return out


## The names in "Wave {waves}, {time_left:time} left".
static func names_in(text: String) -> Array:
	var out := {}
	if text.contains("{"):
		for found in _in_braces().search_all(text):
			out[found.get_string(1)] = true
	return out.keys()


static func _in_braces() -> RegEx:
	return RegEx.create_from_string("\\{([a-z][a-z0-9_]*)(:time)?\\}")


## A text with its values filled in. `values` came with the message.
static func filled(text: String, values: Dictionary) -> String:
	for n in values:
		var v = values[n]
		var number: bool = v is int or v is float
		text = text.replace("{%s:time}" % n, "%d:%02d" % [int(v) / 60, int(v) % 60] if number else str(v))
		text = text.replace("{%s}" % n, str(int(v)) if number and v == floorf(v) else str(v))
	return text


## Adds the values that the texts of a message need, because only the engine knows them.
func _with_values(message: Dictionary) -> Dictionary:
	var with := {}
	for key in TOLD:
		if message.has(key):
			with.merge(_values_in(message[key]))
	for text in message.get("choices", []):
		with.merge(_values_in(text))
	if not with.is_empty():
		message["with"] = with.merged(message.get("with", {}))
	return message


# --- Calls: what a player can ask for with a button

func _find_call(c: Dictionary, event: String) -> void:
	for word in ["all", "any"]:
		for x in c.get(word, []):
			_find_call(x, event)
	if c.has("called"):
		c["event"] = event
		_calls[event] = c


## Once a lap. The button is there while the event could still run, and can be pressed when only the call is missing.
func _offer_calls() -> void:
	for n in _calls:
		var now := _offer(n)
		if now.is_empty():
			if _m.calls.has(n):
				_show({"m": "call", "to": _m.calls[n].to, "call": n, "state": "gone"})
				_m.calls.erase(n)
			continue
		if _m.calls.has(n) and _m.calls[n].to != now.to:      # somebody else has the button from now on
			_show({"m": "call", "to": _m.calls[n].to, "call": n, "state": "gone"})
			_m.calls.erase(n)
		if not _m.calls.has(n) or JSON.stringify(_whole(now)) != JSON.stringify(_whole(_m.calls[n])):
			_m.calls[n] = now.duplicate(true)
			_show(now)


func _offer(n: String) -> Dictionary:
	var state: Dictionary = _m.events[n]
	var about: Dictionary = _events_[n]
	if not state.on or _m.stopped != "" or state.runs >= about.most or s.events[n].get("stage", _m.stage) != _m.stage:
		return {}
	var c: Dictionary = _calls[n]
	var out := {"m": "call", "to": _ears(c.get("to", _everybody())), "call": n, "text": c.called, "state": "ready"}
	if s.events[n].get("repeat") != null and s.events[n].repeat.has("most"):
		out["left"] = about.most - int(state.runs)
	if state.runs > 0 and _m.t - state.last < about.rest - 0.001:
		out.state = "rests"
		out["until"] = snappedf(state.last + about.rest, 0.01)
	elif state.runs > 0 and _is_under_way(n):
		out.state = "busy"
	else:
		_presume = true
		if not _judge(_when_of(n), {"dice": {}, "dice_at": 0.0})[0]:
			out.state = "busy"
		_presume = false
		if _too_much(n):
			return {}
	return _with_values(out)


func _call(message: Dictionary) -> void:
	var n = message.get("call")
	var seat = message.get("seat")
	if not n is String or not _m.calls.has(n) or _m.calls[n].state != "ready" or _m.called.has(n) or _m.seats.get(seat) != "player":
		return
	if not _m.calls[n].to in [seat, s.seats[seat].side, "everyone"]:
		return
	_m.called[n] = true
	_note(n, "", "called by \"%s\"" % seat)
	_wake("call " + n)


# --- Goals and the end

## Whether people lead more than one side, and so play against each other.
func _against() -> bool:
	return _led.size() > 1


## Who sees what isn't meant for anybody in particular.
func _everybody() -> String:
	return "everyone" if _against() else _players


func _side_of_goal(n: String) -> String:
	return s.goals[n].get("side", _players)


## How long a goal takes, in seconds. A sum is worked out once, when it is first asked for, so that the goal keeps its time.
func _goal_time(n: String) -> float:
	var to = s.goals[n]["for"]
	if not (to is String and to.begins_with("=")):
		return _time(to)
	var known = _m.goals[n].get("for")
	if known == null or known[0] != to:
		known = [to, _time(_fill(_ready(to, "for"), {}))]
		_m.goals[n]["for"] = known
	return known[1]


# The side itself if people lead it, otherwise the first that they lead.
func _own_side(side: String) -> String:
	return side if side in _led else _players


# Whether this goal is done when the battle ends, as long as nothing has made it fail.
func _lasts(n: String) -> bool:
	return s.goals[n].do == "keep_alive" or s.goals[n].get("unless_failed") == true


func _open(n: String) -> void:
	if s.goals[n].do == "keep_alive" and s.get("people", {}).get(s.goals[n].get("person", ""), {}).has("gone"):
		_m.goals[n].state = "gone"           # they died in an earlier mission, so it counts for nothing, or nobody could win
		_m.goals[n]["never_open"] = true
		return
	_m.goals[n].state = "open"
	_wake("goal " + n)
	_m.goals[n].since = _m.t
	_note("", "goal", "\"%s\" is open" % n)
	_show_goal(n)


## Whom the players of a side lead at this moment, for "get everybody out". The group that the place goes along with is always there.
func _with_players(side: String, place: String) -> Array:
	var own := _goes_with(place)
	return _m.groups.keys().filter(func(n: String) -> bool: return n != own and s.groups[n].side == side and _m.groups[n]["is"] == "here" and _m.groups[n].owner == "player")


func _close(n: String, state: String) -> void:
	var g: Dictionary = _m.goals[n]
	if g.state in ["done", "failed", "gone"]:
		return
	g.state = state
	_wake("goal " + n)
	_note("", "goal", "\"%s\" is %s" % [n, state])
	_show_goal(n)
	if state == "done":
		for a in _part("achievements"):
			if s.achievements[a].get("goal") == n and not s.achievements[a].has("ending"):
				_earn(a, _side_of_goal(n))
		for other in _m.goals:
			if s.goals[other].get("after") == n and _m.goals[other].state == "waits":
				_open(other)


func _goals() -> void:
	var passed: float = _m.t - _m.goals_at
	_m.goals_at = _m.t
	for n in _m.goals:
		if _m.goals[n].state == "open":
			_goal(n, passed)
	_verdict()
	_wiped_out()


func _goal(n: String, passed: float) -> void:
	var g: Dictionary = s.goals[n]
	var state: Dictionary = _m.goals[n]
	var own := _side_of_goal(n)
	var ours := 0
	var others := 0
	if g.do in ["take", "hold"]:
		for side in s.sides:
			if side == own:
				ours = _side_inside(side, g.place)
			else:
				others += _side_inside(side, g.place)
	match g.do:
		"take":
			if ours > 0 and others == 0:
				_close(n, "done")
		"hold":
			if ours > 0 and others == 0:
				state.held = snappedf(state.held + passed, 0.000001)
				state.had = true
				state.lost = 0.0
			elif ours == 0 and others > 0 and state.had:
				state.lost = snappedf(state.lost + passed, 0.000001)
			else:
				state.lost = 0.0
			if state.held >= _goal_time(n) - 0.001:
				_close(n, "done")
			elif state.lost >= RETAKEN - 0.001:
				_close(n, "failed")
		"reach":
			var there := _side_near(own, g.place)
			var need := 1
			if g.has("group"):
				there = _inside(g.group, g.place) if _m.groups[g.group]["is"] == "here" else 0
				if g.get("share", "any") != "any":
					var left := _strength(g.group)
					need = maxi(1, left if g.share == "all" else ceili(left / 2.0))
			elif g.get("share", "any") != "any":
				var left := 0
				there = 0
				for one in _with_players(own, g.place):
					there += _inside(one, g.place)
					left += _strength(one)
				need = maxi(1, left if g.share == "all" else ceili(left / 2.0))
			if there >= need:
				_close(n, "done")
		"destroy":
			if _is_many(g.group):
				if _are_destroyed(_all_under(g.group), state):
					_close(n, "done")
			elif _m.groups[g.group]["is"] == "here" and _group(g.group) != null and _strength(g.group) == 0:
				_close(n, "done")
		"survive":
			if _m.t - state.since >= _goal_time(n) - 0.001 and _somebody_lives(own):
				_close(n, "done")
		"keep_alive":
			if g.has("person") and _person(g.person) == "dead":
				_close(n, "failed")
			elif g.has("group") and _m.groups[g.group]["is"] == "here" and _group(g.group) != null and _strength(g.group) == 0:
				_close(n, "failed")
	if state.state == "open" and _m.t - state.shown_at >= 0.999 and _as_one(_progress(n)) != state.shown:
		_show_goal(n)


## Whether this side has somebody left. A side that had nobody on the field yet counts as alive.
func _somebody_lives(side: String) -> bool:
	var there := _side_groups(side).filter(func(n): return _m.groups[n]["is"] in ["here", "comes"])
	return there.is_empty() or there.any(func(n): return _m.groups[n]["is"] == "comes" or _group(n) == null or _strength(n) > 0)


## [have, need, unit], or [-1] when there is nothing to count.
func _progress(n: String) -> Array:
	var g: Dictionary = s.goals[n]
	match g.do:
		"hold":
			return [int(minf(_m.goals[n].held, _goal_time(n)) + 0.001), int(_goal_time(n)), "seconds"]
		"survive":
			return [int(minf(_m.t - _m.goals[n].since, _goal_time(n)) + 0.001), int(_goal_time(n)), "seconds"]
		"destroy":
			if g.get("count", false) == true:
				var lost := 0
				var left := 0
				for one in _all_under(g.group):
					lost += _lost([one], "vehicles" if s.groups[one].get("counted_in") == "vehicles" else "men")
					left += _strength(one)
				return [lost, lost + left, "count"] if lost + left > 0 else [-1]
	return [-1]


## Both numbers of a goal in one, because the second one can change as well.
static func _as_one(p: Array) -> int:
	return p[0] if p.size() < 2 else p[0] + p[1] * 1000000


## Whether nobody of several groups is left, and none of them can still come.
func _are_destroyed(all: Array, state: Dictionary) -> bool:
	var some := false
	var away := []
	for n in all:
		match _m.groups[n]["is"]:
			"comes":
				return false
			"here":
				if _group(n) == null or _strength(n) > 0:
					return false
				some = true
				away.append(n)
			"waits", "removed", "lost":
				away.append(n)
	if not some or _m.t - state.get("asked_at", -10.0) < 0.999:
		return false
	state["asked_at"] = _m.t
	return not _any_to_come(away)


func _goal_message(n: String) -> Dictionary:
	var g: Dictionary = s.goals[n]
	var message := {"m": "goal", "t": _m.t, "to": g.get("heard_by", _side_of_goal(n)), "goal": n, "state": _m.goals[n].state, "text": g.text,
		"optional": g.get("optional", false)}
	var p := _progress(n)
	if p[0] >= 0:
		message.merge({"have": p[0], "need": p[1], "unit": p[2]})
	return _with_values(message)


func _show_goal(n: String) -> void:
	_m.goals[n].shown = _as_one(_progress(n))
	_m.goals[n].shown_at = _m.t
	var with := _values_in(s.goals[n].text)
	if not with.is_empty():
		_m.goals[n]["with"] = with
	_show(_goal_message(n))


## When the goals decide: first who won, then the steps and talks this set off, then the end.
func _verdict() -> void:
	if s.get("ends_by", "goals") != "goals":
		return
	if _m.verdict == null:
		var says := _all_say()
		if says.values().all(func(x): return x == ""):
			return
		var verdict := {"result": says.get(_players, ""), "side": _players, "at": _m.t}
		if _against():
			var how := _who_wins(says)
			if how.is_empty():
				for side in says:
					if says[side] == "lost":
						_put_out(side, false)
				return
			verdict.merge(how, true)
		_m.verdict = verdict
		_note("", "", "The goals say: %s. What this set off is finished first." % _told_result(verdict.result, verdict.side))
		return
	# A goal that counts once it is open was opened by what this set off, such as an answer: the mission goes on.
	if _m.verdict.result == "won" and _goals_say(_m.verdict.side) == "" and not (_against() and _still_in().all(func(side): return side == _m.verdict.side or _goals_say(side) == "lost")) \
		and _m.goals.keys().any(func(n): return _m.goals[n].state == "open" and s.goals[n].get("once_open") == true and _side_of_goal(n) == _m.verdict.side):
		_m.verdict = null
		_note("", "", "A goal that counts was opened, so the mission goes on.")
		return
	var since: float = _m.t - _m.verdict.at
	var busy: bool = _m.runs.any(func(r): return r.began >= _m.verdict.at) or _m.speaking != null or _m.ask != null or not _m.queue.is_empty()
	# What an answer or the end of a talk sets off begins a moment later.
	if busy:
		_m.verdict["busy_at"] = _m.t
	elif _m.t - _m.verdict.get("busy_at", -1.0) < 0.499:
		busy = true
	if (since >= 0.999 and not busy) or since >= LAST_WORDS - 0.001:
		_end(_m.verdict.result, _m.verdict.result, "", _m.verdict.get("side", ""))


## Whether this goal was taken away, or waits for one that was. Nobody can be asked to do it, unless a step opens it.
func _is_goal_out(n: String) -> bool:
	for i in _m.goals.size():               # goals may wait in a circle
		if _m.goals[n].state != "waits":
			return _m.goals[n].state == "gone"
		n = s.goals[n].get("after", "")
		if not _m.goals.has(n):
			return false
	return false


## What the goals of one side say about it: "won", "lost" or "" as long as nothing is decided.
func _goals_say(side: String) -> String:
	var counted: Array = _m.goals.keys().filter(func(n): return not _is_goal_out(n) and s.goals[n].get("optional", false) != true and _side_of_goal(n) == side \
		and not (_m.goals[n].state == "waits" and s.goals[n].get("once_open") == true))
	if counted.any(func(n): return _m.goals[n].state == "failed"):
		return "lost"
	var guards: Array = counted.filter(func(n): return _lasts(n) and _m.goals[n].state == "open")
	return "won" if guards.size() < counted.size() and counted.all(func(n): return n in guards or _m.goals[n].state == "done") else ""


func _all_say() -> Dictionary:
	var says := {}
	for side in _still_in() if _against() else _led:
		says[side] = _goals_say(side)
	return says


## The sides that people lead and that aren't out. Between two sides both of them, until the end.
func _still_in() -> Array:
	return _led.filter(func(side): return not _side_is_out(side))


func _side_is_out(side: String) -> bool:
	return _m.get("out", {}).has(side)


## Between sides that people lead: whoever did all of their goals wins, or whoever is left when all others have failed.
## If several get there at the same moment, or nobody is left, nobody wins. {} if some have failed and others fight on.
func _who_wins(says: Dictionary) -> Dictionary:
	var won: Array = says.keys().filter(func(side): return says[side] == "won")
	if won.size() == 1:
		return {"result": "won", "side": won[0]}
	var left: Array = says.keys().filter(func(side): return says[side] != "lost")
	if won.is_empty() and left.size() > 1:
		return {}
	return {"result": "won", "side": left[0]} if won.is_empty() and left.size() == 1 else {"result": "lost", "side": ""}


## With more than two sides that people lead: this one has lost, and the others fight on. Its men belong to the AI from now
## on, and whoever led them watches.
func _put_out(side: String, nobody_left: bool) -> void:
	_m.get_or_add("out", {})[side] = _m.t
	_note("", "", "%s is out. The others fight on." % side)
	for n in _m.goals:
		if _side_of_goal(n) == side and s.goals[n].get("optional", false) != true and _m.goals[n].state == "open":
			_close(n, "failed")
	for n in _m.groups:
		if s.groups[n].side == side and _m.groups[n].owner == "player":
			_own(n, "ai")
	_show({"m": "card", "text": "You are out", "sub": "You have nobody left. The others fight on, and you can watch." if nobody_left \
		else "A goal of yours has failed. The others fight on, and you can watch.", "seconds": 9.0 * _pace(), "to": side})
	for other in _still_in():
		_show({"m": "card", "text": "%s is out" % "{_who}", "sub": "", "names": {"_who": s.sides[side].get("name", side)}, "seconds": 5.0 * _pace(), "to": other})


func _told_result(result: String, side: String) -> String:
	if not _against():
		return result
	return "nobody has won" if side == "" else "%s has %s" % [side, result]


## Whoever has nobody left to lead has lost. If that is true of all sides, nobody wins.
func _wiped_out() -> void:
	if _m.end != null or s.get("wiped_out", "lost") != "lost" or _m.verdict != null:
		return
	var over := _still_in().filter(_is_wiped_out)
	var left := _still_in().filter(func(side): return not side in over)
	if over.is_empty():
		return
	if not _against():
		_note("", "", "No player has anyone left to lead, and nobody is still to come.")
		_end("lost", "lost", "", "", "everyone")
	elif _still_in().all(func(side): return _m.left[side].wiped >= 0.0):
		_note("", "", "Nobody has anyone left to lead, and nobody is still to come.")
		_end("lost", "lost", "", "", "everyone")
	else:
		_note("", "", "No player of %s has anyone left to lead, and nobody is still to come." % " or ".join(over))
		if left.size() == 1:
			_end("won", "won", "", left[0], over[0])
		else:
			for side in over:
				_put_out(side, true)


## Whether nobody of this side has had anyone left for long enough.
func _is_wiped_out(side: String) -> bool:
	if not _ours.has(side):
		_ours[side] = _part("groups").keys().filter(func(n): return s.groups[n].has("seat") and _own_side(s.groups[n].side) == side)
	var left: Dictionary = _m.left[side]
	var ours: Array = _ours[side]
	var by_side: bool = ours.is_empty()
	if by_side:
		ours = _m.groups.keys().filter(func(n): return s.groups[n].side == side)
	else:
		# Men without a role can be theirs all the same: open to everybody on this side, or handed over by a step.
		ours = ours + _side_groups(side).filter(func(n): return not s.groups[n].has("seat") and (_m.groups[n].owner == "player" or _players_may(n) \
			or _m.groups[n]["is"] == "waits" or _strength(n) > 0))
	var gone: bool = not ours.is_empty()
	var doubtful := []
	for n in ours:
		if not gone:
			break
		var state: Dictionary = _m.groups[n]
		if state["is"] == "comes":
			gone = false
		elif state["is"] == "waits":
			doubtful.append(n)
		elif state["is"] == "here" and (_group(n) == null or _strength(n) > 0):
			# Men whom the story or the AI leads don't keep a player in the battle, unless they can still become theirs.
			# Whom they can take over at any time, or have only lent to the host of Gods Eye View, does.
			if by_side or not left.led or state.owner == "player" or state.get("lent", false) or _players_may(n):
				gone = false
			else:
				doubtful.append(n)
		elif _comes_again and state["is"] != "left_out":
			doubtful.append(n)
	if gone and not doubtful.is_empty():
		if left.hope_at < 0.0 or _m.t - left.hope_at >= 0.999:
			left.hope_at = _m.t
			left.hope = _any_to_come(doubtful, not by_side)
		gone = not left.hope
	if not gone:
		left.wiped = -1.0
		return false
	if left.wiped < 0.0:
		left.wiped = _m.t
		left.quiet = _m.t
	if facts != null and facts.has_method("may_yet_come") and facts.may_yet_come(side):
		left.quiet = _m.t                  # the host is about to bring somebody
	if (not _m.runs.is_empty() or _m.speaking != null or _m.ask != null) and _m.t - left.wiped < LAST_WORDS:
		left.quiet = _m.t
	return _m.t - left.quiet >= WIPED_OUT - 0.001


# --- What can still happen

## Whether an event may still send one of these groups, or hand it to a player. `to_lead`: men without a role, who come for
## the story or the AI, don't count unless an event may hand them over.
func _any_to_come(groups: Array, to_lead := false) -> bool:
	var can := _what_can_happen()
	return can.has("anything") or groups.any(func(n):
		var led: bool = can.has("lead " + n) or can.has("lead $")
		if _m.groups[n]["is"] == "here" and _strength(n) > 0:
			return led
		return _may_come(can, n) and (led or not to_lead or _seat_of_group(n) != "" or _m.groups[n].owner == "player" or _players_may(n)))


## What the events may still do, as "send column" or "said bridge_taken". It starts with nothing and adds what
## follows from the rest until nothing new comes up, so events that only wait for each other don't count.
## What can't be told counts as possible.
func _what_can_happen() -> Dictionary:
	var can := {}
	if _m.stopped != "":
		return can
	_ahead = PARTS_AHEAD
	_walked.clear()
	for n in _m.falling:
		can["add " + n] = true
	for run in _m.runs:
		_add_steps(can, _events_[run.event].do, {}, true)
	var before := -1
	var rounds := 0
	var settled := {}
	while can.size() > before:
		rounds += 1
		if rounds > LOOK_AHEAD or _ahead <= 0:
			can["anything"] = true
			break
		before = can.size()
		_walked.clear()
		for n in _m.goals:
			if _may_be_done(can, n):
				can["done " + n] = true
		for n in _order_of_events:
			if not settled.has(n) and _may_run(can, n):
				can["event " + n] = true
				if _add_steps(can, _events_[n].do, {}, false):
					settled[n] = true
			if _ahead <= 0:
				can["anything"] = true
				return can
	return can


func _may_run(can: Dictionary, n: String) -> bool:
	var e: Dictionary = s.events[n]
	var state: Dictionary = _m.events[n]
	if state.runs > 0 and (e.get("repeat") == null or state.runs >= int(e.repeat.get("most", state.runs + 1))):
		return false
	if not state.on and not can.has("on " + n):
		return false
	if e.has("stage") and e.stage != _m.stage and not can.has("stage " + e.stage):
		return false
	return _may_be(can, _events_[n].when)


func _may_be_done(can: Dictionary, n: String) -> bool:
	var g: Dictionary = s.goals[n]
	var state: String = _m.goals[n].state
	if state in ["done", "failed", "gone"]:
		return state == "done"
	if can.has("finish " + n):
		return true
	if g.do == "story" or (state == "waits" and not can.has("start " + n) and not can.has("done " + g.get("after", ""))):
		return false
	if g.do == "keep_alive":
		return true
	return _somebody_may_be(can, g.group if g.has("group") else _side_of_goal(n))


## Whether an event may send this group, which isn't there or has nobody left.
func _may_come(can: Dictionary, n: String) -> bool:
	if _m.groups[n]["is"] == "left_out":
		return false
	if _m.groups[n]["is"] != "waits":
		return s.groups[n].get("people", []).is_empty() and (can.has("again " + n) or can.has("again $"))
	return can.has("send " + n) or can.has("send $")


## Whether this group has somebody left, or may still come.
func _may_be_there(can: Dictionary, n: String) -> bool:
	match _m.groups[n]["is"]:
		"comes": return true
		"here":
			if _group(n) == null or _strength(n) > 0:
				return true
	return _may_come(can, n)


## The same for whoever a condition can ask about: a group, a list or side, or a person. What can't be told, such as "$it", may be.
func _somebody_may_be(can: Dictionary, who) -> bool:
	if _m.groups.has(who) or _is_many(who):
		return _all_under(who).any(func(n): return _may_be_there(can, n))
	return not s.get("people", {}).has(who) or _person(who) != "dead"


## Whether this condition is true or may become true.
func _may_be(can: Dictionary, c: Dictionary) -> bool:
	_ahead -= 1
	if _ahead <= 0 or _work > WORK_IN_MOMENT:
		return true
	if c.has("all"):
		return c.all.all(func(x): return _may_be(can, x))
	if c.has("any"):
		return c.any.any(func(x): return _may_be(can, x))
	if c.has("called"):
		return _m.seats.values().has("player")
	if c.has("chance"):                  # asking for real would throw the dice
		return not _is_fixed(c) or c.chance > 0
	if c.has("not") or not _is_fixed(c) or _judge(c, {})[0]:
		return true
	if c.has("after"):
		return not c.has("since") or _m.events[c.since].runs > 0 or can.has("event " + c.since)
	if c.has("enters"):
		return _somebody_may_be(can, c.who)
	if c.has("holds"):
		return _somebody_may_be(can, c.side)
	for word in ["gone", "half", "alive", "men", "vehicles", "arrived"]:
		if c.has(word):
			return _all_under(c[word]).any(func(n): return _m.groups.has(n) and _may_be_there(can, n))
	for word in ["notices", "shot_at", "low_ammo", "captured", "hears"]:
		if c.has(word):
			return _somebody_may_be(can, c[word])
	if c.has("held") or c.has("vacant"):
		var post: Dictionary = _m.posts[c.get("held", c.get("vacant"))]
		return post.holder != "" or s.posts[c.get("held", c.get("vacant"))].held_by.any(func(x): return x == c.get("by", x) and not post.out.has(x) and _person(x) != "dead")
	if c.has("warned"):
		return can.has("warn " + c.warned) or can.has("warn $")
	if c.has("started"):
		var after: String = s.goals[c.started].get("after", "")
		return can.has("start " + c.started) or can.has("finish " + c.started) or can.has("fail " + c.started) or can.has("done " + after)
	if c.has("done"):
		return can.has("done " + c.done)
	if c.has("failed"):
		# Only these two fail by themselves, and with more than two sides those of a side that is out.
		return _m.goals[c.failed].state in ["waits", "open"] and (s.goals[c.failed].do in ["hold", "keep_alive"] or _led.size() > 2 or can.has("fail " + c.failed))
	if c.has("said"):
		return can.has("said " + c.said)
	if c.has("ran_out"):
		return _m.falling.has(c.ran_out) or can.has("countdown " + c.ran_out)
	if c.has("value"):
		return can.has("add " + c.value) or can.get("set " + c.value, []).any(func(to): return _would_do(c, to))
	return true


## Whether a value set to this would meet the condition.
static func _would_do(c: Dictionary, to) -> bool:
	if to is Sum or to is String and to.begins_with("$"):
		return true
	if c.has("equals"):
		return _same(to, c.equals)
	if c.has("at_least") or c.has("at_most"):
		return true                      # limits may change the number on its way
	return to is bool and to


## Adds what these steps do. Returns false if they get stuck before the end. Steps that are under way may be past
## the place where they would get stuck now, so then all of them count.
func _add_steps(can: Dictionary, steps: Array, fill: Dictionary, under_way: bool, depth := 0) -> bool:
	for bare in steps:
		if bare.has("inner"):
			if bare.has("return") or bare.has("break"):
				return true
			_add_inner(can, bare, fill, under_way, depth)
			continue
		_ahead -= _parts(bare)
		if _ahead <= 0 or depth > OWN_STEP_DEPTH:
			_ahead = 0
			return true
		var step: Dictionary = _fill(bare, fill, false)
		if step.has("use"):
			var blanks := {}
			for b in s.own_steps[step.use].get("blanks", {}):
				blanks[b] = step[b]
			var key := "%s %s %s" % [step.use, under_way, JSON.stringify(blanks)]
			if not _walked.has(key):         # once is enough, however often it is used
				_walked[key] = _add_steps(can, _own_steps_[step.use].do, blanks, under_way, depth + 1)
			if not _walked[key] and not step.get("meanwhile", false):
				return false
		elif step.has("wait_until"):
			if not under_way and not step.has("give_up") and not step.get("meanwhile", false) and not _may_be(can, step.wait_until):
				return false
		elif step.has("set"):
			_add_value(can, step.set, step.to)
		elif step.has("countdown"):
			can["countdown " + step.countdown] = true
			can["add " + step.countdown] = true
		elif step.has("talk"):
			can["said " + step.talk] = true
			for choice in s.talks[step.talk].get("then_ask", {}).get("choices", []):
				for n in choice.get("set", {}):
					_add_value(can, n, choice.set[n])
		elif step.has("owner"):
			if step.to == "player":
				can["lead " + ("$" if step.owner.begins_with("$") else step.owner)] = true
		elif step.has("may_lead"):
			if step.on:
				can["lead " + ("$" if step.may_lead.begins_with("$") else step.may_lead)] = true
		elif step.has("warn"):
			for n in step.warn:
				can["warn " + ("$" if n.begins_with("$") else n)] = true
		elif step.has("event"):
			if step.on:
				can["on " + step.event] = true
		else:
			if step.has("send") and step.has("anew"):
				can["again " + ("$" if step.send.begins_with("$") else step.send)] = true
			for word in ["send", "start", "finish", "fail", "add", "stage"]:
				if step.has(word):
					can[word + " " + ("$" if step[word].begins_with("$") else step[word])] = true
	return true


func _add_inner(can: Dictionary, step: Dictionary, fill: Dictionary, under_way: bool, depth: int) -> void:
	_ahead -= 1 + (_parts(step["if"]) if step.has("if") else 0) + (_parts(step["while"]) if step.has("while") else 0)
	if step.has("while") and not under_way and _ahead > 0 and not _may_be(can, _fill(step["while"], fill, false)):
		return
	for key in ["then", "else", "repeat", "do"]:
		if not step.has(key):
			continue
		var names := [""]
		if step.has("each"):
			names = _fill(step.each, fill, false) if step.each is Array else (_all_in(step.each.list) if step.each.has("list") else _side_groups(step.each.of))
		for n in names:
			_ahead -= 1
			if _ahead > 0:
				_add_steps(can, step[key], fill if n == "" else fill.merged({step["as"]: n}, true), under_way, depth)


## How many parts a step has, so that a long condition in it counts for what it is.
static func _parts(x) -> int:
	var sum := 1
	if x is Dictionary or x is Array:
		for part in (x.values() if x is Dictionary else x):
			sum += _parts(part)
	return sum


static func _add_value(can: Dictionary, n: String, to) -> void:
	var known: Array = can.get_or_add("set " + n, [])
	if not known.has(to):
		known.append(to)
		can["set %s %d" % [n, known.size()]] = true          # so that a new one counts as something new


## `side` is the one that has this result. The others that people lead, if there are any, have the opposite.
## Without a side nobody wins, if there are several. With more than two, a side that has lost is only out as long as at least
## two others are left.
## `nobody_left`: the side that lost because it has nobody left, or "everyone". The screens say so if the ending has no text.
func _end(ending: String, result: String, why: String, side := "", nobody_left := "") -> void:
	if _m.end != null:
		return
	if _against() and result == "lost" and side in _led:
		var left := _still_in().filter(func(one): return one != side)
		if left.size() > 1:
			if side in _still_in():
				_put_out(side, false)
			return
	var results := {}
	for one in _led:
		results[one] = result
		if _against():
			results[one] = "lost" if not side in _led or not one in _still_in() else result if side == one else ("won" if result == "lost" else "lost")
	if _against():
		result = results[_players]
	for n in _m.goals:
		if _lasts(n) and _m.goals[n].state == "open":
			_goal(n, 0.0)
			_close(n, "done")
	if _m.speaking != null:
		_end_line(true)
	if test:
		_expectations()
	for x in _m.expects:
		if x.result == "open":
			x.result = "unfinished"
	var about: Dictionary = s.get("endings", {}).get(ending, {})
	_note("", "end", ending if not _against() else "%s: %s" % [ending, _told_result("won", _winner(results))])
	var people := {}
	for n in s.get("people", {}):
		if s.people[n].get("soldier", false):
			var how = _person(n)
			if how != null:
				people[n] = how
	var goals := {}
	for n in _m.goals:
		if not _m.goals[n].state in ["waits", "gone"]:
			goals[n] = _m.goals[n].state
			# Nobody goes on with it, so "open" would be an odd thing to read on the closing screen.
			var how_it_ended = results.get(s.goals[n].get("side", _players))
			if goals[n] == "open" and how_it_ended == "lost":
				goals[n] = "failed"
			elif goals[n] == "open" and how_it_ended == "won" and (s.goals[n].get("do") in LASTING or _led.size() > 2 and s.goals[n].get("do") == "story"):
				goals[n] = "done"
	_earned_by_ending(ending, results, goals)
	# Between sides that people lead, "won" is "lost" for the others. So each screen looks up the text of its own ending.
	var shared: bool = not _against() or not ending in ["won", "lost"]
	if why == "" and shared:
		why = about.get("text", "")
	var message := {"m": "end", "to": "everyone", "result": result, "results": results, "ending": ending, "why": why, "seconds": snappedf(_m.t, 0.1),
		"goals": goals, "people": people, "remember": _m.remember.duplicate(true), "losses": {} if is_same(s.get("losses"), false) else _losses()}
	if about.has("title") and shared:
		message["title"] = about.title
	if nobody_left != "":
		message["nobody_left"] = nobody_left
	for n in _m.achieved:
		if not _m.achieved[n].is_empty():
			message.get_or_add("achieved", {})[n] = " ".join(_m.achieved[n])
	var with := {}                       # the closing screen looks up the texts of goals and endings itself
	for n in goals:
		with.merge(_values_in(s.goals[n].text))
	for n in message.get("achieved", {}):
		with.merge(_values_in(_part("achievements").get(n, {}).get("title")).merged(_values_in(_part("achievements").get(n, {}).get("about"))))
	for one in s.get("endings", {}).values():
		with.merge(_values_in(one.get("title")).merged(_values_in(one.get("text"))))
	if not with.is_empty():
		message["with"] = with
	_m.orders = {}
	_order({"m": "end", "result": result, "results": results, "ending": ending, "why": why})
	_show(message)
	_m.end = message
	_m.runs = []
	_m.queue = []
	_m.ask = null
	_m.speaking = null


static func _winner(results: Dictionary) -> String:
	var won = results.find_key("won")
	return won if won != null else ""


# --- Achievements: extras for the players. They never decide anything

## `to` is everyone, a side or a seat. Whoever has it from this battle already doesn't get it twice.
func _earn(n: String, to: String) -> void:
	var a: Dictionary = s.achievements[n]
	if not _against() and to == _players:
		to = "everyone"
	for one in _led if to == "everyone" and _against() else [to]:
		var had: Array = _m.achieved.get_or_add(n, [])
		var side: String = s.seats[one].side if _part("seats").has(one) else _players if one == "everyone" else one
		if "everyone" in had or side in had or one in had:
			continue
		var why := _why_not_earned(a, side)
		if why != "":
			_note("", "achievement", "\"%s\" isn't earned, because %s" % [n, why])
			continue
		had.append(one)
		_note("", "achievement", "\"%s\" is earned%s" % [n, "" if one == "everyone" else " by " + one])
		# Between sides the others only hear of it from whoever has it, or it would tell them what the enemy did.
		var message := {"m": "achievement", "to": side if _against() else "everyone", "achievement": n, "for": one, "text": a.title}
		if a.has("about"):
			message["sub"] = a.about
		_show(message)


## "" if nothing stands in the way at this moment.
func _why_not_earned(a: Dictionary, side: String) -> String:
	if a.has("within") and _m.t > _time(a.within) + 0.001:
		return "it took longer than %s." % a.within
	var levels := ["easy", "normal", "hard"]
	if a.has("level") and levels.find(_m["values"].get("difficulty", "normal")) < levels.find(a.level):
		return "it needs a harder difficulty."
	if a.has("lost_at_most") and _losses().get(side, {}).get("men", 0) > a.lost_at_most:
		return "too many men were lost."
	return ""


## What comes with this ending. `goals` are as the closing screen shows them.
func _earned_by_ending(ending: String, results: Dictionary, goals: Dictionary) -> void:
	for n in _part("achievements"):
		var a: Dictionary = s.achievements[n]
		if a.has("goal") and (goals.get(a.goal) != "done" or not a.has("ending") and _m.goals[a.goal].state == "done") or not a.has("goal") and not a.has("ending"):
			continue
		for side in results:
			if a.has("goal") and _against() and _side_of_goal(a.goal) != side:
				continue
			if a.has("ending"):
				var own: String = s.get("endings", {}).get(a.ending, {}).get("result", "won")
				if a.ending in ["won", "lost"] and results[side] != a.ending or not a.ending in ["won", "lost"] and (ending != a.ending or results[side] != own):
					continue
			_earn(n, side)


func _losses() -> Dictionary:
	var all := {}
	for side in s.sides:
		all[side] = {"men": 0, "vehicles": 0}
	for n in _m.groups:
		for what in ["men", "vehicles"] if _m.groups[n]["is"] != "removed" else []:
			all[s.groups[n].side][what] += _lost([n], what)
	return all


# --- Talks

# How much longer this player wants lines and questions to stay: 1 is as the maker thought it. It never makes anything shorter.
func _set_pace(times) -> void:
	_m["pace"] = clampf(float(times), 1.0, 5.0) if times is float or times is int else 1.0


func _pace() -> float:
	return _m.pace


## Puts a talk in line. Its number, or 0 if it isn't said.
func _say(talk: String) -> int:
	var t: Dictionary = s.talks[talk]
	var kind: String = t.get("kind", "story")
	if kind == "chatter" and (_m.speaking != null or not _m.queue.is_empty()):
		_note("", "talk", "\"%s\" isn't said, because somebody else speaks." % talk)
		return 0
	_m.number += 1
	_m.queue.append({"n": _m.number, "talk": talk, "kind": kind, "at": _m.t})
	if kind != "chatter" and _m.speaking != null and _m.speaking.kind == "chatter":
		_end_line(true)
		_over(_m.speaking)
		_m.speaking = null
	_talks()
	return _m.number


func _talk_is_open(n: int) -> bool:
	return (_m.speaking != null and _m.speaking.n == n) or (_m.ask != null and _m.ask.n == n) or _m.queue.any(func(q): return q.n == n)


func _over(q: Dictionary) -> void:
	_m.said[q.talk] = _m.t
	_wake("said " + q.talk)


func _talks() -> void:
	if _m.ask != null and _m.t >= _m.ask.shown.until - 0.001:
		_count_votes(true)
	var guard := 0
	while _m.end == null and guard < 100:
		guard += 1
		var now = _m.speaking
		if now != null:
			if _m.t < now.until - 0.001:
				return
			if now.line > 0:
				_end_line(now.get("cut", false))
			if not _next_line(now):
				_m.speaking = null
				if s.talks[now.talk].has("then_ask"):
					_ask(now)
				else:
					_over(now)
			continue
		var next = _next_talk()
		if next == null:
			return
		_m.queue.erase(next)
		next["line"] = 0
		next["until"] = _m.t
		_m.speaking = next


func _next_talk():
	for q in _m.queue.duplicate():
		if q.kind == "battle" and _m.t - q.at > LATE:
			_note("", "talk", "\"%s\" is dropped, because it comes too late." % q.talk)
			_m.queue.erase(q)
			_over(q)
	for kind in ["story", "battle", "chatter"]:
		for q in _m.queue:
			if q.kind == kind and not (_m.ask != null and s.talks[q.talk].has("then_ask")):
				return q
	return null


func _next_line(now: Dictionary) -> bool:
	var lines: Array = s.talks[now.talk].get("lines", [])
	while int(now.line) < lines.size():
		now.line = int(now.line) + 1
		now.erase("cut")
		var line: Dictionary = lines[now.line - 1]
		var who := _speaker(line.who)
		if who == "":
			_note("", "line", "%s %d is left out, because \"%s\" is dead." % [now.talk, now.line, line.who])
			continue
		var seconds: float = line.get("seconds", 3.0) * _pace()
		now.until = _m.t + seconds
		var message := {"m": "line", "to": _ears(s.talks[now.talk].get("heard_by", "everyone")), "talk": now.talk, "line": now.line, "who": who if not _is_live("people", who) else s.people[who].name,
			"say": line.say, "by": line.get("by", "radio"), "kind": now.kind, "seconds": seconds}
		for key in ["look", "voice"]:
			if line.has(key):
				message[key] = line[key]
		# What the screens play in place of a recording, or if they have none.
		var how: String = line.get("heard", "voices")
		if how in ["noises", "mixed"]:
			message["noises"] = true
		if who != line.who or how in ["noises", "text"]:
			message.erase("voice")       # it is the voice of somebody else, or not wanted
		_note("", "line", "%s %d, %s" % [now.talk, now.line, who])
		_show(message)
		now["shown"] = message
		return true
	return false


func _end_line(cut: bool) -> void:
	var now = _m.speaking
	if now.has("shown"):
		_show({"m": "line_end", "to": now.shown.to, "talk": now.talk, "line": now.shown.line, "cut": cut})
		now.erase("shown")


## Who says a line: the person, whoever stands in for them, or "" for nobody.
func _speaker(who: String) -> String:
	var seen := {}
	while true:
		var p: Dictionary = s.people[who]
		if p.get("soldier", false) != true or p.get("if_dead") == "protected":
			return who
		var how = _person(who)
		if how == null or not how in ["dead", "wounded"]:
			return who
		seen[who] = true
		who = p.get("if_dead", "nobody")
		if who == "nobody" or seen.has(who):
			return ""
	return ""


func _ask(now: Dictionary) -> void:
	var a: Dictionary = s.talks[now.talk].then_ask
	var asked := _ears(a.get("asked", _everybody()))
	var seats := _asked_seats(asked)
	_m.number += 1
	var otherwise := 1
	for i in a.choices.size():
		if a.choices[i].get("otherwise", false):
			otherwise = i + 1
	var message := {"m": "ask", "to": asked, "ask": _m.number, "talk": now.talk, "text": a.text, "choices": a.choices.map(func(c): return c.say),
		"default": otherwise, "until": snappedf(_m.t + _time(a.within) * _pace(), 0.01), "seats": seats}
	_m.ask = {"n": now.n, "talk": now.talk, "shown": message, "votes": {}}
	_note("", "ask", now.talk)
	_show(message)
	if seats.is_empty():
		_count_votes(true)


func _asked_seats(asked: String) -> Array:
	return _m.seats.keys().filter(func(n): return _m.seats[n] == "player" and (asked in [n, s.seats[n].side, "everyone"]))


func _answer(message: Dictionary) -> void:
	var a = _m.ask
	if a == null or int(message.get("ask", 0)) != int(a.shown.ask) or not message.get("seat") in a.shown.seats or a.votes.has(message.seat):
		return
	var choice := int(message.get("choice", 0))
	if choice < 1 or choice > a.shown.choices.size():
		return
	a.votes[message.seat] = choice
	_count_votes(false)


func _count_votes(time_is_up: bool) -> void:
	var a: Dictionary = _m.ask
	var waiting: Array = a.shown.seats.filter(func(n): return _m.seats.get(n) == "player" and not a.votes.has(n))
	if not time_is_up and not waiting.is_empty():
		return
	var choice := int(a.shown["default"])
	var by := "nobody"
	if not a.votes.is_empty():
		by = a.votes.keys()[0] if a.shown.seats.size() == 1 else "vote"
		var counts := {}
		for v in a.votes.values():
			counts[int(v)] = counts.get(int(v), 0) + 1
		var most: int = counts.values().max()
		var best := counts.keys().filter(func(c): return counts[c] == most)
		var host = _m.get("host")
		if host == null:                      # nobody said who it is: a dry run, or an old saved game
			host = _m.seats.find_key("player")
		if best.size() == 1:
			choice = best[0]
		elif a.votes.has(host) and int(a.votes[host]) in best:
			choice = int(a.votes[host])
	_m.ask = null
	_over(a)
	_note("", "answered", "%s: choice %d, by %s" % [a.talk, choice, by])
	_show({"m": "answered", "to": a.shown.to, "ask": a.shown.ask, "choice": choice, "by": by})
	var set_: Dictionary = s.talks[a.talk].then_ask.choices[choice - 1].get("set", {})
	for n in set_:
		_set_value(n, set_[n])


# --- Tests and the log

func _expectations() -> void:
	for x in _m.expects:
		if x.result != "open":
			continue
		var step := _filled_at(x.event, x, int(x.pc))
		if step.has("expect") and _is(step.expect, x):
			x.result = "passed"
		elif _m.t >= x.until - 0.001:
			x.result = "failed"
		if x.result != "open":
			_note(x.event, "expect", "%s: %s" % [x.result, JSON.stringify(x.what)])


func report() -> Dictionary:
	var events := {}
	for n in _m.events:
		events[n] = _m.events[n].runs
	return {
		"scenario": s.get("name", ""), "version": s.get("version", ""), "seconds": snappedf(_m.t, 0.1),
		"ended": _m.end != null, "result": _m.end.result if _m.end != null else "", "ending": _m.end.ending if _m.end != null else "",
		"winner": _winner(_m.end.results) if _m.end != null else "",
		"goals": _m.goals.keys().reduce(func(all, n): all[n] = _m.goals[n].state; return all, {}),
		"events": events, "never_ran": events.keys().filter(func(n): return events[n] == 0),
		"expected": _m.expects.map(func(x): return {"event": x.event, "what": x.what, "at": snappedf(x.at, 0.1), "result": x.result}),
		"decided": _m.verdict.at if _m.verdict != null else -1.0,       # when the goals had settled it, and only what they set off was still to come
		"stopped": _m.stopped, "achieved": _m.achieved.keys().filter(func(n): return not _m.achieved[n].is_empty()), "values": _m["values"].duplicate(), "counting": _m.falling.keys(), "remember": _m.remember.duplicate(), "people": _m.end.people.duplicate() if _m.end != null else {},
	}


func _show(message: Dictionary) -> void:
	message["t"] = snappedf(_m.t, 0.01)
	if not message.has("to"):
		message["to"] = "everyone"
	_screens.append(_with_values(message).duplicate(true))


func _note(event: String, step: String, text: String) -> void:
	_log.append({"t": snappedf(_m.t, 0.01), "event": event, "step": step, "text": text})
	if _log.size() > LOG:
		_log = _log.slice(LOG / 4)


func _once(key: String, text: String) -> void:
	if not _unanswered.has(key):
		_unanswered[key] = true
		_note("", "", text)


func _in_short(step: Dictionary, word: String) -> String:
	var rest := []
	for key in step:
		if not key in [word, "fixed", "meanwhile", "word", "note"]:
			rest.append("%s: %s" % [key, step[key] if step[key] is String else JSON.stringify(step[key])])
	var first := step[word] as String if step[word] is String else JSON.stringify(step[word])
	return first + (" (%s)" % ", ".join(rest) if not rest.is_empty() else "")


## Seconds, from "2:30" or from a number that a sum gave.
func _time(text) -> float:
	if not text is String:
		return clampf(_number_of(text), 0.0, 60000.0)
	if not _seconds.has(text):
		_seconds[text] = int(text.get_slice(":", 0)) * 60.0 + int(text.get_slice(":", 1))
	return _seconds[text]


func _part(name: String) -> Dictionary:
	return s.get(name, {})


# --- Live: the host changes the mission while it runs (docs/gods-eye.md)
# Whatever comes in has been checked, like a scenario. It goes into a copy of the scenario, so that "again" starts
# with what the maker wrote. What is taken away stays here without a function, because steps under way may still name it.

const LIVE := ["groups", "places", "events", "goals", "values", "lists", "talks", "people", "own_steps"]
const NOW := "now "                 # steps that run once have an event with such a name. A real one can't have a space
const TOO_MANY := 32                # runs of one live event, from which it is to blame when there are too many


## Puts an entry into the running mission, or a new one in the place of an old one. "" or why not.
## `sums` has the trees of the sums in it, as in a scenario.
func live_add(part: String, n: String, entry: Dictionary, sums := {}) -> String:
	return live_change({part: {n: entry}}, sums)


## Takes an entry out of the running mission. Men of a group that is on the field are taken away.
func live_remove(part: String, n: String) -> String:
	return live_change({part: {n: null}})


## The scenario as it is now: with what the host added, and without what was taken away.
func scenario() -> Dictionary:
	return s if _there.is_empty() else _there


## What was changed since the start: {"in": {part: {name: entry}}, "out": {part: {name: true}}}.
func live_changes() -> Dictionary:
	return {"in": _m.live["in"], "out": _m.live.out}


## Several at once: {"groups": {"eye_1": {...}}, "events": {"eye_2": null}}. All of them, or none.
func live_change(parts: Dictionary, sums := {}) -> String:
	var why := live_why_not()
	for part in parts:
		if not part in LIVE:
			why = "\"%s\" can't be changed during a battle." % part
		for n in parts[part]:
			if parts[part][n] == null and not _part(part).has(n):
				why = "There is no \"%s\" to take away." % n
			elif part == "values" and parts[part][n] == null:
				why = "A value can't be taken away during a battle."
			elif part == "people" and parts[part][n] != null and parts[part][n].get("soldier", false) == true:
				# Only somebody who is on the field already, whom the game layer knows by this name.
				if facts == null or facts.person(n) in [null, "away"]:
					why = "Nobody new can be a soldier with a name during a battle, unless they are on the field already."
	if why != "":
		return why
	_hear_now()
	_live_own_copy()
	s.sums.merge(sums, true)
	_m.live.sums.merge(sums.duplicate(true), true)
	for part in parts:
		for n in parts[part]:
			var entry = parts[part][n]
			if entry == null:
				_live_take(part, n)
			else:
				_live_put(part, n, entry.duplicate(true))
	_live_ready()
	for n in parts.get("goals", {}):
		var g = parts.goals[n]
		if g != null and _m.goals[n].state == "waits" and not g.has("after") and g.get("waits", false) != true:
			_open(n)
		elif g != null and _m.goals[n].state != "waits":
			_show_goal(n)
	return ""


## Groups that are on the field already without having been sent, in a skirmish that Gods Eye View took over. Nobody is told
## anything: whoever leads them goes on. `owners` is {name: who}.
func live_here(groups: Dictionary, owners: Dictionary) -> void:
	if groups.is_empty():
		return
	_live_own_copy()
	for n in groups:
		_live_put("groups", n, groups[n])
		_m.groups[n].merge({"is": "here", "owner": owners[n]}, true)
	_live_ready()


## Runs steps once, now, as if an event had come true. "" or why not.
func live_do(steps: Array, _by := "host", sums := {}) -> String:
	var why := live_why_not()
	if why != "":
		return why
	_hear_now()
	_live_over()                         # in a pause no lap does it, and a save takes only so many
	if not sums.is_empty():
		_live_own_copy()
		s.sums.merge(sums, true)
		_m.live.sums.merge(sums.duplicate(true), true)
	_m.live["count"] += 1
	var n: String = NOW + str(_m.live["count"])
	_m.live.now[n] = steps.duplicate(true)
	_events_[n] = _ready_now(steps)
	if _asks_something(_events_[n].do):
		_live_ready()                    # the game layer has to know what it will be asked
	_steps = 0
	_work = 0
	_begin_run(n, [{"own": "", "in": [], "pc": 0, "fill": {}}])
	return ""


## Ends the steps that the host has under way with this group.
func live_forget(group: String) -> void:
	for n in _m.live.now.keys() if not _m.is_empty() else []:
		if _m.live.now[n].any(func(step): return step.get("order") == group):
			_end_runs(n)


## Other steps, as many as before, for what the host has under way with this group. Where it is in them stays.
func live_change_now(group: String, change: Callable) -> void:
	for n in _m.live.now.keys() if not _m.is_empty() else []:
		if _is_under_way(n) and _m.live.now[n].any(func(step): return step.get("order") == group):
			_m.live.now[n] = _m.live.now[n].map(change)
			_events_[n] = _ready_now(_m.live.now[n])


## The steps of an event, now, whether it has come true or not. It counts as a run.
func live_run(n: String) -> String:
	var why := live_why_not(n)
	if why != "":
		return why
	_hear_now()
	_steps = 0
	_work = 0
	_note(n, "", "is set off by the host")
	# "In five minutes" is a wait at the start. Whoever sets it off now doesn't want to wait for it, nor see it happen twice.
	var is_timer: bool = s.events[n].when is Dictionary and s.events[n].when.keys() == ["after"] and _time(s.events[n].when.after) == 0.0 \
		and _events_[n].do.size() > 1 and _events_[n].do[0].has("wait")
	if is_timer:
		for run in _m.runs:
			if run.event == n and run.stack.size() == 1 and run.stack[0].pc == 1 and run.stack[0].own == "" and run.stack[0]["in"].is_empty() \
					and run.wait != null and run.wait["for"] == "time":
				run.wait.until = _m.t
				_sleeps.erase(run.n)
				return ""
	_m.events[n].runs += 1
	_m.events[n].last = _m.t
	_wake("event " + n)
	_begin_run(n, [{"own": "", "in": [], "pc": 1 if is_timer else 0, "fill": {}}])
	return ""


## Breaks off what an event has under way, and turns it off.
func live_stop(n: String) -> String:
	var why := live_why_not(n)
	if why != "":
		return why
	_end_runs(n)
	_m.events[n].on = false
	_wake("event " + n)
	_note(n, "", "is stopped by the host")
	return ""


## Turns an event on or off. One that is used up can come true again when it is turned on.
func live_listen(n: String, on: bool) -> String:
	var why := live_why_not(n)
	if why != "":
		return why
	var state: Dictionary = _m.events[n]
	if on and state.runs >= _events_[n].most:
		state.merge(_new_event({}), true)
	state.on = on
	_wake("event " + n)
	_note(n, "", "is turned %s by the host" % ("on" if on else "off"))
	return ""


## What the host sees of the events: [{event, live, on, runs, running, used, waits, left, why}]. `waits` is for the steps under way,
## `left` how long at most, or until it can come true, `most` how often it may run, `used` means that it doesn't come true again, and `why` says why it doesn't listen. `why_not` has the conditions one by one.
func live_events() -> Array:
	var under_way := {}
	for run in _m.runs:
		under_way[run.event] = run
	var out := []
	for n in _order_of_events:
		var one := {"event": n, "live": _is_live("events", n), "on": _m.events[n].on, "runs": _m.events[n].runs, "running": under_way.has(n),
			"used": _m.events[n].runs >= _events_[n].most, "why": _why_deaf(n)}
		if under_way.has(n):
			one["at_step"] = int(under_way[n].stack[0].pc) if not under_way[n].stack.is_empty() else 0
		if under_way.has(n) and under_way[n].wait != null:
			one["waits"] = under_way[n].wait["for"]
			if under_way[n].wait.has("until"):
				one["left"] = snappedf(maxf(0.0, under_way[n].wait.until - _m.t), 0.1)
		elif one.on and not one.used and not one.running:
			var comes := -1.0
			if one.runs > 0 and is_finite(_events_[n].rest):
				comes = _m.events[n].last + _events_[n].rest
			var when = _when_of(n)
			if when is Dictionary and when.keys() == ["after"]:
				comes = maxf(comes, _time(when.after))
			if comes > _m.t:
				one["left"] = snappedf(comes - _m.t, 0.1)
		if s.events[n].get("repeat") is Dictionary and s.events[n].repeat.has("most"):
			one["most"] = _events_[n].most
		out.append(one)
	return out


## {goal: "waits", "open", "done", "failed" or "gone"}
func goal_states() -> Dictionary:
	var out := {}
	for n in _m.get("goals", {}):
		out[n] = _m.goals[n].state
	return out


## How the battle would end if this goal were settled now: "won", "lost", "over" between several sides, or "" if it goes on.
func would_end(n: String, state: String) -> String:
	if s.get("ends_by", "goals") != "goals" or _m.verdict != null or _m.end != null or not _m.goals.has(n):
		return ""
	var was: String = _m.goals[n].state
	_m.goals[n].state = state
	var says := _all_say()
	_m.goals[n].state = was
	if says.values().all(func(x: String) -> bool: return x == "") or _against() and _who_wins(says).is_empty():
		return ""
	return "over" if _against() else str(says.values()[0])


## Whether nobody in the battle has met it yet: a group that hasn't come, a goal that nobody has seen. True for what can't be met.
func is_waiting(part: String, n: String) -> bool:
	return not part in ["groups", "goals"] or not _m[part].has(n) or _m[part][n].get("is", _m[part][n].get("state")) == "waits"


func _is_live(part: String, n: String) -> bool:
	return _m.live["in"].get(part, {}).has(n)


func live_why_not(event := "") -> String:
	if _m.is_empty() or not _m.begun:
		return "The battle hasn't begun yet."
	if _m.end != null:
		return "The battle is over."
	if _m.stopped != "":
		return "The story of this mission has stopped: %s" % _m.stopped
	return "" if event == "" or event in _order_of_events else "There is no event called \"%s\"." % event


# While the battle is paused there is no tick, but what the host did last has to count already.
func _hear_now() -> void:
	var heard := _heard
	_heard = []
	for message in heard:
		_take(message)


# The first change makes the scenario our own.
func _live_own_copy() -> void:
	if _m.live.has("own"):
		return
	_m.live["own"] = true
	s = s.duplicate()
	for part in LIVE + ["sums"]:
		s[part] = _part(part).duplicate()


func _live_put(part: String, n: String, entry: Dictionary) -> void:
	var known: Dictionary = _m.live["in"].get_or_add(part, {})
	var before = s[part].get(n)
	known[n] = entry
	s[part][n] = entry
	_m.live.out.get_or_add(part, {}).erase(n)
	match part:
		"groups":
			if not _m.groups.has(n):
				_m.groups[n] = _new_group("waits")
			elif _m.groups[n]["is"] in ["removed", "lost"]:       # it can be sent once more, also with its people
				_m.groups[n].merge(_new_group("waits"), true)
		"events":
			if before != entry or not _m.events.has(n):       # another one now, so the old one is over
				_end_runs(n)
				_m.events[n] = _new_event(entry)
				_events_[n] = _ready_event(entry)
			elif _m.events[n].has("was_on"):                  # it comes back as it was
				_m.events[n].on = _m.events[n].was_on
				_m.events[n].erase("was_on")
			elif not _events_.has(n):
				_events_[n] = _ready_event(entry)
		"own_steps":
			_own_steps_[n] = {"do": _ready_steps(entry.do)}
		"goals":
			if not _m.goals.has(n) or _m.goals[n].state == "gone":
				_m.goals[n] = _new_goal()
		"values":
			_m["values"][n] = _within(entry, _m["values"][n]) if _m["values"].has(n) else entry.get("start", _nothing(entry))


func _live_take(part: String, n: String) -> void:
	_m.live.out.get_or_add(part, {})[n] = true
	match part:
		"groups":
			_remove(n)
		"events":
			_end_runs(n)
			if not _m.events[n].has("was_on"):
				_m.events[n]["was_on"] = _m.events[n].on
			_m.events[n].on = false
		"goals":
			if _m.goals[n].state != "waits":
				_m.goals[n].state = "gone"
				_show(_goal_message(n))
			_m.goals[n].state = "gone"


## Everything that `setup` worked out from the scenario, once more.
func _live_ready() -> void:
	_there = s.duplicate()
	for part in _m.live.out:
		_there[part] = s[part].duplicate()
		for n in _m.live.out[part]:
			_there[part].erase(n)
	_lists = _part("lists")
	_order_of_events = _there.get("events", {}).keys()
	_calls = {}
	for n in _order_of_events:
		_find_call(_events_[n].when, n)
	for n in _m.calls.keys():
		if not _calls.has(n):
			_show({"m": "call", "to": _m.calls[n].to, "call": n, "state": "gone"})
			_m.calls.erase(n)
			_m.called.erase(n)
	_sort_by_side()
	_known.clear()
	_answers.clear()
	_sleeps.clear()
	_run_asks.clear()
	_runs_that_ask.clear()
	_lay_to_sleep()
	_watch()


## After loading and before what was saved is taken over: what the host had changed is there again. It has been checked.
## Also before `is_whole`, which then knows those groups and goals, too.
func live_from_save(live: Dictionary) -> void:
	_live_again(live)


func _live_again(live: Dictionary) -> void:
	if live.is_empty() or live["in"].is_empty() and live.now.is_empty() and live.out.is_empty():
		return
	_live_own_copy()
	s.sums.merge(live.sums, true)
	for part in live["in"]:
		for n in live["in"][part]:
			_live_put(part, n, live["in"][part][n])
	for n in live.now:
		_events_[n] = _ready_now(live.now[n])
	_m.live.out = live.out
	_live_ready()


## What the host has under way, apart from triggers: [[all steps, which one now]].
func live_under_way() -> Array:
	var out := []
	for run in _m.runs if not _m.is_empty() else []:
		if _m.live.now.has(run.event) and not run.stack.is_empty():
			out.append([_m.live.now[run.event], maxi(0, int(run.stack[0].pc) - 1)])
	return out


func _ready_now(steps: Array) -> Dictionary:
	return {"when": {}, "do": _ready_steps(steps), "fixed": true, "rest": INF, "most": 1, "stays": 0.0, "times": false}


## Steps that ran once and are through.
func _live_over() -> void:
	for n in _m.live.now.keys():
		if not _is_under_way(n):
			_m.live.now.erase(n)
			_events_.erase(n)


func _end_runs(n: String) -> void:
	for run in _m.runs.duplicate():
		if run.event == n:
			_wait_is_over(run)
			run.stack = []
			run.wait = null
			_m.runs.erase(run)


## Too much at once because of something the host made stops only that, never the mission.
func _live_stops(event: String, why: String) -> bool:
	var guilty := event
	if not _is_from_host(event):
		var count := {}
		for run in _m.runs:
			count[run.event] = count.get(run.event, 0) + 1
		var many := count.keys().filter(func(n): return count[n] >= TOO_MANY and _is_from_host(n))
		if many.is_empty():
			return false
		guilty = many[0]
	_end_runs(guilty)
	if _m.events.has(guilty):
		_m.events[guilty].on = false
	_steps = 0
	_events = 0
	_work = 0
	_note(guilty, "", why + " It is turned off, everything else goes on.")
	_show({"m": "trouble", "text": why, "event": guilty, "only": true, "to": _m.host if _m.host is String and _m.host != "" else _everybody()})
	return true


func _is_from_host(n: String) -> bool:
	return n.begins_with(NOW) or _is_live("events", n)


static func _asks_something(x) -> bool:
	if x is Sum:
		return true
	if x is Dictionary:
		return ["if", "while", "wait_until", "calm", "use"].any(func(k): return x.has(k)) or x.values().any(_asks_something)
	return x is Array and x.any(_asks_something)


## A place for the screens. Players who joined don't have those that were made during the battle, so they get the point.
## False if it is nowhere now.
func _show_place(message: Dictionary, place) -> bool:
	if not place is String or not _is_live("places", place):
		_put_place(message, place)
		return true
	var p: Dictionary = s.places[place]
	var at = p.get("at", p.path[-1] if p.has("path") else _where(place))
	if at != null:
		message["at"] = at
		message["radius"] = p.get("radius", POINT)
	return at != null
