extends Control
## The sheet for limits of Gods Eye View: what somebody up there can do, what it costs, and what there is to pay with. For the
## host or whoever plays alone, or for one role. Without limits it offers ready-made ones. What each word means is in words.json.

const NAME_WIDE := 150.0
const WIDE := 900.0

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look

var whose := ""                       # a role, or "" for the scenario
var _ready_ones: GDScript
var _scroll: ScrollContainer
var _all: VBoxContainer
var _wrong: VBoxContainer


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_ready_ones = sheet.window.late.call("edit/ready_limits.gd")
	_all = look.column(8)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	resized.connect(func() -> void:
		if visible:
			fill.call_deferred())


func tools() -> Array:
	return []


func left() -> void:
	pass


func hint() -> String:
	return say("hint.limits")


func key(_event: InputEventKey) -> bool:
	return false


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func show_problems() -> void:
	if not is_instance_valid(_wrong):
		return
	parts.clear(_wrong)
	var at := "gods_eye" if whose == "" else "seats.%s.gods_eye" % whose
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("where", "")).begins_with(at) or str(f.get("id", "")) == "seats." + whose and str(f.get("spot", "")).begins_with("gods_eye")).slice(0, 6):
		_wrong.add_child(look.paragraph(f.text, 3, 13, look.THEIRS if f.level == "error" else look.WARN))


## Shows those of this role, or with "" those of the scenario.
func show_for(seat: String) -> void:
	whose = seat
	if is_node_ready() and visible:
		fill()


func fill() -> void:
	if whose != "" and mission.entry("seats." + whose) == null:
		whose = ""
	var before := _scroll.scroll_vertical
	parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, WIDE)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_all.add_child(look.paragraph(say("limits.about"), 6, 14, look.SOFT))
	var roles: Array = mission.ids("seats").map(func(id: String) -> Array: return [mission.name_of(id), mission.title(id)])
	_row(say("limits.whose"), [parts.choice([["", say("limits.scenario")]] + roles.slice(0, 12), whose, show_for)])
	_wrong = look.column(3)
	_all.add_child(_wrong)
	show_problems()
	var eye: Variant = now()
	if not eye is Dictionary:
		_none(eye)
	else:
		if whose != "" and not parts.same(sheet.desk.edits.scenario.get("gods_eye"), "no"):
			_all.add_child(look.paragraph(say("limits.others"), 4, 14, look.WARN))
			var only: Button = parts.button(say("limits.only_they"), func() -> void: sheet.desk.edits.set_part(["gods_eye"], "no"), "eye_off")
			only.name = "only_they"
			_add_left(only)
		_resources(eye)
		_can(eye)
		_all.add_child(look.gap(8))
		_add_left(parts.button(say("limits.off"), func() -> void: put("yes" if whose != "" else null), "trash"))
	parts.keep_width(_all, _all.custom_minimum_size.x - 60.0)
	_scroll.set_deferred("scroll_vertical", before)


# --- What is there, and changing it --------------------------------------------------------------

func now() -> Variant:
	var from: Variant = sheet.desk.edits.scenario if whose == "" else mission.entry("seats." + whose)
	return from.get("gods_eye") if from is Dictionary else null


func put(eye: Variant, values := {}) -> void:
	var edits: RefCounted = sheet.desk.edits
	mission._as_one(say("do.change_one", {"what": say("layer.limits")}), func() -> void:
		if not values.is_empty() and not edits.scenario.get("values") is Dictionary:
			edits.set_part(["values"], {})
		for n in values:
			edits.set_part(["values", n], values[n])
		if whose == "":
			edits.set_part(["gods_eye"], eye)
		else:
			mission.change("seats." + whose, {"gods_eye": eye}))


## `spot`: "can.squads.most". Null takes it out.
func change(spot: String, value: Variant, values := {}) -> void:
	var eye: Dictionary = now().duplicate(true)
	mission._write(eye, spot, value)
	put(eye, values)


# What was written into the file by hand can have any shape.
static func _in(e: Variant, key: String) -> Dictionary:
	return e[key] if e is Dictionary and e.get(key) is Dictionary else {}


# --- Without limits ------------------------------------------------------------------------------

func _none(eye: Variant) -> void:
	var has: String = say("limits.now_no") if parts.same(eye, "no") or eye == null and whose != "" else say("limits.now_free")
	_all.add_child(look.paragraph(has, 3, 15, look.INK))
	_all.add_child(look.gap(4))
	_all.add_child(look.heading(say("limits.begin")))
	for which in _ready_ones.ALL:
		var row: VBoxContainer = look.column(3)
		var b: Button = parts.button(say("limits.ready." + which), take_ready.bind(which), "plus")
		b.name = "ready_" + which
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.add_child(b)
		row.add_child(look.paragraph(say("limits.ready.%s.about" % which), 4, 13, look.FAINT))
		_all.add_child(row)


func take_ready(which: String) -> void:
	var side: String = mission.side_of("seats." + whose) if whose != "" else ""
	# Somebody on no side helps the first side that people lead.
	if whose != "" and side == "":
		var led: Array = mission.led_by_players() + mission.all_of("sides").keys()
		side = str(led[0]) if not led.is_empty() else ""
	elif whose != "":
		side = ""
	var got: Dictionary = _ready_ones.made(which, side, {"infantry": say("limits.infantry"), "supplies": say("limits.supplies")}, mission.taken("values"))
	put(got.eye, got.values)


# --- What there is to pay with -------------------------------------------------------------------

func _resources(eye: Dictionary) -> void:
	var fields: Dictionary = _about().resources.fields
	var there := _in(eye, "resources")
	_all.add_child(look.gap(6))
	_all.add_child(look.heading(say("limits.resources")))
	_all.add_child(look.paragraph(say("limits.resources_about"), 3, 13, look.FAINT))
	for n in there:
		var e := _in(there, n)
		var box := _box()
		var head: HBoxContainer = look.row(6)
		var name: LineEdit = parts.field(mission.read(e.name) if e.get("name") is String else str(n), func(text: String) -> void: change("resources.%s.name" % n, text.strip_edges() if text.strip_edges() != "" else mission.readable(str(n))), "", 40)
		name.name = "name_%s" % n
		name.add_theme_font_override("font", look.font(600))
		head.add_child(name)
		head.add_child(parts.button("", _drop_resource.bind(str(n)), "trash", say("menu.remove")))
		box.add_child(head)
		var value: Variant = mission.entry("values." + str(n))
		var about: Dictionary = value if value is Dictionary else {}
		var numbers: HFlowContainer = look.flow(14)
		for f in ["start", "most"]:
			numbers.add_child(_number(say("limits." + f), "%s_%s" % [f, n], about.get(f), 0, 9999, func(to: float) -> void: _set_value(str(n), f, int(to))))
		numbers.add_child(_number(say("limits.each_minute"), "each_minute_%s" % n, e.get("each_minute", 0), fields.each_minute.least, fields.each_minute.most, func(to: float) -> void: change("resources.%s.each_minute" % n, to if to > 0 else null), 0.5))
		box.add_child(numbers)
		var signs: Array = Array(str(fields.sign.kind).split("|")).map(func(s: String) -> Array: return [s, say("limits.sign." + s)])
		_row(say("limits.sign"), [parts.choice(signs, e.get("sign", fields.sign.usual), func(to: String) -> void: change("resources.%s.sign" % n, to))], box)
	var more: Button = parts.button(say("limits.add_resource"), _add_resource, "plus")
	more.name = "add_resource"
	more.disabled = there.size() >= int(mission.words.limits.get("eye_resources", 4))
	_add_left(more)


func _add_resource() -> void:
	sheet.window.ask_for_text(say("limits.ask_resource"), say("limits.supplies"), say("ok"), func(text: String) -> void:
		if text.strip_edges() == "" or not now() is Dictionary:
			return
		var eye: Dictionary = now().duplicate(true)
		var name: String = mission.free_name("values", text)
		eye["resources"] = _in(eye, "resources").merged({name: {"name": text.strip_edges().left(40)}})
		put(eye, {name: {"type": "number", "start": 40, "least": 0, "most": 100}}))


# Its number goes with it, unless something else in the mission asks for that.
func _drop_resource(n: String) -> void:
	var eye: Dictionary = now().duplicate(true)
	_in(eye, "resources").erase(n)
	for one in _in(eye, "can"):
		var costs := _in(_in(eye, "can")[one], "costs")
		costs.erase(n)
		if costs.is_empty() and _in(eye, "can")[one] is Dictionary:
			_in(eye, "can")[one].erase("costs")
	mission._as_one(say("do.change_one", {"what": say("layer.limits")}), func() -> void:
		put(eye)
		if sheet.desk.edits.used_by("values." + n).is_empty() and mission.entry("values." + n) != null:
			sheet.desk.edits.set_part(["values", n], null))


# More at the start than there can ever be, or the other way round, isn't possible. So the other number follows.
func _set_value(n: String, field: String, to: int) -> void:
	var v: Variant = mission.entry("values." + n)
	var e: Dictionary = v.duplicate(true) if v is Dictionary else {}
	e.merge({"type": "number", "least": 0, "start": 0, "most": to}, false)
	e[field] = to
	if (e.start is int or e.start is float) and (e.most is int or e.most is float) and e.start > e.most:
		e["most" if field == "start" else "start"] = to
	put(now(), {n: e})


# --- What can be done ----------------------------------------------------------------------------

func _can(eye: Dictionary) -> void:
	var there := _in(eye, "can")
	_all.add_child(look.gap(8))
	_all.add_child(look.heading(say("limits.can")))
	_all.add_child(look.paragraph(say("limits.can_about"), 3, 13, look.FAINT))
	for n in there:
		if there[n] is Dictionary:
			_help(str(n), there[n], _in(eye, "resources"))
	var more: Button = parts.button(say("limits.add_help"), Callable(), "plus")
	more.name = "add_help"
	more.disabled = there.size() >= int(mission.words.limits.get("eye_helps", 12))
	more.pressed.connect(func() -> void:
		var all: Array = _about()["do"].keys().map(func(word: String) -> Array: return [word, say("limits.do." + word), say("limits.do.%s.about" % word)])
		sheet.window.blank.choose_from(more.get_global_rect(), all, say("list.search"), add_help))
	_add_left(more)


func add_help(word: String) -> void:
	var eye: Dictionary = now().duplicate(true)
	var can := _in(eye, "can")
	var made := {"do": word}
	if word == "bring":
		# What another entry brings already can't be in this one, too.
		var there := []
		for n in can:
			there.append_array(can[n].units if can[n] is Dictionary and can[n].get("units") is Array else [])
		var free: Array = (["rifles"] + mission.all_units().keys()).filter(func(u: String) -> bool: return not u in there)
		made["units"] = free.slice(0, 1)
	if word in ["bring", "lay_mines"] and whose != "" and mission.side_of("seats." + whose) == "":
		var led: Array = mission.led_by_players() + mission.all_of("sides").keys()
		made["side"] = str(led[0]) if not led.is_empty() else ""
	can[_ready_ones.free_name(word, can)] = made
	eye["can"] = can
	put(eye)


func _help(n: String, e: Dictionary, resources: Dictionary) -> void:
	var at := "can.%s." % n
	var word: String = e["do"] if e.get("do") is String and _about()["do"].has(e["do"]) else ""
	var may: Array = _about()["do"][word].may if word != "" else []
	var fields: Dictionary = _about().can.fields
	var box := _box()
	var head: HBoxContainer = look.row(8)
	var title: Label = look.label(say("limits.do." + word) if word != "" else mission.readable(n), 15, look.INK, 600)
	title.custom_minimum_size.x = NAME_WIDE
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	var name: LineEdit = parts.field(mission.read(e.name) if e.get("name") is String else "", func(text: String) -> void: change(at + "name", text.strip_edges() if text.strip_edges() != "" else null), say("limits.name_hint"), 40)
	name.name = "called_%s" % n
	head.add_child(name)
	head.add_child(parts.button("", func() -> void: change("can." + n, null), "trash", say("menu.remove")))
	box.add_child(head)
	if "units" in may:
		_row(say("limits.units"), [_chips(at + "units", e.get("units"), "unit", mission.unit_name, say("limits.add_unit"))], box)
	if "side" in may:
		var sides: Array = mission.all_of("sides").keys().map(func(s: Variant) -> Array: return [str(s), mission.title("sides." + str(s))])
		if whose == "" or mission.side_of("seats." + whose) != "" or not word in ["bring", "lay_mines"]:
			sides.push_front([null, say("limits.own_side" if whose == "" or mission.side_of("seats." + whose) != "" else "limits.any_side")])
		if e.get("side") is Array:
			sides.append([e.side, ", ".join(e.side.map(func(s: Variant) -> String: return mission.title("sides." + str(s))))])
		_row(say("limits.side"), [parts.choice(sides, e.get("side"), func(to: Variant) -> void: change(at + "side", to))], box)
	if not resources.is_empty():
		var some := []
		for r in resources:
			var called: String = mission.read(resources[r].name) if resources[r] is Dictionary and resources[r].get("name") is String else str(r)
			some.append(_number(called, "costs_%s_%s" % [n, r], _in(e, "costs").get(r, 0), 0, 9999, func(to: float) -> void: _set_price(n, str(r), int(to)), 1.0, true))
		if "for_each" in may and not _in(e, "costs").is_empty():
			some.append(parts.choice(Array(str(fields.for_each.kind).split("|")).map(func(f: String) -> Array: return [f, say("limits.for_each." + f)]), e.get("for_each", "time"), func(to: String) -> void: change(at + "for_each", to if to != "time" else null)))
		_row(say("limits.costs"), some, box)
	_row(say("limits.often"), [
		_written("most_" + n, e.get("most"), say("limits.always"), func(text: String) -> void:
			change(at + "most", clampi(int(text), 1, int(fields.most.most)) if text.is_valid_int() else null), 90),
		_label(say("limits.rest")),
		_written("rest_" + n, e.get("rest"), say("limits.no_rest"), func(text: String) -> void: _set_time(at + "rest", text), 90)], box)
	for f in ["for", "count", "size"]:
		if not f in may:
			continue
		if f == "size":
			_row(say("limits.size"), [parts.choice(mission.options("size").map(func(one: Array) -> Array: return [one[0], one[1]]), e.get("size", "medium"), func(to: String) -> void: change(at + "size", to))], box)
		elif f == "for":
			_row(say("limits.for"), [_written("for_" + n, e.get("for"), "0:20", func(text: String) -> void: _set_time(at + "for", text), 90)], box)
		else:
			_row(say("limits.count"), [_number("", "count_" + n, e.get("count", fields.count.usual), fields.count.least, fields.count.most, func(to: float) -> void: change(at + "count", int(to)))], box)
	if "places" in may:
		_row(say("limits.places"), [_chips(at + "places", e.get("places"), "place", func(p: String) -> String: return mission.title("places." + p), say("limits.add_place"))], box)
		_row(say("limits.enemy"), [_number("", "enemy_" + n, e.get("enemy_at_least", 0), fields.enemy_at_least.least, fields.enemy_at_least.most, func(to: float) -> void: change(at + "enemy_at_least", int(to) if to > 0 else null)), _label(say("limits.metres"))], box)
	if "led_by" in may:
		_led_by(at, e, box)


# One answer for all, or one for each place.
func _led_by(at: String, e: Dictionary, box: Control) -> void:
	var side: Variant = e.get("side", mission.side_of("seats." + whose) if whose != "" else null)
	var who := [["me", say("limits.led.me")], ["ai", say("limits.led.ai")]]
	for id in mission.ids("seats"):
		if mission.name_of(id) != whose and mission.side_of(id) != "" and (side == null or parts.same(side, mission.side_of(id))):
			who.append([mission.name_of(id), mission.title(id)])
	var places: Array = e.places.filter(func(p: Variant) -> bool: return p is String) if e.get("places") is Array else []
	var table: bool = e.get("led_by") is Dictionary
	var ways: Array = who.duplicate()
	if places.size() > 1 or table:
		ways.append(["places", say("limits.led.places")])
	_row(say("limits.led_by"), [parts.choice(ways, "places" if table else e.get("led_by", "me"), func(to: String) -> void:
		var all := {}
		for p in places:
			all[p] = "me" if table or not e.get("led_by") is String else e.led_by
		change(at + "led_by", all if to == "places" else to if to != "me" else null))], box)
	for p in places if table else []:
		_row(mission.title("places." + p), [parts.choice(who, e.led_by.get(p), func(to: String) -> void: change(at + "led_by." + p, to))], box)


func _set_price(n: String, resource: String, to: int) -> void:
	var eye: Dictionary = now().duplicate(true)
	var e: Dictionary = eye.can[n]
	var costs := _in(e, "costs")
	if to > 0:
		costs[resource] = to
		e["costs"] = costs
	else:
		costs.erase(resource)
		if costs.is_empty():
			e.erase("costs")
			e.erase("for_each")
	put(eye)


func _set_time(spot: String, text: String) -> void:
	var time: String = sheet.window.quick.time_in(text)
	if text.strip_edges() != "" and time == "":
		fill.call_deferred()                 # it was no time, so the old one comes back
	else:
		change(spot, time if time != "" and time != "0:00" else null)


# --- Pieces --------------------------------------------------------------------------------------

func _about() -> Dictionary:
	return mission.words.gods_eye.limits


func _add_left(what: Control) -> void:
	what.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_all.add_child(what)


func _box() -> VBoxContainer:
	var box := PanelContainer.new()
	var style: StyleBoxFlat = look.box(Color(1, 1, 1, 0.035), 14, 12)
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = Color(1, 1, 1, 0.1)
	box.add_theme_stylebox_override("panel", style)
	_all.add_child(box)
	var all: VBoxContainer = look.column(8)
	box.add_child(all)
	return all


func _row(text: String, what: Array, into: Control = null) -> void:
	var row: HBoxContainer = look.row(10)
	var label: Label = look.label(text, 14, look.SOFT)
	label.custom_minimum_size.x = NAME_WIDE if _all.custom_minimum_size.x > 480.0 else 90.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var flow: HFlowContainer = look.flow(8)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for one in what:
		if one is HFlowContainer:
			one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_child(one)
	row.add_child(flow)
	(into if into != null else _all).add_child(row)


func _label(text: String) -> Label:
	var made: Label = look.label(text, 14, look.SOFT)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


func _number(text: String, name: String, value: Variant, least: float, most: float, done: Callable, step := 1.0, after := false) -> Control:
	var pair: HBoxContainer = look.row(6)
	var field: LineEdit = parts.number(value if value is int or value is float else 0.0, least, most, step, done)
	field.name = name
	pair.add_child(field)
	if text != "":
		pair.add_child(_label(text))
		if not after:
			pair.move_child(pair.get_child(1), 0)
	return pair


func _written(name: String, value: Variant, hint: String, done: Callable, wide: float) -> LineEdit:
	var field: LineEdit = parts.field(parts.number_text(value) if value is int or value is float else str(value) if value is String else "", done, hint, 8)
	field.name = name
	field.size_flags_horizontal = Control.SIZE_FILL
	field.custom_minimum_size.x = wide
	return field


# Names one after the other, each with a cross, and a button for one more.
func _chips(spot: String, value: Variant, kind: String, called: Callable, add: String) -> Control:
	var some: Array = value.filter(func(one: Variant) -> bool: return one is String) if value is Array else []
	var made: HFlowContainer = look.flow(6)
	for one in some.slice(0, 80):
		var chip: Button = parts.button(called.call(one), func() -> void:
			var rest: Array = some.filter(func(other: String) -> bool: return other != one)
			change(spot, rest if not rest.is_empty() else null), "cross", say("menu.remove"))
		made.add_child(chip)
	var more: Button = parts.button(add, Callable(), "plus")
	more.name = "add_" + spot.replace(".", "_")
	more.pressed.connect(func() -> void:
		if kind == "place":
			sheet.window.blank.ask(more.get_global_rect(), "place", null, func(to: Variant) -> void:
				if to is String and not to in some:
					change(spot, some + [to]))
		else:
			sheet.window.blank.choose_from(more.get_global_rect(), mission.options(kind).filter(func(o: Array) -> bool: return not o[0] in some), say("list.search"), func(to: String) -> void: change(spot, some + [to])))
	made.add_child(more)
	return made
