extends RefCounted
## Where the entries of a scenario name each other: an order names a group and a place, a talk names who speaks.
## For renaming something everywhere, and for "what uses this?". What a word takes comes from words.json.
##
## of(scenario) gives [{"id": "events.alarm", "spot": "do.0.place", "to": "places.mill"}, ...]. `id` is the entry that names
## something, or "briefing", "lists", "radio" or "gods_eye" as a whole. A name inside a sum such as "=men(\"guard\") > 3" or a text such as "Wave {waves}" also has "from" and "letters", where it stands
## in the text. A name that is a key, as in the answers to a question, has "key": true.
## Nothing here trusts the shape of the data.

const PARTS_OF := {"who": ["groups", "sides", "people"], "hearer": ["sides", "seats"], "path": ["places"], "group_or_side": ["groups", "sides"], "person": ["people"], "sound_or_all": ["sounds"]}
const FIELDS := {
	"seats": {"side": "side", "if_empty": "seat", "person": "person"},
	"groups": {"side": "side", "at": "place", "people": "person", "seat": "seat", "rides": "group", "units": "unit"},
	"goals": {"after": "goal", "heard_by": "hearer", "side": "side", "place": "place", "group": "group_or_side", "person": "person", "text": "text"},
	"talks": {"heard_by": "hearer"},
	"endings": {"side": "side", "title": "text", "text": "text"},
	"achievements": {"goal": "goal", "ending": "ending", "title": "text", "about": "text"},
	"people": {"side": "side", "if_dead": "person", "class": "unit"},
	"unit_types": {"from": "unit"},
	"posts": {"side": "side", "held_by": "person", "leads": "group"},
	"places": {"around": "who", "seen_by": "group"},
	"music": {"for": "ending"},
	"sounds": {"for": "ending", "at": "place"},
}
## The same for a dry run, which lies in a file of its own.
const IN_DRY_RUN := {"kill": ["groups"], "put": ["groups"], "walk": ["groups"], "to": ["places", "groups"], "place": ["places"], "notice": ["groups"], "what": ["groups"], "die": ["people"],
	"wound": ["people"], "capture": ["people", "groups"], "shoot_at": ["people", "groups"], "call": ["events"], "run_low": ["people", "groups"], "ruin": ["places"], "group": ["groups"], "by": ["seats"], "side": ["sides"]}
const EXPECTED := {"ending": "endings", "ran": "events", "never": "events", "done": "goals", "failed": "goals", "winner": "sides", "achieved": "achievements"}
const LINE := {"who": "person", "say": "text", "look": "place", "from": "place", "to": "place", "at": "place"}
const MOST_DEEP := 24

var _w := {}
var _data                   # map_data.gd
var _s := {}
var _out := []
var _id := ""
var _in_text := RegEx.create_from_string("\\{([a-z][a-z0-9_]*)(:time)?\\}")
var _sum := RegEx.create_from_string("\"([a-z0-9_]*)\"|(?<![\\w.$])([a-z][a-z0-9_]*)(?!\\w|\\s*\\()")


func setup(words: Dictionary, map_data) -> void:
	_w = words
	_data = map_data


func of(scenario: Dictionary) -> Array:
	_s = scenario
	_out = []
	for part in _data.SCENARIO_LAYERS + _data.LAYERS:
		var entries: Dictionary = _data.layer_in(scenario, part)
		for n in entries:
			_id = _data.id_of(part, str(n))
			if entries[n] is Dictionary:
				_entry(part, entries[n])
	_id = "briefing"
	var briefing = scenario.get("briefing")
	for i in briefing.size() if briefing is Array else 0:
		_fields(LINE, briefing[i], str(i))
	# A list is no entry with fields, only names of groups.
	_id = "lists"
	var lists = scenario.get("lists")
	for n in lists if lists is Dictionary else {}:
		if lists[n] is Array:
			_see("group", lists[n], str(n), 0)
	_id = "radio"
	_fields({"station": "music", "name": "text"}, scenario.get("radio"), "")
	_id = "gods_eye"
	_limits(scenario.get("gods_eye"), "")
	var out := _out
	_s = {}
	_out = []
	return out


## Those that name this one.
func used_by(scenario: Dictionary, id: String) -> Array:
	return of(scenario).filter(func(m: Dictionary) -> bool: return m.to == id)


func _entry(part: String, e: Dictionary) -> void:
	_fields(FIELDS.get(part, {"side": "side"} if not part in _data.SCENARIO_LAYERS else {}), e, "")
	match part:
		"seats":
			_limits(e.get("gods_eye"), "gods_eye.")
			var choices = e.get("choices")
			for n in choices if choices is Dictionary else {}:
				_fields({"value": "value"}, choices[n], "choices.%s" % n)
		"groups":
			_fields(_w.steps.order.may, e.get("order"), "order")
			var needs = e.get("with")
			for v in needs if needs is Dictionary else {}:
				_out.append({"id": _id, "spot": "with.%s" % v, "to": "values." + str(v), "key": true})
		"events":
			_condition(e.get("when"), "when", 0)
			_steps(e.get("do"), "do", 0)
		"own_steps":
			_steps(e.get("do"), "do", 0)
		"talks":
			_lines(e)


## Limits of Gods Eye View, in the scenario or a role: what is paid with are numbers of the scenario.
func _limits(eye: Variant, at: String) -> void:
	var there := func(from: Variant, field: String) -> Dictionary: return from[field] if from is Dictionary and from.get(field) is Dictionary else {}
	var resources: Dictionary = there.call(eye, "resources")
	for n in resources:
		_out.append({"id": _id, "spot": "%sresources.%s" % [at, n], "to": "values." + str(n), "key": true})
		_fields({"name": "text"}, resources[n], "%sresources.%s" % [at, n])
	var can: Dictionary = there.call(eye, "can")
	for n in can:
		var spot := "%scan.%s" % [at, n]
		_fields({"name": "text", "places": "place", "units": "unit", "side": "side"}, can[n], spot)
		for x in there.call(can[n], "costs"):
			_out.append({"id": _id, "spot": "%s.costs.%s" % [spot, x], "to": "values." + str(x), "key": true})
		var led_by: Variant = can[n].get("led_by") if can[n] is Dictionary else null
		for place in led_by if led_by is Dictionary else {}:
			_out.append({"id": _id, "spot": "%s.led_by.%s" % [spot, place], "to": "places." + str(place), "key": true})
			if not _is_no_seat(led_by[place]):
				_see("seat", led_by[place], "%s.led_by.%s" % [spot, place], 0)
		if led_by is String and not _is_no_seat(led_by):
			_see("seat", led_by, spot + ".led_by", 0)


static func _is_no_seat(who: Variant) -> bool:
	return not who is String or who in ["me", "ai"]


func _lines(e: Dictionary) -> void:
	var lines = e.get("lines")
	for i in lines.size() if lines is Array else 0:
		_fields(LINE, lines[i], "lines.%d" % i)
	var ask = e.get("then_ask")
	_fields({"asked": "hearer", "text": "text"}, ask, "then_ask")
	var choices = ask.get("choices") if ask is Dictionary else null
	for i in choices.size() if choices is Array else 0:
		_fields({"say": "text"}, choices[i], "then_ask.choices.%d" % i)
		var sets = choices[i].get("set") if choices[i] is Dictionary else null
		for v in sets if sets is Dictionary else {}:
			_out.append({"id": _id, "spot": "then_ask.choices.%d.set.%s" % [i, v], "to": "values." + str(v), "key": true})


func _fields(kinds: Dictionary, e: Variant, at: String) -> void:
	if e is Dictionary:
		for f in kinds:
			if e.has(f):
				_see(str(kinds[f]), e[f], f if at == "" else at + "." + f, 0)


func _steps(list: Variant, at: String, deep: int) -> void:
	for i in list.size() if list is Array and deep < MOST_DEEP else 0:
		var step = list[i]
		if not step is Dictionary:
			continue
		if step.get("use") is String:
			_see("own_step", step.use, "%s.%d.use" % [at, i], deep)
			var own = _data.layer_in(_s, "own_steps").get(step.use)
			if own == null:
				own = _w.get("ready", {}).get("own_steps", {}).get(step.use)
			if own is Dictionary and own.get("blanks") is Dictionary:
				_fields(own.blanks, step, "%s.%d" % [at, i])
			continue
		_word(_w.steps, step, "%s.%d" % [at, i], deep)


## The dry run with the new name in place of the old one. The same as before if it doesn't name this one.
static func renamed_in_dry_run(plan: Dictionary, part: String, old: String, new: String) -> Dictionary:
	var out := plan.duplicate(true)
	for x in out.then if out.get("then") is Array else []:
		if x is Dictionary:
			for f in IN_DRY_RUN:
				if part in IN_DRY_RUN[f] and x.get(f) is String and x[f] == old:
					x[f] = new
			if part == "unit_types" and x.get("units") is Array:          # "scouts:4" are four of them
				x["units"] = x.units.map(func(u: Variant) -> Variant: return new + u.substr(old.length()) if u is String and u.get_slice(":", 0) == old else u)
	if part == "people" and out.get("gone") is Array:
		out["gone"] = out.gone.map(func(n: Variant) -> Variant: return new if n is String and n == old else n)
	if out.get("expect") is Dictionary:
		for f in EXPECTED:
			var value = out.expect.get(f)
			if EXPECTED[f] != part:
				continue
			if value is Array:
				out.expect[f] = value.map(func(n: Variant) -> Variant: return new if n is String and n == old else n)
			elif value is String and value == old:
				out.expect[f] = new
	var keys: String = {"talks": "answers", "seats": "seats"}.get(part, "")
	if out.get(keys) is Dictionary and out[keys].has(old):
		var with_new := {}
		for n in out[keys]:
			with_new[new if n is String and n == old else n] = out[keys][n]
		out[keys] = with_new
	return out


func _condition(c: Variant, at: String, deep: int) -> void:
	if c is Dictionary and deep < MOST_DEEP:
		_word(_w.conditions, c, at, deep)
	elif c is String:
		_see("anything", c, at, deep)


func _word(among: Dictionary, e: Dictionary, at: String, deep: int) -> void:
	for word in e:
		if among.has(word):
			var about: Dictionary = among[word]
			_see(str(about.get("takes", "")), e[word], at + "." + word, deep)
			for more in ["with", "may"]:
				for f in about.get(more, {}):
					if e.has(f) and f != word:
						_see(str(about[more][f]), e[f], at + "." + f, deep)
			return


func _see(kind: String, value: Variant, at: String, deep: int) -> void:
	if deep >= MOST_DEEP:
		return
	if kind == "text":
		_look_in_text(value, at)
		return
	match kind:
		"steps":
			_steps(value, at, deep + 1)
			return
		"condition":
			_condition(value, at, deep + 1)
			return
		"conditions":
			for i in value.size() if value is Array else 0:
				_condition(value[i], "%s.%d" % [at, i], deep + 1)
			return
	if value is Array:
		for i in value.size():
			if value[i] is String:
				_see(kind, value[i], "%s.%d" % [at, i], deep + 1)
	elif value is Dictionary:
		if value.has("of"):             # all groups of a side
			_see("side", value.of, at + ".of", deep + 1)
		if value.get("list") is String and value.list != "":
			_out.append({"id": _id, "spot": at + ".list", "to": "lists." + value.list})
	elif value is String and value.begins_with("="):
		_look_in_sum(value, at)
	elif kind == "unit" and value is String:
		# "guard:6" are six men of a type of the scenario's own. The other units come with the Box or the pack.
		var type: String = value.get_slice(":", 0)
		if _data.layer_in(_s, "unit_types").has(type):
			_out.append({"id": _id, "spot": at, "to": "unit_types." + type, "from": 0, "letters": type.length()})
	elif value is String and value != "" and not value.begins_with("$"):
		var part := _part_for(kind, value)
		if part != "":
			_out.append({"id": _id, "spot": at, "to": part + "." + value})


## Which part a name of this kind belongs to. The first one that could have it, when none has.
func _part_for(kind: String, name: String) -> String:
	var could := []
	for one in kind.split("|"):
		could.append_array(PARTS_OF.get(one, [one, one + "s"]).filter(func(p: String) -> bool: return p in _data.SCENARIO_LAYERS))
	for part in could:
		if _data.layer_in(_s, part).has(name):
			return part
	# Where a group can stand, a list of them often can, too.
	if "groups" in could and _s.get("lists") is Dictionary and _s.lists.has(name):
		return "lists"
	return could[0] if not could.is_empty() else ""


## "Wave {waves}, {time_left:time} left" names two values. A text in `text/` ("@bridge.title") belongs to the whole pack, so what it names isn't seen here.
func _look_in_text(text: Variant, at: String) -> void:
	if not text is String or not text.contains("{"):
		return
	for found in _in_text.search_all(text.left(2000)):
		if _data.layer_in(_s, "values").has(found.get_string(1)):
			_out.append({"id": _id, "spot": at, "to": "values." + found.get_string(1), "from": found.get_start(1), "letters": found.get_string(1).length()})


func _look_in_sum(text: String, at: String) -> void:
	for found in _sum.search_all(text.left(2000)):
		var group := 1 if found.get_string(1) != "" else 2
		var name := found.get_string(group)
		# way == "guard" compares a word. Only what stands in the brackets of a call is somebody's name.
		var before := text.left(found.get_start()).strip_edges(false, true)
		if group == 1 and not (before.ends_with(",") or before.ends_with("(") and before.length() > 1 and before[-2].is_valid_identifier()):
			continue
		if name == "" or group == 2 and not _data.layer_in(_s, "values").has(name):
			continue
		var to := _part_for("who", name) if group == 1 else "values"
		_out.append({"id": _id, "spot": at, "to": to + "." + name, "from": found.get_start(group), "letters": name.length()})
