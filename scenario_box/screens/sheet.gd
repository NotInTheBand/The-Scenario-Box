extends CanvasLayer
## A small sheet over the menu or our page, for what a player has to know after leaving in the middle:
## the saved war changed, or something else (`war` is false), which has only a line of text. Until it is closed it keeps the keys and the mouse from what lies behind it.

signal put_back
signal closed

var look: RefCounted
var saved_war_script: GDScript
var tips: RefCounted
var text := ""
var war := true
var note: Control

var _close: Button


func _ready() -> void:
	layer = 52
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.025, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var pane: PanelContainer = look.pane(36, look.WARN, Color(look.GLASS, 0.96))
	pane.custom_minimum_size.x = 820
	middle.add_child(pane)
	var all: VBoxContainer = look.column(22)
	pane.add_child(all)
	all.add_child(look.label(look.say("war.title" if war else "tell.title"), 28, look.INK, 700))
	if war:
		note = saved_war_script.new()
		note.look = look
		note.text = text
		note.put_back.connect(func() -> void: put_back.emit())
		all.add_child(note)
		all.add_child(tips.line("war"))
	else:
		all.add_child(look.paragraph(text, 8, 17, look.INK))
	_close = look.button(look.say("war.close"), true)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close.pressed.connect(func() -> void: closed.emit())
	all.add_child(_close)
	# Our page may ask for the focus in the same moment, so this waits a little longer.
	await get_tree().process_frame
	_close.grab_focus()


func answer(good: bool, what: String) -> void:
	if note == null:
		return
	note.answer(good, what)
	_close.grab_focus()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or get_parent().get("_manager") != null:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			closed.emit()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			var chosen: Button = note.button if note != null and note.button.has_focus() else _close
			if not chosen.disabled:
				chosen.pressed.emit()
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_TAB:
			if note == null:
				return
			var other: Button = _close if note.button.has_focus() else note.button
			if other.visible and not other.disabled:
				other.grab_focus()
