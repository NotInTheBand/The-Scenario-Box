extends RefCounted
## Short lines that say what Defilade Mod Management, our mod manager, would add at this place, and the sheet they lead to.
##
## Rules: only where it really adds something, never as if a thing needed it, never during a battle, and gone for good
## with one click. With the manager there, a line says what to do in it instead, or nothing.

signal wanted(yes: bool)

const BLUE := Color(0.435, 0.69, 1.0)       # the manager's own colour

var look: RefCounted
var on := true
var there := false                          # the manager is there

var _lines := []                            # weak references to the lines that are shown
var _open: Callable                         # shows the sheet


func setup(look_: RefCounted, open: Callable) -> void:
	look = look_
	_open = open


## A line for this place, `narrow` with the buttons below the words. `key` is in text/en.json as "tip.<key>", and with the manager there as "tip.<key>.have".
func line(key: String, narrow := false) -> Control:
	var full := "tip.%s%s" % [key, ".have" if there else ""]
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back: StyleBoxFlat = look.box(Color(BLUE, 0.07), 14, 8)
	back.border_width_left = 2
	back.border_color = BLUE
	frame.add_theme_stylebox_override("panel", back)
	var all: BoxContainer = look.column(4) if narrow else look.row(14)
	frame.add_child(all)
	var says: bool = look.words.has(full)
	var text: Label = look.paragraph(look.say(full) if says else "", 6, 14, look.SOFT)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	all.add_child(text)
	var both: HBoxContainer = look.row(14)
	both.add_child(_small("tip.more", func() -> void: _open.call()))
	both.add_child(_small("tip.hide", func() -> void: want(false)))
	all.add_child(both)
	frame.set_meta("tip", key)
	frame.set_meta("says", says)
	frame.visible = on and says
	_lines.append(weakref(frame))
	return frame


## Hides one line where another one is on the screen already.
func rest(frame: Control, yes: bool) -> void:
	frame.set_meta("rests", yes)
	_look_at(frame)


func want(yes: bool) -> void:
	on = yes
	_lines = _lines.filter(func(w): return w.get_ref() != null)
	for w in _lines:
		_look_at(w.get_ref())
	wanted.emit(yes)


func _look_at(frame: Control) -> void:
	frame.visible = on and frame.get_meta("says") and not frame.get_meta("rests", false)


func _small(key: String, pressed: Callable) -> Button:
	var made := Button.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.text = look.say(key)
	made.flat = true
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.add_theme_font_override("font", look.font(560))
	made.add_theme_font_size_override("font_size", look.px(14))
	for state in ["font_color", "font_focus_color", "font_pressed_color"]:
		made.add_theme_color_override(state, BLUE if key == "tip.more" else look.FAINT)
	made.add_theme_color_override("font_hover_color", look.INK)
	var ring: StyleBoxFlat = look.box(Color.TRANSPARENT, 6, 3)
	ring.set_border_width_all(1)
	ring.border_color = look.GOLD
	made.add_theme_stylebox_override("focus", ring)
	made.set_meta("id", key)
	made.pressed.connect(pressed)
	return made
