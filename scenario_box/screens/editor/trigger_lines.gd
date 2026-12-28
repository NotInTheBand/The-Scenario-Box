extends Control
## A trigger as sentences: one line for each condition and step, with a chip for every blank. Without an open trigger, all
## of them (`trigger_all.gd`). What a line does is in `trigger_sheet.gd`.

const DEEP := 26.0
const NUMBER := 27.0
const LINE_ROOM := 6.0
const SIGN := 26.0                  # and as much more once a sign stands before the words
const MAP := Vector2(332, 236)

var sheet: Control
var _scroll: ScrollContainer
var _all: VBoxContainer
var _rows := []                    # {"spot", "list", "at", "row", "deep"} for each line, from top to bottom
var _ends := {}                    # list -> the control at its end
var _from := ""                    # the step under the pressed button
var _from_at := Vector2.ZERO
var _drop := {}                    # where it would go
var _mark: ColorRect
var _map: Control
var _shown := ""
var _made_for := []                # how wide it was, and whether there was room for the small map
var _every: RefCounted             # all triggers, while none is open
var _is_new := true                # it lay behind something else until now


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_all = sheet.look.column(2)
	_scroll = sheet.parts.scroll(sheet.parts.padded(_all, 30, 22, 24, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not sheet.desk.spots.is_empty():
			sheet.desk.spots = []
			sheet.desk.chosen_changed.emit())
	add_child(_scroll)
	_mark = ColorRect.new()
	_mark.color = sheet.look.ACCENT
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.visible = false
	add_child(_mark)
	set_process(false)
	visibility_changed.connect(func() -> void: _is_new = _is_new or not is_visible_in_tree())
	# When it is first shown its size changes right after it was filled. Only what depends on the width has to be made anew.
	resized.connect(func() -> void:
		if visible:
			(func() -> void:
				if _made_for != [room(), has_map()]:
					fill()).call_deferred())


func tools() -> Array:
	return []


func left() -> void:
	_is_new = true
	if _every != null:
		_every.forget()


func is_filling() -> bool:
	return _every != null and _every.is_filling()


func _process(_seconds: float) -> void:
	if is_filling() and sheet.desk.edits != null:
		_every.go_on()
	set_process(is_filling())


func hint() -> String:
	return say("hint.all_triggers" if sheet.id == "" else "hint.lines")


func has_map() -> bool:
	return sheet.id != "" and size.x > 860.0


func room() -> float:
	return clampf(size.x - 60.0 - (MAP.x + 24.0 if has_map() else 0.0), 260.0, 900.0)


func fill() -> void:
	# The window can change its size while this lies behind the map, and the trigger may be gone by then.
	_made_for = []
	if size.x < 10.0 or sheet.id != "" and sheet.mission.entry(sheet.id) == null:
		return
	_made_for = [room(), has_map()]
	var before := _scroll.scroll_vertical if _shown == sheet.id else 0
	var opened: bool = (_is_new or _shown != sheet.id or is_filling()) and sheet.desk.chosen.is_empty()
	_is_new = not is_visible_in_tree()
	if _every != null:
		_every.forget()
	_shown = sheet.id
	sheet.parts.clear(_all)
	_rows = []
	_ends = {}
	_all.custom_minimum_size.x = room()
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if sheet.id == "":
		if _every == null:
			_every = sheet.window.late.call("trigger_all").new()
			_every.lines = self
		_every.fill(_all, opened)
		set_process(is_filling())
	else:
		var e: Dictionary = sheet.mission.entry(sheet.id)
		if e.get("note") is String:
			_all.add_child(sheet.look.paragraph(e.note, 3, 14, sheet.look.FAINT))
			_all.add_child(sheet.look.gap(8))
		if sheet.mission.part_of(sheet.id) == "events":
			_all.add_child(sheet.look.heading(say("lines.when")))
			_all.add_child(sheet.look.gap(4))
			_condition(e.get("when"), "when", 0, "")
			if e.has("stays_true"):
				_line("stays_true", [{"text": say("lines.stays")}, {"spot": "stays_true", "field": "stays_true", "kind": "time", "value": e.stays_true}, {"text": say("lines.without_break")}], 0, "", false)
			_all.add_child(_add_button("lines.add_condition", func(b: Button) -> void: sheet.add_condition(b.get_global_rect())))
			_all.add_child(sheet.look.gap(16))
		_all.add_child(sheet.look.heading(say("lines.then")))
		_all.add_child(sheet.look.gap(4))
		_steps(e.get("do"), "do", 0)
		var add := _add_button("lines.add_step", func(_b: Button) -> void: sheet.add_after(""))
		_ends["do"] = add
		_all.add_child(add)
	_fill_map()
	_scroll.set_deferred("scroll_vertical", before)


func _add_button(key: String, press: Callable) -> Button:
	var made: Button = sheet.parts.button(say(key), Callable(), "plus")
	made.pressed.connect(func() -> void: press.call(made))
	made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return made


# --- Lines ---------------------------------------------------------------------------------------

func _condition(c: Variant, spot: String, deep: int, before: String, turned := false) -> void:
	for both in ["all", "any"]:
		if c is Dictionary and c.get(both) is Array and not turned:
			for i in c[both].size():
				_condition(c[both][i], "%s.%s.%d" % [spot, both, i], deep + (1 if spot != "when" else 0), before if i == 0 else ("%s|%s" % [both, spot]))
			return
	_line(spot, sheet.tell.condition(c, spot).bits, deep, before, true)


func _steps(list: Variant, spot: String, deep: int) -> void:
	# From when on it is worth saying how long after the beginning a step comes.
	var times: Array = sheet.window.leads.times(list) if deep == 0 else []
	for i in list.size() if list is Array else 0:
		if _rows.size() > 400:
			_all.add_child(sheet.look.label(say("list.more", {"count": list.size() - i}), 14, sheet.look.FAINT))
			return
		var here := "%s.%d" % [spot, i]
		var step: Variant = list[i]
		_line(here, sheet.tell.step(step, here).bits, deep, str(i + 1) if deep == 0 else "", true, {"list": spot, "at": i, "time": times[i] if i < times.size() else 0.0})
		var inside: Array = sheet.tell.inside(step)
		for key in inside:
			if key == "else":
				_line("", [{"text": say("lines.else")}], deep, "", false)
			_steps(step.get(key), here + "." + key, deep + 1)
			var empty: bool = not step.get(key) is Array or step[key].is_empty()
			var add := _add_button("lines.add_inside" if empty else "lines.add_more", func(b: Button) -> void:
				var there: Variant = sheet.mission.at_spot(sheet.mission.entry(sheet.id), here + "." + key)
				sheet.add_step(here + "." + key, there.size() if there is Array else 0, b.get_global_rect()))
			add.add_theme_font_size_override("font_size", 13)
			add.add_theme_stylebox_override("normal", sheet.look.box(Color.TRANSPARENT, 38, 2))
			add.add_theme_color_override("font_color", sheet.look.FAINT)
			var set_in: MarginContainer = sheet.parts.padded(add, int(NUMBER + DEEP * (deep + 1)), 0, 0, 0)
			_all.add_child(set_in)
			_ends[here + "." + key] = add


## `before`: a number, or "all|when" for a word between two conditions that turns "and" into "or".
func _line(spot: String, bits: Array, deep: int, before: String, can_choose: bool, more := {}) -> void:
	var row := Control.new()
	var chosen: bool = can_choose and spot in sheet.desk.spots
	var at := NUMBER + DEEP * deep
	var word := ""
	if before.contains("|"):
		word = before.get_slice("|", 0)
		var turn: Button = sheet.parts.button(say("lines.and" if word == "all" else "lines.or"), func() -> void: _turn(before.get_slice("|", 1), word), "", say("lines.turn_tip"))
		turn.position = Vector2(DEEP * deep + 4, LINE_ROOM - 1)
		turn.custom_minimum_size = Vector2(44, 28)
		turn.size = turn.custom_minimum_size
		for state in ["normal", "hover", "pressed"]:
			turn.get_theme_stylebox(state).content_margin_left = 6
			turn.get_theme_stylebox(state).content_margin_right = 6
		row.add_child(turn)
		at = maxf(at + 28, turn.position.x + turn.get_combined_minimum_size().x + 6)          # the word is longer in some languages
	elif before != "":
		var number: Label = sheet.look.label(before, 13, sheet.look.FAINT)
		number.position = Vector2(6, LINE_ROOM + 5)
		row.add_child(number)
	var sign: Control = _sign_for(spot) if can_choose else null
	if sign != null:
		sign.position = Vector2(at, LINE_ROOM + 5)
		row.add_child(sign)
		at += SIGN
	var wide := room() - at - 8
	if more.get("time", 0.0) > 0.0:
		var late: Label = sheet.look.label("+" + sheet.look.clock(more.time), 13, sheet.look.FAINT)
		late.tooltip_text = say("lines.late", {"time": sheet.look.clock(more.time)})
		late.mouse_filter = Control.MOUSE_FILTER_PASS
		late.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		late.size = Vector2(sheet.look.px(52), 20)
		late.position = Vector2(room() - late.size.x - 8, LINE_ROOM + 5)
		row.add_child(late)
		wide -= late.size.x + 8
	var words: Control = sheet.flow(bits, wide)
	words.position = Vector2(at, LINE_ROOM)
	row.add_child(words)
	var high: float = words.size.y + LINE_ROOM * 2
	var bad := Color.TRANSPARENT
	var talk: String = sheet.first_words(spot) if can_choose else ""
	if talk != "":
		var said: Label = sheet.look.label(talk, 13, sheet.look.FAINT)
		said.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		said.clip_text = true
		said.tooltip_text = sheet.first_words(spot, 12)
		said.mouse_filter = Control.MOUSE_FILTER_PASS
		said.position = Vector2(at + 4, high - 5)
		var tall := 20 * (1 + talk.count("\n"))
		said.size = Vector2(minf(wide, 720), tall)
		row.add_child(said)
		high += tall
	if can_choose:
		for f in sheet.problems_at(spot).slice(0, 2):
			var why: Label = sheet.look.paragraph(f.text, 2, 13, sheet.look.THEIRS if f.level == "error" else sheet.look.WARN)
			if bad == Color.TRANSPARENT:
				bad = sheet.look.THEIRS if f.level == "error" else sheet.look.WARN
			var lines := ceili(sheet.look.font(450).get_string_size(why.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / wide)
			why.position = Vector2(at, high - 5)
			why.size = Vector2(wide, 18 * mini(lines, 2))
			row.add_child(why)
			high += 18 * mini(lines, 2) + 1
	row.custom_minimum_size = Vector2(room(), high)
	row.draw.connect(func() -> void:
		if chosen:
			row.draw_style_box(_frame(), Rect2(Vector2.ZERO, row.size))
		if bad != Color.TRANSPARENT:
			row.draw_rect(Rect2(0, 4, 3, row.size.y - 8), bad)
		if word == "" and deep > 0:
			for i in deep:
				row.draw_line(Vector2(NUMBER + DEEP * i + 6, 0), Vector2(NUMBER + DEEP * i + 6, row.size.y), Color(1, 1, 1, 0.08), 1.0))
	if can_choose:
		row.gui_input.connect(_on_line.bind(spot, row, not more.is_empty()))
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var entry := {"spot": spot, "row": row, "deep": deep, "list": "", "at": 0}
		entry.merge(more, true)
		_rows.append(entry)
	else:
		row.mouse_filter = Control.MOUSE_FILTER_PASS
	_all.add_child(row)


# What kind of condition or step this is, to be found again at a glance.
func _sign_for(spot: String) -> Control:
	var part: String = "conditions" if sheet.window._details.mission_details.is_condition(spot) else "steps"
	var entry: Variant = sheet.mission.at_spot(sheet.mission.entry(sheet.id), spot)
	var word: String = sheet.tell.word_of(entry, part)
	# "Not" stands in its sentence already. What it is about says more.
	if word == "not" and entry.get("not") is Dictionary and sheet.tell.word_of(entry.not, part) != "":
		word = sheet.tell.word_of(entry.not, part)
	return sheet.parts.sign_of(sheet.parts.icons.for_word(part, word, str(sheet.tell.about(word, part).get("under", ""))) if word != "" else "note", sheet.look.FAINT)


func _frame() -> StyleBoxFlat:
	var made: StyleBoxFlat = sheet.look.box(Color(sheet.look.ACCENT, 0.13), 0, 0)
	made.set_corner_radius_all(4)
	made.set_border_width_all(1)
	made.border_color = Color(sheet.look.ACCENT, 0.75)
	return made


func _turn(spot: String, word: String) -> void:
	var both: Variant = sheet.mission.at_spot(sheet.mission.entry(sheet.id), spot)
	if both is Dictionary and both.has(word):
		sheet.mission.put_in(sheet.id, spot, {"any" if word == "all" else "all": both[word]})


# --- Choosing and dragging -----------------------------------------------------------------------

func _on_line(event: InputEvent, spot: String, row: Control, can_move: bool) -> void:
	if event is InputEventMouseButton:
		if event.pressed:
			sheet.window._let_go()
			if event.button_index == MOUSE_BUTTON_RIGHT:
				sheet.open_step_menu.call_deferred(spot, row.get_global_transform() * event.position)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				_from = spot if can_move else ""
				_from_at = row.get_global_transform() * event.position
				if event.shift_pressed or event.ctrl_pressed:
					var some: Array = sheet.desk.spots.duplicate()
					if spot in some:
						some.erase(spot)
					else:
						some.append(spot)
					sheet.desk.spots = some
					sheet.desk.chosen_changed.emit.call_deferred()
				elif not can_move:
					sheet.desk.spots = [spot]
					sheet.desk.chosen_changed.emit.call_deferred()
		elif event.button_index == MOUSE_BUTTON_LEFT and _from != "":
			var from := _from
			var to := _drop
			_from = ""
			_drop = {}
			_mark.visible = false
			if not to.is_empty():
				var there: String = sheet.mission.move_in(sheet.id, from, to.list, to.at)
				if there != "":
					sheet._choose_step.call_deferred(there)
			elif not (event.shift_pressed or event.ctrl_pressed):
				sheet._choose_step.call_deferred(from)
	elif event is InputEventMouseMotion and _from != "":
		var at: Vector2 = row.get_global_transform() * event.position
		if at.distance_to(_from_at) > 6.0 or not _drop.is_empty():
			_drop = _gap_at(at)
			_show_mark()


## Between which lines a step would go that is let go here.
func _gap_at(at: Vector2) -> Dictionary:
	var best := {}
	var least := INF
	for one in _rows:
		if one.list == "" or one.spot == _from or one.spot.begins_with(_from + "."):
			continue
		var r: Rect2 = one.row.get_global_rect()
		for after in 2:
			var y := r.end.y if after == 1 else r.position.y
			# After a step with others inside, the line right below it is the first one inside.
			if after == 1 and not sheet.tell.inside(sheet.mission.at_spot(sheet.mission.entry(sheet.id), one.spot)).is_empty():
				continue
			var far := absf(at.y - y) + absf(at.x - r.position.x - NUMBER - DEEP * one.deep) * 0.02
			if far < least:
				least = far
				best = {"list": one.list, "at": one.at + after, "y": y, "deep": one.deep}
	for list in _ends:
		if list.begins_with(_from + ".") or not is_instance_valid(_ends[list]):
			continue
		var r: Rect2 = _ends[list].get_global_rect()
		var far: float = absf(at.y - r.position.y) + absf(at.x - r.position.x) * 0.02
		if far < least:
			least = far
			var there: Variant = sheet.mission.at_spot(sheet.mission.entry(sheet.id), list)
			best = {"list": list, "at": there.size() if there is Array else 0, "y": r.position.y, "deep": list.count(".") / 2}
	return best


func _show_mark() -> void:
	_mark.visible = not _drop.is_empty()
	if _mark.visible:
		var x: float = _all.get_global_rect().position.x + NUMBER + DEEP * _drop.deep
		_mark.global_position = Vector2(x, _drop.y - 1)
		_mark.size = Vector2(room() - NUMBER - DEEP * _drop.deep, 3)


func spots() -> Array:
	return _rows.map(func(r: Dictionary) -> String: return r.spot)


func rect_of(spot: String) -> Rect2:
	for one in _rows:
		if one.spot == spot:
			return one.row.get_global_rect().grow_individual(-NUMBER, 0, 0, 0)
	return end_rect()


func end_rect() -> Rect2:
	return _ends.do.get_global_rect() if _ends.has("do") and is_instance_valid(_ends.do) else get_global_rect()


func show_spot(spot: String) -> void:
	for one in _rows:
		if one.spot == spot and one.row.is_inside_tree():
			_scroll.ensure_control_visible(one.row)


# What the checker finds comes a moment after the change. The lines are only made anew if something is different.
var _told := ""

func show_problems() -> void:
	var now := JSON.stringify(sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("events.") or str(f.get("id", "")).begins_with("own_steps.")))
	if now != _told and _from == "":
		_told = now
		fill()


# --- The small map -------------------------------------------------------------------------------

func _fill_map() -> void:
	if _map != null:
		_map.queue_free()
		_map = null
	if not has_map():
		return
	var mission: RefCounted = sheet.mission
	var area := Rect2()
	var named := {}
	for one in sheet.desk.edits.mentions.of({"events": {}, "own_steps": {}, mission.part_of(sheet.id): {mission.name_of(sheet.id): mission.entry(sheet.id)}, "groups": mission.all_of("groups").duplicate(), "places": mission.all_of("places").duplicate(), "sides": mission.all_of("sides"), "people": mission.all_of("people")}):
		if one.id == sheet.id:
			var to: String = one.to if mission.part_of(one.to) != "people" else mission.group_with(mission.name_of(one.to))
			if mission.part_of(to) in ["groups", "places"] and mission.entry(to) != null:
				named[to] = true
	for id in named:
		var e: Dictionary = sheet.desk.drawn(id)
		if sheet.desk.map_data.points_of(mission.part_of(id), e).is_empty():
			continue
		var here: Rect2 = sheet.desk.map_data.bounds_of(mission.part_of(id), e).grow(25.0)
		area = here if not area.has_area() else area.merge(here)
	if not area.has_area():
		return
	_map = Control.new()
	_map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_map.offset_left = -MAP.x - 20
	_map.offset_right = -20
	_map.offset_top = 20
	_map.offset_bottom = 20 + MAP.y + 40
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plan: Control = sheet.window.copy_of_view()
	plan.work = "mission"
	plan.plain = true
	plan.chosen = named
	plan.draw_over = Callable()
	plan.position = Vector2.ZERO
	plan.size = MAP
	plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(plan)
	var edge := ReferenceRect.new()
	edge.editor_only = false
	edge.border_color = sheet.look.LINE
	edge.border_width = 1.0
	edge.size = MAP
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(edge)
	var note: Label = sheet.look.label(say("lines.map"), 13, sheet.look.FAINT)
	note.position = Vector2(0, MAP.y + 6)
	_map.add_child(note)
	add_child(_map)
	plan.fit(area.grow(maxf(0.0, (400.0 - maxf(area.size.x, area.size.y)) * 0.5)), 24.0)      # closer, there would be no road to know the place by
