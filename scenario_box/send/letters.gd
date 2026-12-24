extends RefCounted
## The messages between giver and taker. One byte says which kind: 1 is JSON, 2 a piece of a file.
## Never bytes_to_var: only text and plain bytes come from another computer.

const TEXT := 1
const PIECE := 2
const MOST_TEXT := 128 * 1024
const PIECE_BYTES := 16 * 1024
const HEAD := 8                  # kind, number of the request, file (2), offset (4)


static func text(data: Dictionary) -> PackedByteArray:
	var b := PackedByteArray([TEXT])
	var plain := ""
	for c in JSON.stringify(data):
		var n := c.unicode_at(0)
		if n < 128:
			plain += c
		elif n < 0x10000:
			plain += "\\u%04x" % n
		else:
			plain += "\\u%04x\\u%04x" % [0xd800 + ((n - 0x10000) >> 10), 0xdc00 + ((n - 0x10000) & 0x3ff)]
	b.append_array(plain.to_ascii_buffer())
	return b


static func piece(ask: int, file: int, at: int, bytes: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(HEAD)
	b[0] = PIECE
	b[1] = ask
	b.encode_u16(2, file)
	b.encode_u32(4, at)
	b.append_array(bytes)
	return b


## {} for everything that isn't a message of ours.
static func read(b: PackedByteArray) -> Dictionary:
	if b.size() < 2:
		return {}
	if b[0] == PIECE and b.size() > HEAD and b.size() <= HEAD + PIECE_BYTES:
		return {"m": "piece", "ask": b[1], "file": b.decode_u16(2), "at": b.decode_u32(4), "bytes": b.slice(HEAD)}
	if b[0] != TEXT or b.size() > MOST_TEXT:
		return {}
	# Deep nesting is counted before the engine's own reader sees it. Brackets inside a text don't count: closing ones there
	# would make room for any number of opening ones after it.
	# Only plain letters are allowed (text() writes all others as \u....), or a stranger could fill the game's log with complaints.
	var deep := 0
	var in_text := false
	var skip := true                       # the first byte, and whatever stands behind a \ in a text
	for c in b:
		if c >= 128 or c == 0:
			return {}
		if skip:
			skip = false
		elif c == 0x22:
			in_text = not in_text
		elif in_text:
			skip = c == 0x5c
		elif c == 0x5b or c == 0x7b:
			deep += 1
			if deep > 8:
				return {}
		elif c == 0x5d or c == 0x7d:
			deep -= 1
	var words := b.slice(1).get_string_from_ascii()
	if "\\u0000" in words.replace("\\\\", ""):     # the engine would complain about each
		return {}
	var json := JSON.new()
	if json.parse(words) != OK or not json.data is Dictionary or not json.data.get("m") is String or json.data.m == "piece":
		return {}
	return json.data
