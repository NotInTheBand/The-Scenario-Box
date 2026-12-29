extends RefCounted
# Plays a mission in a dry run without anybody at the keys: it reaches the open goals of the players one after the other, the
# straight way. It says what has to happen next, as an entry for the plan (docs/format.md, "Dry runs"), so that everything it
# does can be seen, taken back and kept. It shows whether a mission can come to an end at all and what never happens on the
# way. It doesn't show whether players can win the fights in it.
#
# Knows neither a window nor the game.

const PAUSE := 8.0          # seconds of battle time between two things, so that one can follow it
const STUCK := 60.0         # after so long without anything new it helps triggers along that lead to no goal, too
const TRIES := 3            # so often the same thing, at most
const DEEP := 4
const SOON := 60.0          # seconds that it waits for enemies who are about to set out
const NEAR := 80.0          # metres from which it can come to a fight

var side := ""
var _run: RefCounted
var _next := PAUSE
var _look := 0.0
var _under_way := {}        # group -> where it was sent last
var _done := {}             # what it did already -> how often
var _seen := 0
var _still := 0.0           # since when nothing new has happened
var _leads_to := {}         # goal -> the events that finish it
var _starts := {}           # goal -> the events that start it
var _sets := {}             # switch or counter -> the events that change it
var _topples := {}          # place -> the events that bring its buildings down
var _orders := {}           # group, list or side -> the events that send it somewhere
var _pushes := false        # nothing else helps, so it moves those as well whom the story leads
var _wins := []
var _hurts := {}            # events that lose a goal or the battle
var _keeps := {}              # places that lose something once the others hold them
var _closes := {}           # events that fail a goal: no harm in the one that wins, because what was left over has to be closed there


## Before the run begins: questions that the plan leaves open get the first answer.
static func answer_all(scenario: Dictionary, plan: Dictionary) -> void:
	var talks: Variant = scenario.get("talks")
	for n in talks if talks is Dictionary else {}:
		if talks[n] is Dictionary and talks[n].has("then_ask") and not plan.answers.has(n):
			plan.answers[n] = 1


## Whether this event loses a goal or the battle. It never sets one of these off.
func loses(event: String) -> bool:
	return _hurts.has(event)


## For this run, which has begun.
func setup(run: RefCounted) -> void:
	_run = run
	var s: Dictionary = run.s
	for n in s.get("sides", {}):
		if side == "" and s.sides[n].get("led_by") == "players":
			side = n
	for n in s.get("events", {}):
		_look_through(n, s.events[n].get("do", []))
	for n in _closes:
		if not n in _wins:
			_hurts[n] = true
	for n in _hurts:
		_look_for_places(s.get("events", {}).get(n, {}).get("when"))


## Goes along with the run: call it after each step. What has to happen goes into the run and into its plan.
func go_on(plan: Dictionary) -> void:
	if _run.t < _look:
		return
	_look = _run.t + 1.0
	var x := next()
	if x.is_empty():
		return
	var at := ceili(_run.t)
	x["at"] = "%d:%02d" % [at / 60, at % 60]
	plan.then.append(x)
	_run.add(x)


## The next thing that has to happen, or {} while there is nothing to do but wait. Ask again whenever some time has passed.
func next() -> Dictionary:
	if _run.seen.size() != _seen:
		_seen = _run.seen.size()
		_still = _run.t
	if _run.engine.ended():
		return {}
	var out := _in_reach()
	if out.is_empty() and _run.t < _next:
		return {}
	if out.is_empty():
		out = _towards_a_goal()
	if out.is_empty():
		out = _first(_wins.map(func(n: String) -> Callable: return _for_event.bind(n, 0)))
	# While somebody walks there is something to wait for, and for those who hold a place while the enemy is coming.
	if out.is_empty() and _run.t - _still > STUCK and _run.groups.keys().any(func(n: String) -> bool: return _run.is_walking(n) if _is_ours(n) else _comes_for_a_place(n)):
		return {}
	if out.is_empty() and _run.t - _still > STUCK:
		out = _anything()
		if out.is_empty() and not _pushes and not _run.groups.keys().any(func(n: String) -> bool: return _is_ours(n) and (_run.is_walking(n) or _run.is_under_way(n))):
			_pushes = true
			out = _towards_a_goal()
		_still = _run.t
	if out.is_empty():
		return {}
	_next = _run.t + PAUSE
	var key := JSON.stringify(out)
	_done[key] = _done.get(key, 0) + 1
	if out.has("walk"):
		_under_way[out.walk] = out.to
	return out


# --- What leads where ----------------------------------------------------------------------------

func _look_through(event: String, steps: Variant, inside: Array = []) -> void:
	if steps is Dictionary:
		if steps.get("use") is String and not steps.use in inside:   # a step of the maker's own
			_look_through(event, _run.s.get("own_steps", {}).get(steps.use, {}).get("do", []), inside + [steps.use])
		if steps.get("finish") is String:
			_note(_leads_to, steps.finish, event)
		if steps.get("start") is String:
			_note(_starts, steps.start, event)
		for word in ["set", "add"]:
			if steps.get(word) is String:
				_note(_sets, steps[word], event)
		if steps.get("order") is String:
			_note(_orders, steps.order, event)
		if steps.get("collapse") is String:
			_note(_topples, steps.collapse, event)
		if steps.get("fail") is String and _run.s.get("goals", {}).get(steps.fail, {}).get("side", side) == side:   # the others' may fail
			_closes[event] = true
		if steps.has("end"):
			var how: Variant = steps.end
			var ending: Variant = _run.s.get("endings", {}).get(how)
			var good: bool = how is String and how != "lost" and not (ending is Dictionary and ending.get("result") == "lost")
			if good and steps.get("side", side) == side:
				_wins.append(event)
			elif not good:
				_hurts[event] = true
		for key in steps:
			_look_through(event, steps[key], inside)
	elif steps is Array:
		for one in steps:
			_look_through(event, one, inside)


func _look_for_places(when: Variant) -> void:
	if when is Dictionary:
		if when.get("holds") is String and when.get("side", side) != side:
			_keeps[when.holds] = true
		for key in when:
			_look_for_places(when[key])
	elif when is Array:
		for one in when:
			_look_for_places(one)


func _note(into: Dictionary, goal: String, event: String) -> void:
	if not into.has(goal):
		into[goal] = []
	if not event in into[goal]:
		into[goal].append(event)


# --- Goals ---------------------------------------------------------------------------------------

func _towards_a_goal() -> Dictionary:
	var goals: Dictionary = _run.s.get("goals", {})
	var states: Dictionary = _run.engine.report().goals
	var ours: Array = goals.keys().filter(func(n: String) -> bool: return goals[n].get("side", side) == side)
	var open: Array = ours.filter(func(n: String) -> bool: return states.get(n) == "open" and goals[n].get("unless_failed") != true)
	open.sort_custom(func(a: String, b: String) -> bool: return not goals[a].get("optional", false) and goals[b].get("optional", false))
	var out := _first(open.map(func(n: String) -> Callable: return _for_goal.bind(n, 0)))
	if not out.is_empty():
		return out
	# Those that a trigger still has to open.
	var closed: Array = ours.filter(func(n: String) -> bool: return states.get(n) == "waits" and _starts.has(n))
	for n in closed:
		out = _first(_starts[n].map(func(e: String) -> Callable: return _for_event.bind(e, 0)))
		if not out.is_empty():
			return out
	return {}


# Whoever has to be destroyed and comes past ours, as in an ambush, doesn't get by.
func _in_reach() -> Dictionary:
	var goals: Dictionary = _run.s.get("goals", {})
	for g in goals:
		if goals[g].get("do") != "destroy" or goals[g].get("side", side) != side:
			continue
		for n in _under(goals[g].get("group", "")):
			if _is_there(n) and _run.is_under_way(n) and _comes_near(n, [_run.where(n)]) and _run.engine.report().goals.get(g) == "open":
				var out := _kill(n, 0, true)
				if not out.is_empty():
					return out
	return {}


# Whether a trigger that only waits for its time is about to send this group somewhere.
func _drives_soon(n: String) -> bool:
	for e in _run.s.get("events", {}):
		var event: Dictionary = _run.s.events[e]
		if event.get("when") is Dictionary and event.when.get("after") is String and not event.when.has("since") and _run._seconds(event.when.after) > _run.t - 2.0 \
				and _run._seconds(event.when.after) < _run.t + SOON and event.get("do", []).any(func(x: Variant) -> bool: return x is Dictionary and x.get("order") is String and n in _under(x.order)):
			return true
	return false


# Whether this way leads anywhere near one of ours.
func _comes_near(n: String, way: Array) -> bool:
	for g in _run.groups:
		if g == n or not _is_ours(g) or not _is_there(g):
			continue
		var p := Vector2(_run._where(g)[0], _run._where(g)[1])
		for i in way.size():
			if not way[i] is Array:
				continue
			var a := Vector2(way[i][0], way[i][1])
			var b := Vector2(way[i - 1][0], way[i - 1][1]) if i > 0 else a
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= NEAR:
				return true
	return false


func _for_goal(n: String, deep: int) -> Dictionary:
	var g: Dictionary = _run.s.goals[n]
	match g.get("do"):
		"take", "hold", "reach":
			var who: Array = _under(g.get("group", "")) if g.has("group") else []
			if g.has("person"):
				who = [_run._group_of(g.person)]
			return _bring(who, g.get("place", ""), side, g.do != "reach", g.has("share"), deep)
		"destroy":
			return _first(_under(g.get("group", "")).map(func(one: String) -> Callable: return _kill.bind(one, 0)))
		"story":
			if not _leads_to.has(n):
				return _first(_rivals().map(func(one: String) -> Callable: return _kill.bind(one, 0)))
			return _first(_leads_to.get(n, []).map(func(e: String) -> Callable: return _for_event.bind(e, deep + 1)))
	return {}


# With more than two sides that people lead, the last one left wins: the groups of the others, one side after the other.
func _rivals() -> Array:
	var sides: Dictionary = _run.s.get("sides", {})
	var led := sides.keys().filter(func(n: String) -> bool: return sides[n].get("led_by") == "players")
	var out := []
	for one in led if led.size() > 2 else []:
		out.append_array(_run.s.groups.keys().filter(func(n: String) -> bool: return one != side and _run.s.groups[n].side == one))
	return out


# --- Triggers ------------------------------------------------------------------------------------

func _for_event(n: String, deep: int) -> Dictionary:
	if deep > DEEP or _hurts.has(n):
		return {}
	var why: Dictionary = _run.engine.why_not(n)
	# One that repeats may have to run again, such as "a wave is beaten" until five are.
	if why.is_empty() or why.runs > 0 and not _run.s.events[n].has("repeat") or not why.listens:
		return {}
	# Whoever already stands in one of the places that this trigger asks for stays there, and doesn't leave for the next one.
	var there: Array = why.conditions.filter(func(one: Dictionary) -> bool: return one.met and one.condition.has("enters")).map(func(one: Dictionary) -> Variant: return one.condition.get("who"))
	for one in why.conditions:
		if not one.met and not one["not"] and not (one.condition.has("enters") and one.condition.get("who") in there):
			var out := _make_true(one.condition, n, deep)
			if not out.is_empty():
				return out
	return {}


func _make_true(c: Dictionary, event: String, deep: int) -> Dictionary:
	if c.has("enters"):
		return _bring(_come_near(_under(c.get("who", "")), c.get("who", ""), c.enters), c.enters, _side_named(c.get("who", "")), false, c.has("share"), deep)
	if c.has("holds"):
		return _bring([], c.holds, c.get("side", side), true, false, deep)
	if c.has("called"):
		return _unless_done({"call": event}) if _run.calls().any(func(one: Dictionary) -> bool: return one.event == event) else {}
	if c.has("done"):
		return _for_goal(c.done, deep + 1) if _run.s.get("goals", {}).has(c.done) and _run.engine.report().goals.get(c.done) == "open" else {}
	if c.has("value"):
		return _first(_sets.get(c.value, []).map(func(e: String) -> Callable: return _for_event.bind(e, deep + 1)))
	for word in ["gone", "half"]:
		if c.has(word):
			return _first(_under(c[word]).map(func(one: String) -> Callable: return _kill.bind(one, 0 if word == "gone" else maxi(1, int(_run.group(one).men_at_start / 2.0) - 1) if _run.group(one).vehicles_at_start == 0 else 0)))
	for pair in [["dead", "die"], ["wounded", "wound"], ["captured", "capture"]]:
		if c.has(pair[0]) and c[pair[0]] is String:
			var group: String = _run._group_of(c[pair[0]]) if not _run.s.groups.has(c[pair[0]]) else c[pair[0]]
			if not _is_there(group) or _is_ours(group):
				return {}
			var way: Variant = _get_there(group)
			return way if way is Dictionary else _unless_done({pair[1]: c[pair[0]]})
	if c.has("notices"):
		return _first(_under(c.notices).filter(_is_there).map(func(who: String) -> Callable: return _notice.bind(who, c.get("what", c.get("who", "")))))
	if c.has("ruined"):
		# By the mission's own charge if it has one, and otherwise by the guns of whoever gets there.
		if _topples.has(c.ruined):
			return _first(_topples[c.ruined].map(func(e: String) -> Callable: return _for_event.bind(e, deep + 1)))
		var out := _bring([], c.ruined, side, true, false, deep)
		return out if not out.is_empty() else _unless_done({"ruin": c.ruined}) if _anybody_at(c.ruined) else {}
	for pair in [["shot_at", "shoot_at"], ["low_ammo", "run_low"]]:
		if c.has(pair[0]):
			for who in _under(c[pair[0]]):
				if _is_there(who):
					return _unless_done({pair[1]: who})
	return {}


# Nothing leads on any more: any trigger that can be set off, but none that loses something.
func _anything() -> Dictionary:
	return _first(_run.engine.report().never_ran.map(func(n: String) -> Callable: return _for_event.bind(n, 0)))


# --- What can happen -----------------------------------------------------------------------------

## `who` are the groups that may do it, or [] for anybody of that side. `alone`: enemies there have to go first.
func _bring(who: Array, place: Variant, whose: String, alone: bool, all: bool, deep := 0) -> Dictionary:
	if not place is String or not _run.s.get("places", {}).has(place) or _run.s.places[place].has("path"):
		return {}
	if whose != side and _keeps.has(place):
		return {}           # that would lose it
	if whose != side and _run.s.get("sides", {}).get(whose, {}).get("led_by") == "players":
		return {}           # where the other player goes is up to them
	var may: Array = (who if not who.is_empty() else _run.groups.keys().filter(func(n: String) -> bool: return _run.s.groups[n].side == whose)).filter(_is_there)
	var there: bool = may.any(func(n: String) -> bool: return _run.inside(n, place) > 0)
	if alone and there and whose == side:
		for n in _run.groups:
			if _run.s.groups[n].side != whose and _run.inside(n, place) > 0:
				var out := _kill(n, 0)
				if not out.is_empty():
					return out
	if not all and (there or may.any(_goes_to.bind(place))):
		return {}
	# Whom the story leads and will send on its way later, it doesn't move itself. It helps that trigger along instead.
	var later := {}
	for n in may if not _pushes else []:
		if _run.engine.about_group(n).get("owner") != "player":
			var events := _still_to_come(n)
			if not events.is_empty() or _run.is_under_way(n):
				later[n] = events
	may = may.filter(func(n: String) -> bool: return not later.has(n))
	# Whoever a player leads goes first, and whoever stands in no other place that counts.
	may.sort_custom(func(a: String, b: String) -> bool: return _use(a) > _use(b))
	for n in may:
		if _run.inside(n, place) == 0 and not _run.is_walking(n) and not _is_holding(n):
			var out := _unless_done({"walk": n, "to": place})
			if not out.is_empty():
				return out
	for n in later:
		var out := _first(later[n].map(func(e: String) -> Callable: return _for_event.bind(e, deep + 1)))
		if not out.is_empty():
			return out
	return {}


# The triggers that will still send this group somewhere, without those that lose something.
func _still_to_come(n: String) -> Array:
	var out := []
	for who in _orders:
		if n in _under(who):
			for e in _orders[who]:
				if not _hurts.has(e) and not e in out and _run.engine.why_not(e).get("runs", 0) == 0:
					out.append(e)
	return out


func _anybody_at(place: Variant) -> bool:
	return _run.groups.keys().any(func(n: String) -> bool: return _is_ours(n) and _run.inside(n, place) > 0)


func _goes_to(n: String, to: String) -> bool:
	return _run.is_walking(n) and _under_way.get(n) == to


func _use(n: String) -> int:
	return int(_run.engine.about_group(n).get("owner") == "player") * 4 - _done.keys().filter(func(key: String) -> bool: return key.contains("\"walk\":\"%s\"" % n)).size()


# Never one of ours, and nobody who has to live.
func _kill(n: String, leave: int, at_once := false) -> Dictionary:
	if not _is_there(n) or _is_ours(n) or _run.group(n).men <= leave and _run.group(n).vehicles == 0:
		return {}
	for g in _run.s.get("goals", {}).values():
		if g.get("do") == "keep_alive" and (g.get("group") == n or g.get("person") in _run.s.groups[n].get("people", [])) and g.get("side", side) == side:
			return {}
	var way: Variant = _get_there(n, at_once)
	if way is Dictionary:
		return way
	# Nobody is left of it after that. So if it is there once more, it was sent anew.
	return {"kill": n} if leave == 0 else _unless_done({"kill": n, "leave": leave})


# Somebody of ours has to get there first: the way, {} while it has to wait, or null once somebody is near.
func _get_there(n: String, at_once := false) -> Variant:
	var ours: Array = _run.groups.keys().filter(func(g: String) -> bool: return _is_ours(g) and _is_there(g))
	if ours.any(_goes_to.bind(n)) and not at_once:
		return {}
	var at: Variant = _run.where(n)
	if at is Array and at[0] < 1e5 and not ours.is_empty():
		var away := func(g: String) -> float: return _run._apart(_run._where(g), at)
		ours.sort_custom(func(a: String, b: String) -> bool: return away.call(a) < away.call(b))
		if away.call(ours[0]) > NEAR:
			if _run.is_under_way(n) and _comes_near(n, _run.ways().get(n, [])) or _drives_soon(n):
				return {}           # they come by themselves
			var waits := false
			for g in ours:
				if _has_to_stay(g) and not _pushes:
					waits = true
					continue
				var out := _unless_done({"walk": g, "to": n}) if not _run.is_walking(g) and _run.engine.about_group(g).get("owner") == "player" else {}
				if not out.is_empty():
					return out
			if waits or ours.any(_run.is_walking) or _run.is_under_way(n):
				return {}
	return null


func _notice(who: String, what: Variant) -> Dictionary:
	var seen: Array = _under(what) if what is String and what != "" else []
	if seen.is_empty():
		seen = _run.groups.keys().filter(func(n: String) -> bool: return _run.s.groups[n].side != _run.s.groups[who].side)
	for n in seen:
		if _is_there(n):
			return _unless_done({"notice": who, "what": n})
	return {}


func _unless_done(x: Dictionary) -> Dictionary:
	return x if _done.get(JSON.stringify(x), 0) < TRIES else {}


func _is_there(n: String) -> bool:
	return n != "" and (_run.group(n).men > 0 or _run.group(n).vehicles > 0)


func _is_ours(n: String) -> bool:
	return _run.s.groups.has(n) and _run.s.groups[n].side == side


func _side_named(who: Variant) -> String:
	if who is String and _run.s.sides.has(who):
		return who
	return side


# The groups that a name stands for: a group, a list, a side or the group of a person.
# Of a side those who can come: whoever the place goes along with is there already and doesn't count.
# The last of ours in a place that mustn't fall waits there for the enemy. It leaves only once nothing else helps.
func _has_to_stay(n: String) -> bool:
	for place in _keeps:
		if _run.inside(n, place) > 0 and not _run.groups.keys().any(func(g: String) -> bool: return g != n and _is_ours(g) and _is_there(g) and not _run.is_walking(g) and _run.inside(g, place) > 0):
			return true
	return false


# The last of ours in a place that a goal wants held for some time. That comes to an end by itself, so they wait for it.
func _is_holding(n: String) -> bool:
	var goals: Dictionary = _run.s.get("goals", {})
	for g in goals:
		if goals[g].get("do") == "hold" and goals[g].has("for") and goals[g].get("side", side) == side and _run.inside(n, goals[g].get("place", "")) > 0 and _run.engine.report().goals.get(g) == "open" \
				and not _run.groups.keys().any(func(other: String) -> bool: return other != n and _is_ours(other) and _is_there(other) and not _run.is_walking(other) and _run.inside(other, goals[g].place) > 0):
			return true
	return false


func _comes_for_a_place(n: String) -> bool:
	return _is_there(n) and _run.is_under_way(n) and _comes_near(n, _run.ways().get(n, [])) and _run.groups.keys().any(func(g: String) -> bool: return _is_ours(g) and _is_there(g) and _has_to_stay(g))


func _come_near(all: Array, who: Variant, place: Variant) -> Array:
	return all.filter(func(n: String) -> bool: return not _run.s.sides.has(who) or n != _run.engine._goes_with(place)) if place is String else all


func _under(who: Variant) -> Array:
	var s: Dictionary = _run.s
	if who is Array:
		return who.filter(func(n: Variant) -> bool: return n is String and s.groups.has(n))
	if not who is String or who == "":
		return []
	if s.groups.has(who):
		return [who]
	if s.get("lists", {}).get(who) is Array:
		return s.lists[who].filter(func(n: Variant) -> bool: return s.groups.has(n))
	if s.sides.has(who):
		return s.groups.keys().filter(func(n: String) -> bool: return s.groups[n].side == who)
	var with: String = _run._group_of(who) if s.get("people", {}).has(who) else ""
	return [with] if with != "" else []


func _first(ways: Array) -> Dictionary:
	for way in ways:
		var out: Dictionary = way.call()
		if not out.is_empty():
			return out
	return {}
