extends CanvasLayer
## The screen of Gods Eye View: what the host sees and presses while the battle goes on below. It only knows `mode`
## (gods_eye/mode.gd): it draws the picture it gets from there and says what the host wants with `said`. It changes nothing itself.
##
## Left is what can be brought in and who is there, right what is chosen, below what a click does. The middle belongs to the
## battle and lets the mouse through. What a click there means is decided in hand.gd.

signal said(message: Dictionary)       # for mode.hear: act, chosen, hold, go, keys, meanwhile, close
signal takes_top(down_to: float)      # how far down the first steps reach, 0 without them

const FILES := ["kit", "hand", "bring", "here", "chosen", "tell", "bar", "help"]
const TABS := ["bring", "here", "triggers", "tell"]
const NEEDED := {"bring": "units", "triggers": "triggers", "tell": "messages"}      # the right without which a tab is off
const TOP := 58.0
const GAP := 12.0
const WIDE := 300.0
## How long a line about something that was done stays. What went wrong stays longer.
const DID := 5.0
## These can't be taken back, so the line about them offers no undo: it would take back something else.
const FOR_GOOD := ["do", "say", "heal", "kill", "run", "time", "keep"]

var look: RefCounted
var settings: RefCounted               # settings.gd, or null
var load_part: Callable                # "screens/gods_eye/kit.gd" -> GDScript
var picture := {}

var kit: RefCounted
var hand: RefCounted
var tabs := {}                         # name of a tab -> what is in it
var chosen: Control
var bar: Control

var _mode                              # gods_eye/mode.gd
var _scripts := {}
var _why: Control                      # one line after it closed, or didn't open
var _memory := {}                      # what the host used last, for the next time in this game
var _root: Control
var _left: PanelContainer
var _tab := "bring"
var _tab_buttons := {}
var _off: Label
var _did: PanelContainer
var _did_label: Label
var _did_undo: Button
var _did_left := 0.0
var _did_good := false
var _help: Control
var keys_elsewhere := Callable()       # says whether the arrows, Enter and Escape belong to a question of the story
var _first: Control                    # the first steps, for a host who is new here
var _hidden := false
var _number := 0
var _for_good := {}                     # the numbers of such actions that are under way
var _keys_on := true


## False if a part of it is missing. Until `opened` nothing of it is there.
func setup(mode, the_look: RefCounted) -> bool:
	layer = 14                             # above what the story shows in a battle, below the game's pause menu
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	look = the_look
	_mode = mode
	settings = mode.settings
	load_part = mode.load_part
	for file in FILES:
		_scripts[file] = load_part.call("screens/gods_eye/%s.gd" % file)
		if not _scripts[file] is GDScript:
			_scripts = {}
			return false
	_scripts["triggers"] = load_part.call("screens/gods_eye/triggers.gd")
	return true


## Everything that the mode tells. It is there from `opened` to `closed`.
func show_message(message: Dictionary) -> void:
	match message.get("m", ""):
		"opened":
			_open()
		"closed", "refused":
			_close()
			if str(message.get("why", "")) != "":
				_say_line(str(message.why), look.WARN)
		"hint":
			# Once in each battle, for a host who may not know that this exists.
			if _root == null:
				_say_line(look.say("eye.hint.key", {"key": message.get("key", "")}), look.ACCENT)
		_:
			if _root != null:
				hear(message)


# Built anew each time, because the player may have changed how text looks, and another scenario has other units.
func _open() -> void:
	_close()
	if _scripts.is_empty():
		return
	picture = {}
	_hidden = false
	_keys_on = true
	kit = _scripts.kit.new()
	kit.look = look
	kit.words_list = _mode.words_list
	kit.unit_types = _mode.unit_types()
	kit.units = _mode.units
	kit.key = _mode.key.call()
	kit.actions = load_part.call("gods_eye/actions.gd").LIST
	kit.has_triggers = _scripts.triggers is GDScript
	kit.signs = load_part.call("screens/editor/symbols.gd").new()
	hand = _scripts.hand.new()
	hand.kit = kit
	hand.said.connect(_say_on)
	hand.changed.connect(func() -> void: show_picture(picture))
	hand.note.connect(func(text: String) -> void: _tell_did({"ok": false, "why": text}))
	hand.picked.connect(func(at: Array, who: Array) -> void:
		if tabs.has("triggers"):
			tabs.triggers.picked(at, who))
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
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
	_root.add_child(chosen)
	_make_bottom()
	if settings == null or settings.value("eye_first_steps"):
		_show_first()
	set_process(true)
	set_process_input(true)


func _close() -> void:
	set_process(false)
	set_process_input(false)
	for what in [_root, _why]:
		if what != null:
			remove_child(what)
			what.queue_free()
	_root = null
	_why = null
	_help = null
	if _first != null:
		takes_top.emit(0.0)
	_first = null
	chosen = null
	bar = null
	tabs = {}
	_tab_buttons = {}
	_for_good = {}
	_did_left = 0.0
	# These two hold each other.
	if hand != null:
		hand.kit = null
		for s in [hand.said, hand.changed, hand.note, hand.picked]:
			for c in s.get_connections():
				s.disconnect(c.callable)
	hand = null
	kit = null


# One line without the rest of the screen, such as why it doesn't open. It goes again by itself.
func _say_line(text: String, mark: Color) -> void:
	if _why != null:
		_why.queue_free()
	var pane: PanelContainer = look.pane(14, mark, Color(look.GLASS, 0.96))
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pane.offset_top = TOP + GAP
	var words: Label = look.paragraph(text, 3, 16, look.INK, 520)
	words.custom_minimum_size.x = 460
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(words)
	add_child(pane)
	_why = pane
	look.leave(pane, 6.0 * look.pace)


func _dress(what: Control) -> void:
	what.kit = kit
	what.hand = hand
	what.said.connect(_say_on)


# Everything the parts say comes through here. What is chosen and held is ours, the rest is for the mode.
func _say_on(message: Dictionary) -> void:
	match message.m:
		"tool":
			hand.take(message.action)
		"pick":
			hand.take({"a": "pick", "kind": message.get("kind", "point"), "text": message.get("text", "")})
		"choose":
			hand.choose(message.who, message.get("more", false))
		"act":
			_number += 1
			if message.action.get("a") in FOR_GOOD:
				_for_good[_number] = true
			said.emit(message.merged({"n": _number}))
		"undo", "redo":
			_number += 1
			_for_good[_number] = true
			said.emit(message.merged({"n": _number}))
		_:
			said.emit(message)


func _wide() -> float:
	return roundf(WIDE * (1.0 + (look.big - 1.0) * 0.45))


# --- What it is made of ------------------------------------------------------------------------

func _make_top() -> void:
	bar = _scripts.bar.new()
	_dress(bar)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = TOP
	bar.help.connect(show_help)
	bar.hide_panels.connect(func() -> void: hide_panels(not _hidden))
	_root.add_child(bar)


func _make_left() -> void:
	_left = kit.sheet()
	_left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left.offset_left = GAP
	_left.offset_right = GAP + _wide()
	_left.offset_top = TOP + GAP
	_left.offset_bottom = -GAP
	_root.add_child(_left)
	var all: VBoxContainer = look.column(10)
	_left.add_child(all)
	var row: HFlowContainer = look.flow(4)
	all.add_child(row)
	for name_ in TABS:
		var b: Button = kit.button(look.say("eye.tab." + name_), look.say("eye.tab.%s.tip" % name_))
		b.pressed.connect(open_tab.bind(name_))
		b.set_meta("id", "tab." + name_)
		row.add_child(b)
		_tab_buttons[name_] = b
	all.add_child(look.rule())
	_off = look.paragraph("", 6, 14, look.SOFT)
	all.add_child(_off)
	for name_ in TABS:
		if not _scripts[name_] is GDScript:
			_tab_buttons[name_].hide()
			continue
		var made: Control = _scripts[name_].new()
		if name_ == "triggers":
			made.look = look
			made.say = look.say
			made.said.connect(_say_on)
		else:
			_dress(made)
		if name_ == "bring":
			made.settings = settings
			made.memory = _memory
		made.size_flags_vertical = Control.SIZE_EXPAND_FILL
		all.add_child(made)
		tabs[name_] = made
	open_tab(_memory.get("tab", "bring"))


func _make_bottom() -> void:
	var low: VBoxContainer = look.column(8)
	low.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.offset_left = _wide() + GAP * 2
	low.offset_right = -_wide() - GAP * 2
	low.offset_top = -GAP
	low.offset_bottom = -GAP
	_root.add_child(low)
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
	low.add_child(bar.make_low())
	_root.resized.connect(_fit)
	_fit.call_deferred()


func _fit() -> void:
	# Asked for at the end of a frame, in which everything may have been closed again.
	if _root == null or bar == null:
		return
	bar.fit(_root.size.x, _root.size.x - (_wide() + GAP * 2) * 2)


# --- From the mode -----------------------------------------------------------------------------

func hear(message: Dictionary) -> void:
	match str(message.get("m", "")):
		"picture":
			show_picture(message.get("picture", message))
		"pointed":
			hand.hear(message)
			_look_whether_it_fits()
			bar.show_pointed()
		"clicked", "boxed", "dragged":
			_let_go_of_keys()
			hand.hear(message)
		"did":
			_tell_did(message)
		"note":
			# What the host should know without having asked, such as an order that came to nothing. It isn't theirs to undo.
			_tell_did({"ok": false, "text": message.get("text", "")})


# What is held gets the word of the part that places things: whether there is room, and why not. The view colours it.
func _look_whether_it_fits() -> void:
	var fits := {}
	if hand.held.get("a") == "place" and hand.pointed.get("at") is Array and kit.units != null and kit.units.has_method("fits"):
		fits = kit.units.fits(hand.held.units, hand.held.side, hand.pointed.at)
	var why := "" if fits.get("ok", true) else str(fits.get("why", ""))
	var good: bool = fits.get("ok", true)
	hand.note_here = str(fits.get("note", "")) if good else why
	if good != hand.good:
		hand.good = good
		hand.hold_again(why)


func show_picture(now: Dictionary) -> void:
	if bar == null or now.is_empty():
		return
	picture = now
	kit.picture = now
	hand.see(now)
	bar.fill(now)
	chosen.fill(now)
	_did_undo.visible = _can_undo()
	_open_tab_now()
	if _first != null:
		_first.fill()


func _tell_did(message: Dictionary) -> void:
	var good: bool = message.get("ok", false)
	var text := str(message.get("text", "") if good else message.get("why", message.get("text", "")))
	if text == "":
		return
	_did_label.text = look.plain(text, 200)
	_did.mark = look.GOOD if good else look.WARN
	_did_good = good and not _for_good.erase(int(message.get("n", 0)))
	_did_undo.visible = _can_undo()
	_did_left = DID * look.pace * (1.0 if good else 1.8)
	_did.reset_size()
	_did.show()


func _can_undo() -> bool:
	return _did_good and str(picture.get("undo", "")) != ""


func _process(seconds: float) -> void:
	var on := get_viewport().gui_get_focus_owner() == null and _help == null
	if on != _keys_on:
		_keys_on = on
		said.emit({"m": "keys", "on": on})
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
	_open_tab_now()


# Only the open one is filled, so the others cost nothing.
func _open_tab_now() -> void:
	var why: String = kit.why_not(NEEDED.get(_tab, ""))
	_off.text = why
	_off.visible = why != ""
	for n in tabs:
		tabs[n].visible = n == _tab and why == ""
	if tabs.has(_tab) and why == "" and not picture.is_empty():
		tabs[_tab].fill(picture)


func begin_trigger(who: Array, at = null) -> void:
	if tabs.has("triggers"):
		hide_panels(false)
		open_tab("triggers")
		tabs.triggers.begin(who, at)


## Without the panels the whole battlefield can be seen. The bar at the top and the line at the bottom stay.
func hide_panels(yes: bool) -> void:
	_hidden = yes
	_left.visible = not yes
	chosen.away = yes
	chosen.fill(picture)
	bar.panels_hidden(yes)
	_let_go_of_keys()


func show_help() -> void:
	if _help != null:
		_help.queue_free()
		_help = null
		return
	_help = _scripts.help.new()
	_help.kit = kit
	_help.closed.connect(show_help)
	_root.add_child(_help)


func _show_first() -> void:
	_first = _scripts.help.First.new()
	_first.kit = kit
	_first.hand = hand
	_first.done.connect(func() -> void:
		_first.queue_free()
		_first = null
		takes_top.emit(0.0)
		if settings != null:
			settings.put("eye_first_steps", false))
	_first.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_first.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_first.offset_top = TOP + GAP
	_root.add_child(_first)
	takes_top.emit(_first.offset_top + _first.get_combined_minimum_size().y + GAP)


# --- Keys --------------------------------------------------------------------------------------

func _let_go_of_keys() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()


func _is_writing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _input(event: InputEvent) -> void:
	# A click gives the keys back to the camera, unless it is into a line to write in.
	if event is InputEventMouseButton and not event.pressed:
		_after_click.call_deferred()
	if not event is InputEventKey or not event.pressed or hand == null:
		return
	if _key(event):
		get_viewport().set_input_as_handled()


func _after_click() -> void:
	if is_inside_tree() and not _is_writing():
		_let_go_of_keys()


# True if the key was for us.
func _key(event: InputEventKey) -> bool:
	var ctrl := event.is_command_or_control_pressed()
	var code := event.keycode
	# A question of the story comes first, once the player answers it with the keys.
	if keys_elsewhere.is_valid() and code in [KEY_ESCAPE, KEY_UP, KEY_DOWN, KEY_ENTER, KEY_KP_ENTER] and keys_elsewhere.call():
		return false
	if code == KEY_ESCAPE:
		if not event.echo:
			step_back()
		return true
	if _help != null:
		if code == KEY_F1:
			show_help()
		return not code in [KEY_TAB, KEY_ENTER, KEY_SPACE, KEY_UP, KEY_DOWN]
	if ctrl and code == KEY_F:
		find()
		return true
	if _is_writing():
		return false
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
			KEY_D:
				if not event.echo and not who.is_empty():
					chosen.copy()
			_:
				if code < KEY_1 or code > KEY_9 or who.is_empty():
					return false
				_memory["set%d" % (code - KEY_0)] = who.duplicate()
				_tell_did({"ok": true, "text": look.say("eye.set.kept", {"number": code - KEY_0})})
				_for_good_line()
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
		hand.hear(hand.pointed.merged({"m": "clicked", "button": "left", "shift": event.shift_pressed}, true))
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
		_tell_did({"ok": false, "why": look.say("eye.set.empty", {"number": number})})
	elif who == hand.chosen and not again:
		chosen.go_there()
	else:
		hand.choose(who)


# The line that shows now is about nothing that could be taken back.
func _for_good_line() -> void:
	_did_good = false
	_did_undo.hide()


func _first_focus() -> void:
	hide_panels(false)
	_tab_buttons[_tab].grab_focus()


## To the search of the open list. Triggers and messages have none, so from there it leads to what can be brought in.
func find() -> void:
	hide_panels(false)
	if not _tab in ["bring", "here"]:
		open_tab("bring")
	if tabs[_tab].visible:
		tabs[_tab].search.grab_focus()
		tabs[_tab].search.select_all()


## Escape: always only the last thing. Whoever keeps pressing it ends up with their team again.
func step_back() -> void:
	# Whoever is just pulling something wants only that to stop.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		said.emit({"m": "drop"})
		return
	if _help != null:
		show_help()
	elif _is_writing() or get_viewport().gui_get_focus_owner() != null:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit and focus.has_meta("search") and focus.text != "":
			focus.clear()
			focus.text_changed.emit("")
		else:
			_let_go_of_keys()
	elif not hand.held.is_empty():
		hand.take({})
	elif _tab == "triggers" and tabs.has("triggers") and tabs.triggers.busy():
		tabs.triggers.step_back()
	elif not hand.chosen.is_empty():
		hand.choose([])
	elif _hidden:
		hide_panels(false)
	else:
		said.emit({"m": "close"})
