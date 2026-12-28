extends RefCounted
## One long recording with many lines in it, cut into one clip for each line. Whoever records everything in one go, or has a program read
## a whole page, gets such a file. The cuts lie in pauses, and which pauses count comes from how long each line should take.
##
## The sound itself isn't changed: a .wav keeps its samples and an .mp3 its frames, so nothing gets worse and nothing has to be packed anew.
## Only what format/media.gd has looked through may come in here.

const STEP := 0.01                      # seconds. The loudness (0 to 1) is known for each of these
const SHORTEST_PAUSE := 0.12
const OVER_NOISE := 2.8                 # so much louder than the room is somebody who speaks
const STILL := 6.0                      # and so much louder it has to be for each swell of the noise to stay below that
const CALM := 4                         # steps before and after a moment that are taken together with it
const BESIDE := 0.12                    # what stays of the silence before and after a line
const MOST_LINES := 300
const MOST_PAUSES := 1500
const LONG_PAUSE := 0.85                # seconds to say these words
const FEWEST_TO_TELL := 5               # with fewer lines the same length can be chance
const MOST_OFF := 0.6                   # how badly these words may fit in between, on average
const PATIENCE := 12000000              # steps for finding the best cuts


# --- The pauses ----------------------------------------------------------------------------------

## The pauses: [[from, to]] in seconds, with those at the very beginning and end. A noise in the room counts as silence, too.
static func pauses(loud: PackedFloat32Array) -> Array:
	var out := []
	if loud.is_empty():
		return out
	var levels := _levels(loud)
	if levels.noise * STILL > levels.voice * 0.03:
		# A noise swells and fades, and each swell would end a pause. Taken together with its neighbours it is steadier.
		loud = _calmer(loud)
		levels = _levels(loud)
	var limit := clampf(levels.noise * OVER_NOISE, levels.voice * 0.03, levels.voice * 0.25)
	var from := -1
	for i in loud.size() + 1:
		var quiet := i < loud.size() and loud[i] < limit
		if quiet and from < 0:
			from = i
		elif not quiet and from >= 0:
			if (i - from) * STEP >= SHORTEST_PAUSE or from == 0 or i == loud.size():
				out.append([snappedf(from * STEP, STEP), snappedf(i * STEP, STEP)])
			from = -1
	return out


# How loud it is where nobody speaks, and where somebody does. A room with a fan is louder than a program's silence.
static func _levels(loud: PackedFloat32Array) -> Dictionary:
	var around := PackedFloat32Array()
	for i in range(0, loud.size() - 6, 6):
		around.append(maxf(maxf(maxf(loud[i], loud[i + 1]), maxf(loud[i + 2], loud[i + 3])), maxf(loud[i + 4], loud[i + 5])))
	if around.is_empty():
		return {"noise": 0.0, "voice": 0.0}
	around.sort()
	return {"noise": around[around.size() / 20], "voice": around[around.size() * 9 / 10]}


# Each moment as loud as it is on average from CALM steps before to CALM after it.
static func _calmer(loud: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(loud.size())
	var sum := 0.0
	for i in loud.size() + CALM:
		sum += loud[i] if i < loud.size() else 0.0
		sum -= loud[i - CALM * 2 - 1] if i > CALM * 2 else 0.0
		if i >= CALM:
			out[i - CALM] = sum / (mini(i, loud.size() - 1) - maxi(i - CALM * 2, 0) + 1)
	return out


# --- Where to cut --------------------------------------------------------------------------------

## The best way to cut this into as many pieces as there are texts, in order: [[from, to]] in seconds, one for each. [] if there
## aren't enough pauses. `should` is how long each line should take.
static func pieces(loud: PackedFloat32Array, should: Array) -> Array:
	return best(loud.size() * STEP, pauses(loud), should).pieces


## The same for a recording of this length whose pauses are known, with how badly it fits: {"pieces", "off"}. `off` is for each line, on
## average, so that it can be compared between texts of any length. INF if there is no way at all.
static func best(length: float, pauses_: Array, should: Array) -> Dictionary:
	var none := {"pieces": [], "off": INF}
	var count := should.size()
	if count < 1 or count > MOST_LINES or length <= 0.0:
		return none
	var gaps := pauses_.duplicate()
	var begins := 0.0
	var ends := length
	if not gaps.is_empty() and gaps[0][0] == 0.0:
		begins = gaps.pop_front()[1]
	if not gaps.is_empty() and gaps[-1][1] >= ends - STEP * 0.5:
		ends = gaps.pop_back()[0]
	if ends <= begins or gaps.size() < count - 1:
		return none
	# Of far too many pauses only the longer ones count.
	if gaps.size() > MOST_PAUSES:
		var by_length := gaps.duplicate()
		by_length.sort_custom(func(a: Array, b: Array) -> bool: return a[1] - a[0] > b[1] - b[0])
		gaps = by_length.slice(0, MOST_PAUSES)
		gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var last := gaps.size() + 1
	var from := PackedFloat32Array([begins])        # where a piece begins that follows pause i - 1
	var to := PackedFloat32Array([0.0])             # where a piece ends before pause i - 1
	var good := PackedFloat32Array([0.0])           # what a cut there costs
	# The pauses between lines are as many as there are cuts, and mostly the longest ones.
	var lengths := gaps.map(func(g: Array) -> float: return g[1] - g[0])
	var sorted := lengths.duplicate()
	sorted.sort()
	var usual: float = sorted[sorted.size() - maxi(1, ceili((count - 1) * 0.5))] if not sorted.is_empty() else 1.0
	for i in gaps.size():
		from.append(gaps[i][1])
		to.append(gaps[i][0])
		good.append(clampf(log(usual / maxf(lengths[i], 0.01)), 0.0, 3.0))
	from.append(ends)
	to.append(ends)
	good.append(0.0)
	var silent := 0.0
	for i in gaps.size():
		silent += lengths[i]
	var all_should := 0.0
	for s in should:
		all_should += s
	# These speakers may be faster or slower than most.
	var scale := clampf((ends - begins - silent * 0.6) / maxf(all_should, 0.1), 0.4, 2.5)
	var cost := PackedFloat32Array()
	cost.resize(last + 1)
	cost.fill(INF)
	cost[0] = 0.0
	var back: Array[PackedInt32Array] = []
	var steps := 0
	for n in count:
		var next := PackedFloat32Array()
		next.resize(last + 1)
		next.fill(INF)
		var came := PackedInt32Array()
		came.resize(last + 1)
		var long: float = should[n] * scale
		var most := long * 5.0 + 3.0
		for b in range(n + 1, last + 1 if n == count - 1 else last - (count - 1 - n) + 1):
			if n == count - 1 and b != last:
				continue
			for a in range(b - 1, n - 1, -1):
				steps += 1
				var takes := to[b] - from[a]
				if takes > most and a < b - 1:
					break
				if cost[a] == INF:
					continue
				var x := log((maxf(takes, 0.05) + 0.3) / (long + 0.3))
				var c := cost[a] + minf(x * x * 3.0, 12.0) + good[b]
				if c < next[b]:
					next[b] = c
					came[b] = a
		if steps > PATIENCE:
			return none
		cost = next
		back.append(came)
	if cost[last] == INF:
		return none
	var out := []
	var b := last
	for n in range(count - 1, -1, -1):
		var a := back[n][b]
		out.push_front([snappedf(from[a], STEP), snappedf(to[b], STEP)])
		b = a
	return {"pieces": out, "off": cost[last] / count}


## Some programs read "long pause" out loud instead of making one. Then the same words stand between all lines, always about as long.
## Gives the pauses with these words as a part of them, or [] if it isn't so.
static func said_between(length: float, gaps: Array, should: Array) -> Array:
	if should.size() < FEWEST_TO_TELL or gaps.size() > MOST_PAUSES:
		return []
	# As if these words were lines, too.
	var both := []
	for s in should:
		both.append_array([s, LONG_PAUSE])
	both.pop_back()
	var made := best(length, gaps, both)
	if made.off > MOST_OFF:
		return []
	var words := range(1, made.pieces.size(), 2).map(func(i: int) -> Array: return made.pieces[i])
	var lengths := words.map(func(w: Array) -> float: return w[1] - w[0])
	lengths.sort()
	var usual: float = lengths[lengths.size() / 2]
	if lengths.filter(func(l: float) -> bool: return absf(log(l / usual)) < 0.2).size() < lengths.size() * 0.8:
		return []
	var out := []
	var at := 0
	for i in gaps.size():
		while at < words.size() and words[at][1] < gaps[i][0] - STEP * 0.5:
			at += 1
		if at < words.size() and not out.is_empty() and absf(words[at][1] - gaps[i][0]) < STEP:
			out[-1] = [out[-1][0], gaps[i][1]]
		else:
			out.append(gaps[i])
	return out


## The same pieces with a little of the silence around them, never into a neighbour.
static func with_air(all: Array, length: float) -> Array:
	var out := []
	for i in all.size():
		var before: float = all[i - 1][1] if i > 0 else 0.0
		var after: float = all[i + 1][0] if i < all.size() - 1 else length
		out.append([maxf(all[i][0] - BESIDE, (all[i][0] + before) / 2.0 if i > 0 else 0.0), minf(all[i][1] + BESIDE, (all[i][1] + after) / 2.0 if i < all.size() - 1 else length)])
	return out


# --- Cutting -------------------------------------------------------------------------------------

## A piece of a .wav or an .mp3 as a file of its own, or nothing if this kind can't be cut.
static func cut(bytes: PackedByteArray, from: float, to: float) -> PackedByteArray:
	if bytes.size() < 44 or to <= from:
		return PackedByteArray()
	if bytes.slice(0, 4).get_string_from_ascii() == "RIFF":
		return _cut_wav(bytes, from, to)
	return _cut_mp3(bytes, from, to)


static func can_cut(file: String) -> bool:
	return file.get_extension().to_lower() in ["wav", "mp3"]


static func _cut_wav(b: PackedByteArray, from: float, to: float) -> PackedByteArray:
	var at := 12
	var format := PackedByteArray()
	while at + 8 <= b.size():
		var kind := b.slice(at, at + 4).get_string_from_ascii()
		var size := b.decode_u32(at + 4)
		if kind == "fmt " and size >= 16 and at + 24 <= b.size():
			format = b.slice(at + 8, at + 24)
		elif kind == "data" and not format.is_empty():
			var rate := format.decode_u32(4)
			var each := format.decode_u16(12)
			var there := mini(size, b.size() - at - 8)
			if rate < 1 or each < 1:
				return PackedByteArray()
			var first := clampi(int(from * rate), 0, there / each)
			var last := clampi(ceili(to * rate), first, there / each)
			var data := b.slice(at + 8 + first * each, at + 8 + last * each)
			var head := "RIFF".to_ascii_buffer()
			head.resize(8)
			head.encode_u32(4, 36 + data.size() + data.size() % 2)
			head.append_array("WAVEfmt ".to_ascii_buffer())
			head.resize(20)
			head.encode_u32(16, 16)
			head.append_array(format)
			head.append_array("data".to_ascii_buffer())
			head.resize(44)
			head.encode_u32(40, data.size())
			head.append_array(data)
			if data.size() % 2 == 1:
				head.append(0)
			return head if not data.is_empty() else PackedByteArray()
		at += 8 + size + size % 2
	return PackedByteArray()


static func _cut_mp3(b: PackedByteArray, from: float, to: float) -> PackedByteArray:
	var at := 0
	if b.slice(0, 3).get_string_from_ascii() == "ID3":
		at = 10 + ((b[6] & 127) << 21 | (b[7] & 127) << 14 | (b[8] & 127) << 7 | b[9] & 127)
	var time := 0.0
	var out := PackedByteArray()
	var is_first := true
	while at + 4 <= b.size():
		var f := _frame(b, at)
		if f.is_empty():
			break
		if is_first:
			is_first = false
			# The first one often holds only a count of all others, which would be wrong for a piece.
			var head := b.slice(at, mini(at + f.size, at + 64)).hex_encode()
			if head.contains("58696e67") or head.contains("496e666f") or head.contains("56425249"):
				at += f.size
				continue
		if at + f.size > b.size() or time >= to:
			break
		if time + f.seconds > from:
			out.append_array(b.slice(at, at + f.size))
		time += f.seconds
		at += f.size
	return out


# One frame of an .mp3: {"size", "seconds"}, or {} if there is none.
static func _frame(b: PackedByteArray, at: int) -> Dictionary:
	if b[at] != 0xff or b[at + 1] & 0xe0 != 0xe0:
		return {}
	var version := b[at + 1] >> 3 & 3             # 3 is the first, 2 the second, 0 the one for low rates
	var rate_at := b[at + 2] >> 2 & 3
	var bits_at := b[at + 2] >> 4
	if b[at + 1] >> 1 & 3 != 1 or version == 1 or rate_at == 3 or bits_at == 0 or bits_at == 15:
		return {}
	var rate: int = [44100, 48000, 32000][rate_at] >> (0 if version == 3 else (1 if version == 2 else 2))
	var bits: int = ([0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320] if version == 3 else [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160])[bits_at] * 1000
	var samples := 1152 if version == 3 else 576
	return {"size": samples / 8 * bits / rate + (b[at + 2] >> 1 & 1), "seconds": float(samples) / rate}
