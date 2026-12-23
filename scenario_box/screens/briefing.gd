extends CanvasLayer
## The briefing: what is known before the battle begins. The battlefield stands ready behind it and waits.
##
## `briefing`: scenario (its title), facts (one line, may be ""), plan (see plan.gd), lines: [{name, text, colour, spot}],
##   goals: [{text, optional}], troops: how the groups of this player are called, one text

signal begun
signal left

var look: RefCounted
var plan_script: GDScript
var briefing := {}

var _go: Button
var _scroll: ScrollContainer
var _done := false


func _ready() -> void:
	layer = 48
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.025, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var all: VBoxContainer = look.column()
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	all.offset_left = look.EDGE
	all.offset_right = -look.EDGE
	all.offset_top = 56
	all.offset_bottom = -34
	root.add_child(all)
	if briefing.get("facts", "") != "":
		all.add_child(look.heading(briefing.facts, look.GOLD))
		all.add_child(look.gap(4))
	all.add_child(look.paragraph(briefing.get("scenario", ""), 1, 36, look.INK, 700))
	all.add_child(look.gap(22))

	var middle: HBoxContainer = look.row(48)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(middle)
	var plan: Control = plan_script.new()
	plan.look = look
	plan.content = briefing.get("plan", {})
	plan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(plan)
	var pane: PanelContainer = look.pane(28)
	pane.custom_minimum_size.x = 520
	middle.add_child(pane)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pane.add_child(_scroll)
	var told: VBoxContainer = look.column(10)
	told.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(told)
	var lines: Array = briefing.get("lines", [])
	var numbered := lines.any(func(line: Dictionary) -> bool: return line.spot > 0)
	for i in lines.size():
		told.add_child(_line(lines[i], numbered, i > 0 and lines[i].name == lines[i - 1].name))
	var goals: Array = briefing.get("goals", [])
	if not goals.is_empty():
		_head(told, "briefing.goals")
		for goal in goals:
			var row: HBoxContainer = look.row(12)
			row.add_child(look.mark("open", look.GOLD, 18))
			var both: VBoxContainer = look.column(1)
			both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			both.add_child(look.paragraph(goal.text, 3, 16))
			if goal.optional:
				both.add_child(look.label(look.say("goals.extra"), 13, look.FAINT))
			row.add_child(both)
			told.add_child(row)
	if briefing.get("troops", "") != "":
		_head(told, "briefing.troops")
		told.add_child(look.paragraph(briefing.troops, 6, 16))

	all.add_child(look.gap(24))
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	var back: Button = look.button(look.say("page.back"))
	back.pressed.connect(_end.bind(left))
	foot.add_child(back)
	var keys: Label = look.label(look.say("briefing.keys"), 13, look.FAINT, 500)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(keys)
	_go = look.button(look.say("briefing.begin"), true)
	_go.custom_minimum_size.x = 190
	_go.pressed.connect(_end.bind(begun))
	foot.add_child(_go)
	_go.grab_focus.call_deferred()


func _head(into: Control, key: String) -> void:
	if into.get_child_count() > 0:
		into.add_child(look.gap(10))
	into.add_child(look.heading(look.say(key)))


# `spot` is the number that stands at the place on the map, 0 for none.
func _line(line: Dictionary, numbered: bool, goes_on: bool) -> Control:
	var row: HBoxContainer = look.row(12)
	if numbered:
		var number: Label = look.label(str(line.spot) if line.spot > 0 else "", 15, look.GOLD, 700)
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		number.custom_minimum_size.x = 14
		row.add_child(number)
	var both: VBoxContainer = look.column(1)
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if line.name != "" and not goes_on:
		both.add_child(look.label(line.name, 13, line.colour, 640))
	both.add_child(look.paragraph(line.text, 40, 16))
	row.add_child(both)
	return row


func _end(how: Signal) -> void:
	if not _done:
		_done = true
		how.emit()


# The game is there already and listens to keys of its own. None of them may reach it while the briefing is read.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if event.pressed:
		match event.keycode:
			KEY_ESCAPE:
				_end(left)
			KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN:
				_scroll.scroll_vertical += 60 if event.keycode in [KEY_DOWN, KEY_PAGEDOWN] else -60
	if is_inside_tree() and not event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_TAB, KEY_LEFT, KEY_RIGHT]:
		get_viewport().set_input_as_handled()


# What the focused button didn't use.
func _unhandled_key_input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
