extends CanvasLayer
## The briefing: what is known before the battle begins. The battlefield stands ready behind it and waits.
##
## `briefing`: scenario (its title), facts (one line, may be ""), plan (see plan.gd), lines: [{name, text, colour, spot, picture, soldier, by, voice, noises}]
##   (`picture` a Texture2D or null, `voice` a sound or null, `noises` a Callable that gives one, or null),
##   goals: [{text, optional}], troops: how the groups of this player are called, one text,
##   wins: what somebody on no side is there for
## `reading`: it is only read, in a lobby. Then nothing begins from here.

signal begun
signal left

var look: RefCounted
var plan_script: GDScript
var land := Callable()          # for plan.gd
var portrait_script: GDScript
var sound: Node
var briefing := {}
var reading := false
var question: Control           # radio_question.gd if the mission asks for the radio, or null
var unheard := ""                # why nothing can be heard, or "". Later on through `hear`
var lack := ""                   # what this player lacks in the mission, or "". Later on through `tell_lack`
var keys_say := "briefing.keys_read"    # what stands beside "Back" while it is only read

var _go: Button
var _scroll: ScrollContainer
var _done := false
var _rows := []                      # the row of each line
var _heard := -1                     # the line whose recording plays
var _listen: Button
var _why: Label
var _lack: Label


func _ready() -> void:
	layer = 52 if reading else 48           # above the lobby
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim: ColorRect = look.shade()
	root.add_child(dim)
	var all: VBoxContainer = look.page_column()
	root.add_child(all)
	var over: String = look.say("briefing.title")
	if briefing.get("facts", "") != "":
		over += "   ·   " + briefing.facts
	all.add_child(look.head(briefing.get("scenario", ""), over))
	all.add_child(look.gap(22))

	var middle: HBoxContainer = look.row(48)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(middle)
	var plan: Control = plan_script.new()
	plan.look = look
	plan.land = land
	plan.content = briefing.get("plan", {})
	plan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(plan)
	var pane: PanelContainer = look.pane(28)
	pane.custom_minimum_size.x = 520
	middle.add_child(pane)
	_scroll = look.scroll()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var both_: VBoxContainer = look.column(16)
	pane.add_child(both_)
	both_.add_child(_scroll)
	if question != null:
		both_.add_child(question)
	_why = look.paragraph("", 3, 14, look.WARN)
	both_.add_child(_why)
	_lack = look.paragraph("", 4, 14, look.WARN)
	both_.add_child(_lack)
	tell_lack(lack)
	var told: VBoxContainer = look.column(10)
	told.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(told)
	var lines: Array = briefing.get("lines", [])
	var numbered := lines.any(func(line: Dictionary) -> bool: return line.spot > 0)
	for i in lines.size():
		_rows.append(_line(lines[i], numbered))
		told.add_child(_rows[i])
	var goals: Array = briefing.get("goals", [])
	if not goals.is_empty():
		_head(told, "briefing.goals")
		for goal in look.main_first(goals):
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
		told.add_child(look.paragraph(briefing.troops, 10, 16))
	if briefing.get("wins", "") != "":
		_head(told, "together.role.wins")
		told.add_child(look.paragraph(briefing.wins, 10, 16))

	all.add_child(look.gap(24))
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	var back: Button = look.button(look.say("page.back"))
	back.pressed.connect(_end.bind(left))
	foot.add_child(back)
	var usual: String = look.say(keys_say if reading else "briefing.keys")
	var keys: Label = look.keys(usual)
	foot.add_child(keys)
	# Whoever can't see all of it should know that there is more.
	var bar := _scroll.get_v_scroll_bar()
	bar.changed.connect(func() -> void:
		keys.text = (look.say("briefing.keys_more") + "     " if bar.max_value > bar.page + 1.0 else "") + usual)
	if lines.any(_is_heard):
		_listen = look.button("")
		_listen.pressed.connect(func() -> void:
			if _heard < 0:
				_listen_from(0)
			else:
				_stop())
		foot.add_child(_listen)
		_listen_from(0)
	hear(unheard)
	if reading:
		_go = back
		_go.grab_focus.call_deferred()
		return
	_go = look.button(look.say("briefing.begin"), true)
	_go.custom_minimum_size.x = 190
	_go.pressed.connect(_end.bind(begun))
	foot.add_child(_go)
	_go.grab_focus.call_deferred()


func tell_lack(text: String) -> void:
	lack = text
	_lack.text = text
	_lack.visible = text != ""


## Whether anything can be heard: "", or why not. Then nobody is offered to be read to.
func hear(why: String) -> void:
	unheard = why
	_why.text = why
	_why.visible = why != ""
	if _listen != null:
		if why != "" and _listen.has_focus():
			_go.grab_focus()
		_listen.visible = why == ""


## A recording is over: the next one, until none is left.
func go_on() -> void:
	if _heard >= 0:
		_listen_from(_heard + 1)


# Everything is there to be read at once. The voices go through it one after the other, and the line that is heard is marked.
func _listen_from(first: int) -> void:
	var lines: Array = briefing.get("lines", [])
	_heard = -1
	for i in range(first, lines.size()):
		var by: String = lines[i].get("by", "near")
		if sound.say_line(lines[i].get("voice"), by, 0.0, false) or lines[i].get("noises") is Callable and sound.say_noises(lines[i].noises.call(), by, false):
			_heard = i
			break
	_show_heard()


func _is_heard(line: Dictionary) -> bool:
	return line.get("voice") != null or line.get("noises") is Callable


func _stop() -> void:
	sound.stop_line()
	_heard = -1
	_show_heard()


func _show_heard() -> void:
	_listen.text = look.say("briefing.stop" if _heard >= 0 else "briefing.listen").to_upper()
	for i in _rows.size():
		_rows[i].get_meta("bar").color.a = 1.0 if i == _heard else 0.0
		_rows[i].get_meta("text").add_theme_color_override("font_color", look.ACCENT if i == _heard else look.INK)
	if _heard > 0:
		_scroll.ensure_control_visible.call_deferred(_rows[_heard])


func _head(into: Control, key: String) -> void:
	if into.get_child_count() > 0:
		into.add_child(look.gap(10))
	into.add_child(look.heading(look.say(key)))


# `spot` is the number that stands at the place on the map, 0 for none.
func _line(line: Dictionary, numbered: bool) -> Control:
	var row: HBoxContainer = look.row(12)
	if numbered:
		var number: Label = look.label(str(line.spot) if line.spot > 0 else "", 15, look.GOLD, 700)
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		number.custom_minimum_size.x = 14
		row.add_child(number)
	var both: VBoxContainer = look.column(1)
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Drawn figures only where there is room for them. A face that the maker gave is always there.
	# Every line has its face and name, also when the same person goes on: without them it looks as if a picture were missing.
	if briefing.lines.any(func(l: Dictionary) -> bool: return l.get("picture") != null) or briefing.lines.size() <= 7 and look.big < 1.25 and briefing.lines.any(func(l: Dictionary) -> bool: return l.name != ""):
		var face: Control = portrait_script.new()
		face.look = look
		face.person = {picture = line.get("picture"), colour = line.colour, soldier = line.get("soldier", false), radio = line.get("by") == "radio", called = line.name}
		face.custom_minimum_size = Vector2(look.px(52), look.px(62))
		face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(face)
	# A bar beside the line that is heard, for those who can't tell its colour. The others have the room for it.
	if briefing.lines.any(_is_heard):
		var bar := ColorRect.new()
		bar.color = Color(look.ACCENT, 0.0)
		bar.custom_minimum_size.x = 3
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		row.set_meta("bar", bar)
	if line.name != "":
		both.add_child(look.label(line.name, 13, line.colour, 640))
	var words: Label = look.paragraph(line.text, 40, 16)
	both.add_child(words)
	row.set_meta("text", words)
	row.add_child(both)
	return row


func _end(how: Signal) -> void:
	if not _done:
		_done = true
		how.emit()


# The game is there already and listens to keys of its own. None of them may reach it while the briefing is read.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_back_to_begin.call_deferred()         # once the button under the mouse has had its click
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


# Whoever clicks on something else here, such as an answer about the radio, still begins with Enter. With Tab they stay where they are.
func _back_to_begin() -> void:
	var on: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() and not _done else null
	if on != null and on != _go and is_ancestor_of(on):
		_go.grab_focus()


# What the focused button didn't use.
func _unhandled_key_input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
