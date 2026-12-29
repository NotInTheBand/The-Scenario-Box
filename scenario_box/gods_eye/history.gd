extends RefCounted
## What everybody in Gods Eye View has done in this battle, and what takes it back. It runs where the battle runs, and knows
## no game: only actions (actions.gd) and who gave them. Nothing of this ever goes to another computer but a text and a number.
##
## Everybody takes back their own steps, the last one first. If somebody has changed the same thing since, `since` says who,
## so that the screen can ask first. It is never forbidden.

const MOST := 200                 # steps of one person that can be taken back
const MOST_ALL := 3000            # everything together. The oldest go first
const THERE := "there"            # the thing itself: that it came, went, or went into another. It clashes with everything about it
const STAY := ""                  # everybody of a group, and not only one man of it

## What an action changes about whoever stands in its `who`.
const ABOUT := {
	"put": ["at"], "turn": ["at"], "board": ["at", "order"], "heal": ["health"], "refill": ["men"], "remove": [THERE], "kill": [THERE],
	"order": ["order"], "clear_queue": ["order"], "unqueue": ["order"], "own": ["owner", "order"], "players": ["players"], "person": ["person"], "split": ["men"],
}
## And what the steps of a story change, by their word: [part of the scenario, what].
const STEPS := {
	"order": ["groups", "order"], "owner": ["groups", "owner"], "may_lead": ["groups", "players"], "put": ["groups", "at"], "send": ["groups", THERE], "remove": ["groups", THERE],
	"kill": ["groups", THERE], "start": ["goals", "state"], "finish": ["goals", "state"], "fail": ["goals", "state"], "drop": ["goals", "state"],
}

var groups_now := func() -> Dictionary: return {}               # "#412" -> its group, for every man and vehicle there is
var newest := func(one: String) -> String: return one           # the number that somebody has now who was taken away and came back

var _steps := []                  # {"n", "at": when it last turned round, "turns": each time, the first one when it was done, "who", "text", "action", "back", "marks", "undone", "tried"}, in the order of "at"
var _last := 0
var _where = null                 # `groups_now` while something is written down, asked once and only if somebody has a number


func begin() -> void:
	_steps = []
	_last = 0


## Somebody did this. `back`: the actions that take it back, or null. Gives the number of the step.
## Whoever does something new has given up on what they had taken back.
func did(who, action: Dictionary, made: Array, back, text := "") -> int:
	for s in _steps:
		if s.who == who and s.undone:
			s.back = []                     # it stays in the list, because others may have done something before it went
			s.action = {}
	_last += 1
	var step := {"n": _last, "at": _last, "turns": [_last], "who": who, "text": text, "action": action, "back": back if back is Array else [], "undone": false, "tried": false, "marks": {}}
	_mark(step.marks, [action] + step.back, made)
	_steps.append(step)
	_make_room(who)
	return step.n


# Older ones can't be taken back any more. They stay in the list while something before them can, because they still count as changes.
func _make_room(who) -> void:
	var left := MOST
	for i in range(_steps.size() - 1, -1, -1):
		var s: Dictionary = _steps[i]
		if s.who == who and not s.back.is_empty():
			left -= 1
			if left < 0:
				s.back = []
				s.action = {}
	while not _steps.is_empty() and (_steps[0].back.is_empty() or _steps.size() > MOST_ALL):
		_steps.pop_front()


## The step that `who` would take back next, or with `again` do again. {} if there is none. Only to read.
func next(who, again := false) -> Dictionary:
	var best := {}
	for s in _steps:
		if s.who == who and s.undone == again and not s.back.is_empty():
			best = s                # in the order of "at", so the last one is right for both
	return best


## A step by its number, whoever did it. {} if it can't be taken back or done again.
func step(n: int) -> Dictionary:
	for s in _steps:
		if s.n == n and not s.back.is_empty():
			return s
	return {}


## Who has changed the same thing after this step: [{"who", "thing": "groups.alpha", "what": "order"}], each person once, the
## last one first. Empty is good.
func since(one: Dictionary) -> Array:
	var out := []
	var mine := {}
	_mark(mine, one.back, [])
	for i in range(_steps.size() - 1, -1, -1):
		var s: Dictionary = _steps[i]
		if s.at <= one.at:
			break
		# What came and went again meanwhile, or went and came again, is as it was.
		var was_done: bool = s.turns.filter(func(t: int) -> bool: return t <= one.at).size() % 2 == 1
		if was_done == not s.undone or out.any(func(x: Dictionary) -> bool: return x.who == s.who):
			continue
		var found := _clash(mine, s.marks)
		if not found.is_empty():
			out.append(found.merged({"who": s.who}))
	return out


## It was taken back, or done again. `turned`: what turns it round once more. `by`: who did that. `over`: although `since` had
## named somebody, so for them this is a change like any other.
func turned_round(n: int, turned: Array, by, over := false) -> void:
	for i in _steps.size():
		var s: Dictionary = _steps[i]
		if s.n != n:
			continue
		_steps.remove_at(i)
		if over:
			_last += 1
			var marks := {}
			_mark(marks, s.back, [])
			_steps.append({"n": _last, "at": _last, "turns": [_last], "who": by, "text": "", "action": {}, "back": [], "undone": false, "tried": false, "marks": marks})
		_last += 1
		s.at = _last
		s.undone = not s.undone
		s.tried = false
		s.back = turned
		s.turns.append(_last)
		if not s.undone:
			s.marks = {}
			_mark(s.marks, ([s.action] if not s.action.is_empty() else []) + turned, [])
		_steps.append(s)                # also with nothing to turn it round again: others still have to hear of it
		return


## Only a part of `one` could be taken back or done again. The rest of it is a step of its own, to be tried once more.
func rest_of(one: Dictionary, rest: Array) -> void:
	_last += 1
	var turns := [_last] if one.undone else [_last, _last]         # `one` has turned round already
	var s := {"n": _last, "at": _last, "turns": turns, "who": one.who, "text": one.text, "action": {}, "back": rest, "undone": not one.undone, "tried": true, "marks": {}}
	_mark(s.marks, rest, [])
	_steps.append(s)


## Some of it couldn't be done yet, such as for want of room. This much is left to try once more.
func left_over(n: int, rest: Array) -> void:
	for s in _steps:
		if s.n == n:
			s.back = rest
			s.tried = true


## What everybody did, the last one first: [{"n", "who", "text", "undone"}]. For the host, who may take back any of it.
func list(most := 60) -> Array:
	var out := []
	for i in range(_steps.size() - 1, -1, -1):
		var s: Dictionary = _steps[i]
		if s.text != "" and out.size() < most:
			out.append({"n": s.n, "who": s.who, "text": s.text, "undone": s.undone, "can": not s.back.is_empty()})
	return out


# --- What an action is about -------------------------------------------------------------------

# Fills `marks`: "groups.alpha" -> {"at": {"#412": true}}, with STAY for everybody in it.
func _mark(marks: Dictionary, actions: Array, made: Array) -> void:
	_where = null
	_mark_all(marks, actions, made)
	_where = null


func _mark_all(marks: Dictionary, actions: Array, made: Array) -> void:
	for n in made if not actions.is_empty() and actions[0].a != "join" else []:         # that one was there before
		if n is String and not n.begins_with("#"):
			_put(marks, "groups" if _makes_groups(actions) else _part_of(actions), n, THERE)
	for a in actions:
		var name_: String = a.name if a.get("name") is String else ""
		match a.a:
			"many":
				_mark_all(marks, a.actions, [])
			"place":
				if name_ != "":
					_put(marks, "groups", name_, THERE)
			"arrive":
				for n in a.get("gone", []) + a.get("names", []):
					_put(marks, "groups", n, THERE)
			"join":                # the first one takes the others in, and they are gone
				for i in a.who.size():
					_put(marks, "groups", a.who[i], "men" if i == 0 else THERE)
			"change":
				for what in ["skill", "safe", "ammo", "name"]:
					if a.has(what):
						_about(marks, a.who, [what])
			"side_ai":
				_put(marks, "sides", a.side, "ai")
			"trigger", "place_mark", "goal":
				if name_ != "":
					_put(marks, {"trigger": "events", "place_mark": "places", "goal": "goals"}[a.a], name_, THERE)
			"run", "stop", "listen":
				_put(marks, "events", a.event, "state")
			"do":
				_mark_steps(marks, a.steps)
			"copy", "say", "keep", "time":
				pass
			_:
				_about(marks, a.get("who", []), ABOUT.get(a.a, [THERE]))
				if a.a == "split" and name_ != "":
					_put(marks, "groups", name_, THERE)
		for part in a.get("with", {}):
			for n in a["with"][part]:
				_put(marks, part, n, THERE)


func _about(marks: Dictionary, who: Array, whats: Array) -> void:
	for n in who:
		for what in whats:
			_put(marks, "groups", n, what)


func _mark_steps(marks: Dictionary, steps: Array) -> void:
	for step_ in steps:
		if not step_ is Dictionary:
			continue
		for word in step_:
			if STEPS.has(word) and step_[word] is String:
				_put(marks, STEPS[word][0], step_[word], STEPS[word][1])
			elif step_[word] is Array:
				_mark_steps(marks, step_[word])


func _put(marks: Dictionary, part: String, n: String, what: String) -> void:
	var one := STAY
	if n.begins_with("#"):
		if _where == null:
			_where = groups_now.call()
		one = n
		n = _where.get(newest.call(n), "?")        # "?": gone meanwhile
	marks.get_or_add("%s.%s" % [part, n], {}).get_or_add(what, {})[one] = true


# {"thing", "what"} that both are about, or {}.
func _clash(mine: Dictionary, theirs: Dictionary) -> Dictionary:
	for thing in mine:
		for a in mine[thing] if theirs.has(thing) else {}:
			for b in theirs[thing]:
				if (a == b or a == THERE or b == THERE) and _meet(mine[thing][a], theirs[thing][b]):
					return {"thing": thing, "what": b}
	return {}


func _meet(some: Dictionary, others: Dictionary) -> bool:
	if some.has(STAY) or others.has(STAY):
		return true
	var now := {}
	for one in some:
		now[newest.call(one)] = true
	return others.keys().any(func(one: String) -> bool: return now.has(newest.call(one)))


static func _makes_groups(actions: Array) -> bool:
	return actions.any(func(a: Dictionary) -> bool: return a.a in ["place", "arrive", "copy", "split", "join", "put", "order", "own", "players", "remove", "many"])


static func _part_of(actions: Array) -> String:
	for a in actions:
		var part: String = {"trigger": "events", "place_mark": "places", "goal": "goals", "person": "people"}.get(a.a, "")
		if part != "":
			return part
	return "groups"
