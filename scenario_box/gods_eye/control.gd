extends RefCounted
## Gods Eye View: who leads which group. The host's orders one after the other, the AI for a whole side, and what happens
## when a player gives an order of their own. It knows groups and steps of a story, but nothing of the game: every order goes
## through the story engine (`mode.story.do`), so that triggers, saving and the picture on the screen know of it.
## Player orders go first: the first one takes a group over, and what the host had planned for it is dropped.

const FIELDS := ["do", "place", "along", "vehicle", "forced", "spread", "rounds", "for", "quiet"]      # of an order, as in a scenario
const MOST_IN_QUEUE := 20
const MOST_AT_ONCE := 200            # groups in one action
const STEPS := 120                   # handed to the story at once. A list may have 200
const KEPT := ["_of", "_ai", "_side", "_by_hand", "_taken", "_by", "_side_by"]
const LOOK := 0.25                   # seconds between two looks at how far the orders are
const AIM_AGAIN := 5.0               # seconds between two aims of the AI for the same group
const AIM_MOVED := 40.0              # metres: another aim has to be this far from the last one, or the AI would turn all the time
const BESIDE := 12.0                 # metres between groups that would otherwise stand on the same spot
const TO_COVER := 40.0               # metres that a group goes at most out of its way for cover
const AROUND_IT := 11.0              # metres around its point in which a squad looks for cover
const NEAREST := 4.0                  # metres around a point that count as there, at least and at most, where an order says so itself
const FARTHEST_NEAR := 200.0
const FURTHEST := 60.0               # metres from the point, at most, for groups that keep their places beside each other
const WATCH := 2.0                   # seconds between two looks at how the own team is doing
const NEAR := "eye_near_"             # and the name of a unit: the place around it, wherever it goes
const QUIET := 30.0                  # seconds before the same group is mentioned again
const LONGEST := 3600.0              # seconds of waiting in a queue

var mode
var _of := {}        # group -> {now, id, before, queue, wait, back}: what the host told it. `now` is {} while it only waits. `back`: who gets it afterwards, "player", "ai" or ""
var _ai := {}        # group -> {kind, at, next, was}: led by the AI because its side is, and what was before
var _side := {}      # side -> kind of aim, while the AI leads it: "goals", "enemies" or "here"
var aimed := {}      # group -> {"move": [x, z, ...]}: where each kind of order led it last, once its place beside others and its cover were found
var _by_hand := {}   # group -> true: the host has told it something himself, so the AI of the side leaves it alone
var _coming := {}    # group -> true: it rides in, on a side that the AI leads
var _taken := {}     # group -> {"owner", "players"}: which of the two the host took from the players
var _by := {}        # group -> who told it something last, by the number of a person (battle_desk.gd). Nobody here: the host
var _side_by := {}   # the same for sides that the AI leads
var _waiting = null  # steps for the story while several groups are told something, or null
var _changed := {}   # group -> what those steps change about it
var _to_lend := []
var _still := []
var _clock := 0.0
var _look := 0.0
var _sprung := {}   # group that lay in wait and has opened fire -> until when the host doesn't hear of it again
var _look_at_ambushes := 0.0
var _fell := {}     # group of the host's side -> {known, quiet}: how many had fallen when the host last heard of it
var _watch := 0.0
var _turn := 0       # which group of the AI gets its aim looked at next


func setup(mode_) -> void:
	mode = mode_
	mode.battle.player_ordered.connect(_player_ordered)
	mode.battle.player_refused.connect(_player_refused)


## A new battle, or the same once more.
func begin() -> void:
	_of = {}
	_ai = {}
	_side = {}
	_by_hand = {}
	aimed = {}
	_coming = {}
	_fell = {}
	_sprung = {}
	_look_at_ambushes = 0.0
	_watch = 0.0
	_taken = {}
	_by = {}
	_side_by = {}
	_clock = 0.0
	_look = 0.0


# --- Many at once ------------------------------------------------------------------------------

## Runs `what` and hands its steps to the story in one go. The story looks through the whole scenario each time it's asked, so
## eighty groups one after the other would stop the picture for a second. If it says no, everything is done again one by one,
## so that each group has its own answer.
func at_once(what: Callable):
	if _waiting != null:
		return what.call()
	var before := {}
	for part in KEPT:
		before[part] = get(part).duplicate(true)
	_waiting = []
	_changed = {}
	_to_lend = []
	_still = []
	var out = what.call()
	var steps: Array = _waiting
	_waiting = null
	var why := ""
	for i in range(0, steps.size(), STEPS):
		if why == "":
			why = mode.story.do(steps.slice(i, i + STEPS))
	if why == "":
		for n in _to_lend:
			mode.battle.lend(n, true)
		for n in _still:
			mode.battle.still_theirs(n)
		return out
	for part in KEPT:
		set(part, before[part])
	return what.call()


func _do(steps: Array) -> String:
	if _waiting == null:
		return mode.story.do(steps)
	_waiting.append_array(steps)
	for step in steps:
		if step.has("owner"):
			_changed.get_or_add(step.owner, {}).merge({"owner": step.to, "order": {}}, true)      # whoever is handed over has no order any more
		elif step.has("may_lead"):
			_changed.get_or_add(step.may_lead, {})["players"] = step.on
		elif step.has("order"):
			var order: Dictionary = step.duplicate(true)
			order.erase("order")
			_changed.get_or_add(step.order, {})["order"] = {} if order.do == "stop" else order
	return ""


# How it is once the steps that wait are done.
func _about(n: String) -> Dictionary:
	var now: Dictionary = mode.engine().about_group(n)
	if not now.get("holds", {}).is_empty():
		now.order = now.holds
	if _waiting != null and not now.is_empty():
		now.merge(_changed.get(n, {}), true)
	return now


func _lend(n: String) -> void:
	if _waiting == null:
		mode.battle.lend(n, true)
	else:
		_to_lend.append(n)


func _still_theirs(n: String) -> void:
	if _waiting == null:
		mode.battle.still_theirs(n)
	else:
		_still.append(n)


# --- Orders ------------------------------------------------------------------------------------

func act_order(action: Dictionary) -> Dictionary:
	var got := _groups_in(action)
	return _no(got.why) if got.has("why") else at_once(_order_all.bind(action, got))


func _order_all(action: Dictionary, got: Dictionary) -> Dictionary:
	var who: Array = got.who
	if action.get("near") in who and who.size() > 1:        # the others go with the one that was clicked
		who = who.filter(func(n): return n != action.near)
	var order := _order_in(action.merged({"who": who}, true))
	if order.has("why"):
		return _no(order.why)
	var queue: bool = action.get("queue") is bool and action.queue
	if order["do"] == "wait" and not queue and who.all(func(n): return _is_free(n)):
		return _no("Waiting only makes sense behind another order. Hold Shift while you give the next one.")
	var undo := []
	var given := 0
	var whys := []
	var aims := _beside(who, order, action.get("together") == true)
	if action.get("cover") is bool and action.cover:
		_into_cover(who, order, action.get("against"), aims)
	for n in who:
		var step: Dictionary = order.duplicate(true)
		if aims.has(n):
			step["place"] = aims[n]
		elif step["do"] == "hold" and not step.has("place"):
			step["place"] = _where_it_stays(n)
		var before := _as_before(n)
		var why := _add(n, step) if queue or order["do"] == "wait" else _tell(n, step)
		if why == "":
			given += 1
			_is_whose(n)
			undo.append_array(before)
			if step.get("place") is Array:
				aimed.get_or_add(n, {})[step["do"]] = step.place
		elif not why in whys:
			whys.append(why)
	if given == 0:
		return _no(whys[0] if not whys.is_empty() else "Nobody of them can do that now.")
	var text := "%s: %s" % [_named(who) if whys.is_empty() else "%d of %d groups" % [given, who.size()], _in_words(order, queue)]
	return {"ok": true, "made": got.made, "undo": _back_from(got, undo), "text": text + ("" if whys.is_empty() else ". " + str(whys[0]))}


# Where a group holds, or else where it is.
func _where_it_stays(n: String):
	var now: Dictionary = _about(n).get("order", {})
	if now.get("do") == "hold" and now.has("place"):
		return now.place
	var at := _spot(n)
	return [snappedf(at.x, 0.1), snappedf(at.y, 0.1)] if at.is_finite() else []


func act_clear_queue(action: Dictionary) -> Dictionary:
	var got := _groups_in(action)
	if got.has("why"):
		return _no(got.why)
	var undo := []
	for n in got.who:
		if _of.has(n):
			for step in _of[n].queue:
				undo.append(_as_action(n, step, true))
			_of[n].queue = []
			_is_whose(n)
	if undo.is_empty():
		return _no("Nothing was waiting behind their orders.")
	return {"ok": true, "made": [], "undo": undo, "text": "%s: nothing more after this order" % _named(got.who)}


## Takes one order out of what waits, or with `back` puts it there again. It is the one with `behind` orders behind it: counted
## from the end, because the next one may begin while the host is still pointing at it.
func act_unqueue(action: Dictionary) -> Dictionary:
	var got := _groups_in(action)
	if got.has("why"):
		return _no(got.why)
	var behind := maxi(int(action.behind), 0)
	var undo := []
	var last := {}
	for n in got.who:
		var queue: Array = _of[n].queue if _of.has(n) else []
		if action.has("back"):
			if action.back.get("do") is String and _of.has(n) and queue.size() < MOST_IN_QUEUE:
				last = action.back
				queue.insert(maxi(queue.size() - behind, 0), last.duplicate(true))
				undo.append({"a": "unqueue", "who": [n], "behind": behind})
		elif behind < queue.size():
			last = queue.pop_at(queue.size() - 1 - behind)
			undo.append({"a": "unqueue", "who": [n], "behind": behind, "back": last})
	if undo.is_empty():
		return _no("It has nothing left to wait behind." if action.has("back") else "That order isn't waiting any more.")
	return {"ok": true, "made": [], "undo": undo, "text": "%s: %s" % [_named(got.who), _in_words(last, true) if action.has("back") else "won't do that any more"]}


# Instead of whatever they are doing.
func _tell(n: String, step: Dictionary) -> String:
	var why := _begin(n, step)
	if why == "":
		_of[n].queue = []
		_of[n].wait = 0.0
		if _side.has(_side_of(n)) or _ai.has(n):
			_ai.erase(n)
			_by_hand[n] = true
	return why


# Behind what they are doing. Somebody with nothing to do begins at once.
func _add(n: String, step: Dictionary) -> String:
	if _is_free(n) and step["do"] != "wait":
		return _tell(n, step)
	if not _of.has(n):
		# What they do now came from a trigger. The host's orders come after it.
		var now: Dictionary = _about(n)
		_of[n] = {"now": now.order, "id": now.id, "before": 0, "queue": [], "wait": 0.0, "back": _whose(n, now)}
	if _never_ends(_of[n].queue[-1] if not _of[n].queue.is_empty() else _of[n].now):
		return "\"%s\" patrols without end, so nothing after it would ever begin. Give the patrol a number of rounds." % _title(n)
	if _of[n].queue.size() >= MOST_IN_QUEUE:
		return "\"%s\" already has %d orders waiting." % [_title(n), MOST_IN_QUEUE]
	_of[n].queue.append(step)
	_by_hand[n] = true
	return ""


static func _never_ends(step: Dictionary) -> bool:
	return step.get("do") == "patrol" and int(step.get("rounds", 0)) == 0


func _is_free(n: String) -> bool:
	if _of.has(n):
		return false
	return _about(n).get("order", {}).is_empty()


# The order begins now. Whoever a player or the AI leads is lent to the host for it. The player can take them back at any time.
func _begin(n: String, step: Dictionary) -> String:
	var now: Dictionary = _about(n)
	if now.get("is") != "here":
		return "\"%s\" isn't on the field." % _title(n)
	var back: String = _whose(n, now)
	var steps := []
	if now.owner != "story":
		steps.append({"owner": n, "to": "story"})
	steps.append({"order": n}.merged(step))
	var why: String = _do(steps)
	if why != "":
		return why
	if back == "player":
		_lend(n)
	var queue: Array = _of[n].queue if _of.has(n) else []
	_of[n] = {"now": step, "id": 0, "before": now.id, "queue": queue, "wait": 0.0, "back": back}
	_find_id(n)
	return ""


# Who gets it back once the host's orders are done. The AI of a side takes it again by itself.
func _whose(n: String, now: Dictionary) -> String:
	if _of.has(n):
		return _of[n].back
	var before: String = _ai[n].was.owner if _ai.has(n) else now.owner
	return before if before in ["player", "ai"] else ""


# The engine gives every order a number. It may only do so with its next step.
func _find_id(n: String) -> void:
	var now: Dictionary = _about(n)
	if _of[n].id == 0 and now.id != _of[n].before and now.id != 0:
		_of[n].id = now.id


# --- Each step of the battle -------------------------------------------------------------------

## Also while the mode is closed: orders go on, and the AI goes on leading.
func tick(seconds: float) -> void:
	_clock += seconds
	_watch_over()
	_watch_ambushes()
	if _of.is_empty() and _ai.is_empty() and _side.is_empty():
		return
	_look -= seconds
	if _look > 0.0:
		return
	var passed := LOOK - _look
	_look = LOOK
	for n in _of.keys():
		_go_on(n, passed)
	_lead_sides()


# Whoever lies in wait opens fire by themselves. The host reads it once, and again only if they had been quiet for a while.
func _watch_ambushes() -> void:
	if _clock < _look_at_ambushes or not mode.is_inside():
		return
	_look_at_ambushes = _clock + LOOK
	var now: Dictionary = mode.battle.ambushes()
	for n in now:
		if now[n]:
			if _clock >= _sprung.get(n, -INF):
				mode.told.emit({"m": "note", "who": [n], "text": "\"%s\" has opened fire from where it lay in wait" % _title(n)})
			_sprung[n] = _clock + QUIET
	for n in _sprung.keys():
		if not now.has(n):
			_sprung.erase(n)


# The host's own team fights on while they are up here. One line when a group of it loses men, so that nobody dies unnoticed.
func _watch_over() -> void:
	if not mode.is_inside():
		_fell.clear()
		return
	if _clock < _watch:
		return
	_watch = _clock + WATCH
	var side: String = mode.own_side.call()
	var worst := ""
	var most := 0
	var left := 0
	for n in mode.battle.scenario().groups:
		if _side_of(n) != side or mode.battle.is_anothers(n) or _about(n).get("is") != "here":
			continue
		var g: Dictionary = mode.battle.about(n)
		if g.is_empty():
			continue
		var alive := int(g.men) + int(g.vehicles)
		var fell: int = int(g.men_at_start) + int(g.vehicles_at_start) - alive
		if not _fell.has(n):
			_fell[n] = {"known": fell, "quiet": 0.0}
		elif fell < _fell[n].known:                     # somebody was helped up
			_fell[n].known = fell
		elif fell - _fell[n].known > most and _clock >= _fell[n].quiet:
			most = fell - _fell[n].known
			worst = n
			left = alive
	if worst != "":
		_fell[worst] = {"known": _fell[worst].known + most, "quiet": _clock + QUIET}
		mode.told.emit({"m": "note", "who": [worst], "text": ("\"%s\" is lost" if left == 0 else "\"%s\" is losing people, {n} left".replace("{n}", str(left))) % _title(worst)})


func _go_on(n: String, passed: float) -> void:
	var mine: Dictionary = _of[n]
	var now: Dictionary = _about(n)
	if now.get("is") != "here":
		_of.erase(n)
		return
	if mine.wait > 0.0:
		mine.wait -= passed
		if mine.wait <= 0.0:
			_next(n)
		return
	_find_id(n)
	if mine.id == 0:
		if now.went == "failed":         # nobody is left who could do it
			_of.erase(n)
		return
	if now.id != mine.id:
		# Somebody else had a word since: a trigger, or a player who took them over.
		if not mine.queue.is_empty():
			_note(n, "A trigger gave \"%s\" another order, so what you had planned for it is off." % _title(n))
		_drop(n)
		return
	if now.went == "":
		return
	if now.went == "failed":
		_note(n, "\"%s\" couldn't finish its order: %s.%s" % [_title(n), _in_words(mine.now, false), " It goes on with the next one." if not mine.queue.is_empty() else ""])
	_next(n)


func _next(n: String) -> void:
	var mine: Dictionary = _of[n]
	if mine.queue.is_empty():
		var last: Dictionary = mine.now
		var back: String = mine.back
		_of.erase(n)
		# Whoever holds a place goes on doing so until somebody says something else.
		if last.get("do") == "hold":
			if back == "player":
				_remember(n, "owner", true)
			return
		_by_hand.erase(n)
		if back == "player":
			var seat := _seat_needed(n, _about(n))
			_do([{"owner": n, "to": "player"}.merged({"seat": seat} if seat != "" else {})])
		elif back == "ai":
			# It stays around the place where the host wanted it.
			_do([{"owner": n, "to": "ai"}.merged({"place": last.place} if last.has("place") and last["do"] != "withdraw" else {})])
		return
	var step: Dictionary = mine.queue.pop_front()
	if step["do"] == "wait":
		mine.now = step
		mine.wait = float(step.seconds)
		return
	var why := _begin(n, step)
	if why != "":
		_note(n, "\"%s\" can't do what came next: %s" % [_title(n), why])
		mine.now = {}
		_next(n)


func _drop(n: String) -> void:
	_of.erase(n)


# --- Players -----------------------------------------------------------------------------------

func _player_ordered(n: String) -> void:
	if _of.has(n) and not _of[n].queue.is_empty():
		_note(n, "A player leads \"%s\" now, so what you had planned for it is off." % _title(n))
	_drop(n)
	if _ai.has(n) or _side.has(_side_of(n)):
		_by_hand[n] = true
	_ai.erase(n)


func _player_refused(n: String) -> void:
	_note(n, "Somebody tried to give \"%s\" an order. Players can't control it, so it goes on as before." % _title(n))


func act_players(action: Dictionary) -> Dictionary:
	if not action.get("on") is bool:
		return _no("Say whether players can control them.")
	var got := _groups_in(action)
	if got.has("why"):
		return _no(got.why)
	var undo := []
	var steps := []
	for n in got.who:
		var now: Dictionary = _about(n)
		var was := _may_players(n, now)
		if was != action.on or not now.players is bool:
			steps.append({"may_lead": n, "on": action.on})
			if was != action.on:
				undo.append({"a": "players", "who": [n], "on": was})
	if not steps.is_empty():
		var why: String = _do(steps)
		if why != "":
			return _no(why)
		for x in undo:
			_remember(x.who[0], "players", x.on and not action.on)
			_is_whose(x.who[0])
	return {"ok": true, "made": got.made, "undo": _back_from(got, undo), "text": "" if undo.is_empty() and got.undo.is_empty() else "%s: players can%s control %s" % [_named(got.who), "" if action.on else "'t", "it" if got.who.size() == 1 else "them"]}


## `order` may stand in it: what they go on with. Undo uses that.
func act_own(action: Dictionary) -> Dictionary:
	var got := _groups_in(action)
	return _no(got.why) if got.has("why") else at_once(_own_all.bind(action, got))


func _own_all(action: Dictionary, got: Dictionary) -> Dictionary:
	var to = action.get("owner")
	if not to in ["player", "ai", "story", "frozen"]:
		return _no("Nobody called \"%s\" can lead them." % str(to))
	var order := {}
	if action.has("order"):
		order = _order_in(action.order if action.order is Dictionary else {})
		if order.has("why"):
			return _no(order.why)
	var seat := str(action.get("seat", ""))
	if seat != "" and (to != "player" or not mode.battle.scenario().get("seats", {}).has(seat)):
		return _no("There is no such player.")
	var undo := []
	var whys := []
	var everybodys := false
	for n in got.who:
		var before := _as_before(n)
		var may := _may_players(n, _about(n))
		everybodys = everybodys or seat != "" and _about(n).get("seat", "") == ""
		var why := _hand_to(n, to, order, seat, action.get("lend") == true)
		if why == "":
			_is_whose(n)
			undo.append_array(before)
			if may != _may_players(n, _about(n)):
				undo.append({"a": "players", "who": [n], "on": may})
		else:
			whys.append(why)
	if whys.size() == got.who.size():
		return _no(whys[0])
	var whose := "led by the players again" if seat == "" else "led by %s now" % _text(mode.battle.scenario().seats[seat].get("name", seat))
	# No action makes a group everybody's again.
	var back = null if everybodys else _back_from(got, undo)
	return {"ok": true, "made": got.made, "undo": back, "text": "%s: %s" % [_named(got.who), {"player": whose, "ai": "led by the AI",
		"story": "does only what you say", "frozen": "frozen"}[to]] + ("" if whys.is_empty() else ". " + whys[0])}


# Whom to name when a group goes to the players. "" if the scenario says whose it is, or that it is everybody's. Without a name the
# checker refuses the others, such as those brought for the story, or a part of a group that the story leads.
func _seat_needed(n: String, now: Dictionary) -> String:
	var entry: Dictionary = mode.battle.scenario().groups[n]
	if entry.has("seat") or entry.get("players", false) or mode.units == null or not mode.units.has_method("seat_for"):
		return ""
	return str(now.get("seat", "")) if str(now.get("seat", "")) != "" else mode.units.seat_for(_side_of(n))


func _hand_to(n: String, to: String, order := {}, seat := "", lend := false) -> String:
	var now: Dictionary = _about(n)
	if now.get("is") != "here":
		return "\"%s\" isn't on the field." % _title(n)
	var before := _whose(n, now)
	var steps := []
	if to == "player":
		if not _is_led_by_people(_side_of(n)):
			return "Nobody plays on the side of \"%s\"." % _title(n)
		if seat != "" and mode.battle.scenario().seats[seat].get("side", "") != _side_of(n):
			return "\"%s\" is on another side than this player." % _title(n)
		if seat == "":
			seat = _seat_needed(n, now)
		var entry: Dictionary = mode.battle.scenario().groups[n]
		# Said again if it was switched on during the battle: the checker knows only what is written and what stands in the steps.
		if seat == "" and entry.get("seat", "") == "" and not entry.get("players") is bool or now.players is bool and not now.players:
			steps.append({"may_lead": n, "on": true})
	if now.owner != to or seat != "" and seat != mode.battle.seat_of(n):
		steps.append({"owner": n, "to": to}.merged({"seat": seat} if seat != "" else {}))
	if not order.is_empty():
		steps.append({"order": n}.merged(order))
	var why: String = "" if steps.is_empty() else _do(steps)
	if why != "":
		return why
	if to != "player":
		mode.battle.lend(n, lend)                # without `lend` for good
	if to == "player":
		_remember(n, "owner", false)
		_remember(n, "players", false)
	elif before == "player":
		_remember(n, "owner", true)
		_still_theirs(n)
	# While the AI leads the whole side, it leads this one with the others.
	if to == "ai" and _side.has(_side_of(n)) and order.is_empty():
		if not _ai.has(n):
			_ai[n] = {"kind": _side[_side_of(n)], "at": [], "next": 0.0, "was": {"owner": before if before != "" else "story", "order": {}}}
		_by_hand.erase(n)
	else:
		_ai.erase(n)
		_by_hand[n] = true
	_of.erase(n)
	return ""


func _remember(n: String, what: String, taken: bool) -> void:
	var one: Dictionary = _taken.get(n, {})
	if taken:
		one[what] = true
	else:
		one.erase(what)
	if one.is_empty():
		_taken.erase(n)
	else:
		_taken[n] = one


## Who has told groups or sides something that still counts: the numbers of persons, the host's among them.
func holders() -> Array:
	var out := {}
	for n in _taken.keys() + _of.keys():
		out[_by.get(n, 0)] = true
	for side_ in _side:
		out[_side_by.get(side_, 0)] = true
	return out.keys()


## What one of them led is another's now.
func hand_over(from: int, to: int) -> void:
	for by in [_by, _side_by]:
		for n in by.keys():
			if by[n] == from:
				if to == 0:
					by.erase(n)
				else:
					by[n] = to


## This person can't change anything any more, and so can't take anything back either. So everybody leads again what they led
## before, the AI lets go of the sides that this person gave it, and what was still planned is off. What others said counts on.
func give_back_from(who: int) -> void:
	at_once(_give_back_from.bind(who))


func _give_back_from(who: int) -> void:
	for n in _of.keys():
		if _by.get(n, 0) == who and _of[n].back == "player" and not _taken.has(n):
			_remember(n, "owner", true)
	for side_ in _side.keys():
		if _side_by.get(side_, 0) != who:
			continue
		_give_back(side_)
		_side.erase(side_)
		_side_by.erase(side_)
	for n in _of.keys():
		if _by.get(n, 0) == who:
			_of.erase(n)
	for n in _taken.keys():
		if _by.get(n, 0) != who:
			continue
		var had: Dictionary = _taken[n]
		_taken.erase(n)
		var now: Dictionary = _about(n)
		if now.get("is") != "here":
			continue
		var steps := []
		if had.has("players"):
			steps.append({"may_lead": n, "on": true})
		if had.has("owner") and now.owner != "player":
			var seat := _seat_needed(n, now)
			steps.append({"owner": n, "to": "player"}.merged({"seat": seat} if seat != "" else {}))
		if not steps.is_empty():
			_do(steps)
	for n in _by.keys():
		if _by[n] == who:
			_by.erase(n)


# --- The AI for a side -------------------------------------------------------------------------

func act_side_ai(action: Dictionary) -> Dictionary:
	return at_once(_side_to_ai.bind(action))


func _side_to_ai(action: Dictionary) -> Dictionary:
	var side = action.get("side")
	if not side is String or not mode.battle.scenario().sides.has(side):
		return _no("There is no such side.")
	if not action.get("on") is bool:
		return _no("Say whether the AI leads this side.")
	var kind = action.get("aim", "goals")
	if not kind in ["goals", "enemies", "here"]:
		return _no("The AI can go for the goals or the nearest enemies, or stay here.")
	var undo := [{"a": "side_ai", "side": side, "on": _side.has(side), "aim": _side.get(side, "goals")}]
	if _side.has(side):
		# Whoever isn't in its hands is kept out again, and who has something planned keeps that.
		for n in mode.battle.scenario().groups:
			if _side_of(n) != side:
				continue
			var now: Dictionary = _about(n)
			if now.get("is") == "here" and (_of.has(n) if _ai.has(n) else not _of.has(n) and _is_for_ai(n, now)):
				undo.append_array(_as_before(n))
	if not action.on:
		var back := _give_back(side)
		_side.erase(side)
		_side_by.erase(side)
		_forget_hands(side)
		return {"ok": true, "made": [], "undo": undo, "text": "The AI no longer leads %s: %s" % [_side_title(side), _count(back) + " back"]}
	_side[side] = kind
	_side_by[side] = _giver()
	_forget_hands(side)
	var kept := 0
	var taken := 0
	var told := 0           # by the mission, on a side that people lead
	for n in mode.battle.scenario().groups:
		if _side_of(n) != side or _about(n).get("is") != "here":
			continue
		if _of.has(n):
			_by_hand[n] = true
			kept += 1
		elif _ai.has(n):
			_ai[n].merge({"kind": kind, "next": 0.0}, true)
			taken += 1
		elif _take(n, kind):
			taken += 1
		elif _about(n).owner in ["story", "frozen"]:
			told += 1
	var text := "The AI leads %s" % _side_title(side)
	if taken > 0 or kept + told == 0:
		text += ": " + _count(taken) if taken > 0 else ". Nobody is there for it yet"
	if kept > 0:
		text += ". %s with your orders stay%s with you" % [_count(kept), "s" if kept == 1 else ""]
	if told > 0:
		text += ". %s go%s on with what the mission says" % [_count(told), "es" if told == 1 else ""]
	return {"ok": true, "made": [], "undo": undo, "text": text}


func _forget_hands(side: String) -> void:
	for n in _by_hand.keys():
		if _side_of(n) == side:
			_by_hand.erase(n)


func _is_led_by_people(side: String) -> bool:
	return mode.battle.scenario().sides.get(side, {}).get("led_by") == "players"


# Whether the AI of a side may have this group. On a side that people lead, it takes what they could lead or what the host
# made; what the scenario's own story leads stays with the story. Other players keep theirs.
func _is_for_ai(n: String, now: Dictionary) -> bool:
	if _is_riding(n) or now.owner in ["frozen", "ai", ""]:            # "": has only just come, and gets its owner in a moment
		return false
	if not _is_led_by_people(_side_of(n)):
		return true
	if now.owner == "player":
		return not _is_anothers(n, _side_by.get(_side_of(n), _giver()))
	return now.players == true or n.begins_with("eye_")


# Reinforcements on their way, and what brings them. Whoever took them then would let them get out at the edge of the map.
func _is_riding(n: String) -> bool:
	return mode.units != null and mode.units.has_method("rides_in") and (mode.units.rides_in(n) or mode.units.is_taxi(n))


func _take(n: String, kind: String) -> bool:
	var now: Dictionary = _about(n)
	if not _is_for_ai(n, now):
		return false
	var was := {"owner": now.owner, "order": now.order}
	if now.owner == "player":
		was.order = mode.battle.last_word(n)
	if _do([{"owner": n, "to": "ai"}]) != "":
		return false
	if now.owner == "player":
		_lend(n)
	_ai[n] = {"kind": kind, "at": [], "next": 0.0, "was": was}
	return true


# Back to whoever had them, with the order from before. Whoever got another word meanwhile stays as they are.
func _give_back(side_: String) -> int:
	var back := 0
	for n in _ai.keys():
		if _side_of(n) != side_:
			continue
		var had: Dictionary = _ai[n]
		_ai.erase(n)
		var now: Dictionary = _about(n)
		if now.get("is") != "here" or now.owner != "ai":
			continue
		var steps := [{"owner": n, "to": had.was.owner}]
		if not had.was.order.is_empty():
			steps.append({"order": n}.merged(had.was.order))
		elif had.was.owner == "story":
			steps.append({"order": n, "do": "stop"})
		if _do(steps) == "" or _do([{"owner": n, "to": "story"}]) == "":
			back += 1            # at least they are nobody's, and stand
	return back


# Groups that came since, and other aims. One aim at a time, so that a big side costs little.
func _lead_sides() -> void:
	for side in _side:
		for n in mode.battle.scenario().groups:
			if not _ai.has(n) and not _of.has(n) and not _by_hand.has(n) and _side_of(n) == side and _about(n).get("is") == "here":
				if _is_riding(n):
					_coming[n] = true
				elif _coming.erase(n) and _about(n).owner == "ai":        # the ride has given them to the AI already
					_ai[n] = {"kind": _side[side], "at": [], "next": 0.0, "was": {"owner": "ai", "order": {}}}
				else:
					_take(n, _side[side])
	var led := _ai.keys()
	for i in led.size():
		_turn = (_turn + 1) % led.size()
		var n: String = led[_turn]
		var mine: Dictionary = _ai[n]
		if _clock < mine.next:
			continue
		var now: Dictionary = _about(n)
		if now.get("is") != "here" or now.owner != "ai":
			_ai.erase(n)                 # gone, or a trigger gave it to somebody else
			return
		mine.next = _clock + AIM_AGAIN
		var aim := _aim_of(n, mine.kind)
		var at: Vector2 = aim.at
		mine["says"] = aim.says
		if at.is_finite() and (mine.at.is_empty() or Vector2(mine.at[0], mine.at[1]).distance_to(at) > AIM_MOVED):
			mine.at = [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]
			mode.battle.aim_ai(n, Vector3(at.x, 0.0, at.y))
		return


# What the AI should take next. Goals of its own side go first, then those it can spoil for the others.
# As few as possible go to the same one, and each takes the nearest of those.
func _aim_of(n: String, kind: String) -> Dictionary:
	var here := _spot(n)
	if kind == "here":
		return {"at": Vector2(_ai[n].at[0], _ai[n].at[1]) if not _ai[n].at.is_empty() else here, "says": "This one defends where it is"}
	if kind == "goals":
		var best := {}
		var least := INF
		var side := _side_of(n)
		for goal in mode.engine().open_aims():
			var at := _spot(goal.group) if goal.has("group") else _place(goal.place)
			if not at.is_finite() or goal.get("group") == n or goal.has("group") and _side_of(goal.group) == side:
				continue
			var there := 0
			for other in _ai:
				if other != n and _side_of(other) == side and not _ai[other].at.is_empty() and Vector2(_ai[other].at[0], _ai[other].at[1]).distance_to(at) <= AIM_MOVED:
					there += 1
			var cost := here.distance_to(at) + 400.0 * there + (0.0 if goal.side == side else 1000.0)
			if cost < least:
				least = cost
				best = {"at": at, "says": "This one goes for: %s" % _text(mode.battle.scenario().goals.get(goal.goal, {}).get("text", ""))}
		if not best.is_empty():
			return best
	return {"at": _flat(mode.battle.nearest_enemies(n)), "says": "This one goes for the nearest enemies"}


# --- What others ask ---------------------------------------------------------------------------

## For the picture. `to` is where the order leads, for a line on the map.
func about(n: String) -> Dictionary:
	var now: Dictionary = _about(n)
	if now.is_empty():
		return {}
	var mine: Dictionary = _of.get(n, {})
	var order: Dictionary = now.order
	if mine.get("wait", 0.0) > 0.0:
		order = {"do": "wait", "seconds": ceilf(mine.wait)}
	var rides: bool = mode.units != null and mode.units.has_method("rides_in") and mode.units.rides_in(n)
	if rides:
		order = {"do": "arrive"}
	var ai_by: String = "" if now.owner != "ai" else "side" if _ai.has(n) else "host" if _by_hand.has(n) else ""
	return {"owner": now.owner, "seat": mode.battle.seat_of(n), "players": _may_players(n, now) and _is_led_by_people(_side_of(n)), "order": _with_spot(order),
		"queue": (mine.get("queue", []) + (mode.units.told_for_later(n).map(_order_in) if mode.units != null else [])).map(_with_spot), "ai_by": ai_by, "why": _why(n, now, mine, ai_by) if not rides else mode.units.about_the_ride(n) + ". Hold Shift to order what comes afterwards",
		"aim": _ai[n].at.duplicate() if ai_by == "side" else [], "sprung": mode.battle.has_sprung(n)}


# Whether players may choose it: what the box says, or else whether it is theirs. A group on loan still is.
func _may_players(n: String, now: Dictionary) -> bool:
	if now.players is bool:
		return now.players
	return now.owner == "player" or now.owner != "frozen" and mode.battle.is_lent(n) or _of.has(n) and _of[n].back == "player" or _ai.has(n) and _ai[n].was.owner == "player"


func side(n: String) -> Dictionary:
	return {"ai": _side.has(n), "aim": _side.get(n, "")}


## Whether it still does what somebody told it from here, or waits for the next of it.
func has_order(n: String) -> bool:
	return _of.has(n)


func is_ai(n: String) -> bool:
	return _side.has(n)


## One line about who leads a group, and why. The question every host has sooner or later.
func _why(n: String, now: Dictionary, mine: Dictionary, ai_by: String) -> String:
	if now.owner == "frozen":
		return "Frozen. Give it an order to wake it up"
	if ai_by == "side":
		return "The AI leads the whole side. %s" % (str(_ai[n].get("says", "")) if not _ai[n].at.is_empty() else "It hasn't told them anything yet")
	if ai_by == "host":
		return "You gave it to the AI"
	if now.owner == "ai":
		return "The AI leads it, as the scenario says"
	var barred: bool = now.players is bool and not now.players
	if not mine.is_empty():
		if barred and mine.back == "player":
			return "Does what you told it, and then waits for you"
		return "Does what you told it" + {"player": ", and then goes back to its player", "ai": ", and then the AI leads it again"}.get(mine.back, "")
	if now.owner == "player":
		return "Waits for you, because players can't control it" if barred else "A player leads it"
	if now.get("holds", {}).get("do") == "hold":
		if now.holds.get("quiet") != true:
			return "Is where it was told to stay"
		return "Has opened fire from where it lay in wait. Men in cover hide again once it's quiet" if mode.battle.has_sprung(n) \
			else "Lies in wait and holds its fire until an enemy is close"
	var ride: String = mode.units.about_the_ride(n) if mode.units != null and mode.units.has_method("about_the_ride") else ""
	if ride != "":
		return ride
	if not now.order.is_empty():
		return "Does what a trigger told it"
	return "Has no order"


func _with_spot(order: Dictionary) -> Dictionary:
	var at := Vector2.INF
	if order.get("place") is Array:
		at = Vector2(order.place[0], order.place[1])
	elif order.has("place"):
		at = _place(str(order.place))
	elif order.has("vehicle"):
		at = _spot(str(order.vehicle))
	return order.merged({"to": [at.x, at.y]}) if at.is_finite() else order


## Somebody was set down elsewhere. The order they had goes on from there; whoever had none stays there.
func after_put(who: Array) -> void:
	for n in who:
		if _about(str(n)).get("is") == "here":
			mode.battle.order_again(n)
			if _ai.has(n) and _ai[n].kind == "here":
				_ai[n].at = []


func save() -> Dictionary:
	return {"of": _of, "ai": _ai, "side": _side, "by_hand": _by_hand, "taken": _taken, "clock": _clock, "by": _seats_of(_by), "side_by": _seats_of(_side_by)}.duplicate(true)


# Persons are others in the next match, so a save names the seats. The host needs no entry.
func _seats_of(by: Dictionary) -> Dictionary:
	var out := {}
	for n in by:
		if by[n] != 0:
			out[n] = mode.desk.seat_of(by[n])
	return out


## It may come from a file, which can hold anything. What doesn't have the right shape, or is about a group that isn't there,
## is left out. The orders themselves are looked at by the checker, like any others, when their turn comes.
func load_state(saved: Dictionary) -> void:
	begin()
	var s: Dictionary = mode.battle.scenario()
	var groups: Dictionary = s.get("groups", {})
	for part in [["_of", "of", groups, _is_plan], ["_ai", "ai", groups, _is_led], ["_side", "side", s.get("sides", {}), func(x): return x in ["goals", "enemies", "here"]],
			["_by_hand", "by_hand", groups, func(x): return x is bool], ["_taken", "taken", groups, func(x): return x is Dictionary]]:
		var had = saved.get(part[1])
		for n in had if had is Dictionary else {}:
			if part[2].has(n) and part[3].call(had[n]):
				get(part[0])[n] = had[n].duplicate(true) if had[n] is Dictionary else had[n]
	for part in [[_by, "by", groups], [_side_by, "side_by", s.get("sides", {})]]:
		var had = saved.get(part[1])
		for n in had if had is Dictionary and mode.get("desk") != null else {}:
			if part[2].has(n):
				part[0][n] = mode.desk.whoever_has(had[n] if had[n] is String and s.get("seats", {}).has(had[n]) else "")
	_clock = float(saved.clock) if saved.get("clock") is float else 0.0
	for n in _of:
		_of[n].id = int(_of[n].id)               # JSON has no whole numbers
		_of[n].before = int(_of[n].before)
	for n in _ai:
		_ai[n].at = []                           # so that the AI hears its aim again


static func _is_plan(x) -> bool:
	return _has(x, {"now": [TYPE_DICTIONARY], "id": [TYPE_INT, TYPE_FLOAT], "before": [TYPE_INT, TYPE_FLOAT], "queue": [TYPE_ARRAY], "wait": [TYPE_FLOAT], "back": [TYPE_STRING]}) \
		and x.queue.size() <= MOST_IN_QUEUE and x.queue.all(func(step): return _has(step, {"do": [TYPE_STRING]}) and (step["do"] != "wait" or _has(step, {"seconds": [TYPE_INT, TYPE_FLOAT]})))


static func _is_led(x) -> bool:
	return _has(x, {"kind": [TYPE_STRING], "at": [TYPE_ARRAY], "next": [TYPE_FLOAT], "was": [TYPE_DICTIONARY]}) and _has(x.was, {"owner": [TYPE_STRING], "order": [TYPE_DICTIONARY]})


static func _has(x, kinds: Dictionary) -> bool:
	return x is Dictionary and kinds.keys().all(func(key): return typeof(x.get(key)) in kinds[key])


# --- Small things ------------------------------------------------------------------------------

# A line for the host about something that no action asked for.
func _note(n: String, text: String) -> void:
	var message := {"m": "note", "text": text}
	if mode.get("desk") == null:
		mode.told.emit(message)
	else:
		mode.desk.note(_by.get(n, 0), message)


# --- Whose word it was -------------------------------------------------------------------------

# Who is changing something now. A helper of the host counts as the host.
func _giver() -> int:
	return mode.desk.acting if mode.get("desk") != null and mode.desk.acting is int else 0


func _is_whose(n: String) -> void:
	if _giver() == 0:
		_by.erase(n)
	else:
		_by[n] = _giver()


# Whether another player than `who` leads this group.
func _is_anothers(n: String, who: int) -> bool:
	if who == 0:
		return mode.battle.is_anothers(n)
	var seat: String = mode.battle.seat_of(n)
	return seat != "" and seat != mode.desk.seat_of(who) and mode.battle.seat_is_taken(seat)


func _no(why: String) -> Dictionary:
	return {"ok": false, "why": why}


# The groups an action is about. Single men and vehicles become a group of their own first.
func _groups_in(action: Dictionary) -> Dictionary:
	var who := []
	var single := []
	for x in action.who if action.get("who") is Array else []:
		if x is String and x.begins_with("#"):
			single.append(x)
		elif x is String and mode.battle.scenario().groups.has(x):
			if not x in who:
				who.append(x)
		else:
			# A person never reads the name behind it. An AI program knows its groups by nothing else.
			return {"why": "\"%s\" isn't there any more." % str(x).left(40) if mode.desk != null and mode.desk.acting is String else "This group isn't there any more."}
	if who.size() + single.size() > MOST_AT_ONCE:
		return {"why": "That are too many at once."}
	var made := []
	var undo := []
	if not single.is_empty():
		var got: Dictionary = mode.units.as_groups(single)
		if got.has("why"):
			return {"why": got.why}
		made = got.made
		undo = got.undo
		who.append_array(got.who.filter(func(n): return not n in who))
	var here := who.filter(func(n): return _about(n).get("is") == "here")
	if here.is_empty():
		return {"why": "Choose somebody first." if who.is_empty() else "\"%s\" isn't on the field." % _title(who[0])}
	return {"who": here, "made": made, "undo": undo}


# Whoever was set apart for this goes back into their group, and does what it does. There is nothing else to take back for them.
static func _back_from(got: Dictionary, undo: Array) -> Array:
	return undo.filter(func(x): return not x.get("who", [""])[0] in got.made) + got.undo


# The order in an action, with the names that a scenario has. The story's own check looks at the rest.
func _order_in(action: Dictionary) -> Dictionary:
	var what = action.get("do")
	if what is String and what == "wait":
		var seconds = action.get("seconds")
		if not (seconds is float or seconds is int) or not is_finite(seconds) or seconds <= 0.0 or seconds > LONGEST:
			return {"why": "Say how long to wait, up to an hour."}
		return {"do": "wait", "seconds": seconds}
	var out := {}
	for f in FIELDS:
		if action.has(f):
			out[f] = action[f]
	if action.has("at"):
		var at = action.at
		if not at is Array or at.size() != 2 or not at.all(func(x): return (x is float or x is int) and is_finite(x)):
			return {"why": "That isn't a point on the map."}
		out["place"] = [snappedf(at[0], 0.1), snappedf(at[1], 0.1)]
		var near = action.get("radius")            # how near is near enough
		if (near is float or near is int) and is_finite(near):
			out.place.append(clampf(near, NEAREST, FARTHEST_NEAR))
	if not what is String:
		return {"why": "Say what they should do."}
	if action.has("near"):
		var why := _around(action.near, what, action.who)
		if why != "":
			return {"why": why}
		out["place"] = NEAR + action.near
	return out


# Another unit instead of a point: they follow it wherever it goes. The story has places around a group for that.
func _around(n: String, what: String, who: Array) -> String:
	if mode.engine().about_group(n).get("is") != "here":
		return "\"%s\" isn't on the field." % _title(n)
	if n in who:
		return "\"%s\" can't follow itself." % _title(n)
	if not what in ["attack", "hold", "move", "search"]:
		return "They can only attack, search or stay near another unit."
	if mode.battle.scenario().get("places", {}).has(NEAR + n):
		return ""
	return mode.story.add("places", NEAR + n, {"around": n, "radius": 30, "name": _title(n)})


# Several groups sent to one point stay beside each other, as they stand now, but closer. An attack goes to the point itself.
func _beside(who: Array, order: Dictionary, together: bool) -> Dictionary:
	if who.size() < 2 or together or not order["do"] in ["move", "hold", "withdraw", "patrol"] or not order.get("place") is Array:
		return {}
	var spots := {}
	var middle := Vector2.ZERO
	for n in who:
		spots[n] = _spot(n)
		if not spots[n].is_finite():
			return {}
		middle += spots[n] / who.size()
	var furthest := 0.0
	var nearest := INF
	for n in who:
		furthest = maxf(furthest, spots[n].distance_to(middle))
		for other in who:
			if other != n:
				nearest = minf(nearest, spots[n].distance_to(spots[other]))
	var to := Vector2(order.place[0], order.place[1])
	var out := {}
	var most := maxf(FURTHEST, BESIDE * who.size() * 0.5)
	for i in who.size():
		var off: Vector2 = (spots[who[i]] - middle) * minf(1.0, most / maxf(furthest, 1.0))
		if nearest * minf(1.0, most / maxf(furthest, 1.0)) < BESIDE:          # they stand in each other, so in a row across the way there
			var way := (to - middle).normalized() if to.distance_to(middle) > 1.0 else Vector2.RIGHT
			off = way.orthogonal() * BESIDE * (i - (who.size() - 1) * 0.5)
		out[who[i]] = [snappedf(to.x + off.x, 0.1), snappedf(to.y + off.y, 0.1)] + order.place.slice(2)
	return out


# Whoever is to stand somewhere gets a spot close by where the squad finds something to get behind. Nobody goes where others are
# sent already. `against`: where the enemy is, so that the cover is on the right side of them, or null.
func _into_cover(who: Array, order: Dictionary, against, aims: Dictionary) -> void:
	if not order["do"] in ["move", "hold", "withdraw"] or not order.get("place") is Array:
		return
	var foe := Vector3(against[0], 0.0, against[1]) if against is Array else Vector3.INF
	var taken := []
	for n in aimed:
		var theirs: Dictionary = {} if n in who else _about(n).get("order", {})
		if theirs.get("place") is Array and theirs.get("do") in ["move", "hold", "withdraw"]:
			taken.append(Vector2(theirs.place[0], theirs.place[1]))
	for i in who.size():
		var n: String = who[i]
		var to: Array = aims.get(n, order.place)
		var at := Vector2(to[0], to[1])
		var spots: Array = mode.battle.cover_near(Vector3(at.x, 0.0, at.y), TO_COVER + AROUND_IT, foe)
		var g: Dictionary = mode.battle.about(n)
		var men := int(g.get("men", 0)) if int(g.get("vehicles", 0)) == 0 else 0
		var next: Array = who.slice(i + 1).filter(func(other): return aims.has(other)).map(func(other): return Vector2(aims[other][0], aims[other][1]))
		var best := best_cover(spots, at, men, taken + next, Vector2(foe.x, foe.z))
		taken.append(best)
		# The point itself may be the best one already. Then they have to come right up to it, too, or they stop in the open before it.
		if best != at or _covers(spots, at, men):
			aims[n] = [snappedf(best.x, 0.1), snappedf(best.y, 0.1), minf(to[2] if to.size() > 2 else AROUND_IT, AROUND_IT)]      # right at it, not somewhere near


## Of the places behind something, the one around which most of a squad finds its own, not far from `at` and hardly
## nearer to an enemy at `foe`. `at` itself if nothing is better enough to go there.
static func best_cover(spots: Array, at: Vector2, men: int, taken := [], foe := Vector2.INF) -> Vector2:
	if men <= 0 or spots.is_empty():
		return at
	var cells := _in_cells(spots)
	var best := at
	var worth := _covered(cells, at, men) + 0.25          # a few places more aren't worth the way
	for cell in cells:
		var p := _middle_of_cell(cell)
		var way := p.distance_to(at)
		if foe.is_finite() and p.distance_to(foe) < at.distance_to(foe) - BESIDE:
			continue
		if way > TO_COVER or taken.any(func(t): return t.distance_to(p) < BESIDE):
			continue
		var is_worth := _covered(cells, p, men) - way / TO_COVER * 0.25
		if is_worth > worth:
			worth = is_worth
			best = p
	return best


## Up to `most` spots around which a whole squad finds cover, the nearest first, well apart from each other.
static func most_cover(spots: Array, at: Vector2, men: int, most: int) -> Array:
	var cells := _in_cells(spots)
	var there := cells.keys().map(_middle_of_cell)
	there.sort_custom(func(a, b): return a.distance_squared_to(at) < b.distance_squared_to(at))
	var out := []
	for p in there:
		if out.size() < most and not out.any(func(o): return o.distance_to(p) < TO_COVER) and _covered(cells, p, men) >= 1.0:
			out.append(p)
	return out


# How many there are in each square of 6 m, so that a town with thousands of them costs no more than a wood.
static func _in_cells(spots: Array) -> Dictionary:
	var cells := {}
	for p in spots:
		var cell := Vector2i((p / 6.0).floor())
		cells[cell] = cells.get(cell, 0) + 1
	return cells


static func _middle_of_cell(cell: Vector2i) -> Vector2:
	return Vector2(cell) * 6.0 + Vector2(3.0, 3.0)


# The part of the men that finds cover around a point, 0 to 1.
static func _covered(cells: Dictionary, p: Vector2, men: int) -> float:
	var sum := 0
	var middle := Vector2i((p / 6.0).floor())
	for x in range(-2, 3):
		for z in range(-2, 3):
			var cell := middle + Vector2i(x, z)
			if cells.has(cell) and _middle_of_cell(cell).distance_to(p) <= AROUND_IT:
				sum += cells[cell]
	return minf(1.0, float(sum) / men)


## Whether this version of the game can say where cover is.
func knows_cover() -> bool:
	return mode.battle.knows_cover()


## Whether at least half of a group could get behind something where it stands.
func has_cover(at: Vector2, men: int) -> bool:
	return _covers(mode.battle.cover_near(Vector3(at.x, 0.0, at.y), AROUND_IT), at, men)


static func _covers(spots: Array, at: Vector2, men: int) -> bool:
	return men > 0 and spots.filter(func(p): return at.distance_to(p) <= AROUND_IT).size() * 2 >= men


## The same for units.gd, for a group that is taken away or joined to another and may come back.
func as_before(n: String) -> Array:
	return _as_before(n) if mode.engine().about_group(n).get("is") == "here" else []


# Ordinary actions that lead back to how a group is led now.
func _as_before(n: String) -> Array:
	var now: Dictionary = _about(n)
	var mine: Dictionary = _of.get(n, {})
	var out := []
	var queue: Array = mine.get("queue", []).map(func(step): return _as_action(n, step, true))
	if mine.get("wait", 0.0) > 0.0:
		queue.push_front({"a": "order", "who": [n], "do": "wait", "seconds": mine.wait, "queue": true})
	if now.owner == "player":
		var word: Dictionary = mode.battle.last_word(n)
		var back := {"a": "own", "who": [n], "owner": "player"}
		if now.seat != "":
			back["seat"] = now.seat
		return [back.merged({} if word.is_empty() else {"order": word})] + queue + _box_before(n, now)
	# A group on loan goes back first, and is then taken on loan again by the order.
	var lent: String = mine.get("back", "")
	if now.order.is_empty() and queue.is_empty() and mine.get("now", {}).get("do") == "hold":
		lent = ""             # holds its place, and goes on doing so
	out.append({"a": "own", "who": [n], "owner": lent if lent != "" else now.owner})
	if lent == "" and now.owner != "player" and mode.battle.is_lent(n):
		out[-1]["lend"] = true
	if now.owner == "ai" and lent == "player":
		out.append({"a": "own", "who": [n], "owner": "ai"})       # by the AI of its side, which knows whose it is
	if now.owner == "frozen":
		return out + queue
	if now.owner == "story" and now.order.is_empty() and lent == "":
		out.append({"a": "order", "who": [n], "do": "stop"})
	if not now.order.is_empty():
		out.append(_as_action(n, now.order, false))
	return out + queue + _box_before(n, now)


# Giving a group back to a player opens it to them. So whoever was closed is closed again.
func _box_before(n: String, now: Dictionary) -> Array:
	return [{"a": "players", "who": [n], "on": false}] if now.players is bool and not now.players and _whose(n, now) == "player" else []


func _as_action(n: String, step: Dictionary, queue: bool) -> Dictionary:
	var out := {"a": "order", "who": [n]}.merged(step)
	if step.get("place") is Array:
		out.erase("place")
		out["at"] = step.place.slice(0, 2)
		if step.place.size() > 2:
			out["radius"] = step.place[2]
	if queue:
		out["queue"] = true
	return out


func _side_of(n: String) -> String:
	return str(mode.battle.scenario().groups.get(n, {}).get("side", ""))


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _spot(n: String) -> Vector2:
	return _flat(mode.battle.middle_of(n))


func _place(n: String) -> Vector2:
	return _flat(mode.battle.place_at(n))


func _title(n: String) -> String:
	var e: Dictionary = mode.battle.scenario().groups.get(n, {})
	if mode.units != null and mode.units.has_method("called"):
		return mode.units.called(n)
	if e.has("name"):
		return _text(e.name)
	if e.get("units", []).is_empty():        # was there before us, in a skirmish
		return "Vehicle" if e.get("counted_in") == "vehicles" else "Squad"
	return mode.units.title(e.units) if mode.units != null and mode.units.has_method("title") else n


func _text(what) -> String:
	return mode.battle.words(what) if what is String and mode.battle.has_method("words") else str(what)


func _side_title(n: String) -> String:
	var title = mode.battle.scenario().sides[n].get("name", "")
	return _text(title) if title is String and title != "" else n.capitalize()


func _named(who: Array) -> String:
	return "\"%s\"" % _title(who[0]) if who.size() == 1 else _count(who.size())


func _count(i: int) -> String:
	return "1 group" if i == 1 else "%d groups" % i


func _in_words(order: Dictionary, queue: bool) -> String:
	if order.get("place") is String and order.place.begins_with(NEAR):
		return {"attack": "goes after \"%s\"", "hold": "lies in wait around \"%s\"" if order.get("quiet") == true else "stays with \"%s\"", "move": "goes to \"%s\"", "search": "looks for \"%s\""}.get(order["do"], str(order["do"]).replace("%", "") + " around \"%s\"") % _title(order.place.trim_prefix(NEAR)) + (
			", after what it is doing" if queue else "")
	var what: String = {"move": "goes there", "attack": "attacks there", "hold": "lies in wait there" if order.get("quiet") == true else "holds this place", "withdraw": "falls back there", "patrol": "patrols between here and there" if order.has("place") else "patrols", "stop": "stops",
		"resume": "goes on", "search": "searches there", "ride": "gets in", "unload": "gets out", "wait": "waits"}.get(order["do"], str(order["do"]))
	return what + (", after what it is doing" if queue else "")
