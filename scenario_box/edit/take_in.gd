extends RefCounted
## Turns a sound from the maker's PC into one that may lie in a pack: .ogg and .mp3 stay as they are, without titles and pictures
## in an .mp3. Every .wav becomes a plain one with 16 bits. AIFF, FLAC, .m4a (AAC and ALAC) and .wav of other kinds become a .wav, too,
## because the game can't play them. In the end `from_file` packs every .wav as a .qoa, which has a fifth of its size. Knows neither window nor game, and trusts nothing in the file: it can come from the internet.

const MOST_RATE := 48000
const HARDLY := 100                  # of 32,768: what a socket without a microphone hums
const MOST_FLAC := 32000000         # samples of all channels together: a song of five and a half minutes, which takes about 20 seconds
const TOO_LONG := "This sound is too long to be unpacked here: at most five and a half minutes. Save it as .ogg or .mp3."
const DAMAGED := "This sound file is damaged. Save it once more."
const PACKED := "This .wav is packed in a way that the game can't play. Save it as plain PCM with 16 bits."

const SOUNDS := ["ogg", "mp3", "wav", "flac", "aif", "aiff", "aifc", "m4a", "aac", "mp4", "qoa"]      # endings that are worth a look
const PICTURES := ["png", "jpg", "jpeg"]
const MOST_BYTES := 128 * 1024 * 1024     # of a file on the PC. What comes out of it has limits of its own
const MOST_PICTURE := 32 * 1024 * 1024
const MOST_SPOKEN := 180.0          # seconds. What is longer isn't somebody who speaks, so nobody evens it out

var media: GDScript                 # format/media.gd
var clips: GDScript                 # edit/clips.gd, for `from_file`
var m4a: GDScript                   # edit/m4a.gd with its `tables`, only if a file `needs_m4a`
var m4a_tables: GDScript
var unzip: GDScript                 # share/unzip.gd, for what lies in a .zip
var stopped := Callable()           # whether nobody waits for it any more: some files take seconds
var most_sound := 20 * 1024 * 1024  # bytes of a sound in a pack


## A file from the maker's PC as it may lie in the pack: {"path", "why", "kind", "data", "evened", "soft"}. `why` is a sentence, or a key that
## begins with "media.". `evened` is the entry for "clips" that would fit it if somebody speaks there. Touches nothing else, so
## several of these can run beside the window at once.
func from_file(path: String) -> Dictionary:
	var out := {"path": path, "why": "", "kind": "", "data": PackedByteArray(), "evened": {}, "soft": ""}
	var ending := path.get_extension().to_lower()
	var is_picture := ending in PICTURES
	if ending == "zip":
		out.why = "media.zip"        # one with something in it never comes here
	elif not is_picture and not ending in SOUNDS:
		out.why = "media.opus" if ending == "opus" else "media.other_kind"
	if out.why != "":
		return out
	var file := bytes_of(path, MOST_PICTURE if is_picture else MOST_BYTES)
	out.why = file.why
	if out.why != "":
		return out
	var b: PackedByteArray = file.data
	if is_picture:
		var image: Image = media.image_from(b)
		if image == null:
			out.why = "media.no_picture"
		else:
			out.kind = "png"
			out.data = media.smaller(image).save_png_to_buffer()
		return out
	var x := take(b)
	if x.why == "" and x.kind == "wav":
		x.kind = "qoa"
		x.data = media.qoa_from(x.data)
	out.why = x.why
	if x.why == "" and x.data.size() > most_sound:
		out.why = "media.too_large" if x.kind != "qoa" else "media.too_large_wav"
	if out.why != "":
		return out
	out.kind = x.kind
	out.data = x.data
	var stream: AudioStream = media.sound_from(x.data)
	if stream != null and stream.get_length() <= MOST_SPOKEN:
		var about := {}
		var levels: PackedFloat32Array = media.loudness_over_time(stream, clips.STEP, about)
		var heard := {"levels": levels, "peak": about.get("peak", 0.0), "peaks": about.get("peaks", PackedFloat32Array())}
		out.evened = clips.evened(heard, stream.get_length())
		var stays: Dictionary = clips.within(heard, out.evened.get("from", 0.0), out.evened.get("to", stream.get_length()))
		out.soft = clips.stays_soft(stays.levels, stays.peak)
	return out


## What is in a file on the PC, or in one of `in_zip`: {"why", "data"}.
func bytes_of(path: String, most: int) -> Dictionary:
	var end := path.to_lower().find(".zip/") + 4
	var of_zip := end > 4 and not FileAccess.file_exists(path)
	var size := 0
	var zip: RefCounted = null
	if of_zip:
		zip = unzip.new()
		size = zip.names.get(path.substr(end + 1), 0) if zip.open(path.left(end)) else 0
	else:
		# `get_size` says 0 for what lies inside the World Editor's program, as ready-made music does.
		var there := FileAccess.open(path, FileAccess.READ)
		size = there.get_length() if there != null else 0
	if size <= 0 or size > most:
		return {"why": "media.unreadable" if size <= 0 else "media.too_large", "data": PackedByteArray()}
	var data: Variant = zip.bytes(path.substr(end + 1)) if of_zip else FileAccess.get_file_as_bytes(path)
	return {"why": "", "data": data} if data is PackedByteArray else {"why": "media.unreadable", "data": PackedByteArray()}


## The sounds and pictures in a .zip, each with a path that goes on inside of it: "/home/me/clips.zip/gate_1.mp3". A whole
## scenario isn't a bundle of clips, so it has none.
static func in_zip(path: String, reads: GDScript, most: int) -> Array:
	var zip: RefCounted = reads.new()
	if not zip.open(path) or zip.names.keys().any(func(n: String) -> bool: return n.get_file().to_lower() == "pack.json"):
		return []
	# A Mac adds files whose names begin with a dot.
	var some: Array = zip.names.keys().filter(func(n: String) -> bool: return n.get_extension().to_lower() in SOUNDS + PICTURES and not n.get_file().begins_with("."))
	some.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return some.slice(0, most).map(func(n: String) -> String: return path + "/" + n)


## Whether this one is unpacked by m4a.gd, which is large and not needed for anything else.
static func needs_m4a(path: String) -> bool:
	return path.get_extension().to_lower() in ["m4a", "aac", "mp4"]


## {"why", "kind", "data", "from"}. `from` is what it was before, "" if it only was looked through.
func take(b: PackedByteArray) -> Dictionary:
	var head := b.slice(0, 4).get_string_from_ascii()
	var other := {}
	var from := ""
	if head == "fLaC":
		from = "FLAC"
		var one := OurFlac.new()
		one.stopped = stopped
		other = one.unpack(b)
	elif head == "FORM" and b.size() > 12 and b.slice(8, 11).get_string_from_ascii() == "AIF":
		from = "AIFF"
		other = _aiff(b)
	elif b.size() > 12 and b.slice(8, 12).get_string_from_ascii() == "WAVE" and head in ["RIFF", "RF64"]:
		other = _packed_wav(b)
		from = "" if other.is_empty() else "WAV"
	elif m4a != null and b.size() > 12 and (b.slice(4, 8).get_string_from_ascii() == "ftyp" or b[0] == 0xff and b[1] & 0xf6 == 0xf0):
		from = "AAC"
		var one: RefCounted = m4a.new()
		one.tables = m4a_tables
		one.stopped = stopped
		other = one.unpack(b)
	if not other.is_empty():
		if other.get("why", "") != "":
			return {"why": other.why, "kind": "", "data": PackedByteArray(), "from": from}
		b = media.wav_file(other.samples, other.rate, other.channels, other.get("bits", 16), other.get("float", false))
	var x: Dictionary = media.look_through(b)
	var out := {"why": x.why, "kind": x.kind, "data": x.data, "from": from}
	if x.why == "" and x.kind == "wav":
		out.data = _plain(x)
	return out


# 16 bits, no more samples a second than anybody hears, and one channel if there is only one voice.
func _plain(x: Dictionary) -> PackedByteArray:
	var samples: PackedByteArray = x.samples
	var rate: int = x.rate
	if x.bits != 16 or rate > MOST_RATE:
		var made := AudioStreamWAV.load_from_buffer(x.data, {"force/max_rate": true, "force/max_rate_hz": MOST_RATE})
		samples = made.data
		rate = made.mix_rate
		if made.format == AudioStreamWAV.FORMAT_8_BITS:
			var wide := PackedByteArray()
			wide.resize(samples.size() * 2)
			for i in samples.size():
				wide[i * 2 + 1] = samples[i]
			samples = wide
	if x.channels == 2:
		var one := _one_of_two(samples)
		if not one.is_empty():
			return media.wav_file(one, rate, 1)
	return media.wav_file(samples, rate, x.channels)


# Many programs save a voice twice, once for each ear, or on one side only, when the microphone was in the first of two sockets.
# Then players would hear it in one ear. {} for a sound that is different on both sides.
static func _one_of_two(samples: PackedByteArray) -> PackedByteArray:
	var both := samples.to_int32_array()
	var left := 0
	var right := 0
	var apart := 0
	for x in both:
		var a := x << 48 >> 48
		var b := x >> 16
		left = maxi(left, absi(a))
		right = maxi(right, absi(b))
		apart = maxi(apart, absi(a - b))
		if apart > HARDLY and left > HARDLY and right > HARDLY:
			return PackedByteArray()
	# One of the two is as good as silent, or both are as good as the same.
	var from := 2 if right > left else 0
	var out := PackedByteArray()
	out.resize(both.size() * 2)
	for i in both.size():
		out.encode_u16(i * 2, samples.decode_u16(i * 4 + from))
	return out


# --- .wav of other kinds ---------------------------------------------------------------------------

# {} for a plain one, which media.gd reads by itself.
static func _packed_wav(b: PackedByteArray) -> Dictionary:
	var at := 12
	var form := 0
	var channels := 0
	var rate := 0
	var block := 0
	var bits := 0
	var parts := 0
	while at + 8 <= b.size() and parts < 1000:
		var name_ := b.decode_u32(at)
		var size := b.decode_u32(at + 4)
		var room := b.size() - at - 8
		at += 8
		parts += 1
		if name_ == 0x20746d66 and size >= 16 and size <= room:
			form = b.decode_u16(at)
			channels = b.decode_u16(at + 2)
			rate = b.decode_u32(at + 4)
			block = b.decode_u16(at + 12)
			bits = b.decode_u16(at + 14)
			if form == 0xfffe and size >= 26:
				form = b.decode_u16(at + 24)
			if channels < 1 or channels > 2 or rate < 8000 or rate > 96000 or not form in [1, 3, 6, 7, 17]:
				return {}
		elif name_ == 0x61746164 and form != 0:
			var data := b.slice(at, at + mini(size, room))
			match form:
				6, 7: return {"samples": _telephone(data, form == 6), "rate": rate, "channels": channels}
				17: return _ima(data, rate, channels, block)
			if b[0] == 0x52 and b[1] == 0x46:             # RF64, for sizes that don't fit in here. The sound itself is plain
				return {"samples": data, "rate": rate, "channels": channels, "bits": bits, "float": form == 3} if bits in [8, 16, 24, 32, 64] else {"why": PACKED}
			return {}
		at += size + (size & 1)
	return {}


# A-law and mu-law, as telephones have it: one byte for each sample.
static func _telephone(data: PackedByteArray, a_law: bool) -> PackedByteArray:
	var table := PackedInt32Array()
	for i in 256:
		var x := i ^ (0x55 if a_law else 0xff)
		var high := x >> 4 & 7
		var value := (x & 15) << 4
		if a_law:
			value = value + 8 if high == 0 else (value + 0x108) << (high - 1)
		else:
			value = (((x & 15) << 3) + 0x84 << high) - 0x84
		table.append(value if (x & 0x80 != 0) == a_law else -value)
	var out := PackedByteArray()
	out.resize(data.size() * 2)
	for i in data.size():
		out.encode_s16(i * 2, table[data[i]])
	return out


const IMA_STEPS := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130,
	143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878,
	2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818,
	18500, 20350, 22385, 24623, 27086, 29794, 32767]
const IMA_NEXT := [-1, -1, -1, -1, 2, 4, 6, 8]


# IMA ADPCM: four bits for each sample, in blocks that each begin anew.
static func _ima(data: PackedByteArray, rate: int, channels: int, block: int) -> Dictionary:
	if block < 4 * channels + 4 or (block - 4 * channels) % (4 * channels) != 0:
		return {"why": DAMAGED}
	var in_block := (block - 4 * channels) * 2 / channels + 1
	var blocks := data.size() / block
	if blocks * in_block * channels > MOST_FLAC:
		return {"why": TOO_LONG}
	var out := PackedByteArray()
	out.resize(blocks * in_block * channels * 2)
	var steps := PackedInt32Array(IMA_STEPS)
	var next := PackedInt32Array(IMA_NEXT)
	for n in blocks:
		var from := n * block
		var to := n * in_block * channels * 2
		for c in channels:
			var value := data.decode_s16(from + 4 * c)
			var index := clampi(data[from + 4 * c + 2], 0, 88)
			out.encode_s16(to + 2 * c, value)
			var spot := to + 2 * c + 2 * channels
			var at := from + 4 * channels + 4 * c
			while at < from + block:
				var eight := data.decode_u32(at)
				for i in 8:
					var x := eight >> (4 * i) & 15
					var step := steps[index]
					var change := step >> 3
					if x & 4: change += step
					if x & 2: change += step >> 1
					if x & 1: change += step >> 2
					value = clampi(value - change if x & 8 else value + change, -32768, 32767)
					index = clampi(index + next[x & 7], 0, 88)
					out.encode_s16(spot, value)
					spot += 2 * channels
				at += 4 * channels
	return {"samples": out, "rate": rate, "channels": channels}


# --- AIFF ------------------------------------------------------------------------------------------

static func _aiff(b: PackedByteArray) -> Dictionary:
	var channels := 0
	var bits := 0
	var rate := 0
	var way := "NONE"
	var at := 12
	var parts := 0
	while at + 8 <= b.size() and parts < 1000:
		var name_ := b.slice(at, at + 4).get_string_from_ascii()
		var size := _big(b, at + 4)
		var room := b.size() - at - 8
		at += 8
		parts += 1
		if name_ == "COMM" and size >= 18 and size <= room:
			channels = b[at] << 8 | b[at + 1]
			bits = b[at + 6] << 8 | b[at + 7]
			var high := ((b[at + 8] & 127) << 8 | b[at + 9]) - 16383
			rate = _big(b, at + 10) >> (31 - high) if high >= 0 and high < 31 else 0
			if size >= 22:
				way = b.slice(at + 18, at + 22).get_string_from_ascii()
		elif name_ == "SSND" and size > 8 and bits > 0:
			if channels < 1 or channels > 2:
				return {"why": "This sound has %d channels. It needs one or two." % channels}
			if rate < 8000 or rate > 96000:
				return {"why": "This sound has %d samples a second. It needs 8,000 to 96,000." % rate}
			if not (way in ["NONE", "sowt", "twos"] and bits in [8, 16, 24, 32] or way in ["fl32", "FL32"]):
				return {"why": "This AIFF is packed in a way that can't be read here. Save it as .ogg, .mp3 or .wav."}
			var is_float := way.to_lower() == "fl32"
			var wide := 4 if is_float else bits / 8
			var from := at + 8 + mini(_big(b, at), 65536)
			var samples := b.slice(from, at + mini(size, room))
			samples.resize(samples.size() / (wide * channels) * wide * channels)
			if wide == 1:
				for i in samples.size():
					samples[i] = samples[i] ^ 128
			elif way != "sowt":
				if wide == 2:
					samples.bswap16()
				elif wide == 4:
					samples.bswap32()
				else:
					for i in range(0, samples.size(), 3):
						var first := samples[i]
						samples[i] = samples[i + 2]
						samples[i + 2] = first
			return {"samples": samples, "rate": rate, "channels": channels, "bits": wide * 8, "float": is_float}
		at += size + (size & 1)
	return {"why": DAMAGED}


static func _big(b: PackedByteArray, at: int) -> int:
	return b[at] << 24 | b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3]


# --- FLAC ------------------------------------------------------------------------------------------

## Unpacks FLAC, as its description (RFC 9639) lays it out. Slow, compared with what a program does, but it asks for no more
## memory than there are samples, and every loop ends with the file or with a block.
class OurFlac:
	var stopped := Callable()
	var b: PackedByteArray
	var at := 0                     # the next bit
	var end := 0
	var wrong := false

	func unpack(from: PackedByteArray) -> Dictionary:
		b = from
		end = b.size() * 8
		var spot := 4
		var rate := 0
		var channels := 0
		var bits := 0
		while spot + 4 <= b.size():                 # what stands in front: the first part counts, the rest are titles and pictures
			var kind := b[spot]
			var size := b[spot + 1] << 16 | b[spot + 2] << 8 | b[spot + 3]
			if kind & 127 == 0 and size >= 34 and spot + 38 <= b.size():
				rate = b[spot + 14] << 12 | b[spot + 15] << 4 | b[spot + 16] >> 4
				channels = (b[spot + 16] >> 1 & 7) + 1
				bits = ((b[spot + 16] & 1) << 4 | b[spot + 17] >> 4) + 1
				var count := _big(b, spot + 18) | (b[spot + 17] & 15) << 32
				if count * channels > MOST_FLAC:
					return {"why": TOO_LONG}
			spot += 4 + size
			if kind & 128:
				break
		if channels < 1 or bits < 8 or bits > 24:
			return {"why": DAMAGED if channels < 1 else "This FLAC has %d bits. At most 24 can be read here. Save it as .ogg, .mp3 or .wav." % bits}
		if channels > 2:
			return {"why": "This sound has %d channels. It needs one or two." % channels}
		if rate < 8000 or rate > 96000:
			return {"why": "This sound has %d samples a second. It needs 8,000 to 96,000." % rate}
		at = spot * 8
		var out := PackedByteArray()
		while at + 80 < end:
			if stopped.is_valid() and stopped.call():
				return {"why": DAMAGED}
			var block := _block(channels, bits)
			if wrong:
				break
			out.append_array(block)
			if out.size() > MOST_FLAC * 2:
				return {"why": TOO_LONG}
		if out.is_empty():
			return {"why": DAMAGED}
		return {"samples": out, "rate": rate, "channels": channels}

	# One block of all channels, with 16 bits.
	func _block(channels: int, bits: int) -> PackedByteArray:
		if read(15) != 0x7ffc:
			wrong = true
			return PackedByteArray()
		at += 1
		var length := read(4)
		var speed := read(4)
		var way := read(4)
		at += 4
		var first := read(8)                        # its number, as letters are written in UTF-8
		while first & 0xc0 == 0xc0:
			at += 8
			first = first << 1 & 0xff
		match length:
			0: wrong = true
			1: length = 192
			2, 3, 4, 5: length = 576 << (length - 2)
			6: length = read(8) + 1
			7: length = read(16) + 1
			_: length = 256 << (length - 8)
		if speed == 12: at += 8
		elif speed == 13 or speed == 14: at += 16
		at += 8
		if wrong or at >= end or way != channels - 1 and not (channels == 2 and way >= 8 and way <= 10):
			wrong = true
			return PackedByteArray()
		var all: Array[PackedInt64Array] = []
		for c in channels:
			all.append(_channel(length, bits + (1 if way == 8 and c == 1 or way == 9 and c == 0 or way == 10 and c == 1 else 0)))
			if wrong:
				return PackedByteArray()
		at = (at + 7 & ~7) + 16
		var out := PackedByteArray()
		out.resize(length * channels * 2)
		var down := maxi(bits - 16, 0)
		var up := maxi(16 - bits, 0)
		var one := all[0]
		if channels == 1:
			for i in length:
				out.encode_s16(i * 2, one[i] >> down << up)
			return out
		var two := all[1]
		for i in length:
			var x := one[i]
			var y := two[i]
			match way:
				8: y = x - y
				9: x += y
				10:
					var both := x << 1 | y & 1
					x = both + y >> 1
					y = both - y >> 1
			out.encode_s16(i * 4, clampi(x >> down, -32768, 32767) << up)
			out.encode_s16(i * 4 + 2, clampi(y >> down, -32768, 32767) << up)
		return out

	func _channel(length: int, bits: int) -> PackedInt64Array:
		var out := PackedInt64Array()
		out.resize(length)
		at += 1
		var kind := read(6)
		var lost := 0
		if read(1) == 1:
			lost = 1
			while at < end and read(1) == 0:
				lost += 1
		bits -= lost
		if bits < 1:
			wrong = true
			return out
		if kind == 0:
			out.fill(signed(bits))
		elif kind == 1:
			if at + bits * length > end:
				wrong = true
				return out
			for i in length:
				out[i] = signed(bits)
		elif kind >= 8 and kind <= 12 or kind >= 32:
			var order := kind - 8 if kind < 32 else kind - 31
			if order > length:
				wrong = true
				return out
			for i in order:
				out[i] = signed(bits)
			var weights := PackedInt64Array([[], [1], [2, -1], [3, -3, 1], [4, -6, 4, -1]][order]) if kind < 32 else PackedInt64Array()
			var shift := 0
			if kind >= 32:
				var fine := read(4) + 1
				shift = signed(5)
				for i in order:
					weights.append(signed(fine))
				if fine == 16 or shift < 0:
					wrong = true
					return out
			_rest(out, order)
			if wrong:
				return out
			match order:
				0: pass
				1:
					var w := weights[0]
					for i in range(1, length):
						out[i] += w * out[i - 1] >> shift
				2:
					var w := weights[0]
					var v := weights[1]
					for i in range(2, length):
						out[i] += w * out[i - 1] + v * out[i - 2] >> shift
				_:
					for i in range(order, length):
						var sum := 0
						var k := i
						for w in weights:
							k -= 1
							sum += w * out[k]
						out[i] += sum >> shift
		else:
			wrong = true
			return out
		if lost > 0:
			for i in length:
				out[i] <<= lost
		return out

	# What the guess got wrong, in parts of the same size, each packed with a number of its own.
	func _rest(out: PackedInt64Array, order: int) -> void:
		var wide := 4 + read(2)
		var parts := 1 << read(4)
		var length := out.size()
		if wide > 5 or length % parts != 0 or length / parts < order:
			wrong = true
			return
		var i := order
		var bytes := b
		var last := b.size()
		for part in parts:
			var many := length / parts - (order if part == 0 else 0)
			var low := read(wide)
			if low == (1 << wide) - 1:
				var plain := read(5)
				for k in many:
					out[i] = signed(plain) if plain > 0 else 0
					i += 1
				if at > end:
					wrong = true
					return
				continue
			var mask := (1 << low) - 1
			var here := at
			for k in many:
				# The number of zeros up to the next one, eight at a time.
				var spot := here >> 3
				if spot + 5 >= last:
					# Near the end of the file: bit by bit.
					at = here
					var zeros := 0
					while at < end and read(1) == 0:
						zeros += 1
					if at >= end:
						wrong = true
						return
					var x := zeros << low | read(low)
					out[i] = x >> 1 ^ -(x & 1)
					i += 1
					here = at
					continue
				var high := 0
				var now := bytes[spot] << (here & 7) & 0xff
				if now == 0:
					high = 8 - (here & 7)
					spot += 1
					while spot < last and bytes[spot] == 0:
						high += 8
						spot += 1
					if spot >= last:
						wrong = true
						return
					now = bytes[spot]
				while now & 0x80 == 0:
					now <<= 1
					high += 1
				here += high + 1
				var x := high
				if low > 0:
					spot = here >> 3
					if spot + 5 >= last:
						at = here
						x = high << low | read(low)
					else:
						x = high << low | (bytes[spot] << 32 | bytes[spot + 1] << 24 | bytes[spot + 2] << 16 | bytes[spot + 3] << 8 | bytes[spot + 4]) >> (40 - (here & 7) - low) & mask
					here += low
				out[i] = x >> 1 ^ -(x & 1)
				i += 1
			at = here
		if at > end:
			wrong = true

	func read(count: int) -> int:
		var out := 0
		while count > 0:
			var spot := at >> 3
			var some := mini(8 - (at & 7), count)
			var x := b[spot] if spot < b.size() else 0
			out = out << some | (x >> (8 - (at & 7) - some)) & ((1 << some) - 1)
			at += some
			count -= some
		return out

	func signed(count: int) -> int:
		var x := read(count)
		return x - (1 << count) if count > 0 and x >> (count - 1) & 1 else x

	static func _big(b_: PackedByteArray, at_: int) -> int:
		return b_[at_] << 24 | b_[at_ + 1] << 16 | b_[at_ + 2] << 8 | b_[at_ + 3]
