extends RefCounted
## Gods Eye View: what the host does to units in a running battle. Place, set down, turn, copy, heal, take away, take apart.
## Each `act_` function gets an action (actions.gd) and gives the answer from docs/gods-eye.md: `ok` with `made`, `undo` and
## `text`, or `why` in words for the host. `undo` is a list of ordinary actions.
## A placed unit is a group of the running scenario like any other, and the story engine sends it onto the field.

## Men and vehicles on the whole field. From the first number on the host gets a warning, at the second it ends.
const LIMITS := {"men": [300, 600], "vehicles": [30, 60]}
const OURS := "eye_"               # how the names of everything begin that the host made
const NO_STORY := "The part that changes the running story is missing."
const LATER := &"scenario_later"  # on somebody who came for a fallen one
const FAR_FROM_IT := 250.0         # metres to the nearest enemy, from which a group isn't in any fight
const CARRIERS := ["truck", "apc", "ifv"]
const A_LOAD := 8                  # men in one of these, a little less than the largest hold
const SAFE_WAY_IN := 250.0         # metres between the enemy and where reinforcements come in
const MOST_AT_ONCE := 60          # men in one click. More would stop the picture for a moment
const AWAY := 60.0                # metres. Who is set down farther from the rest of their group would only walk back to it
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

var _mentions                     # edit/mentions.gd
var _afterwards := {}             # group that rides in -> the host's orders for the time after it
var _joined := {}                 # group that went into another -> its "units" until then
var _named_in = null              # the mission that `_named_ones` was made from
var _named_ones := {}             # "groups.x" -> true: something in it names them
var _units_then := {}             # the same for one that had been set apart from that group before
var _guessed := {}                # titles of groups that were there before us
var _numbers := {}                # group -> [side and title, its number among those of the same name]
var _follows := {}                # person -> true: a leader in a group that another one leads
var _rides := {}                  # vehicles somebody rides in with -> [their group, who gets them in the end]
var _took_from := {}              # sides from which the host took somebody away -> when it was last asked whether they still get others
var _split_off := {}              # group that was made out of a part of another -> that one


func setup(mode_) -> void:
	mode = mode_
	battle = mode.battle
	field = battle.field
	hand = battle.load_part.call("game/hand_of_host.gd").new()
	hand.setup(field, battle.types, battle.land.ground_at)
	battle.before_going = func(units: Array) -> void:
		if hand.missing().is_empty():
			hand.let_strangers_out(units)
	battle.brings = _may_yet_come


# A side with nobody left has lost after ten seconds. If the host took them away, that waits until the host goes down again:
# often others are to come in their place. The engine asks only while nobody is left.
func _may_yet_come(side: String) -> bool:
	if not (mode.is_open() if mode.get("desk") == null else mode.desk.anyone()):
		_took_from.clear()
	if not _took_from.has(side):
		return false
	if battle.time() - _took_from[side] > 5.0:
		var message := {"m": "note", "text": "The players have nobody left. Place somebody for them before you go back, or they lose"}
		if mode.get("desk") == null:
			mode.told.emit(message)
		else:
			mode.desk.note_all(message)
	_took_from[side] = battle.time()
	return true


## Whether something in the mission names this group: a goal, a trigger, a talk. Then its loss may change the story.
func is_needed(n: String) -> bool:
	if _mentions == null:
		_mentions = battle.load_part.call("edit/mentions.gd").new()
		var data = battle.load_part.call("format/map_data.gd").new()
		data.setup(battle.words_list)
		_mentions.setup(battle.words_list, data)
	# Going through the whole mission takes a while, and the screen asks about many groups.
	var state = mode.story.state() if mode.story != null else null
	if state == null or not is_same(state, _named_in):
		_named_in = state
		_named_ones = {}
		for m in _mentions.of(battle.scenario()):
			_named_ones[m.to] = true
	return _named_ones.has("groups." + n)


## What this version of the game lacks for it. Empty is good.
func missing() -> Array:
	return hand.missing()


## A new battle has begun.
func begin() -> void:
	_took_from = {}
	_named_in = null
	_rides = {}
	_afterwards = {}
	_joined = {}
	_follows = {}
	_units_then = {}
	_guessed = {}
	_numbers = {}
	_split_off = {}
	hand.begin()


## What a save of this battle has to remember. What only undo needs isn't in it, because steps back aren't kept.
func save() -> Dictionary:
	return {"guessed": _guessed, "follows": _follows, "rides": _rides, "split_off": _split_off, "afterwards": _afterwards}.duplicate(true)


# From a file, so only what has the right shape counts.
func load_state(saved: Dictionary) -> void:
	begin()
	var groups: Dictionary = battle.scenario().get("groups", {})
	var of := func(part: String) -> Dictionary: return saved[part] if saved.get(part) is Dictionary else {}
	var titles: Dictionary = of.call("guessed")
	for n in titles:
		if groups.has(n) and titles[n] is String:
			_guessed[n] = titles[n].left(80)
	for p in of.call("follows"):
		if battle.scenario().get("people", {}).has(p):
			_follows[p] = true
	var parts: Dictionary = of.call("split_off")
	for n in parts:
		if groups.has(n) and parts[n] is String and groups.has(parts[n]):
			_split_off[n] = parts[n]
	var rides: Dictionary = of.call("rides")
	for n in rides:
		if groups.has(n) and rides[n] is Array and rides[n].size() == 2 and rides[n][0] is String and groups.has(rides[n][0]) and rides[n][1] in ["player", "ai", "story"]:
			_rides[n] = rides[n].duplicate()
	var later: Dictionary = of.call("afterwards")
	for n in later:
		if groups.has(n) and later[n] is Array and later[n].all(func(x): return x is Dictionary and x.get("a") == "order" and mode.is_action(x)):
			_afterwards[n] = later[n].slice(0, mode.control.MOST_IN_QUEUE).map(func(x): return x.merged({"who": [n]}, true))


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
	var out := {}
	var single := {}
	for n in who:
		if str(n).begins_with("#"):
			single[hand.newest(str(n))] = true
		for u in _of(str(n)):
			out[u] = true
	if not single.is_empty():
		for n in battle._groups:
			for u in _of(n):
				if single.has(hand.number(u)):
					out[u] = true
	return out.keys()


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
		var one := _unit(n)
		out.append({"unit": n, "title": title_of(n), "men": 0 if one.get("vehicle", false) else int(one.get("men", 0)), "vehicle": one.get("vehicle", false), "type": true,
			"off": "This version of Defilade has changed, so own unit types can't be made." if lost else ""})
	return out


func sets() -> Array:
	return SETS.keys().map(func(n): return {"title": n, "units": SETS[n]})


# What the word stands for: "says", "men", "vehicle". Empty if there is no such unit.
func _unit(word: String) -> Dictionary:
	var type: Dictionary = battle.scenario().get("unit_types", {}).get(word, {})
	return type if not type.is_empty() else battle.words_list.get("units", {}).get(word, {})


## What a unit is called, in words for people.
func title_of(unit: String) -> String:
	return battle.words(_unit(unit).get("says", unit))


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
		var base := _unit(word)
		if base.is_empty() or number != "" and (not number.is_valid_int() or int(number) < 1 or int(number) > 100):
			return {"why": "There is no unit called \"%s\"." % str(unit).left(40)}
		if base.get("vehicle", false):
			out.vehicles += maxi(1, int(number))
		else:
			out.men += int(number) if number != "" else int(base.get("men", 0))
	return out


# As a scenario has to spell it: vehicles one by one, and at most 40 men to a word.
func _spelled(units: Array) -> Array:
	var out := []
	for unit in units:
		var word := str(unit).get_slice(":", 0)
		var number := int(str(unit).get_slice(":", 1)) if ":" in str(unit) else 0
		if _unit(word).get("vehicle", false):
			for i in maxi(1, number):
				out.append(word)
			continue
		while number > 40:
			out.append("%s:40" % word)
			number -= 40
		out.append("%s:%d" % [word, number] if number > 0 else word)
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


## Whom nobody would miss when the battle gets heavy: {"who": [groups, the farthest from any enemy first], "men", "vehicles"}. They
## are far from every fight, have nothing to do, aren't led by a player and can't be seen by one, and nothing in the mission
## names them. It only proposes. An ordinary `remove` with these names takes them away, and undo brings them back.
func idle() -> Dictionary:
	var out := {"who": [], "men": 0, "vehicles": 0}
	var there := {}
	for n in battle._groups:
		var on: Array = field.able(battle._units(n))
		if not on.is_empty():
			there[n] = field.average(on)
	var players := []
	for n in there:
		if _is_a_players(n):
			players.append_array(battle._groups[n].men + battle._groups[n].vehicles)
	var far := {}
	for n in there:
		var g: Dictionary = battle._groups[n]
		# What the mission leads itself has a reason, even if nobody can tell it from outside.
		if _is_a_players(n) or g.owner == "story" and not n.begins_with(OURS) or battle._orders.has(n) or _rides_along(n) or not _named(n).is_empty():
			continue
		if mode.control != null and not mode.control.about(n).get("queue", []).is_empty():
			continue
		var near := INF
		for other in there:
			if battle._groups[other].side != g.side:
				near = minf(near, there[other].distance_to(there[n]))
		if near >= FAR_FROM_IT and not is_needed(n) and not hand.seen_from(players, there[n]):
			far[n] = near
	out.who = far.keys()
	out.who.sort_custom(func(a, b): return far[a] > far[b])
	for n in out.who:
		for u in _of(n):
			out["men" if field.is_man(u) else "vehicles"] += 1
	return out


func _is_a_players(n: String) -> bool:
	return battle._groups[n].owner == "player" or mode.control != null and mode.control.about(n).get("players", false) == true


# Whether men of this group sit in a vehicle of another one, or the other way round.
func _rides_along(n: String) -> bool:
	return _of(n).any(func(u):
		if field.is_man(u):
			return is_instance_valid(u.carrier) and str(u.carrier.get_meta(&"scenario_group", "")) != n
		return field.riders(u).any(func(m): return str(m.get_meta(&"scenario_group", "")) != n))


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
	var out := {"units": e.get("units", []), "title": _title_of_group(n), "hurt": hurt}
	# Only while the player looks through the game's own camera. In the view from above nobody is hidden.
	var skills := on.map(func(u): return battle.types.skill_of(u))
	out["skill"] = skills[0] if skills.count(skills[0]) == skills.size() else ""
	var nobodies := on.filter(func(u): return battle._people.find_key(u) == null)       # what the story says about the others stays
	out["safe"] = not nobodies.is_empty() and nobodies.all(hand.is_safe)
	if not _rides.is_empty() and rides_in(n):
		for cars in _rides:
			if _rides[cars][0] == n:            # the host sees and chooses who gets them, not that the story drives them
				out.merge({"owner": _rides[cars][1], "players": _rides[cars][1] == "player"})
	out["people"] = {}
	for n_ in e.get("people", []):
		if on.has(battle._people.get(n_)):
			out.people[hand.number(battle._people[n_])] = battle.words(battle.scenario().people[n_].get("name", ""))
	if field.has_fog() and on[0].team != field.own_team():
		out["seen"] = on.any(field.is_shown)
	return out


## "#412" -> its group, for everybody on the field.
func numbers_now() -> Dictionary:
	var out := {}
	for n in battle._groups:
		for u in _of(n):
			out[hand.number(u)] = n
	return out


## What the host reads for a group, everywhere.
func called(n: String) -> String:
	return _title_of_group(n) if battle.scenario().groups.has(n) else n


func _title_of_group(n: String) -> String:
	var e: Dictionary = battle.scenario().groups[n]
	if e.has("name"):
		return _numbered(n, e, battle.words(e.name))
	if not e.get("units", []).is_empty():
		return _numbered(n, e, title(e.units))
	# They were there before us, so it's worked out from who is there, once.
	if not _guessed.has(n) and not _of(n).is_empty():
		_guessed[n] = title(words_for(hand.what_is_left(_of(n), {}, _type_name)))
	return _numbered(n, e, _guessed[n]) if _guessed.has(n) else title([])


# The second machine gun team of a side is "Machine gun team 2", so that the host can tell them apart in lists and messages.
# A number stays with its group, also when the first one is gone.
func _numbered(n: String, e: Dictionary, says: String) -> String:
	var same := "%s %s" % [e.get("side", ""), says]
	if not _numbers.has(n) or _numbers[n][0] != same:
		var most := 0
		for other in _numbers:
			if other != n and _numbers[other][0] == same:
				most = maxi(most, _numbers[other][1])
		_numbers[n] = [same, most + 1]
	if _numbers[n][1] == 1:
		return says
	# "Rifle squad and 3 more 2" and "Alpha 1 2" would be riddles.
	return ("%s (%d)" if " and " in says or says.right(1).is_valid_int() else "%s %d") % [says, _numbers[n][1]]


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
	var entry := {"side": side, "units": _spelled(a.units), "at": spot.at, "waits": true, "owner": a.get("owner", _owner_for(side))}
	if entry.owner == "player" and battle.scenario().sides[side].get("led_by") != "players":
		entry.owner = _owner_for(side)          # nobody plays there
	for x in ["facing", "players"]:
		if a.get(x) != null:
			entry[x] = a[x]
	if not entry.has("facing"):
		var enemy := _nearest_enemy(side, Vector3(spot.at[0], 0.0, spot.at[1]))
		if enemy != Vector3.INF:
			entry["facing"] = roundi(fposmod(rad_to_deg(atan2(enemy.x - spot.at[0], spot.at[1] - enemy.z)), 360.0)) % 360
	if mode.control != null and battle.scenario().sides[side].get("led_by") == "players" and not a.has("players"):
		entry["players"] = true
	if a.get("order") is Dictionary:
		entry["order"] = a.order
	_seat(entry, str(a.get("seat", "")))
	var why := _send(name_, entry)
	if why != "":
		return _no(why)
	var text := "%s placed" % called(name_) + _short(n.men + n.vehicles, name_)
	var slow := _too_many({"men": 1, "vehicles": 1}, true)
	return _yes(text + (". " + slow if slow != "" else ""), [{"a": "remove", "who": [name_]}], [name_])


## Reinforcements that don't appear out of thin air: they ride in from the edge of the map, get out at the place and are led
## like the others of their side from then on. The vehicles drive back and are gone, or `stay`. `by`: a word for a vehicle.
## `from`: where they come in. Without it, the nearest edge that is far from every enemy. `gone` is only for undo: the two
## groups. While they are on their way, redo lets them come once more. Later they are groups like all others.
func act_arrive(a: Dictionary) -> Dictionary:
	if a.has("gone"):
		if not (rides_in(a.gone[0]) if a.gone.size() == 1 else things(a.gone).any(func(u): return field.is_man(u) and is_instance_valid(u.carrier))) or battle._groups.get(a.gone[0], {}).get("owner") != "story":
			return act_remove({"a": "remove", "who": a.gone})
		var again := a.duplicate(true)
		again.erase("gone")
		again["names"] = a.gone            # what the host did with them afterwards names them
		again["were"] = (_of(a.gone[0]) + (_of(a.gone[1]) if a.gone.size() > 1 else [])).map(hand.number)
		battle.engine().live_forget(a.gone[-1])
		_take_away(a.gone.filter(func(n): return not _of(n).is_empty()))
		return _yes("They don't come", [again])
	var side := str(a.side)
	if not battle.scenario().sides.has(side):
		return _no("This battle has no such side.")
	var by := str(a.get("by", "truck"))
	if not by in CARRIERS:
		return _no("They can come by %s." % ", ".join(CARRIERS))
	var n := count(a.units)
	if n.has("why"):
		return _no(n.why)
	if n.vehicles > 0 and n.men > 0:
		return _no("Men and vehicles come one after the other, not as one group.")
	var alone: bool = n.vehicles > 0         # nobody has to be brought: they drive in themselves
	if n.men > MOST_AT_ONCE:
		return _no("At most %d men can come at once." % MOST_AT_ONCE)
	var cars := []
	cars.resize(ceili(n.men / float(A_LOAD)))
	cars.fill(by)
	if alone:
		cars = _spelled(a.units)
	var why := _too_many({"men": n.men, "vehicles": maxi(cars.size(), n.vehicles)})
	if why != "":
		return _no(why)
	var goal := fits(cars, side, a.at)
	if not goal.ok:
		return goal
	var aim := Vector3(goal.at[0], 0.0, goal.at[1])
	var start: Vector3 = field.open_near(Vector3(a.from[0], 0.0, a.from[1]), 4.0) if a.has("from") else _way_in(side, aim)
	if not field.is_open_ground(start, 4.0):
		return _no("There is no room where they would come in.")
	var from := [snappedf(start.x, 0.1), snappedf(start.z, 0.1)]
	var looks := roundi(fposmod(rad_to_deg(atan2(aim.x - start.x, start.z - aim.z)), 360.0)) % 360
	var owner: String = a.get("owner", _owner_for(side))
	var names: Array = a.names if a.get("names", []).size() == (1 if alone else 2) else [mode.new_name()] if alone else [mode.new_name(), mode.new_name()]
	if names.any(func(x): return battle.scenario().groups.has(x) and not _of(x).is_empty()):
		return _no("They are on the field already.")
	var men_name: String = names[0]
	var cars_name: String = names[-1]
	var car := {"side": side, "units": cars, "at": from, "facing": looks, "waits": true, "owner": owner}
	var men := {"side": side, "units": _spelled(a.units), "at": from, "facing": looks, "rides": cars_name, "waits": true, "owner": owner}
	for entry in [car, men] if not alone else [car]:
		_seat(entry, str(a.get("seat", "")))
		entry["owner"] = "story"             # nobody else drives them until they are there
	why = _send(cars_name, car)
	if why == "" and not alone:
		why = _send(men_name, men)
		if why != "":
			_take_away([cars_name])
	if why != "":
		return _no(why)
	var here := _of(men_name) + (_of(cars_name) if not alone else [])
	for i in mini(here.size(), a.get("were", []).size()):
		hand.is_now(a.were[i], here[i])
	var steps := arrival(cars_name, men_name, goal.at, from, owner, a.get("stay", false), 5 + 5 * cars.size())     # not 30 m from there
	if alone:
		steps = [steps[0], {"owner": cars_name, "to": owner}]
	_rides[cars_name] = [men_name, owner]
	mode.story.do(steps)
	var far := roundi(start.distance_to(aim) / 10.0) * 10
	if alone:
		var there := _yes("%s on the way, %d m to go" % [title(a.units), far], [a.merged({"gone": names})], names)
		there["steps"] = steps
		return there
	var on_foot: int = field.on_foot(_of(men_name)).size()
	var answer := _yes("%s on the way by %s, %d m to go" % [title(a.units), title(cars), far] + (". %d found no seat and follow on foot" % on_foot if on_foot > 0 else ""), [a.merged({"gone": [men_name, cars_name]})], [men_name, cars_name])
	answer["steps"] = steps            # for a kept scenario
	return answer


## Somebody else decides now about these, who may still be riding in: the ride ends, they stop, and whoever would have got them
## in the end leads them. Gives what `ride_on` needs if nothing comes of it.
func take_over(who: Array) -> Array:
	if mode.story == null or battle.engine() == null:
		return []
	var out := []
	var names: Array = _by_group(who).keys()
	for x in battle.engine().live_under_way():
		var left: Array = x[0].slice(x[1])
		var cars: String = _first(left, func(step): return str(step.get("order", "")), func(n): return _rides.has(n))
		if cars == "":
			continue
		var men: String = _rides[cars][0]
		var to: String = _rides[cars][1]
		var ride: bool = left.any(func(step): return step.get("owner") == men)       # afterwards they have nothing to do with it any more
		if not (cars in names or ride and men in names):
			continue
		var there: Array = ([men, cars] if ride and men != cars else [cars]).filter(func(n): return not field.able(_of(n)).is_empty())
		battle.engine().live_forget(cars)
		var whose := {}                      # which player's, if the host said it on their way
		for step in left:
			if step.has("owner") and step.has("seat"):
				whose = {"seat": step.seat}
		mode.story.do(there.map(func(n): return {"order": n, "do": "stop"}) + there.map(func(n): return {"owner": n, "to": to}.merged(whose)))
		out.append([there, left, _afterwards.get(men, []), {"cars": cars, "there": there, "left": left.size(), "to": to}.merged(whose)])
		_afterwards.erase(men)
	return out


static func _first(list: Array, what: Callable, good: Callable) -> String:
	for x in list:
		if good.call(what.call(x)):
			return what.call(x)
	return ""


## For the others: whether this group is still on its way in.
func rides_in(n: String) -> bool:
	return _still_rides(n)


# Whether this group sits in vehicles that bring it in, or is just getting out.
func _still_rides(n: String) -> bool:
	if not _rides.values().any(func(x): return x[0] == n):
		return false
	return battle.engine().live_under_way().any(func(x): return x[0].slice(x[1]).any(func(step): return step.get("owner") == n))


## Whether these are the vehicles of such a ride, on their way there or back. An order of somebody keeps them here.
func is_taxi(n: String) -> bool:
	return _rides.has(n) and battle.engine() != null and battle.engine().live_under_way().any(func(x): return x[0].slice(x[1]).any(func(step): return n in [step.get("remove"), step.get("owner")]))


## What the host reads about somebody who rides in, or about the vehicles that bring them. "" for everybody else.
func about_the_ride(n: String) -> String:
	for cars in _rides:
		if n == _rides[cars][0] and rides_in(n):
			return ("Rides in. " if n != cars else "Drives in. ") + {"player": "Then a player leads it", "ai": "Then the AI leads it"}.get(_rides[cars][1], "Then it waits for you")
		if n == cars:
			for x in battle.engine().live_under_way():
				var left: Array = x[0].slice(x[1])
				if left.any(func(step): return step.get("remove") == n):
					return "Brings them in and drives away. An order keeps it here" if rides_in(_rides[cars][0]) else "Drives away. An order keeps it here"
				if left.any(func(step): return step.get("owner") == n):
					return "Brings them in and stays"
	return ""


## Who gets this group once it has ridden in, or gets the men whom these vehicles bring. "" if nobody rides.
func rides_for(n: String) -> String:
	for cars in _rides:
		if n in [cars, _rides[cars][0]] and _still_rides(_rides[cars][0]):
			return _rides[cars][1]
	return ""


## What the host has told a group for the time after its ride, as actions.
func told_for_later(n: String) -> Array:
	return _afterwards.get(n, [])


## If only some of these ride in: [the same for them, the same for the others], or [] if there is nothing to take apart. The vehicles
## go on with their men. An order for right now is the same for everybody.
func apart(a: Dictionary) -> Array:
	if _rides.is_empty() or a.a == "order" and a.get("queue") != true:
		return []
	var by := _by_group(a.who)
	var inside: Array = by.keys().filter(func(n): return _is_whole(n, by[n]) and rides_in(n))
	var with_them: Array = inside + _rides.keys().filter(func(cars): return _rides[cars][0] in inside)
	var others: Array = a.who.filter(func(w): return not _by_group([w]).keys().any(func(n): return n in with_them))
	if inside.is_empty() or inside.size() == by.size():
		return []
	return [a.merged({"who": inside}, true)] + ([a.merged({"who": others}, true)] if not others.is_empty() else [])


## Orders behind the others, for groups that still ride in: they wait until everybody is out, and the ride goes on. null if this
## action is about something else.
func after_the_ride(a: Dictionary):
	var by := _by_group(a.who)
	if _rides.is_empty() or by.is_empty() or by.keys().any(func(n): return not _is_whole(n, by[n]) or not _still_rides(n)):
		return null
	if a.a in ["own", "players"]:
		return _led_later(a, by)
	var undo := []
	if a.a == "clear_queue":
		for n in by:
			undo.append_array(told_for_later(n))
			_afterwards.erase(n)
		return _yes("%s: nothing more after the ride" % _names(by), undo) if not undo.is_empty() else _no("Nothing was waiting behind their orders.")
	if a.a == "unqueue":
		for n in by:
			var waiting: Array = told_for_later(n).duplicate()
			var at := waiting.size() - 1 - maxi(int(a.behind), 0)
			if at >= 0 and not a.has("back"):
				undo.append({"a": "clear_queue", "who": [n]})
				undo.append_array(waiting)
				waiting.remove_at(at)
				_afterwards[n] = waiting
		return _yes("%s: won't do that any more" % _names(by), undo) if not undo.is_empty() else _no("That order isn't waiting any more.")
	if a.get("queue") != true:
		return null
	var order: Dictionary = mode.control._order_in(a)
	if order.has("why"):
		return _no(order.why)
	if order["do"] != "wait" and not battle.words_list.orders.has(order["do"]):
		return _no("There is no such order.")
	for n in by:
		if told_for_later(n).size() >= mode.control.MOST_IN_QUEUE:
			return _no("\"%s\" already has %d orders waiting." % [called(n), told_for_later(n).size()])
	for n in by:
		undo.append({"a": "clear_queue", "who": [n]})
		undo.append_array(told_for_later(n))
		_afterwards[n] = told_for_later(n) + [a.merged({"who": [n]}, true)]
	return _yes("%s: %s, once they are out" % [_names(by), mode.control._in_words(order, false)], undo)


# Who gets them in the end. Whoever is told so on their way needn't get out for it. Only freezing means now.
func _led_later(a: Dictionary, by: Dictionary):
	var to: String = str(a.get("owner", "")) if a.a == "own" else "player" if a.get("on") == true else "story" if a.get("on") == false else ""
	var seat := str(a.get("seat", ""))
	if not to in ["player", "ai", "story"] or a.has("order") or a.get("lend") == true or seat != "" and (to != "player" or not battle.scenario().get("seats", {}).has(seat)) \
			or to == "player" and by.keys().any(func(n): return not mode.control._is_led_by_people(battle._groups[n].side)):
		return null
	var undo := []
	var ended := []
	for cars in _rides:
		var n: String = _rides[cars][0]
		if not by.has(n) or _rides[cars][1] == to and seat == "":
			continue
		undo.append({"a": "own", "who": [n], "owner": _rides[cars][1]})
		# Neither somebody's nor everybody's in the scenario, because it was brought for the story or the AI. So it becomes somebody's.
		var entry: Dictionary = battle.scenario().groups[n]
		var whose := seat if seat != "" or to != "player" or entry.has("seat") or entry.get("players", false) else seat_for(entry.side)
		var with := {"seat": whose} if whose != "" else {}
		ended.append({"cars": cars, "men": n, "later": to}.merged(with))
		_rides[cars][1] = to
		battle.engine().live_change_now(cars, func(step): return step if not step.get("owner") in [n, cars] else {"owner": step.owner, "to": to}.merged(with))
	var answer := _yes("%s: %s, once they are out" % [_names(by), {"player": "led by a player", "ai": "led by the AI", "story": "wait for you"}[to]] if not undo.is_empty() else "", undo)
	answer["ended"] = ended                  # for a kept scenario
	return answer


func tick() -> void:
	for n in _afterwards.keys():
		if not _still_rides(n):
			var all: Array = _afterwards[n]
			_afterwards.erase(n)
			# The first one at once: they are out, and whoever leads them now wouldn't wait for it.
			for i in all.size() if not field.able(_of(n)).is_empty() else 0:
				mode.control.act_order(all[i].merged({"queue": i > 0}, true))


func ride_on(rides: Array) -> void:
	for x in rides:
		mode.story.do(x[0].map(func(n): return {"owner": n, "to": "story"}) + x[1])
		if not x[2].is_empty():
			_afterwards[x[2][0].who[0]] = x[2]


## What they do on the way, as steps of a trigger.
static func arrival(cars: String, men: String, at: Array, from: Array, owner: String, stay: bool, near := 10) -> Array:
	var out := [{"order": cars, "do": "move", "place": at + [near], "and_wait": true}, {"order": men, "do": "unload", "and_wait": true, "give_up": "0:20"},
		{"order": men, "do": "move", "place": at}, {"owner": men, "to": owner}]
	return out + ([{"owner": cars, "to": owner}] if stay else [{"order": cars, "do": "move", "place": from, "and_wait": true}, {"remove": cars}])


# The nearest place at the edge that is far from every enemy, or the farthest from them if there is none.
func _way_in(side: String, to: Vector3) -> Vector3:
	var enemies := []
	for n in battle._groups:
		if battle._groups[n].side != side and not field.able(battle._units(n)).is_empty():
			enemies.append(field.average(field.able(battle._units(n))))
	var best := [-INF, to]
	for i in 32:
		var there: Vector3 = field.inside(to + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 32.0) * 100000.0)
		if there.distance_to(to) > 90000.0:             # a map without an edge
			there = to + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 32.0) * 400.0
		if not field.is_open_ground(there, 4.0):
			continue
		var danger: float = enemies.reduce(func(least: float, e: Vector3) -> float: return minf(least, e.distance_to(there)), INF)
		var worth: float = -there.distance_to(to) + minf(danger - SAFE_WAY_IN, 0.0) * 10.0
		if worth > best[0]:
			best = [worth, there]
	return best[1]


func _nearest_enemy(side: String, at: Vector3) -> Vector3:
	var best := Vector3.INF
	for n in battle._groups:
		var on: Array = field.able(battle._units(n)) if battle._groups[n].side != side else []
		if not on.is_empty():
			var there: Vector3 = field.average(on)
			if best == Vector3.INF or there.distance_squared_to(at) < best.distance_squared_to(at):
				best = there
	return best


## Whether somebody of another side who can fight is nearer than this.
func enemy_within(side: String, at: Vector3, metres: float) -> bool:
	return battle._groups.keys().any(func(n): return battle._groups[n].side != side and field.able(battle._units(n)).any(func(u): return Vector2(u.global_position.x - at.x, u.global_position.z - at.z).length() < metres))


## How healthy everybody is and what they have left to fire, to see whether somebody has been in a fight: {number: [...]}.
## A vehicle says when it last fired. `hulls`: vehicles, too. What an update took away is null, before and after.
func marks(who: Array, hulls: bool) -> Dictionary:
	var out := {}
	for u in things(who):
		if field.is_man(u):
			out[hand.number(u)] = [snappedf(hand.health(u), 0.001), battle.supplies.rounds(u), u.get("rockets"), u.get("grenades"), u.get("smokes")]
		elif hulls:
			out[hand.number(u)] = [snappedf(hand.health(u), 0.001), u.get("fired_at")]
	return out


# Who leads a new group if the host doesn't say: whoever leads the others of its side.
func _owner_for(side: String) -> String:
	match battle.scenario().sides[side].get("led_by"):
		"ai":
			return "ai"
		"players" when battle.scenario().get("seats", {}).values().any(func(x): return x.get("side", "") == side):
			return "player"
	return "story"


# Where a scenario has seats, the player's groups belong to one of them.
func _seat(entry: Dictionary, wanted: String) -> void:
	var seat := seat_for(entry.side, wanted) if entry.owner == "player" else ""
	if seat != "":
		entry["seat"] = seat


## Whose a group of this side becomes: the player's that is wanted, or else the own one of whoever does this, or somebody's on that side. "" for nobody's.
func seat_for(side: String, wanted := "") -> String:
	var seats: Dictionary = battle.scenario().get("seats", {})
	var own: String = str(battle._start.get("seat", "")) if mode.get("desk") == null else mode.desk.seat_of(mode.desk.acting)
	for n in [wanted, own, str(battle._start.get("seat", ""))] + battle._start.get("others", []) + seats.keys():
		if seats.has(n) and seats[n].get("side", "") == side:
			return n
	return ""


# "" or why not. Afterwards they are on the field, or nothing is left of the try.
func _send(n: String, entry: Dictionary, by_hand := Callable()) -> String:
	if mode.story == null:
		return NO_STORY
	var why: String = mode.story.add("groups", n, entry)
	if why != "":
		return why
	if by_hand.is_valid():
		battle.brought[n] = by_hand
	var wrong: String = mode.story.do([{"send": n}])
	battle.brought.erase(n)
	if wrong == "" and _of(n).is_empty():
		wrong = "Nobody found room there."
	if wrong != "" and n.begins_with(OURS):
		mode.story.take_out("groups", n)
	return wrong


# Someone who was taken away, as they were. `was` comes from `_left_of`.
func _bring_back(a: Dictionary) -> Dictionary:
	var n: String = a.name
	if not _of(n).is_empty():
		return _no("They are on the field already.")
	var why := _too_many({"men": a.was.men.size(), "vehicles": a.was.vehicles.size()})
	if why != "":
		return {"ok": false, "why": why, "later": true}
	var entry: Dictionary = mode.story.scenario().get("groups", {}).get(n, {}).duplicate(true)
	entry.erase("order")          # that was for the first time they came
	entry.erase("rides")
	entry.merge({"side": a.side, "units": _spelled(a.units), "at": a.at, "waits": true, "owner": a.get("owner", "story")}, true)
	if a.has("players"):
		entry["players"] = a.players
	if a.has("people"):
		entry["people"] = a.people
	_seat(entry, str(a.get("seat", "")))
	why = _send(n, entry, func(g: Dictionary) -> void:
		for x in hand.bring_back(a.was, g.team, battle.scenario().get("unit_types", {})):
			(g.men if field.is_man(x[0]) else g.vehicles).append(x[0])
			if x[1].has("person"):
				battle._people[x[1].person] = x[0]
				battle.people.enter(x[1].person)
				if x[1].has("skill"):              # the host may have changed what the mission says
					battle.types.set_skill(x[0], x[1].skill)
		var least := [battle._count(field.able(g.men + g.vehicles)), g.vehicles.size()]
		g.men_at_start = maxi(least[0], int(a.was.get("start", [0, 0])[0]))
		g.vehicles_at_start = maxi(least[1], int(a.was.get("start", [0, 0])[1])))
	if why != "":
		return {"ok": false, "why": why, "later": true}
	return _yes("%s back on the field" % title(a.units) + _short(a.was.men.size() + a.was.vehicles.size(), n), [{"a": "remove", "who": [n]}], [n])


# What the host reads if the game had no room for some of them.
func _short(wanted: int, n: String) -> String:
	return ", but not all of them found room" if _of(n).size() < wanted else ""


# The action that brings a group back.
func _return_of(n: String) -> Dictionary:
	var g: Dictionary = battle._groups[n]
	var was: Dictionary = hand.what_is_left(_of(n), battle._people, _type_name)
	was["start"] = [g.men_at_start, g.vehicles_at_start]
	var middle: Vector3 = field.average(_of(n))
	var out := {"a": "place", "name": n, "side": g.side, "units": battle.scenario().groups[n].get("units", []), "at": [snappedf(middle.x, 0.1), snappedf(middle.z, 0.1)],
		"owner": g.owner if g.owner != "" else "story", "was": was}
	if out.units.is_empty():          # they were there before us
		out.units = words_for(was)
	if battle.scenario().groups[n].has("players"):
		out["players"] = battle.scenario().groups[n].players
	if not _named(n).is_empty():
		out["people"] = _named(n)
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
	var short := ""
	for n in by:
		var away: Vector3 = (field.average(by[n]) - middle).limit_length(APART)
		var entry: Dictionary = battle.scenario().groups[n]
		var at := [to.x + away.x, to.z + away.z]
		var one := {"a": "place", "side": battle._groups[n].side, "units": entry.get("units", []), "at": at, "owner": battle._groups[n].owner, "facing": roundi(hand.facing_of(by[n]))}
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
		var men_and_more: Dictionary = count(one.units)
		if short == "":
			short = _short(one.was.men.size() + one.was.vehicles.size() if one.has("was") else men_and_more.men + men_and_more.vehicles, answer.made[0])
	return _yes("%s copied" % (first if by.size() == 1 else "%d groups" % by.size()) + short, undo, made)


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
		out.append(x.get("type", field.word_for(int(x.kind))))
	return out


# --- Set down, turn ----------------------------------------------------------------------------

func act_put(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	var seats := _seats(things(a.who))
	var places := {}
	var apart := []                    # what joins those again who became a group of their own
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
		for n in by:
			var rest := _of(n).filter(func(u): return not u in by[n])
			if not rest.is_empty() and field.average(rest).distance_to(to) > AWAY:
				var own := act_split({"who": by[n].map(func(u): return hand.number(u))})
				if own.ok:
					apart.append_array(own.undo)
		by = _by_group(a.who)
		var all := things(a.who)
		var middle: Vector3 = field.average(all)
		var turned: float = float(a.facing) - hand.facing_of(all) if a.has("facing") else 0.0
		for n in by:
			var away: Vector3 = (field.average(by[n]) - middle).limit_length(APART).rotated(Vector3.UP, -deg_to_rad(turned))
			places.merge(hand.around(by[n], to + Vector3(away.x, 0.0, away.z), turned))
	var done := _set_down(places, by, ("%s moved" if apart.is_empty() else "%s moved, as a group of their own") % _names(by))
	if done.ok:
		done.undo.append_array(apart + seats)
		done.made = apart.map(func(x): return x.who[1])
	return done


func act_turn(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var all := things(a.who).filter(func(u): return not field.is_man(u) or not is_instance_valid(u.carrier))
	var by := _by_group(a.who)
	if all.is_empty():
		return _no("They ride in a vehicle. Turn the vehicle.")
	var places: Dictionary = hand.around(all, field.average(all), float(a.facing) - hand.facing_of(all), INF)
	for u in places:
		places[u][1] = fposmod(float(a.facing), 360.0)
	return _set_down(places, by, "%s turned" % _names(by))


func _set_down(places: Dictionary, by: Dictionary, text: String) -> Dictionary:
	if places.is_empty():
		return _no("They ride in a vehicle. Move the vehicle.")
	var back := {}
	var middle: Vector3 = field.average(places.keys())
	for u in places:
		back[hand.number(u)] = _stood(u)
	hand.put(places)
	for n in by:
		_go_on(n, _is_whole(n, by[n]))
	if mode.control != null:
		mode.control.after_put(by.keys())
	return _yes(text, [{"a": "put", "who": back.keys(), "at": [snappedf(middle.x, 0.1), snappedf(middle.z, 0.1)], "back": back}])


# For undo: where he is and where he looks. Whoever rides is where his vehicle is.
func _stood(u) -> Array:
	var at: Vector3 = (u.carrier if field.is_man(u) and is_instance_valid(u.carrier) else u).global_position
	return [snappedf(at.x, 0.1), snappedf(at.z, 0.1), roundi(hand.facing(u)) % 360]


# What they were doing goes on from the new place. Without an order they stay there. If only some were moved, the others
# aren't asked out of their vehicle for it.
func _go_on(n: String, whole: bool) -> void:
	battle._were.erase(n)
	if not whole and not field.aboard(battle._units(n)).is_empty():
		return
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
		return _title_of_group(n)
	return "1 of them" if by[n].size() == 1 else "%d of them" % by[n].size()


# --- Heal, kill, take away ---------------------------------------------------------------------

func act_heal(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var n: int = hand.heal(things(a.who))
	return _yes("Nobody was hurt. They have full magazines now" if n == 0 else "1 is well again" if n == 1 else "%d are well again" % n)


## Brings new men and vehicles for those who are lost. The fallen stay where they lie, and people of the story stay dead.
func act_refill(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	var lost := {}
	var sum := {"men": 0, "vehicles": 0}
	for n in by:
		lost[n] = _lost(n)
		sum.men += lost[n].men.size()
		sum.vehicles += lost[n].vehicles.size()
	if sum.men + sum.vehicles == 0:
		return _no("Nobody is missing.")
	var why := _too_many(sum)
	if sum.men > MOST_AT_ONCE:
		why = "At most %d men can come at once." % MOST_AT_ONCE
	if why != "":
		return _no(why)
	var new := []
	var came := {"vehicles": 0}
	for n in lost:
		var g: Dictionary = battle._groups[n]
		for x in hand.bring_back(lost[n], g.team, battle.scenario().get("unit_types", {})):
			(g.men if field.is_man(x[0]) else g.vehicles).append(x[0])
			came.vehicles += 0 if field.is_man(x[0]) else 1
			x[0].set_meta(&"scenario_group", n)
			x[0].set_meta(LATER, true)
			new.append(hand.number(x[0]))
		_go_on(n, true)
	if new.is_empty():
		return _no("Nobody found room there.")
	return _yes("%d came for those who were lost" % new.size(), [{"a": "remove", "who": new}]).merged({"came": {"men": new.size() - came.vehicles, "vehicles": came.vehicles}})


## How many are missing in the groups of these, each group once. `act_refill` brings that many at most.
func lost(who: Array) -> Dictionary:
	var out := {"men": 0, "vehicles": 0}
	for n in _by_group(who):
		if battle._groups.has(n):
			var gone := _lost(n)
			out.men += gone.men.size()
			out.vehicles += gone.vehicles.size()
	return out


# Who is missing of what the group's "units" say, as `bring_back` wants it. They come beside the others.
func _lost(n: String) -> Dictionary:
	var out := {"men": [], "vehicles": []}
	var g: Dictionary = battle._groups[n]
	var here: Array = _of(n)
	var men := here.filter(field.is_man)
	var kinds: Array = men.map(func(m): return [int(m.cls.kind), _type_name(m)])
	var hulls := here.filter(func(u): return not field.is_man(u)).map(func(v): return [field.asked_as(int(v.kind)), _type_name(v)])
	var middle: Vector3 = field.average(here)
	var looks := roundi(hand.facing_of(here)) % 360
	var types: Dictionary = battle.scenario().get("unit_types", {})
	var squad := 0
	for unit in battle.scenario().groups[n].get("units", []):
		var word := str(unit).get_slice(":", 0)
		var number := int(str(unit).get_slice(":", 1)) if ":" in str(unit) else 0
		var type: Dictionary = types.get(word, {})
		var own: String = word if not type.is_empty() else ""
		word = type.get("unit", word)
		if battle.words_list.get("units", {}).get(word, {}).get("vehicle", false):
			var hull: int = field.hull_number(g.team, word, str(type.get("with", {}).get("model", "")).to_upper())
			for i in maxi(1, number):
				if not [field.asked_as(hull), own] in hulls:
					out.vehicles.append({"kind": hull, "type": own})
				hulls.erase([field.asked_as(hull), own])
			continue
		for part in field.squads_for(word, number, battle.types.kinds(type)):
			squad += 1
			for kind in part:
				if not [int(kind), own] in kinds:
					out.men.append({"kind": int(kind), "type": own, "squad": squad})
				kinds.erase([int(kind), own])
	# Never more than fell: the "units" of a group that was taken apart are more than it has now.
	var fell := maxi(0, g.men_at_start - battle._count(here))
	out.men = out.men.slice(0, fell)
	out.vehicles = out.vehicles.slice(0, maxi(0, g.vehicles_at_start - _hulls(here)))
	if battle.scenario().groups[n].get("units", []).is_empty():        # they were there before us, so nobody wrote down more than their kinds
		var gone: Array = g.get("kinds", []).duplicate()
		for kind in kinds:
			gone.erase(kind[0])
		for i in fell:
			out.men.append({"kind": gone[i] if i < gone.size() else field.MEN.rifles[0], "type": "", "squad": 0})
	for i in out.men.size() + out.vehicles.size():
		var one: Dictionary = out.men[i] if i < out.men.size() else out.vehicles[i - out.men.size()]
		var at: Vector3 = field.open_near(middle + Vector3.FORWARD.rotated(Vector3.UP, i * 2.4) * (4.0 + i * 0.4), 4.0 if i >= out.men.size() else 0.0)
		one.merge({"health": 1.0, "at": [at.x, at.z], "facing": looks})
	return out


func _hulls(units: Array) -> int:
	return units.filter(func(u): return not field.is_man(u)).size()


## Into a vehicle at once, without walking there. Who finds no seat stays where he is. `again` is only for undo: they sat there
## before, so their orders go on, and if somebody else has the seat by now the rest is taken back all the same.
func act_board(a: Dictionary) -> Dictionary:
	var men := things(a.who).filter(field.is_man)
	var into := things([a.vehicle]).filter(func(u): return not field.is_man(u))
	if men.is_empty() or into.is_empty():
		return _no("Choose men, and then a vehicle." if men.is_empty() else "There is no vehicle.")
	if men.any(func(m): return m.team != into[0].team):
		return _no("That vehicle is on another side.")
	men = men.filter(func(m): return not m.carrier in into)
	if men.is_empty():
		return _yes("They are in already", [])
	var back := {}
	for m in men:
		back[hand.number(m)] = _stood(m)
	var sat := _seats(men)             # in another vehicle until now
	hand.let_out(men)
	field.board(men, into, true)
	var seated := men.filter(func(m): return is_instance_valid(m.carrier))
	if seated.is_empty():
		return _no("There is no free seat.") if not a.get("again", false) else _yes("Somebody else has their seats", [])
	for n in _by_group(a.who) if not a.get("again", false) else {}:
		if battle._groups[n].owner == "ai":
			battle._give_to_ai(n, battle._groups[n].aim)
		elif battle._orders.has(n):
			mode.story.do([{"order": n, "do": "stop"}])
	for m in men:
		if not m in seated:
			back.erase(hand.number(m))
	var at: Array = back.values()[0]
	return _yes("%d of %d got in. The others found no seat" % [seated.size(), men.size()] if seated.size() < men.size() else "All %d are in" % men.size(),
		[{"a": "put", "who": back.keys(), "at": [at[0], at[1]], "back": back}] + sat)


## Something about those who are here: `skill`, `safe` (nothing can kill them), `ammo` (they get all of it back) or the `name` of
## a group. Whoever is somebody of the story keeps what the story says about their life.
func act_change(a: Dictionary) -> Dictionary:
	var us := things(a.who)
	if us.is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	var called := _names(by)          # as the host knows them, before a new name
	if a.has("skill") and not a.skill in battle.types.SKILLS:
		return _no("There is no skill called \"%s\"." % a.skill)
	if a.has("skill") and not battle.types.missing().is_empty():
		return _no("This version of Defilade has changed, so the skill can't be changed.")
	if a.get("ammo", false) and not battle.supplies.missing().is_empty():
		return _no("This version of Defilade has changed, so ammunition can't be given.")
	if a.has("name") and by.size() != 1:
		return _no("Choose one group to give it a name.")
	var told := []
	var undo := []
	if a.has("name"):              # first, because only this can be refused
		var n: String = by.keys()[0]
		var entry: Dictionary = mode.story.scenario().get("groups", {}).get(n, {}).duplicate(true)
		undo.append({"a": "change", "who": [n], "name": entry.get("name", "")})
		entry["name"] = a.name.strip_edges()
		if entry.name == "":
			entry.erase("name")
		var why: String = mode.story.add("groups", n, entry)
		if why != "":
			return _no(why)
		told.append("now called %s" % entry.name if entry.has("name") else "without a name of their own")
	if a.has("skill"):
		var were := {}
		for u in us:
			var was: String = battle.types.skill_of(u)
			if was != "" and was != a.skill:
				were.get_or_add(was, []).append(hand.number(u))
				battle.types.set_skill(u, a.skill)
		for was in were:
			undo.append({"a": "change", "who": were[was], "skill": was})
		told.append(a.skill if not were.is_empty() else "as skilled as before")
	if a.has("safe"):
		var others := us.filter(func(u): return hand.is_safe(u) != a.safe and battle._people.find_key(u) == null)
		for u in others:
			field.protect(u, a.safe)
		if not others.is_empty():
			undo.append({"a": "change", "who": others.map(func(u): return hand.number(u)), "safe": not a.safe})
		told.append("nothing can kill them" if a.safe else "they can be killed")
	if a.get("ammo", false):
		told.append("full ammunition for %d men" % battle.supplies.fill(us.filter(field.is_man)))
	if told.is_empty():
		return _no("Nothing to change.")
	return _yes("%s: %s" % [called, ", ".join(told)], undo)


## Makes one man somebody of the story, with a name over his head, so that triggers and goals can be about him. Of a group it
## is the first man who can fight. Without a name he is nobody again. `person` is only for undo: who he was in the story.
func act_person(a: Dictionary) -> Dictionary:
	var back: bool = a.has("person")
	var men: Array = (things(a.who) if back else field.able(things(a.who))).filter(field.is_man)
	if men.is_empty() and back:
		return _yes("He has fallen, so nothing changes", [])
	if men.is_empty():
		return _nobody(a) if things(a.who).is_empty() else _no("Only somebody who can still fight gets a name.")
	if a.who.size() > 1 or _by_group(a.who).size() != 1:
		return _no("Choose one group or one man.")
	if mode.story == null:
		return _no(NO_STORY)
	if not battle.people.works:
		return _no("This version of Defilade has changed, so nobody can get a name.")
	var known: Array = men.filter(func(m): return str(battle._people.find_key(m)).begins_with("eye_"))
	var man = men[0] if known.is_empty() else known[0]
	var is_ = battle._people.find_key(man)
	if is_ != null and not is_.begins_with("eye_"):
		return _no("The mission gave this man his name.")
	var said: String = battle.people.clean(a.name.strip_edges())
	if said == "" and a.name.strip_edges() != "":
		return _no("A name needs letters or digits.")
	if said == "" and is_ == null:
		return _no("He has no name of the story.")
	var g: String = _by_group(a.who).keys()[0]
	var scenario: Dictionary = mode.story.scenario()
	var entry: Dictionary = scenario.get("groups", {}).get(g, {}).duplicate(true)
	var had: String = scenario.get("people", {}).get(is_, {}).get("name", "") if is_ != null else ""
	var n: String = is_ if is_ != null else a.get("person", mode.new_name("person"))
	var person = null
	if said == "":
		entry["people"] = entry.get("people", []).filter(func(p): return p != n)
		if entry.people.is_empty():
			entry.erase("people")
	else:
		person = scenario.get("people", {}).get(n, {"side": entry.side, "soldier": true}).duplicate(true)
		person["name"] = said
		if is_ == null:
			if hand.is_safe(man):
				person["protected"] = "full"
			entry["people"] = entry.get("people", []) + [n]
			battle._people[n] = man          # first, because the story asks whether he is there
	var why: String = mode.story.add_all({"people": {n: person}, "groups": {g: entry}})
	if why != "":
		if is_ == null:
			battle._people.erase(n)
		return _no(why)
	var safe: bool = hand.is_safe(man)
	if is_ != null:
		battle.people.leave(n)
	if said == "":
		battle._people.erase(n)
		if safe:                       # the host's wish for this man, not for the name
			field.protect(man, true)
	else:
		battle.people.enter(n)
	return _yes("%s is nobody of the story any more" % had if said == "" else "This man is %s now" % said if is_ == null else "%s is called %s now" % [had, said],
		[{"a": "person", "who": [hand.number(man)], "name": had, "person": n}], [n] if said != "" else [])


func act_kill(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var n: int = hand.kill(things(a.who))
	return _yes("%d killed" % n) if n > 0 else _no("They can't be killed now.")


func act_remove(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	if mode.story == null:
		return _no(NO_STORY)
	var by := _by_group(a.who)
	var seats := _seats(things(a.who))
	var text := "%s taken away" % _names(by)
	if by.keys().any(func(n): return _is_whole(n, by[n]) and is_needed(n)):
		text += ". The mission names them, so its story may change"
	var gone := things(a.who).filter(func(u): return not field.is_man(u) and not field.can_place(int(u.kind)))
	if not gone.is_empty():
		text += ". Undo can't bring back %s" % ("a vehicle of this kind" if gone.size() == 1 else "%d of the vehicles" % gone.size())
	var undo := []
	var whole := []
	var led := []                  # what they were doing goes on after undo
	for n in by:
		if by[n].all(func(u): return u in gone):
			if _is_whole(n, by[n]):
				whole.append(n)
			else:
				hand.remove(by[n])
				_leave(battle._groups[n], by[n])
		elif _is_whole(n, by[n]):
			undo.append(_return_of(n))
			whole.append(n)
			if mode.control != null:
				led.append_array(mode.control.as_before(n))
		elif by[n].any(func(u): return battle._people.find_key(u) != null):
			# Whoever has a name goes with a group of his own, so that the story knows where he belongs.
			var apart := act_split({"who": by[n].map(func(u): return hand.number(u))})
			if not apart.ok:
				return apart
			undo.append(_return_of(apart.made[0]))
			undo.append({"a": "join", "who": [n, apart.made[0]]})
			whole.append(apart.made[0])
		else:
			var g: Dictionary = battle._groups[n]
			# They come back as a group of their own, joined to the old one.
			var some: Dictionary = {"a": "place", "side": g.side, "at": [0.0, 0.0], "owner": g.owner if g.owner != "" else "story", "name": mode.new_name()}
			var was: Dictionary = hand.what_is_left(by[n], {}, _type_name)
			some["was"] = was
			some["units"] = words_for(was)
			some["at"] = (was.men + was.vehicles)[0].at
			undo.append(some)
			undo.append({"a": "join", "who": [n, some.name]})
			_split_off[some.name] = n
			hand.remove(by[n])
			_leave(g, by[n])
	for n in by:
		_took_from.get_or_add(str(battle._groups[n].side), -INF)
	_take_away(whole)
	return _yes(text, undo + seats + led if not undo.is_empty() else [])


# The actions that seat everybody again who rides in one of these, or is one of these and rides. Whoever drives stays out of it.
func _seats(units: Array) -> Array:
	var by := {}
	for u in units:
		for m in [u] if field.is_man(u) else field.riders(u):
			if is_instance_valid(m.carrier) and not field.aboard([m]).is_empty():
				var car: String = hand.number(m.carrier)
				if not hand.number(m) in by.get_or_add(car, []):
					by[car].append(hand.number(m))
	return by.keys().map(func(car): return {"a": "board", "who": by[car], "vehicle": car, "again": true})


# Whole groups, and their entries if the host made them and nothing in the story names them. All at once, because each
# change has the whole mission checked.
func _take_away(names: Array) -> void:
	if names.is_empty():
		return
	for n in names:
		hand.let_strangers_out(_of(n))
	mode.story.do(names.map(func(n): return {"remove": n}))
	var ours := names.filter(func(n): return n.begins_with(OURS))
	var out := {}
	for n in ours:
		out[n] = null
	if not out.is_empty() and mode.story.add_all({"groups": out}) != "":
		for n in ours:
			mode.story.take_out("groups", n)


# These no longer belong to a group. That isn't a loss.
func _leave(g: Dictionary, units: Array) -> void:
	if g.get("quiet") == true:
		field.lie_in_wait(units.filter(func(u): return is_instance_valid(u)), false)
	for u in units:
		var list: Array = g.men if u in g.men else g.vehicles
		list.erase(u)
	units = units.filter(func(u): return is_instance_valid(u) and not u.has_meta(LATER))
	g.men_at_start = maxi(0, g.men_at_start - battle._count(units))
	g.vehicles_at_start = maxi(g.vehicles.size(), g.vehicles_at_start - units.filter(func(u): return not field.is_man(u)).size())


# --- Take apart, put together ------------------------------------------------------------------

func act_split(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	var by := _by_group(a.who)
	if by.size() != 1:
		return _split_together(a, by)
	var old: String = by.keys()[0]
	var some: Array = by[old]
	if _is_whole(old, some):
		return _no("That is the whole group.")
	var g: Dictionary = battle._groups[old]
	var n: String = a.get("name", mode.new_name())
	var middle: Vector3 = field.average(some)
	# One of the mission's groups that went into another is itself again.
	var entry: Dictionary = mode.story.scenario().get("groups", {}).get(n, {}).duplicate(true)
	for x in ["order", "rides", "people"]:
		entry.erase(x)
	var itself: bool = not entry.is_empty()
	entry.merge({"side": g.side, "units": words_for(hand.what_is_left(some, {}, _type_name)), "at": [snappedf(middle.x, 0.1), snappedf(middle.z, 0.1)], "waits": true,
		"owner": g.owner if g.owner != "" else "story"}, true)
	if _joined.has(n):                  # they were a group before, and are one again
		entry.units = _joined[n]
		var all: Array = battle.scenario().groups[old].get("units", []).duplicate()
		for unit in _joined[n]:                # they were written at the end
			if unit in all:
				all.remove_at(all.rfind(unit))
		_write_units(old, all)
		_joined.erase(n)
	else:
		entry.units = _units_then.get(n, entry.units)
		_split_off[n] = old
	_units_then.erase(n)
	for x in ["players", "seat"]:
		if battle.scenario().groups[old].has(x) and not itself:
			entry[x] = battle.scenario().groups[old][x]
	_seat(entry, str(entry.get("seat", "")))
	var named := _named(old).filter(func(p): return battle._people[p] in some)
	if not named.is_empty():
		var why_not := _give_people(old, "", named)
		if why_not != "":
			return _no(why_not)
		entry["people"] = named
	var why := _send(n, entry, func(new: Dictionary) -> void: _move_over(some, g, new))
	if why != "":
		_give_people("", old, named)
		return _no(why)
	if g.owner == "ai":
		battle._give_to_ai(old, g.aim)
	return _yes("%s is a group of its own now" % ("1 man" if some.size() == 1 and field.is_man(some[0]) else title(entry.units)), [{"a": "join", "who": [old, n]}], [n])


# Some of several groups become one group.
func _split_together(a: Dictionary, by: Dictionary) -> Dictionary:
	var sides := {}
	for n in by:
		sides[battle._groups[n].side] = true
	if sides.size() > 1:
		return _no("They are on different sides.")
	if by.keys().all(func(n): return _is_whole(n, by[n])):
		return _no("Those are whole groups. \"Join\" makes one of them.")
	var got := as_groups(a.who)
	if got.has("why"):
		return _no(got.why)
	# The new one comes first, so that no old group takes the others in.
	var who: Array = got.made + got.who.filter(func(n): return not n in got.made)
	if who.size() == 1:
		return _yes("They are a group of their own now", got.undo, who)
	var one := act_join({"who": who})
	if not one.ok:
		for x in got.undo:
			act_join(x)
		return one
	return _yes("They are a group of their own now", one.undo + got.undo, [who[0]])


## Single men and vehicles as groups that can be told something: the whole group if these are all who are left of it, or else a new
## one for each group they come from. {"who", "made", "undo"} or {"why"}.
func as_groups(numbers: Array) -> Dictionary:
	var by := _by_group(numbers)
	if by.is_empty():
		return {"why": _nobody({"who": numbers}).why}
	var out := {"who": [], "made": [], "undo": []}
	var why := ""
	for n in by:
		if _is_whole(n, by[n]):
			out.who.append(n)
			continue
		var own := act_split({"who": by[n].map(func(u): return hand.number(u))})
		if own.ok:
			out.who.append(own.made[0])
			out.made.append(own.made[0])
			out.undo = own.undo + out.undo
		elif why == "":
			why = own.why
	return out if not out.who.is_empty() else {"why": why}


func act_join(a: Dictionary) -> Dictionary:
	if things(a.who).is_empty():
		return _nobody(a)
	if mode.story == null:
		return _no(NO_STORY)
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
	var undo := []
	for n in names.slice(1):
		if _split_off.get(n) == names[0]:       # they are in its "units" anyway
			_units_then[n] = battle.scenario().groups[n].get("units", [])
		else:
			_joined[n] = battle.scenario().groups[n].get("units", [])
			_write_units(names[0], battle.scenario().groups[names[0]].get("units", []) + _joined[n])
		undo.append({"a": "split", "name": n, "who": _of(n).map(func(u): return hand.number(u))})
		if mode.control != null:
			undo.append_array(mode.control.as_before(n))
		_give_people(n, names[0], _named(n))
		_move_over(battle._units(n).duplicate(), battle._groups[n], first)
		for u in battle._units(names[0]):
			if is_instance_valid(u):
				u.set_meta(&"scenario_group", names[0])
		_take_away([n])
	if first.owner == "ai":
		battle._give_to_ai(names[0], first.aim)
	else:
		_go_on(names[0], field.aboard(battle._units(names[0])).is_empty())
	return _yes("%d groups are one now" % names.size(), undo, [names[0]])


# If the story refuses, because that is too much for one group, only what it says about them is out of date.
func _write_units(n: String, list: Array) -> void:
	var entry: Dictionary = mode.story.scenario().get("groups", {}).get(n, {}).duplicate(true)
	entry["units"] = list
	mode.story.add("groups", n, entry)


# People of the story in a group who are on the field.
func _named(n: String) -> Array:
	return battle.scenario().groups[n].get("people", []).filter(func(p): return is_instance_valid(battle._people.get(p)))


# People of the story go from one group into another. "" for none of them. "" or why not.
func _give_people(from: String, to: String, who: Array) -> String:
	if who.is_empty():
		return ""
	var parts := {}
	for n in [from, to]:
		if n != "":
			var entry: Dictionary = mode.story.scenario().get("groups", {}).get(n, {}).duplicate(true)
			entry["people"] = entry.get("people", []).filter(func(p): return not p in who) + (who if n == to else [])
			if entry.people.is_empty():
				entry.erase("people")
			parts[n] = entry
	return mode.story.add_all({"groups": parts, "people": _leaders(parts.get(to, {}).get("people", who), who)})


# A group has one leader. A second one who comes into it follows, and leads again once he leaves it. `all`: who is together then.
func _leaders(all: Array, came: Array) -> Dictionary:
	var out := {}
	var people: Dictionary = battle.scenario().get("people", {})
	var led: bool = all.any(func(p): return not p in came and people.get(p, {}).get("leader", false))
	for p in came:
		var leads: bool = people.get(p, {}).get("leader", false)
		if led and leads:
			_follows[p] = true
			out[p] = people[p].duplicate(true)
			out[p].erase("leader")
		elif not led and _follows.has(p):
			_follows.erase(p)
			out[p] = people[p].merged({"leader": true})
		led = led or leads or out.has(p)
	return out


# From one group into another, with squads of their own.
func _move_over(units: Array, from: Dictionary, to: Dictionary) -> void:
	var here: Array = field.there(units)
	var had := [from.men_at_start, from.vehicles_at_start]
	_leave(from, units)
	to.men_at_start += had[0] - from.men_at_start
	to.vehicles_at_start += had[1] - from.vehicles_at_start
	for u in here:
		(to.men if field.is_man(u) else to.vehicles).append(u)
	# Whoever came for a fallen man counted for nobody new there. A group of such men begins with them.
	to.men_at_start = maxi(to.men_at_start, battle._count(field.able(to.men + to.vehicles)))
	to.vehicles_at_start = maxi(to.vehicles_at_start, field.able(to.vehicles).size())
	hand.own_squad(here.filter(field.is_man), to.team)
