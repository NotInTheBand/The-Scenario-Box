extends Control
## The plain sheets of the mission: talks line by line, goals in the order the players see them, and switches and counters.

const HOW := ["radio", "near", "shout", "thought"]

var sheet: Control
var _scroll: ScrollContainer
var _all: VBoxContainer
var _shown := ""
var _after := []                   # the field to go on in after a new line: [talk, line], and [talk, "question"] or [talk, "answer 0"]
var _writes_in := []               # the line that had the keys last: [talk, line]
var _now_called := {}              # talks that got their name from their first line while something still knew them by the old one
var _kept := {}                    # talk -> [what its panel was made from, the panel]


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	set_process(false)
	_all = sheet.look.column(6)
	_scroll = sheet.parts.scroll(sheet.parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	resized.connect(func() -> void:
		if visible:
			(func() -> void:
				if _all.custom_minimum_size.x != _wide():         # nothing else in here depends on the size
					fill()).call_deferred())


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


func _wide() -> float:
	return clampf(size.x - 60.0, 300.0, 900.0)


## Another mission is about to be opened.
func forget() -> void:
	_shown = ""
	_rest = []
	set_process(false)


func fill() -> void:
	if _shown == sheet.desk.layer:
		sheet.parts.fill_around(_all, _fill_now)
	else:
		_fill_now()


func _fill_now() -> void:
	var now: String = sheet.desk.chosen[0] if sheet.desk.chosen.size() == 1 else ""
	if now != _brought:
		_bring.call_deferred(now)
	var row: String = sheet.desk.layer
	var before := _scroll.scroll_vertical if _shown == row else 0
	# Whoever comes from somewhere else sees the top first. For somebody who was here already, everything stays in its place.
	var opens: bool = (_shown != row or is_filling()) and sheet.desk.chosen.is_empty() and _after.is_empty()
	_shown = row
	_rest = []
	_told = _wrong_now()
	_all.custom_minimum_size.x = _wide()
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if row in ["talks", "goals"] and not sheet.mission.ids(row).is_empty():
		_fill_kept(sheet.mission.ids(row).slice(0, 100), _talk if row == "talks" else _goal, opens)
		_scroll.set_deferred("scroll_vertical", before)
		return
	_kept = {}
	sheet.parts.clear(_all)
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
			"posts": _simple(id, _holder_words(id), _post_words(id))
			"endings": _simple(id, sheet.mission.read(sheet.mission.entry(id).text) if sheet.mission.entry(id).get("text") is String else say("ending.no_text"), sheet.mission.readable(sheet.mission.about(id)) + ("" if sheet.mission.name_of(id) in ["won", "lost"] else ". " + _used_words(id)))
			"achievements": _simple(id, sheet.mission.read(sheet.mission.entry(id).about) if sheet.mission.entry(id).get("about") is String else say("achievement.no_about"), _earned_words(id))
			"values": _simple(id, _value_words(id), _turned_and_asked(id))
	if some.size() > 100:
		_more(some.size())
	_scroll.set_deferred("scroll_vertical", before)


const AT_ONCE := 40                 # thousandths of a second for what is seen first
const THEN := 8                     # and for more of it in each picture after that

var _rest := []                     # the entries that aren't there yet
var _make := Callable()             # what makes one of them


## Whether more is still to come. A click on what is there works all the same.
func is_filling() -> bool:
	return not _rest.is_empty()


# `make` for each of them, in order. If the sheet has just been opened, the first ones are there at once and the others follow.
func _one_by_one(some: Array, make: Callable, opens: bool) -> void:
	_rest = some.duplicate()
	_make = make
	_go_on(Time.get_ticks_msec() + AT_ONCE if opens else 0)


# Until that time, or with 0 to the end.
func _go_on(until: int) -> void:
	while not _rest.is_empty():
		var id: String = _rest.pop_front()
		if id == "" or sheet.mission.entry(id) != null:
			_make.call(id)
		if until > 0 and Time.get_ticks_msec() >= until:
			break
	set_process(not _rest.is_empty())
	var count: int = sheet.mission.ids(_shown).size()
	if _rest.is_empty() and count > 100:
		_more(count)


func _process(_seconds: float) -> void:
	if sheet.desk.edits == null or sheet.desk.layer != _shown:
		return                       # it goes on when somebody comes back
	_go_on(Time.get_ticks_msec() + THEN)


func _more(count: int) -> void:
	_all.add_child(sheet.look.label(say("list.more", {"count": count - 100}), 14, sheet.look.FAINT))


# A mission can have dozens of talks, and each is a panel of many parts. A goal has a row for every trigger that has to do with it. So
# only those are made anew for which something changed.
func _fill_kept(some: Array, make: Callable, opens: bool) -> void:
	var s: Dictionary = sheet.desk.edits.scenario
	var around := {}
	for part in s:
		if part != _shown:
			around[part] = s[part]
	# What the panel of one goal shows of the others: their names, their order, and which comes after which.
	if _shown == "goals":
		around["goals"] = some.map(func(id: String) -> Array: return [id, sheet.mission.title(id), sheet.mission.entry(id).get("after")])
	var for_all := [around, sheet.mission.shared, sheet.look.px(100), sheet.window.files.media()].hash()
	var stays := {}
	# News can come while somebody writes. Their panel waits until the field is left, or the letters after it would be lost.
	var field: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var writes: bool = field != null and field.has_meta("was") and "text" in field and field.text != str(field.get_meta("was"))
	if _shown == "talks":
		some = [""] + some           # how people talk comes before all of them
	for id in some:
		var from := [sheet.talking.unused(), sheet.desk.edits.scenario.get("talking")].hash() if id == "" else [for_all, sheet.mission.entry(id), sheet.window.leads.talk_seconds(sheet.mission.entry(id)) if _shown == "talks" else 0.0, id in sheet.desk.chosen, sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id)].hash()
		if _kept.has(id) and (_kept[id][0] == from and (_after.is_empty() or _after[0] != id) or writes and _kept[id][1].is_ancestor_of(field)):
			stays[id] = _kept[id]
		else:
			stays[id] = [from, null]
	for child in _all.get_children():
		if not stays.values().any(func(one: Array) -> bool: return one[1] == child):
			_all.remove_child(child)
			child.queue_free()
	_kept = {}
	_one_by_one(some, func(id: String) -> void:
		if stays[id][1] == null:
			if id == "":
				_all.add_child(sheet.talking.row())
			else:
				make.call(id)
			stays[id][1] = _all.get_child(-1)
		_kept[id] = stays[id]
		if stays[id][1].get_index() != _kept.size() - 1:
			_all.move_child(stays[id][1], _kept.size() - 1), opens)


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
	elif sheet.mission._yes(e.get("once_open")):
		out.append(say("goal.needed_once_open"))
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


# How players earn an achievement, in one line.
func _earned_words(id: String) -> String:
	var mission: RefCounted = sheet.mission
	var e: Dictionary = mission.entry(id)
	var out := []
	if mission._yes(e.get("secret")):
		out.append(say("achievement.is_secret"))
	if e.get("goal") is String:
		out.append(say("achievement.by_goal", {"goal": mission.title("goals." + e.goal)}))
	if e.get("ending") is String:
		out.append(say("achievement.by_ending", {"ending": mission.shown("ending", e.ending)}))
	var by := {}
	for one in mission.used_by(id):
		by[mission.title(one.id)] = true
	if not by.is_empty():
		out.append(say("achievement.by_trigger", {"by": ", ".join(by.keys().slice(0, 4)) + (" …" if by.size() > 4 else "")}))
	if e.has("within"):
		out.append(say("achievement.in_time", {"time": sheet.tell.value_text("time", e.within)}))
	if e.get("level") in ["normal", "hard"]:
		out.append(say("achievement.on_level", {"level": mission.level_name(e.level)}))
	if e.has("lost_at_most"):
		out.append(say("achievement.lost_none") if sheet.parts.same(e.lost_at_most, 0) else say("achievement.lost", {"count": sheet.tell.value_text("number", e.lost_at_most)}))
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
	# The name of the talk needs room beside it.
	var most: float = maxf(_all.custom_minimum_size.x * 0.42, 130.0)
	if made.get_combined_minimum_size().x > most:
		made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		made.custom_minimum_size.x = most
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
			# Several at once, as in the list on the left.
			if event.button_index == MOUSE_BUTTON_LEFT and (event.ctrl_pressed or event.shift_pressed):
				(sheet.window.choose_up_to if event.shift_pressed else sheet.desk.choose_also).call_deferred(id)
				return
			sheet.desk.choose.call_deferred([id])
			if event.button_index == MOUSE_BUTTON_RIGHT:
				sheet.window.open_entry_menu.call_deferred(box.get_global_transform() * event.position))
	box.set_meta("panel_of", id)
	into.add_child(box)
	var all: VBoxContainer = sheet.look.column(5)
	box.add_child(all)
	return all


# What was chosen elsewhere, by searching or from a problem, comes into sight here, once.
func _bring(id: String) -> void:
	_brought = id
	if id == "" or not is_inside_tree():
		return
	# Dozens of talks need up to a second until each has its height. Whenever something moved, it's looked for again.
	var was := Vector2(-1, -1)
	for i in 60:
		await get_tree().process_frame
		if not is_inside_tree() or _brought != id:
			return
		for box in _all.find_children("*", "PanelContainer", true, false):
			if box.has_meta("panel_of") and box.get_meta("panel_of") == id and not box.is_queued_for_deletion():
				var now := Vector2(box.global_position.y - _all.global_position.y, box.size.y)
				if now != was and i > 1:
					was = now
					var end := now.x + now.y - _scroll.size.y
					if now.y <= _scroll.size.y:
						_scroll.scroll_vertical = int(clampf(_scroll.scroll_vertical, end, now.x))
					elif _scroll.scroll_vertical < now.x or _scroll.scroll_vertical > end:       # whoever writes in the middle of a long one stays there
						_scroll.scroll_vertical = int(now.x)
				break

var _brought := ""


func _problems(id: String, into: VBoxContainer) -> void:
	var told := {}
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id):
		if told.has(f.text) or told.size() >= 3:
			continue
		told[f.text] = true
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
	# With large text the name has a line of its own.
	var small: bool = _all.custom_minimum_size.x < 480.0
	var head: HBoxContainer = sheet.look.row(8)
	var name: Label = sheet.look.paragraph(mission.title(id), 1, 16, sheet.look.INK, 600)
	(all if small else head).add_child(name)
	var lines: Array = e.lines if e.get("lines") is Array else []
	if not lines.is_empty():
		var hear: Button = sheet.parts.button(say("listen.play"), func() -> void:
			sheet.window._let_go()
			sheet.window.listen.play(id), "play", say("listen.tip"))
		hear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(hear)
		head.add_child(sheet.look.label(say("talk.long", {"time": sheet.look.clock(sheet.window.leads.talk_seconds(e))}), 13, sheet.look.FAINT))
	head.add_child(_users(id))
	all.add_child(head)
	var people: Array = sheet.window.quick.speakers()
	var any_look: bool = lines.any(func(line: Variant) -> bool: return line is Dictionary and line.has("look"))
	for i in mini(lines.size(), 60):
		var line: Dictionary = lines[i] if lines[i] is Dictionary else {}
		var row: HBoxContainer = sheet.look.row(6)
		var who: OptionButton = sheet.parts.chooser(people, line.get("who"), sheet.window.quick.set_speaker.bind(id, "lines.%d" % i))
		sheet.window.quick.keep_speaker(who)
		who.fit_to_longest_item = false
		who.custom_minimum_size.x = 170 if _all.custom_minimum_size.x > 420.0 else 120
		row.add_child(who)
		var how: OptionButton = sheet.parts.chooser(HOW.map(func(h: String) -> Array: return [h, say("talk." + h)]), line.get("by", "radio"), func(now: String) -> void: mission.put_in(id, "lines.%d.by" % i, now if now != "radio" else null))
		how.fit_to_longest_item = false
		how.custom_minimum_size.x = 104
		row.add_child(how)
		var raw: String = str(line.get("say", ""))
		var text: TextEdit = sheet.parts.speech(mission.read(raw), _said.bind(id, i), _next_line.bind(id, i), say("talk.says"))
		text.gui_input.connect(_line_key.bind(text, id, i))
		keep_no_empty(text, id, i)
		row.add_child(text)
		if line.has("look") or not sheet.mission.ids("areas").is_empty():
			var looks := func(now: Variant) -> void:
				if now == null:
					mission.take_out(id, ["lines.%d.look" % i])
				else:
					mission.put_in(id, "lines.%d.look" % i, now)
			# Most lines look nowhere. A small eye says so more quietly than "no place" in every row.
			if any_look:
				row.add_child(sheet.window.late.call("briefing_sheet").place_chip(sheet, line.get("look"), say("talk.look"), looks))
			else:
				var eye: Button = sheet.parts.button("", Callable(), "eye", say("talk.look"))
				eye.get_meta("sign").colour = sheet.look.FAINT
				eye.pressed.connect(func() -> void: sheet.window.blank.ask(eye.get_global_rect(), "place", null, looks, true))
				row.add_child(eye)
		row.add_child(sheet.talking.line_button(line, func(fields: Dictionary) -> void: mission.put_in(id, "lines.%d" % i, sheet.talking.changed(line, fields))))
		row.add_child(sheet.parts.button("", func() -> void: mission.take_out(id, ["lines.%d" % i]), "cross", say("menu.remove")))
		all.add_child(sheet.parts.beside_speech(row, _all.custom_minimum_size.x))
		if _after == [id, i]:
			_go_on_in.call_deferred(text)
			text.set_caret_column(text.text.length())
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


# A panel can be made twice in one picture, when more than one thing has changed. Then the first is gone by now, and the wish is still
# there for the field in the second.
func _go_on_in(field: Control) -> void:
	if not field.is_inside_tree():
		return
	_after = []
	field.grab_focus()
	if field is LineEdit and field.text != "":
		field.select_all()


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
		_go_on_in.call_deferred(question)
	question.text_submitted.connect(func(_t: String) -> void: _go_to_answer.call_deferred(id, 0))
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
	answer.text_submitted.connect(func(_t: String) -> void: _go_to_answer.call_deferred(id, i + 1))
	if is_tight:
		answer.custom_minimum_size.x = _all.custom_minimum_size.x - 90.0
	row.add_child(answer)
	if _after == [id, "answer %d" % i]:
		_go_on_in.call_deferred(answer)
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


# Enter in the question goes to the first answer, and on to the next, each ready to be written over.
func _go_to_answer(id: String, i: int) -> void:
	var choices: Variant = sheet.mission.at_spot(sheet.mission.entry(id), "then_ask.choices")
	if choices is Array and i < choices.size() and is_visible_in_tree():
		_after = [id, "answer %d" % i]
		fill()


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
		var row: HFlowContainer = sheet.look.flow(10)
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


## Goes on in this line of a talk.
func write_line(id: String, i: int) -> void:
	_after = [id, i]
	fill()


## The first sentence of a line if it says enough, and otherwise its first four words.
static func name_from(line: String) -> String:
	var words := line.split(" ", false)
	for i in mini(words.size(), 5):
		if i > 0 and words[i].right(1) in [".", "!", "?", ",", ":", ";"]:
			return " ".join(words.slice(0, i + 1))
	return " ".join(words.slice(0, 4))


# What a line says now. The first one names the talk, as long as it has no name of its own.
func _said(now: String, id: String, i: int) -> void:
	var mission: RefCounted = sheet.mission
	var usual: String = mission.as_name(say("one.talk"), "talk")
	var rest: String = mission.name_of(id).trim_prefix(usual)
	var nameless: bool = mission.name_of(id).begins_with(usual) and (rest == "" or rest.begins_with("_") and rest.substr(1).is_valid_int())
	if i > 0 or not nameless or now.strip_edges() == "" or not mission.entry(id) is Dictionary or mission.entry(id).has("name"):
		mission.put_in(id, "lines.%d.say" % i, now)
		return
	mission._as_one(say("do.change"), func() -> void:
		mission.put_in(id, "lines.0.say", now)
		var called: String = sheet.desk.edits.rename(id, mission.free_name("talks", name_from(now)))
		if called != "":
			_now_called[id] = called
			sheet.desk.choose.call_deferred([called]))


# Alt and an arrow moves a line, and Backspace in an empty one takes it away, as in any text.
func _line_key(event: InputEvent, text: TextEdit, id: String, i: int) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	var e: Variant = sheet.mission.entry(id)
	var lines: Array = e.lines.duplicate(true) if e is Dictionary and e.get("lines") is Array else []
	var to := i - 1 if event.keycode == KEY_UP else i + 1
	if event.alt_pressed and event.keycode in [KEY_UP, KEY_DOWN]:
		text.accept_event()
		if i < lines.size() and to >= 0 and to < lines.size() and lines[i] is Dictionary:
			if text.text != text.get_meta("was"):
				lines[i]["say"] = text.text
				text.set_meta("was", text.text)
			lines.insert(to, lines.pop_at(i))
			_after = [id, to]
			sheet.mission.put_in(id, "lines", lines)
	elif event.keycode == KEY_BACKSPACE and not event.echo and text.text == "" and lines.size() > 1:
		text.accept_event()
		text.set_meta("was", "")
		_after = [id, maxi(i - 1, 0)]
		sheet.mission.take_out(id, ["lines.%d" % i])


## For the field of a line of a talk. Enter begins another line, and whoever is done just goes elsewhere. The empty one that stays
## behind would be a mistake, so it goes.
func keep_no_empty(text: TextEdit, id: String, i: int) -> void:
	text.focus_entered.connect(func() -> void: _writes_in = [id, i])
	if text.text == "" and i > 0:
		text.focus_exited.connect(_drop_empty.bind(text, id, i))


func _drop_empty(text: TextEdit, id: String, i: int) -> void:
	if text.text != "" or not get_window().has_focus():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	id = _now_called.get(id, id)
	var line: Variant = sheet.mission.at_spot(sheet.mission.entry(id), "lines.%d" % i) if sheet.mission.entry(id) is Dictionary else null
	var goes_on: bool = _writes_in == [id, i] and get_viewport().gui_get_focus_owner() is TextEdit
	if line is Dictionary and str(line.get("say", "")) == "" and not line.has("voice") and not goes_on:
		sheet.mission.take_out(id, ["lines.%d" % i])


## A new line after this one. The last two speakers take turns.
func _next_line(id: String, i: int) -> void:
	id = _now_called.get(id, id)
	if sheet.window.quick.next_line(id, i):
		_after = [id, i + 1]
