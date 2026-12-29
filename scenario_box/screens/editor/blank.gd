extends RefCounted
## One blank of a sentence: the coloured chip, and the small list that opens when somebody clicks it. Sentences, nodes
## and the details on the right all use it, so a blank is filled in the same way everywhere.

const NARROW := 330.0
const WIDE := 560.0
const COLOURS := {
	"own": [Color(0.16, 0.27, 0.42), Color(0.45, 0.62, 0.9, 0.7), Color(0.8, 0.88, 1.0)],
	"enemy": [Color(0.36, 0.16, 0.14), Color(0.86, 0.42, 0.37, 0.7), Color(1.0, 0.82, 0.78)],
	"place": [Color(0.3, 0.26, 0.15), Color(0.84, 0.72, 0.44, 0.6), Color(0.96, 0.88, 0.66)],
	"": [Color(1, 1, 1, 0.09), Color(1, 1, 1, 0.24), Color(0.94, 0.95, 0.96)],
}
const EMPTY := Color(0.98, 0.7, 0.38)       # what is still missing: not red, because enemies are
const ON_MAP := ["place", "path", "group", "groups", "group_or_side", "who", "person"]
const NUMBERS := ["countdown", "show", "hide", "ran_out", "add"]      # words that take only values which are numbers
const CAN_BE_NEW := {"value": "values", "talk": "talks", "goal": "goals", "ending": "endings", "person": "people", "sound": "sounds", "achievement": "achievements"}
const MOST := 60
const ELSE := "elsewhere"
const FEW := 3                     # so few rows leave room for those that answer another question
const FROM_ELSEWHERE := 6
const CLOSEST := 8                 # shown if nothing has all of the words
const TOWN := "an area on this town"
const AROUND := "an area around this group"
const OTHERWISE := "look elsewhere"
const NEW := "make a new one"      # stands for the row that makes what was written

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var mission: RefCounted:
	get: return window.mission

var _over: Control
var _rows: VBoxContainer
var _find: LineEdit
var _all := []                     # what can be taken: [value, text, small words, heading]
var _shown := []
var _at := 0
var _done: Callable
var _kind := ""
var _many: Variant = null          # the names chosen so far, where several can be


func say(key: String, values := {}) -> String:
	return look.say("map." + key, values)


# --- The chip ------------------------------------------------------------------------------------

## `bit` is a blank as tell.gd gives it. `press` is called with the chip.
func chip(bit: Dictionary, press: Callable, big := 15) -> Button:
	var made := Button.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.focus_mode = Control.FOCUS_NONE
	made.add_theme_font_override("font", look.font(560))
	made.add_theme_font_size_override("font_size", big)
	dress(made, bit)
	made.pressed.connect(func() -> void: press.call(made))
	return made


func dress(made: Button, bit: Dictionary) -> void:
	var empty: bool = bit.value == null and not bit.has("usual")
	var text: String = empty_text(bit.kind, bit.field) if empty else window.tell.shown(bit).strip_edges()
	made.text = look.plain(text, 60) + ("…" if text.length() > 60 else "")
	made.set_meta("spot", bit.spot)
	var colours: Array = COLOURS[mission.colour_of(bit.kind, bit.value, window._players_side())]
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = look.box(colours[0] if not empty else Color(EMPTY, 0.08), 9, 3)
		box.set_corner_radius_all(4)
		box.set_border_width_all(1 if not empty else 0)
		box.border_color = colours[1]
		if state != "normal":
			box.border_color = box.border_color.lightened(0.35)
			box.bg_color = box.bg_color.lightened(0.08)
		made.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		made.add_theme_color_override(state, colours[2] if not empty else EMPTY)
	made.set_meta("empty", empty)
	if not made.has_meta("dashes"):
		made.set_meta("dashes", true)
		made.draw.connect(func() -> void:
			if made.get_meta("empty"):
				_dashes(made))
	made.queue_redraw()


# A hole in the sentence looks like one: a dashed frame with nothing in it. So nobody takes it for one of the enemy's.
func _dashes(on: Control) -> void:
	var far := on.size - Vector2.ONE
	for side in [[Vector2(1, 1), Vector2(far.x, 1)], [Vector2(far.x, 1), far], [far, Vector2(1, far.y)], [Vector2(1, far.y), Vector2(1, 1)]]:
		on.draw_dashed_line(side[0], side[1], EMPTY, 1.5, 4.0)


func empty_text(kind: String, field := "") -> String:
	var key := "blank." + ("counter" if kind == "value" and field in NUMBERS else kind)
	var text := say(key)
	return say("blank.any", {"what": field_name(field)}) if text == "map." + key else text


## What a field is called on the right side and in the nodes.
func field_name(field: String) -> String:
	var key := "field." + field
	var text := say(key)
	return mission.readable(field) if text == "map." + key else text


# --- The list ------------------------------------------------------------------------------------

var _field := ""
var _elsewhere := Callable()     # and once it was asked, its rows
var otherwise := Callable()      # for what the list has nothing for at all, see choose_from
var _others := []
var typed := ""                 # what was looked for when a row was taken: "after 2 minutes" says the time as well
var not_around := ""         # the group that gets the order: an area around itself is no aim. Counts for the next `ask` only

func is_open() -> bool:
	return _over != null and is_instance_valid(_over)


func close() -> void:
	_elsewhere = Callable()
	_others = []
	if is_open():
		_over.queue_free()
		_give_back.call_deferred(_had_it)
	_over = null
	_many = null


var _had_it: Variant               # who had the keys before the list opened

# Over a sheet, Enter goes on where it was before the list opened.
func _give_back(to: Variant) -> void:
	if window._sheet == null or is_open() or not is_instance_valid(to) or not to.is_visible_in_tree():
		return
	var now: Control = window.get_viewport().gui_get_focus_owner()
	if now == null or now == _find:
		window.by_keys.ready(to)


## Opens under `near`. `done` gets the new value, or null for "leave it out", which is only offered with `can_go`.
## `more` are entries that go first, such as "who was noticed".
func ask(near: Rect2, kind: String, value: Variant, done: Callable, can_go := false, more := [], field := "") -> void:
	close()
	_field = field
	_as_it_was = []
	_kind = kind
	_done = done
	_many = (value.duplicate() if value is Array else []) if kind in ["groups", "persons", "places"] else null
	var single: String = {"groups": "group", "persons": "person", "places": "place"}.get(kind, kind)
	_all = more.duplicate()
	_all.append_array(_those_first(mission.options(single), field) if single == "group" else mission.options(single))
	# A town is a place for everybody but the file. Its area is made when it's needed.
	if single == "place":
		for spot in window.desk.spots_without_area(window.ready_made.nearest_to(window.view.to_map(window.view.size * 0.5))):
			_all.append([{TOWN: spot[0]}, spot[1], say("blank.town" if not spot[0].begins_with("bridge.") else "blank.bridge")])
		# "Attack the truck": wherever it is, there is an area that goes along with it.
		for id in mission.ids("groups").slice(0, MOST):
			if mission.name_of(id) == not_around:                # nobody walks to where they are themselves
				continue
			_all.append([{AROUND: id}, say("blank.wherever", {"who": mission.title(id)}), "", say("layer.groups")])
	not_around = ""
	if single == "value" and (field == "set" or field in NUMBERS):       # it is a word, and only the player picks it
		_all = _all.filter(func(one: Array) -> bool: return not (one[0] is String and one[0] == "difficulty"))
	# Counted from its own last run, a trigger would wait for itself.
	if single == "event" and field == "since" and window.desk.chosen.size() == 1:
		_all = _all.filter(func(one: Array) -> bool: return not one[0] is String or "events." + one[0] != window.desk.chosen[0])
	if single == "value" and field in NUMBERS:
		_all = _all.filter(func(one: Array) -> bool:
			var about: Variant = mission.value_of(str(one[0]))
			return not about is Dictionary or str(about.get("type")) == "number")
	var writes: bool = single in ["time", "number", "percent", "text", "anything", "sum", "name"]
	if can_go and (value != null or writes):
		_all.append([null, say("blank.leave_out"), ""])
	_open(near, say("blank.write_talk") if single == "talk" else say("list.search") if not writes else say("blank.write_" + ("time" if single == "time" else ("text" if single in ["text", "name"] else "number"))))
	if _can_be_new(single):
		_foot(say("new.counter" if single == "value" and field in NUMBERS else "new." + CAN_BE_NEW[single]), func() -> void: _make_new(single))
	if single in ON_MAP and window.mode != "loading":
		_foot(say("blank.on_map"), func() -> void:
			var then := _done
			var several: Variant = _many
			close()
			window.pick_on_map(single, say("pick_on." + ("person" if single == "person" else ("path" if single == "path" else ("place" if single == "place" else "group")))), func(name: String) -> void:
				if several != null:
					several.append(name)
				then.call(name if several == null else several)))
	# Who is sent or ordered often isn't there yet.
	if single == "group" and field in ["send", "order"] + HELPERS and window.mode != "loading":
		_foot(say("blank.new_group"), func() -> void:
			var then := _done
			var at := _near
			close()
			window.quick.new_group(at, field == "send", then))
	if _many != null:
		_foot(say("ok"), func() -> void:
			var got: Array = _many
			var then := _done
			close()
			then.call(got))
	if writes:
		_find.text = _as_text(single, value)
		_as_it_was = [_find.text, value]
		_find.select_all()
	_fill()


# Whom a trigger can order or send comes first. A group that a player leads doesn't listen to triggers.
const HELPERS := ["first", "second"]          # blanks of the ready-made counter-attack
const ORDERED := ["order"] + HELPERS

func _those_first(some: Array, field: String) -> Array:
	var fits := func(one: Array) -> bool:
		var e: Variant = mission.entry("groups." + str(one[0]))
		return not e is Dictionary or (mission.leader(e) != "player" if field in ORDERED else mission._yes(e.get("waits")) if field == "send" else true)
	return some.filter(fits) + some.filter(func(one: Array) -> bool: return not fits.call(one)).map(func(one: Array) -> Array: return [one[0], one[1], say("blank.led_by_player") if field in ORDERED else say("blank.is_there")])


## A list of anything: `all` is [[value, text, small words, heading], ...].
## `otherwise`, set after opening the list, is for what the list doesn't have: it gets the text and gives [name, small words, what to do] or [].
## `elsewhere` gives rows that answer another question, each with what to call as its first entry. They stand first once nothing
## in the list has all of the words, and last while only a few rows do: whoever is asked "when?" and types "surrender" means something, and hears where it belongs.
func choose_from(near: Rect2, all: Array, hint: String, done: Callable, elsewhere := Callable()) -> void:
	close()
	_elsewhere = elsewhere
	otherwise = Callable()
	_kind = "list"
	_all = all
	_done = done
	_open(near, hint)
	# As wide as its longest row, within reason.
	var font: Font = _find.get_theme_font("font")
	var wide := NARROW
	for one in all.slice(0, 200):
		var small: String = str(one[2]).left(26) if one.size() > 2 else ""
		wide = maxf(wide, font.get_string_size(str(one[1]).left(80) + "   " + small, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(14)).x + (150.0 if _has_picture(one) else 60.0))
	_over.get_child(0).custom_minimum_size.x = minf(wide, WIDE)
	_fill()


func _open(near: Rect2, hint: String) -> void:
	_had_it = window.get_viewport().gui_get_focus_owner()
	window._let_go()
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_STOP
	_over.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	window._root.add_child(_over)
	var pane: PanelContainer = parts.floating()
	pane.custom_minimum_size.x = NARROW
	_over.add_child(pane)
	var all: VBoxContainer = look.column(6)
	pane.add_child(parts.padded(all, 10, 10))
	_find = parts.field("", Callable(), hint, 600)
	_find.text_changed.connect(func(_t: String) -> void:
		# A letter can still arrive in the moment in which the list closes.
		if not is_open():
			return
		_at = 0
		_fill())
	all.add_child(_find)
	_rows = look.column(0)
	var scroll: ScrollContainer = parts.scroll(_rows)
	scroll.custom_minimum_size.y = 0
	scroll.name = "Scroll"
	all.add_child(scroll)
	var foot := HFlowContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("h_separation", 6)
	all.add_child(foot)
	_at = 0
	_near = near
	_find.grab_focus()

var _near := Rect2()


## The blank lies somewhere else now, because the sentence around it was laid out anew.
func move_to(near: Rect2) -> void:
	if is_open():
		_near = near
		_lay_out()


func _foot(text: String, press: Callable) -> void:
	_find.get_parent().get_node("Foot").add_child(parts.button(text, press))


# --- What fits ---------------------------------------------------------------------------------
#
# People type what they would say: "when the tank is destroyed", "spawn enemies". So small words don't count, the end of a
# word doesn't either, and if nothing has all of the words, what has most of them is shown.

## The words to look for, each as it was typed and without its end.
func _wanted(text: String) -> Array:
	var small := say("list.small_words").split(" ", false)
	var all: Array = Array(text.to_lower().replace(",", " ").replace("?", " ").replace("…", " ").split(" ", false)).slice(0, 12)
	var out: Array = all.filter(func(w: String) -> bool: return not w in small and not (w[0].is_valid_int() and not w.contains("%")))
	return (out if not out.is_empty() else all).map(func(w: String) -> Array: return [w, _stem(w)])


static func _stem(word: String) -> String:
	for end in ["ing", "ed", "es", "s", "e"]:
		if word.ends_with(end) and word.length() - end.length() >= 3:
			var out := word.left(-end.length())
			return out.left(-1) if out.length() > 3 and out[-1] == out[-2] else out
	return word


## How well one word fits an entry: 0 begins a word of its name, 1 is in its name, 2 is another word for it, 3 is only in what
## is said about it, 9 not at all. `one[5]` has the other words for the same thing, the best one first.
static func _fit(one: Array, word: Array) -> int:
	var name := " " + str(one[1]).to_lower()
	var also := " " + str(one[5]).to_lower() if one.size() > 5 else ""
	if name.contains(" " + word[0]) or name.contains(" " + word[1]):
		return 0
	if name.contains(word[0]):
		return 1
	# What is left of a short word begins many others: "comes" isn't "command".
	if also.contains(" " + word[0]) or (also.contains(" " + word[1]) if word[1].length() > 3 else Array(also.split(" ", false)).any(func(w: String) -> bool: return _stem(w) == word[1])):
		return 2
	return 3 if (str(one[2]) + also).to_lower().contains(word[0]) else 9


## The entries that fit, best first, and whether they have all of the words.
func _found(text: String, among := _all) -> Array:
	if text == "":
		return [among, true, true]
	var wanted := _wanted(text)
	var only: String = str(wanted[0][0]) if wanted.size() == 1 else ""
	# Numbers aren't looked for, but of two that fit as well, the one with the number comes first: "part 2".
	var numbers := Array(text.split(" ", false)).slice(0, 12).map(func(w: String) -> String: return w.lstrip("(#").rstrip(").,")).filter(func(w: String) -> bool: return w.is_valid_int())
	var whole := []                    # [how well, numbers it hasn't, place in the list]. Sorting doesn't keep the order of equals
	var part := []
	for i in among.size():
		var one: Array = among[i]
		if one[0] == null and _kind != "list":
			whole.append([99, 0, i])
			continue
		var name := str(one[1]).to_lower()
		if name == text or name.begins_with(text):
			whole.append([-2 if name == text else -1, 0, i])
			continue
		var fits := wanted.map(func(w: Array) -> int: return _fit(one, w))
		var none: int = fits.count(9)
		var without: int = 0 if numbers.is_empty() else numbers.filter(func(n: String) -> bool: return not name.contains(n)).size()
		if none == 0:
			# What only turns up in an explanation comes last.
			whole.append([fits.reduce(func(sum: int, f: int) -> int: return sum + f, 0) + (20 if 3 in fits else 0) - int(only != "" and one.size() > 5 and str(one[5]).get_slice(" ", 0) == only), without, i])
		elif none < fits.size() and fits.any(func(f: int) -> bool: return f < 3):
			part.append([none * 10 + fits.reduce(func(sum: int, f: int) -> int: return sum + (f if f < 9 else 0), 0), without, i])
	var has_all := whole.any(func(w: Array) -> bool: return w[0] < 99) or part.is_empty() or _can_be_new(_kind)      # a new name isn't looked for
	var best := whole if has_all else part
	best.sort()
	# In a list of things to do, an explanation that happens to have the word is no answer if something else is.
	if _kind == "list" and has_all and best.any(func(w: Array) -> bool: return w[0] < 20):
		best = best.filter(func(w: Array) -> bool: return w[0] < 20)
	var by_name: bool = has_all and best.any(func(w: Array) -> bool: return w[0] < 20)
	return [best.slice(0, MOST if has_all else CLOSEST).map(func(w: Array) -> Array: return among[w[2]]), has_all, by_name]


func _fill() -> void:
	parts.clear(_rows)
	var wanted := _find.text.strip_edges().to_lower()
	var fits := _found(wanted)
	var found: Array = fits[0]
	if _writes():
		found = _all.duplicate()
	_shown = found.slice(0, MOST)
	if wanted != "" and _elsewhere.is_valid() and (not fits[2] or found.size() <= FEW):
		if _others.is_empty():
			_others = _elsewhere.call()
		var there := _found(wanted, _others)
		if fits[2] and not found.is_empty():
			# What fits stays first. With so few, there is room for the other way to do it.
			if there[1] and there[2]:
				_shown = _shown + _from(there[0])
		elif there[1] and (there[2] or found.is_empty() or not fits[1]):
			_shown = _from(there[0]) + _shown
	# What was written can become something new, also when nobody looks for the button.
	if wanted != "" and _can_be_new(_kind) and not found.any(func(one: Array) -> bool: return str(one[1]).to_lower() == wanted):
		var text := _find.text.strip_edges()
		if _kind == "ending":
			for how in ["won", "lost"]:
				_shown.append([{NEW: how}, say("blank.new_ending_" + how, {"text": text}), ""])
		else:
			_shown.append([{NEW: ""}, say("blank.new_" + _kind, {"text": text}), ""])
	var closest: bool = not fits[1] and not found.is_empty() and _shown.size() == found.size()
	# A whole sentence of which only some words fit may be something else altogether.
	if closest and wanted.split(" ", false).size() > 2 and _kind == "list" and otherwise.is_valid():
		var instead: Array = otherwise.call(_find.text.strip_edges())
		if not instead.is_empty():
			_shown.append([{OTHERWISE: instead[2]}, instead[0], instead[1]])
	_at = clampi(_at, 0, maxi(_shown.size() - 1, 0))
	var under := ""
	var chosen: Control = null
	if closest:
		_rows.add_child(parts.padded(look.paragraph(say("blank.closest"), 2, 13, look.FAINT), 8, 6))
	for i in _shown.size():
		var one: Array = _shown[i]
		var heading: String = str(one[3]) if one.size() > 3 else ""
		if heading != under and wanted == "":
			under = heading
			_rows.add_child(parts.padded(look.heading(heading), 8, 8, 8, 2))
		# The headings are gone while one searches. Two rows of the same name need theirs: a tank of the East, one of the West.
		if wanted != "" and heading != "" and str(one[2]) == "" and _shown.any(func(other: Array) -> bool: return other[1] == one[1] and other != one):
			one = one.duplicate()
			one[2] = heading
		var row := _row(one, i)
		_rows.add_child(row)
		if i == _at:
			chosen = row
	if _shown.is_empty() and not _writes():
		_rows.add_child(parts.padded(look.paragraph(say("blank.nothing" if wanted != "" or not _can_be_new(_kind) else "blank.no_talks" if _kind == "talk" else "blank.none_yet"), 3, 13, look.FAINT), 8, 6))
		var other: Array = otherwise.call(_find.text.strip_edges()) if _kind == "list" and otherwise.is_valid() and wanted != "" else []
		if not other.is_empty():
			_shown = [[{OTHERWISE: other[2]}, other[0], other[1]]]
			_rows.add_child(_row(_shown[0], 0))
	_lay_out()
	if chosen != null:
		_show_row.call_deferred(chosen)


# Rows that answer another question say which one.
func _from(rows: Array) -> Array:
	return rows.slice(0, FROM_ELSEWHERE).map(func(one: Array) -> Array: return [{ELSE: one[0]}, say(one[3], {"what": one[1]}), ""])


# Without a type: the list can be closed before this runs, and then the row is gone.
func _show_row(row: Variant) -> void:
	if is_open() and is_instance_valid(row) and row.is_inside_tree():
		_rows.get_parent().ensure_control_visible(row)


static func _has_picture(one: Array) -> bool:
	return one.size() > 4 and one[4] is Callable and one[4].is_valid()


func _row(one: Array, i: int) -> Button:
	var made: Button = parts.button("", func() -> void:
		_at = i
		_take())
	var about: String = look.plain(str(one[2]) if one.size() > 2 else "", 150).strip_edges()
	if about.contains("`"):
		about = window.means(about)
	# Beside the name only if both have room there.
	var font: Font = _find.get_theme_font("font")
	# A row can bring a picture, as what makes one: only the rows that are shown pay for it.
	var picture: Control = one[4].call() if _has_picture(one) else null
	var left := 9.0 if picture == null else 18.0 + picture.custom_minimum_size.x
	var wide: float = maxf(NARROW, _over.get_child(0).custom_minimum_size.x) - 51.0 - left
	var both := font.get_string_size(look.plain(one[1], 80), HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(14)).x + font.get_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(12)).x + 20.0
	# A key such as "Ctrl+D" always stays in the same line, and a long name gives way to it.
	var tag := about.length() <= 14
	var long := about != "" and both > wide and not tag
	# What is said about it may take two lines.
	var two := long and font.get_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(12)).x > wide
	made.custom_minimum_size.y = maxf(60 if two else 44 if long else 29, 0.0 if picture == null else picture.custom_minimum_size.y + 8.0)
	made.add_theme_stylebox_override("normal", look.box(Color(look.ACCENT, 0.18) if i == _at else Color.TRANSPARENT, 8, 2))
	var ticked: bool = _many != null and one[0] in _many
	var name: Label = look.label(("✓ " if ticked else "") + look.plain(one[1], 80), 14, look.INK if one[0] != null else look.SOFT, 560)
	if picture != null:
		picture.position = Vector2(9, 4)
		made.add_child(picture)
	name.set_anchors_preset(Control.PRESET_FULL_RECT)
	name.offset_left = left
	name.offset_right = -9
	name.offset_top = 3 if long else 5
	if about != "" and tag:
		name.offset_right -= font.get_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(12)).x + 12.0
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	made.add_child(name)
	if about != "":
		var small: Label = look.label(about, 12, look.FAINT)
		small.set_anchors_preset(Control.PRESET_FULL_RECT)
		small.offset_left = left
		small.offset_right = -9
		small.offset_top = 23 if long else 6
		small.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if two:
			small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			small.max_lines_visible = 2
		if long:
			made.tooltip_text = window.means(look.plain(one[2], 400))
		else:
			small.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		made.add_child(small)
	return made


func _lay_out() -> void:
	var pane: Control = _over.get_child(0)
	var scroll: ScrollContainer = _rows.get_parent()
	var most := clampf(window._root.size.y - 180.0, 120.0, 360.0)
	scroll.custom_minimum_size.y = minf(_rows.get_combined_minimum_size().y, most)
	pane.size = Vector2.ZERO
	pane.reset_size()
	var room: Vector2 = window._root.size - Vector2(8, 8)
	var at := Vector2(_near.position.x, _near.end.y + 5)
	if at.y + pane.size.y > room.y and _near.position.y - 5 - pane.size.y > 8:
		at.y = _near.position.y - 5 - pane.size.y
	pane.position = at.min(room - pane.size).max(Vector2(8, 8))


## Every key while the list is open. The others go on into the field.
func key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_ESCAPE:
			close()
		KEY_ENTER, KEY_KP_ENTER, KEY_TAB:
			_take()
		KEY_DOWN, KEY_UP:
			_at = clampi(_at + (1 if event.keycode == KEY_DOWN else -1), 0, maxi(_shown.size() - 1, 0))
			_moved = true
			_fill()
		_:
			_moved = false
			return false
	return true

var _moved := false


func _writes() -> bool:
	return _kind in ["time", "number", "percent", "text", "anything", "sum", "name"]


var _as_it_was := []               # [what the field showed at first, the value]

func _take() -> void:
	var then := _done
	var one: Variant = _shown[_at] if _at < _shown.size() else null
	if _writes() and not (_moved or not _find.has_focus()):
		# "@bridge.fell" is shown as its words. Whoever only looks at it doesn't write them in its place.
		var same: bool = _as_it_was.size() == 2 and _as_it_was[1] != null and _find.text == _as_it_was[0]
		var value: Variant = _as_it_was[1] if same else _read(_kind, _find.text)
		if value == null:
			_find.add_theme_color_override("font_color", EMPTY)
			window.toast(say("blank.not_" + ("time" if _kind == "time" else "number")))
			return
		one = [value]
	if one == null:
		return
	typed = _find.text if _kind == "list" else ""
	if one[0] is Dictionary and one[0].has(ELSE):
		close()
		one[0][ELSE].call()
		return
	if one[0] is Dictionary and one[0].has(OTHERWISE):
		close()
		one[0][OTHERWISE].call()
		return
	if one[0] is Dictionary and one[0].has(NEW):
		_make_new(_kind, true, one[0][NEW])
		return
	if one[0] is Dictionary and one[0].has(AROUND):
		var several: Variant = _many
		close()
		mission._as_one(say("do.add", {"what": say("one.area")}), func() -> void:
			var area: String = window.quick.area_around(one[0][AROUND])
			if area != "":
				then.call(area if several == null else several + [area]))
		return
	if one[0] is Dictionary and one[0].has(TOWN):
		var made: String = window.desk.area_on_town(one[0][TOWN])
		if made == "":
			window.toast(window.desk.edits.why)
			return
		if _many != null:
			_all.erase(one)
			_all.append([mission.name_of(made), mission.title(made), ""])
		one = [mission.name_of(made)]
	# A name for several groups stands alone, in place of a list of single ones.
	if _many != null and not (one.size() > 4 and one[4] == "whole"):
		if one[0] in _many:
			_many.erase(one[0])
		else:
			_many.append(one[0])
		_fill()
		return
	close()
	then.call(one[0])


# Somebody new can only speak, from far away. They stand nowhere, so nothing else can happen to them.
func _can_be_new(kind: String) -> bool:
	return CAN_BE_NEW.has(kind) and (kind != "person" or _field == "speaker")


func _make_new(kind: String, at_once := false, how := "") -> void:
	var then := _done
	var called := _find.text.strip_edges()
	close()
	if kind == "goal" and _field == "start":
		window.quick.ask_goal_to_open.call_deferred(_near, called, then)
		return
	if kind == "sound":
		window._mission_sheet.around.ask_new.call_deferred(func(id: String) -> void: then.call(mission.name_of(id)))
		return
	if kind == "talk" and at_once:
		_begin_talk(called, then)
		return
	if kind == "talk":
		_new_talk(called, then)
		return
	var made: Dictionary = {"value": {"type": "number", "start": 0} if _field in NUMBERS else {"type": "switch", "start": false}, "talk": {"kind": "story", "lines": []}, "goal": {"do": "story", "text": called if called != "" else say("new.goal_name")},
		"person": {"name": called if called != "" else say("new.person_name"), "side": mission.led_by_players()[0] if not mission.led_by_players().is_empty() else window.desk.side},
		"ending": {"result": how if how != "" else "won", "title": called if called != "" else say("new.ending_name")},
		# Whoever chooses it in a trigger earns it by that trigger.
		"achievement": {"title": called if called != "" else say("new.achievement_name")}}[kind]
	var id: String = mission.add(CAN_BE_NEW[kind], made, called if called != "" else say("one." + kind))
	if id == "":
		window.toast(window.desk.edits.why)
	else:
		then.call(mission.name_of(id))


# A talk begins with what is said, and the first words are its name. The other lines are written under Talks.
func _new_talk(begun: String, then: Callable) -> void:
	window.ask_for_text(say("talk.first_line"), begun, say("ok"), _begin_talk.bind(then))


func _begin_talk(text: String, then: Callable) -> void:
	var out := [""]              # a function inside gets only copies of the plain variables outside
	var speaker: Variant = _likely_speaker()
	mission._as_one(say("do.add", {"what": say("one.talk")}), func() -> void:
		# Without anybody in the mission somebody far away speaks, so that a first talk needs nothing else.
		var who: Variant = speaker
		if who == null:
			who = mission.far_away(window.desk.side)
		out[0] = mission.add_talk({"kind": "story", "lines": [{"who": who, "say": text}]}, window.scripts.sheets.name_from(text)))
	if out[0] == "":
		window.toast(window.desk.edits.why)
		return
	then.call(mission.name_of(out[0]))
	if speaker == null:
		window.toast(say("talk.far_away_speaks"))


## Who speaks in the open trigger: somebody it names, or somebody of a group it is about. Otherwise one of the players' own,
## and null if there is nobody: an enemy who happens to have a name doesn't report to the players, and the dead say nothing.
func _likely_speaker() -> Variant:
	var people: Array = mission.options("person").filter(func(one: Array) -> bool: return one[0] is String and not one[0].begins_with("$"))
	var open: Variant = mission.entry(window.desk.chosen[0]) if window.desk.chosen.size() == 1 else null
	if open is Dictionary and window.desk.chosen[0].begins_with("events."):
		var about := JSON.stringify(open.get("when"))
		# An area that goes along with a group is about that group.
		for id in mission.ids("areas"):
			if about.contains('"%s"' % mission.name_of(id)):
				about += JSON.stringify(mission.entry(id))
		people = people.filter(func(one: Array) -> bool: return not about.contains('"dead":"%s"' % one[0]))
		for one in people:
			if about.contains('"%s"' % one[0]):
				return one[0]
		for one in people:
			var group: String = mission.group_with(one[0])
			if group != "" and about.contains('"%s"' % mission.name_of(group)):
				return one[0]
	# Mostly it is one of the players' own.
	for one in people:
		if mission.entry("people." + one[0]) != null and mission.entry("people." + one[0]).get("side") in mission.led_by_players():
			return one[0]
	# Then somebody of no side, such as a farmer.
	for one in people:
		if mission.entry("people." + one[0]) != null and mission.entry("people." + one[0]).get("side") == null:
			return one[0]
	return null


# --- Writing -------------------------------------------------------------------------------------

func _as_text(kind: String, value: Variant) -> String:
	if value == null:
		return ""
	if kind == "text":
		return mission.read(value)
	return look.clock(float(value)) if kind == "time" and (value is int or value is float) else (parts.number_text(value) if value is int or value is float else str(value))


## What was written, as the file has it. null: it makes no sense. A sum begins with "=".
static func _read(kind: String, text: String) -> Variant:
	text = text.strip_edges()
	if kind == "text":
		return text
	if text.begins_with("=") or text.begins_with("$"):
		return text
	if kind == "time":
		var bits := text.split(":")
		if bits.size() == 2 and bits[0].is_valid_int() and bits[1].is_valid_int() and int(bits[0]) >= 0 and int(bits[0]) < 1000 and int(bits[1]) >= 0 and int(bits[1]) < 60:
			return "%d:%02d" % [int(bits[0]), int(bits[1])]
		if text.is_valid_int() and int(text) >= 0 and int(text) < 60000:
			return "%d:%02d" % [int(text) / 60, int(text) % 60]
		return null
	var number: Variant = int(text) if text.is_valid_int() else (text.replace(",", ".").to_float() if text.replace(",", ".").is_valid_float() else null)
	if number != null and is_finite(number) and absf(number) < 1e9:
		return number
	if kind == "anything":
		return {"on": true, "yes": true, "true": true, "off": false, "no": false, "false": false}.get(text.to_lower(), text if text != "" else null)
	return text if kind in ["sum", "name"] and text != "" else null
