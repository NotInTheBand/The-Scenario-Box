extends RefCounted
## Writes scenarios and pieces as JSON that people and AI assistants can read: what is short stays on one line, points stand
## in rows, whole numbers have no ".0", and everything keeps its order.

const WIDE := 120
const DEEP := 40
# Control characters. Godot leaves some of them as they are, which other programs refuse.
const CONTROL := "\u0001\u0002\u0003\u0004\u0005\u0006\u0007\u0008\u0009\u000a\u000b\u000c\u000d\u000e\u000f\u0010\u0011\u0012\u0013\u0014\u0015\u0016\u0017\u0018\u0019\u001a\u001b\u001c\u001d\u001e\u001f\u007f"

var why := ""


static func to_text(data: Dictionary) -> String:
	if data.is_empty():
		return "{}\n"
	return "{\n" + ",\n".join(data.keys().map(func(k): return "  %s: %s" % [_quoted(str(k)), _value(data[k], 1)])) + "\n}\n"


## Writes beside the file first and then swaps, so a full disk or a crash doesn't cost the old one. False: look at `why`.
func save(path: String, data: Dictionary) -> bool:
	why = ""
	var text := to_text(data)
	if JSON.parse_string(text) == null:
		return _no("This can't be written as JSON.")
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return _no("The folder %s can't be made: %s." % [path.get_base_dir(), error_string(error)])
	var part := path + ".part"
	var f := FileAccess.open(part, FileAccess.WRITE)
	if f == null:
		return _no("%s can't be written: %s." % [path, error_string(FileAccess.get_open_error())])
	f.store_string(text)
	f.flush()
	error = f.get_error()
	f.close()
	if error != OK or FileAccess.get_file_as_string(part) != text:
		DirAccess.remove_absolute(part)
		return _no("%s couldn't be written completely. Is the disk full? The old file is still there." % path)
	# Another program, such as a virus scanner, may hold one of the two for a moment.
	for i in 5:
		error = DirAccess.rename_absolute(part, path)
		if error == OK:
			return true
		OS.delay_msec(30)
	# On Windows the old file goes before the new one takes its name. If only the second half failed, there is neither.
	if not FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()
			if FileAccess.get_file_as_string(path) == text:
				DirAccess.remove_absolute(part)
				return true
	return _no("%s can't be replaced: %s. What you made is in %s." % [path, error_string(error), part])


## What a file of ours holds, for changing it and writing it back: {"data", "state"}. `state` is "none" (there is no file), "good",
## "damaged", or "shut": it is there, but can't be read now, so it must not be written over.
static func own(path: String, most_bytes := 1 << 30) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		var gone := not FileAccess.file_exists(path) and FileAccess.get_open_error() == ERR_FILE_NOT_FOUND
		return {"data": {}, "state": "none" if gone else "shut"}
	if f.get_length() > most_bytes:
		return {"data": {}, "state": "damaged"}
	var bytes := f.get_buffer(f.get_length())
	if bytes.size() < f.get_length():
		return {"data": {}, "state": "shut"}
	var json := JSON.new()
	var good := json.parse(bytes.get_string_from_utf8()) == OK and json.data is Dictionary
	return {"data": json.data if good else {}, "state": "good" if good else "damaged"}


## Writes back what `own` gave. A damaged file is kept beside the new one, because somebody may still mend it.
func save_own(path: String, data: Dictionary, state: String) -> bool:
	if state == "shut":
		return _no("%s can't be read now, so it isn't written over." % path)
	if state == "damaged" and DirAccess.copy_absolute(path, path + ".damaged") != OK:
		return _no("%s is damaged, and it can't be put aside." % path)
	return save(path, data)


func _no(text: String) -> bool:
	why = text
	return false


static func _value(v, deep: int) -> String:
	if v is Dictionary or v is Array:
		if v.is_empty() or deep > DEEP:
			return "{}" if v is Dictionary else "[]"
		var parts: Array = v.map(func(x): return _value(x, deep + 1)) if v is Array \
			else v.keys().map(func(k): return "%s: %s" % [_quoted(str(k)), _value(v[k], deep + 1)])
		var long: int = parts.reduce(func(sum, p): return sum + p.length() + 2, deep * 2)
		var lines: bool = parts.any(func(p): return p.contains("\n"))
		if long <= WIDE and not lines:
			return "[%s]" % ", ".join(parts) if v is Array else "{ %s }" % ", ".join(parts)
		var room := "  ".repeat(deep + 1)
		var text := ""
		if v is Array and not lines and v.all(func(x): return x is Array or not x is Dictionary):
			var row := ""
			for p in parts:             # points and numbers fill their rows
				if row != "" and row.length() + p.length() + 2 + room.length() > WIDE:
					text += room + row.strip_edges(false, true) + "\n"
					row = ""
				row += p + ", "
			text += room + row.trim_suffix(", ")
		else:
			text = room + (",\n" + room).join(parts)
		return ("[\n%s\n%s]" if v is Array else "{\n%s\n%s}") % [text, "  ".repeat(deep)]
	if v is float:
		if not is_finite(v):
			return "null"
		return str(int(v)) if v == floorf(v) and absf(v) < 1e15 else JSON.stringify(v)
	if v is String or v is StringName:
		return _quoted(str(v))
	return JSON.stringify(v)


static func _quoted(text: String) -> String:
	var out := JSON.stringify(text)
	for c in CONTROL:
		if out.contains(c):
			out = out.replace(c, "\\u%04x" % c.unicode_at(0))
	return out
