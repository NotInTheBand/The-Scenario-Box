extends CanvasLayer
## What a player can set about our screens. It opens from the Scenarios page and above the game's pause menu, and every
## change holds at once, also for this sheet itself. Up and Down choose a row, Left and Right change it, Escape closes.

signal closed
signal report

## One row for each setting: its key in settings.gd, and the values in order. The words are in text/en.json:
## "options.<key>", "options.<key>.about", and for each value "options.<key>.<value>", or else "options.percent",
## "options.yes" and "options.no". `hidden` is on what nothing listens to yet.
const ROWS := [
	{"key": "language", "of": ["auto"]},            # and those there are
	{"key": "text_size", "of": [100, 115, 130, 150]},
	{"key": "contrast", "of": [false, true]},
	{"key": "side_shapes", "of": [false, true]},
	{"key": "calm", "of": [false, true]},
	{"key": "pictures", "of": [true, false]},
	{"key": "reading", "of": [100, 150, 200, 300]},
	{"key": "subtitles", "of": [true, false]},
	{"key": "voices", "of": [0, 25, 50, 75, 100]},
	{"key": "noises", "of": [0, 20, 40, 60, 80, 100]},
	{"key": "music", "of": [0, 25, 50, 70, 100]},
	{"key": "sounds", "of": [0, 25, 50, 80, 100]},
	{"key": "hear_from", "of": [true, false]},
	{"key": "signals", "of": [0, 25, 50, 75, 100]},
	{"key": "together", "of": [true, false]},
	{"key": "eye_key", "of": ["auto", "F5", "F7", "F10", "Insert", "Home"]},
	{"key": "eye_fewer", "of": [false, true]},
	{"key": "two_programs", "of": [false, true]},   # only with the switch in online/way_switch.gd
]

const LOUDNESS := ["voices", "noises", "music", "sounds", "signals"]

var look: RefCounted
var settings: RefCounted
var two_programs := false         # there is something to choose about the second program
var by_radio := false             # Radio plays everything, so how loud it is stands there and nowhere else

const EDGE := 40                  # above and below the sheet
const BESIDE := 460.0             # values wider than this stand below their words

var _middle: MarginContainer
var _scroll: ScrollContainer      # around the rows, for large text and long words
var _all: VBoxContainer           # the rows in it
var _rows := []                   # for each row its buttons
var _close: Button


func _ready() -> void:
	layer = 54
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(look.shade(look.SHEET))
	_middle = MarginContainer.new()
	_middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["top", "bottom"]:
		_middle.add_theme_constant_override("margin_" + side, EDGE)
	add_child(_middle)
	get_viewport().size_changed.connect(_fit)
	fill()


## Builds the sheet anew. `at` is the key of the row that gets the focus, "" for the first.
func fill(at := "") -> void:
	for child in _middle.get_children():
		_middle.remove_child(child)
		child.queue_free()
	_rows = []
	var pane: PanelContainer = look.pane(36, look.ACCENT, Color(look.GLASS, 1.0))
	pane.custom_minimum_size.x = 860
	pane.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pane.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_middle.add_child(pane)
	var all: VBoxContainer = look.column(18)
	pane.add_child(all)
	all.add_child(look.label(look.say("options.title"), 28, look.INK, 700))
	_scroll = look.scroll()
	all.add_child(_scroll)
	_all = look.column(18)
	_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_all.minimum_size_changed.connect(func() -> void: _fit.call_deferred())
	_scroll.add_child(_all)
	for row in ROWS:
		if row.key == "two_programs" and not two_programs:
			continue
		if row.key == "language":
			# Nothing to choose as long as there is only one.
			if look.language != null and look.language.all().size() > 1:
				_all.add_child(_row({"key": "language", "of": ["auto"] + look.language.all().keys()}))
		elif by_radio and row.key in LOUDNESS:
			if row.key == LOUDNESS[0]:
				var both: VBoxContainer = look.column(2)
				both.add_child(look.label(look.say("options.loudness"), 18, look.INK, 600))
				both.add_child(look.paragraph(look.say("options.loudness.by_radio"), 3, 14, look.FAINT, 760))
				_all.add_child(both)
		elif not row.get("hidden", false):
			_all.add_child(_row(row))
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	_close = look.button(look.say("options.close"), true)
	_close.pressed.connect(func() -> void: closed.emit())
	foot.add_child(_close)
	var keys: Label = look.paragraph(look.say("options.keys"), 2, 13, look.FAINT, 500)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(keys)
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var copy: Button = look.button(look.say("care.copy"))
	copy.tooltip_text = look.say("care.copy.about")
	copy.pressed.connect(func() -> void:
		report.emit()
		copy.text = look.say("care.copied").to_upper())
	foot.add_child(copy)
	foot.move_child(copy, 0)
	foot.move_child(_close, -1)          # where the main button is on every page
	_rows.append([_close])
	var first := 0
	for i in _rows.size() - 1:
		if _rows[i][0].get_meta("key") == at:
			first = i
	_fit()
	_go_to.call_deferred(first)


# As high as the rows need, but never higher than the window.
func _fit() -> void:
	if not is_inside_tree() or not is_instance_valid(_scroll):
		return
	var pane: Control = _middle.get_child(0)
	var rest := pane.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var room := get_viewport().get_visible_rect().size.y - 2 * EDGE - rest
	_scroll.custom_minimum_size.y = maxf(80.0, minf(_all.get_combined_minimum_size().y, room))


func _row(row: Dictionary) -> Control:
	var both := BoxContainer.new()
	both.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words: VBoxContainer = look.column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(look.paragraph(look.say("options." + row.key), 2, 17, look.INK, 600))
	words.add_child(look.paragraph(look.say("options.%s.about" % row.key), 4, 14, look.SOFT))
	both.add_child(words)
	var values: Container = look.flow()
	values.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	both.add_child(values)
	var buttons := []
	for value in row.of:
		var on: bool = settings.value(row.key) == value
		var made: Button = look.chip(_name_of(row.key, value), on)
		made.set_meta("key", row.key)
		made.set_meta("value", value)
		made.set_meta("on", on)
		made.pressed.connect(_put.bind(row.key, value))
		values.add_child(made)
		buttons.append(made)
	_rows.append(buttons)
	both.ready.connect(_stand.bind(both, values, buttons))
	return both


# Side by side as long as the words keep enough room.
func _stand(both: BoxContainer, values: Control, buttons: Array) -> void:
	var wide := 6.0 * (buttons.size() - 1)
	for b: Button in buttons:
		wide += ceilf(b.get_combined_minimum_size().x)
	both.vertical = wide > BESIDE
	both.add_theme_constant_override("separation", 8 if both.vertical else 28)
	if not both.vertical:
		values.custom_minimum_size.x = wide


func _name_of(key: String, value) -> String:
	if key == "language" and value != "auto":
		return look.plain(look.language.all().get(value, value), 30)
	var own := "options.%s.%s" % [key, value]
	if look.words.has(own):
		return look.say(own)
	return look.say("options.yes" if value else "options.no") if value is bool else look.say("options.percent", {"count": value})


func _put(key: String, value) -> void:
	settings.put(key, value)
	fill(key)


# To the value that holds in this row, or to its first button.
func _go_to(row: int) -> void:
	if row >= 0 and row < _rows.size() and is_inside_tree():
		var on: Array = _rows[row].filter(func(b: Button) -> bool: return b.get_meta("on", false))
		(on[0] if not on.is_empty() else _rows[row][0]).grab_focus()
		if _scroll.is_ancestor_of(_rows[row][0]):
			_scroll.ensure_control_visible(_rows[row][0].get_parent().get_parent())      # with its words, too


func _row_with_focus() -> int:
	for i in _rows.size():
		if _rows[i].any(func(b: Button) -> bool: return b.has_focus()):
			return i
	return 0


# Whatever lies behind listens for keys of its own, and none of them may reach it.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var at := _row_with_focus()
	if event.pressed:
		match event.keycode:
			KEY_ESCAPE:
				closed.emit()
			KEY_UP:
				_go_to(wrapi(at - 1, 0, _rows.size()))
			KEY_DOWN:
				_go_to(wrapi(at + 1, 0, _rows.size()))
			KEY_LEFT, KEY_RIGHT:
				_change(at, 1 if event.keycode == KEY_RIGHT else -1)
	if is_inside_tree() and not event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_TAB]:
		get_viewport().set_input_as_handled()


func _change(row: int, by: int) -> void:
	var buttons: Array = _rows[row]
	for i in buttons.size():
		if buttons[i].get_meta("on", false) and i + by >= 0 and i + by < buttons.size():
			return _put(buttons[i + by].get_meta("key"), buttons[i + by].get_meta("value"))


# What the focused button didn't use.
func _unhandled_key_input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
