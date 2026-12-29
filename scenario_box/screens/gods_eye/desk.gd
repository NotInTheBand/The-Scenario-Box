extends Control
## One set of panels: left what can be brought in and who is there, right what is chosen, above and below the bars. The host
## has it over the battle in 3D, and once more in the second window, over the flat map (`flat`, second.gd). Both show the same
## battle with the same hand. The middle lets the mouse through to whatever is behind it.

const TABS := ["mission", "bring", "here", "triggers", "tell"]
const NEEDED := {"bring": "units", "triggers": "triggers", "tell": "messages"}      # the right without which a tab is off
const TOP := 58.0
const GAP := 12.0
const WIDE := 316.0
const NARROW := 360.0                  # with less between the panels, only one of them is open at a time
const MOST_NUMBERS := 3                # of the mission, below the tabs. Its own tab has all of them
const LOW := 640.0                     # below this height, at normal text size, there is little room in the middle
## How long a line about something that was done stays. What went wrong stays longer.
const DID := 5.0

var panel                              # panel.gd, to which everything is said
var flat := false                      # in the second window
var look: RefCounted
var kit: RefCounted                    # each has its own, because the second window may show less
var hand: RefCounted
var picture := {}
var tabs := {}                         # name of a tab -> what is in it
var chosen: Control
var bar: Control

var _scripts := {}
var _memory := {}                      # what the host used last, for the next time in this game
var _left: PanelContainer
var _tab := "bring"
var _tab_buttons := {}
var _off: Label
var _mission := {}                     # what the mission has for this player, as talk.gd says it
var _age := 0.0                        # seconds since it is there
var _mission_in := 0.0                 # seconds until we look again
var _numbers: VBoxContainer            # its numbers, below the tabs whatever is open, where there is room
var _spend: VBoxContainer              # what the mission gives to spend, below the tabs whatever is open
var _spent := []
var _card: Control                     # says once that there is only so much
var _did: PanelContainer
var waits := {}                        # as in panel.gd
var _waits: Label                      # what the battle still owes us, one line above what came of something
var _high: VBoxContainer                # under the top bar
var _corner: Control                   # overview.gd, the small map. null: not wanted
var _ground: RefCounted                # and what is on it
var _low: VBoxContainer                 # above the lower edge
var _did_label: Label
var _did_undo: Button
var _did_go: Button                  # leads to what a note is about
var _go := {}
var _did_left := 0.0
var _did_good := false
var _help: Control
var _command: Control                  # the sheet for the AI commander, which is then `_help`, too
var _calls: Control                    # players who ask the host to look
var _first: Control                    # the first steps, for a host who is new here
var _tidy: PanelContainer              # the question whether those with nothing to do may go
var _tidy_who := []
var _hidden := false
var _left_first := true                # in a narrow window: the left panel is the open one
var _last_chosen := []
var _fitted := []
var _keys_on := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_top()
	_make_left()
	chosen = _scripts.chosen.new()
	_dress(chosen)
	chosen.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	chosen.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chosen.offset_left = -_wide() - GAP
	chosen.offset_right = -GAP
	chosen.offset_top = TOP + GAP
	chosen.offset_bottom = -GAP
	chosen.when_something.connect(func(who: Array) -> void: begin_trigger(who))
	add_child(chosen)
	if not flat:
		# The host has the goals in the story tab. The players' own list would lie over the battle.
		panel.covers_goals.emit(true)
	_make_bottom()
	_calls = _scripts.calls.new()
	_calls.look = look
	_calls.kit = kit
	_calls.said.connect(_say_on)
	_high.add_child(_calls)
	if not flat:
		_high.minimum_size_changed.connect(func() -> void:
			var high := _high.get_combined_minimum_size().y
			panel.covers_top.emit(TOP + GAP * 2 + high if high > 0.0 else 0.0))
		_low.resized.connect(func() -> void: panel.covers_bottom.emit(_low.size.y + GAP * 2))
	chosen.reaches.connect(_room_for_first, CONNECT_DEFERRED)
	if not flat and (panel.settings == null or panel.settings.value("eye_first_steps")):
		_show_first()
	if _memory.get("corner", false):
		show_corner.call_deferred(true)
	resized.connect(_fit)
	_fit.call_deferred()
	if _memory.get("hidden_flat" if flat else "hidden", false):
		hide_panels(true)
	_show_mission()


func _dress(what: Control) -> void:
	what.kit = kit
	what.hand = hand
	what.said.connect(_say_on)


func _say_on(message: Dictionary) -> void:
	if message.m == "call_for":
		if panel.calls_for.is_valid():
			panel.calls_for.call(message.call)
		_show_mission()
		if _first != null:
			_first.called()
		return
	panel.say_on(message, self)


func _wide() -> float:
	return roundf(WIDE * (1.0 + (look.big - 1.0) * 0.45))


# --- What it is made of ------------------------------------------------------------------------

func _make_top() -> void:
	bar = _scripts.bar.new()
	bar.flat = flat
	_dress(bar)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = TOP
	bar.help.connect(show_help)
	bar.tidy.connect(show_tidy)
	bar.hide_panels.connect(func() -> void: hide_panels(not _hidden))
	add_child(bar)


func _make_left() -> void:
	_left = kit.sheet()
	_left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left.offset_left = GAP
	_left.offset_right = GAP + _wide()
	_left.offset_top = TOP + GAP
	_left.offset_bottom = -GAP
	add_child(_left)
	var all: VBoxContainer = look.column(10)
	_left.add_child(all)
	var row: HFlowContainer = look.flow(4)
	all.add_child(row)
	for name_ in TABS:
		var b: Button = kit.button(look.say("eye.tab." + name_), look.say("eye.tab.%s.tip" % name_))
		b.pressed.connect(func() -> void:
			_left_first = true
			open_tab(name_)
			_arrange())
		b.set_meta("id", "tab." + name_)
		row.add_child(b)
		_tab_buttons[name_] = b
	all.add_child(look.rule())
	_spend = look.column(4)
	_spend.set_meta("id", "limit.spend")
	_spend.hide()
	all.add_child(_spend)
	_numbers = look.column(4)
	all.add_child(_numbers)
	_off = look.paragraph("", 6, 14, look.SOFT)
	all.add_child(_off)
	for name_ in TABS:
		if not _scripts[name_] is GDScript:
			_tab_buttons[name_].hide()
			continue
		var made: Control = _scripts[name_].new()
		_dress(made)
		if name_ == "triggers":
			panel.dress_triggers(made)
		if name_ == "here":
			made.wants_commander.connect(show_commander)
		if name_ == "bring":
			made.settings = panel.settings
			made.memory = _memory
		made.size_flags_vertical = Control.SIZE_EXPAND_FILL
		all.add_child(made)
		tabs[name_] = made
	open_tab(_memory.get("tab", "bring"))


func _make_bottom() -> void:
	_high = look.column(8)
	_high.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_high.offset_left = _wide() + GAP * 2
	_high.offset_right = -_wide() - GAP * 2
	_high.offset_top = TOP + GAP
	_high.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_high)
	var low: VBoxContainer = look.column(8)
	_low = low
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.offset_left = _wide() + GAP * 2
	low.offset_right = -_wide() - GAP * 2
	low.offset_top = -GAP
	low.offset_bottom = -GAP
	add_child(low)
	_did = kit.sheet(look.GOOD)
	_did.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# It comes where the host is clicking. Only its button may be in the way.
	_did.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_did.hide()
	low.add_child(_did)
	var row: HBoxContainer = look.row(12)
	_did.add_child(row)
	_did_label = look.label("", 15, look.INK, 520)
	_did_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_did_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_did_label)
	_did_undo = kit.button(look.say("eye.undo"), look.say("eye.undo.tip"))
	_did_undo.pressed.connect(func() -> void: _say_on({"m": "undo"}))
	row.add_child(_did_undo)
	_did_go = kit.button(look.say("eye.chosen.go"), "")
	_did_go.set_meta("id", "did.go")
	_did_go.pressed.connect(func() -> void: _say_on(_go))
	row.add_child(_did_go)
	_did_go.hide()
	low.add_child(bar.make_low())
	_waits = look.paragraph("", 2, 14, look.SOFT, 560)
	_waits.set_meta("id", "waits")
	_waits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waits.add_theme_color_override("font_outline_color", look.GLASS)
	_waits.add_theme_constant_override("outline_size", 6)
	_high.add_child(_waits)
	show_waits(waits)


func _fit() -> void:
	_fitted = []
	_arrange()


func _place_did() -> void:
	# In a low window what came of something stands at the top. With the orders and the hint it would cover the middle, where
	# the host has just clicked.
	# Folded panels leave room below.
	var to: VBoxContainer = _high if size.y < LOW * look.big and _left.anchor_bottom > 0.0 else _low
	if _did.get_parent() != to:
		_did.reparent(to, false)
		if to == _low:                     # at the top it comes last, so that it pushes no button away from under the mouse
			to.move_child(_did, 0)


# One line where it fits, or else several.
func _fit_did() -> void:
	var most: float = size.x + _low.offset_right - _low.offset_left - 28.0 - (_did_undo.get_combined_minimum_size().x + 12.0 if _did_undo.visible else 0.0) - (_did_go.get_combined_minimum_size().x + 12.0 if _did_go.visible else 0.0)
	var need := _did_label.get_theme_font("font").get_string_size(_did_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _did_label.get_theme_font_size("font_size")).x + 4.0
	_did_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if need > most else TextServer.AUTOWRAP_OFF
	_did_label.custom_minimum_size.x = maxf(most, 80.0) if need > most else 0.0


# Where both panels would leave no room between them, only one is open: whoever is chosen, or the left one again after a
# press on one of its tabs. Then nothing but these tabs is left of it.
func _arrange() -> void:
	if _tidy != null and hand.chosen != _tidy_who:
		end_tidy()
	if hand.chosen != _last_chosen:
		_last_chosen = hand.chosen.duplicate()
		_left_first = _last_chosen.is_empty() or _tab == "triggers" and tabs.has("triggers") and tabs.triggers.busy()
	var narrow: bool = size.x - (_wide() + GAP * 2) * 2 < NARROW * _wide() / WIDE
	var folded := narrow and not _left_first
	chosen.away = _hidden or narrow and _left_first
	chosen.visible = not chosen.away and not hand.chosen.is_empty()
	var now := [size, narrow, folded, _hidden]
	if now == _fitted:
		return
	_fitted = now
	_left.visible = not _hidden
	var all: Control = _left.get_child(0)
	all.get_child(1).visible = not folded       # the line under the tabs
	_left.anchor_bottom = 0.0 if folded else 1.0
	_left.offset_bottom = _left.offset_top if folded else -GAP
	_open_tab_now()
	var side := _wide() + GAP * 2
	var left := GAP if folded else side
	var right := GAP if narrow and not folded else side
	_low.offset_left = left
	_low.offset_right = -right
	_high.offset_left = side
	_high.offset_right = -right
	bar.fit(size.x, size.x - left - right)
	_place_did()
	_fit_did()


# --- What there is -----------------------------------------------------------------------------

func show_picture(now: Dictionary) -> void:
	picture = now
	kit.picture = now
	_arrange()
	bar.fill(now)
	chosen.fill(now)
	_show_limits()
	_calls.show_calls(now.get("others") if now.get("others") is Dictionary else {})
	_did_undo.visible = _can_undo()
	if not hand.chosen.is_empty() and _did.visible and _did_label.text == kit.told(look.say("eye.need_chosen")):
		_did.hide()          # they have done what it asks for
	_open_tab_now()
	if _help != null and _help == _command:
		_command.fill()
	if _first != null:
		_first.fill()
	if _corner != null:
		_ground.take_units(now, hand.chosen)
		_ground.view.refresh_over()
		_corner.refresh()
		_room_for_first()


## What came of something, or why it didn't. `for_good`: it can't be taken back.
func tell_did(message: Dictionary, for_good := false) -> void:
	var good: bool = message.get("ok", false)
	var text := str(message.get("text", "") if good else message.get("why", message.get("text", "")))
	if text == "":
		return
	_did_label.text = kit.told(text)
	_did.mark = look.GOOD if good or message.get("good", false) else look.WARN
	_go = message.get("go", {})
	_did_go.visible = not _go.is_empty()
	_did_good = good and not for_good
	_did_undo.visible = _can_undo()
	_did_left = DID * look.pace * (1.0 if good else 1.8)
	_fit_did()
	_did.reset_size()
	_did.show()


## A window without the battle has to wait for it. Nothing here takes the hand away: whoever goes on, goes on.
func show_waits(now: Dictionary) -> void:
	waits = now
	var many := int(now.get("count", 0))
	var what := ""
	if now.get("open", true) == false:
		what = "eye.waits.broken"
	elif many > 0:
		what = "eye.waits.slow" if now.get("slow", false) else "eye.waits"
	elif now.get("behind", false):
		what = "eye.waits.behind"
	_waits.visible = what != ""
	_waits.text = look.say(what, {"count": many}) if what != "" else ""
	_waits.add_theme_color_override("font_color", look.WARN if what in ["eye.waits.broken", "eye.waits.slow"] else look.INK)


func _can_undo() -> bool:
	return _did_good and str(picture.get("undo", "")) != ""


func _process(seconds: float) -> void:
	var on := get_viewport().gui_get_focus_owner() == null and _help == null
	if on != _keys_on and not flat:
		_keys_on = on
		_say_on({"m": "keys", "on": on})
	_age += seconds
	_mission_in -= seconds
	if _mission_in <= 0.0:
		_mission_in = 0.2
		_show_mission()
		_room_for_first()
		if not flat:                       # also for a battle that began after us
			panel.covers_bottom.emit(_low.size.y + GAP * 2)
	if _did_left > 0.0:
		_did_left -= seconds
		if _did_left <= 0.0:
			_did.hide()


# --- What the host does ------------------------------------------------------------------------

func act(action: Dictionary) -> void:
	_say_on({"m": "act", "action": action})


func open_tab(name_: String) -> void:
	_tab = name_ if tabs.has(name_) else "bring"
	_memory["tab"] = _tab
	name_ = _tab
	for n in _tab_buttons:
		look.light_chip(_tab_buttons[n], n == name_)
		# Narrower than other buttons, so that all four stand in one row.
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var box: StyleBoxFlat = _tab_buttons[n].get_theme_stylebox(state)
			box.content_margin_left = 7
			box.content_margin_right = 7
	_open_tab_now()


# The mission's own numbers and buttons have a tab, but only while there are any. It is the first thing a player sees up here
# if they can call for something, because that is what the maker made for them.
func _show_mission() -> void:
	if not tabs.has("mission"):
		return
	_mission = panel.mission.call() if panel.mission.is_valid() else {}
	var calls: Array = _mission.get("calls", [])
	var numbers: Array = _mission.get("numbers", [])
	var there := not calls.is_empty() or not numbers.is_empty()
	_tab_buttons.mission.visible = there
	kit.can_call = not calls.is_empty()
	if not calls.is_empty() and not _memory.has("saw_mission"):
		_memory["saw_mission"] = true
		if _age < 3.0:                     # later they are in the middle of something else
			open_tab("mission")
	elif not there and _tab == "mission":
		open_tab("bring")
	elif calls.any(func(c: Dictionary) -> bool: return c.lit) and not flat and (_tab != "mission" or not tabs.mission.visible):
		if _hidden:                        # the keys lead through them
			hide_panels(false)
		_left_first = true
		open_tab("mission")
		_arrange()
	if tabs.mission.visible:
		tabs.mission.show_mission(_mission)
	_numbers.visible = not numbers.is_empty() and _tab != "mission" and size.y >= LOW * look.big and _left.anchor_bottom > 0.0
	if _numbers.visible:
		numbers = numbers.slice(0, MOST_NUMBERS)
		while _numbers.get_child_count() > numbers.size():
			var last := _numbers.get_child(-1)
			_numbers.remove_child(last)
			last.queue_free()
		while _numbers.get_child_count() < numbers.size():
			_numbers.add_child(_scripts.mission.number_row(look, 14))
		for i in numbers.size():
			_scripts.mission.show_number(_numbers.get_child(i), numbers[i])


# With limits only the tabs that have something, and what there is to spend.
func _show_limits() -> void:
	var free: bool = kit.is_free()
	if free and _spent.is_empty():
		return
	for one in [["bring", kit.may("place")], ["triggers", free], ["tell", free or kit.may("say") or not kit.allowance.effects().is_empty()]]:
		_tab_buttons[one[0]].visible = one[1] and tabs.has(one[0])
	if not _tab_buttons[_tab].visible:
		for n in ["bring", "tell", "here"]:
			if _tab_buttons[n].visible:
				open_tab(n)
				break
	var all: Array = kit.allowance.resources()
	_spend.visible = not all.is_empty() and _left.anchor_bottom > 0.0
	var now := [free, all]
	if now != _spent:
		_spent = now
		kit.clear(_spend)
		for one in all:
			_spend.add_child(_resource(one))
	if not free and not flat and not _memory.has("saw_limits"):
		_memory["saw_limits"] = true
		_card = kit.sheet(look.GOLD)
		_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var row: HBoxContainer = look.row(14)
		_card.add_child(row)
		var words: Label = look.paragraph(look.say("eye.limit.card" if not all.is_empty() else "eye.limit.card.times"), 4, 15, look.INK, 520)
		words.custom_minimum_size.x = maxf(160.0, minf(look.px(330), size.x + _high.offset_right - _high.offset_left - look.px(130)))
		row.add_child(words)
		var shut: Button = kit.button(look.say("eye.first.close"))
		shut.set_meta("id", "limit.close")
		shut.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		shut.pressed.connect(_card.queue_free)
		row.add_child(shut)
		_high.add_child(_card)


func _resource(one: Dictionary) -> Control:
	var row: HBoxContainer = look.row(8)
	row.tooltip_text = look.say("eye.limit.left", {"what": one.title, "n": one.have})
	row.add_child(kit.allowance.sign_box(one.sign, look.GOLD, 16))
	var title: Label = look.label(one.title, 15, look.INK, 560)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	if one.back > 0.0:
		var back: Label = look.label(look.say("eye.limit.back", {"n": int(one.back)}), 13, look.SOFT)
		back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(back)
	row.add_child(look.label(str(one.have), 18, look.GOLD if one.have > 0 else look.WARN, 700))
	return row


# Only the open one is filled, so the others cost nothing.
func _open_tab_now() -> void:
	# With limits the tab also stands for shells and smoke alone.
	var why: String = kit.why_not(NEEDED.get(_tab, "") if kit.is_free() or _tab != "tell" or kit.may("say") else "effects")
	var folded: bool = _left.anchor_bottom == 0.0
	_off.text = why
	_off.visible = why != "" and not folded
	for n in tabs:
		tabs[n].visible = n == _tab and why == "" and not folded
	_spend.visible = not _spent.is_empty() and not _spent[1].is_empty() and not folded
	if tabs.has(_tab) and why == "" and not folded and not picture.is_empty():
		tabs[_tab].fill(picture)


func begin_trigger(who: Array, at = null) -> void:
	if tabs.has("triggers"):
		if _hidden:
			hide_panels(false)
		_left_first = true
		open_tab("triggers")
		_arrange()
		tabs.triggers.begin(who, at)


## Without the panels the whole battlefield can be seen. The bar at the top and the line at the bottom stay.
func hide_panels(yes: bool) -> void:
	_hidden = yes
	_memory["hidden_flat" if flat else "hidden"] = yes
	_arrange()
	chosen.fill(picture)
	bar.panels_hidden(yes)
	let_go_of_keys()
	_room_for_first()


## The host goes back to their team. Whoever has done all first steps doesn't need them again.
func leave() -> void:
	if _first != null and _first.nearly():
		_first.done.emit()


## Who could go when the battle gets heavy. They are chosen, so that the host sees them, and nothing happens before a yes.
func show_tidy() -> void:
	end_tidy()
	# Somewhere else only the battle knows it, and answers a moment later.
	if kit.units.has_method("ask_idle"):
		kit.units.ask_idle(_ask_whether_to_tidy)
	else:
		_ask_whether_to_tidy(kit.units.idle())


func _ask_whether_to_tidy(idle: Dictionary) -> void:
	if not is_inside_tree() or _tidy != null or idle.get("ok", true) == false:
		return
	if idle.who.is_empty():
		tell_did({"ok": false, "why": look.say("eye.tidy.nobody")})
		return
	_did_left = 0.0
	_did.hide()
	_tidy_who = idle.who.duplicate()
	hand.choose(_tidy_who)
	_tidy = kit.sheet(look.WARN)
	_tidy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_low.add_child(_tidy)
	_low.move_child(_tidy, 0)
	var all: VBoxContainer = look.column(10)
	_tidy.add_child(all)
	var names: Array = _tidy_who.slice(0, 3).map(func(n: String) -> String: return kit.group_name(n))
	var who := ", ".join(PackedStringArray(names))
	if _tidy_who.size() > names.size():
		who = look.say("eye.tidy.more", {"who": who, "count": _tidy_who.size() - names.size()})
	var frees := PackedStringArray()
	for what in ["men", "vehicles"]:
		if int(idle.get(what, 0)) > 0:
			frees.append(kit.count(what, int(idle[what]), int(idle[what])))
	var words: Label = look.paragraph(look.say("eye.tidy.ask", {"who": who, "frees": ", ".join(frees)}), 4, 15, look.INK, 520)
	words.custom_minimum_size.x = minf(look.px(420), size.x - (_wide() + GAP * 2) * 2 - 28.0)
	all.add_child(words)
	var row: HFlowContainer = look.flow(8)
	all.add_child(row)
	var yes: Button = kit.button(look.say("eye.tidy.yes"))
	yes.set_meta("id", "tidy.yes")
	yes.pressed.connect(func() -> void:
		var go := _tidy_who.filter(func(n: String) -> bool: return picture.get("groups", {}).has(n))
		end_tidy()
		if not go.is_empty():
			act({"a": "remove", "who": go}))
	row.add_child(yes)
	var no: Button = kit.button(look.say("eye.tidy.no"))
	no.set_meta("id", "tidy.no")
	no.pressed.connect(func() -> void:
		end_tidy()
		hand.choose([]))
	row.add_child(no)


## The question was about those who were chosen for it, so it goes when others are.
func end_tidy() -> void:
	if _tidy != null:
		_tidy.queue_free()
		_tidy = null


func show_help() -> void:
	if _help != null:
		_help.queue_free()
		_help = null
		return
	_help = _scripts.help.new()
	_help.kit = kit
	_help.closed.connect(show_help)
	add_child(_help)


## The sheet for the AI commander. Like the one with the keys, it lies over everything until it is closed.
func show_commander(side: String) -> void:
	if _help != null:
		show_help()
	_command = _scripts.commander.new()
	_command.kit = kit
	_command.side = side
	_command.said.connect(_say_on)
	_command.closed.connect(show_help)
	_help = _command
	add_child(_help)


func _show_first() -> void:
	_first = _scripts.help.First.new()
	_first.kit = kit
	_first.hand = hand
	_first.where = panel.where
	kit.next_step = _next_step
	_first.done.connect(func() -> void:
		_first.queue_free()
		_first = null
		if panel.settings != null:
			panel.settings.put("eye_first_steps", false))
	# In the corner where nothing of the story or of the chosen ones comes up.
	_first.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_first.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_first.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_first.offset_right = -GAP
	_first.offset_bottom = -GAP
	_first.custom_minimum_size.x = _wide()
	add_child(_first)


# The next of the first steps in a line, while their box has no room: that is just when the first unit stands there.
func _next_step(chosen_ones: bool) -> String:
	return _first.next_in_words(chosen_ones) if _first != null and not _first.visible and not _hidden else ""


# The first steps make way for the chosen ones, and come back when there is room.
func _room_for_first() -> void:
	if _first != null:
		var room: float = size.y - GAP * 2.0 - chosen.lowest()
		if not _first.small:               # its lines only find their height once they are on the screen
			_first.high = _first.get_combined_minimum_size().y
		_first.small = room <= maxf(_first.high, 1.0)
		_first.visible = room > _first.get_combined_minimum_size().y
	if _corner != null:
		_corner.visible = _first == null and not _hidden and chosen.lowest() < size.y - GAP * 2.0 - _corner.size.y


## The whole battle, small, in the corner of the view from above: for hosts with a single monitor.
func show_corner(yes: bool) -> void:
	_memory["corner"] = yes
	if yes == (_corner != null) or flat:
		return
	if not yes:
		_corner.queue_free()
		_corner = null
		_ground = null
		return
	_ground = _scripts.ground.new()
	_ground.setup(kit, panel.load_part)
	_ground.small = true
	_corner = panel.load_part.call("screens/editor/overview.gd").new()
	_corner.setup(look, _ground.symbols, _ground.view, panel.where)
	var camera: Callable = _ground.view.draw_over
	var ground := _ground
	_ground.view.draw_over = func(on: Control) -> void:
		ground.draw_dots(on)
		ground.draw_calls(on, picture)
		camera.call(on)
	_corner.go.connect(func(at: Vector2) -> void: _say_on({"m": "go", "at": [at.x, at.y]}))
	add_child(_corner)
	var wide := minf(_wide(), size.y * 0.36)
	_corner.size = Vector2(wide, wide)
	_corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, int(GAP))
	_ground.take_land(panel.land())
	if _first != null:                     # whoever asks for the map has read them
		_first.done.emit()
	show_picture(picture)


# --- Keys --------------------------------------------------------------------------------------

func let_go_of_keys() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()


func hand_is_full() -> void:
	if not _is_writing():
		let_go_of_keys()


func _is_writing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _input(event: InputEvent) -> void:
	# A click gives the keys back to the camera, unless it is into a line to write in.
	if event is InputEventMouseButton and not event.pressed:
		_after_click.call_deferred()
	if not event is InputEventKey or not event.pressed:
		return
	# The key may be the one that takes all this away.
	var window := get_viewport()
	if _key(event):
		window.set_input_as_handled()


func _after_click() -> void:
	if is_inside_tree() and not _is_writing():
		let_go_of_keys()


# True if the key was for us.
func _key(event: InputEventKey) -> bool:
	var ctrl := event.is_command_or_control_pressed()
	var code := event.keycode
	# Over the battle the game's own window hears this key (main.gd). This one it doesn't.
	if flat and OS.get_keycode_string(code) == kit.key:
		if not event.echo:
			_say_on.call_deferred({"m": "window", "on": false} if event.shift_pressed else {"m": "close"} if picture.get("inside", false) else {"m": "inside"})
		return true
	# A question of the story comes first, once the player answers it with the keys. It stands over the battle.
	if not flat and panel.keys_elsewhere.is_valid() and code in [KEY_ESCAPE, KEY_UP, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER] and panel.keys_elsewhere.call():
		return false
	# In a match the game's own chat opens over us with Enter. While somebody writes there, every key is theirs.
	if not flat and _is_writing() and not panel.is_ancestor_of(get_viewport().gui_get_focus_owner()):
		return false
	if code == KEY_ESCAPE:
		if not event.echo:
			step_back()
		return true
	if _help != null:
		if code == KEY_F1:
			show_help()
		return not _is_writing() and not code in [KEY_TAB, KEY_ENTER, KEY_SPACE, KEY_UP, KEY_DOWN]
	if ctrl and code == KEY_F:
		find()
		return true
	if _is_writing():
		return false
	# "Where I look" has the keys while a trigger waits for its place. Whoever wants to look somewhere else first just flies there.
	if not flat and not ctrl and not event.alt_pressed and hand.held.get("a") == "pick" and code in [KEY_W, KEY_A, KEY_S, KEY_D]:
		let_go_of_keys()
	var in_panels := get_viewport().gui_get_focus_owner() != null
	var who: Array = hand.chosen
	if ctrl:
		match code:
			KEY_Z:
				_say_on({"m": "redo" if event.shift_pressed else "undo"})
			KEY_Y:
				_say_on({"m": "redo"})
			KEY_A:
				hand.choose(kit.groups_of(kit.own_side()))
			KEY_C:
				if who.is_empty():
					return false
				_memory["copied"] = who.duplicate()
			KEY_V:
				var them: Array = _memory.get("copied", []).filter(func(n) -> bool: return picture.get("groups", {}).has(n))
				if them.is_empty():
					return false
				if not event.echo:
					hand.choose(them)
					chosen.copy()
			KEY_D:
				if not event.echo and not who.is_empty():
					chosen.copy()
			_:
				if code < KEY_1 or code > KEY_9 or who.is_empty():
					return false
				_memory["set%d" % (code - KEY_0)] = who.duplicate()
				tell_did({"ok": true, "text": look.say("eye.set.kept", {"number": code - KEY_0})}, true)
		return true
	if event.alt_pressed and code >= KEY_1 and code <= KEY_9:
		_choose_set(code - KEY_0, event.echo)
		return true
	if code == KEY_TAB:
		if not in_panels:
			_first_focus()
			return true
		return false
	if code in [KEY_ENTER, KEY_KP_ENTER] and not in_panels and not hand.held.is_empty() and not event.echo:
		var there: Dictionary = hand.pointed
		# Whoever plays without a mouse, and hasn't flown anywhere yet, points at nothing. They mean the middle.
		if not flat and not there.get("at") is Array and there.get("who", "") == "":
			there = there.merged({"at": panel.where().get("at")}, true)
		panel.hear(there.merged({"m": "clicked", "button": "left", "shift": event.shift_pressed}, true))
		return true
	if in_panels and code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		return false
	if event.echo or event.alt_pressed:
		return false
	if code >= KEY_1 and code <= KEY_9:
		return bar.order_by_key(code - KEY_1)
	match code:
		KEY_R:
			if hand.held.is_empty():
				return false
			hand.turn(-15.0 if event.shift_pressed else 15.0)
		KEY_SPACE:
			if not picture.get("alone", false):
				return false
			act({"a": "time", "paused": not picture.get("paused", false)})
		KEY_DELETE, KEY_BACKSPACE:
			if not who.is_empty():
				chosen.remove()
		KEY_F:
			if not who.is_empty():
				chosen.go_there()
		KEY_L:
			if not who.is_empty():
				chosen.lock()
		KEY_H:
			hide_panels(not _hidden)
		KEY_M:
			show_corner(_corner == null)
		KEY_F1:
			show_help()
		_:
			return false
	return true


# Groups that the host put on a number. Again, with the same ones chosen, leads the camera there.
func _choose_set(number: int, again: bool) -> void:
	var there: Dictionary = picture.get("groups", {})
	var who: Array = _memory.get("set%d" % number, []).filter(func(n: String) -> bool: return there.has(n))
	if who.is_empty():
		tell_did({"ok": false, "why": look.say("eye.set.empty", {"number": number})})
	elif who == hand.chosen and not again:
		chosen.go_there()
	else:
		hand.choose(who)


func _first_focus() -> void:
	hide_panels(false)
	_tab_buttons[_tab].grab_focus()


## To the search of the open list. Triggers and messages have none, so from there it leads to what can be brought in.
func find() -> void:
	hide_panels(false)
	if not _tab in ["bring", "here"]:
		open_tab("bring")
	_left_first = true
	_arrange()
	if tabs[_tab].visible:
		tabs[_tab].search.grab_focus()
		tabs[_tab].search.select_all()


## Escape: always only the last thing. Whoever keeps pressing it ends up with their team again.
func step_back() -> void:
	# Whoever is just pulling something wants only that to stop.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return _say_on({"m": "drop"})
	if _help != null:
		show_help()
	elif _is_writing() or get_viewport().gui_get_focus_owner() != null:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit and focus.has_meta("search") and focus.text != "":
			focus.clear()
			focus.text_changed.emit("")
		else:
			let_go_of_keys()
	elif not hand.held.is_empty():
		hand.take({})
	elif _tab == "triggers" and tabs.has("triggers") and tabs.triggers.busy():
		tabs.triggers.step_back()
	elif not hand.chosen.is_empty():
		hand.choose([])
	elif _hidden:
		hide_panels(false)
	elif not flat:
		_say_on({"m": "close"})
