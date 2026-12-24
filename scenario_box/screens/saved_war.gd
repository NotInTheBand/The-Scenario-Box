extends MarginContainer
## Says that the player's saved war changed, and offers to put the copy back. Used by the closing screen,
## and by `sheet.gd` for a player who left in the middle.

signal put_back

var look: RefCounted
var text := ""
var button: Button

var _pane: PanelContainer
var _line: HBoxContainer
var _words: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane = look.told(look.WARN)
	add_child(_pane)
	_line = look.row(20)
	_pane.add_child(_line)
	button = look.button(look.say("end.put_back"))
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(func() -> void:
		button.disabled = true
		put_back.emit())
	_line.add_child(button)
	_say(text, look.WARN)


## What came of it. If it failed, the player may try again.
func answer(good: bool, what: String) -> void:
	_say(what, look.GOOD if good else look.WARN)
	button.visible = not good
	button.disabled = false


func _say(what: String, tone: Color) -> void:
	if _words != null:
		_words.queue_free()
	# Room for the folder of the copy, which can be long.
	_words = look.paragraph(what, 5, 15, look.INK)
	_line.add_child(_words)
	_line.move_child(_words, 0)
	var back: StyleBoxFlat = _pane.get_theme_stylebox("panel")
	back.border_color = tone
	back.bg_color = Color(tone, 0.09)
