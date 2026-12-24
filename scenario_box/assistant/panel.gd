extends RefCounted
## The small sheet behind the button "Claude": on and off, how to connect, and what was changed, each with a way back.

const MOST := 12
const MOST_REQUESTS := 10

var look: RefCounted
var parts: RefCounted
var link: Node
var window: CanvasLayer
var box: PanelContainer
var how := false                # the steps for connecting are open


func _say(key: String, values := {}) -> String:
	return look.say("map.help." + key, values)


func fill() -> void:
	if box == null or not box.visible:
		return
	parts.clear(box)
	var all: VBoxContainer = look.column(10)
	all.custom_minimum_size.x = 380
	box.add_child(parts.padded(all, 18, 16))
	var head: HBoxContainer = look.row(8)
	var title: Label = look.label(_say("title"), 17, look.INK, 640)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(parts.button("", func() -> void: box.visible = false, "cross", look.say("map.close")))
	all.add_child(head)
	if not link.on:
		all.add_child(look.paragraph(_say("about"), 8, 14, look.SOFT))
		if link.why != "":
			all.add_child(look.paragraph(link.why, 4, 13, look.WARN))
		all.add_child(parts.main_button(_say("on"), link.turn_on))
	else:
		var since: float = Time.get_ticks_msec() / 1000.0 - link.last_ask
		all.add_child(look.paragraph(_say("waiting" if link.last_ask < 0.0 else ("heard" if link.may_change else "looks")), 3, 14, look.SOFT if link.last_ask < 0.0 or since > 600.0 else look.GOOD))
		if link.last_ask < 0.0 or how:
			_steps(all)
		else:
			all.add_child(parts.button(_say("how"), func() -> void:
				how = true
				fill()))
		all.add_child(look.rule())
		_changes(all)
		all.add_child(look.paragraph(_say("pins"), 4, 13, look.FAINT))
		var row: HBoxContainer = look.row(8)
		if not link.tools.pins.is_empty():
			row.add_child(parts.button(_say("no_pins"), link.clear_pins))
		row.add_child(parts.button(_say("only_look" if link.may_change else "allow"), func() -> void:
			link.may_change = not link.may_change
			fill()))
		row.add_child(parts.button(_say("off"), link.turn_off))
		all.add_child(row)
	box.reset_size()
	_place.call_deferred()


func _place() -> void:
	if box != null and box.get_parent() is Control:
		box.reset_size()
		box.position = Vector2(box.get_parent().size.x - box.size.x - 12, 12)


func _steps(all: VBoxContainer) -> void:
	all.add_child(look.paragraph(_say("app"), 8, 13, look.INK))
	all.add_child(look.paragraph(_say("code"), 6, 13, look.INK))
	all.add_child(parts.button(_say("copy_code"), func() -> void:
		DisplayServer.clipboard_set(link.path())
		window.toast(_say("copied"), 2.0), "", link.path()))


func _changes(all: VBoxContainer) -> void:
	var there := requests()
	if there.is_empty():
		all.add_child(look.paragraph(_say("nothing"), 3, 13, look.FAINT))
		return
	all.add_child(look.heading(_say("changes")))
	var list: VBoxContainer = look.column(8)
	for request in there.slice(0, MOST_REQUESTS):
		_request(list, request)
	var room: ScrollContainer = parts.scroll(list)
	room.custom_minimum_size.y = clampf(list.get_combined_minimum_size().y, 40.0, 300.0)
	all.add_child(room)


## What was done for each wish, the newest first: [[change, ...], ...]. What was undone since isn't in it.
func requests() -> Array:
	var out := []
	var edits: RefCounted = window.desk.edits
	for one in link.tools.made if edits != null else []:
		if not edits.has_step(one.step) and not edits.is_forgotten(one.step):
			continue
		if out.is_empty() or out[-1][0].request != one.request:
			out.append([])
		out[-1].append(one)
	out.reverse()
	return out


## The wish in the maker's own words, and a line for each change: a click shows it, the arrow takes back only this one.
func _request(into: VBoxContainer, all: Array) -> void:
	if all[0].wish != "":
		var quote := PanelContainer.new()
		quote.add_theme_stylebox_override("panel", look.box(Color(window._marks.ON_PAPER, 0.22), 10, 8))
		quote.add_child(look.paragraph("“%s”" % all[0].wish, 6, 13, look.INK))
		into.add_child(quote)
	for one in all.slice(-MOST):
		var row: HBoxContainer = look.row(4)
		var kinds: Array = one.how.values()
		var sign := "edit"
		if not kinds.is_empty() and kinds.all(func(k: String) -> bool: return k == "new"):
			sign = "plus"
		elif not kinds.is_empty() and kinds.all(func(k: String) -> bool: return k == "gone"):
			sign = "minus"
		var text: Button = parts.button(look.plain(one.what, 120), show_change.bind(one), sign, _say("see") + "\n" + names_in(one))
		text.get_meta("sign").colour = window._marks.ON_DARK
		text.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 38, 5))
		text.clip_text = true
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		text.alignment = HORIZONTAL_ALIGNMENT_LEFT
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		if window.desk.edits.is_forgotten(one.step):
			var late: Label = look.label(_say("too_late"), 12, look.FAINT)
			late.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(late)
		else:
			row.add_child(parts.button("", _take_back.bind(one), "undo", _say("back_tip")))
		into.add_child(row)
	if all.size() > MOST:
		into.add_child(look.label(look.say("map.list.more", {"count": all.size() - MOST}), 13, look.FAINT))


func names_in(one: Dictionary) -> String:
	var out: Array = one.ids.slice(0, 8).map(func(id: Variant) -> String: return window.desk.title_of(str(id)) if link.tools._value(str(id)) is Dictionary else window.mission.readable(window.mission.name_of(str(id))))
	return ", ".join(out) + (" …" if one.ids.size() > 8 else "")


func show_change(one: Dictionary) -> void:
	var spots: Rect2 = link.tools.spots_of(one.ids)
	var there: Array = one.ids.filter(func(id: Variant) -> bool: return window.desk.entry(str(id)) != null)
	if spots.has_area():
		window.go_to_area(spots)
	elif not there.is_empty():
		window.choose_thing(there[0])


func _take_back(one: Dictionary) -> void:
	var answer: Dictionary = link.tools.take_back(one, true)
	window.toast(answer.text)
	window._fill_helper()


## The list on the right, in place of the details, while nothing is chosen and marks are there or it is at work. False if it isn't wanted.
func fill_side(into: VBoxContainer) -> bool:
	if not is_wanted():
		return false
	var violet: Color = window._marks.ON_DARK
	var head: HBoxContainer = look.row(8)
	var title: Label = look.heading(_say("does", {"who": window.helper_name}), violet)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	head.add_child(parts.button(_say("details"), func() -> void:
		aside = _newest()
		window._details.fill.call_deferred()))
	into.add_child(head)
	var there := requests()
	if there.is_empty():
		into.add_child(look.paragraph(_say("looking", {"who": window.helper_name}), 3, 14, look.SOFT))
		return true
	_request(into, there[0])
	into.add_child(look.gap(2))
	var row: HBoxContainer = look.row(8)
	var keep: Button = parts.button(_say("keep_all"), func() -> void:
		link.tools.keep_all()
		aside = _newest()
		window._fill_helper()
		window.refresh_all.call_deferred())
	var back: Button = parts.button(_say("undo_all"), func() -> void:
		var answer: Dictionary = link.tools.take_all_back(there[0][0].request)
		window.toast(answer.text)
		window._fill_helper())
	back.disabled = there[0].any(func(one: Dictionary) -> bool: return window.desk.edits.is_forgotten(one.step))
	for b in [keep, back]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	into.add_child(row)
	into.add_child(look.paragraph(_say("keep_about"), 6, 13, look.FAINT))
	return true

## The change that was the newest when the maker wanted to see the details again. The next one brings the list back.
var aside := -1


func _newest() -> int:
	return link.tools.made[-1].step if not link.tools.made.is_empty() else 0


func is_wanted() -> bool:
	if window.desk.edits == null or not window.desk.chosen.is_empty() or aside == _newest():
		return false
	var tools: RefCounted = link.tools
	return link.is_working() and link.may_change or (not tools.marks.is_empty() or not tools.gone.is_empty()) and not requests().is_empty()


## The bar over the map: what it is doing, and how to hold it back.
func fill_bar(bar: PanelContainer) -> void:
	var there: bool = (link.is_working() or link.held) and link.on
	bar.visible = there
	if not there:
		return
	parts.clear(bar)
	var row: HBoxContainer = look.row(10)
	bar.add_child(parts.padded(row, 14, 8, 10, 8))
	var made: Array = link.tools.made
	var text := _say("looking", {"who": window.helper_name})
	if link.held:
		text = _say("waits", {"who": window.helper_name})
	elif not made.is_empty() and link.may_change:
		text = _say("at", {"who": window.helper_name, "what": made[-1].what})
	var label: Label = look.label(text, 14, look.INK, 520)
	label.custom_minimum_size.x = 320
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	if not made.is_empty() and made[-1].left > 0 and not link.held:
		var done := made.filter(func(m: Dictionary) -> bool: return m.request == made[-1].request).size()
		var count: Label = look.label(_say("count", {"done": done, "all": done + made[-1].left}), 13, look.SOFT)
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(count)
	row.add_child(parts.button(_say("go_on" if link.held else "wait"), func() -> void:
		link.held = not link.held
		window._fill_helper(), "", _say("wait_tip")))
	row.add_child(parts.button(_say("stop"), link.turn_off, "", _say("stop_tip")))


## What the button at the top says, and whether it stands out.
func fill_button(button: Button) -> void:
	var tools: RefCounted = link.tools
	var violet: Color = window._marks.ON_DARK
	var key := "button"
	var count := 0
	if link.on:
		key = "button_on"
		if link.is_working():
			key = "button_works"
		elif not tools.marks.is_empty() or not tools.gone.is_empty():
			var there := requests()
			count = there[0].size() if not there.is_empty() else 0
			if count > 0:
				key = "button_made_one" if count == 1 else "button_made"
	button.text = _say(key, {"who": window.helper_name, "count": count})
	var stands_out := key.begins_with("button_works") or key.begins_with("button_made")
	button.add_theme_color_override("font_color", violet if stands_out else look.INK)
	button.add_theme_stylebox_override("normal", parts._frame(Color(violet, 0.14), Color(violet, 0.7)) if stands_out else parts._frame(parts.LIT, parts.EDGE))
