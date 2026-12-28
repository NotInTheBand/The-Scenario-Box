extends RefCounted
## Sounds and pictures of a pack, ready to be played and shown. They come from a stranger, and what reads them inside the
## engine believes what they say about themselves: a tiny sound can ask for a huge amount of memory. So a file is looked
## through here first, and only one that is made as usual goes on. Nothing is loaded through the engine's own `load`.

const PICTURE := 512                    # a face is shown much smaller than this
const MOST_KEPT := 128 * 1024 * 1024    # sounds that stay in memory, all together: a queue of twenty songs. One that is read again as it begins holds up the battle for a moment
const MOST_HEAD := 512 * 1024           # what stands before the sound itself: title, maker, how it is packed
const MOST_SETUP := 64 * 1024           # the tables for unpacking. The usual programs stay below 10 KB
const MOST_PARTS := 600000              # the pieces a sound is cut into. An hour has about 300,000
const MOST_BOOKS := 256
const MOST_ENTRIES := 16384             # in one table for unpacking. The usual programs stay below 7,000
const MOST_NUMBERS := 262144            # in one table
const MOST_NUMBERS_TOGETHER := 4194304
const MOST_VALUE := 1000000.0          # what one table may add to a sound. The usual programs stay below 50,000
const MOST_RUBBISH := 256 * 1024        # what lies between the pieces of an .mp3 and belongs to nothing
const LEAST_PIECES := 4                 # of an .mp3, a tenth of a second
const SPEEDS := [[0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320], [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]]     # kbit a second in an .mp3
const RATES := [44100, 48000, 32000]

static var _lock := Mutex.new()          # the editor looks through several files at once, and these two belong to all of them
static var _table := PackedInt64Array()
static var _good_heads := {}            # fingerprints of tables that were read before: a program writes the same ones each time

var _sounds := {}                       # [folder, file] -> {"stream", "bytes"}
var _made := {}                         # [folder, file] -> [AudioStream or null, bytes], only while `prepare` runs
var _lengths := {}                      # [folder, file] -> seconds, also of those that are no longer in `_sounds`
var _pictures := {}                     # [folder, file] -> Texture2D or null


## Frees everything. A changed file is read anew after this.
func forget() -> void:
	_sounds.clear()
	_lengths.clear()
	_pictures.clear()


## After its entry in "clips" was changed.
func forget_one(reader: RefCounted, file: String) -> void:
	_sounds.erase([reader.folder, file])
	_lengths.erase([reader.folder, file])


## A sound of the open pack, or null if there is none or it isn't fit to be played. `reader` is a reader.gd with the pack open.
func sound(reader: RefCounted, file: Variant) -> AudioStream:
	if reader == null or not file is String or not file.get_extension() in reader.SOUNDS or not reader.files.has(file):
		return null
	var key := [reader.folder, file]
	if not _sounds.has(key):
		var ready: Array = _made.get(key, [])
		if ready.is_empty():
			var bytes: PackedByteArray = reader.bytes(file)
			ready = [sound_from(bytes), bytes.size()]
		_made.erase(key)
		var made: AudioStream = ready[0]
		if made != null:
			# sound.gd reads these.
			var clip: Dictionary = reader.clip(file)
			for part in ["gain", "from", "to"]:
				if clip.has(part):
					made.set_meta(part, clip[part])
		var all: int = ready[1]
		for other in _sounds.keys():
			all += _sounds[other].bytes
		# The oldest go first. What is playing holds on to its own.
		for other in _sounds.keys():
			if all > MOST_KEPT:
				all -= _sounds[other].bytes
				_sounds.erase(other)
		_sounds[key] = {"stream": made, "bytes": ready[1]}
		_lengths[key] = maxf(minf(made.get_meta("to", INF), made.get_length()) - made.get_meta("from", 0.0), 0.0) if made != null else 0.0
	return _sounds[key].stream


## Makes all of these ready at once, on several cores, and waits for them. A song of five minutes takes about 50 ms, a queue
## of eight one after the other 0.4 seconds.
func prepare(reader: RefCounted, files: Array) -> void:
	if reader == null:
		return
	var some := []
	for file in files:
		if file is String and not file in some and file.get_extension() in reader.SOUNDS and reader.files.has(file) and not _sounds.has([reader.folder, file]):
			some.append(file)
	if some.size() > 1:
		var made := []
		made.resize(some.size())
		var id := WorkerThreadPool.add_group_task(func(i: int) -> void:
			var bytes: PackedByteArray = reader.bytes(some[i])
			made[i] = [sound_from(bytes), bytes.size()], some.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(id)
		for i in some.size():
			_made[[reader.folder, some[i]]] = made[i]
	for file in some:
		sound(reader, file)
	_made.clear()


## How long it is heard, 0 if it can't be. That is known also of one that no longer stays in memory: a queue asks for all of its
## tracks at once, and reading twenty of them again would make the battle jerk.
func seconds(reader: RefCounted, file: Variant) -> float:
	if reader == null or not file is String:
		return 0.0
	if not _lengths.has([reader.folder, file]):
		sound(reader, file)
	return _lengths.get([reader.folder, file], 0.0)


## Any sound that is made as usual, ready to be played, or null. The engine gets only what `look_through` gives.
static func sound_from(bytes: PackedByteArray) -> AudioStream:
	var x := look_through(bytes)
	if x.why != "":
		return null
	var made: AudioStream
	match x.kind:
		"ogg": made = AudioStreamOggVorbis.load_from_buffer(x.data)
		"mp3": made = AudioStreamMP3.load_from_buffer(x.data)
		"wav": made = _wav_from(x)
		"qoa":
			made = AudioStreamWAV.new()
			made.format = AudioStreamWAV.FORMAT_QOA
			made.mix_rate = x.rate
			made.stereo = x.channels == 2
			made.data = x.data
	return made if made != null and is_finite(made.get_length()) and made.get_length() > 0.0 and made.instantiate_playback() != null else null


## A picture of the open pack, no larger than it is ever shown, or null.
func picture(reader: RefCounted, file: Variant) -> Texture2D:
	if reader == null or not reader.has_file(file, "png"):
		return null
	var key := [reader.folder, file]
	if not _pictures.has(key):
		var size: Vector2i = reader.png_size(file)
		var fits: bool = mini(size.x, size.y) > 0 and maxi(size.x, size.y) <= reader.MOST_PIXELS
		var image := Image.new()
		if fits and image.load_png_from_buffer(reader.bytes(file)) == OK:
			image = smaller(image)
			image.generate_mipmaps()       # a face is shown at a third of its size, and would look rough without
			_pictures[key] = ImageTexture.create_from_image(image)
		else:
			_pictures[key] = null
	return _pictures[key]


## A PNG or JPG from the maker's own PC, for the editor. null if it is none, or far too large to unpack.
static func image_from(bytes: PackedByteArray) -> Image:
	const MOST := 12000
	var image := Image.new()
	if bytes.size() > 33 and bytes.slice(0, 4) == PackedByteArray([137, 80, 78, 71]):
		var size := Vector2i(bytes[16] << 24 | bytes[17] << 16 | bytes[18] << 8 | bytes[19], bytes[20] << 24 | bytes[21] << 16 | bytes[22] << 8 | bytes[23])
		return image if mini(size.x, size.y) > 0 and maxi(size.x, size.y) <= MOST and image.load_png_from_buffer(bytes) == OK else null
	var at := 2
	while at + 9 < bytes.size() and bytes[0] == 0xff and bytes[1] == 0xd8 and bytes[at] == 0xff:
		var mark := bytes[at + 1]
		if mark >= 0xc0 and mark <= 0xcf and not mark in [0xc4, 0xc8, 0xcc]:
			var size := Vector2i(bytes[at + 7] << 8 | bytes[at + 8], bytes[at + 5] << 8 | bytes[at + 6])
			return image if mini(size.x, size.y) > 0 and maxi(size.x, size.y) <= MOST and image.load_jpg_from_buffer(bytes) == OK else null
		at += 1 if mark == 0xff else 2 + (bytes[at + 2] << 8 | bytes[at + 3])
	return null


static func smaller(image: Image) -> Image:
	var most := maxi(image.get_width(), image.get_height())
	if most > PICTURE:
		var now := Vector2i((Vector2(image.get_size()) * PICTURE / most).round()).max(Vector2i.ONE)
		image.resize(now.x, now.y, Image.INTERPOLATE_LANCZOS)
	return image


# --- What is in a sound file? ----------------------------------------------------------------------

## Why these bytes aren't played, in words for the maker, or "". With `ending`, the name of the file has to say what is in it.
static func why_no_sound(b: PackedByteArray, ending := "") -> String:
	var x := look_through(b)
	if x.why == "" and ending != "" and x.kind != ending:
		return "This is an .%s sound, but its name ends in .%s. Change the ending of the name." % [x.kind, ending]
	return x.why


## Everything about a sound file, from what is in it and not from its name: {"why", "kind", "data", "seconds", "rate", "channels"}.
## `why` is "" for one that can be played. Then `data` is the same sound without anything that isn't sound, such as a
## picture or the name of its maker, and with true numbers in front. A .wav also has `bits` and `float`, and `samples`, the bytes of the sound alone.
static func look_through(b: PackedByteArray) -> Dictionary:
	var out := {"why": "", "kind": kind_of(b), "data": PackedByteArray(), "seconds": 0.0, "rate": 0, "channels": 0}
	match out.kind:
		"ogg":
			out.why = _why_no_ogg(b)
			if out.why == "":
				out.data = b
				out.rate = b.decode_u32(40)
				out.channels = b[39]
				out.seconds = _ogg_seconds(b, out.rate)
		"mp3": _look_through_mp3(b, out)
		"wav": _look_through_wav(b, out)
		"qoa": _look_through_qoa(b, out)
		_: out.why = _what_else(b)
	return out


## "ogg", "mp3", "wav", "qoa", or "" for anything else.
static func kind_of(b: PackedByteArray) -> String:
	if b.size() < 12:
		return ""
	var head := b.slice(0, 4).get_string_from_ascii()
	if head == "OggS":
		return "ogg"
	if head == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WAVE":
		return "wav"
	if head == "qoaf":
		return "qoa"
	if head.begins_with("ID3") or b[0] == 0xff and b[1] & 0xe6 == 0xe2:
		return "mp3"
	return ""


static func _what_else(b: PackedByteArray) -> String:
	var name_ := ""
	if b.size() >= 12:
		var head := b.slice(0, 4).get_string_from_ascii()
		if head == "fLaC":
			name_ = "FLAC"
		elif head == "FORM":
			name_ = "AIFF"
		elif b.slice(4, 8).get_string_from_ascii() == "ftyp":
			name_ = "M4A"
		elif b.decode_u32(0) == 0x75b22630:
			name_ = "WMA"
	return "This is %s sound, which the game can't play. Save it as .ogg, .mp3 or .wav." % name_ if name_ != "" else "This isn't a sound that the game can play. It takes .ogg (Ogg Vorbis), .mp3 and .wav."


# --- Is this an ordinary .mp3? ---------------------------------------------------------------------

# An .mp3 is a row of short pieces, each with four bytes in front that say how long it is. Only whole pieces of one kind are
# handed on, so nothing else in the file is ever read by the engine. A first piece may hold a count of the others instead of
# sound. The engine believes it, so it gets the true number.
static func _look_through_mp3(b: PackedByteArray, out: Dictionary) -> void:
	const DAMAGED := "This .mp3 is damaged. Save it once more."
	var end := b.size()
	var at := _after_title(b, 0)
	var first := -1                         # where the first piece begins
	var kind := 0                           # what all pieces have to have in common
	var alone := false                      # one channel
	var steps := 0                          # samples in a piece
	var sizes := PackedInt32Array()
	var pieces := 0
	var rubbish := 0
	var from := -1                          # a run of pieces without a gap
	var data := PackedByteArray()
	while at + 4 <= end:
		var fits := b[at] == 0xff and b[at + 1] & 0xe6 == 0xe2 and b[at + 1] & 0x18 != 0x08 and b[at + 2] & 0xf0 != 0xf0 and b[at + 2] & 0xf0 != 0 and b[at + 2] & 0x0c != 0x0c
		var size := 0
		if fits:
			var here := (b[at + 1] & 0xfe) << 8 | b[at + 2] & 0x0c
			if first < 0 or pieces < 2 and here != kind:
				# Until two of a kind stand behind each other, this may have been a mistake.
				sizes = _sizes_of(b[at + 1], b[at + 2])
				size = sizes[b[at + 2] >> 4] + (b[at + 2] >> 1 & 1)
				fits = at + size + 4 <= end and b[at + size] == 0xff and (b[at + size + 1] & 0xfe) << 8 | b[at + size + 2] & 0x0c == here
				if fits:
					kind = here
					alone = b[at + 3] & 0xc0 == 0xc0
					first = at
					from = -1
					pieces = 0
					data.clear()
			elif here == kind:
				size = sizes[b[at + 2] >> 4] + (b[at + 2] >> 1 & 1)
				if (b[at + 3] & 0xc0 == 0xc0) != alone:
					out.why = "This .mp3 changes between one and two channels. Save it once more, as one sound."
					return
			else:
				fits = false
				var other := at + _sizes_of(b[at + 1], b[at + 2])[b[at + 2] >> 4] + (b[at + 2] >> 1 & 1)
				if other + 4 <= end and b[other] == 0xff and (b[other + 1] & 0xfe) << 8 | b[other + 2] & 0x0c == here:
					out.why = "This .mp3 is made of parts with different sample rates. Save it once more, as one sound."
					return
		if fits and at + size <= end:
			if from < 0:
				from = at
			pieces += 1
			at += size
			if pieces > MOST_PARTS:
				out.why = "This sound is far too long, or damaged."
				return
			continue
		if from >= 0:
			data.append_array(b.slice(from, at))
			from = -1
		if fits:                            # the last one was cut off
			break
		var next := _after_title(b, at)
		if next == at:
			next = b.find(0xff, at + 1)
			if next < 0:
				break
			rubbish += maxi(next - at, 64)      # so that many tiny jumps have an end, too
			if rubbish > MOST_RUBBISH:
				if pieces < LEAST_PIECES:
					break
				out.why = DAMAGED
				return
		at = next
	if from >= 0:
		data.append_array(b.slice(from, at))
	if pieces < LEAST_PIECES:
		out.why = DAMAGED if b.size() > 200 else "This isn't a sound that the game can play. It takes .ogg (Ogg Vorbis), .mp3 and .wav."
		return
	var is_first := kind >> 8 & 0x18 == 0x18       # MPEG 1. The others have half as many samples in a piece
	steps = 1152 if is_first else 576
	out.rate = RATES[kind >> 2 & 3] >> (0 if is_first else 1 if kind >> 8 & 0x18 == 0x10 else 2)
	out.channels = 1 if alone else 2
	var size_ := sizes[data[2] >> 4] + (data[2] >> 1 & 1)
	var mark := 4 + ((17 if alone else 32) if is_first else (9 if alone else 17)) + (2 if data[1] & 1 == 0 else 0)
	var word := data.slice(mark, mark + 4).get_string_from_ascii()
	var left_out := 0
	if word == "Xing" or word == "Info" or data.slice(36, 40).get_string_from_ascii() == "VBRI":
		pieces -= 1
		if (word == "Xing" or word == "Info") and size_ >= mark + 156 and data[mark + 7] & 15 == 15:
			for i in 4:
				data[mark + 8 + i] = pieces >> (24 - 8 * i) & 0xff
			if data[mark + 120] != 0:
				# How much silence the packing has put in front and behind. The engine leaves it out.
				var spot := mark + 141
				left_out = (data[spot] << 4 | data[spot + 1] >> 4) + 529 + maxi((data[spot + 1] & 15) << 8 | data[spot + 2], 529) - 529
		else:
			data = data.slice(size_)
	out.seconds = float(pieces * steps - left_out) / out.rate
	if pieces < LEAST_PIECES or out.seconds <= 0.0:
		out.why = DAMAGED
	out.data = data


# Title, maker and picture lie in front, or behind. This gives the place after them, or `at` if there is nothing of that kind.
static func _after_title(b: PackedByteArray, at: int) -> int:
	if at + 10 <= b.size() and b[at] == 0x49 and b[at + 1] == 0x44 and b[at + 2] == 0x33:
		return mini(b.size(), at + 10 + ((b[at + 6] & 127) << 21 | (b[at + 7] & 127) << 14 | (b[at + 8] & 127) << 7 | b[at + 9] & 127) + (10 if b[at + 5] & 16 else 0))
	if b.size() - at == 128 and b[at] == 0x54 and b[at + 1] == 0x41 and b[at + 2] == 0x47:
		return b.size()
	if at + 32 <= b.size() and b.slice(at, at + 8).get_string_from_ascii() == "APETAGEX":
		return mini(b.size(), at + 32 + b.decode_u32(at + 12))
	return at


# How many bytes a piece has, for each speed.
static func _sizes_of(second: int, third: int) -> PackedInt32Array:
	var is_first := second & 0x18 == 0x18
	var rate: int = RATES[third >> 2 & 3] >> (0 if is_first else 1 if second & 0x18 == 0x10 else 2)
	var out := PackedInt32Array()
	for speed in SPEEDS[0 if is_first else 1]:
		out.append((144000 if is_first else 72000) * speed / rate)
	return out


# --- Is this an ordinary .wav? ---------------------------------------------------------------------

static func _look_through_wav(b: PackedByteArray, out: Dictionary) -> void:
	const DAMAGED := "This .wav is damaged. Save it once more."
	const PACKED := "This .wav is packed in a way that the game can't play. Save it as plain PCM with 16 bits."
	var at := 12
	var form := -1
	var parts := 0
	while at + 8 <= b.size():
		var name_ := b.decode_u32(at)
		var size := b.decode_u32(at + 4)
		var room := b.size() - at - 8
		at += 8
		parts += 1
		if parts > 1000:
			break
		if name_ == 0x20746d66 and form < 0:             # "fmt "
			if size < 16 or size > room:
				break
			form = b.decode_u16(at)
			out.channels = b.decode_u16(at + 2)
			out.rate = b.decode_u32(at + 4)
			out["bits"] = b.decode_u16(at + 14)
			if form == 0xfffe and size >= 26:             # says it further behind
				form = b.decode_u16(at + 24)
			if form != 1 and form != 3:
				out.why = PACKED
				return
			out["float"] = form == 3
			if not out.bits in ([32, 64] if out.float else [8, 16, 24, 32]):
				out.why = PACKED
				return
			if out.channels < 1 or out.channels > 2:
				out.why = "This sound has %d channels. It needs one or two." % out.channels
				return
			if out.rate < 8000 or out.rate > 96000:
				out.why = "This sound has %d samples a second. It needs 8,000 to 96,000." % out.rate
				return
		elif name_ == 0x61746164:                         # "data"
			if form < 0:
				break
			# A program that didn't know the length beforehand leaves a wrong one there. Then the sound goes on to the end of the file.
			var step: int = out.channels * out.bits / 8
			var count := mini(size, room) / step
			if count < out.rate / 100:
				out.why = "There is no sound in this .wav."
				return
			out.seconds = float(count) / out.rate
			out["samples"] = b.slice(at, at + count * step)
			out.data = wav_file(out.samples, out.rate, out.channels, out.bits, out.float)
			return
		at += size + (size & 1)
	out.why = DAMAGED


## A plain .wav around these samples.
static func wav_file(samples: PackedByteArray, rate: int, channels: int, bits := 16, float_ := false) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(44)
	for x in [[0, "RIFF"], [8, "WAVEfmt "], [36, "data"]]:
		for i in x[1].length():
			out[x[0] + i] = x[1].unicode_at(i)
	var step := channels * bits / 8
	out.encode_u32(4, 36 + samples.size() + (samples.size() & 1))
	out.encode_u32(16, 16)
	out.encode_u16(20, 3 if float_ else 1)
	out.encode_u16(22, channels)
	out.encode_u32(24, rate)
	out.encode_u32(28, rate * step)
	out.encode_u16(32, step)
	out.encode_u16(34, bits)
	out.encode_u32(40, samples.size())
	out.append_array(samples)
	if samples.size() & 1:
		out.append(0)
	return out


# --- Is this an ordinary .qoa? ---------------------------------------------------------------------

# "Quite OK Audio" (qoaformat.org): a fifth of a .wav, and the engine plays it by itself. The editor makes these. It is a row of
# frames with 5120 samples each, and all sizes follow from the number of samples, so whatever doesn't fit is refused.
static func _look_through_qoa(b: PackedByteArray, out: Dictionary) -> void:
	const DAMAGED := "This .qoa is damaged. Add the recording it was made from once more."
	out.why = DAMAGED
	if b.size() < 48:
		return
	var left := b[4] << 24 | b[5] << 16 | b[6] << 8 | b[7]
	var head := b.decode_u32(8)
	out.channels = b[8]
	out.rate = b[9] << 16 | b[10] << 8 | b[11]
	if out.channels < 1 or out.channels > 2 or out.rate < 8000 or out.rate > 96000 or left < out.rate / 100:
		return
	out.seconds = float(left) / out.rate
	var at := 8
	while left > 0:
		var here := mini(left, 5120)
		var size: int = 8 + out.channels * (16 + (here + 19) / 20 * 8)
		if at + size > b.size() or b.decode_u32(at) != head or b[at + 4] << 8 | b[at + 5] != here or b[at + 6] << 8 | b[at + 7] != size:
			return
		at += size
		left -= here
	out.data = b.slice(0, at)
	out.why = ""


## A plain .wav with 16 bits as a .qoa.
static func qoa_from(wav: PackedByteArray) -> PackedByteArray:
	return AudioStreamWAV.load_from_buffer(wav, {"compress/mode": 2}).data


## And back: a sound that `look_through` found good, as a .wav with 16 bits, for a program that works on sounds. Empty if it can't be
## done. The engine leaves out the last few samples, less than a thousandth of a second.
static func wav_from(b: PackedByteArray) -> PackedByteArray:
	var x := look_through(b)
	var stream := sound_from(b) if x.why == "" else null
	if stream == null:
		return PackedByteArray()
	var player := stream.instantiate_playback()
	var both: bool = x.channels == 2
	var left := roundi(x.seconds * x.rate)
	var samples := PackedByteArray()
	samples.resize(left * (4 if both else 2))
	var at := 0
	player.start(0.0)
	# As fast as makes it one sample for each of its own. The hair more keeps it from being rounded down.
	var faster: float = AudioServer.get_mix_rate() / x.rate * 1.00001
	player.mix_audio(faster, 2)                    # the engine is two samples late
	while left > 0:
		var some := player.mix_audio(faster, mini(left, 16384))
		if some.is_empty():
			break
		for one in some:
			samples.encode_s16(at, clampi(roundi(one.x * 32768.0), -32768, 32767))
			if both:
				samples.encode_s16(at + 2, clampi(roundi(one.y * 32768.0), -32768, 32767))
				at += 2
			at += 2
		left -= some.size()
	player.stop()
	return wav_file(samples, x.rate, x.channels)


static func _wav_from(x: Dictionary) -> AudioStreamWAV:
	if x.bits != 16:
		return AudioStreamWAV.load_from_buffer(x.data)      # turns it into 16 bits, quicker than we can. It gets our own numbers in front
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = x.rate
	made.stereo = x.channels == 2
	made.data = x.samples
	return made


# --- How loud is it? -------------------------------------------------------------------------------

## Loudness in dB (0 is the most there can be, -80 silence) for each `step` of a sound from `sound_from`, for finding pauses
## and evening things out. At most the first ten minutes. It takes about a tenth of a second for each minute of sound.
## `about` gets "peak", about how loud the loudest moment is, in dB, and "peaks", the same for each step.
static func loudness_over_time(stream: AudioStream, step := 0.01, about := {}) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var player := stream.instantiate_playback() if stream != null else null
	if player == null:
		return out
	# Every eighth sample or so is enough to tell how loud it is, and eight times as quick.
	var a_second := AudioServer.get_mix_rate()
	var faster := 8.0
	var each := maxi(1, roundi(step * a_second / faster))
	faster = step * a_second / each
	player.start(0.0)
	var steps := ceili(minf(stream.get_length(), 600.0) / step - 0.001)
	var peaks := PackedFloat32Array()
	var loudest := -80.0
	while out.size() < steps:
		var some := mini(100, steps - out.size())
		var all := player.mix_audio(faster, each * some)
		if all.size() < each * some:
			all.resize(each * some)
		for i in some:
			var sum := 0.0
			var most := Vector2.ZERO
			for x in all.slice(i * each, (i + 1) * each):
				sum += x.length_squared()
				most = most.max(x.abs())
			out.append(maxf(-80.0, 10.0 * log(sum / each * 0.5 + 1e-9) / log(10.0)))
			peaks.append(maxf(-80.0, 20.0 * log(maxf(most.x, most.y) + 1e-9) / log(10.0)))
			loudest = maxf(loudest, peaks[-1])
	player.stop()
	about["peak"] = loudest
	about["peaks"] = peaks
	return out


# --- Is this an ordinary Ogg Vorbis sound? ---------------------------------------------------------

static func _ogg_seconds(b: PackedByteArray, rate: int) -> float:
	for i in range(b.size() - 27, maxi(-1, b.size() - 70000), -1):
		if b[i] == 79 and b.decode_u32(i) == 0x5367674f:
			return clampf(float(b.decode_s64(i + 6)) / rate, 0.0, 3600.0)
	return 0.0


static func _why_no_ogg(b: PackedByteArray) -> String:
	_lock.lock()
	var why := _why_no_ogg_alone(b)
	_lock.unlock()
	return why


static func _why_no_ogg_alone(b: PackedByteArray) -> String:
	const OTHER := "This isn't an Ogg Vorbis sound. An .ogg can also hold other kinds, such as Opus. Save it as Ogg Vorbis, .mp3 or .wav."
	const DAMAGED := "This sound file is damaged. Save it as Ogg Vorbis once more."
	if b.size() < 58 or b.slice(0, 4).get_string_from_ascii() != "OggS" or b.slice(29, 35).get_string_from_ascii() != "vorbis":
		return OTHER
	# The first page holds only what kind of sound it is.
	if b[26] != 1 or b[27] != 30 or b[28] != 1 or b.decode_u32(35) != 0:
		return DAMAGED
	var channels := b[39]
	var rate := b.decode_u32(40)
	if channels < 1 or channels > 2:
		return "This sound has %d channels. It needs one or two." % channels
	if rate < 8000 or rate > 96000:
		return "This sound has %d samples a second. It needs 8,000 to 96,000." % rate
	var number := b.decode_u32(14)
	var at := 0
	var page := 0
	var parts := 0
	var head: Array[PackedByteArray] = []     # the second and third part, which say how the rest is packed
	var piece := PackedByteArray()
	while at < b.size():
		if at + 27 > b.size() or b.decode_u32(at) != 0x5367674f or b[at + 4] != 0:
			return DAMAGED
		var count := b[at + 26]
		var from := at + 27 + count
		if from > b.size() or b.decode_u32(at + 14) != number or b.decode_u32(at + 18) != page:
			return DAMAGED if from > b.size() or b.decode_u32(at + 14) == number else "This file holds more than one sound. Save it as one."
		var lengths := b.slice(at + 27, from)
		var size := 0
		for length in lengths:
			size += length
		if from + size > b.size():
			return DAMAGED
		parts += count - lengths.count(255)
		if parts > MOST_PARTS:
			return "This sound is far too long, or damaged."
		if head.size() < 2:
			# A page with a wrong sum would be left out by whoever unpacks it, and then other bytes would count than those we look at.
			if from + size > MOST_HEAD:
				return "There is too much in this sound file beside the sound, such as a picture. Save it without."
			if _sum_of(b.slice(at, from + size)) != b.decode_u32(at + 22):
				return DAMAGED
			if page > 0:
				if (b[at + 5] & 1 == 1) == piece.is_empty():
					return DAMAGED
				var spot := from
				for length in lengths:
					piece.append_array(b.slice(spot, spot + length))
					spot += length
					if length < 255 and head.size() < 2:
						head.append(piece)
						piece = PackedByteArray()
				if head.size() == 2:
					var wrong := _why_no_head(head)
					if wrong != "":
						return wrong
		at = from + size
		page += 1
	return "" if head.size() == 2 and parts > 3 else DAMAGED


static func _why_no_head(head: Array[PackedByteArray]) -> String:
	const STRANGE := "This sound file is packed in an unusual way, so it isn't played. Save it as Ogg Vorbis with another program."
	var setup := head[1]
	if head[0].size() < 7 or head[0][0] != 3 or setup.size() < 8 or setup[0] != 5 or setup.slice(1, 7).get_string_from_ascii() != "vorbis":
		return "This sound file is damaged. Save it as Ogg Vorbis once more."
	if setup.size() > MOST_SETUP:
		return STRANGE
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(setup)
	var mark := h.finish()
	if not _good_heads.has(mark):
		if not _tables_are_usual(setup):
			return STRANGE
		_good_heads[mark] = true
	return ""


# The tables for unpacking say themselves how large they are. This goes through them as the Vorbis description lays them out.
static func _tables_are_usual(setup: PackedByteArray) -> bool:
	var bits := Bits.new()
	bits.b = setup
	bits.at = 56
	var books := bits.read(8) + 1
	if books > MOST_BOOKS:
		return false
	var together := 0
	for i in books:
		if bits.read(24) != 0x564342:
			return false
		var wide := bits.read(16)
		var entries := bits.read(24)
		together += wide * entries
		if entries < 1 or entries > MOST_ENTRIES or wide * entries > MOST_NUMBERS or together > MOST_NUMBERS_TOGETHER:
			return false
		if bits.read(1) == 1:                   # lengths in order, so many of each
			bits.at += 5
			var done := 0
			while done < entries:
				var some := bits.read(_bits_for(entries - done))
				done += some
				if done > entries or bits.is_over():
					return false
		elif bits.read(1) == 1:                 # some are left out
			for e in entries:
				if bits.read(1) == 1:
					bits.at += 5
			if bits.is_over():
				return false
		else:
			bits.at += 5 * entries
		var kind := bits.read(4)
		if kind > 2:
			return false
		if kind > 0:
			var least := _table_value(bits.read(32))
			var step := _table_value(bits.read(32))
			var each := bits.read(4) + 1
			var adds := bits.read(1) == 1           # each number comes on top of the one before
			if (least + step * ((1 << each) - 1)) * (wide if adds else 1) > MOST_VALUE:
				return false
			var numbers := wide * entries if kind == 2 else _root(entries, wide)
			bits.at += each * numbers
		if bits.is_over():
			return false
	return _curves_are_usual(bits)


# Behind the tables stands how loud each pitch is. Of the two ways to say that, programs have used only the second since 2001.
static func _curves_are_usual(bits: Bits) -> bool:
	bits.at += 16 * (bits.read(6) + 1)
	for i in bits.read(6) + 1:
		if bits.read(16) != 1:
			return false
		var kinds := []
		for k in bits.read(5):
			kinds.append(bits.read(4))
		var sizes := []
		for k in (kinds.max() + 1 if not kinds.is_empty() else 0):
			sizes.append(bits.read(3) + 1)
			var parts := bits.read(2)
			bits.at += (8 if parts > 0 else 0) + 8 * (1 << parts)
		bits.at += 2
		var wide := bits.read(4)
		for kind in kinds:
			bits.at += wide * sizes[kind]
		if bits.is_over():
			return false
	return true


# A number as these tables write it, without its sign.
static func _table_value(written: int) -> float:
	return (written & 0x1fffff) * pow(2.0, clampi((written >> 21 & 0x3ff) - 788, -63, 63))


# How many numbers in a row, one for each of `wide`, give no more than `entries` ways.
static func _root(entries: int, wide: int) -> int:
	if wide < 1:
		return 0
	var n := 1
	while n <= entries and pow(n + 1, wide) <= entries:
		n += 1
	return n


static func _bits_for(n: int) -> int:
	var out := 0
	while n > 0:
		out += 1
		n >>= 1
	return out


# The sum over a page, with the four bytes of the sum itself taken as zero.
static func _sum_of(page: PackedByteArray) -> int:
	if _table.is_empty():
		for i in 256:
			var x := i << 24
			for k in 8:
				x = ((x << 1) ^ 0x04c11db7 if x & 0x80000000 else x << 1) & 0xffffffff
			_table.append(x)
	page.encode_u32(22, 0)
	var sum := 0
	for x in page:
		sum = ((sum << 8) & 0xffffffff) ^ _table[(sum >> 24) ^ x]
	return sum


## Reads numbers of any number of bits, the lowest first.
class Bits:
	var b: PackedByteArray
	var at := 0

	func read(count: int) -> int:
		var out := 0
		var had := 0
		while had < count:
			var i := at >> 3
			var inside := at & 7
			var some := mini(8 - inside, count - had)
			if i < b.size():
				out |= ((b[i] >> inside) & ((1 << some) - 1)) << had
			at += some
			had += some
		return out

	func is_over() -> bool:
		return at > b.size() * 8
