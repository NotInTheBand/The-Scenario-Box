extends RefCounted
## Somebody with Gods Eye View has dropped out of the match. What they led waits for them for a moment, and then it goes back.
## Not switched on yet: docs/gods-eye-requests.md, "Somebody drops out".
##
## It counts battle time, so nothing goes back while the battle is paused. Whoever drops out again and again doesn't get a new
## wait each time: what they were away for is only forgotten slowly, or a bad line could hold on to men that nobody leads.

const WAIT := 15.0           # seconds of battle that somebody may be away
const FORGETS := 0.25        # so much of it is forgotten for each second that they are here again

signal lost(who: int)        # not coming back in time, or left: desk.lost(who, ...)

var _away := {}              # who -> seconds away
var _gone := {}              # who is away now, and hasn't been given up


## A new battle, or one that goes on from a save.
func begin() -> void:
	_away = {}
	_gone = {}


## The connection of somebody is gone. `left`: they went by themselves or were removed, so nobody waits for them.
func went(who: int, left := false) -> void:
	if left:
		_gone.erase(who)
		_away.erase(who)
		lost.emit(who)
	elif not _gone.has(who):
		_gone[who] = true


## They are here again. Whether they may still have the mode is asked anew elsewhere.
func came(who: int) -> void:
	_gone.erase(who)


## Whether what they led still waits for them.
func waits(who: int) -> bool:
	return _gone.has(who)


## `seconds` of battle, 0 in a pause.
func tick(seconds: float) -> void:
	if not seconds > 0.0:
		return
	var late := []
	for who in _gone:
		_away[who] = _away.get(who, 0.0) + seconds
		if _away[who] >= WAIT:
			late.append(who)
	for who in _away.keys():
		if not _gone.has(who):
			_away[who] -= seconds * FORGETS
			if _away[who] <= 0.0:
				_away.erase(who)
	for who in late:             # whoever hears it may call us again
		if _gone.erase(who):
			_away[who] = WAIT
			lost.emit(who)
