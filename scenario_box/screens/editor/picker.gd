extends Control
## Choosing a map: settings on the left, the map as it will be on the right, the ones seen before below it.
## The game makes the maps. This only asks (`ask`) and shows what comes back.

signal ask(message: Dictionary)
signal taken(code: String, survey: Dictionary)
signal closed
## A map is there, and this button takes it.
signal ready_to_take(button: Button)

const FEW := 7               # choices that stand side by side
const MOST_SEEN := 24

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
var is_own := false        # the open mission's land was made here, so another season leaves it as it is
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
var _good: HFlowContainer
var _ring: Control
var _around := {}          # what the ring lies around: {"at", "reach"}
var _wait_roll := -1.0     # seconds until a changed setting is tried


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
	if has_things:                      # below the settings and not among them, where it would have to be scrolled to
		all.add_child(look.paragraph(desk.say("pick.has_things_own" if is_own else "pick.has_things"), 4, 13, look.WARN))
		all.add_child(look.gap(10))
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
	_good = HFlowContainer.new()
	_good.add_theme_constant_override("h_separation", 6)
	_good.add_theme_constant_override("v_separation", 6)
	_good.custom_minimum_size.y = look.px(32)
	right.add_child(parts.padded(_good, 18, 10))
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
	_view.resized.connect(func() -> void:          # the window finds its layout only after the first map is shown
		if at >= 0 and at < seen.size():
			_look_at_shown())
	_ring = Control.new()
	_ring.set_anchors_preset(PRESET_FULL_RECT)
	_ring.mouse_filter = MOUSE_FILTER_IGNORE
	_ring.clip_contents = true
	_ring.draw.connect(_draw_ring)
	stage.add_child(_ring)
	_view.camera_moved.connect(_ring.queue_redraw)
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
	strip_box.follow_focus = false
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
	ask.emit({"m": "settings", "settings": chosen.duplicate()} if not chosen.is_empty() else {"m": "settings"})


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
		if not values.any(func(v: Variant) -> bool: return parts.same(v, chosen.get(row.name))) and not _is_typed(row):
			var number: bool = _is_number(chosen.get(row.name)) and not values.is_empty() and _is_number(values[-1]) and not row.has("least")
			chosen[row.name] = values[-1] if number else row.get("usual")
	if rows != now or before != chosen:
		rows = now
		_fill_settings()


static func _is_number(v: Variant) -> bool:
	return v is int or v is float


# A row with `least` and `most` also takes a number that the maker types, such as a size of their own.
func _is_typed(row: Dictionary) -> bool:
	return row.has("least") and _is_number(chosen.get(row.name)) and chosen[row.name] >= row.least and chosen[row.name] <= row.most


func _choose_typed(text: String, row: Dictionary) -> void:
	var metres: int = desk.map_data.metres_from(text)
	if metres > 0:
		_choose(clampi(metres, int(row.least), int(row.most)), row.name)
	else:
		_fill_settings.call_deferred()


func _choose(value: Variant, row: String) -> void:
	chosen[row] = value
	_changed_rows.append(row)
	ask.emit({"m": "settings", "settings": chosen.duplicate()})
	# A map with it follows by itself, once the hand rests. The one before stays below.
	_wait_roll = 0.6
	if rows.any(func(one: Dictionary) -> bool: return one.name == row and one.has("least")):
		_fill_settings.call_deferred()         # what is typed and the advice go with it


func _process(delta: float) -> void:
	if _wait_roll > 0.0 and not _waiting:
		_wait_roll -= delta
		if _wait_roll <= 0.0:
			_roll_after_choice()

var _changed_rows := []


# Land of one's own can keep its shape in another season or light. The game makes new land from a code, so there it can't.
func _roll_after_choice() -> void:
	var only_light: bool = is_own_shown() and _changed_rows.all(func(row: String) -> bool: return row in LIGHT)
	roll(seen[at].survey if only_light else {})

const LIGHT := ["season", "dusk"]


func is_own_shown() -> bool:
	return at >= 0 and at < seen.size() and is_same(seen[at].survey.get("own"), true)


## The maps seen before, with this one in front if it is among them.
func show_again(code: String) -> void:
	for i in seen.size():
		if seen[i].code == code:
			show_one(i)
			return
	if not seen.is_empty():
		show_one(seen.size() - 1)


## The land of the open mission, with what was drawn on it since.
func begin_with(code: String, survey: Dictionary) -> void:
	for i in seen.size():
		if seen[i].code == code:
			seen[i] = {"code": code, "survey": survey}
	add(code, survey)


# The buttons say in which season and light the land that is shown lies.
func _follow_light() -> void:
	var code: String = seen[at].code
	var now := {"season": code.left(1), "dusk": 1 if code.contains("-FD-") else 0}
	var takes: bool = rows.any(func(row: Dictionary) -> bool: return row.name == "season" and row.choices.any(func(c: Dictionary) -> bool: return parts.same(c.value, now.season)))
	if takes and is_own_shown() and (chosen.get("season") != now.season or int(chosen.get("dusk", 0)) != now.dusk):
		chosen.merge(now, true)
		_fill_settings()


func add(code: String, survey: Dictionary) -> void:
	for i in seen.size():
		if seen[i].code == code and seen[i].survey.get("across") == survey.get("across"):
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
	var on_foot: Array = desk.good_for.minutes(_view.half * 2.0)
	_facts.text = look.plain(" ".join(wrong) if not wrong.is_empty() else desk.say("pick.facts", {"least": on_foot[0], "most": on_foot[1],
		"km": "%.1f" % (_view.half * 2.0 / 1000.0), "towns": land.get("towns", {}).size(),
		"houses": one.survey.get("houses", []).size(), "bridges": one.survey.get("bridges", []).size()}))
	_facts.add_theme_color_override("font_color", look.WARN if not wrong.is_empty() else look.SOFT)
	_use.disabled = false
	_changed_rows = []
	_follow_light()
	ready_to_take.emit(_use)
	_fill_good()
	_fill_strip()


func _wait(text: String) -> void:
	_cover.visible = true
	_note.text = look.plain(text)
	_use.disabled = true


func roll(like := {}) -> void:
	_wait_roll = -1.0
	_send({"settings": chosen.duplicate()} if like.is_empty() else {"settings": chosen.duplicate(), "like": like})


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

# The settings come from the part that knows the game, in English.
func _named(text: String) -> String:
	return desk.called("setting." + text.to_lower().replace(" ", "_"), text)


func _fill_settings() -> void:
	parts.clear(_settings)
	for row in rows:
		var one: VBoxContainer = look.column(6)
		one.add_child(look.heading(_named(str(row.get("text", row.name)))))
		var choices: Array = row.get("choices", []).map(func(c: Dictionary) -> Array: return [c.value, _named(str(c.text))])
		var made: Control = (parts.choice if choices.size() <= FEW else parts.chooser).call(choices, chosen.get(row.name), _choose.bind(row.name))
		made.size_flags_horizontal = SIZE_FILL if choices.size() <= FEW else SIZE_SHRINK_BEGIN
		one.add_child(made)
		if row.has("least"):
			var own: LineEdit = parts.field(str(int(chosen[row.name])) if _is_typed(row) else "", _choose_typed.bind(row), desk.say("pick.own_size_hint"), 12)
			one.add_child(parts.pair(desk.say("pick.own_size"), own, "m"))
			var advice: String = desk.size_advice(int(chosen[row.name])) if _is_typed(row) else ""
			if advice != "":
				one.add_child(look.paragraph(advice, 5, 13, look.SOFT))
		_settings.add_child(one)


# What this map is good for. A press shows where.
func _fill_good() -> void:
	parts.clear(_good)
	_around = {}
	_ring.queue_redraw()
	if not seen[at].has("good"):
		seen[at]["good"] = desk.good_for.read(seen[at].survey)
	var all: Array = seen[at].good
	if all.is_empty():
		return
	var word: Label = look.label(desk.say("pick.good_for"), 13, look.FAINT)
	word.size_flags_vertical = SIZE_SHRINK_CENTER
	_good.add_child(word)
	for one: Dictionary in all:
		var key := "pick.good.%s" % one.what
		var tip: String = desk.say(key + (".one" if one.get("count") == 1 else ".tip"), one)
		if one.has("at"):
			_good.add_child(parts.button(desk.say(key), _show_around.bind(one), "", tip))
		else:
			var plain: Label = look.label(desk.say(key), 13, look.INK)
			plain.size_flags_vertical = SIZE_SHRINK_CENTER
			plain.mouse_filter = MOUSE_FILTER_STOP
			plain.tooltip_text = look.plain(tip)
			_good.add_child(plain)


func _show_around(one: Dictionary) -> void:
	_around = {} if _around == one else one
	_look_at_shown()
	_ring.queue_redraw()


# All of the map, or the place that a button above it is about.
func _look_at_shown() -> void:
	_view.fit(_view.whole() if _around.is_empty() else Rect2(_around.at, Vector2.ZERO).grow(maxf(_around.reach * 2.0, 220.0)), 24.0)


func _draw_ring() -> void:
	if not _around.is_empty():
		_ring.draw_arc(_view.to_screen(_around.at), _around.reach * _view.zoom, 0.0, TAU, 72, look.ACCENT, 3.0, true)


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
		if i == at:
			_into_view.call_deferred(small)


func _into_view(small: Control) -> void:
	await get_tree().process_frame
	if is_instance_valid(small) and small.is_inside_tree():
		(_strip.get_parent() as ScrollContainer).ensure_control_visible(small)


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
