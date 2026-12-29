extends Node
## Gods Eye View in a window that doesn't hold the battle: a joined player's, or the player's own beside a battle in a second
## program. It stands where mode.gd stands for the screens and the 3D view, with the same messages (`hear`, `told`) and the
## same names. Nothing is decided here. What the player wants goes to the battle as a request, and what they see comes from
## the boards "eye" and "eye.mine" and from the window's own game, which has every man and vehicle anyway.
## docs/gods-eye.md, "In a window without the battle". Nobody uses it yet (December 2026).

signal told(message: Dictionary)          # as in mode.gd, and "waits" and "line", see `_say_what_waits`
signal log_line(text: String)
signal showed(on: bool)

const FROM_VIEW := ["pointed", "clicked", "boxed", "dragged"]
const TRIES_FOR := 20.0
const TRY_EVERY := 1.0
const FOR_VIEW := ["hold", "drop", "go", "keys", "hands", "glance", "spots"]
const PICTURE_EVERY := 0.25
const LOOK_EVERY := 0.25                  # who of the window's own game is in which group
const SOON := 0.4                         # a request that takes longer is shown as waiting
const SLOW := 5.0
const SEEN_WITHIN := 3.0                  # an answer waits that long for the picture that shows what it says
const WHY_WITHIN := 1.0
const BEHIND := 1.5                       # seconds after which somebody who is on the board and not in this window's game is missed
const STILL := 2.5                        # the battle says its time once a second. After that long without, the picture is old
const FITS_EVERY := 0.25
const FITS_NEAR := 2.0                    # metres for which an answer about room still holds
const ROOM_HOLDS := 1.0
const AGAIN_WITHIN := 10.0                # that long a second press takes a step back although somebody changed it since
const HERE_NOW := ["units", "control", "triggers", "effects", "messages"]      # what this window can do

var way                                   # online/way_window.gd
var battle: OurBattle                     # these three answer what the screens ask past the door
var units: OurUnits
var story: OurStory
var field: RefCounted                     # game/field.gd of this window
var load_part: Callable
var words_list := {}
var settings: RefCounted
var alone := Callable()                    # whether nobody else is in this battle, so that it may be paused from here
var _paused := false                       # by us
var home := ""
var key := func() -> String: return ""
var own_side := func() -> String: return _mine.get("side", "")      # the side of whoever sits here, "" without a team
var own_seat := func() -> String: return _mine.get("seat", "")      # the role of whoever sits here, for its limits
var number_of := func(_unit) -> int: return 0      # `number_of` and `unit` in game/wire.gd
var unit := func(_number: int): return null
var words := func(text) -> String: return str(text)     # `words` of the reader of this scenario
var survey := func() -> Dictionary: return {}      # `survey_now` in game/maps.gd
var view = null                           # game/live_view.gd
var off := {"keep": "Only whoever holds the battle can keep it as a scenario."}
var meanwhile := "go_on"

var _pieces: GDScript
var _actions: GDScript
var _limits: GDScript                     # gods_eye/limits.gd
var _shown: Callable
var _scenario := {}
var _open := false
var _inside := false
var _window := false
var _opens := ""                          # "inside" or "window" while the battle hasn't answered yet
var _parts := {}                          # part -> name -> entry, looked through
var _picture := {}
var _mine := {"on": false, "why": "", "may": [], "alone": false, "undo": {}, "redo": {}}
var _asked := {}                          # number of the request -> {"m", "n", "action", "since", "answer"}
var _chosen := []
var _next_picture := 0.0
var _next_look := 0.0
var _anew := false                        # somebody came into a group or left one
var _again := {}                          # {"what", "step", "until"}: the step that a second press takes back all the same
var _said_waiting := {}
var _clock := 0.0
var _new_at := 0.0                        # when the last news came from the battle
var _comes_anew := false                  # the line is back, and the board not yet
var _looks := false                       # the battle let us in, and we haven't said that we are out
var _by_itself := -1.0                    # until when it tries to open without a key. -1: it doesn't
var _next_try := 0.0
var _watches := false                     # left by themselves, and there is no team to go back to
var _was_in := false                      # in this match
var _ends := -1.0                         # we may not look any more, and close then


func setup(way_, field_: RefCounted, land, load_part_: Callable, words_list_: Dictionary, with_view := true) -> bool:
	way = way_
	field = field_
	load_part = load_part_
	words_list = words_list_
	_pieces = load_part.call("gods_eye/pieces.gd")
	_actions = load_part.call("gods_eye/actions.gd")
	_limits = load_part.call("gods_eye/limits.gd")
	var parcel = load_part.call("send/parcel.gd")
	if _pieces == null or _actions == null or _limits == null or parcel == null:
		return false
	_shown = parcel.shown
	battle = OurBattle.new()
	battle.far = self
	battle.land = land
	units = OurUnits.new()
	units.far = self
	story = OurStory.new()
	story.far = self
	var sets = load_part.call("gods_eye/units.gd")
	units.all_sets = sets.SETS if sets is GDScript else {}
	way.board_changed.connect(_board_changed)
	way.opened.connect(_line_is_back)
	way.closed.connect(_line_is_gone)
	way.news.connect(_hear_news)
	if with_view:
		view = load_part.call("game/live_view.gd").new()
		add_child(view)
		if not view.setup(self):
			off["view"] = "This part isn't built yet."
		view.said.connect(_view_said)
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## A match has begun. `scenario`: this window's own copy, as it was sent before the battle.
func begin(scenario: Dictionary) -> void:
	end()
	_scenario = scenario
	_was_in = false


func end(why := "") -> void:
	_opens = ""
	close(why)
	_scenario = {}


## The mod is being taken out while the game runs on.
func let_go() -> void:
	end()
	if view != null and view.has_method("let_go"):
		view.let_go()


# --- In and out ----------------------------------------------------------------------------------

func is_open() -> bool:
	return _open


func is_inside() -> bool:
	return _inside


## Whether there is a battle in which the key means something.
func is_near() -> bool:
	return _open or not _scenario.is_empty() and field.is_open()


## For somebody who leads no soldiers and has nothing else to do in this battle: call it once the briefing is over. What keeps it
## from opening right away (somebody still loads, a mouse button is held) is only said if it goes on. A key press goes first.
func open_by_itself() -> void:
	if _open or not is_near():
		return
	_by_itself = _clock + TRIES_FOR
	_next_try = _clock + TRY_EVERY
	set_process(true)
	open()


# True if it will try again, so that nothing has to be said yet.
func _tries_again() -> bool:
	return _by_itself > _clock and field.is_open()


## The key was pressed. With Shift it opens the map in its own window, or closes it.
func toggle(with_window := false) -> void:
	_by_itself = -1.0
	if with_window and _open:
		return _set_window(not _window)
	if _inside:
		return leave()
	open(with_window)


## Asks the battle. "opened" or "refused" says what came of it.
func open(only_window := false) -> void:
	if _open:
		if not only_window and not _inside:
			_go_in()
		return
	if _opens != "" or not is_near():
		return
	_opens = "window" if only_window else "inside"
	way.ask("eye.in", {}, _may_come_in)


func _may_come_in(answer: Dictionary) -> void:
	if _opens == "":
		if is_same(answer.get("ok"), true):          # the battle has ended, or the player pressed again meanwhile
			way.ask("eye.out", {}, func(_a: Dictionary) -> void: pass)
		return
	if answer.get("ok") != true:
		_opens = ""
		if not (answer.get("code") in ["busy", "lost"] and _tries_again()):
			_by_itself = -1.0
			set_process(false)
			told.emit({"m": "refused", "why": _why_of(answer)})
		return
	_looks = true
	_parts = {}
	_mine = {"on": true, "why": "", "may": [], "alone": false, "undo": {}, "redo": {}}
	way.want("eye", true)
	way.want("eye.mine", true)
	set_process(true)
	if answer.get("rights") is Dictionary:
		_hear_mine({"rights": answer.rights})
	if way.board("eye").has("all"):
		_board_changed("eye", way.board("eye").keys())


# The picture is there: now there is something to see.
func _come_in() -> void:
	var how := _opens
	_opens = ""
	if int(_parts.all[""].get("form", 0)) > _pieces.FORM:
		_stop_looking()
		told.emit({"m": "refused", "why": "The battle runs with a newer version of The Scenario Box than this window."})
		return
	_open = true
	_window = how == "window"
	_find_everybody()
	if how == "inside":
		var why := _view_in()
		if why != "":
			_open = false
			var again := _tries_again()
			_stop_looking()
			if again:
				set_process(true)
			else:
				told.emit({"m": "refused", "why": why})
			return
	_by_itself = -1.0
	showed.emit(true)
	told.emit({"m": "opened", "inside": _inside, "window": _window})
	_tell_picture(true)
	if _inside and not _was_in and leads_nobody():
		_go_to_the_players()
	_was_in = true


# Without a team there is no place where they come from. So it begins above the first group that a player leads.
func _go_to_the_players() -> void:
	for n in _picture.groups:
		var g: Dictionary = _picture.groups[n]
		if g.get("owner") == "player" and g.get("men", 0) + g.get("vehicles", 0) > 0:
			return _tell_view({"m": "go", "who": n})


func _view_in() -> String:
	if view != null and not off.has("view"):
		var why := str(view.open())
		if why != "":
			return why
	_inside = true
	return ""


func _go_in() -> void:
	var why := _view_in()
	if why != "":
		told.emit({"m": "refused", "why": why})
		return
	told.emit({"m": "inside", "on": true})
	_tell_picture(true)


## Whether whoever sits here has no men of their own to go back to, also with a role on a side.
func leads_nobody() -> bool:
	return own_side.call() == "" or load_part.call("online/cast.gd").only_from_above(_scenario, str(own_seat.call()))


## Back to leading the team. With the map in its own window the mode stays on, unless `all`.
func leave(all := false) -> void:
	if all or not _window or not _inside:
		_watches = leads_nobody()
		close()
		_watches = false
		return
	_go_out()
	told.emit({"m": "inside", "on": false})


func _go_out() -> void:
	_inside = false
	_pause(false)
	if view != null and not off.has("view"):
		view.close()


## Nothing here waits for a frame or for the battle.
func close(why := "") -> void:
	if not _open:
		_opens = ""
		_by_itself = -1.0
		if _looks:
			_stop_looking()
		else:
			set_process(false)
		return
	_open = false
	if _inside:
		_go_out()
	_pause(false)
	if view != null and view.has_method("hands_off"):
		view.hands_off(false)
	_window = false
	_chosen = []
	_again = {}
	_stop_looking()
	showed.emit(false)
	told.emit({"m": "closed", "why": why, "watch": _watches})


func _stop_looking() -> void:
	set_process(false)
	_looks = false
	way.want("eye", false)
	way.want("eye.mine", false)
	if way.state().open:
		way.ask("eye.out", {}, func(_a: Dictionary) -> void: pass)
	_asked = {}
	_said_waiting = {}
	_ends = -1.0
	_parts = {}
	_picture = {}
	units.forget()
	story.forget()


func _set_window(on: bool) -> void:
	_window = on
	if not on and not _inside:
		return close()
	told.emit({"m": "window", "on": on})


# --- What the player wants ------------------------------------------------------------------------

## From the screen.
func hear(message: Dictionary) -> void:
	if not _open:
		return
	match message.get("m"):
		"act":
			_act(message)
		"undo", "redo":
			_take_back(message)
		"call_go":
			_go_to_call(message)
		"close":
			leave(message.get("all", false) == true)
		"inside":
			if not _inside:
				_go_in()
		"window":
			_set_window(message.get("on", false) == true)
		"chosen":
			_chosen = message.get("who", [])
			if way.has_method("care"):
				way.care("eye", _chosen.map(func(n: String) -> String: return "groups." + n))      # they go first on a slow line
			_tell_view(message)
		_:
			if message.get("m") in FOR_VIEW:
				_tell_view(message)


func _act(message: Dictionary) -> void:
	var action = message.get("action")
	# The battle looks at all of this again. Here it only saves the player the way.
	var wrong: String = _actions.wrong(action)
	if wrong == "" and _actions.rights_for(action).any(func(right: String) -> bool: return not right in _mine.may):
		wrong = "This battle doesn't allow that."
	if wrong != "":
		return _did(message, {"ok": false, "why": wrong})
	if action.a == "time" and _is_alone():
		_pause(action.paused)
		return _did(message, {"ok": true})
	_again = {}
	_ask("eye.act", {"action": for_the_battle(action)}, message)


# The battle is this player's own, in the second program. The game has it stand still together with this window.
func _is_alone() -> bool:
	return alone.is_valid() and alone.call()


func _pause(on: bool) -> void:
	if on != _paused:
		_paused = on
		get_tree().paused = on
		_next_picture = 0.0


# Ctrl+Z means the step whose name stands on the button. If more steps are on their way, that name is old, and the battle takes
# whichever is the last by then.
func _take_back(message: Dictionary) -> void:
	var step: Dictionary = _mine[message.m]
	var with := {}
	if step.has("step") and not _asked.values().any(func(a: Dictionary) -> bool: return a.m in ["act", "undo", "redo"]):
		with["step"] = step.step
		if _again.get("what") == message.m and _again.step == step.step and _clock < _again.until:
			with["anyway"] = true
	_again = {}
	_ask("eye." + message.m, with, message)


# Somebody calls. Whoever is quicker goes there, and the battle says where that is.
func _go_to_call(message: Dictionary) -> void:
	var stay: bool = message.get("stay", false) == true
	way.ask("eye.call_go", {"who": message.get("who", -1), "stay": stay}, func(answer: Dictionary) -> void:
		var at = _pieces.like(answer.get("at"), "spot", _shown)
		if not _open:
			return
		if answer.get("ok") != true:
			told.emit({"m": "note", "who": [], "text": _why_of(answer)})
		elif not stay and at != null:
			_tell_view({"m": "go", "at": at}))


func _ask(what: String, with: Dictionary, message: Dictionary) -> void:
	_send({"m": message.m, "n": message.get("n", 0), "action": message.get("action", {}), "since": _clock, "step": with.get("step", 0), "what": what, "with": with})


# Without a line the way keeps it for a moment, or says that it wasn't done.
func _send(mark: Dictionary) -> void:
	mark["number"] = way.ask(mark.what, mark["with"], func(answer: Dictionary) -> void: _answered(mark, answer))
	_asked[mark.number] = mark
	_say_what_waits()


func _answered(mark: Dictionary, answer: Dictionary) -> void:
	if not _asked.has(mark.number):
		return                                # the mode was closed meanwhile
	if is_same(answer.get("ok"), true):
		# Nothing is shown as done before the picture shows it, or what was placed would be chosen before it is there.
		mark["answer"] = answer
		mark["until"] = _clock + SEEN_WITHIN
		return
	_asked.erase(mark.number)
	if answer.has("since") and mark.step is int and mark.step > 0:
		_again = {"what": mark.m, "step": mark.step, "until": _clock + AGAIN_WITHIN}
	_did(mark, answer)


func _look_what_is_done() -> void:
	for number in _asked.keys():
		var mark: Dictionary = _asked.get(number, {})
		if mark.has("answer") and (way.has_in("eye", number) or _clock > mark.until):
			_asked.erase(number)
			_find_everybody()
			_did(mark, mark.answer)
			if not _open:
				return
			_tell_picture(true)


func _did(message: Dictionary, answer: Dictionary) -> void:
	var made := []
	for n in answer.made.slice(0, 200) if answer.get("made") is Array else []:
		if n is String:
			made.append(n)
	var good: bool = is_same(answer.get("ok"), true)
	told.emit({"m": "did", "n": message.get("n", 0), "ok": good, "text": _text(answer.get("text")), "why": "" if good and not answer.get("why") is String else _why_of(answer), "made": made, "code": str(answer.get("code", ""))})


func _why_of(answer: Dictionary) -> String:
	var why := _text(answer.get("why"))
	return why if why != "" or is_same(answer.get("ok"), true) else "The battle didn't do that."


func _text(text) -> String:
	return _shown.call(text, 300) if text is String else ""


## A single man or vehicle is "#55" in this window, with the number the whole match has for them. On the way he is "@55",
## because the window at the battle has numbers of its own behind the "#".
static func for_the_battle(value, in_text := false) -> Variant:
	if value is String and not in_text and value.begins_with("#"):
		return "@" + value.substr(1)
	if value is Array:
		return value.map(func(x): return for_the_battle(x))
	if value is Dictionary:
		var out := {}
		for k in value:
			out[k] = for_the_battle(value[k], k in ["name", "text", "title", "for", "says"])
		return out
	return value


# --- What comes from the battle -------------------------------------------------------------------

func _board_changed(board: String, keys: Array) -> void:
	if not is_processing():
		return
	if board == "eye.mine":
		_hear_mine(way.board("eye.mine"))
	if board in ["eye", "eye.mine"] and is_processing() and not way.may_see(board):
		_ends = _clock + WHY_WITHIN if _ends < 0.0 else _ends      # why comes with the other board, a moment later
		return
	if board != "eye":
		return
	_ends = -1.0
	_new_at = _clock
	var now: Dictionary = way.board("eye")
	if _comes_anew:                                   # after a break nobody says what went meanwhile
		_comes_anew = false
		for part in _parts:
			for n in _parts[part].keys():
				if not now.has(part if n == "" else "%s.%s" % [part, n]):
					_parts[part].erase(n)
		_anew = true
	for k in keys:
		var part := str(k).get_slice(".", 0)
		if now.has(k):
			var one: Array = _pieces.one(str(k), now[k], _shown)
			if one.is_empty():
				continue
			if not _parts.has(one[0]):
				_parts[one[0]] = {}
			var most: int = _pieces.NAMED.get(one[0], 1)
			if _parts[one[0]].has(one[1]) or _parts[one[0]].size() < most:
				_parts[one[0]][one[1]] = one[2]
				_anew = _anew or part == "groups"
		elif _parts.has(part):
			_parts[part].erase(str(k).substr(part.length() + 1))
			_anew = _anew or part == "groups"
	if _opens != "" and _parts.get("all", {}).has(""):
		return _come_in()
	_next_picture = minf(_next_picture, 0.05)


# Rights, and one's own last steps.
func _hear_mine(now: Dictionary) -> void:
	var rights = now.get("rights")
	if rights is Dictionary:
		var may := []
		for r in rights.may if rights.get("may") is Array else []:
			if r is String and r in HERE_NOW:
				may.append(r)
		_mine.merge({"on": is_same(rights.get("on"), true), "why": _text(rights.get("why")), "may": may, "alone": is_same(rights.get("alone"), true), "leader": is_same(rights.get("leader"), true)}, true)
		if rights.get("side") is String:
			_mine["seat"] = rights.seat if rights.get("seat") is String and _scenario.get("seats", {}).has(rights.seat) else ""
			_mine["side"] = rights.side if _scenario.get("sides", {}).has(rights.side) else ""
		if not _mine.on:
			_opens = ""
			return close(_mine.why if _mine.why != "" else "Gods Eye View was taken back.")
	if now.get("limits") is Dictionary:
		_mine["spend"] = now.limits
	for which in ["undo", "redo"]:
		var step = now.get(which)
		var number = step.get("step") if step is Dictionary else null
		_mine[which] = {"text": _text(step.get("text")), "step": int(number)} if number is int or number is float and is_finite(number) else {}
	_next_picture = minf(_next_picture, 0.05)


# What the battle says without having been asked.
func _hear_news(what: String, with: Dictionary) -> void:
	if not _open and _opens == "":
		return
	match what:
		"eye.closed":
			var why := _text(with.get("why"))
			_opens = ""
			close(why if why != "" else "Gods Eye View was taken back.")
		"eye.note":
			var who: Array = with.who.filter(func(n) -> bool: return n is String and _parts.get("groups", {}).has(n)) if with.get("who") is Array else []
			told.emit({"m": "note", "who": who, "text": _text(with.get("text"))})


# `why`: "" while the way tries again by itself. What stood on the boards stays until then.
func _line_is_gone(why: String) -> void:
	if why != "":
		_opens = ""
		close(why)
	elif _open:
		_say_what_waits()


func _line_is_back() -> void:
	_comes_anew = true
	if _open:
		_say_what_waits()


func _process(seconds: float) -> void:
	_clock += seconds
	if _ends >= 0.0 and _clock > _ends:
		_opens = ""
		return close("Gods Eye View was taken back.")
	if not field.is_open():
		return end()
	if not _open:
		if _opens == "" and not _looks and _by_itself >= 0.0 and _clock >= _next_try:
			_next_try = _clock + TRY_EVERY
			open()
		return
	_look_what_is_done()
	if not _open:
		return
	_next_look -= seconds
	if _next_look <= 0.0:
		_find_everybody()
	_next_picture -= seconds
	if _next_picture <= 0.0:
		_tell_picture(_anew)
	_say_what_waits()


func _find_everybody() -> void:
	_next_look = LOOK_EVERY
	_anew = units.find() or _anew


func _tell_picture(anew: bool) -> void:
	_next_picture = PICTURE_EVERY
	_anew = false
	_picture = _pieces.join(_parts, units.where)
	_picture.merge({"own_side": own_side.call(), "only_above": leads_nobody(), "chosen": _chosen, "undo": _mine.undo.get("text", ""), "redo": _mine.redo.get("text", ""), "alone": _mine.alone or _is_alone(), "paused": _paused, "inside": _inside, "window": _window, "meanwhile": meanwhile,
		"rights": {"on": _mine.on, "why": _mine.why, "may": _mine.may, "alone": _mine.alone, "leader": _mine.get("leader", false)}, "kinds": units.cards()}, true)
	_picture.off.merge(off)
	var limits: Dictionary = _limits.of(_scenario, own_seat.call())
	if not limits.is_empty():
		_picture["allowance"] = _pieces.allowance(limits, _mine.get("spend", {}), words)
	var message := {"m": "picture", "picture": _picture, "anew": anew}
	told.emit(message)
	_tell_view(message)


## {"m": "waits", "of": [{"n", "action"}], "count", "slow", "open", "behind"}: everything that isn't done yet, so that the view can
## show at once what will stand there, how much of it takes longer than a moment, whether that is unusually long, whether the
## line is there, and whether this window's own game still lacks somebody. Said when it changes.
func _say_what_waits() -> void:
	var late := _asked.values().filter(func(a: Dictionary) -> bool: return _clock - a.since > SOON)
	var state: Dictionary = way.state()
	var now := {"m": "waits", "count": late.size(), "slow": is_same(state.get("slow"), true) or late.any(func(a: Dictionary) -> bool: return _clock - a.since > SLOW), "open": state.open, "behind": units.behind() or _is_old(),
		"of": _asked.values().map(func(a: Dictionary) -> Dictionary: return {"n": a.n, "action": a.action})}
	if now == _said_waiting or _said_waiting.is_empty() and _asked.is_empty() and state.open and not now.behind:
		return
	_said_waiting = now
	told.emit(now)
	_tell_view(now)


# Nothing is asked for and the line hasn't broken yet, but nothing comes any more either.
func _is_old() -> bool:
	return _clock - _new_at > STILL and _parts.get("all", {}).get("", {}).get("paused", false) != true


func _tell_view(message: Dictionary) -> void:
	if (_inside or message.get("m") in ["go", "hands"]) and view != null and not off.has("view"):
		view.hear(message)


func _view_said(message: Dictionary) -> void:
	if message.get("m") == "close":
		leave()
	elif _inside and message.get("m") in FROM_VIEW:
		units.last_pointed = message if message.m == "pointed" else units.last_pointed
		told.emit(message)


## An answer about room came in while the pointer rests: the screen looks at it once more.
func _point_again() -> void:
	if _open and not units.last_pointed.is_empty():
		told.emit(units.last_pointed)


func unit_types() -> Dictionary:
	return _scenario.get("unit_types", {})


## As in mode.gd. The land is this window's own.
func land() -> Dictionary:
	return {"survey": survey.call(), "map": _scenario.get("map", {})}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if battle != null:
			battle.far = null
		if units != null:
			units.far = null
		if story != null:
			story.far = null


# --- What stands for the battle -------------------------------------------------------------------

## What the 3D view and the screens ask of game/battle.gd.
class OurBattle extends RefCounted:
	var far
	var land
	var _teams: Dictionary:
		get: return teams_of(far._scenario.get("sides", {}))

	## The groups are those on the board: the ones the maker wrote are only a part of them by now.
	func scenario() -> Dictionary:
		return {"sides": far._scenario.get("sides", {}), "groups": far._parts.get("groups", {}), "places": far._parts.get("places", {}), "unit_types": far.unit_types(), "map": far._scenario.get("map", {})}

	func group_of(n: String) -> Dictionary:
		return far.units.groups.get(n, {})

	func words(text) -> String:
		return far.words.call(text)

	func teams_of(sides: Dictionary) -> Dictionary:
		return far.load_part.call("game/battle.gd").teams_of(sides)


## What they ask of gods_eye/units.gd.
class OurUnits extends RefCounted:
	const GROUP := &"scenario_group"          # the mark by which the 3D view knows whose man somebody is
	var far
	var groups := {}                          # name -> as `group_of` in battle.gd
	var all_sets := {}
	var last_pointed := {}
	var _marked := {}                         # match number -> [unit, group]
	var _missed := -1.0                       # since when somebody is missing here
	var _room := {}                           # the last answer about room: {"of", "at", "answer"}
	var _asks_room := false
	var _next_room := 0.0

	## Finds everybody whose number stands on the board. True if somebody came to a group or left one.
	func find() -> bool:
		var changed := false
		var there := {}
		var lacks := false
		var all: Dictionary = far._parts.get("groups", {})
		for n in all:
			var g: Dictionary = all[n]
			var men := []
			var vehicles := []
			for number in g.get("ids", []):
				var was: Array = _marked.get(number, [])
				var u = was[0] if not was.is_empty() and is_instance_valid(was[0]) else far.unit.call(number)
				if not is_instance_valid(u):
					lacks = true
					continue                  # a new one reaches this window's game a little later
				if was.is_empty() or was[1] != n or not is_same(was[0], u):
					u.set_meta(GROUP, n)
					changed = true
				there[number] = [u, n]
				(men if far.field.is_man(u) else vehicles).append(u)
			groups[n] = {"side": g.side, "men": men, "vehicles": vehicles, "men_at_start": g.men_at_start, "vehicles_at_start": g.vehicles_at_start}
		for number in _marked:
			if not there.has(number):
				_unmark(_marked[number][0])
				changed = true
		for n in groups.keys():
			if not all.has(n):
				groups.erase(n)
		_marked = there
		_missed = -1.0 if not lacks else far._clock if _missed < 0.0 else _missed
		return changed

	func behind() -> bool:
		return _missed >= 0.0 and far._clock - _missed > BEHIND

	func forget() -> void:
		for one in _marked.values():
			_unmark(one[0])
		_marked = {}
		_missed = -1.0
		groups = {}
		_room = {}
		last_pointed = {}

	func _unmark(u) -> void:
		if is_instance_valid(u) and u.has_meta(GROUP):
			u.remove_meta(GROUP)

	## The middle of a group, or null.
	func where(n: String) -> Variant:
		var g: Dictionary = groups.get(n, {})
		var on: Array = (g.get("men", []) + g.get("vehicles", [])).filter(func(u) -> bool: return is_instance_valid(u) and not u.dead)
		if on.is_empty():
			return null
		var at: Vector2 = far.field.flat(far.field.average(on))
		return [at.x, at.y]

	func names_of(u) -> Array:
		var number: int = far.number_of.call(u) if is_instance_valid(u) else 0
		return [_marked[number][1], "#%d" % number] if _marked.has(number) else []

	func things(who: Array) -> Array:
		var out := []
		for n in who:
			if groups.has(n):
				out.append_array(groups[n].men + groups[n].vehicles)
			elif str(n).begins_with("#") and _marked.has(str(n).substr(1).to_int()):
				out.append(_marked[str(n).substr(1).to_int()][0])
		return out.filter(func(u) -> bool: return is_instance_valid(u))

	func called(n: String) -> String:
		return far._parts.get("groups", {}).get(n, {}).get("title", n)

	func is_needed(n: String) -> bool:
		return far._parts.get("groups", {}).get(n, {}).get("needed", false)

	func sets() -> Array:
		return all_sets.keys().map(func(n: String) -> Dictionary: return {"title": n, "units": all_sets[n]})

	func cards(_side := "") -> Array:
		var out := []
		var known: Dictionary = far.words_list.get("units", {})
		var own: Dictionary = far.unit_types()
		var lost: String = far._parts.get("all", {}).get("", {}).get("no_types", "")
		for n in known.keys() + own.keys():
			var type: bool = own.has(n)
			var one: Dictionary = own[n] if type else known[n]
			var hull: bool = one.get("vehicle", false)
			out.append({"unit": n, "title": far.words.call(one.get("says", n)) if type else one.says, "men": 0 if type and hull else int(one.get("men", 0)), "vehicle": hull, "type": type, "off": lost if type else ""})
		return out

	## Whether they fit there is the battle's to say. Until it has, nothing is wrong and nothing is promised.
	func fits(what: Array, side: String, at: Array) -> Dictionary:
		var of := [what, side]
		var spot := Vector2(at[0], at[1])
		if _room.get("of") == of and spot.distance_to(_room.at) <= FITS_NEAR:
			if far._clock < _room.when + ROOM_HOLDS:
				return _room.answer
			_ask_for_room(what, side, at)     # men have moved meanwhile. Until it is known the old answer stands
			return _room.answer
		_ask_for_room(what, side, at)
		return {"ok": true, "why": "", "note": "", "asks": true}

	func _ask_for_room(what: Array, side: String, at: Array) -> void:
		if not _asks_room and far._clock >= _next_room and far.way.state().open:
			_asks_room = true
			_next_room = far._clock + FITS_EVERY
			far.way.ask("eye.fits", {"units": what, "side": side, "at": at}, _room_is_known.bind([what, side], Vector2(at[0], at[1])))

	func _room_is_known(answer: Dictionary, of: Array, spot: Vector2) -> void:
		_asks_room = false
		if far == null or not far._open:
			return
		var good: bool = is_same(answer.get("ok"), true)
		# What went wrong on the way says nothing about the room.
		var known: bool = good or answer.get("code", "no") == "no"
		_room = {"of": of, "at": spot, "when": far._clock, "answer": {"ok": good or not known, "why": far._text(answer.get("why")) if known else "", "note": far._text(answer.get("note")), "seen": is_same(answer.get("seen"), true)}}
		far._point_again()

	## Who could go when the battle gets heavy. The battle knows, so `then` gets it later.
	func ask_idle(then: Callable) -> void:
		far.way.ask("eye.idle", {}, func(answer: Dictionary) -> void:
			var out := {"who": [], "men": 0, "vehicles": 0, "ok": is_same(answer.get("ok"), true)}
			for n in answer.who if answer.get("who") is Array else []:
				if n is String and groups.has(n):
					out.who.append(n)
			for what in ["men", "vehicles"]:
				if answer.get(what) is int or answer.get(what) is float:
					out[what] = clampi(int(answer[what]), 0, 10000)
			if far != null and far._open:
				then.call(out))


## What they ask of gods_eye/live_story.gd: this window's own copy of the scenario, with what changed since from the board.
class OurStory extends RefCounted:
	const ASK_EVERY := 1.0
	const FORGETS_AFTER := 5.0                # seconds after which nobody looks at the reasons of a trigger any more
	var far
	var _why := {}                            # event -> {"lines", "asked", "waits"}

	## Only to read.
	func scenario() -> Dictionary:
		var out: Dictionary = far._scenario.duplicate()
		for part in ["groups", "places", "goals"]:
			var own = far._scenario.get(part)
			var all: Dictionary = own.duplicate() if own is Dictionary else {}
			var now: Dictionary = far._parts.get(part, {})
			for n in all.keys():
				if not now.has(n) and part != "groups":      # who isn't there yet is on the board as waiting
					all.erase(n)
			for n in now:
				if not all.has(n):
					all[n] = now[n]
			out[part] = all
		if out.get("values") is Dictionary and out["values"].has("difficulty"):      # the reader adds it, not the maker
			out["values"] = out["values"].duplicate()
			out["values"].erase("difficulty")
		out["events"] = events_of_the_scenario()
		out["people"] = people()
		for e in far._parts.get("events", {}).values():
			for part in e.get("with", {}):
				out[part] = out.get(part, {}).merged(e["with"][part], true)
		return out

	func events_of_the_scenario() -> Dictionary:
		var own = far._scenario.get("events")
		var out := {}
		var now: Dictionary = far._parts.get("events", {})
		for n in now:
			var one = now[n].get("event", own.get(n) if own is Dictionary else null)
			if one is Dictionary:
				out[n] = one
		return out

	func waiting_groups() -> Dictionary:
		var out := {}
		var now: Dictionary = far._parts.get("waiting", {})
		for n in now:
			out[n] = now[n].name
		return out

	func people() -> Dictionary:
		return far._parts.get("people", {}).duplicate(true)

	## The battle knows why. While a screen goes on asking, so do we, and the last answer stands until then.
	func why_not(n: String) -> Array:
		for other in _why.keys():
			if far._clock - _why[other].seen > FORGETS_AFTER:
				_why.erase(other)
		var one: Dictionary = _why.get_or_add(n, {"lines": [], "asked": -INF, "waits": false})
		one["seen"] = far._clock
		if not one.waits and far._clock - one.asked >= ASK_EVERY and far.way.state().open:
			one.waits = true
			one.asked = far._clock
			far.way.ask("eye.why_not", {"event": n}, _is_known.bind(one))
		return one.lines

	func forget() -> void:
		_why = {}

	func _is_known(answer: Dictionary, one: Dictionary) -> void:
		one.waits = false
		if far == null or answer.get("ok") != true or not answer.get("why_not") is Array:
			return
		var lines := []
		for c in answer.why_not.slice(0, 20):
			if c is Dictionary and c.get("text") is String:
				lines.append({"text": far._text(c.text), "met": is_same(c.get("met"), true), "have": _number(c.get("have")), "need": _number(c.get("need"))})
		one.lines = lines

	static func _number(v) -> Variant:
		return float(v) if (v is int or v is float) and is_finite(v) else null
