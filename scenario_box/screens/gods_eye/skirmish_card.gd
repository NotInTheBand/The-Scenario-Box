extends CanvasLayer
## In the lobby of a normal skirmish: whether the host wants Gods Eye View in this match, and what the others say to it.
## Only the one who leads the lobby sees it. A small button at the right, where the game's page is empty, opens the card.
## It decides nothing: `said` goes to gods_eye/skirmish.gd, and `show_state` tells what came of it.

signal said(on: bool)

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
	layer = 47
	process_mode = Node.PROCESS_MODE_ALWAYS


## `state` as `look` in gods_eye/skirmish.gd says it. Anything but a lobby hides the card.
func show_state(state: Dictionary) -> void:
	if state.get("place") != "lobby":
		_open = false
	if state == _state:
		return
	_state = state
	_build()


## The key of Gods Eye View, pressed in the lobby.
func toggle() -> void:
	if _state.get("place") == "lobby":
		_turn(not _open)


## In the lobby, open or as the small button.
func is_there() -> bool:
	return _state.get("place") == "lobby"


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
	elif is_instance_valid(_back) and _back.is_inside_tree():
		_back.grab_focus()


func _build() -> void:
	var held: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var ours := held != null and _sheet != null and _sheet.is_ancestor_of(held)
	for old in [_sheet, _tag]:
		if old != null:
			old.queue_free()
	_sheet = null
	_tag = null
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


func _put(what: Control) -> void:
	what.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	what.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	what.offset_left = -24
	what.offset_right = -24
	what.offset_top = TOP
	add_child(what)


# Esc closes the card, not the lobby.
func _input(event: InputEvent) -> void:
	if _open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_turn(false)
