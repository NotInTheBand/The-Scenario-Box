extends RefCounted
## Unpacks what phones and the recorder of Windows save: .m4a with AAC sound (the usual "low complexity" kind), or .aac, and .m4a
## with ALAC, which iPhones save as "Lossless". The game can't play these, so they become a .wav. Everything in the file may be
## wrong, so every length has a limit.
##
## About a tenth of a second for a second of sound, so it runs beside the window.

const MOST_SECONDS := 330
const MOST_PIECES := 16000                # each has 1024 samples
const OTHER := "This .m4a is packed in a way that can't be read here. Save it as .mp3 or .wav."
const DAMAGED := "This sound file is damaged. Save it once more."
const TOO_LONG := "This .m4a is too long to be unpacked here: at most five and a half minutes. Save it as .mp3."

const LONG_ONLY := 0
const LONG_START := 1
const SHORT_ONES := 2
const LONG_STOP := 3

const NOISE := 13                         # tables with these numbers mean something else than words
const SAME_TURNED := 14
const SAME := 15
const WIDE := [4, 4, 4, 4, 2, 2, 2, 2, 2, 2, 2]              # how many numbers a word stands for
const HIGHEST := [1, 1, 2, 2, 4, 4, 7, 7, 12, 12, 16]
const HAS_SIGN := [true, true, false, false, true, true, false, false, false, false, false]

static var _lock := Mutex.new()
static var _ready_made := {}              # tables that all files share

var tables: GDScript                      # edit/m4a_tables.gd
var stopped := Callable()                 # whether nobody waits for it any more

# The piece that is being read.
var _w := PackedInt32Array()              # its bits, 32 in each
var _at := 0
var _end := 0

var _rate := 0
var _row := 0                             # of the tables
var _channels := 0
var _in_piece := 1024                     # samples
var _is_alac := false
var _alac := PackedInt32Array()           # how it was packed: bits, how fast its memory changes, how it begins, most bits at once
var _long := PackedInt32Array()
var _short := PackedInt32Array()
var _words := []                          # for each table: which word begins with these bits
var _values := []                         # and what it stands for
var _steps := PackedInt32Array()
var _windows := {}
var _turns := {}                          # for `_to_time`
var _overlap := []
var _shape_before := []
var _random := 1


## {"why", "samples", "rate", "channels"}. `samples` have 16 bits.
func unpack(b: PackedByteArray) -> Dictionary:
	var from := _pieces_of_m4a(b) if b.size() > 12 and b.slice(4, 8).get_string_from_ascii() == "ftyp" else _pieces_of_aac(b)
	if from.why != "":
		return from
	if from.at.size() > MOST_PIECES or from.at.size() * float(_in_piece) / _rate > MOST_SECONDS + 1:
		return {"why": TOO_LONG}
	if not _is_alac:
		_prepare()
	var out := []
	for c in _channels:
		out.append(PackedFloat32Array())
	for i in from.at.size():
		if stopped.is_valid() and stopped.call():
			return {"why": DAMAGED}
		var data := b.slice(from.at[i], from.at[i] + from.sizes[i])
		var made := _alac_piece(data) if _is_alac else _piece(data)
		if made.is_empty():
			return {"why": DAMAGED if _wrong == "" else _wrong}
		for c in _channels:
			out[c].append_array(made[c])
	# What was put in front so that the first piece has something to follow.
	var first: int = clampi(from.get("first", 0), 0, out[0].size())
	var count: int = clampi(from.get("count", out[0].size()), 0, out[0].size() - first)
	if count < 1:
		return {"why": DAMAGED}
	var samples := PackedByteArray()
	samples.resize(count * 2 * _channels)
	for c in _channels:
		var one: PackedFloat32Array = out[c]
		var to := c * 2
		for i in range(first, first + count):
			samples.encode_s16(to, int(clampf(roundf(one[i]), -32768.0, 32767.0)))
			to += 2 * _channels
	return {"why": "", "samples": samples, "rate": _rate, "channels": _channels}

var _wrong := ""


# --- The box around the sound --------------------------------------------------------------------------

func _pieces_of_aac(b: PackedByteArray) -> Dictionary:
	var at := 0
	var spots := PackedInt32Array()
	var sizes := PackedInt32Array()
	var head := -1
	while at + 7 <= b.size() and spots.size() <= MOST_PIECES:
		if b[at] != 0xff or b[at + 1] & 0xf6 != 0xf0:
			return {"why": OTHER if spots.is_empty() else DAMAGED}
		var now := (b[at + 2] & 0xfd) << 8 | b[at + 3] & 0xc0
		var size := (b[at + 3] & 3) << 11 | b[at + 4] << 3 | b[at + 5] >> 5
		var skip := 7 if b[at + 1] & 1 else 9
		if head < 0:
			head = now
			if not _is_usual((b[at + 2] >> 6) + 1, b[at + 2] >> 2 & 15, (b[at + 2] & 1) << 2 | b[at + 3] >> 6):
				return {"why": OTHER}
		if now != head or size <= skip or b[at + 6] & 3 != 0:
			return {"why": OTHER}
		if at + size > b.size():
			break
		spots.append(at + skip)
		sizes.append(size - skip)
		at += size
	return {"why": "" if not spots.is_empty() else DAMAGED, "at": spots, "sizes": sizes}


func _is_usual(kind: int, row: int, channels: int) -> bool:
	if kind != 2 or row >= 12 or channels < 1 or channels > 2:
		return false
	_row = row
	_rate = tables.RATES[row]
	_channels = channels
	return true


static func _u32(b: PackedByteArray, at: int) -> int:
	return b[at] << 24 | b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3] if at >= 0 and at + 4 <= b.size() else 0


# The boxes from `from` to `to`: {name: [from, to]}, the first of each name, or all of them in a list for `many`.
static func _boxes(b: PackedByteArray, from: int, to: int, many := "") -> Dictionary:
	var out := {}
	var at := from
	for i in 2000:
		if at + 8 > to:
			break
		var size := _u32(b, at)
		var name_ := b.slice(at + 4, at + 8).get_string_from_ascii()
		var head := 8
		if size == 1 and at + 16 <= to:
			size = _u32(b, at + 8) << 32 | _u32(b, at + 12)
			head = 16
		elif size == 0:
			size = to - at
		if size < head or size > to - at:
			break
		if name_ == many:
			out.get_or_add(name_, []).append([at + head, at + size])
		elif not out.has(name_):
			out[name_] = [at + head, at + size]
		at += size
	return out


func _pieces_of_m4a(b: PackedByteArray) -> Dictionary:
	var all := _boxes(b, 0, b.size())
	if not all.has("moov"):
		return {"why": DAMAGED}
	var movie := _boxes(b, all.moov[0], all.moov[1], "trak")
	for place in movie.get("trak", []):
		var track := _boxes(b, place[0], place[1])
		if not track.has("mdia"):
			continue
		var inside := _boxes(b, track.mdia[0], track.mdia[1])
		if not (inside.has("hdlr") and inside.has("minf")) or b.slice(inside.hdlr[0] + 8, inside.hdlr[0] + 12).get_string_from_ascii() != "soun":
			continue
		var more := _boxes(b, inside.minf[0], inside.minf[1])
		if not more.has("stbl"):
			continue
		var lists := _boxes(b, more.stbl[0], more.stbl[1])
		if not lists.has_all(["stsd", "stsc", "stsz"]) or not (lists.has("stco") or lists.has("co64")):
			return {"why": OTHER}
		if not _kind_of(b.slice(lists.stsd[0], mini(lists.stsd[1], lists.stsd[0] + 4096))):
			return {"why": OTHER}
		if movie.has("mvex"):
			return {"why": OTHER}                   # saved bit by bit, as for the internet: the list of pieces isn't here
		var out := _places(b, lists)
		if out.why == "" and track.has("edts") and movie.has("mvhd"):
			_what_is_heard(b, track, movie, inside, out)
		return out
	return {"why": "There is no sound in this file."}


# What kind of sound it is. Only ALAC, and AAC in its usual form, go on.
func _kind_of(b: PackedByteArray) -> bool:
	if b.size() >= 60 and b.slice(12, 16).get_string_from_ascii() == "alac":
		return _kind_of_alac(b)
	if b.size() < 60 or b.slice(12, 16).get_string_from_ascii() != "mp4a":
		return false
	var at := 16
	while at + 4 < b.size() and b.slice(at, at + 4).get_string_from_ascii() != "esds":
		at += 1
	at += 8
	# Three entries inside of each other, and the innermost has what we need.
	for wanted in [3, 4, 5]:
		if at + 24 > b.size() + 16 or at >= b.size() or b[at] != wanted:
			return false
		at += 1
		for i in 4:
			if at >= b.size():
				return false
			at += 1
			if b[at - 1] < 128:
				break
		if wanted == 3:
			if at + 3 > b.size() or b[at + 2] & 0xe0 != 0:
				return false
			at += 3
		elif wanted == 4:
			if at >= b.size() or not b[at] in [0x40, 0x67]:
				return false
			at += 13
	_begin(b.slice(at, at + 16))
	var kind := _read(5)
	var row := _read(4)
	var channels := _read(4)
	if kind in [5, 29] and row < 12:
		# The upper half is added by another way of packing. Without it the sound is a little dull, but all there.
		if _read(4) == 15:
			return false
		kind = _read(5)
	return row < 12 and _is_usual(kind, row, channels) and _read(1) == 0 and _read(1) == 0


func _places(b: PackedByteArray, lists: Dictionary) -> Dictionary:
	var at: int = lists.stsz[0]
	var same := _u32(b, at + 4)
	var count := _u32(b, at + 8)
	if count > MOST_PIECES:
		return {"why": TOO_LONG}
	if count < 1 or same == 0 and at + 12 + count * 4 > lists.stsz[1]:
		return {"why": DAMAGED}
	var wide := 4 if lists.has("stco") else 8
	var chunks: Array = lists.stco if wide == 4 else lists.co64
	var chunk_count := mini(_u32(b, chunks[0] + 4), (chunks[1] - chunks[0] - 8) / wide)
	var runs := mini(_u32(b, lists.stsc[0] + 4), (lists.stsc[1] - lists.stsc[0] - 8) / 12)
	var spots := PackedInt32Array()
	var sizes := PackedInt32Array()
	var run := 0
	for chunk in chunk_count:
		while run + 1 < runs and _u32(b, lists.stsc[0] + 8 + (run + 1) * 12) <= chunk + 1:
			run += 1
		var spot := _u32(b, chunks[0] + 8 + chunk * wide + wide - 4)
		for i in mini(_u32(b, lists.stsc[0] + 12 + run * 12), count):
			if spots.size() >= count:
				break
			var size := same if same > 0 else _u32(b, at + 12 + spots.size() * 4)
			if size < 1 or size > (_in_piece * 8 + 64 if _is_alac else 8192) or spot + size > b.size():
				return {"why": DAMAGED}
			spots.append(spot)
			sizes.append(size)
			spot += size
	return {"why": "" if not spots.is_empty() else DAMAGED, "at": spots, "sizes": sizes}


# The packer puts silence in front and behind, and a list says which part is the sound itself.
func _what_is_heard(b: PackedByteArray, track: Dictionary, movie: Dictionary, inside: Dictionary, out: Dictionary) -> void:
	var edits := _boxes(b, track.edts[0], track.edts[1])
	if not edits.has("elst") or not inside.has("mdhd") or edits.elst[1] - edits.elst[0] < 20 or b[edits.elst[0]] != 0 or _u32(b, edits.elst[0] + 4) != 1:
		return
	var a_second := _u32(b, inside.mdhd[0] + (20 if b[inside.mdhd[0]] == 1 else 12))
	var a_movie_second := _u32(b, movie.mvhd[0] + (20 if b[movie.mvhd[0]] == 1 else 12))
	var long := _u32(b, edits.elst[0] + 8)
	var first := _u32(b, edits.elst[0] + 12)
	if a_second > 0 and first < 0x10000 and first * _rate / a_second < 8192:
		out["first"] = first * _rate / a_second
	if a_movie_second > 0 and long > 0 and long < 0x7fffffff:
		out["count"] = int(ceil(float(long) * _rate / a_movie_second))


# --- ALAC ----------------------------------------------------------------------------------------------

func _kind_of_alac(b: PackedByteArray) -> bool:
	for at in range(40, b.size() - 31):
		if b[at] != 97 or _u32(b, at) != 0x616c6163 or _u32(b, at - 4) < 36:
			continue
		at += 8
		_in_piece = _u32(b, at)
		_alac = PackedInt32Array([b[at + 5], b[at + 6], b[at + 7], b[at + 8]])
		_channels = b[at + 9]
		_rate = _u32(b, at + 20)
		_is_alac = true
		return _in_piece >= 64 and _in_piece <= 16384 and _alac[0] in [16, 20, 24] and _alac[3] >= 1 and _alac[3] <= 24 and _channels in [1, 2] and _rate >= 8000 and _rate <= 96000
	return false


# One piece of all channels, with the loudness of 16 bits. [] if it is damaged.
func _alac_piece(b: PackedByteArray) -> Array:
	_begin(b)
	var kind := _read(3)
	if kind != _channels - 1:
		return []
	_at += 4 + 12
	var has_count := _read(1)
	var small := _read(2) * 8                 # the lowest bits, which stand by themselves
	var is_plain := _read(1)
	var count := _read(32) if has_count else _in_piece
	if count < 1 or count > _in_piece:
		return []
	var all: Array[PackedInt64Array] = []
	if is_plain:
		if _at + count * _channels * _alac[0] > _end:
			return []
		small = 0
		for c in _channels:
			var one := PackedInt64Array()
			one.resize(count)
			all.append(one)
		for i in count:
			for one in all:
				one[i] = _signed(_alac[0])
	else:
		var bits := _alac[0] - small + _channels - 1
		var shift := _read(8)
		var share := _read(8)
		var ways := []
		for c in _channels:
			var way := {"kind": _read(4), "down": _read(4), "change": _read(3), "weights": PackedInt64Array()}
			for i in _read(5):
				way.weights.append(_signed(16))
			way.weights.reverse()
			ways.append(way)
		if bits < 2 or shift > 31 or _at + small * count * _channels > _end:
			return []
		var lowest := _at
		_at += small * count * _channels
		for way in ways:
			var one := _alac_rest(count, bits, way.change * _alac[1] / 4)
			if one.is_empty():
				return []
			if way.kind == 15:
				_alac_follow(one, bits, PackedInt64Array(), 0, true)
			elif way.kind != 0:
				return []
			_alac_follow(one, bits, way.weights, way.down, false)
			all.append(one)
		if _channels == 2 and share != 0:
			var x := all[0]
			var y := all[1]
			for i in count:
				var side := y[i]
				var left := x[i] - (side * share >> shift)
				x[i] = left + side
				y[i] = left
		if small > 0 and _alac[0] - small < 16:
			_at = lowest
			for i in count:
				for one in all:
					one[i] = one[i] << small | _read(small)
			small = 0
	var out := []
	var by := 1.0 / (1 << (_alac[0] - small - 16))
	for one in all:
		var made := PackedFloat32Array()
		made.resize(count)
		for i in count:
			made[i] = one[i] * by
		out.append(made)
	return out


func _signed(n: int) -> int:
	var x := _read(n)
	return x - (1 << n) if x >> (n - 1) else x


# What the guess was off by, for each sample. Small numbers take few bits, and how few follows from the numbers before.
func _alac_rest(count: int, bits: int, change: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	out.resize(count)
	var memory := _alac[2]
	var most := _alac[3]
	var one_more := 0
	var i := 0
	while i < count:
		if _at >= _end:
			return PackedInt64Array()
		var x := _alac_number(mini(_highest((memory >> 9) + 3), most), bits) + one_more
		one_more = 0
		out[i] = -(x + 1 >> 1) if x & 1 else x >> 1
		memory = 0xffff if x > 0xffff else memory + x * change - (memory * change >> 9)
		i += 1
		if memory < 128 and i < count:
			# Silence: how many zeros follow.
			var zeros := _alac_number(mini(7 - _highest(memory) + (memory + 16 >> 6), most), 16)
			if zeros > count - i:
				return PackedInt64Array()
			i += zeros
			one_more = 1 if zeros <= 0xffff else 0
			memory = 0
	return out


func _alac_number(few: int, bits: int) -> int:
	var i := _at >> 5
	var next := ((_w[i] << 32) | (_w[i + 1] & 0xffffffff)) << (_at & 31)      # at least 32 good bits, at the top
	var ones := 0
	while next < 0 and ones < 9:
		next <<= 1
		ones += 1
	if ones == 9:
		_at += 9
		return _read(bits)
	_at += ones + 1
	if few == 1:
		return ones
	var more := next << 1 >> (64 - few) & ((1 << few) - 1)
	if more > 1:
		_at += few
		return (ones << few) - ones + more - 1
	_at += few - 1
	return (ones << few) - ones


static func _highest(x: int) -> int:
	var out := 0
	while x > 1:
		x >>= 1
		out += 1
	return out


# From what was off to the samples: each is guessed from those before it, and the weights learn from every mistake.
static func _alac_follow(x: PackedInt64Array, bits: int, w: PackedInt64Array, down: int, only_add: bool) -> void:
	var count := x.size()
	var order := w.size()
	var half := 1 << (bits - 1)
	var whole := (1 << bits) - 1
	if order == 0 and not only_add:
		return
	for i in range(1, count if only_add or order == 31 else mini(order + 1, count)):
		x[i] = (x[i - 1] + x[i] + half & whole) - half
	if only_add or order == 31:
		return
	var round_ := 1 << (down - 1) if down > 0 else 0
	for i in range(order + 1, count):
		var from := i - order
		var base := x[from - 1]
		var off := x[i]
		var sum := round_
		for j in order:
			sum += (x[from + j] - base) * w[j]
		x[i] = ((sum >> down) + base + off + half & whole) - half
		if off > 0:
			for j in order:
				var d := base - x[from + j]
				if d > 0:
					w[j] -= 1
					off -= (d >> down) * (j + 1)
				elif d < 0:
					w[j] += 1
					off -= (-d >> down) * (j + 1)
				if off <= 0:
					break
		elif off < 0:
			for j in order:
				var d := base - x[from + j]
				if d > 0:
					w[j] += 1
					off -= (-d >> down) * (j + 1)
				elif d < 0:
					w[j] -= 1
					off -= (d >> down) * (j + 1)
				if off >= 0:
					break


# --- Bits ----------------------------------------------------------------------------------------------

func _begin(b: PackedByteArray) -> void:
	_end = b.size() * 8
	# Room behind the end for whatever a damaged piece reads before anybody notices.
	b.resize((b.size() + 3) / 4 * 4 + 8192)
	b.bswap32()
	_w = b.to_int32_array()
	_at = 0


func _read(n: int) -> int:
	var i := _at >> 5
	var out := ((_w[i] << 32) | (_w[i + 1] & 0xffffffff)) >> (64 - (_at & 31) - n) & ((1 << n) - 1)
	_at += n
	return out


# --- Tables --------------------------------------------------------------------------------------------

func _prepare() -> void:
	_lock.lock()
	if _ready_made.is_empty():
		var words := []
		var values := []
		for i in 11:
			words.append(_look_up(tables.BOOK_BITS[i], tables.BOOK_WORDS[i]))
			var some := PackedFloat32Array()
			var base: int = HIGHEST[i] * 2 + 1 if HAS_SIGN[i] else HIGHEST[i] + 1
			for n in tables.BOOK_BITS[i].size():
				for k in WIDE[i]:
					var x: int = n / int(pow(base, WIDE[i] - 1 - k)) % base - (HIGHEST[i] if HAS_SIGN[i] else 0)
					some.append(signf(x) * pow(absf(x), 4.0 / 3.0))
			values.append(some)
		_ready_made["words"] = words
		_ready_made["values"] = values
		_ready_made["steps"] = _look_up(tables.STEP_BITS, tables.STEP_WORDS)
		_ready_made["windows"] = {
			"long": [_sine(1024), _bell(1024, 4.0)],
			"short": [_sine(128), _bell(128, 6.0)]}
		_ready_made["turns"] = {2048: _turns_for(2048), 256: _turns_for(256)}
	_words = _ready_made.words
	_values = _ready_made.values
	_steps = _ready_made.steps
	_windows = _ready_made.windows
	_turns = _ready_made.turns
	_lock.unlock()
	_long = PackedInt32Array(tables.LONG[tables.LONG_OF[_row]])
	_short = PackedInt32Array(tables.SHORT[tables.SHORT_OF[_row]])
	_overlap = []
	_shape_before = []
	for c in _channels:
		var nothing := PackedFloat32Array()
		nothing.resize(1024)
		_overlap.append(nothing)
		_shape_before.append(0)


# For the next bits of a piece, as many as the longest word has: the number of the word, and how long it is. The first entry
# says how many bits that are.
static func _look_up(bits: Array, words: Array) -> PackedInt32Array:
	var most: int = bits.max()
	var out := PackedInt32Array()
	out.resize((1 << most) + 1)
	for n in bits.size():
		var first: int = words[n] << (most - bits[n])
		var entry: int = n << 5 | bits[n]
		for i in range(first, first + (1 << (most - bits[n]))):
			out[i] = entry
	out[1 << most] = most
	return out


static func _sine(n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in n:
		out.append(sin(PI / (2 * n) * (i + 0.5)))
	return out


# The Kaiser-Bessel window of the standard.
static func _bell(n: int, alpha: float) -> PackedFloat32Array:
	var sums := PackedFloat64Array()
	var sum := 0.0
	for i in n + 1:
		var x := pow(PI * alpha, 2.0) * (1.0 - pow(2.0 * i / n - 1.0, 2.0)) / 4.0
		var one := 1.0
		var part := 1.0
		for k in range(1, 60):
			part *= x / (k * k)
			one += part
		sum += one
		sums.append(sum)
	var out := PackedFloat32Array()
	for i in n:
		out.append(sqrt(sums[i] / sum))
	return out


# --- One piece -----------------------------------------------------------------------------------------

class OurPart:
	var sequence := 0
	var shape := 0
	var bands := 0                     # how many are told
	var groups := PackedInt32Array([1])
	var books := PackedInt32Array()    # for each group and band
	var steps := PackedInt32Array()
	var numbers := PackedFloat32Array()
	var filters := []                  # [window, from, to, down, numbers]


# The samples of each channel, or [] if something is wrong.
func _piece(b: PackedByteArray) -> Array:
	_begin(b)
	var out := []
	while _at < _end:
		var what := _read(3)
		match what:
			0:
				_read(4)
				var part := OurPart.new()
				if not _part(part, null):
					return []
				out.append(part)
			1:
				_read(4)
				var both := [OurPart.new(), OurPart.new()]
				var middle := PackedByteArray()
				var together := _read(1) == 1
				if together:
					if not _window(both[0]):
						return []
					var tells := _read(2)
					middle.resize(both[0].groups.size() * both[0].bands)
					if tells == 1:
						for i in middle.size():
							middle[i] = _read(1)
					elif tells == 2:
						middle.fill(1)
				if not _part(both[0], both[0] if together else null) or not _part(both[1], both[0] if together else null):
					return []
				if together:
					_from_middle(both[0], both[1], middle)
				out.append_array(both)
			4:
				_read(4)
				var even := _read(1)
				var n := _read(8)
				if n == 255:
					n += _read(8)
				if even == 1:
					_at = (_at + 7) >> 3 << 3
				_at += n * 8
			6:
				var n := _read(4)
				if n == 15:
					n += _read(8) - 1
				_at += n * 8
			7:
				break
			_:
				_wrong = OTHER
				return []
		if _at > _end or out.size() > _channels:
			return []
	if out.size() != _channels:
		return []
	for c in _channels:
		for f in out[c].filters:
			_shaped(out[c].numbers, f)
		out[c] = _sound(c, out[c])
	return out


func _window(p: OurPart) -> bool:
	_read(1)
	p.sequence = _read(2)
	p.shape = _read(1)
	if p.sequence == SHORT_ONES:
		p.bands = _read(4)
		var together := _read(7)
		p.groups = PackedInt32Array([1])
		for i in 7:
			if together >> (6 - i) & 1:
				p.groups[-1] += 1
			else:
				p.groups.append(1)
		return p.bands < _short.size()
	p.bands = _read(6)
	return p.bands < _long.size() and _read(1) == 0


func _part(p: OurPart, like: OurPart) -> bool:
	var loud := _read(8)
	if like == null:
		if not _window(p):
			return false
	elif like != p:
		p.sequence = like.sequence
		p.shape = like.shape
		p.bands = like.bands
		p.groups = like.groups
	var is_short := p.sequence == SHORT_ONES
	var count := p.groups.size() * p.bands
	p.books.resize(count)
	p.steps.resize(count)
	# Which table each band uses.
	var wide := 3 if is_short else 5
	for g in p.groups.size():
		var band := 0
		while band < p.bands:
			var book := _read(4)
			var long := 0
			var more := (1 << wide) - 1
			while more == (1 << wide) - 1:
				more = _read(wide)
				long += more
				if _at > _end:
					return false
			if book == 12 or band + long > p.bands or long == 0:
				return false
			for i in range(band, band + long):
				p.books[g * p.bands + i] = book
			band += long
	# How large the steps are.
	var step := loud
	var side := 0
	var noise := loud - 90
	var first := true
	var most: int = _steps[-1]
	for i in count:
		var book := p.books[i]
		if book == 0:
			continue
		if book == NOISE and first:
			first = false
			noise += _read(9) - 256
			p.steps[i] = noise
			continue
		var x := _steps[_read(most)]
		_at -= most - (x & 31)
		x = (x >> 5) - 60
		if book == NOISE:
			noise += x
			p.steps[i] = noise
		elif book > NOISE:
			side += x
			p.steps[i] = side
		else:
			step += x
			if step < 0 or step > 255:
				return false
			p.steps[i] = step
		if absi(p.steps[i]) > 400:
			return false
	var pulses := []
	if _read(1) == 1:
		if is_short:
			return false
		var many := _read(2) + 1
		var start := _read(6)
		if start >= _long.size():
			return false
		var at := _long[start]
		for i in many:
			at += _read(5)
			pulses.append([at, _read(4)])
			if at >= 1024:
				return false
	if _read(1) == 1:
		_filters(p, is_short)
	if _read(1) == 1:
		_wrong = OTHER
		return false
	if _at > _end or not _numbers(p, is_short) or _at > _end:
		return false
	for one in pulses:
		_add_pulse(p, one[0], one[1])
	return true


func _filters(p: OurPart, is_short: bool) -> void:
	var bands: PackedInt32Array = _short if is_short else _long
	var most: int = mini((tables.SHAPED_SHORT if is_short else tables.SHAPED_LONG)[_row], p.bands)
	for window in 8 if is_short else 1:
		var many := _read(1 if is_short else 2)
		var fine := _read(1) if many > 0 else 0
		var top := bands.size() - 1
		for i in many:
			var long := _read(4 if is_short else 6)
			var order := _read(3 if is_short else 5)
			var bottom := maxi(0, top - long)
			if order > 0:
				var down := _read(1)
				var bits := fine + 3 - _read(1)
				var a := PackedFloat32Array([1.0])
				for k in order:
					var x := _read(bits)
					if x >= 1 << (bits - 1):
						x -= 1 << bits
					var turned := sin(x / (((1 << (fine + 2)) + (-0.5 if x >= 0 else 0.5)) / (PI / 2.0)))
					var next := a.duplicate()
					next.append(turned)
					for m in range(1, k + 1):
						next[m] = a[m] + turned * a[k + 1 - m]
					a = next
				var from := bands[mini(bottom, most)] + window * 128
				var to := bands[mini(top, most)] + window * 128
				if to > from and order <= 20:
					p.filters.append([from, to, down, a])
			top = bottom


# Noise that was packed as a filter over the numbers.
static func _shaped(numbers: PackedFloat32Array, f: Array) -> void:
	var a: PackedFloat32Array = f[3]
	var step := -1 if f[2] else 1
	var at: int = f[1] - 1 if f[2] else f[0]
	for i in f[1] - f[0]:
		var x := numbers[at]
		for k in range(1, mini(i, a.size() - 1) + 1):
			x -= a[k] * numbers[at - k * step]
		numbers[at] = x
		at += step


func _numbers(p: OurPart, is_short: bool) -> bool:
	var out := PackedFloat32Array()
	out.resize(1024)
	var bands: PackedInt32Array = _short if is_short else _long
	var w := _w
	var bit := _at
	var window := 0
	for g in p.groups.size():
		for band in p.bands:
			var i := g * p.bands + band
			var book := p.books[i]
			if book == 0 or book > NOISE:
				continue
			var from := window * 128 + bands[band]
			var wide := bands[band + 1] - bands[band]
			if book == NOISE:
				for k in p.groups[g]:
					_noise(out, from + k * 128, wide, pow(2.0, p.steps[i] * 0.25))
				continue
			var loud := pow(2.0, (p.steps[i] - 100) * 0.25)
			var words: PackedInt32Array = _words[book - 1]
			var values: PackedFloat32Array = _values[book - 1]
			var most := words[-1]
			var mask := (1 << most) - 1
			var has_sign: bool = HAS_SIGN[book - 1]
			var each: int = WIDE[book - 1]
			for k in p.groups[g]:
				for at in range(from + k * 128, from + k * 128 + wide, each):
					var spot := bit >> 5
					var x := words[((w[spot] << 32) | (w[spot + 1] & 0xffffffff)) >> (64 - (bit & 31) - most) & mask]
					bit += x & 31
					x >>= 5
					if x == 0 and not has_sign:
						continue
					x *= each
					if has_sign:
						for n in each:
							out[at + n] = values[x + n] * loud
						continue
					# The signs of all that aren't 0 stand behind the word, and very large numbers behind those.
					for n in each:
						var v := values[x + n]
						if v != 0.0:
							v *= 1.0 - 2.0 * (w[bit >> 5] >> (31 - (bit & 31)) & 1)
							bit += 1
						out[at + n] = v * loud
					if book == 11:
						for n in 2:
							if values[x + n] > 40.0:         # 16, so what follows is the number itself
								_at = bit
								var long := 4
								while _read(1) == 1:
									long += 1
									if long > 12:
										return false
								var big := (1 << long) + _read(long)
								bit = _at
								out[at + n] = signf(out[at + n]) * pow(big, 4.0 / 3.0) * loud
			if bit > _end:
				return false
		window += p.groups[g]
	_at = bit
	p.numbers = out
	return true


func _noise(out: PackedFloat32Array, from: int, wide: int, loud: float) -> void:
	var sum := 0.0
	for i in range(from, from + wide):
		_random = _random * 1664525 + 1013904223 & 0xffffffff
		var x := _random / 2147483648.0 - 1.0
		out[i] = x
		sum += x * x
	loud /= sqrt(maxf(sum, 0.000001))
	for i in range(from, from + wide):
		out[i] *= loud


func _add_pulse(p: OurPart, at: int, much: int) -> void:
	var band := _long.bsearch(at, false) - 1
	if band >= p.bands:
		return
	var book := p.books[band]
	if book == 0 or book >= NOISE:
		return
	var loud := pow(2.0, (p.steps[band] - 100) * 0.25)
	var now := p.numbers[at] / loud
	var x := roundf(pow(absf(now), 0.75)) + much
	p.numbers[at] = (1.0 if now > 0.0 else -1.0) * pow(x, 4.0 / 3.0) * loud


# Two channels can be told as what both have and what is different, or as one with a direction.
func _from_middle(a: OurPart, b: OurPart, middle: PackedByteArray) -> void:
	var is_short := a.sequence == SHORT_ONES
	var bands: PackedInt32Array = _short if is_short else _long
	var left := a.numbers
	var right := b.numbers
	var window := 0
	for g in a.groups.size():
		for band in a.bands:
			var i := g * a.bands + band
			var book := b.books[i]
			if book > NOISE:
				var much := pow(0.5, b.steps[i] * 0.25) * (1.0 if book == SAME else -1.0) * (-1.0 if middle[i] else 1.0)
				for k in a.groups[g]:
					for at in range((window + k) * 128 + bands[band], (window + k) * 128 + bands[band + 1]):
						right[at] = left[at] * much
			elif middle[i] and book < NOISE and a.books[i] < NOISE:
				for k in a.groups[g]:
					for at in range((window + k) * 128 + bands[band], (window + k) * 128 + bands[band + 1]):
						var x := left[at]
						left[at] = x + right[at]
						right[at] = x - right[at]
		window += a.groups[g]
	a.numbers = left
	b.numbers = right


# --- From numbers to sound -----------------------------------------------------------------------------

func _sound(c: int, p: OurPart) -> PackedFloat32Array:
	var out: PackedFloat32Array = _overlap[c]
	var next := PackedFloat32Array()
	next.resize(1024)
	var rises: PackedFloat32Array = _windows.long[_shape_before[c]]
	var falls: PackedFloat32Array = _windows.long[p.shape]
	var rises_short: PackedFloat32Array = _windows.short[_shape_before[c]]
	var falls_short: PackedFloat32Array = _windows.short[p.shape]
	_shape_before[c] = p.shape
	if p.sequence == SHORT_ONES:
		var all := PackedFloat32Array()
		all.resize(2048)
		for k in 8:
			var z := _to_time(p.numbers.slice(k * 128, k * 128 + 128), 256)
			var from := 448 + k * 128
			var rise := rises_short if k == 0 else falls_short
			for i in 128:
				all[from + i] += z[i] * rise[i]
				all[from + 128 + i] = z[128 + i] * falls_short[127 - i]
		for i in 1024:
			out[i] += all[i]
		_overlap[c] = all.slice(1024)
		return out
	var z := _to_time(p.numbers, 2048)
	if p.sequence == LONG_STOP:
		for i in 128:
			out[448 + i] += z[448 + i] * rises_short[i]
		for i in range(576, 1024):
			out[i] += z[i]
	else:
		for i in 1024:
			out[i] += z[i] * rises[i]
	if p.sequence == LONG_START:
		for i in 448:
			next[i] = z[1024 + i]
		for i in 128:
			next[448 + i] = z[1472 + i] * falls_short[127 - i]
	else:
		for i in 1024:
			next[i] = z[1024 + i] * falls[1023 - i]
	_overlap[c] = next
	return out


static func _turns_for(n: int) -> Dictionary:
	var quarter := n / 4
	var first: Array[Transform2D] = []
	for k in quarter:
		first.append(Transform2D(TAU * (k + 0.125) / n, Vector2.ZERO))
	var some: Array[Transform2D] = []
	for k in quarter / 2:
		some.append(Transform2D(TAU * k / quarter, Vector2.ZERO))
	var bits := int(round(log(quarter) / log(2)))
	var order := PackedInt32Array()
	for i in quarter:
		var x := 0
		for k in bits:
			x |= (i >> k & 1) << (bits - 1 - k)
		order.append(x)
	return {"first": first, "some": some, "order": order}


# The inverse of the cosine transform that all of these formats use, by way of a Fourier transform of a quarter of its length.
func _to_time(x: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var half := n / 2
	var quarter := n / 4
	var eighth := n / 8
	var first: Array[Transform2D] = _turns[n].first
	var some: Array[Transform2D] = _turns[n].some
	var order: PackedInt32Array = _turns[n].order
	var z := PackedVector2Array()
	z.resize(quarter)
	for k in quarter:
		z[order[k]] = first[k] * Vector2(x[half - 1 - 2 * k], x[2 * k])
	# The first two rounds turn by nothing or by a quarter.
	for i in range(0, quarter, 4):
		var a := z[i]
		var b := z[i + 1]
		var c := z[i + 2]
		var d := z[i + 3]
		var e := a + b
		var f := a - b
		var g := c + d
		var h := c - d
		h = Vector2(-h.y, h.x)
		z[i] = e + g
		z[i + 1] = f + h
		z[i + 2] = e - g
		z[i + 3] = f - h
	var wide := 4
	while wide < quarter:
		var stride := quarter / (wide * 2)
		for k in wide:
			var turn := some[k * stride]
			for i in range(k, quarter, wide * 2):
				var t := turn * z[i + wide]
				var a := z[i]
				z[i] = a + t
				z[i + wide] = a - t
		wide *= 2
	var out := PackedFloat32Array()
	out.resize(n)
	var much := 2.0 / n
	for k in quarter:
		z[k] = first[k] * z[k] * much
	for k in eighth:
		var a := z[eighth + k]
		var b := z[eighth - 1 - k]
		var c := z[k]
		var d := z[quarter - 1 - k]
		var i := 2 * k
		out[i] = a.y
		out[i + 1] = -b.x
		out[quarter + i] = c.x
		out[quarter + i + 1] = -d.y
		out[half + i] = a.x
		out[half + i + 1] = -b.y
		out[half + quarter + i] = -c.y
		out[half + quarter + i + 1] = d.x
	return out
