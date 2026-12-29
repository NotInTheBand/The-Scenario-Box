extends RefCounted
## The dry run's part of Gods Eye View with limits (docs/format.md, "Limits"): somebody above brings in, sends or helps, and pays for
## it. What an action comes to and what is missing for it says gods_eye/limits.gd, for battle and dry run alike. Here is only what
## the stand-in battle knows itself: how often something was used, what has to wait, who stands where.
## Every function gets the dry run it is about, and nothing here keeps it: the two would never be let go of.

const NEAR := 30.0           # metres around a place that says nothing else, as in the dry run

var limits: GDScript           # gods_eye/limits.gd
## What came out otherwise than the plan says.
var wrong := []
var _uses := {}                 # role -> {entry: how often}, "" is for the limits of the scenario
var _ready_at := {}             # role -> {entry: time}
var _ours := {}                 # group -> the role that brought it in or has led it
var _each_minute := {}
var _part := {}                 # what has come back of the next one
var _made := 0


func begin(run, limits_: GDScript) -> void:
	limits = limits_
	_each_minute = limits.each_minute(run.s)


## What comes back with the time. Nothing is saved up while it is full.
func tick(run, seconds: float) -> void:
	for resource in _each_minute:
		_part[resource] = _part.get(resource, 0.0) + _each_minute[resource] * seconds / 60.0
		if _has(run, resource) >= _most(run, resource):
			_part[resource] = 0.0
		elif _part[resource] >= 1.0:
			var whole := floori(_part[resource])
			if run.engine.live_do([{"add": resource, "by": whole}]) == "":
				_part[resource] -= whole


## Whether anything was done from above until now.
func was_used() -> bool:
	return not _uses.is_empty()


## What a role has at the moment: {"resources": {name: {has, most}}, "can": {entry: {"left": -1 for as often as they like, "lacks"}}}.
## `lacks` is what is missing for the cheapest use, as limits.gd says it, and with "in" the seconds until it's there, or -1 for never
## by itself.
func state(run, role: String) -> Dictionary:
	var l: Dictionary = limits.of(run.s, role)
	var out := {"resources": {}, "can": {}}
	for resource in l.get("resources", {}):
		out.resources[resource] = {"has": _has(run, resource), "most": _most(run, resource)}
	for entry in l.get("can", {}):
		var e: Dictionary = l.can[entry]
		var lacks := {}
		for one in _cheapest(run, l, entry):
			var now := _lacks(run, role, l, {"why": "", "times": {entry: 1}, "price": one})
			if now.is_empty() or lacks.is_empty():       # what the cheapest one needs
				lacks = now
			if now.is_empty():
				break
		if lacks.get("why") == "waits":
			lacks["in"] = lacks.seconds
		elif lacks.get("why") == "costs":
			var by: float = _each_minute.get(lacks.resource, 0.0)
			lacks["in"] = (lacks.needs - lacks.has - _part.get(lacks.resource, 0.0)) / by * 60.0 if by > 0.0 and lacks.needs <= _most(run, lacks.resource) else -1.0
		out.can[entry] = {"left": maxi(0, int(e.most) - int(_uses.get(role, {}).get(entry, 0))) if e.has("most") else -1, "lacks": lacks}
	return out


# The prices that one use can have, the lowest first.
func _cheapest(run, l: Dictionary, entry: String) -> Array:
	var e: Dictionary = l.can[entry]
	if e["do"] != "bring":
		return [limits.price(l, entry, 1, 0)]
	var all := []
	for unit in e.units:
		var n := count([unit], run)
		all.append(limits.price(l, entry, n.men, n.vehicles))
	all.sort_custom(func(a, b): return a.values().reduce(func(x, y): return x + y, 0) < b.values().reduce(func(x, y): return x + y, 0))
	return all


## What is missing for this line of a plan at the moment, or {}. Changes nothing.
func lacks(run, x: Dictionary) -> Dictionary:
	return _look(run, x).lacks


## Does it, or says why not.
func do(run, x: Dictionary) -> void:
	var role: String = run.role_above(run.s, x)
	var who := role if role != "" else "from above"
	var looked := _look(run, x)
	var why: Dictionary = looked.lacks
	if why.is_empty():
		var said := _done(run, x, looked)
		if said != "":
			why = {"why": "not_done", "text": said}
	if not why.is_empty():
		run._tell("(%s: \"%s\" is refused: %s)" % [who, x.above, in_words(why)], {"above": why, "expected": x.get("refused", false)})
		if not x.get("refused", false):
			wrong.append("At %s \"%s\" from above should have worked, but: %s." % [x.at, x.above, in_words(why)])
		return
	var left := {}
	for resource in looked.bill.price:
		left[resource] = _has(run, resource)
	run._tell("(%s: \"%s\"%s%s)" % [who, x.above, " for %s" % _listed(looked.bill.price) if not left.is_empty() else "", ", left: %s" % _listed(left) if not left.is_empty() else ""],
		{"above": {"why": ""}, "price": looked.bill.price, "left": left, "role": role, "made": looked.get("made", "")})
	if x.get("refused", false):
		wrong.append("At %s \"%s\" from above should have been refused, and it worked." % [x.at, x.above])


## For whoever reads the text of a dry run. The editor has words of its own.
static func in_words(lacks_: Dictionary) -> String:
	match lacks_.why:
		"costs":
			return "it costs %s %s, and there are %s" % [_number(lacks_.needs), lacks_.resource, _number(lacks_.has)]
		"waits":
			return "%d seconds are left to wait" % ceili(lacks_.seconds)
		"used_up":
			return "it was used as often as it may be"
		"not_there":
			return "not there, only in %s" % ", ".join(lacks_.places)
		"enemy":
			return "an enemy is closer than %s m" % _number(lacks_.needs)
		"nowhere":
			return "that place isn't anywhere yet"
		"nobody":
			return "\"%s\" isn't on the field" % lacks_.group
		"not_yours":
			return "\"%s\" is led by somebody else" % lacks_.group
		"not_done":
			return lacks_.text
	return {"units": "such units aren't in it", "side": "it isn't for this side", "one_by_one": "only one at a time, because of the wait"}.get(lacks_.why, "the limits don't have it")


# --- Before ------------------------------------------------------------------------------------

func _look(run, x: Dictionary) -> Dictionary:
	var role: String = run.role_above(run.s, x)
	var l: Dictionary = limits.of(run.s, role)
	var e: Dictionary = l.can[x.above]
	var own := _own_side(run, role)
	var out := {"role": role, "limits": l, "entry": e, "own": own, "bill": {}, "lacks": {}}
	if x.has("group"):
		if not run.groups.has(x.group) or run.groups[x.group].men + run.groups[x.group].vehicles == 0:
			out.lacks = {"why": "nobody", "group": x.group}
			return out
		if e["do"] == "order" and not _may_order(run, x.group, role, own):
			out.lacks = {"why": "not_yours", "group": x.group}
			return out
	var at = null
	if x.has("place"):
		at = run._middle(x.place) if x.place is String else x.place
		if at == null:
			out.lacks = {"why": "nowhere"}
			return out
		at = [at[0], at[1]]
		out["at"] = at
	var action := _action(run, x, l, own, at)
	out["action"] = action
	out.bill = limits.bill(l, action, own, count.bind(run), _about.bind(run))
	out.lacks = _lacks(run, role, l, out.bill)
	if not out.lacks.is_empty():
		return out
	var led := []
	for line in out.bill.lines:
		if line.at == null or e["do"] == "order":
			continue
		var inside: Array = run.s.get("places", {}).keys().filter(_is_in.bind(run, line.at))
		if not limits.may_be_here(l, line.entry, inside):
			out.lacks = {"why": "not_there", "places": l.can[line.entry].places}
			return out
		var least := float(l.can[line.entry].get("enemy_at_least", 0))
		var side: String = action.get("side", own if own != "" else run.s.groups[x.group].side if x.has("group") else "")
		if least > 0.0 and _enemy_within(run, side, line.at, least):
			out.lacks = {"why": "enemy", "needs": least}
			return out
		if e["do"] == "bring":
			led.append(limits.led_by(l, line.entry, inside))
	out["led_by"] = led[0] if not led.is_empty() else "me"
	return out


# The same action as a click in the battle would give.
func _action(run, x: Dictionary, l: Dictionary, own: String, at) -> Dictionary:
	var e: Dictionary = l.can[x.above]
	match e["do"]:
		"bring":
			var sides: Array = limits.sides_of(e, own)
			return {"a": "place", "units": x.units, "side": x.get("side", own if own in sides or sides.is_empty() else sides[0]), "at": at}
		"order":
			return {"a": "order", "who": [x.group], "at": at}
		"move":
			return {"a": "put", "who": [x.group], "at": at}
		"heal", "refill", "remove":
			return {"a": e["do"], "who": [x.group]}
		"say":
			return {"a": "say"}
	return {"a": "do", "steps": [limits.step_for(l, x.above, at, own)]}


func _lacks(run, role: String, l: Dictionary, bill: Dictionary) -> Dictionary:
	var has := {}
	for resource in bill.price:
		has[resource] = _has(run, resource)
	return limits.lacks(l, bill, has, _uses.get(role, {}), _ready_at.get(role, {}), run.t)


## How many men and vehicles these are, as it is told to limits.gd.
func count(units: Array, run) -> Dictionary:
	var out := {"men": 0, "vehicles": 0}
	for u in units:
		var unit: Dictionary = run.units.get(str(u).get_slice(":", 0), {})
		var number := int(str(u).get_slice(":", 1)) if ":" in str(u) else 0
		if unit.is_empty():
			return {"why": "There is no unit called \"%s\"." % str(u)}
		if unit.get("vehicle", false):
			out.vehicles += maxi(1, number)
		else:
			out.men += number if number > 0 else int(unit.get("men", 1))
	return out


func _about(who: Array, run) -> Dictionary:
	var out := {"men": 0, "vehicles": 0, "sides": [], "lost": {"men": 0, "vehicles": 0}}
	for n in who:
		for kind in ["men", "vehicles"]:
			out[kind] += run.groups[n][kind]
			out.lost[kind] += maxi(run.groups[n][kind + "_at_start"] - run.groups[n][kind], 0)
		out.sides.append(run.s.groups[n].side)
	return out


# For somebody without a role it is the side that players lead.
func _own_side(run, role: String) -> String:
	if role != "":
		return str(run.s.seats[role].get("side", ""))
	for n in run.s.sides:
		if run.s.sides[n].get("led_by") == "players":
			return n
	return ""


# As in the battle: whom this role brought in or has led, and the player's own men.
func _may_order(run, n: String, role: String, own: String) -> bool:
	if _ours.get(n) == role:
		return true
	var about: Dictionary = run.engine.about_group(n)
	return own != "" and run.s.groups[n].side == own and about.get("owner") == "player" and about.get("seat", "") in ["", role]


func _is_in(place: String, run, at: Array) -> bool:
	var middle = run._middle(place)
	return middle != null and not run.s.places[place].has("path") and run._apart(middle, at) <= float(run.s.places[place].get("radius", NEAR))


func _enemy_within(run, side: String, at: Array, metres: float) -> bool:
	return side != "" and run.groups.keys().any(func(n): return run.s.groups[n].side != side and run.groups[n].men + run.groups[n].vehicles > 0 and run._apart(run._where(n), at) < metres)


func _has(run, resource: String) -> float:
	var v = run.engine.value(resource)
	return float(v) if v is int or v is float else 0.0


func _most(run, resource: String) -> float:
	return float(run.s.get("values", {}).get(resource, {}).get("most", INF))


# --- After -------------------------------------------------------------------------------------

# Does it and has it paid. "" or why it didn't work.
func _done(run, x: Dictionary, looked: Dictionary) -> String:
	var steps := []
	match looked.entry["do"]:
		"bring":
			var said := _bring(run, x, looked)
			if said != "":
				return said
		"order":
			_ours[x.group] = looked.role
			if run.engine.about_group(x.group).get("owner") == "player":
				run.lead(x.group, x.place)
			else:
				steps = [{"order": x.group, "do": "move", "place": x.place}]
		"move":
			steps = [{"put": x.group, "at": x.place}]
		"heal":
			steps = [{"revive": x.group}, {"resupply": x.group}]
		"refill":
			run.fill_up(x.group)
		"remove":
			steps = [{"remove": x.group}]
		"say":
			pass
		_:
			steps = looked.action.steps
	var paid: Array = looked.bill.price.keys().map(func(r): return {"add": r, "by": -looked.bill.price[r]})
	if not (paid + steps).is_empty():
		var why: String = run.engine.live_do(paid + steps)
		if why != "":
			return why
	var uses: Dictionary = _uses.get_or_add(looked.role, {})
	for entry in looked.bill.times:
		uses[entry] = uses.get(entry, 0) + looked.bill.times[entry]
		var rest: float = run._seconds(looked.limits.can[entry].get("rest", "0:00"))
		if rest > 0.0:
			_ready_at.get_or_add(looked.role, {})[entry] = run.t + rest
	return ""


func _bring(run, x: Dictionary, looked: Dictionary) -> String:
	var side: String = looked.action.side
	var seats: Dictionary = run.s.get("seats", {})
	var seat: String = looked.role if looked.led_by == "me" else looked.led_by
	var entry := {"side": side, "units": _spelled(run, x.units), "at": looked.at, "waits": true, "owner": "story"}      # of somebody who leads no soldiers, only from above
	if looked.led_by == "ai":
		entry.owner = "ai"
	elif seats.get(seat, {}).get("side", "") == side or seat == "" and looked.own == side:
		entry.owner = "player"
		if seat != "":
			entry["seat"] = seat
	var n: String = x.get("as", "")
	while n == "" or run.s.get("groups", {}).has(n):
		_made += 1
		n = "eye_group_%d" % _made
	var why: String = run.engine.live_change({"groups": {n: entry}})
	if why != "":
		return why
	run.s = run.engine.s            # a scenario of its own from the first change on
	if looked.led_by == "me":
		_ours[n] = looked.role
	looked["made"] = n
	return run.engine.live_do([{"send": n}])


# As a scenario has to spell it: vehicles one by one.
static func _spelled(run, units: Array) -> Array:
	var out := []
	for u in units:
		var word := str(u).get_slice(":", 0)
		if run.units.get(word, {}).get("vehicle", false):
			for i in maxi(1, int(str(u).get_slice(":", 1)) if ":" in str(u) else 0):
				out.append(word)
		else:
			out.append(str(u))
	return out


static func _listed(numbers: Dictionary) -> String:
	return ", ".join(numbers.keys().map(func(n): return "%s %s" % [_number(numbers[n]), n]))


static func _number(x) -> String:
	return String.num(x, 1).trim_suffix(".0")
