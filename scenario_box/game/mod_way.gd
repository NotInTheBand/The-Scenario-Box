extends RefCounted
## The way between windows and battle (online/way_battle.gd, way_window.gd) for mods that play along (companions.gd). A mod's part in a
## window asks its own part in the battle and gets one answer, and reads what that part has put on boards. The Box puts `mod.<id>.` in
## front of every name, so no mod can speak for another one or for the Box. It also fetches from each window what belongs into a save.
## Both ends are in here, because in one process the same object of a mod is both. Knows neither the game nor Steam. Used by nobody yet.

const PART := "mod"
const OURS := "mods"                 # requests of this file itself
const MOST_PART := 48 * 1024         # bytes that a mod may hand over from one window for a save
const MOST_EARLY := 32               # requests that wait for the way to begin
const PATIENCE := 2.0                # seconds for which a save waits for the windows
const MOST_NAME := 80                # letters in a whole name, as in way_battle.gd

var battle                           # way_battle.gd, or null where only a window is
var window                           # way_window.gd, or null where only the battle is
var object_of := Callable()          # (id) -> the mod's object if it takes part in this battle, otherwise null
var why_not := Callable()            # (state) -> "" or why this can't be in a save (why_not_plain in format/saves.gd)
var log_line := Callable()

var _ids := []                       # the mods of the scenario
var _parts := {}                     # seat -> {id: state}, what the windows gave for the last save
var _put := {}                       # full name of a board -> what way_battle.gd needs of it
var _wants := {}                     # full name -> id
var _early := []                     # [name, with, done] or [done]: asked before the window's end of the way was there
var _open := []                      # [id, ticket]: a mod answers these later
var _soon := []                      # [done, answer]: what was refused right here, said with the next tick
var _save := 0                       # number of the save that is being made
var _waits := {}                     # who -> {id: true}: hasn't handed this over yet
var _left := 0.0
var _done := Callable()


## `parts`: what the windows had handed over for the save from which it goes on.
func begin(ids: Array, parts := {}) -> void:
	end()
	_ids = ids.duplicate()
	_parts = parts.duplicate(true)
	_join_battle()
	_join_window()


func end() -> void:
	_part_with_battle()
	_part_with_window()
	for one in _early:
		if one.size() > 1:
			_soon.append([one[2], _no("over", "The battle is over.")])
	_early = []
	_say_soon()
	_ids = []
	_parts = {}
	_put = {}
	_wants = {}


# --- As a part of online/joining.gd: the ends of the way may come before `begin` or after it ----------

func battle_begins(way, _scenario := {}) -> void:
	battle = way
	_join_battle()


func battle_ends() -> void:
	_part_with_battle()
	battle = null


func window_begins(way, _scenario := {}) -> void:
	window = way
	_join_window()


func window_ends(_why := "") -> void:
	_part_with_window()
	window = null


func _join_battle() -> void:
	if battle == null or _ids.is_empty():
		return
	battle.door(PART, _asked)
	battle.door(OURS, _asked_us)
	for name in _put:
		battle.put_board(name, _put[name])


func _part_with_battle() -> void:
	if not _waits.is_empty():
		_finish()
	for one in _open:
		_answer(one[1], _no("over", "The battle is over."))
	_open = []
	if battle != null:
		for name in _put:
			battle.take_board(name)
		battle.door(PART, Callable())
		battle.door(OURS, Callable())


func _join_window() -> void:
	if window == null or _ids.is_empty() or window.news.is_connected(_heard):
		return
	window.board_changed.connect(_board_changed)
	window.news.connect(_heard)
	for name in _wants:
		window.want(name, true)
	var early := _early
	_early = []
	for one in early:
		if one.size() == 1:
			fetch(one[0])
		else:
			window.ask(one[0], one[1], one[2])


func _part_with_window() -> void:
	if window != null and window.news.is_connected(_heard):
		for name in _wants:
			window.want(name, false)
		window.board_changed.disconnect(_board_changed)
		window.news.disconnect(_heard)


func _say_soon() -> void:
	var now := _soon
	_soon = []
	for one in now:
		if one[0].is_valid():
			one[0].call(one[1])


## Whether the way has begun here, for the battle or for a window.
func has_an_end() -> bool:
	return battle != null or window != null


## In every frame, also while the battle is paused.
func tick(seconds: float) -> void:
	_say_soon()
	var gone := _open.filter(func(one): return _mod(one[0]) == null)
	_open = _open.filter(func(one): return _mod(one[0]) != null)
	for one in gone:
		_answer(one[1], _no("no_door", "The mod \"%s\" isn't running any more." % one[0]))
	if not _waits.is_empty():
		_left -= seconds
		var here: Dictionary = battle.windows()
		for who in _waits.keys():
			if not here.has(who):
				_waits.erase(who)
		if _waits.is_empty() or _left <= 0.0:
			_finish()


# --- For a mod's part in a window ---------------------------------------------------------------------

## Asks the mod's part in the battle, which hears `asked(who, verb, with, ticket)`. `done` gets the answer, exactly once.
func ask(id: String, verb: String, with := {}, done := Callable()) -> int:
	var name := _name(id, verb)
	if name == "":
		_soon.append([done, _no("over", "There is no battle.") if _ids.is_empty() else _no("wrong", "This request has no proper name.")])
	elif window != null:
		return window.ask(name, with, done)
	elif _early.size() < MOST_EARLY:
		_early.append([name, with.duplicate(true), done])
	else:
		_soon.append([done, _no("busy", "There is no window yet that could ask.")])
	return 0


## Keeps a board up to date here from now on, or no longer. The mod hears `board_changed(board, keys)`.
func want(id: String, board_: String, on := true) -> void:
	var name := _name(id, board_)
	if name == "":
		return
	if on:
		_wants[name] = id
	else:
		_wants.erase(name)
	if window != null:
		window.want(name, on)


## What lies on it, as last heard. Only for reading, and from another computer: look at the type and range of everything.
func board(id: String, board_: String) -> Dictionary:
	return window.board(_name(id, board_)) if window != null else {}


## Whether all of it has come. A large one comes in parts.
func has_board(id: String, board_: String) -> bool:
	return window != null and window.has_board(_name(id, board_))


## Which entries come first when the line is slow, at most 64, such as what is on the screen.
func care(id: String, board_: String, keys: Array) -> void:
	if window != null:
		window.care(_name(id, board_), keys)


## Whether what a request did shows on this board already.
func has_in(id: String, board_: String, n: int) -> bool:
	return window != null and window.has_in(_name(id, board_), n)


# --- For a mod's part in the battle -------------------------------------------------------------------

## `about`: "from": (who) -> {key: {field: value}}, "may": (who) -> bool, "every": seconds.
func put_board(id: String, board_: String, about: Dictionary) -> bool:
	var name := _name(id, board_)
	if name == "" or not about.get("from") is Callable:
		return false
	var from: Callable = about.from
	var may: Callable = about.may if about.get("may") is Callable else Callable()
	_put[name] = {"every": clampf(float(about.get("every", 0.25)), 0.1, 60.0),
		"from": func(who: Dictionary) -> Dictionary:
			var now = from.call(who) if from.is_valid() and _mod(id) != null else {}
			return now if now is Dictionary else {},
		"may": func(who: Dictionary) -> bool: return _mod(id) != null and (not may.is_valid() or may.call(who) == true)}
	if battle != null:
		battle.put_board(name, _put[name])
	return true


## Something on it has changed, so nobody waits for the usual time.
func look_soon(id: String, board_: String, who := -1) -> void:
	if battle != null:
		battle.look_soon(_name(id, board_), who)


## Something that happened once. `to`: a number, {"seat": ...}, {"side": ...} or "everyone". The mod's part in those windows hears `heard(what, with)`.
func tell(id: String, to, what: String, with := {}) -> void:
	var name := _name(id, what)
	if battle != null and name != "":
		battle.tell(to, name, with)


## For an `asked` that gave null. Only the first answer counts.
func answer(ticket: Dictionary, said: Dictionary) -> void:
	_open = _open.filter(func(one): return one[1] != ticket)
	_answer(ticket, said)


# --- What each window hands over for a save -----------------------------------------------------------

## Asks every window. `done` gets {seat: {id: state}} after two seconds at most. Whoever didn't answer in time, or isn't there now,
## keeps what they had handed over before.
func gather(done: Callable) -> void:
	if not _waits.is_empty():
		_finish()                        # somebody asks again meanwhile
	_done = done
	_save += 1
	_left = PATIENCE
	if battle != null and not _ids.is_empty():
		for who in battle.windows():
			_waits[who] = {}
			for id in _ids:
				_waits[who][id] = true
		battle.tell("everyone", OURS + ".save", {"save": _save})
	if _waits.is_empty():
		_finish()


## In a window: what it had handed over for the save from which the battle goes on, {id: state}. {} if there is nothing. Comes as
## soon as there is a window, and never without one.
func fetch(done: Callable) -> void:
	if window == null:
		_early.append([done])
		return
	window.ask(OURS + ".mine", {}, func(said: Dictionary) -> void:
		var parts = said.get("parts")
		done.call(parts if said.ok and parts is Dictionary and parts.values().all(func(x): return x is Dictionary) else {}))


func _finish() -> void:
	_waits = {}
	var done := _done
	_done = Callable()
	if done.is_valid():
		done.call(_parts.duplicate(true))


func _asked_us(who: Dictionary, what: String, with: Dictionary, _ticket: Dictionary) -> Variant:
	match what:
		OURS + ".mine":
			return {"ok": true, "parts": _parts.get(who.seat, {})}
		OURS + ".part":
			var id = with.get("mod")
			if not _waits.has(who.who) or with.get("save") != _save or not id is String or not _waits[who.who].has(id):
				return _no("no", "Nobody waits for that.")
			var state = with.get("state")
			var why := "" if state == null else _why_not_part(state)
			_waits[who.who].erase(id)
			if why != "":
				_note("What a window handed over from \"%s\" for the save can't be used. %s" % [id, why])
			elif state != null and who.seat != "":
				_parts.get_or_add(who.seat, {})[id] = state.duplicate(true)
			if _waits[who.who].is_empty():
				_waits.erase(who.who)
			if _waits.is_empty():
				_finish()
			return {"ok": true} if why == "" else _no("wrong", why)
	return _no("no_door", "This battle doesn't know that.")


func _why_not_part(state) -> String:
	if not state is Dictionary:
		return "It isn't a dictionary."
	var why: String = why_not.call(state) if why_not.is_valid() else ""
	if why == "" and JSON.stringify(state).to_utf8_buffer().size() > MOST_PART:
		why = "It is too large, at most %d bytes for each window." % MOST_PART
	return why


# In a window: the battle makes a save.
func _hand_over(save) -> void:
	for id in _ids:
		var one = _mod(id)
		var state = one.window_save() if one != null and one.has_method("window_save") else null
		if state != null:
			var why := _why_not_part(state)
			if why != "":
				_note("What \"%s\" wanted to keep from this window can't be saved. %s" % [id, why])
				state = null
		window.ask(OURS + ".part", {"save": save, "mod": id, "state": state})


# --- What comes in ------------------------------------------------------------------------------------

func _asked(who: Dictionary, what: String, with: Dictionary, ticket: Dictionary) -> Variant:
	var id := _id_in(what)
	var verb := _last_in(what)
	var one = _mod(id)
	if one == null or not one.has_method("asked") or what != _name(id, verb):
		return _no("no_door", "Nobody here answers this.")
	var state := {"now": true, "said": null}
	_open.append([id, ticket])
	_let_answer(one, [who, verb, with, ticket], ticket, state)
	state.now = false
	if state.said != null:
		_open = _open.filter(func(x): return x[1] != ticket)
	return state.said


# A mod may wait in there. Then its answer goes out when it is through.
func _let_answer(one: Object, with: Array, ticket: Dictionary, state: Dictionary) -> void:
	var said = await one.callv("asked", with)
	if said != null and not (said is Dictionary and said.get("ok") is bool):
		_note("A mod gave something that isn't an answer to \"%s\"." % with[1])
		said = _no("no", "This doesn't work.")
	if state.now:
		state.said = said
	elif said != null:
		answer(ticket, said)


func _board_changed(name: String, keys: Array) -> void:
	if _wants.has(name):
		_tell_mod(_wants[name], "board_changed", [_last_in(name), keys])


func _heard(what: String, with: Dictionary) -> void:
	if what == OURS + ".save":
		_hand_over(with.get("save"))
	elif what.get_slice(".", 0) == PART:
		_tell_mod(_id_in(what), "heard", [_last_in(what), with])


func _tell_mod(id: String, what: String, with: Array) -> void:
	var one = _mod(id)
	if one != null and one.has_method(what):
		one.callv(what, with)


## Its object, if it is one of this scenario's and takes part.
func _mod(id: String) -> Object:
	var one = object_of.call(id) if id in _ids and object_of.is_valid() else null
	return one if is_instance_valid(one) else null


func _answer(ticket: Dictionary, said: Dictionary) -> void:
	if battle != null:
		battle.answer(ticket, said)


# "" if it isn't one that can be used.
func _name(id: String, what: String) -> String:
	var name := "%s.%s.%s" % [PART, id, what]
	return name if id in _ids and what.is_valid_ascii_identifier() and name.length() <= MOST_NAME else ""


# The id of a mod may have dots in it, what stands behind it can't.
static func _id_in(name: String) -> String:
	return name.substr(PART.length() + 1, maxi(name.rfind(".") - PART.length() - 1, 0))


static func _last_in(name: String) -> String:
	return name.substr(name.rfind(".") + 1)


static func _no(code: String, why: String) -> Dictionary:
	return {"ok": false, "code": code, "why": why}


func _note(text: String) -> void:
	if log_line.is_valid():
		log_line.call(text)
