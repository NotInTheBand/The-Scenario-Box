extends RefCounted
## The missions of the open pack as a campaign: their order, where each ending leads, what is remembered, and who stays dead.
##
## It lies in a file of its own (`campaigns/<name>.json`), not in the scenario that is open. So every change here is written at
## once and has an undo of its own.

const MOST_STEPS := 40

var window: CanvasLayer
var files: RefCounted:
	get: return window.files
var mission: RefCounted:
	get: return window.mission
var parts: RefCounted:
	get: return window.parts

var data := {}                     # the campaign as its file has it, {} if there is none
var called := ""                   # the name of its file
var _steps := []                   # [[file name, campaign], ...] before each change
var _of := ""                      # the pack they belong to


func say(key: String, values := {}) -> String:
	return window.look.say("map.campaign." + key, values)


## The pack was opened or written: look what it has.
func look_again() -> void:
	_checked = null
	var before := [called, data]
	data = {}
	called = ""
	if files.folder != _of:
		_of = files.folder
		_steps = []
	var from: RefCounted = files.pack_reader()
	for n in from.campaigns if from != null and files.is_mine() else {}:
		var one: Variant = from.campaigns[n]
		if one is Dictionary and one.get("missions") is Dictionary and (data.is_empty() or from._uses(one, files.name)):
			data = one.duplicate(true)
			called = n
	# Another program wrote it. The steps go back to whole campaigns, and would take away what that program did.
	if called == before[0] and not _is_same(data, before[1]):
		_steps = []
	mission.remembered = remembered()


# Read from a file and as it is in memory: 3 is 3.0 then.
func _is_same(a: Dictionary, b: Dictionary) -> bool:
	return files.writer.to_text(a) == files.writer.to_text(b)


# The campaign as it lies on the disk now, because an assistant or a second window may have changed it. False if it is gone.
func _read_now() -> bool:
	var was := called
	files.look_again()
	look_again()
	return was == "" or called == was


func is_there() -> bool:
	return not data.is_empty()


func missions() -> Dictionary:
	return _table(data.get("missions"))


func remembered() -> Dictionary:
	return _table(data.get("remember"))


func carried() -> Array:
	var some: Variant = _table(data.get("carry")).get("people")
	return some.filter(func(p: Variant) -> bool: return p is String) if some is Array else []


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


## The mission of the campaign that is open in the editor, or "".
func open_one() -> String:
	for m in missions():
		if scenario_of(m) == files.name:
			return m
	return ""


func scenario_of(m: String) -> String:
	return str(_table(missions().get(m)).get("scenario", ""))


func _scenario(m: String) -> Dictionary:
	if scenario_of(m) == files.name and window.desk.edits != null:
		return window.desk.edits.scenario
	return _table(files.pack_reader().scenarios.get(scenario_of(m)) if files.pack_reader() != null else null)


func title_of(m: String) -> String:
	var title: String = files.words(_scenario(m).get("title", ""))
	return window.look.plain(title, 60) if title != "" else mission.readable(m)


func in_order() -> Array:
	return files.in_order(data) if is_there() else []


## Does any way lead there?
func is_reached(m: String) -> bool:
	return m == str(data.get("start", "")) or missions().keys().any(func(other: String) -> bool: return other != m and ways(other).any(func(way: Dictionary) -> bool: return str(way.get("to", "")) == m))


func ways(m: String) -> Array:
	var all: Variant = _table(missions().get(m)).get("next")
	return all.filter(func(way: Variant) -> bool: return way is Dictionary) if all is Array else []


## The endings of a mission beside won and lost: [[name, title], ...].
func endings_of(m: String) -> Array:
	var all := _table(_scenario(m).get("endings"))
	return all.keys().filter(func(n: Variant) -> bool: return not n in ["won", "lost"]).map(func(n: Variant) -> Array: return [str(n), window.look.plain(files.words(_table(all[n]).get("title", mission.readable(str(n)))), 40)])


## The scenarios of the pack that belong to no mission.
func left_over() -> Array:
	var from: RefCounted = files.pack_reader()
	var used: Array = missions().keys().map(scenario_of)
	return from.scenarios.keys().filter(func(n: String) -> bool: return not n in used) if from != null and files.is_mine() else []


## What the checker says about the whole pack: {file: [mistakes]}. The open mission counts as it lies in its file.
func mistakes() -> Dictionary:
	if _checked == null:
		_checked = {}
		var from: RefCounted = files.reader(files.folder) if files.is_mine() else null
		if from != null:
			var checker: RefCounted = files.load_part.call("format/checker.gd").new()
			checker.setup(from, files.load_part)
			checker.check()
			for f in from.found:
				if f.level == "error":
					if not _checked.has(f.file):
						_checked[f.file] = []
					_checked[f.file].append(f.text)
	return _checked

var _checked: Variant = null


# --- Changing ------------------------------------------------------------------------------------

func can_undo() -> bool:
	return not _steps.is_empty()


func undo() -> void:
	_read_now()
	if _steps.is_empty():
		window.refresh_all()
		return
	var last: Array = _steps.pop_back()
	if _write(last[0], last[1]):
		_changed()
	else:
		_steps.append(last)


## Writes the campaign as `change` leaves it. False, with a message, if the disk says no.
func change(how: Callable) -> bool:
	var seen := data
	if not _read_now():
		window.toast(window.look.say("map.saved.failed"))
		window.refresh_all()
		return false
	var now := data.duplicate(true)
	how.call(now)
	if parts.same(now, data):
		if not _is_same(seen, data):
			window.refresh_all()
		return true
	var before := [called, data]
	if not _write(called if called != "" else _free("campaign", func(n: String) -> bool: return FileAccess.file_exists(files.folder.path_join("campaigns/%s.json" % n))), now):
		return false
	if not before[1].is_empty():
		_steps.append(before)
		if _steps.size() > MOST_STEPS:
			_steps.pop_front()
	_changed()
	return true


func _write(file: String, now: Dictionary) -> bool:
	if files.save_campaign(file, now):
		data = now
		called = file
		return true
	window.toast(window.look.say("map.saved.failed"))
	return false


func _changed() -> void:
	look_again()
	window.refresh_all()


func set_title(text: String) -> void:
	change(func(now: Dictionary) -> void: now["title"] = text if text.strip_edges() != "" else say("usual_title"))


func set_about(text: String) -> void:
	change(func(now: Dictionary) -> void:
		now["about"] = text
		if text.strip_edges() == "":
			now.erase("about"))


## The open mission becomes the first one of a new campaign.
func begin() -> bool:
	if is_there() or files.name == "":
		return is_there()
	var title: String = files.words(window.desk.edits.scenario.get("title", ""))
	return change(func(now: Dictionary) -> void:
		now.merge({"format": 1, "title": title if title != "" else say("usual_title"), "start": files.name, "missions": {files.name: {"scenario": files.name, "next": _usual_ways("end")}}}))


static func _usual_ways(to: String) -> Array:
	return [{"ended": "won", "to": to}, {"ended": "lost", "to": "retry"}]


## A new mission after the open one, or after the last one if that isn't part of it. It has the same sides, players and unit types,
## and the land if it is wanted. `along` are the people who are in it again. On the same land their groups come, too, and stand where
## they did. Gives the name of its scenario, or "" with a message.
func add(title: String, same_map: bool, along := [], with_squads := false) -> String:
	if not begin():
		return ""
	for person in along:
		if not _share(person):
			return ""
	var from: Dictionary = window.desk.edits.scenario
	var made := {"format": 1, "version": "0.1", "title": title, "map": _table(from.get("map")).duplicate(true) if same_map else {"code": ""}}
	for part in ["sides", "seats", "unit_types"]:
		if from.get(part) is Dictionary and not from[part].is_empty():
			made[part] = from[part].duplicate(true)
	for part in ["places", "groups", "goals", "events"]:
		made[part] = {}
	if same_map:
		made.groups = _groups_with(along, with_squads)
	var n: String = files.add_scenario(title, made)
	if n == "":
		window.toast(window.look.say("map.saved.failed"))
		return ""
	return n if put_in(n) else ""


# The groups of the open mission that these people are in, as they stood there at the start, and with `squads` all that players lead.
func _groups_with(along: Array, squads: bool) -> Dictionary:
	var out := {}
	var led: Array = mission.led_by_players()
	for id in mission.ids("groups"):
		var e: Dictionary = mission.entry(id)
		var some: Array = (e.people if e.get("people") is Array else []).filter(func(p: Variant) -> bool: return p in along)
		var at: Variant = mission.stands(id)
		if some.is_empty() and not (squads and e.has("seat") and mission.side_of(id) in led and not mission._yes(e.get("waits"))) or not at is Vector2:
			continue
		var kept := {}
		for field in ["name", "side", "seat", "units", "facing"]:
			if e.has(field):
				kept[field] = e[field].duplicate(true) if e[field] is Array else e[field]
		kept["at"] = [roundi(at.x), roundi(at.y)]
		if not some.is_empty():
			kept["people"] = some
		# Whoever was a prisoner, or given to the player on the way, is one of theirs from now on.
		if not kept.has("seat") and mission.side_of(id) in led and e.get("owner") != "story":
			var seat: Variant = _table(mission.edits.scenario.get("seats")).keys().filter(func(s: String) -> bool: return mission.side_of("seats." + s) == mission.side_of(id)).front()
			if seat != null:
				kept["seat"] = seat
		out[mission.name_of(id)] = kept
	return out


## This scenario of the pack becomes the mission after the open one. Where that led goes on from the new one.
func put_in(n: String) -> bool:
	return change(func(now: Dictionary) -> void:
		var before: String = open_one()
		if before == "" or before == n:
			before = _last()
		var m := n
		var to := "end"
		for way in _ways_in(now, before):
			if str(way.get("ended", "")) == "won" and not way.has("if"):
				to = str(way.get("to", "end"))
				way["to"] = m
		now.missions[m] = {"scenario": n, "next": _usual_ways(to if to != "retry" else "end")})


# The last one that a win leads to, beginning at the first.
func _last() -> String:
	var at := str(data.get("start", ""))
	for i in missions().size():
		var to := _after(at)
		if not missions().has(to):
			break
		at = to
	return at


func _after(m: String) -> String:
	for way in ways(m):
		if str(way.get("ended", "")) == "won" and not way.has("if"):
			return str(way.get("to", ""))
	return ""


static func _ways_in(now: Dictionary, m: String) -> Array:
	var next: Variant = _table(_table(now.get("missions")).get(m)).get("next")
	return next.filter(func(way: Variant) -> bool: return way is Dictionary) if next is Array else []


## Out of the campaign. The scenario stays in the pack, and whatever led here leads to where a win here led.
func take_out(m: String) -> void:
	var to := _after(m)
	if to in ["", m, "retry"]:
		to = "end"
	change(func(now: Dictionary) -> void:
		now.missions.erase(m)
		if now.missions.is_empty():
			return
		for other in now.missions:
			for way in _ways_in(now, other):
				if str(way.get("to", "")) == m:
					way["to"] = to if to != other else "end"
		if str(now.get("start", "")) == m:
			now["start"] = to if now.missions.has(to) else now.missions.keys()[0])


func set_start(m: String) -> void:
	change(func(now: Dictionary) -> void: now["start"] = m)


## One of the ways out of a mission. `i` is its place in the list, and null takes it away.
func set_way(m: String, i: int, way: Variant) -> void:
	var shown: Array = ways(m)
	if i >= shown.size():
		return
	var before: Dictionary = shown[i]
	change(func(now: Dictionary) -> void:
		var next: Array = _ways_in(now, m)
		# If somebody else changed the list, it may stand elsewhere by now, or be gone.
		var at := i if i < next.size() and _is_same(next[i], before) else -1
		for k in next.size():
			if at < 0 and _is_same(next[k], before):
				at = k
		if at < 0:
			return
		if way == null:
			next.remove_at(at)
		else:
			next[at] = way
		now.missions[m]["next"] = next)


## A way with a condition comes before the one that always holds, or it would never be asked.
func add_way(m: String, way: Dictionary) -> void:
	change(func(now: Dictionary) -> void:
		if not now.missions.get(m) is Dictionary:
			return
		var next: Array = _ways_in(now, m)
		var at := 0
		while at < next.size() and (str(next[at].get("ended", "")) != str(way.ended) or next[at].has("if")):
			at += 1
		next.insert(at, way)
		now.missions[m]["next"] = next)


# --- Trying one with what came before ------------------------------------------------------------

## What the open mission begins with when it is tried: {remember, gone}, with "gone" as a list of people. Only what differs from the start.
func begins_with() -> Dictionary:
	return _begins.get(_key(files.name), {"remember": {}, "gone": []})

var _begins := {}                  # "<folder>/<scenario>" -> what the maker has set, or the mission before has left. As long as the window is there


func _key(scenario: String) -> String:
	return files.folder.path_join(scenario)


func set_begins(value: String, now: Variant) -> void:
	var all: Dictionary = begins_with().duplicate(true)
	all.remember[value] = now
	_begins[_key(files.name)] = all
	window.refresh_all()


func set_gone(person: String, on: bool) -> void:
	var all: Dictionary = begins_with().duplicate(true)
	all.gone.erase(person)
	if on:
		all.gone.append(person)
	_begins[_key(files.name)] = all
	window.refresh_all()


## For a battle, as the campaign brings it: {} for a mission that is in none.
func for_battle() -> Dictionary:
	if open_one() == "":
		return {}
	var with := _still_there()
	var gone := {}
	for p in with.gone:
		gone[p] = data.carry.get("if_dead", "gone")
	return {"campaign": called, "mission": open_one(), "remember": with.remember, "gone": gone}


## And for a dry run.
func for_dry_run() -> Dictionary:
	var with := _still_there() if open_one() != "" else {}
	for key in with.keys():
		if with[key].is_empty():
			with.erase(key)
	return with


# Without what the campaign has forgotten by now, or remembers as something else.
func _still_there() -> Dictionary:
	var with: Dictionary = begins_with().duplicate(true)
	var known := remembered()
	for v in with.remember.keys():
		var now: Variant = with.remember[v]
		var fits := false
		match str(_table(known.get(v)).get("type", "")):
			"switch": fits = now is bool
			"number": fits = now is int or now is float
			"word": fits = known[v].get("of") is Array and now in known[v].of
		if not fits:
			with.remember.erase(v)
	with.gone = with.gone.filter(func(p: String) -> bool: return p in carried())
	return with


## What a dry run takes over from missions before, in words: "Bridge stands: on, Sima is dead". "" for nothing.
func as_if(plan: Dictionary) -> String:
	var out := []
	var with := _table(plan.get("remember"))
	for v in with:
		if remembered().has(v):
			var now: Variant = with[v]
			out.append("%s: %s" % [mission.title("values." + str(v)), window._say("mission.on" if now else "mission.off") if now is bool else str(now)])
	for p in plan.get("gone", []) if plan.get("gone") is Array or plan.get("gone") is Dictionary else []:
		out.append(say("is_dead", {"who": mission.title("people." + str(p))}))
	return ", ".join(out)


## Where this end of the open mission leads: {scenario, title, remember, gone}, or {} for nowhere else. `report` is the story engine's.
func next_after(report: Dictionary) -> Dictionary:
	if open_one() == "" or str(report.get("ending", "")) == "":
		return {}
	var campaign: RefCounted = files.load_part.call("format/campaign.gd").new()
	var step: Dictionary = campaign.leads({"scenario": files.name, "campaign": called, "mission": open_one(), "gone": for_battle().gone}, files.pack_reader(), str(report.ending),
		str(report.get("result", "")) == "won", report.get("remember", {}), report.get("people", {}))
	if not missions().has(step.get("to")) or step.to == open_one():
		return {}
	return {"scenario": scenario_of(step.to), "title": title_of(step.to), "remember": report.get("remember", {}), "gone": step.get("gone", {}).keys()}


## Opens the next mission with what this one has left, and tries it: `how` is called once it stands.
func go_on(next: Dictionary, how: Callable) -> void:
	window.open_other(next.scenario, func() -> void:
		_begins[_key(next.scenario)] = {"remember": next.remember.duplicate(true), "gone": next.gone.duplicate()}
		window.when_ready(how))


# --- What goes along -----------------------------------------------------------------------------

## A switch, number or word of the open mission is remembered from now on. All missions know it then, so it leaves this one's own.
func remember(value: String) -> void:
	var about: Variant = mission.all_of("values").get(value)
	if not about is Dictionary or remembered().has(value):
		return
	# What a player picks in a role is asked anew in each mission.
	if mission.choices().any(func(one: Dictionary) -> bool: return str(one.get("value", "")) == value):
		window.toast(say("not_a_choice"))
		return
	var kept: Dictionary = about.duplicate(true)
	for field in kept.keys():
		if not field in ["type", "start", "least", "most", "of"]:
			kept.erase(field)
	if change(func(now: Dictionary) -> void: now["remember"] = _table(now.get("remember")).merged({value: kept})):
		mission.edits.set_part(["values", value], null)
		window.desk.choose([])
		window.save()


func add_value(text: String, about: Dictionary) -> void:
	var n := _free(mission.as_name(text, "value"), func(name: String) -> bool: return remembered().has(name) or mission.all_of("values").has(name))
	# "Bring Anna Voss home" can't be read back from "bring_anna_voss_home", so it is kept as it was written.
	var whole: Dictionary = about if mission.readable(n) == text.strip_edges() else about.merged({"name": text.strip_edges()})
	change(func(now: Dictionary) -> void: now["remember"] = _table(now.get("remember")).merged({n: whole}))


## No longer remembered. A mission that still sets it or asks for it couldn't be played after that, so its name is said first.
func forget(value: String) -> void:
	var still: Array = in_order().filter(func(m: String) -> bool: return JSON.stringify(_scenario(m)).contains(JSON.stringify(value)))
	if still.is_empty():
		set_value(value, null)
		return
	window.ask_people(say("forget_ask", {"what": mission.title("values." + value)}), say("forget_text", {"missions": ", ".join(still.map(title_of))}),
		[[say("forget_it"), set_value.bind(value, null)], [window._say("pick.cancel"), Callable()]])


func set_value(value: String, about: Variant) -> void:
	change(func(now: Dictionary) -> void:
		var all := _table(now.get("remember"))
		if about == null:
			all.erase(value)
			# No way may ask for something that nobody remembers.
			for m in now.missions.keys().filter(func(one: Variant) -> bool: return now.missions[one] is Dictionary):
				now.missions[m]["next"] = _ways_in(now, m).filter(func(way: Dictionary) -> bool: return str(_table(way.get("if")).get("value", "")) != value)
		else:
			all[value] = about
		now["remember"] = all
		if all.is_empty():
			now.erase("remember"))


static func _free(wanted: String, taken: Callable) -> String:
	var out := wanted
	var i := 2
	while taken.call(out):
		out = "%s_%d" % [wanted, i]
		i += 1
	return out


## Everybody with a name in any mission of the campaign: {name in the files: what is known about them}. The open mission goes first.
func everybody() -> Dictionary:
	var out: Dictionary = mission.all_of("people").merged(files.people())
	for m in in_order():
		out.merge(_table(_scenario(m).get("people")))
	for person in out.keys():
		if not out[person] is Dictionary:
			out.erase(person)
	return out


## What people read for somebody who may be in another mission only.
func name_of_person(person: String) -> String:
	var called_: Variant = everybody().get(person, {}).get("name")
	return window.look.plain(files.words(called_), 60) if called_ is String and called_ != "" else mission.title("people." + person)


# From now on every mission knows this person. False, with a message, if the disk says no.
func _share(person: String) -> bool:
	if files.people().has(person):
		return true
	var about: Variant = everybody().get(person)
	if about is Dictionary and files.share_person(person, about):
		mission.shared = files.people()
		return true
	window.toast(window.look.say("map.saved.failed"))
	return false


# As many whole words as fit, because a name in the file has 40 letters and is what people read, too.
static func _short(text: String, letters: int) -> String:
	if text.length() <= letters:
		return text
	var cut := text.left(letters + 1).rfind(" ")
	return text.left(cut if cut > letters / 3 else letters).rstrip(" ,.;:")


## The missions after can ask whether this goal of the open one was reached: a switch that the campaign remembers, and a trigger
## that sets it.
func remember_goal(id: String) -> void:
	if kept_by(id) != "":
		return
	var goal: String = mission.name_of(id)
	var text := _short(mission.title(id), 40)
	var before: Array = remembered().keys()
	# "Keep Anna alive" is only done when the battle is over, and no trigger runs after that. So it holds from the start, until it fails.
	var lasts := _lasts(mission.entry(id))
	add_value(text, {"type": "switch", "start": lasts})
	var made: Array = remembered().keys().filter(func(v: String) -> bool: return not v in before)
	if made.is_empty():
		return
	mission._as_one(say("remembers"), func() -> void:
		var event: String = mission.add("events", {"name": text, "when": {"failed" if lasts else "done": goal}, "do": [{"set": made[0], "to": not lasts}]}, text)
		# Before all others: one that ends the mission in the same moment would leave no time for it.
		if event != "":
			mission.edits.sort_part("events", [mission.name_of(event)]))
	window.toast(say("goal_kept", {"what": mission.title("values." + made[0])}), 7.0)


func _lasts(goal: Variant) -> bool:
	return goal is Dictionary and (goal.get("do") == "keep_alive" or mission._yes(goal.get("unless_failed")))


## Optional goals of the other missions before anybody remembers them: [[scenario, goal, its words], ...].
func goals_elsewhere() -> Array:
	var out := []
	for m in in_order():
		var from := _scenario(m)
		if m == open_one():
			continue
		var goals := _table(from.get("goals"))
		var events: Array = _table(from.get("events")).values()
		for g in goals:
			if goals[g] is Dictionary and mission._yes(goals[g].get("optional")) and not events.any(func(e: Variant) -> bool: return e is Dictionary and e.get("when") is Dictionary and (parts.same(e.when, {"done": g}) or parts.same(e.when, {"failed": g}) and _lasts(goals[g]))):
				out.append([scenario_of(m), str(g), window.look.plain(files.words(goals[g].get("text", g)), 60)])
	return out


## The same for a goal of another mission: that one is opened, gets its trigger and is saved, and then the maker is back here.
func remember_there(scenario: String, goal: String) -> void:
	var back: String = files.name
	window.open_other(scenario, func() -> void:
		remember_goal("goals." + goal)
		window.save(window.open_other.bind(back, func() -> void: window.desk.take_layer("campaign"))))


## What the campaign remembers this goal by, or "".
func kept_by(id: String) -> String:
	for event in mission.ids("triggers"):
		var e: Dictionary = mission.entry(event)
		if e.get("when") is Dictionary and parts.same(e.when, {"failed" if _lasts(mission.entry(id)) else "done": mission.name_of(id)}) and e.get("do") is Array:
			for step in e.do:
				if step is Dictionary and step.get("set") is String and remembered().has(step.set):
					return step.set
	return ""


## Whoever is in this list and dies doesn't come back in the missions after. For that the whole pack has to know them.
func carry(person: String, on: bool) -> void:
	if on and not _share(person):
		return
	change(func(now: Dictionary) -> void:
		var some := carried().filter(func(p: String) -> bool: return p != person)
		if on:
			some.append(person)
		var all := _table(now.get("carry"))
		all["people"] = some
		if not all.has("if_dead"):
			all["if_dead"] = "gone"
		now["carry"] = all
		if some.is_empty():
			now.erase("carry"))


func set_if_dead(how: String) -> void:
	change(func(now: Dictionary) -> void: now["carry"] = _table(now.get("carry")).merged({"if_dead": how}, true))
