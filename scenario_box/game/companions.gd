extends RefCounted
## Other mods that play along in a scenario. A scenario names them under `with_mods` and hands each its own data, which the Box doesn't
## read. A mod finds this door by DefiladeSE's events and joins with an object of its own (docs/companions.md, "For mods").
## What it hands over for a save goes into ours, and it gets it back before the battle goes on.
##
## A companion is somebody else's code. It can be gone at any time, and it may answer with anything.

signal closed                        # the Box is switched off or reloaded. A new door says HERE when it is back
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


func setup(battle_: Node) -> void:
	battle = battle_
	_saves = battle.saves
	_is_id = battle.load_part.call("format/reader.gd").is_mod_id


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


## Whether a battle of a scenario is there, also while it is still made ready.
func is_running() -> bool:
	return is_open() and battle._engine != null and not battle._adopted


# --- For the battle ----------------------------------------------------------------------------

## The men and vehicles of a battle that was loaded: whoever comes later gets a number that nobody has.
func know(units: Array) -> void:
	for one in units:
		_next = maxi(_next, int(one.get_meta(NUMBER, 0)) + 1)


## Why this scenario can't be played without somebody who isn't there, or "".
func why_missing(s: Dictionary) -> String:
	var gone: Array = wanted(s).keys().filter(func(id: String) -> bool: return not _is_there(_all.get(id)))
	return "" if gone.is_empty() else "It needs the mod \"%s\", which isn't there or is off." % str(gone[0])


## Everybody stands, and the clock hasn't begun. `states`: what each handed over for the save from which it goes on, or {}.
## Gives why it can't begin, or "".
func ready(s: Dictionary, about: Dictionary, states := {}) -> String:
	var mods := wanted(s)
	_in = {}
	for id in mods:
		var one = _all.get(id)
		if not _is_there(one):
			return why_missing(s)
		_in[id] = one
		var all := about.duplicate(true)
		all["data"] = mods[id].duplicate(true)
		all["saved"] = states.has(id)
		all["state"] = states[id].duplicate(true) if states.has(id) else {}
		var why = await _call(id, "battle_ready", [all])
		if why is String and why != "":
			return why.left(400)
	return ""


func step(clock: float, passed: float) -> void:
	for id in _in.keys():                # one of them may leave meanwhile
		_call(id, "battle_step", [clock, passed])


func ended(message: Dictionary) -> void:
	for id in _in.keys():
		_call(id, "battle_ended", [message.duplicate(true)])


## On every way out of a battle, once for each that heard of it, also for one that refused it.
func left() -> void:
	var were := _in
	_in = {}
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
