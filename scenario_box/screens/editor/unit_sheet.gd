extends Control
## The sheet for unit types of one's own. An open one is a table: what a unit has, how it is in the unit it was made from,
## and how it is here. Only what differs stands in the file, and the arrow behind a line takes it back.

const WHAT := 190.0
const USUAL := 130.0

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look

var only_different := false
var _scroll: ScrollContainer
var _all: VBoxContainer
var _shown := "?"


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = look.column(4)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	resized.connect(func() -> void:
		if visible:
			fill.call_deferred())


func left() -> void:
	pass


func hint() -> String:
	return say("hint.unit_types")


func key(_event: InputEventKey) -> bool:
	return false


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func tools() -> Array:
	if sheet.id == "" or mission.entry(sheet.id) == null:
		return []
	return [parts.choice([[false, say("unit.all")], [true, say("unit.only", {"count": changed(mission.entry(sheet.id)).size()})]], only_different, func(on: bool) -> void:
		only_different = on
		sheet.fill.call_deferred(), true)]


## The settings that this type has of its own.
func changed(e: Dictionary) -> Array:
	return _fields().keys().filter(func(f: String) -> bool: return e.has(f))


func _fields() -> Dictionary:
	return mission.words.get("unit_types", {}).get("fields", {})


func fill() -> void:
	var before := _scroll.scroll_vertical if _shown == sheet.id else 0
	_shown = sheet.id
	parts.clear(_all)
	_wrong = null
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if sheet.id != "" and mission.entry(sheet.id) != null:
		_type(sheet.id, mission.entry(sheet.id))
	else:
		_list()
	_scroll.set_deferred("scroll_vertical", before)


func show_problems() -> void:
	if not is_instance_valid(_wrong):
		return
	parts.clear(_wrong)
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == sheet.id).slice(0, 6):
		_wrong.add_child(look.paragraph(f.text, 3, 13, look.THEIRS if f.level == "error" else look.WARN))

var _wrong: VBoxContainer


func _list() -> void:
	if mission.ids("unit_types").is_empty():
		_all.add_child(parts.nothing_yet(say("unit_types.about"), [[say("new.unit_types"), sheet.window.begin_entry.bind("unit_types")]]))
		return
	_all.add_child(look.paragraph(say("unit_types.about"), 6, 14, look.SOFT))
	_all.add_child(look.gap(4))
	for id in mission.ids("unit_types"):
		var e: Dictionary = mission.entry(id)
		var all: VBoxContainer = sheet.page("seats").card(sheet, _all, id)
		all.add_child(look.paragraph(mission.title(id), 1, 16, look.INK, 600))
		all.add_child(look.paragraph(say("unit.made_from", {"unit": mission.unit_name(e.get("from"))}), 1, 13, look.FAINT))
		var what := changed(e).slice(0, 12).map(func(f: String) -> String: return "%s %s" % [_fields()[f].get("menu", f), _text(f, e[f])])
		all.add_child(look.paragraph(", ".join(what) if not what.is_empty() else say("unit.nothing_yet"), 3, 14, look.SOFT))


# --- One type ------------------------------------------------------------------------------------

func _type(id: String, e: Dictionary) -> void:
	_wrong = look.column(3)
	_all.add_child(_wrong)
	show_problems()
	var ready: Dictionary = mission.own_units.get(mission.name_of(id), {})
	var kind := "vehicles" if ready.get("vehicle", false) else "men"
	var before: Dictionary = mission.own_units.get(e.get("from"), {}).get("with", {}) if e.get("from") is String else {}
	var head: HBoxContainer = look.row(12)
	for one in [[say("unit.what"), WHAT], [mission.unit_name(e.get("from")), USUAL], [mission.title(id), 0.0]]:
		var title: Label = look.label(one[0], 13, look.FAINT, 560)
		title.custom_minimum_size.x = one[1]
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if one[1] == 0.0:
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
	_all.add_child(parts.padded(head, 12, 2, 12, 2))
	var fields := _fields()
	var shown := 0
	for f in fields:
		# What this kind of unit can't have is only shown if it stands there by mistake, so that it can be taken out.
		if fields[f].get("soon", false) or not e.has(f) and (only_different or not kind in fields[f]["for"]):
			continue
		_row(id, e, f, fields[f], before.get(f), ready)
		shown += 1
	if shown == 0:
		_all.add_child(look.paragraph(say("unit.nothing_yet"), 2, 14, look.SOFT))
	_all.add_child(look.gap(10))
	_all.add_child(look.heading(say("unit.used")))
	_users(id)


func _row(id: String, e: Dictionary, f: String, about: Dictionary, before: Variant, ready: Dictionary) -> void:
	var own: bool = e.has(f)
	var box := PanelContainer.new()
	var style: StyleBoxFlat = look.box(Color(look.ACCENT, 0.1) if own else Color(1, 1, 1, 0.025), 12, 5)
	style.set_corner_radius_all(4)
	box.add_theme_stylebox_override("panel", style)
	box.tooltip_text = str(about.get("says", ""))
	_all.add_child(box)
	var row: HBoxContainer = look.row(12)
	row.custom_minimum_size.y = 34
	box.add_child(row)
	var name: Label = look.label(str(about.get("menu", f)), 14, look.INK, 600 if own else 480)
	name.custom_minimum_size.x = WHAT
	row.add_child(name)
	var usual: Label = look.label(_text(f, before) if before != null else ("100 %" if about.type == "percent" else say("unit.as_usual")), 14, look.FAINT)
	usual.custom_minimum_size.x = USUAL
	usual.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(usual)
	for one in [name, usual]:
		one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var what := _control(id, e, f, about, before, ready)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	what.name = f
	row.add_child(what)
	var back: Button = parts.button("", mission.change.bind(id, {f: null}), "undo", say("unit.back"))
	back.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	back.disabled = not own
	back.modulate.a = 1.0 if own else 0.0
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(back)


func _control(id: String, e: Dictionary, f: String, about: Dictionary, before: Variant, ready: Dictionary) -> Control:
	var now: Variant = e.get(f, before)
	var put := func(value: Variant) -> void: mission.change(id, {f: value})
	match about.type:
		"percent":
			var made: HBoxContainer = look.row(10)
			var value: float = now if now is int or now is float else 100.0
			var slider: HSlider = sheet.window._details._slider(clampf(value, about.least, about.most), about.least, about.most, 5, func(to: float) -> void: put.call(int(to)))
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			made.add_child(slider)
			made.add_child(parts.number(value, about.least, about.most, 1, func(to: float) -> void: put.call(int(to))))
			made.add_child(_small("%"))
			made.add_child(_range(about))
			return made
		"number":
			var made: HBoxContainer = look.row(10)
			var field: LineEdit = parts.field(parts.number_text(now) if now is int or now is float else "", Callable(), "–", 6)
			field.size_flags_horizontal = Control.SIZE_FILL
			field.custom_minimum_size.x = 76
			field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var finish := func() -> void:
				var text := field.text.strip_edges()
				if text == str(field.get_meta("was")):
					return
				field.set_meta("was", text)
				put.call(clampi(int(text), int(about.least), int(about.most)) if text.is_valid_int() else null)
				# The same value again changes nothing, but the field may show something else.
				fill.call_deferred()
			field.text_submitted.connect(func(_t: String) -> void: field.release_focus())
			field.focus_exited.connect(finish)
			made.add_child(field)
			made.add_child(_range(about))
			return made
		"yes_no":
			return parts.choice([[false, say("no")], [true, say("yes")]], mission._yes(now), put, true)
		"roles":
			return _men(now if now is Array else [], put)
	var some := []
	match about.type:
		"skill":
			some = mission.options("skill").map(func(o: Array) -> Array: return [o[0], o[1]])
		"mark":
			some = mission.words.unit_types.get("marks", []).map(func(n: String) -> Array: return [n, _text(f, n)])
		"model":
			var all: Dictionary = mission.words.unit_types.get("models", {})
			some = all.keys().filter(func(n: String) -> bool: return all[n] == ready.get("unit")).map(func(n: String) -> Array: return [n, _text(f, n)])
	if now == null:
		some.push_front([null, say("unit.as_usual")])
	elif not some.any(func(o: Array) -> bool: return parts.same(o[0], now)):
		some.push_front([now, "?"])
	var pick: OptionButton = parts.chooser(some, now, put)
	pick.custom_minimum_size.x = 200
	return pick


func _small(text: String) -> Label:
	var made: Label = look.label(text, 13, look.FAINT)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


func _range(about: Dictionary) -> Label:
	var made := _small(say("unit.range", {"least": int(about.least), "most": int(about.most)}))
	made.custom_minimum_size.x = 76
	return made


## The men from the first to the last. The first one leads them.
func _men(men: Array, put: Callable) -> Control:
	var roles: Dictionary = mission.words.unit_types.get("roles", {})
	var all: Array = roles.keys().map(func(n: String) -> Array: return [n, str(roles[n].get("says", n)), ""])
	var made := HFlowContainer.new()
	made.add_theme_constant_override("h_separation", 5)
	made.add_theme_constant_override("v_separation", 5)
	for i in mini(men.size(), 24):
		var one: Button = parts.button(_text("men", [men[i]]), Callable())
		one.pressed.connect(func() -> void:
			sheet.window.blank.choose_from(one.get_global_rect(), all + [["", say("unit.take_man_out"), ""]], say("list.search"), func(to: String) -> void:
				var now := men.duplicate()
				if to == "":
					now.remove_at(i)
				else:
					now[i] = to
				put.call(now if not now.is_empty() else null)))
		made.add_child(one)
	var count := 0
	for role in men:
		count += int(roles[role].get("men", 1)) if role is String and roles.has(role) else 1
	var more: Button = parts.button(say("unit.add_man"), Callable(), "plus")
	more.disabled = count >= int(mission.words.get("limits", {}).get("men_in_type", 12))
	more.pressed.connect(func() -> void:
		sheet.window.blank.choose_from(more.get_global_rect(), all, say("list.search"), func(to: String) -> void: put.call(men + [to])))
	made.add_child(more)
	return made


## A value of a setting as people read it. It comes from a file, so it can be anything.
func _text(f: String, value: Variant) -> String:
	var about: Dictionary = _fields().get(f, {})
	if value is Array:
		var roles: Dictionary = mission.words.unit_types.get("roles", {})
		var many := {}
		for role in value.slice(0, 40):
			var name: String = str(roles[role].get("says", role)) if role is String and roles.has(role) else "?"
			many[name] = many.get(name, 0) + 1
		return ", ".join(many.keys().map(func(n: String) -> String: return n if many[n] == 1 else "%d × %s" % [many[n], n]))
	if value is bool:
		return say("yes") if value else say("no")
	if value is int or value is float:
		return parts.number_text(value) + (" %" if about.get("type") == "percent" else "")
	if f == "mark" and mission.words.get("units", {}).has(value):
		return mission.unit_name(value)
	return mission.shown(str(about.get("type", "")), value) if value is String else "?"


## Who is of this type: groups, people, and types made from it.
func _users(id: String) -> void:
	var made := HFlowContainer.new()
	made.add_theme_constant_override("h_separation", 6)
	made.add_theme_constant_override("v_separation", 6)
	var seen := {}
	for one in mission.used_by(id):
		if not seen.has(one.id) and mission.part_of(one.id) != "":
			seen[one.id] = true
			var user: String = one.id
			made.add_child(parts.button(mission.title(user), func() -> void: sheet.window.choose_thing.call_deferred(user)))
	if seen.is_empty():
		_all.add_child(look.paragraph(say("unit.unused"), 2, 14, look.SOFT))
	made.add_child(parts.button(say("unit.place"), func() -> void: sheet.desk.take_tool.call_deferred("groups", mission.name_of(id)), "plus"))
	_all.add_child(made)
