extends RefCounted
## The orders of the AI commander: one or several at once, what they turn into, and what goes on by itself between two of its
## answers. That is orders for later (after others are there, or after a while) and falling back once too many have fallen. An AI
## program needs many seconds to answer, so without these an attack never begins together and nobody falls back in time.
##
## Whoever is through with an order holds that place until the next one. Otherwise the game's AI would lead a squad that
## was just pulled out of the fire straight back into it.

const MOST := 12                 # orders in one ask
const MOST_LATER := 30
const LONGEST := 900.0           # seconds, the furthest ahead an order can be planned
const NEAR := 20                 # metres around a point in which a group that holds it stands
const CLOSE := 12                # and in which half of a group has to be before it counts as there. Otherwise it stops outside of the house it was sent to
const JOIN := 100.0              # metres between two groups that can become one
const THEN_HOLD := ["move", "attack", "withdraw", "search"]
const TO_COVER := ["move", "hold", "withdraw"]      # whoever is told this stands there afterwards, so they get a spot with cover close by
const NOWHERE := ["stop", "unload", "join"]
## For the host, who reads what it did.
const SAYS := {"move": "goes to %s", "attack": "attacks %s", "hold": "holds %s", "withdraw": "falls back to %s", "search": "searches %s", "patrol": "patrols to %s", "ride": "gets into %s", "unload": "gets out", "stop": "stops", "join": "becomes one group"}

var c                            # commander.gd
var mode
var later := []                  # [{"one", "after", "at", "why"}]: orders that wait
var limits := {}                 # group -> {"left", "to", "why"}: with so many men left it falls back there


func setup(commander, mode_) -> void:
	c = commander
	mode = mode_


func clear() -> void:
	later = []
	limits = {}


## Whoever gets another word, or is in somebody else's hands, does nothing of what was planned any more.
func forget(who: Array) -> void:
	for n in who:
		limits.erase(n)
	for x in later:
		x.one.who = x.one.who.filter(func(n): return not n in who)
	later = later.filter(func(x): return not x.one.who.is_empty())


# --- Giving them ---------------------------------------------------------------------------------

## {"ok", "text"}. `with` is one order, or has several in "orders". If one of them is wrong, none is given.
func give(with: Dictionary) -> Dictionary:
	var list: Array = with.orders if with.get("orders") is Array else [with]
	if list.is_empty() or list.size() > MOST:
		return c._no("\"orders\" is a list of 1 to %d orders." % MOST)
	var reason: String = c._text(with, "why")
	var now := []
	var waits := []
	var had := {}
	var actions := []
	for i in list.size():
		var one = list[i]
		var no := _wrong(one)
		if no == "" and not _waits(one):
			for n in one.who:
				if had.has(n) and not _queued(one):
					no = "%s has an order in this list already. Put \"queue\": true to this one, or \"after\"." % n
				had[n] = true
		if no == "" and not _waits(one):
			var made := _actions(one)
			no = str(made.get("why", ""))
			actions.append_array(made.get("actions", []))
			now.append(one)
		elif no == "":
			no = str(_actions(one).get("why", ""))
			waits.append(one)
		if no != "":
			return c._no(no if list.size() == 1 else "Nothing was ordered. Order %d: %s" % [i + 1, no])
	if later.size() + waits.size() > MOST_LATER:
		return c._no("Too many orders are waiting already.")
	if actions.size() > c.MOST_WHO:
		return c._no("That is too much at once. Give fewer orders in one go.")
	var done: Dictionary = c._yes("")
	if not actions.is_empty():
		done = c._do(actions, reason, _for_host(now))
		if not done.ok:
			return done
	elif c.paused:
		return c._no("Your person wants a moment without changes. Nothing was planned.")
	var had_limits := limits.duplicate()
	for one in now:
		if not _queued(one):
			forget(one.who)
	for one in now:
		_note(one, reason)
	var out: Array = [done.text] if done.text != "" else []
	var over := had_limits.keys().filter(func(n): return not limits.has(n))
	if not over.is_empty():
		out.append("No longer planned: that %s falls back. Give \"fall_back\" with an order if it still should." % ", ".join(over))
	var where := now.map(_own_spots).filter(func(x): return x != "")
	if not where.is_empty():
		out.append("Where each goes: %s." % ", ".join(where))
	for one in waits:
		var wait: float = float(one.get("in", 0))
		later.append({"one": one.duplicate(true), "after": one.get("after", []).duplicate(), "at": mode.battle.time() + wait, "why": reason})
		out.append("Planned: %s." % _in_words(later[-1]))
	return c._yes("\n".join(out))


static func _queued(one: Dictionary) -> bool:
	return one.get("queue") is bool and one.queue


func _waits(one: Dictionary) -> bool:
	return one.has("after") or one.has("in")


# "" or what is wrong with it. Only the shape and whom it is about. Where it leads is looked at when it's made into actions.
func _wrong(one) -> String:
	if not one is Dictionary:
		return "An order has \"who\", \"do\" and mostly \"to\"."
	var no: String = c._who(one.get("who"))
	if no != "":
		return no
	if not one.get("do") in c.ORDERS:
		return "\"do\" is one of: %s." % ", ".join(c.ORDERS)
	if one.get("to") != null and not one.to is String and not c._is_point(one.to):      # also where it isn't needed, because it is written down
		return "\"to\" is a point such as [120, -340], one of the places, or a group that you know of."
	if one.has("after"):
		if not one.after is Array or one.after.is_empty() or one.after.size() > c.MOST_WHO:
			return "\"after\" is a list of your groups."
		for n in one.after:
			if not n is String or not c.eyes.groups().has(n) or not c.is_master() and not c.eyes.groups()[n].side in c.sides:
				return "\"after\" names \"%s\", which isn't one of your groups." % str(n).left(40)
	if one.has("in") and not ((one["in"] is float or one["in"] is int) and one["in"] >= 0 and one["in"] <= LONGEST):
		return "\"in\" is a number of seconds, at most %d." % LONGEST
	if one.has("exact") and not one.exact is bool:
		return "\"exact\" is true or false."
	if one.has("fall_back"):
		var back = one.fall_back
		if not back is Dictionary or not (back.get("left") is float or back.get("left") is int) or back.left < 1 or not c._is_point(back.get("to")):
			return "\"fall_back\" is such as {\"left\": 4, \"to\": [120, -340]}."
		for n in one.who:
			var men := int(c.eyes.group(n).get("men", 0))
			if men > 0 and men <= back.left:
				return "%s has only %d men, so it would fall back at once. Take a smaller \"left\", or none." % [n, men]
	return ""


# {"actions"} or {"why"}
func _actions(one: Dictionary) -> Dictionary:
	if one["do"] == "join":
		return _join(one)
	var to = one.get("to")
	var action := {"a": "order", "do": one["do"]}
	if one["do"] == "patrol" and (one.get("rounds") is float or one.get("rounds") is int):
		action["rounds"] = clampi(int(one.rounds), 0, 100)
	if one["do"] == "stop" and not one.who.any(_rides_in):
		return _hold_here(one)               # or the game's AI would lead them on
	if one["do"] in NOWHERE:
		pass
	elif to == null and one["do"] == "hold":
		return _hold_here(one)
	else:
		var there := aim(to, one["do"])
		if there.has("why"):
			return there
		there.erase("spot")
		action.merge(there)
	if one["do"] == "ride" and not action.has("vehicle"):
		return {"why": "To ride, \"to\" is the group of the vehicle."}
	if action.has("at"):
		action["radius"] = NEAR if one["do"] == "hold" else CLOSE
		if one["do"] in TO_COVER:
			action.merge(_with_cover(one, action.at))
	var out := []
	# Whoever still rides in gets it for the time when they are out. Otherwise they would get out where they are now.
	for riding in [false, true]:
		var who: Array = one.who.filter(func(n): return _rides_in(n) == riding)
		if who.is_empty():
			continue
		var first := action.merged({"who": who})
		if riding or _queued(one):
			first["queue"] = true
		out.append(first)
		if one["do"] in THEN_HOLD:
			var then := {"a": "order", "who": who, "do": "hold", "queue": true}
			for key in ["at", "place", "near"]:
				if action.has(key):
					then[key] = action[key]
			if action.has("at"):
				then["radius"] = NEAR
				then.merge(_with_cover(one, action.at))
			out.append(then)
	return {"actions": out}


# Cover only from enemies that its side knows of.
func _with_cover(one: Dictionary, at: Array) -> Dictionary:
	if one.get("exact") == true:
		return {}
	var foe: Array = c.eyes.nearest_foe(at)
	return {"cover": true} if foe.is_empty() else {"cover": true, "against": foe}


## Where "to" is, for an action: {"at", "place", "near" or "vehicle", "spot": [x, z] or []} or {"why"}.
func aim(to, what := "") -> Dictionary:
	if c._is_point(to):
		return {"at": to, "spot": to}
	if to is String:
		to = c.eyes.real(to)
	if to is String and c.eyes.groups().has(to) and c._is_target(to):
		if what == "ride":
			return {"vehicle": to, "spot": []}
		if c.is_master() or c.eyes.groups()[to].side in c.sides:
			return {"near": to, "spot": []}
		return {"at": c.eyes.spotted[to].at, "spot": c.eyes.spotted[to].at}      # where it was seen. Nobody knows where it goes from there
	if to is String and c.eyes.places().has(to):
		var there: Vector3 = mode.battle.place_at(to)
		return {"place": to, "spot": [there.x, there.z] if there.is_finite() else []}
	return {"why": "\"to\" is a point such as [120, -340], one of the places, or a group that you know of."}


func _hold_here(one: Dictionary) -> Dictionary:
	var out := []
	for n in one.who:
		var g: Dictionary = c.eyes.group(n)
		if _rides_in(n):
			return {"why": "%s is still on its way. Say where it is to hold." % n}
		if not g.is_empty() and g.at != null:
			out.append({"a": "order", "who": [n], "do": "hold", "at": g.at, "radius": NEAR}.merged({"queue": true} if _queued(one) else {}))
	return {"why": "Nobody of them is on the field."} if out.is_empty() else {"actions": out}


# What is left of two squads is one again.
func _join(one: Dictionary) -> Dictionary:
	if one.who.size() < 2:
		return {"why": "To join, name at least two groups."}
	var first: Dictionary = c.eyes.group(one.who[0])
	for n in one.who:
		var g: Dictionary = c.eyes.group(n)
		if g.is_empty() or g.men == 0 or g.vehicles > 0 or g.at == null or _rides_in(n):
			return {"why": "%s can't be joined with others now. Only men on foot can." % n}
		var far := Vector2(g.at[0], g.at[1]).distance_to(Vector2(first.at[0], first.at[1]))
		if far > JOIN:
			return {"why": "%s is %d m away from %s. Bring them together first, closer than %d m." % [n, roundi(far), one.who[0], JOIN]}
	return {"actions": [{"a": "join", "who": one.who}]}


func _note(one: Dictionary, reason: String) -> void:
	if one["do"] == "join":
		c.eyes.whole_again(one.who[0])
		for n in one.who.slice(1):
			c.eyes.forget_group(n)
			c.led.erase(n)
		forget(one.who)
		return
	var to = one.get("to")
	var there := aim(to, one["do"]) if to != null and not one["do"] in NOWHERE else {}
	for n in one.who:
		# Several groups stand beside each other, and cover may be some way off. So what counts is where this one was sent.
		var own = mode.control.aimed.get(n, {}).get(one["do"]) if to is Array else null
		c.eyes.told_to(n, "%s%s" % [one["do"], " " + _spelled(to) if to != null else ""], own.slice(0, 2) if own is Array else there.get("spot", []))
		if one.has("fall_back"):
			limits[n] = {"left": int(one.fall_back.left), "to": one.fall_back.to, "why": reason}


# Only if it isn't the point that the order names.
func _own_spots(one: Dictionary) -> String:
	if not one["do"] in TO_COVER or not one.get("to") is Array:
		return ""
	var out := []
	for n in one.who:
		var own = mode.control.aimed.get(n, {}).get(one["do"])
		if own is Array and Vector2(own[0], own[1]).distance_to(Vector2(one.to[0], one.to[1])) >= 5.0:
			out.append("%s %s%s" % [n, _spelled(own), " with cover" if c.eyes.has_cover(n, own) else ""])
	return ", ".join(out)


func _for_host(list: Array) -> String:
	var out := []
	for one in list:
		var who: String = ", ".join(one.who.map(func(n): return mode.units.called(n))) if one.who.size() <= 3 else "%d groups" % one.who.size()
		var says: String = SAYS[one["do"]]
		var to = one.get("to")
		var where: String = "this place" if to == null else mode.units.called(to) if to is String and c.eyes.groups().has(to) else _spelled(to)
		if to is String and c.eyes.places().has(to):
			where = c.eyes.said(c.eyes.places()[to].get("name", to))
		out.append("%s %s" % [who, says % where if says.contains("%s") else says])
	return "; ".join(out).left(400)


static func _spelled(to) -> String:
	return "[%d, %d]" % [roundi(to[0]), roundi(to[1])] if to is Array else str(to)


func _rides_in(n: String) -> bool:
	return c.rides_in(n)


# --- What goes on by itself ------------------------------------------------------------------------

## Once a second. What begins now is told with the next news.
func tick() -> void:
	if c.paused:
		return
	for n in limits.keys():
		var g: Dictionary = c.eyes.group(n)
		if g.is_empty() or g.men == 0:
			limits.erase(n)
		elif g.men <= limits[n].left and not _rides_in(n):
			var limit: Dictionary = limits[n]
			_begin({"who": [n], "do": "withdraw", "to": limit.to}, "Only %d men left, so they fall back as planned" % g.men, "%s has only %d men left and falls back to %s, as you said." % [n, g.men, _spelled(limit.to)])
			limits.erase(n)
	for x in later.duplicate():
		if x in later and mode.battle.time() >= x.at and x.after.all(_is_through) and not x.one.who.any(_rides_in):
			later.erase(x)
			var one: Dictionary = x.one.duplicate(true)
			one.who = one.who.filter(func(n): return _is_here(n))
			if not one.who.is_empty():
				_begin(one, x.why)


func _begin(one: Dictionary, reason: String, tell := "") -> void:
	var no := _wrong(one)
	var made := {"why": no} if no != "" else _actions(one)
	var done: Dictionary = c._no(made.why) if made.has("why") else c._do(made.actions, reason, _for_host([one]))
	if done.ok:
		if not _queued(one):
			forget(one.who)
		_note(one, reason)
		c.tell_later(tell if tell != "" else "As planned: %s %s%s." % [", ".join(one.who), one["do"], " " + _spelled(one.to) if one.get("to") != null else ""])
	else:
		c.tell_later("What was planned for %s didn't work: %s" % [", ".join(one.who), done.text])


# There, or gone for good. Nobody waits for the dead.
func _is_through(n: String) -> bool:
	return not _is_here(n) or not _rides_in(n) and (not mode.control.has_order(n) or c.eyes.is_at_aim(n))


func _is_here(n: String) -> bool:
	var g: Dictionary = c.eyes.group(n)
	return not g.is_empty() and g.men + g.vehicles > 0


func _in_words(x: Dictionary) -> String:
	var when := []
	if not x.after.is_empty():
		when.append("once %s %s there" % [", ".join(x.after), "is" if x.after.size() == 1 else "are"])
	if x.at > mode.battle.time():
		when.append("at %s" % c.eyes.stamp(x.at))
	return "%s %s%s, %s" % [", ".join(x.one.who), x.one["do"], " " + _spelled(x.one.to) if x.one.get("to") != null else "", " and ".join(when) if not when.is_empty() else "in a moment"]


## What stands in battle_look.
func lines() -> Array:
	var out: Array = later.map(func(x): return "PLANNED: " + _in_words(x))
	for n in limits:
		out.append("PLANNED: %s falls back to %s once it has %d men or fewer" % [n, _spelled(limits[n].to), limits[n].left])
	return out
