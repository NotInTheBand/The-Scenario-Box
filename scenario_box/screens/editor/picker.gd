extends Control
## Choosing a map: settings on the left, the map as it will be on the right, the ones seen before below it.
## The game makes the maps. This only asks (`ask`) and shows what comes back.

signal ask(message: Dictionary)
signal taken(code: String, survey: Dictionary)
signal closed

const FEW := 7               # choices that stand side by side
const MOST_SEEN := 12

var look: RefCounted
var parts: RefCounted
var desk: RefCounted
var view_script: GDScript
var symbols: RefCounted
## Is there already something drawn that belongs to the map before?
var has_things := false

var rows := []
var chosen := {}
var seen := []             # [{code, survey}]
var at := -1

var _asked := 0
var _waiting := false
var _settings: VBoxContainer
var _view: Control
var _strip: HBoxContainer
var _code: LineEdit
var _note: Label
var _facts: Label
var _use: Button
var _roll: Button
var _cover: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = parts.PANEL
	back.set_anchors_preset(PRESET_FULL_RECT)
	add_child(back)
	var halves: HBoxContainer = look.row(0)
	halves.set_anchors_preset(PRESET_FULL_RECT)
	add_child(halves)

	var left: PanelContainer = parts.sheet("right")
	left.custom_minimum_size.x = 380
	halves.add_child(left)
	var all: VBoxContainer = look.column(0)
	left.add_child(parts.padded(all, 24, 22))
	all.add_child(look.label(desk.say("pick.title"), 26, look.INK, 660))
	all.add_child(look.gap(6))
	all.add_child(look.paragraph(desk.say("pick.about"), 4, 14, look.SOFT))
	all.add_child(look.gap(18))
	_settings = look.column(14)
	all.add_child(parts.scroll(_settings))
	all.add_child(look.gap(14))
	_roll = parts.button(desk.say("pick.roll"), roll)
	_roll.custom_minimum_size.y = 40
	_roll.alignment = HORIZONTAL_ALIGNMENT_CENTER
	all.add_child(_roll)
	all.add_child(look.gap(18))
	all.add_child(look.heading(desk.say("pick.code")))
	all.add_child(look.gap(6))
	var line: HBoxContainer = look.row(6)
	_code = parts.field("", Callable(), desk.say("pick.code_hint"), 60)
	_code.text_submitted.connect(func(_t: String) -> void: look_up())
	line.add_child(_code)
	line.add_child(parts.button(desk.say("pick.look_up"), look_up))
	all.add_child(line)

	var right: VBoxContainer = look.column(0)
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	halves.add_child(right)
	var stage := Control.new()
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(stage)
	_view = view_script.new()
	_view.look = look
	_view.symbols = symbols
	_view.map_data = desk.map_data
	_view.set_anchors_preset(PRESET_FULL_RECT)
	_view.things = _land_of_shown
	_view.names_of = func(id: String) -> String: return _name_of(id)
	_view.gui_input.connect(_view_input)
	stage.add_child(_view)
	_cover = ColorRect.new()
	_cover.color = Color(parts.DEEP, 0.72)
	_cover.set_anchors_preset(PRESET_FULL_RECT)
	_cover.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(_cover)
	_note = look.paragraph("", 4, 16, look.INK, 520)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.set_anchors_preset(PRESET_FULL_RECT)
	_note.offset_left = 120
	_note.offset_right = -120
	_cover.add_child(_note)

	var foot: PanelContainer = parts.sheet("top")
	right.add_child(foot)
	var under: HBoxContainer = look.row(14)
	foot.add_child(parts.padded(under, 18, 12))
	_strip = look.row(8)
	var strip_box := ScrollContainer.new()
	strip_box.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_box.size_flags_horizontal = SIZE_EXPAND_FILL
	strip_box.custom_minimum_size.y = 88
	strip_box.add_child(_strip)
	under.add_child(strip_box)
	var last: VBoxContainer = look.column(8)
	last.custom_minimum_size.x = 330
	last.alignment = BoxContainer.ALIGNMENT_CENTER
	under.add_child(last)
	_facts = look.paragraph("", 2, 13, look.SOFT)
	last.add_child(_facts)
	var buttons: HBoxContainer = look.row(8)
	last.add_child(buttons)
	buttons.add_child(parts.button(desk.say("pick.cancel"), func() -> void: closed.emit()))
	_use = parts.main_button(desk.say("pick.use"), _take)
	_use.size_flags_horizontal = SIZE_EXPAND_FILL
	buttons.add_child(_use)
	_wait(desk.say("pick.asking"))
	ask.emit({"m": "settings"})


# --- What comes back -----------------------------------------------------------------------------

func hear(message: Dictionary) -> void:
	match message.get("m"):
		"settings":
			_take_rows(message.get("rows", []))
			if seen.is_empty():
				roll()
		"rolled":
			if int(message.get("ask", 0)) == _asked:
				_waiting = false
				add(str(message.code), message.survey)
		"problem":
			if int(message.get("ask", _asked)) == _asked:
				_waiting = false
				_wait(str(message.get("text", "")))
				_roll.disabled = false


# How much fits depends on the other settings, so the rows come anew after each change. What was chosen stays
# if it still fits.
func _take_rows(now: Array) -> void:
	var before := chosen.duplicate()
	for row in now:
		var values: Array = row.get("choices", []).map(func(c: Dictionary) -> Variant: return c.value)
		if not values.any(func(v: Variant) -> bool: return parts.same(v, chosen.get(row.name))):
			var number: bool = chosen.get(row.name) is int or chosen.get(row.name) is float
			chosen[row.name] = values[-1] if number and not values.is_empty() else row.get("usual")
	if rows != now or before != chosen:
		rows = now
		_fill_settings()


func _choose(value: Variant, row: String) -> void:
	chosen[row] = value
	ask.emit({"m": "settings", "settings": chosen.duplicate()})


func add(code: String, survey: Dictionary) -> void:
	for i in seen.size():
		if seen[i].code == code:
			show_one(i)
			return
	seen.append({"code": code, "survey": survey})
	if seen.size() > MOST_SEEN:
		seen.remove_at(0)
	show_one(seen.size() - 1)


func show_one(i: int) -> void:
	at = i
	_roll.disabled = false
	_cover.visible = false
	var one: Dictionary = seen[i]
	_code.text = one.code
	_view.survey = one.survey
	_view.half = float(one.survey.get("half", 0.0))
	_view.fit(_view.whole(), 24.0)
	var wrong: Array = one.survey.get("problems", []).map(func(p: Variant) -> String: return str(p.get("text", "")) if p is Dictionary else str(p))
	var land: Dictionary = one.survey.get("country", {})
	_facts.text = look.plain(" ".join(wrong) if not wrong.is_empty() else desk.say("pick.facts", {
		"km": "%.1f" % (_view.half * 2.0 / 1000.0), "towns": land.get("towns", {}).size(),
		"houses": one.survey.get("houses", []).size(), "bridges": one.survey.get("bridges", []).size()}))
	_facts.add_theme_color_override("font_color", look.WARN if not wrong.is_empty() else look.SOFT)
	_use.disabled = false
	_fill_strip()


func _wait(text: String) -> void:
	_cover.visible = true
	_note.text = look.plain(text)
	_use.disabled = true


func roll() -> void:
	_send({"settings": chosen.duplicate()})


## A typed code may stand for another map than people expect, so the game says which one it really gives.
func look_up() -> void:
	var code := _code.text.strip_edges().to_upper()
	if code != "":
		_send({"settings": chosen.duplicate(), "code": code})


func _send(what: Dictionary) -> void:
	_asked += 1
	_waiting = true
	_roll.disabled = true
	_wait(desk.say("pick.rolling"))
	what.merge({"m": "roll", "ask": _asked})
	ask.emit(what)


func _take() -> void:
	if at >= 0 and not _use.disabled:
		taken.emit(seen[at].code, seen[at].survey)


# --- What is shown -------------------------------------------------------------------------------

func _fill_settings() -> void:
	parts.clear(_settings)
	for row in rows:
		var one: VBoxContainer = look.column(6)
		one.add_child(look.heading(str(row.get("text", row.name))))
		var choices: Array = row.get("choices", []).map(func(c: Dictionary) -> Array: return [c.value, str(c.text)])
		var made: Control = (parts.choice if choices.size() <= FEW else parts.chooser).call(choices, chosen.get(row.name), _choose.bind(row.name))
		made.size_flags_horizontal = SIZE_FILL if choices.size() <= FEW else SIZE_SHRINK_BEGIN
		one.add_child(made)
		_settings.add_child(one)
	if has_things:
		_settings.add_child(look.gap(4))
		_settings.add_child(look.paragraph(desk.say("pick.has_things"), 5, 13, look.WARN))


func _fill_strip() -> void:
	parts.clear(_strip)
	for i in seen.size():
		var small := Button.new()
		small.custom_minimum_size = Vector2(84, 84)
		small.focus_mode = FOCUS_NONE
		small.tooltip_text = seen[i].code
		var view: Control = view_script.new()
		view.look = look
		view.symbols = symbols
		view.map_data = desk.map_data
		view.plain = true
		view.survey = {"code": seen[i].code}
		view.half = float(seen[i].survey.get("half", 0.0))
		view.things = _land_of.bind(i)
		view.mouse_filter = MOUSE_FILTER_IGNORE
		view.set_anchors_preset(PRESET_FULL_RECT)
		small.add_child(view)
		view.resized.connect(func() -> void: view.fit(view.whole(), 0.0))
		var ring := Panel.new()
		ring.set_anchors_preset(PRESET_FULL_RECT)
		ring.mouse_filter = MOUSE_FILTER_IGNORE
		var box: StyleBoxFlat = look.box(Color.TRANSPARENT)
		box.set_border_width_all(2 if i == at else 1)
		box.border_color = look.ACCENT if i == at else parts.EDGE
		ring.add_theme_stylebox_override("panel", box)
		small.add_child(ring)
		small.pressed.connect(show_one.bind(i))
		_strip.add_child(small)


func _land_of_shown() -> Array:
	return _land_of(at)


func _land_of(i: int) -> Array:
	if i < 0 or i >= seen.size():
		return []
	var out := []
	var land: Dictionary = seen[i].survey.get("country", {})
	for layer in _view.LAND + ["country.starts"]:
		var there: Dictionary = land.get(layer.get_slice(".", 1), {})
		for n in there:
			out.append([layer + "." + n, layer, there[n]])
	return out


func _name_of(id: String) -> String:
	if id.begins_with("country.starts"):
		return desk.say("pick.start")
	var found = seen[at].survey.country.get(id.get_slice(".", 1), {}).get(id.get_slice(".", 2), {})
	return look.plain(found.get("name", ""), 40) if found is Dictionary else ""


func _view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_view.zoom_by(1.18, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_view.zoom_by(1.0 / 1.18, event.position)
	elif event is InputEventMouseMotion and event.button_mask != 0:
		_view.pan(event.relative)
