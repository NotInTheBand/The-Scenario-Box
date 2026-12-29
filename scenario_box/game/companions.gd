extends RefCounted
## Other mods that play along in a scenario. A scenario names them under `with_mods` and hands each its own data, which the Box doesn't
## read. A mod finds this door by DefiladeSE's events and joins with an object of its own (docs/companions.md, "For mods").
## What it hands over for a save goes into ours, and it gets it back before the battle goes on.
##
## A companion is somebody else's code. It can be gone at any time, and it may answer with anything.

signal closed                        # the Box is switched off or reloaded. A new door says HERE when it is back
signal wants_to_go(to: Dictionary)   # {"scenario", "carry", "windows"}: the battle ends, and this scenario begins with what is handed over
signal _gathered
signal wants_save                    # a companion reached a point at which it wants the battle saved

const CONNECT := "scenario_box_connect"
const HERE := "scenario_box_here"
const SPEAKS := 1                    # the number of this interface. Raise it only if something stops working as before
const NUMBER := &"scenario_number"   # on a man or vehicle, saved along with him

var battle: Node
var log_line := Callable()
var _saves
var _is_id: Callable
var _all := {}                       # id of a mod -> its object
var _in := {}                        # those who heard that a battle is there -> their object
var _next := 1                       # the next number for a man
var _going := false                  # on the way to another scenario
var _ready_now := {}                 # id -> true: it has said yes to this battle, so it may talk with the other computers
var carrier                          # online/carrier.gd, while there can be a match
var way                              # mod_way.gd, while the way between windows and battle is on. Whoever sets it calls its `tick`


func setup(battle_: Node) -> void:
	battle = battle_
	_saves = battle.saves
	# The reader is large and comes later, so it is asked for when somebody joins.
	_is_id = func(id) -> bool: return battle.load_part.call("format/reader.gd").is_mod_id(id)


## From now on other mods find us, those that are there already and those that come later.
func open(api) -> void:
	api.on(CONNECT, _asked)
	api.emit(HERE, {"box": self, "version": SPEAKS})


func is_open() -> bool:
	return battle != null


## When the Box is taken out while the game runs on.
func close() -> void:
	left()
	_all = {}
	carrier = null                       # it knows us, too, and otherwise neither would ever go
	way = null
	battle = null
	closed.emit()


func _asked(ask: Variant = null) -> void:
	if ask is Dictionary and is_open():
		ask["box"] = self
		ask["version"] = SPEAKS


# --- For companions ----------------------------------------------------------------------------

## "" when it is in, otherwise why not. Whoever comes back after Reload Mods takes the place of the one before.
func join(id: String, companion: Object) -> String:
	if not is_open():
		return "This door is closed. Ask for the new one."
	if not is_instance_valid(companion):
		return "There is no object to join with."
	if not _is_id.call(id):
		return "\"%s\" isn't the id of a mod." % id.left(60)
	if _is_there(_all.get(id)) and not is_same(_all[id], companion):
		return "Somebody else has joined as \"%s\" already." % id
	_all[id] = companion
	return ""


## When it is switched off. A battle that runs goes on without it, but can't be saved any more.
func leave(id: String) -> void:
	_all.erase(id)
	_ready_now.erase(id)
	if _in.erase(id):
		_note("\"%s\" is gone, and this scenario needs it." % id)


## The men and vehicles of a group that are still able, in the order of their numbers. That order is the same after loading.
func men(group: String) -> Array:
	if not is_running() or not battle._groups.has(group):
		return []
	var all: Array = battle.field.able(battle._units(group))
	for one in all:
		number(one)
	all.sort_custom(func(a, b) -> bool: return a.get_meta(NUMBER) < b.get_meta(NUMBER))
	return all


## The man who is this person of the story, or null.
func person(name_: String) -> Object:
	var man = battle._people.get(name_) if is_running() else null
	return man if is_instance_valid(man) else null


## A number that a man or vehicle keeps, also in a saved battle. Where only notes are saved, everybody is new.
func number(one) -> int:
	if not is_instance_valid(one):
		return 0
	if not one.has_meta(NUMBER):
		one.set_meta(NUMBER, _next)
		_next += 1
	return int(one.get_meta(NUMBER))


func time() -> float:
	return battle.time() if is_open() else 0.0


func may_save() -> bool:
	return is_open() and battle.may_save()


## Saves as if the player had pressed the button. The answer stands on the player's screen. False if one can't save now.
func save() -> bool:
	if not may_save():
		return false
	wants_save.emit()
	return true


## In the battle: ends it and begins another scenario of the same pack, with everybody in the role they have. `carry` is what this mod
## finds in `about.carried` over there. "" or why not. The battle goes on for a moment, two seconds at most, until every window has
## handed over its part.
func travel(id: String, scenario: String, carry := {}) -> String:
	if not is_running() or not can_talk(id):
		return "No battle is running in which \"%s\" plays along." % id.left(60)
	if _going:
		return "The way to another map has begun already."
	var why: String = battle.why_not_to(scenario, carry)
	if why == "":
		why = _saves.why_not_plain(carry)
	if why == "":
		_going = true
		_go({"scenario": scenario, "carry": {id: carry.duplicate(true)}})
	return why


func _go(to: Dictionary) -> void:
	var from := _in
	to["windows"] = await window_parts()
	while is_open() and battle.get("_saving") == true and is_same(from, _in):
		await battle.get_tree().process_frame
	if is_open() and is_same(from, _in) and _going:       # the battle may have ended meanwhile
		wants_to_go.emit(to)


## Whether a battle of a scenario is there, also while it is still made ready.
func is_running() -> bool:
	return is_open() and battle._engine != null and not battle._adopted


## To the same mod on another computer of the match. `who`: 0 is the host, the others have the numbers from `joined`. `sure`: it
## arrives, and in order. False: nobody is there, or it is too large or too much for now.
func send(id: String, who: int, bytes: PackedByteArray, sure := true) -> bool:
	return is_open() and carrier != null and _ready_now.has(id) and carrier.send(id, who, bytes, sure)


## Doesn't talk with them any more in this match: another version, say. They stay in the battle.
func drop(id: String, who: int) -> void:
	if is_open() and carrier != null and _ready_now.has(id):
		carrier.drop(id, who)


## In a match: the number that a man or vehicle has on every computer in it, also a guest's. 0 if it has none.
func match_number(one) -> int:
	return carrier.wire.number_of(one) if is_open() and carrier != null else 0


## The man or vehicle with this number, or null. On a guest's computer he can come a moment later than his number.
func by_match_number(number_: int) -> Object:
	return carrier.wire.unit(number_) if is_open() and carrier != null else null


## Those with whom a mod can talk now: [{"who", "seat", "name"}]. The names are for the screen only.
func players(id: String) -> Array:
	return carrier.players(id) if is_open() and carrier != null else []


## In a match, on every computer: the roles that somebody has now, our own too -> what the screen may call them. {} alone.
func names() -> Dictionary:
	return carrier.names.call() if is_open() and carrier != null and carrier.names.is_valid() else {}


# --- For companions: between a window and the battle -------------------------------------------
# The window is where somebody sees and presses, the battle is where it is decided. They may be one program, two, or two computers, and
# a mod doesn't have to know. Its part in a window asks, its part in the battle answers and shows things on boards.

## Whether requests and boards can be used in this battle.
func has_way() -> bool:
	return is_open() and way != null and way.has_an_end()


## In a window: asks the mod's `asked(who, verb, with, ticket)` where the battle is. `done(answer)` comes exactly once, never at once.
func ask(id: String, verb: String, with := {}, done := Callable()) -> void:
	if has_way():
		way.ask(id, verb, with, done)
	elif done.is_valid():
		done.call_deferred({"ok": false, "code": "no_door", "why": "Requests can't be used in this battle."})


## In a window: keeps this board up to date here, or no longer.
func want(id: String, board_: String, on := true) -> void:
	if has_way():
		way.want(id, board_, on)


## In a window: what lies on the board, as last heard. {} if there is nothing.
func board(id: String, board_: String) -> Dictionary:
	return way.board(id, board_) if has_way() else {}


## In the battle: a board of this mod. `about`: "from": (who) -> {key: {field: value}}, "may": (who) -> bool, "every": seconds.
func put_board(id: String, board_: String, about: Dictionary) -> bool:
	return has_way() and way.put_board(id, board_, about)


## In the battle: something on the board has changed.
func look_soon(id: String, board_: String) -> void:
	if has_way():
		way.look_soon(id, board_)


## In the battle: something happened once. `to`: a number from `who`, {"seat": ...}, {"side": ...} or "everyone". They hear `heard(what, with)`.
func tell_all(id: String, to, what: String, with := {}) -> void:
	if has_way():
		way.tell(id, to, what, with)


## In the battle: for an `asked` that gave null.
func answer(ticket: Dictionary, said: Dictionary) -> void:
	if has_way():
		way.answer(ticket, said)


# --- For the battle ----------------------------------------------------------------------------

## The mod that keeps this scenario in one program, or "": it hasn't said that its part in the battle does without a window.
func who_needs_one_program(s: Dictionary) -> String:
	for id in wanted(s):
		var one = _all.get(id)
		if not _is_there(one) or not one.has_method("can_be_apart") or not is_same(one.can_be_apart(), true):
			return id
	return ""


## What each window's part of a mod keeps, role -> {id: state}. Waits for them, two seconds at most.
func window_parts() -> Dictionary:
	if not has_way():
		return {}
	var got := []
	way.gather(func(parts: Dictionary) -> void:
		got.append(parts)
		_gathered.emit())
	while got.is_empty():
		await _gathered
	return got[0]


# What this window had kept for the save from which the battle goes on.
func _give_back() -> void:
	if not has_way() or _ready_now.is_empty():
		return
	var asked_in := _in
	way.fetch(func(parts: Dictionary) -> void:
		if is_same(asked_in, _in):           # still the same battle
			for id in parts:
				if can_talk(id):
					_call(id, "window_back", [parts[id]]))


## The men and vehicles of a battle that was loaded: whoever comes later gets a number that nobody has.
func know(units: Array) -> void:
	for one in units:
		_next = maxi(_next, int(one.get_meta(NUMBER, 0)) + 1)


## Why this scenario can't be played without somebody who isn't there, or "".
func why_missing(s: Dictionary) -> String:
	var gone: Array = wanted(s).keys().filter(func(id: String) -> bool: return not _is_there(_all.get(id)))
	return "" if gone.is_empty() else "It needs the mod \"%s\", which isn't there or is off." % str(gone[0])


## Everybody stands, and the clock hasn't begun. `states`: what each handed over for the save from which it goes on, or {}.
## `parts`: what their windows had kept (`window_parts`). Gives why it can't begin, or "".
func ready(s: Dictionary, about: Dictionary, states := {}, parts := {}) -> String:
	var mods := wanted(s)
	_in = {}
	_ready_now = {}
	if way != null:
		way.begin(mods.keys(), parts)
	var mine := _in                      # another one belongs to a later battle, also if the mods are the same
	for id in mods:
		var one = _all.get(id)
		if not _is_there(one):
			return why_missing(s)
		_in[id] = one
		var all := about.duplicate(true)
		all["data"] = mods[id].duplicate(true)
		all["saved"] = states.has(id)
		all["state"] = states[id].duplicate(true) if states.has(id) else {}
		all["carried"] = about.get("carried", {}).get(id, {}).duplicate(true)
		var why = await _call(id, "battle_ready", [all])
		if not is_same(_in, mine):           # over, or begun anew, while it was at it
			return ""
		if why is String and why != "":
			return why.left(400)
		if is_same(_in.get(id), one):
			_ready_now[id] = true
	_give_back()
	return ""


## In somebody else's battle: the story runs there, and here is only the screen. Gives a sentence for each that isn't part of it.
func guest_ready(s: Dictionary, about: Dictionary) -> Array:
	var out := []
	var mods := wanted(s)
	left()
	if way != null:
		way.begin(mods.keys())
	for id in mods:
		var one = _all.get(id)
		if not _is_there(one):
			out.append("This scenario plays with the mod \"%s\", which isn't there or is off. You won't see what it adds." % id)
		elif one.has_method("guest_ready"):
			_in[id] = one
	var mine := _in                      # as in `ready`
	for id in _in.keys():
		var one = _in.get(id)
		var all := about.duplicate(true)
		all["data"] = mods[id].duplicate(true)
		var why = await _call(id, "guest_ready", [all])
		if not is_same(_in, mine) or not is_same(_in.get(id), one):    # out of the match meanwhile, or in the next battle
			return []
		if why is String and why != "":
			out.append(why.left(400))
		else:
			_ready_now[id] = true
	_give_back()
	return out


## Whether it is here and has said yes to this battle.
func can_talk(id: String) -> bool:
	return _ready_now.has(id) and _is_there(_in.get(id))


## The object of a mod that takes part in this battle, or null. For `object_of` in mod_way.gd.
func taking_part(id: String) -> Object:
	return _in[id] if can_talk(id) else null


## From the other computers: `joined`, `came` or `gone`.
func tell(id: String, what: String, with: Array) -> void:
	if can_talk(id):
		_call(id, what, with)


func step(clock: float, passed: float) -> void:
	for id in _in.keys():                # one of them may leave meanwhile
		_call(id, "battle_step", [clock, passed])


func ended(message: Dictionary) -> void:
	for id in _in.keys():
		_call(id, "battle_ended", [message.duplicate(true)])


## On every way out of a battle, once for each that heard of it, also for one that refused it.
func left() -> void:
	if carrier != null and not _ready_now.is_empty():
		carrier.end()                    # so that they hear `gone` before it is over
	if way != null:
		way.end()
	_going = false
	var were := _in
	_in = {}
	_ready_now = {}
	_next = 1
	for id in were:
		if _is_there(were[id]) and were[id].has_method("battle_left"):
			were[id].battle_left()


## What everybody hands over: {"states": {id: state}, "why": ""}. With a `why` nothing may be saved.
func states(s: Dictionary) -> Dictionary:
	var out := {}
	for id in wanted(s):
		if not _in.has(id) or not _is_there(_in[id]):
			return {"states": {}, "why": "The mod \"%s\" isn't running any more, and a save needs it." % id}
		if not _in[id].has_method("save"):       # it has nothing to remember
			continue
		var state = _in[id].save()
		var why := "It gave nothing." if not state is Dictionary else str(_saves.why_not_plain(state))
		if why != "":
			_note("What \"%s\" handed over for the save can't be used. %s" % [id, why])
			return {"states": {}, "why": "The mod \"%s\" couldn't hand over what belongs into the save. %s" % [id, why]}
		out[id] = state.duplicate(true)
	return {"states": out, "why": ""}


## The mods of a scenario that has been checked: id -> data.
static func wanted(s: Dictionary) -> Dictionary:
	return s.get("with_mods", {})


func _call(id: String, what: String, with: Array) -> Variant:
	var one = _in.get(id)
	return await one.callv(what, with) if _is_there(one) and one.has_method(what) else null


static func _is_there(one: Variant) -> bool:
	return is_instance_valid(one)


func _note(text: String) -> void:
	if log_line.is_valid():
		log_line.call(text)
