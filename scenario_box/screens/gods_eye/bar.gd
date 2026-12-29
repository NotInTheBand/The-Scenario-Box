extends PanelContainer
## The bar at the top: that this is Gods Eye View, how strong both sides are, undo, what the host's own team does meanwhile,
## and the way back. `make_low` is what stands at the bottom: the orders, and one line that says what a click would do.

signal said(message: Dictionary)
signal help
signal hide_panels
signal tidy                            # who could go?

const ORDERS := ["move", "attack", "hold", "withdraw", "search", "ride", "unload", "stop", "patrol"]
const AT_ONCE := ["unload", "stop"]    # these need no place
const MEANWHILE := ["go_on", "ai", "hold"]

var flat := false                      # in the second window
var kit: RefCounted
var hand: RefCounted

var _left: HBoxContainer
var _strengths: HBoxContainer
var _clock: Label
var _pause: Button
var _undo: Button
var _redo: Button
var _mean: Container
var _hide: Button
var _list: Button                      # who has Gods Eye View, for whoever decides about it
var _tidy: Button                      # only while the battle gets heavy
var _window: Button
var _out: Button
var _row: HBoxContainer
var _built := []
var _orders: PanelContainer
var _order_row: HFlowContainer
var _order_buttons := []
var _hint: Label
var _hint_sheet: PanelContainer
var _can_go := []                      # in this order, when the window is too narrow
var _room := 1600.0
var _between := 900.0


func _ready() -> void:
	var look: RefCounted = kit.look
	var back: StyleBoxFlat = look.box(Color(look.GLASS, 0.96), 14, 8)
	back.set_corner_radius_all(0)
	back.border_width_bottom = 2
	back.border_color = look.ACCENT
	add_theme_stylebox_override("panel", back)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var row: HBoxContainer = look.row(10 if flat else 14)
	add_child(row)
	_row = row
	var sign_: Control = look.box_sign(false)
	sign_.custom_minimum_size = Vector2(32, 32)
	sign_.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sign_)
	var title: Label = look.label(look.say("eye.window" if flat else "eye.title"), 16, look.INK, 720, 1)
	title.uppercase = true
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	_clock = look.label("0:00", 16, look.SOFT, 560)
	_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_clock)
	_pause = _button("", "eye.pause.tip", func() -> void: hand.act({"a": "time", "paused": not kit.picture.get("paused", false)}), "pause")
	row.add_child(_pause)
	_strengths = look.row(18)
	_strengths.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strengths.alignment = BoxContainer.ALIGNMENT_CENTER
	_strengths.clip_contents = true
	row.add_child(_strengths)
	_tidy = _button(look.say("eye.tidy"), "eye.tidy.tip", func() -> void: tidy.emit(), "tidy")
	_tidy.hide()
	row.add_child(_tidy)
	_undo = _button(look.say("eye.undo"), "eye.undo.tip", func() -> void: said.emit({"m": "undo"}), "undo")
	_redo = _button(look.say("eye.redo"), "eye.redo.tip", func() -> void: said.emit({"m": "redo"}), "redo")
	_hide = _button(look.say("eye.hide"), "eye.hide.tip", func() -> void: hide_panels.emit(), "hide")
	var keys: Button = _button(look.say("eye.keys"), "eye.keys.tip", func() -> void: help.emit(), "keys")
	_window = _button("", "eye.window.tip", func() -> void: said.emit({"m": "window", "on": not flat and not kit.picture.get("window", false)}), "window")
	_list = _button(look.say("eye.list"), "eye.list.tip", func() -> void: said.emit({"m": "eye_list"}), "list")
	_list.hide()
	row.add_child(_list)
	for b in [_undo, _redo, _hide, _window, keys]:
		row.add_child(b)
	var out: Button = look.button(look.say("eye.back"), true)
	out.add_theme_font_size_override("font_size", look.px(13))
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = out.get_theme_stylebox(state).duplicate()
		box.content_margin_left = 14
		box.content_margin_right = 14
		box.content_margin_top = 7
		box.content_margin_bottom = 7
		out.add_theme_stylebox_override(state, box)
	out.tooltip_text = "%s: %s" % [kit.key, look.say("eye.back.tip")]
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.set_meta("id", "back")
	out.pressed.connect(func() -> void: said.emit({"m": "inside"} if flat and not kit.picture.get("inside", false) else {"m": "close"}))
	row.add_child(out)
	_out = out
	_can_go = [title, keys, _redo, _hide, _undo] + ([] if flat else [_window]) + [_strengths]


func _button(text: String, tip: String, press: Callable, id: String) -> Button:
	var made: Button = kit.button(text, kit.look.say(tip))
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.set_meta("id", id)
	made.pressed.connect(press)
	return made


## One more button, before the way back.
func add_beside(b: Button) -> void:
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(b)
	_row.move_child(b, _window.get_index())
	b.minimum_size_changed.connect(func() -> void: _fit_top.call_deferred())


func panels_hidden(yes: bool) -> void:
	_hide.text = kit.look.say("eye.show" if yes else "eye.hide")


# --- What stands at the bottom ---

func make_low() -> Control:
	var look: RefCounted = kit.look
	var made: VBoxContainer = look.column(8)
	_orders = kit.sheet(Color.TRANSPARENT, 10)
	_orders.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	made.add_child(_orders)
	_order_row = look.flow(5)
	_order_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_orders.add_child(_order_row)
	for i in ORDERS.size():
		var what: String = ORDERS[i]
		var b: Button = kit.button("%d  %s" % [i + 1, kit.order_name({"do": what})], look.say("eye.order.%s.tip" % what))
		b.set_meta("id", "order." + what)
		b.pressed.connect(give.bind(what))
		_order_row.add_child(b)
		_order_buttons.append(b)
	_orders.hide()
	_hint_sheet = kit.sheet(Color.TRANSPARENT, 9)
	_hint_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint = look.paragraph("", 3, 14, look.SOFT, 500)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_sheet.add_child(_hint)
	made.add_child(_hint_sheet)
	return made


## `room`: how wide the window is, `between`: how much of that is free between the panels. The orders and the hint take a
## second line where they need one, and the bar at the top leaves out what is least needed, so that the way back always shows.
func fit(room: float, between: float) -> void:
	_room = room
	_between = between
	var need := 0.0
	for b in _order_buttons:
		need += b.get_combined_minimum_size().x + 5.0
	_order_row.custom_minimum_size.x = minf(need, between - 20.0)
	_fit_top()
	_fit_hint()


func _fit_top() -> void:
	for one in _can_go:
		one.show()
	for one in _can_go:
		if get_combined_minimum_size().x <= _room:
			break
		one.hide()
	# Without them the clock takes the room, so that the way back stays at the right edge.
	_clock.size_flags_horizontal = Control.SIZE_FILL if _strengths.visible else Control.SIZE_EXPAND_FILL


func _fit_hint() -> void:
	var need := _hint.get_theme_font("font").get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _hint.get_theme_font_size("font_size")).x + 4.0
	_hint.custom_minimum_size.x = minf(need, _between - 18.0)
	_hint_sheet.reset_size()


func order_by_key(i: int) -> bool:
	if i >= ORDERS.size() or not _orders.visible:
		return false
	give(ORDERS[i])
	return true


## The order is in the hand until the ground is clicked. The same one again puts it away.
func give(what: String) -> void:
	if hand.chosen.is_empty():
		return
	if what in AT_ONCE:
		hand.take({})
		hand.act({"a": "order", "who": hand.chosen.duplicate(), "do": what})
	elif hand.held.get("a") == "order" and hand.held.get("do") == what:
		hand.take({})
	else:
		hand.take({"a": "order", "who": hand.chosen.duplicate(), "do": what})


# --- The picture ---

func fill(picture: Dictionary) -> void:
	var look: RefCounted = kit.look
	_clock.text = look.clock(floorf(float(picture.get("time", 0.0))))
	var inside: bool = picture.get("inside", true)
	var listed: bool = picture.get("rights", {}).get("leader", false) and not picture.get("alone", false) and not flat
	if listed != _list.visible:
		_list.visible = listed
		_fit_top.call_deferred()
	_window.visible = _window.visible and (flat or picture.has("window"))
	_window.text = look.say("eye.window.close" if flat or picture.get("window", false) else "eye.window")
	var way := "eye.inside" if not inside else "eye.back" if kit.has_team() else "eye.watch"
	if _out.text != look.say(way).to_upper():
		_out.text = look.say(way).to_upper()
		_fit_top.call_deferred()
	_out.tooltip_text = "%s: %s" % [kit.key, look.say(way + ".tip")]
	_pause.visible = picture.get("alone", false)
	_pause.text = look.say("eye.go_on" if picture.get("paused", false) else "eye.pause")
	for one in [[_undo, "undo"], [_redo, "redo"]]:
		var what := str(picture.get(one[1], ""))
		one[0].disabled = what == ""
		one[0].tooltip_text = look.say("eye.%s.tip" % one[1]) if what == "" else "%s: %s" % [look.say("eye.%s.tip" % one[1]), look.plain(what, 100)]
	var now := [picture.get("sides", {}), picture.get("limits", {}), picture.get("meanwhile", "go_on"), kit.own_side(), picture.get("rights", {}), _heavy(picture), kit.has_team(), kit.is_free()]
	if now != _built:
		_built = now.duplicate(true)
		_build(picture)
	_orders.visible = not hand.chosen.is_empty() and kit.why_not("control") == "" and kit.may("order")
	for i in ORDERS.size():
		kit.light_chip(_order_buttons[i], hand.held.get("a") == "order" and hand.held.get("do") == ORDERS[i])
	show_pointed()


func _build(picture: Dictionary) -> void:
	var look: RefCounted = kit.look
	kit.clear(_strengths)
	var sides: Dictionary = picture.get("sides", {})
	for side in sides:
		var one: HBoxContainer = look.row(7)
		one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.set_meta("side", true)
		one.add_child(look.label(kit.side_name(side), 14, kit.side_colour(side), 680))
		var men := int(sides[side].get("men", 0))
		var vehicles := int(sides[side].get("vehicles", 0))
		one.add_child(look.label(kit.count("men", men, men) + (", " + kit.count("vehicles", vehicles, vehicles) if vehicles > 0 else ""), 14, look.SOFT))
		_strengths.add_child(one)
	# How much the battle can take before it gets slow.
	var men_room = picture.get("limits", {}).get("men")
	if men_room is Array and men_room.size() >= 2:
		var one: HBoxContainer = look.row(7)
		one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.mouse_filter = Control.MOUSE_FILTER_PASS
		one.tooltip_text = look.say("eye.room.tip")
		one.set_meta("room", true)
		var warn := _warn_at(men_room)
		one.add_child(kit.room(men_room[0], men_room[-1], warn))
		one.add_child(look.label(look.say("eye.room", {"have": int(men_room[0]), "most": int(men_room[-1])}), 13, look.WARN if men_room[0] >= warn else look.FAINT))
		_strengths.add_child(one)
	if _heavy(picture):
		var one: Label = look.label(look.say("eye.others.heavy"), 13, look.WARN)
		one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.mouse_filter = Control.MOUSE_FILTER_PASS
		one.tooltip_text = look.say("eye.others.heavy.tip")
		one.set_meta("room", true)
		_strengths.add_child(one)
	var words: Label = null
	# In the second window it says nothing new, and room is scarce there. Without a team there is nothing to say.
	if kit.why_not("control") == "" and kit.may("side_ai") and not flat and kit.has_team():
		var one: HBoxContainer = look.row(6)
		one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		words = look.label(look.say("eye.meanwhile"), 13, look.FAINT)
		words.set_meta("side", true)       # made anew with every picture, like the others with a mark
		one.add_child(words)
		var whole: Dictionary = picture.get("sides", {}).get(kit.own_side(), {})
		one.add_child(_meanwhile(str(picture.get("meanwhile", "go_on")), whole.get("ai", false) == true))
		_strengths.add_child(one)
	_tidy.visible = not flat and _heavy_here(picture) and kit.why_not("units") == "" and kit.may("remove") and kit.units != null and kit.units.has_method("idle")
	_can_go = _can_go.filter(func(c) -> bool: return is_instance_valid(c) and not c.is_queued_for_deletion() and not c.has_meta("room") and not c.has_meta("side"))
	for one in _strengths.get_children():
		if one.has_meta("room"):
			# The first to go, unless the battle gets heavy. Then it says why "Tidy up" is there.
			if _tidy.visible:
				_can_go.push_back(one)
			else:
				_can_go.push_front(one)
		elif one.has_meta("side"):         # last of all, before a way out would fall off the window
			_can_go.push_back(one)
	if words != null:                      # "Undo" is worth more than these words, and the button beside them has a tip
		_can_go.insert(_can_go.find(_undo), words)
	_fit_top()


# So many men that this PC may get slow.
static func _heavy_here(picture: Dictionary) -> bool:
	var men = picture.get("limits", {}).get("men")
	return _heavy(picture) or men is Array and men.size() > 1 and men[0] >= _warn_at(men)


static func _warn_at(men: Array) -> float:
	return men[1] if men.size() > 2 else men[-1] * 0.9


# So many units that joined players see the battle late.
static func _heavy(picture: Dictionary) -> bool:
	return picture.get("others") is Dictionary and picture.others.get("heavy", false)


# One button that goes through its three values, because the bar has no room for three.
func _meanwhile(now: String, ai: bool) -> Button:
	if ai and now != "ai":            # the host gave the AI the whole side, also for when they are back
		return _button(kit.look.say("eye.meanwhile.ai"), "eye.meanwhile.whole.tip", func() -> void:
			hand.act({"a": "side_ai", "side": kit.own_side(), "on": false}), "meanwhile")
	var made := _button(kit.look.say("eye.meanwhile." + now), "eye.meanwhile.tip", func() -> void:
		said.emit({"m": "meanwhile", "how": MEANWHILE[(MEANWHILE.find(now) + 1) % MEANWHILE.size()]}), "meanwhile")
	made.tooltip_text = "%s\n%s" % [kit.look.say("eye.meanwhile.%s.tip" % now), kit.look.say("eye.meanwhile.tip")]
	return made


# --- The line that says what a click does ---

func show_pointed() -> void:
	if _hint == null:
		return
	var seen: bool = hand.pointed.get("seen", false) and hand.held.get("a") in ["place", "copy"]
	var text := hint()
	if hand.note_here != "" and (hand.held.get("a") == "place" or not kit.is_free()):
		text = kit.look.plain(hand.note_here, 160) + "   " + text
	if seen:
		text = kit.look.say("eye.hint.seen") + "  " + text
	if text != _hint.text:
		_hint.text = text
		_fit_hint()
	_hint.add_theme_color_override("font_color", kit.look.WARN if seen or not hand.good else kit.look.SOFT)


func hint() -> String:
	var look: RefCounted = kit.look
	var held: Dictionary = hand.held
	match held.get("a", ""):
		"place":
			var many: Array = held.get("units", [])
			var what: String = kit.kind_name(kit.kind_of(many)) if many.all(func(u) -> bool: return u == many[0]) else look.say("eye.several")
			for one in kit.sets():
				if many == one.units:
					what = one.title
				elif many.size() > one.units.size() and many.slice(0, one.units.size()) == one.units and many.size() % one.units.size() == 0:
					return look.say("eye.hint.rides" if held.has("rides") else "eye.hint.place", {"what": "%d × %s" % [many.size() / one.units.size(), one.title], "side": kit.side_name(str(held.get("side", "")))})
			if many.size() > 1 and many.all(func(u) -> bool: return u == many[0]) and what != look.say("eye.several"):
				what = "%d × %s" % [many.size(), what]
			return look.say("eye.hint.rides" if held.has("rides") else "eye.hint.place", {"what": what, "side": kit.side_name(str(held.get("side", "")))})
		"copy":
			return look.say("eye.hint.copy")
		"order":
			return look.say("eye.hint.board" if held.get("now", false) else "eye.hint.ride" if held.get("do") == "ride" else "eye.hint.order", {"what": kit.order_name(held)})
		"do":
			return look.say("eye.hint.do", {"what": look.plain(held.get("title", ""), 40)})
		"pick":
			return look.plain(held.get("text", ""), 120) + "  " + look.say("eye.hint.pick")
	var on: Dictionary = hand.pointed
	var who: Array = hand.names(on.get("who"))
	var about := ""
	if not who.is_empty() and kit.picture.get("groups", {}).has(who[0]):
		var g: Dictionary = kit.picture.groups[who[0]]
		about = " · ".join(PackedStringArray([kit.group_name(who[0]), kit.side_name(str(g.get("side", ""))), kit.strength(g), kit.doing(g)]))
	if hand.chosen.is_empty():
		var next: String = kit.next_step.call(false) if kit.next_step.is_valid() else ""
		return about if about != "" else next if next != "" else look.say("eye.hint.none")
	if kit.why_not("control") != "" or not kit.may("order"):
		return about if about != "" else look.say("eye.hint.chosen_only" if kit.may("put") and kit.may("remove") else "eye.hint.none")
	var order: Dictionary = hand.order_at(on)
	if about == "" and kit.next_step.is_valid() and kit.next_step.call(true) != "":
		return kit.next_step.call(true)
	var would: String = look.say("eye.hint.right", {"what": kit.order_name(order)}) if not order.is_empty() else look.say("eye.hint.chosen")
	if not order.is_empty() and not kit.is_free():
		var price: Dictionary = kit.allowance.check({"a": "order", "who": hand.chosen, "do": "move"})
		would = "  ".join(PackedStringArray([would, price.why if price.why != "" else kit.allowance.costs(price)])).strip_edges()
	return about + "   |   " + would if about != "" else would
