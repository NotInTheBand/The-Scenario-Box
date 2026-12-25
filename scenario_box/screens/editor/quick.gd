extends RefCounted
## Quick ways from what is chosen on the map to what should happen with it: a trigger (T), a goal (G), and orders one after
## the other (Shift and a right click). All of them make plain triggers, goals and areas, which can be changed like any other.

const MOST := 200                  # of the same kind in one list
const HOLD := "5:00"
const SURVIVE := "10:00"
const PACE := 1.2                  # metres in a second that men make under way, with stops
const PATIENCE := 180              # seconds that an order may take in any case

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
	return mission.part_of(id) in ["groups", "people", "goals", "talks", "events", "values"] or mission.row_of(id) == "areas"


## "When this ...": first what happens, then what to do. The trigger opens with the next empty blank.
func when_this(near := _middle()) -> void:
	if desk.chosen.size() != 1 or not can_happen(desk.chosen[0]):
		return
	var id: String = desk.chosen[0]
	var all := []
	var head := say("when.title" if mission.part_of(id) != "places" else "when.title_at", {"who": desk.title_of(id)})
	for one in _what_happens(id):
		all.append([one, one[1], "", head])
	window.blank.choose_from(near, all, say("list.search"), func(what: Array) -> void:
		_then_what.call_deferred(near, id, what[0], what[1]))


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
		"goals":
			for word in ["done", "failed", "started"]:
				all.append([{word: name}, say("when." + word)])
		"talks":
			all.append([{"said": name}, say("when.said")])
		"events":
			all.append([{"after": "0:30", "since": name}, say("when.has_run")])
		"values":
			if str(mission.entry(id).get("type")) == "number":
				all.append([{"value": name, "at_least": null}, say("when.number")])
				all.append([{"ran_out": name}, say("when.ran_out")])
			else:
				all.append([{"value": name}, say("when.value")])
		_:
			var person: bool = mission.part_of(id) == "people"
			var group: String = mission.name_of(mission.group_with(name)) if person else name
			for one in [["dead", {"dead": name}, true], ["wounded", {"wounded": name}, true], ["notices", {"notices": name}, null], ["enters", {"enters": null, "who": group}, null],
					["half", {"half": name}, false], ["gone", {"gone": name}, false], ["arrived", {"arrived": name}, false], ["shot_at", {"shot_at": name}, null], ["low_ammo", {"low_ammo": name}, false]]:
				if (one[2] == null or one[2] == person) and not (one[0] == "enters" and group == ""):
					all.append([one[1], say("when." + one[0])])
	return all.filter(func(one: Array) -> bool:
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


func _then_what(near: Rect2, id: String, condition: Dictionary, words: String) -> void:
	var head := say("then.title")
	var all := [["order", say("then.order"), "", head]]
	var may_come := func(part: String) -> Array:
		return mission.all_of(part).keys().filter(func(n: Variant) -> bool: return mission.all_of(part)[n] is Dictionary and mission._yes(mission.all_of(part)[n].get("waits"))).slice(0, MOST)
	for n in may_come.call("groups"):
		all.append([{"send": n}, say("then.send", {"who": mission.title("groups." + n)}), "", head])
	all.append([{"talk": null}, say("then.talk"), "", head])
	for n in may_come.call("goals"):
		all.append([{"start": n}, say("then.start", {"goal": mission.title("goals." + n)}), "", head])
	for goal in mission.ids("goals").slice(0, MOST):
		if goal != id and str(mission.entry(goal).get("do", "")) == "story":
			all.append([{"finish": mission.name_of(goal)}, say("then.finish", {"goal": mission.title(goal)}), "", head])
	all.append([{"set": null, "to": true}, say("then.set"), "", head])
	all.append([{"end": null}, say("then.end"), "", head])
	all.append(["more", say("then.more"), "", head])
	all.append([{}, say("then.nothing"), "", head])
	var named := say("then.name" if mission.part_of(id) in ["groups", "people"] else "then.name_at", {"who": desk.title_of(id), "what": words}).left(48)
	window.blank.choose_from(near, all, say("list.search"), func(step: Variant) -> void:
		if step is String and step == "more":
			window._mission_sheet.ask_word.call_deferred("steps", near, func(entry: Dictionary) -> void: _new_trigger(named, condition, entry))
		else:
			_new_trigger(named, condition, {"order": null, "do": null} if step is String else step))


func _new_trigger(named: String, condition: Dictionary, step: Dictionary) -> void:
	var made: String = mission.add("events", {"name": named, "when": condition, "do": [step] if not step.is_empty() else []}, named)
	if made == "":
		window.toast(desk.edits.why)
		return
	desk.choose([made])
	if window._mission_sheet.view == "script":
		window._mission_sheet.show_as("lines")
	window._mission_sheet.next_blank("when" if condition.values().has(null) else "do.0")


# --- A goal --------------------------------------------------------------------------------------

func can_be_goal(id: String) -> bool:
	return mission.part_of(id) in ["groups", "people"] or mission.row_of(id) == "areas"


## Every goal that can be made at once: with everything it needs, and a text. With `about` only those for this one thing.
func ask_goal(near := _middle(), about := "") -> void:
	var all := []
	var led: Array = mission.led_by_players()
	var add := func(word: String, field: String, id: String) -> void:
		var what: String = desk.title_of(id)
		all.append([{"do": word, field: mission.name_of(id)}, say("goal.as." + word, {"what": what}) if about == "" else say("goal.this." + word), "", say("goal.of." + word) if about == "" else what])
	var places: Array = mission.ids("areas") if about == "" else ([about] if mission.row_of(about) == "areas" else [])
	var groups: Array = mission.ids("groups") if about == "" else ([about] if mission.part_of(about) == "groups" else [])
	var people: Array = mission.ids("people") if about == "" else ([about] if mission.part_of(about) == "people" else [])
	for word in ["take", "hold", "reach"]:
		for id in places.slice(0, MOST):
			add.call(word, "place", id)
		if about == "":
			all.append([{"do": word, "place": null}, say("goal.on_map.place"), "", say("goal.of." + word)])
	for id in groups.slice(0, MOST):
		if not mission.side_of(id) in led:
			add.call("destroy", "group", id)
	if about == "":
		all.append([{"do": "destroy", "group": null}, say("goal.on_map.group"), "", say("goal.of.destroy")])
	for id in groups.slice(0, MOST):
		if mission.side_of(id) in led:
			add.call("keep_alive", "group", id)
	for id in people.slice(0, MOST):
		if mission.group_with(mission.name_of(id)) != "":
			add.call("keep_alive", "person", id)
	if about == "":
		all.append([{"do": "survive", "for": SURVIVE}, say("goal.as.survive"), "", say("goal.of.else")])
		all.append([{"do": "story"}, say("goal.story_decides"), "", say("goal.of.else")])
	if all.is_empty():
		return
	window.blank.choose_from(near, all, say("goal.search"), func(made: Dictionary) -> void:
		made = made.duplicate()
		var open: Array = made.keys().filter(func(k: String) -> bool: return made[k] == null)
		if open.is_empty():
			_new_goal(made, about != "")
			return
		var kind: String = open[0]
		window.pick_on_map(kind, say("pick_on." + kind), func(name: String) -> void:
			made[kind] = name
			_new_goal(made, false)))


# From the map one stays on the map, because the next thing to do is usually there, too.
func _new_goal(made: Dictionary, stay: bool) -> void:
	var about := ""
	for part in {"place": "places", "group": "groups", "person": "people"}:
		if made.has(part):
			about = "%s.%s" % [{"place": "places", "group": "groups", "person": "people"}[part], made[part]]
	if made.do == "hold":
		made["for"] = HOLD
	made["text"] = say("new.goal_name") if made.do == "story" else say("goal.as." + made.do, {"what": desk.title_of(about) if about != "" else ""})
	var led: Array = mission.led_by_players()
	if led.size() > 1:
		var side: String = mission.side_of(about) if made.do == "keep_alive" else desk.side
		made["side"] = side if side in led else led[0]
	var id: String = mission.add("goals", made, made.text)
	if id == "":
		window.toast(desk.edits.why)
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
	return ""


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


func _points(order: Dictionary) -> PackedVector2Array:
	for key in ["along", "place"]:
		if order.get(key) is String:
			return desk.points_of("places." + order[key])
	return PackedVector2Array()


func _end_of(order: Dictionary) -> Variant:
	var line := _points(order)
	return null if line.is_empty() else line[-1]
