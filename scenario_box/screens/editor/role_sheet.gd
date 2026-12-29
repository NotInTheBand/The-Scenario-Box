extends Control
## The sheet for player roles. With none open it lists them. An open one shows what players read before they take it, the
## groups it leads, and what its player picks before the battle. Name, side and the like are on the right.

const TEXTS := ["troops", "wins", "strong", "weak"]
const WIDE := 900.0

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look

var _scroll: ScrollContainer
var _is_above := false                 # the role that is open leads nobody and has Gods Eye View
var _all: VBoxContainer
var _shown := "?"


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = look.column(8)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	resized.connect(func() -> void:
		if visible:
			fill.call_deferred())


func tools() -> Array:
	# With only one, "Play it" at the top does the same.
	if sheet.id == "" or mission.ids("seats").size() < 2:
		return []
	return [parts.button(say("seat.play"), play_as.bind(sheet.id), "play", say("seat.play_tip"))]


## A battle in this role. The others count as not taken, so what their "If nobody takes it" says happens, too.
func play_as(id: String) -> void:
	sheet.window.play_it("normal", {}, mission.name_of(id))


func left() -> void:
	pass


func hint() -> String:
	return say("hint.seats")


func key(_event: InputEventKey) -> bool:
	return false


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func fill() -> void:
	var before := _scroll.scroll_vertical if _shown == sheet.id else 0
	_shown = sheet.id
	parts.clear(_all)
	_wrong = null
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, WIDE)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if sheet.id != "" and mission.entry(sheet.id) != null:
		_role(sheet.id, mission.entry(sheet.id))
	else:
		_list()
	parts.keep_width(_all, _all.custom_minimum_size.x - 60.0)
	_scroll.set_deferred("scroll_vertical", before)


func show_problems() -> void:
	if not is_instance_valid(_wrong):
		return
	parts.clear(_wrong)
	# That it leads nobody stands beside its groups already.
	for f in sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == sheet.id and f.get("raw") != LEADS_NOBODY).slice(0, 6):
		_wrong.add_child(look.paragraph(f.text, 3, 13, look.THEIRS if f.level == "error" else look.WARN))

var _wrong: VBoxContainer
const LEADS_NOBODY := "This seat has no group, so its player has nobody to lead."          # the checker's own words


# --- All of them ---------------------------------------------------------------------------------

func _list() -> void:
	_all.add_child(look.paragraph(say("seats.about"), 5, 14, look.SOFT))
	if not mission.ids("seats").any(mission.is_above):
		var more: Button = parts.button(say("seats.add_above"), func() -> void:
			var id: String = mission.add_above()
			if id == "":
				sheet.desk.tell(sheet.desk.edits.why)
			else:
				sheet.desk.choose([id]), "plus", say("seat.above_about"))
		more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_all.add_child(more)
	_all.add_child(look.gap(4))
	for id in mission.ids("seats"):
		var e: Dictionary = mission.entry(id)
		var all: VBoxContainer = card(sheet, _all, id)
		all.add_child(look.paragraph(mission.title(id), 1, 16, look.INK, 600))
		var above: bool = mission.is_above(id)
		var small := [mission.title("sides." + mission.side_of(id))] if mission.side_of(id) != "" else [say("seat.above")] if above else []
		if e.get("host") is bool and e.host:
			small.append(say("seat.host_small"))
		if mission.about(id) != "" and mission.about(id) != say("seat.above_small"):
			small.append(mission.about(id))
		all.add_child(look.paragraph("  ·  ".join(small), 1, 13, look.FAINT))
		var leads: Array = _led_by(mission.name_of(id))
		if not leads.is_empty() or not e.has("gods_eye"):
			all.add_child(look.paragraph(say("seats.leads", {"what": _names(leads)}) if not leads.is_empty() else say("seats.leads_nobody"), 2, 14, look.SOFT if not leads.is_empty() else look.WARN))
		if e.has("gods_eye"):
			all.add_child(look.paragraph(_eye_in_words(e.gods_eye), 2, 14, look.SOFT))
		for one in mission.choices().filter(func(c: Dictionary) -> bool: return "seats." + c.seat == id):
			all.add_child(look.paragraph(one.name + ": " + ", ".join(one.of.keys().slice(0, 6).map(func(word: Variant) -> String: return mission._called(one.of[word], str(word)))), 2, 13, look.SOFT))


## A row for one entry. A click opens it.
static func card(of: Control, into: Control, id: String) -> VBoxContainer:
	var box := PanelContainer.new()
	var usual: StyleBoxFlat = of.look.box(Color(1, 1, 1, 0.035), 14, 10)
	usual.set_corner_radius_all(5)
	usual.set_border_width_all(1)
	usual.border_color = Color(1, 1, 1, 0.1)
	var lit: StyleBoxFlat = usual.duplicate()
	lit.bg_color = Color(1, 1, 1, 0.07)
	box.add_theme_stylebox_override("panel", usual)
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.mouse_entered.connect(func() -> void: box.add_theme_stylebox_override("panel", lit))
	box.mouse_exited.connect(func() -> void: box.add_theme_stylebox_override("panel", usual))
	box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			of.window._let_go()
			of.desk.choose.call_deferred([id])
			if event.button_index == MOUSE_BUTTON_RIGHT:
				of.window.open_entry_menu.call_deferred(box.get_global_transform() * event.position))
	box.set_meta("id", id)
	into.add_child(box)
	var all: VBoxContainer = of.look.column(3)
	box.add_child(all)
	return all


func _led_by(seat: String) -> Array:
	return mission.ids("groups").filter(func(id: String) -> bool:
		var e: Dictionary = mission.entry(id)
		return e.get("seat") is String and e.seat == seat and mission.leader(e) == "player")


func _eye_in_words(eye: Variant) -> String:
	var known: Dictionary = mission.words.get("gods_eye", {}).get("parts", {})
	if eye is Dictionary:
		var can: Variant = eye.get("can")
		return say("seats.eye_limits", {"what": ", ".join(can.values().filter(func(e: Variant) -> bool: return e is Dictionary and e.get("do") is String).map(func(e: Dictionary) -> String: return say("limits.do." + e["do"]) if mission.words.gods_eye.limits["do"].has(e["do"]) else e["do"])) if can is Dictionary else ""})
	if not eye is Array:
		return say("seats.eye_all")
	return say("seats.eye_some", {"what": ", ".join(known.keys().filter(func(p: String) -> bool: return p in eye).map(func(p: String) -> String: return known[p].menu))})


func _names(some: Array) -> String:
	return ", ".join(some.slice(0, 6).map(mission.title)) + (" …" if some.size() > 6 else "")


# --- One role ------------------------------------------------------------------------------------

func _role(id: String, e: Dictionary) -> void:
	_wrong = look.column(3)
	_all.add_child(_wrong)
	show_problems()
	# First what a role can't do without. The texts may wait.
	if mission.is_above(id):
		_all.add_child(look.paragraph(_eye_in_words(e.gods_eye), 3, 14, look.SOFT))
	else:
		_leads(id, e)
	_all.add_child(look.gap(8))
	_all.add_child(look.heading(say("seat.reads")))
	_all.add_child(look.paragraph(say("seat.reads_about"), 3, 13, look.FAINT))
	_is_above = mission.is_above(id)
	var limits: Dictionary = mission.words.get("limits", {})
	var said: Array = e.about if e.get("about") is Array else ([e.about] if e.has("about") else [])
	var most := int(limits.get("paragraphs", 6))
	_text("about", "\n\n".join(said.filter(func(one: Variant) -> bool: return one is String).slice(0, most).map(mission.read)), int(limits.get("text_letters", 600)) * most, 4, func(text: String) -> void:
		var some := Array(text.split("\n")).map(func(line: String) -> String: return line.strip_edges()).filter(func(line: String) -> bool: return line != "")
		# What is too much stays in the last one, so nothing that was written is lost.
		if some.size() > most:
			some = some.slice(0, most - 1) + [" ".join(some.slice(most - 1))]
		mission.change(id, {"about": null if some.is_empty() else (some[0] if some.size() == 1 else some)}), _all)
	var two := GridContainer.new()
	two.columns = 2 if _all.custom_minimum_size.x > 560 else 1
	two.add_theme_constant_override("h_separation", 14)
	two.add_theme_constant_override("v_separation", 10)
	for key in TEXTS:
		if key == "troops" and mission.is_above(id) and not e.has(key):
			continue                       # they lead nobody
		_text(key, mission.read(e[key]) if e.get(key) is String else "", int(limits.get("role_letters", 300)), 2, func(text: String) -> void:
			mission.change(id, {key: text.replace("\n", " ") if text != "" else null}), two)
	_all.add_child(two)
	_all.add_child(look.gap(8))
	_choices(id)


func _text(name: String, text: String, most: int, lines: int, done: Callable, into: Control) -> void:
	var made: VBoxContainer = look.column(4)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.add_child(look.label(say("seat." + name), 14, look.SOFT))
	# Somebody who leads from above has no soldiers and can't win, so the example is another one.
	var hint := "seat.%s_hint" % name
	if _is_above and name in ["about", "wins"]:
		hint += "_above"
	var field: TextEdit = parts.area(text, done, say(hint), most, lines)
	field.name = name
	made.add_child(field)
	into.add_child(made)


func _leads(id: String, e: Dictionary) -> void:
	_all.add_child(look.heading(say("seat.leads")))
	var seat: String = mission.name_of(id)
	var mine := _led_by(seat)
	if mine.is_empty() and not e.has("gods_eye"):
		_all.add_child(look.paragraph(say("seat.leads_nobody"), 3, 13, look.WARN))
	var others: Array = mission.ids("groups").filter(func(g: String) -> bool: return not g in mine and parts.same(mission.entry(g).get("side"), e.get("side")))
	_all.add_child(chips(mine, func(g: String) -> void: mission.change(g, {"seat": null, "owner": "story"}), say("seat.add_group"), others, func(g: String) -> void: mission.change(g, {"seat": seat, "owner": null}), sheet.desk.place_for.bind(id)))


## Groups one after the other: a click on one goes there, its cross takes it out, and the last button adds one. With `new_one`
## that can also be one that isn't there yet.
func chips(some: Array, take_out: Callable, add: String, others: Array, put_in: Callable, new_one := Callable()) -> Control:
	var made := HFlowContainer.new()
	made.add_theme_constant_override("h_separation", 6)
	made.add_theme_constant_override("v_separation", 6)
	for id in some.slice(0, 60):
		var both: HBoxContainer = look.row(0)
		both.add_child(sheet.window.blank.chip({"spot": "", "field": "", "kind": "group", "value": mission.name_of(id)}, func(_c: Button) -> void: sheet.window.choose_thing.call_deferred(id), 14))
		both.add_child(small_cross(func() -> void: take_out.call(id)))
		made.add_child(both)
	var more: Button = parts.button(add, Callable(), "plus")
	more.disabled = others.is_empty() and not new_one.is_valid()
	more.pressed.connect(func() -> void:
		if others.is_empty():
			new_one.call()
			return
		var all: Array = others.map(func(id: String) -> Array: return [id, mission.title(id), mission.about(id)])
		if new_one.is_valid():
			all.append(["", say("seat.new_group"), "", "", null, " ".join(mission.all_units().keys().map(mission.unit_name))])
		sheet.window.blank.choose_from(more.get_global_rect(), all, say("list.search"), func(id: String) -> void:
			if id == "":
				new_one.call()
			else:
				put_in.call(id)))
	made.add_child(more)
	return made


func small_cross(press: Callable) -> Button:
	var made: Button = parts.button("", press, "cross", say("menu.remove"))
	made.custom_minimum_size = Vector2(24, 27)
	made.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	made.get_meta("sign").colour = look.FAINT
	made.get_meta("sign").scale = Vector2(0.7, 0.7)
	made.get_meta("sign").pivot_offset = Vector2(9, 9)
	return made


# --- What the player picks -----------------------------------------------------------------------

func _choices(id: String) -> void:
	_all.add_child(look.heading(say("seat.picks")))
	_all.add_child(look.paragraph(say("seat.picks_about"), 4, 13, look.FAINT))
	var limits: Dictionary = mission.words.get("limits", {})
	var mine: Array = mission.choices().filter(func(c: Dictionary) -> bool: return "seats." + c.seat == id)
	for one in mine:
		_choice(id, one, int(limits.get("answers_in_choice", 6)))
	var more: Button = parts.button(say("seat.first_choice" if mine.is_empty() else "seat.add_choice"), _new_choice.bind(id), "plus")
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.disabled = mine.size() >= int(limits.get("choices_in_role", 3))
	_all.add_child(more)


func _choice(id: String, one: Dictionary, most: int) -> void:
	var box := PanelContainer.new()
	var style: StyleBoxFlat = look.box(Color(1, 1, 1, 0.035), 14, 12)
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = Color(1, 1, 1, 0.1)
	box.add_theme_stylebox_override("panel", style)
	_all.add_child(box)
	var all: VBoxContainer = look.column(8)
	box.add_child(all)
	var spot: String = "choices.%s" % one.key
	var head: HBoxContainer = look.row(6)
	var name: LineEdit = parts.field(one.name, _named.bind(id, spot + ".name"), "", 48)
	name.add_theme_font_override("font", look.font(600))
	head.add_child(name)
	head.add_child(parts.button("", mission.remove_choice.bind(id, one.key), "trash", say("menu.remove")))
	all.add_child(head)
	var value: Variant = mission.entry("values." + one.value)
	var usual: Variant = value.get("start") if value != null else null
	for word in one.of.keys().slice(0, 20):
		var answer: Variant = one.of[word]
		var row: HBoxContainer = look.row(6)
		var is_usual: bool = parts.same(usual, word)
		var first: Button = parts.button("", func() -> void: mission.change("values." + one.value, {"start": word}), "good" if is_usual else "open", say("seat.usual"))
		first.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		first.get_meta("sign").colour = look.GOOD if is_usual else look.FAINT
		first.disabled = value == null
		row.add_child(first)
		var called: LineEdit = parts.field(mission._called(answer, str(word)), _named.bind(id, "%s.of.%s.name" % [spot, word]), "", 48)
		called.size_flags_stretch_ratio = 0.7
		row.add_child(called)
		row.add_child(parts.field(mission.read(answer.about) if answer is Dictionary and answer.get("about") is String else "", func(text: String) -> void:
			mission.put_in(id, "%s.of.%s.about" % [spot, word], text if text.strip_edges() != "" else null), say("seat.answer_about"), 300))
		var gone: Button = parts.button("", mission.remove_answer.bind(id, one.key, str(word)), "cross", say("menu.remove"))
		gone.disabled = one.of.size() <= 2
		row.add_child(gone)
		all.add_child(row)
		var there: Array = mission.comes_with(one.value, str(word))
		var under: HBoxContainer = look.row(8)
		var label: Label = look.label(say("seat.comes"), 13, look.FAINT)
		label.custom_minimum_size.x = 118
		if _all.custom_minimum_size.x < 520.0:
			label.custom_minimum_size.x = 60
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		under.add_child(label)
		var groups := chips(there, func(g: String) -> void:
			mission.set_picked_for(g, one.value, mission.picked_for(mission.entry(g), one.value).filter(func(w: Variant) -> bool: return not parts.same(w, word))),
			say("seat.add_group"), mission.ids("groups").filter(func(g: String) -> bool: return not g in there), func(g: String) -> void:
			mission.set_picked_for(g, one.value, mission.picked_for(mission.entry(g), one.value) + [word]),
			_new_with_answer.bind(id, one.value, word, label))
		groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		under.add_child(groups)
		all.add_child(under)
	var more: Button = parts.button(say("seat.add_answer"), func() -> void:
		sheet.window.ask_for_text(say("seat.ask_answer"), "", say("ok"), func(text: String) -> void: mission.add_answer(id, one.key, text.left(48))), "plus")
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.disabled = one.of.size() >= most
	all.add_child(more)


# What an answer brings along mostly isn't on the map yet: which unit, then a click there, and back to the role.
func _new_with_answer(id: String, value: String, word: Variant, beside: Control) -> void:
	sheet.window.quick.new_group(beside.get_global_rect(), false, func(_made: String) -> void: sheet.window.choose_thing.call_deferred(id), id, {"with": {value: word}})


# A name can't be empty. Then the one before comes back.
func _named(text: String, id: String, spot: String) -> void:
	if text.strip_edges() != "":
		mission.put_in(id, spot, text.strip_edges())
	else:
		fill.call_deferred()


## Three short questions, so that a choice is never half there: what it is about, and its first two answers.
func _new_choice(id: String) -> void:
	var window: CanvasLayer = sheet.window
	window.ask_for_text(say("seat.ask_choice"), "", say("next_question"), func(called: String) -> void:
		window.ask_for_text(say("seat.ask_first"), "", say("next_question"), func(first: String) -> void:
			window.ask_for_text(say("seat.ask_second"), "", say("ok"), func(second: String) -> void:
				if mission.entry(id) != null and mission.add_choice(id, called.left(48), [first.left(48), second.left(48)]) == "":
					sheet.desk.tell(sheet.desk.edits.why))))
