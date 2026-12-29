extends RefCounted
## Carries what mods that play along say to themselves on the other computers of a match (docs/companions.md, "Talking"). The host
## talks with each guest, guests never with each other. Knows neither the game nor Steam, and reads nothing of what it carries:
## it checks who sent it, how large it is and how much comes.
##
## The first three bytes are ours: what it is, the place of the mod in the scenario's list, which is the same everywhere, and a number
## that the guest makes for each time its mod begins. So nothing from before is taken for something new.

const DATA := 0
const HELLO := 1                     # a guest: this mod is here and ready
const WELCOME := 2                   # the host: so is mine
const GONE := 3                      # not any more
const SURE := 128                    # on DATA: it was sent so that it arrives

const FROM_HOST := 64 * 1024         # bytes in one message
const FROM_GUEST := 8 * 1024
const RATE := 32.0 * 1024            # bytes in a second for each player, all mods together
const BESIDE := 10.0                  # times as much to the other program on the same PC, where no connection is short of room
const AT_HAND := 256.0 * 1024        # and as many more after a quiet time
const PACKETS := 200.0               # messages in a second for each player
const PACKETS_AT_HAND := 1000.0
const EXTRA := 2.0                   # whoever hears allows this much more, because packets arrive in heaps
const AGAIN := 2.0                   # seconds until a guest asks again
const MOST_WAITING := 4000           # messages of one player from one moment to the next

var wire                             # game/wire.gd
var spent := Callable()              # (peer, bytes): hears how much goes to a player, for the limit of all of ours (way_battle.gd)
var mods                             # game/companions.gd
var present: Callable                # () -> {Steam number: seat}, who is in the battle, on the host
var name_of: Callable                # (Steam number) -> name
var names := Callable()              # () -> {seat: name}, everybody in the match
var log_line := Callable()

var _on := false
var _wide := 1.0
var _guest := false
var _ids := []                       # the mods of the scenario, in order
var _lines := {}                     # peer -> {"who", "id", "seat", "out", "in", "sends", "packets", "wants": {place: number}, "open": {place: number}, "shut": {place: true}, "turn": {place: number}}
var _next := 1                       # the next `who`. Somebody who comes back gets a new one
var _turn := randi() % 256           # goes on for ever, so that both sides notice when the other one begins anew
var _waiting := []                   # [peer, bytes]
var _heap := {}                      # peer -> how many of these
var _ask := 0.0
var _why := ""                       # why it can't be used, said once


## `wanted`: the ids of the mods of the scenario. `beside`: this only talks with the other program on the same PC. Both ends have to
## say so, because each counts for itself.
func begin(wanted: Array, guest: bool, beside := false) -> void:
	end()
	_wide = BESIDE if beside else 1.0
	_ids = wanted.duplicate()
	_ids.sort()
	_guest = guest
	_on = not _ids.is_empty()


## Those who are still connected hear that the others are gone, if they are still in the battle.
func end() -> void:
	if not _on:
		return
	for peer in _lines.keys():
		_lose(peer)
	if not _on:                          # one of the mods ended it when it heard that
		return
	_on = false
	_lines = {}
	_next = 1
	_waiting = []
	_heap = {}
	_ask = 0.0
	_why = ""
	wire.close()


func tick(seconds: float) -> void:
	if not _on:
		return
	if not wire.is_open():
		for peer in _lines.keys():
			_lose(peer)
		var why: String = wire.open(_came)
		if why != "":
			if why != _why and why != "There is no match.":
				_note("Mods that play along can't talk with the other players. " + why)
			_why = why
			return
	_who_is_there()
	for l in _lines.values():
		l.out = minf(l.out + RATE * _wide * seconds, _at_hand())
		l["in"] = minf(l["in"] + RATE * _wide * EXTRA * seconds, _at_hand() * EXTRA)
		l.sends = minf(l.sends + PACKETS * seconds, PACKETS_AT_HAND)
		l.packets = minf(l.packets + PACKETS * EXTRA * seconds, PACKETS_AT_HAND * EXTRA)
	var now := _waiting
	_waiting = []
	_heap = {}
	for one in now:
		if not _on:                      # one of the mods left the match
			return
		_read(one[0], one[1])
	if not _on:
		return
	_ask -= seconds
	var ask := _guest and _ask <= 0.0
	if ask:
		_ask = AGAIN
	for peer in _lines.keys():
		for i in _ids.size():
			if not _lines.has(peer):
				break
			var here: bool = mods.can_talk(_ids[i])
			if _lines[peer].open.has(i):
				if not here:
					_shut(peer, i, true)
			elif here and _guest and ask and not _lines[peer].shut.has(i):
				_tell(peer, HELLO, i, _my_turn(_lines[peer], i))
			elif here and not _guest and _lines[peer].wants.has(i):
				var n: int = _lines[peer].wants[i]
				_tell(peer, WELCOME, i, n)
				_open(peer, i, n)


## From a mod. False: nobody is there, or it is too large or too much for now.
func send(id: String, who: int, bytes: PackedByteArray, sure: bool) -> bool:
	var i := _ids.find(id)
	if not _on or i < 0 or bytes.is_empty() or bytes.size() > (FROM_GUEST if _guest else FROM_HOST):
		return false
	for peer in _lines:
		var l: Dictionary = _lines[peer]
		if l.who == who and l.open.has(i):
			if l.out < bytes.size() or l.sends < 1.0 or not wire.peers().has(peer):
				return false
			l.out -= bytes.size()
			l.sends -= 1.0
			wire.send(peer, PackedByteArray([DATA | (SURE if sure else 0), i, l.open[i]]) + bytes, sure)
			if spent.is_valid():
				spent.call(peer, bytes.size() + 3)
			return true
	return false


## From a mod: it doesn't want to talk with them any more in this match. They stay in the battle.
func drop(id: String, who: int) -> void:
	var i := _ids.find(id)
	for peer in _lines.keys():
		if i >= 0 and _lines[peer].who == who:
			_lines[peer].shut[i] = true
			_shut(peer, i, true)
			return


## Those with whom this mod can talk now: [{"who", "seat", "name"}].
func players(id: String) -> Array:
	var i := _ids.find(id)
	return _lines.values().filter(func(l): return l.open.has(i)).map(func(l): return {"who": l.who, "seat": l.seat, "name": name_of.call(l.id)})


# ------------------------------------------------------------------------------------------------

func _who_is_there() -> void:
	var here: Dictionary = wire.peers()
	var seats: Dictionary = {} if _guest else present.call()
	for peer in _lines.keys():
		if _lines.has(peer) and (not here.has(peer) or _lines[peer].id != here[peer] or not _guest and seats.get(here[peer]) != _lines[peer].seat):
			_lose(peer)
	for peer in here:
		if not _lines.has(peer) and (_guest or seats.has(here[peer])):
			var who := 0
			if not _guest:
				who = _next
				_next += 1
			_lines[peer] = {"who": who, "id": here[peer], "seat": seats.get(here[peer], ""), "out": _at_hand(), "in": _at_hand() * EXTRA, "sends": PACKETS_AT_HAND, "packets": PACKETS_AT_HAND * EXTRA,
				"wants": {}, "open": {}, "shut": {}, "turn": {}}


func _at_hand() -> float:
	return maxf(AT_HAND, RATE * _wide)


# In the middle of the game's own work. So it is only put down here, and read with the next tick.
func _came(peer: int, bytes: PackedByteArray) -> void:
	if bytes.size() < 3 or bytes.size() > 3 + (FROM_HOST if _guest else FROM_GUEST) or _heap.get(peer, 0) >= MOST_WAITING:
		return
	_heap[peer] = _heap.get(peer, 0) + 1
	_waiting.append([peer, bytes])


func _read(peer: int, bytes: PackedByteArray) -> void:
	var i := bytes[1]
	var n := bytes[2]
	if not _lines.has(peer) or i >= _ids.size():
		return
	var l: Dictionary = _lines[peer]
	if l.shut.has(i):
		return
	if l["in"] < bytes.size() or l.packets < 1.0:
		# One that was to arrive for certain is missing now, so what follows would make no sense.
		if bytes[0] == DATA | SURE:
			_note("Somebody sent more to \"%s\" than allowed. It doesn't talk with them any more in this match." % _ids[i])
			l.shut[i] = true
			_shut(peer, i, true)
		return
	l["in"] -= bytes.size()
	l.packets -= 1.0
	match bytes[0]:
		DATA, DATA | SURE:
			if l.open.get(i) == n:
				mods.tell(_ids[i], "came", [l.who, bytes.slice(3)])
		HELLO:
			if not _guest:
				if l.open.get(i) == n:   # our answer is still on its way, or got lost with a connection
					_tell(peer, WELCOME, i, n)
					return
				if l.open.has(i):        # it begins anew over there
					_shut(peer, i, false)
				l.wants[i] = n
		WELCOME:
			if _guest and not l.open.has(i) and n == _my_turn(l, i) and mods.can_talk(_ids[i]):
				_open(peer, i, n)
		GONE:
			if l.wants.get(i) == n:
				l.wants.erase(i)
			if l.open.get(i) == n:
				_shut(peer, i, false)


func _my_turn(l: Dictionary, i: int) -> int:
	if not l.turn.has(i):
		_turn = (_turn + 1) % 256
		l.turn[i] = _turn
	return l.turn[i]


func _tell(peer: int, what: int, i: int, n: int) -> void:
	wire.send(peer, PackedByteArray([what, i, n]), true)


func _open(peer: int, i: int, n: int) -> void:
	var l: Dictionary = _lines[peer]
	l.wants.erase(i)
	l.open[i] = n
	mods.tell(_ids[i], "joined", [l.who, l.seat, name_of.call(l.id)])


func _shut(peer: int, i: int, say: bool) -> void:
	var l: Dictionary = _lines[peer]
	if not l.open.has(i):
		return
	var n: int = l.open[i]
	l.open.erase(i)
	l.turn.erase(i)
	_ask = 0.0
	if say:
		_tell(peer, GONE, i, n)
	if _on:
		mods.tell(_ids[i], "gone", [l.who])


func _lose(peer: int) -> void:
	var l: Dictionary = _lines[peer]
	_lines.erase(peer)
	for i in l.open:                     # they may still be there, with another role or without one
		if wire.peers().has(peer):
			_tell(peer, GONE, i, l.open[i])
		mods.tell(_ids[i], "gone", [l.who])


func _note(text: String) -> void:
	if log_line.is_valid():
		log_line.call(text)
