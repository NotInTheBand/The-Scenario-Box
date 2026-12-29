extends CanvasLayer
## Gods Eye View over a battle with others: the sign that the host uses it, for everybody, and the question whether they may,
## if the host only thinks of it once the battle runs. The mode's own screen is somewhere else (screens/gods_eye/).
##
## One place at the top, below what the game shows there. It never takes the focus, because the keys belong to the battle:
## only the key for Gods Eye View is ours, and only while something is asked.

signal said(message: Dictionary)
signal grown(high: float)

const TOP := 108.0
const PANEL_WIDE := 316.0            # `WIDE` in gods_eye/desk.gd
const READ_FIRST := 1000             # milliseconds in which a question takes no answer, so that no press meant for something else counts
const STAY := 10.0                   # seconds for what only has to be read

var look: RefCounted
var room: RefCounted                 # eye_room.gd, which words the same question
var key_name := "F7"                 # the key for Gods Eye View
var host := ""                       # name
## How much room it takes, for what is shown below it.
var high := 0.0:
	set(value):
		high = value
		grown.emit(value)

var _root: Control
var _box: Control
var _on := false                     # the host is up there
var _state := ""                     # what is asked or said: "", "asked", "offer", "waiting", "note"
var _turn := 0
var _commander := false              # the host has asked whether an AI may command
var _asked := {}                     # what the lobby said about it as it was put on the screen
var _had := false                    # they have agreed to what this battle has, or had
var _asked_at := 0                   # when the question came, in milliseconds
var _took_back := false              # they have taken it back since, and can give it again
var _agreed := false                 # this player has said yes, and the match has it
var _above := false                  # the panels of Gods Eye View are open in this window
var _quiet_until := 0                # that panel has the place of the sign until then
var _came_down := -10000              # when they left it
var _title_until := 0                # until when a mission's title has the middle, in milliseconds
var _names := []                     # who is up there, if it isn't the host alone
var _now := {}                       # `eye` of the lobby, as last heard
var _leads := false                  # the host sits here
var _has := false                    # this player, who joined, has it themselves
var _for := ""                       # the names of those for whom the host has asked


func _ready() -> void:
	layer = 13
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)


## The host has gone up, or has come back. `names`: of all who are there, if it isn't the host alone.
func show_sign(on: bool, names := []) -> void:
	_on = on
	_names = names.map(func(n): return look.plain(n, 40))
	if _state == "":
		_fill()


## `eye`: as in the view of the lobby (room.gd). What to do about it depends on who sits here.
func news(eye: Dictionary, is_host: bool) -> void:
	var changed: bool = _now.get("who") != eye.get("who") or _now.get("in_match") != eye.in_match
	_now = eye
	_leads = is_host
	if is_host:
		if _state == "list" and changed:
			_fill()
		if eye.in_match == "asked":
			_for = ", ".join(_new_ones(eye).map(func(w): return look.plain(w.name, 40)))
			_commander = "commander" in eye.on
		elif _state == "waiting" and _for != "":
			var got: bool = eye.in_match == "on" and _for == ", ".join(eye.who.filter(func(w): return w.on and look.plain(w.name, 40) in _for.split(", ")).map(func(w): return look.plain(w.name, 40)))
			_say(look.say("eye_sign.person_yes" if got else "eye_sign.person_no", {"names": _for}), look.GOOD if got else look.WARN)
			_for = ""
		elif _state == "waiting" and _commander and eye.in_match == "on":
			var led: bool = "commander" in eye.on
			_say(look.say("eye_sign.commander_yes" if led else "eye_sign.commander_no"), look.GOOD if led else look.WARN)
		elif _state == "waiting":
			_say(look.say("eye_sign.all_agree", {"key": key_name}) if eye.in_match == "on" else look.say("eye_sign.not_all"), look.GOOD if eye.in_match == "on" else look.WARN)
		return
	var had := _has
	_has = eye.in_match in ["on", "asked"] and (eye.in_match == "on" or eye.get("more", false)) and eye.get("who", []).any(func(w): return w.me and w.on)
	var before := _agreed
	_agreed = eye.in_match == "on" and eye.mine == "yes"
	_had = (_had or _agreed) and eye.in_match != "asked"         # a new question is another matter
	_took_back = _had and eye.mine == "no"
	if before != _agreed and _on and _state == "":
		_fill()
	if _state == "mine" and not _agreed or _state == "again" and not _took_back:
		_state = ""
		_fill()
	if _state != "asked":
		_asked = eye
	if eye.in_match == "asked" and eye.mine == "":
		if _state != "asked":
			_state = "asked"
			_asked_at = Time.get_ticks_msec()
			_fill("", Color.TRANSPARENT, eye)
	elif _state == "asked":
		_state = ""
		_fill()
	# Whoever is up there at that moment reads it on the panel that closes (`_eye_is_lost` in online.gd), and not twice.
	if had and not _has and (_above or Time.get_ticks_msec() - _came_down < 3000):
		_quiet_until = Time.get_ticks_msec() + 6000
		_fill()
		get_tree().create_timer(6.1).timeout.connect(_fill_sign)
		return
	if had != _has and _state in ["", "note"]:
		_say(look.say("eye.got" if _has else "eye.lost" if eye.in_match == "on" else "eye.lost.yes", {"who": host, "key": key_name}), look.GOOD if _has else look.WARN)


## They have opened it, so nobody has to tell them any more that they can.
func opened() -> void:
	if _state == "note" and _has:
		_state = ""
		_fill()


## The panels of Gods Eye View are open in this window, or no longer. They say themselves who has it, so the sign rests, and a
## card has less room between them.
func between_panels(yes: bool) -> void:
	if _above == yes:
		return
	_above = yes
	_came_down = -10000 if yes else Time.get_ticks_msec()
	if yes:
		opened()
	if _state == "":
		_fill()
	elif _box != null:
		_place(_box)


## A mission shows its title for so long. The sign has to stay, so it goes below it meanwhile.
func title_is_up(seconds: float) -> void:
	_title_until = Time.get_ticks_msec() + int(maxf(seconds, 2.2) * 1000.0)
	_fill_sign()
	get_tree().create_timer(maxf(seconds, 2.2) + 0.1).timeout.connect(_fill_sign)


func _fill_sign() -> void:
	if is_inside_tree() and _state == "":
		_fill()


# Below what the game shows at the top, or below what Gods Eye View has just said there.
func _place(pane: Control) -> void:
	var wide: float = 560 * look.big          # wider with large text, so that what is said meanwhile still has room below it
	if _above:
		wide = minf(wide, maxf(_root.size.x - 2.0 * (PANEL_WIDE * (1.0 + (look.big - 1.0) * 0.45) + 24.0), 280.0))
	pane.custom_minimum_size.x = wide
	pane.offset_top = TOP + (look.px(34) if _above else 0.0)
	pane.offset_bottom = pane.offset_top
	pane.offset_left = -wide * 0.5
	pane.offset_right = wide * 0.5


## Who hears a call: everybody who has the mode, or the host.
func who_hears() -> String:
	var them: Array = _now.get("who", []).filter(func(w): return w.on and not w.me)
	return ", ".join(them.map(func(w): return look.plain(w.name, 40))) if them.size() in [1, 2] else host


# Those who would have it now and didn't before.
func _new_ones(eye: Dictionary) -> Array:
	return eye.get("who", []).filter(func(w): return w.named and not w.on) if eye.get("more", false) else []


## From the bar of the pause: the host sees who has it and can change that, everybody else what they agreed to.
func card() -> void:
	_state = "list" if _leads else "asked" if _state == "asked" else "again" if _took_back else "mine" if _agreed else "off"
	if _state == "off":
		return _say(look.say("eye_sign.off"), look.SOFT)
	_fill("", Color.TRANSPARENT, _asked if _state == "asked" else {})


## The host pressed the key, but nobody was asked in the lobby.
func offer(why: String) -> void:
	_state = "offer"
	_fill(why)
	_end_after(STAY * 2.0)


## What came of asking: "" or why not.
func asked(why: String) -> void:
	if why != "":
		_say(why, look.WARN)
		return
	_state = "waiting"
	_fill()


func _say(text: String, tone: Color) -> void:
	_state = "note"
	_fill(text, tone)
	_end_after(STAY)


func _end_after(seconds: float) -> void:
	_turn += 1
	var mine := _turn
	get_tree().create_timer(seconds * look.pace).timeout.connect(func() -> void:
		if is_inside_tree() and mine == _turn and _state in ["note", "offer", "mine", "again"]:
			_state = ""
			_fill())


func _fill(text := "", tone := Color.TRANSPARENT, eye := {}) -> void:
	if _box != null:
		_root.remove_child(_box)
		_box.queue_free()
		_box = null
	if not _state in ["offer", "note", "mine", "again"]:
		_turn += 1
	var they: bool = not room.only_host(_now)
	if _state == "" and (not _on or _above or Time.get_ticks_msec() < _quiet_until):
		high = 0.0
		return
	var small := _state == ""
	var pane: PanelContainer = look.pane(9 if small else 18, look.ACCENT if tone.a == 0.0 else tone, Color(look.GLASS, 0.8 if small else 0.97))          # the title of a mission may stand right behind a card
	pane.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var titled := small and Time.get_ticks_msec() < _title_until
	pane.offset_top = maxf(TOP, _root.size.y * 0.53) if titled else TOP          # below the title (`show_card` in talk.gd)
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE if small else Control.MOUSE_FILTER_STOP
	_box = pane
	_root.add_child(pane)
	if small:
		var line: HBoxContainer = look.row(10)
		pane.add_child(line)
		var drawn := Eye.new()
		drawn.tone = look.ACCENT
		drawn.custom_minimum_size = Vector2(look.px(24), look.px(16))
		drawn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(drawn)
		line.add_child(look.label(look.say(("eye_sign.on_one" if _names.size() == 1 else "eye_sign.on_more") + ("_key" if _agreed and not _has else ""), {"names": ", ".join(_names), "key": key_name}) if not _names.is_empty() else look.say("eye_sign.on_key" if _agreed and not _has else "eye_sign.on", {"host": host, "key": key_name}), 14, look.INK, 560))
	else:
		_place(pane)
		var all: VBoxContainer = look.column()
		pane.add_child(all)
		all.add_child(look.heading(look.say("together.eye.title"), look.ACCENT))
		all.add_child(look.gap(4))
		match _state:
			"asked":
				var new_ones := _new_ones(eye)
				all.add_child(look.paragraph(look.say("eye_sign.ask_person" if not new_ones.is_empty() else "eye_sign.ask_more" if eye.get("more", false) else "eye_sign.ask_they" if they else "eye_sign.ask", {"host": host, "names": room.names(look, new_ones if not new_ones.is_empty() else eye.get("who", []).filter(func(w): return w.named))}), 6, 17, look.INK, 560))
				all.add_child(look.gap(4))
				var about := _what_scrolls(pane, all)
				if not new_ones.is_empty():
					if new_ones.any(func(w): return w.get("limits") != null):
						room.what(look, about, eye, new_ones)
					else:
						room.people(look, about, new_ones)
					about.add_child(look.gap(4))
					about.add_child(look.paragraph(look.say("together.eye.they_see", {"names": room.names(look, new_ones if not new_ones.is_empty() else eye.who.filter(func(w): return w.named))}), 6, 14, look.SOFT))
				elif eye.get("more", false):
					# In full only what they would add, or the buttons end up below the window. The rest is there for those who
					# have only just come.
					room.list(look, about, ["commander"])
					about.add_child(look.gap(4))
					about.add_child(look.paragraph(look.say("eye_sign.as_before", {"host": host, "parts": ", ".join(eye.on.filter(func(p): return p != "commander").map(func(p): return look.say("together.eye.part." + p)))}), 6, 14, look.SOFT))
				else:
					room.what(look, about, eye, eye.get("who", []).filter(func(w): return w.named))
				about.add_child(look.gap(6))
				if not they:
					about.add_child(room.plays(look, eye, host))
				elif new_ones.is_empty():
					about.add_child(look.paragraph(look.say("together.eye.they_see", {"names": room.names(look, new_ones if not new_ones.is_empty() else eye.who.filter(func(w): return w.named))}), 6, 14, look.SOFT))
					room.instead(look, about, eye, host)
				about.add_child(look.gap(6))
				about.add_child(look.paragraph(look.say("eye_sign.silence_more" if eye.get("more", false) else "eye_sign.silence"), 6, 13, look.FAINT))
				_answers(all, [["eye_yes", look.say("eye_sign.yes", {"key": key_name}), {"m": "eye_answer", "yes": true}], ["eye_no", look.say("eye_sign.no", {"key": key_name}), {"m": "eye_answer", "yes": false}]])
			"mine":
				all.add_child(look.paragraph(look.say("eye_sign.they_agreed" if they else "eye_sign.agreed", {"host": host, "names": ", ".join(_now.get("who", []).filter(func(w): return w.on).map(func(w): return look.plain(w.name, 40)))}), 6, 15, look.INK))
				# Whoever has it themselves calls nobody: the key is theirs for going up.
				_answers(all, ([["eye_call", look.say("eye_sign.call", {"host": who_hears(), "key": key_name}), {"m": "eye_call"}]] if not _has else []) + [["eye_keep", look.say("eye_sign.keep"), {}], ["eye_no", look.say("eye_sign.take_back", {"key": key_name}), {"m": "eye_answer", "yes": false}]])
			"again":
				all.add_child(look.paragraph(look.say("eye_sign.they_taken_back" if they else "eye_sign.taken_back", {"host": host, "key": key_name}), 6, 15, look.INK))
				_answers(all, [["eye_yes", look.say("eye_sign.again", {"key": key_name}), {"m": "eye_answer", "yes": true}], ["eye_keep", look.say("eye_sign.keep"), {}]])
			"list":
				all.add_child(look.paragraph(look.say("eye_sign.list"), 6, 15, look.INK))
				all.add_child(look.gap(8))
				var names: HFlowContainer = look.flow()
				all.add_child(names)
				for w in _now.get("who", []):
					var made: Button = look.chip(room.called(look, w), w.on)
					made.set_meta("id", "eye_who_%d" % w.number)
					made.focus_mode = Control.FOCUS_NONE
					made.pressed.connect(func() -> void: said.emit({"m": "eye_who", "number": w.number, "on": not w.on}))
					names.add_child(made)
				_answers(all, [["eye_keep", look.say("eye_sign.keep"), {}]])
			"offer":
				all.add_child(look.paragraph(text, 6, 15, look.INK))
				_answers(all, [["eye_ask", look.say("eye_sign.ask_now", {"key": key_name}), {"m": "eye_ask"}]] + ([["eye_whom", look.say("eye_sign.whom"), {"m": "eye_card"}]] if _now.get("others_too", false) else []))
			"waiting":
				all.add_child(look.paragraph(look.say("eye_sign.waiting"), 6, 15, look.INK))
			"note":
				all.add_child(look.paragraph(text, 6, 15, look.INK))
	look.appear(pane)
	high = 0.0 if titled else pane.get_combined_minimum_size().y + 10.0 + pane.offset_top - TOP
	# Only once it is laid out are its texts as wide as they will be, and so as high.
	pane.resized.connect(func() -> void:
		if _box == pane and not titled:
			high = pane.size.y + 10.0 + pane.offset_top - TOP)


# With large text all of it can be higher than the window. Then this part scrolls, so that the answers are always there.
func _what_scrolls(pane: Control, into: Control) -> VBoxContainer:
	var frame: ScrollContainer = look.scroll()
	into.add_child(frame)
	var inside: VBoxContainer = look.column()
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_child(inside)
	var fit := func() -> void:
		var others := pane.get_combined_minimum_size().y - frame.custom_minimum_size.y
		var most: float = pane.get_viewport_rect().size.y - pane.offset_top - look.px(70) - others          # a message may come below it
		frame.custom_minimum_size.y = minf(inside.get_combined_minimum_size().y, maxf(most, look.px(60)))
		pane.reset_size()
	inside.minimum_size_changed.connect(fit)
	inside.resized.connect(fit)
	pane.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	return inside


func _answers(into: Control, answers: Array) -> void:
	into.add_child(look.gap(10))
	var line: HFlowContainer = look.flow(10)
	into.add_child(line)
	for a in answers:
		var made: Button = look.button(a[1], not a[0] in ["eye_no", "eye_keep", "eye_whom"])
		made.set_meta("id", a[0])
		made.focus_mode = Control.FOCUS_NONE
		made.pressed.connect(_answer.bind(a[2]))
		line.add_child(made)


func _answer(message: Dictionary) -> void:
	if _state == "asked" and Time.get_ticks_msec() - _asked_at < READ_FIRST:
		return
	var before := _state
	_state = ""
	_fill()
	if message.is_empty():
		return
	said.emit(room.to(message, _asked) if message.get("yes") == true else message)
	if before == "mine" and message.m == "eye_answer":
		_agreed = false
		_took_back = true
		_state = "again"
		_fill()
		_end_after(STAY)


func _input(event: InputEvent) -> void:
	if not _state in ["asked", "offer", "mine", "again"] and not _agreed and not _took_back or not event is InputEventKey or not event.pressed or event.echo or OS.get_keycode_string(event.keycode) != key_name:
		return
	# Whoever has it themselves needs the key for that. What they agreed to is in the pause.
	if _has and not _state in ["asked", "mine", "again"]:
		return
	if get_parent().get("_pause") != null or get_parent().get("_options") != null:
		return
	if _has and _state == "mine" and not event.shift_pressed:
		return
	if (_state == "offer" or _took_back) and event.shift_pressed:
		return
	get_viewport().set_input_as_handled()
	if not _state in ["asked", "offer", "mine", "again"]:
		_state = "again" if _took_back else "mine"
		_fill()
		_end_after(STAY * 2.0)
	elif _state == "again":
		_answer({"m": "eye_answer", "yes": true})
	elif _state == "mine":
		_answer({"m": "eye_answer", "yes": false} if event.shift_pressed else {"m": "eye_call"})
	else:
		_answer({"m": "eye_ask"} if _state == "offer" else {"m": "eye_answer", "yes": not event.shift_pressed})


class Eye extends Control:
	var tone := Color.WHITE

	func _draw() -> void:
		var points := PackedVector2Array()
		for i in 25:
			var way := i / 12.0
			var across := way if way <= 1.0 else 2.0 - way
			points.append(Vector2(across * size.x, size.y * 0.5 + sin(across * PI) * size.y * (-0.45 if way <= 1.0 else 0.45)))
		draw_polyline(points, tone, 1.8, true)
		draw_circle(size * 0.5, size.y * 0.24, tone, true, -1, true)
