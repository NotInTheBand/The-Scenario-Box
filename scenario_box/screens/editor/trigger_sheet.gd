extends Control
## The sheet over the map for what has no place on it. For triggers it holds the head, the switch between sentences, nodes
## and script, and everything these three share: filling a blank, adding, moving and removing steps, and the clipboard.
## Talks, goals and values are in `sheets.gd`.

const BACK := Color(0.055, 0.066, 0.075)
const VIEWS := ["lines", "nodes", "script"]
## Rows of the list with a page of their own, and its file.
const PAGES := {"seats": "role_sheet", "unit_types": "unit_sheet", "briefing": "briefing_sheet", "difficulty": "difficulty_sheet", "limits": "limits_sheet", "campaign": "campaign_sheet", "music": "media"}
const HEAD := 52.0
## The headings of the list of words, in the order in which most missions need them.
const ORDERS := "Orders"
const UNDER := ["Groups", ORDERS, "People", "People speak", "Places", "On the map", "Goals", "Players", "Talks", "Switches", "Time", "Together", "On the way"]

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission
var tell: RefCounted:
	get: return window.tell

var view := "lines"
var id := ""                       # the open trigger, or "" for all of them
var body: Control
var _head: HBoxContainer
var _name: Label
var _name_wide := 0.0
var _number: Label
var _views := {}
var media: Control:                # sounds and faces, also for a talk and a person
	get: return page("music")
var around: RefCounted:            # what the world sounds like, a tab of the same sheet
	get: return media.tab("around")
var talking: RefCounted:           # recordings or noises, for a mission, a person and a line
	get:
		if talking == null:
			talking = window.late.call("talking").new()
			talking.sheet = self
		return talking
var _sheets: Control
var _pages := {}                   # rows of which one entry fills the sheet: roles and unit types
var _ready_to_fill := false


func say(key: String, values := {}) -> String:
	return look.say("map." + key, values)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var ground := ColorRect.new()
	ground.color = BACK
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	var bar: PanelContainer = parts.sheet("bottom")
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = HEAD
	add_child(bar)
	_head = look.row(8)
	resized.connect(_fit_head)
	bar.add_child(parts.padded(_head, 14, 9, 12, 9))
	body = Control.new()
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.offset_top = HEAD
	body.clip_contents = true
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(body)
	_sheets = _put_view(window.scripts.sheets.new())
	_ready_to_fill = true


func _put_view(made: Control) -> Control:
	made.sheet = self
	made.set_anchors_preset(Control.PRESET_FULL_RECT)
	made.visible = false
	body.add_child(made)
	return made


## Whether a long list is still being filled, see sheets.gd.
func is_filling() -> bool:
	return visible and now() != null and now().has_method("is_filling") and now().is_filling()


func now() -> Control:
	return _view(view) if desk.layer == "triggers" else page(desk.layer) if PAGES.has(desk.layer) else _sheets


# Each is made when somebody first looks at it.
func _view(which: String) -> Control:
	if not _views.has(which):
		_views[which] = _put_view(window.late.call("trigger_" + which).new())
	return _views[which]


func page(which: String) -> Control:
	if not _pages.has(which):
		_pages[which] = _put_view(window.late.call(PAGES[which]).new())
	return _pages[which]


func fill() -> void:
	if not _ready_to_fill or desk.edits == null:
		return
	id = desk.chosen[0] if desk.chosen.size() == 1 and mission.part_of(desk.chosen[0]) in ["events", "own_steps", "seats", "unit_types"] else ""
	for one in _views.values() + _pages.values() + [_sheets]:
		if one != now() and one.visible:
			one.visible = false
			one.left()
	now().visible = true
	_fill_head()
	_fit_head()
	now().fill()


func show_problems() -> void:
	if _ready_to_fill and visible:
		now().show_problems()


func show_as(which: String) -> void:
	if desk.layer != "triggers" or not which in VIEWS:
		return
	window._let_go()
	view = which
	fill()
	window._show_hint()


func hint() -> String:
	return now().hint()


## The sounds that come from this place, whether they begin by themselves or a trigger plays them there.
func sounds_at(place: String) -> Array:
	return mission.used_by("places." + place).filter(func(one: Dictionary) -> bool: return mission.part_of(one.id) == "sounds").map(func(one: Dictionary) -> String: return one.id)


## Nothing that a maker listens to goes on.
func hush() -> void:
	if _pages.has("music"):
		media.hush()


## What was typed as a script a moment ago counts now.
func settle() -> void:
	if _views.has("script"):
		_views.script.settle()


## Scripts with a mistake in them, which the mission doesn't have.
func unfinished() -> Dictionary:
	return _views.script.unfinished() if _views.has("script") else {}


func renamed(part: String, from: String, to: String) -> void:
	if _views.has("script"):
		_views.script.renamed(part, from, to)


func take_unfinished(all: Dictionary) -> Array:
	return _view("script").take_unfinished(all) if not all.is_empty() else []


## Another mission is open now.
func forget() -> void:
	if _views.has("script"):
		_views.script.forget()
	if _views.has("lines"):
		_views.lines.left()
	if _sheets != null:
		_sheets.forget()


## Mistakes at this spot or inside it, the worst first. Inside a step, those of the steps in it belong to them.
func problems_at(spot: String, whole := false) -> Array:
	return window.found.filter(func(f: Dictionary) -> bool:
		if str(f.get("id", "")) != id:
			return false
		var at: String = str(f.get("spot", ""))
		return at == spot or at.begins_with(spot + ".") and (whole or window._step_of(at) == spot))


func _fill_head() -> void:
	parts.clear(_head)
	var many: Array = mission.ids(desk.layer)
	var e: Variant = mission.entry(id) if id != "" else null
	if e is Dictionary:
		_head.add_child(parts.button("", func() -> void: desk.choose([]), "left", say(desk.layer + ".back")))
	var title: Label = look.label(mission.title(id) if e is Dictionary else say("head." + desk.layer), 17, look.INK, 640)
	title.custom_minimum_size.x = minf(title.get_combined_minimum_size().x * 1.05 + 14, 400.0)          # `_fit_head` takes what the buttons need
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_head.add_child(title)
	_name = title
	_name_wide = title.custom_minimum_size.x
	_number = null
	# The buttons of the nodes need that room, and the name stands in the panel beside them, too.
	title.visible = not (window._is_narrow and e is Dictionary and desk.layer == "triggers" and view != "lines")
	if e is Dictionary and window.helper_mark(id) != "":
		var made: Label = look.label("%s: %s" % [window.helper_name, window.helper_mark(id)], 13, window._marks.ON_DARK, 560)
		made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_head.add_child(made)
	if e is Dictionary and mission.part_of(id) == "events":
		var repeat: Variant = e.get("repeat")
		# The usual ones stand in the panel beside it and aren't worth a word here.
		if repeat is Dictionary:
			_tag(say("trigger.up_to", {"count": int(repeat.most) if repeat.most is float else repeat.most}) if repeat.has("most") else say("trigger.again"))
		if mission._yes(e.get("off")):
			_tag(say("trigger.off"))
		elif e.get("stage") is String:
			_tag(say("trigger.in_stage", {"stage": mission.shown("stage", e.stage)}))
	elif e == null and not desk.layer in mission.ALONE and desk.layer != "music":       # that sheet has lines and files, too
		_tag(str(many.size()))
		_number = _head.get_child(-1)
	_head.add_child(_spread())
	if desk.layer != "triggers":
		for one in now().tools():
			_head.add_child(one)
		if not desk.layer in mission.ALONE:
			_head.add_child(parts.button(say("new." + window.kind_of_new()), window.begin_entry.bind(window.kind_of_new()), "plus"))
		return
	if e == null and window.last_try.is_there():
		_head.add_child(parts.button(say("last.open"), window.last_try.open, "", say("last.open_tip")))
	if e == null and not window._is_narrow:           # both stand above the list on the left, too
		_head.add_child(parts.button(say("new.triggers"), window.new_entry.bind("triggers"), "plus"))
		_head.add_child(parts.button(say("ready.open"), window.ready_made.open, "plus", say("ready.open_tip")))
	for one in now().tools():
		_head.add_child(one)
	var pair := ButtonGroup.new()
	var row: HBoxContainer = look.row(0)
	for one in VIEWS:
		var b: Button = parts.toggle(say("view." + one), pair, "", "Ctrl+Shift+%d" % (VIEWS.find(one) + 1))
		b.button_pressed = one == view
		b.pressed.connect(show_as.bind(one))
		row.add_child(b)
	_head.add_child(row)


# With large text in a language with longer words the buttons need the room. The list at the left names the same.
func _fit_head() -> void:
	if not is_instance_valid(_name) or _name_wide <= 0.0:
		return
	_name.custom_minimum_size.x = _name_wide
	for one in [_name, _number]:
		if is_instance_valid(one) and one.has_meta("no_room"):
			one.remove_meta("no_room")
			one.visible = true
	var over := _head.get_combined_minimum_size().x + 26.0 - size.x
	if over <= 0.0 or size.x < 100.0:
		return
	if not _name.visible:
		_trim_first()
		return
	_name.custom_minimum_size.x = maxf(_name_wide - over, 60.0)
	if over > _name_wide - 60.0:
		for one in [_name, _number]:
			if is_instance_valid(one):
				one.set_meta("no_room", true)
				one.visible = false
	_trim_first()


func _trim_first() -> void:
	var over := _head.get_combined_minimum_size().x + 26.0 - size.x
	for one in _head.get_children():
		if over > 0.0 and one is Button and one.visible and one.text != "" and one != _name:
			var wide: float = one.get_combined_minimum_size().x
			one.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			one.custom_minimum_size.x = maxf(wide - over, 60.0)
			if one.tooltip_text == "":
				one.tooltip_text = one.text
			return


func _spread() -> Control:
	var made: Control = look.gap()
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return made


func _tag(text: String) -> void:
	var made: Label = look.label(text, 13, look.SOFT)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(made)


# --- A sentence, laid out ------------------------------------------------------------------------

## Words and chips one after the other, in lines of this width. Its size is known at once, without waiting for a frame.
func flow(bits: Array, width: float, big := 15, ink := Color.TRANSPARENT) -> Control:
	var made := Control.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = look.font(450)
	var high := big + 13.0
	var at := Vector2.ZERO
	var line := 0
	var space: float = font.get_string_size("  ", HORIZONTAL_ALIGNMENT_LEFT, -1, big).x * 0.8
	for bit in bits:
		if bit.has("text"):
			var rest: PackedStringArray = look.plain(bit.text, 400).split(" ", false)
			if at.x > 0 and not rest.is_empty() and rest[0].left(1) in [",", ".", ":", ";"]:
				at.x -= space * 0.75          # a comma belongs to the word before it
			while not rest.is_empty():
				var text := ""
				# Not even the first word fits behind what is there: then all of it begins the next line.
				if at.x > 0 and at.x + font.get_string_size(rest[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > width:
					at = Vector2(0, at.y + high + 4)
				while not rest.is_empty():
					var more := (text + " " if text != "" else "") + rest[0]
					if text != "" and at.x + font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > width:
						break
					text = more
					rest.remove_at(0)
				var long: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
				if at.x > 0 and at.x + long > width:
					at = Vector2(0, at.y + high + 4)
				var label: Label = look.label(text, big, look.INK if ink == Color.TRANSPARENT else ink)
				label.position = at + Vector2(0, (high - big * 1.4) * 0.5 + 1)
				label.size = Vector2(minf(long + 2, width), big * 1.4)
				label.clip_text = long > width
				made.add_child(label)
				at.x += long * 1.02 + space
				if not rest.is_empty():
					at = Vector2(0, at.y + high + 4)
		else:
			var chip: Button = window.blank.chip(bit, func(c: Button) -> void: fill_blank(c, bit), big)
			# Asked for its smallest size, a button outside of the window keeps the answer. So whoever is too long is cut first.
			var wide: float = look.font(560).get_string_size(chip.text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + 22
			if wide > width:
				# Before anybody asks for its least size, or it keeps the one for all of its text.
				chip.clip_text = true
				chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				chip.tooltip_text = chip.text
				wide = width
			else:
				wide = minf(maxf(wide, chip.get_combined_minimum_size().x), width)
			if at.x > 0 and at.x + wide > width:
				at = Vector2(0, at.y + high + 4)
			chip.position = at
			chip.size = Vector2(wide, high)
			made.add_child(chip)
			at.x += wide + space
	made.custom_minimum_size = Vector2(width, at.y + high)
	made.size = made.custom_minimum_size
	return made


# --- Blanks --------------------------------------------------------------------------------------

## Opens the list for a blank, and writes what was taken into the trigger.
func fill_blank(chip: Control, bit: Dictionary, and_next := false) -> void:
	var trigger := id
	var spot: String = bit.spot
	desk.spots = [window._step_of(spot)]
	desk.chosen_changed.emit()
	# The chip may be gone after that: its place is what counts.
	var near := chip_rect(spot, chip)
	_follow.call_deferred(spot)
	if bit.kind == "condition":
		ask_word("conditions", near, func(entry: Dictionary) -> void:
			mission.put_in(trigger, spot, entry)
			next_blank(spot))
		return
	var step: String = window._step_of(spot)
	var part := "conditions" if window._details.mission_details.is_condition(spot) else "steps"
	var holder: Variant = mission.at_spot(mission.entry(trigger), mission.parent_of(spot))
	var word: String = tell.word_of(holder, part)
	var must: Array = tell.needed(word, part, holder if holder is Dictionary else {})
	window.filling(trigger)
	window.blank.not_around = str(holder.order) if holder is Dictionary and holder.has("order") else ""
	window.blank.ask(near, bit.kind, bit.value, func(value: Variant) -> void:
		if bit.kind == "order" and value is String and holder is Dictionary:
			mission.put_in(trigger, mission.parent_of(spot), window._details.mission_details.order_for(holder, value))
		elif bit.field == "order" and _has_to_come_first(trigger, step, value):
			# Nobody hears an order before they are on the field.
			mission._as_one(window._say("do.change"), func() -> void:
				mission.put_in(trigger, spot, value)
				mission.insert(trigger, mission.parent_of(step), int(mission.last_of(step)), [{"send": value}]))
			window.toast(window._say("then.sent_first", {"who": mission.title("groups." + str(value))}))
			step = "%s.%d" % [mission.parent_of(step), int(mission.last_of(step)) + 1]
			desk.spots = [step]
			desk.chosen_changed.emit()
		else:
			mission._as_one(window._say("do.change"), func() -> void:
				mission.put_in(trigger, spot, value)
				mission.call_copy(trigger, bit.value, value)
				# Whoever is sent in can't stand there already. Those that were marked as "there from the start" come later from now on.
				var sent: Variant = mission.entry("groups." + str(value)) if bit.field == "send" else null
				if sent is Dictionary and not mission._yes(sent.get("waits")) and not (holder is Dictionary and mission._yes(holder.get("anew"))):
					mission.change("groups." + str(value), {"waits": true})
					window.toast(window._say("then.comes_later", {"who": mission.title("groups." + str(value))})))
		if and_next:
			next_blank(step), not bit.field in must, window.blanks_for(bit.kind, bit.field, tell.about(word, part) if word != "" else {}), str(bit.field))


# A group that comes later, and that no trigger sends in.
func _has_to_come_first(trigger: String, step: String, group: Variant) -> bool:
	var e: Variant = mission.entry("groups." + str(group))
	return group is String and e is Dictionary and mission._yes(e.get("waits")) and mission.last_of(step).is_valid_int() and mission.part_of(trigger) == "events" and window.quick.senders_of("groups." + group).is_empty()


# The lines were just built anew and have their places only a frame later.
func _follow(spot: String) -> void:
	await get_tree().process_frame
	var chip: Variant = _find_chip(now(), spot)
	if chip != null:
		window.blank.move_to(chip.get_global_rect())


func chip_rect(spot: String, chip: Variant = null) -> Rect2:
	var found: Variant = _find_chip(now(), spot)
	if found == null and is_instance_valid(chip):
		found = chip
	return found.get_global_rect() if found != null else Rect2(get_global_rect().get_center(), Vector2.ZERO)


func _find_chip(from: Node, spot: String) -> Variant:
	for one in from.find_children("*", "Button", true, false):
		if not one.is_queued_for_deletion() and one.has_meta("spot") and one.get_meta("spot") == spot:
			return one
	return null


## Every blank of the open trigger as it stands there, from top to bottom.
func chips() -> Array:
	return now().find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return b.has_meta("spot") and not b.is_queued_for_deletion())


## Opens the first blank inside this step that is still empty.
## A new trigger asks when it runs and then what it does, one list after the other. Esc ends that.
func begin(trigger: String) -> void:
	_begun = trigger
	_ask_when.call_deferred()

var _begun := ""

func _ask_when() -> void:
	for i in 3:
		await get_tree().process_frame
	if is_inside_tree() and visible and id == _begun and view != "script" and not window.blank.is_open():
		add_condition(now().rect_of("when"))


func next_blank(spot: String) -> void:
	_open_empty.call_deferred(spot)


func _open_empty(spot: String) -> void:
	# The lines are made anew one or two frames after a change.
	for i in 5:
		await get_tree().process_frame
		if not is_inside_tree() or not visible or window.blank.is_open():
			return
		# Once it is said when, what then happens is next, if that is still open.
		if spot.begins_with("when") and empty_bits(spot).is_empty() and mission.at_spot(mission.entry(id), "do.0") is Dictionary:
			spot = "do.0"
		if _begun == id and spot.begins_with("when") and empty_bits(spot).is_empty():
			_begun = ""
			add_after("")
			return
		for bit in empty_bits(spot):
			var chip: Variant = _find_chip(now(), bit.spot)
			if chip != null:
				fill_blank(chip, bit, true)
				return


## What people say in the talk that this step plays, or "". One line for the sentence, more for its tip.
func first_words(spot: String, most := 1) -> String:
	var step: Variant = mission.at_spot(mission.entry(id), spot)
	var talk: Variant = mission.entry("talks." + step.talk) if step is Dictionary and step.get("talk") is String else null
	if not talk is Dictionary or not talk.get("lines") is Array:
		return ""
	var out := []
	for l in talk.lines.slice(0, most):
		if l is Dictionary and l.get("say") is String:
			var who: String = mission.shown("person", l.who) if l.get("who") is String else ""
			out.append(look.plain(("%s: " % who if who != "" else "") + "“%s”" % mission.read(l.say), 200))
	if talk.lines.size() > most and not out.is_empty():
		out[-1] += "  " + say("lines.more", {"count": talk.lines.size() - most})
	var ask: Variant = talk.get("then_ask")
	if ask is Dictionary and str(ask.get("text", "")) != "":
		var answers: Array = (ask.choices if ask.get("choices") is Array else []).filter(func(c: Variant) -> bool: return c is Dictionary and str(c.get("say", "")) != "")
		out.append(look.plain(say("ask.asks", {"question": mission.read(ask.text), "answers": " / ".join(answers.map(func(c: Dictionary) -> String: return mission.read(c.say)))}), 200))
	return "\n".join(out)


## A trigger in two short texts, "when" and "then". Of a talk they have its first words, because its name says little.
func in_short(trigger: String) -> Dictionary:
	var bits: Dictionary = tell.event_bits(mission.entry(trigger))
	for i in bits.then.size():
		var bit: Dictionary = bits.then[i]
		var talk: Variant = mission.entry("talks." + bit.value) if bit.get("kind") == "talk" and bit.get("value") is String else null
		var line: Variant = talk.lines[0] if talk is Dictionary and talk.get("lines") is Array and not talk.lines.is_empty() else null
		if line is Dictionary and line.get("say") is String and line.get("who") is String and mission.read(line.say) != "":
			var more: bool = talk.lines.size() > 1 or talk.get("then_ask") is Dictionary
			bits.then[i] = {"text": say("lines.says", {"who": mission.shown("person", line.who), "line": look.plain(mission.read(line.say), 70)}) + (" …" if more else "")}
			if i > 0 and bits.then[i - 1].has("text") and not str(bits.then[i - 1].text).begins_with(","):
				bits.then[i - 1] = {"text": ""}
	return {"when": tell.plain({"bits": bits.when}), "then": tell.plain({"bits": bits.then})}


func empty_bits(spot: String) -> Array:
	var whole: Variant = mission.entry(id)
	var entry: Variant = mission.at_spot(whole, spot)
	var told: Dictionary = tell.condition(entry, spot) if window._details.mission_details.is_condition(spot) else tell.step(entry, spot)
	return told.bits.filter(func(b: Dictionary) -> bool: return b.has("spot") and b.value == null and not b.has("usual"))


# --- New conditions and steps --------------------------------------------------------------------

## A list of words. `done` gets a new entry with its blanks still empty.
func ask_word(part: String, near: Rect2, done: Callable) -> void:
	var all := all_words(part)
	if part == "steps":
		# What has to do with this trigger goes first. The rest by name is found by typing it.
		var named: Array = window.quick.steps_by_name(id)
		all = named.filter(func(one: Array) -> bool: return one[3] == say("then.close")) + all + named.filter(func(one: Array) -> bool: return one[3] != say("then.close"))
	else:
		var later: String = say("comes.after")
		var likely: Array = window.quick.likely_conditions().map(func(one: Array) -> Array:
			return [one[1], say("when.of", {"who": window.desk.title_of(one[0]), "what": one[2]}), "", say("goal.of.likely"), "", look.words.get("map.also." + str(one[1].keys()[0]), "")])
		likely.append(["after", later.left(1).to_upper() + later.substr(1), "", say("goal.of.likely"), "", say("comes.also_time")])
		var names := likely.map(func(one: Array) -> String: return one[1])
		all = likely + all + window.quick.conditions_by_name().filter(func(one: Array) -> bool: return not one[1] in names)
	# In a new trigger, what should happen can be said first. Then it asks again when.
	var trigger := id
	var to_do := func() -> Array:
		return parts.with_signs(all_words("steps"), "steps", tell).map(func(one: Array) -> Array:
			var row: Array = one.duplicate()
			row[0] = func() -> void:
				if mission.insert(trigger, "do", 0, [window.quick.with_time(fresh(one[0], "steps") if one[0] is String else one[0], "steps")]):
					ask_word.call_deferred(part, near, done)
			row[3] = "blank.then"
			return row)
	var is_new: bool = part == "conditions" and mission.entry(trigger) is Dictionary and mission.entry(trigger).get("do") is Array and mission.entry(trigger).do.is_empty()
	all = parts.with_signs(all, part, tell)
	window.blank.choose_from(near, all, say("list.find_word" if part == "steps" else "list.find_condition"), func(word: Variant) -> void:
		if part == "conditions" and word is Dictionary:
			window.quick.take_condition(word, done)
		else:
			done.call(window.quick.with_time(fresh(word, part) if word is String else word, part)), to_do if is_new else Callable())
	# Whoever writes a sentence there means that somebody says it.
	if part == "steps":
		window.blank.otherwise = func(text: String) -> Array:
			if text.split(" ", false).size() < 3:
				return []
			return [say("steps.somebody_says", {"what": look.plain(text, 60)}), "", func() -> void:
				mission._as_one(say("do.add", {"what": say("one.talk")}), func() -> void:
					window.blank._begin_talk(text, func(talk: String) -> void: done.call({"talk": talk})))]


# The word list has its headings in English.
func _heading_of(under: String) -> String:
	var key := "map.heading." + under.to_lower().replace(" ", "_")
	return look.say(key) if look.words.has(key) else under


## Every word of a kind as a row of that list: [the word or a whole entry, its name, what it does, heading, "", other words].
func all_words(part: String) -> Array:
	var all := []
	var under: Array = UNDER.map(_heading_of)
	for one in tell.menu(part):
		if one.word in ["all", "any", "not"]:
			continue
		var heading := _heading_of(one.under)
		if not heading in under:
			under.append(heading)
		all.append([one.word, one.text, window.means(str(tell.about(one.word, part).get("says", ""))).get_slice(". ", 0), heading, "", look.words.get("map.also." + one.word, "")])
	if part == "steps":
		# Whoever wants men to attack looks for "attack", not for "give an order".
		for n in mission.words.get("orders", {}):
			var order: Dictionary = mission.words.orders[n]
			if not order.get("soon", false):
				all.append([window._details.mission_details.order_for({"order": null}, n), say("steps.order", {"what": look.say("eye.order." + n)}), str(order.get("says", "")).get_slice(". ", 0), _heading_of(ORDERS), "", look.words.get("map.also.order." + n, "")])
		for n in mission.all_of("own_steps"):
			if "own_steps." + str(n) != id:
				all.append([{"use": str(n)}, mission.title("own_steps." + str(n)), "", say("under.own")])
		var ready: Dictionary = mission.words.get("ready", {})
		for n in ready.get("own_steps", {}) if not ready.get("soon", false) else {}:
			all.append([{"use": str(n)}, str(ready.own_steps[n].get("menu", n)), str(ready.own_steps[n].get("says", "")).get_slice(". ", 0), say("under.ready"), "", look.words.get("map.also." + str(n), "")])
		under += [say("under.own"), say("under.ready")]
	# Only the headings are put in order. Below them it stays as in the word list, where the usual ones come first.
	var sorted := []
	for heading in under:
		sorted.append_array(all.filter(func(one: Array) -> bool: return one[3] == heading))
	return sorted


## A new condition or step: its word, and what it needs, still empty.
func fresh(word: String, part: String) -> Dictionary:
	var about: Dictionary = tell.about(word, part)
	var out := {}
	for key in tell.needed(word, part):
		var kind: String = tell.fields(word, part)[key]
		out[key] = {"steps": [], "conditions": [], "yes_no": true}.get(kind)
		if out[key] == null and kind == "number":
			out[key] = clampi(2, int(about.get("least", {}).get(key, 0)), int(about.get("most", {}).get(key, 100))) if about.get("least", {}) is Dictionary else 2
		# With a single goal or post there is nothing to choose.
		if out[key] == null and kind in ["goal", "post"]:
			var some: Array = mission.all_of(kind + "s").keys()
			# To open one that is there from the start does nothing, so a new one is meant.
			if some.size() == 1 and (key != "start" or mission._yes(mission.entry("goals." + str(some[0])).get("waits"))):
				out[key] = str(some[0])
	if word == "countdown":
		out["for"] = "5:00"
	# Whoever counts, counts one at a time.
	if word == "add" and part == "steps":
		out["by"] = 1
	# What a step finds needs a name for the steps after it. Nobody has to think of one.
	if part == "steps" and NAMED.has(word):
		out["as"] = _free_name(NAMED[word])
	return out

const NAMED := {"pick": "chosen", "nearest": "helper", "pick_place": "somewhere", "each": "one"}


func _free_name(name: String) -> String:
	var there := JSON.stringify([mission.entry(id) if id != "" else null, mission.all_of("values").keys()])
	var free := name
	for i in range(2, 30):
		if not there.contains("\"%s\"" % free):
			break
		free = "%s_%d" % [name, i]
	return free


## Asks for a step and puts it before number `at` of a list, such as "do" or "do.1.then".
func add_step(list: String, at: int, near: Rect2) -> void:
	var trigger := id
	ask_word("steps", near, func(entry: Dictionary) -> void:
		window.filling(trigger)
		if entry.has("countdown") and entry.countdown == null and not mission.ids("values").any(func(v: String) -> bool: return str(mission.entry(v).get("type")) == "number"):
			_first_countdown(list, at)
		elif mission.insert(trigger, list, at, [entry]):
			window.quick.comes_later(entry)
			_choose_step("%s.%d" % [list, at])
			next_blank("%s.%d" % [list, at]))


# Whoever wants a countdown wants players to see it. So the first one gets its number, and a place on the screen.
func _first_countdown(list: String, at: int) -> void:
	var called: String = window._say("mend.time_left")
	mission._as_one(window._say("do.change"), func() -> void:
		var value: String = mission.name_of(mission.add("values", {"type": "number", "start": 0}, "time_left"))
		mission.insert(id, list, at, [{"countdown": value, "for": "5:00"}, {"show": value, "text": called, "like": "time"}]))
	_choose_step("%s.%d" % [list, at + 1])              # so that the next step comes after both
	window.toast(window._say("then.countdown_told", {"what": called}))


func add_condition(near: Rect2) -> void:
	var trigger := id
	ask_word("conditions", near, func(entry: Dictionary) -> void:
		window.filling(trigger)
		var spot: String = mission.add_condition(trigger, entry)
		_choose_step(spot)
		next_blank(spot))


## Asks for a condition that is enough instead of the one at `spot`.
func add_or(spot: String, near: Rect2) -> void:
	var trigger := id
	ask_word("conditions", near, func(entry: Dictionary) -> void:
		window.filling(trigger)
		var there: String = mission.add_or(trigger, spot, entry)
		if there != "":
			_choose_step(there)
			next_blank(there))


func _choose_step(spot: String) -> void:
	desk.spots = [spot]
	desk.chosen_changed.emit()


# --- What the keys do ----------------------------------------------------------------------------

func key(event: InputEventKey) -> bool:
	if desk.layer != "triggers":
		return now().key(event)
	if view == "script":
		return now().key(event)
	var ctrl := event.ctrl_pressed or event.meta_pressed
	if id == "" or window._is_writing():
		return false
	var steps: Array = desk.spots.filter(func(s: String) -> bool: return not window._details.mission_details.is_condition(s))
	match event.keycode:
		KEY_DELETE, KEY_BACKSPACE:
			if desk.spots.is_empty():
				return event.keycode == KEY_BACKSPACE
			take_out_chosen()
			return true
		KEY_ESCAPE:
			if desk.spots.is_empty():
				return false
			desk.spots = []
			desk.chosen_changed.emit()
			return true
		KEY_UP, KEY_DOWN:
			if event.alt_pressed and steps.size() == 1:
				shift_step(steps[0], -1 if event.keycode == KEY_UP else 1)
			else:
				step_on(-1 if event.keycode == KEY_UP else 1)
			return true
		KEY_TAB:
			var all: Array = chips()
			var from: String = desk.spots[0] if desk.spots.size() == 1 else ""
			for chip in all:
				if from == "" or chip.get_meta("spot").begins_with(from + "."):
					chip.pressed.emit()
					return true
			return true
		KEY_SLASH:
			if steps.is_empty() or tell.about("aside", "steps").get("soon", true):
				return false
			for spot in steps:
				set_aside(spot)
			return true
		KEY_C, KEY_X, KEY_D:
			if not ctrl or steps.is_empty():
				return false
			if event.keycode == KEY_D:
				var last: String = mission.outermost(steps).back()
				var made := steps_at(steps)
				mission.insert(id, mission.parent_of(last), int(mission.last_of(last)) + 1, made)
			else:
				DisplayServer.clipboard_set(as_text(steps_at(steps)))
				if event.keycode == KEY_X:
					take_out_chosen()
			return true
		KEY_V:
			# Whole triggers and groups are the window's to paste, see carry.gd.
			if ctrl and window.carry.read(DisplayServer.clipboard_get()).is_empty():
				paste(DisplayServer.clipboard_get())
				return true
		KEY_ENTER, KEY_KP_ENTER, KEY_INSERT:
			add_after(desk.spots[0] if not steps.is_empty() else "")
			return true
	# Simply typing while a step is chosen looks for the next one.
	if not ctrl and not event.alt_pressed and event.unicode >= 97 and event.unicode <= 122 and not steps.is_empty():
		add_after(steps[0])
		window.blank._find.text = "abcdefghijklmnopqrstuvwxyz"[event.unicode - 97]
		window.blank._find.caret_column = 1
		window.blank._fill()
		return true
	return false


## After this step, or at the end of the trigger.
func add_after(spot: String) -> void:
	var list: String = mission.parent_of(spot) if spot != "" else "do"
	var there: Variant = mission.at_spot(mission.entry(id), list)
	add_step(list, int(mission.last_of(spot)) + 1 if spot != "" else (there.size() if there is Array else 0), step_rect(spot))


func step_rect(spot: String) -> Rect2:
	return now().rect_of(spot) if spot != "" else now().end_rect()


func steps_at(some: Array) -> Array:
	var whole: Dictionary = mission.entry(id)
	return mission.outermost(some).map(func(s: String) -> Variant: return mission.at_spot(whole, s).duplicate(true))


func take_out_chosen() -> void:
	var some: Array = desk.spots
	desk.spots = []
	mission.take_out(id, some, say("do.remove_one", {"what": say("step.step").to_lower()}))


## One up or down in its list.
func shift_step(spot: String, by: int) -> void:
	var list: String = mission.parent_of(spot)
	var at := int(mission.last_of(spot))
	var size: int = mission.at_spot(mission.entry(id), list).size()
	if at + by < 0 or at + by >= size:
		return
	var there: String = mission.move_in(id, spot, list, at + by + (1 if by > 0 else 0))
	if there != "":
		_choose_step(there)


func step_on(by: int) -> void:
	var all: Array = now().spots()
	if all.is_empty():
		return
	var at := all.find(desk.spots[0]) if not desk.spots.is_empty() else -1
	_choose_step(all[clampi(at + by, 0, all.size() - 1)] if at >= 0 else all[0 if by > 0 else -1])
	now().show_spot(desk.spots[0])


## The step stays where it is, but never runs. Once more, and it runs again.
func set_aside(spot: String) -> void:
	var step: Variant = mission.at_spot(mission.entry(id), spot)
	if step is Dictionary and step.has("aside"):
		var trigger := id
		mission._as_one(say("do.aside"), func() -> void:
			mission.take_out(trigger, [spot])
			mission.insert(trigger, mission.parent_of(spot), int(mission.last_of(spot)), step.aside if step.aside is Array else []))
	elif step != null:
		mission.put_in(id, spot, {"aside": [step]}, say("do.aside"))


## Steps as text for the clipboard: the script, so that they can also be pasted there and be read by a person.
func as_text(steps: Array) -> String:
	return window.script_now().write({"own_steps": {"copied": {"blanks": {}, "do": steps}}})


func paste(text: String) -> void:
	var steps := []
	if text.length() < 100000:
		var got: Dictionary = window.script_now().read(text)
		if got.found.is_empty():
			for one in got.own_steps.values() + got.events.values():
				steps.append_array(one.get("do", []))
	if steps.is_empty():
		window.toast(say("paste.no_steps"))
		return
	var spots: Array = desk.spots.filter(func(s: String) -> bool: return not window._details.mission_details.is_condition(s))
	var after: String = mission.outermost(spots).back() if not spots.is_empty() else ""
	var there: Variant = mission.entry(id).get("do")
	mission.insert(id, mission.parent_of(after) if after != "" else "do", int(mission.last_of(after)) + 1 if after != "" else (there.size() if there is Array else 0), steps, say("do.paste"))


## The chosen steps become a step of the maker's own, and this trigger uses it.
func make_own_step() -> void:
	var some: Array = mission.outermost(desk.spots)
	if some.is_empty() or some.any(func(s: String) -> bool: return mission.parent_of(s) != mission.parent_of(some[0])):
		return
	var trigger := id
	var steps := steps_at(some)
	var made := [""]
	mission._as_one(say("do.own_step"), func() -> void:
		made[0] = mission.add("own_steps", {"name": say("one.own_step"), "blanks": {}, "do": steps}, say("one.own_step"))
		if made[0] == "":
			return
		mission.take_out(trigger, some)
		mission.insert(trigger, mission.parent_of(some[0]), int(mission.last_of(some[0])), [{"use": mission.name_of(made[0])}]))
	if made[0] == "":
		window.toast(desk.edits.why)
		return
	desk.choose([made[0]])
	window._details.focus_name.call_deferred()


## What can be done with a step or a condition: the menu of the right mouse button.
func open_step_menu(spot: String, at: Vector2) -> void:
	if not spot in desk.spots:
		_choose_step(spot)
	var condition: bool = window._details.mission_details.is_condition(spot)
	var all := []
	if condition:
		all.append(["menu.not", func() -> void: turn_condition(spot)])
		all.append(["menu.or_else", add_or.bind(spot, Rect2(at, Vector2.ZERO))])
	else:
		all.append(["menu.step_after", add_after.bind(spot)])
		all.append(["menu.up", shift_step.bind(spot, -1)])
		all.append(["menu.down", shift_step.bind(spot, 1)])
		if not tell.about("aside", "steps").get("soon", true):
			all.append(["menu.aside", set_aside.bind(spot)])
		if mission.part_of(id) == "events":
			all.append(["menu.own_step", make_own_step])
	all.append(["menu.remove", take_out_chosen])
	window.open_list_menu(at, all)


func turn_condition(spot: String) -> void:
	var c: Variant = mission.at_spot(mission.entry(id), spot)
	mission.put_in(id, spot, c["not"] if c is Dictionary and c.has("not") else {"not": c})
