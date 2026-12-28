extends PanelContainer
## One thing the player should know before they choose: the game stopped last time, or an update of Defilade has switched a
## part of the Box off. One line, and the rest on demand: the page below needs the room. With a report to copy, and gone with one click.

signal copied
signal hidden_by_player
signal acted                 # the button `act` was pressed

var look: RefCounted
var text := ""
var act := ""                # what a button says that does something about it. Then there is no report to copy

var _copy: Button


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back: StyleBoxFlat = look.box(Color(look.WARN, 0.08), 14, 8)
	back.border_width_left = 2
	back.border_color = look.WARN
	add_theme_stylebox_override("panel", back)
	var all: HBoxContainer = look.row(20)
	add_child(all)
	var first := text.find(". ") + 1 if act == "" else 0
	var words: Label = look.paragraph(text.left(first) if first > 0 else text, 6, 15, look.INK)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	all.add_child(words)
	var more: Button = look.button(look.say("care.more"))
	more.visible = first > 0
	more.pressed.connect(func() -> void:
		words.text = text
		more.hide()
		_copy.grab_focus())
	all.add_child(more)
	_copy = look.button(act if act != "" else look.say("care.copy"))
	_copy.pressed.connect(func() -> void:
		if act != "":
			acted.emit()
			return
		copied.emit()
		_copy.text = look.say("care.copied").to_upper())
	all.add_child(_copy)
	var away: Button = look.button(look.say("care.hide"))
	away.pressed.connect(func() -> void: hidden_by_player.emit())
	all.add_child(away)
	for b in [more, _copy, away]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
