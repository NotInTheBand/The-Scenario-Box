extends Control
## All keys on one sheet, and for a host who is new here the first steps (`First`).

signal closed

const KEYS := ["move", "look", "wheel", "choose", "box", "order", "queue", "orders", "place", "turn", "drag", "undo", "copy", "sets", "remove", "lock", "go", "fight", "around", "search", "corner", "second", "hide", "pause", "enter", "chat", "back"]
## The right without which a key does nothing. Those that both need aren't here.
const NEEDS := {"order": "control", "queue": "control", "orders": "control", "lock": "control", "place": "units", "turn": "units", "drag": "units", "copy": "units", "remove": "units"}
## And the action it does, which a mission with limits may not have.
const ACTIONS := {"order": "order", "queue": "order", "orders": "order", "lock": "players", "place": "place", "turn": "turn", "drag": "put", "copy": "copy", "remove": "remove"}

var kit: RefCounted
var _list: ScrollContainer
var _grid: GridContainer
var _wide := 0.0


func _ready() -> void:
	var look: RefCounted = kit.look
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(look.shade(look.SHEET))
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var sheet: PanelContainer = kit.sheet(look.ACCENT, 28)
	middle.add_child(sheet)
	var all: VBoxContainer = look.column(16)
	sheet.add_child(all)
	all.add_child(look.label(look.say("eye.keys.title"), 26, look.INK, 700))
	_list = look.scroll()
	all.add_child(_list)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 9)
	_list.add_child(_grid)
	_fill()
	resized.connect(_fill)
	var shut: Button = look.button(look.say("eye.keys.close"), true)
	shut.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	shut.pressed.connect(func() -> void: closed.emit())
	all.add_child(shut)
	shut.grab_focus.call_deferred()


# Two columns, read from top to bottom, or one where the window is too narrow for both. What doesn't fit can be scrolled.
func _fill() -> void:
	var look: RefCounted = kit.look
	var both: bool = size.x >= look.px(1000) + 100.0
	var wide := minf(size.x - 100.0, look.px(1060) if both else look.px(520)) - 40.0
	if not is_equal_approx(wide, _wide):
		_wide = wide
		for n in _grid.get_children():
			_grid.remove_child(n)
			n.queue_free()
		_grid.columns = 4 if both else 2
		var names := KEYS.filter(func(n: String) -> bool: return (n != "pause" or kit.picture.get("alone", false)) and (n != "chat" or not kit.picture.get("alone", true)) and kit.why_not(NEEDS.get(n, "")) == "" and (not ACTIONS.has(n) or kit.may(ACTIONS[n])))
		var half := ceili(names.size() / 2.0)
		for i in names.size() + names.size() % 2 if both else names.size():
			var at: int = i / 2 + (half if i % 2 == 1 else 0) if both else i
			var n: String = names[at] if at < names.size() else ""
			var key: Label = look.paragraph(look.say("eye.key." + n, {"key": kit.key}) if n != "" else "", 2, 14, look.ACCENT, 620)
			key.custom_minimum_size.x = wide * (0.17 if both else 0.36)
			_grid.add_child(key)
			var says := "eye.key.%s.does" % n if n != "back" or kit.has_team() else "eye.key.back.watch"
			var does: Label = look.paragraph(look.say(says) if n != "" else "", 4, 14, look.INK)
			does.custom_minimum_size.x = wide * (0.33 if both else 0.64) - 20.0
			_grid.add_child(does)
	_list.custom_minimum_size.x = wide + 20.0
	_measure.call_deferred()


func _measure() -> void:
	# Text that wraps knows its height only once it has its width.
	await get_tree().process_frame
	if is_inside_tree():
		_list.custom_minimum_size.y = minf(_grid.get_combined_minimum_size().y, maxf(size.y - 190.0 * kit.look.big, 120.0))


func _input(event: InputEvent) -> void:
	var steps := {KEY_UP: -60, KEY_DOWN: 60, KEY_PAGEUP: -300, KEY_PAGEDOWN: 300}
	if event is InputEventKey and event.pressed and steps.has(event.keycode):
		_list.scroll_vertical += steps[event.keycode]
		get_viewport().set_input_as_handled()


## A few things to try, each ticked off once it was done. It goes by itself after the last one, or for good when closed.
class First extends PanelContainer:
	signal done

	## What may be done here. Whoever may only send messages is shown how to do that.
	var steps := []

	var kit: RefCounted
	var hand: RefCounted
	var where: Callable                 # where the camera is, or {}
	var _did := {}
	var _from = null
	var _rows: VBoxContainer
	var _head: Control
	var _shut: Button
	var _title: Label
	var _planned := []
	var high := 0.0                     # with all steps, as last laid out
	## Where there is little room: only the next step.
	var small := false:
		set(value):
			if value != small:
				small = value
				_trim()

	func _ready() -> void:
		var look: RefCounted = kit.look
		_plan()
		var none := StyleBoxEmpty.new()
		add_theme_stylebox_override("panel", none)
		var sheet: PanelContainer = kit.sheet(look.ACCENT, 14)
		add_child(sheet)
		var all: VBoxContainer = look.column(8)
		sheet.add_child(all)
		var head: HBoxContainer = look.row(24)
		all.add_child(head)
		_head = head
		var title: Label = look.paragraph("", 2, 16, look.INK, 660)
		_title = title
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(title)
		var shut: Button = kit.button(look.say("eye.first.close"))
		shut.set_meta("id", "first.close")
		shut.pressed.connect(func() -> void: done.emit())
		head.add_child(shut)
		_shut = shut
		_rows = look.column(6)
		all.add_child(_rows)
		hand.said.connect(_heard)
		_build()

	# True if it has changed. The rights are only known once the first picture is there, and may change later.
	func _plan() -> bool:
		var now := ["look", "call"] if kit.can_call or _did.has("call") else ["look"]
		for one in [["place", "units"], ["order", "control"]]:
			if kit.why_not(one[1]) == "" and kit.may(one[0]):
				now.append(one[0])
		if not now.has("order") and not (now.has("place") and now.has("call")) and kit.why_not("messages") == "" and kit.may("say"):
			now.append("tell")
		now.append("back")
		var before := _planned
		_planned = [now, kit.has_team()]
		steps = now
		return before != _planned

	func _heard(message: Dictionary) -> void:
		if message.m == "act" and message.action.get("a") in ["place", "order"]:
			_tick(message.action.a)
		elif message.m == "act" and message.action.get("a") == "say":
			_tick("tell")

	## Something of the mission's own was called for.
	func called() -> void:
		_tick("call")

	func fill() -> void:
		if _plan():
			_build()
		if not small:
			high = get_combined_minimum_size().y
		# Only flying counts, not the mouse going across the ground.
		var at = where.call().get("at")
		if at is Array and at.size() == 2:
			if _from == null:
				_from = Vector2(at[0], at[1])
			elif _from.distance_to(Vector2(at[0], at[1])) > 25.0:
				_tick("look")

	# Everything but the way back, which takes this screen with it.
	func nearly() -> bool:
		return _did.size() == steps.size() - 1

	## The next step as a line, or "". Whoever has chosen a unit reads what to do with it, whatever else is still open.
	func next_in_words(chosen: bool) -> String:
		var left := steps.filter(func(s: String) -> bool: return not _did.has(s) and (s == "order") == chosen)
		return kit.look.say("eye.first.next", {"step": _words_of(left[0])}) if not left.is_empty() else ""

	func _words_of(step: String) -> String:
		return kit.look.say("eye.first." + ("watch" if step == "back" and not kit.has_team() else "place_tab" if step == "place" and steps.has("call") else step), {"key": kit.key})

	func _tick(step: String) -> void:
		if step in steps and not _did.has(step):
			_did[step] = true
			_build()
			# The last step is only a word about the key. Whoever has done the others doesn't need this box any more.
			if nearly() and not _did.has("back"):
				get_tree().create_timer(8.0 * kit.look.pace).timeout.connect(func() -> void: done.emit())

	func _build() -> void:
		var look: RefCounted = kit.look
		if _shut.get_parent() != _head:
			_shut.reparent(_head, false)
		kit.clear(_rows)
		_title.text = look.say("eye.first.title" if steps.size() == 4 and not steps.has("call") else "eye.first.title.few")
		for step in steps:
			var row: HBoxContainer = look.row(10)
			var mark: Control = look.mark("done" if _did.has(step) else "open", look.GOOD if _did.has(step) else look.FAINT, 16)
			mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(mark)
			var words: Label = look.paragraph(_words_of(step), 5, 14, look.SOFT if _did.has(step) else look.INK)
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(words)
			_rows.add_child(row)
		_trim()

	func _trim() -> void:
		if _rows == null:
			return
		_head.visible = not small
		var next := -1
		for i in steps.size():
			if next < 0 and not _did.has(steps[i]):
				next = i
			_rows.get_child(i).visible = not small or i == next
		var beside: Control = _rows.get_child(next) if small and next >= 0 else _head
		if _shut.get_parent() != beside:
			_shut.reparent(beside, false)
		offset_top = offset_bottom          # as low as it can be, growing upwards
