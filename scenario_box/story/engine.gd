extends RefCounted
# The story engine: runs a scenario's events, talks and goals, and decides how it ends. It knows nothing about the game.
# It asks `facts` what is going on, and puts what should happen into two lists: for_game() and for_screens().
# What it says and hears is fixed in docs/messages.md. It expects a scenario from reader.for_play() without errors.
# Everything it has to remember is in `_m`, as plain data, so it can be saved at any moment between two ticks.

const LOOK := 0.25              # seconds between two looks at each condition
const STEPS_IN_MOMENT := 500
const LOOK_AHEAD := 12            # links in a chain of events, beyond which anything counts as possible
const PARTS_AHEAD := 20000       # parts of steps and conditions that one look ahead goes through, then the same
const EVENTS_IN_MOMENT := 256
const WAITING := 256            # lists of steps that may be under way at once
const OWN_STEP_DEPTH := 8
const LOG := 4000               # entries kept
const LATE := 10.0              # a battle line is dropped when it is this late
const LAST_WORDS := 60.0        # the longest wait for steps and talks before the goals end the battle
const WIPED_OUT := 10.0
const RETAKEN := 30.0

var s := {}                     # the scenario
var facts                       # answers group(), inside(), side_inside(), person()
var test := false

var _m := {}                    # everything that is saved
var _game := []
var _screens := []
var _heard := []
var _log := []
var _seconds := {}              # "2:30" -> 150.0
var _answers := {}              # facts asked since the last lap
var _unanswered := {}
var _dice := RandomNumberGenerator.new()
var _steps := 0                 # in this moment
var _events := 0
var _walked := {}               # own steps gone through in this round of it, and whether they come to their end
var _ahead := 0                 # parts this look ahead may still go through
var _order_of_events := []
var _players := ""              # the side whose goals count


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
	_unanswered = {}
	_dice.seed = int(start.get("seed", 1))
	_order_of_events = _part("events").keys()
	_players = ""
	for n in _part("sides"):
		if _players == "" and s.sides[n].get("led_by") == "players":
			_players = n
	if _players == "" and not _part("seats").is_empty():
		_players = s.seats.values()[0].side          # nobody leads: a battle to watch
	_m = {"t": 0.0, "begun": false, "last": 0.0, "lap": 0.0, "next": 0, "goals_at": 0.0, "stage": "", "values": {}, "remember": {}, "events": {}, "groups": {}, "goals": {},
		"seats": {}, "runs": [], "run": 0, "id": 0, "orders": {}, "queue": [], "speaking": null, "ask": null, "said": {}, "marks": [], "number": 0,
		"expects": [], "verdict": null, "led": false, "wiped": -1.0, "quiet": 0.0, "hope": false, "hope_at": -1.0, "end": null, "stopped": ""}
	var stages: Array = s.get("stages", [])
	_m.stage = start["stage"] if start.get("stage", "") in stages else (stages[0] if not stages.is_empty() else "")
	for n in _part("values"):
		_m["values"][n] = s["values"][n].get("start", _nothing(s["values"][n]))
	for n in s.get("remember", {}):
		_m.remember[n] = s.remember[n].get("start", _nothing(s.remember[n]))
		if start.get("remember", {}).has(n):
			_m.remember[n] = _within(s.remember[n], start.remember[n])
	for n in _order_of_events:
		_m.events[n] = {"on": s.events[n].get("off", false) != true, "runs": 0, "last": -1.0, "held": -1.0, "dice": {}, "dice_at": -1.0}
	for n in _part("groups"):
		var g: Dictionary = s.groups[n]
		_m.groups[n] = {"is": "waits" if g.get("waits", false) else "here", "owner": "", "place": "", "order": 0, "went": ""}
	for n in _part("goals"):
		_m.goals[n] = {"state": "waits", "since": 0.0, "held": 0.0, "lost": 0.0, "had": false, "shown": -1, "shown_at": -10.0}
	var seats: Dictionary = start.get("seats", {})
	for n in _part("seats"):
		_m.seats[n] = seats.get(n, "empty")
	if not _m.seats.values().has("player") and not _m.seats.is_empty():
		_m.seats[_m.seats.keys()[0]] = "player"


## From the game layer or the screens. Kept until the next tick.
func hear(message: Dictionary) -> void:
	if _heard.size() < 1000:
		_heard.append(message)


func tick(seconds: float) -> void:
	if _m.is_empty() or _m.end != null:
		_heard.clear()
		return
	_m.t = snappedf(_m.t + maxf(seconds, 0.0), 0.000001)
	_steps = 0
	_events = 0
	if not _m.begun:
		_begin()
	for message in _heard:
		_take(message)
	_heard.clear()
	_talks()
	_carry_on()
	_look_around()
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


## Everything an empty screen needs to show the present state.
func picture() -> Array:
	var list := []
	if _m.stage != "":
		list.append({"m": "stage", "t": _m.t, "to": "everyone", "stage": _m.stage})
	for n in _m.goals:
		if _m.goals[n].state != "waits":
			list.append(_goal_message(n))
	list.append_array(_m.marks.duplicate(true))
	if _m.speaking != null and _m.speaking.has("shown"):
		var line: Dictionary = _m.speaking.shown.duplicate(true)
		line["seconds"] = maxf(0.0, _m.speaking.until - _m.t)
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


## After setup() with the same scenario. Orders under way are given again with their old ids.
func load_state(saved: Dictionary) -> void:
	var all := saved.duplicate(true)
	_dice.seed = int(all.dice[0])
	_dice.state = int(all.dice[1])
	_log = all.log
	_heard = all.heard
	_screens = all.screens
	for key in ["dice", "log", "heard", "screens"]:
		all.erase(key)
	# A newer version of the scenario may have more entries than the save.
	for key in _m:
		if not all.has(key):
			all[key] = _m[key]
		elif key in ["values", "remember", "events", "groups", "goals", "seats"]:
			for n in all[key].keys():
				if not _m[key].has(n):
					all[key].erase(n)
			all[key].merge(_m[key])
	_m = _whole(all)
	_answers.clear()
	_game = []
	for id in _m.orders:
		_game.append(_m.orders[id].duplicate(true))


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
				_m.seats[message.seat] = message.state
				_note("", "", "The seat \"%s\" is now %s." % [message.seat, "taken" if message.state == "player" else "empty"])
				for g in _m.groups:
					if s.groups[g].has("seat") and _m.groups[g].owner == "player" and _m.groups[g]["is"] == "here":
						_give_to_player(g)
		"answer":
			_answer(message)
		"skip":
			var now = _m.speaking
			if now != null and message.get("talk") == now.talk and int(message.get("line", 0)) == now.line and _m.seats.values().count("player") <= 1:
				now.until = _m.t
				now["cut"] = true
		_:
			_once("message " + str(message.get("m")), "A message that the engine doesn't know: %s" % str(message.get("m")))


func _order_is_over(id: String, message: Dictionary) -> void:
	if not _m.orders.has(id):
		return
	var order: Dictionary = _m.orders[id]
	_m.orders.erase(id)
	var good: bool = message.m == "done"
	var n: String = order.get("group", "")
	if not good and message.get("why") != "replaced":
		_note("", order.m, "\"%s\" couldn't do this: %s" % [n if n != "" else order.get("place", ""), message.get("text", message.get("why", "no reason given"))])
	if order.m == "send":
		_m.groups[n]["is"] = "here" if good else "lost"
		_answers.clear()
		if good:
			_settle(n)
	elif order.m == "order" and _m.groups[n].order == int(id):
		_m.groups[n].went = "done" if good else "failed"


# --- The beginning

func _begin() -> void:
	_m.begun = true
	if _m.stage != "":
		_show({"m": "stage", "stage": _m.stage})
	for n in _m.groups:
		if _m.groups[n]["is"] == "here":
			_settle(n)
	for n in _m.goals:
		var g: Dictionary = s.goals[n]
		if not g.has("after") and g.get("waits", false) != true:
			_open(n)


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
		_command(n, g.order)


func _own(n: String, who: String, place := "", seat := "") -> void:
	_m.groups[n].owner = who
	_m.led = _m.led or who == "player"
	var message := {"m": "owner", "group": n, "who": who}
	if place != "":
		message["place"] = place
	if seat != "":
		message["seat"] = seat
	_order(message)


# To the player of its seat, or whoever stands in for an empty one.
func _give_to_player(n: String) -> void:
	var seat: String = s.groups[n].get("seat", "")
	var seen := {}
	while seat != "" and _m.seats.get(seat) != "player":
		seen[seat] = true
		var next: String = s.seats[seat].get("if_empty", "")
		if next == "leave_out":
			_note("", "", "Nobody has the seat \"%s\", so \"%s\" is left out." % [seat, n])
			_remove(n)
			return
		if next == "":
			for other in _m.seats:
				if next == "" and _m.seats[other] == "player" and s.seats[other].side == s.groups[n].side:
					next = other
		if next == "" or next == "ai" or seen.has(next):
			seat = ""
		else:
			seat = next
	if seat == "":
		_own(n, "ai")
		_m.groups[n].owner = "player"      # goes back to the player when someone takes the seat
	else:
		_own(n, "player", "", seat)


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
		return 0
	var message := {"m": "order", "group": n, "do": o.do}
	for key in ["place", "along", "vehicle", "forced", "spread"]:
		if o.has(key):
			message[key] = o[key]
	state.went = ""
	state.order = _order(message)
	return state.order


func _remove(n: String) -> void:
	if _m.groups[n]["is"] == "here":
		_order({"m": "remove", "group": n})
	_m.groups[n]["is"] = "removed"
	_answers.clear()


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
		_answers.clear()
		_goals()
		_m.next = 1
	while share > 0 and _m.next <= _order_of_events.size() and _m.end == null and _m.stopped == "":
		_look(_order_of_events[_m.next - 1])
		_m.next += 1
		share -= 1
	if _m.stopped != "":
		_m.next = _order_of_events.size() + 1


func _tick_share() -> float:
	var passed: float = clampf(_m.t - _m.last, 0.0, LOOK)
	_m.last = _m.t
	return passed / LOOK if passed > 0.0 else 1.0


func _look(n: String) -> void:
	var e: Dictionary = s.events[n]
	var state: Dictionary = _m.events[n]
	if _why_deaf(n) != "":
		state.held = -1.0
		return
	var repeat = e.get("repeat")
	if repeat != null and not state.dice.is_empty() and _m.t - state.dice_at >= _time(repeat.rest) - 0.001:
		state.dice = {}
	if not _is(e.when, state, ""):
		state.held = -1.0
		return
	if state.held < 0.0:
		state.held = _m.t
	if _m.t - state.held < _time(e.get("stays_true", "0:00")) - 0.001:
		return
	_events += 1
	if _events > EVENTS_IN_MOMENT:
		_stop(n, "Too many events ran in one moment.")
		return
	state.runs += 1
	state.last = _m.t
	state.held = -1.0
	state.dice = {}
	_note(n, "", "runs" if state.runs == 1 else "runs again (%d)" % state.runs)
	var it := _it(e.when, state, "")
	_begin_run(n, [{"own": "", "pc": 0, "fill": {"it": it} if it != "" else {}}])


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
	if e.has("stage") and e.stage != _m.stage:
		return "It listens in the stage \"%s\", and this is \"%s\"." % [e.stage, _m.stage]
	return ""


func _begin_run(event: String, stack: Array) -> void:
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
		if _m.end != null:
			return
		if _may_go_on(run):
			run.wait = null
			_go(run)
		if run.stack.is_empty():
			_m.runs.erase(run)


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
			var frame: Dictionary = run.stack.back()
			return _is(_fill(_list_of(run, frame)[frame.pc - 1], frame.fill).wait_until, run, "")
	return false


func _list_of(run: Dictionary, frame: Dictionary) -> Array:
	return s.events[run.event].do if frame.own == "" else s.own_steps[frame.own].do


# Runs the steps until one has to be waited for.
func _go(run: Dictionary) -> void:
	while not run.stack.is_empty() and run.wait == null and _m.end == null:
		var frame: Dictionary = run.stack.back()
		var list := _list_of(run, frame)
		if frame.pc >= list.size() or (frame.has("one") and frame.pc > frame.one):
			run.stack.pop_back()
			continue
		_steps += 1
		if _steps > STEPS_IN_MOMENT:
			_stop(run.event, "Too many steps in one moment.")
			run.stack = []
			return
		var step: Dictionary = list[int(frame.pc)]
		if step.get("meanwhile", false) and not frame.has("one"):
			var copy: Array = [frame.duplicate(true)]
			copy[0]["one"] = frame.pc
			frame.pc += 1
			_begin_run(run.event, copy)
			continue
		frame.pc += 1
		_do(run, _fill(step, frame.fill))


## A step or condition with its blanks filled in.
func _fill(step, fill: Dictionary):
	if fill.is_empty():
		return step
	if step is String:
		return fill.get(step.substr(1), step) if step.begins_with("$") else step
	if step is Dictionary:
		var full := {}
		for key in step:
			full[key] = _fill(step[key], fill)
		return full
	if step is Array:
		return step.map(func(x): return _fill(x, fill))
	return step


func _do(run: Dictionary, step: Dictionary) -> void:
	var words := step.keys().filter(func(k): return k != "note" and has_method("_step_" + k))
	if words.is_empty():
		_note(run.event, "", "A step that this version doesn't know: %s" % JSON.stringify(step).left(80))
		return
	var word: String = words[0]
	if not run.stack.back().fill.has("it") and JSON.stringify(step).contains("\"$it\""):
		_note(run.event, word, "Nothing set this event off that \"$it\" could be, so the step is left out.")
		return
	_note(run.event, word, _in_short(step, word))
	call("_step_" + word, run, step)


func _step_wait(run, step) -> void:
	var seconds := _time(step.wait)
	if step.has("up_to"):
		seconds = _dice.randf_range(seconds, _time(step.up_to))
	run.wait = {"for": "time", "until": _m.t + seconds}


func _step_wait_until(run, step) -> void:
	run.dice = {}
	if _is(step.wait_until, run, ""):
		return
	run.wait = {"for": "condition"}
	if step.has("give_up"):
		run.wait["until"] = _m.t + _time(step.give_up)


func _step_talk(run, step) -> void:
	var n := _say(step.talk)
	if n > 0:
		run.wait = {"for": "talk", "n": n}


func _step_card(_run, step) -> void:
	var message := {"m": "card", "text": step.card, "seconds": _time(step.get("for", "0:05"))}
	if step.has("sub"):
		message["sub"] = step.sub
	_show(message)


func _step_mark(_run, step) -> void:
	_m.number += 1
	var message := {"m": "mark", "mark": _m.number, "text": step.mark, "place": step.place, "ink": step.get("ink", "blue"), "to": _players}
	_show(message)
	_m.marks.append(message)
	if _m.marks.size() > 100:
		_m.marks.pop_front()


func _step_look(_run, step) -> void:
	var message := {"m": "look", "place": step.look, "to": _players}
	if step.has("text"):
		message["text"] = step.text
	_show(message)


func _step_send(run, step) -> void:
	var state: Dictionary = _m.groups[step.send]
	if state["is"] != "waits":
		_note(run.event, "send", "\"%s\" was sent before." % step.send)
		return
	state["is"] = "comes"
	var id := _order({"m": "send", "group": step.send, "by": step.get("by", "appear")})
	run.wait = {"for": "order", "n": id, "until": _m.t + 60.0}


func _step_order(run, step) -> void:
	var id := _command(step.order, step)
	if id > 0 and step.get("and_wait", false):
		run.wait = {"for": "order", "n": id, "until": _m.t + _time(step.get("give_up", "3:00"))}


func _step_owner(run, step) -> void:
	if _m.groups[step.owner]["is"] != "here":
		_note(run.event, "owner", "\"%s\" isn't on the field." % step.owner)
	elif step.to == "player":
		_give_to_player(step.owner)
	else:
		_own(step.owner, step.to, step.get("place", ""))


func _step_remove(_run, step) -> void:
	_remove(step.remove)


func _step_explode(_run, step) -> void:
	_order({"m": "explode", "place": step.explode, "size": step.get("size", "medium"), "seconds": 0.0})


func _step_fire(_run, step) -> void:
	_order({"m": "fire", "place": step.fire, "size": step.get("size", "medium"), "seconds": _time(step.get("for", "0:20"))})


func _step_smoke(_run, step) -> void:
	_order({"m": "smoke", "place": step.smoke, "size": "medium", "seconds": _time(step.get("for", "0:20"))})


func _step_start(_run, step) -> void:
	if _m.goals[step.start].state == "waits":
		_open(step.start)


func _step_finish(_run, step) -> void:
	_close(step.finish, "done")


func _step_fail(_run, step) -> void:
	_close(step.fail, "failed")


func _step_set(_run, step) -> void:
	_set_value(step.set, step.to)


func _step_add(_run, step) -> void:
	_set_value(step.add, _value(step.add) + step.by)


func _step_event(_run, step) -> void:
	_m.events[step.event].on = step.on


func _step_stage(_run, step) -> void:
	if _m.stage != step.stage:
		_m.stage = step.stage
		_show({"m": "stage", "stage": step.stage})


func _step_use(run, step) -> void:
	if run.stack.size() > OWN_STEP_DEPTH:
		_stop(run.event, "Own steps are nested too deeply.")
		return
	var fill := {}
	if run.stack.back().fill.has("it"):
		fill["it"] = run.stack.back().fill.it
	for b in s.own_steps[step.use].get("blanks", {}):
		fill[b] = step[b]
	run.stack.append({"own": step.use, "pc": 0, "fill": fill})


func _step_expect(run, step) -> void:
	if not test:
		return
	_m.expects.append({"event": run.event, "what": step.expect, "until": _m.t + _time(step.get("within", "0:00")), "at": _m.t, "result": "open", "dice": {}})


func _step_end(_run, step) -> void:
	var n: String = step.end
	_end(n, s.get("endings", {}).get(n, {}).get("result", n if n in ["won", "lost"] else "won"), step.get("why", ""))


func _stop(event: String, why: String) -> void:
	_m.stopped = why
	_m.runs = []
	_note(event, "", why + " The events are stopped, the battle goes on.")
	_show({"m": "trouble", "text": why, "event": event})


# --- Conditions

func _is(c: Dictionary, dice: Dictionary, path: String) -> bool:
	return _judge(c, dice, path)[0]


## [is it met, what there is, what is needed]
func _judge(c: Dictionary, dice: Dictionary, path: String) -> Array:
	if c.has("all"):
		for i in c.all.size():
			if not _judge(c.all[i], dice, "%s/%d" % [path, i])[0]:
				return [false, null, null]
		return [true, null, null]
	if c.has("any"):
		for i in c.any.size():
			if _judge(c.any[i], dice, "%s/%d" % [path, i])[0]:
				return [true, null, null]
		return [false, null, null]
	if c.has("not"):
		var inner := _judge(c["not"], dice, path + "/n")
		return [not inner[0], inner[1], inner[2]]
	if c.has("after"):
		var from := 0.0
		if c.has("since"):
			var e: Dictionary = _m.events[c.since]
			if e.runs == 0:
				return [false, 0, _time(c.after)]
			from = e.last
		return [_m.t - from >= _time(c.after) - 0.001, floorf(_m.t - from + 0.001), _time(c.after)]
	if c.has("enters"):
		var have := 0
		var need := int(c.get("at_least", 1))
		if _m.groups.has(c.who):
			if _m.groups[c.who]["is"] != "here":
				return [false, 0, need]
			have = _inside(c.who, c.enters)
			if c.get("share", "any") != "any":
				var left := _strength(c.who)
				need = maxi(1, left if c.share == "all" else ceili(left / 2.0))
		else:
			have = _side_inside(c.who, c.enters)
		return [have >= need, have, need]
	if c.has("holds"):
		var others := 0
		for side in s.sides:
			if side != c.side:
				others += _side_inside(side, c.holds)
		var ours := _side_inside(c.side, c.holds)
		return [ours > 0 and others == 0, ours, "nobody else there (%d are)" % others if others > 0 else 1]
	for word in ["gone", "half", "alive", "men", "vehicles"]:
		if c.has(word):
			return _count(word, c)
	if c.has("dead"):
		var how = _person(c.dead)
		return [how == "dead", how, "dead"]
	if c.has("arrived"):
		return [_m.groups[c.arrived].went == "done", _went(c.arrived), "done"]
	if c.has("gave_up"):
		return [_m.groups[c.gave_up].went == "failed", _went(c.gave_up), "failed"]
	if c.has("started"):
		var state: String = _m.goals[c.started].state
		return [state != "waits", state, "open"]
	if c.has("done"):
		return [_m.goals[c.done].state == "done", _m.goals[c.done].state, "done"]
	if c.has("failed"):
		return [_m.goals[c.failed].state == "failed", _m.goals[c.failed].state, "failed"]
	if c.has("said"):
		return [_m.said.has(c.said), "over" if _m.said.has(c.said) else "not over", "over"]
	if c.has("value"):
		var v = _value(c.value)
		if c.has("equals"):
			return [_same(v, c.equals), v, c.equals]
		if c.has("at_least") and v < c.at_least:
			return [false, v, c.at_least]
		if c.has("at_most"):
			return [v <= c.at_most, v, c.at_most]
		return [true, v, c.at_least] if c.has("at_least") else [v is bool and v, v, true]
	if c.has("chance"):
		var thrown: Dictionary = dice.dice
		if not thrown.has(path):
			thrown[path] = _dice.randf() * 100.0
			dice["dice_at"] = _m.t
		return [thrown[path] < c.chance, "thrown", "%d in a hundred" % c.chance]
	return [false, null, null]


func _count(word: String, c: Dictionary) -> Array:
	var n: String = c[word]
	if _m.groups[n]["is"] != "here":
		return [false, "not on the field", null]
	var f = _group(n)
	if f == null:
		return [false, "can't tell", null]
	var left := _strength(n)
	match word:
		"gone":
			return [left == 0, left, 0]
		"alive":
			return [left > 0, left, 1]
		"half":
			var start := int(f.get("vehicles_at_start" if s.groups[n].get("counted_in") == "vehicles" else "men_at_start", 0))
			return [left * 2 <= start, left, start / 2]
	var have := int(f.get(word, 0))
	if c.has("at_least") and have < c.at_least:
		return [false, have, c.at_least]
	if c.has("at_most"):
		return [have <= c.at_most, have, c.at_most]
	return [true, have, c.at_least]


func _went(n: String) -> String:
	return _m.groups[n].went if _m.groups[n].went != "" else ("on the way" if _m.groups[n].order > 0 else "no order")


static func _same(a, b) -> bool:
	return is_equal_approx(a, b) if (a is float or a is int) and (b is float or b is int) else typeof(a) == typeof(b) and a == b


## The group that set the event off: the one in the first condition that is met.
func _it(c: Dictionary, dice: Dictionary, path: String) -> String:
	for key in ["all", "any"]:
		if c.has(key):
			for i in c[key].size():
				var at := "%s/%d" % [path, i]
				if _judge(c[key][i], dice, at)[0]:
					var found := _it(c[key][i], dice, at)
					if found != "":
						return found
			return ""
	if c.has("enters"):
		if _m.groups.has(c.who):
			return c.who
		for n in _m.groups:
			if s.groups[n].side == c.who and _m.groups[n]["is"] == "here" and _inside(n, c.enters) > 0:
				return n
	for word in ["gone", "half", "alive", "men", "vehicles", "arrived", "gave_up"]:
		if c.has(word):
			return c[word]
	return ""


## Why an event hasn't run: whether it listens, and each condition with what there is and what is needed.
func why_not(event: String) -> Dictionary:
	if not _m.events.has(event):
		return {}
	var e: Dictionary = s.events[event]
	var state: Dictionary = _m.events[event].duplicate(true)       # asking mustn't throw dice
	var before := _dice.state
	var list := []
	_each(e.when, state, "", false, list)
	_dice.state = before
	var out := {"event": event, "runs": state.runs, "listens": _why_deaf(event) == "", "why": _why_deaf(event), "conditions": list}
	if e.has("stays_true"):
		out["held"] = snappedf(maxf(0.0, _m.t - state.held), 0.1) if state.held >= 0.0 else 0.0
		out["held_needs"] = _time(e.stays_true)
	return out


func _each(c: Dictionary, dice: Dictionary, path: String, turned: bool, list: Array) -> void:
	for key in ["all", "any"]:
		if c.has(key):
			for i in c[key].size():
				_each(c[key][i], dice, "%s/%d" % [path, i], turned, list)
			return
	if c.has("not"):
		_each(c["not"], dice, path + "/n", not turned, list)
		return
	var j := _judge(c, dice, path)
	var one := {"condition": c, "not": turned, "met": j[0] != turned}
	if j[1] != null:
		one["have"] = j[1]
	if j[2] != null:
		one["need"] = j[2]
	list.append(one)


# --- Facts, each asked at most once in a lap

func _ask_fact(key: String, call_: Callable):
	if not _answers.has(key):
		var answer = call_.call()
		_answers[key] = answer
		if answer == null and not _unanswered.has(key):
			_unanswered[key] = true
			_note("", "", "The game can't tell: %s" % key)
	return _answers[key]


func _group(n: String):
	return _ask_fact("group " + n, func(): return facts.group(n))


func _strength(n: String) -> int:
	if _m.groups[n]["is"] != "here":
		return 0
	var f = _group(n)
	return int(f.get("vehicles" if s.groups[n].get("counted_in") == "vehicles" else "men", 0)) if f != null else 0


func _inside(n: String, place: String) -> int:
	var a = _ask_fact("inside %s %s" % [n, place], func(): return facts.inside(n, place))
	return int(a) if a != null else 0


func _side_inside(side: String, place: String) -> int:
	var a = _ask_fact("side %s %s" % [side, place], func(): return facts.side_inside(side, place))
	return int(a) if a != null else 0


func _person(n: String):
	return _ask_fact("person " + n, func(): return facts.person(n))


# --- Values

func _value(n: String):
	return _m["values"][n] if _m["values"].has(n) else _m.remember.get(n)


func _set_value(n: String, to) -> void:
	if _m["values"].has(n):
		_m["values"][n] = _within(s["values"][n], to)
	elif _m.remember.has(n):
		_m.remember[n] = _within(s.remember[n], to)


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


# --- Goals and the end

func _open(n: String) -> void:
	_m.goals[n].state = "open"
	_m.goals[n].since = _m.t
	_note("", "goal", "\"%s\" is open" % n)
	_show_goal(n)


func _close(n: String, state: String) -> void:
	var g: Dictionary = _m.goals[n]
	if g.state in ["done", "failed"]:
		return
	g.state = state
	_note("", "goal", "\"%s\" is %s" % [n, state])
	_show_goal(n)
	if state == "done":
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
	var ours := 0
	var others := 0
	if g.do in ["take", "hold"]:
		for side in s.sides:
			if side == _players:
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
			if state.held >= _time(g["for"]) - 0.001:
				_close(n, "done")
			elif state.lost >= RETAKEN - 0.001:
				_close(n, "failed")
		"reach":
			var there := _side_inside(_players, g.place)
			var need := 1
			if g.has("group"):
				there = _inside(g.group, g.place) if _m.groups[g.group]["is"] == "here" else 0
				if g.get("share", "any") != "any":
					var left := _strength(g.group)
					need = maxi(1, left if g.share == "all" else ceili(left / 2.0))
			if there >= need:
				_close(n, "done")
		"destroy":
			if _m.groups[g.group]["is"] == "here" and _group(g.group) != null and _strength(g.group) == 0:
				_close(n, "done")
		"survive":
			if _m.t - state.since >= _time(g["for"]) - 0.001:
				_close(n, "done")
		"keep_alive":
			if g.has("person") and _person(g.person) == "dead":
				_close(n, "failed")
			elif g.has("group") and _m.groups[g.group]["is"] == "here" and _group(g.group) != null and _strength(g.group) == 0:
				_close(n, "failed")
	if state.state == "open" and _m.t - state.shown_at >= 0.999 and _progress(n)[0] != state.shown:
		_show_goal(n)


## [have, need, unit], or [-1] when there is nothing to count.
func _progress(n: String) -> Array:
	var g: Dictionary = s.goals[n]
	match g.do:
		"hold":
			return [int(minf(_m.goals[n].held, _time(g["for"])) + 0.001), int(_time(g["for"])), "seconds"]
		"survive":
			return [int(minf(_m.t - _m.goals[n].since, _time(g["for"])) + 0.001), int(_time(g["for"])), "seconds"]
	return [-1]


func _goal_message(n: String) -> Dictionary:
	var g: Dictionary = s.goals[n]
	var message := {"m": "goal", "t": _m.t, "to": g.get("heard_by", _players), "goal": n, "state": _m.goals[n].state, "text": g.text,
		"optional": g.get("optional", false)}
	var p := _progress(n)
	if p[0] >= 0:
		message.merge({"have": p[0], "need": p[1], "unit": p[2]})
	return message


func _show_goal(n: String) -> void:
	_m.goals[n].shown = _progress(n)[0]
	_m.goals[n].shown_at = _m.t
	_show(_goal_message(n))


## When the goals decide: first who won, then the steps and talks this set off, then the end.
func _verdict() -> void:
	if s.get("ends_by", "goals") != "goals":
		return
	if _m.verdict == null:
		var counted: Array = _m.goals.keys().filter(func(n): return s.goals[n].get("optional", false) != true)
		if counted.is_empty():
			return
		var result := ""
		var guards: Array = counted.filter(func(n): return s.goals[n].do == "keep_alive" and _m.goals[n].state == "open")
		if counted.any(func(n): return _m.goals[n].state == "failed"):
			result = "lost"
		elif guards.size() < counted.size() and counted.all(func(n): return n in guards or _m.goals[n].state == "done"):
			result = "won"
		if result != "":
			_m.verdict = {"result": result, "at": _m.t}
			_note("", "", "The goals say: %s. What this set off is finished first." % result)
		return
	var since: float = _m.t - _m.verdict.at
	var busy: bool = _m.runs.any(func(r): return r.began >= _m.verdict.at) or _m.speaking != null or _m.ask != null or not _m.queue.is_empty()
	if (since >= 0.999 and not busy) or since >= LAST_WORDS - 0.001:
		_end(_m.verdict.result, _m.verdict.result, "")


func _wiped_out() -> void:
	if _m.end != null or s.get("wiped_out", "lost") != "lost" or _m.verdict != null:
		return
	var ours: Array = _m.groups.keys().filter(func(n): return s.groups[n].has("seat"))
	var by_side: bool = ours.is_empty()
	if by_side:
		ours = _m.groups.keys().filter(func(n): return s.groups[n].side == _players)
	var gone: bool = not ours.is_empty()
	var doubtful := []
	for n in ours:
		var state: Dictionary = _m.groups[n]
		if state["is"] == "comes":
			gone = false
		elif state["is"] == "waits":
			doubtful.append(n)
		elif state["is"] == "here" and (_group(n) == null or _strength(n) > 0):
			# Men whom the story or the AI leads don't keep a player in the battle, unless they can still become theirs.
			if by_side or not _m.led or state.owner == "player":
				gone = false
			else:
				doubtful.append(n)
	if gone and not doubtful.is_empty():
		if _m.hope_at < 0.0 or _m.t - _m.hope_at >= 0.999:
			_m.hope_at = _m.t
			_m.hope = _any_to_come(doubtful)
		gone = not _m.hope
	if not gone:
		_m.wiped = -1.0
		return
	if _m.wiped < 0.0:
		_m.wiped = _m.t
		_m.quiet = _m.t
	if (not _m.runs.is_empty() or _m.speaking != null or _m.ask != null) and _m.t - _m.wiped < LAST_WORDS:
		_m.quiet = _m.t
	elif _m.t - _m.quiet >= WIPED_OUT - 0.001:
		_note("", "", "No player has anyone left to lead, and nobody is still to come.")
		_end("lost", "lost", "")


# --- What can still happen

## Whether an event may still send one of these groups, or hand it to a player.
func _any_to_come(groups: Array) -> bool:
	var can := _what_can_happen()
	return can.has("anything") or groups.any(func(n): return can.has("send " + n) if _m.groups[n]["is"] == "waits" else can.has("lead " + n) or can.has("lead $it"))


## What the events may still do, as "send column" or "said bridge_taken". It starts with nothing and adds what
## follows from the rest until nothing new comes up, so events that only wait for each other don't count.
## What can't be told counts as possible.
func _what_can_happen() -> Dictionary:
	var can := {}
	if _m.stopped != "":
		return can
	_ahead = PARTS_AHEAD
	_walked.clear()
	for run in _m.runs:
		_add_steps(can, s.events[run.event].do, {}, true)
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
				if _add_steps(can, s.events[n].do, {}, false):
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
	return _may_be(can, e.when)


func _may_be_done(can: Dictionary, n: String) -> bool:
	var g: Dictionary = s.goals[n]
	var state: String = _m.goals[n].state
	if state in ["done", "failed"]:
		return state == "done"
	if can.has("finish " + n):
		return true
	if g.do == "story" or (state == "waits" and not can.has("start " + n) and not can.has("done " + g.get("after", ""))):
		return false
	return _may_be_there(can, g.group) if g.has("group") else true


## Whether this group has somebody left, or may still come.
func _may_be_there(can: Dictionary, n: String) -> bool:
	match _m.groups[n]["is"]:
		"comes": return true
		"waits": return can.has("send " + n)
		"here": return _group(n) == null or _strength(n) > 0
	return false


## Whether this condition is true or may become true.
func _may_be(can: Dictionary, c: Dictionary) -> bool:
	_ahead -= 1
	if _ahead <= 0:
		return true
	if c.has("all"):
		return c.all.all(func(x): return _may_be(can, x))
	if c.has("any"):
		return c.any.any(func(x): return _may_be(can, x))
	if c.has("chance"):                  # asking for real would throw the dice
		return c.chance > 0
	if c.has("not") or _judge(c, {}, "")[0]:
		return true
	if c.has("after"):
		return not c.has("since") or _m.events[c.since].runs > 0 or can.has("event " + c.since)
	if c.has("enters"):
		return not _m.groups.has(c.who) or _may_be_there(can, c.who)
	for word in ["gone", "half", "alive", "men", "vehicles", "arrived"]:
		if c.has(word):
			return _may_be_there(can, c[word])
	if c.has("started"):
		var after: String = s.goals[c.started].get("after", "")
		return can.has("start " + c.started) or can.has("finish " + c.started) or can.has("fail " + c.started) or can.has("done " + after)
	if c.has("done"):
		return can.has("done " + c.done)
	if c.has("failed"):
		return s.goals[c.failed].do != "story" or can.has("fail " + c.failed)
	if c.has("said"):
		return can.has("said " + c.said)
	if c.has("value"):
		return can.has("add " + c.value) or can.get("set " + c.value, []).any(func(to): return _would_do(c, to))
	return true


## Whether a value set to this would meet the condition.
static func _would_do(c: Dictionary, to) -> bool:
	if to is String and to.begins_with("$"):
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
		_ahead -= _parts(bare)
		if _ahead <= 0 or depth > OWN_STEP_DEPTH:
			_ahead = 0
			return true
		var step: Dictionary = _fill(bare, fill)
		if step.has("use"):
			var blanks := {}
			for b in s.own_steps[step.use].get("blanks", {}):
				blanks[b] = step[b]
			var key := "%s %s %s" % [step.use, under_way, JSON.stringify(blanks)]
			if not _walked.has(key):         # once is enough, however often it is used
				_walked[key] = _add_steps(can, s.own_steps[step.use].do, blanks, under_way, depth + 1)
			if not _walked[key] and not step.get("meanwhile", false):
				return false
		elif step.has("wait_until"):
			var known: bool = not JSON.stringify(step.wait_until).contains("\"$it\"")          # nobody knows yet which group that is
			if known and not under_way and not step.has("give_up") and not step.get("meanwhile", false) and not _may_be(can, step.wait_until):
				return false
		elif step.has("set"):
			_add_value(can, step.set, step.to)
		elif step.has("talk"):
			can["said " + step.talk] = true
			for choice in s.talks[step.talk].get("then_ask", {}).get("choices", []):
				for n in choice.get("set", {}):
					_add_value(can, n, choice.set[n])
		elif step.has("owner"):
			if step.to == "player":
				can["lead " + step.owner] = true
		elif step.has("event"):
			if step.on:
				can["on " + step.event] = true
		else:
			for word in ["send", "start", "finish", "fail", "add", "stage"]:
				if step.has(word):
					can[word + " " + step[word]] = true
	return true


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


func _end(ending: String, result: String, why: String) -> void:
	if _m.end != null:
		return
	for n in _m.goals:
		if s.goals[n].do == "keep_alive" and _m.goals[n].state == "open":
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
	_note("", "end", ending)
	var people := {}
	for n in s.get("people", {}):
		if s.people[n].get("soldier", false):
			var how = _person(n)
			if how != null:
				people[n] = how
	var goals := {}
	for n in _m.goals:
		if _m.goals[n].state != "waits":
			goals[n] = _m.goals[n].state
	if why == "":
		why = about.get("text", "")
	var message := {"m": "end", "to": "everyone", "result": result, "ending": ending, "why": why, "seconds": snappedf(_m.t, 0.1),
		"goals": goals, "people": people, "remember": _m.remember.duplicate(true), "losses": _losses()}
	if about.has("title"):
		message["title"] = about.title
	_m.orders = {}
	_order({"m": "end", "result": result, "ending": ending, "why": why})
	_show(message)
	_m.end = message
	_m.runs = []
	_m.queue = []
	_m.ask = null
	_m.speaking = null


func _losses() -> Dictionary:
	var all := {}
	for side in s.sides:
		all[side] = {"men": 0, "vehicles": 0}
	for n in _m.groups:
		var f = _group(n) if _m.groups[n]["is"] == "here" else null
		if f != null:
			for what in ["men", "vehicles"]:
				all[s.groups[n].side][what] += maxi(0, int(f.get(what + "_at_start", 0)) - int(f.get(what, 0)))
	return all


# --- Talks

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
		var seconds: float = line.get("seconds", 3.0)
		now.until = _m.t + seconds
		var message := {"m": "line", "to": s.talks[now.talk].get("heard_by", "everyone"), "talk": now.talk, "line": now.line, "who": who,
			"say": line.say, "by": line.get("by", "radio"), "kind": now.kind, "seconds": seconds}
		for key in ["look", "voice"]:
			if line.has(key):
				message[key] = line[key]
		if who != line.who:
			message.erase("voice")       # it is the voice of somebody else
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
	var asked: String = a.get("asked", _players)
	var seats: Array = _m.seats.keys().filter(func(n): return _m.seats[n] == "player" and (n == asked or s.seats[n].side == asked))
	_m.number += 1
	var otherwise := 1
	for i in a.choices.size():
		if a.choices[i].get("otherwise", false):
			otherwise = i + 1
	var message := {"m": "ask", "to": asked, "ask": _m.number, "talk": now.talk, "text": a.text, "choices": a.choices.map(func(c): return c.say),
		"default": otherwise, "until": snappedf(_m.t + _time(a.within), 0.01), "seats": seats}
	_m.ask = {"n": now.n, "talk": now.talk, "shown": message, "votes": {}}
	_note("", "ask", now.talk)
	_show(message)
	if seats.is_empty():
		_count_votes(true)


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
		var host = _m.seats.find_key("player")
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
		if _is(x.what, x, ""):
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
		"goals": _m.goals.keys().reduce(func(all, n): all[n] = _m.goals[n].state; return all, {}),
		"events": events, "never_ran": events.keys().filter(func(n): return events[n] == 0),
		"expected": _m.expects.map(func(x): return {"event": x.event, "what": x.what, "at": snappedf(x.at, 0.1), "result": x.result}),
		"stopped": _m.stopped, "values": _m["values"].duplicate(), "remember": _m.remember.duplicate(),
	}


func _show(message: Dictionary) -> void:
	message["t"] = snappedf(_m.t, 0.01)
	if not message.has("to"):
		message["to"] = "everyone"
	_screens.append(message.duplicate(true))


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
		if not key in [word, "note", "meanwhile"]:
			rest.append("%s: %s" % [key, step[key] if step[key] is String else JSON.stringify(step[key])])
	var first := step[word] as String if step[word] is String else JSON.stringify(step[word])
	return first + (" (%s)" % ", ".join(rest) if not rest.is_empty() else "")


func _time(text: String) -> float:
	if not _seconds.has(text):
		_seconds[text] = int(text.get_slice(":", 0)) * 60.0 + int(text.get_slice(":", 1))
	return _seconds[text]


func _part(name: String) -> Dictionary:
	return s.get(name, {})
