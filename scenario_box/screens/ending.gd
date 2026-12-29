extends CanvasLayer
## The closing screen: how it ended and why, the goals, the numbers, and where to go next.
##
## `ending`: result ("won", "lost", or "over" for somebody who plays for no side), title, why, scenario (its title), seconds,
##   goals: [{text, state, optional}], losses: {ours: {men, vehicles}, theirs: {...}} or missing,
##   record: {best, before, new_best, endings: [{title, seen, new}]} or missing (`record` in library.gd),
##   achievements: [{title, about, earned (true), new}], what this player earned in this battle, or missing,
##   decided: [{asked, name, text}], the questions of the story and what was answered, or missing,
##   played: [{side, side_name, role, who, me}], who had which role, and results: {side: "won" or "lost"} if they were against each other, or missing,
##   scores ([{counter, text, have, need}], the counters as they stood) or missing, over ({campaign, found, all, unseen}, `campaign_over` in library.gd) or missing,
##   next (title of the next mission) or missing, next_is ({about, facts, chapter} as on the page, each may be missing), anew (title of the mission where the campaign stands, if "next" takes it back to here) or missing, warning (about the saved war) or missing, may (false: the host decides),
##   above (what the host did in Gods Eye View, as lines) or missing, keep (true: it can be kept as a scenario),
##   saved (battle time of a save one can go on from) or missing,
##   easier ("easy" or "normal", to try the lost mission again on) or missing, easier_says (what is different there),
##   together (true: played with others, so all ways lead back to the lobby, for the host perhaps with the next one chosen), testing (true: it was started from the editor),
##   helped (true: the battle was changed in Gods Eye View), helped_by (names of those who did) or missing

const MOST_GOALS := 20
const MOST_ABOVE := 8
const MOST_DECIDED := 3

signal chosen(what: String)
signal keep

var look: RefCounted
var saved_war_script: GDScript
var tips: RefCounted
## So long the battlefield stays in view with only the headline over it. Whoever was still giving an order then can't press a button by mistake.
var last_look := 1.8
var ending := {}
## About the saved war, or null.
var note: Control

var _buttons: Array[Button] = []
var _keep: Button
var _scores := {}             # counter -> the label with how it stands
var _numbers: VBoxContainer
var _next: PanelContainer      # what comes next
var _keep_says: Label


func _ready() -> void:
	layer = 48
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim: ColorRect = look.shade(look.SHEET)
	root.add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(middle)

	var won: bool = ending.get("result") == "won"
	var tone: Color = look.GOLD if won else look.INK if ending.get("result") == "over" else look.THEIRS
	var sheet: PanelContainer = look.pane(44, tone, Color(look.GLASS, 0.94))
	sheet.custom_minimum_size.x = 980
	middle.add_child(sheet)
	var all: VBoxContainer = look.column()
	sheet.add_child(all)
	var top: HBoxContainer = look.row(14)
	all.add_child(top)
	# An ending can be called anything, so whether it is a victory stands beside it.
	var result: String = look.say("end.won" if won else "end.lost")
	if ending.get("result") != "over" and str(ending.get("title", "")) != result and ending.get("title", "") != look.say("end.nobody"):
		top.add_child(look.heading(result, tone))
		top.add_child(look.heading("·", look.FAINT))
	var name_of: Label = look.heading(ending.get("scenario", ""), look.SOFT)
	name_of.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_of.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_of)
	all.add_child(look.gap(6))
	var title: Label = look.paragraph(ending.get("title", ""), 2, 52, tone, 740)
	all.add_child(title)
	if str(ending.get("why", "")) != "":
		all.add_child(look.gap(6))
		all.add_child(look.paragraph(ending.why, 4, 18, look.INK))
	if ending.get("helped", false):
		all.add_child(look.gap(8))
		var names: Array = ending.get("helped_by", [])
		var says: String = look.say("end.helped_alone")
		if ending.get("together", false):
			says = look.say("end.helped") if names.is_empty() else look.say("end.helped_by", {names = ", ".join(names)})
		all.add_child(look.paragraph(says, 2, 15, look.SOFT))
	all.add_child(look.gap(28))
	all.add_child(look.rule())
	all.add_child(look.gap(24))

	# Long lists scroll, so that the buttons below never leave the window.
	var scroll: ScrollContainer = look.scroll()
	scroll.size_flags_vertical = Control.SIZE_FILL
	all.add_child(scroll)
	var inside: VBoxContainer = look.column()
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inside)
	_add_over(inside, ending.get("over", {}))
	var halves: HBoxContainer = look.row(56)
	inside.add_child(halves)
	var goals: VBoxContainer = look.column(12)
	goals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(goals)
	# What decided the battle stands first, like during it. The list scrolls, so only a very long one is cut.
	var shown: Array = look.main_first(ending.get("goals", []))
	if not shown.is_empty():
		goals.add_child(look.heading(look.say("goals.title")))
	for goal in shown.slice(0, MOST_GOALS):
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
	if shown.size() > MOST_GOALS:
		goals.add_child(look.label(look.say("goals.more", {count = shown.size() - MOST_GOALS}), 14, look.FAINT))

	var numbers: VBoxContainer = look.column(12)
	numbers.custom_minimum_size.x = 330
	_numbers = numbers
	halves.add_child(numbers)
	numbers.add_child(look.heading(look.say("end.numbers")))
	_number(numbers, look.say("end.time"), look.clock(float(ending.get("seconds", 0))))
	for score in ending.get("scores", []):
		_scores[score.counter] = _number(numbers, score.text, "")
		self.score(score)
	var losses: Dictionary = ending.get("losses", {})
	for side in ["ours", "theirs"]:
		if losses.has(side):
			_number(numbers, look.say("end.men_" + side), str(int(losses[side].get("men", 0))))
	for side in ["ours", "theirs"]:
		if losses.has(side) and int(losses[side].get("vehicles", 0)) > 0:
			_number(numbers, look.say("end.vehicles_" + side), str(int(losses[side].vehicles)))

	_add_achievements(inside, ending.get("achievements", []))
	_add_played(inside, ending.get("played", []))
	_add_decided(inside, ending.get("decided", []))
	_add_record(inside, ending.get("record", {}))
	_add_above(inside, ending.get("above", []))

	if ending.get("warning", "") != "":
		all.add_child(look.gap(24))
		note = saved_war_script.new()
		note.look = look
		note.text = ending.warning
		note.put_back.connect(func() -> void: chosen.emit("put_back"))
		all.add_child(note)
		all.add_child(look.gap(12))
		all.add_child(tips.line("war"))

	if ending.has("next") and not ending.get("testing", false):
		all.add_child(look.gap(28))
		# Large text needs the room for what lies between.
		_add_next(all, ending.next, ending.get("next_is", {}), 2 if look.big < 1.3 else 1)
		all.add_child(look.gap(20))
	else:
		all.add_child(look.gap(36))
	if ending.has("anew"):
		all.add_child(look.paragraph(look.say("end.anew", {title = ending.anew}), 2, 14, look.SOFT))
		all.add_child(look.gap(12))
	if ending.has("easier") and str(ending.get("easier_says", "")) != "":
		# The briefing isn't read again, so this is the only place where the player hears of it.
		var easier: Label = look.paragraph(look.say("end.easier_says", {level = look.say("level." + ending.easier), what = ending.easier_says}), 2, 15, look.SOFT)
		easier.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		all.add_child(easier)
		all.add_child(look.gap(12))
	var foot: Container = look.flow(12) if ending.has("easier") or ending.get("fresh", false) else look.row(12)          # large and long words may need two rows for so many
	# The main button stands at the right, where Play and Begin are, too. The first in the list is the main one.
	foot.alignment = BoxContainer.ALIGNMENT_END if foot is BoxContainer else FlowContainer.ALIGNMENT_END
	all.add_child(foot)
	if not ending.get("may", true):
		foot.add_theme_constant_override("separation", 20)
	# The likeliest wish comes first and has the focus.
	var choices := ["again", "page", "menu"]
	if ending.has("next"):
		choices.push_front("next")
	elif won:
		choices = ["page", "again", "menu"]
	if ending.has("easier"):
		choices.insert(choices.find("again") + 1, "easier")
	if ending.has("saved"):
		choices.push_front("saved")
	if ending.get("together", false):
		choices = ["next", "lobby"] if ending.has("next") else ["lobby"]
	elif ending.get("testing", false):
		choices = ["editor", "again"]
	if ending.get("fresh", false) and "again" in choices:
		choices.insert(choices.find("again") + 1, "fresh")
	for i in choices.size():
		var words: String = look.say("end." + choices[i])
		if choices[i] == "next":
			# Its name stands right above.
			words = look.say("end.next_together" if ending.get("together", false) else "end.go_on" if ending.get("next_is", {}).has("chapter") else "end.next_short")
		elif choices[i] == "saved":
			words = look.say("end.saved", {time = look.clock(ending.saved)})
		elif choices[i] == "easier":
			words = look.say("end.easier_" + ending.easier)
		elif choices[i] == "fresh":
			words = look.say("pause.again_fresh")
		var made: Button = look.button(words, i == 0)
		made.pressed.connect(func() -> void:
			for b in _buttons:
				b.disabled = true
			chosen.emit(choices[i]))
		_buttons.append(made)
		foot.add_child(made)
		foot.move_child(made, 0)
	if not ending.get("may", true):
		var words: Label = look.label(look.say("end.host_decides"), 15, look.SOFT)
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(words)
		foot.move_child(words, 0)
	if ending.get("testing", false) or last_look <= 0.0:          # makers see it many times
		_buttons[0].grab_focus.call_deferred()
		look.appear(root, 0.5)
	else:
		_look_once_more(root, dim, middle, tone)
	# How high texts are is known only once they were laid out, and an answer about the saved war can be longer.
	for part in [sheet, inside]:
		part.minimum_size_changed.connect(func() -> void: _fit.call_deferred(sheet, scroll, inside))
	_fit.call_deferred(sheet, scroll, inside)


# The headline alone first, and the rest once the player has seen how it ended. The window lies there already, so that its size is known.
func _look_once_more(root: Control, dim: Control, middle: Control, tone: Color) -> void:
	dim.modulate.a = 0.35
	middle.modulate.a = 0.0
	var first := CenterContainer.new()
	first.set_anchors_preset(Control.PRESET_FULL_RECT)
	first.mouse_filter = Control.MOUSE_FILTER_STOP          # nothing below it can be pressed yet
	root.add_child(first)
	var title: Label = look.paragraph(ending.get("title", ""), 2, 60, tone, 740)
	title.custom_minimum_size.x = 1100
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", look.GLASS)
	title.add_theme_constant_override("outline_size", 14)
	first.add_child(title)
	look.appear(first, 0.35)
	await get_tree().create_timer(last_look, true, false, true).timeout
	if not is_inside_tree():
		return
	first.queue_free()
	dim.modulate.a = 1.0
	look.appear(middle, 0.35)
	_buttons[0].grab_focus()


# The list in the middle takes what the rest leaves, and scrolls if that is too little.
func _fit(sheet: Control, scroll: Control, inside: Control) -> void:
	if not is_inside_tree():
		return
	var rest := sheet.get_combined_minimum_size().y - scroll.custom_minimum_size.y
	var room := get_viewport().get_visible_rect().size.y - 40.0 - rest
	# With a warning and much else there may be no room for the next mission. Then its button has the name.
	if room < 80.0 and _next != null and _next.visible:
		_next.hide()
		var name := str(ending.next)
		_buttons[1 if ending.has("saved") else 0].text = look.say("end.next", {title = name if name.length() <= 26 else name.left(25) + "…"}).to_upper()
		sheet.reset_size()
		_fit.call_deferred(sheet, scroll, inside)
		return
	var high := clampf(inside.get_combined_minimum_size().y, 80.0, maxf(room, 80.0))
	if not is_equal_approx(high, scroll.custom_minimum_size.y):
		scroll.custom_minimum_size.y = high


# The last mission of a campaign: that it is over, and what is left to find in it.
func _add_over(into: VBoxContainer, over: Dictionary) -> void:
	if over.is_empty():
		return
	into.add_child(look.heading(look.say("end.over"), look.GOLD))
	into.add_child(look.gap(8))
	into.add_child(look.paragraph(over.campaign, 1, 24, look.INK, 640))
	var left := []
	if int(over.all) > 1:
		left.append(look.say("end.over_found", {found = over.found, all = over.all}))
	if not over.unseen.is_empty():
		left.append(look.say("end.over_unseen", {title = over.unseen[0]}) if over.unseen.size() == 1 else look.say("end.over_unseen_many", {count = over.unseen.size()}))
	if not left.is_empty():
		into.add_child(look.gap(4))
		into.add_child(look.paragraph(" ".join(left), 3, 15, look.SOFT))
	into.add_child(look.gap(26))


# Two beside each other, the new ones first.
func _add_achievements(into: VBoxContainer, earned: Array) -> void:
	if earned.is_empty():
		return
	into.add_child(look.gap(26))
	into.add_child(look.heading(look.say("achievement.title")))
	into.add_child(look.gap(10))
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.columns = 2 if look.big < 1.3 and earned.size() > 1 else 1
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	into.add_child(grid)
	for a in earned.filter(func(x: Dictionary) -> bool: return x.get("new", false)) + earned.filter(func(x: Dictionary) -> bool: return not x.get("new", false)):
		grid.add_child(look.achievement(a))


# Who had which role. Against each other, side by side, with who won.
func _add_played(into: VBoxContainer, played: Array) -> void:
	if played.size() < 2:
		return
	into.add_child(look.gap(26))
	into.add_child(look.heading(look.say("end.played")))
	into.add_child(look.gap(10))
	var results: Dictionary = ending.get("results", {})
	var columns: HBoxContainer = look.row(40)
	into.add_child(columns)
	var sides := {}
	for one in played:
		if not sides.has(one.side):
			sides[one.side] = look.column(5)
			sides[one.side].size_flags_horizontal = Control.SIZE_EXPAND_FILL
			columns.add_child(sides[one.side])
			if one.side == "":
				sides[""].add_child(look.paragraph(look.say("end.from_above"), 1, 15, look.SOFT, 640))
			elif results.size() > 1:
				var won: bool = results.get(one.side) == "won"
				sides[one.side].add_child(look.paragraph(one.side_name + "   ·   " + look.say("end.won" if won else "end.lost"), 1, 15, look.GOLD if won else look.SOFT, 640))
		var row: HBoxContainer = look.row(12)
		sides[one.side].add_child(row)
		var who: Label = look.paragraph(look.say("end.you") if one.me else one.who, 1, 15, look.INK, 640 if one.me else 500)
		who.size_flags_stretch_ratio = 0.7
		for words in [who, look.paragraph(one.role, 2, 15, look.SOFT)]:
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(words)


# What the players answered when the story asked them.
func _add_decided(into: VBoxContainer, decided: Array) -> void:
	if decided.is_empty():
		return
	into.add_child(look.gap(26))
	into.add_child(look.heading(look.say("end.decided")))
	for one in decided:
		into.add_child(look.gap(8))
		into.add_child(look.paragraph(one.asked, 2, 14, look.FAINT))
		into.add_child(look.paragraph(look.say("end.answer", {who = one.name, text = one.text}), 2, 16, look.INK))


# What the next mission is about, so that one wants to go on.
func _add_next(into: VBoxContainer, title: String, what: Dictionary, lines: int) -> void:
	var sheet: PanelContainer = look.told()
	into.add_child(sheet)
	_next = sheet
	var all: VBoxContainer = look.column(3)
	var cover: Texture2D = look.cover(what.get("pack", ""), what.get("scenario", ""))
	if cover != null and lines > 1:
		var beside: HBoxContainer = look.row(18)
		sheet.add_child(beside)
		beside.add_child(look.stand(cover, Vector2(112, 0), Color(look.OURS, 0.42)))
		all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		beside.add_child(all)
	else:
		sheet.add_child(all)
	var chapter: Dictionary = what.get("chapter", {})
	all.add_child(look.heading(look.say("end.next_mission", chapter) if not chapter.is_empty() else look.say("end.next_other"), look.ACCENT))
	var head: HBoxContainer = look.row(14)
	all.add_child(head)
	var name: Label = look.label(title, 20, look.INK, 640)
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	var facts: Label = look.label(look.facts(what, true), 13, look.SOFT)
	facts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(facts)
	if chapter.get("fork", false):
		all.add_child(look.paragraph(look.say("end.next_fork"), 1, 14, look.ACCENT))
	if str(what.get("about", "")) != "" and lines > 1:
		all.add_child(look.paragraph(what.about, lines, 15, look.SOFT))


# Which endings were found, and the best time.
func _add_record(into: VBoxContainer, record: Dictionary) -> void:
	var endings: Array = record.get("endings", [])
	var found := endings.filter(func(e: Dictionary) -> bool: return e.seen)
	# After a defeat, before any was found, there is nothing to list.
	if (endings.size() < 2 or found.is_empty()) and not record.has("best"):
		return
	into.add_child(look.gap(26))
	var halves: HBoxContainer = look.row(56)
	into.add_child(halves)
	var left: VBoxContainer = look.column(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(left)
	if endings.size() > 1 and not found.is_empty():
		left.add_child(look.heading(look.say("end.endings", {found = found.size(), all = endings.size()})))
		var grid := GridContainer.new()
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.columns = 2 if look.big < 1.3 else 1
		grid.add_theme_constant_override("h_separation", 24)
		grid.add_theme_constant_override("v_separation", 6)
		left.add_child(grid)
		# Only those that were found, the new one before all others. How many are left stands above.
		var fresh := found.filter(func(e: Dictionary) -> bool: return e.new)
		var known := found.filter(func(e: Dictionary) -> bool: return not e.new)
		for e in (fresh + known).slice(0, 6):
			grid.add_child(_ending_line(e))
		if found.size() > 6:
			left.add_child(look.label(look.say("page.more_problems", {count = found.size() - 6}), 14, look.FAINT))
	var right: VBoxContainer = look.column(8)
	right.custom_minimum_size.x = 330
	_numbers.resized.connect(func() -> void: right.custom_minimum_size.x = _numbers.size.x)      # one column with those above
	halves.add_child(right)
	if record.has("best"):
		right.add_child(look.heading(look.say("end.best")))
		var best: String = look.clock(record.best)
		if record.new_best:
			right.add_child(look.label(look.say("end.new_best", {time = best}), 16, look.GOLD, 620))
			right.add_child(look.label(look.say("end.before", {time = look.clock(record.before)}), 15, look.SOFT))
		else:
			right.add_child(look.label(best, 16, look.INK, 620))


# What the host changed from above. So nobody has to guess whether it was the battle or the host.
func _add_above(into: VBoxContainer, lines: Array) -> void:
	if lines.is_empty():
		return
	into.add_child(look.gap(26))
	into.add_child(look.heading(look.say("end.above")))
	into.add_child(look.gap(10))
	for line in lines.slice(0, MOST_ABOVE):
		var one: Label = look.paragraph(str(line), 2, 15, look.INK)
		into.add_child(one)
		into.add_child(look.gap(4))
	if lines.size() > MOST_ABOVE:
		into.add_child(look.label(look.say("page.more_problems", {count = lines.size() - MOST_ABOVE}), 14, look.FAINT))
	if ending.get("keep", false):
		into.add_child(look.gap(12))
		var row: HBoxContainer = look.row(16)
		_keep = look.button(look.say("end.keep"))
		_keep.pressed.connect(func() -> void:
			_keep.disabled = true
			keep.emit())
		row.add_child(_keep)
		_keep_says = look.paragraph(look.say("end.keep_about"), 3, 14, look.SOFT)
		_keep_says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_keep_says.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(_keep_says)
		into.add_child(row)


## What came of keeping it.
func kept(good: bool, text: String) -> void:
	if _keep == null:
		return
	_keep.disabled = good
	_keep.visible = not good
	_keep_says.text = text
	_keep_says.add_theme_color_override("font_color", look.GOOD if good else look.WARN)
	if good and not _buttons.is_empty():
		_buttons[0].grab_focus()


func _ending_line(e: Dictionary) -> HBoxContainer:
	var line: HBoxContainer = look.row(10)
	line.custom_minimum_size.x = 236
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(look.mark("done", look.GOOD, 18))
	var name: Label = look.paragraph(e.title, 2, 15, look.INK)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	if e.new:
		line.add_child(look.label(look.say("end.new"), 14, look.GOLD, 620))
	return line


## What came of putting the saved war back.
func answer(good: bool, what: String) -> void:
	if note == null:
		return
	note.answer(good, what)
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


## A score that changed in the very moment of the end.
func score(one: Dictionary) -> void:
	if _scores.has(str(one.get("counter", ""))):
		_scores[str(one.counter)].text = look.say("goals.count", {have = int(one.get("have", 0)), need = int(one.need)})


func _number(into: VBoxContainer, name: String, value: String) -> Label:
	var row: HBoxContainer = look.row(12)
	var left: Label = look.label(name, 16, look.SOFT)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var right: Label = look.label(value, 18, look.INK, 620)
	row.add_child(right)
	into.add_child(row)
	return right
