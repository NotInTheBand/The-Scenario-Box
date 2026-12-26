extends RefCounted
## Reusable pieces of a map: a strongpoint, a farm with its yard. A piece is a file with the same entries as a map, measured
## from its own middle, and "own" and "enemy" instead of sides. They come from packs, from the player's own collection, and
## from strangers, so everything in them is checked before the editor sees it.

const TOP := ["format", "name", "about", "note", "sides", "works", "buildings", "props", "craters", "country"]
const SIDES := ["own", "enemy"]
const REACH := 1500.0               # metres from the middle of a piece
const NAME_LETTERS := 60
const ABOUT_LETTERS := 400
const MOST_FILES := 500

var why := ""
var _reader                         # reader.gd, for its way of looking at files
var _maps                           # map_check.gd
var _data                           # map_data.gd
var _writer                         # writer.gd, or null if nothing is saved here
var _known := {}                    # file -> [when it was changed, what `list` said], because lists ask often


func setup(reader, map_check, writer) -> void:
	_reader = reader
	_maps = map_check
	_data = map_check._d
	_writer = writer


## What is wrong with a piece, worst first, like map_check.check.
func check(piece: Dictionary) -> Array:
	var found: Array = _maps.check_entries(piece, SIDES)
	var say := func(level: String, where: String, text: String) -> void:
		found.push_front({"level": level, "text": text, "where": where})
	for key in piece:
		if key == "changes":
			say.call("error", "changes", "Changes belong to the buildings of one map, so a piece can't hold them.")
		elif not key in TOP:
			found.append({"level": "note", "text": "\"%s\" isn't known here. It is kept but does nothing." % str(key).left(60), "where": ""})
	if piece.has("format") and not (piece.format is float or piece.format is int):
		say.call("error", "format", "This has to be the number 1.")
	elif piece.get("format", 0) != 1:
		say.call("error", "format", "This piece has format %s, and this version of The Scenario Box reads format 1." % str(piece.get("format", "no")).left(20))
	for key in {"name": NAME_LETTERS, "about": ABOUT_LETTERS}:
		var most: int = {"name": NAME_LETTERS, "about": ABOUT_LETTERS}[key]
		if key == "name" and not piece.has(key) or piece.has(key) and (not piece[key] is String or piece[key].length() > most or key == "name" and piece[key].strip_edges() == ""):
			say.call("error", key, "A piece needs a \"%s\" of at most %d letters." % [key, most] if key == "name" else "\"about\" is a text of at most %d letters." % most)
	if piece.has("sides") and (not piece.sides is Dictionary or piece.sides.keys().any(func(k): return not k in SIDES) or piece.sides.values().any(func(v): return not v is String)):
		say.call("error", "sides", "This can only name who \"own\" and \"enemy\" are.")
	if found.any(func(f): return f.level == "error"):
		return found
	var things := 0
	var points := 0
	for layer in _data.layers():
		var all: Dictionary = _data.layer_in({"map": piece}, layer)
		things += all.size()
		for n in all:
			var some: PackedVector2Array = _data.points_of(layer, all[n])
			points += some.size()
			for p in some:
				if maxf(absf(p.x), absf(p.y)) > REACH:
					say.call("error", "%s.%s" % [layer, n], "This is more than %d m away from the middle of the piece." % REACH)
					return found
	if things == 0:
		say.call("error", "", "This piece is empty.")
	if points > int(_data.limits.get("map_points", 16000)):
		say.call("error", "", "All lines and outlines together have %d points, at most %d." % [points, int(_data.limits.get("map_points", 16000))])
	return found


## A piece from pasted text: {"piece", "found"}. "piece" is empty if it can't be used, and "found" says why.
func from_text(text: String, file := "") -> Dictionary:
	var most: int = _reader.limit("file_kb", 2048) * 1024
	if text.length() > most:
		return _bad(file, "This is too long: at most %d KB." % (most / 1024))
	var before: Array = _reader.found
	_reader.found = []
	var piece = _reader.parse(file, text)
	var found: Array = _reader.found
	_reader.found = before
	if piece == null:
		return {"piece": {}, "found": found}
	found = check(piece)
	for f in found:
		f["file"] = file
	return {"piece": {} if found.any(func(f): return f.level == "error") else piece, "found": found}


## A piece from a file, as from_text. `path` comes from list(), never from inside a pack.
func read(path: String) -> Dictionary:
	var file := path.get_file()
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null or not dir.file_exists(file):
		return _bad(file, "This file is missing.")
	if dir.is_link(file):
		return _bad(file, "This is a link to another place, not a file.")
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _bad(file, "This file can't be read: %s." % error_string(FileAccess.get_open_error()))
	var most: int = _reader.limit("file_kb", 2048) * 1024
	if f.get_length() > most:
		return _bad(file, "This file is too large: %d KB, at most %d." % [f.get_length() / 1024, most / 1024])
	return from_text(f.get_buffer(f.get_length()).get_string_from_utf8(), file)


## The pieces in a folder, by name: [{"name", "file", "about", "size": [w, d], "things", "found"}]. One that can't be used
## has "broken": true, and "found" says why.
func list(folder: String) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(folder):
		return out
	var names := Array(DirAccess.get_files_at(folder)).filter(func(n): return n.get_extension() == "json" and _reader.is_name(n.get_basename()))
	names.sort()
	for n in names.slice(0, MOST_FILES):
		var path := folder.path_join(n)
		var changed := [FileAccess.get_modified_time(path), FileAccess.get_size(path)]
		if not _known.has(path) or _known[path][0] != changed:
			_known[path] = [changed, _about(path, n.get_basename())]
		out.append(_known[path][1].duplicate(true))
	out.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
	return out


func _about(path: String, n: String) -> Dictionary:
	var one := read(path)
	if one.piece.is_empty():
		return {"name": n, "file": path, "about": "", "size": [0, 0], "things": 0, "found": one.found, "broken": true}
	var about := told(one.piece)
	about["file"] = path
	about["found"] = one.found
	return about


## What a list shows about a good piece.
func told(piece: Dictionary) -> Dictionary:
	var area := Rect2()
	var things := 0
	for layer in _data.layers():
		var all: Dictionary = _data.layer_in({"map": piece}, layer)
		for n in all:
			var b: Rect2 = _data.bounds_of(layer, all[n])
			area = b if things == 0 else area.merge(b)
			things += 1
	return {"name": piece.name, "about": piece.get("about", ""), "size": [roundi(area.size.x), roundi(area.size.y)], "things": things,
		"land": things > 0 and piece.get("country") is Dictionary and not piece.country.is_empty()}


## Keeps a piece in a folder. The file is named after it, and gets a number if that name is taken. "": look at `why`.
func save(folder: String, piece: Dictionary) -> String:
	why = ""
	var clean := piece.duplicate(true)
	clean.erase("sides")            # who they were on the map it was copied from
	var found := check(clean)
	for f in found:
		if f.level == "error":
			why = f.text
			return ""
	var plain := ""
	for c in str(clean.name).to_lower():
		plain += c if c in "abcdefghijklmnopqrstuvwxyz0123456789" else "_"
	while plain.contains("__"):
		plain = plain.replace("__", "_")
	plain = plain.lstrip("_0123456789").left(40).rstrip("_")
	# Windows keeps names such as "con" and "nul" for itself.
	if plain == "" or plain in ["con", "prn", "aux", "nul"] or plain.length() == 4 and plain.left(3) in ["com", "lpt"]:
		plain = ("piece_" + plain).trim_suffix("_")
	var file := plain
	var i := 2
	while FileAccess.file_exists(folder.path_join(file + ".json")):
		file = "%s_%d" % [plain, i]
		i += 1
	var path := folder.path_join(file + ".json")
	if not _writer.save(path, clean):
		why = _writer.why
		return ""
	return path


func _bad(file: String, text: String) -> Dictionary:
	return {"piece": {}, "found": [{"level": "error", "file": file, "where": "", "text": text}]}
