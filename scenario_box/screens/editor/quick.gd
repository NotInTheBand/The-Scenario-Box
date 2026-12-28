extends RefCounted
## Quick ways from what is chosen on the map to what should happen with it: a trigger (T), a goal (G), and orders one after
## the other (Shift and a right click). All of them make plain triggers, goals and areas, which can be changed like any other.

const LEFT := ["gone", "half", "alive", "men", "vehicles"]     # conditions that ask who is left of a group
const BY_A_BRIDGE := 120.0          # metres
const MOST := 200                  # of the same kind in one list
const NO_ANSWER := "nothing_yet"
const NEAR := 30                  # metres around somebody whom others come near
const HOLD := "5:00"
const SURVIVE := "10:00"
const PACE := 1.2                  # metres in a second that men make under way, with stops
const PATIENCE := 180              # seconds that an order may take in any case
const REST := "0:02"               # between two rounds of a way that begins again

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission


func say(key: String, values := {}) -> String:
	return look.say("map." + key, values)


func _middle() -> Rect2:
	return Rect2(window._root.size * 0.5 - Vector2(165, 160), Vector2.ZERO)


# --- When this ... then --------------------------------------------------------------------------

## Whether something can happen to this that a trigger can wait for.
func can_happen(id: String) -> bool:
	return mission.part_of(id) in ["groups", "people", "posts", "goals", "talks", "events", "values"] or mission.row_of(id) == "areas"


## "When this ...": first what happens, then what to do. The trigger opens with the next empty blank.
func when_this(near := _middle(), step := {}) -> void:
	if desk.chosen.size() != 1 or not can_happen(desk.chosen[0]):
		return
	var id: String = desk.chosen[0]
	var all := []
	var head := say("when.title" if mission.part_of(id) != "places" else "when.title_at", {"who": desk.title_of(id)})
	if mission.waits_for_help(id):
		all.append([["rescue"], say("goal.this.rescue"), "", desk.title_of(id), "", say("ready.rescue.also")])
	for one in _what_happens(id):
		all.append([one, one[1], "", head, "", look.words.get("map.also." + str(one[0].keys()[0]), "")])
	# Whole patterns, too, for makers who look for "waves" or "ambush" here.
	if mission.part_of(id) == "groups" or mission.row_of(id) == "areas":
		for name in window.ready_made.fit_for(id):
			all.append([[name], say("ready." + name), "", say("ready.head"), "", look.words.get("map.ready.%s.also" % name, "")])
	# Places by name, too: "reaches Altmark". A town gets its area when it's taken.
	if mission.part_of(id) in ["groups", "people"]:
		var group: String = mission.name_of(mission.group_with(mission.name_of(id))) if mission.part_of(id) == "people" else mission.name_of(id)
		if group != "":
			for place in mission.ids("areas").slice(0, MOST).map(func(one: String) -> Array: return [one, desk.title_of(one)]) + desk.spots_without_area(window.view.to_map(window.view.size * 0.5)).slice(0, MOST):
				var title: String = say("when.enters_named", {"place": place[1]})
				all.append([[{"enters": mission.name_of(place[0]) if mission.part_of(place[0]) == "places" else {"town": place[0]}, "who": group}, title], title, "", say("then.by_name"), "", look.words.get("map.also.enters", "")])
	if not step.is_empty():
		all = all.filter(func(one: Array) -> bool: return one[0].size() > 1)
	all = window.parts.with_signs(all, "conditions", mission.tell, func(one: Array) -> Variant: return one[0][0])
	window.blank.choose_from(near, all, say("list.search") if step.is_empty() else say("when.for_step"), func(what: Array) -> void:
		if what[0] is Dictionary and what[0].get("enters") is Dictionary:
			var made: String = desk.area_on_town(what[0].enters.town)
			if made == "":
				window.toast(desk.edits.why)
				return
			what = [{"enters": mission.name_of(made), "who": what[0].who}, what[1]]
		if what.size() == 1:
			window.ready_made.open.call_deferred(what[0])
			return
		_then_what.call_deferred(near, id, what[0], what[1], _around.bind(id, what[0]) if what[0].has("near") else Callable(), step), _elsewhere.bind(near, id) if step.is_empty() else Callable())


## The same with nothing chosen, for somebody who doesn't know yet what a mission could need: what fits this one stands first,
## then the ready-made ones, and at the end every condition there is.
func ask_what_happens(near := _middle(), step := {}) -> void:
	var all := [[["opening"], say("when.opening"), "", say("goal.of.likely"), "", say("ready.opening") + " " + say("ready.opening.also")]]
	for one in likely_conditions():
		all.append([[one[0], one[1], one[2]], say("when.of", {"who": desk.title_of(one[0]), "what": one[2]}), "", say("goal.of.likely"), "", look.words.get("map.also." + str(one[1].keys()[0]), "")])
	var later := say("comes.after")
	all.append([["", {"after": null}, later], later.left(1).to_upper() + later.substr(1), "", say("goal.of.likely"), "", say("comes.also_time")])
	for name in window.ready_made.ALL:
		if name != "opening":
			all.append([[name], say("ready." + name), "", say("ready.head"), "", look.words.get("map.ready.%s.also" % name, "")])
	for one in conditions_by_name():
		var when: Dictionary = one[0].duplicate()
		var id: String = str(when.get("of", ""))
		when.erase("of")
		# Whoever is there is so from the start, so nothing begins with that.
		if not when.has("alive") and not all.any(func(o: Array) -> bool: return o[1] == one[1]):
			all.append([[id, when, one[1]], one[1], "", one[3], "", one[5]])
	all.append([[], say("when.any_other"), "", say("goal.of.else")])
	if not step.is_empty():
		all = all.filter(func(one: Array) -> bool: return one[0].size() > 1)
	all = window.parts.with_signs(all, "conditions", mission.tell, func(one: Array) -> Variant: return one[0][1] if one[0].size() > 1 else one[0][0] if one[0].size() == 1 else null)
	window.blank.choose_from(near, all, say("when.search") if step.is_empty() else say("when.for_step"), func(what: Array) -> void:
		if what.is_empty():
			window.new_entry.call_deferred("triggers")
		elif what.size() == 1:
			window.ready_made.open.call_deferred(what[0])
		else:
			_then_what.call_deferred(near, what[0], with_time(what[1], "conditions"), what[2], _around.bind(what[0], what[1]) if what[1].has("near") else Callable(), step), _elsewhere.bind(near, "") if step.is_empty() else Callable())


# What somebody may mean who is asked "when?" and types what should happen then, or what players have to do.
func _elsewhere(near: Rect2, id: String) -> Array:
	var out := []
	for one in _things_to_do(id):
		if one[0] is Dictionary and one[0].is_empty():
			continue
		var step: Dictionary = {"order": null, "do": null} if one[0] is String else one[0].duplicate(true)
		if mission.part_of(id) == "groups":
			_about(step, mission.name_of(id))
		var row: Array = one.duplicate()
		row[0] = (when_this if id != "" else ask_what_happens).bind(near, step)
		row[3] = "blank.then"
		out.append(row)
	for one in _all_goals(id if id != "" and mission.part_of(id) in ["groups", "people", "places"] else ""):
		var row: Array = one.duplicate()
		row[0] = _take_goal.bind(one[0].duplicate(), id)
		row[3] = "blank.as_goal"
		out.append(row)
	return out


# With a group chosen, the step is about that one.
func _about(step: Dictionary, group: String) -> void:
	var word: String = window.tell.word_of(step, "steps")
	if step.get(word, "") == null and str(window.tell.fields(word, "steps", step).get(word)) in ["group", "who"]:
		step[word] = group


## What becomes of something that the campaign remembers, in the mission that is open.
func when_value(value: String, near: Rect2) -> void:
	var id := "values." + value
	var all := _what_happens(id)
	if str(mission.value_of(value).get("type")) == "switch":
		all.append([{"value": value, "equals": false}, say("when.value_off")])
	window.blank.choose_from(near, all.map(func(one: Array) -> Array: return [one, one[1], "", mission.title(id)]), say("list.search"), func(what: Array) -> void:
		_then_what.call_deferred(near, id, what[0], what[1]))


# Somebody comes near a group or person: that needs an area that goes along with them, and one is enough for all triggers.
func _around(id: String, condition: Dictionary) -> Dictionary:
	var area := area_around(id)
	return {"enters": area, "who": condition.near} if area != "" else {}


## The area that goes along with somebody. It is made if there is none yet.
func area_around(id: String) -> String:
	var who: String = mission.name_of(id)
	var areas: Dictionary = mission.all_of("places")
	var area := ""
	for n in areas:
		if area == "" and areas[n] is Dictionary and window.parts.same(areas[n].get("around"), who):
			area = str(n)
	if area == "":
		area = mission.name_of(mission.add("places", {"name": say("when.near_area", {"who": desk.title_of(id)}), "around": who, "radius": NEAR}, say("when.near_area", {"who": desk.title_of(id)})))
	return area


# How many they are, for words that make no sense about a single one.
func _is_alone(group: String) -> bool:
	var e: Variant = mission.entry(group)
	return e is Dictionary and e.get("units") is Array and e.units.size() <= 1 and (e.units.is_empty() or mission.is_vehicle(e.units[0]) or mission.men_in(e.units[0]) <= 1)


# [[condition, its words], ...]
func _what_happens(id: String) -> Array:
	var name: String = mission.name_of(id)
	var all := []
	match mission.part_of(id):
		"places":
			var sides := _sides_with_groups()
			for side in sides:
				all.append([{"enters": name, "who": side}, say("when.side_enters", {"side": mission.title("sides." + side)})])
			for side in sides:
				all.append([{"holds": name, "side": side}, say("when.side_holds", {"side": mission.title("sides." + side)})])
			all.append([{"enters": name, "who": null}, say("when.group_enters")])
			if desk.has_building(id):
				all.append([{"ruined": name}, say("when.ruined")])
		"goals":
			for word in ["done", "failed", "started"]:
				all.append([{word: name}, say("when." + word)])
		"talks":
			all.append([{"said": name}, say("when.said")])
		"posts":
			all.append([{"vacant": name}, say("when.vacant")])
			var holders: Variant = mission.entry(id).get("held_by")
			# Whoever is first has it from the start, so only the others can take it over.
			for who in holders.slice(1, MOST) if holders is Array else []:
				all.append([{"held": name, "by": who}, say("when.taken_over", {"who": mission.title("people." + str(who))})])
		"events":
			all.append([{"after": "0:30", "since": name}, say("when.has_run")])
		"values":
			if str(mission.value_of(name).get("type")) == "number":
				all.append([{"value": name, "at_least": null}, say("when.number")])
				# Only what some trigger lets count down can run out. For a plain counter it would never come true.
				if JSON.stringify(mission.all_of("events")).contains('"countdown":%s' % JSON.stringify(name)):
					all.append([{"ran_out": name}, say("when.ran_out")])
			elif str(mission.value_of(name).get("type")) == "word":
				var words: Variant = mission.value_of(name).get("of")
				for word in words.slice(0, MOST) if words is Array else []:
					all.append([{"value": name, "equals": word}, say("when.value_is", {"answer": mission.answer_name(name, str(word))})])
			else:
				all.append([{"value": name}, say("when.value")])
		_:
			var person: bool = mission.part_of(id) == "people"
			var group: String = mission.name_of(mission.group_with(name)) if person else name
			for one in [["dead", {"dead": name}, true], ["wounded", {"wounded": name}, true], ["captured", {"captured": name}, true], ["notices", {"notices": name}, null], ["enters", {"enters": null, "who": group}, null],
					["lost_one", _lost_one(id) if mission.part_of(id) == "groups" else {}, false], ["half", {"half": name}, false], ["gone", {"gone": name}, false], ["captured", {"captured": name}, false], ["arrived", {"arrived": name}, false], ["shot_at", {"shot_at": name}, null], ["low_ammo", {"low_ammo": name}, false]]:
				if (one[2] == null or one[2] == person) and not (one[0] == "enters" and group == "") and not (one[0] == "half" and _is_alone(id)) and not one[1].is_empty():
					all.append([one[1], say("when." + one[0])])
			if group != "":
				for side in _sides_with_groups():
					# "Around Tomas" doesn't count Tomas, so their own side can come near only if it has others.
					if side != mission.side_of("groups." + group) or mission.ids("groups").any(func(one: String) -> bool: return one != "groups." + group and mission.side_of(one) == side):
						all.append([{"near": side}, say("when.side_near" if side != mission.side_of("groups." + group) else "when.others_near", {"side": mission.title("sides." + side)})])
				all.append([{"near": null}, say("when.group_near")])
	return all.filter(func(one: Array) -> bool:
		if one[0].has("near"):
			return true
		var about: Dictionary = window.tell.about(str(one[0].keys()[0]), "conditions")
		return not about.is_empty() and not about.get("soon", false))


# Sides that have somebody on the map or coming later. Those that players lead go first.
func _sides_with_groups() -> Array:
	var led: Array = mission.led_by_players()
	var out := led.duplicate()
	for id in mission.ids("groups"):
		var side: String = mission.side_of(id)
		if side != "" and not side in out and mission.all_of("sides").has(side):
			out.append(side)
	return out


## `before` makes what the condition needs, in the same step as the trigger, and gives the condition.
func _then_what(near: Rect2, id: String, condition: Dictionary, words: String, before := Callable(), step := {}) -> void:
	var named := words if condition.is_empty() or id == "" else say("then.name" if mission.part_of(id) in ["groups", "people"] and not condition.has("near") else "then.name_at", {"who": desk.title_of(id), "what": words}).left(48)
	if not step.is_empty():
		_new_trigger(named, condition, step, before)
		return
	window.blank.choose_from(near, window.parts.with_signs(_things_to_do(id), "steps", mission.tell), say("list.search"), func(what: Variant) -> void:
		_new_trigger(named, condition, {"order": null, "do": null} if what is String else with_time(what, "steps"), before))


# Every step there is, as rows of a list, first what is usual.
func _things_to_do(id: String) -> Array:
	var head := say("then.title")
	var all := [["order", say("then.order"), "", head]]
	var may_come := func(part: String) -> Array:
		return mission.all_of(part).keys().filter(func(n: Variant) -> bool: return mission.all_of(part)[n] is Dictionary and mission._yes(mission.all_of(part)[n].get("waits"))).slice(0, MOST)
	for n in may_come.call("groups"):
		all.append([{"send": n}, say("then.send", {"who": mission.title("groups." + n)}), "", head])
	all.append([{"talk": null}, say("then.talk"), "", head])
	# What becomes of the group itself.
	if mission.part_of(id) == "groups":
		var led: String = mission.leader(mission.entry(id))
		var seat: String = str(mission.entry(id).get("seat", mission.first_seat(mission.side_of(id))))
		if led != "player" and seat != "":
			all.append([{"owner": mission.name_of(id), "to": "player", "seat": seat}, say("then.to_player", {"who": desk.title_of(id)}), "", head, "", look.words.get("map.also.owner", "")])
		all.append([{"remove": mission.name_of(id)}, say("then.remove", {"who": desk.title_of(id)}), "", head, "", look.words.get("map.also.remove", "")])
	for n in may_come.call("goals"):
		all.append([{"start": n}, say("then.start", {"goal": mission.title("goals." + n)}), "", head])
	for goal in mission.ids("goals").slice(0, MOST):
		if goal != id and str(mission.entry(goal).get("do", "")) == "story":
			all.append([{"finish": mission.name_of(goal)}, say("then.finish", {"goal": mission.title(goal)}), "", head])
	all.append([{"set": null, "to": true}, say("then.set"), "", head])
	for how in ["won", "lost"]:
		all.append([{"end": how}, say("then." + how), "", head])
	for one in mission.ids("endings").filter(func(o: String) -> bool: return not mission.name_of(o) in ["won", "lost"]).slice(0, MOST):
		all.append([{"end": mission.name_of(one)}, say("then.end_as", {"ending": mission.title(one)}), "", head])
	all.append([{"end": null}, say("then.end"), "", head])
	for one in all.filter(func(o: Array) -> bool: return o.size() == 4):
		var word: String = one[0] if one[0] is String else one[0].keys()[0]
		one.append_array(["", look.words.get("map.also." + word, "")])
	all.append([{}, say("then.nothing"), "", head])
	# Whom a trigger can order, by name. From an area also what they do there, all at once.
	var there: String = mission.name_of(id) if mission.row_of(id) == "areas" else ""
	for group in mission.ids("groups").filter(func(g: String) -> bool: return mission.leader(mission.entry(g)) != "player").slice(0, MOST):
		var who: String = mission.name_of(group)
		if there != "":
			for word in ["attack", "hold"]:
				all.append([{"order": who, "do": word, "place": there}, say("then.%s_here" % word, {"who": mission.title(group)}), "", say("then.orders")])
		all.append([{"order": who, "do": null}, say("then.order_one", {"who": mission.title(group)}), "", say("then.orders"), "", look.words.get("map.also.order", "")])
	for group in mission.ids("groups").filter(func(g: String) -> bool: return g != id and mission.leader(mission.entry(g)) != "player").slice(0, MOST):
		all.append([{"remove": mission.name_of(group)}, say("then.remove", {"who": mission.title(group)}), "", say("then.orders"), "", look.words.get("map.also.remove", "")])
	all.append_array(_music(say("then.by_name")))
	# Below the usual ones everything else, so that the search finds it, too.
	var here := ["order", "talk", "set", "end"]
	for one in window._mission_sheet.all_words("steps"):
		if not one[0] in here:
			all.append([one[0] if one[0] is Dictionary else window._mission_sheet.fresh(one[0], "steps"), one[1], one[2], one[3]] + one.slice(4))
	# Whoever is there from the start can come only then instead. Nobody who this is about, and only a few would want it.
	for group in mission.ids("groups").slice(0, MOST):
		if group != id and not mission._yes(mission.entry(group).get("waits")):
			all.append([{"send": mission.name_of(group)}, say("then.send", {"who": mission.title(group)}), say("then.send_later"), say("then.by_name"), "", look.words.get("map.also.send", "")])
	return all


## Steps for one group each, ready to take: who is waiting to come, and what the groups do that the triggers can lead. Those of the
## groups that this trigger speaks of have the heading `then.close`.
func steps_by_name(trigger: String) -> Array:
	var out := []
	var about := JSON.stringify(mission.entry(trigger)) if mission.entry(trigger) is Dictionary else ""
	for area in mission.ids("areas"):
		if about.contains('"%s"' % mission.name_of(area)):
			about += JSON.stringify(mission.entry(area))
	for id in mission.ids("groups").slice(0, MOST):
		var name: String = mission.name_of(id)
		var e: Dictionary = mission.entry(id)
		var waits: bool = mission._yes(e.get("waits"))
		var head := say("then.close") if about.contains('"%s"' % name) else say("then.by_name")
		var who := {"who": mission.title(id)}
		# Whom it sends already isn't sent twice.
		if waits and not _sends(mission.entry(trigger).get("do") if mission.entry(trigger) is Dictionary else null, "send", name, 0):
			out.append([{"send": name}, say("then.send", who), "", head, "", look.words.get("map.also.send", "")])
		elif not waits:
			out.append([{"send": name}, say("then.send", who), say("then.send_later"), say("then.by_name"), "", look.words.get("map.also.send", "")])
		if mission.leader(e) != "player":
			out.append([{"order": name, "do": null}, say("then.order_one", who), "", head, "", look.words.get("map.also.order", "")])
			out.append([{"remove": name}, say("then.remove", who), "", head, "", look.words.get("map.also.remove", "")])
	return out + _music(say("then.by_name"))


# Each piece of music and each sound by its name.
func _music(head: String) -> Array:
	var out := []
	for part in ["music", "sounds"]:
		var word: String = part.trim_suffix("s")
		for id in mission.ids_of(part).slice(0, MOST):
			out.append([{word: mission.name_of(id)}, say("then." + word, {"what": mission.title(id)}), "", head, "", look.words.get("map.also." + word, "")])
	return out


## What a trigger of this mission would most likely wait for: [[whom or what it is about, the condition, its words], ...]
func likely_conditions() -> Array:
	var all := []
	var led: Array = mission.led_by_players()
	for id in mission.ids("groups").filter(func(one: String) -> bool: return not mission.side_of(one) in led and not mission._yes(mission.entry(one).get("waits"))).slice(0, 2):
		if not led.is_empty():
			all.append([id, {"notices": led[0], "what": mission.name_of(id)}, say("when.seen")])
		if not _is_alone(id):
			all.append([id, {"half": mission.name_of(id)}, say("when.half")])
	# With the last goal the mission is over, so nothing could follow it.
	for id in mission.ids("goals").slice(0, -1).slice(0, 2):
		all.append([id, {"done": mission.name_of(id)}, say("when.done")])
	for id in mission.ids("groups").filter(func(one: String) -> bool: return mission.side_of(one) in led and mission.entry(one).get("units") is Array and mission.entry(one).units.any(mission.is_vehicle)).slice(0, 1):
		all.append([id, {"shot_at": mission.name_of(id)}, say("when.shot_at")])
	# An area that nothing has to do with yet was drawn for something.
	var named := JSON.stringify([mission.all_of("events"), mission.all_of("groups"), mission.all_of("goals")])
	for id in mission.ids("areas").filter(func(one: String) -> bool: return not named.contains("\"%s\"" % mission.name_of(one))).slice(0, 2):
		if not led.is_empty():
			all.append([id, {"enters": mission.name_of(id), "who": led[0]}, say("when.side_enters", {"side": mission.title("sides." + str(led[0]))})])
	return all


## What can be so of the switches, goals, talks, areas and groups of this mission, so that typing their name finds it.
func conditions_by_name() -> Array:
	var out := []
	for part in ["values", "goals", "talks", "areas", "groups", "people", "posts"]:
		for id in mission.ids(part).slice(0, MOST):
			for one in _what_happens(id):
				var entry: Dictionary = one[0] if not one[0].has("near") else one[0].merged({"of": id})
				out.append([entry, say("when.of", {"who": desk.title_of(id), "what": one[1]}), "", say("then.by_name"), "", look.words.get("map.also." + ("enters" if one[0].has("near") else str(one[0].keys()[0])), "")])
	# Groups under one name, and who is still there: "as long as the guns stand".
	var several: Array = mission.lists().keys().slice(0, MOST).map(func(n: String) -> Array: return [n, mission.readable(n)])
	for one in several:
		out.append([{"gone": one[0]}, say("when.of", {"who": one[1], "what": say("when.gone")}), "", say("then.by_name"), "", look.words.get("map.also.gone", "")])
	for one in several + mission.ids("groups").slice(0, MOST).map(func(id: String) -> Array: return [mission.name_of(id), desk.title_of(id)]):
		out.append([{"alive": one[0]}, say("when.of", {"who": one[1], "what": say("when.alive")}), "", say("then.by_name"), "", look.words.get("map.also.alive", "")])
	# "Our squad reaches Mill", for as many as a list can hold.
	for id in mission.ids("groups").slice(0, 24):
		for place in mission.ids("areas").slice(0, 12):
			out.append([{"enters": mission.name_of(place), "who": mission.name_of(id)}, say("when.of", {"who": desk.title_of(id), "what": say("when.enters_named", {"place": desk.title_of(place)})}), "", say("then.by_name"), "", look.words.get("map.also.enters", "")])
	return out


# --- A group for a trigger -----------------------------------------------------------------------

## A group that a trigger needs and that isn't there yet: which unit, then a click on the map. `then` gets its name. With a `role`
## it is one that this player leads, and `more` are fields that it gets as well.
func new_group(near: Rect2, comes_later: bool, then: Callable, role := "", more := {}) -> void:
	var led: Array = mission.led_by_players()
	var sides: Array = [mission.side_of(role)] if role != "" else mission.all_of("sides").keys().filter(func(n: Variant) -> bool: return not n in led) + led
	var all := []
	for side in sides:
		for kind in mission.all_units():
			all.append([[side, kind], mission.unit_name(kind), "", mission.title("sides." + str(side))])
	window.blank.choose_from.call_deferred(near, all, say("list.search"), func(what: Array) -> void:
		window.pick_on_map("spot", say("new.group_later" if comes_later else "new.group_click"), func(p: Vector2) -> void:
			var fields: Dictionary = more.duplicate(true)
			if comes_later:
				fields["waits"] = true
			# Who is ordered by triggers does it to the letter only while triggers lead them.
			if role != "":
				fields["seat"] = mission.name_of(role)
			elif not comes_later and not what[0] in led:
				fields["owner"] = "story"
			var id: String = desk.new_group(what[1], what[0], p, fields)
			if id == "":
				window.toast(desk.edits.why)
			else:
				then.call(mission.name_of(id))))


## Hands `done` the condition of a row in that list. "West comes near Tomas" needs an area that goes along with him first.
func take_condition(entry: Dictionary, done: Callable) -> void:
	if not entry.has("near"):
		done.call(with_time(entry, "conditions"))
		return
	mission._as_one(say("do.add", {"what": say("one.area")}), func() -> void:
		var made := _around(str(entry.of), entry)
		if not made.is_empty():
			done.call(made))


## The same entry with the time that was typed while looking for it: "after 2 minutes", "wait 30 seconds", "after 1:30".
func with_time(entry: Dictionary, part: String) -> Dictionary:
	var out: Dictionary = entry.duplicate(true)
	var word: String = window.tell.word_of(out, part)
	var time := time_in(window.blank.typed)
	if word != "" and time != "" and out.get(word, "") == null and str(window.tell.fields(word, part, out).get(word)) == "time":
		out[word] = time
	return out


## The time in what somebody typed, as "2:00", or "".
func time_in(text: String) -> String:
	var found := RegEx.create_from_string("(?i)(\\d{1,3}):([0-5]\\d)(?!\\d)|(\\d{1,4})\\s*(%s)?" % "|".join(say("list.minutes").split(" ", false))).search(text.left(80))
	if found == null:
		return ""
	if found.get_string(1) != "":
		return "%d:%s" % [int(found.get_string(1)), found.get_string(2)]
	var seconds := int(found.get_string(3)) * (60 if found.get_string(4) != "" else 1)
	return "%d:%02d" % [seconds / 60, seconds % 60] if seconds < 60000 else ""


# --- When somebody comes -------------------------------------------------------------------------

## The triggers that send this group in, or open this goal.
func senders_of(id: String) -> Array:
	var word := "start" if mission.part_of(id) == "goals" else "send"
	return mission.ids("triggers").filter(func(one: String) -> bool: return _sends(mission.entry(one).get("do"), word, mission.name_of(id), 0))


func _sends(what: Variant, word: String, name: String, deep: int) -> bool:
	if what is Array:
		return deep < 12 and what.any(func(one: Variant) -> bool: return _sends(one, word, name, deep + 1))
	if not what is Dictionary:
		return false
	if what.get(word) is String and what[word] == name:
		return true
	return deep < 12 and window.tell.inside(what).any(func(key: String) -> bool: return _sends(what.get(key), word, name, deep + 1))


## "When do they come?" for a group, a goal or a stage that comes later: the trigger for it is whole with one click, and the
## page stays.
func ask_when(late: String, near := _middle()) -> void:
	var part_of_late := late.get_slice(".", 0)          # a stage is only a name, so `part_of` doesn't know it
	var word: String = {"goals": "start", "stages": "stage"}.get(part_of_late, "send")
	var called: String = desk.title_of(late) if part_of_late != "stages" else mission.shown("stage", mission.name_of(late))
	var all := [[{"after": null}, say("comes.after"), "", say("comes.time"), "", say("comes.also_time")]]
	for part in ["goals", "areas", "groups", "talks", "people", "posts", "values"]:
		for id in mission.ids(part).slice(0, MOST):
			for one in _what_happens(id) if id != late else []:
				if not one[0].has("near"):
					all.append([one[0], say("when.of", {"who": desk.title_of(id), "what": one[1]}), "", say("layer." + part), "", look.words.get("map.also." + str(one[0].keys()[0]), "")])
	window.blank.choose_from(near, all, say({"goals": "comes.search_goal", "stages": "comes.search_stage"}.get(part_of_late, "comes.search")), func(when: Dictionary) -> void:
		var named := say("then." + word, {"goal": called, "who": called, "stage": called}).left(48)
		named = named.left(1).to_upper() + named.substr(1)
		var step := {word: mission.name_of(late)}
		# What still has a blank is filled in at the trigger itself.
		if when.values().has(null):
			_new_trigger(named, when, step)
		elif _make_trigger(named, when.duplicate(true), step) != "":
			window.toast(say("comes.made", {"who": called, "when": window.tell.plain(window.tell.condition(when, "when"))})))


## Which group gets one more like it on this level. On easy the players' own come first, on hard the enemy's.
func one_more_on(level: String, near := _middle()) -> void:
	var led: Array = mission.led_by_players()
	var there: Array = mission.ids("groups").filter(func(id: String) -> bool:
		var with: Variant = mission.entry(id).get("with")
		return not (with is Dictionary and with.has("difficulty")))
	var ours := func(id: String) -> bool: return mission.side_of(id) in led
	var first: Array = there.filter(func(id: String) -> bool: return ours.call(id) == (level == "easy"))
	var all: Array = (first + there.filter(func(id: String) -> bool: return not id in first)).map(func(id: String) -> Array:
		return [id, desk.title_of(id), mission.about(id), mission.title("sides." + mission.side_of(id))])
	window.blank.choose_from(near, all, say("difficulty.like_whom"), func(id: String) -> void:
		var made: String = mission.one_more_on(id, level)
		if made != "":
			window.toast(say("difficulty.one_more_made", {"who": desk.title_of(made), "level": mission.level_name(level)})))


## Whether this trigger brings somebody whom the players would have to fight.
func brings_enemies(id: String) -> bool:
	var led: Array = mission.led_by_players()
	return mission.ids("groups").any(func(group: String) -> bool: return not mission.side_of(group) in led and _sends(mission.entry(id).get("do"), "send", mission.name_of(group), 0))


## Whether this trigger has a group go or attack somewhere, which nobody sees if the mission is over at once.
func makes_go(id: String) -> bool:
	var steps: Variant = mission.entry(id).get("do")
	return steps is Array and steps.any(func(one: Variant) -> bool: return one is Dictionary and one.has("order") and one.get("do") in ["move", "attack"])


func _make_trigger(named: String, condition: Dictionary, step: Dictionary, before := Callable()) -> String:
	var out := [""]              # a function inside gets only copies of the plain variables outside
	mission._as_one(say("do.add", {"what": say("one.trigger")}), func() -> void:
		var when: Dictionary = before.call() if before.is_valid() else condition
		# A time makes a poor name, so it is called after what its condition says, also once somebody changes that.
		if when.size() == 1 and when.has("after"):
			named = say("new.trigger_name")
		if not when.is_empty():
			out[0] = mission.add("events", {"name": named.left(1).to_upper() + named.substr(1), "when": when, "do": [step] if not step.is_empty() else []}, named))
	if out[0] == "":
		window.toast(desk.edits.why)
	return out[0]


func _new_trigger(named: String, condition: Dictionary, step: Dictionary, before := Callable()) -> void:
	var made := [""]
	mission._as_one(say("do.change"), func() -> void:
		made[0] = _make_trigger(named, condition, step, before)
		if made[0] != "":
			comes_later(step))
	_show_new(made[0], condition)


## Whoever is sent in can't stand there already, so they come later from now on.
func comes_later(step: Dictionary) -> void:
	var group: Variant = mission.entry("groups." + str(step.get("send")))
	if step.get("send") is String and group is Dictionary and not mission._yes(group.get("waits")) and not mission._yes(step.get("anew")):
		mission.change("groups." + step.send, {"waits": true})
		window.toast(window._say("then.comes_later", {"who": mission.title("groups." + step.send)}))


func _show_new(made: String, condition: Dictionary) -> void:
	if made == "":
		return
	window.filling(made)
	desk.choose([made])
	if window._mission_sheet.view == "script":
		window._mission_sheet.show_as("lines")
	window._mission_sheet.next_blank("when" if condition.values().has(null) else "do.0")


# --- What an answer leads to ---------------------------------------------------------------------

const SOMEBODY_NEW := "somebody new"

## Who can be chosen for a line of a talk, as pairs for a chooser. The last one asks for a name.
func speakers() -> Array:
	return mission.options("person").map(func(one: Array) -> Array: return [one[0], one[1]]) + [[SOMEBODY_NEW, say("talk.new_speaker")]]


## Until somebody new has a name, the line keeps whom it had, and so does the list.
func keep_speaker(list: OptionButton) -> void:
	var was := list.selected
	list.item_selected.connect(func(i: int) -> void:
		if i == list.item_count - 1:
			list.select(was))


func set_speaker(who: String, talk: String, line: String) -> void:
	if who != SOMEBODY_NEW:
		mission.put_in(talk, line + ".who", who)
		return
	window.ask_for_text(say("talk.who_speaks"), "", say("ok"), func(text: String) -> void:
		mission._as_one(say("do.add", {"what": say("one.person")}), func() -> void:
			var led: Array = mission.led_by_players()
			var made: String = mission.add("people", {"name": text, "side": led[0] if not led.is_empty() else desk.side}, text)
			if made == "":
				desk.tell(desk.edits.why)
			else:
				mission.put_in(talk, line + ".who", mission.name_of(made))))


## Somebody says this once a group comes past a point, `where` = [the group, the point], or after that many seconds if that is empty.
func speak(text: String, where: Array, seconds: float) -> void:
	if text.strip_edges() == "":
		return
	var made := ["", ""]
	mission._as_one(say("do.add", {"what": say("one.talk")}), func() -> void:
		var when := {"after": look.clock(roundf(seconds / 5.0) * 5.0)}
		if not where.is_empty():
			made[0] = mission.add("places", {"name": say("quick.on_the_way"), "at": [roundf(where[1].x), roundf(where[1].y)], "radius": 40}, say("quick.on_the_way"))
			when = {"enters": mission.name_of(made[0]), "who": where[0]}
		window.blank._begin_talk(text, func(talk: String) -> void:
			if mission.led_by_players().size() > 1:      # what comes with the clock is for both, and what one side finds is its own
				mission.change("talks." + talk, {"heard_by": "everyone" if where.is_empty() else mission.side_of("groups." + where[0])})
			made[1] = mission.add("events", {"name": mission.title("talks." + talk), "when": when, "do": [{"talk": talk}]}, talk)))
	if made[1] == "":
		return
	desk.choose([made[0] if made[0] != "" else made[1]])
	window.toast(say("quick.speaks_there", {"who": desk.title_of("groups." + where[0])}) if made[0] != "" else say("quick.speaks_then", {"at": look.clock(roundf(seconds / 5.0) * 5.0)}), 6.0)


## The triggers that wait for exactly this answer in a talk.
func after_answer(talk: String, i: int) -> Array:
	var sets := _sets(talk, i)
	return mission.ids("triggers").filter(func(id: String) -> bool:
		var e: Variant = mission.entry(id)
		return e is Dictionary and sets.keys().any(func(v: Variant) -> bool: return _asks(e.get("when"), str(v), sets[v], 0)))


func _sets(talk: String, i: int) -> Dictionary:
	var c: Variant = mission.at_spot(mission.entry(talk), "then_ask.choices.%d" % i)
	return c.set if c is Dictionary and c.get("set") is Dictionary else {}


func _asks(when: Variant, value: String, is_now: Variant, deep: int) -> bool:
	if when is Array:
		return deep < 12 and when.any(func(one: Variant) -> bool: return _asks(one, value, is_now, deep + 1))
	if not when is Dictionary:
		return false
	if window.parts.same(when.get("value"), value):
		return window.parts.same(when.get("equals", true), is_now)
	return deep < 12 and (_asks(when.get("all"), value, is_now, deep + 1) or _asks(when.get("any"), value, is_now, deep + 1))


## "When they answer yes ...": the word that remembers the answers comes along by itself.
func when_answered(talk: String, i: int, near: Rect2) -> void:
	var words: String = mission.read(str(mission.at_spot(mission.entry(talk), "then_ask.choices.%d.say" % i)))
	_then_what(near, talk, {}, say("ask.answered", {"answer": look.plain(words, 24)}), _remember.bind(talk, i))


# Gives the condition that this answer was given.
func _remember(talk: String, i: int) -> Dictionary:
	var choices: Array = mission.at_spot(mission.entry(talk), "then_ask.choices").duplicate(true)
	var sets := _sets(talk, i)
	for v in sets:
		return {"value": str(v)} if window.parts.same(sets[v], true) else {"value": str(v), "equals": sets[v]}
	# One word for all answers of this question. An answer that came later gets its place in it.
	var value := ""
	for c in choices:
		for v in c.set if c is Dictionary and c.get("set") is Dictionary else {}:
			if value == "" and window.parts.same(mission.all_of("values").get(v, {}).get("type"), "word"):
				value = str(v)
	var of: Array = mission.all_of("values")[value].get("of", []).duplicate() if value != "" else [NO_ANSWER]
	for c in choices:
		if not c is Dictionary or not c.get("say") is String or c.has("set"):
			continue
		var base: String = mission.as_name(mission.read(c.say), "answer").left(30)
		var word := base
		var n := 2
		while word in of:
			word = "%s_%d" % [base, n]
			n += 1
		of.append(word)
		c["set"] = {"": word}
	if value == "":
		value = mission.name_of(mission.add("values", {"type": "word", "of": of, "start": NO_ANSWER}, "answer " + desk.title_of(talk)))
		if value == "":
			return {}
	else:
		mission.change("values." + value, {"of": of})
	for c in choices:
		if c is Dictionary and c.get("set") is Dictionary and c.set.has(""):
			c.set = {value: c.set[""]}
	mission.put_in(talk, "then_ask.choices", choices)
	return {"value": value, "equals": choices[i].set[value]}


# --- A goal --------------------------------------------------------------------------------------

func can_be_goal(id: String) -> bool:
	return mission.part_of(id) in ["groups", "people"] or mission.row_of(id) == "areas"


## Whether these are several groups that players fight, so that one goal can be about all of them.
func can_destroy_all(some: Array) -> bool:
	var led: Array = mission.led_by_players()
	return some.size() > 1 and led.size() == 1 and some.all(func(id: String) -> bool: return mission.part_of(id) == "groups" and not mission.side_of(id) in led)


## One goal for all of them. They get one name for it, unless they have one already.
func destroy_all(some: Array) -> void:
	var names: Array = some.map(mission.name_of)
	var kinds := []
	for id in some:
		var units: Variant = mission.entry(id).get("units")
		kinds.append_array(units if units is Array else [])
	var same: bool = mission.are_same(kinds)
	var text: String = say("goal.as.destroy_unit", mission.unit_words(kinds[0], true)) if same else say("goal.as.destroy_all")
	var called := ""
	for n in mission.lists():
		if mission.lists()[n].size() == names.size() and names.all(func(one: String) -> bool: return one in mission.lists()[n]):
			called = n
			text = say("goal.as.destroy", {"what": mission.readable(n)})
	mission._as_one(say("do.add", {"what": say("one.goal")}), func() -> void:
		if called == "":
			called = mission.free_name("lists", say("goal.all_name", {"what": mission.many_name(kinds[0]) if same else say("lists.groups")}))
			mission.set_list(called, names)
		_new_goal({"do": "destroy", "group": called, "text": text}, true))


## The goal that players get once this one is reached.
func ask_goal_after(id: String, near := _middle()) -> void:
	ask_goal(near, "", mission.name_of(id))


## What happens once a goal is reached, asked for at once.
func when_done(id: String, near := _middle()) -> void:
	_then_what(near, id, {"done": mission.name_of(id)}, say("when.done"))


## A new goal for the step that opens one: it waits for that. Whoever answers something else never gets one that comes after an answer,
## so it is needed to win only once it is open.
func ask_goal_to_open(near: Rect2, text: String, then: Callable) -> void:
	var trigger: String = desk.chosen[0] if desk.chosen.size() == 1 else ""
	_opened = {"waits": true}
	if _comes_after_answer(trigger):
		_opened["once_open"] = true
	if text != "":
		_opened["text"] = text
	_then_opens = then
	ask_goal(near, "", "", true)

var _opened := {}                # what a goal has that a step opens
var _then_opens := Callable()


func _comes_after_answer(trigger: String) -> bool:
	for talk in mission.ids("talks").slice(0, MOST):
		var choices: Variant = mission.at_spot(mission.entry(talk), "then_ask.choices")
		for i in mini(choices.size(), 8) if choices is Array else 0:
			if trigger in after_answer(talk, i):
				return true
	return false


## Every goal that can be made at once: with everything it needs, and a text. With `about` only those for this one thing. With
## `after` it opens once that goal is reached. If players lead both sides, it is for the side `whose`: the other one is the
## enemy then. Left out, that is asked first.
func ask_goal(near := _middle(), about := "", after := "", for_step := false, whose := "") -> void:
	var led: Array = mission.led_by_players()
	if led.size() > 1:
		var before: Variant = mission.entry("goals." + after) if after != "" else null
		if whose == "" and before is Dictionary and before.get("side") in led:
			whose = before.side
		if whose == "":
			window.blank.choose_from(near, led.map(func(n: String) -> Array: return [n, say("goal.for_side", {"side": mission.title("sides." + n)}), ""]), say("goal.whose"), func(side: String) -> void:
				ask_goal.call_deferred(near, about, after, for_step, side))
			return
	var all := _all_goals(about, after, for_step, whose)
	if not all.is_empty():
		var icons: RefCounted = window.parts.icons
		all = all.map(func(one: Array) -> Array: return window.parts.with_sign(one, icons.READY.get(one[0].get("ready"), icons.GOALS.get(one[0].get("do"), "goals"))))
		window.blank.choose_from(near, all, say("goal.search"), _take_goal.bind(about, after, for_step, whose))


## Those that `ask_goal` offers. With players on both sides somebody has to say first `whose` it is, so without that there are none.
func _all_goals(about := "", after := "", for_step := false, whose := "") -> Array:
	var led: Array = mission.led_by_players()
	if led.size() > 1:
		if whose == "":
			return []
		led = [whose]
	var all := _likely_goals(after, led) if about == "" else []
	var likely: Array = all.map(func(one: Array) -> Dictionary: return one[0])
	var alone: bool = about != "" and mission.part_of(about) == "groups" and _is_alone(about)
	var add := func(word: String, field: String, id: String) -> void:
		var what: String = desk.title_of(id)
		all.append([{"do": word, field: mission.name_of(id)}, say("goal.as." + word, {"what": what}) if about == "" else say("goal.this." + word), "", say("goal.of." + word) if about == "" else what])
	var places: Array = mission.ids("areas") if about == "" else ([about] if mission.row_of(about) == "areas" else [])
	var groups: Array = mission.ids("groups") if about == "" else ([about] if mission.part_of(about) == "groups" else [])
	var people: Array = mission.ids("people") if about == "" else ([about] if mission.part_of(about) == "people" else [])
	if about != "" and mission.waits_for_help(about):
		all.append([{"ready": "rescue"}, say("goal.this.rescue"), "", desk.title_of(about), "", say("ready.rescue.also")])
	for word in ["take", "hold", "reach"]:
		for id in places.slice(0, MOST):
			add.call(word, "place", id)
		if about == "":
			for spot in desk.spots_without_area(window.view.to_map(window.view.size * 0.5)).slice(0, MOST):
				all.append([{"do": word, "town": spot[0]}, say("goal.as." + word, {"what": spot[1]}), "", say("goal.of." + word)])
			all.append([{"do": word, "place": null}, say("goal.on_map.place"), "", say("goal.of." + word), "", say("goal.of." + word)])
			if word == "reach":
				all.append([{"do": "reach", "place": null, "share": "all"}, say("goal.everybody_on_map"), "", say("goal.of.bring")])
	for id in groups.slice(0, MOST):
		if not mission.side_of(id) in led:
			add.call("destroy", "group", id)
			var way: Array = way_of(id) if about != "" else []
			# Whoever holds the place where they stand never gets anywhere.
			var stays: bool = way.size() == 1 and way[0].get("do") == "hold" and mission.stands(id) is Vector2 and way[0].get("place") == mission.name_of(desk.area_at(mission.stands(id)))
			if not way.is_empty() and not stays and way[-1].get("place") is String and not goes_round(id):
				var stop := {"who": _their_own(id), "place": mission.title("places." + way[-1].place)}
				all.append([{"do": "destroy", "group": mission.name_of(id), "text": say("goal.stop", stop), "never": {"enters": way[-1].place, "who": mission.name_of(id)}}, say("goal.this.stop", stop), "", desk.title_of(id)])
	if about == "":
		for id in groups.filter(func(one: String) -> bool: return mission.side_of(one) in led).slice(0, MOST):
			all.append([_bring(id), say("goal.bring_on_map", {"who": _told_apart(id)}), "", say("goal.of.bring"), "", ", ".join(_names_in(id))])
		all.append([{"do": "destroy", "group": null}, say("goal.on_map.group"), "", say("goal.of.destroy"), "", say("goal.of.destroy")])
	for id in groups.slice(0, MOST):
		if mission.side_of(id) in led:
			if about == "" and _is_alone(id) and _names_in(id).size() == 1:
				pass                    # the person is offered below, under the same name
			elif about == "":
				all.append([{"do": "keep_alive", "group": mission.name_of(id)}, say("goal.as.keep_alive", {"what": _told_apart(id)}), "", say("goal.of.keep_alive"), "", ", ".join(_names_in(id))])
				var fallen := _lost_one(id)
				if not fallen.is_empty():
					var none: String = say("goal.nobody_falls", {"who": desk.title_of(id)})
					all.append([_as_long_as(fallen, none), none, "", say("goal.of.keep_alive")])
			else:
				add.call("keep_alive", "group", id)
			var lost := _lost_one(id)
			if about != "" and not lost.is_empty():
				all.append([_as_long_as(lost, say("goal.nobody_falls", {"who": desk.title_of(id)})), say("goal.this.nobody_falls"), "", desk.title_of(id)])
			# Bringing them somewhere: to every area by name, or to one that is clicked.
			if about != "":
				# Where they go anyway comes first.
				var aim: Array = way_of(id).map(func(one: Dictionary) -> String: return "places." + str(one.get("place"))).slice(-1)
				var areas: Array = mission.ids("areas")
				for area in (aim.filter(func(one: String) -> bool: return one in areas) + areas.filter(func(one: String) -> bool: return not one in aim)).slice(0, MOST):
					# The circle that goes along with them is where they always are.
					if window.parts.same(mission.entry(area).get("around"), mission.name_of(id)):
						continue
					all.append([{"do": "reach", "group": mission.name_of(id), "place": mission.name_of(area), "share": "all"}, say("goal.this.bring" if not alone else "goal.this.bring_one", {"place": mission.title(area)}), "", desk.title_of(id)])
				for spot in desk.spots_without_area(window.view.to_map(window.view.size * 0.5)).slice(0, MOST):
					all.append([{"do": "reach", "group": mission.name_of(id), "town": spot[0], "share": "all"}, say("goal.this.bring" if not alone else "goal.this.bring_one", {"place": spot[1]}), "", desk.title_of(id)])
				all.append([{"do": "reach", "group": mission.name_of(id), "place": null, "share": "all"}, say("goal.this.bring_on_map" if not alone else "goal.this.bring_one_on_map"), "", desk.title_of(id)])
		elif about != "":
			if not led.is_empty():
				all.append([_as_long_as({"notices": mission.name_of(id), "what": led[0]}, say("goal.unseen_by", {"who": desk.title_of(id)})), say("goal.this.unseen"), "", desk.title_of(id)])
	if about != "" and not places.is_empty():
		all.append([{"ready": "charge"}, say("goal.this.charge"), "", desk.title_of(about)])
		if desk.has_building(about):
			var fall := say("goal.as.ruin", {"what": desk.title_of(about)})
			all.append([{"do": "story", "text": fall, "once": {"ruined": mission.name_of(about)}}, say("goal.this.ruin"), "", desk.title_of(about), "", say("also.ruined")])
	for id in people.slice(0, MOST):
		if mission.group_with(mission.name_of(id)) != "":
			add.call("keep_alive", "person", id)
	if about == "":
		all.append([{"do": "survive", "for": SURVIVE}, say("goal.survive"), "", say("goal.of.else"), "", say("also.survive")])
		all.append([{"ready": "charge"}, say("goal.charge"), "", say("goal.of.destroy")])
		all.append([{"ready": "rescue"}, say("ready.rescue"), "", say("goal.of.else")])
		for side in _sides_with_groups():
			if not side in led and not led.is_empty():
				all.append([_as_long_as({"notices": side, "what": led[0]}, say("goal.unseen")), say("goal.unseen") if mission.all_of("sides").size() < 3 else say("goal.unseen_by", {"who": mission.title("sides." + side)}), "", say("goal.of.else")])
		all.append([{"do": "story"}, say("goal.story_decides"), "", say("goal.of.else")])
	# What went to the top isn't said again further down.
	all = all.slice(0, likely.size()) + all.slice(likely.size()).filter(func(one: Array) -> bool: return not one[0] in likely and not (for_step and one[0].has("ready")))
	# What else people call it: "capture", "escort", "stealth".
	for one in all:
		one.append_array(["", "", "", ""].slice(one.size() - 2))
		one[5] = str(one[5]) + " " + _other_words(one[0])
	return all


func _other_words(goal: Dictionary) -> String:
	if goal.has("ready"):
		return look.words.get("map.ready.%s.also" % goal.ready, "")
	var kind := str(goal.get("do", ""))
	var never: Dictionary = goal.get("never", {})
	if kind == "reach" and (goal.has("group") or goal.has("share")):
		kind = "bring"
	elif kind == "story" and never.has("notices"):
		kind = "unseen"
	elif kind == "story" and not never.is_empty():
		kind = "nobody_falls"
	return look.words.get("map.also.goal." + kind, "")


func _take_goal(made: Dictionary, about: String, after := "", for_step := false, whose := "") -> void:
	made = made.duplicate()
	if made.has("ready"):
		# What was asked about fills the blank, also when it was only pointed at.
		if about != "":
			desk.choose([about])
		window.ready_made.open(made.ready)
		return
	if after != "":
		made["after"] = after
	if whose != "":
		made["side"] = whose
	if for_step:
		made.merge(_opened, true)
	var open: Array = made.keys().filter(func(k: String) -> bool: return made[k] == null)
	if open.is_empty():
		_new_goal(made, about != "", _then_opens if for_step else Callable())
		return
	var kind: String = open[0]
	window.pick_on_map(kind, say("pick_on." + kind), func(name: String) -> void:
		made[kind] = name
		_new_goal(made, false, _then_opens if for_step else Callable()))


# What fits the mission as it is, for the top of the list: holding what was just taken, the places where enemies stand, and the
# enemies themselves.
func _likely_goals(after: String, led: Array) -> Array:
	var out := []
	var head := say("goal.of.likely")
	var add := func(goal: Dictionary, what: String) -> void:
		if out.size() < 6 and not out.any(func(one: Array) -> bool: return one[1] == what):
			out.append([goal, what, "", head, "", say("goal.of." + goal.do)])
	var before: Variant = mission.entry("goals." + after) if after != "" else null
	if before is Dictionary and before.get("do") in ["take", "reach"] and before.get("place") is String:
		add.call({"do": "hold", "place": before.place}, say("goal.as.hold", {"what": mission.title("places." + before.place)}))
	# Where their own men attack once that goal is reached.
	for e in mission.all_of("events").values() if after != "" else []:
		if e is Dictionary and e.get("when") is Dictionary and mission.same_text(e.when.get("done"), after) and e.get("do") is Array:
			for step in e.do:
				if step is Dictionary and step.get("order") is String and mission.same_text(step.get("do"), "attack") and step.get("place") is String and mission.side_of("groups." + step.order) in led:
					add.call({"do": "take", "place": step.place}, say("goal.as.take", {"what": mission.title("places." + step.place)}))
	# Whoever puts trucks there mostly wants them to arrive.
	for id in mission.ids("groups"):
		var units: Variant = mission.entry(id).get("units")
		if mission.side_of(id) in led and units is Array and not units.is_empty() and units.all(func(u: Variant) -> bool: return mission.kind_of_unit(u) == "truck") \
			and not mission.all_of("goals").values().any(func(g: Variant) -> bool: return g is Dictionary and window.parts.same(g.get("group"), mission.name_of(id))):
			add.call(_bring(id), say("goal.bring_on_map", {"who": _told_apart(id)}))
	var enemies: Array = mission.ids("groups").filter(func(id: String) -> bool: return not mission.side_of(id) in led).slice(0, MOST)
	var has: Array = mission.all_of("goals").values()
	for id in enemies:
		var at: Variant = mission.stands(id)
		var area: String = desk.area_at(at) if at is Vector2 and not mission._yes(mission.entry(id).get("waits")) else ""
		var town := ""
		if area == "" and at is Vector2 and not mission._yes(mission.entry(id).get("waits")):
			for one in desk.towns_without_area(at).slice(0, 1):
				if mission.read(desk.entry(one).name) == desk.town_at(at):
					town = one
		if area != "" and not has.any(func(g: Variant) -> bool: return g is Dictionary and g.get("do") == "take" and window.parts.same(g.get("place"), mission.name_of(area))):
			add.call({"do": "take", "place": mission.name_of(area)}, say("goal.as.take", {"what": mission.title(area)}))
		elif town != "":
			add.call({"do": "take", "town": town}, say("goal.as.take", {"what": mission.read(desk.entry(town).name)}))
	# Soldiers beside a bridge are mostly there to hold it.
	var spots: Array = desk.bridges_without_area(Vector2.ZERO)
	for id in mission.ids("groups").slice(0, MOST):
		var at: Variant = mission.stands(id)
		if at is Vector2 and mission.side_of(id) in led and not mission._yes(mission.entry(id).get("waits")):
			for spot in spots:
				if desk.spot_at(spot[0]).distance_to(at) < BY_A_BRIDGE:
					add.call({"do": "hold", "town": spot[0]}, say("goal.as.hold", {"what": spot[1]}))
	var sides: Array = _sides_with_groups().filter(func(side: String) -> bool: return not side in led)
	if enemies.size() > 1 and sides.size() == 1:
		add.call({"do": "destroy", "group": sides[0], "text": say("goal.as.destroy_all")}, say("goal.as.destroy_all"))
	for id in enemies:
		var goal := {"do": "destroy", "group": mission.name_of(id)}
		if not has.any(func(g: Variant) -> bool: return g is Dictionary and g.get("do") == "destroy" and window.parts.same(g.get("group"), goal.group)):
			add.call(goal, text_for(goal))
	return out


# A goal beside the others that is done at the end, unless this has happened.
func _as_long_as(never: Dictionary, text: String) -> Dictionary:
	return {"do": "story", "unless_failed": true, "optional": true, "text": text, "never": never}


# When one of this group is lost, {} if there is only one or nobody can tell how many they are.
func _lost_one(id: String) -> Dictionary:
	var many: Dictionary = mission.how_many(id)
	for kind in ["vehicles", "men"]:
		if many[kind] > 0:      # a single one is what "keep alive" asks about
			return {kind: mission.name_of(id), "at_most": many[kind] - 1} if many[kind] > 1 else {}
	return {}


## What a goal says by itself, from what it asks for.
func text_for(goal: Dictionary) -> String:
	var about := ""
	for part in {"place": "places", "group": "groups", "person": "people"}:
		if goal.get(part) is String:
			about = "%s.%s" % [{"place": "places", "group": "groups", "person": "people"}[part], goal[part]]
	if goal.do == "story":
		return say("new.goal_name")
	if goal.do == "reach" and goal.get("group") is String and goal.get("place") is String:
		return say("goal.as.bring", {"who": _our_own("groups." + goal.group), "what": mission.title("places." + goal.place)})
	if goal.do == "reach" and mission.same_text(goal.get("share"), "all") and goal.get("place") is String:
		return say("goal.as.everybody", {"what": mission.title("places." + goal.place)})
	if goal.do == "keep_alive" and goal.get("group") is String:
		return say("goal.as.keep_alive", {"what": _our_own(about)})
	if goal.do == "destroy" and about != "" and mission.has_usual_name(about):
		return _the_enemy(about)
	# "Position of Enemy artillery 2" is the editor's own name for where somebody stays, and tells players nothing.
	if goal.get("place") is String and mission.ids("groups").any(func(id: String) -> bool: return mission.title(about) == say("acts.post", {"who": mission.title(id)})):
		return say("goal.as." + goal.do, {"what": say("goal.a_position")})
	return say("goal.as." + goal.do, {"what": desk.title_of(about) if about != "" else "…"})


func _bring(group: String) -> Dictionary:
	return {"do": "reach", "group": mission.name_of(group), "place": null, "share": "all"}


# "the trucks" in a list of goals, or "Trucks 2" where that could be several.
func _told_apart(group: String) -> String:
	var said := _our_own(group)
	var led: Array = mission.led_by_players()
	return said if mission.ids("groups").filter(func(id: String) -> bool: return mission.side_of(id) in led and _our_own(id) == said).size() == 1 else desk.title_of(group)


# "Bring the truck to Weir", not "Bring Truck 2 to Weir". A name that the maker gave stays.
func _our_own(group: String) -> String:
	var units: Variant = mission.entry(group).get("units") if mission.entry(group) is Dictionary else null
	if not mission.has_usual_name(group) or not units is Array or units.is_empty():
		return mission.title(group)
	var names := _names_in(group)
	if names.size() == 1 and _is_alone(group):
		return names[0]
	if units.size() == 1 or mission.are_same(units):
		return say("goal.own.one", mission.unit_words(units[0], units.size() > 1))
	return say("goal.own.vehicles" if units.all(mission.is_vehicle) else "goal.own.men")


func _names_in(group: String) -> Array:
	var some: Variant = mission.entry(group).get("people") if mission.entry(group) is Dictionary else null
	return some.slice(0, MOST).filter(func(n: Variant) -> bool: return n is String and mission.entry("people." + n) != null).map(func(n: String) -> String: return mission.title("people." + n)) if some is Array else []


# "Stop the enemy truck", "Stop the enemy vehicles", for a group that the maker gave no name.
func _their_own(group: String) -> String:
	var units: Variant = mission.entry(group).get("units") if mission.entry(group) is Dictionary else null
	if not mission.has_usual_name(group) or not units is Array or units.is_empty():
		return mission.title(group)
	if units.size() == 1 or mission.are_same(units):
		return say("goal.their.one", mission.unit_words(units[0], units.size() > 1))
	return say("goal.their.vehicles" if units.all(mission.is_vehicle) else "goal.their.men")


# Players never hear of "Enemy rifle squad 2". So a group that the maker gave no name is called by where it stands.
func _the_enemy(group: String) -> String:
	var at: Variant = mission.stands(group)
	var place: String = desk.place_at(at) if at is Vector2 else ""
	if place != "" and place != say("acts.post", {"who": mission.title(group)}):
		return say("goal.as.destroy_at", {"place": place})
	var units: Variant = mission.entry(group).get("units")
	return say("goal.as.destroy_unit", mission.unit_words(units[0])) if units is Array and not units.is_empty() else say("goal.as.destroy_all")


# Whether something happens once this group is lost: a trigger, or a goal to keep it alive, or somebody in it.
func _is_minded(group: String) -> bool:
	var inside: Variant = mission.entry("groups." + group).get("people") if mission.entry("groups." + group) is Dictionary else null
	var people: Array = inside if inside is Array else []
	return mission.ids("goals").any(func(id: String) -> bool:
		var e: Variant = mission.entry(id)
		return e is Dictionary and window.parts.same(e.get("do"), "keep_alive") and (window.parts.same(e.get("group"), group) or e.get("person") in people) and not mission._yes(e.get("optional"))) \
		or mission.ids("triggers").any(func(id: String) -> bool:
			var e: Variant = mission.entry(id)
			return e is Dictionary and e.get("do") is Array and not e.do.is_empty() and (_asks_who_is_left(e.get("when"), group) or e.get("when") is Dictionary and e.when.get("dead") in people))


func _asks_who_is_left(when: Variant, group: String) -> bool:
	if when is Array:
		return when.any(_asks_who_is_left.bind(group))
	if not when is Dictionary:
		return false
	for key in when:
		if key in LEFT and (window.parts.same(when[key], group) or when[key] is String and mission.all_of("lists").get(when[key]) is Array and group in mission.all_of("lists")[when[key]]):
			return true
		if (when[key] is Array or when[key] is Dictionary) and _asks_who_is_left(when[key], group):
			return true
	return false


## Goals that nobody can reach any more once a group is lost, while the mission would go on for ever.
func dead_ends() -> Array:
	var led: Array = mission.led_by_players()
	var fighting: Array = mission.ids("groups").filter(func(id: String) -> bool: return mission.side_of(id) in led)
	return mission.ids("goals").filter(func(id: String) -> bool:
		var e: Variant = mission.entry(id)
		if not e is Dictionary or not window.parts.same(e.get("do"), "reach") or mission._yes(e.get("optional")) or not e.get("group") is String or not "groups." + e.group in fighting:
			return false
		# With nobody else left on the side it is lost by itself. And somebody can also fail the goal in another way.
		return fighting.size() > 1 and not _is_minded(e.group))


## Then the goal has failed, and with it the mission.
func fail_without_them(goal: String) -> void:
	var e: Dictionary = mission.entry(goal)
	mission.add("events", {"name": say("goal.failed", {"goal": mission.title(goal)}).left(48), "when": {"gone": e.group}, "do": [{"fail": mission.name_of(goal)}]}, "failed " + mission.name_of(goal))


# From the map one stays on the map, because the next thing to do is usually there, too.
func _new_goal(made: Dictionary, stay: bool, then := Callable()) -> void:
	if made.has("town"):
		var area: String = desk.area_on_town(made.town)
		if area == "":
			window.toast(desk.edits.why)
			return
		made.erase("town")
		made["place"] = mission.name_of(area)
	var about := ""
	for part in {"place": "places", "group": "groups", "person": "people"}:
		if made.has(part):
			about = "%s.%s" % [{"place": "places", "group": "groups", "person": "people"}[part], made[part]]
	if made.do == "hold":
		made["for"] = HOLD
	var never: Dictionary = made.get("never", {})
	made.erase("never")
	# Whoever has to arrive can be lost on the way. Without this the mission would go on for ever then.
	if never.is_empty() and made.do == "reach" and made.get("group") is String and not _is_minded(made.group):
		never = {"gone": made.group}
	var once: Dictionary = made.get("once", {})
	made.erase("once")
	if not made.has("text"):
		made["text"] = text_for(made)
	var led: Array = mission.led_by_players()
	if led.size() > 1 and not made.has("side"):
		var side: String = mission.side_of(about) if made.do == "keep_alive" else desk.side
		if never.has("what"):
			side = never.what
		elif not never.is_empty():
			side = mission.side_of("groups.%s" % never.get("men", never.get("vehicles", never.get("gone"))))
		made["side"] = side if side in led else led[0]
	var out := [""]              # a function inside gets only copies of the plain variables outside
	mission._as_one(say("do.add", {"what": say("one.goal")}), func() -> void:
		out[0] = mission.add("goals", made, made.text)
		if out[0] != "" and not never.is_empty():
			mission.add("events", {"name": say("goal.failed", {"goal": made.text}).left(48), "when": never, "do": [{"fail": mission.name_of(out[0])}]}, "failed " + mission.name_of(out[0]))
		if out[0] != "" and not once.is_empty():
			mission.add("events", {"name": say("goal.reached", {"goal": made.text}).left(48), "when": once, "do": [{"finish": mission.name_of(out[0])}]}, "reached " + mission.name_of(out[0]))
		# One that comes after another stands right behind it.
		if out[0] != "" and made.has("after"):
			var order: Array = mission.ids("goals").filter(func(one: String) -> bool: return one != out[0])
			order.insert(order.find("goals.%s" % made.after) + 1, out[0])
			desk.edits.sort_part("goals", order.map(mission.name_of)))
	var id: String = out[0]
	if id == "":
		window.toast(desk.edits.why)
	elif then.is_valid():
		then.call(mission.name_of(id))
		window.toast(say("goal.made_once_open" if made.get("once_open", false) else "goal.made", {"goal": made.text}), 6.0)
	elif stay:
		window.toast(say("goal.made", {"goal": made.text}))
	else:
		window.choose_thing(id)
		window._details.focus_name.call_deferred()


# --- Orders one after the other ------------------------------------------------------------------

## The trigger that leads this group on after its first order, or "". Whoever changes it by hand in a way that isn't a row of
## orders any more keeps it, and the next click begins a new one.
func chain_of(id: String) -> String:
	for event in mission.ids("triggers"):
		if led_by_chain(event) == mission.name_of(id):
			return event
	return ""


## The group that this trigger leads from place to place and does nothing else, or "".
func led_by_chain(event: String) -> String:
	var e: Variant = mission.entry(event)
	if not e is Dictionary or not e.get("when") is Dictionary or e.when.keys() != ["any"] or not e.when.any is Array or e.when.any.size() != 2 or not e.when.any[0] is Dictionary:
		return ""
	var group: Variant = e.when.any[0].get("arrived")
	if not group is String or JSON.stringify(e.when.any) != JSON.stringify([{"arrived": group}, {"gave_up": group}]) or not e.get("do") is Array or e.do.is_empty():
		return ""
	return group if e.do.all(func(step: Variant) -> bool: return step is Dictionary and step.get("order") is String and step.order == group and step.get("do") is String) else ""


## Every place where this group is sent, in order, as far as its first order and its chain say.
func way_of(id: String) -> Array:
	var e: Variant = mission.entry(id)
	var out := []
	if e is Dictionary and e.get("order") is Dictionary and e.order.get("do") is String:
		out.append(e.order)
		var chain := chain_of(id)
		if chain != "":
			out.append_array(mission.entry(chain).do)
	return out


## Why these groups can't get one more order, or "".
func why_no_order(some: Array) -> String:
	if some.any(func(id: String) -> bool: return mission.leader(mission.entry(id)) == "player"):
		return say("menu.no_order")
	var stuck: Array = some.filter(func(id: String) -> bool:
		var way := way_of(id)
		return not way.is_empty() and str(way[-1].do) == "patrol" and not way[-1].has("rounds"))
	if not stuck.is_empty():
		return say("order.no_end", {"who": desk.title_of(stuck[0])})
	var round_: Array = some.filter(goes_round)
	if not round_.is_empty():
		return say("order.goes_round", {"who": desk.title_of(round_[0])})
	return ""


## Whether a group begins its way anew at the end.
func goes_round(id: String) -> bool:
	var chain := chain_of(id)
	return chain != "" and mission.entry(chain).get("repeat") is Dictionary


## With two places or more, whoever walks from one to the next can begin again. It needs a first order that names a place.
func can_go_round(id: String) -> bool:
	var way := way_of(id)
	return way.size() > 1 and chain_of(id) != "" and not goes_round(id) and way[0].get("place") is String and not way.any(func(order: Dictionary) -> bool: return str(order.do) in ["patrol", "ride", "unload", "stop"])


## From the last place back to the first, and so on for as long as the battle lasts.
func go_round(some: Array) -> void:
	mission._as_one(say("do.order"), func() -> void:
		for id in some.filter(can_go_round):
			var first: Dictionary = way_of(id)[0].duplicate(true)
			if way_of(id)[-1].get("place") != first.place:
				then_order([id], first.do, {"place": first.place})
			mission.change(chain_of(id), {"repeat": {"rest": REST}}))


## The way ends at its last place again.
func go_once(id: String) -> void:
	var chain := chain_of(id)
	var steps: Array = mission.entry(chain).do.duplicate(true)
	if steps.size() > 1 and steps[-1].get("place") == way_of(id)[0].get("place"):
		steps.pop_back()
		steps[-1].erase("and_wait")
		steps[-1].erase("give_up")
	mission.change(chain, {"repeat": null, "do": steps})


## One more order for each of these groups, after all they have. The first one is their first order. "" or why not.
func then_order(some: Array, word: String, where: Dictionary) -> String:
	var no := why_no_order(some)
	if no != "":
		return no
	var why := [""]
	mission._as_one(say("do.order"), func() -> void:
		for id in some:
			if way_of(id).is_empty():
				mission.first_order([id], word, where)
				continue
			var chain := chain_of(id)
			var step := {"order": mission.name_of(id), "do": word}.merged(where)
			if chain == "":
				var text := say("order.chain", {"who": desk.title_of(id)}).left(48)
				if mission.add("events", {"name": text, "when": {"any": [{"arrived": mission.name_of(id)}, {"gave_up": mission.name_of(id)}]}, "do": [step]}, text) == "":
					why[0] = desk.edits.why
				continue
			var steps: Array = mission.entry(chain).do.duplicate(true)
			steps[-1]["and_wait"] = true
			var long := _long_way(id, steps.size() - 1)
			if long > PATIENCE:
				steps[-1]["give_up"] = look.clock(float(long))
			steps.append(step)
			mission.change(chain, {"do": steps}))
	return why[0]


# How long the order number `at` of the chain may take, from how far it is.
func _long_way(id: String, at: int) -> int:
	var way := way_of(id)
	var from: Variant = _end_of(way[at])
	var line := _points(way[at + 1])
	if not from is Vector2 or line.is_empty():
		return PATIENCE
	var long: float = from.distance_to(line[0])
	for i in line.size() - 1:
		long += line[i].distance_to(line[i + 1])
	return ceili((long / PACE + 60.0) / 30.0) * 30


const FLIES := ["gunship", "helicopter"]
const CONVOY := 80.0               # metres between groups that take the same way

## Whether this group has a vehicle that would keep to roads if somebody told it to. `only`: every one of these kinds and nobody else.
func drives(id: String, only := []) -> bool:
	var e: Variant = mission.entry(id)
	if not e is Dictionary or not e.get("units") is Array or e.units.is_empty():
		return false
	var kinds: Array = e.units.map(func(unit: Variant) -> String: return mission.kind_of_unit(unit))
	if not only.is_empty():
		return kinds.all(func(kind: String) -> bool: return kind in only)
	return kinds.any(func(kind: String) -> bool: return mission.is_vehicle(kind) and not kind in FLIES)


# Where a group stands before its next order, or null.
func _before_next(id: String) -> Variant:
	var way := way_of(id)
	if not way.is_empty():
		return _end_of(way[-1])
	var e: Dictionary = mission.entry(id)
	return desk.map_data.point(e.at) if desk.map_data.is_point(e.get("at")) else null


## Whether a road helps these groups on their way to a spot.
func has_road_to(some: Array, to: Vector2) -> bool:
	return some.all(drives) and some.all(func(id: String) -> bool:
		var from: Variant = _before_next(id)
		return from is Vector2 and not desk.road_way(from, to).is_empty())


## A route along the roads from here to there, as any that a maker draws. Its name in the file, or "" if there is no way.
func road_route(from: Vector2, to: Vector2, name: String) -> String:
	return _route(from, desk.road_way(from, to), name)


func _route(from: Vector2, way: PackedVector2Array, name: String) -> String:
	if way.is_empty():
		return ""
	if way.size() == 1:
		way.insert(0, from)
	return desk.name_of(mission.add("places", {"name": name, "path": Array(way).map(func(p: Vector2) -> Array: return desk.map_data.to_data(p))}, name))


## Sends groups to a spot along the roads, after all that they have to do already. Why it can't be, or "".
func drive_to(some: Array, to: Vector2) -> String:
	return _send(some, "order.by_road", "order.no_road", func(from: Vector2) -> PackedVector2Array: return desk.road_way(from, to))


# Those that stand together share a route.
func _send(some: Array, name: String, none: String, way: Callable) -> String:
	var why := [why_no_order(some)]
	if why[0] != "":
		return why[0]
	mission._as_one(say("do.order"), func() -> void:
		var routes := []             # [where it begins, its name]
		for id in some:
			var from: Variant = _before_next(id)
			if not from is Vector2:
				continue
			var with: Array = routes.filter(func(r: Array) -> bool: return r[0].distance_to(from) < CONVOY)
			if with.is_empty():
				with = [[from, _route(from, way.call(from), say(name, {"who": desk.title_of(id)}).left(48))]]
				if with[0][1] == "":
					why[0] = desk.edits.why if desk.edits.why != "" else say(none)
					return
				routes.append(with[0])
			why[0] = then_order([id], "move", {"along": with[0][1]}))
	return why[0]


const NEAR_GOAL := 150.0
const LOOKOUTS := 6

## Sends men on foot to a spot so that those who are there see them as late as they can: whoever stands at the spot, and the nearest
## enemy groups around it. [why it can't be or "", metres in sight, metres in sight on the straight way].
func sneak_to(some: Array, to: Vector2) -> Array:
	var from: Variant = _before_next(some[0])
	if not from is Vector2:
		return [say("order.no_cover"), 0.0, 0.0]
	var mine := str(mission.entry(some[0]).get("side", ""))
	var eyes := [to]
	for id in mission.ids("groups"):
		var e: Dictionary = mission.entry(id)
		if str(e.get("side", "")) != mine and desk.map_data.is_point(e.get("at")) and desk.map_data.point(e.at).distance_to(to) < NEAR_GOAL and eyes.size() <= LOOKOUTS:
			eyes.append(desk.map_data.point(e.at))
	var seen: Callable = window.eyes.seen_from(eyes)
	desk.read_ways()
	var ways: RefCounted = desk.by_road
	var way: PackedVector2Array = ways.hidden(from, to, seen)
	if way.is_empty():
		return [say("order.no_cover"), 0.0, 0.0]
	var numbers := [ways.in_sight(from, way, seen), ways.in_sight(from, ways.around(from, to), seen)]
	return [_send(some, "order.under_cover", "order.no_cover", func(at: Vector2) -> PackedVector2Array: return way if at == from else ways.hidden(at, to, seen))] + numbers


## Changes an order to go to a place into one along the roads there. The order as it should be, or {} if no road helps.
func along_road(id: String, order: Dictionary) -> Dictionary:
	var to: Variant = _end_of(order)
	var e: Variant = mission.entry(id)
	if not to is Vector2 or not e is Dictionary or not desk.map_data.is_point(e.get("at")):
		return {}
	var route := road_route(desk.map_data.point(e.at), to, say("order.by_road", {"who": desk.title_of(id)}).left(48))
	if route == "":
		return {}
	var made := order.duplicate(true)
	made.erase("place")
	made["along"] = route
	return made


func _points(order: Dictionary) -> PackedVector2Array:
	for key in ["along", "place"]:
		if order.get(key) is String:
			return desk.points_of("places." + order[key])
	return PackedVector2Array()


func _end_of(order: Dictionary) -> Variant:
	var line := _points(order)
	return null if line.is_empty() else line[-1]


# --- What a talk is made of ----------------------------------------------------------------------

## A question at the end of a talk, with two answers to begin with.
func ask_players(talk: String) -> void:
	var led: Array = mission.led_by_players()
	var made := {"text": "", "within": "0:30", "choices": [{"say": say("yes")}, {"say": say("no"), "otherwise": true}]}
	if led.size() > 1:
		var heard: Variant = mission.entry(talk).get("heard_by")
		made["asked"] = heard if heard is String and heard != "everyone" else led[0]
	mission.change(talk, {"then_ask": made})


## One more line after this one. Two people take turns, so whoever spoke before the last one goes on.
func next_line(talk: String, i: int) -> bool:
	var e: Variant = mission.entry(talk)
	if e == null:
		return false
	var lines: Array = e.lines if e.get("lines") is Array else []
	var who: Variant = null
	var others: Array = mission.options("person")
	if i >= 1 and lines[i - 1] is Dictionary:
		who = lines[i - 1].get("who")
	elif i == 0 and lines[0] is Dictionary:
		who = lines[0].get("who")
	elif not others.is_empty():
		who = others[0][0]
	# One empty line is enough to go on in.
	if i >= 0 and i == lines.size() - 1 and lines[i] is Dictionary and str(lines[i].get("say", "")) == "":
		return false
	mission.insert(talk, "lines", i + 1, [{"who": who, "say": ""}])
	return true
