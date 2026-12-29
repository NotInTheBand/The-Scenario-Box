extends RefCounted
## The only file that knows Dismount, our mod with the window that shows who sits in a vehicle and lets men out one by one. The Box
## requires it (the user's decision, 29 December 2026), and a scenario says with `"dismount": true` that players have it there. Without
## that line the window and its key rest while the scenario runs. Outside of scenarios Dismount is left as the player has it.
##
## It is found by DefiladeSE's events and can come and go at any time (docs/for-mods.md in its repository). Without it everything works,
## and men get out by the game's own keys.

signal changed                       # it came, or it went

const ID := "dismount"
const PAGE := ""                     # its address on Nexus Mods without "https://www.", once it is out. Until then nobody is offered one
const CONNECT := "dismount_connect"
const HERE := "dismount_here"

var api
var _door: RefCounted
var _rests := false
var _may := Callable()


func setup(the_api) -> void:
	api = the_api
	api.on(HERE, func(found: Variant = null) -> void: _take(found))
	look()


## Its door, or null. Ask each time, never keep it.
func now() -> RefCounted:
	return _door if _door != null and _door.is_open() else null


## Asks for it unless it is there. Costs next to nothing.
func look() -> void:
	if now() != null:
		return
	var ask := {}
	api.emit(CONNECT, ask)               # heard at once, so the answer is in it now
	_take(ask)


## "" when it is there. Else "missing", "off" or "broken" (there, but it didn't start, or it is a copy that doesn't know us yet).
func trouble() -> String:
	look()
	if now() != null:
		return ""
	var one: Variant = _known()
	if one == null:
		return "missing"
	return "off" if one.get("status") == "disabled" else "broken"


## Which version there is, "" if nobody knows.
func version() -> String:
	var one: Variant = _known()
	var says: Variant = one.get("manifest") if one != null else null
	return str(says.get("version", "")).left(24) if says is Dictionary else ""


## How it is to be now. `rests`: no window, and its key does nothing. `may(unit) -> bool`: the vehicles and men that this player leads.
## Say it as often as you like, it only hears what is new. One that comes later hears it, too.
func keep(rests: bool, may := Callable()) -> void:
	if rests == _rests and may == _may:
		return
	_rests = rests
	_may = may
	_tell()


## As the player has it: no scenario runs, or the Box is switched off.
func let_go() -> void:
	keep(false)


func _tell() -> void:
	var door := now()
	if door == null:
		return
	if not _rests and not _may.is_valid():
		return door.leave(api.mod_id)
	door.rest(api.mod_id, _rests)
	door.only(api.mod_id, _may)


func _take(found: Variant) -> void:
	var door: Variant = found.get("door") if found is Dictionary else null
	if not door is RefCounted or door == _door or not ["is_open", "rest", "only", "leave"].all(door.has_method) or not door.has_signal("closed") or not door.is_open():
		return
	_door = door
	_door.closed.connect(_gone.bind(weakref(door)))
	_tell()
	changed.emit()


# After Reload Mods the new one may be there before the old one says that it is gone.
func _gone(which: WeakRef) -> void:
	if _door != null and which.get_ref() == _door:
		_door = null
		changed.emit()


func _known() -> Variant:
	var se = api.get_se()
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	var one: Variant = mods.get(ID) if mods is Dictionary else null
	return one if one is Dictionary else null
