extends Node
## The letterbox between the open editor and an assistant such as Claude, which runs in a program of its own on this PC.
## docs/assistant.md says how it works. No port is opened and nothing goes to the internet from here.
##
## It is off until the maker turns it on, and goes with the editor, which closes when a lobby or a match begins.
## Everything in the folder may have been written by anybody, so only names of the expected form are looked at, sizes
## are limited, and what an ask holds is checked in tools.gd.

signal changed

const FOLDER := "user://scenario_box/assistant"
const LOOK_EVERY := 0.1
const BEAT_EVERY := 2.0
const MOST_KB := 1024
const HALF_WRITTEN := 1.0        # seconds that a file may take to be written
const HANDS_BUSY := 10.0         # how long an ask waits while the maker drags something
const PICTURE := Vector2i(1200, 900)
const MOST_ANSWERS := 60

var window: CanvasLayer
var tools: RefCounted
var home := ""                   # the folder of the mod
var folder := FOLDER
var on := false
var may_change := true           # or it may only look
var last_ask := -1.0             # seconds since the start of the game
var held := false                # the maker wants a moment without changes
var why := ""

var _reader: RefCounted
var _wait_look := 0.0
var _wait_beat := 0.0
var _working := false
var _broken := {}                # file -> since when it can't be read
var _held := {}                  # file -> when it was found that another program still holds it
var _waiting_since := -1.0
var _name := RegEx.create_from_string("^[A-Za-z0-9_-]{1,40}\\.json$")
var _answers := []
var _pictures := 0
var _me := ""                    # tells this window from another one that uses the same folder


func setup(the_window: CanvasLayer, words_list: Dictionary, load_part: Callable) -> void:
	window = the_window
	tools = load_part.call("assistant/tools.gd").new()
	tools.setup(window, words_list, load_part)
	tools.guide = FileAccess.get_file_as_string(home.path_join("assistant-guide.md")) + "\n" + FileAccess.get_file_as_string(home.path_join("assistant-guide-maps.md"))
	tools.picture = _take_picture
	_reader = load_part.call("format/reader.gd").new()
	_reader.words_list = words_list
	process_mode = Node.PROCESS_MODE_ALWAYS


func path() -> String:
	return ProjectSettings.globalize_path(folder)


func has_helper() -> bool:
	return FileAccess.file_exists(folder.path_join("server.js"))


func turn_on() -> bool:
	why = ""
	_working = false
	_broken = {}
	_held = {}
	for n in ["asks", "answers", "pictures"]:
		if DirAccess.make_dir_recursive_absolute(folder.path_join(n)) != OK:
			why = "The folder %s can't be made." % path()
			return false
		# These folders are emptied, so none of them may lead to somebody's own files.
		if _is_link(n):
			why = "%s leads to another folder. Remove it, and turn this on again." % path().path_join(n)
			return false
		_empty(n)
	for file in [["tools.json", "tools.json"], ["letterbox.md", "CLAUDE.md"], ["letterbox.md", "AGENTS.md"]]:
		if not _write(file[1], FileAccess.get_file_as_string(home.path_join("assistant").path_join(file[0]))):
			return false
	_write("GUIDE.md", tools.guide)
	# The helper is a download of its own, so that the Box holds no program. Whoever wants it here puts it into this folder.
	if has_helper():
		_write(".mcp.json", JSON.stringify({"mcpServers": {"scenario-box": {"command": "node", "args": ["server.js"]}}}, "  "))
	else:
		DirAccess.remove_absolute(folder.path_join(".mcp.json"))
	on = true
	_me = "%d-%d" % [OS.get_process_id(), get_instance_id()]
	_beat()
	changed.emit()
	return true


func _beat() -> void:
	_wait_beat = BEAT_EVERY
	_write("state.json", JSON.stringify({"open": true, "at": int(Time.get_unix_time_from_system()), "version": 1, "by": _me,
		"mission": window.files.words(window.desk.edits.scenario.get("title", "")) if window.desk.edits != null else ""}))


## Two windows with one letterbox would each answer half of the asks. The one that was turned on last keeps it.
func _is_taken_over() -> bool:
	var file := folder.path_join("state.json")
	if not FileAccess.file_exists(file) or FileAccess.get_size(file) > 10000:
		return false
	var json := JSON.new()
	return json.parse(FileAccess.get_file_as_string(file)) == OK and json.data is Dictionary and json.data.get("by", _me) is String and json.data.get("by", _me) != _me


func turn_off() -> void:
	if not on:
		return
	on = false
	for file in ["state.json"]:
		DirAccess.remove_absolute(folder.path_join(file))
	for n in ["asks", "answers", "pictures"]:
		_empty(n)
	last_ask = -1.0
	held = false
	tools.pins = []
	changed.emit()


func _exit_tree() -> void:
	turn_off()


## Asks have come in lately, or it said that more changes follow.
func is_working() -> bool:
	if not on or last_ask < 0.0:
		return false
	var since := Time.get_ticks_msec() / 1000.0 - last_ask
	return since < (MORE_COMES if not tools.made.is_empty() and tools.made[-1].left > 0 else JUST_NOW)

const JUST_NOW := 15.0
const MORE_COMES := 120.0


# --- Asks and answers

func _process(seconds: float) -> void:
	if not on:
		return
	_wait_beat -= seconds
	if _wait_beat <= 0.0:
		if _step_down():
			return
		_beat()
	_wait_look -= seconds
	if _wait_look > 0.0 or _working:
		return
	_wait_look = LOOK_EVERY
	var dir := DirAccess.open(folder.path_join("asks"))
	if dir == null:
		return
	var names := Array(dir.get_files()).filter(func(n: String) -> bool: return _name.search(n) != null and not dir.is_link(n))
	names.sort()
	var now := Time.get_ticks_msec() / 1000.0
	names = names.filter(func(n: String) -> bool: return now - _held.get(n, -HALF_WRITTEN) >= HALF_WRITTEN)
	if not names.is_empty() and not _step_down():
		_take(names[0])


func _step_down() -> bool:
	if not _is_taken_over():
		return false
	on = false                       # the folder belongs to the other one now, so nothing in it is touched
	last_ask = -1.0
	why = window.look.say("map.help.taken")
	changed.emit()
	return true


# An ask counts only once it is gone from the folder. Otherwise it would be done again at every look.
func _clear_away(file: String) -> bool:
	if DirAccess.remove_absolute(folder.path_join("asks").path_join(file)) == OK:
		_held.erase(file)
		return true
	_held[file] = Time.get_ticks_msec() / 1000.0
	return false


func _take(file: String) -> void:
	var from := folder.path_join("asks").path_join(file)
	var size := FileAccess.get_size(from)
	if size > MOST_KB * 1024:
		if not _clear_away(file):
			return
		_answer(file, {"ok": false, "text": "This ask is too large: %d KB, at most %d." % [size / 1024, MOST_KB]})
		return
	_reader.found = []
	var ask = _reader.parse("your ask", FileAccess.get_file_as_string(from))
	var now := Time.get_ticks_msec() / 1000.0
	if ask == null:
		# Some programs write a file bit by bit.
		if not _broken.has(file):
			_broken[file] = now
		if now - _broken[file] > HALF_WRITTEN:
			if not _clear_away(file):
				return
			_broken.erase(file)
			var f: Dictionary = _reader.found[0] if not _reader.found.is_empty() else {"where": "", "text": "It can't be read."}
			_answer(file, {"ok": false, "text": "This ask isn't right%s. %s" % [", " + f.where if f.where != "" else "", f.text]})
		return
	_broken.erase(file)
	var tool := str(ask.get("tool", ""))
	if tool in ["change", "take_back"] and not may_change:
		if not _clear_away(file):
			return
		_answer(file, {"ok": false, "text": "Your person lets you only look at this mission. Nothing was changed. Tell them what you would do, or ask them to press \"Claude\" at the top and allow changes."})
		return
	if tool in ["change", "take_back", "show"] and (held or window.hands_busy()):
		if _waiting_since < 0.0:
			_waiting_since = now
		if not held and now - _waiting_since < HANDS_BUSY:
			return
		_waiting_since = -1.0
		if not _clear_away(file):
			return
		_answer(file, {"ok": false, "text": "Your person pressed \"Wait\" and wants a moment without changes. Nothing was changed. Say what you would do next, and go on when they tell you to."} if held else
			{"ok": false, "text": "Your person is in the middle of drawing or answering something in the editor. Nothing was changed. Try again in a moment."})
		return
	_waiting_since = -1.0
	if not _clear_away(file):
		return
	_working = true
	if tool in ["change", "take_back"]:
		window.finish_writing()
	last_ask = now
	var with = ask.get("with", {})
	var answer: Dictionary = await tools.use(tool, with) if with is Dictionary else {"ok": false, "text": "\"with\" has entries with names, inside { }."}
	_working = false
	# Behind a battle the window stands still and keeps no copies by itself.
	if tool in ["change", "take_back"] and not window.can_process():
		window.keep()
	if not on:
		return
	_answer(file, answer)
	changed.emit()


func _answer(file: String, answer: Dictionary) -> void:
	_write("answers/" + file, JSON.stringify(answer))
	_answers.append(file)
	while _answers.size() > MOST_ANSWERS:
		DirAccess.remove_absolute(folder.path_join("answers").path_join(_answers.pop_front()))


# Beside it first and then swapped, so that nobody reads half a file.
func _write(file: String, text: String) -> bool:
	var to := folder.path_join(file)
	var f := FileAccess.open(to + ".part", FileAccess.WRITE)
	if f == null:
		why = "%s can't be written." % ProjectSettings.globalize_path(to)
		return false
	f.store_string(text)
	f.close()
	return DirAccess.rename_absolute(to + ".part", to) == OK


func _is_link(part: String) -> bool:
	var dir := DirAccess.open(folder)
	return dir != null and dir.is_link(part)


func _empty(part: String) -> void:
	if _is_link(part):
		return
	var dir := DirAccess.open(folder.path_join(part))
	if dir != null:
		for n in dir.get_files():
			dir.remove(n)


# --- A picture of the plan

func _take_picture(area: Rect2) -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	var port := SubViewport.new()
	port.size = PICTURE
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var view: Control = window.copy_of_view()
	port.add_child(view)
	add_child(port)
	view.size = Vector2(PICTURE)
	view.fit(area, 0.0)
	var image: Image = port.get_texture().get_image() if await _is_drawn() else null
	port.queue_free()
	if image == null or image.is_empty():
		return ""
	_pictures = _pictures % 6 + 1
	var file := "pictures/%d.png" % _pictures
	return path().path_join(file) if image.save_png(folder.path_join(file)) == OK else ""


# Waits for two frames. A minimised window draws none by itself, and waiting for them would hold up every later ask.
func _is_drawn() -> bool:
	var drawn := [0]
	var count := func() -> void: drawn[0] += 1
	RenderingServer.frame_post_draw.connect(count)
	for i in 120:
		await get_tree().process_frame
		if drawn[0] >= 2:
			break
		if not DisplayServer.window_can_draw():
			RenderingServer.force_draw(false)
	RenderingServer.frame_post_draw.disconnect(count)
	return drawn[0] >= 2


# --- What the maker points at

func pin(p: Vector2) -> void:
	var used: Array = tools.pins.map(func(one: Dictionary) -> String: return one.name)
	var name := ""
	for c in "ABCDEFGHI":
		if name == "" and not c in used:
			name = c
	if name == "":
		name = tools.pins.pop_front().name
	tools.pins.append({"name": name, "at": p.snappedf(0.1), "when": Time.get_ticks_msec() / 1000.0})
	changed.emit()


func clear_pins() -> void:
	tools.pins = []
	changed.emit()


func clicked(p: Vector2) -> void:
	tools.clicked = {"at": p, "when": Time.get_ticks_msec() / 1000.0}
