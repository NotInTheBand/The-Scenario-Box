extends CanvasLayer
## Gods Eye View over a battle with others: the sign that the host uses it, for everybody, and the question whether they may,
## if the host only thinks of it once the battle runs. The mode's own screen is somewhere else (screens/gods_eye/).
##
## One place at the top, below what the game shows there. It never takes the focus, because the keys belong to the battle:
## only the key for Gods Eye View is ours, and only while something is asked.

signal said(message: Dictionary)
signal grown(high: float)

const TOP := 108.0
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
var _took_back := false              # they have taken it back since, and can give it again
var _agreed := false                 # this player has said yes, and the match has it


func _ready() -> void:
	layer = 13
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)


## The host has gone up, or has come back.
func show_sign(on: bool) -> void:
	_on = on
	if _state == "":
		_fill()


## `eye`: as in the view of the lobby (room.gd). What to do about it depends on who sits here.
func news(eye: Dictionary, is_host: bool) -> void:
	if is_host:
		if eye.in_match == "asked":
			_commander = "commander" in eye.on
		elif _state == "waiting" and _commander and eye.in_match == "on":
			var led: bool = "commander" in eye.on
			_say(look.say("eye_sign.commander_yes" if led else "eye_sign.commander_no"), look.GOOD if led else look.WARN)
		elif _state == "waiting":
			_say(look.say("eye_sign.all_agree", {"key": key_name}) if eye.in_match == "on" else look.say("eye_sign.not_all"), look.GOOD if eye.in_match == "on" else look.WARN)
		return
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
			_fill("", Color.TRANSPARENT, eye)
	elif _state == "asked":
		_state = ""
		_fill()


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
	if _state == "" and not _on:
		high = 0.0
		return
	var small := _state == ""
	var pane: PanelContainer = look.pane(9 if small else 18, look.ACCENT if tone.a == 0.0 else tone, Color(look.GLASS, 0.8))
	pane.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pane.offset_top = TOP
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
		line.add_child(look.label(look.say("eye_sign.on_key" if _agreed else "eye_sign.on", {"host": host, "key": key_name}), 14, look.INK, 560))
	else:
		# Wider with large text, so that what is said meanwhile still has room below it.
		pane.custom_minimum_size.x = 560 * look.big
		var all: VBoxContainer = look.column()
		pane.add_child(all)
		all.add_child(look.heading(look.say("together.eye.title"), look.ACCENT))
		all.add_child(look.gap(4))
		match _state:
			"asked":
				all.add_child(look.paragraph(look.say("eye_sign.ask_more" if eye.get("more", false) else "eye_sign.ask", {"host": host}), 6, 17, look.INK, 560))
				all.add_child(look.gap(4))
				var about := _what_scrolls(pane, all)
				if eye.get("more", false):
					# In full only what they would add, or the buttons end up below the window. The rest is there for those who
					# have only just come.
					room.list(look, about, ["commander"])
					about.add_child(look.gap(4))
					about.add_child(look.paragraph(look.say("eye_sign.as_before", {"host": host, "parts": ", ".join(eye.on.filter(func(p): return p != "commander").map(func(p): return look.say("together.eye.part." + p)))}), 6, 14, look.SOFT))
				else:
					room.list(look, about, eye.on)
				about.add_child(look.gap(6))
				about.add_child(room.plays(look, eye, host))
				about.add_child(look.gap(6))
				about.add_child(look.paragraph(look.say("eye_sign.silence_more" if eye.get("more", false) else "eye_sign.silence"), 6, 13, look.FAINT))
				_answers(all, [["eye_yes", look.say("eye_sign.yes", {"key": key_name}), {"m": "eye_answer", "yes": true}], ["eye_no", look.say("eye_sign.no", {"key": key_name}), {"m": "eye_answer", "yes": false}]])
			"mine":
				all.add_child(look.paragraph(look.say("eye_sign.agreed", {"host": host}), 6, 15, look.INK))
				_answers(all, [["eye_call", look.say("eye_sign.call", {"host": host, "key": key_name}), {"m": "eye_call"}], ["eye_keep", look.say("eye_sign.keep"), {}], ["eye_no", look.say("eye_sign.take_back", {"key": key_name}), {"m": "eye_answer", "yes": false}]])
			"again":
				all.add_child(look.paragraph(look.say("eye_sign.taken_back", {"host": host, "key": key_name}), 6, 15, look.INK))
				_answers(all, [["eye_yes", look.say("eye_sign.again", {"key": key_name}), {"m": "eye_answer", "yes": true}], ["eye_keep", look.say("eye_sign.keep"), {}]])
			"offer":
				all.add_child(look.paragraph(text, 6, 15, look.INK))
				_answers(all, [["eye_ask", look.say("eye_sign.ask_now", {"key": key_name}), {"m": "eye_ask"}]])
			"waiting":
				all.add_child(look.paragraph(look.say("eye_sign.waiting"), 6, 15, look.INK))
			"note":
				all.add_child(look.paragraph(text, 6, 15, look.INK))
	look.appear(pane)
	high = pane.get_combined_minimum_size().y + 10.0
	# Only once it is laid out are its texts as wide as they will be, and so as high.
	pane.resized.connect(func() -> void:
		if _box == pane:
			high = pane.size.y + 10.0)


# With large text all of it can be higher than the window. Then this part scrolls, so that the answers are always there.
func _what_scrolls(pane: Control, into: Control) -> VBoxContainer:
	var frame: ScrollContainer = look.scroll()
	into.add_child(frame)
	var inside: VBoxContainer = look.column()
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_child(inside)
	var fit := func() -> void:
		var others := pane.get_combined_minimum_size().y - frame.custom_minimum_size.y
		var most: float = pane.get_viewport_rect().size.y - TOP - look.px(70) - others          # a message may come below it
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
		var made: Button = look.button(a[1], not a[0] in ["eye_no", "eye_keep"])
		made.set_meta("id", a[0])
		made.focus_mode = Control.FOCUS_NONE
		made.pressed.connect(_answer.bind(a[2]))
		line.add_child(made)


func _answer(message: Dictionary) -> void:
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
	if get_parent().get("_pause") != null or get_parent().get("_options") != null:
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
