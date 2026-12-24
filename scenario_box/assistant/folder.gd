extends RefCounted
## A folder on this PC through which an AI program and the Box talk: asks come in as files, answers go out as files. link.gd
## uses one for the open editor, commander.gd one for a running battle. docs/assistant.md, "The letterbox", describes it.
##
## Everything in it may have been written by anybody. So only names of the expected form are looked at, sizes are limited, and
## no part of the folder may lead somewhere else. What an ask holds is checked by whoever carries it out.

const MOST_KB := 1024
const HALF_WRITTEN := 1.0        # seconds that a file may take to be written
const MOST_ANSWERS := 60
const PARTS := ["asks", "answers", "pictures"]

var at := ""                     # user://...
var why := ""                    # why something didn't work, in words

var _reader: RefCounted
var _me := ""                    # tells this window from another one that uses the same folder
var _broken := {}                # file -> since when it can't be read
var _held := {}                  # file -> when it was found that another program still holds it
var _name := RegEx.create_from_string("^[A-Za-z0-9_-]{1,40}\\.json$")
var _answers := []


func setup(where: String, words_list: Dictionary, load_part: Callable) -> void:
	at = where
	_reader = load_part.call("format/reader.gd").new()
	_reader.words_list = words_list


func path() -> String:
	return ProjectSettings.globalize_path(at)


## Makes it anew, with these files in it: {name: text}.
func begin(files: Dictionary) -> bool:
	why = ""
	_broken = {}
	_held = {}
	_answers = []
	for n in PARTS:
		if DirAccess.make_dir_recursive_absolute(at.path_join(n)) != OK:
			why = "The folder %s can't be made." % path()
			return false
		# These folders are emptied, so none of them may lead to somebody's own files.
		if _is_link(n):
			why = "%s leads to another folder. Remove it, and turn this on again." % path().path_join(n)
			return false
		_empty(n)
	for n in files:
		if not write(n, files[n]):
			return false
	# The helper is a download of its own, so that the Box holds no program. Whoever wants it here puts it into this folder.
	if has_helper():
		write(".mcp.json", JSON.stringify({"mcpServers": {"scenario-box": {"command": "node", "args": ["server.js"]}}}, "  "))
	else:
		DirAccess.remove_absolute(at.path_join(".mcp.json"))
	_me = "%d-%d" % [OS.get_process_id(), get_instance_id()]
	return true


func has_helper() -> bool:
	return FileAccess.file_exists(at.path_join("server.js"))


## Says that somebody listens. Every two seconds, because an old one doesn't count.
func beat(about: Dictionary) -> void:
	write("state.json", JSON.stringify({"open": true, "at": int(Time.get_unix_time_from_system()), "version": 1, "by": _me}.merged(about)))


## Two windows with one letterbox would each answer half of the asks. The one that was turned on last keeps it.
func is_taken_over() -> bool:
	var file := at.path_join("state.json")
	if not FileAccess.file_exists(file) or FileAccess.get_size(file) > 10000:
		return false
	var json := JSON.new()
	return json.parse(FileAccess.get_file_as_string(file)) == OK and json.data is Dictionary and json.data.get("by", _me) is String and json.data.get("by", _me) != _me


func end() -> void:
	DirAccess.remove_absolute(at.path_join("state.json"))
	for n in PARTS:
		_empty(n)


## The names of the asks that wait, in their order.
func waiting() -> Array:
	var dir := DirAccess.open(at.path_join("asks"))
	if dir == null:
		return []
	var names := Array(dir.get_files()).filter(func(n: String) -> bool: return _name.search(n) != null and not dir.is_link(n))
	names.sort()
	var now := Time.get_ticks_msec() / 1000.0
	return names.filter(func(n: String) -> bool: return now - _held.get(n, -HALF_WRITTEN) >= HALF_WRITTEN)


## An ask: {"tool", "with"}. {} if it isn't whole yet, or if it is wrong and was answered with that.
func read(file: String) -> Dictionary:
	var from := at.path_join("asks").path_join(file)
	var size := FileAccess.get_size(from)
	if size > MOST_KB * 1024:
		if clear_away(file):
			answer(file, {"ok": false, "text": "This ask is too large: %d KB, at most %d." % [size / 1024, MOST_KB]})
		return {}
	_reader.found = []
	var ask = _reader.parse("your ask", FileAccess.get_file_as_string(from))
	if ask is Dictionary:
		_broken.erase(file)
		return {"tool": str(ask.get("tool", "")), "with": ask.get("with", {})}
	var now := Time.get_ticks_msec() / 1000.0
	# Some programs write a file bit by bit.
	if not _broken.has(file):
		_broken[file] = now
	if now - _broken[file] > HALF_WRITTEN and clear_away(file):
		_broken.erase(file)
		var f: Dictionary = _reader.found[0] if not _reader.found.is_empty() else {"where": "", "text": "It can't be read."}
		answer(file, {"ok": false, "text": "This ask isn't right%s. %s" % [", " + f.where if f.where != "" else "", f.text]})
	return {}


## An ask counts only once it is gone from the folder. Otherwise it would be done again at every look.
func clear_away(file: String) -> bool:
	if DirAccess.remove_absolute(at.path_join("asks").path_join(file)) == OK:
		_held.erase(file)
		return true
	_held[file] = Time.get_ticks_msec() / 1000.0
	return false


func answer(file: String, said: Dictionary) -> void:
	write("answers/" + file, JSON.stringify(said))
	_answers.append(file)
	while _answers.size() > MOST_ANSWERS:
		DirAccess.remove_absolute(at.path_join("answers").path_join(_answers.pop_front()))


## Beside it first and then swapped, so that nobody reads half a file.
func write(file: String, text: String) -> bool:
	var to := at.path_join(file)
	var f := FileAccess.open(to + ".part", FileAccess.WRITE)
	if f == null:
		why = "%s can't be written." % ProjectSettings.globalize_path(to)
		return false
	f.store_string(text)
	f.close()
	return DirAccess.rename_absolute(to + ".part", to) == OK


func _is_link(part: String) -> bool:
	var dir := DirAccess.open(at)
	return dir != null and dir.is_link(part)


func _empty(part: String) -> void:
	if _is_link(part):
		return
	var dir := DirAccess.open(at.path_join(part))
	if dir != null:
		for n in dir.get_files():
			dir.remove(n)
