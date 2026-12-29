extends RefCounted
## Notices what the story waits for: who has seen or heard whom, who is under fire, how many are in a place.
## The engine says once what it wants to know (`ask`), and hears `changed` when an answer is another one.
## Only what somebody asked about is looked at, about four times a second, spread over the ticks.
## It reads what the soldiers of the game know, and changes nothing. What it needs for that is in NEEDS.

const LAP := 0.25         # seconds from one look at the same thing to the next
const BUDGET := 250       # microseconds for looking in one tick. The rest waits for the next tick
const KEEP := 9.0         # an enemy whom nobody sees or hears any more is known for this long
const GRACE := 1.5        # lost from sight for less than this is still "seen"
const FRESH := 0.4        # somebody of that side saw the enemy this short a time ago
const AGAIN := 0.5        # whoever was seen isn't looked for again before this
const FIRE := 3.0         # seconds that a hit on a vehicle counts as being shot at

enum { UNIT, SEEN, TIME, PLACE, GROUP, VEHICLE, LEVEL }     # what is kept about each enemy

const NEEDS := {
	"core/sim_clock.gd": ["ms"],
	"ai/squad.gd": ["known", "report_contact"],
	"ai/soldier_brain.gd": ["squad", "contacts", "_armour"],
	"ai/soldier_brain.gd:Contact": ["visible"],
	"units/soldier.gd": ["seen_t", "under_fire", "dead", "downed", "surrendered", "brain"],
	"vehicles/vehicle.gd": ["_target", "_mg_target", "_auto_hull", "hit_by_ms", "dead"],
}

var works := true                # false if this version of the game lacks something. Then nobody notices anything, and the rest still answers
var changed := Callable()        # gets the number of a question
var field
var groups := {}                 # the battle's: name -> {men, vehicles, side, owner}
var people := {}                 # the battle's: name -> man
var place := Callable()          # name -> [middle, radius], or [] while it is nowhere
var noises := Callable()         # what can be heard now: [{"sound", "at": Vector3, "far": metres}]
var _heard := []
var _heard_at := -1.0
var counts := Callable()         # the battle's answers for "group" and "person"
var ruined := Callable()          # whether the buildings in a place are down, or null
var is_low := Callable()          # whether these men are short of ammunition
var by_vehicles := Callable()    # whether a group is counted by its vehicles

var _asked := []                 # the questions in the order of the engine
var _told := []                  # what the engine knows as the answer to each. null: nothing yet, so 0 or false is no news
var _rows := []                  # {ask, last, numbers}: each different question once
var _lookers := {}               # group or person -> {men, vehicles, known, version, last}
var _steps := []                 # what is looked at, in turn
var _next := 0
var _lap := 0.0
var _clock := 0.0


func setup(field_: RefCounted) -> void:
	field = field_


## A new battle. Nobody has noticed anything yet.
func begin(groups_: Dictionary, people_: Dictionary) -> void:
	groups = groups_
	people = people_
	_asked = []
	_told = []
	_rows = []
	_lookers = {}
	_steps = []
	_next = 0
	_lap = 0.0
	_clock = 0.0


## What can't be noticed in this version of the game. Empty is good.
func missing() -> Array:
	return field.missing(NEEDS, {}, [])


## Where each last had an enemy in sight, for saving.
func seen() -> Dictionary:
	var out := {}
	for n in _lookers:
		if not _lookers[n].last.is_empty():
			out[n] = _lookers[n].last.duplicate()
	return out


## After loading, once the engine has asked. Everybody looks around at once, so that what they knew already is no news.
func come_back(seen_: Dictionary) -> void:
	for n in seen_:
		if _lookers.has(n) and seen_[n] is Array and seen_[n].size() == 2 and seen_[n][0] is Vector3 and seen_[n][1] is float:
			_lookers[n].last = seen_[n]
	for n in _lookers:
		_look(n)


# --- Questions ---------------------------------------------------------------------------------

## It can ask anew while the battle runs, when the host has changed the mission. What was noticed so far stays.
func ask(list: Array) -> void:
	_rows = []
	_steps = _lookers.keys().map(func(n): return _look.bind(n))
	_next = 0
	_asked = list
	_told = []
	_told.resize(list.size())
	var by_key := {}
	for i in list.size():
		var q: Dictionary = list[i] if list[i] is Dictionary else {}
		var key := JSON.stringify(q, "", true)
		if not by_key.has(key):
			by_key[key] = {"ask": q, "last": null, "numbers": []}
			_rows.append(by_key[key])
			_steps.append(_judge.bind(by_key[key]))
			if q.get("what") == "notices":
				for n in _all_of(str(q.get("who", ""))):
					look_for(n)
		by_key[key].numbers.append(i)


## The engine keeps this answer until it hears `changed`, so what it got is compared from now on.
func answer(i: int):
	if i < 0 or i >= _asked.size() or not _asked[i] is Dictionary:
		return null
	var a = _answer(_asked[i])
	_told[i] = _short(_asked[i], a)
	return a


# Where the noticed are changes all the time. That alone is no news.
static func _short(q: Dictionary, a):
	return a.count if a is Dictionary and q.get("what") == "notices" else a


## From now on, what this group or person notices is kept.
func look_for(n: String) -> void:
	if works and not _lookers.has(n) and (groups.has(n) or people.has(n)):
		_lookers[n] = {"known": {}, "last": []}
		# Before the questions, so that they are answered with what was seen in the same round.
		_steps.push_front(_look.bind(n))


## Whether this group has an enemy in sight. `look_for` has to be called before.
func sees(n: String) -> bool:
	return _lookers.has(n) and _lookers[n].known.values().any(func(e): return e[LEVEL] == 2)


## Where this group last had an enemy in sight, or [] if it never had.
func last_seen(n: String) -> Array:
	return _lookers[n].last if _lookers.has(n) else []


## What this group knows about these enemies: [[unit, place]].
func known_to(n: String, about: String) -> Array:
	if not _lookers.has(n):
		_lookers[n] = {"known": {}, "last": []}
		_look(n)
		var out := _entries(n, about)
		_lookers.erase(n)
		return out
	return _entries(n, about)


## Whom this side knows about now: {group: {"men", "vehicles", "at": [x, z], "seen"}}, or {} if nobody. "" is for those of no
## group. `look_for` has to be called before for its groups.
func known_by(side: String) -> Dictionary:
	var units := {}
	for n in _lookers:
		if groups.has(n) and groups[n].side == side:
			var known: Dictionary = _lookers[n].known
			for id in known:
				if is_instance_valid(known[id][UNIT]) and (not units.has(id) or units[id][TIME] < known[id][TIME]):
					units[id] = known[id]
	var out := {}
	for e in units.values():
		if groups.has(e[GROUP]) and groups[e[GROUP]].side == side:
			continue
		var one: Dictionary = out.get_or_add(e[GROUP], {"men": 0, "vehicles": 0, "sum": Vector3.ZERO, "seen": false})
		one["vehicles" if e[VEHICLE] else "men"] += 1
		one.sum += e[PLACE]
		one.seen = one.seen or e[LEVEL] == 2
	for one in out.values():
		var middle: Vector3 = one.sum / (one.men + one.vehicles)
		one.erase("sum")
		one["at"] = [snappedf(middle.x, 0.1), snappedf(middle.z, 0.1)]
	return out


## Whether this group is being shot at.
func is_shot_at(n: String) -> bool:
	return works and _shot_at(n)


func _entries(n: String, about: String) -> Array:
	var target := _who(about)
	return _lookers[n].known.values().filter(func(e): return is_instance_valid(e[UNIT]) and _is_about(e, target)).map(func(e): return [e[UNIT], e[PLACE]])


# --- Looking -----------------------------------------------------------------------------------

func tick(seconds: float) -> void:
	_clock += seconds
	if _next >= _steps.size():
		if _clock < _lap:
			return
		_next = 0
		_lap = _clock + LAP
	var until := Time.get_ticks_usec() + BUDGET
	for i in maxi(ceili(_steps.size() * seconds / LAP), 3):
		if _next >= _steps.size():
			return
		_next += 1
		_steps[_next - 1].call()
		if Time.get_ticks_usec() > until:
			return


# The game's own clock for what soldiers know. It isn't battle time.
func _now() -> float:
	return field.script("core/sim_clock.gd").ms() * 0.001


# Groups with this name, or of this side. A person is their own.
func _all_of(n: String) -> Array:
	if groups.has(n) or people.has(n):
		return [n]
	return groups.keys().filter(func(g): return groups[g].side == n)


func _men_of(n: String) -> Array:
	if groups.has(n):
		return groups[n].men
	return [people[n]] if people.has(n) else []


func _group_of(n: String) -> String:
	if groups.has(n) or not people.has(n) or not is_instance_valid(people[n]):
		return n
	return str(people[n].get_meta(&"scenario_group", n))


# Every squad keeps one list of what its men told each other, so that is read instead of each man's own.
# Whether somebody of this very group has an enemy in sight is only asked for those whom somebody saw
# just now, because the game's AI can put men of several groups into one squad.
func _look(n: String) -> void:
	var now := _now()
	var known: Dictionary = _lookers[n].known
	# The squad of a frozen group doesn't forget what it knew before, and nobody of them looks around.
	if groups.get(_group_of(n), {}).get("owner", "") == "frozen":
		known.clear()
		return
	var eyes := []
	var squads := {}
	var crewed := false
	for m in _men_of(n):
		if not is_instance_valid(m) or m.dead or m.downed or m.surrendered:
			continue
		var b = m.brain
		eyes.append(b)
		if is_instance_valid(b.squad):
			squads[b.squad] = true
		if is_instance_valid(b._armour) and not b._armour.dead:
			_note(known, b._armour, now, true)
	for sq in squads:
		var told: Dictionary = sq.known
		for id in told:
			var k: Dictionary = told[id]
			var foe = k.enemy
			if not is_instance_valid(foe) or foe.dead or foe.downed or foe.surrendered or now - k.time > KEEP:
				continue
			var e = known.get(id)
			if e == null:
				e = [foe, -INF, k.time, k.pos, str(foe.get_meta(&"scenario_group", "")), false, 0]
				known[id] = e
			elif k.time > e[TIME]:
				e[TIME] = k.time
				e[PLACE] = k.pos
			if now - foe.seen_t > FRESH or now - e[SEEN] < AGAIN:
				continue
			for b in eyes:
				var c = b.contacts.get(id)
				if c != null and c.visible:
					e[SEEN] = now
					break
	if groups.has(n):
		for v in groups[n].vehicles:
			if not is_instance_valid(v) or v.dead:
				continue
			crewed = true
			for foe in [v._target, v._mg_target]:
				if is_instance_valid(foe) and not foe.dead and not foe.downed:
					_note(known, foe, now, false)
			if is_instance_valid(v._auto_hull) and not v._auto_hull.dead:
				_note(known, v._auto_hull, now, true)
	# The dead notice nothing, and nobody is noticed for ever.
	if eyes.is_empty() and not crewed:
		known.clear()
	for id in known.keys():
		var e: Array = known[id]
		var foe = e[UNIT]
		if not is_instance_valid(foe) or foe.dead or now - e[TIME] > KEEP or not e[VEHICLE] and (foe.downed or foe.surrendered):
			known.erase(id)
			continue
		e[LEVEL] = 2 if now - e[SEEN] < GRACE else 1
		if e[LEVEL] == 2 and (_lookers[n].last.is_empty() or e[TIME] >= _lookers[n].last[1]):
			_lookers[n].last = [e[PLACE], e[TIME]]


# Somebody has this unit in sight now.
func _note(known: Dictionary, unit, now: float, vehicle: bool) -> void:
	var id: int = unit.get_instance_id()
	if known.has(id):
		var e: Array = known[id]
		e[SEEN] = now
		e[TIME] = now
		e[PLACE] = unit.global_position
	else:
		known[id] = [unit, now, now, unit.global_position, str(unit.get_meta(&"scenario_group", "")), vehicle, 2]


# --- Answers -----------------------------------------------------------------------------------

func _judge(row: Dictionary) -> void:
	var short = _short(row.ask, _answer(row.ask))
	var news := _differs(short, row.last)
	row.last = short
	for i in row.numbers:
		if news or _differs(short, _told[i]):
			_told[i] = short
			changed.call(i)


static func _differs(now, before) -> bool:
	if before == null and not now is Dictionary and not now:
		return false
	return typeof(now) != typeof(before) or now != before


func _answer(q: Dictionary):
	var who := str(q.get("who", ""))
	if not works and q.get("what") in ["notices", "shot_at", "captured"]:
		return null
	match q.get("what"):
		"notices":
			return _noticed(q, who)
		"shot_at":
			return _all_of(who).any(_shot_at)
		"inside":
			return inside(who, str(q.get("place", "")))
		"hears":
			return _hears(who, str(q.get("sound", "")))
		"low_ammo":
			return is_low.is_valid() and _all_of(who).any(func(n): return is_low.call(_men_of(n)))
		"captured":
			return _captured(who)
		"ruined":
			return ruined.call(str(q.get("place", ""))) if ruined.is_valid() else null
		"group", "person":
			return counts.call(q.what, who)
	return null


# Whom a name means: [the group, the side, the man]. One of them is set, or none for any enemy.
func _who(n: String) -> Array:
	if groups.has(n):
		return [n, "", null]
	if people.has(n):
		return ["", "", people[n]]
	return ["", n, null]


func _is_about(e: Array, target: Array) -> bool:
	if target[0] != "":
		return e[GROUP] == target[0]
	if target[2] != null:
		return is_same(e[UNIT], target[2])
	return target[1] == "" or groups.has(e[GROUP]) and groups[e[GROUP]].side == target[1]


# `by` is who noticed the enemy that was noticed last, `seen` the group of that enemy, `at` the place.
func _noticed(q: Dictionary, who: String) -> Dictionary:
	var least := 1 if q.get("how", "seen") == "heard" else 2
	var kind := str(q.get("kind", "any"))
	var target := _who(str(q.get("of", "")))
	var ids := {}
	var best = null
	var by := ""
	for n in _all_of(who):
		if not _lookers.has(n):
			continue
		var known: Dictionary = _lookers[n].known
		for id in known:
			var e: Array = known[id]
			if e[LEVEL] < least or kind != "any" and e[VEHICLE] != (kind == "vehicles") or not _is_about(e, target):
				continue
			ids[id] = true
			if best == null or e[LEVEL] > best[LEVEL] or e[LEVEL] == best[LEVEL] and e[TIME] > best[TIME]:
				best = e
				by = n
	if best == null:
		return {"count": 0}
	return {"count": ids.size(), "by": _group_of(by), "seen": best[GROUP], "at": [best[PLACE].x, best[PLACE].z]}


# Somebody of them who can still fight is near enough to this sound, "" for any. What they do then is up to the story.
func _hears(who: String, sound: String) -> bool:
	if _heard_at != _clock:
		_heard_at = _clock
		_heard = noises.call() if noises.is_valid() else []
	var wanted := _heard.filter(func(x: Dictionary) -> bool: return sound in ["", x.sound])
	if wanted.is_empty():
		return false
	for n in _all_of(who):
		for u in _ears_of(n):
			var at := Vector2(u.global_position.x, u.global_position.z)
			for x in wanted:
				if at.distance_squared_to(Vector2(x.at.x, x.at.z)) <= x.far * x.far:
					return true
	return false


# The men, and vehicles with a crew of their own: others that sit in one are among the men anyway.
func _ears_of(n: String) -> Array:
	var crewed: Array = field.able(groups[n].vehicles).filter(func(v): return field.crew_of(v) > 0) if groups.has(n) else []
	return field.able(_men_of(n)) + crewed


func _shot_at(n: String) -> bool:
	for m in _men_of(n):
		if is_instance_valid(m) and not m.dead and not m.downed and m.under_fire():
			return true
	if groups.has(n):
		for v in groups[n].vehicles:
			if is_instance_valid(v) and not v.dead and v.hit_by_ms > 0 and _now() - v.hit_by_ms * 0.001 < FIRE:
				return true
	return false


# Somebody has given up, and nobody of them can still fight.
func _captured(n: String) -> bool:
	var given_up := false
	for g in _all_of(n):
		if groups.has(g) and not field.able(groups[g].vehicles).is_empty():
			return false
		for m in _men_of(g):
			if is_instance_valid(m) and not m.dead:
				if field.gave_up(m):
					given_up = true
				elif not m.downed:
					return false
	return given_up


## How many men of a group or side, or whether this person is in a place. Crews count, too.
func inside(who: String, place_name: String) -> int:
	var spot: Array = place.call(place_name)
	if spot.is_empty():
		return 0
	var sum := 0
	for n in _all_of(who):
		sum += near(n, spot[0], spot[1], n == who and groups.has(n) and by_vehicles.call(n))
	return sum


## How many of this group are this close, or whether this person is.
func near(n: String, middle: Vector3, radius: float, only_vehicles := false) -> int:
	var at := Vector2(middle.x, middle.z)
	var most := radius * radius
	var sum := 0
	if not only_vehicles:
		for m in field.able(_men_of(n)):
			if Vector2(m.global_position.x, m.global_position.z).distance_squared_to(at) <= most:
				sum += 1
	if groups.has(n):
		for v in field.able(groups[n].vehicles):
			if Vector2(v.global_position.x, v.global_position.z).distance_squared_to(at) <= most:
				sum += 1 if only_vehicles else field.crew_of(v)
	return sum
