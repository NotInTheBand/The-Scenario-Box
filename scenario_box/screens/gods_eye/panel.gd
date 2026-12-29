extends CanvasLayer
## The screen of Gods Eye View: what the host sees and presses while the battle goes on below. It only knows `mode`
## (gods_eye/mode.gd): it draws the picture it gets from there and says what the host wants with `said`. It changes nothing itself.
##
## What can be seen is made of desks (desk.gd): one over the battle in 3D while the host is there (`inside`), and one over the
## flat map in a window of its own, for a second monitor (second.gd). That window can also stay while the host leads their
## team. Both share one hand (hand.gd), so what is taken in one window can be put down in the other.

signal covers_goals(yes: bool)         # the host is in the view from above, so the players' list of goals is in the way
signal covers_top(down_to: float)      # how far down something of ours stands at the top of the middle, or 0
signal covers_bottom(up_to: float)     # the same at its lower edge
signal wants_list()                    # the leader wants to see who has Gods Eye View
signal said(message: Dictionary)       # for mode.hear: act, chosen, hold, go, keys, hands, meanwhile, inside, window, close

const FILES := ["kit", "hand", "desk", "second", "bring", "here", "chosen", "tell", "bar", "help", "ground", "calls", "commander", "mission", "allowance"]
const TOP := 70.0                      # where a single line stands
## These can't be taken back, so the line about them offers no undo: it would take back something else.
const FOR_GOOD := ["do", "say", "heal", "kill", "run", "time", "keep"]

var look: RefCounted
var settings: RefCounted               # settings.gd, or null
var keys_elsewhere := Callable()       # says whether the arrows, Enter and Escape belong to a question of the story
var mission := Callable()             # the numbers and calls that the mission has for this player (for_above in screens.gd)
var calls_for := Callable()           # and what a press on one of them does
var load_part: Callable                # "screens/gods_eye/kit.gd" -> GDScript
var waits := {}                       # what the battle hasn't answered yet, as far.gd says it
var picture := {}
var hand: RefCounted
var desk: Control                      # over the battle in 3D, or null
var second: Window                     # or null
var _holds := false
var _second_waits := false             # it hasn't shown the newest picture yet

var _mode                              # gods_eye/mode.gd
var _kit: RefCounted                   # the hand's. It always knows everything
var _scripts := {}
var _why: Control                      # one line after it closed, or didn't open
var spots := []                       # places of a trigger that is being made
var _memory := {}                      # what the host used last, for the next time in this game
var _number := 0
var _where := []                       # the places shown for what is in the hand
var _land := {}
var _for_good := {}                    # the numbers of such actions that are under way
var _brings := {}                      # the numbers of actions that bring somebody in
var _made := []                        # and whom they brought, until the picture has them
var _by: Control                       # the desk where something was done last


## False if a part of it is missing. Until `opened` nothing of it is there.
func setup(mode, the_look: RefCounted) -> bool:
	layer = 14                             # above what the story shows in a battle, below the game's pause menu
	process_mode = Node.PROCESS_MODE_ALWAYS
	look = the_look
	_mode = mode
	settings = mode.settings
	load_part = mode.load_part
	for file in FILES:
		_scripts[file] = load_part.call("screens/gods_eye/%s.gd" % file)
		if not _scripts[file] is GDScript:
			_scripts = {}
			return false
	_scripts["triggers"] = load_part.call("screens/gods_eye/triggers.gd")
	return true


## Everything that the mode tells. It is there from `opened` to `closed`.
func show_message(message: Dictionary) -> void:
	match str(message.get("m", "")):
		"opened":
			_open(message.get("inside", true), message.get("window", false))
		"inside":
			_show_desk(message.get("on", false))
			# The key works in both windows. Afterwards the hands belong to the battle, up here or down there.
			if second != null:
				second.hands_back()
		"window":
			_show_second(message.get("on", false))
		"closed", "refused":
			if message.m == "closed":
				_close()
				if message.get("watch", false):
					_say_line(look.say("eye.watch.line", {"key": _mode.key.call()}), look.ACCENT)
			if str(message.get("why", "")) != "":
				_say_line(str(message.why), look.WARN)
		"hint":
			# Once in each battle, for a host who may not know that this exists.
			if hand == null:
				_say_line(look.say("eye.hint.key", {"key": message.get("key", "")}), look.ACCENT)
		"called":
			# From above it stands with the rest of the picture (calls.gd).
			if desk == null:
				_say_line(look.say("eye.called.key", {"key": message.get("key", ""), "who": look.plain(message.get("name", ""), 60)}), look.ACCENT)
		_:
			if hand != null:
				hear(message)


# Built anew each time, because the player may have changed how text looks, and another scenario has other units.
func _open(inside: bool, window: bool) -> void:
	_close()
	if _scripts.is_empty():
		return
	_kit = make_kit()
	hand = _scripts.hand.new()
	hand.kit = _kit
	hand.said.connect(say_on)
	hand.changed.connect(_show_all)
	hand.note.connect(func(text: String) -> void: _tell({"ok": false, "why": text}))
	hand.picked.connect(func(at: Array, who: Array) -> void:
		for d in _desks():
			if d.tabs.has("triggers") and d.tabs.triggers.busy():
				d.tabs.triggers.picked(at, who))
	_show_desk(inside)
	_show_second(window)


func make_kit() -> RefCounted:
	var made: RefCounted = _scripts.kit.new()
	made.look = look
	made.words_list = _mode.words_list
	made.unit_types = _mode.unit_types()
	made.units = _mode.units
	made.key = _mode.key.call()
	made.actions = load_part.call("gods_eye/actions.gd").LIST
	made.has_triggers = _scripts.triggers is GDScript
	made.signs = load_part.call("screens/editor/symbols.gd").new()
	made.signs.look = look
	made.allowance = _scripts.allowance.new()
	made.allowance.rules = load_part.call("gods_eye/limits.gd")
	made.allowance.look = look
	made.allowance.kind_name = made.kind_name
	made.allowance.count_unit = made.count_unit
	return made


## What the land looks like. It is worked out once in a battle, when a map is first shown, and that can take a moment.
func land() -> Dictionary:
	if _land.is_empty() and _mode.has_method("land"):
		_land = _mode.land()
	return _land


## A desk for one of the windows. Whoever asks for it puts it in its place.
func make_desk(flat: bool) -> Control:
	var made: Control = _scripts.desk.new()
	made.panel = self
	made.waits = waits
	made.flat = flat
	made.look = look
	made.kit = make_kit()
	made.hand = hand
	made._scripts = _scripts
	made._memory = _memory
	return made


## Where the camera of the 3D view is and what it looks at, or {}.
func where() -> Dictionary:
	return _mode.view.where() if _mode.view != null and _mode.view.has_method("where") else {}


## What the triggers need besides what every panel gets.
func dress_triggers(made: Control) -> void:
	made.quick = load_part.call("gods_eye/quick.gd")
	made.tell = load_part.call("story/tell.gd").new()
	made.story = _mode.get("story")
	made.memory = _memory
	made.looks_at = where


func _show_desk(on: bool) -> void:
	if on == (desk != null) or hand == null:
		return
	if on:
		_drop_line()
		desk = make_desk(false)
		add_child(desk)
		if not picture.is_empty():
			desk.show_picture(picture)
	else:
		# What was held for the 3D view isn't meant for a click after coming back.
		hand.take({})
		desk.leave()
		remove_child(desk)
		desk.queue_free()
		desk = null
		covers_goals.emit(false)
		covers_top.emit(0.0)
		covers_bottom.emit(0.0)


func _show_second(on: bool) -> void:
	if on == (second != null) or hand == null:
		return
	if on:
		second = _scripts.second.new()
		second.panel = self
		second.eye = _mode
		second.said.connect(say_on)
		add_child(second)
		if not picture.is_empty():
			second.show_picture(picture)
	else:
		second.put_away()
		# It may be a click in this very window that closes it, so it leaves only once that is over.
		second.process_mode = Node.PROCESS_MODE_DISABLED
		second.hide()
		second.queue_free()
		second = null


func _close() -> void:
	if hand == null:
		return
	_show_second(false)
	_show_desk(false)
	_drop_line()
	picture = {}
	waits = {}
	_for_good = {}
	_brings = {}
	_made = []
	_where = []
	_land = {}
	_by = null
	# These two hold each other.
	hand.kit = null
	for s in [hand.said, hand.changed, hand.note, hand.picked]:
		for c in s.get_connections():
			s.disconnect(c.callable)
	hand = null
	_kit = null


# One line without the rest of the screen, such as why it doesn't open. It goes again by itself.
func _say_line(text: String, mark: Color) -> void:
	_drop_line()
	var pane: PanelContainer = look.pane(14, mark, Color(look.GLASS, 0.96))
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pane.offset_top = TOP
	var words: Label = look.paragraph(text, 3, 16, look.INK, 520)
	words.custom_minimum_size.x = 460
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(words)
	add_child(pane)
	_why = pane
	look.leave(pane, 6.0 * look.pace)


func _drop_line() -> void:
	if _why != null and is_instance_valid(_why):
		_why.queue_free()
		if _why.get_parent() == self:
			remove_child(_why)
	_why = null


func _desks() -> Array:
	return [desk, second.desk if second != null else null].filter(func(d) -> bool: return d != null)


## Everything the desks and the hand say comes through here. What is chosen and held is ours, the rest is for the mode.
func say_on(message: Dictionary, by: Control = null) -> void:
	if by != null:
		_by = by
	match message.m:
		"eye_list":
			wants_list.emit()
		"tool":
			hand.take(message.action)
		"spots":
			spots = message.of
			said.emit(message)
			if second != null:
				second.view.refresh_over()
		"pick":
			hand.take({"a": "pick", "kind": message.get("kind", "point"), "text": message.get("text", "")})
		"choose":
			hand.choose(message.who, message.get("more", false))
		"act":
			# What a mission doesn't give isn't asked for. The battle looks at it again in any case.
			var no: Dictionary = _kit.allowance.check(message.action) if _kit != null else {}
			var why: String = no.get("why", "") if no.get("why", "") != "" else no.get("where", "")
			if why != "":
				return _tell({"ok": false, "why": why})
			_number += 1
			if message.action.get("a") in ["place", "copy", "arrive"]:
				_brings[_number] = message.action.a
			if message.action.get("a") in FOR_GOOD or message.action.get("ammo", false):
				_for_good[_number] = true
			said.emit(message.merged({"n": _number}))
		"undo", "redo":
			_number += 1
			_for_good[_number] = true
			_brings[_number] = message.m
			said.emit(message.merged({"n": _number}))
		"go":
			said.emit(message)
			if second != null and (by == null or by == second.desk):
				second.go(message)
		_:
			said.emit(message)


# --- From the mode, and from the map in the second window ----------------------------------------

func hear(message: Dictionary) -> void:
	match str(message.get("m", "")):
		"waits":
			# Only from a window without the battle (gods_eye/far.gd).
			waits = message
			for d in _desks():
				d.show_waits(waits)
		"picture":
			picture = message.get("picture", message)
			_kit.picture = picture
			if not _made.is_empty():
				hand.see(picture)
				hand.choose(_made.filter(func(n) -> bool: return picture.get("groups", {}).has(n)))
				_made = []
			hand.see(picture)
			# The map window waits for the next frame, so that no single one has the work of both.
			_second_waits = second != null
			if desk != null:
				desk.show_picture(picture)
			elif _second_waits:
				_show_second_now()
		"pointed":
			hand.hear(message)
			_look_whether_it_fits()
			for d in _desks():
				d.bar.show_pointed()
		"clicked", "boxed", "dragged":
			for d in _desks():
				d.let_go_of_keys()
			hand.hear(message)
		"did":
			_tell(message)
			for d in _desks():
				if d.tabs.has("triggers"):
					d.tabs.triggers.answered(message)
			# What was just placed is chosen, so that the next right click sends it. Not while more of it is still in the hand.
			var how: String = _brings.get(int(message.get("n", 0)), "")
			_brings.erase(int(message.get("n", 0)))
			# So is what an undo brought back, unless something else is chosen by now: Escape would leave the mode, and Delete do nothing.
			if how in ["undo", "redo"] and not hand.chosen.is_empty():
				how = ""
			if how != "" and message.get("ok", false) and hand.held.is_empty() and message.get("made") is Array:
				_made = message.made if how != "arrive" else message.made.slice(0, 1)      # the men, not what they ride in
		"note":
			# What the host should know without having asked, such as an order that came to nothing. It isn't theirs to undo.
			_tell({"ok": false, "text": message.get("text", ""), "go": _way_to(message.get("who", [])), "good": message.get("good", false)})


# What leads the camera to the first of these units or places that is on the battlefield, or {}.
func _way_to(names: Array) -> Dictionary:
	for n in names:
		var g = picture.get("groups", {}).get(n)
		if g is Dictionary and g.get("at") is Array and int(g.get("men", 0)) + int(g.get("vehicles", 0)) > 0:
			return {"m": "go", "who": [n]}
		var p = picture.get("places", {}).get(n)
		if p is Dictionary and p.get("at") is Array and p.at.size() > 1:
			return {"m": "go", "at": [p.at[0], p.at[-1]]}
	return {}


func _show_all() -> void:
	# Whoever took something in hand with the keys wants to fly with them next, and put it down.
	if hand.held.is_empty() == _holds:
		_holds = not _holds
		if _holds:
			for d in _desks():
				d.hand_is_full()
	_show_where()
	if picture.is_empty():
		return
	if desk != null:
		desk.show_picture(picture)
	_show_second_now()


# Where a mission allows what is in the hand, as long as it is there.
func _show_where() -> void:
	var now: Array = _kit.allowance.places_for(hand.would(null))
	if now != _where:
		_where = now
		say_on({"m": "spots", "of": now})


func _show_second_now() -> void:
	_second_waits = false
	if second != null and not picture.is_empty():
		second.show_picture(picture)


func _process(_seconds: float) -> void:
	if _second_waits:
		_show_second_now()


# The answer stands where the host is working.
func _tell(message: Dictionary) -> void:
	var all := _desks()
	if all.is_empty():
		return
	var there: Control = _by if is_instance_valid(_by) and _by in all else all[0]
	there.tell_did(message, _for_good.erase(int(message.get("n", 0))))


# What is held gets the word of the part that places things: whether there is room, and why not. The view colours it.
func _look_whether_it_fits() -> void:
	var fits := {}
	if hand.held.get("a") == "place" and hand.pointed.get("at") is Array and _kit.units != null and _kit.units.has_method("fits"):
		fits = _kit.units.fits(hand.held.units, hand.held.side, hand.pointed.at)
	if _kit.allowance.is_on() and not hand.held.is_empty():
		var now: Dictionary = _kit.allowance.check(hand.would(hand.pointed.get("at")))
		if now.why != "" or now.where != "":
			fits = {"ok": false, "why": now.why if now.why != "" else now.where}
		elif fits.get("ok", true):
			fits["note"] = " ".join(PackedStringArray([str(fits.get("note", "")), _kit.allowance.costs(now)])).strip_edges()
	var why := "" if fits.get("ok", true) else str(fits.get("why", ""))
	var good: bool = fits.get("ok", true)
	hand.note_here = str(fits.get("note", "")) if good else why
	if good != hand.good:
		hand.good = good
		hand.hold_again(why)
