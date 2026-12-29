extends RefCounted
## A window's end of the way to the battle (docs/way.md). It asks, and gets exactly one answer to each request. What it wants to know
## lies on boards. Whether the battle is in this process, at the host or in a second process makes no difference to whoever uses it.
## Knows neither the game nor Steam.

const HOST := 1                      # whoever has the battle, as in game/wire.gd
const AGAIN := 1.0                   # seconds until it knocks again
const LATE := 5.0                    # an older request isn't done any more after the line broke
const GIVE_UP := 30.0                # seconds without a line after which nobody can say what became of a request
const LONG_WAIT := 1.5               # seconds after which a request counts as slow
const SHOWS := 15.0                  # seconds after which it is worth a note that the battle still doesn't know who we are
const REST := 1.0                    # seconds until something is tried again for which the battle was too busy
const MOST_OPEN := 64
const MOST_CARED := 64
const FROM_BATTLE := 512 * 1024      # bytes of one message
const MOST_TOGETHER := 4000
const MOST_KNOWN := 500

signal opened                        # the battle can be reached. The boards come anew
signal closed(why: String)           # it can't. "" while it tries again by itself
signal board_changed(board: String, keys: Array)
signal news(what: String, with: Dictionary)
signal hinted(what: String, with: Dictionary)

var line_script: GDScript            # way_line.gd
var wire                             # game/wire.gd or one like it, for a battle in another process
var show_seal := Callable()          # (seal): puts it where only this player can, and where the host reads it. Called when a battle in a second
                                     # program wants to know that this is really them, more than once if it takes a while
var log_line := Callable()
var clock := func() -> float: return Time.get_ticks_msec() / 1000.0

var _battle                          # way_battle.gd in this process, or null
var _on := false
var _line                            # null while there is none
var _fresh := 0                      # the number we knock with
var _knock := 0.0
var _heard := []                     # packets since the last tick
var _of := 0                         # the number of the battle, 0 before the first welcome
var _token := PackedByteArray()
var _secret := PackedByteArray()     # see `seal`
var _beside := false
var _asked := -1.0                   # since when the battle wants to know who we are. -1: it doesn't, -2: noted
var _count := 0
var _open := {}                      # n -> {"what", "with", "done", "age", "sent", "busy", "at"}. `sent`: its number on the line, 0 before that
var _sent := 0                       # counts those. Something that is tried again gets a new one, so the order stays
var _as := {}                        # n -> its number on the line, for `has_in`
var _done := 0                       # the last one on the line that was done
var _rest := 0.0                     # seconds until those that found the battle busy go again. All others wait behind them
var _soon := []                      # [done, answer]: answers that are ready
var _down := 0.0                     # seconds without a line
var _wants := {}
var _cares := {}                     # board -> keys
var _boards := {}
var _coming := {}                    # those that come anew after a break. The old ones stand until all of it is here
var _in := {}                        # board -> [last request that is in it, those before it that aren't]
var _shut := {}                      # boards that we may not see


func _init() -> void:
	_token.resize(8)
	_token.encode_u32(0, randi())
	_token.encode_u32(4, randi())


## Before a battle in a second program is started: a new secret, by which that program knows this window. It stays in here. What comes
## back is only its seal, for `beside` in way_battle.gd: whoever reads that on its way can't make the secret from it.
func seal() -> String:
	_secret = line_script.new_secret()
	return line_script.seal_of(_secret)


## `beside`: the battle is in the second program that got our seal. Nobody else is ever shown the secret.
## `battle`: way_battle.gd if it is in this process. Otherwise the wire leads there.
func begin(battle = null, beside := false) -> void:
	end()
	_beside = beside
	_asked = -1.0
	_battle = battle
	_on = true
	_knock = 0.0
	_down = 0.0


## Out of the battle. Whatever is still open is answered with "over", with the next tick.
func end() -> void:
	if not _on:
		return
	_on = false
	if _line != null and _battle != null:
		_battle.part_with(_line)
	elif _line != null and wire.is_open():
		wire.send(HOST, line_script.head(line_script.BYE, _line.number), true)
	if _battle == null and wire != null:
		wire.close()
	_battle = null
	_over("")


func is_on() -> bool:
	return _on


## Asks the battle for something. `done` gets the answer, exactly once and never before this function is through.
func ask(what: String, with := {}, done := Callable()) -> int:
	_count += 1
	var why := {}
	if not _on:
		why = _no("over", "There is no battle.")
	elif _open.size() >= MOST_OPEN:
		why = _no("busy", "Too much is still under way. Try it again in a moment.")
	elif not line_script.is_plain(with) or line_script.pack(with).size() > line_script.PIECE_BYTES * 15:
		why = _no("wrong", "This can't be sent: it isn't plain data, or too much of it.")
	if not why.is_empty():
		_soon.append([done, why])
		return _count
	_open[_count] = {"what": what, "with": with.duplicate(true), "done": done, "age": 0.0, "sent": 0, "busy": false, "at": clock.call()}
	if _line != null and _rest <= 0.0:
		_send(_count)
	return _count


## From now on this board is kept up to date here, or no longer.
func want(board: String, on := true) -> void:
	if on == _wants.has(board):
		return
	if on:
		_wants[board] = true
	else:
		_wants.erase(board)
		_cares.erase(board)
		_boards.erase(board)
		_coming.erase(board)
		_in.erase(board)
		_shut.erase(board)
	if _line != null:
		_line.put(line_script.FIRST, {"m": "want", "board": board, "on": on})


## Which entries of a board come first when the line is slow, instead of those from before. For a board that is wanted, 64 at most.
func care(board: String, keys: Array) -> void:
	var now := keys.filter(func(x): return x is String).slice(0, MOST_CARED)
	if not _wants.has(board) or _cares.get(board, []) == now:
		return
	_cares[board] = now
	if _line != null:
		_line.put(line_script.FIRST, {"m": "care", "board": board, "keys": now})


## Everything on it, as last heard, also while the line is broken and until all of it has come again. Only for reading.
func board(name: String) -> Dictionary:
	return _boards.get(name, {})


## Whether all of this board has come since the line stands. A large one comes in parts.
func has_board(name: String) -> bool:
	return _in.has(name)


## False once the battle has said that this window mustn't see it.
func may_see(board_: String) -> bool:
	return not _shut.has(board_)


## Whether what a request did is on this board already.
func has_in(board_: String, n: int) -> bool:
	if not _in.has(board_) or n > _count or _open.has(n) and _open[n].sent == 0:
		return false
	var as_: int = _as.get(n, 0)         # 0: it never went out, or long ago
	return as_ <= _in[board_][0] and not as_ in _in[board_][1]


func hint(what: String, with := {}) -> void:
	if _line != null:
		_line.hint({"m": "hint", "what": what, "with": with})


## "slow": something has been waiting for longer than usual.
func state() -> Dictionary:
	return {"open": _line != null, "delay": _line.delay if _line != null else 0.0, "waiting": _open.size(),
		"slow": _open.values().any(func(o): return o.age > LONG_WAIT) or _on and _line == null and _down > LONG_WAIT}


## Always, also while the battle is paused and after it.
func tick(seconds: float) -> void:
	var now := _soon
	_soon = []
	for x in now:
		_give(x[0], x[1])
	if not _on:
		return
	for n in _open:
		_open[n].age += seconds
	if _rest > 0.0:
		_rest -= seconds
		if _rest <= 0.0:
			_try_again()
	if _battle != null:
		_tick_near()
	else:
		_tick_far(seconds)
	if _on and _line == null:
		_down += seconds
		_give_up()


func _tick_near() -> void:
	if _line == null:
		_line = _battle.join(_token.hex_encode())
		if _line == null:
			return
		_opened(_battle.battle_number())
	var line = _line
	for message in line.handed():
		_hear(message)
		if not is_same(_line, line):
			return
	if not _battle.is_on():
		_over("The battle is over.")


func _tick_far(seconds: float) -> void:
	if not wire.is_open():
		_lost()
		_heard = []
		if wire.open(_came) != "":
			return
		_knock = 0.0
	if not wire.peers().has(HOST):
		_lost()
	var packets := _heard
	_heard = []
	for b in packets:
		_packet(b)
		if not _on:
			return
	if _line != null:
		_line.tick(seconds)
		if _line.broken != "":
			_note("The line to the battle broke and begins anew. " + _line.broken)
			_lost()
	elif wire.peers().has(HOST):
		_knock -= seconds
		if _knock <= 0.0:
			_knock = AGAIN
			if _fresh == 0:
				_fresh = randi() | 1
			var b: PackedByteArray = line_script.head(line_script.HELLO, _fresh, line_script.HEAD + 1)
			b[line_script.HEAD] = 1             # SPEAKS in way_battle.gd
			wire.send(HOST, b + _token + (_secret if _beside else PackedByteArray()), true)


# In the middle of the game's own work. So it is only put down here.
func _came(peer: int, b: PackedByteArray) -> void:
	if peer == HOST and b.size() >= line_script.HEAD and b.size() <= line_script.PIECE_HEAD + line_script.PIECE_BYTES and _heard.size() < MOST_TOGETHER:
		_heard.append(b)


func _packet(b: PackedByteArray) -> void:
	var number := b.decode_u32(1)
	if _line == null:
		if number != _fresh or _fresh == 0:
			return
		if b[0] == line_script.WELCOME and b.size() == line_script.HEAD + 4:
			_line = line_script.new()
			_line.number = number
			_line.send = func(bytes: PackedByteArray, sure: bool) -> void: wire.send(HOST, bytes, sure)
			_line.rate = 32.0 * 1024                # FROM_WINDOW_RATE in way_battle.gd
			_line.most = [FROM_BATTLE, FROM_BATTLE]
			_line.most_out = [64 * 1024, 0]
			_fresh = 0
			_asked = -1.0
			_opened(b.decode_u32(line_script.HEAD))
		elif b[0] == line_script.SHOW and b.size() == line_script.HEAD:
			if _asked == -1.0:
				_asked = clock.call()
			elif _asked >= 0.0 and clock.call() - _asked > SHOWS:
				_asked = -2.0
				_note("The host's battle still doesn't know that this window is yours, so nothing goes over the way: no Gods Eye View. It keeps trying.")
			if not show_seal.is_valid():
				return
			if not _beside:                          # one secret for each battle. It is shown from the next knock on
				_beside = true
				seal()
			show_seal.call(line_script.seal_of(_secret))
		elif b[0] == line_script.NO and b.size() == line_script.HEAD + 1:
			_note("The host's Scenario Box speaks another version (%d)." % b[line_script.HEAD])
			_over("The host has another version of The Scenario Box.")
		return
	if number != _line.number:
		return
	match b[0]:
		line_script.BYE:
			_over("The battle is over.")
		line_script.NO:
			_lost()
		_:
			var line = _line
			for x in line.hear(b):
				_hear(x[1])
				if not is_same(_line, line):
					return


# Requests go out again under their old numbers, so the battle knows which of them it has done.
func _opened(battle: int) -> void:
	if _of != 0 and _of != battle:           # another battle than the one they were for
		for n in _open.keys():
			if _open.has(n) and (_open[n].sent > 0 or _open[n].busy):
				_finish(n, _no("over", "The battle is over."))
	_of = battle
	_down = 0.0
	_coming = {}
	for board_ in _boards:
		_coming[board_] = {}
	_in = {}
	_shut = {}
	_line.put(line_script.FIRST, {"m": "here", "at": clock.call()})      # before anything can be late
	for board_ in _wants:
		_line.put(line_script.FIRST, {"m": "want", "board": board_, "on": true})
		if _cares.has(board_):
			_line.put(line_script.FIRST, {"m": "care", "board": board_, "keys": _cares[board_]})
	var before := _open.keys().filter(func(n): return _open[n].sent > 0)
	before.sort_custom(func(a, b): return _open[a].sent < _open[b].sent)
	for n in before:
		_send(n)
	_send_new()
	opened.emit()


func _send_new() -> void:
	if _line == null or _rest > 0.0:
		return
	for n in _open:
		if _open[n].sent == 0:
			_send(n)


# The battle was too busy for these and did nothing. They go again once, before all that was asked meanwhile. But an order must not
# come after a newer one, so whoever asked hears "busy" if a later one has gone through, or may have.
func _try_again() -> void:
	var last := _done
	for o in _open.values():
		last = maxi(last, o.sent)
	for n in _open.keys():
		if _open.has(n) and _open[n].busy:
			_open[n].busy = false
			if _open[n].was < last or _open[n].age > LATE:
				_finish(n, _open[n].said)
	_send_new()


func _hear_answer(on_line: int, said: Dictionary) -> void:
	for n in _open:
		var o: Dictionary = _open[n]
		if o.sent != on_line or on_line == 0:
			continue
		if said.ok:
			_done = maxi(_done, on_line)
		if said.get("code") == "busy" and not o.has("was"):
			o.merge({"was": on_line, "said": said})
			o.busy = true
			o.sent = 0
			if _rest <= 0.0:
				_rest = REST
		else:
			_finish(n, said)
		return


func _send(n: int) -> void:
	var o: Dictionary = _open[n]
	if o.sent == 0:
		_sent += 1
		o.sent = _sent
		_as[n] = _sent
		if _as.size() > MOST_KNOWN:
			_as.erase(_as.keys()[0])
	var got: int = o.sent                # the battle may forget its answers to all before this one
	for x in _open.values():
		if x.sent > 0:
			got = mini(got, x.sent)
	var message := {"m": "ask", "n": o.sent, "got": got, "what": o.what, "with": o.with, "at": o.at}
	if o.age > LATE:
		message["old"] = true
	_line.put(line_script.FIRST, message)


func _hear(message: Dictionary) -> void:
	match message.get("m"):
		"answer":
			var n := int(message.n) if message.get("n") is float or message.get("n") is int else 0
			var said = message.get("answer")
			if said is Dictionary and said.get("ok") is bool:
				for field in ["code", "why"]:    # whoever asked may count on these. The rest they look at themselves
					if said.has(field) and not said[field] is String or not said.ok and not said.has(field):
						said[field] = "no" if field == "code" else ""
				_hear_answer(n, said)
		"board":
			_hear_board(message)
		"news", "hint":
			if message.get("what") is String and message.get("with") is Dictionary:
				(news if message.m == "news" else hinted).emit(message.what, message.with)
		"bye":
			_over("The battle is over.")


func _hear_board(message: Dictionary) -> void:
	var name = message.get("board")
	if not name is String or not _wants.has(name):
		return
	var now: Dictionary = _coming[name] if _coming.has(name) else _boards.get_or_add(name, {})
	var keys := {}
	var out = message.get("out", [])
	for key in out if out is Array else []:
		now.erase(key)
		keys[key] = true
	var less = message.get("less", {})
	for key in less if less is Dictionary else {}:
		if now.get(key) is Dictionary and less[key] is Array:
			for f in less[key]:
				now[key].erase(f)
			keys[key] = true
	var set_ = message.get("set", {})
	for key in set_ if set_ is Dictionary else {}:
		if now.get(key) is Dictionary and set_[key] is Dictionary:
			now[key].merge(set_[key], true)
		else:
			now[key] = set_[key].duplicate() if set_[key] is Dictionary else set_[key]
		keys[key] = true
	var but = message.get("but", [])
	if message.get("n") is float or message.get("n") is int:       # otherwise more of it is still to come
		_in[name] = [int(message.n), but.map(func(x): return int(x) if x is float or x is int else 0) if but is Array else []]
	if message.get("may") is bool and not message.may:
		_shut[name] = true
	else:
		_shut.erase(name)
	if _coming.has(name):
		if not _in.has(name):
			return
		var old: Dictionary = _boards[name]
		_boards[name] = now
		_coming.erase(name)
		keys = {}
		for key in old:
			if not now.has(key) or typeof(now[key]) != typeof(old[key]) or now[key] != old[key]:
				keys[key] = true
		for key in now:
			if not old.has(key):
				keys[key] = true
	board_changed.emit(name, keys.keys())


# --- When something ends ---------------------------------------------------------------------------

# It tries again by itself. The boards stay as they were until then, so the screen needn't go empty.
func _lost() -> void:
	if _line == null:
		return
	_line = null
	_fresh = 0
	_knock = 0.0
	_down = 0.0
	closed.emit("")


func _give_up() -> void:
	for n in _open.keys():
		if not _open.has(n):
			continue
		if _open[n].sent == 0 and _open[n].age > LATE:
			_finish(n, _no("lost", "The battle can't be reached, so this wasn't done."))
		elif _down > GIVE_UP:
			_finish(n, _no("lost", "The connection broke. Look whether it was done."))


# No more battle. Whoever asked hears it with the next tick, because they may be in the middle of something now.
func _over(why: String) -> void:
	_on = false
	_line = null
	_fresh = 0
	_heard = []
	_of = 0
	_boards = {}
	_coming = {}
	_in = {}
	_shut = {}
	_rest = 0.0
	for n in _open:
		_soon.append([_open[n].done, _no("over", "The battle is over.")])
	_open = {}
	closed.emit(why if why != "" else "The battle is over.")


func _finish(n: int, said: Dictionary) -> void:
	var done: Callable = _open[n].done
	_open.erase(n)
	_give(done, said)


static func _give(done: Callable, said: Dictionary) -> void:
	if done.is_valid():                  # whoever asked may be gone
		done.call(said)


static func _no(code: String, why: String) -> Dictionary:
	return {"ok": false, "code": code, "why": why}


func _note(text: String) -> void:
	if log_line.is_valid():
		log_line.call(text)
