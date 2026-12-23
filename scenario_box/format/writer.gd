extends RefCounted
## Writes scenarios and pieces as JSON that people and AI assistants can read: what is short stays on one line, points stand
## in rows, whole numbers have no ".0", and everything keeps its order.

const WIDE := 120
const DEEP := 40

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
	error = DirAccess.rename_absolute(part, path)
	if error != OK:
		return _no("%s can't be replaced: %s. What you made is in %s." % [path, error_string(error), part])
	return true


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


# Godot leaves some control characters as they are, which other programs refuse.
static func _quoted(text: String) -> String:
	var out := JSON.stringify(text)
	for i in range(1, 32):
		if out.contains(char(i)):
			out = out.replace(char(i), "\\u%04x" % i)
	return out
