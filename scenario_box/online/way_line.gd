extends RefCounted
## One line between a window and the battle (docs/way.md). It brings messages over for certain and in order, cuts large ones into
## pieces, and never has more on its way than the line can take, so that what is urgent doesn't stand behind what is large.
## There are two lanes: the first for requests, answers and news, the second for boards.
## If the battle is in the same process, `join` ties two lines together, and messages are handed over without a cable.
## It knows neither the game nor Steam. Whatever comes in is taken for hostile.

const HELLO := 1                     # kinds of packets. The first byte of each, the line's number in the next four
const WELCOME := 2
const PIECE := 3
const GOT := 4
const HINT := 5
const BYE := 6
const NO := 7
const SHOW := 8                      # the battle to a friend's window: it has to show that it is that friend, see `show_seal` in way_window.gd
const HEAD := 5
const PIECE_HEAD := HEAD + 5         # and: lane, with 128 on the last piece of a message; number of the piece

const SECRET := 32                   # bytes, see `seal` in way_window.gd

const FIRST := 0
const BOARDS := 1
const PIECE_BYTES := 4096
const HINT_BYTES := 900
const ON_WAY := 64 * 1024            # bytes of the first lane that may be on their way
const ROOM := 16 * 1024              # the same for boards at the beginning. It grows on a quick line
const LEAST_ROOM := 4 * 1024
const MOST_ROOM := 128 * 1024
const QUICK := 0.6                   # seconds until the other end has said that something came
const SLOW := 1.2
const STUCK := 20.0                  # seconds without any progress, although the other end can be heard
const HERE := 1.0                    # seconds between two signs of life
const EXTRA := 2.0                   # whoever hears allows this much more, because packets arrive in heaps
const MOST_WAITING := 1024 * 1024    # bytes in the first lane that couldn't be sent yet
const MOST_DEEP := 32
const AT_HAND := 96.0 * 1024         # bytes at once after a quiet time
const BOARDS_LEAST := 4.0 * 1024      # bytes in a second that boards get, whatever else is sent
const SHORT := 0.03                  # seconds. If never less than this waits for the other end, the match needs all of the line
const LOOK := 0.5                    # seconds for which that has to be so
const NEW := 48.0 * 1024             # bytes at once for a board that somebody has only just asked for, also while boards make way. A screen waits for it
const NEW_AGAIN := 1024.0            # and as many of them come back in a second
const RISE := 3.0 * 1024             # bytes in a second that boards get back for each second in which it isn't so

var number := 0                      # both ends have the same, so that nothing from an older line counts
var send: Callable                   # (bytes, sure)
var rate := 32.0 * 1024              # bytes in a second for all that goes to this other end, also by other ways (`spent`). First
									# requests, answers and news, and boards get what is left. The game needs the rest of the line
var hears := 40.0 * 1024             # and that the other end may
var most := [64 * 1024, 64 * 1024]   # bytes of one message that this end takes, for each lane
var most_out := [512 * 1024, 512 * 1024]
var broken := ""                     # why the line can't go on. Whoever has it throws it away then
var cheats := false                  # the other end sent what ours never does
var delay := 0.0                     # seconds until something has arrived over there and we know it
var quiet := 0.0                     # seconds since the last sign of life

var _near: WeakRef                   # the other end in the same process
var _handed := []                    # what that one has put here
var _clock := 0.0
var _out := [[], []]                 # pieces that wait
var _out_bytes := [0, 0]
var _way := [[], []]                 # [number, bytes, when it was sent] of those without a sign that they came
var _way_bytes := [0, 0]
var _next := [1, 1]
var _got := [0, 0]
var _parts := [PackedByteArray(), PackedByteArray()]
var _looks := [[0, false, false], [0, false, false]]      # how deep, in a text, skip the next letter
var _room := float(ROOM)
var _halved := -INF
var _may := AT_HAND                  # bytes that may go now, after everything that went
var _may_first := AT_HAND            # the same for the first lane, which waits for nothing but itself
var _may_boards := 0.0               # for boards, although nothing is left
var fresh := false                   # what goes to the boards' lane now belongs to such a board

var _may_new := NEW
var _boards_rate := INF              # bytes in a second for boards. Less than `rate` while the match is short of line, and for a while after
var _least := INF                    # the least that waited since the last look
var _looked := 0.0
var _may_hear := AT_HAND * EXTRA
var _said := 0.0                     # seconds until the next sign of life
var _news := false                   # something came that the other end doesn't know of
var _hint := 0
var _hint_got := 0

static var _odd: RegEx               # letters that aren't plain ones


## Two ends in one process.
static func join(a: RefCounted, b: RefCounted) -> void:
	a._near = weakref(b)
	b._near = weakref(a)


## False: this can't be sent, because it isn't plain data, or is too large.
func put(lane: int, message: Dictionary) -> bool:
	if not is_plain(message):
		return false
	if _near != null:
		var other = _near.get_ref()
		if other != null:
			other._handed.append(_copy(message))
		return true
	var bytes := pack(message)
	if bytes.size() > most_out[lane]:
		return false
	var at := 0
	while at < bytes.size():
		var part := bytes.slice(at, at + PIECE_BYTES)
		at += PIECE_BYTES
		_out[lane].append([part, at >= bytes.size()])
		_out_bytes[lane] += part.size()
	if _out_bytes[FIRST] > MOST_WAITING:
		broken = "The line is too slow."
	return true


## Small, may be lost, and an older one never comes after a newer one.
func hint(message: Dictionary) -> bool:
	if not is_plain(message):
		return false
	if _near != null:
		var other = _near.get_ref()
		if other != null:
			other._handed.append(_copy(message))
		return true
	var bytes := pack(message)
	if bytes.size() > HINT_BYTES:
		return false
	_hint += 1
	var b := head(HINT, number, HEAD + 4)
	b.encode_u32(HEAD, _hint)
	spent(b.size() + bytes.size())
	send.call(b + bytes, false)
	return true


## Something else of ours went to the same player, so there is less left for boards.
func spent(bytes: int) -> void:
	_may = maxf(_may - bytes, -rate * 2.0)


## How many seconds of data wait for the other end at this moment, everything together, also the match's own. Less than 0: nobody
## can tell. Boards make way while there is always something waiting, because the match leaves out pictures then. They come back
## slowly, or both would take turns.
func waits(for_: float, seconds: float) -> void:
	_least = minf(_least, for_ if for_ >= 0.0 else 0.0)
	_looked += seconds
	if _looked < LOOK:
		return
	if _least > SHORT:
		_boards_rate = BOARDS_LEAST
	elif _boards_rate < rate:
		_boards_rate += RISE * _looked
	_least = INF
	_looked = 0.0


func makes_way() -> bool:
	return _boards_rate < rate


## What may still go and come, for the next line of the same player. Otherwise each new line would have everything at hand again.
func left() -> Array:
	return [_may, _may_first, _may_boards, _may_hear, _boards_rate, _may_new]


## `seconds`: since the other line ended.
func go_on_with(left_: Array, seconds: float) -> void:
	_may = minf(left_[0] + rate * seconds, AT_HAND)
	_may_first = minf(left_[1] + rate * seconds, AT_HAND)
	_may_boards = minf(left_[2] + BOARDS_LEAST * seconds, BOARDS_LEAST)
	_boards_rate = left_[4]
	_may_new = minf(left_[5] + NEW_AGAIN * seconds, NEW)
	_may_hear = clampf(left_[3] + hears * EXTRA * seconds, 0.0, AT_HAND * EXTRA)


## Whether the next board may be made ready: the last one is out of the house. So nothing old ever waits in a queue.
func has_room() -> bool:
	return _out[BOARDS].is_empty()


func waiting() -> int:
	return _out_bytes[FIRST] + _out_bytes[BOARDS] + _way_bytes[FIRST] + _way_bytes[BOARDS]


## What was handed over in the same process since the last time.
func handed() -> Array:
	var now := _handed
	_handed = []
	return now


func tick(seconds: float) -> void:
	if _near != null or broken != "":
		return
	_clock += seconds
	quiet += seconds
	_may = minf(_may + rate * seconds, AT_HAND if not makes_way() else BOARDS_LEAST)      # or all that was saved up would go at once afterwards
	_may_first = minf(_may_first + rate * seconds, AT_HAND)
	_may_boards = minf(_may_boards + (_boards_rate if makes_way() and _may > 0.0 else BOARDS_LEAST) * seconds, BOARDS_LEAST)
	_may_new = minf(_may_new + NEW_AGAIN * seconds, NEW)
	_may_hear = minf(_may_hear + hears * EXTRA * seconds, AT_HAND * EXTRA)
	for lane in [FIRST, BOARDS]:
		if not _way[lane].is_empty() and quiet < HERE * 3.0 and _clock - _way[lane][0][2] > STUCK:
			broken = "Something was lost on its way."
			return
		var most_on_way: float = ON_WAY if lane == FIRST else _room
		while not _out[lane].is_empty() and (_may_first > 0.0 if lane == FIRST else maxf(_may if not makes_way() else _may_new if fresh else 0.0, _may_boards) > 0.0) and (_way[lane].is_empty() or _way_bytes[lane] + _out[lane][0][0].size() <= most_on_way):
			_send_piece(lane)
	_said -= seconds
	if _news or _said <= 0.0:
		_news = false
		_said = HERE
		var b := head(GOT, number, HEAD + 8)
		b.encode_u32(HEAD, _got[FIRST])
		b.encode_u32(HEAD + 4, _got[BOARDS])
		send.call(b, false)


func _send_piece(lane: int) -> void:
	var piece: Array = _out[lane].pop_front()
	var size: int = piece[0].size()
	_out_bytes[lane] -= size
	var b := head(PIECE, number, PIECE_HEAD)
	b[HEAD] = lane | (128 if piece[1] else 0)
	b.encode_u32(HEAD + 1, _next[lane])
	_way[lane].append([_next[lane], size, _clock])
	_way_bytes[lane] += size
	_next[lane] += 1
	if lane == FIRST:
		_may_first -= size + PIECE_HEAD
	elif makes_way() and fresh and _may_new > 0.0:
		_may_new -= size + PIECE_HEAD
	elif _may <= 0.0 or makes_way():
		_may_boards -= size + PIECE_HEAD
	spent(size + PIECE_HEAD)
	send.call(b + piece[0], true)


## A packet with this line's number. Gives the messages that are complete now: [[lane, message]]. A hint has -1 as its lane.
func hear(b: PackedByteArray) -> Array:
	if broken != "":
		return []
	_may_hear -= b.size()
	if _may_hear < 0.0:
		return _bad("More came than allowed.")
	quiet = 0.0
	match b[0]:
		PIECE:
			return _hear_piece(b)
		GOT:
			if b.size() == HEAD + 8:
				_came_over(FIRST, b.decode_u32(HEAD))
				_came_over(BOARDS, b.decode_u32(HEAD + 4))
		HINT:
			if b.size() > HEAD + 4 and b.size() <= HEAD + 4 + HINT_BYTES and b.decode_u32(HEAD) > _hint_got:
				_hint_got = b.decode_u32(HEAD)
				var look := [0, false, false]
				var part := b.slice(HEAD + 4)
				var message := unpack(part) if _is_fine(part, look) else {}
				return [] if message.is_empty() else [[-1, message]]
	return []


func _hear_piece(b: PackedByteArray) -> Array:
	var lane := b[HEAD] & 127 if b.size() > PIECE_HEAD else -1
	if not lane in [FIRST, BOARDS] or b.size() > PIECE_HEAD + PIECE_BYTES:
		return _bad("A piece has the wrong shape.")
	var n := b.decode_u32(HEAD + 1)
	if n <= _got[lane]:
		return []
	if n != _got[lane] + 1:              # one that was certain to arrive is missing
		broken = "Something was lost on its way."
		return []
	_got[lane] = n
	_news = true
	var part := b.slice(PIECE_HEAD)
	if _parts[lane].size() + part.size() > most[lane]:
		return _bad("A message is too large.")
	if not _is_fine(part, _looks[lane]):
		return _bad("A message can't be read.")
	_parts[lane].append_array(part)
	if b[HEAD] < 128:
		return []
	var message := unpack(_parts[lane])
	_parts[lane] = PackedByteArray()
	_looks[lane] = [0, false, false]
	return _bad("A message can't be read.") if message.is_empty() else [[lane, message]]


func _bad(why: String) -> Array:
	broken = why
	cheats = true
	return []


# The other end has everything up to this number.
func _came_over(lane: int, n: int) -> void:
	var bytes := 0
	var took := 0.0
	while not _way[lane].is_empty() and _way[lane][0][0] <= n:
		var one: Array = _way[lane].pop_front()
		bytes += one[1]
		took = _clock - one[2]
	if bytes == 0:
		return
	for left in _way[lane]:              # it goes on, so none of them is stuck
		left[2] = maxf(left[2], _clock - STUCK * 0.5)
	_way_bytes[lane] -= bytes
	delay = took if delay == 0.0 else lerpf(delay, took, 0.2)
	if took < QUICK:
		_room = minf(_room + bytes, MOST_ROOM)
	elif took > SLOW and _clock - _halved > took:      # once for each full way there and back
		_halved = _clock
		_room = maxf(_room * 0.5, LEAST_ROOM)


# --- Bytes ----------------------------------------------------------------------------------------

static func new_secret() -> PackedByteArray:
	return Crypto.new().generate_random_bytes(SECRET)


## What tells whether somebody knows a secret, and gives nothing of it away. "" if it isn't one.
static func seal_of(secret: PackedByteArray) -> String:
	if secret.size() != SECRET:
		return ""
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update(secret)
	return sum.finish().hex_encode()


static func head(kind: int, line: int, size := HEAD) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(size)
	b[0] = kind
	b.encode_u32(1, line)
	return b


## Plain letters only: every other one is written as \u....
static func pack(message: Dictionary) -> PackedByteArray:
	var text := JSON.stringify(message)
	if text.to_utf8_buffer().size() != text.length():
		if _odd == null:
			_odd = RegEx.create_from_string("[^\\x{00}-\\x{7F}]")
		var done := {}
		for one in _odd.search_all(text):
			done[one.get_string()] = true
		for c: String in done:
			var n := c.unicode_at(0)
			text = text.replace(c, "\\u%04x" % n if n < 0x10000 else "\\u%04x\\u%04x" % [0xd800 + ((n - 0x10000) >> 10), 0xdc00 + ((n - 0x10000) & 0x3ff)])
	return text.to_ascii_buffer()


## {} for what isn't one of our messages. `_is_fine` has looked through it before.
static func unpack(bytes: PackedByteArray) -> Dictionary:
	var words := bytes.get_string_from_ascii()
	if "\\u0000" in words.replace("\\\\", ""):       # the engine would complain about each
		return {}
	var json := JSON.new()
	return json.data if json.parse(words) == OK and json.data is Dictionary and json.data.get("m") is String else {}


# Before the engine reads anything: only plain letters, and nothing nested too deep. Piece by piece, so that a large message
# doesn't cost one long frame. `look` remembers where the last piece ended.
static func _is_fine(part: PackedByteArray, look: Array) -> bool:
	var deep: int = look[0]
	var in_text: bool = look[1]
	var skip: bool = look[2]
	for c in part:
		if c >= 128 or c == 0:
			return false
		if skip:
			skip = false
		elif c == 0x22:
			in_text = not in_text
		elif in_text:
			skip = c == 0x5c
		elif c == 0x5b or c == 0x7b:
			deep += 1
			if deep > MOST_DEEP:
				return false
		elif c == 0x5d or c == 0x7d:
			deep -= 1
	look[0] = deep
	look[1] = in_text
	look[2] = skip
	return true


## Whether it comes out over there as it went in: nothing but texts, numbers, yes and no, lists, and dictionaries with texts as keys.
static func is_plain(v, deep := 0) -> bool:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(v)
		TYPE_ARRAY:
			if deep >= MOST_DEEP - 2:
				return false
			for x in v:
				if not is_plain(x, deep + 1):
					return false
			return true
		TYPE_DICTIONARY:
			if deep >= MOST_DEEP - 2:
				return false
			for k in v:
				if not (k is String or k is StringName) or not is_plain(v[k], deep + 1):      # `x.new = 1` makes the second kind
					return false
			return true
	return false


# As if it had gone through a cable, so that whole numbers become 5.0 here, too, and nobody changes what is somebody else's.
static func _copy(message: Dictionary) -> Dictionary:
	return unpack(pack(message))
