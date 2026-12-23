extends CanvasLayer
## The closing screen: how it ended and why, the goals, the numbers, and where to go next.
##
## `ending`: result ("won" or "lost"), title, why, scenario (its title), seconds,
##   goals: [{text, state, optional}], losses: {ours: {men, vehicles}, theirs: {...}} or missing,
##   next (title of the next mission) or missing, warning (about the saved war) or missing, may (false: the host decides),
##   together (true: played with others, so all ways lead back to the lobby), testing (true: it was started from the editor)

signal chosen(what: String)

var look: RefCounted
var saved_war_script: GDScript
var tips: RefCounted
var ending := {}
## About the saved war, or null.
var note: Control

var _buttons: Array[Button] = []


func _ready() -> void:
	layer = 48
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.025, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(middle)

	var won: bool = ending.get("result") == "won"
	var tone: Color = look.GOLD if won else look.THEIRS
	var sheet: PanelContainer = look.pane(44, tone, Color(look.GLASS, 0.94))
	sheet.custom_minimum_size.x = 980
	middle.add_child(sheet)
	var all: VBoxContainer = look.column()
	sheet.add_child(all)
	var top: Label = look.heading(ending.get("scenario", ""), look.SOFT)
	top.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	all.add_child(top)
	all.add_child(look.gap(6))
	var title: Label = look.paragraph(ending.get("title", ""), 2, 52, tone, 740)
	all.add_child(title)
	if str(ending.get("why", "")) != "":
		all.add_child(look.gap(6))
		all.add_child(look.paragraph(ending.why, 4, 18, look.INK))
	all.add_child(look.gap(28))
	all.add_child(look.rule())
	all.add_child(look.gap(24))

	var halves: HBoxContainer = look.row(56)
	all.add_child(halves)
	var goals: VBoxContainer = look.column(12)
	goals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(goals)
	goals.add_child(look.heading(look.say("goals.title")))
	var shown: Array = ending.get("goals", [])
	for goal in shown.slice(0, 7):
		var row: HBoxContainer = look.row(12)
		var tones := {done = look.GOOD, failed = look.THEIRS}
		row.add_child(look.mark(goal.state, tones.get(goal.state, look.FAINT), 20))
		var words: Label = look.paragraph(goal.text, 2, 16, look.INK if goal.state == "done" else look.SOFT)
		var both: VBoxContainer = look.column(1)
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(words)
		if goal.get("optional", false):
			both.add_child(look.label(look.say("goals.extra"), 13, look.FAINT))
		row.add_child(both)
		goals.add_child(row)
	if shown.size() > 7:
		goals.add_child(look.label(look.say("goals.more", {count = shown.size() - 7}), 14, look.FAINT))

	var numbers: VBoxContainer = look.column(12)
	numbers.custom_minimum_size.x = 330
	halves.add_child(numbers)
	numbers.add_child(look.heading(look.say("end.numbers")))
	_number(numbers, look.say("end.time"), look.clock(float(ending.get("seconds", 0))))
	var losses: Dictionary = ending.get("losses", {})
	for side in ["ours", "theirs"]:
		if losses.has(side):
			_number(numbers, look.say("end.men_" + side), str(int(losses[side].get("men", 0))))
	for side in ["ours", "theirs"]:
		if losses.has(side) and int(losses[side].get("vehicles", 0)) > 0:
			_number(numbers, look.say("end.vehicles_" + side), str(int(losses[side].vehicles)))

	if ending.get("warning", "") != "":
		all.add_child(look.gap(24))
		note = saved_war_script.new()
		note.look = look
		note.text = ending.warning
		note.put_back.connect(func() -> void: chosen.emit("put_back"))
		all.add_child(note)
		all.add_child(look.gap(12))
		all.add_child(tips.line("war"))

	all.add_child(look.gap(36))
	var foot: HBoxContainer = look.row(12)
	all.add_child(foot)
	if not ending.get("may", true):
		foot.add_theme_constant_override("separation", 20)
	# The likeliest wish comes first and has the focus.
	var choices := ["again", "page", "menu"]
	if ending.has("next"):
		choices.push_front("next")
	elif won:
		choices = ["page", "again", "menu"]
	if ending.get("together", false):
		choices = ["lobby"]
	elif ending.get("testing", false):
		choices = ["editor", "again"]
	for i in choices.size():
		var made: Button = look.button(look.say("end." + choices[i]), i == 0)
		made.pressed.connect(func() -> void:
			for b in _buttons:
				b.disabled = true
			chosen.emit(choices[i]))
		_buttons.append(made)
		foot.add_child(made)
	if not ending.get("may", true):
		var words: Label = look.label(look.say("end.host_decides"), 15, look.SOFT)
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(words)
	_buttons[0].grab_focus.call_deferred()
	root.modulate.a = 0.0
	root.create_tween().tween_property(root, "modulate:a", 1.0, 0.5)


## What came of putting the saved war back.
func answer(good: bool, what: String) -> void:
	if note == null:
		return
	note.answer(good, what)
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func _number(into: VBoxContainer, name: String, value: String) -> void:
	var row: HBoxContainer = look.row(12)
	var left: Label = look.label(name, 16, look.SOFT)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	row.add_child(look.label(value, 18, look.INK, 620))
	into.add_child(row)
