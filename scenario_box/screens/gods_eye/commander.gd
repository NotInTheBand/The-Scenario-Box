extends Control
## The sheet for the AI commander: which side an AI program leads, what the host wants from it and allows, and what it did,
## each step with its reason and a way back. It shows `picture.commander` and says what the host wants with `said`.

signal said(message: Dictionary)
signal closed

const MEN := [50, 100, 200]
const PACES := [45, 20, 10]
const MOST_WISH := 600
const WIDE := 680.0

var kit: RefCounted
var side := ""                         # the one whose row led here

var _choice := {"role": "commander", "sides": []}
var _body: VBoxContainer
var _scroll: ScrollContainer
var _foot: VBoxContainer               # what always has to be in sight: why it can't begin, and the button for it
var _on := false
var _wish: LineEdit
var _built := []
var _how := false                      # the steps for connecting are open, though it is connected


func _ready() -> void:
	var look: RefCounted = kit.look
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(look.shade(look.SHEET))
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var sheet: PanelContainer = kit.sheet(look.ACCENT, 24)
	middle.add_child(sheet)
	var all: VBoxContainer = look.column(12)
	sheet.add_child(all)
	var top: HBoxContainer = look.row(12)
	all.add_child(top)
	var title: Label = look.label(look.say("eye.commander.title"), 24, look.INK, 700)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var shut: Button = kit.button(look.say("eye.commander.close"))
	shut.set_meta("id", "commander.close")
	shut.pressed.connect(func() -> void: closed.emit())
	top.add_child(shut)
	_scroll = look.scroll()
	all.add_child(_scroll)
	_body = look.column(16)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_foot = look.column(7)
	all.add_child(_foot)
	resized.connect(_fit)
	_body.minimum_size_changed.connect(_fit)
	_foot.minimum_size_changed.connect(_fit)
	var now := _now()
	_choice = {"role": now.get("role", "commander"), "sides": now.get("sides", []) if side == "" or now.get("on", false) else [side]}
	fill()
	_fit()
	shut.grab_focus.call_deferred()


func _now() -> Dictionary:
	return kit.picture.get("commander", {})


# As high as what is in it, as long as the window has room for that.
func _fit() -> void:
	_scroll.custom_minimum_size = Vector2(minf(kit.look.px(WIDE), size.x - 90.0), minf(_body.get_combined_minimum_size().y + 2.0, size.y - kit.look.px(130) - (_foot.get_combined_minimum_size().y if _foot.visible else 0.0)))


func fill() -> void:
	var now := _now()
	var shown := [now, _choice, _how]
	if shown == _built or not _built.is_empty() and kit.is_pressed(_body):
		return
	_built = shown.duplicate(true)
	var writes := _wish != null and _wish.has_focus()
	var text: String = _wish.text if _wish != null else str(now.get("wish", ""))
	var column := _wish.caret_column if _wish != null else 0
	var focus := get_viewport().gui_get_focus_owner()
	var had: String = focus.get_meta("id", "") if focus != null and _body.is_ancestor_of(focus) else ""
	kit.clear(_body)
	kit.clear(_foot)
	_wish = null
	if now.get("on", false) != _on:
		_on = not _on
		_scroll.set_deferred("scroll_vertical", 0)
	if now.get("on", false):
		_at_work(now, text)
		_foot.hide()
	else:
		_before(now, text)
		_foot.show()
	if writes:
		_wish.grab_focus()
		_wish.caret_column = column
	elif had != "":
		for b in _body.find_children("*", "Button", true, false):
			if b.get_meta("id", "") == had:
				b.grab_focus()


func _do(what: String, more := {}) -> void:
	said.emit({"m": "commander", "do": what}.merged(more))


func _part(title := "") -> VBoxContainer:
	var made: VBoxContainer = kit.look.column(7)
	_body.add_child(made)
	if title != "":
		made.add_child(kit.look.group(kit.look.say("eye.commander." + title)))
	return made


func _button(id: String, done: Callable, main := false) -> Button:
	var look: RefCounted = kit.look
	var text: String = look.say("eye.commander." + id)
	var b: Button = look.button(text, true) if main else kit.button(text, look.say("eye.commander.%s.tip" % id))
	b.set_meta("id", "commander." + id)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(done)
	return b


# --- Before it begins ---

func _before(now: Dictionary, text: String) -> void:
	var look: RefCounted = kit.look
	_body.add_child(look.paragraph(look.say("eye.commander.about"), 8, 14, look.SOFT))
	var alone: bool = now.get("alone", true)
	if not alone:
		_choice.role = "commander"
	var role := _part("role")
	if alone:
		role.add_child(kit.choice(["commander", "master"].map(func(r: String) -> Array: return [r, look.say("eye.commander.role." + r)]), _choice.role, func(to: String) -> void:
			_choice.role = to
			fill()))
	role.add_child(look.paragraph(look.say("eye.commander.role.%s.does" % _choice.role), 4, 13, look.SOFT))
	if _choice.role == "commander":
		for s in kit.picture.get("sides", {}):
			var b: Button = kit.check(look.say("eye.commander.leads", {"side": kit.side_name(s)}), s in _choice.sides)
			b.set_meta("id", "commander.side." + s)
			b.pressed.connect(func() -> void:
				_choice.sides = _choice.sides.filter(func(x: String) -> bool: return x != s) if s in _choice.sides else _choice.sides + [s]
				fill())
			role.add_child(b)
	_wish_line(text, false)
	_allowed(now)
	_connect_help(now)
	var why := str(now.get("why", ""))
	if why != "":
		_foot.add_child(look.paragraph(look.again(why), 4, 14, look.WARN))
	var barred := str(now.get("can", ""))
	if barred != "" and barred != why:
		_foot.add_child(look.paragraph(look.again(barred), 4, 14, look.WARN))
	if now.get("can_ask", false):
		_foot.add_child(_button("ask", func() -> void: _do("ask")))
	var start := _button("start", func() -> void: _do("on", {"role": _choice.role, "sides": _choice.sides, "wish": _wish.text}), true)
	start.disabled = barred != "" or _choice.role == "commander" and _choice.sides.is_empty()
	_foot.add_child(start)


func _wish_line(text: String, at_work: bool) -> void:
	var look: RefCounted = kit.look
	var part := _part("wish")
	_wish = look.field(look.say("eye.commander.wish.hint"), MOST_WISH)
	_wish.add_theme_font_size_override("font_size", look.px(14))
	_wish.text = text
	part.add_child(_wish)
	if at_work:
		var tell := _button("tell", _tell_wish)
		_wish.text_submitted.connect(func(_t: String) -> void: _tell_wish())
		part.add_child(tell)


func _tell_wish() -> void:
	_do("set", {"wish": _wish.text})


func _allowed(now: Dictionary) -> void:
	var look: RefCounted = kit.look
	var part := _part("may")
	for right in ["bring", "fire"] if now.get("alone", true) else ["bring"]:
		var on: bool = now.get(right, false)
		var b: Button = kit.check(look.say("eye.commander.may." + right), on, look.say("eye.commander.may.%s.tip" % right))
		b.set_meta("id", "commander.may." + right)
		b.pressed.connect(func() -> void: _do("set", {right: not on}))
		part.add_child(b)
	if now.get("bring", false):
		part.add_child(look.paragraph(look.say("eye.commander.most"), 2, 13, look.SOFT))
		part.add_child(kit.choice(MEN.map(func(n: int) -> Array: return [n, str(n)]), int(now.get("most", 100)), func(to: int) -> void: _do("set", {"most": to})))
	part.add_child(look.paragraph(look.say("eye.commander.pace"), 3, 13, look.SOFT))
	part.add_child(kit.choice(PACES.map(func(n: int) -> Array: return [n, look.say("eye.commander.pace.%d" % n)]), int(now.get("pace", 20)), func(to: int) -> void: _do("set", {"pace": to})))


func _connect_help(now: Dictionary) -> void:
	var look: RefCounted = kit.look
	var part := _part("connect")
	for step in ["once", "then", "folder"]:
		part.add_child(look.paragraph(look.say("eye.commander.connect." + step), 6, 13, look.SOFT))
	var row: HFlowContainer = look.flow(5)
	part.add_child(row)
	row.add_child(_button("copy_words", func() -> void: DisplayServer.clipboard_set(look.say("eye.commander.words"))))
	row.add_child(_button("copy_folder", func() -> void: DisplayServer.clipboard_set(str(now.get("path", "")))))


# --- While it is at work ---

func _at_work(now: Dictionary, text: String) -> void:
	var look: RefCounted = kit.look
	var first := _part()
	var state := "paused" if now.get("paused", false) else "waiting" if not now.get("heard", false) else "silent" if now.get("silent", false) else "here"
	first.add_child(look.paragraph(look.say("eye.commander.is." + state), 4, 15, {"here": look.GOOD, "silent": look.WARN}.get(state, look.INK), 560))
	var who: String = look.say("eye.commander.role.master") if now.get("role") == "master" else ", ".join(PackedStringArray(now.get("sides", []).map(func(s: String) -> String: return kit.side_name(s))))
	first.add_child(look.paragraph(look.say("eye.commander.leads", {"side": who}) if now.get("role") != "master" else who, 2, 13, look.SOFT))
	var row: HFlowContainer = look.flow(6)
	first.add_child(row)
	row.add_child(_button("go_on" if now.get("paused", false) else "wait", func() -> void: _do("pause", {"on": not now.get("paused", false)})))
	row.add_child(_button("stop", func() -> void: _do("off")))
	if int(now.get("locked", 0)) > 0:
		row.add_child(_button("free", func() -> void: _do("free")))
	if now.get("heard", false):
		row.add_child(_button("how", func() -> void:
			_how = not _how
			fill()))
	if _how or not now.get("heard", false):
		_connect_help(now)
	_wish_line(text, true)
	if str(now.get("plan", "")) != "":
		_part("plan").add_child(look.paragraph(look.plain(now.plan, 600), 8, 14, look.INK))
	_steps(now.get("steps", []))
	_allowed(now)


func _steps(all: Array) -> void:
	var look: RefCounted = kit.look
	var part := _part("did")
	if all.is_empty():
		part.add_child(look.paragraph(look.say("eye.commander.did.nothing"), 2, 13, look.FAINT))
	all = all.duplicate()
	all.reverse()
	for x in all:
		var row: HBoxContainer = look.row(10)
		part.add_child(row)
		var both: VBoxContainer = look.column(0)
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(both)
		both.add_child(look.paragraph("%s  %s" % [look.clock(float(x.t)), kit.told(str(x.text))], 3, 14, look.FAINT if x.gone else look.INK))
		if str(x.why) != "":
			both.add_child(look.paragraph(look.plain(x.why, 200), 3, 13, look.FAINT if x.gone else look.SOFT))
		if x.gone:
			row.add_child(look.label(look.say("eye.commander.gone"), 13, look.FAINT))
		elif x.can:
			var b := _button("back", func() -> void: _do("take_back", {"n": x.n}))
			b.set_meta("id", "commander.back.%d" % x.n)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(b)
