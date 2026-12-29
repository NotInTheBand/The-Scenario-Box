extends CanvasLayer
## What a scenario adds while the game's own pause menu is open: a bar above it, and behind the bar what was said so far
## and the goals. The game's menu fills the middle of the window, so the bar stays at the top edge.

signal again
signal fresh       # the same, on a map that is built anew
signal leave
## `new`: beside the saves there are, not in the place of the last one.
signal save(new: bool)
signal options
signal eye                    # who has Gods Eye View in this match

## Above the game's pause menu, below the pages that open from it.
const LAYER := 47
const TOP := 14
const LOWEST := 40.0        # a button that ends further down than this isn't worth going below

var look: RefCounted
## `title`, `time` (battle time), `goals`: [{text, state, optional}], `said`: [{time, name, text, colour}],
## `alone`: only then this player may start over or leave from here. `testing`: it was started from the editor, so that is where it leads back.
## `new_map`: "loaded" or "down" if whoever starts over gets a new map in any case, because this battle was loaded or something the story needs was destroyed. Or "".
## `may_save`: this battle can be saved now. `saved`: the battle time of the save that would be replaced, or -1.
## `full`: there is no room for another save.
var told := {}
## Where something lies above the bar that isn't ours: a Rect2, without a size if there is nothing.
var in_the_way := Callable()

var _root: Control
var _bar: HBoxContainer
var _sheet: Control
var _close: Button
var _just_saved := false      # in this pause, so nothing has happened since
var _keys := false          # F6 brought the keys here, until it or Escape gives them back to the game's menu
var _had: WeakRef           # what had the focus before


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var pane: PanelContainer = look.pane(9, look.ACCENT)
	pane.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pane.offset_top = TOP
	pane.minimum_size_changed.connect(_make_way)
	_root.add_child(pane)
	_bar = look.row(10)
	pane.add_child(_bar)
	_fill_bar()
	_make_way()
	# The game's own options, open under this bar, can make the window smaller.
	get_viewport().size_changed.connect(func() -> void:
		if not _buttons().is_empty():      # it says that it's saving, and an answer follows
			_fill_bar()
		_make_way())


func _fill_bar() -> void:
	_empty(_bar)
	_bar.add_theme_constant_override("separation", 10)
	var name: Label = look.label("%s  ·  %s" % [told.title, look.clock(told.time)], 15, look.INK, 600) if not _just_saved \
		else look.label(look.say("pause.saved", {time = look.clock(told.saved)}), 15, look.GOOD, 600)
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.custom_minimum_size.x = minf(name.get_minimum_size().x + 200.0, 360.0) * look.big
	_bar.add_child(look.gap(0, 8))
	_bar.add_child(name)
	_button("pause.told", open)
	if told.get("may_save", false):
		if told.get("saved", -1.0) >= 0.0 and not _just_saved:
			if told.get("full", false):
				_button("pause.save", _ask.bind("pause.replace", look.say("pause.save_full", {time = look.clock(told.saved)}), _save.bind(false)))
			else:
				_button("pause.save", _ask.bind("pause.save_new", look.say("pause.save_where", {time = look.clock(told.saved)}), _save.bind(true), "pause.replace", _save.bind(false)))
		else:
			_button("pause.save", _save.bind(not _just_saved))
	if told.get("eye", false):
		_button("together.eye.title", func() -> void: eye.emit())
	_button("page.options", func() -> void: options.emit())
	if told.alone:
		_button("pause.again", _ask.bind("pause.again", look.say("pause.again_" + told.new_map), again.emit) if told.get("new_map", "") != "" else _ask.bind("pause.again", look.say("pause.again_ground"), again.emit, "pause.again_fresh", fresh.emit))
		_button("testing.back" if told.get("testing", false) else "pause.leave", _ask.bind("pause.leave_yes", look.say(_leave_question()), leave.emit))
	_fit(name, true)


# In a small window the buttons get narrower first, then the words give way, then a name goes, and at last
# the buttons get smaller letters. Never does a button go.
func _fit(words: Label, may_go := false) -> void:
	if _over() > 0.0:
		for b in _buttons():
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				var box: StyleBox = b.get_theme_stylebox(state).duplicate()
				box.content_margin_left = 9
				box.content_margin_right = 9
				b.add_theme_stylebox_override(state, box)
		_bar.add_theme_constant_override("separation", 6)
	words.custom_minimum_size.x = maxf(60.0, words.custom_minimum_size.x - maxf(0.0, _over()))
	if may_go and _over() > 0.0:
		words.hide()
	var size: int = look.px(15)
	while _over() > 0.0 and size > 11:
		size -= 1
		for b in _buttons():
			b.add_theme_font_size_override("font_size", size)


func _over() -> float:
	return _bar.get_parent().get_combined_minimum_size().x + 24.0 - get_viewport().get_visible_rect().size.x


# DefiladeSE's button lies above everything, and the player can move it. The bar goes aside for it, as far as the window has room,
# and otherwise a little way down. Not further, because the game's menu begins there.
func _make_way() -> void:
	var pane: Control = _bar.get_parent()
	var size_ := pane.get_combined_minimum_size()
	var wide := get_viewport().get_visible_rect().size.x
	var from := (wide - size_.x) * 0.5
	var room := maxf(from - 12.0, 0.0)
	var button: Rect2 = in_the_way.call() if in_the_way.is_valid() else Rect2()
	var aside := 0.0
	if button.has_area() and button.intersects(Rect2(from - 8.0, TOP, size_.x + 16.0, size_.y)):
		aside = button.end.x + 8.0 - from if button.get_center().x < wide * 0.5 else button.position.x - 8.0 - size_.x - from
	pane.offset_left = clampf(aside, -room, room)
	pane.offset_right = pane.offset_left
	var top := float(TOP)
	if button.has_area() and button.end.y <= LOWEST and button.intersects(Rect2(from + pane.offset_left, TOP, size_.x, size_.y)):
		top = button.end.y + 6.0
	pane.offset_top = top
	pane.offset_bottom = top + size_.y


func _leave_question() -> String:
	return "pause.leave_unsaved" if told.get("may_save", false) and not _just_saved else "pause.leave_sure"


func _save(new: bool) -> void:
	_say(look.say("pause.saving"), look.SOFT)
	save.emit(new)


## What came of saving. `time`: of the save there is now, or -1.
func answer(good: bool, time: float, what: String) -> void:
	_just_saved = good
	told.saved = time
	_fill_bar()
	if not good:
		_say(what, look.WARN)
		_button("pause.close", _fill_bar)


func _say(text: String, colour: Color) -> void:
	_empty(_bar)
	var words: Label = look.label(text, 15, colour, 600)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.custom_minimum_size.x = minf(look.font(600).get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(15)).x + 2.0, 900.0)
	_bar.add_child(look.gap(0, 8))
	_bar.add_child(words)


# "Keep playing" lies where the last button was, so a double click does no harm.
func _ask(yes: String, question: String, does: Callable, other := "", does_other := Callable()) -> void:
	_say(question, look.WARN)
	_button(yes, func() -> void:
		_empty(_bar)
		does.call())
	if other != "":
		_button(other, func() -> void:
			_empty(_bar)
			does_other.call())
	_button("pause.replace_not" if yes == "pause.replace" else "pause.play_on", _fill_bar)
	_fit(_bar.get_child(1))


# The keys belong to the game's menu, so nothing in the bar takes the focus from it, except after F6.
func _button(key: String, does: Callable) -> void:
	var made: Button = look.button(look.say(key))
	made.focus_mode = Control.FOCUS_ALL if _keys else Control.FOCUS_NONE
	made.set_meta("key", key)
	made.pressed.connect(does)
	_bar.add_child(made)
	if _keys and _buttons().size() == 1:
		made.grab_focus.call_deferred()


func _buttons() -> Array:
	return _bar.get_children().filter(func(c: Node) -> bool: return c is Button)


func _take_keys(yes: bool) -> void:
	if yes == _keys or yes and _buttons().is_empty():
		return
	_keys = yes
	if yes:
		_had = weakref(get_viewport().gui_get_focus_owner())
	for b in _buttons():
		b.focus_mode = Control.FOCUS_ALL if yes else Control.FOCUS_NONE
	if yes:
		_buttons()[0].grab_focus()
	elif _had.get_ref() != null and _had.get_ref().is_visible_in_tree():
		_had.get_ref().grab_focus()


func _bar_key(event: InputEventKey) -> void:
	if event.pressed and event.keycode == KEY_F6 and not event.echo:
		_take_keys(not _keys)
	elif not _keys or event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return
	elif event.pressed:
		var all := _buttons()
		var at := all.find_custom(func(b: Button) -> bool: return b.has_focus())
		match event.keycode:
			KEY_ESCAPE:
				_take_keys(false)
			KEY_LEFT, KEY_RIGHT, KEY_TAB when not all.is_empty():
				all[wrapi(at + (-1 if event.keycode == KEY_LEFT or event.shift_pressed else 1), 0, all.size())].grab_focus()
	get_viewport().set_input_as_handled()


func _empty(what: Control) -> void:
	for child in what.get_children():
		what.remove_child(child)
		child.queue_free()


func is_sheet_open() -> bool:
	return _sheet != null


func open() -> void:
	if _sheet != null:
		return
	_bar.get_parent().hide()
	_sheet = Control.new()
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_sheet)
	var dim: ColorRect = look.shade()
	_sheet.add_child(dim)
	var pane: PanelContainer = look.pane(32, look.ACCENT)
	pane.set_anchors_preset(Control.PRESET_VCENTER_WIDE)
	pane.anchor_left = 0.5
	pane.anchor_right = 0.5
	pane.offset_left = -520
	pane.offset_right = 520
	pane.offset_top = 70
	pane.offset_bottom = -70
	pane.anchor_top = 0.0
	pane.anchor_bottom = 1.0
	_sheet.add_child(pane)
	var all: VBoxContainer = look.column()
	pane.add_child(all)
	var name: Label = look.heading("%s  ·  %s" % [told.title, look.clock(told.time)], look.ACCENT)
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	all.add_child(name)
	all.add_child(look.gap(22))
	var halves: HBoxContainer = look.row(48)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(halves)
	_goals(_part(halves, "goals.title", 340))
	var said: ScrollContainer = _part(halves, "pause.said", 0)
	_said(said)
	all.add_child(look.gap(22))
	_close = look.button(look.say("pause.close"), true)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_close.pressed.connect(close)
	all.add_child(_close)
	_close.grab_focus.call_deferred()
	# What was said last is what somebody missed.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(said) and not told.said.is_empty():
		said.scroll_vertical = int(said.get_v_scroll_bar().max_value)


func close() -> void:
	if _sheet != null:
		_sheet.queue_free()
		_sheet = null
		_bar.get_parent().show()
		if _keys:
			_buttons()[0].grab_focus.call_deferred()


func _part(into: Control, key: String, wide: float) -> ScrollContainer:
	var both: VBoxContainer = look.column(12)
	both.custom_minimum_size.x = wide
	if wide == 0.0:
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(both)
	both.add_child(look.heading(look.say(key)))
	var scroll: ScrollContainer = look.scroll()
	both.add_child(scroll)
	return scroll


func _goals(into: ScrollContainer) -> void:
	var list: VBoxContainer = look.column(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(list)
	if told.goals.is_empty():
		list.add_child(look.label(look.say("pause.no_goals"), 15, look.FAINT))
	for goal in look.main_first(told.goals):
		var row: HBoxContainer = look.row(12)
		row.add_child(look.mark(goal.state, {done = look.GOOD, failed = look.THEIRS}.get(goal.state, look.GOLD), 18))
		var both: VBoxContainer = look.column(1)
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(look.paragraph(goal.text, 4, 16, look.INK if goal.state == "open" else look.SOFT))
		if goal.get("optional", false):
			both.add_child(look.label(look.say("goals.extra"), 13, look.FAINT))
		row.add_child(both)
		list.add_child(row)


func _said(into: ScrollContainer) -> void:
	var list: VBoxContainer = look.column(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(list)
	# The briefing first: it is where the task was explained, and nobody can go back to it.
	var before: Array = told.get("briefing", [])
	if before.is_empty() and told.said.is_empty():
		list.add_child(look.label(look.say("pause.nothing_said"), 15, look.FAINT))
	for line in before + told.said:
		var row: HBoxContainer = look.row(14)
		if line.has("time") and not before.is_empty() and is_same(line, told.said[0]):
			list.add_child(look.rule())
		var when: Label = look.label(look.clock(line.time) if line.has("time") else "", 14, look.FAINT)
		when.custom_minimum_size.x = 44
		when.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(when)
		var both: VBoxContainer = look.column(1)
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(look.label(line.name, 13, line.colour, 640))
		both.add_child(look.paragraph(line.text, 40, 16))
		row.add_child(both)
		list.add_child(row)


# While the sheet is open, Escape closes only the sheet, and no key reaches the menu behind it.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey or get_parent().get("_options") != null:
		return
	if _sheet == null:
		return _bar_key(event)
	if event.pressed:
		match event.keycode:
			KEY_ESCAPE:
				close()
			KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN:
				var far := 60 if event.keycode in [KEY_UP, KEY_DOWN] else 400
				for scroll in _sheet.find_children("*", "ScrollContainer", true, false):
					scroll.scroll_vertical += far if event.keycode in [KEY_DOWN, KEY_PAGEDOWN] else -far
	if is_inside_tree() and not event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()


func _unhandled_key_input(_event: InputEvent) -> void:
	if _sheet != null:
		get_viewport().set_input_as_handled()
