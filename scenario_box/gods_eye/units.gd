extends RefCounted
## Gods Eye View: what the host does to units in a running battle. Place, set down, turn, copy, heal, take away, take apart.
## Each `act_` function gets an action (actions.gd) and gives the answer from docs/gods-eye.md: `ok` with `made`, `undo` and
## `text`, or `why` in words for the host. `undo` is a list of ordinary actions.
## A placed unit is a group of the running scenario like any other, and the story engine sends it onto the field.

## Men and vehicles on the whole field. From the first number on the host gets a warning, at the second it ends.
const LIMITS := {"men": [300, 600], "vehicles": [30, 60]}
const OURS := "eye_"               # how the names of everything begin that the host made
const MOST_AT_ONCE := 60          # men in one click. More would stop the picture for a moment
const APART := 150.0              # how far from each other several groups may stay when they are set down together

## Ready-made ones for the palette. Everything in them is one group, so that one order moves all of it.
const SETS := {
	"Section": ["rifles:8", "mg"],
	"Platoon": ["rifles:8", "rifles:8", "rifles:8", "mg", "medic"],
	"Heavy weapons": ["mg", "at", "mortar"],
	"Scouts": ["recon", "snipers"],
	"Armoured group": ["tank", "ifv", "ifv"],
	"Tank platoon": ["tank", "tank", "tank"],
	"Convoy": ["apc", "truck", "truck", "truck"],
}

var mode
var battle
var field
var hand                          # game/hand_of_host.gd


func setup(mode_) -> void:
	mode = mode_
	battle = mode.battle
	field = battle.field
	hand = battle.load_part.call("game/hand_of_host.gd").new()
	hand.setup(field, battle.types, battle.land.ground_at)


## What this version of the game lacks for it. Empty is good.
func missing() -> Array:
	return hand.missing()


## A new battle has begun.
func begin() -> void:
	hand.begin()


# Why nothing can be done with the chosen.
func _nobody(a: Dictionary) -> Dictionary:
	return _no("Nobody is chosen." if a.get("who", []).is_empty() else "They aren't on the field any more.")


static func _no(why: String) -> Dictionary:
	return {"ok": false, "why": why}


static func _yes(text: String, undo = null, made := []) -> Dictionary:
	return {"ok": true, "text": text, "undo": undo, "made": made}


# --- Who is it ---------------------------------------------------------------------------------

## Men and vehicles behind names: groups, "#412" for a man, "#v7" for a vehicle. The dead aren't among them.
func things(who: Array) -> Array:
	var out := []
	var single := who.filter(func(n): return str(n).begins_with("#")).map(func(n): return hand.newest(str(n)))
	for n in who:
		for u in _of(str(n)):
			if not u in out:
				out.append(u)
	if not single.is_empty():
		for n in battle._groups:
			for u in _of(n):
				if hand.number(u) in single and not u in out:
					out.append(u)
	return out


# Those of a group who are on the field and not dead, the wounded too.
func _of(n: String) -> Array:
	return field.there(battle._units(n)).filter(func(u): return not u.dead) if battle._groups.has(n) else []


## [group, "#412"] for somebody whom the view points at. Empty if they belong to nobody we know.
func names_of(u) -> Array:
	var n := str(u.get_meta(&"scenario_group", "")) if is_instance_valid(u) else ""
	return [n, hand.number(u)] if battle._groups.has(n) else []


# The chosen by group: name -> its men and vehicles among them.
func _by_group(who: Array) -> Dictionary:
	var out := {}
	for u in things(who):
		var n := str(u.get_meta(&"scenario_group", ""))
		if not out.has(n):
			out[n] = []
		out[n].append(u)
	return out


func _is_whole(n: String, some: Array) -> bool:
	return some.size() == _of(n).size()


func _type_name(u) -> String:
	var type = battle.types.of(u)
	var n = battle.scenario().get("unit_types", {}).find_key(type) if type != null else null
	return n if n != null else ""


# --- What there is to place --------------------------------------------------------------------

## For the palette: every unit of the Box and every unit type of this scenario. `off` says why one can't be placed.
func kinds() -> Array:
	return cards()


func cards(_side := "") -> Array:
	var out := []
	var units: Dictionary = battle.words_list.get("units", {})
	for n in units:
		out.append({"unit": n, "title": units[n].says, "men": int(units[n].get("men", 0)), "vehicle": units[n].get("vehicle", false), "type": false, "off": ""})
	var types: Dictionary = battle.scenario().get("unit_types", {})
	var lost: bool = not types.is_empty() and not battle.types.missing().is_empty()
	for n in types:
		var base: Dictionary = units.get(types[n].unit, {})
		var men: int = types[n].get("with", {}).get("men", []).size()
		out.append({"unit": n, "title": title_of(n), "men": men if men > 0 else int(base.get("men", 0)), "vehicle": base.get("vehicle", false), "type": true,
			"off": "This version of Defilade has changed, so own unit types can't be made." if lost else ""})
	return out


func sets() -> Array:
	return SETS.keys().map(func(n): return {"title": n, "units": SETS[n]})


## What a unit is called, in words for people.
func title_of(unit: String) -> String:
	var type: Dictionary = battle.scenario().get("unit_types", {}).get(unit, {})
	if not type.is_empty():
		var said = battle.words(type.get("name", unit))
		return said if said is String and said != "" else unit
	return battle.words_list.get("units", {}).get(unit, {}).get("says", unit)


## "Rifle squad", "Rifle squad and 2 more"
func title(units: Array) -> String:
	if units.is_empty():
		return "Group"
	var first := title_of(str(units[0]).get_slice(":", 0))
	return first if units.size() == 1 else "%s and %d more" % [first, units.size() - 1]


## {"men", "vehicles"} that this list brings. A `why` in it if something in the list doesn't exist.
func count(units) -> Dictionary:
	var out := {"men": 0, "vehicles": 0}
	if not units is Array or units.is_empty() or units.size() > 40:
		return {"why": "There is nothing to place." if not units is Array or units.is_empty() else "That is too much for one group."}
	for unit in units:
		var word := str(unit).get_slice(":", 0)
		var number := str(unit).get_slice(":", 1) if ":" in str(unit) else ""
		var type: Dictionary = battle.scenario().get("unit_types", {}).get(word, {})
		var base: Dictionary = battle.words_list.get("units", {}).get(type.get("unit", word), {})
		if base.is_empty() or number != "" and (not number.is_valid_int() or int(number) < 1 or int(number) > 100):
			return {"why": "There is no unit called \"%s\"." % str(unit).left(40)}
		if base.get("vehicle", false):
			out.vehicles += maxi(1, int(number))
		else:
			var men: int = type.get("with", {}).get("men", []).size()
			out.men += int(number) if number != "" else men if men > 0 else int(base.get("men", 0))
	return out


## {"men": [now, warn, most], "vehicles": [...]}. Everybody on the field counts, whoever brought them.
func limits() -> Dictionary:
	var now := {"men": 0, "vehicles": 0}
	for u in field.on_field():
		now["men" if field.is_man(u) else "vehicles"] += 1
	return {"men": [now.men] + LIMITS.men, "vehicles": [now.vehicles] + LIMITS.vehicles}


# "" or why there is no room for so many. With `warn` also why it would be better not to.
func _too_many(more: Dictionary, warn := false) -> String:
	var all := limits()
	for what in ["men", "vehicles"]:
		var then: int = all[what][0] + more.get(what, 0)
		if more.get(what, 0) > 0 and then > all[what][1 if warn else 2]:
			if warn:
				return "With them there are %d %s on the field. More can make the battle slow." % [then, what]
			return "That would be %d %s. At most %d can be on the field." % [then, what, all[what][2]]
	return ""


## For the ghost under the mouse, up to 10 times a second: whether these can stand there. `at` is where they would really stand.
func fits(units, side: String, at: Array) -> Dictionary:
	var n := count(units)
	if n.has("why"):
		return _no(n.why)
	var why := _too_many(n)
	if why != "":
		return _no(why)
	var asked := Vector3(at[0], 0.0, at[1])
	var room := 4.0 if n.vehicles > 0 else 0.0
	var there: Vector3 = field.open_near(asked, room)
	if not field.is_open_ground(there, room):
		return _no("There is no room here.")
	var out := {"ok": true, "at": [snappedf(there.x, 0.1), snappedf(there.z, 0.1)], "why": "", "note": _too_many(n, true), "seen": is_seen(at, side)}
	if out.note == "" and there.distance_to(asked) > 3.0:
		out.note = "Beside it, where there is room."
	return out


## Whether a player on another side could see somebody appear there.
func is_seen(at: Array, side: String) -> bool:
	var men := []
	for n in battle._groups:
		var other: String = battle._groups[n].side
		if other != side and battle.scenario().sides.get(other, {}).get("led_by") == "players":
			men.append_array(battle._groups[n].men)
	return not men.is_empty() and hand.seen_from(men, Vector3(at[0], 0.0, at[1]))


## For the picture: what a group is made of and how it is. Empty for one that isn't on the field.
func about(n: String) -> Dictionary:
	var on := _of(n)
	if on.is_empty():
		return {}
	var hurt := on.filter(func(u): return hand.health(u) < 0.995).size()
	var e: Dictionary = battle.scenario().groups[n]
	return {"units": e.get("units", []), "title": battle.words(e.name) if e.has("name") else title(e.get("units", [])), "hurt": hurt}


# --- Place, copy -------------------------------------------------------------------------------

func act_place(a: Dictionary) -> Dictionary:
	var side := str(a.get("side", ""))
	if not battle.scenario().sides.has(side):
		return _no("This battle has no such side.")
	if a.has("was"):
		return _bring_back(a)
	var n := count(a.get("units"))
	if n.has("why"):
		return _no(n.why)
	if n.men > MOST_AT_ONCE:
		return _no("At most %d men can come at once." % MOST_AT_ONCE)
	var spot := fits(a.units, side, a.at)
	if not spot.ok:
		return spot
	var name_: String = a.get("name", mode.new_name())
	var entry := {"side": side, "units": a.units, "at": spot.at, "waits": true, "owner": a.get("owner", _owner_for(side))}
	for x in ["facing", "players"]:
		if a.has(x):
			entry[x] = a[x]
	if mode.control != null and battle.scenario().sides[side].get("led_by") == "players" and not entry.has("players"):
		entry["players"] = true
	if a.get("order") is Dictionary:
		entry["order"] = a.order
	_seat(entry, str(a.get("seat", "")))
	var why := _send(name_, entry)
	if why != "":
		return _no(why)
	var text := "%s placed" % title(a.units)
	if n.men + n.vehicles > battle._units(name_).size():
		text += ", but not all of them found room"
	var slow := _too_many({"men": 1, "vehicles": 1}, true)
	return _yes(text + (". " + slow if slow != "" else ""), [{"a": "remove", "who": [name_]}], [name_])


# Who leads a new group if the host doesn't say: whoever leads the others of its side.
func _owner_for(side: String) -> String:
	match battle.scenario().sides[side].get("led_by"):
		"ai":
			return "ai"
		"players" when battle.scenario().get("seats", {}).values().any(func(x): return x.side == side):
			return "player"
	return "story"


# Where a scenario has seats, the player's groups belong to one of them. Without a word from the host that is their own
# seat, or somebody's on that side.
func _seat(entry: Dictionary, wanted: String) -> void:
	var seats: Dictionary = battle.scenario().get("seats", {})
	if entry.owner != "player" or seats.is_empty():
		return
	for n in [wanted, str(battle._start.get("seat", ""))] + battle._start.get("others", []) + seats.keys():
		if seats.has(n) and seats[n].side == entry.side:
			entry["seat"] = n
			return


# "" or why not. Afterwards they are on the field, or nothing is left of the try.
func _send(n: String, entry: Dictionary, by_hand := Callable()) -> String:
	var is_new: bool = not battle._groups.has(n)
	if is_new:
		var why: String = mode.story.add("groups", n, entry)
		if why != "":
			return why
	if by_hand.is_valid():
		battle.brought[n] = by_hand
	var wrong: String = mode.story.do([{"send": n}])
	battle.brought.erase(n)
	if wrong == "" and _of(n).is_empty():
		wrong = "Nobody found room there."
	if wrong != "" and is_new:
		mode.story.take_out("groups", n)
	return wrong


# Someone who was taken away, as they were. `was` comes from `_left_of`.
func _bring_back(a: Dictionary) -> Dictionary:
	var n: String = a.name
	if not _of(n).is_empty():
		return _no("They are on the field already.")
	var why := _too_many({"men": a.was.men.size(), "vehicles": a.was.vehicles.size()})
	if why != "":
		return _no(why)
	var entry := {"side": a.side, "units": a.units, "at": a.at, "waits": true, "owner": a.get("owner", "story")}
	if a.has("players"):
		entry["players"] = a.players
	_seat(entry, str(a.get("seat", "")))
	why = _send(n, entry, func(g: Dictionary) -> void:
		for x in hand.bring_back(a.was, g.team, battle.scenario().get("unit_types", {})):
			(g.men if field.is_man(x[0]) else g.vehicles).append(x[0])
			if x[1].has("person"):
				battle._people[x[1].person] = x[0]
				battle.people.enter(x[1].person)
		var least := [battle._count(field.able(g.men + g.vehicles)), g.vehicles.size()]
		g.men_at_start = maxi(least[0], int(a.was.get("start", [0, 0])[0]))
		g.vehicles_at_start = maxi(least[1], int(a.was.get("start", [0, 0])[1])))
	return _no(why) if why != "" else _yes("%s is back" % title(a.units), [{"a": "remove", "who": [n]}], [n])


# The action that brings a group back.
func _return_of(n: String) -> Dictionary:
	var g: Dictionary = battle._groups[n]
	var was: Dictionary = hand.what_is_left(_of(n), battle._people, _type_name)
	was["start"] = [g.men_at_start, g.vehicles_at_start]
	var middle: Vector3 = field.average(_of(n))
	var out := {"a": "place", "name": n, "side": g.side, "units": battle.scenario().groups[n].get("units", []), "at": [snappedf(middle.x, 0.1), snappedf(middle.z, 0.1)],
		"owner": g.owner if g.owner != "" else "story", "was": was}
	if battle.scenario().groups[n].has("players"):
		out["players"] = battle.scenario().groups[n].players
	if battle.scenario().groups[n].has("seat"):
		out["seat"] = battle.scenario().groups[n].seat
	return out


## Whole groups come again in full, as they are written. Single men and vehicles become a group of their own, in good health.
func act_copy(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	var to := Vector3(a.at[0], 0.0, a.at[1])
	var middle: Vector3 = field.average(things(a.who))
	var made := []
	var undo := []
	var first := ""
	for n in by:
		var away: Vector3 = (field.average(by[n]) - middle).limit_length(APART)
		var entry: Dictionary = battle.scenario().groups[n]
		var at := [to.x + away.x, to.z + away.z]
		var one := {"a": "place", "side": battle._groups[n].side, "units": entry.get("units", []), "at": at, "owner": battle._groups[n].owner, "facing": roundi(_facing(by[n]))}
		if entry.has("players"):
			one["players"] = entry.players
		if not _is_whole(n, by[n]) or one.units.is_empty():
			one = _copy_of_some(n, by[n], one)
		var answer := act_place(one)
		if not answer.ok:
			if made.is_empty():
				return answer
			return _yes("Only %d of %d were copied. %s" % [made.size(), by.size(), answer.why], undo, made)
		made.append_array(answer.made)
		undo.append_array(answer.undo)
		first = title(one.units)
	return _yes("%s copied" % (first if by.size() == 1 else "%d groups" % by.size()), undo, made)


func _copy_of_some(n: String, some: Array, one: Dictionary) -> Dictionary:
	var was: Dictionary = hand.what_is_left(some, {}, _type_name)
	var places: Dictionary = hand.around(some, field.open_near(Vector3(one.at[0], 0.0, one.at[1])))
	var stand := places.values()
	for i in was.men.size() + was.vehicles.size():
		var x: Dictionary = was.men[i] if i < was.men.size() else was.vehicles[i - was.men.size()]
		x["health"] = 1.0
		x.erase("number")
		if i < stand.size():
			x["at"] = [stand[i][0].x, stand[i][0].z]
	one["was"] = was
	one["units"] = words_for(was)
	one["name"] = mode.new_name()
	return one


## The words under "units" that come nearest to these men and vehicles.
func words_for(was: Dictionary) -> Array:
	var out := []
	var squads := {}
	for x in was.men:
		var key := [x.squad, x.get("type", "")]
		if not squads.has(key):
			squads[key] = []
		squads[key].append(int(x.kind))
	for key in squads:
		var kinds: Array = squads[key]
		var word: String = key[1]
		for unit in field.MEN if word == "" else {}:
			if word == "" and field.MEN[unit].slice(0, kinds.size()) == kinds:
				word = unit
		out.append("%s:%d" % [word if word != "" else "rifles", kinds.size()])
	for x in was.vehicles:
		var word: String = x.get("type", "")
		for unit in field.HULLS if word == "" else {}:
			if field.HULLS[unit].any(func(h): return field.value("vehicles/vehicle.gd", "Kind", h) == int(x.kind)):
				word = unit
		out.append(word if word != "" else "truck")
	return out


# --- Set down, turn ----------------------------------------------------------------------------

func act_put(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	var places := {}
	if a.get("back") is Dictionary:
		for n in a.back:
			var x: Array = a.back[n]
			for u in things([n]):
				places[u] = [Vector3(x[0], 0.0, x[1]), float(x[2])]
	else:
		var room := 4.0 if things(a.who).any(func(u): return not field.is_man(u)) else 0.0
		var to: Vector3 = field.open_near(Vector3(a.at[0], 0.0, a.at[1]), room)
		if not field.is_open_ground(to, room):
			return _no("There is no room here.")
		var all := things(a.who)
		var middle: Vector3 = field.average(all)
		var turned: float = float(a.facing) - _facing(all) if a.has("facing") else 0.0
		for n in by:
			var away: Vector3 = (field.average(by[n]) - middle).limit_length(APART).rotated(Vector3.UP, -deg_to_rad(turned))
			places.merge(hand.around(by[n], to + Vector3(away.x, 0.0, away.z), turned))
	return _set_down(places, by, "%s moved" % _names(by))


func act_turn(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var all := things(a.who)
	var by := _by_group(a.who)
	var places: Dictionary = hand.around(all, field.average(all), float(a.facing) - _facing(all), INF)
	for u in places:
		places[u][1] = fposmod(float(a.facing), 360.0)
	return _set_down(places, by, "%s turned" % _names(by))


# Where they look on the whole.
func _facing(units: Array) -> float:
	var sum := Vector2.ZERO
	for u in units:
		sum += Vector2.from_angle(deg_to_rad(hand.facing(u)))
	return fposmod(rad_to_deg(sum.angle()), 360.0)


func _set_down(places: Dictionary, by: Dictionary, text: String) -> Dictionary:
	if places.is_empty():
		return _no("They ride in a vehicle. Move the vehicle.")
	var back := {}
	var middle: Vector3 = field.average(places.keys())
	for u in places:
		back[hand.number(u)] = [snappedf(u.global_position.x, 0.1), snappedf(u.global_position.z, 0.1), roundi(hand.facing(u)) % 360]
	hand.put(places)
	for n in by:
		_go_on(n, _is_whole(n, by[n]))
	if mode.control != null:
		mode.control.after_put(by.keys())
	return _yes(text, [{"a": "put", "who": back.keys(), "at": [snappedf(middle.x, 0.1), snappedf(middle.z, 0.1)], "back": back}])


# What they were doing goes on from the new place. Without an order they stay there.
func _go_on(n: String, whole: bool) -> void:
	battle._were.erase(n)
	if battle._orders.has(n):
		var o: Dictionary = battle._orders[n]
		o.since = battle._clock
		o.left = INF
		o.stands = false
		battle._give(n, o)
	elif battle._groups[n].owner == "ai":
		battle._give_to_ai(n, battle._groups[n].aim)
	elif battle._groups[n].owner != "frozen" and whole:
		field.stay(battle._units(n))


func _names(by: Dictionary) -> String:
	if by.size() != 1:
		return "%d groups" % by.size()
	var n: String = by.keys()[0]
	if _is_whole(n, by[n]):
		return title(battle.scenario().groups[n].get("units", []))
	return "1 of them" if by[n].size() == 1 else "%d of them" % by[n].size()


# --- Heal, kill, take away ---------------------------------------------------------------------

func act_heal(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var n: int = hand.heal(things(a.who))
	return _yes("Nobody was hurt. They have full magazines now" if n == 0 else "1 is well again" if n == 1 else "%d are well again" % n)


func act_kill(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var n: int = hand.kill(things(a.who))
	return _yes("%d killed" % n) if n > 0 else _no("They can't be killed now.")


func act_remove(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	var text := "%s taken away" % _names(by)
	var undo := []
	for n in by:
		if _is_whole(n, by[n]):
			undo.append(_return_of(n))
			_take_away(n)
		else:
			var g: Dictionary = battle._groups[n]
			if by[n].any(func(u): return battle._people.find_key(u) != null):
				return _no("Somebody with a name is among them. Take away the whole group, or leave them.")
			# They come back as a group of their own, joined to the old one.
			var some: Dictionary = {"a": "place", "side": g.side, "at": [0.0, 0.0], "owner": g.owner if g.owner != "" else "story", "name": mode.new_name()}
			var was: Dictionary = hand.what_is_left(by[n], {}, _type_name)
			some["was"] = was
			some["units"] = words_for(was)
			some["at"] = (was.men + was.vehicles)[0].at
			undo.append(some)
			undo.append({"a": "join", "who": [n, some.name]})
			hand.remove(by[n])
			_leave(g, by[n])
	return _yes(text, undo)


# The whole group, and its entry if the host made it and nothing in the story names it.
func _take_away(n: String) -> void:
	hand.let_strangers_out(_of(n))
	mode.story.do([{"remove": n}])
	if n.begins_with(OURS):
		mode.story.take_out("groups", n)


# These no longer belong to a group. That isn't a loss.
func _leave(g: Dictionary, units: Array) -> void:
	for u in units:
		var list: Array = g.men if u in g.men else g.vehicles
		list.erase(u)
	g.men_at_start = maxi(0, g.men_at_start - battle._count(units.filter(func(u): return is_instance_valid(u))))
	g.vehicles_at_start = maxi(g.vehicles.size(), g.vehicles_at_start - units.filter(func(u): return is_instance_valid(u) and not field.is_man(u)).size())


# --- Take apart, put together ------------------------------------------------------------------

func act_split(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	if by.size() != 1:
		return _no("Choose some of one group.")
	var old: String = by.keys()[0]
	var some: Array = by[old]
	if _is_whole(old, some):
		return _no("That is the whole group.")
	if some.any(func(u): return battle._people.find_key(u) != null):
		return _no("Somebody with a name is among them, and stays with this group.")
	var g: Dictionary = battle._groups[old]
	var n: String = a.get("name", mode.new_name())
	var middle: Vector3 = field.average(some)
	var entry := {"side": g.side, "units": words_for(hand.what_is_left(some, {}, _type_name)), "at": [snappedf(middle.x, 0.1), snappedf(middle.z, 0.1)], "waits": true,
		"owner": g.owner if g.owner != "" else "story"}
	for x in ["players", "seat"]:
		if battle.scenario().groups[old].has(x):
			entry[x] = battle.scenario().groups[old][x]
	var why := _send(n, entry, func(new: Dictionary) -> void: _move_over(some, g, new))
	if why != "":
		return _no(why)
	if g.owner == "ai":
		battle._give_to_ai(old, g.aim)
	return _yes("%s is a group of its own now" % ("1 man" if some.size() == 1 and field.is_man(some[0]) else title(entry.units)), [{"a": "join", "who": [old, n]}], [n])


func act_join(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var names := []
	for n in _by_group(a.who):
		names.append(n)
	names.sort_custom(func(x, y): return a.who.find(x) < a.who.find(y))
	if names.size() < 2:
		return _no("Choose at least two groups.")
	var first: Dictionary = battle._groups[names[0]]
	for n in names.slice(1):
		if battle._groups[n].side != first.side:
			return _no("They are on different sides.")
		if not battle.scenario().groups[n].get("people", []).is_empty():
			return _no("Somebody with a name leads their own group. Choose that one first.")
	var undo := []
	for n in names.slice(1):
		undo.append({"a": "split", "name": n, "who": _of(n).map(func(u): return hand.number(u))})
		_move_over(battle._units(n).duplicate(), battle._groups[n], first)
		for u in battle._units(names[0]):
			if is_instance_valid(u):
				u.set_meta(&"scenario_group", names[0])
		_take_away(n)
	if first.owner == "ai":
		battle._give_to_ai(names[0], first.aim)
	else:
		_go_on(names[0], true)
	return _yes("%d groups are one now" % names.size(), undo, [names[0]])


# From one group into another, with squads of their own.
func _move_over(units: Array, from: Dictionary, to: Dictionary) -> void:
	var here: Array = field.there(units)
	var had := [from.men_at_start, from.vehicles_at_start]
	_leave(from, units)
	to.men_at_start += had[0] - from.men_at_start
	to.vehicles_at_start += had[1] - from.vehicles_at_start
	for u in here:
		(to.men if field.is_man(u) else to.vehicles).append(u)
	hand.own_squad(here.filter(field.is_man), to.team)
