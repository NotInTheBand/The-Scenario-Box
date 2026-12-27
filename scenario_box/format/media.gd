extends RefCounted
## Sounds and pictures of a pack, ready to be played and shown. They come from a stranger, and what reads them inside the
## engine believes what they say about themselves: a tiny sound can ask for a huge amount of memory. So a file is looked
## through here first, and only one that is made as usual goes on. Nothing is loaded through the engine's own `load`.

const PICTURE := 512                    # a face is shown much smaller than this
const MOST_KEPT := 64 * 1024 * 1024     # sounds that stay in memory, all together
const MOST_HEAD := 512 * 1024           # what stands before the sound itself: title, maker, how it is packed
const MOST_SETUP := 64 * 1024           # the tables for unpacking. The usual programs stay below 10 KB
const MOST_PARTS := 600000              # the pieces a sound is cut into. An hour has about 300,000
const MOST_BOOKS := 256
const MOST_ENTRIES := 16384             # in one table for unpacking. The usual programs stay below 7,000
const MOST_NUMBERS := 262144            # in one table
const MOST_NUMBERS_TOGETHER := 4194304

static var _table := PackedInt64Array()
static var _good_heads := {}            # fingerprints of tables that were read before: a program writes the same ones each time

var _sounds := {}                       # [folder, file] -> {"stream", "bytes"}
var _pictures := {}                     # [folder, file] -> Texture2D or null


## Frees everything. A changed file is read anew after this.
func forget() -> void:
	_sounds.clear()
	_pictures.clear()


## A sound of the open pack, or null if there is none or it isn't fit to be played. `reader` is a reader.gd with the pack open.
func sound(reader: RefCounted, file: Variant) -> AudioStreamOggVorbis:
	if reader == null or not reader.has_file(file, "ogg"):
		return null
	var key := [reader.folder, file]
	if not _sounds.has(key):
		var bytes: PackedByteArray = reader.bytes(file)
		var made := sound_from(bytes)
		var all := bytes.size()
		for other in _sounds.keys():
			all += _sounds[other].bytes
		# The oldest go first. What is playing holds on to its own.
		for other in _sounds.keys():
			if all > MOST_KEPT:
				all -= _sounds[other].bytes
				_sounds.erase(other)
		_sounds[key] = {"stream": made, "bytes": bytes.size()}
	return _sounds[key].stream


static func sound_from(bytes: PackedByteArray) -> AudioStreamOggVorbis:
	if why_no_sound(bytes) != "":
		return null
	var made := AudioStreamOggVorbis.load_from_buffer(bytes)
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


# --- Is this an ordinary Ogg Vorbis sound? ---------------------------------------------------------

## Why these bytes aren't played, in words for the maker, or "".
static func why_no_sound(b: PackedByteArray) -> String:
	const OTHER := "This isn't an Ogg Vorbis sound."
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
	var together := 0
	for i in mini(books, MOST_BOOKS):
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
			bits.at += 64
			var each := bits.read(4) + 1
			bits.at += 1
			var numbers := wide * entries if kind == 2 else _root(entries, wide)
			bits.at += each * numbers
		if bits.is_over():
			return false
	return true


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
