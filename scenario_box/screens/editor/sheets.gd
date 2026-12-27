extends Control
## The plain sheets of the mission: talks line by line, goals in the order the players see them, and switches and counters.

const HOW := ["radio", "near", "shout", "thought"]

var sheet: Control
var _scroll: ScrollContainer
var _all: VBoxContainer
var _shown := ""
var _after := []                   # the field to go on in after a new line: [talk, line]


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = sheet.look.column(6)
	_scroll = sheet.parts.scroll(sheet.parts.padded(_all, 26, 20, 26, 60))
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
	return say("hint." + sheet.desk.layer)


func key(_event: InputEventKey) -> bool:
	return false


func show_problems() -> void:
	# The check comes a moment after a change. What was mended meanwhile is no longer said.
	if _shown == sheet.desk.layer and _wrong_now() != _told:
		fill()


var _told := []

func _wrong_now() -> Array:
	var some: Array = sheet.mission.ids(sheet.desk.layer).slice(0, 100)
	return sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) in some).map(func(f: Dictionary) -> Array: return [f.id, f.text])


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func fill() -> void:
	if _shown == sheet.desk.layer:
		sheet.parts.fill_around(_all, _fill_now)
	else:
		_fill_now()


func _fill_now() -> void:
	var row: String = sheet.desk.layer
	var before := _scroll.scroll_vertical if _shown == row else 0
	_shown = row
	_told = _wrong_now()
	sheet.parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var some: Array = sheet.mission.ids(row)
	if some.is_empty():
		if row == "endings":
			_all.add_child(sheet.look.paragraph(say(row + ".none"), 5, 16, sheet.look.SOFT))
		else:
			_all.add_child(sheet.parts.nothing_yet(say(row + ".none"), [[say("new." + row), sheet.window.begin_entry.bind(row)]]))
	if row == "endings":
		_usual_endings()
	for id in some.slice(0, 100):
		match row:
			"talks": _talk(id)
			"goals": _goal(id)
			"posts": _simple(id, _holder_words(id), _post_words(id))
			"endings": _simple(id, sheet.mission.read(sheet.mission.entry(id).text) if sheet.mission.entry(id).get("text") is String else "", sheet.mission.readable(sheet.mission.about(id)) + ("" if sheet.mission.name_of(id) in ["won", "lost"] else ". " + _used_words(id)))
			"values": _simple(id, _value_words(id), _turned_and_asked(id))
	if some.size() > 100:
		_all.add_child(sheet.look.label(say("list.more", {"count": some.size() - 100}), 14, sheet.look.FAINT))
	_scroll.set_deferred("scroll_vertical", before)


# A goal with everything that hangs on it. One that opens after another stands further in, so the way through the mission
# can be read from top to bottom.
func _goal(id: String) -> void:
	var mission: RefCounted = sheet.mission
	var into: VBoxContainer = _all
	var deep := _depth(id)
	if deep > 0:
		var in_front := MarginContainer.new()
		in_front.add_theme_constant_override("margin_left", 28 * mini(deep, 6))
		_all.add_child(in_front)
		into = sheet.look.column(0)
		in_front.add_child(into)
	var what: String = sheet.tell.plain(sheet.tell.goal(mission.entry(id))) if str(mission.entry(id).get("do")) != "story" else say("goal.unless_failed" if sheet.mission._yes(mission.entry(id).get("unless_failed")) else "goal.story_decides")
	var all := _simple(id, what if what.to_lower() != mission.title(id).to_lower() else "", _goal_words(id), into)
	var seen := {}
	for one in mission.used_by(id):
		if mission.part_of(one.id) in ["events", "own_steps"] and not seen.has(one.id):
			seen[one.id] = one.spot
	for trigger in seen.keys().slice(0, 5):
		all.add_child(sheet.window._details.mission_details.trigger_row(trigger, seen[trigger]))
	if not id in sheet.desk.chosen:
		return
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	var quick: RefCounted = sheet.window.quick
	row.add_child(sheet.parts.button(say("goal.when_done"), func() -> void: quick.when_done(id, all.get_global_rect()), "plus"))
	row.add_child(sheet.parts.button(say("goal.next"), func() -> void: quick.ask_goal_after(id, all.get_global_rect()), "plus", "G"))
	var some: Array = mission.ids("goals")
	for way in [[-1, "up"], [1, "down"]]:
		var to: int = some.find(id) + way[0]
		var move: Button = sheet.parts.button("", func() -> void: mission.move_goal(id, way[0]), way[1], say("menu." + way[1]))
		move.disabled = to < 0 or to >= some.size()
		row.add_child(move)
	all.add_child(row)


# How many goals come before this one, each after the last.
func _depth(id: String) -> int:
	var seen := [id]
	while true:
		var before: Variant = sheet.mission.entry(seen[-1]).get("after")
		var next := "goals.%s" % before if before is String else ""
		if next == "" or next in seen or not sheet.mission.entry(next) is Dictionary:
			break
		seen.append(next)
	return seen.size() - 1


func _goal_words(id: String) -> String:
	var e: Dictionary = sheet.mission.entry(id)
	var out := []
	if e.get("after") is String:
		out.append(say("goal.after_what", {"what": sheet.mission.shown("goal", e.after)}))
	if str(e.get("do")) == "story" and e.get("place") is String:
		out.append(sheet.mission.shown("place", e.place))
	if e.get("side") is String:
		out.append(sheet.mission.title("sides." + e.side))
	if sheet.mission._yes(e.get("optional")):
		out.append(say("goal.optional"))
	if sheet.mission._yes(e.get("waits")):
		out.append(say("goal.by_trigger"))
	return " · ".join(out)


func _holder_words(id: String) -> String:
	var held: Variant = sheet.mission.entry(id).get("held_by")
	var names: Array = held.slice(0, 6).map(func(p: Variant) -> String: return sheet.mission.shown("person", p)) if held is Array else []
	return say("post.nobody") if names.is_empty() else (say("post.only", {"who": names[0]}) if names.size() == 1 else say("post.first", {"who": names[0], "then": ", ".join(names.slice(1))}))


func _post_words(id: String) -> String:
	var e: Dictionary = sheet.mission.entry(id)
	var out := []
	if e.get("side") is String:
		out.append(sheet.mission.title("sides." + e.side))
	if e.get("leads") is Array and not e.leads.is_empty():
		out.append(say("post.leads_words", {"what": sheet.tell.value_text("groups", e.leads)}))
	return ", ".join(out)


func _value_words(id: String) -> String:
	var e: Dictionary = sheet.mission.entry(id)
	return say("value.%s" % e.type) + ", " + say("value.starts", {"what": sheet.tell.value_text("anything", e.get("start"))}) if e.get("type") in ["switch", "number", "word"] else ""


func _used_words(id: String) -> String:
	return _by("value.used", sheet.mission.used_by(id)) if not sheet.mission.used_by(id).is_empty() else say("value.unused")


func _by(key: String, uses: Array) -> String:
	var users := {}
	for one in uses:
		users[sheet.mission.title(one.id)] = true
	return say(key, {"by": ", ".join(users.keys().slice(0, 4)) + (" …" if users.size() > 4 else "")})


# For a switch it matters who turns it and who waits for it: one that has only the first or only the second does nothing.
func _turned_and_asked(id: String) -> String:
	var turned := []
	var asked := []
	for one in sheet.mission.used_by(id):
		var spot := str(one.spot).split(".")
		(turned if spot[-1] in ["set", "add", "countdown"] or one.get("key") == true and "set" in spot else asked).append(one)
	var out := []
	if not turned.is_empty():
		out.append(_by("value.turned", turned))
	if not asked.is_empty():
		out.append(_by("value.asked", asked))
	return " · ".join(out) if not out.is_empty() else say("value.unused")


# Who uses it, as a way to the first of them.
func _users(id: String) -> Control:
	var first: Array = sheet.mission.used_by(id)
	if first.is_empty():
		return sheet.look.label(_used_words(id), 13, sheet.look.FAINT)
	var made: Button = sheet.parts.button(_used_words(id), func() -> void: sheet.window.choose_thing(first[0].id, sheet.window._step_of(str(first[0].spot))), "right", say("leads.open"))
	made.add_theme_font_size_override("font_size", sheet.look.px(13))
	made.add_theme_stylebox_override("normal", sheet.look.box(Color.TRANSPARENT, 28, 3))
	return made


func _panel(id: String, into: VBoxContainer = _all) -> VBoxContainer:
	var on: bool = id in sheet.desk.chosen
	var box := PanelContainer.new()
	var style: StyleBoxFlat = sheet.look.box(Color(1, 1, 1, 0.035 if not on else 0.06), 14, 10)
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = sheet.look.ACCENT if on else Color(1, 1, 1, 0.1)
	box.add_theme_stylebox_override("panel", style)
	box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			sheet.window._let_go()
			sheet.desk.choose.call_deferred([id])
			if event.button_index == MOUSE_BUTTON_RIGHT:
				sheet.window.open_entry_menu.call_deferred(box.get_global_transform() * event.position))
	into.add_child(box)
	var all: VBoxContainer = sheet.look.column(5)
	box.add_child(all)
	return all


func _problems(id: String, into: VBoxContainer) -> void:
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id).slice(0, 3):
		into.add_child(sheet.look.paragraph(f.text, 3, 13, sheet.look.THEIRS if f.level == "error" else sheet.look.WARN))
		var ways: Control = sheet.window.mend.buttons(f)
		if ways != null:
			into.add_child(ways)


func _simple(id: String, text: String, small: String, into: VBoxContainer = _all) -> VBoxContainer:
	var all := _panel(id, into)
	all.add_child(sheet.look.paragraph(sheet.mission.title(id), 1, 16, sheet.look.INK, 600))
	if text != "":
		all.add_child(sheet.look.paragraph(text.left(1).to_upper() + text.substr(1), 2, 14, sheet.look.SOFT))
	if small != "":
		all.add_child(sheet.look.paragraph(small, 2, 13, sheet.look.FAINT))
	_problems(id, all)
	return all


# --- Talks ---------------------------------------------------------------------------------------

func _talk(id: String) -> void:
	var mission: RefCounted = sheet.mission
	var e: Dictionary = mission.entry(id)
	var all := _panel(id)
	var head: HBoxContainer = sheet.look.row(8)
	var name: Label = sheet.look.paragraph(mission.title(id), 1, 16, sheet.look.INK, 600)
	head.add_child(name)
	var lines: Array = e.lines if e.get("lines") is Array else []
	if not lines.is_empty():
		head.add_child(sheet.look.label(say("talk.long", {"time": sheet.look.clock(sheet.window.leads.talk_seconds(e))}), 13, sheet.look.FAINT))
	head.add_child(_users(id))
	all.add_child(head)
	var people: Array = mission.options("person").map(func(o: Array) -> Array: return [o[0], o[1]])
	var any_look: bool = lines.any(func(line: Variant) -> bool: return line is Dictionary and line.has("look"))
	for i in mini(lines.size(), 60):
		var line: Dictionary = lines[i] if lines[i] is Dictionary else {}
		var row: HBoxContainer = sheet.look.row(6)
		var who: OptionButton = sheet.parts.chooser(people, line.get("who"), func(now: String) -> void: mission.put_in(id, "lines.%d.who" % i, now))
		who.custom_minimum_size.x = 170
		row.add_child(who)
		var how: OptionButton = sheet.parts.chooser(HOW.map(func(h: String) -> Array: return [h, say("talk." + h)]), line.get("by", "radio"), func(now: String) -> void: mission.put_in(id, "lines.%d.by" % i, now if now != "radio" else null))
		how.custom_minimum_size.x = 104
		row.add_child(how)
		var raw: String = str(line.get("say", ""))
		var text: TextEdit = sheet.parts.speech(mission.read(raw), func(now: String) -> void: mission.put_in(id, "lines.%d.say" % i, now), _next_line.bind(id, i), say("talk.says"), 400, sheet.window.quick.no_line.bind(id, i))
		row.add_child(text)
		if line.has("look") or not sheet.mission.ids("areas").is_empty():
			var looks := func(now: Variant) -> void:
				if now == null:
					mission.take_out(id, ["lines.%d.look" % i])
				else:
					mission.put_in(id, "lines.%d.look" % i, now)
			# Most lines look nowhere. A small eye says so more quietly than "no place" in every row.
			if any_look:
				row.add_child(sheet.window.scripts.briefing_sheet.place_chip(sheet, line.get("look"), say("talk.look"), looks))
			else:
				var eye: Button = sheet.parts.button("", Callable(), "eye", say("talk.look"))
				eye.get_meta("sign").colour = sheet.look.FAINT
				eye.pressed.connect(func() -> void: sheet.window.blank.ask(eye.get_global_rect(), "place", null, looks, true))
				row.add_child(eye)
		row.add_child(sheet.media.voice_button(line.get("voice"), func(now: Variant) -> void: mission.put_in(id, "lines.%d.voice" % i, now)))
		row.add_child(sheet.parts.button("", func() -> void: mission.take_out(id, ["lines.%d" % i]), "cross", say("menu.remove")))
		all.add_child(sheet.parts.beside_speech(row, _all.custom_minimum_size.x))
		if _after == [id, i]:
			_after = []
			text.grab_focus.call_deferred()
	var add: Button = sheet.parts.button(say("talk.add_line"), func() -> void: _next_line(id, lines.size() - 1), "plus")
	var ways: HFlowContainer = HFlowContainer.new()
	ways.add_theme_constant_override("h_separation", 6)
	ways.add_theme_constant_override("v_separation", 6)
	ways.add_child(add)
	all.add_child(ways)
	if people.is_empty():
		all.add_child(sheet.look.paragraph(say("talk.no_people"), 2, 13, sheet.look.WARN))
		var first: Button = sheet.parts.button(say("new.people"), _first_speaker.bind(id), "plus")
		first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		all.add_child(first)
	if e.has("then_ask"):
		_question(id, e.then_ask if e.then_ask is Dictionary else {}, all)
	else:
		var asks: Button = sheet.parts.button(say("ask.add"), func() -> void:
			_after = [id, "question"]
			sheet.window.quick.ask_players(id), "plus")
		asks.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		ways.add_child(asks)
	_problems(id, all)


# --- A question to the players -------------------------------------------------------------------

func _question(id: String, ask: Dictionary, all: VBoxContainer) -> void:
	var mission: RefCounted = sheet.mission
	var most: Dictionary = mission.words.get("limits", {})
	all.add_child(sheet.look.gap(2))
	var head: HBoxContainer = sheet.look.row(6)
	head.add_child(_word(say("ask.title")))
	var question: LineEdit = sheet.parts.field(mission.read(ask.get("text", "")), func(now: String) -> void: mission.put_in(id, "then_ask.text", now), say("ask.hint"), 300)
	head.add_child(question)
	if _after == [id, "question"]:
		_after = []
		question.grab_focus.call_deferred()
	head.add_child(sheet.parts.button("", func() -> void: mission.change(id, {"then_ask": null}), "trash", say("ask.remove")))
	all.add_child(head)
	var under: HFlowContainer = sheet.look.flow(6)
	under.add_child(_word(say("ask.asked")))
	under.add_child(_chip("hearer", ask.get("asked"), say("ask.players"), func(chip: Button) -> void:
		var some: Array = mission.led_by_players().map(func(n: String) -> Array: return [n, mission.title("sides." + n), say("ask.votes")]) + mission.options("seat").map(func(o: Array) -> Array: return [o[0], o[1], ""])
		if mission.led_by_players().size() < 2:
			some.push_front([null, say("ask.players"), ""])
		sheet.window.blank.choose_from(chip.get_global_rect(), some, say("list.search"), func(now: Variant) -> void:
			if now == null:
				mission.take_out(id, ["then_ask.asked"])
			else:
				mission.put_in(id, "then_ask.asked", now))))
	under.add_child(_word(say("ask.within")))
	under.add_child(_chip("time", ask.get("within"), "", func(chip: Button) -> void:
		sheet.window.blank.ask(chip.get_global_rect(), "time", ask.get("within"), func(now: Variant) -> void: mission.put_in(id, "then_ask.within", now))))
	all.add_child(under)
	var choices: Array = ask.choices if ask.get("choices") is Array else []
	for i in mini(choices.size(), 12):
		_answer(id, choices, i, all)
	var more: Button = sheet.parts.button(say("seat.add_answer"), func() -> void: mission.insert(id, "then_ask.choices", choices.size(), [{"say": ""}]), "plus")
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.disabled = choices.size() >= int(most.get("choices", 4))
	all.add_child(more)
	all.add_child(sheet.look.paragraph(say("ask.about"), 4, 13, sheet.look.FAINT))


func _answer(id: String, choices: Array, i: int, all: VBoxContainer) -> void:
	var mission: RefCounted = sheet.mission
	var c: Dictionary = choices[i] if choices[i] is Dictionary else {}
	var spot := "then_ask.choices.%d" % i
	# Where there is little room, what an answer does goes below it.
	var is_tight: bool = _all.custom_minimum_size.x < sheet.parts.SPEECH_BELOW
	var row: Container = sheet.look.flow(6) if is_tight else sheet.look.row(6)
	var usual: bool = mission._yes(c.get("otherwise"))
	# One of them counts when nobody answers, and only one.
	var first: Button = sheet.parts.button("", func() -> void:
		var now := choices.duplicate(true)
		for k in now.size():
			if now[k] is Dictionary:
				now[k].erase("otherwise")
				if k == i:
					now[k]["otherwise"] = true
		mission.put_in(id, "then_ask.choices", now), "good" if usual else "open", say("ask.otherwise"))
	first.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	first.get_meta("sign").colour = sheet.look.GOOD if usual else sheet.look.FAINT
	row.add_child(first)
	var answer: LineEdit = sheet.parts.field(mission.read(c.get("say", "")), func(now: String) -> void: mission.put_in(id, spot + ".say", now), say("ask.answer"), 200)
	if is_tight:
		answer.custom_minimum_size.x = _all.custom_minimum_size.x - 90.0
	row.add_child(answer)
	var sets: Dictionary = c.set if c.get("set") is Dictionary else {}
	for v in sets.keys().slice(0, 4):
		var chip := _chip("anything", null, "%s: %s" % [mission.title("values." + str(v)), sheet.tell.value_text("anything", sets[v])], func(chip: Button) -> void: _what_to_set(chip, id, spot, sets, str(v)))
		row.add_child(chip)
	var remember: Button = sheet.parts.button("" if not sets.is_empty() else say("ask.remember"), Callable(), "plus" if not sets.is_empty() else "", say("ask.remember_tip"))
	remember.pressed.connect(func() -> void: sheet.window.blank.ask(remember.get_global_rect(), "value", null, func(v: Variant) -> void:
		if v is String:
			mission.put_in(id, spot + ".set", mission_with(sets, v, _first_of(v)))))
	# What follows is written in triggers. Here is the way to them, and to a first one.
	var after: Array = sheet.window.quick.after_answer(id, i)
	var then: Button = sheet.parts.button(say("ask.then") if after.is_empty() else "→ " + mission.title(after[0]) + ("" if after.size() == 1 else " +%d" % (after.size() - 1)), Callable(), "plus" if after.is_empty() else "", say("ask.then_tip"))
	then.clip_text = not after.is_empty()
	if not after.is_empty():
		then.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		then.custom_minimum_size.x = sheet.look.px(150)
	then.pressed.connect(func() -> void:
		sheet.window._let_go()
		if after.is_empty():
			sheet.window.quick.when_answered(id, i, then.get_global_rect())
		else:
			sheet.window.choose_thing(after[0]))
	row.add_child(then)
	# What most makers want stands first. This one is for those who count answers together.
	if sets.is_empty():
		remember.add_theme_color_override("font_color", sheet.look.SOFT)
		remember.add_theme_stylebox_override("normal", sheet.look.box(Color.TRANSPARENT, 8, 6))
	row.add_child(remember)
	var gone: Button = sheet.parts.button("", func() -> void: mission.take_out(id, [spot]), "cross", say("menu.remove"))
	gone.disabled = choices.size() <= 2
	row.add_child(gone)
	all.add_child(row)


static func mission_with(what: Dictionary, key: String, value: Variant) -> Dictionary:
	var made := what.duplicate(true)
	made[key] = value
	return made


# What an answer sets a switch, counter or word to, before the maker says more.
func _first_of(v: String) -> Variant:
	var e: Variant = sheet.mission.value_of(v)
	var type: Variant = e.get("type") if e != null else "switch"
	return true if sheet.parts.same(type, "switch") else e.get("start", 0)


func _what_to_set(chip: Button, id: String, spot: String, sets: Dictionary, v: String) -> void:
	var mission: RefCounted = sheet.mission
	var e: Variant = mission.value_of(v)
	var put := func(now: Variant) -> void:
		if now == null:
			mission.take_out(id, ["%s.set.%s" % [spot, v]] if sets.size() > 1 else [spot + ".set"])
		else:
			mission.put_in(id, spot + ".set", mission_with(sets, v, now))
	if e != null and sheet.parts.same(e.get("type"), "number"):
		sheet.window.blank.ask(chip.get_global_rect(), "number", sets[v], put, true)
		return
	var some := [[true, mission.shown("yes_no", "on"), ""], [false, mission.shown("yes_no", "off"), ""]]
	if e != null and sheet.parts.same(e.get("type"), "word"):
		some = e.of.filter(func(w: Variant) -> bool: return w is String).map(func(w: String) -> Array: return [w, w, ""]) if e.get("of") is Array else []
	sheet.window.blank.choose_from(chip.get_global_rect(), some + [[null, say("blank.leave_out"), ""]], say("list.search"), put)


func _word(text: String) -> Label:
	var made: Label = sheet.look.label(text, 13, sheet.look.SOFT)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


# With `usual`, that is what it says while it is empty.
func _chip(kind: String, value: Variant, usual: String, press: Callable) -> Button:
	var made: Button = sheet.window.blank.chip({"spot": "", "field": "", "kind": kind, "value": value, "usual": usual} if usual != "" else {"spot": "", "field": "", "kind": kind, "value": value}, press, 14)
	return made


# --- Endings -------------------------------------------------------------------------------------

## "Won" and "Lost" are always there. The maker can give them words of their own.
func _usual_endings() -> void:
	for n in ["won", "lost"]:
		if sheet.mission.all_of("endings").has(n):
			continue
		var row: HBoxContainer = sheet.look.row(10)
		var name: Label = sheet.look.label(sheet.mission.readable(sheet.mission.shown("ending", n)), 16, sheet.look.INK, 600)
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name)
		row.add_child(_word(say("ending.usual_words")))
		row.add_child(sheet.parts.button(say("ending.own_words"), func() -> void:
			sheet.mission.add_ending(n, {"title": sheet.mission.readable(sheet.mission.shown("ending", n))})
			sheet.desk.choose.call_deferred(["endings." + n]), "edit"))
		_all.add_child(row)


## Somebody who speaks, without leaving the talk: it goes on with their first line.
func _first_speaker(id: String) -> void:
	sheet.window.ask_for_text(say("talk.who_speaks"), "", say("ok"), func(text: String) -> void:
		var mission: RefCounted = sheet.mission
		mission._as_one(say("do.add", {"what": say("one.person")}), func() -> void:
			if mission.add("people", {"name": text, "side": sheet.desk.side}, text) == "":
				sheet.desk.tell(sheet.desk.edits.why)
			elif mission.entry(id) != null and not mission.entry(id).get("lines"):
				_next_line(id, -1)))


## A new line after this one. The last two speakers take turns.
func _next_line(id: String, i: int) -> void:
	if sheet.window.quick.next_line(id, i):
		_after = [id, i + 1]
