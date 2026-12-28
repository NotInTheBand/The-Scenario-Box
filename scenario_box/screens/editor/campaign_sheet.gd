extends Control
## The sheet for the campaign: its missions one below the other, where each ending leads, what is remembered from one to the next, and
## who stays dead. `missions.gd` knows and changes all of it, and this only shows it.

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look
var missions: RefCounted:
	get: return sheet.window.missions

var _scroll: ScrollContainer
var _all: VBoxContainer


func say(key: String, values := {}) -> String:
	return sheet.say("campaign." + key, values)


func _ready() -> void:
	_all = look.column(8)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	resized.connect(func() -> void:
		if visible:
			fill.call_deferred())


func tools() -> Array:
	if not missions.is_there():
		return []
	var back: Button = parts.button(say("undo"), missions.undo, "", say("undo_tip"))
	back.disabled = not missions.can_undo()
	return [back, parts.button(say("add"), ask_new, "plus")]


func left() -> void:
	pass


func hint() -> String:
	return sheet.say("hint.campaign")


func key(_event: InputEventKey) -> bool:
	return false


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func show_problems() -> void:
	pass


func fill() -> void:
	var before := _scroll.scroll_vertical
	parts.fill_around(_all, _fill)
	_scroll.set_deferred("scroll_vertical", before)


func _fill() -> void:
	parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if not missions.is_there():
		_all.add_child(parts.nothing_yet(say("about"), [[say("begin"), ask_new]]))
		_add_left_over()
		return
	_all.add_child(parts.field(sheet.window.files.words(missions.data.get("title", "")), missions.set_title, say("title")))
	_all.add_child(parts.area(sheet.window.files.words(missions.data.get("about", "")), missions.set_about, say("what_for"), 300, 2))
	_all.add_child(look.paragraph(say("at_once"), 3, 13, look.FAINT))
	for text in missions.mistakes().get("campaigns/%s.json" % missions.called, []).slice(0, 4):
		_all.add_child(look.paragraph(text, 3, 13, look.WARN))
	var number := 1
	for m in missions.in_order():
		_mission(m, number)
		number += 1
	_add_left_over()
	_remembered()
	_carried()
	parts.keep_width(_all, _all.custom_minimum_size.x - 30.0)


# --- The missions --------------------------------------------------------------------------------

func _mission(m: String, number: int) -> void:
	var is_open: bool = m == missions.open_one()
	var card := PanelContainer.new()
	var back: StyleBoxFlat = look.box(Color(1, 1, 1, 0.045), 14, 10)
	back.set_border_width_all(1)
	back.border_color = look.ACCENT if is_open else Color(1, 1, 1, 0.09)
	card.add_theme_stylebox_override("panel", back)
	card.set_meta("mission", m)
	_all.add_child(card)
	var all: VBoxContainer = look.column(6)
	card.add_child(all)
	# With large text the name has a line of its own, and so has each way out.
	var head: Container = look.flow(8) if _is_small() else look.row(8)
	all.add_child(head)
	var title: Label = look.label("%d. %s" % [number, missions.title_of(m)], 16, look.INK, 620)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _is_small():
		all.add_child(title)
		all.move_child(title, 0)
	else:
		head.add_child(title)
	if m == str(missions.data.get("start", "")):
		_tag(head, say("first"), look.SOFT)
	elif not missions.is_reached(m):
		_tag(head, say("not_reached"), look.WARN)
		head.add_child(parts.button(say("make_first"), missions.set_start.bind(m)))
	var wrong: Array = missions.mistakes().get("scenarios/%s.json" % missions.scenario_of(m), [])
	# What the open one still needs stands at the top right all the time, and there it's never older than the last change.
	if not wrong.is_empty() and not is_open:
		_tag(head, say("not_ready"), look.WARN)
		head.get_child(-1).tooltip_text = sheet.window._in_our_words(str(wrong[0]))
		head.get_child(-1).mouse_filter = Control.MOUSE_FILTER_PASS
	if is_open:
		_tag(head, say("is_open"), look.ACCENT)
	else:
		head.add_child(parts.button(say("open"), sheet.window.open_other.bind(missions.scenario_of(m))))
	var gone: Button = parts.button("", missions.take_out.bind(m), "cross", say("take_out"))
	gone.disabled = missions.missions().size() < 2
	head.add_child(gone)
	if is_open:
		_begins(all)
	var ways: Array = missions.ways(m)
	for i in ways.size():
		_way(all, m, i, ways[i])
	var more: Button = parts.button(say("another_way"), Callable(), "plus", say("another_way_tip"))
	more.pressed.connect(func() -> void: _ask_way(m, more.get_global_rect()))
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	all.add_child(more)


# What the open mission begins with when it is tried, as if the ones before had been played.
func _begins(into: Control) -> void:
	var known: Dictionary = missions.remembered()
	var with: Dictionary = missions.begins_with()
	if known.is_empty() and missions.carried().is_empty() or missions.open_one() == str(missions.data.get("start", "")):
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 5)
	flow.tooltip_text = say("begins_tip")
	_tag(flow, say("begins"), look.FAINT)
	for v in known:
		var about: Dictionary = known[v] if known[v] is Dictionary else {}
		var now: Variant = with.remember.get(v, about.get("start"))
		var name: String = mission.title("values." + v)
		match str(about.get("type", "")):
			"switch": flow.add_child(parts.check(name, now is bool and now, func(on: bool) -> void: missions.set_begins(v, on)))
			"number", "word":
				var pair: HBoxContainer = look.row(6)
				_tag(pair, name, look.INK)
				if about.type == "word":
					pair.add_child(parts.chooser((about.of if about.get("of") is Array else []).map(func(word: Variant) -> Array: return [str(word), str(word)]), now, func(to: String) -> void: missions.set_begins(v, to)))
				else:
					pair.add_child(parts.number(now if now is int or now is float else 0, -9999, 9999, 1, func(to: float) -> void: missions.set_begins(v, to)))
				flow.add_child(pair)
	for p in missions.carried():
		flow.add_child(parts.check(say("is_dead", {"who": mission.title("people." + p)}), p in with.gone, func(on: bool) -> void: missions.set_gone(p, on)))
	into.add_child(flow)


func _is_small() -> bool:
	return _all.custom_minimum_size.x < 520.0


func _tag(into: Control, text: String, colour: Color) -> void:
	var made: Label = look.label(text, 13, colour, 560)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	into.add_child(made)


# "When it is won and the bridge stands: [The Mill]"
func _way(into: Control, m: String, i: int, way: Dictionary) -> void:
	var row: HBoxContainer = look.row(8)
	into.add_child(row)
	var ended := str(way.get("ended", ""))
	var words := _ending(m, ended)
	var asked: Variant = way.get("if")
	if asked is Dictionary:
		words = say("way_if", {"ending": words, "what": _condition(asked)})
	var text: Label = look.label(words, 14, look.SOFT)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.tooltip_text = words
	if _is_small():
		into.add_child(text)
		into.move_child(text, row.get_index())
	else:
		row.add_child(text)
	if asked is Dictionary and (asked.get("at_least") is int or asked.get("at_least") is float):
		row.add_child(parts.number(asked.at_least, -9999, 9999, 1, func(to: float) -> void: missions.set_way(m, i, way.merged({"if": asked.merged({"at_least": to}, true)}, true))))
	var to: OptionButton = parts.chooser(_targets(m), str(way.get("to", "")), func(now: String) -> void: missions.set_way(m, i, way.merged({"to": now}, true)))
	to.fit_to_longest_item = false
	to.custom_minimum_size.x = 250
	row.add_child(to)
	var usual: bool = ended in ["won", "lost"] and not asked is Dictionary
	var gone: Button = parts.button("", missions.set_way.bind(m, i, null), "cross", sheet.say("menu.remove"))
	gone.disabled = usual
	gone.modulate.a = 0.0 if usual else 1.0
	row.add_child(gone)


func _ending(m: String, ended: String) -> String:
	if ended in ["won", "lost"]:
		return say("when_" + ended)
	for one in missions.endings_of(m):
		if one[0] == ended:
			return say("when_ending", {"ending": one[1]})
	return say("when_ending", {"ending": mission.readable(ended)})


func _condition(asked: Dictionary) -> String:
	var value := str(asked.get("value", ""))
	var name: String = mission.title("values." + value)
	if asked.has("at_least"):
		return say("if_at_least", {"value": name, "number": parts.number_text(asked.at_least) if asked.at_least is int or asked.at_least is float else "?"})
	var equals: Variant = asked.get("equals", true)
	return say("if_is", {"value": name, "is": sheet.say("on" if equals else "off").to_lower() if equals is bool else str(equals)})


# Every mission, the end, and once more.
func _targets(m: String) -> Array:
	var out: Array = missions.in_order().filter(func(other: String) -> bool: return other != m).map(func(other: String) -> Array: return [other, missions.title_of(other)])
	return out + [["retry", say("to_retry")], ["end", say("to_end")]]


## Another way out of a mission: by an ending of its own, or when something that is remembered is so.
func _ask_way(m: String, near: Rect2) -> void:
	var all := []
	var has: Array = missions.ways(m).map(func(way: Dictionary) -> String: return str(way.get("ended", "")) if not way.has("if") else "")
	for one in missions.endings_of(m):
		if not one[0] in has:
			all.append([{"ended": one[0]}, say("when_ending", {"ending": one[1]}), "", say("by_ending")])
	var known: Dictionary = missions.remembered()
	for v in known:
		var about: Dictionary = known[v] if known[v] is Dictionary else {}
		var some := []
		match str(about.get("type", "")):
			"switch": some = [{"equals": true}, {"equals": false}]
			"number": some = [{"at_least": 1}]
			"word": some = (about.of if about.get("of") is Array else []).map(func(word: Variant) -> Dictionary: return {"equals": word})
		for ended in ["won", "lost"]:
			for asked in some:
				var full: Dictionary = {"value": v}.merged(asked)
				all.append([{"ended": ended, "if": full}, say("way_if", {"ending": say("when_" + ended), "what": _condition(full)}), "", say("by_value")])
	if all.is_empty():
		sheet.window.toast(say("no_way"), 7.0)
		return
	sheet.window.blank.choose_from(near, all, sheet.say("list.search"), func(what: Dictionary) -> void:
		var first: Array = _targets(m)
		missions.add_way(m, what.merged({"to": first[0][0]})))


func _add_left_over() -> void:
	for n in missions.left_over():
		if n == sheet.window.files.name and not missions.is_there():
			continue
		var row: HBoxContainer = look.row(8)
		var from: Dictionary = sheet.window.files.pack_reader().scenarios[n]
		_tag(row, say("left_over", {"what": look.plain(sheet.window.files.words(from.get("title", n)), 50)}), look.SOFT)
		row.add_child(parts.button(say("put_in"), func() -> void:
			if missions.begin():
				missions.put_in(n)))
		_all.add_child(row)


## Names the next mission and says whether it is on the same land. The open one is saved first, because its file belongs to it.
func ask_new() -> void:
	var window: CanvasLayer = sheet.window
	window._let_go()
	window._drop_sheet()
	window._sheet = window._over()
	var all: VBoxContainer = window._sheet_inside(say("new_title"), say("new_text"))
	var name: LineEdit = parts.field("", Callable(), say("new_name"), 60)
	name.custom_minimum_size.y = 38
	all.add_child(name)
	var land := [true]
	all.add_child(parts.choice([[true, say("same_land")], [false, say("other_land")]], true, func(same: bool) -> void: land[0] = same, true))
	# Whom the player leads comes along by itself. The others are ticked by whoever wants them again.
	var known: Dictionary = missions.everybody()
	var here: Array = known.keys().filter(func(p: Variant) -> bool: return mission.all_of("people").has(p) or mission.group_with(str(p)) != "").slice(0, 12)
	var along: Array = here.filter(func(p: Variant) -> bool: return known[p].get("side") in mission.led_by_players())
	var stay := [false]
	var squads := [true]
	if not here.is_empty():
		all.add_child(look.gap(2))
		all.add_child(look.label(say("along"), 14))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 14)
		for p in here:
			flow.add_child(parts.check(missions.name_of_person(str(p)), p in along, func(on: bool) -> void:
				along.erase(p)
				if on:
					along.append(p)))
		all.add_child(flow)
		all.add_child(parts.check(say("along_dead"), false, func(on: bool) -> void: stay[0] = on))
	# On other land nobody knows where they would stand.
	var again: Button = parts.check(say("along_squads"), true, func(on: bool) -> void: squads[0] = on)
	again.tooltip_text = say("along_squads_tip")
	all.add_child(again)
	all.add_child(look.gap(4))
	var go := func() -> void:
		var text: String = look.plain(name.text, 60)
		if text == "":
			name.grab_focus()
			return
		window._drop_sheet()
		window.save(func() -> void:
			var made: String = missions.add(text, land[0], along, squads[0])
			if made != "":
				if stay[0]:
					for p in along:
						# A voice on the radio can't fall.
						if mission._yes(missions.everybody().get(p, {}).get("soldier")):
							missions.carry(str(p), true)
				window.open_other(made)
				window.toast(say("made", {"what": text}), 7.0))
	name.text_submitted.connect(func(_t: String) -> void: go.call())
	var row: HBoxContainer = look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(parts.button(sheet.say("pick.cancel"), window._drop_sheet))
	row.add_child(parts.main_button(say("make"), go))
	all.add_child(row)
	name.grab_focus()


# --- What goes along -----------------------------------------------------------------------------

func _remembered() -> void:
	_all.add_child(look.gap(6))
	_all.add_child(look.heading(say("remembers")))
	_all.add_child(look.paragraph(say("remembers_about"), 5, 13, look.FAINT))
	var known: Dictionary = missions.remembered()
	for v in known:
		var about: Dictionary = known[v] if known[v] is Dictionary else {}
		var row: Container = look.flow(8) if _is_small() else look.row(8)
		var name: Label = look.label(mission.title("values." + v), 14)
		name.custom_minimum_size.x = 220
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.tooltip_text = name.text
		name.mouse_filter = Control.MOUSE_FILTER_PASS
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		(_all if _is_small() else row).add_child(name)
		_tag(row, sheet.say("value.start"), look.FAINT)
		match str(about.get("type", "")):
			"switch": row.add_child(parts.choice([[true, sheet.say("on")], [false, sheet.say("off")]], about.get("start", false), func(on: bool) -> void: missions.set_value(v, about.merged({"start": on}, true)), true))
			"number":
				if about.get("start", 0) is int or about.get("start", 0) is float:
					row.add_child(parts.number(about.get("start", 0), -9999, 9999, 1, func(to: float) -> void: missions.set_value(v, about.merged({"start": to}, true))))
			"word": row.add_child(parts.chooser((about.of if about.get("of") is Array else []).map(func(word: Variant) -> Array: return [str(word), str(word)]), about.get("start"), func(to: String) -> void: missions.set_value(v, about.merged({"start": to}, true))))
		var use: Button = parts.button(say("use_here"), Callable(), "", say("use_here_tip"))
		use.pressed.connect(func() -> void: sheet.window.quick.when_value(v, use.get_global_rect()))
		row.add_child(use)
		row.add_child(parts.button("", missions.forget.bind(v), "cross", say("forget")))
		_all.add_child(row)
	var add: HFlowContainer = HFlowContainer.new()
	add.add_theme_constant_override("h_separation", 6)
	add.add_theme_constant_override("v_separation", 6)
	for kind in [["add_switch", {"type": "switch", "start": false}], ["add_number", {"type": "number", "start": 0}]]:
		add.add_child(parts.button(say(kind[0]), func() -> void:
			sheet.window.ask_for_text(say("ask_value"), "", sheet.say("ok"), func(text: String) -> void: missions.add_value(text, kind[1])), "plus"))
	for id in mission.ids("goals").filter(func(g: String) -> bool: return mission._yes(mission.entry(g).get("optional")) and missions.kept_by(g) == "").slice(0, 6):
		add.add_child(parts.button(say("remember_goal", {"goal": mission.title(id)}), missions.remember_goal.bind(id), "plus"))
	for one in missions.goals_elsewhere().slice(0, 6):
		add.add_child(parts.button(say("remember_goal", {"goal": one[2]}), missions.remember_there.bind(one[0], one[1]), "plus"))
	for id in mission.ids("values").slice(0, 8):
		add.add_child(parts.button(say("remember_this", {"what": mission.title(id)}), missions.remember.bind(mission.name_of(id)), "plus"))
	_all.add_child(add)


func _carried() -> void:
	_all.add_child(look.gap(6))
	_all.add_child(look.heading(say("carries")))
	var known: Dictionary = missions.everybody()
	# A voice on the radio can't fall.
	for p in known.keys():
		if not mission._yes(known[p].get("soldier")) and not p in missions.carried():
			known.erase(p)
	if known.is_empty():
		_all.add_child(look.paragraph(say("nobody"), 4, 13, look.FAINT))
		return
	_all.add_child(look.paragraph(say("carries_about"), 4, 13, look.FAINT))
	var some: Array = missions.carried()
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	for p in known.keys().slice(0, 40):
		flow.add_child(parts.check(missions.name_of_person(str(p)), p in some, func(on: bool) -> void: missions.carry(str(p), on)))
	_all.add_child(flow)
	if not some.is_empty():
		_all.add_child(parts.choice([["gone", say("if_gone")], ["replaced", say("if_replaced")]], missions.data.carry.get("if_dead", "gone"), missions.set_if_dead, not _is_small()))
