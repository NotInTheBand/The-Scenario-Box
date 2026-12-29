extends RefCounted
## The mission inside the open scenario, for the window: which rows there are on the left, what they hold, what things are
## called, and every change to them. The map's own things are in `desk.gd`.
##
## Changes go through `edits`, one step for undo each. An entry is changed as a whole, because undo remembers whole entries.
## A spot is the way to a value inside an entry, such as "do.1.then.0.place".

## The rows on the left, and the parts of the file they show. Areas and routes are both `places`.
const BESIDE := 24.0                 # metres to the east and the south, for a copy of a group
const PARTS := {
	"groups": ["groups"], "areas": ["places"], "routes": ["places"], "triggers": ["events", "own_steps"], "people": ["people"],
	"posts": ["posts"], "talks": ["talks"], "goals": ["goals"], "values": ["values"], "music": ["music", "sounds"], "seats": ["seats"], "unit_types": ["unit_types"],
	"briefing": [], "difficulty": [], "limits": [], "endings": ["endings"], "achievements": ["achievements"], "campaign": [],
}
const ON_MAP := ["areas", "routes", "groups"]
const SHEETS := ["triggers", "posts", "talks", "music", "goals", "values", "seats", "unit_types", "briefing", "endings", "achievements", "difficulty", "limits", "campaign"]
const ALONE := ["briefing", "difficulty", "limits", "campaign"]      # sheets for one thing, without a list of entries
const ONES := {"events": "trigger", "own_steps": "own_step", "groups": "group", "places": "area", "people": "person", "talks": "talk", "goals": "goal", "values": "value", "music": "music", "sounds": "sound",
	"seats": "seat", "posts": "post", "unit_types": "unit_type", "endings": "ending", "achievements": "achievement"}
## These share their names in the file with each other, because orders and conditions only say "guard".
const ONE_NAME := ["groups", "sides", "seats", "people", "lists"]

## The orders with which the game's AI goes on leading a group. It takes their place as its aim, as `game/battle.gd` does it.
const AIMS := ["move", "attack", "hold"]

var look: RefCounted
var words := {}
var edits: RefCounted
var tell: RefCounted
var map_data: RefCounted
## Turns "@bridge.title" into words.
var words_of: Callable
## People that the whole pack shares. They can be used here, but not changed.
var shared := {}
## What the campaign remembers from one mission to the next. It can be asked and set here like the mission's own values.
## Who died in missions before, while a dry run goes as if that had happened. They wear no star.
var dead_before := []
var remembered := {}
## Unit types that the mission or its pack has made, as the reader worked them out.
var own_units := {}


func say(key: String, values := {}) -> String:
	return look.say("map." + key, values)


# --- What there is -------------------------------------------------------------------------------

func all_of(part: String) -> Dictionary:
	return edits.scenario[part] if edits != null and edits.scenario.get(part) is Dictionary else {}


static func part_of(id: String) -> String:
	var part := id.get_slice(".", 0)
	return part if ONES.has(part) and id.length() > part.length() + 1 else ""


static func name_of(id: String) -> String:
	return id.substr(id.find(".") + 1)


## "areas" for "places.bridge", or "" for something that doesn't belong to the mission.
func row_of(id: String) -> String:
	var part := part_of(id)
	if part == "places":
		var e: Variant = entry(id)
		return "routes" if e is Dictionary and e.has("path") else "areas"
	return "triggers" if part in ["events", "own_steps"] else ("music" if part == "sounds" else part)


func entry(id: String) -> Variant:
	var part := part_of(id)
	var found: Variant = all_of(part).get(name_of(id)) if part != "" else null
	return found if found is Dictionary else null


## A switch, number or word of the mission or of its campaign, or null.
func value_of(name: String) -> Variant:
	var own: Variant = entry("values." + name)
	return own if own != null or not remembered.get(name) is Dictionary else remembered[name]


func ids(row: String) -> Array:
	var out := []
	for part in PARTS.get(row, []):
		for n in all_of(part):
			var id := "%s.%s" % [part, n]
			if entry(id) != null and (part != "places" or row_of(id) == row):
				out.append(id)
	return out


## Only one part of a row, such as the music without the sounds around.
func ids_of(part: String) -> Array:
	return all_of(part).keys().map(func(n: Variant) -> String: return "%s.%s" % [part, n]).filter(func(id: String) -> bool: return entry(id) != null)


## What people read: its own name, or the one in the file, made readable.
func title(id: String) -> String:
	var e: Variant = entry(id)
	if part_of(id) == "events" and e is Dictionary and str(e.get("name")) == say("new.trigger_name") and not _naming:
		var said := _by_itself(e)
		if said != "":
			return said
	if e == null:
		e = shared.get(name_of(id)) if part_of(id) == "people" else all_of(id.get_slice(".", 0)).get(name_of(id))
	if e == null and part_of(id) == "values":
		e = remembered.get(name_of(id))
	for key in {"goals": ["name", "text"], "endings": ["title"], "achievements": ["title"]}.get(part_of(id), ["name"]):
		if e is Dictionary and e.get(key) is String and e[key] != "":
			return look.plain(read(e[key]), 60)
	if id.begins_with("values.answer_"):
		var asked := _question_of(name_of(id))
		if asked != "":
			return say("ask.answer_to", {"question": look.plain(read(asked), 44)})
	return readable(name_of(id))


# A trigger that nobody has given a name yet is called after when it runs. It may wait for another one like that, and that one for
# it, so names within are the plain ones.
var _naming := false

func _by_itself(e: Dictionary) -> String:
	_naming = true
	var said: String = tell.plain(tell.condition(e.get("when"), "when"))
	if said.strip_edges() != "":
		said = tell.alone(said)
	_naming = false
	if said.contains("…") or said.strip_edges() == "":
		return ""
	said = look.plain(said.left(1).to_upper() + said.substr(1))
	if said.length() <= 48:
		return said
	# Too long for a name: whole words, and a sign that more follows.
	said = said.left(47)
	return said.left(maxi(said.rfind(" "), 24)).rstrip(" ,") + "…"


# The question whose answers this word remembers, or "".
func _question_of(value: String) -> String:
	for t: Variant in all_of("talks").values():
		var ask: Variant = t.get("then_ask") if t is Dictionary else null
		if ask is Dictionary and ask.get("text") is String and ask.get("choices") is Array:
			for c in ask.choices.slice(0, 12):
				if c is Dictionary and c.get("set") is Dictionary and c.set.has(value):
					return ask.text
	return ""


func readable(name: String) -> String:
	var text: String = look.plain(name.replace("_", " "), 60)
	return text.left(1).to_upper() + text.substr(1)


func read(text: Variant) -> String:
	return str(words_of.call(text)) if words_of.is_valid() else str(text)


## The small words behind a name in the list.
func about(id: String) -> String:
	var e: Variant = entry(id)
	if e == null:
		return ""
	match part_of(id):
		"groups":
			if _yes(e.get("waits")):
				return say("mission.waits")
			return title("seats." + e.seat) if e.get("seat") is String else say("acts." + acts(e))
		"events":
			if _yes(e.get("off")):
				return say("mission.off")
			return "“%s”" % shown("stage", e.stage) if e.get("stage") is String else ""
		"own_steps":
			return say("mission.own_step")
		"people":
			var with := group_with(name_of(id))
			return title(with) if with != "" else ""
		"values":
			if e.get("start") is bool:
				return say("mission.on" if e.start else "mission.off")
			# Numbers come out of a file as 180.0.
			return String.num(e.start, 3).trim_suffix(".0") if e.get("start") is float else look.plain(readable(str(e.get("start", ""))), 20)
		"seats":
			return look.plain(read(e.kind), 24) if e.get("kind") is String else say("seat.above_small") if is_above(id) else ""
		"posts":
			var first: Variant = e.held_by[0] if e.get("held_by") is Array and not e.held_by.is_empty() else null
			return title("people." + first) if first is String else ""
		"unit_types":
			return unit_name(e.get("from"))
		"goals":
			# Only worth a word where two sides have some.
			return title("sides." + e.side) if e.get("side") is String and led_by_players().size() > 1 else ""
		"endings":
			return shown("ending", e.result) if e.get("result") is String else ""
		"achievements":
			return say("achievement.is_secret") if _yes(e.get("secret")) else ""
	return ""


func folder(id: String) -> String:
	var e: Variant = entry(id)
	return look.plain(e.folder, 48) if e is Dictionary and e.get("folder") is String else ""


static func _yes(value: Variant) -> bool:
	return value is bool and value


func side_of(id: String) -> String:
	var part := part_of(id)
	if id.begins_with("sides."):
		return name_of(id)
	var e: Variant = entry(id)
	if part == "people" and e == null:
		e = shared.get(name_of(id))
	return e.side if e is Dictionary and part in ["groups", "people", "seats", "posts"] and e.get("side") is String else ""


## Who leads a group: "story", "ai", "player" or "frozen".
func leader(e: Dictionary) -> String:
	if e.get("owner") is String:
		return e.owner
	if e.has("seat"):
		return "player"
	var side: Variant = all_of("sides").get(e.get("side"))
	return "ai" if side is Dictionary and side.get("led_by") is String and side.led_by == "ai" else "story"


## The same in the words of the panel: what they do from the start.
func acts(e: Dictionary) -> String:
	var led := leader(e)
	if led != "story":
		return "hunt" if led == "ai" else led
	var order: Variant = e.get("order")
	if not order is Dictionary or not order.get("do") is String:
		return "wait"
	return "defend" if order.do == "hold" else "orders"


## What a group does in the battle with who leads it and its order, in a sentence. An order can also come from a step.
func does_what(e: Dictionary, order: Variant = null) -> String:
	var led := leader(e)
	if led == "player" or led == "frozen":
		return say("does." + led)
	var what: String = order["do"] if order is Dictionary and order.get("do") is String else ""
	if what == "":
		return say("does.%s_free" % led)
	if led == "ai":
		return say("does.ai_aim" if what in AIMS else "does.ai_no_more")
	return say("does.defend" if what == "hold" else "does.story")


## Whether this is somebody of the players' side whom no player leads and who has nowhere to go: they may be meant to be freed.
func waits_for_help(id: String) -> bool:
	var group: String = id if part_of(id) == "groups" else (group_with(name_of(id)) if part_of(id) == "people" else "")
	var e: Variant = entry(group) if group != "" else null
	return e is Dictionary and side_of(group) in led_by_players() and acts(e) in ["wait", "frozen"] and not _yes(e.get("waits")) \
		and e.get("people") is Array and not e.people.is_empty()


const MORE_SIDES := ["north", "south", "fifth", "sixth"]      # what a new side is called to begin with


## Whether one more side fits in: the game fights with six at most.
func may_add_side() -> bool:
	return all_of("sides").size() < int(words.get("limits", {}).get("sides", 6))


## A new side, led by a player with a role of their own where players are against each other already, otherwise by the AI.
func add_side() -> String:
	var here: Dictionary = all_of("sides")
	var name := ""
	for n in ["west", "east"] + MORE_SIDES:
		if name == "" and not here.has(n) and not all_of("groups").has(n) and not all_of("seats").has(n):
			name = n
	if name == "" or not may_add_side():
		return ""
	_as_one(say("mission.add_side"), func() -> void:
		var against: bool = led_by_players().size() > 1
		edits.set_part(["sides", name], {"led_by": "ai"})
		if against:
			lead_side(name, "players"))
	return name


## Why a side can't be taken out, "" if it can. What belongs to it would have nowhere to go.
func why_keep_side(side: String) -> String:
	if all_of("sides").size() < 2:
		return say("mission.last_side")
	var roles: int = ids("seats").filter(func(id: String) -> bool: return side_of(id) == side).size()
	var uses: int = used_by("sides." + side).filter(func(one: Dictionary) -> bool: return not str(one.id).begins_with("seats.")).size()
	if side in led_by_players() and led_by_players().size() == 1:
		return say("mission.only_players")
	return say("mission.side_used", {"side": title("sides." + side), "count": uses}) if uses > 0 or roles > 1 else ""


func drop_side(side: String) -> void:
	if why_keep_side(side) != "":
		return
	_as_one(say("mission.drop_side", {"side": title("sides." + side)}), func() -> void:
		if side in led_by_players():
			lead_side(side, "ai")
		edits.set_part(["sides", side], null))


## Who leads a side, with all that has to follow: a role for players and the groups they get, and whose the goals are. Says in
## words what else has changed, "" for nothing.
func lead_side(side: String, by: String) -> String:
	var told := []
	var was: Array = led_by_players()
	_as_one(say("mission.led_by"), func() -> void:
		edits.set_part(["sides", side, "led_by"], by)
		var now: Array = led_by_players()
		if side in now and not side in was:
			var seat := first_seat(side)
			if seat == "":
				seat = name_of(add("seats", {"name": new_seat_name(side), "side": side}, title("sides." + side)))
			if seat == "":
				return
			# Those that triggers order stay with the triggers.
			var free: Array = ids("groups").filter(func(id: String) -> bool:
				var e: Dictionary = entry(id)
				return side_of(id) == side and not e.has("owner") and not e.has("seat") and not e.has("order") and not used_by(id).any(func(one: Dictionary) -> bool: return part_of(one.id) in ["events", "own_steps"]))
			for id in free:
				change(id, {"seat": seat})
			var left: int = ids("groups").filter(func(id: String) -> bool: return side_of(id) == side).size() - free.size()
			told.append(say("mission.now_players" if not free.is_empty() else ("mission.now_players_none" if left == 0 else "mission.now_players_busy"), {"side": title("sides." + side), "role": title("seats." + seat), "count": free.size()}))
			if was.size() == 1:
				var some: Array = ids("goals").filter(func(id: String) -> bool: return not entry(id).has("side"))
				for id in some:
					change(id, {"side": was[0]})
				if not some.is_empty():
					told.append(say("mission.goals_of", {"side": title("sides." + str(was[0]))}))
		elif side in was and not side in now:
			for id in ids("groups"):
				if side_of(id) == side:
					change(id, {"seat": null, "owner": null if same_text(entry(id).get("owner"), "player") else entry(id).get("owner")})
			var lost: Array = ids("goals").filter(func(id: String) -> bool: return same_text(entry(id).get("side"), side))
			for id in lost + ids("seats").filter(func(id: String) -> bool: return same_text(entry(id).get("side"), side)):
				edits.set_part([part_of(id), name_of(id)], null)
			if now.size() == 1:
				for id in ids("goals"):
					change(id, {"side": null})
			told.append(say("mission.no_players", {"side": title("sides." + side), "count": lost.size()})))
	return " ".join(told)


## Whether a role is on no side: it leads nobody and has only Gods Eye View.
func is_above(id: String) -> bool:
	var e: Variant = entry(id)
	return e is Dictionary and part_of(id) == "seats" and e.has("gods_eye") and not e.has("side")


## A role that leads only from above. For a mission of one's own that needs a game master.
func add_above() -> String:
	var there: Array = ids("seats").map(title)
	var name: String = say("new.seat_above")
	return add("seats", {"name": name if not name in there else new_seat_name(""), "gods_eye": "yes"}, name)


## Only one role can be the host's, so another one loses it.
func to_host(id: String, on: bool) -> void:
	_as_one(say("do.change"), func() -> void:
		for other in ids("seats"):
			if other != id and on and entry(other).has("host"):
				change(other, {"host": null})
		change(id, {"host": true if on else null}))


# Its groups go to another player on their side. A side that nobody plays any more belongs to the AI.
func _role_above(id: String) -> String:
	var told := [""]
	_as_one(say("do.change"), func() -> void:
		var was := side_of(id)
		change(id, {"side": null, "if_empty": null, "gods_eye": entry(id).get("gods_eye", "yes")})
		for other in ids("seats"):
			if same_text(entry(other).get("if_empty"), name_of(id)):
				change(other, {"if_empty": null})
		var next := first_seat(was)
		if next == "" and was in led_by_players():
			told[0] = lead_side(was, "ai")
		for g in ids("groups"):
			if same_text(entry(g).get("seat"), name_of(id)):
				change(g, {"seat": next if next != "" else null}))
	return told[0]


## Gives a role to another side, or to none with "". If nobody leads that one yet, this player does from now on. Says what else
## that changed.
func role_to(id: String, side: String) -> String:
	var e: Variant = entry(id)
	if not e is Dictionary or same_text(e.get("side"), side) or side == "" and is_above(id):
		return ""
	if side == "":
		return _role_above(id)
	var told := [""]
	_as_one(say("do.change"), func() -> void:
		# "Second player" was only a name to begin with, and says nothing about the first one over there.
		var usual: bool = title(id) == say("new.seat_name") and first_seat(side) == ""
		change(id, {"side": side, "name": new_seat_name(side) if usual else e.get("name")})
		for g in ids("groups"):
			if same_text(entry(g).get("seat"), name_of(id)):
				var other := first_seat(side_of(g))
				change(g, {"seat": other if other != "" else null})
		if not side in led_by_players():
			told[0] = lead_side(side, "players"))
	return told[0]


static func same_text(a: Variant, b: String) -> bool:
	return a is String and a == b


## What a new role is called until the maker names it: never like another one.
func new_seat_name(side: String) -> String:
	var there: Array = ids("seats").map(title)
	var count: int = there.size() + 1
	var name: String = say("new.seat_name")
	if first_seat(side) == "" and count > 1:
		name = say("new.seat_of_side", {"side": title("sides." + side)})
	while name in there or name == say("new.seat_name") and count != 2:
		name = say("new.seat_number", {"count": count})
		count += 1
	return name


## The first player who can lead groups of this side, or "" if none can.
func first_seat(side: String) -> String:
	for n in all_of("seats"):
		var seat: Variant = all_of("seats")[n]
		if seat is Dictionary and seat.get("side") is String and seat.side == side:
			return n
	return ""


## Somebody new who speaks from far away, for a mission without anybody. null if that can't be.
func far_away(side: String) -> Variant:
	var led: Array = led_by_players()
	var made: String = add("people", {"name": say("talk.far_away"), "side": led[0] if not led.is_empty() else side}, say("talk.far_away"))
	return name_of(made) if made != "" else null


## The group that a person is in, or "".
func group_with(person: String) -> String:
	var groups := all_of("groups")
	for n in groups:
		if groups[n] is Dictionary and groups[n].get("people") is Array and person in groups[n].people:
			return "groups." + str(n)
	return ""


## The units of the game, and those that this mission has made for itself.
func all_units() -> Dictionary:
	var out: Dictionary = words.get("units", {}).duplicate()
	out.merge(own_units)
	return out


func is_vehicle(unit: Variant) -> bool:
	return unit is String and _unit(unit).get("vehicle", false)


func _unit(unit: Variant) -> Dictionary:
	var name := str(unit).get_slice(":", 0)
	return own_units[name] if own_units.has(name) else words.get("units", {}).get(name, {})


## What a unit is in the end: "truck", also for a type of the maker's own that was made from one.
func kind_of_unit(unit: Variant) -> String:
	return str(_unit(unit).get("unit", str(unit).get_slice(":", 0)))


## Whether players fight this side. Where people lead both, nobody is the enemy for everyone.
func is_enemy(side: String) -> bool:
	var led := led_by_players()
	return led.size() == 1 and side != "" and side != led[0]


func enemy_name(unit: Variant, many := false) -> String:
	return say("new.enemy", unit_words(unit, many))


## "Trucks", for several of the same. A unit type of one's own has only one name.
func many_name(unit: Variant) -> String:
	var key := "map.many." + str(unit).get_slice(":", 0)
	return look.say(key) if look.words.has(key) else unit_name(unit)


## Other units for a group. While it is still called what the editor called it, the name goes along: "Truck" becomes "Trucks".
func set_units(id: String, units: Array) -> bool:
	var fields := {"units": units}
	fields.merge(_name_with(id, units, str(entry(id).get("side", ""))))
	recounted = []
	var was := how_many(id)
	var done := {"well": false}
	_as_one(say("do.change_one", {"what": title(id)}), func() -> void:
		done.well = change(id, fields)
		if done.well:
			recounted = _count_anew(id, was, how_many(id)))
	return done.well


## Which triggers and goals `set_units` just changed, because they ask for all of the group or for one that is lost.
var recounted: Array = []


## How many men and vehicles a group begins with: {"men", "vehicles"}.
func how_many(id: String) -> Dictionary:
	var e: Variant = entry(id)
	if not e is Dictionary:
		return {"men": 0, "vehicles": 0}
	var units: Array = e.units if e.get("units") is Array else []
	var men := 0
	for unit in units:
		men += 0 if is_vehicle(unit) else men_in(unit)
	for n in e.people if e.get("people") is Array else []:
		var person: Variant = entry("people." + str(n))
		men += int(person is Dictionary and person.has("class"))
	return {"men": men, "vehicles": units.filter(is_vehicle).size()}


# "At least 2 vehicles" of two trucks means all of them, and "at most 1" that one is lost. With three trucks both would be wrong
# without a word. Every other number is the maker's own and stays.
func _count_anew(id: String, was: Dictionary, now: Dictionary) -> Array:
	var out := []
	for what in ids("triggers") + ids("own_steps") + ids("goals"):
		var before: Variant = entry(what)
		var after: Variant = _counted(before, name_of(id), was, now, 0)
		if after != before and put(what, after):
			out.append(what)
	return out


static func _counted(what: Variant, name: String, was: Dictionary, now: Dictionary, deep: int) -> Variant:
	if deep > 24:
		return what
	if what is Array:
		return what.map(func(one: Variant) -> Variant: return _counted(one, name, was, now, deep + 1))
	if not what is Dictionary:
		return what
	var out := {}
	for key in what:
		out[key] = _counted(what[key], name, was, now, deep + 1)
	for kind in ["men", "vehicles"]:
		if out.get(kind) is String and out[kind] == name and was[kind] > 1 and now[kind] > 1:
			for ask in ["at_least", "at_most"]:
				var less: int = int(ask == "at_most")
				if (out.get(ask) is int or out.get(ask) is float) and is_equal_approx(out[ask], was[kind] - less):
					out[ask] = now[kind] - less
	return out


# {"name": …} if a group with the editor's own name is called something else with these units on this side, or else {}.
func _name_with(id: String, units: Array, side: String) -> Dictionary:
	if units.is_empty() or not has_usual_name(id):
		return {}
	var kind := str(units[0]).get_slice(":", 0)
	var many := are_same(units)
	var called := enemy_name(kind, many) if is_enemy(side) else (many_name(kind) if many else unit_name(kind))
	if _is_numbered(title(id), called):
		return {}
	var taken := ids("groups").filter(func(other: String) -> bool: return other != id).map(title)
	var name := called
	var number := 2
	while name in taken:
		name = "%s %d" % [called, number]
		number += 1
	return {"name": name}


# "Truck" or "Truck 2" for "Truck".
static func _is_numbered(name: String, usual: String) -> bool:
	var rest := name.trim_prefix(usual)
	return name.begins_with(usual) and (rest == "" or rest.begins_with(" ") and rest.substr(1).is_valid_int())


## For texts: a unit's name as it is, and as it stands within a sentence.
func unit_words(unit: Variant, many := false) -> Dictionary:
	var name := many_name(unit) if many else unit_name(unit)
	# German writes every noun with a capital letter, also within a sentence.
	return {"unit": name, "small": name} if look.language != null and look.language.now.begins_with("de") else _within(name)


## Several of one kind, such as three trucks.
func are_same(units: Array) -> bool:
	return units.size() > 1 and units.all(func(u: Variant) -> bool: return str(u).get_slice(":", 0) == str(units[0]).get_slice(":", 0))


static func _within(name: String) -> Dictionary:
	return {"unit": name, "small": name.left(1).to_lower() + name.substr(1)}


## Whether a group is still called what the editor called it.
func has_usual_name(id: String) -> bool:
	var e: Variant = entry(id)
	if part_of(id) != "groups" or e == null:
		return false
	var units: Array = e.units if e.get("units") is Array else []
	var name := title(id)
	return units.slice(0, 1).any(func(unit: Variant) -> bool:
		return [unit_name(unit), enemy_name(unit), many_name(unit), enemy_name(unit, true)].any(func(usual: String) -> bool: return _is_numbered(name, usual)))


func men_in(unit: Variant) -> int:
	if not unit is String:
		return 0
	var kind: String = unit.get_slice(":", 0)
	return clampi(unit.get_slice(":", 1).to_int(), 0, 40) if unit.contains(":") else int(_unit(kind).get("men", 1))


func unit_name(unit: Variant) -> String:
	var says: String = str(_unit(unit).get("says", ""))
	return look.plain(read(says), 60) if says != "" else readable(str(unit).get_slice(":", 0))


# --- On the map ----------------------------------------------------------------------------------

## Where a group stands at the start: at a point, in a place, or in whoever carries it. null: that can't be told.
func stands(id: String) -> Variant:
	var e: Variant = entry(id)
	for i in 8:
		if not e is Dictionary:
			return null
		var at: Variant = e.get("at")
		if map_data.is_point(at):
			return map_data.point(at)
		if at is String:
			var place: Variant = all_of("places").get(at)
			if not place is Dictionary:
				return null
			var points: PackedVector2Array = map_data.points_of("places", place)
			return points[0] if not points.is_empty() else null
		e = all_of("groups").get(e.get("rides"))
	return null


## A group as the map shows it, with a point to stand at. Groups in the same spot stand side by side: `slot` counts them.
func drawn(id: String) -> Dictionary:
	var e: Variant = entry(id)
	if not e is Dictionary:
		return {}
	if part_of(id) != "groups":
		return e
	var at: Variant = stands(id)
	var units: Array = e.units if e.get("units") is Array else []
	var made := {"kind": kind_of_unit(units[0]) if not units.is_empty() else "", "side": e.get("side"), "more": maxi(units.size() - 1, 0),
		"waits": _yes(e.get("waits")), "star": e.get("people") is Array and e.people.any(func(p: Variant) -> bool: return not p in dead_before), "slot": 0, "rides": e.has("rides") and not e.has("at")}
	made["base"] = str(kind_of_unit(made.kind))       # a type of the maker's own gets the sign of the unit it was made from
	if map_data._is_number(e.get("facing")):
		made["facing"] = e.facing
	if at != null:
		made["at"] = [at.x, at.y]
	return made


## Everything of these rows that has a place: [[id, layer, entry], ...], from bottom to top.
func things(rows: Array) -> Array:
	var out := []
	var crowd := {}
	for row in rows:
		for id in ids(row):
			var e := drawn(id)
			var layer := part_of(id)
			if map_data.points_of(layer, e).is_empty():
				continue
			if layer == "groups":
				var spot := Vector2i(map_data.point(e.at) / 3.0)
				e["slot"] = crowd.get(spot, 0)
				crowd[spot] = e.slot + 1
			out.append([id, layer, e])
	return out


# --- Words for values ----------------------------------------------------------------------------

## What a value of this kind is called.
func shown(kind: String, value: Variant) -> String:
	var name := str(value)
	match kind:
		"stage":
			return readable(name)
		"time":
			return look.clock(float(value)) if value is int or value is float else name.left(20)
		"text":
			return "“%s”" % look.plain(read(name), 60)
		"who", "group_or_side":
			for part in ["groups", "sides", "people", "lists"]:
				if all_of(part).has(name) or part == "people" and shared.has(name):
					return title("%s.%s" % [part, name])
			return name.left(48)
		"hearer":
			return say("talk.everyone") if name == "everyone" else title(("seats." if all_of("seats").has(name) else "sides.") + name)
		"place", "path":
			# An area that only goes along with somebody, and has the name it was made with, is where they are.
			var e: Variant = all_of("places").get(name)
			if e is Dictionary and e.get("around") is String and str(e.get("name", "")).begins_with(say("when.near_area", {"who": ""}).strip_edges()):
				return say("where_is", {"who": shown("who", e.around)})
			return title("places." + name)
		"unit":
			return unit_name(value)
		"group", "person", "goal", "talk", "value", "event", "own_step", "side", "seat", "post", "list", "achievement":
			return title({"person": "people", "own_step": "own_steps"}.get(kind, kind + "s") + "." + name)
		"music":
			return say("music.silence") if name == "none" else say("music.radio") if name == "radio" else title("music." + name)
		"sound", "sound_or_all":
			return say("around.all") if name == "all" else title("sounds." + name)
		"ending":
			return {"won": say("mission.won"), "lost": say("mission.lost")}.get(name, title("endings." + name))
		"sound_kind":
			return say("around.kind_" + name)
		"noise", "talking":
			return say(("talking.noise_" if kind == "noise" else "talking.") + name)
	var key := "word." + name
	var text := say(key) if name.is_valid_identifier() and name.length() < 30 else ""
	return look.plain(name.replace("_", " "), 60) if text == "" or text.ends_with(key) else text


## "own", "enemy", "place" or "", for the colour of a blank.
func colour_of(kind: String, value: Variant, mine: String) -> String:
	if not value is String:
		return ""
	if kind in ["place", "path"]:
		return "place"
	var side := ""
	match kind:
		"group", "groups": side = side_of("groups." + value)
		"side": side = value
		"hearer": side = value if all_of("sides").has(value) else ""
		"person": side = side_of("people." + value)
		"who", "group_or_side":
			side = value if all_of("sides").has(value) else side_of(("groups." if all_of("groups").has(value) else "people.") + value)
	return "" if side == "" else ("own" if side == mine else "enemy")


## The sides that people lead. With two of them, every goal belongs to one.
func led_by_players() -> Array:
	var sides := all_of("sides")
	return sides.keys().filter(func(n: Variant) -> bool: return sides[n] is Dictionary and sides[n].get("led_by") is String and sides[n].led_by == "players")


## What can stand in a blank of this kind: [[value, text, small words], ...]. Empty for something to write, such as a time.
func options(kind: String) -> Array:
	var out := []
	var add := func(part: String, after := "") -> void:
		for n in all_of(part):
			var id := "%s.%s" % [part, n]
			out.append([str(n), title(id), after if after != "" else about(id)])
	match kind:
		"group", "groups": add.call("groups")
		"who", "group_or_side":
			add.call("sides", say("mission.side"))
			add.call("groups")
			if kind == "who" and words.get("conditions", {}).has("notices"):
				add.call("people", say("one.person"))
		"side": add.call("sides", " ")
		"seat": add.call("seats", " ")
		"hearer":
			out.append(["everyone", say("talk.everyone"), ""])
			add.call("sides", say("mission.side"))
			add.call("seats", " ")
		"place", "path":
			for id in ids("areas" if kind == "place" else "routes"):
				out.append([name_of(id), title(id), ""])
		"person":
			add.call("people")
			for n in shared:
				if not all_of("people").has(n):
					out.append([str(n), title("people." + str(n)), say("mission.shared")])
		"goal": add.call("goals", " ")
		"achievement": add.call("achievements", " ")
		"seat": add.call("seats")
		"post": add.call("posts")
		"list":
			for n in all_of("lists"):
				out.append([str(n), title("lists." + str(n)), ""])
		"unit":
			var units := all_units()
			for n in units:
				out.append([str(n), unit_name(n), say("mission.vehicle") if units[n].get("vehicle", false) else say("mission.men" if men_in(n) != 1 else "mission.one_man", {"count": men_in(n)}), say("under.box" if not own_units.has(n) else "under.made")])
		"talk": add.call("talks", " ")
		"value":
			add.call("values")
			for n in remembered:
				if not all_of("values").has(n):
					out.append([str(n), title("values." + str(n)), say("campaign.remembered")])
			if words.has("difficulty"):
				out.append(["difficulty", say("mission.difficulty"), " "])
		"event": add.call("events")
		"own_step": add.call("own_steps", " ")
		"stage":
			for one in edits.scenario.stages if edits.scenario.get("stages") is Array else []:
				out.append([str(one), readable(str(one)), ""])
		"music":
			out.append(["none", say("music.silence"), ""])
			out.append(["radio", say("music.radio"), ""])
			add.call("music", " ")
		"sound": add.call("sounds", " ")
		"sound_or_all":
			out.append(["all", say("around.all"), ""])
			add.call("sounds", " ")
		"ending":
			out = [["won", say("mission.won"), ""], ["lost", say("mission.lost"), ""]]
			for n in all_of("endings"):
				if not n in ["won", "lost"]:
					out.append([str(n), title("endings." + str(n)), ""])
		"yes_no": out = [[true, say("yes"), ""], [false, say("no"), ""]]
		"order", "owner", "size", "ink", "skill", "temper", "sign", "protection", "noise", "talking":
			var list: Variant = words.get(kind + "s", words.get(kind, {}))
			for n in list if list is Dictionary else {}:
				var means: Variant = list[n]
				out.append([str(n), shown(kind, str(n)), look.plain(str(means.get("says", "")) if means is Dictionary else str(means), 160)])
		"sound_kind":
			for n in words.get("sound_kinds", {}).get("of", {}):
				out.append([str(n), shown(kind, str(n)), look.plain(str(words.sound_kinds.of[n].says), 160)])
		_:
			if kind.contains("|"):
				for one in kind.split("|"):
					out.append([one, shown("", one), ""])
	return out


# --- Changing ------------------------------------------------------------------------------------

## A new entry. Its name in the file is made from `called`. Gives the id, or "" with `edits.why` when there is no more room.
func add(part: String, new_entry: Dictionary, called: String) -> String:
	var most := int(words.get("limits", {}).get(part, 300))
	if all_of(part).size() >= most:
		edits.why = say("hint.full", {"layer": say("layer." + ("triggers" if part in ["events", "own_steps"] else part)), "most": most})
		return ""
	var name := free_name(part, called)
	_as_one(say("do.add", {"what": say("one." + ONES[part])}), func() -> void:
		if not edits.scenario.get(part) is Dictionary:
			edits.set_part([part], {})
		edits.set_part([part, name], new_entry))
	return "%s.%s" % [part, name]


## A talk is called after its first words. What a name in the file can't hold, such as an apostrophe, stands in a name of its own.
func add_talk(talk: Dictionary, words_of_it: String) -> String:
	var id := add("talks", talk, words_of_it)
	var called: String = look.plain(words_of_it.rstrip(" .,;:"), 48)
	if id != "" and called != "" and title(id).trim_suffix(" " + name_of(id).get_slice("_", name_of(id).get_slice_count("_") - 1)) != called and title(id) != called:
		_as_one(say("do.change"), func() -> void: put_in(id, "name", called))
	return id


## Somebody whom the pack shares stands in this mission from now on, so that they can be changed.
func own_person(name: String) -> bool:
	if not shared.get(name) is Dictionary or all_of("people").has(name):
		return false
	_as_one(say("do.change_one", {"what": title("people." + name)}), func() -> void:
		if not edits.scenario.get("people") is Dictionary:
			edits.set_part(["people"], {})
		edits.set_part(["people", name], shared[name].duplicate(true)))
	return entry("people." + name) != null


# Several changes as one step. Inside a step that somebody else began, they become a part of that one.
func _as_one(text: String, how: Callable) -> void:
	var inside: bool = not edits._open.is_empty()
	if not inside:
		edits.begin(text)
	how.call()
	if not inside:
		edits.finish()


## All names that something new of this part can't have, as keys.
func taken(part: String) -> Dictionary:
	var used := all_of(part).duplicate()
	if part == "endings":
		used.merge({"won": true, "lost": true})
	# A group, a side and a seat may not share a name.
	if part in ONE_NAME:
		used["everyone"] = true
		for other in ONE_NAME:
			used.merge(all_of(other))
	elif part == "unit_types":
		used.merge(all_units())
	return used


## "Bridge is taken!" becomes bridge_is_taken.
static func as_name(called: String, usual: String) -> String:
	var base := ""
	for c in called.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss").replace("'", "").replace("’", "").left(40):
		base += c if c in "abcdefghijklmnopqrstuvwxyz0123456789" else "_"
	while base.contains("__"):
		base = base.replace("__", "_")
	base = base.lstrip("_0123456789").rstrip("_")
	return base if base != "" else usual


## Gives something the name that people read. Its name in the file goes along as long as it came from the name before, so that
## a script says "sergeant_holt" and not "person_2". One that the maker or an assistant chose stays. Gives the id it has now.
func call_it(id: String, text: String) -> String:
	var part := part_of(id)
	var kind: String = ONES.get(part, part)
	var follows := false
	for usual in [as_name(str(entry(id).get("name", "")), kind), as_name(say("one." + kind), kind)]:
		var rest := name_of(id).trim_prefix(usual)
		follows = follows or name_of(id).begins_with(usual) and (rest == "" or rest.begins_with("_") and rest.substr(1).is_valid_int())
	# The other missions of the pack know a shared person by the name in the files, and so does the campaign.
	if part == "people" and shared.has(name_of(id)):
		follows = false
	var out := [id]
	_as_one(say("do.change"), func() -> void:
		var before := title(id)
		change(id, {"name": text})
		_told_anew(before, title(id))
		if follows and as_name(text, "") != as_name(name_of(id), ""):
			var now: String = edits.rename(id, free_name(part, text))
			if now != "":
				out[0] = now)
	return out[0]


# What the editor wrote by itself and what names this: "Blow up {what}", and the button for it.
const WROTE := ["goal.as.take", "goal.as.hold", "goal.as.reach", "goal.as.destroy", "goal.as.keep_alive", "goal.as.bring", "goal.as.everybody", "goal.as.ruin", "goal.nobody_falls",
	"goal.unseen_by", "goal.stop", "ready.rescue.free", "ready.rescue.near", "ready.charge.goal", "ready.charge.call", "ready.charge.down", "ready.shells.call", "ready.smoke.call",
	"ready.hides", "ready.alarm.name", "ready.help.name", "ready.waves.has_fallen"]


# Those sentences follow a new name, and a button of the players with them. Whatever the maker has worded stays as it is.
func _told_anew(before: String, now: String) -> void:
	if before == now or before == "":
		return
	for id in ids("goals"):
		var text: Variant = entry(id).get("text")
		if text is String and _is_own_sentence(text, before):
			change(id, {"text": text.replace(before, now)})
	for id in ids("triggers") + ids("areas"):
		var e: Dictionary = entry(id)
		var fields := {}
		if e.get("name") is String and _is_own_sentence(e.name, before):
			fields["name"] = e.name.replace(before, now).left(48)
		var when: Variant = _call_anew(e.get("when"), before, now)
		if e.has("when") and when != e.when:
			fields["when"] = when
		if not fields.is_empty():
			change(id, fields)


func _is_own_sentence(text: String, about: String) -> bool:
	if not text.contains(about):
		return false
	for outer in ["goal.failed", "goal.reached"]:
		var around: PackedStringArray = say(outer).split("{goal}")
		if around.size() == 2 and text.begins_with(around[0]) and text.ends_with(around[1]) and text.length() > around[0].length() + around[1].length():
			return _is_own_sentence(text.substr(around[0].length(), text.length() - around[0].length() - around[1].length()), about)
	for key in WROTE:
		var said := say(key)
		for blank in ["{what}", "{who}", "{place}"]:
			if said.contains(blank) and text.match(said.replace(blank, about).replace("{what}", "*").replace("{who}", "*").replace("{place}", "*")):
				return true
	return false


func _call_anew(when: Variant, before: String, now: String) -> Variant:
	if when is Array:
		return when.map(func(one: Variant) -> Variant: return _call_anew(one, before, now))
	if not when is Dictionary:
		return when
	var out := {}
	for key in when:
		var fits: bool = key == "called" and when[key] is String and _is_own_sentence(when[key], before)
		out[key] = when[key].replace(before, now) if fits else _call_anew(when[key], before, now)
	return out


func free_name(part: String, called: String) -> String:
	var base := as_name(called, ONES.get(part, part.trim_suffix("s")))
	var used := taken(part)
	var name := base
	var i := 2
	while used.has(name):
		name = "%s_%d" % [base, i]
		i += 1
	return name


## null takes a field away.
func change(id: String, fields: Dictionary, text := "") -> bool:
	var e: Variant = entry(id)
	if e == null:
		return false
	var now: Dictionary = e.duplicate(true)
	for key in fields:
		if fields[key] == null:
			now.erase(key)
		else:
			now[key] = fields[key]
	return put(id, now, text)


## Gives groups to another side. A role belongs to one side, so the old one goes, and whoever leads new groups there leads these.
## What the maker chose, such as "frozen", stays.
func to_side(some: Array, side: String) -> void:
	_as_one(say("do.change"), func() -> void:
		for id in some:
			var e: Variant = entry(id)
			if not e is Dictionary or e.get("side") is String and e.side == side:
				continue
			var fields := {"side": side}
			if not e.has("owner") or (e.owner is String and e.owner == "player"):
				var seat := first_seat(side)
				fields.merge({"owner": null, "seat": seat if seat != "" else null})
			elif e.has("seat"):
				fields["seat"] = null
			if id.begins_with("groups.") and e.get("units") is Array:
				fields.merge(_name_with(id, e.units, side))
			change(id, fields))


func put(id: String, whole: Variant, text := "") -> bool:
	if entry(id) == null:
		return false
	_as_one(text if text != "" else say("do.change_one", {"what": title(id)}), func() -> void: edits.set_part([part_of(id), name_of(id)], whole))
	return true


func remove(some: Array) -> void:
	some = some.duplicate()
	_as_one(say("do.remove", {"count": some.size()}) if some.size() != 1 else say("do.remove_one", {"what": title(some[0])}), func() -> void:
		for id in some:
			if entry(id) != null:
				edits.set_part([part_of(id), name_of(id)], null)
				set_nodes(id, null))


## Triggers in a folder, or in none with "".
func put_in_folder(some: Array, folder: String) -> void:
	_as_one(say("do.change"), func() -> void:
		for id in some:
			if folder.strip_edges() != str(entry(id).get("folder", "")):
				change(id, {"folder": folder.strip_edges() if folder.strip_edges() != "" else null}))


## Triggers to another place in the list: into this folder, before this one or, with "", behind the others there.
func move_triggers(some: Array, to: String, before: String) -> void:
	var all: Array = ids("triggers")
	some = all.filter(func(id: String) -> bool: return id in some)
	if before in some:
		var rest: Array = all.slice(all.find(before)).filter(func(id: String) -> bool: return not id in some and folder(id) == to)
		before = rest[0] if not rest.is_empty() else ""
	_as_one(say("do.move_triggers"), func() -> void:
		for id in some:
			if folder(id) != to:
				change(id, {"folder": to if to != "" else null})
		var order: Array = all.filter(func(id: String) -> bool: return not id in some)
		var at := order.find(before)
		if at < 0:
			at = order.size()
			for i in order.size():
				if folder(order[i]) == to:
					at = i + 1
		order = order.slice(0, at) + some + order.slice(at)
		edits.sort_part("events", order.filter(func(id: String) -> bool: return part_of(id) == "events").map(name_of))
		edits.sort_part("own_steps", order.filter(func(id: String) -> bool: return part_of(id) == "own_steps").map(name_of)))


## A goal one place up (-1) or down (1). Players see them in this order.
func move_goal(id: String, way: int) -> void:
	var order: Array = ids("goals")
	var at: int = order.find(id)
	var to: int = at + way
	if at < 0 or to < 0 or to >= order.size():
		return
	order[at] = order[to]
	order[to] = id
	_as_one(say("do.move_one"), func() -> void: edits.sort_part("goals", order.map(name_of)))


func duplicate_entry(id: String) -> String:
	var e: Variant = entry(id)
	if e == null:
		return ""
	var copy: Dictionary = e.duplicate(true)
	var called := title(id)
	if copy.has("name"):
		copy["name"] = say("mission.copy_of", {"what": called}).left(48)
	copy.erase("people")
	# Each choice needs a value of its own, so a second role begins without any.
	copy.erase("choices")
	return add(part_of(id), copy, name_of(id))


## A copied trigger that is now about something else: "Mill: is taken (copy)" is called "Bridge: is taken" from then on.
func call_copy(id: String, before: Variant, after: Variant) -> void:
	var called: String = str(entry(id).get("name", "")) if entry(id) is Dictionary else ""
	var ending: String = say("mission.copy_of", {"what": ""})
	if not (before is String and after is String) or before == after or not called.ends_with(ending):
		return
	for part in ["goals", "groups", "places", "people", "values"]:
		if not (all_of(part).has(before) and all_of(part).has(after)):
			continue
		var old := title(part + "." + before)
		if old != "" and called.contains(old):
			change(id, {"name": called.trim_suffix(ending).replace(old, title(part + "." + after)).left(48)})
			return


# --- Inside an entry -----------------------------------------------------------------------------

static func at_spot(whole: Variant, spot: String) -> Variant:
	var here: Variant = whole
	for key in spot.split(".") if spot != "" else PackedStringArray():
		if here is Dictionary:
			here = here.get(key)
		elif here is Array and key.is_valid_int() and int(key) >= 0 and int(key) < here.size():
			here = here[int(key)]
		else:
			return null
	return here


static func parent_of(spot: String) -> String:
	return spot.left(maxi(spot.rfind("."), 0))


static func last_of(spot: String) -> String:
	return spot.substr(spot.rfind(".") + 1)


## Puts a value there. null takes the field away, but keeps the place of a step in its list.
func put_in(id: String, spot: String, value: Variant, text := "") -> bool:
	var e: Variant = entry(id)
	if e == null:
		return false
	var whole: Dictionary = e.duplicate(true)
	if not _write(whole, spot, value):
		return false
	return put(id, whole, text)


static func _write(whole: Dictionary, spot: String, value: Variant) -> bool:
	var into: Variant = at_spot(whole, parent_of(spot))
	var key := last_of(spot)
	if into is Dictionary:
		if value == null:
			into.erase(key)
		else:
			into[key] = value
		return true
	if into is Array and key.is_valid_int() and int(key) <= into.size():
		if int(key) == into.size():
			into.append({})
		into[int(key)] = value if value != null else {}
		return true
	return false


## One more condition, in the list that is there. With `must`, it has to be true whatever the others are. Gives its spot.
func add_condition(id: String, condition: Dictionary, must := false) -> String:
	var before: Variant = entry(id).get("when")
	if before == null or before is Dictionary and before.is_empty():
		put_in(id, "when", condition)
		return "when"
	for both in ["all"] if must else ["all", "any"]:
		if before is Dictionary and before.get(both) is Array:
			var at: int = before[both].size()
			put_in(id, "when.%s.%d" % [both, at], condition)
			return "when.%s.%d" % [both, at]
	put_in(id, "when", {"all": [before, condition]})
	return "when.all.1"


## A condition beside this one of which either is enough: "A, and B or C". Gives its spot.
func add_or(id: String, spot: String, condition: Dictionary) -> String:
	while last_of(parent_of(spot)) == "not" or last_of(spot) == "not":
		spot = parent_of(spot)
	var before: Variant = at_spot(entry(id), spot)
	if before == null:
		return ""
	var list := parent_of(spot)
	if last_of(list) == "any":
		var at := int(last_of(spot)) + 1
		return "%s.%d" % [list, at] if insert(id, list, at, [condition]) else ""
	put_in(id, spot, {"any": [before, condition]})
	return spot + ".any.1"


## Where the maker put the nodes of a trigger: {"do.1": [x, y]}.
func nodes_of(id: String) -> Dictionary:
	var desk: Variant = edits.scenario.get("desk")
	var all: Variant = desk.get("nodes") if desk is Dictionary else null
	return all[id] if all is Dictionary and all.get(id) is Dictionary else {}


func set_nodes(id: String, where: Variant, text := "") -> void:
	if where is Dictionary and where.is_empty():
		where = null
	if where == null and nodes_of(id).is_empty():
		return
	_as_one(text if text != "" else say("do.nodes"), func() -> void:
		if not edits.scenario.get("desk") is Dictionary:
			edits.set_part(["desk"], {})
		if not edits.scenario.desk.get("nodes") is Dictionary:
			edits.set_part(["desk", "nodes"], {})
		edits.set_part(["desk", "nodes", id], where))


## Steps get other numbers when one is put in, moved or taken out. The places of their nodes go with them.
func _put_moved(id: String, whole: Dictionary, was: Dictionary, text: String) -> bool:
	var before := nodes_of(id)
	var after := {}
	var now := {}
	_each_step(whole.get("do"), "do", now)
	for spot in now:
		for old in was:
			if before.has(old) and is_same(was[old], now[spot]):
				after[spot] = before[old]
	if before.has("when"):
		after["when"] = before.when
	_as_one(text if text != "" else say("do.change_one", {"what": title(id)}), func() -> void:
		put(id, whole)
		if after != before:
			set_nodes(id, after))
	return true


# spot -> step, for every step.
func _each_step(list: Variant, spot: String, into: Dictionary) -> void:
	for i in list.size() if list is Array and into.size() < 5000 else 0:
		into["%s.%d" % [spot, i]] = list[i]
		for key in tell.inside(list[i]):
			_each_step(list[i].get(key), "%s.%d.%s" % [spot, i, key], into)


## New steps before number `at` of a list, such as "do" or "do.1.then".
func insert(id: String, list: String, at: int, steps: Array, text := "") -> bool:
	var e: Variant = entry(id)
	if e == null:
		return false
	var whole: Dictionary = e.duplicate(true)
	var into: Variant = at_spot(whole, list)
	if into == null and _write(whole, list, []):
		into = at_spot(whole, list)
	if not into is Array:
		return false
	var was := {}
	_each_step(whole.get("do"), "do", was)
	for i in steps.size():
		into.insert(clampi(at + i, 0, into.size()), steps[i])
	return _put_moved(id, whole, was, text)


func take_out(id: String, spots: Array, text := "") -> bool:
	var e: Variant = entry(id)
	if e == null:
		return false
	var whole: Dictionary = e.duplicate(true)
	var was := {}
	_each_step(whole.get("do"), "do", was)
	# From the last to the first, so that the numbers of the others still hold.
	var order := outermost(spots)
	order.reverse()
	var lists := {}
	for spot in order:
		_cut_out(whole, spot)
		if last_of(parent_of(spot)) in ["all", "any"]:
			lists[parent_of(spot)] = true
	# Only now, and the inner ones first, because this changes the spots of what is left.
	var inner_first := lists.keys()
	inner_first.sort_custom(func(a: String, b: String) -> bool: return a.count(".") > b.count(".") or a.count(".") == b.count(".") and a.naturalnocasecmp_to(b) > 0)
	for list in inner_first:
		_tidy(whole, list)
	return _put_moved(id, whole, was, text)


static func _cut_out(whole: Dictionary, spot: String) -> void:
	var from: Variant = at_spot(whole, parent_of(spot))
	var key := last_of(spot)
	if from is Array and key.is_valid_int() and int(key) < from.size():
		from.remove_at(int(key))
	elif from is Dictionary:
		from.erase(key)


# "All of these" with one condition left is that condition. With none left it would always be true, so it goes as well.
static func _tidy(whole: Dictionary, list: String) -> void:
	var left: Variant = at_spot(whole, list)
	var spot := parent_of(list)
	if not left is Array or left.size() > 1:
		return
	if left.size() == 1:
		_write(whole, spot, left[0])
		return
	while last_of(spot) == "not":
		spot = parent_of(spot)
	if spot == "when":
		whole.erase("when")
	elif at_spot(whole, parent_of(spot)) is Array:
		_cut_out(whole, spot)
		if last_of(parent_of(spot)) in ["all", "any"]:
			_tidy(whole, parent_of(spot))
	else:
		_write(whole, spot, {})      # an "if" keeps its blank


## Without those that lie inside another one, in the order in which they are read.
static func outermost(spots: Array) -> Array:
	var out := spots.filter(func(a: String) -> bool: return not spots.any(func(b: String) -> bool: return a != b and a.begins_with(b + ".")))
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


## Moves a step to before number `at` of a list. Not into itself.
func move_in(id: String, from: String, list: String, at: int, text := "") -> String:
	var e: Variant = entry(id)
	if e == null or list == from or list.begins_with(from + "."):
		return ""
	var whole: Dictionary = e.duplicate(true)
	var step: Variant = at_spot(whole, from)
	if not at_spot(whole, list) is Array and not _write(whole, list, []):
		return ""
	var was := {}
	_each_step(whole.get("do"), "do", was)
	# A mark in its place first, so that the spots still hold while the step goes in.
	_write(whole, from, {"note": "", "gone": true})
	var into: Variant = at_spot(whole, list)
	if step == null or not into is Array:
		return ""
	into.insert(clampi(at, 0, into.size()), step)
	var now := {"spot": ""}
	_sweep(whole)
	_find(whole, "", step, now)
	return now.spot if _put_moved(id, whole, was, text) else ""


## Moves a step and all that follow it in its list to before number `at` of another place.
func move_rest(id: String, from: String, list: String, at: int) -> bool:
	var whole: Dictionary = entry(id).duplicate(true)
	var out_of: Variant = at_spot(whole, parent_of(from))
	var first := int(last_of(from))
	if not out_of is Array or first >= out_of.size() or range(first, out_of.size()).any(func(i: int) -> bool: return list.begins_with("%s.%d." % [parent_of(from), i])):
		return false
	var was := {}
	_each_step(whole.get("do"), "do", was)
	var into: Variant = at_spot(whole, list)
	if into == null and _write(whole, list, []):
		into = at_spot(whole, list)
	if not into is Array:
		return false
	var steps: Array = out_of.slice(first)
	out_of.resize(first)
	if is_same(into, out_of) and at > first:
		return false
	for i in steps.size():
		into.insert(clampi(at + i, 0, into.size()), steps[i])
	return _put_moved(id, whole, was, "")


static func _sweep(value: Variant) -> void:
	if value is Array:
		for i in range(value.size() - 1, -1, -1):
			if value[i] is Dictionary and value[i].has("gone"):
				value.remove_at(i)
			else:
				_sweep(value[i])
	elif value is Dictionary:
		for key in value:
			_sweep(value[key])


static func _find(value: Variant, at: String, what: Variant, now: Dictionary) -> void:
	if is_same(value, what):
		now.spot = at.trim_prefix(".")
	elif value is Dictionary:
		for key in value:
			_find(value[key], "%s.%s" % [at, key], what, now)
	elif value is Array:
		for i in value.size():
			_find(value[i], "%s.%d" % [at, i], what, now)


# --- Roles and what is picked inside of them -----------------------------------------------------

## Everything that players can pick before the battle: [{"seat", "key", "value", "name", "of": {word: answer}}].
func choices() -> Array:
	var out := []
	for id in ids("seats"):
		var all: Variant = entry(id).get("choices")
		for key in all if all is Dictionary else {}:
			var one: Variant = all[key]
			if one is Dictionary and one.get("value") is String:
				out.append({"seat": name_of(id), "key": str(key), "value": one.value, "name": _called(one, str(key)), "of": one.of if one.get("of") is Dictionary else {}})
	return out


## What players read for a word that such a value can hold: "A mortar", not "a_mortar".
func answer_name(value: String, word: String) -> String:
	for one in choices():
		if one.value == value and one.of.has(word):
			return _called(one.of[word], word)
	return readable(word)


## The same with the level of difficulty in front, unless there is only one.
func choices_and_level() -> Array:
	var levels: Dictionary = words.get("difficulty", {}).get("levels", {})
	if levels.is_empty() or has_one_level() or led_by_players().size() > 1:
		return choices()
	var of := {}
	for n in levels:
		of[n] = {"name": level_name(n)}
	return [{"seat": "", "key": "", "value": "difficulty", "name": say("layer.difficulty"), "of": of}] + choices()


func _called(what: Variant, usual: String) -> String:
	return look.plain(read(what.name), 60) if what is Dictionary and what.get("name") is String and what.name != "" else readable(usual)


## The groups that are only there after this answer.
func comes_with(value: String, word: String) -> Array:
	return ids("groups").filter(func(id: String) -> bool: return word in picked_for(entry(id), value))


## The answers that a group waits for, always as a list.
static func picked_for(group: Dictionary, value: String) -> Array:
	var with: Variant = group.get("with")
	if not with is Dictionary or not with.has(value):
		return []
	return with[value] if with[value] is Array else [with[value]]


## Only there after one of these answers. An empty list: whatever is picked.
func set_picked_for(id: String, value: String, some: Array) -> void:
	var with: Dictionary = entry(id)["with"].duplicate(true) if entry(id).get("with") is Dictionary else {}
	if some.is_empty():
		with.erase(value)
	else:
		with[value] = some[0] if some.size() == 1 else some
	change(id, {"with": with if not with.is_empty() else null})


## One more group like this one, only on some level. It comes and goes where the first one does: what sends or orders the first
## does so with it, and who waits until the first is gone waits for both, and what one of them notices or suffers counts like that of the first. Gives its id, or "".
func one_more_on(id: String, level: String) -> String:
	var name := name_of(id)
	var e: Dictionary = entry(id).duplicate(true)
	e["name"] = say("difficulty.one_more_called", {"what": title(id), "level": level_name(level)}).left(48)
	e.erase("people")
	var with: Dictionary = e["with"] if e.get("with") is Dictionary else {}
	with["difficulty"] = level
	e["with"] = with
	if e.get("at") is Array and e.at.size() == 2:
		e["at"] = [e.at[0] + BESIDE, e.at[1] + BESIDE]
	var made := {"id": ""}
	_as_one(say("do.add", {"what": say("one.group")}), func() -> void:
		made.id = add("groups", e, str(e.name))
		if made.id == "":
			return
		var more := name_of(made.id)
		for n in lists():
			if name in lists()[n]:
				set_list(n, lists()[n] + [more])
		var both := free_name("lists", say("difficulty.both", {"what": title(id)}))
		var used := {}                      # a function inside gets only copies of the plain variables outside
		for trigger in ids("triggers") + ids("own_steps"):
			var now: Variant = _with_one_more(entry(trigger), name, more, both, used, 0)
			if now != entry(trigger):
				put(trigger, now)
		for goal in ids("goals"):
			if entry(goal).get("do") == "destroy" and entry(goal).get("group") == name:
				used["list"] = true
				change(goal, {"group": both})
		if used.has("list"):
			set_list(both, [name, more]))
	return made.id


static func _with_one_more(what: Variant, name: String, more: String, both: String, used: Dictionary, deep: int) -> Variant:
	if deep > 24:
		return what
	if what is Array:
		var out := []
		for one in what:
			out.append(_with_one_more(one, name, more, both, used, deep + 1))
			for word in ["send", "order"]:
				if one is Dictionary and one.get(word) is String and one[word] == name:
					var again: Dictionary = one.duplicate(true)
					again[word] = more
					out.append(again)
		return out
	if not what is Dictionary:
		return what
	var now := {}
	for key in what:
		now[key] = _with_one_more(what[key], name, more, both, used, deep + 1)
		if key is String and (key in ["gone", "notices", "shot_at"] or key == "what" and what.has("notices")) and what[key] is String and what[key] == name:
			now[key] = both
			used["list"] = true
	return now


## A choice with its first answers, and the word that keeps what was picked. Gives its name inside the role, or "".
func add_choice(id: String, called: String, answers: Array) -> String:
	var seat: Dictionary = entry(id)
	var now: Dictionary = seat.choices.duplicate(true) if seat.get("choices") is Dictionary else {}
	var of := {}
	for text in answers:
		of[_free_word(of, text)] = {"name": text}
	var made := {"key": ""}
	_as_one(say("do.add", {"what": say("one.choice")}), func() -> void:
		var value := add("values", {"type": "word", "start": of.keys()[0], "of": of.keys()}, called)
		if value == "":
			return
		made.key = name_of(value) if not now.has(name_of(value)) else _free_word(now, called)
		now[made.key] = {"name": called, "value": name_of(value), "of": of}
		change(id, {"choices": now}))
	return made.key


func add_answer(id: String, key: String, called: String) -> void:
	var of: Dictionary = _choice(id, key).of.duplicate(true) if _choice(id, key).get("of") is Dictionary else {}
	of[_free_word(of, called)] = {"name": called}
	_set_answers(id, key, of)


## Groups that came only with this answer are there from now on.
func remove_answer(id: String, key: String, word: String) -> void:
	var choice := _choice(id, key)
	var of: Dictionary = choice.of.duplicate(true)
	of.erase(word)
	_as_one(say("do.remove_one", {"what": _called(choice.of[word], word)}), func() -> void:
		_let_groups_go(choice, func(some: Array) -> Array: return some.filter(func(one: Variant) -> bool: return not (one is String and one == word)))
		_set_answers(id, key, of))


func remove_choice(id: String, key: String) -> void:
	var choice := _choice(id, key)
	var now: Dictionary = entry(id).choices.duplicate(true)
	now.erase(key)
	_as_one(say("do.remove_one", {"what": _called(choice, key)}), func() -> void:
		_let_groups_go(choice, func(_some: Array) -> Array: return [])
		change(id, {"choices": now if not now.is_empty() else null})
		if choice.get("value") is String and entry("values." + choice.value) != null and used_by("values." + choice.value).is_empty():
			edits.set_part(["values", choice.value], null))


func _choice(id: String, key: String) -> Dictionary:
	var all: Variant = entry(id).get("choices")
	return all[key] if all is Dictionary and all.get(key) is Dictionary else {}


func _let_groups_go(choice: Dictionary, what_stays: Callable) -> void:
	if not choice.get("value") is String:
		return
	for one in ids("groups"):
		var before := picked_for(entry(one), choice.value)
		var after: Array = what_stays.call(before)
		if after.size() != before.size():
			set_picked_for(one, choice.value, after)


# The value has to know the same words as the choice.
func _set_answers(id: String, key: String, of: Dictionary) -> void:
	var choice := _choice(id, key).duplicate(true)
	choice["of"] = of
	_as_one(say("do.change_one", {"what": title(id)}), func() -> void:
		put_in(id, "choices." + key, choice)
		var value: String = "values." + choice.value if choice.get("value") is String else ""
		if entry(value) != null:
			var start: Variant = entry(value).get("start")
			change(value, {"of": of.keys(), "start": start if start is String and of.has(start) else (of.keys()[0] if not of.is_empty() else "")}))


func _free_word(used: Dictionary, called: String) -> String:
	var base := as_name(called, "answer")
	var word := base
	var i := 2
	while used.has(word):
		word = "%s_%d" % [base, i]
		i += 1
	return word


# --- Orders for the start ------------------------------------------------------------------------

## The first order for these groups, one step for undo. `where` is what it needs, such as {"place": "bridge"}.
## The game's AI would take no notice of it, so triggers lead the group from then on. Says whether that changed.
func first_order(some: Array, word: String, where: Dictionary) -> bool:
	var from_ai := some.any(func(id: String) -> bool: return leader(entry(id)) == "ai")
	_as_one(say("do.order"), func() -> void:
		for id in some:
			var fields := {"order": {"do": word}.merged(where)}
			if leader(entry(id)) == "ai":
				fields["owner"] = "story"
			change(id, fields))
	return from_ai


# --- Posts ---------------------------------------------------------------------------------------

## Who can hold a post, in order. They have to be soldiers, or nobody could see them fall.
func set_holders(id: String, people: Array) -> void:
	_as_one(say("do.change_one", {"what": title(id)}), func() -> void:
		for person in people:
			if person is String and entry("people." + person) != null and not _yes(entry("people." + person).get("soldier")):
				change("people." + person, {"soldier": true})
		change(id, {"held_by": people}))


# --- What is no single entry ---------------------------------------------------------------------

## The lines and drawings before the battle, as a copy.
func briefing() -> Array:
	return edits.scenario.briefing.duplicate(true) if edits.scenario.get("briefing") is Array else []


func set_briefing(all: Array) -> void:
	_as_one(say("do.change_one", {"what": say("layer.briefing")}), func() -> void: edits.set_part(["briefing"], all if not all.is_empty() else null))


func has_one_level() -> bool:
	return edits.scenario.get("difficulty") is String and edits.scenario.difficulty == "none"


func level_name(level: String) -> String:
	return str(words.get("difficulty", {}).get("levels", {}).get(level, {}).get("menu", readable(level)))


func has_own_level(level: String) -> bool:
	return edits.scenario.get("difficulty") is Dictionary and edits.scenario.difficulty.get(level) is Dictionary


## What a level changes: what the maker says, or else the usual. As a copy.
func level(name: String) -> Dictionary:
	return (edits.scenario.difficulty[name] if has_own_level(name) else words.get("difficulty", {}).get("usual", {}).get(name, {})).duplicate(true)


func set_difficulty(value: Variant) -> void:
	_as_one(say("do.change_one", {"what": say("layer.difficulty")}), func() -> void: edits.set_part(["difficulty"], value))


## With null it is the usual again.
func set_level(name: String, changes: Variant) -> void:
	var all: Dictionary = edits.scenario.difficulty.duplicate(true) if edits.scenario.get("difficulty") is Dictionary else {}
	if changes == null:
		all.erase(name)
	else:
		all[name] = changes
	set_difficulty(all if not all.is_empty() else null)


## What the player reads about a level before choosing it. As it stands in the scenario, or "".
func level_says(name: String) -> String:
	var all: Variant = edits.scenario.difficulty.get("says") if edits.scenario.get("difficulty") is Dictionary else null
	return all[name] if all is Dictionary and all.get(name) is String else ""


func set_level_says(name: String, text: String) -> void:
	var all: Dictionary = edits.scenario.difficulty.duplicate(true) if edits.scenario.get("difficulty") is Dictionary else {}
	if not all.get("says") is Dictionary:
		all["says"] = {}
	all.says[name] = text.strip_edges()
	if all.says[name] == "":
		all.says.erase(name)
	if all.says.is_empty():
		all.erase("says")
	set_difficulty(all if not all.is_empty() else null)


## The level that is chosen until a player picks another one, "" if it is the one they picked last in any scenario.
func begins_on() -> String:
	var to: Variant = edits.scenario.difficulty.get("begins") if edits.scenario.get("difficulty") is Dictionary else null
	return to if to is String else ""


func set_begins(level: String) -> void:
	var all: Dictionary = edits.scenario.difficulty.duplicate(true) if edits.scenario.get("difficulty") is Dictionary else {}
	all["begins"] = level
	if level == "":
		all.erase("begins")
	set_difficulty(all if not all.is_empty() else null)


## `whose` is "ours" or "theirs". 100 percent changes nothing, so it isn't kept.
func set_in_level(name: String, whose: String, field: String, percent: int) -> void:
	var all := level(name)
	if not all.get(whose) is Dictionary:
		all[whose] = {}
	all[whose].erase(field)
	if percent != 100:
		all[whose][field] = percent
	if all[whose].is_empty():
		all.erase(whose)
	set_level(name, all)


func stages() -> Array:
	return edits.scenario.stages.filter(func(n: Variant) -> bool: return n is String) if edits.scenario.get("stages") is Array else []


func set_stages(all: Array) -> void:
	_as_one(say("do.change_one", {"what": say("stage.all")}), func() -> void: edits.set_part(["stages"], all if not all.is_empty() else null))


## Triggers and steps that name it get the new name.
func rename_stage(old: String, called: String) -> void:
	var all := stages()
	var now := as_name(called, "stage")
	if now == old or now in all:
		return
	_as_one(say("do.change_one", {"what": readable(old)}), func() -> void:
		all[all.find(old)] = now
		set_stages(all)
		for id in ids("triggers"):
			var before: Dictionary = entry(id)
			var after: Dictionary = _with_stage(before, old, now)
			if JSON.stringify(before) != JSON.stringify(after):
				put(id, after))


static func _with_stage(value: Variant, old: String, now: String) -> Variant:
	if value is Array:
		return value.map(func(one: Variant) -> Variant: return _with_stage(one, old, now))
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = now if key is String and key == "stage" and value[key] is String and value[key] == old else _with_stage(value[key], old, now)
		return out
	return value


## Which triggers belong to it or go to it.
func uses_stage(stage: String) -> Array:
	return ids("triggers").filter(func(id: String) -> bool: return JSON.stringify(_with_stage(entry(id), stage, "")) != JSON.stringify(entry(id)))


## Several groups under one name: {name: [group, ...]}.
func lists() -> Dictionary:
	var out := {}
	for n in all_of("lists"):
		if all_of("lists")[n] is Array:
			out[str(n)] = all_of("lists")[n].filter(func(g: Variant) -> bool: return g is String)
	return out


## An empty one goes.
func set_list(name: String, groups: Array) -> void:
	_as_one(say("do.change_one", {"what": readable(name)}), func() -> void:
		if not edits.scenario.get("lists") is Dictionary:
			edits.set_part(["lists"], {})
		edits.set_part(["lists", name], groups if not groups.is_empty() else null)
		if all_of("lists").is_empty():
			edits.set_part(["lists"], null))


## An ending with this very name, such as the words for "won".
func add_ending(name: String, e: Dictionary) -> void:
	_as_one(say("do.add", {"what": say("one.ending")}), func() -> void:
		if not edits.scenario.get("endings") is Dictionary:
			edits.set_part(["endings"], {})
		edits.set_part(["endings", name], e))


## Groups that this one could sit in at the start: those with a vehicle, if they don't sit in this one.
func can_carry(id: String) -> Array:
	return ids("groups").filter(func(other: String) -> bool:
		var e: Variant = entry(other)
		if other == id or not e.get("units") is Array or not e.units.any(is_vehicle):
			return false
		for i in 8:
			if not e is Dictionary or not e.get("rides") is String:
				return true
			if e.rides == name_of(id):
				return false
			e = entry("groups." + e.rides)
		return false)


## Where an entry is used: [{"id", "spot"}].
func used_by(id: String) -> Array:
	return edits.used_by(id)
