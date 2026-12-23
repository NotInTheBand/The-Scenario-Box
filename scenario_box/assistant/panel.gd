extends RefCounted
## The small sheet behind the button "Claude": on and off, how to connect, and what was changed, each with a way back.

const MOST := 8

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
	all.add_child(look.label(_say("title"), 17, look.INK, 640))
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
	for one in [["app", link.path().path_join("scenario-box.mcpb")], ["code", link.path()]]:
		all.add_child(look.paragraph(_say(one[0]), 6, 13, look.INK))
		all.add_child(parts.button(_say("copy_" + one[0]), func() -> void:
			DisplayServer.clipboard_set(one[1])
			window.toast(_say("copied"), 2.0), "", one[1]))


func _changes(all: VBoxContainer) -> void:
	var there: Array = link.tools.made.filter(func(m: Dictionary) -> bool: return window.desk.edits != null and window.desk.edits.has_step(m.step))
	if there.is_empty():
		all.add_child(look.paragraph(_say("nothing"), 3, 13, look.FAINT))
		return
	all.add_child(look.heading(_say("changes")))
	there.reverse()
	for one in there.slice(0, MOST):
		var row: HBoxContainer = look.row(6)
		var text: Button = parts.button(look.plain(one.what, 120), func() -> void: window.go_to_area(link.tools.spots_of(one.ids)), "", _say("see"))
		text.clip_text = true
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		text.alignment = HORIZONTAL_ALIGNMENT_LEFT
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		row.add_child(parts.button(_say("back"), func() -> void:
			var answer: Dictionary = link.tools.take_back(one)
			window.toast(answer.text)
			fill(), "undo", _say("back_tip")))
		all.add_child(row)
