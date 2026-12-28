extends RefCounted
## The small things the editor's window is made of: buttons, fields, rows and signs.
## Colours and type come from `look.gd`. Every text goes through `look.plain`, as on the other screens.

var PANEL := Color(0.082, 0.094, 0.104)
var DEEP := Color(0.05, 0.058, 0.066)
var RAISED := Color(0.112, 0.127, 0.141)
var EDGE := Color(1, 1, 1, 0.1)
var LIT := Color(1, 1, 1, 0.07)
const SPEECH_BELOW := 640.0       # a list narrower than this has what is said below who says it
const HIGH := 32.0
var icons: RefCounted              # icons.gd

var look: RefCounted:
	set(now):
		look = now
		if look.strong:
			PANEL = Color.BLACK
			DEEP = Color.BLACK
			RAISED = Color(0.06, 0.07, 0.08)
			EDGE = Color(1, 1, 1, 0.45)
			LIT = Color(1, 1, 1, 0.12)


## A flat sheet for a part of the window. `side` is where its thin line runs.
func sheet(side := "", padding := 0.0) -> PanelContainer:
	var made := PanelContainer.new()
	var box: StyleBoxFlat = look.box(PANEL, padding, padding)
	box.set_corner_radius_all(0)
	box.border_color = EDGE
	match side:
		"left": box.border_width_left = 1
		"right": box.border_width_right = 1
		"top": box.border_width_top = 1
		"bottom": box.border_width_bottom = 1
		"all": box.set_border_width_all(1)
	made.add_theme_stylebox_override("panel", box)
	return made


## A sheet that lies over others for a while: a menu, a question, something that is said. A shadow lifts it off the map.
func floating() -> PanelContainer:
	var made := PanelContainer.new()
	var box: StyleBoxFlat = look.box(RAISED, 0, 0)
	box.set_corner_radius_all(4)
	box.set_border_width_all(1)
	box.border_color = Color(1, 1, 1, 0.2)
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 14
	box.shadow_offset = Vector2(0, 4)
	made.add_theme_stylebox_override("panel", box)
	return made


func padded(what: Control, left := 16, top := 12, right := -1, bottom := -1) -> MarginContainer:
	var made := MarginContainer.new()
	made.add_theme_constant_override("margin_left", left)
	made.add_theme_constant_override("margin_top", top)
	made.add_theme_constant_override("margin_right", left if right < 0 else right)
	made.add_theme_constant_override("margin_bottom", top if bottom < 0 else bottom)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_child(what)
	return made


## An everyday button. `sign` is one of the signs below, or nothing. It never takes the keyboard from
## the map, except with Tab.
func button(text: String, press: Callable, sign := "", tip := "") -> Button:
	var made := Button.new()
	_dress(made, text, tip)
	if sign != "":
		_add_sign(made, sign, text != "")
	if press.is_valid():
		made.pressed.connect(press)
	return made


func main_button(text: String, press: Callable) -> Button:
	var made := button(text, press)
	stand_out(made)
	return made


## The one button that is meant to be pressed next. With `on` false it is like any other again.
func stand_out(made: Button, on := true) -> void:
	if not on:
		_dress(made, made.text, made.tooltip_text)
		return
	var dark: Color = look.ON_ACCENT
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		made.add_theme_color_override(state, dark)
	made.add_theme_stylebox_override("normal", frame(look.ACCENT, look.ACCENT))
	made.add_theme_stylebox_override("hover", frame(look.ACCENT.lightened(0.2), look.ACCENT))
	made.add_theme_stylebox_override("pressed", frame(look.ACCENT.darkened(0.1), look.ACCENT))
	made.add_theme_font_override("font", look.font(640))
	made.add_theme_stylebox_override("focus", _ring(look.INK))


# Around the button that the keys are on. It is drawn on top, so it's only a frame.
func _ring(colour: Color) -> StyleBoxFlat:
	var made := frame(Color.TRANSPARENT, colour)
	made.set_border_width_all(2)
	return made


## A button that stays down. Buttons of one `group` take turns.
func toggle(text: String, group: ButtonGroup, sign := "", tip := "") -> Button:
	var made := button(text, Callable(), sign, tip)
	made.toggle_mode = true
	made.button_group = group
	made.add_theme_stylebox_override("normal", frame(Color.TRANSPARENT, Color.TRANSPARENT))
	made.add_theme_stylebox_override("pressed", frame(Color(look.ACCENT, 0.16), Color(look.ACCENT, 0.75)))
	made.add_theme_stylebox_override("hover_pressed", frame(Color(look.ACCENT, 0.22), look.ACCENT))
	if sign != "" and text != "":
		for state in ["normal", "pressed", "hover_pressed"]:          # these are new, so they need the room for the sign, too
			made.get_theme_stylebox(state).content_margin_left = 38
	return made


func _dress(made: Button, text: String, tip: String) -> void:
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.text = look.plain(text, 80)
	made.tooltip_text = tip
	made.focus_mode = Control.FOCUS_NONE
	made.custom_minimum_size.y = HIGH
	made.add_theme_font_override("font", look.font(520))
	made.add_theme_font_size_override("font_size", 14)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		made.add_theme_color_override(state, look.INK)
	made.add_theme_color_override("font_disabled_color", Color(look.FAINT, 0.6))
	made.add_theme_stylebox_override("normal", frame(LIT, EDGE))
	made.add_theme_stylebox_override("hover", frame(Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.2)))
	made.add_theme_stylebox_override("pressed", frame(Color(1, 1, 1, 0.18), Color(1, 1, 1, 0.2)))
	made.add_theme_stylebox_override("disabled", frame(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.05)))
	made.add_theme_stylebox_override("focus", _ring(look.ACCENT))


func frame(fill: Color, edge: Color, left := 12.0, top := 5.0) -> StyleBoxFlat:
	var made: StyleBoxFlat = look.box(fill, left, top)
	made.set_border_width_all(1)
	made.border_color = edge
	return made


## Another colour for the words of a button.
func ink(made: Button, colour: Color) -> void:
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		made.add_theme_color_override(state, colour)


## A button that has something to report takes on the colour of it. Without a colour it is an everyday one again.
func tint(made: Button, tone: Color) -> void:
	var left: float = made.get_theme_stylebox("normal").content_margin_left
	var plain := tone.a == 0.0
	for one in [["normal", LIT if plain else Color(tone, 0.13), EDGE if plain else Color(tone, 0.5)], ["hover", Color(1, 1, 1, 0.13) if plain else Color(tone, 0.24), Color(1, 1, 1, 0.2) if plain else tone]]:
		var box := frame(one[1], one[2])
		box.content_margin_left = left
		made.add_theme_stylebox_override(one[0], box)


## A thin line between groups of buttons that stand in one row.
func upright(high := 20.0) -> Control:
	var made := MarginContainer.new()
	made.add_theme_constant_override("margin_left", 4)
	made.add_theme_constant_override("margin_right", 4)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.14)
	line.custom_minimum_size = Vector2(1, high)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_child(line)
	return made


## A sign on its own, for a row or a line. Null where the player wants the plain look, and everybody does without it then.
func sign_of(kind: String, colour: Color, size := 18.0) -> Control:
	if icons == null or not icons.on() or not icons.has(kind):
		return null
	var made := Sign.new()
	made.kind = kind
	made.colour = colour
	made.custom_minimum_size = Vector2(size, size)
	made.size = made.custom_minimum_size
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Rows for a list of conditions or steps, each with the sign of its word in front. `find` gets a row and gives its entry or word.
func with_signs(rows: Array, part: String, tell: RefCounted, find := Callable()) -> Array:
	if icons == null or not icons.on():
		return rows
	return rows.map(func(one: Array) -> Array:
		if one.size() > 4 and one[4] is Callable:
			return one
		var what: Variant = find.call(one) if find.is_valid() else one[0]
		if what is String and icons.READY.has(what):
			return with_sign(one, icons.READY[what])
		var word: String = tell.word_of(what, part) if what is Dictionary else str(what) if what is String else ""
		if word == "":
			return one
		return with_sign(one, icons.for_word(part, word, str(tell.about(word, part).get("under", "")))))


## A row of a list with this sign in front.
func with_sign(one: Array, kind: String) -> Array:
	if icons == null or not icons.on() or (one.size() > 4 and one[4] is Callable):
		return one
	var row: Array = one.duplicate()
	while row.size() < 5:
		row.append("")
	row[4] = sign_of.bind(kind, look.SOFT)
	return row


func _add_sign(made: Button, kind: String, beside_text: bool) -> void:
	var sign := Sign.new()
	sign.kind = kind
	sign.colour = look.INK
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_child(sign)
	made.set_meta("sign", sign)
	sign.anchor_top = 0.5
	sign.anchor_bottom = 0.5
	sign.offset_top = -9
	sign.offset_bottom = 9
	if beside_text:
		made.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			if made.has_theme_stylebox_override(state):
				made.get_theme_stylebox(state).content_margin_left = 38
		sign.offset_left = 11
		sign.offset_right = 29
	else:
		made.custom_minimum_size.x = 36
		sign.anchor_left = 0.5
		sign.anchor_right = 0.5
		sign.offset_left = -9
		sign.offset_right = 9


## One line of text to fill in. `done` gets the text once, when it is finished and different.
func field(text: String, done: Callable, hint := "", most := 80) -> LineEdit:
	var made := LineEdit.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.text = look.plain(text, most)
	made.placeholder_text = hint
	made.max_length = most
	made.custom_minimum_size.y = HIGH
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.add_theme_font_override("font", look.font(460))
	made.add_theme_font_size_override("font_size", 14)
	made.add_theme_color_override("font_color", look.INK)
	made.add_theme_color_override("font_placeholder_color", look.FAINT)
	made.add_theme_color_override("caret_color", look.ACCENT)
	made.add_theme_color_override("selection_color", Color(look.ACCENT, 0.3))
	var normal: StyleBoxFlat = look.box(DEEP, 10, 5)
	normal.set_border_width_all(1)
	normal.border_color = EDGE
	var lit: StyleBoxFlat = normal.duplicate()
	lit.border_color = look.ACCENT
	made.add_theme_stylebox_override("normal", normal)
	made.add_theme_stylebox_override("focus", lit)
	made.add_theme_stylebox_override("read_only", normal)
	made.set_meta("was", made.text)
	var finish := func() -> void:
		if made.text != made.get_meta("was"):
			made.set_meta("was", made.text)
			done.call(made.text)
	if done.is_valid():
		made.text_submitted.connect(func(_t: String) -> void:
			finish.call()
			if is_instance_valid(made) and made.is_inside_tree():
				made.release_focus())
		made.focus_exited.connect(finish)
	# Whoever comes by Tab writes over what is there.
	made.focus_entered.connect(func() -> void:
		if Input.is_key_pressed(KEY_TAB):
			made.select_all.call_deferred())
	return made


## Makes a panel anew with `fill` while somebody writes in it: the same field has the keys afterwards. Otherwise the letters
## after Tab would go to the window and do something else.
func fill_around(panel: Control, fill: Callable) -> void:
	var writing: Control = panel.get_viewport().gui_get_focus_owner() if panel.is_inside_tree() else null
	var at := _fields_in(panel).find(writing) if writing != null else -1
	if at < 0:
		fill.call()
		return
	var whole: bool = writing is LineEdit and writing.has_selection()
	var line: int = writing.get_caret_line() if writing is TextEdit else 0
	var column: int = writing.get_caret_column() if writing is TextEdit else writing.caret_column
	fill.call()
	# Whoever filled it may have put the keys somewhere already, such as into a new line.
	var now: Array = _fields_in(panel)
	if panel.get_viewport().gui_get_focus_owner() != null or at >= now.size() or now[at].get_class() != writing.get_class():
		return
	now[at].grab_focus()
	if now[at] is TextEdit:
		now[at].set_caret_line(line)
		now[at].set_caret_column(column)
	else:
		now[at].caret_column = column
		if whole:
			now[at].select_all()


func _fields_in(panel: Control) -> Array:
	return panel.find_children("*", "LineEdit", true, false).filter(func(one: Node) -> bool: return one.is_visible_in_tree()) \
		+ panel.find_children("*", "TextEdit", true, false).filter(func(one: Node) -> bool: return one.is_visible_in_tree())


## Several lines of plain text. As with `field`, `done` gets it once, when it is finished and different.
func area(text: String, done: Callable, hint := "", most := 300, lines := 3) -> TextEdit:
	var made := TextEdit.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.text = "\n".join(Array(text.left(most).split("\n")).map(func(line: String) -> String: return look.plain(line, most)))
	made.placeholder_text = hint
	made.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	made.scroll_fit_content_height = true
	made.context_menu_enabled = false
	made.custom_minimum_size.y = 14.0 + 21.0 * lines
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.add_theme_font_override("font", look.font(460))
	made.add_theme_font_size_override("font_size", 14)
	made.add_theme_color_override("font_color", look.INK)
	made.add_theme_color_override("font_placeholder_color", look.FAINT)
	made.add_theme_color_override("caret_color", look.ACCENT)
	made.add_theme_color_override("selection_color", Color(look.ACCENT, 0.3))
	var normal: StyleBoxFlat = look.box(DEEP, 10, 6)
	normal.set_border_width_all(1)
	normal.border_color = EDGE
	var lit: StyleBoxFlat = normal.duplicate()
	lit.border_color = look.ACCENT
	made.add_theme_stylebox_override("normal", normal)
	made.add_theme_stylebox_override("focus", lit)
	made.set_meta("was", made.text)
	made.text_changed.connect(func() -> void:
		if made.text.length() > most:
			var line := made.get_caret_line()
			var column := made.get_caret_column()
			made.text = made.text.left(most)
			made.set_caret_line(mini(line, made.get_line_count() - 1))
			made.set_caret_column(column))
	made.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
			# As in every other field: on to the next one.
			made.accept_event()
			var other: Control = made.find_prev_valid_focus() if event.shift_pressed else made.find_next_valid_focus()
			if other != null:
				other.grab_focus())
	made.focus_exited.connect(func() -> void:
		if made.text != made.get_meta("was"):
			made.set_meta("was", made.text)
			done.call(made.text.strip_edges()))
	return made


## What somebody says: as many lines high as the words need, so that they can be read while they are written. Enter is done
## with it and calls `next`.
## `none` is called at Enter in a line without a word: whoever has said it all gets no further line, and the empty one goes.
func speech(text: String, done: Callable, next: Callable, hint := "", most := 400, none := Callable()) -> TextEdit:
	var made := area(text.replace("\n", " "), func(now: String) -> void: done.call(now.replace("\n", " ")), hint, most, 1)
	made.custom_minimum_size.y = HIGH
	made.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			made.accept_event()
			made.release_focus()
			var after := none if made.text.strip_edges() == "" else next
			if not event.echo and after.is_valid():
				after.call())
	made.set_meta("speech", true)
	return made


## A note or a description: one line to begin with, and as many as it needs, so that all of it can be read. Enter is done with it.
func note(text: String, done: Callable, hint := "", most := 200) -> TextEdit:
	return speech(text, done, Callable(), hint, most)


## A sentence of `tell.gd` in several lines, in which the names stand out from the words around them. It takes the text as it is:
## nothing in it is ever read as a command for the label.
func sentence(bits: Array, size: int, words: Color, names: Color, shown: Callable, most := 240) -> RichTextLabel:
	var made := RichTextLabel.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.bbcode_enabled = false
	made.fit_content = true
	made.scroll_active = false
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.add_theme_font_override("normal_font", look.font(450))
	made.add_theme_font_size_override("normal_font_size", look.px(size))
	var left := most
	for bit in bits:
		var is_name: bool = not bit.has("text")
		var text: String = look.plain(shown.call(bit) if is_name else bit.text, 200)
		# `plain` takes the spaces off both ends.
		if not is_name:
			text = (" " if bit.text.begins_with(" ") and not text.begins_with(" ") else "") + text + (" " if bit.text.ends_with(" ") and text != "" and not text.ends_with(" ") else "")
		made.push_color(names if is_name else words)
		made.add_text(text if text.length() <= left else text.left(left) + "…")
		made.pop()
		left -= text.length()
		if left <= 0:
			break
	return made


## A row with such words in it: everything else stays at the top beside them.
## Where a list is only `wide`, what is said goes below the rest. Gives back what belongs into the list.
func beside_speech(row: Control, wide := 900.0, inset := 0.0) -> Control:
	var said: Control = null
	for one in row.get_children():
		if one is TextEdit:
			said = one
		else:
			one.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if said == null or wide >= SPEECH_BELOW:
		return row
	var room := Control.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(room)
	row.move_child(room, said.get_index())
	row.remove_child(said)
	var both: VBoxContainer = look.column(4)
	both.add_child(row)
	both.add_child(padded(said, inset, 0, 0, 6))
	return both


## A number to fill in. What isn't a number, or is outside, goes back to what was there.
func number(value: float, least: float, most: float, step: float, done: Callable) -> LineEdit:
	var shown := number_text(value)
	var made: LineEdit = field(shown, Callable())
	made.size_flags_horizontal = Control.SIZE_FILL
	made.custom_minimum_size.x = 76
	made.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	made.set_meta("was", value)
	var finish := func() -> void:
		var text := made.text.strip_edges().replace(",", ".")
		var was: float = made.get_meta("was")
		if not text.is_valid_float() or not is_finite(text.to_float()):
			made.text = number_text(was)
			return
		var now := clampf(snappedf(text.to_float(), step), least, most)
		made.text = number_text(now)
		if not is_equal_approx(now, was):
			made.set_meta("was", now)
			done.call(now)
	made.text_submitted.connect(func(_t: String) -> void:
		finish.call()
		if is_instance_valid(made) and made.is_inside_tree():
			made.release_focus())
	made.focus_exited.connect(finish)
	return made


## Compares values from a file, where anything can stand. In GDScript, comparing a text with a number is an error.
static func same(a: Variant, b: Variant) -> bool:
	var numbers := (a is int or a is float) and (b is int or b is float)
	return (numbers or typeof(a) == typeof(b)) and a == b


static func number_text(value: float) -> String:
	return str(int(roundf(value))) if is_equal_approx(value, roundf(value)) else str(snappedf(value, 0.01))


## A few choices side by side. `choices` is a list of [value, text].
func choice(choices: Array, chosen: Variant, done: Callable, one_line := false) -> Control:
	var made: Container = look.row(4) if one_line else HFlowContainer.new()
	if not one_line:
		made.add_theme_constant_override("h_separation", 4)
		made.add_theme_constant_override("v_separation", 4)
	var group := ButtonGroup.new()
	for one in choices:
		var b := toggle(one[1], group)
		b.add_theme_stylebox_override("normal", frame(DEEP, EDGE))
		b.button_pressed = same(one[0], chosen)
		b.pressed.connect(func() -> void:
			_leave_field(b)
			done.call(one[0]))
		made.add_child(b)
	return made


## What is being written counts before something is chosen elsewhere. Nothing here takes the keys from a field, and as long as it
## has them, the panel isn't made anew: it went on showing what belonged to the old choice.
func _leave_field(near: Control) -> void:
	var writing: Control = near.get_viewport().gui_get_focus_owner() if near.is_inside_tree() else null
	if writing is LineEdit or writing is TextEdit:
		writing.release_focus()


## For more choices than have room side by side.
func chooser(choices: Array, chosen: Variant, done: Callable) -> OptionButton:
	var pick := OptionButton.new()
	pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	pick.focus_mode = Control.FOCUS_NONE
	pick.custom_minimum_size = Vector2(72, 32)
	pick.clip_text = true
	pick.add_theme_font_override("font", look.font(480))
	pick.add_theme_font_size_override("font_size", 14)
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = look.box(DEEP if state == "normal" else Color(1, 1, 1, 0.1), 10, 5)
		box.set_border_width_all(1)
		box.border_color = EDGE
		pick.add_theme_stylebox_override(state, box)
	var menu := pick.get_popup()
	menu.add_theme_font_override("font", look.font(480))
	menu.add_theme_font_size_override("font_size", 14)
	var back: StyleBoxFlat = look.box(PANEL, 6, 6)
	back.set_border_width_all(1)
	back.border_color = EDGE
	menu.add_theme_stylebox_override("panel", back)
	menu.add_theme_stylebox_override("hover", look.box(Color(1, 1, 1, 0.1), 6, 4))
	for one in choices:
		pick.add_item(one[1])
		if same(one[0], chosen):
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int) -> void:
		_leave_field(pick)
		done.call(choices[i][0]))
	return pick


func check(text: String, on: bool, done: Callable) -> Button:
	var made := button(text, Callable(), "box_on" if on else "box")
	made.toggle_mode = true
	made.button_pressed = on
	for state in ["normal", "hover", "pressed"]:
		var flat: StyleBoxFlat = frame(LIT if state == "hover" else Color.TRANSPARENT, Color.TRANSPARENT)
		flat.content_margin_left = 38
		made.add_theme_stylebox_override(state, flat)
	made.toggled.connect(func(now: bool) -> void:
		made.get_meta("sign").kind = "box_on" if now else "box"
		_leave_field(made)
		done.call(now))
	return made


## Words of other languages can be longer than a panel is wide, and it would push "Play it" out of a small window. So a button ends in
## "..." then, and a line goes on below.
func keep_width(box: Control, most: float) -> void:
	for one in box.get_children():
		if one is Button and not one is OptionButton and one.text != "" and one.get_combined_minimum_size().x > most:
			one.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			one.custom_minimum_size.x = most
			if one.tooltip_text == "":
				one.tooltip_text = one.text
		elif one is Label and box is VBoxContainer and one.autowrap_mode == TextServer.AUTOWRAP_OFF and one.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and one.get_combined_minimum_size().x > most:
			one.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elif one is Container:
			keep_width(one, most)


func scroll(inside: Control) -> ScrollContainer:
	var made := ScrollContainer.new()
	made.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.add_child(inside)
	# The same thin bar as on all our pages, with room between it and the text.
	var bar := made.get_v_scroll_bar()
	for one in [["scroll", Color(1, 1, 1, 0.03)], ["scroll_focus", Color(1, 1, 1, 0.03)], ["grabber", Color(1, 1, 1, 0.2)], ["grabber_highlight", Color(1, 1, 1, 0.38)], ["grabber_pressed", look.ACCENT]]:
		var box: StyleBoxFlat = look.box(one[1], 5, 0)
		box.border_width_left = 4
		box.border_color = Color.TRANSPARENT
		bar.add_theme_stylebox_override(one[0], box)
	return made


## A list with nothing in it: what it is for, and the way to begin. `ways`: [[text, what to do], ...], the usual one first.
func nothing_yet(text: String, ways: Array) -> Control:
	var made := PanelContainer.new()
	made.add_theme_stylebox_override("panel", frame(Color(1, 1, 1, 0.025), EDGE, 24, 20))
	var all: VBoxContainer = look.column(16)
	made.add_child(all)
	all.add_child(look.paragraph(text, 5, 16, look.INK))
	var row: HBoxContainer = look.row(8)
	all.add_child(row)
	for way in ways:
		row.add_child(main_button(way[0], way[1]) if way == ways[0] else button(way[0], way[1]))
	return made


## Name on the left, something to fill in on the right.
func pair(name: String, what: Control, unit := "") -> HBoxContainer:
	var made: HBoxContainer = look.row(8)
	var label: Label = look.label(name, 14, look.SOFT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	made.add_child(label)
	made.add_child(what)
	if unit != "":
		var after: Label = look.label(unit, 13, look.FAINT)
		after.custom_minimum_size.x = 16
		after.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		made.add_child(after)
	return made


func clear(what: Node) -> void:
	for child in what.get_children():
		what.remove_child(child)
		child.queue_free()


## Drawn signs, so that no picture file and no special letter is needed. 18 by 18.
class Sign extends Control:
	static var icons: RefCounted       # icons.gd, while the editor is open
	var kind := "":
		set(value):
			kind = value
			queue_redraw()
	var colour := Color.WHITE:
		set(value):
			colour = value
			queue_redraw()

	func _line(points: Array, wide := 1.6) -> void:
		var out := PackedVector2Array()
		for p in points:
			out.append(Vector2(p[0], p[1]))
		draw_polyline(out, colour, wide, true)

	func _draw() -> void:
		if icons != null and icons.on() and icons.has(kind):
			var wide := minf(size.x, size.y)
			icons.draw(self, kind, (size - Vector2(wide, wide)) * 0.5, wide, colour)
			return
		draw_set_transform((size - Vector2(18, 18)) * 0.5)
		match kind:
			"select":
				draw_colored_polygon(PackedVector2Array([Vector2(4, 2), Vector2(4, 15), Vector2(7.6, 11.6), Vector2(10, 16.4), Vector2(12.2, 15.3), Vector2(9.9, 10.7), Vector2(14.4, 10.4)]), colour)
			"pan":
				_line([[9, 2], [9, 16]]); _line([[2, 9], [16, 9]])
				_line([[7, 4], [9, 2], [11, 4]]); _line([[7, 14], [9, 16], [11, 14]])
				_line([[4, 7], [2, 9], [4, 11]]); _line([[14, 7], [16, 9], [14, 11]])
			"undo", "redo":
				var turn := func(p: Array) -> Array: return [18.0 - p[0], p[1]] if kind == "redo" else p
				_line([turn.call([6, 3]), turn.call([2.6, 6.4]), turn.call([6, 9.8])])
				_line([turn.call([3, 6.4]), turn.call([11, 6.4]), turn.call([14.4, 8]), turn.call([15, 11]), turn.call([13.4, 13.8]), turn.call([10, 14.6]), turn.call([7, 14.6])])
			"eye", "eye_off":
				_line([[1.5, 9], [4.5, 5.6], [9, 4.2], [13.5, 5.6], [16.5, 9], [13.5, 12.4], [9, 13.8], [4.5, 12.4], [1.5, 9]], 1.3)
				if kind == "eye":
					draw_circle(Vector2(9, 9), 2.4, colour, true, -1, true)
				else:
					_line([[3, 15], [15, 3]])
			"lock", "lock_open":
				draw_rect(Rect2(4, 8, 10, 7.5), colour, kind == "lock", -1.0 if kind == "lock" else 1.4)
				if kind == "lock":
					_line([[6, 8], [6, 5], [7.4, 3], [10.6, 3], [12, 5], [12, 8]], 1.5)
				else:
					_line([[6, 8], [6, 4.4], [7.4, 2.4], [10.6, 2.4], [12, 4.4]], 1.5)
			"snap":
				_line([[4, 3], [4, 9], [5.4, 12.6], [9, 14], [12.6, 12.6], [14, 9], [14, 3]], 3.0)
				draw_rect(Rect2(2, 2, 4, 2.6), Color(0.05, 0.06, 0.07)); draw_rect(Rect2(12, 2, 4, 2.6), Color(0.05, 0.06, 0.07))
				draw_rect(Rect2(2.4, 1.6, 3.2, 1.8), colour); draw_rect(Rect2(12.4, 1.6, 3.2, 1.8), colour)
			"box", "box_on":
				draw_rect(Rect2(2.5, 2.5, 13, 13), Color(colour, 0.6), false, 1.4)
				if kind == "box_on":
					_line([[5, 9], [8, 12], [13, 5.6]], 2.0)
			"sound":
				draw_colored_polygon(PackedVector2Array([Vector2(2, 7), Vector2(5, 7), Vector2(9, 3.4), Vector2(9, 14.6), Vector2(5, 11), Vector2(2, 11)]), colour)
				draw_arc(Vector2(9.4, 9), 3.2, -0.9, 0.9, 10, colour, 1.4, true)
				draw_arc(Vector2(9.4, 9), 6.2, -0.9, 0.9, 12, colour, 1.4, true)
			"noise":                                # a mouth that makes blips
				draw_colored_polygon(PackedVector2Array([Vector2(2, 7), Vector2(5, 7), Vector2(9, 3.4), Vector2(9, 14.6), Vector2(5, 11), Vector2(2, 11)]), colour)
				for bar in [[11, 7, 4], [13.4, 4.6, 8.8], [15.8, 7.8, 2.4]]:
					draw_rect(Rect2(bar[0], bar[1], 1.5, bar[2]), colour)
			"silent":
				draw_colored_polygon(PackedVector2Array([Vector2(2, 7), Vector2(5, 7), Vector2(9, 3.4), Vector2(9, 14.6), Vector2(5, 11), Vector2(2, 11)]), colour)
				_line([[11.4, 6.6], [16, 11.4]], 1.4); _line([[16, 6.6], [11.4, 11.4]], 1.4)
			"play":
				draw_colored_polygon(PackedVector2Array([Vector2(5, 3), Vector2(15, 9), Vector2(5, 15)]), colour)
			"stop":
				draw_rect(Rect2(4.5, 4.5, 9, 9), colour)
			"next":
				draw_colored_polygon(PackedVector2Array([Vector2(3, 4), Vector2(11.5, 9), Vector2(3, 14)]), colour)
				_line([[13.4, 4], [13.4, 14]], 2.0)
			"plus":
				_line([[9, 3], [9, 15]]); _line([[3, 9], [15, 9]])
			"minus":
				_line([[3, 9], [15, 9]])
			"cross":
				_line([[4, 4], [14, 14]]); _line([[14, 4], [4, 14]])
			"warn":
				_line([[9, 2.4], [16.4, 15.4], [1.6, 15.4], [9, 2.4]], 1.5)
				_line([[9, 7], [9, 11]], 1.8); draw_circle(Vector2(9, 13.2), 1.1, colour)
			"good":
				draw_arc(Vector2(9, 9), 7, 0, TAU, 28, colour, 1.4, true)
				_line([[5.6, 9.2], [8, 11.6], [12.6, 6.6]])
			"open":
				draw_arc(Vector2(9, 9), 7, 0, TAU, 28, colour, 1.4, true)
			"fit":
				_line([[2, 6], [2, 2], [6, 2]]); _line([[12, 2], [16, 2], [16, 6]])
				_line([[16, 12], [16, 16], [12, 16]]); _line([[6, 16], [2, 16], [2, 12]])
			"edit":
				_line([[3, 15], [4, 11], [12, 3], [15, 6], [7, 14], [3, 15]], 1.4)
			"copy":
				_line([[6.4, 6.4], [15.4, 6.4], [15.4, 15.4], [6.4, 15.4], [6.4, 6.4]], 1.4)
				_line([[12, 3], [2.6, 3], [2.6, 12.4]], 1.4)
			"trash":
				_line([[3, 5], [15, 5]]); _line([[7, 5], [7, 3], [11, 3], [11, 5]], 1.3)
				_line([[4.6, 5], [5.4, 15.4], [12.6, 15.4], [13.4, 5]])
			"turn":
				draw_arc(Vector2(9, 9.5), 5.8, -0.6, TAU - 1.7, 24, colour, 1.6, true)
				_line([[9.6, 0.8], [9.0, 4.0], [12.4, 4.8]])
			"left":
				_line([[11, 5], [6.6, 9], [11, 13]])
			"right":
				_line([[7, 5], [11.4, 9], [7, 13]])
			"up":
				_line([[5, 11.4], [9, 7], [13, 11.4]])
			"down":
				_line([[5, 7], [9, 11.4], [13, 7]])
			_:
				draw_circle(Vector2(9, 9), 3, colour, true, -1, true)
