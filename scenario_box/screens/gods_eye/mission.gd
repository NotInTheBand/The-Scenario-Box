extends VBoxContainer
## What the maker of the mission has for this player: its numbers, and what they can call for. Outside of Gods Eye View both
## stand beside the goals (talk.gd), which this view covers. Everything comes from there and every press goes back there.

signal said(message: Dictionary)

var kit: RefCounted
var hand: RefCounted

var _shown := {}
var _numbers: VBoxContainer
var _calls: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var scroll: ScrollContainer = kit.look.scroll()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var all: VBoxContainer = kit.look.column(12)
	all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(all)
	_numbers = kit.look.column(8)
	all.add_child(_numbers)
	_calls = kit.look.column(6)
	all.add_child(_calls)


func fill(_picture: Dictionary) -> void:
	pass                                   # the battle's picture knows nothing of it


## `now`: as `for_above` in talk.gd says it. Rows stay while only their words change, so that a press isn't lost.
func show_mission(now: Dictionary) -> void:
	if now == _shown:
		return
	var look: RefCounted = kit.look
	var numbers: Array = now.get("numbers", [])
	var calls: Array = now.get("calls", [])
	if numbers.size() != _shown.get("numbers", []).size():
		kit.clear(_numbers)
		for i in numbers.size():
			_numbers.add_child(number_row(look, 15))
	for i in numbers.size():
		show_number(_numbers.get_child(i), numbers[i])
	var names := func(of: Array) -> Array: return of.map(func(c: Dictionary) -> String: return c.call)
	if names.call(calls) != names.call(_shown.get("calls", [])):
		kit.clear(_calls)
		if not calls.is_empty():
			var head: HBoxContainer = look.row(10)
			var title: Label = look.heading(look.say("calls.title"))
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(title)
			head.add_child(look.heading(str(now.get("key", ""))))
			_calls.add_child(head)
		for one in calls:
			_calls.add_child(_call_row(one.call))
	for i in calls.size():
		_show_call(_calls.get_child(i + 1), calls[i])
	_shown = now.duplicate(true)


static func number_row(look: RefCounted, letters: int) -> Control:
	var row: HBoxContainer = look.row(10)
	var text: Label = look.paragraph("", 2, letters, look.INK, 560)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var number: Label = look.label("", letters + 1, look.GOLD, 680)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(number)
	return row


static func show_number(row: Control, one: Dictionary) -> void:
	row.get_child(0).text = one.text
	row.get_child(1).text = one.number


func _call_row(call_name: String) -> Button:
	var look: RefCounted = kit.look
	var made: Button = kit.button("")
	made.set_meta("id", "mission." + call_name)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.set_meta("usual", made.get_theme_stylebox("normal"))
	var row: HBoxContainer = look.row(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	made.add_child(row)
	var text: Label = look.paragraph("", 3, 15, look.INK, 540)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var state: Label = look.label("", 13, look.SOFT)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(state)
	for what in [text, state]:
		what.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.minimum_size_changed.connect(func() -> void: made.custom_minimum_size.y = row.get_combined_minimum_size().y + 16.0)
	made.pressed.connect(func() -> void: said.emit({"m": "call_for", "call": call_name}))
	return made


func _show_call(made: Button, one: Dictionary) -> void:
	var look: RefCounted = kit.look
	var row: Control = made.get_child(0)
	row.get_child(0).text = one.text
	row.get_child(1).text = one.says
	row.get_child(0).add_theme_color_override("font_color", look.INK if one.ready else look.FAINT)
	made.disabled = not one.ready
	made.add_theme_stylebox_override("normal", made.get_theme_stylebox("hover") if one.lit else made.get_meta("usual"))
