extends CanvasLayer
## The Scenarios page: what there is to play on the left, the chosen one on the right.
##
## It gets `entries`, a list of Dictionaries, and asks nothing else of anyone:
##   pack, scenario     names, handed back by `play`
##   title, about, group   text; `group` is the heading above it in the list
##   minutes, players   numbers of minutes and of the players it was tried with, may be missing
##   picture            Texture2D, or missing: then a sketch is drawn from `plan` (see plan.gd)
##   mods               names of other mods it needs
##   problems           why it can't be played; empty when it can
##   lacks              names of those of `mods` that aren't there or are off, may be missing
##   progress           {won, times, best, endings: [{title, seen}]}, may be missing
##   received           {keep, days}: it came from another player and goes away in so many days, unless it is kept. Missing for all others

signal play(pack: String, scenario: String)
signal closed
## The player wants to make a scenario of their own.
signal build
## Lobbies of our own, with others.
signal together
## Only for what came from another player.
signal keep(pack: String, yes: bool)
signal delete(pack: String)
## What our mod manager adds.
signal manager

const LIST_WIDE := 400.0

var look: RefCounted
var plan_script: GDScript
var tips: RefCounted
var entries := []
## Shown instead of Play when nothing can be started at all, for example after an update of the game.
var blocked := ""

var _root: Control
var _list: VBoxContainer
var _tip: Control             # the line about our mod manager at the bottom
var _detail: Control
var _rows: Array[Button] = []
var _chosen := -1
var _chosen_name := []      # pack and scenario, because `entries` may be new


func _ready() -> void:
	layer = 51
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.025, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var all: VBoxContainer = look.column()
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	all.offset_left = look.EDGE
	all.offset_right = -look.EDGE
	all.offset_top = 56
	all.offset_bottom = -34
	_root.add_child(all)
	all.add_child(look.label(look.say("page.title"), 36, look.INK, 700, 1))
	all.add_child(look.gap(26))
	var middle: HBoxContainer = look.row(48)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(middle)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = LIST_WIDE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	middle.add_child(scroll)
	_list = look.column(2)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_detail = look.column()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(_detail)
	all.add_child(look.gap(14))
	_tip = tips.line("blocked" if blocked != "" else "page")
	all.add_child(_tip)
	all.add_child(look.gap(14))
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	var back: Button = look.button(look.say("page.back"))
	back.pressed.connect(close)
	foot.add_child(back)
	var keys: Label = look.label(look.say("page.keys"), 13, look.FAINT, 500)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(keys)
	var ours: Button = look.button(look.say("page.manager"))
	ours.pressed.connect(func() -> void: manager.emit())
	foot.add_child(ours)
	var others: Button = look.button(look.say("page.together"))
	others.pressed.connect(func() -> void: together.emit())
	foot.add_child(others)
	var own: Button = look.button(look.say("page.build"))
	own.pressed.connect(func() -> void: build.emit())
	foot.add_child(own)
	fill()


## Shows `entries` anew and keeps the chosen one. If it is gone, its neighbour, and at first the one that isn't finished.
func fill() -> void:
	var before := _chosen
	var name_before := _chosen_name
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_chosen = -1
	if entries.is_empty():
		_show_empty()
		return
	var group = null
	for i in entries.size():
		var entry: Dictionary = entries[i]
		if entry.get("group", "") != group:
			if group != null:
				_list.add_child(look.gap(20))
			group = entry.get("group", "")
			var name: Label = look.heading(group, look.GOLD.lerp(look.FAINT, 0.35))
			name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			_list.add_child(name)
			_list.add_child(look.gap(6))
		var made := _row(entry, i)
		_rows.append(made)
		_list.add_child(made)
	var first := -1
	for i in entries.size():
		var same: bool = [entries[i].pack, entries[i].scenario] == name_before
		if same or (first < 0 and before < 0 and not _progress(entries[i]).get("won", false)):
			first = i
	choose(first if first >= 0 else clampi(before, 0, entries.size() - 1))


func _row(entry: Dictionary, i: int) -> Button:
	var made := Button.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.custom_minimum_size.y = 62
	made.clip_contents = true
	made.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT))
	made.add_theme_stylebox_override("hover", look.box(Color(1, 1, 1, 0.05)))
	made.add_theme_stylebox_override("pressed", look.box(Color(1, 1, 1, 0.08)))
	var focus: StyleBoxFlat = look.box(Color(1, 1, 1, 0.08))
	focus.border_width_left = 2
	focus.border_color = look.GOLD
	made.add_theme_stylebox_override("focus", focus)
	var inside: HBoxContainer = look.row(12)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 16
	inside.offset_right = -14
	made.add_child(inside)
	var both: VBoxContainer = look.column(1)
	both.alignment = BoxContainer.ALIGNMENT_CENTER
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.add_child(both)
	var title: Label = look.label(entry.title, 19, look.INK, 560)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	both.add_child(title)
	var bad := not (entry.get("problems", []) as Array).is_empty()
	var state: Label = look.label(_state(entry), 13, look.WARN if bad else look.FAINT, 480)
	state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	both.add_child(state)
	if not bad and _progress(entry).get("won", false):
		var tick: Control = look.mark("done", look.GOOD, 20)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(tick)
	made.focus_entered.connect(choose.bind(i))
	made.pressed.connect(func() -> void:
		choose(i)
		if _was_double(i):
			_play())
	return made


var _last_click := [-1, 0]

func _was_double(i: int) -> bool:
	var now := Time.get_ticks_msec()
	var yes: bool = _last_click[0] == i and now - _last_click[1] < 400
	_last_click = [i, now]
	return yes


func _state(entry: Dictionary) -> String:
	if not (entry.get("problems", []) as Array).is_empty():
		return look.say("state.problem")
	var progress := _progress(entry)
	if progress.get("won", false):
		return look.say("state.won", {time = look.clock(progress.best)}) if progress.has("best") else look.say("state.won_only")
	return look.say("state.tried") if int(progress.get("times", 0)) > 0 else look.say("state.new")


static func _progress(entry: Dictionary) -> Dictionary:
	var progress = entry.get("progress")
	return progress if progress is Dictionary else {}


# The page may have been filled anew since this was asked for.
func _focus(row: Variant) -> void:
	if is_instance_valid(row) and row.is_inside_tree():
		row.grab_focus()


func choose(i: int) -> void:
	if i == _chosen or i < 0 or i >= entries.size():
		return
	_chosen = i
	_chosen_name = [entries[i].pack, entries[i].scenario]
	if not _rows[i].has_focus():
		_focus.call_deferred(_rows[i])
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	_detail.add_child(_sheet(entries[i]))
	# One line about it is enough at a time.
	tips.rest(_tip, not (entries[i].get("lacks", []) as Array).is_empty())


func _sheet(entry: Dictionary) -> Control:
	var sheet: PanelContainer = look.pane(1)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.cut = 0.0
	var all: VBoxContainer = look.column()
	sheet.add_child(all)
	var picture: Control
	if entry.get("picture") is Texture2D:
		picture = TextureRect.new()
		picture.texture = entry.picture
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		picture = plan_script.new()
		picture.look = look
		picture.content = entry.get("plan", {})
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.custom_minimum_size.y = 150
	all.add_child(picture)
	all.add_child(look.rule())

	var frame := MarginContainer.new()
	for side in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, 30)
	for side in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 24)
	all.add_child(frame)
	var under: VBoxContainer = look.column(22)
	frame.add_child(under)
	var halves: HBoxContainer = look.row(44)
	# Room for the usual amount of text, so the picture keeps its size from one scenario to the next.
	halves.custom_minimum_size.y = 196
	under.add_child(halves)

	var story: VBoxContainer = look.column(8)
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(story)
	story.add_child(look.paragraph(entry.title, 2, 30, look.INK, 660))
	story.add_child(look.label(_facts(entry), 14, look.GOLD, 520))
	story.add_child(look.gap(2))
	story.add_child(look.paragraph(entry.get("about", ""), 5, 16, look.SOFT))

	var problems: Array = entry.get("problems", [])
	var side: VBoxContainer = look.column(8)
	side.custom_minimum_size.x = 270
	halves.add_child(side)
	if problems.is_empty():
		_add_progress(side, _progress(entry))
	else:
		side.custom_minimum_size.x = 380
		side.add_child(look.heading(look.say("page.problems"), look.WARN))
		for problem in problems.slice(0, 4):
			side.add_child(look.paragraph(problem, 3, 14, look.INK))
		if problems.size() > 4:
			side.add_child(look.label(look.say("page.more_problems", {count = problems.size() - 4}), 14, look.FAINT))

	if entry.get("received") is Dictionary:
		var received: HBoxContainer = look.row(12)
		under.add_child(received)
		_add_received(received, entry)

	if not (entry.get("lacks", []) as Array).is_empty():
		under.add_child(tips.line("needs"))
	var foot: HBoxContainer = look.row(20)
	under.add_child(foot)
	var needs: Array = entry.get("mods", [])
	var words: String = look.say("page.data_only") if needs.is_empty() else look.say("page.needs_mods", {mods = ", ".join(needs)})
	if blocked != "":
		words = blocked
	elif needs.is_empty() and not problems.is_empty():
		# It may have been refused because it does hold code, so nothing good is said about it.
		words = ""
	var about_mods: Label = look.paragraph(words, 2, 14, look.WARN if blocked != "" else look.FAINT)
	about_mods.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(about_mods)
	var won: bool = _progress(entry).get("won", false)
	var go: Button = look.button(look.say("page.again" if won else "page.play"), true)
	go.custom_minimum_size.x = 170
	go.disabled = blocked != "" or not problems.is_empty()
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(_play)
	foot.add_child(go)
	return sheet


func _facts(entry: Dictionary) -> String:
	var out := PackedStringArray()
	if int(entry.get("minutes", 0)) > 0:
		out.append(look.say("page.minutes", {count = int(entry.minutes)}))
	var players: Array = entry.get("players", [])
	if players.size() > 0:
		var most := int(players.max())
		if most <= 1:
			out.append(look.say("page.one_player"))
		else:
			var least := int(players.min())
			out.append(look.say("page.two_players" if most - least == 1 else "page.players", {least = least, most = most}))
	return "   ·   ".join(out)


func _add_progress(into: VBoxContainer, progress: Dictionary) -> void:
	into.add_child(look.heading(look.say("page.progress")))
	if int(progress.get("times", 0)) == 0:
		into.add_child(look.label(look.say("page.not_played"), 15, look.SOFT))
		return
	if progress.has("best"):
		into.add_child(look.label(look.say("page.best", {time = look.clock(progress.best)}), 15, look.INK))
	into.add_child(look.label(look.say("page.played_once" if int(progress.times) == 1 else "page.played", {count = int(progress.times)}), 15, look.INK))
	var endings: Array = progress.get("endings", [])
	if endings.size() > 1:
		into.add_child(look.gap(4))
		into.add_child(look.heading(look.say("page.endings")))
		for ending in endings.slice(0, 5):
			var line: HBoxContainer = look.row(10)
			var seen: bool = ending.get("seen", false)
			line.add_child(look.mark("done" if seen else "open", look.GOOD if seen else look.FAINT, 18))
			var name: Label = look.label(ending.title if seen else look.say("page.unseen"), 15, look.INK if seen else look.FAINT)
			name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(name)
			into.add_child(line)


func _add_received(into: HBoxContainer, entry: Dictionary) -> void:
	var kept: bool = entry.received.get("keep", false)
	var days := int(entry.received.get("days", 0))
	var words: String = look.say("received.kept") if kept else look.say("received.goes_soon") if days < 2 \
		else look.say("received.goes", {count = days})
	_fill_received(into, words, "received.unkeep" if kept else "received.keep", func() -> void: keep.emit(entry.pack, not kept),
		"received.delete", func() -> void: _ask_delete(into, entry))


# In the same place, so that nothing else moves. "No" lies where "Delete" was, so a double click does no harm.
func _ask_delete(into: HBoxContainer, entry: Dictionary) -> void:
	_fill_received(into, look.say("received.sure"), "received.yes", func() -> void: delete.emit(entry.pack),
		"received.no", func() -> void: _add_received(into, entry)).grab_focus()


# Gives the second button.
func _fill_received(into: HBoxContainer, words: String, one: String, does_one: Callable, two: String, does_two: Callable) -> Button:
	for child in into.get_children():
		into.remove_child(child)
		child.queue_free()
	var text: Label = look.paragraph(words, 2, 14, look.SOFT)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	into.add_child(text)
	var first: Button = look.button(look.say(one))
	first.pressed.connect(does_one)
	into.add_child(first)
	var second: Button = look.button(look.say(two))
	second.pressed.connect(does_two)
	into.add_child(second)
	return second


func _show_empty() -> void:
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	_list.add_child(look.label(look.say("page.empty"), 19, look.INK, 560))
	_list.add_child(look.gap(6))
	_list.add_child(look.paragraph(look.say("page.empty_help"), 6, 15, look.SOFT))
	_list.add_child(look.gap(14))
	_list.add_child(tips.line("empty", true))
	tips.rest(_tip, true)


func _play() -> void:
	var entry: Dictionary = entries[_chosen]
	if blocked == "" and (entry.get("problems", []) as Array).is_empty():
		play.emit(entry.pack, entry.scenario)


func close() -> void:
	closed.emit()


func _input(event: InputEvent) -> void:
	# The sheet about the manager lies over the page and has the keys.
	if not visible or not event is InputEventKey or not event.pressed or get_parent().get("_manager") != null:
		return
	var used := true
	match event.keycode:
		KEY_ESCAPE:
			close()
		KEY_UP, KEY_W:
			_step(-1)
		KEY_DOWN, KEY_S:
			_step(1)
		KEY_ENTER, KEY_KP_ENTER:
			# On a row, Enter plays. Elsewhere it presses the button that has the focus.
			used = _chosen >= 0 and _rows[_chosen].has_focus()
			if used and not event.echo:
				_play()
		_:
			used = false
	if used and is_inside_tree():
		get_viewport().set_input_as_handled()


func take_focus() -> void:
	if _chosen >= 0 and _chosen < _rows.size():
		_rows[_chosen].grab_focus()


func _step(by: int) -> void:
	if not _rows.is_empty():
		_rows[wrapi(_chosen + by, 0, _rows.size())].grab_focus()
