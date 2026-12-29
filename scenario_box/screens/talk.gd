extends CanvasLayer
## What is shown over a battle: who speaks, a question, the title card and the goals.
##
## Everything that runs out does so by battle time, which `tick` brings. In a pause it stands still.
## The look of things (fading in and out) uses real time.

signal answered(ask: int, choice: int)
signal called(what: String)      # the name of a call
signal skipped(talk: String, line: int)
signal news(kind: String)        # "new", "done" or "failed" for a goal that is told at the top, "ask" for a question that waits

## Free space below, for what the game itself shows there.
const LIFT := 138.0
const WIDE := 640.0
const SPEAKS_HIGH := 150.0             # a line of two or three rows with its face
const NOTICE_TOP := 108.0
const GOALS_WIDE := 300.0
const LATER := {"extra": 1, "achievement": 2}     # news that lets others go first
const NEWS_FOR := 5.0                  # how long a new goal, or one that is done, stands at the top
const FRESH_FOR := 12.0                # how long it is marked in the list. After that, what is done is only counted
const HIGHEST := 70.0                  # as far up as they go for somebody who leads from above
const SOON := 30.0                     # a countdown that has less left than this
const GOALS_TOP := 292.0
const PANEL_WIDE := 316.0              # `WIDE` in gods_eye/desk.gd
## Answers a question or skips a line without the mouse. The game uses F3, F4, F8 and F11, and the player may use any other for the battle.
const KEY := KEY_F6

## Whoever sits here has a role without a side, so the goals are those of the players. Set before the talk is on the screen.
var theirs := false
## How far up from the lower edge something else stands: the orders of Gods Eye View. What people say and ask stands above it.
var taken_below := 0.0:
	set(value):
		if value != taken_below:
			taken_below = value
			if is_instance_valid(_bottom):
				_bottom.offset_top = -_lift()
				_bottom.offset_bottom = -_lift()
				_make_room.call_deferred()
## Something else stands where the goals are: the panels of Gods Eye View, which have a list of the goals themselves.
var covered := false:
	set(value):
		covered = value
		if value and is_instance_valid(_told):
			_drop(_told)
			_told = null
		if is_instance_valid(_notice):
			_notice.custom_minimum_size.x = _notice_wide()
var _aside := false                    # the wheel at B is open where the goals are
var at_left := false                   # the goals stand at the left, because the game's build panel is at the right (a skirmish)
var look: RefCounted
var portrait_script: GDScript
## This player's role has Gods Eye View. Such a role often has many calls, so while they just watch these may stand higher.
var from_above := false
var now := 0.0
## Room at the top that something else takes. What is said there makes way at once.
var below := 0.0:
	set(value):
		below = value
		if is_instance_valid(_notice):
			_put_notice()

var _root: Control
var _bottom: VBoxContainer
var _line: PanelContainer
var _line_words: Label
var _line_at := {}
var _ask: PanelContainer
var _ask_left: Label
var _ask_at := {}
var _choices: Array[Button] = []
var _on := -1               # which choice the keys stand at, -1 while the keys belong to the battle
var _card: Control
var _notice: PanelContainer
var _later := []               # notices that came while the title was there: [text, colour, seconds]
var _goals_box: PanelContainer
var _goals_list: VBoxContainer
var _goals_title: Label
var _only_extras := false          # nothing else is left, and the list has a heading of its own for them
var _counters_list: VBoxContainer
var _counters := {}
var _calls_box: VBoxContainer
var _rules: Array[Control] = []   # between numbers, goals and calls, where both sides are there
var _calls := {}              # name -> the message
var _call_buttons := {}
var _offered := {}            # calls that were ready at least once. Before that, "Not now" would only puzzle a new player
var _pressed_at := {}         # name -> when it was pressed, until the engine has answered
var _counter_rows := {}
var _goals := {}
var _goal_rows := {}
var _changed := {}            # name of a goal -> when its state changed. Missing if that was before we looked
var _began := -1.0            # battle time of the first `tick`. Later than a few seconds, and a saved battle goes on
var read_before := []         # the goals that stood in the briefing
var _settles := INF           # when the list has to be made anew, because something isn't fresh any more
var _news := []               # what is to be told at the top: [kind, text, goal, state], or ["achievement", title, "", "", about]
var _told: PanelContainer
var _told_before: PanelContainer      # still fading, or hidden
var _told_until := 0.0
var _making_room := false
var _tight := 0               # how far the goals had to give way to stay in the window, see `_keep_in`
var _keeping := false
var _most := Rect2()           # see `places`
var _measured := Vector2.ZERO


func _ready() -> void:
	# Above the game's own panels in a battle, below its pause menu.
	layer = 13
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_bottom = look.column(10)
	_bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.offset_top = -_lift()
	_bottom.offset_bottom = -_lift()
	_bottom.custom_minimum_size.x = minf(WIDE * (1.0 + (look.big - 1.0) * 0.45), get_viewport().get_visible_rect().size.x - 40.0)
	_bottom.minimum_size_changed.connect(func() -> void: _make_room.call_deferred())
	_root.add_child(_bottom)
	_add_goals_box()


# A long line and a question together may be higher than the window. The answers have to stay in it, so the line gives
# way: smaller letters first, then fewer lines. It can be read in full in the pause.
func _make_room() -> void:
	if _making_room:
		return
	_making_room = true
	while is_inside_tree() and is_instance_valid(_line) and is_instance_valid(_ask):
		var room := get_viewport().get_visible_rect().size.y - _lift() - 10.0
		if _bottom.get_combined_minimum_size().y <= room:
			break
		if _line_words.get_theme_font_size("font_size") > 15:
			_line_words.add_theme_font_size_override("font_size", 15)
		elif _line_words.max_lines_visible > 2:
			_line_words.max_lines_visible -= 1
			_line_words.update_minimum_size()        # Godot doesn't do that by itself here
		else:
			break
		# Only after that is it known how high everything has become.
		await get_tree().process_frame
		await get_tree().process_frame
	_making_room = false


func _lift() -> float:
	return maxf(LIFT, taken_below)


func _add_goals_box() -> void:
	_goals_box = look.pane(16, look.GOLD, Color(look.GLASS, 0.8))
	_goals_box.set_anchors_preset(Control.PRESET_TOP_LEFT if at_left else Control.PRESET_TOP_RIGHT)
	_goals_box.grow_horizontal = Control.GROW_DIRECTION_END if at_left else Control.GROW_DIRECTION_BEGIN
	_goals_box.offset_top = GOALS_TOP
	if at_left:
		_goals_box.offset_left = 12
	else:
		_goals_box.offset_right = -12
	_goals_box.custom_minimum_size.x = GOALS_WIDE * (1.0 + (look.big - 1.0) * 0.6)
	_goals_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goals_box.hide()
	_root.add_child(_goals_box)
	var all: VBoxContainer = look.column(11)
	_goals_box.add_child(all)
	_counters_list = look.column(6)
	_counters_list.hide()
	all.add_child(_counters_list)
	_rules = [look.rule(), look.rule()]
	all.add_child(_rules[0])
	_goals_title = look.heading(look.say("goals.theirs" if theirs else "goals.title"))
	all.add_child(_goals_title)
	_goals_list = look.column(10)
	all.add_child(_goals_list)
	all.add_child(_rules[1])
	_calls_box = look.column(6)
	var calls_head: HBoxContainer = look.row(10)
	_calls_box.add_child(calls_head)
	var calls_title: Label = look.heading(look.say("calls.title"))
	calls_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	calls_head.add_child(calls_title)
	calls_head.add_child(look.heading(OS.get_keycode_string(KEY)))
	_calls_box.hide()
	all.add_child(_calls_box)
	# Grows by itself, but shrinks only when told to.
	_goals_list.minimum_size_changed.connect(_goals_box.reset_size, CONNECT_DEFERRED)
	_goals_box.minimum_size_changed.connect(_keep_in, CONNECT_DEFERRED)


# Many goals and calls in large letters may be higher than the window. Then, one after the other: what was just done is
# only counted; letters get smaller, calls lower, and extra goals share one heading; calls that can't be used now go;
# letters get smaller still, also those of the numbers; and at last each goal gets one line. The pause has all goals in full.
func _keep_in() -> void:
	if _keeping:
		return
	_keeping = true
	while is_inside_tree() and is_instance_valid(_goals_box) and _tight < 5 and _goals_box.visible:
		if _goals_box.get_combined_minimum_size().y <= get_viewport().get_visible_rect().size.y - (HIGHEST if from_above else GOALS_TOP) - 10.0:
			break
		_tight += 1
		for name in _call_buttons:
			_fit_call(_call_buttons[name])
			_say_state(name)
		for row: Control in _counter_rows.values():
			_fit_counter(row)
		_show_goals()
		await get_tree().process_frame
		await get_tree().process_frame
	_keeping = false
	if is_instance_valid(_goals_box):
		_goals_box.reset_size()


func _fit_call(button: Button) -> void:
	var text: Label = button.get_child(0).get_child(0)
	text.add_theme_font_size_override("font_size", _small() if _tight > 1 else look.px(16))
	button.set_meta("around", 8.0 if _tight > 1 else 20.0)
	text.resized.emit()


func _fit_counter(row: Control) -> void:
	row.get_child(0).add_theme_font_size_override("font_size", _small() if _tight > 3 else look.px(15))
	row.get_child(1).add_theme_font_size_override("font_size", look.px(15 if _tight > 3 else 20))


func _small() -> int:
	return mini(look.px(14), 19 if _tight < 4 else 17)


# Something has gone, so there may be room for all in full again.
func _loosen() -> void:
	if _tight == 0:
		return
	_tight = 0
	for name in _call_buttons:
		_fit_call(_call_buttons[name])
		_say_state(name)
	for row: Control in _counter_rows.values():
		_fit_counter(row)
	_show_goals()
	_keep_in.call_deferred()


## After the player has changed how text looks. What was already said stays as it is until the next line.
func restyle() -> void:
	_tight = 0
	_drop(_goals_box)
	_add_goals_box()
	_counter_rows.clear()
	for name in _counters:
		show_counter(_counters[name])
	_call_buttons.clear()
	for name in _calls:
		show_call(_calls[name])
	_show_goals()


func clear() -> void:
	end_line()
	close_ask()
	_drop(_card)
	_card = null
	_drop(_notice)
	_notice = null
	_goals.clear()
	_changed.clear()
	_later.clear()
	_began = -1.0
	_news.clear()
	_drop(_told)
	_told = null
	_drop(_told_before)
	_told_before = null
	_show_goals()
	for name in _counters.keys():
		show_counter({counter = name, state = "gone"})
	for name in _calls.keys():
		show_call({call = name, state = "gone"})
	_offered.clear()


func tick(battle_time: float) -> void:
	now = battle_time
	_began = now if _began < 0.0 or now < _began else _began
	if now >= _settles:
		_show_goals()
	if not _later.is_empty() and not _is_up(_card) and not _is_up(_notice):
		show_notice.callv(_later.pop_front())
	_tell_news()
	if _line != null and _line_at.seconds > 0.0:
		var gone := clampf((now - _line_at.from) / _line_at.seconds, 0.0, 1.0)
		_line.left = 1.0 - gone
		if look.calm or _line_at.at.is_empty():
			_line_words.visible_ratio = 1.0 if look.calm else clampf((now - _line_at.from) / _line_at.typing, 0.0, 1.0)
		else:
			var said: int = _line_at.at.bsearch(now - _line_at.from + 0.001)
			_line_words.visible_ratio = (said + 0.001) / _line_at.at.size()
			_line_at.face.nod = _nod(said)
	if _ask != null:
		var left := maxf(_ask_at.until - now, 0.0)
		_ask_left.text = look.clock(left)
		_ask.left = clampf(left / _ask_at.whole, 0.0, 1.0)
	for name in _calls:
		if now - _pressed_at.get(name, now) > 3.0:
			_pressed_at.erase(name)          # it never arrived, so it can be pressed once more
			_say_state(name)
		elif _calls[name].state == "rests":
			_say_state(name)


# Whoever talks in noises nods with each word, as faces did in old games: down as it begins, and up again soon.
func _nod(said: int) -> float:
	var text: String = _line_words.text
	var begun := mini(said, text.length()) - 1
	while begun > 0 and not text[begun - 1] in " \n":
		begun -= 1
	return 1.0 - clampf((now - _line_at.from - _line_at.at[begun]) / 0.14, 0.0, 1.0) if begun >= 0 and begun < _line_at.at.size() and not text[begun] in " \n" else 0.0


## `line`: talk, line, name, text, colour, soldier, picture, by, seconds, gone (how much of them is over already), others (true when somebody else plays too),
## at (when each letter appears, in seconds from its beginning; without it, all of them one after the other),
## silent (true: its text stays away, because the player wants no subtitles and can hear it).
func show_line(line: Dictionary) -> void:
	end_line()
	_line_at = {from = now - line.get("gone", 0.0), seconds = float(line.get("seconds", 0.0)), typing = maxf(str(line.text).length() / 55.0, 0.1), talk = line.get("talk", ""), line = int(line.get("line", 1)), at = line.get("at", PackedFloat32Array())}
	var by: String = line.get("by", "near")
	var colour: Color = line.get("colour", look.OURS)
	var sheet: PanelContainer = look.pane(0)
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.tooltip_text = look.say("talk.skip")
	sheet.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sheet.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			skipped.emit(_line_at.talk, _line_at.line))
	var across: HBoxContainer = look.row(18)
	sheet.add_child(across)
	var face: Control = portrait_script.new()
	_line_at.face = face
	face.look = look
	face.person = {picture = line.get("picture"), colour = colour, soldier = line.get("soldier", false), radio = by == "radio", called = str(line.get("name", ""))}
	var silent: bool = line.get("silent", false)
	face.custom_minimum_size = Vector2(56, 66) if silent else Vector2(88, 104)
	across.add_child(face)
	var frame := MarginContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_constant_override("margin_top", 14)
	frame.add_theme_constant_override("margin_bottom", 16)
	frame.add_theme_constant_override("margin_right", 22)
	across.add_child(frame)
	var both: VBoxContainer = look.column(5)
	both.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.add_child(both)
	var head: HBoxContainer = look.row(8)
	both.add_child(head)
	head.add_child(look.label(line.name, 14, colour, 640))
	if by == "radio":
		var wave: Control = look.mark("radio", Color(colour, 0.8), 13)
		wave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(wave)
	elif by == "thought":
		head.add_child(look.label(look.say("talk.thought"), 13, look.FAINT))
	var shout := by == "shout"
	# Up to 600 letters are allowed, and none of them may get lost.
	var long: bool = str(line.text).length() > 240
	_line_words = look.paragraph(line.text, 10, 15 if long else 21 if shout else 18, look.SOFT if by == "thought" else look.INK, 680 if shout else 480)
	# The whole text takes its room at once, so nothing moves while it appears.
	_line_words.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_line_words.visible_ratio = 0.0 if _line_at.seconds > 0.0 and not look.calm else 1.0
	both.add_child(_line_words)
	_line_words.visible = not silent
	# Without words only who is speaking stands there, and takes no more room than that.
	if silent:
		sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sheet.left_colour = Color(colour, 0.7)
	_line = sheet
	_bottom.add_child(_line)
	_appear(_line)


## The text after all, when the recording is over before the line is.
func show_words() -> void:
	if _line != null and now < _line_at.from + _line_at.seconds - 0.6:
		_line.size_flags_horizontal = Control.SIZE_FILL
		_line_words.show()


func end_line() -> void:
	_drop(_line)
	_line = null


## `ask`: ask, text, choices (texts), default (from 1, or 0), until, from (who asks), may (false: only look on).
func show_ask(ask: Dictionary) -> void:
	close_ask()
	_ask_at = {ask = int(ask.ask), until = float(ask.until), whole = maxf(float(ask.until) - now, 0.1), sent = false}
	var sheet: PanelContainer = look.pane(20, look.ACCENT)
	var all: VBoxContainer = look.column(8)
	sheet.add_child(all)
	var head: HBoxContainer = look.row(14)
	all.add_child(head)
	head.add_child(look.paragraph(ask.text, 3, 18, look.INK, 600))
	_ask_left = look.label("", 18, look.ACCENT, 600)
	head.add_child(_ask_left)
	all.add_child(look.gap(2))
	var buttons: Array[Button] = []
	for i in ask.choices.size():
		var choice := _choice(ask.choices[i], i + 1 == int(ask.get("default", 0)), 3 if ask.choices.size() < 3 else 2)
		choice.disabled = not ask.get("may", true)
		buttons.append(choice)
		choice.pressed.connect(func() -> void:
			if _ask_at.sent:
				return
			_ask_at.sent = true
			for b in buttons:
				b.disabled = b != choice
			answered.emit(_ask_at.ask, i + 1))
		all.add_child(choice)
	_choices = buttons
	if ask.get("may", true):
		all.add_child(look.label(look.say("ask.keys"), 13, look.FAINT))
	else:
		all.add_child(look.label(look.say("ask.others"), 13, look.FAINT))
	sheet.left_colour = look.ACCENT
	_on = -1
	_ask = sheet
	_bottom.add_child(_ask)
	_bottom.move_child(_ask, 0)
	_appear(_ask)
	if ask.get("may", true):
		news.emit("ask")
	tick(now)


func close_ask() -> void:
	_drop(_ask)
	_ask = null
	_choices = []
	_on = -1


## The arrows, Enter and Escape belong to a question or a call right now.
func has_keys() -> bool:
	return _on >= 0 and not (_choices if not _choices.is_empty() else _ready_calls()).is_empty()


func _stand_at(choice: int) -> void:
	_on = choice
	var all := _choices + _call_buttons.values()
	var lit: Array = _choices if not _choices.is_empty() else _ready_calls()
	for one in all:
		one.add_theme_stylebox_override("normal", one.get_meta("lit" if _on >= 0 and _on == lit.find(one) else "usual"))


# Nothing here has the focus, because the keys belong to the battle. Only after F6 the arrows, Enter and Escape are ours, until
# the question is answered or Escape gives them back.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or get_parent().get("_pause") != null or get_parent().get("_options") != null:
		return
	var asked: bool = _ask != null and not _ask_at.sent and not _choices.is_empty() and not _choices[0].disabled
	var among: Array = _choices if asked else _ready_calls() if _choices.is_empty() and _line == null else []
	var open := not among.is_empty()
	if event.keycode == KEY:
		if event.echo:
			return
		if open:
			_stand_at((_on + 1) % among.size())
		elif _line != null:
			skipped.emit(_line_at.talk, _line_at.line)
		else:
			return
	elif open and _on >= 0:
		match event.keycode:
			KEY_UP:
				_stand_at(wrapi(_on - 1, 0, among.size()))
			KEY_DOWN:
				_stand_at(wrapi(_on + 1, 0, among.size()))
			KEY_ENTER, KEY_KP_ENTER:
				if not event.echo:
					var chosen: Button = among[mini(_on, among.size() - 1)]
					if not asked:
						_stand_at(-1)
					chosen.pressed.emit()
			KEY_ESCAPE:
				_stand_at(-1)
			_:
				return
	else:
		return
	get_viewport().set_input_as_handled()


func _choice(text: Variant, by_default: bool, lines: int) -> Button:
	var made := Button.new()
	# Never takes the keyboard away from the battle.
	made.focus_mode = Control.FOCUS_NONE
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var shine := {normal = 0.06, hover = 0.15, pressed = 0.22, disabled = 0.03}
	for state in shine:
		var fill: StyleBoxFlat = look.box(Color(1, 1, 1, shine[state]))
		fill.set_border_width_all(1)
		fill.border_color = look.ACCENT if state in ["hover", "pressed"] else Color(1, 1, 1, 0.12)
		made.add_theme_stylebox_override(state, fill)
	made.set_meta("usual", made.get_theme_stylebox("normal"))
	made.set_meta("lit", made.get_theme_stylebox("pressed"))
	var inside: HBoxContainer = look.row(12)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 16
	inside.offset_right = -16
	made.add_child(inside)
	var words: Label = look.paragraph(text, lines, 16, look.INK, 520)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(words)
	if by_default:
		var hint: Label = look.label(look.say("ask.default"), 13, look.FAINT)
		hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(hint)
	made.custom_minimum_size.y = 44
	# Two lines need more room than one.
	words.resized.connect(func() -> void: made.custom_minimum_size.y = maxf(44.0, words.get_minimum_size().y + made.get_meta("around", 20.0)))
	return made


func show_card(text: String, under: String, seconds: float) -> void:
	_drop(_card)
	# The title has the top for itself.
	if _is_up(_notice) and _notice.has_meta("told") and not _notice.get_meta("told")[1] == look.WARN:
		_later.push_front(_notice.get_meta("told"))
		_drop(_notice)
		_notice = null
	_drop(_told)
	_told = null
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_card)
	_root.move_child(_card, 0)              # its dark band goes behind the goals
	# Darker behind the words, so they can be read on snow.
	var shade := Gradient.new()
	shade.offsets = [0.0, 0.5, 1.0]
	shade.colors = [Color(0, 0, 0, 0), Color(0.01, 0.015, 0.02, 0.8), Color(0, 0, 0, 0)]
	var fill := GradientTexture2D.new()
	fill.gradient = shade
	fill.fill_to = Vector2(0, 1)
	fill.width = 4
	fill.height = 128
	var band := TextureRect.new()
	band.texture = fill
	band.material = _fades_aside()
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	band.anchor_top = 0.14
	band.anchor_bottom = 0.52
	_card.add_child(band)
	var all: VBoxContainer = look.column(14)
	all.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	all.anchor_top = 0.14
	all.anchor_bottom = 0.52
	var beside := _beside_goals()
	all.offset_left = beside
	all.offset_right = -beside
	all.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(all)
	# Larger text needs one more line, and a long one mustn't be cut.
	var larger: bool = look.big > 1.0
	var title: Label = look.paragraph(text, 3 if larger else 2, 42 if larger and text.length() > 24 else 58, look.INK, 750)
	title.uppercase = true
	title.add_theme_font_override("font", look.font(750, 5))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	all.add_child(title)
	var mark := ColorRect.new()
	mark.color = look.ACCENT
	mark.custom_minimum_size = Vector2(72, 2)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all.add_child(mark)
	if under != "":
		var below: Label = look.paragraph(under, 2, 20, look.SOFT, 500)
		below.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		all.add_child(below)
	look.appear(_card, 0.7)
	look.leave(_card, maxf(seconds, 2.2) - (0.0 if look.calm else 1.0), 1.0)


# How far large words stay away from both sides, so that they end before the goals and still stand in the middle. In a small
# window with large text they need the room more.
func _beside_goals() -> float:
	var goals: float = _goals_box.custom_minimum_size.x + 12.0 + 24.0
	return clampf(goals, 140.0, maxf(140.0, (get_viewport().get_visible_rect().size.x - 560.0) / 2.0))


# Dark in the middle of the window and clear at its sides, so that it's no bar across the battle.
func _fades_aside() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; void fragment() { COLOR.a *= smoothstep(0.0, 0.32, UV.x) * smoothstep(1.0, 0.68, UV.x); }"
	var made := ShaderMaterial.new()
	made.shader = shader
	return made


## Takes the title away before its time is over.
func end_card() -> void:
	_drop(_card)
	_card = null


## A short message at the top, for notes and for trouble. It waits until a title is over, but trouble doesn't.
func show_notice(text: String, colour: Color, seconds := 8.0) -> void:
	if _is_up(_card) and colour != look.WARN:
		_later.append([text, colour, seconds])
		_later = _later.slice(-4)
		return
	_drop(_notice)
	# Both have the same place. What was told about a goal can also be seen in the list.
	_drop(_told)
	_told = null
	_notice = look.pane(14, colour)
	_notice.set_meta("told", [text, colour, seconds])
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.custom_minimum_size.x = _notice_wide()
	_notice.add_child(look.paragraph(text, 4, 15, look.INK, 500))
	_root.add_child(_notice)
	_put_notice()
	_notice.resized.connect(_put_notice)
	_appear(_notice)
	look.leave(_notice, seconds * look.pace)


# With large text there is less room between the two panels of Gods Eye View.
func _notice_wide() -> float:
	var wide: float = 420 * (1.0 + (look.big - 1.0) * 0.6)
	return minf(wide, maxf(_root.size.x - 2.0 * (PANEL_WIDE * (1.0 + (look.big - 1.0) * 0.45) + 24.0), 200.0)) if covered else wide


# Below what else is at the top, but never out of the window.
func _put_notice() -> void:
	if is_instance_valid(_notice) and _notice.is_inside_tree():
		_notice.offset_top = maxf(minf(NOTICE_TOP + below, _root.size.y - _notice.size.y - 8.0), 0.0)
		_notice.offset_bottom = _notice.offset_top


## `goal`: goal, order (its place in the list), state, text, optional, have, need, unit.
func show_goal(goal: Dictionary) -> void:
	if goal.state == "gone":                   # the host took it back
		_goals.erase(goal.goal)
		_changed.erase(goal.goal)
		_show_goals()
		_loosen()
		return
	var before = _goals.get(goal.goal)
	_goals[goal.goal] = goal
	# What a saved battle, or one that somebody joins late, brings along at once is no news.
	var known := _began > 3.0 and now - _began < 1.5
	# Nor is what the player has just read in the briefing.
	if before == null and goal.state == "open" and now < 4.0 and str(goal.text) in read_before:
		known = true
	if (before == null or before.state != goal.state) and not known:
		_changed[goal.goal] = now
		if goal.state in ["open", "done", "failed"] and str(goal.text) != "":
			_news.append([("extra" if goal.get("optional", false) else "new") if goal.state == "open" else goal.state, str(goal.text), goal.goal, goal.state])
	_show_goals()
	if before != null and before.state == "open" and goal.state != "open":
		_loosen()
	if not look.calm and (before == null or before.state != goal.state):
		# A short glow, so a change is noticed. One that was done long ago has no row.
		var row: Control = _goal_rows.get(goal.goal)
		if row == null:
			return
		row.modulate = Color(1.7, 1.6, 1.3)
		row.create_tween().tween_property(row, "modulate", Color.WHITE, 2.5)


## Something the player earned, at the top like news about goals, one after the other.
func show_achievement(title: String, about: String) -> void:
	_news.append(["achievement", title, "", "", about])


static func _is_up(what) -> bool:
	return is_instance_valid(what) and what.visible


# At the top, where nobody misses it: a new goal, or one that is done or failed. It waits for the title and for notices.
func _tell_news() -> void:
	if is_instance_valid(_told) and now >= _told_until:
		look.leave(_told, 0.0)
		_told_before = _told
		_told = null
	# Meanwhile it may be true no longer.
	_news = _news.filter(func(one: Array) -> bool: return one[0] == "achievement" or _goals.has(one[2]) and _goals[one[2]].state == one[3])
	if _news.is_empty() or covered or [_told, _card, _notice].any(_is_up):
		return
	# What has to be done comes before what may be done.
	_news.sort_custom(func(a: Array, b: Array) -> bool: return LATER.get(a[0], 0) < LATER.get(b[0], 0))
	var kind: String = _news[0][0]
	var tone: Color = {"done": look.GOOD, "failed": look.THEIRS}.get(kind, look.GOLD)
	# Never one on the other.
	_drop(_told_before)
	_told_before = null
	_told = look.pane(14, tone)
	_told.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_told.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_told.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_told.offset_top = NOTICE_TOP + below
	_told.custom_minimum_size.x = 420 * (1.0 + (look.big - 1.0) * 0.6)
	var all: VBoxContainer = look.column(6)
	_told.add_child(all)
	all.add_child(look.heading(look.say("achievement.told" if kind == "achievement" else "goals.told_" + kind), tone))
	var count := 0
	if kind == "achievement":                   # one at a time, because each says what it was for
		var one: Array = _news.pop_at(_news.find_custom(func(x: Array) -> bool: return x[0] == kind))
		all.add_child(look.paragraph(one[1], 2, 20, look.INK, 640))
		if one[4] != "":
			all.add_child(look.paragraph(one[4], 3, 15, look.SOFT))
		count = 1
	while kind != "achievement" and count < 3 and not _news.is_empty() and _news[0][0] == kind:
		all.add_child(look.paragraph(_news.pop_front()[1], 3, 17, look.INK, 560))
		count += 1
	_root.add_child(_told)
	news.emit({"extra": "new", "achievement": "done"}.get(kind, kind))
	_told_until = now + (NEWS_FOR + 1.5 * (count - 1)) * look.pace
	_appear(_told)


# A thin line that says how much of it is done.
func _bar(on: Control, share: float, at_bottom := 0.0) -> void:
	on.draw_rect(Rect2(0, on.size.y + at_bottom, on.size.x, 3), Color(1, 1, 1, 0.12))
	on.draw_rect(Rect2(0, on.size.y + at_bottom, on.size.x * clampf(share, 0.0, 1.0), 3), look.GOLD)


static func _share(of: Dictionary) -> float:
	return float(of.get("have", 0)) / maxf(float(of.get("need", 1)), 0.001)


## A number or countdown above the goals. `counter`: counter (its name), state, text, have, perhaps need, unit.
func show_counter(counter: Dictionary) -> void:
	var name := str(counter.get("counter", ""))
	if counter.get("state") != "open":
		if _counters.has(name):
			_drop(_counter_rows[name])
			_counters.erase(name)
			_counter_rows.erase(name)
	else:
		_counters[name] = counter
		if not _counter_rows.has(name):
			var made: HBoxContainer = look.row(10)
			var text: Label = look.paragraph("", 2, 15, look.INK, 560)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			made.add_child(text)
			made.add_child(look.label("", 20, look.GOLD, 680))
			made.draw.connect(func() -> void:
				if _counters.has(name) and _counters[name].has("need"):
					_bar(made, _share(_counters[name]), 1.0))
			_counter_rows[name] = made
			_fit_counter(made)
			_counters_list.add_child(made)
			# The time stands first, then the numbers as they came.
			if counter.get("unit") == "seconds":
				_counters_list.move_child(made, _counters.values().filter(func(c: Dictionary) -> bool: return c.get("unit") == "seconds").size() - 1)
		var row: Control = _counter_rows[name]
		var have := float(counter.get("have", 0))
		var number: String = look.clock(maxf(have, 0.0)) if counter.get("unit") == "seconds" else str(int(have)) if have == floorf(have) else "%.1f" % have
		row.get_child(0).text = str(counter.get("text", ""))
		row.get_child(1).text = look.say("goals.count", {have = number, need = int(counter.need)}) if counter.has("need") else number
		row.queue_redraw()
		if counter.get("unit") == "seconds" and have > 0.0 and have <= SOON and not look.calm:
			row.get_child(1).modulate = Color(1.6, 1.6, 1.6)
			row.create_tween().tween_property(row.get_child(1), "modulate", Color.WHITE, 0.7)
	_show_boxes()


## How the scores stand that have a number to reach, for the closing screen: [{text, have, need}].
func scores() -> Array:
	return _counters.values().filter(func(c: Dictionary) -> bool: return c.has("need") and c.get("unit") != "seconds").map(
		func(c: Dictionary) -> Dictionary: return {counter = str(c.counter), text = str(c.get("text", "")), have = float(c.get("have", 0)), need = int(c.need)})


## Something to call for. `offer`: call (its name), state ("ready", "rests", "busy" or "gone"), text, perhaps until and left.
func show_call(offer: Dictionary) -> void:
	offer = {"state": "busy"}.merged(offer, true)          # from another computer it may come without one
	var name := str(offer.get("call", ""))
	var usable := _ready_calls()
	_pressed_at.erase(name)
	if offer.get("state") == "gone":
		if _calls.has(name):
			_drop(_call_buttons[name])
			_calls.erase(name)
			_call_buttons.erase(name)
			_loosen()
	else:
		_calls[name] = offer
		if offer.state != "busy":
			_offered[name] = true
		if not _call_buttons.has(name):
			var made := _choice("", false, 3)
			for state in ["hover", "pressed"]:
				made.get_theme_stylebox(state).border_color = look.ACCENT
			var status: Label = look.label("", 13, look.FAINT)
			status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			made.get_child(0).add_child(status)
			made.pressed.connect(func() -> void:
				_pressed_at[name] = now
				_say_state(name)
				called.emit(name))
			_call_buttons[name] = made
			_calls_box.add_child(made)
			_fit_call(made)
		_call_buttons[name].get_child(0).get_child(0).text = str(offer.get("text", ""))
		_say_state(name)
	if _choices.is_empty() and _ready_calls() != usable:
		_stand_at(-1)
	_show_boxes()


func _say_state(name: String) -> void:
	var offer: Dictionary = _calls[name]
	var button: Button = _call_buttons[name]
	var words := ""
	if offer.state == "rests":
		words = look.clock(maxf(float(offer.get("until", now)) - now, 0.0))
	elif offer.state != "ready":
		words = look.say("calls.busy")
	elif offer.has("left"):
		words = look.say("calls.left", {count = int(offer.left)})
	var status: Label = button.get_child(0).get_child(1)
	if status.text != words:
		status.text = words
	button.visible = _offered.has(name) and (_tight < 3 or offer.state != "busy")
	button.disabled = offer.state != "ready" or _pressed_at.has(name)
	# Darker, but it can still be read: how long it takes matters most while it can't be pressed.
	button.get_child(0).get_child(0).add_theme_color_override("font_color", look.FAINT if button.disabled else look.INK)
	status.add_theme_color_override("font_color", look.SOFT if button.disabled else look.FAINT)


func _ready_calls() -> Array:
	return _call_buttons.values().filter(func(b: Button) -> bool: return not b.disabled)


## For Gods Eye View, which shows this player's numbers and calls in its own panel, because `covered` hides ours: {"numbers":
## [{"text", "number", "share"}], "calls": [{"call", "text", "says", "ready", "lit"}], "key"}. `share` is -1 for a number without
## an aim, `lit` is the one that the keys stand on, `key` the one that leads to them.
func for_above() -> Dictionary:
	var numbers := []
	for child in _counters_list.get_children():
		var name = _counter_rows.find_key(child)
		if name != null and not child.is_queued_for_deletion():
			numbers.append({"text": child.get_child(0).text, "number": child.get_child(1).text, "share": _share(_counters[name]) if _counters[name].has("need") else -1.0})
	var calls := []
	var ready := _ready_calls()
	for name in _calls:
		if _offered.has(name):
			var words: Node = _call_buttons[name].get_child(0)
			calls.append({"call": name, "text": words.get_child(0).text, "says": words.get_child(1).text, "ready": not _call_buttons[name].disabled,
				"lit": _choices.is_empty() and _on >= 0 and _on == ready.find(_call_buttons[name])})
	return {"numbers": numbers, "calls": calls, "key": OS.get_keycode_string(KEY)}


## The player pressed this one there. It goes the way of our own button.
func call_for(name: String) -> void:
	if _call_buttons.has(name) and not _call_buttons[name].disabled:
		_call_buttons[name].pressed.emit()


## Where goals, numbers and calls stand, and where somebody speaks or asks. What stands beside us has to leave these free. The list of
## goals comes and goes and changes its height all the time, so its place only ever grows, or whoever makes way would jump about.
func places() -> Array[Rect2]:
	var on := _root.get_viewport_rect().size
	if on != _measured:
		_measured = on
		_most = Rect2()
	if is_instance_valid(_goals_box) and _goals_box.visible and _goals_box.is_inside_tree():
		var now_there := _goals_box.get_global_rect()
		_most = now_there if not _most.has_area() else _most.merge(now_there)
	var out: Array[Rect2] = []
	if _most.has_area() and not covered:
		out.append(_most)
	var wide := _bottom.custom_minimum_size.x
	out.append(Rect2((on.x - wide) / 2.0, on.y - _lift() - SPEAKS_HIGH, wide, SPEAKS_HIGH))
	return out


## See `make_way` in screens.gd.
func make_way(wheel: Vector3) -> void:
	var yes := false
	if wheel.z > 0.0 and is_instance_valid(_goals_box):
		var middle := Vector2(wheel.x, wheel.y)
		var box := _goals_box.get_global_rect()
		yes = middle.distance_to(middle.clamp(box.position, box.end)) < wheel.z
	if yes != _aside:
		_aside = yes
		_show_boxes()


func _show_boxes() -> void:
	_counters_list.visible = not _counters.is_empty()
	_goals_title.visible = not _goals.is_empty() and not _only_extras
	_goals_list.visible = not _goals.is_empty()
	_calls_box.visible = _call_buttons.values().any(func(b: Button) -> bool: return b.visible)
	_rules[0].visible = _counters_list.visible and _goals_list.visible
	_rules[1].visible = _calls_box.visible and (_counters_list.visible or _goals_list.visible)
	_goals_box.visible = not covered and not _aside and not (_goals.is_empty() and _counters.is_empty() and not _calls_box.visible)
	if from_above:
		_goals_box.offset_top = clampf(_root.get_viewport_rect().size.y - 12.0 - _goals_box.get_combined_minimum_size().y, HIGHEST, GOALS_TOP)
	_goals_box.reset_size.call_deferred()


func _show_goals() -> void:
	_show_boxes()
	for child in _goals_list.get_children():
		_goals_list.remove_child(child)
		child.queue_free()
	_goal_rows.clear()
	var names := _goals.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return _goals[a].get("order", 0) < _goals[b].get("order", 0))
	# What is open comes first, then what has just been done. The rest is only counted: the pause has all of it.
	var fresh := func(name: String) -> bool: return now - _changed.get(name, -INF) < FRESH_FOR
	var open_ones := names.filter(func(name: String) -> bool: return _goals[name].state == "open")
	var just := names.filter(func(name: String) -> bool: return _goals[name].state != "open" and fresh.call(name) and _tight == 0)
	var apart: bool = _tight > 1 and open_ones.any(func(name: String) -> bool: return _goals[name].get("optional", false))
	# What wins the battle stands above the extras, also when it came later.
	open_ones = open_ones.filter(func(name: String) -> bool: return not _goals[name].get("optional", false)) + open_ones.filter(func(name: String) -> bool: return _goals[name].get("optional", false))
	_only_extras = apart and _goals[open_ones[0]].get("optional", false)
	_goals_title.visible = not _goals.is_empty() and not _only_extras
	_goals_list.add_theme_constant_override("separation", 10 if _tight < 3 else 5)
	_settles = INF
	for name in names:
		if fresh.call(name):
			_settles = minf(_settles, _changed[name] + FRESH_FOR)
	for name in open_ones + just:
		var goal: Dictionary = _goals[name]
		var tones := {done = look.GOOD, failed = look.THEIRS}
		var open: bool = goal.state == "open"
		if apart and goal.get("optional", false):
			_goals_list.add_child(look.heading(look.say("goals.extra")))
			apart = false
		var row: HBoxContainer = look.row(10)
		_goal_rows[name] = row
		var mark: Control = look.mark(goal.state, tones.get(goal.state, look.GOLD), 18)
		row.add_child(mark)
		var both: VBoxContainer = look.column(1)
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(both)
		var text: Label = look.paragraph(goal.text, 3 if _tight < 5 else 1, 15, look.INK if open else look.FAINT, 520)
		if _tight > 1:
			text.add_theme_font_size_override("font_size", _small())
		both.add_child(text)
		var under: HBoxContainer = look.row(8)
		if open and fresh.call(name) and _changed[name] > 3.0 and _tight < 4:
			under.add_child(look.label(look.say("goals.fresh"), 13, look.GOLD, 620))
		if goal.get("optional", false) and _tight < 2:
			under.add_child(look.label(look.say("goals.extra"), 13, look.FAINT))
		if under.get_child_count() > 0:
			both.add_child(under)
		else:
			under.free()
		if open and goal.has("need"):
			var line: Control = look.gap(8)
			line.draw.connect(func() -> void: _bar(line, _share(goal), -4.0))
			both.add_child(line)
			var left := maxf(float(goal.need) - float(goal.get("have", 0)), 0.0)
			var words: String = look.clock(left) if goal.get("unit") == "seconds" else look.say("goals.count", {have = int(goal.get("have", 0)), need = int(goal.need)})
			row.add_child(look.label(words, 15, look.GOLD, 600))
		_goals_list.add_child(row)
	for state in ["done", "failed"]:
		var count := names.filter(func(name: String) -> bool: return _goals[name].state == state and not name in just).size()
		if count > 0:
			var row: HBoxContainer = look.row(10)
			row.add_child(look.mark(state, look.GOOD if state == "done" else look.THEIRS, 18))
			row.add_child(look.label(look.say("goals.count_" + state, {count = count}), 14, look.FAINT))
			_goals_list.add_child(row)


func _appear(what: Control) -> void:
	look.appear(what)


func _drop(what: Control) -> void:
	if what != null and is_instance_valid(what):
		what.get_parent().remove_child(what)
		what.queue_free()
