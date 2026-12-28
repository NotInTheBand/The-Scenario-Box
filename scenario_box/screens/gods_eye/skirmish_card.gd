extends CanvasLayer
## In the lobby of a normal skirmish: whether the host wants Gods Eye View in this match, and what the others say to it.
## Only the one who leads the lobby sees it. A small button at the right, where the game's page is empty, opens the card.
## Also for a skirmish alone, on the page where it is started ("menu"): whether the mode is going to work, and the choice
## between it and a battle in a second program. And in such a battle ("far"), when the key is pressed.
## It decides nothing: `said` goes to gods_eye/skirmish.gd, and `show_state` tells what came of it.

signal said(on: bool)
signal chose(view: bool)               # alone: Gods Eye View, or the second program

const LAYER := 51                    # above the game's main menu and lobby, which fill the window
const LAYER_IN_BATTLE := 47          # below the pages that open from the pause menu
const TOP := 114.0                   # below the button of our mod manager
const WIDE := 320.0

var look: RefCounted
var key := func() -> String: return ""

var _state := {}
var _sheet: PanelContainer
var _tag: Button
var _first: Button                   # gets the focus
var _open := false
var _back: Control                   # who had the focus before


func setup(look_: RefCounted) -> void:
	look = look_
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


## `state` as `look` in gods_eye/skirmish.gd says it. Anything but a lobby hides the card.
func show_state(state: Dictionary) -> void:
	if state.get("place") != "lobby":
		_open = false
	if state == _state:
		return
	_state = state
	layer = LAYER_IN_BATTLE if state.get("place") == "far" else LAYER
	_build()


## The key was pressed in a battle that runs in a second program. Pressed again, it goes.
func tell(state: Dictionary) -> void:
	if _state.get("place") == "far":
		return _put_away()
	_back = get_viewport().gui_get_focus_owner()
	show_state(state)
	_first.grab_focus()


func _put_away() -> void:
	show_state({"place": ""})
	_give_back()


func _give_back() -> void:
	if is_instance_valid(_back) and _back.is_inside_tree():
		_back.grab_focus()
	_back = null


## The key of Gods Eye View, pressed in the lobby or on the page before a skirmish. There it leads to the choice and back.
func toggle() -> void:
	if _state.get("place") == "lobby":
		_turn(not _open)
	elif is_there() and _first != null:
		if _first.has_focus():
			_give_back()
		else:
			_back = get_viewport().gui_get_focus_owner()
			_first.grab_focus()


## In the lobby, open or as the small button, or on the page before a skirmish.
func is_there() -> bool:
	return _state.get("place") in ["lobby", "menu"]


func is_open() -> bool:
	return _open


## New settings of the player.
func build_anew() -> void:
	_build()


func _turn(open: bool) -> void:
	var by := get_viewport().gui_get_focus_owner()
	if open and not _open:
		_back = by
	_open = open
	_build()
	if open:
		_first.grab_focus()
	else:
		_give_back()


func _build() -> void:
	var held: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var ours := held != null and _sheet != null and _sheet.is_ancestor_of(held)
	for old in [_sheet, _tag]:
		if old != null:
			old.queue_free()
	_sheet = null
	_tag = null
	_first = null
	if _state.get("place") in ["menu", "far"]:
		_build_alone()
		if ours and _first != null:
			_first.grab_focus()
		return
	if _state.get("place") != "lobby":
		return
	if not _open:
		_tag = look.chip(look.say("eye.lobby.tag", {"state": look.say("eye.lobby.short." + _state.state)}), false)
		_tag.focus_mode = Control.FOCUS_NONE      # the game goes from button to button of its own
		_tag.pressed.connect(_turn.bind(true))
		_put(_tag)
		return
	_sheet = look.pane(18.0, look.ACCENT)
	_sheet.custom_minimum_size.x = minf(WIDE * look.big, 460.0)
	var all: VBoxContainer = look.column(10)
	_sheet.add_child(all)
	all.add_child(look.heading(look.say("eye.lobby.title")))
	all.add_child(look.paragraph(look.say("eye.lobby.about", {"key": key.call()}), 8, 14, look.SOFT))
	var can: bool = not _state.state in ["nobody_asks", "elsewhere", "unfit"]
	var switch: Button = look.button(look.say("eye.lobby.off" if _state.wanted else "eye.lobby.on"), can and not _state.wanted)
	switch.disabled = not can and not _state.wanted
	switch.pressed.connect(func() -> void: said.emit(not _state.wanted))
	var now: Label = look.paragraph(look.say("eye.lobby.now." + _state.state, {"yes": _state.yes, "all": _state.all, "left": maxi(_state.all - _state.yes, 0)}), 8, 14,
		{"yes": look.GOOD, "no": look.WARN}.get(_state.state, look.INK), 560)
	all.add_child(now)
	all.add_child(switch)
	var close: Button = look.button(look.say("eye.lobby.close"))
	close.pressed.connect(_turn.bind(false))
	all.add_child(close)
	_first = close if switch.disabled else switch
	_put(_sheet)
	if ours:
		_first.grab_focus()


# One look says whether it is going to work, and one click changes it.
func _build_alone() -> void:
	var works: bool = _state.state in ["window", "held"]
	_sheet = look.pane(18.0, look.GOOD if works else look.WARN)
	_sheet.custom_minimum_size.x = minf(WIDE * look.big, 460.0)
	var all: VBoxContainer = look.column(10)
	_sheet.add_child(all)
	all.add_child(look.heading(look.say("eye.lobby.title")))
	all.add_child(look.paragraph(look.say("eye.alone.yes" if works else "eye.alone.no", {"key": key.call()}), 3, 17, look.GOOD if works else look.WARN, 600))
	all.add_child(look.paragraph(look.say("eye.alone." + _state.state, {"key": key.call(), "names": look.plain(_state.names, 160)}), 9, 14, look.INK))
	if _state.can:
		var view: bool = _state.state != "window"
		_first = look.button(look.say("eye.alone.view" if view else "eye.alone.smooth"), view)
		_first.pressed.connect(func() -> void:
			var far: bool = _state.place == "far"
			chose.emit(view)
			if far:
				_put_away())
		if _state.place == "menu":
			_first.focus_mode = Control.FOCUS_ALL
		all.add_child(_first)
	if _state.place == "far":
		var close: Button = look.button(look.say("eye.lobby.close"))
		close.pressed.connect(_put_away)
		all.add_child(close)
		_first = close                 # not the choice, because Space and Enter belong to the battle a moment before
	_put(_sheet)


func _put(what: Control) -> void:
	what.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	what.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	what.offset_left = -24
	what.offset_right = -24
	what.offset_top = TOP
	add_child(what)


# Esc closes the card, not the lobby, and leads from the choice back to the game's page.
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _open:
		_turn(false)
	elif _state.get("place") == "far":
		_put_away()
	elif _state.get("place") == "menu" and _first != null and _first.has_focus():
		_give_back()
	else:
		return
	get_viewport().set_input_as_handled()
