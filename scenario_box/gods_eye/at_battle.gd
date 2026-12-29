extends RefCounted
## Gods Eye View at the battle's end of the way (online/joining.gd): puts its door and its two boards in, for windows that don't hold the
## battle. Each request goes through the gate (gate.gd) and then to the desk (battle_desk.gd), which does it. Here is only what
## lies between their words and those of far.gd. Decides nothing itself.

const TIMED := ["eye.act", "eye.undo", "eye.redo", "eye.take_back", "eye.fits", "eye.idle", "eye.why_not"]      # cost their sender some of the battle's time

var _mode                            # gods_eye/mode.gd
var _desk
var _gate
var _pieces: GDScript
var _absent                          # absent.gd: how long somebody who dropped out is waited for
var _clock := 0.0                    # of the battle, at the last frame
var _way                             # way_battle.gd


func setup(mode, load_part: Callable) -> bool:
	_mode = mode
	_desk = mode.desk
	_pieces = load_part.call("gods_eye/pieces.gd")
	var gate = load_part.call("gods_eye/gate.gd")
	var parcel = load_part.call("send/parcel.gd")
	var actions = load_part.call("gods_eye/actions.gd")
	var absent = load_part.call("gods_eye/absent.gd")
	if _pieces == null or gate == null or absent == null or parcel == null or actions == null:
		return false
	_gate = gate.new()
	_gate.setup(actions, parcel.shown, mode.battle.scenario)
	_absent = absent.new()
	_absent.lost.connect(_lost)
	if "waits" in _desk:
		_desk.waits = _absent.waits
	_desk.clean = parcel.shown
	_desk.told.connect(_told)
	_desk.changed.connect(_changed)
	return true


func battle_begins(way, _scenario: Dictionary) -> void:
	_way = way
	_gate.begin()
	_absent.begin()
	_clock = _mode.battle.time()
	way.went.connect(_absent.went)
	way.came.connect(_absent.came)
	_desk.by_number = func(number: int): return way.wire.unit(number) if way.wire != null else null
	way.door("eye", _hear)
	way.put_board("eye", {"from": _board, "may": _desk.may, "every": 0.25})
	# Whoever loses the right to it still has to read why, so everybody may see this one. It holds only their own.
	way.put_board("eye.mine", {"from": _mine, "every": 0.5})


func battle_ends() -> void:
	_desk.all_out()
	_way.went.disconnect(_absent.went)
	_way.came.disconnect(_absent.came)
	_way = null


## In every frame.
func tick(seconds: float) -> void:
	if _way == null:
		return
	_gate.tick(seconds)
	var now: float = _mode.battle.time()
	_absent.tick(now - _clock)           # stands still in a pause
	_clock = now


# Our own window is the leader's or isn't there, and pays nothing. Everybody else has a purse of the battle's time.
func _hear(who: Dictionary, what: String, with: Dictionary, _ticket) -> Dictionary:
	if who.own or not what in TIMED:
		return _in_their_words(what, _desk.door(who, what, with), who)
	var from := Time.get_ticks_usec()
	var said := {}
	if what == "eye.act":
		said = _gate.look(who, with.get("action"), _mode.rights.now(int(who.who)).may)
		if said.ok:
			said = _desk.door(who, what, {"action": said.action})
	elif not who.leader and _gate.left(int(who.who)) <= 0.0:
		said = {"ok": false, "code": "busy", "why": "The battle is still busy with what you asked for. Try again in a moment."}
	else:
		said = _desk.door(who, what, with)
	_gate.took(who, (Time.get_ticks_usec() - from) / 1e6)
	return _in_their_words(what, said, who)


func _in_their_words(what: String, said: Dictionary, who: Dictionary) -> Dictionary:
	if said.get("ok") != true:
		return said
	match what:
		"eye.in":
			return {"ok": true, "rights": _mine(who).rights}
		"eye.fits":
			return said.fits if said.fits.get("ok") == true else said.fits.merged({"code": "no"})
		"eye.idle":
			return said.idle.merged({"ok": true})
	if said.has("made"):
		said["made"] = said.made.map(_everywhere)
	return said


# A single man has another number in each window, so he is named by the one that the whole match has for him.
func _everywhere(n):
	return "@%d" % _number(n) if n is String and n.begins_with("#") else n


func _number(n: String) -> int:
	var one: Array = _mode.units.things([n])
	return _way.wire.number_of(one[0]) if _way != null and _way.wire != null and not one.is_empty() else 0


func _board(who: Dictionary) -> Dictionary:
	var picture: Dictionary = _desk.board(who)
	var units = _mode.units
	var ids := {}
	for n in picture.groups:
		ids[n] = units.things([n]).map(_way.wire.number_of)
	return _pieces.cut(picture, {"ids": ids, "needed": picture.groups.keys().filter(units.is_needed), "number_of": _number})


func _mine(who: Dictionary) -> Dictionary:
	var mine: Dictionary = _desk.mine(who)
	var out := {"rights": mine.rights.merged({"alone": false}), "undo": {}, "redo": {}}
	for which in ["undo", "redo"]:
		if int(mine.steps.get(which + "_step", 0)) > 0:
			out[which] = {"text": mine.steps[which], "step": mine.steps[which + "_step"]}
	return out


func _told(who: int, message: Dictionary) -> void:
	if _way != null:
		_way.tell(who, "eye." + str(message.m), message)


func _lost(who: int) -> void:
	_desk.lost(who, "You were away for too long.")


func _changed() -> void:
	if _way != null:
		_way.look_soon("eye")
		_way.look_soon("eye.mine")
