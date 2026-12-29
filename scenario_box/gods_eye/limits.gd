extends RefCounted
## Limits of Gods Eye View, when `gods_eye` of a scenario or role is an object (docs/format.md, "Limits"): which entry of `can` an
## action falls under, what it costs, and what is missing for it. Battle, screen and dry run ask here, so that they never disagree.
## It knows neither window nor game, changes nothing and counts nothing. The scenario is one that the checker let through, the
## action one that `wrong` in actions.gd let through. Whatever isn't surely allowed is refused.
##
## Every "why" is a word, because screen and battle say it differently:
##   "not_here"    nothing in `can` allows this
##   "units"       such units aren't in `can`, or more men in a squad than it has
##   "side"        not for this side
##   "extras"      the action brings along what only a mode without limits may choose
##   "used_up"     as often as it may be       "waits"  `seconds` are left      "one_by_one"  something with a wait, several at once
##   "costs"       `needs` of `resource`, and only `has` are there

## Each word for `do`: the actions behind it, and the part of Gods Eye View that it needs.
const DO := {
	"bring": {"actions": ["place", "arrive"], "part": "units"},
	"order": {"actions": ["order", "clear_queue", "unqueue"], "part": "control"},
	"move": {"actions": ["put", "turn"], "part": "units"},
	"heal": {"actions": ["heal"], "part": "units"},
	"refill": {"actions": ["refill"], "part": "units"},
	"remove": {"actions": ["remove"], "part": "units"},
	"smoke": {"step": ["for"], "part": "effects"},
	"explode": {"step": ["size"], "part": "effects"},
	"fire": {"step": ["size", "for"], "part": "effects"},
	"lay_mines": {"step": ["count", "side"], "part": "effects"},
	"say": {"actions": ["say"], "part": "messages"},
}
## What an action may carry with limits. `owner` is there for the screen's sake and doesn't count: `led_by` decides.
const MAY_CARRY := {
	"place": ["units", "side", "at", "facing", "owner"], "arrive": ["units", "side", "at", "owner"],
	"put": ["who", "at", "facing"], "unqueue": ["who", "behind"],
}


## The limits for whoever plays in this seat, or {} for none. A role's own `gods_eye` goes before the scenario's.
static func of(scenario: Dictionary, seat: String) -> Dictionary:
	var said = scenario.get("gods_eye")
	if has_own(scenario, seat):
		said = scenario.seats[seat].gods_eye
	return said if said is Dictionary else {}


## Under which name uses and waits are counted: the role, or "" for everybody who has the mode from the scenario, all together.
static func pool(scenario: Dictionary, seat: String) -> String:
	return seat if has_own(scenario, seat) else ""


static func has_own(scenario: Dictionary, seat: String) -> bool:
	return scenario.get("seats", {}).get(seat, {}).has("gods_eye")


## The parts of Gods Eye View that these limits need, for rights.gd.
static func parts(limits: Dictionary) -> Array:
	var out := []
	var can = limits.get("can")            # this one may be asked before the checker has seen it
	for name in can if can is Dictionary else {}:
		var part: String = DO.get(str(can[name].get("do")), {}).get("part", "") if can[name] is Dictionary else ""
		if part != "" and not part in out:
			out.append(part)
	return out


## What comes back in each minute of battle, for the whole scenario: {resource: number}. A resource is one number of the mission, so it
## comes back once, however many roles name it. If they say different amounts, the largest counts.
static func each_minute(scenario: Dictionary) -> Dictionary:
	var out := {}
	for whose in [scenario] + scenario.get("seats", {}).values():
		var said = whose.get("gods_eye")
		for resource in said.get("resources", {}) if said is Dictionary else {}:
			var by := float(said.resources[resource].get("each_minute", 0))
			if by > 0.0:
				out[resource] = maxf(by, out.get(resource, 0.0))
	return out


## What an action comes to. {"why": "" or a word, "lines": one for each thing done, "price": {resource: number}, "times": {entry: number}}
## A line: {"entry", "times", "price", "at": [x, z] or null}. For `many` all of it together: all of it is done, or nothing.
## `own_side`: of the role, "" without one.
## `count`: (units) -> {"men", "vehicles"} or {"why"}, as in gods_eye/units.gd.
## `about`: (who) -> {"men", "vehicles", "sides", "lost"}: how many the named ones are, and on which sides. `lost`: {"men", "vehicles"} that
## are missing, which is what `refill` brings.
static func bill(limits: Dictionary, action: Dictionary, own_side: String, count: Callable, about: Callable) -> Dictionary:
	var out := {"why": "", "lines": [], "price": {}, "times": {}}
	for one in action.actions if action.get("a") == "many" else [action]:
		var lines = _lines(limits, one, own_side, count, about)
		if lines is String:
			return {"why": lines, "lines": [], "price": {}, "times": {}}
		for line in lines:
			out.lines.append(line)
			out.times[line.entry] = out.times.get(line.entry, 0) + line.times
			for resource in line.price:
				out.price[resource] = out.price.get(resource, 0) + line.price[resource]
	return out


## What is missing for a bill, or {}: {"why", "entry" or "resource", "seconds", "needs", "has"}.
## `has`: {resource: number} now. `uses`: {entry: times so far}, `ready_at`: {entry: battle time}, both of this pool.
static func lacks(limits: Dictionary, asked: Dictionary, has: Dictionary, uses: Dictionary, ready_at: Dictionary, now: float) -> Dictionary:
	if asked.why != "":
		return {"why": asked.why}
	for entry in asked.times:
		var e: Dictionary = _can(limits)[entry]
		if e.has("most") and uses.get(entry, 0) + asked.times[entry] > int(e.most):
			return {"why": "used_up", "entry": entry, "needs": asked.times[entry], "has": maxi(0, int(e.most) - uses.get(entry, 0))}
		if e.has("rest"):
			var left: float = ready_at.get(entry, 0.0) - now
			if left > 0.0:
				return {"why": "waits", "entry": entry, "seconds": left}
			if asked.times[entry] > 1:
				return {"why": "one_by_one", "entry": entry}
	for resource in asked.price:
		if asked.price[resource] > has.get(resource, 0):
			return {"why": "costs", "resource": resource, "needs": asked.price[resource], "has": has.get(resource, 0)}
	return {}


## What one of these costs, to show before the click. `men` and `vehicles`: how many it
## brings or helps.
static func price(limits: Dictionary, entry: String, men := 0, vehicles := 0, times := 1) -> Dictionary:
	var e: Dictionary = _can(limits).get(entry, {})
	# A price for each man counts a vehicle as one, too, and the other way round, or it would be free.
	var by: int = men + vehicles if e.get("for_each") in ["man", "vehicle"] else times
	var out := {}
	for resource in e.get("costs", {}):
		if int(e.costs[resource]) * by > 0:
			out[resource] = int(e.costs[resource]) * by
	return out


## Under which entry this unit can be brought in for this side, or "".
static func entry_for_unit(limits: Dictionary, unit: String, side: String, own_side: String) -> String:
	for name in _can(limits):
		var e: Dictionary = _can(limits)[name]
		if e.get("do") == "bring" and unit.get_slice(":", 0) in e.get("units", []) and (side in sides_of(e, own_side) or sides_of(e, own_side).is_empty()):
			return name
	return ""


## The sides whose units an entry is about. Empty: any.
static func sides_of(e: Dictionary, own_side: String) -> Array:
	var said = e.get("side", own_side)
	return said if said is Array else [] if said == "" else [said]


## Whether an entry may be used here. `inside`: the names of the places that this spot lies in. How far enemies are, the battle knows.
static func may_be_here(limits: Dictionary, entry: String, inside: Array) -> bool:
	var e: Dictionary = _can(limits).get(entry, {})
	return not e.has("places") or e.places.any(func(place): return place in inside)


## To whom something belongs that is brought in here: "me", "ai" or a role. If places overlap, the first one in `places` counts.
static func led_by(limits: Dictionary, entry: String, inside: Array) -> String:
	var e: Dictionary = _can(limits).get(entry, {})
	var said = e.get("led_by", "me")
	if said is Dictionary:
		for place in e.get("places", []):
			if place in inside:
				return str(said.get(place, "me"))
		return "me"
	return str(said)


## The one step of an effect, as the maker wants it. `bill` lets no other through.
static func step_for(limits: Dictionary, entry: String, at: Array, own_side := "") -> Dictionary:
	var e: Dictionary = _can(limits).get(entry, {})
	var word := str(e.get("do"))
	var out := {word: at}
	for field in DO.get(word, {}).get("step", []):
		if e.has(field):
			out[field] = e[field]
	if word == "lay_mines" and not out.has("side"):
		out["side"] = own_side
	return out


static func _can(limits: Dictionary) -> Dictionary:
	return limits.get("can", {})


# One action that isn't `many`: an Array of lines, or a String that says why not.
static func _lines(limits: Dictionary, action: Dictionary, own_side: String, count: Callable, about: Callable):
	var a := str(action.get("a"))
	for key in action:
		if key != "a" and MAY_CARRY.has(a) and not key in MAY_CARRY[a]:
			return "extras"
	if a == "do":
		return _effect(limits, action, own_side)
	if a in DO.bring.actions:
		return _brought(limits, action, own_side, count)
	var why := "not_here"
	for name in _can(limits):
		var e: Dictionary = _can(limits)[name]
		if not a in DO.get(str(e.get("do")), {}).get("actions", []):
			continue
		var whom := {"men": 0, "vehicles": 0, "sides": []}
		if action.has("who"):
			whom = about.call(action.who)
			var sides := sides_of(e, own_side)
			if not sides.is_empty() and not whom.sides.all(func(side): return side in sides):
				why = "side"
				continue
		# Turning somebody or shortening their list of orders is free. It goes with what is paid for.
		var is_free := a in ["turn", "clear_queue", "unqueue"]
		if a == "refill":                       # paid for those who come, not for those who are still there
			whom = whom.get("lost", whom)
		return [] if is_free else [{"entry": name, "times": 1, "price": price(limits, name, whom.men, whom.vehicles), "at": action.get("at")}]
	return why


# Each unit by itself: they may cost differently.
static func _brought(limits: Dictionary, action: Dictionary, own_side: String, count: Callable):
	var out := []
	for unit in action.get("units", []):
		var entry := entry_for_unit(limits, str(unit), str(action.side), own_side)
		if entry == "":
			var known: bool = _can(limits).values().any(func(e: Dictionary) -> bool: return e.get("do") == "bring" and str(unit).get_slice(":", 0) in e.get("units", []))
			return "side" if known else "units" if _can(limits).values().any(func(e: Dictionary) -> bool: return e.get("do") == "bring") else "not_here"
		var brings: Dictionary = count.call([unit])
		var whole: Dictionary = count.call([str(unit).get_slice(":", 0)])
		if brings.has("why") or whole.has("why") or brings.men > whole.men:          # a hundred men as one squad
			return "units"
		var times: int = maxi(1, brings.vehicles)
		out.append({"entry": entry, "times": times, "price": price(limits, entry, brings.men, brings.vehicles, times), "at": action.get("at")})
	return out if not out.is_empty() else "not_here"


# Exactly the one step that an entry stands for, at a spot.
static func _effect(limits: Dictionary, action: Dictionary, own_side: String):
	if action.has("with") or action.get("steps", []).size() != 1 or not action.steps[0] is Dictionary:
		return "not_here"
	var step: Dictionary = action.steps[0]
	var why := "not_here"
	for name in _can(limits):
		var word := str(_can(limits)[name].get("do"))
		if not DO.get(word, {}).has("step") or not step.has(word):
			continue
		if step[word] is Array and step[word].size() == 2 and step[word].all(func(x) -> bool: return x is int or x is float) and _is_same(step, step_for(limits, name, step[word], own_side)):
			return [{"entry": name, "times": 1, "price": price(limits, name), "at": step[word]}]
		why = "extras"
	return why


# JSON makes 12 to 12.0, which counts as the same.
static func _is_same(a: Dictionary, b: Dictionary) -> bool:
	return a.size() == b.size() and a.keys().all(func(key) -> bool: return b.has(key) and (a[key] == b[key] if typeof(a[key]) == typeof(b[key]) else a[key] is float and b[key] is int and a[key] == float(b[key]) or a[key] is int and b[key] is float and float(a[key]) == b[key]))
