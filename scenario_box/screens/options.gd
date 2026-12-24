extends CanvasLayer
## What a player can set about our screens. It opens from the Scenarios page and above the game's pause menu, and every
## change holds at once, also for this sheet itself. Up and Down choose a row, Left and Right change it, Escape closes.

signal closed

## One row for each setting: its key in settings.gd, and the values in order. The words are in text/en.json:
## "options.<key>", "options.<key>.about", and for each value "options.<key>.<value>", or else "options.percent",
## "options.yes" and "options.no". `hidden` is on what nothing listens to yet.
const ROWS := [
	{"key": "text_size", "of": [100, 115, 130, 150]},
	{"key": "contrast", "of": [false, true]},
	{"key": "calm", "of": [false, true]},
	{"key": "reading", "of": [100, 150, 200, 300]},
	{"key": "eye_key", "of": ["auto", "F5", "F6", "F7", "F10", "Insert", "Home"]},
	{"key": "subtitles", "of": [true, false], "hidden": true},
	{"key": "voices", "of": [0, 25, 50, 75, 100], "hidden": true},
	{"key": "music", "of": [0, 25, 50, 70, 100], "hidden": true},
]

const EDGE := 40                  # room above and below the sheet

var look: RefCounted
var settings: RefCounted

var _middle: MarginContainer
var _scroll: ScrollContainer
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
	# Title and Close stay where they are. Only the rows scroll, if the text is large or the window low.
	_scroll = look.scroll()
	all.add_child(_scroll)
	var rows: VBoxContainer = look.column(18)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var room := MarginContainer.new()          # so that the frame around the focus isn't cut off
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		room.add_theme_constant_override("margin_" + side, 4)
	room.add_child(rows)
	_scroll.add_child(room)
	for row in ROWS:
		if not row.get("hidden", false):
			rows.add_child(_row(row))
	room.minimum_size_changed.connect(_fit)
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	_close = look.button(look.say("options.close"), true)
	_close.pressed.connect(func() -> void: closed.emit())
	foot.add_child(_close)
	var keys: Label = look.paragraph(look.say("options.keys"), 2, 13, look.FAINT, 500)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(keys)
	_rows.append([_close])
	var first := 0
	for i in _rows.size() - 1:
		if _rows[i][0].get_meta("key") == at:
			first = i
	_fit.call_deferred()
	_go_to.call_deferred(first)


# As high as the rows, as far as the window has room.
func _fit() -> void:
	if not is_inside_tree() or _middle.get_child_count() == 0 or not is_instance_valid(_scroll):
		return
	_scroll.custom_minimum_size.y = 0.0
	var rest: float = _middle.get_child(0).get_combined_minimum_size().y
	var room: float = get_viewport().get_visible_rect().size.y - 2.0 * EDGE - rest
	_scroll.custom_minimum_size.y = clampf(_scroll.get_child(0).get_combined_minimum_size().y, 60.0, maxf(room, 60.0))


func _row(row: Dictionary) -> Control:
	# Many values go below the words, or these would have no room at large text.
	var both: BoxContainer = look.row(28) if row.of.size() <= 5 else look.column(8)
	var words: VBoxContainer = look.column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(look.paragraph(look.say("options." + row.key), 2, 17, look.INK, 600))
	words.add_child(look.paragraph(look.say("options.%s.about" % row.key), 4, 14, look.SOFT))
	both.add_child(words)
	var values: HBoxContainer = look.row(6)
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
	return both


func _name_of(key: String, value) -> String:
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
