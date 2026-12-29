extends RefCounted
## The battle's end of the way between windows and battle (docs/way.md). Every window asks here, the host's own like a friend's or one
## beside a battle in a second process. Doors answer, boards show how things stand, news say what happened.
## It checks who asks, how large it is and how much comes, and that nothing is done twice. Whether somebody may do what they ask
## for is up to the door, each time. Knows neither the game nor Steam.

const SPEAKS := 1                    # both ends need the same
const HINTS := 40.0                  # in a second from one player
const MOST_OPEN := 64                # requests of one player without an answer
const MOST_RECORDS := 3              # windows of one player that are remembered
const NEW_LINE := 1.0                # seconds from one new line of a player to the next
const MOST_KEPT := 200               # answers that are kept in case the line breaks
const SILENT := 60.0                 # seconds after which a door that wanted to answer later has had its chance
const LATE := 5.0                    # a request that was longer on its way than others by this much isn't done any more
const FOR_ALL := 96.0 * 1024          # bytes in a second for all friends together, everything of ours
const FOR_ONE := 32.0 * 1024          # and for each at most. A match with one friend is short of line just the same
const SHOWS := 15.0                  # seconds after which somebody who doesn't show who they are is worth a note
const FORGET := 300.0                # seconds after which a window that went is forgotten
const LONG := 8000                   # microseconds for requests in one frame. The rest waits, and then people take turns
const FROM_WINDOW := 64 * 1024       # bytes of one request
const FROM_WINDOW_RATE := 32.0 * 1024
const MOST_WANTS := 32
const MOST_CARED := 64               # entries of a board that somebody may want first
const BOARD_PART := 6 * 1024         # bytes of a board in one message, roughly. More goes in several
const MOST_TOGETHER := 4000          # packets of one window from one frame to the next

signal came(who: int)                # a window is there
signal left(who: int)                # they went by their own will, so nobody has to wait for them. `went` follows
signal went(who: int)                # nobody can say more: without `left` before it the line broke, or their game did

var line_script: GDScript            # way_line.gd
var wire                             # game/wire.gd or one like it, null without a cable
var who_is: Callable                 # (id, own: bool) -> {"seat", "side", "name", "leader"}, or {} for somebody who isn't in the battle
                                     # With "seal" in it, only a window that knows the secret behind it is theirs: for a second program, which can't ask Steam
var beside := {}                     # for a battle in a second program: {"seal": what `seal` in way_window.gd gave, "who": () -> as `who_is`}. Only
                                     # the window that knows the secret behind the seal is that one, and there is one of them for a battle
var log_line := Callable()
var clock := func() -> float: return Time.get_ticks_msec() / 1000.0      # real time, because a battle can run slower or faster

var _on := false
var _battle := 0                     # another number for each battle
var _doors := {}                     # part -> Callable
var _ears := {}
var _boards := {}                    # name -> {"from", "may", "every"}
var _lines := {}                     # peer -> {"line", "key", "wants": {board: {"due", "sent", "n", "but", "may", "care", "round"}}}. Our own window has 0
var _known := {}                     # key -> {"who", "id", "own", "last", "open": {n: seconds}, "answers": {n: answer}, "one", "least", "away", "queue": [[order, n, what, with]]}
var _limits := {}                    # one -> {"hints", "wait", "left", "since", "turn", "late", "gone"}. For a player, however many windows or lines they begin
var _numbers := {}                   # id or key -> number of the person. The window in this process has 0
var _next := 1
var _waiting := []                   # [peer, bytes or message]
var _heap := {}
var _order := 0                      # counts the requests as they come in
var _turns := 0
var _beside_token := ""              # of the window beside this program, once it was there
var _asked_to_show := {}             # id -> since when
var _barred := {}                    # one -> true, for this battle
var _said := {}                      # what was logged already
var _why := ""


## `part`: "eye" gets every request that begins with "eye.". door(who, what, with, ticket) -> answer, or null if it answers later.
func door(part: String, does: Callable) -> void:
	_doors[part] = does


## The same for hints: ear(who, what, with).
func ear(part: String, does: Callable) -> void:
	_ears[part] = does


## `about`: "from": (who) -> {key: {field: value}}, "may": (who) -> bool, "every": seconds between two looks.
func put_board(name: String, about: Dictionary) -> void:
	_boards[name] = {"from": about.from, "may": about.get("may", Callable()), "every": float(about.get("every", 0.25))}


func take_board(name: String) -> void:
	_boards.erase(name)


func begin() -> void:
	end()
	_on = true
	_battle = randi()


## Everybody hears that it is over, and whatever is still under way is answered.
func end() -> void:
	if not _on:
		return
	_on = false
	for peer in _lines:
		_say_bye(peer)
	var gone := _lines.keys().map(func(p): return _known[_lines[p].key].who)
	_lines = {}
	_known = {}
	_limits = {}
	_numbers = {}
	_next = 1
	_waiting = []
	_heap = {}
	_order = 0
	_turns = 0
	_barred = {}
	_beside_token = ""
	_asked_to_show = {}
	_said = {}
	_why = ""
	if wire != null:
		wire.close()
	for who in gone:
		went.emit(who)


func is_on() -> bool:
	return _on


## The window in this process. Gives its end of the line, or null while there is no battle.
func join(token: String) -> RefCounted:
	if not _on:
		return null
	_lose(0)
	var here = line_script.new()
	var there = line_script.new()
	line_script.join(here, there)
	_know(0, token, true, 0)
	_lines[0] = {"line": here, "key": _key(0, token, true), "wants": {}}
	came.emit(_known[_lines[0].key].who)
	return there


## The window in this process has gone.
func part_with(line: RefCounted) -> void:
	if _lines.has(0) and _lines[0].line._near != null and _lines[0].line._near.get_ref() == line:
		_lose(0, true)


## The number of this battle, by which a window knows whether it is still the same.
func battle_number() -> int:
	return _battle


## Always, also while the battle is paused, and never in the middle of one of its steps.
func tick(seconds: float) -> void:
	if not _on:
		return
	_open_wire()
	_who_is_there(seconds)
	var friends := _lines.size() - (1 if _lines.has(0) else 0)
	for peer in _lines:
		if peer != 0:
			_lines[peer].line.rate = minf(FOR_ONE, FOR_ALL / friends)
			_lines[peer].line.waits(wire.waits(peer) if wire.has_method("waits") else -1.0, seconds)
		_lines[peer].line.tick(seconds)
		if peer == 0:
			for message in _lines[0].line.handed():
				_waiting.append([0, message])
	_read()
	_do_some()
	if _on:
		_show(seconds)
	for peer in _lines.keys():
		if _on and _lines.has(peer) and _lines[peer].line.broken != "":
			_break(peer)


# --- News, hints and answers ------------------------------------------------------------------------

## To somebody's number, {"seat": ...}, {"side": ...} or "everyone". What somebody who comes later has to know belongs on a board.
func tell(to, what: String, with := {}) -> void:
	for peer in _whom(to):
		if not _lines[peer].line.put(line_script.FIRST, {"m": "news", "what": what, "with": with}):
			_note("News \"%s\" couldn't be sent: no plain data, or too much." % what)


func hint(to, what: String, with := {}) -> void:
	for peer in _whom(to):
		if not _lines[peer].line.hint({"m": "hint", "what": what, "with": with}):
			_note("The hint \"%s\" couldn't be sent: no plain data, or too much." % what)


## For a door that gave null. Only the first answer counts, and none after the battle.
func answer(ticket: Dictionary, what: Dictionary) -> void:
	if ticket.get("battle") != _battle or not _on or not _known.has(ticket.key):
		return
	var k: Dictionary = _known[ticket.key]
	if not k.open.has(ticket.n):
		return
	k.open.erase(ticket.n)
	_reply(ticket.key, ticket.n, what)


## The person behind a number, as `who_is` knows them. 0: they aren't there, or it is the battle's own window.
func person(who: int) -> int:
	for peer in _lines:
		var k: Dictionary = _known[_lines[peer].key]
		if k.who == who:
			return k.id
	return 0


## And back. It stays the same for the whole battle, also while they are away. -1: they have never been in it.
func number_of(id: int) -> int:
	if id == 0 or not _on or not _numbers.has(id) and who_is.call(id, false).is_empty():
		return -1
	return _number(id)


## Something of ours went to a player by another way (carrier.gd), so that all of it together stays below one limit.
func spent(peer: int, bytes: int) -> void:
	if peer != 0 and _lines.has(peer):
		_lines[peer].line.spent(bytes)


## The window beside this program, if this is a second one: its number in the match, 0 while it isn't there.
func own_window() -> int:
	for peer in _lines:
		if _known[_lines[peer].key].beside:
			return peer
	return 0


## Everybody who is there: number -> who.
func windows() -> Dictionary:
	var out := {}
	for peer in _lines:
		var w := _who(_lines[peer].key)
		if not w.is_empty():
			out[w.who] = w
	return out


## Something has changed, so nobody waits for the usual time. `who`: only for this window.
func look_soon(board: String, who := -1) -> void:
	for peer in _lines:
		if _lines[peer].wants.has(board) and (who < 0 or _known[_lines[peer].key].who == who):
			_lines[peer].wants[board].due = 0.0


## How the line to a window is: {"delay", "waiting", "quiet"}, {} if it isn't there.
func line_of(who: int) -> Dictionary:
	for peer in _lines:
		if _known[_lines[peer].key].who == who:
			var l = _lines[peer].line
			return {"delay": l.delay, "waiting": l.waiting(), "quiet": l.quiet}
	return {}


func _whom(to) -> Array:
	return _lines.keys().filter(func(peer) -> bool:
		var w := _who(_lines[peer].key)
		return not w.is_empty() and (to is String and to == "everyone" or to is int and to == w.who or to is Dictionary and not to.is_empty() and to.get("seat", w.seat) == w.seat and to.get("side", w.side) == w.side))


# --- Who is there -----------------------------------------------------------------------------------

func _open_wire() -> void:
	if wire == null or wire.is_open():
		return
	for peer in _lines.keys():
		if peer != 0:
			_lose(peer)
	var why: String = wire.open(_came)
	if why != "" and why != _why and why != "There is no match.":
		_note("The other players' windows can't be reached. " + why)
	_why = why


func _who_is_there(seconds: float) -> void:
	var here: Dictionary = wire.peers() if wire != null and wire.is_open() else {}
	for peer in _lines.keys():
		var k: Dictionary = _known[_lines[peer].key]
		if peer != 0 and here.get(peer) != k.id or _is(k).is_empty():
			_lose(peer)
	for key in _known.keys():
		var k: Dictionary = _known[key]
		for n in k.open.keys():
			k.open[n] += seconds
			if k.open[n] > SILENT and not k.queue.any(func(x): return x[1] == n):
				k.open.erase(n)
				_note("A door never answered. The request was given up.")
				_reply(key, n, no("no", "The battle didn't answer. Look whether it was done."))
		k.away += seconds
		if k.away > FORGET:
			_known.erase(key)
	for peer in _lines:
		_known[_lines[peer].key].away = 0.0
	for l in _limits.values():
		l.hints = minf(l.hints + HINTS * seconds, HINTS)
		l.wait -= seconds
		l.gone = l.gone.map(func(x): return x + seconds).filter(func(x): return x < SILENT)
		l.since += seconds


# A window that comes back in the same battle is known by its token, as long as it is the same person.
func _key(id: int, token: String, own: bool, near := false) -> String:
	return "%s %d %s" % ["own" if own else "beside" if near else "far", id, token]


# `one`: whose limits count, _one() of their peer.
func _know(id: int, token: String, own: bool, one: int, near := false) -> void:
	var key := _key(id, token, own, near)
	if not _limits.has(one):
		_limits[one] = {"hints": HINTS, "wait": 0.0, "left": [], "since": 0.0, "turn": 0, "late": false, "gone": []}
	if _known.has(key):
		_known[key].one = one
		return
	var theirs := _known.keys().filter(func(x): return _known[x].one == one and not _lines.values().any(func(l): return l.key == x))
	theirs.sort_custom(func(a, b): return _known[a].away > _known[b].away)
	while theirs.size() >= MOST_RECORDS:
		var old: String = theirs.pop_front()      # what is still under way there goes on counting
		_limits[one].gone.append_array(_known[old].open.values())
		_known.erase(old)
	var person = id if id != 0 else key       # whoever starts the game anew keeps the number
	if own:
		_numbers[person] = 0
	_known[key] = {"who": _number(person), "id": id, "own": own, "beside": near, "last": 0, "open": {}, "answers": {}, "one": one, "least": INF, "away": 0.0, "queue": []}


func _number(person_) -> int:
	if not _numbers.has(person_):
		_numbers[person_] = _next
		_next += 1
	return _numbers[person_]


# Somebody without a number of their own, as in a match by address, is known by their connection. 0 is our own window.
static func _one(peer: int, id: int) -> int:
	return id if id != 0 else -peer


# As it is now, because a role can change. {}: not in the battle any more.
func _who(key: String) -> Dictionary:
	var k: Dictionary = _known[key]
	var is_ := _is(k)
	return {} if is_.is_empty() else {"who": k.who, "seat": str(is_.get("seat", "")), "side": str(is_.get("side", "")), "name": str(is_.get("name", "")), "leader": is_.get("leader", false) == true, "own": k.own}


func _is(k: Dictionary) -> Dictionary:
	return beside.who.call() if k.beside else who_is.call(k.id, k.own)


func _lose(peer: int, by_will := false) -> void:
	if not _lines.has(peer):
		return
	var k: Dictionary = _known[_lines[peer].key]
	var who: int = k.who
	if peer != 0:
		_limits[k.one].left = _lines[peer].line.left()
		_limits[k.one].since = 0.0
	by_will = by_will or _lines[peer].has("bye")
	_lines.erase(peer)
	if not _lines.values().any(func(l): return _known[l.key].who == who):
		if by_will:
			left.emit(who)
		went.emit(who)


# Both ends begin a new line then. Whoever sent what a window of ours never sends doesn't get another one in this battle.
func _break(peer: int) -> void:
	var l = _lines[peer].line
	if l.cheats:
		_barred[_known[_lines[peer].key].one] = true
		_note("A player's window sent something that ours never sends. It isn't heard any more in this battle. " + l.broken)
		_say_bye(peer)
	elif peer != 0 and wire.is_open():
		wire.send(peer, line_script.head(line_script.NO, l.number), true)
	_lose(peer)


func _say_bye(peer: int) -> void:
	if peer == 0:
		_lines[0].line.put(line_script.FIRST, {"m": "bye"})
	elif wire != null and wire.is_open():
		wire.send(peer, line_script.head(line_script.BYE, _lines[peer].line.number), true)


# --- What comes in ----------------------------------------------------------------------------------

# In the middle of the game's own work. So it is only put down here, and read with the next tick.
func _came(peer: int, bytes: PackedByteArray) -> void:
	if bytes.size() < line_script.HEAD or bytes.size() > line_script.PIECE_HEAD + line_script.PIECE_BYTES or _heap.get(peer, 0) >= MOST_TOGETHER:
		return
	_heap[peer] = _heap.get(peer, 0) + 1
	_waiting.append([peer, bytes])
	# They can be out of the match before this is read, and then it would look as if they had dropped out.
	if bytes[0] == line_script.BYE and _lines.has(peer) and bytes.decode_u32(1) == _lines[peer].line.number:
		_lines[peer]["bye"] = true


func _read() -> void:
	var now := _waiting
	_waiting = []
	_heap = {}
	for x in now:
		if x[0] == 0:
			_hear(0, x[1])
		else:
			_packet(x[0], x[1])
		if not _on:                          # a hint can end the battle, too
			return


# In the order in which they came. If there is more than one frame can do, whoever had their turn longest ago goes first, so
# that nobody holds up the others with a heap of requests.
func _do_some() -> void:
	var from := Time.get_ticks_usec()
	var behind := false
	for l in _limits.values():
		behind = behind or l.late
	while _on:
		var next := ""
		for key in _known:
			var k: Dictionary = _known[key]
			if not k.queue.is_empty() and (next == "" or [_limits[k.one].turn if behind else 0, k.queue[0][0]] < [_limits[_known[next].one].turn if behind else 0, _known[next].queue[0][0]]):
				next = key
		if next == "":
			break
		_turns += 1
		_limits[_known[next].one].turn = _turns
		var one: Array = _known[next].queue.pop_front()
		_do(next, one[1], one[2], one[3])
		if Time.get_ticks_usec() - from > LONG:
			break
	for l in _limits.values():
		l.late = false
	for k in _known.values():
		if not k.queue.is_empty():
			_limits[k.one].late = true


func _packet(peer: int, b: PackedByteArray) -> void:
	if b[0] == line_script.HELLO:
		return _hello(peer, b)
	if not _lines.has(peer):
		# Their line went while they didn't count as somebody in the battle. They hear it, or they would wait on it for ever.
		var here: Dictionary = wire.peers()
		if not b[0] in [line_script.BYE, line_script.NO] and here.has(peer) and not _barred.has(_one(peer, here[peer])) and (_beside_token != "" or not who_is.call(here[peer], false).is_empty()):
			wire.send(peer, line_script.head(line_script.NO, b.decode_u32(1)), true)
		return
	if b.decode_u32(1) != _lines[peer].line.number:
		return
	if b[0] == line_script.BYE:
		return _lose(peer, true)
	var l: Dictionary = _lines[peer]
	for x in l.line.hear(b):
		_hear(peer, x[1])
		if not _on or not _lines.has(peer) or not is_same(_lines[peer], l):
			return


# Whether this is the player's own window, which has this battle in a second program: it knows the secret. Once it was there, no other
# one gets in, whatever it knows. It may come back itself, also over a new connection.
func _is_beside(peer: int, token: String, secret: PackedByteArray, here: Dictionary) -> bool:
	if not beside.get("seal") is String or beside.seal == "" or line_script.seal_of(secret) != beside.seal:
		# It may be a friend who came back sooner than the list of people knows. They go on knocking and get in then.
		_note("Somebody knocked who isn't the player's own window and isn't on the list of this battle yet. They have to wait until they are.")
		return false
	if _beside_token != "" and _beside_token != token:
		_note("A second window tried to get into this battle. It was refused.")
		return false
	return not _lines.keys().any(func(p) -> bool: return p != peer and here.has(p) and _known[_lines[p].key].beside)


# HELLO: which version, a word that the window made up when it began, and the secret if it is the one beside this program.
func _hello(peer: int, b: PackedByteArray) -> void:
	var here: Dictionary = wire.peers()
	var near: bool = b.size() == line_script.HEAD + 9 + line_script.SECRET
	if b.size() != line_script.HEAD + 9 and not near or not here.has(peer) or _barred.has(_one(peer, here[peer])):
		return
	var number := b.decode_u32(1)
	if b[line_script.HEAD] != SPEAKS:
		var no: PackedByteArray = line_script.head(line_script.NO, number, line_script.HEAD + 1)
		no[line_script.HEAD] = SPEAKS
		return wire.send(peer, no, true)
	var id: int = here[peer]
	var token := b.slice(line_script.HEAD + 1, line_script.HEAD + 9).hex_encode()
	var they: Dictionary = who_is.call(id, false)
	if near and not they.get("seal") is String:
		if not _is_beside(peer, token, b.slice(line_script.HEAD + 9), here):
			return
		they = _is({"id": id, "own": false, "beside": true})
	elif they.get("seal") is String:             # a friend, or somebody who only says so
		if not near or they.seal == "" or line_script.seal_of(b.slice(line_script.HEAD + 9)) != they.seal:
			if clock.call() - _asked_to_show.get_or_add(id, clock.call()) > SHOWS:
				_note("Somebody in this match can't show that they are who they say. Their window gets nothing over the way: no Gods Eye View. Either their Scenario Box is another version, or the lobby didn't pass their mark on.")
			return wire.send(peer, line_script.head(line_script.SHOW, number), true)
		_asked_to_show.erase(id)
		near = false
	if they.is_empty():                          # not in the battle yet. They ask again
		return
	var one := _one(peer, id)
	if not _lines.has(peer) or _lines[peer].line.number != number:
		if _limits.has(one) and _limits[one].wait > 0.0:       # they knock again after a second
			return
		_lose(peer)
		if near:
			_beside_token = token
		_know(id, token, false, one, near)
		var line = line_script.new()
		line.number = number
		line.send = func(bytes: PackedByteArray, sure: bool) -> void: wire.send(peer, bytes, sure)
		line.hears = FROM_WINDOW_RATE
		line.most = [FROM_WINDOW, 0]
		_limits[one].wait = NEW_LINE
		if not _limits[one].left.is_empty():
			line.go_on_with(_limits[one].left, _limits[one].since)
		_lines[peer] = {"line": line, "key": _key(id, token, false, near), "wants": {}}
		_welcome(peer, number)
		came.emit(_known[_lines[peer].key].who)
	else:
		_welcome(peer, number)


func _welcome(peer: int, number: int) -> void:
	var yes: PackedByteArray = line_script.head(line_script.WELCOME, number, line_script.HEAD + 4)
	yes.encode_u32(line_script.HEAD, _battle)
	wire.send(peer, yes, true)


func _hear(peer: int, message: Dictionary) -> void:
	if not _lines.has(peer):
		return
	var l: Dictionary = _lines[peer]
	match message.get("m"):
		"here":
			_late(l.key, message)
		"ask":
			_asked(l.key, message)
		"want":
			var board = message.get("board")
			if not board is String or board.length() > 80:
				return
			if not (message.get("on") is bool and message.on):
				l.wants.erase(board)
			elif not l.wants.has(board) and l.wants.size() < MOST_WANTS:
				l.wants[board] = {"due": 0.0, "sent": {}, "n": -1, "but": [], "may": null, "care": [], "round": {}}
		"care":
			var board = message.get("board")
			var keys = message.get("keys")
			if board is String and l.wants.has(board) and keys is Array:
				l.wants[board].care = keys.slice(0, MOST_CARED).filter(func(x): return x is String)
		"hint":
			var limit: Dictionary = _limits[_known[l.key].one]
			var what = message.get("what")
			if not what is String or not message.get("with") is Dictionary or limit.hints < 1.0:
				return
			limit.hints -= 1.0
			var who := _who(l.key)
			var part: String = what.get_slice(".", 0)
			if not who.is_empty() and _ears.has(part) and _ears[part].is_valid():
				_ears[part].call(who, what, message.with)


# --- Requests --------------------------------------------------------------------------------------

func _asked(key: String, message: Dictionary) -> void:
	var k: Dictionary = _known[key]
	var n := _count(message.get("n"))
	var got := _count(message.get("got"))
	if n <= 0:
		return
	for old in k.answers.keys():             # the window has these
		if old < got:
			k.answers.erase(old)
	if k.answers.has(n):
		return _send_answer(key, n)
	if k.open.has(n):                        # still being worked on
		return
	if n <= k.last:
		return _reply(key, n, no("lost", "The connection broke. Look whether it was done."))
	k.last = n
	if _late(key, message):
		return _reply(key, n, no("lost", "This took too long to arrive, so it wasn't done."))
	if message.get("old") is bool and message.old:           # it never came here, and now it is too late for it
		return _reply(key, n, no("lost", "The connection broke, so this wasn't done."))
	var open: int = _limits[k.one].gone.size()
	for other in _known.values():
		if other.one == k.one:
			open += other.open.size()
	if open >= MOST_OPEN:
		return _reply(key, n, no("busy", "That was too much at once. Try it again."))
	var what = message.get("what")
	var with = message.get("with")
	if not what is String or what.length() > 80 or not with is Dictionary:
		return _reply(key, n, no("wrong", "This request has the wrong shape."))
	k.open[n] = 0.0
	_order += 1
	k.queue.append([_order, n, what, with])


# A line can stand still for a while without breaking. Each window says what its own clock shows, and the smallest difference to ours
# so far is how it is when nothing is held up. A wrong clock harms only whoever sends it.
func _late(key: String, message: Dictionary) -> bool:
	var at = message.get("at")
	if not (at is float or at is int) or not is_finite(at):
		return false
	var k: Dictionary = _known[key]
	var gap: float = clock.call() - at
	k.least = minf(k.least, gap)
	return gap - k.least > LATE


# Who they are and what they may do is asked now, not when the request came in.
func _do(key: String, n: int, what: String, with: Dictionary) -> void:
	var k: Dictionary = _known[key]
	var part := what.get_slice(".", 0)
	if not _doors.has(part) or not _doors[part].is_valid():
		k.open.erase(n)
		return _reply(key, n, no("no_door", "This battle doesn't know \"%s\"." % what.left(40)))
	var who := _who(key)
	if who.is_empty():
		k.open.erase(n)
		return _reply(key, n, no("not_yours", "You aren't in this battle."))
	var battle := _battle
	var said = _doors[part].call(who, what, with, {"battle": battle, "key": key, "n": n})
	if not _on or _battle != battle or said == null:
		return
	if _known.has(key) and k.open.has(n):    # it may have answered meanwhile
		k.open.erase(n)
		_reply(key, n, said if said is Dictionary else no("no", "This doesn't work."))


## An answer that says no. `code` is for programs, `why` for the player.
static func no(code: String, why: String) -> Dictionary:
	return {"ok": false, "code": code, "why": why}


func _reply(key: String, n: int, said: Dictionary) -> void:
	var k: Dictionary = _known[key]
	if not said.get("ok") is bool or not line_script.is_plain(said):
		_note("An answer wasn't plain data.")
		said = {"ok": true} if said.get("ok") is bool and said.ok else no("no", "This doesn't work.")
	k.answers[n] = said.duplicate(true)
	while k.answers.size() > MOST_KEPT:
		k.answers.erase(k.answers.keys()[0])
	_send_answer(key, n)


func _send_answer(key: String, n: int) -> void:
	for peer in _lines:
		if _lines[peer].key == key:
			if not _lines[peer].line.put(line_script.FIRST, {"m": "answer", "n": n, "answer": _known[key].answers[n]}):
				_lines[peer].line.put(line_script.FIRST, {"m": "answer", "n": n, "answer": {"ok": _known[key].answers[n].ok, "code": "no", "why": "The answer was too long."}})
			for board in _lines[peer].wants:     # what was done shows at once
				_lines[peer].wants[board].due = 0.0


static func _count(v) -> int:
	return int(v) if (v is float or v is int) and v >= 0 and v < 4000000000.0 and v == floorf(v) else 0


# --- Boards ----------------------------------------------------------------------------------------

# One board for each window in a frame, the one that has waited longest. On a slow line there are fewer, never old ones.
func _show(seconds: float) -> void:
	for peer in _lines.keys():
		if not _lines.has(peer):
			continue
		var l: Dictionary = _lines[peer]
		var turn := ""
		for board in l.wants:
			l.wants[board].due -= seconds
			if _boards.has(board) and l.wants[board].due <= 0.0 and (turn == "" or l.wants[board].due < l.wants[turn].due):
				turn = board
		if turn == "" or not l.line.has_room():
			continue
		l.wants[turn].due = _boards[turn].every
		var who := _who(l.key)
		if who.is_empty():
			continue
		var may: bool = not _boards[turn].may.is_valid() or _boards[turn].may.call(who) == true
		var now = _boards[turn].from.call(who) if may else {}
		if not _on:
			return
		if _lines.has(peer) and is_same(_lines[peer], l) and l.wants.has(turn) and now is Dictionary:
			_send_board(l, turn, now, may)


# Only what is different from what this window has. If that is much, it goes in several parts: first what the window cares for, then
# the rest in turn. All that was different when a round began is through at its end, and only then the window hears which requests
# are in it.
func _send_board(l: Dictionary, board: String, now: Dictionary, may: bool) -> void:
	var w: Dictionary = l.wants[board]
	var k: Dictionary = _known[l.key]
	if w.may != may:
		w.round = {}
	var set_ := {}
	var less := {}                       # key -> fields that are gone
	var out := []
	for key in w.sent.keys():
		if not now.has(key):
			out.append(key)
	for key in now:
		var new = now[key]
		if not w.sent.has(key):
			set_[key] = _own(new)
			continue
		var old = w.sent[key]
		if typeof(old) == typeof(new) and old == new:
			continue
		if not old is Dictionary or not new is Dictionary:
			set_[key] = new.duplicate(true) if new is Array else _own(new)
			continue
		var fields := {}
		for f in new:
			if not old.has(f) or typeof(old[f]) != typeof(new[f]) or old[f] != new[f]:
				fields[f] = _own(new[f])
		var lost: Array = old.keys().filter(func(f): return not new.has(f))
		if not fields.is_empty():
			set_[key] = fields
		if not lost.is_empty():
			less[key] = lost
	var but: Array = k.open.keys()
	if set_.is_empty() and less.is_empty() and out.is_empty() and w.n == k.last and w.but == but and w.may == may:
		return
	if w.round.is_empty():
		w.round = {"n": k.last, "but": but, "keys": {}}
		for key in set_:
			w.round.keys[key] = true
		for key in less:
			w.round.keys[key] = true
	var round_: Dictionary = w.round
	_only_a_part(w.care, round_.keys, set_, less)
	var whole: bool = round_.keys.is_empty()
	var message := {"m": "board", "board": board}
	if whole:
		message["n"] = round_.n
		w.round = {}
	for x in [["set", set_], ["less", less], ["out", out], ["but", round_.but if whole else []]]:
		if not x[1].is_empty():
			message[x[0]] = x[1]
	if not may:
		message["may"] = false
	l.line.fresh = w.n < 0               # none of it was ever there in full
	if not l.line.put(line_script.BOARDS, message):
		return _note("The board \"%s\" couldn't be sent: no plain data, or too much." % board)
	w.may = may
	if whole:
		w.n = round_.n
		w.but = round_.but
	if not whole or w.n != k.last or w.but != but:
		w.due = 0.0                      # the rest goes as soon as there is room
	for key in out:
		w.sent.erase(key)
	for key in less:
		for f in less[key]:
			w.sent[key].erase(f)
	for key in set_:
		if w.sent.get(key) is Dictionary and set_[key] is Dictionary:
			w.sent[key].merge(set_[key], true)
		else:
			w.sent[key] = _own(set_[key])


# Leaves in `set_` and `less` what goes now, and in `left` what of this round still has to.
static func _only_a_part(care: Array, left: Dictionary, set_: Dictionary, less: Dictionary) -> void:
	var first := {}
	for key in care:
		if set_.has(key) or less.has(key):
			first[key] = true
	var bytes := 0
	var some := {}
	for keys in [first, left]:
		for key in keys:
			if bytes >= BOARD_PART:
				break
			if not some.has(key) and (set_.has(key) or less.has(key)):
				some[key] = true
				bytes += 16 + var_to_bytes(set_.get(key)).size()
	for key in left.keys():              # what isn't different any more needs nothing
		if some.has(key) or not set_.has(key) and not less.has(key):
			left.erase(key)
	for from in [set_, less]:
		for key in from.keys():
			if not some.has(key):
				from.erase(key)


static func _own(v):
	return v.duplicate(true) if v is Dictionary or v is Array else v


func _note(text: String) -> void:
	if log_line.is_valid() and not _said.has(text) and _said.size() < 100:
		_said[text] = true
		log_line.call(text)
