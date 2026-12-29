extends RefCounted
## Gods Eye View at the battle's end of the way (online/joining.gd): puts its door and its two boards in, for windows that don't hold the
## battle. The desk (battle_desk.gd) checks each request and does it. Here is only what
## lies between their words and those of far.gd. Decides nothing itself.

const AGE := 200                     # milliseconds for which a picture of the battle is good, if nobody did anything
const ANEW := 1500                   # after once to twice as long, the entry of a group is made anew, also if nothing seems different

var _mode                            # gods_eye/mode.gd
var _desk
var _pieces: GDScript
var _going := -1                     # says right now that they leave by their own will
var _absent                          # absent.gd: how long somebody who dropped out is waited for
var _clock := 0.0                    # of the battle, at the last frame
var _way                             # way_battle.gd
var _shared := {}                    # the board "eye" as it was made last, and when
var _made := 0
var _is_old := true
var _entries := {}                   # group -> [what the mode said about it, whether the mission needs it, its entry, until when it is good]


func setup(mode, load_part: Callable) -> bool:
	_mode = mode
	_desk = mode.desk
	_pieces = load_part.call("gods_eye/pieces.gd")
	var parcel = load_part.call("send/parcel.gd")
	var absent = load_part.call("gods_eye/absent.gd")
	if _pieces == null or absent == null or parcel == null:
		return false
	_absent = absent.new()
	_absent.lost.connect(_lost)
	_desk.waits = _absent.waits
	_desk.clean = parcel.shown
	_desk.told.connect(_told)
	_desk.changed.connect(_changed)
	return true


func battle_begins(way, _scenario: Dictionary) -> void:
	_way = way
	_absent.begin()
	_shared = {}
	_entries = {}
	_clock = _mode.battle.time()
	way.left.connect(_left)
	way.went.connect(_went)
	way.came.connect(_absent.came)
	_desk.by_number = func(number: int): return way.wire.unit(number) if way.wire != null else null
	way.door("eye", _hear)
	way.put_board("eye", {"from": _board, "may": _desk.may, "every": 0.25})
	# Whoever loses the right to it still has to read why, so everybody may see this one. It holds only their own.
	way.put_board("eye.mine", {"from": _mine, "every": 0.5})


func battle_ends() -> void:
	_desk.all_out()
	_way.left.disconnect(_left)
	_way.went.disconnect(_went)
	_way.came.disconnect(_absent.came)
	_way = null


## In every frame.
func tick(_seconds: float) -> void:
	if _way == null:
		return
	var now: float = _mode.battle.time()
	_absent.tick(maxf(0.0, now - _clock))           # stands still in a pause, and goes back if the battle begins anew
	_clock = now


func _hear(who: Dictionary, what: String, with: Dictionary, ticket) -> Dictionary:
	return _in_their_words(what, _desk.door(who, what, with, ticket), who)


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


# The same for everybody who has the mode, and in a large battle it takes several milliseconds. So one is made for all of them,
# anew after each change: the way tells a window which of its requests are in what it gets.
func _board(who: Dictionary) -> Dictionary:
	var now := Time.get_ticks_msec()
	if _shared.is_empty() or _is_old or now - _made >= AGE:
		_shared = _cut(_desk.board(who))
		_is_old = false
		_made = now
	return _shared


# Most groups are as they were a moment ago, so their entries are used again. But not for ever: one man may have taken another's place.
func _cut(picture: Dictionary) -> Dictionary:
	var units = _mode.units
	var all: Dictionary = picture.groups
	var ids := {}
	var needed := []
	var new := {}
	var now := Time.get_ticks_msec()
	for n in all:
		var needs: bool = units.is_needed(n)
		if _entries.has(n) and _entries[n][3] > now and _entries[n][1] == needs and _entries[n][0] == all[n]:
			continue
		new[n] = all[n]
		ids[n] = units.things([n]).map(_way.wire.number_of)
		if needs:
			needed.append(n)
	picture.groups = new
	var out: Dictionary = _pieces.cut(picture, {"ids": ids, "needed": needed, "number_of": _number}.merged(_pieces.of_story(_mode.story)))
	var entries := {}
	for n in all:
		entries[n] = [all[n], n in needed, out["groups." + n], now + ANEW + randi() % ANEW] if new.has(n) else _entries[n]
		out["groups." + n] = entries[n][2]
	_entries = entries
	return out


func _mine(who: Dictionary) -> Dictionary:
	var mine: Dictionary = _desk.mine(who)
	var out := {"rights": mine.rights.merged({"alone": false}), "undo": {}, "redo": {}}
	out.rights["seat"] = _desk.seat_of(int(who.who))       # whose limits these are
	for which in ["undo", "redo"]:
		if int(mine.steps.get(which + "_step", 0)) > 0:
			out[which] = {"text": mine.steps[which], "step": mine.steps[which + "_step"]}
	if mine.has("limits"):                 # what is left of what the maker gave this role
		out.limits = mine.limits
	return out


func _told(who: int, message: Dictionary) -> void:
	if _way != null:
		_way.tell(who, "eye." + str(message.m), message)


func _left(who: int) -> void:
	_going = who


# Whoever only dropped out is waited for. The window beside the battle goes only with the battle, and by then there is nothing to give back.
func _went(who: int) -> void:
	if who == 0:
		return
	_absent.went(who, who == _going)
	_going = -1


func _lost(who: int) -> void:
	_desk.lost(who, "You were away for too long.")


func _changed() -> void:
	_is_old = true
	if _way != null:
		_way.look_soon("eye")
		_way.look_soon("eye.mine")
