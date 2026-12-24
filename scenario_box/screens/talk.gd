extends CanvasLayer
## What is shown over a battle: who speaks, a question, the title card and the goals.
##
## Everything that runs out does so by battle time, which `tick` brings. In a pause it stands still.
## The look of things (fading in and out) uses real time.

signal answered(ask: int, choice: int)
signal skipped(talk: String, line: int)

## Free space below, for what the game itself shows there.
const LIFT := 138.0
const WIDE := 640.0
const GOALS_WIDE := 300.0
const GOALS_TOP := 292.0
## Answers a question or skips a line without the mouse. The game uses F3, F4, F8 and F11, and the player may use any other for the battle.
const KEY := KEY_F6

var look: RefCounted
var portrait_script: GDScript
var now := 0.0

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
var _goals_box: PanelContainer
var _goals_list: VBoxContainer
var _goals := {}
var _goal_rows := {}
var _making_room := false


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
	_bottom.offset_top = -LIFT
	_bottom.offset_bottom = -LIFT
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
		var room := get_viewport().get_visible_rect().size.y - LIFT - 10.0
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


func _add_goals_box() -> void:
	_goals_box = look.pane(16, look.GOLD, Color(look.GLASS, 0.8))
	_goals_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_goals_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_goals_box.offset_top = GOALS_TOP
	_goals_box.offset_right = -12
	_goals_box.custom_minimum_size.x = GOALS_WIDE * (1.0 + (look.big - 1.0) * 0.6)
	_goals_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goals_box.hide()
	_root.add_child(_goals_box)
	var all: VBoxContainer = look.column(11)
	_goals_box.add_child(all)
	all.add_child(look.heading(look.say("goals.title")))
	_goals_list = look.column(10)
	all.add_child(_goals_list)
	# Grows by itself, but shrinks only when told to.
	_goals_list.minimum_size_changed.connect(_goals_box.reset_size, CONNECT_DEFERRED)


## After the player has changed how text looks. What was already said stays as it is until the next line.
func restyle() -> void:
	_drop(_goals_box)
	_add_goals_box()
	_show_goals()


func clear() -> void:
	end_line()
	close_ask()
	_drop(_card)
	_card = null
	_drop(_notice)
	_notice = null
	_goals.clear()
	_show_goals()


func tick(battle_time: float) -> void:
	now = battle_time
	if _line != null and _line_at.seconds > 0.0:
		var gone := clampf((now - _line_at.from) / _line_at.seconds, 0.0, 1.0)
		_line.left = 1.0 - gone
		_line_words.visible_ratio = 1.0 if look.calm else clampf((now - _line_at.from) / _line_at.typing, 0.0, 1.0)
	if _ask != null:
		var left := maxf(_ask_at.until - now, 0.0)
		_ask_left.text = look.clock(left)
		_ask.left = clampf(left / _ask_at.whole, 0.0, 1.0)


## `line`: talk, line, name, text, colour, soldier, picture, by, seconds, others (true when somebody else plays too).
func show_line(line: Dictionary) -> void:
	end_line()
	_line_at = {from = now, seconds = float(line.get("seconds", 0.0)), typing = maxf(str(line.text).length() / 55.0, 0.1), talk = line.get("talk", ""), line = int(line.get("line", 1))}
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
	face.look = look
	face.person = {picture = line.get("picture"), colour = colour, soldier = line.get("soldier", false), radio = by == "radio"}
	face.custom_minimum_size = Vector2(88, 104)
	across.add_child(face)
	var frame := MarginContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_constant_override("margin_top", 14)
	frame.add_theme_constant_override("margin_bottom", 16)
	frame.add_theme_constant_override("margin_right", 22)
	across.add_child(frame)
	var both: VBoxContainer = look.column(5)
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
	sheet.left_colour = Color(colour, 0.7)
	_line = sheet
	_bottom.add_child(_line)
	_appear(_line)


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
	tick(now)


func close_ask() -> void:
	_drop(_ask)
	_ask = null
	_choices = []
	_on = -1


func _stand_at(choice: int) -> void:
	_on = choice
	for i in _choices.size():
		_choices[i].add_theme_stylebox_override("normal", _choices[i].get_meta("lit" if i == _on else "usual"))


# Nothing here has the focus, because the keys belong to the battle. Only after F6 the arrows, Enter and Escape are ours, until
# the question is answered or Escape gives them back.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or get_parent().get("_pause") != null or get_parent().get("_options") != null:
		return
	var open: bool = _ask != null and not _ask_at.sent and not _choices.is_empty() and not _choices[0].disabled
	if event.keycode == KEY:
		if event.echo:
			return
		if open:
			_stand_at((_on + 1) % _choices.size())
		elif _line != null:
			skipped.emit(_line_at.talk, _line_at.line)
		else:
			return
	elif open and _on >= 0:
		match event.keycode:
			KEY_UP:
				_stand_at(wrapi(_on - 1, 0, _choices.size()))
			KEY_DOWN:
				_stand_at(wrapi(_on + 1, 0, _choices.size()))
			KEY_ENTER, KEY_KP_ENTER:
				if not event.echo:
					_choices[_on].pressed.emit()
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
	words.resized.connect(func() -> void: made.custom_minimum_size.y = maxf(44.0, words.get_minimum_size().y + 20.0))
	return made


func show_card(text: String, under: String, seconds: float) -> void:
	_drop(_card)
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_card)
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
	all.offset_left = 140
	all.offset_right = -140
	all.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(all)
	var title: Label = look.paragraph(text, 2, 58, look.INK, 750)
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


## A short message at the top, for notes and for trouble.
func show_notice(text: String, colour: Color, seconds := 8.0) -> void:
	_drop(_notice)
	_notice = look.pane(14, colour)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.offset_top = 108
	_notice.custom_minimum_size.x = 420
	_notice.add_child(look.paragraph(text, 3, 15, look.INK, 500))
	_root.add_child(_notice)
	_appear(_notice)
	look.leave(_notice, seconds * look.pace)


## `goal`: goal, order (its place in the list), state, text, optional, have, need, unit.
func show_goal(goal: Dictionary) -> void:
	var before = _goals.get(goal.goal)
	_goals[goal.goal] = goal
	_show_goals()
	if not look.calm and (before == null or before.state != goal.state):
		# A short glow, so a change is noticed.
		var row: Control = _goal_rows[goal.goal]
		row.modulate = Color(1.7, 1.6, 1.3)
		row.create_tween().tween_property(row, "modulate", Color.WHITE, 2.5)


func _show_goals() -> void:
	_goals_box.visible = not _goals.is_empty()
	for child in _goals_list.get_children():
		_goals_list.remove_child(child)
		child.queue_free()
	_goal_rows.clear()
	var names := _goals.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return _goals[a].get("order", 0) < _goals[b].get("order", 0))
	for name in names:
		var goal: Dictionary = _goals[name]
		var tones := {done = look.GOOD, failed = look.THEIRS}
		var open: bool = goal.state == "open"
		var row: HBoxContainer = look.row(10)
		_goal_rows[name] = row
		var mark: Control = look.mark(goal.state, tones.get(goal.state, look.GOLD), 18)
		row.add_child(mark)
		var both: VBoxContainer = look.column(1)
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(both)
		both.add_child(look.paragraph(goal.text, 3, 15, look.INK if open else look.FAINT, 520))
		if goal.get("optional", false):
			both.add_child(look.label(look.say("goals.extra"), 13, look.FAINT))
		if open and goal.has("need"):
			var left := maxf(float(goal.need) - float(goal.get("have", 0)), 0.0)
			var words: String = look.clock(left) if goal.get("unit") == "seconds" else look.say("goals.count", {have = int(goal.get("have", 0)), need = int(goal.need)})
			row.add_child(look.label(words, 15, look.GOLD, 600))
		_goals_list.add_child(row)


func _appear(what: Control) -> void:
	look.appear(what)


func _drop(what: Control) -> void:
	if what != null and is_instance_valid(what):
		what.get_parent().remove_child(what)
		what.queue_free()
