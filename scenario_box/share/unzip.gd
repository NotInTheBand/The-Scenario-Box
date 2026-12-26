extends RefCounted
## Reads a .zip that may come from a stranger. Its list says how large each file gets, so nothing is unpacked before that
## is known, and never more than that. Nothing here writes to the disk.

const MOST_FILES := 4000
const MOST_BYTES := 400 * 1024 * 1024       # of the .zip
const MOST_LIST := 4 * 1024 * 1024

## What is wrong, as the end of a key in text/en.json ("add.why.<why>"), or "".
var why := ""
var names := {}             # path -> size once unpacked

var _file: FileAccess
var _at := {}               # path -> [place of its head, packed size, method, check sum]


func open(path: String) -> bool:
	why = ""
	names = {}
	_at = {}
	_file = FileAccess.open(path, FileAccess.READ)
	if _file == null:
		return _no("unreadable")
	var size := _file.get_length()
	if size > MOST_BYTES:
		return _no("too_large")
	# The list stands at the end, before a remark of at most 64 KB.
	var tail := mini(size, 65557)
	_file.seek(size - tail)
	var end := _file.get_buffer(tail)
	var e := end.size() - 22
	while e >= 0 and end.decode_u32(e) != 0x06054b50:
		e -= 1
	if e < 0:
		return _no("no_zip")
	var count := end.decode_u16(e + 10)
	var length := end.decode_u32(e + 12)
	var from := end.decode_u32(e + 16)
	if count == 0xffff or from == 0xffffffff or count > MOST_FILES or length > MOST_LIST:
		return _no("too_large")
	if from + length > size:
		return _no("damaged")
	_file.seek(from)
	var list := _file.get_buffer(length)
	var p := 0
	var seen := {}
	var packed := 0
	for i in count:
		if p + 46 > list.size() or list.decode_u32(p) != 0x02014b50:
			return _no("damaged")
		var letters := list.decode_u16(p + 28)
		var after := p + 46 + letters
		if after > list.size():
			return _no("damaged")
		# Some Windows programs write \ where / belongs.
		var name := list.slice(p + 46, after).get_string_from_utf8().replace("\\", "/")
		var kind := list.decode_u32(p + 38) >> 16 & 0xf000
		if list.decode_u16(p + 8) & 1:
			return _no("locked")
		if list[p + 5] == 3 and kind == 0xa000:
			return _no("links")
		if not name.ends_with("/"):
			if name == "" or name.begins_with("/") or name.contains(":") or name.split("/").has("..") or seen.has(name.to_lower()):
				return _no("names")
			seen[name.to_lower()] = true
			names[name] = list.decode_u32(p + 24)
			_at[name] = [list.decode_u32(p + 42), list.decode_u32(p + 20), list.decode_u16(p + 10), list.decode_u32(p + 16)]
			packed += list.decode_u32(p + 20)
			# Files that lie on top of each other. No honest program writes that, and a small .zip could fill the disk with it.
			if packed > size:
				return _no("damaged")
		p = after + list.decode_u16(p + 30) + list.decode_u16(p + 32)
	return true


## The content of a file, or null with `why`. The caller has looked at its size in `names`.
func bytes(name: String):
	var at: Array = _at.get(name, [])
	if at.is_empty():
		return null
	var size: int = names[name]
	_file.seek(at[0])
	var head := _file.get_buffer(30)
	if head.size() < 30 or head.decode_u32(0) != 0x04034b50:
		return _nothing("damaged")
	_file.seek(at[0] + 30 + head.decode_u16(26) + head.decode_u16(28))
	if at[1] > _file.get_length() - _file.get_position():
		return _nothing("damaged")
	if size == 0:
		return PackedByteArray()
	var packed := _file.get_buffer(at[1])
	match at[2]:
		0:
			if at[1] != size:
				return _nothing("damaged")
			packed = _in_blocks(packed)
		8:
			pass
		_:
			return _nothing("method")
	# Godot unpacks this kind only in the clothes of a .gz file. Its end has the check sum and the size, so both get compared.
	var whole := PackedByteArray([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255])
	whole.append_array(packed)
	whole.resize(whole.size() + 8)
	whole.encode_u32(whole.size() - 8, at[3])
	whole.encode_u32(whole.size() - 4, size)
	var out := whole.decompress(size, FileAccess.COMPRESSION_GZIP)
	return out if out.size() == size else _nothing("damaged")


func close() -> void:
	_file = null


# What was stored as it is, written as blocks that aren't packed.
static func _in_blocks(raw: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var from := 0
	while from < raw.size():
		var part := raw.slice(from, from + 65535)
		from += 65535
		out.append_array([1 if from >= raw.size() else 0, part.size() & 255, part.size() >> 8, ~part.size() & 255, (~part.size() >> 8) & 255])
		out.append_array(part)
	return out


func _no(what: String) -> bool:
	why = what
	_file = null
	return false


func _nothing(what: String):
	why = what
	return null
