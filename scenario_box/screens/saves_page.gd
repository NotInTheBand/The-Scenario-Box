extends CanvasLayer
## Every save of every scenario in one place, made like the Scenarios page: the saves on the left, the chosen one on the right.
## It decides nothing. `entries`, the newest first:
##   pack, scenario, slot   handed back by the signals. `pack` is "" if the scenario isn't there any more
##   title, group           of the scenario, and of the pack it comes from
##   time                   how long the battle had been going on, in seconds. Missing if the save doesn't say
##   made                   when it was saved, as a unix time
##   why                    why it can't go on, missing if it can
##   says                   what a mod tells about its own save, in one or two sentences. May be missing
##   people                 how many people played, 1 if missing
##   for_lobby              whether a lobby can be opened from it. May be missing
##   level                  "easy", "normal" or "hard", may be missing
##   size                   bytes on the disk
##   picture, plan          as on the Scenarios page

signal go_on(entry: Dictionary)
signal with_others(entry: Dictionary)
signal forget(entry: Dictionary)
signal closed

const LIST_WIDE := 420.0

var look: RefCounted
var plan_script: GDScript
var land := Callable()         # for plan.gd
var entries := []
## [pack, scenario] of the one whose saves were asked for, or [].
var only_of := []
var blocked := ""

var _middle: HBoxContainer
var _nothing: Control
var _keys: Label
var _chips: HFlowContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _all := true
var _rows: Array[Button] = []
var _shown := []               # for each row, its entry
var _at := -1
var _asks := false             # whether to delete is being asked
var _last_click := [-1, 0]


func _ready() -> void:
	layer = 52
	process_mode = Node.PROCESS_MODE_ALWAYS
	_all = only_of.is_empty()
	add_child(look.shade())
	var all: VBoxContainer = look.page_column()
	add_child(all)
	all.add_child(look.head(look.say("saves.title")))
	all.add_child(look.gap(24))
	_middle = look.row(40)
	_middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(_middle)
	_nothing = look.empty(look.say("saves.empty"), look.say("saves.empty_help"), false, 190.0 if look.big < 1.3 else 90.0, "pages/empty")
	all.add_child(_nothing)
	var left: VBoxContainer = look.column(10)
	_middle.add_child(left)
	_chips = look.flow()
	left.add_child(_chips)
	var scroll: ScrollContainer = look.scroll()
	scroll.custom_minimum_size.x = LIST_WIDE
	left.add_child(scroll)
	_list = look.column(2)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_detail = look.column()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_middle.add_child(_detail)
	all.add_child(look.gap(28))
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	var back: Button = look.button(look.say("page.back"))
	back.pressed.connect(func() -> void: closed.emit())
	foot.add_child(back)
	_nothing.set_meta("first", back)
	_keys = look.keys("")
	foot.add_child(_keys)
	fill()


## Shows `entries` anew. The chosen one stays, or its neighbour if it is gone.
func fill() -> void:
	var before: String = _shown[_at].slot if _at >= 0 else ""
	var row_before := _at
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_shown.clear()
	_at = -1
	var here := entries.filter(func(e: Dictionary) -> bool: return [e.pack, e.scenario] == only_of)
	# After the last one of this scenario was deleted, the others are what is left to look at.
	_all = _all or here.is_empty()
	_fill_chips(here)
	_middle.visible = not entries.is_empty()
	_nothing.visible = entries.is_empty()
	_keys.text = look.say("page.keys_empty" if entries.is_empty() else "saves.keys")
	if entries.is_empty():
		_empty(_detail)
		_nothing.get_meta("first").grab_focus.call_deferred()
		return
	var day := ""
	for entry: Dictionary in entries if _all else here:
		var its := _day(entry.made)
		if its != day:
			if day != "":
				_list.add_child(look.gap(20))
			day = its
			_list.add_child(look.group(look.say("saves." + its)))
			_list.add_child(look.gap(6))
		_add_row(entry)
	var same := _shown.find_custom(func(e: Dictionary) -> bool: return e.slot == before)
	_choose(same if same >= 0 else clampi(row_before, 0, _rows.size() - 1))


func _fill_chips(here: Array) -> void:
	_empty(_chips)
	_chips.visible = not only_of.is_empty() and not here.is_empty() and here.size() < entries.size()
	if not _chips.visible:
		return
	for one in [[false, look.plain(here[0].title, 40)], [true, look.say("saves.all")]]:
		var b: Button = look.chip(one[1], _all == one[0])
		b.pressed.connect(func() -> void:
			_all = one[0]
			fill())
		_chips.add_child(b)


func _add_row(entry: Dictionary) -> void:
	var made: Button = look.list_row()
	var inside: HBoxContainer = look.row(12)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 16
	inside.offset_right = -14
	made.add_child(inside)
	# The heading above says which day it was.
	var under: String = look.at_clock(entry.made).substr(11) if look.days_ago(entry.made) in [0, 1] else look.when(entry.made)
	if entry.has("why"):
		under = look.say("saves.row_not", {when = under})
	elif entry.has("time"):
		under = look.say("saves.row", {when = under, time = look.clock(entry.time)})
	inside.add_child(look.two_lines(entry.title, under, look.WARN if entry.has("why") else look.FAINT))
	var row := _rows.size()
	made.focus_entered.connect(_choose.bind(row))
	made.pressed.connect(func() -> void:
		_choose(row)
		var now := Time.get_ticks_msec()
		var twice: bool = _last_click[0] == row and now - _last_click[1] < 400
		_last_click = [row, now]
		if twice:
			_go_on())
	_list.add_child(made)
	_rows.append(made)
	_shown.append(entry)


func _choose(row: int) -> void:
	if row == _at or row < 0 or row >= _rows.size():
		return
	if _at >= 0:
		look.choose_row(_rows[_at], false)
	look.choose_row(_rows[row], true)
	_at = row
	_asks = false
	if not _rows[row].has_focus():
		(func() -> void:
			if _at >= 0:
				_rows[_at].grab_focus()).call_deferred()
	_empty(_detail)
	_detail.add_child(_sheet(_shown[row]))


func _sheet(entry: Dictionary) -> Control:
	var sheet: PanelContainer = look.pane(14)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
		picture.land = land
		picture.content = entry.get("plan", {})
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.custom_minimum_size.y = 90 if look.big < 1.3 else 40
	all.add_child(picture)
	var frame := MarginContainer.new()
	for side in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, 16)
	frame.add_theme_constant_override("margin_top", 22)
	frame.add_theme_constant_override("margin_bottom", 12)
	all.add_child(frame)
	var under: VBoxContainer = look.column(22)
	frame.add_child(under)
	var halves: HBoxContainer = look.row(44)
	halves.custom_minimum_size.y = 150 if look.big < 1.3 else 0
	under.add_child(halves)

	var story: VBoxContainer = look.column(8)
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(story)
	if entry.get("group", "") != "":
		story.add_child(look.paragraph(entry.group, 1, 13, look.FAINT, 560))
	story.add_child(look.paragraph(entry.title, 2, 30, look.INK, 660))
	story.add_child(look.paragraph(look.say("saves.saved", {when = look.when(entry.made)}), 2, 14, look.ACCENT, 520))
	story.add_child(look.gap(2))
	if entry.has("why"):
		story.add_child(look.paragraph(look.again(entry.why), 4, 16, look.WARN))
	elif entry.get("says", "") != "":
		story.add_child(look.paragraph(entry.says, 3, 16, look.SOFT))

	var side: VBoxContainer = look.column(8)
	side.custom_minimum_size.x = 270
	halves.add_child(side)
	side.add_child(look.heading(look.say("saves.in_it")))
	var facts := PackedStringArray()
	if entry.has("time"):
		facts.append(look.say("saves.time", {time = look.clock(entry.time)}))
	var people := int(entry.get("people", 1))
	facts.append(look.say("page.one_player") if people <= 1 else look.say("page.exactly", {most = people}))
	if entry.get("level", "") in ["easy", "normal", "hard"]:
		facts.append(look.say("saves.level", {level = look.say("level." + entry.level)}))
	if int(entry.get("size", 0)) > 0:
		facts.append(_size(int(entry.size)))
	for fact in facts:
		side.add_child(look.paragraph(fact, 2, 15, look.INK))

	var sure: Label = look.paragraph(look.say("saved.sure"), 2, 15, look.WARN)
	sure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	under.add_child(sure)
	_detail.set_meta("sure", sure)
	# In large text three long buttons need two lines.
	var foot: HFlowContainer = look.flow(20 if look.big < 1.3 else 10)
	foot.alignment = FlowContainer.ALIGNMENT_END
	under.add_child(foot)
	_fill_foot(foot, entry)
	return sheet


# "No" lies where "Delete" was and is as wide, so a double click does no harm. What is right of it stays.
func _fill_foot(foot: HFlowContainer, entry: Dictionary) -> void:
	var wide := 0.0
	if _asks and _detail.has_meta("delete") and is_instance_valid(_detail.get_meta("delete")):
		wide = _detail.get_meta("delete").size.x
	_empty(foot)
	_detail.get_meta("sure").visible = _asks
	if _asks:
		var yes: Button = look.button(look.say("received.yes"))
		yes.pressed.connect(func() -> void: forget.emit(entry))
		foot.add_child(yes)
	var no: Button = look.button(look.say("received.no" if _asks else "saved.delete"))
	no.pressed.connect(_ask.bind(not _asks))
	no.custom_minimum_size.x = maxf(no.custom_minimum_size.x, wide)
	foot.add_child(no)
	if _asks:
		no.grab_focus.call_deferred()
	else:
		_detail.set_meta("delete", no)
	var both: bool = entry.get("for_lobby", false) and not entry.has("why")
	if both:
		var with_: Button = look.button(look.say("saves.with_others"))
		with_.disabled = blocked != ""
		with_.pressed.connect(func() -> void: with_others.emit(entry))
		foot.add_child(with_)
	var on: Button = look.button(look.say("saves.alone" if both else "saves.continue"), true)
	on.custom_minimum_size.x = 170
	on.disabled = blocked != "" or entry.has("why")
	on.pressed.connect(_go_on)
	foot.add_child(on)
	_detail.set_meta("foot", foot)


func _ask(yes: bool) -> void:
	_asks = yes
	_fill_foot(_detail.get_meta("foot"), _shown[_at])
	if not yes:
		_rows[_at].grab_focus()


func _go_on() -> void:
	if _at >= 0 and blocked == "" and not _shown[_at].has("why"):
		go_on.emit(_shown[_at])


func _day(made: float) -> String:
	var days: int = look.days_ago(made)
	return "today" if days <= 0 else "yesterday" if days == 1 else "earlier"


static func _size(bytes: int) -> String:
	return "%d MB" % roundi(bytes / 1048576.0) if bytes >= 1048576 else "%d KB" % maxi(1, bytes / 1024)


static func _empty(what: Control) -> void:
	for child in what.get_children():
		what.remove_child(child)
		child.queue_free()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	var on_row := _at >= 0 and _rows[_at].has_focus()
	match event.keycode:
		KEY_ESCAPE:
			if _asks:
				_ask(false)
			else:
				closed.emit()
		KEY_UP, KEY_W, KEY_DOWN, KEY_S when not _rows.is_empty():
			_rows[wrapi(_at + (-1 if event.keycode in [KEY_UP, KEY_W] else 1), 0, _rows.size())].grab_focus()
		KEY_DELETE when _at >= 0 and not _asks:
			_ask(true)
		KEY_ENTER, KEY_KP_ENTER when on_row:
			if not event.echo:
				_go_on()
		_:
			return
	if is_inside_tree():
		get_viewport().set_input_as_handled()
