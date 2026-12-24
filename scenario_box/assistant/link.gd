extends Node
## The letterbox between the open editor and an assistant such as Claude, which runs in a program of its own on this PC.
## docs/assistant.md says how it works. No port is opened and nothing goes to the internet from here.
##
## It is off until the maker turns it on, and goes with the editor, which closes when a lobby or a match begins.
## folder.gd reads and writes the files. What an ask holds is checked in tools.gd.

signal changed

const FOLDER := "user://scenario_box/assistant"
const LOOK_EVERY := 0.1
const BEAT_EVERY := 2.0
const HANDS_BUSY := 10.0         # how long an ask waits while the maker drags something
const PICTURE := Vector2i(1200, 900)

var window: CanvasLayer
var tools: RefCounted
var home := ""                   # the folder of the mod
var folder := FOLDER
var on := false
var may_change := true           # or it may only look
var last_ask := -1.0             # seconds since the start of the game
var held := false                # the maker wants a moment without changes
var why := ""

var _box: RefCounted             # folder.gd
var _wait_look := 0.0
var _wait_beat := 0.0
var _working := false
var _waiting_since := -1.0
var _pictures := 0


func setup(the_window: CanvasLayer, words_list: Dictionary, load_part: Callable) -> void:
	window = the_window
	tools = load_part.call("assistant/tools.gd").new()
	tools.setup(window, words_list, load_part)
	tools.guide = FileAccess.get_file_as_string(home.path_join("assistant-guide.md")) + "\n" + FileAccess.get_file_as_string(home.path_join("assistant-guide-maps.md"))
	tools.picture = _take_picture
	_box = load_part.call("assistant/folder.gd").new()
	_box.setup(folder, words_list, load_part)
	process_mode = Node.PROCESS_MODE_ALWAYS


func path() -> String:
	return ProjectSettings.globalize_path(folder)


func has_helper() -> bool:
	_box.at = folder
	return _box.has_helper()


func turn_on() -> bool:
	_working = false
	_box.at = folder
	var about := FileAccess.get_file_as_string(home.path_join("assistant/letterbox.md"))
	var good: bool = _box.begin({"tools.json": FileAccess.get_file_as_string(home.path_join("assistant/tools.json")), "CLAUDE.md": about, "AGENTS.md": about, "GUIDE.md": tools.guide})
	why = _box.why
	if not good:
		return false
	on = true
	_beat()
	changed.emit()
	return true


func _beat() -> void:
	_wait_beat = BEAT_EVERY
	_box.beat({"mission": window.files.words(window.desk.edits.scenario.get("title", "")) if window.desk.edits != null else ""})


func turn_off() -> void:
	if not on:
		return
	on = false
	_box.end()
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
	var names: Array = _box.waiting()
	if not names.is_empty() and not _step_down():
		_take(names[0])


func _step_down() -> bool:
	if not _box.is_taken_over():
		return false
	on = false                       # the folder belongs to the other one now, so nothing in it is touched
	last_ask = -1.0
	why = window.look.say("map.help.taken")
	changed.emit()
	return true


func _take(file: String) -> void:
	var ask: Dictionary = _box.read(file)
	if ask.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var tool: String = ask.tool
	if tool in ["change", "take_back"] and not may_change:
		if not _box.clear_away(file):
			return
		_box.answer(file, {"ok": false, "text": "Your person lets you only look at this mission. Nothing was changed. Tell them what you would do, or ask them to press \"Claude\" at the top and allow changes."})
		return
	if tool in ["change", "take_back", "show"] and (held or window.hands_busy()):
		if _waiting_since < 0.0:
			_waiting_since = now
		if not held and now - _waiting_since < HANDS_BUSY:
			return
		_waiting_since = -1.0
		if not _box.clear_away(file):
			return
		_box.answer(file, {"ok": false, "text": "Your person pressed \"Wait\" and wants a moment without changes. Nothing was changed. Say what you would do next, and go on when they tell you to."} if held else
			{"ok": false, "text": "Your person is in the middle of drawing or answering something in the editor. Nothing was changed. Try again in a moment."})
		return
	_waiting_since = -1.0
	if not _box.clear_away(file):
		return
	_working = true
	if tool in ["change", "take_back"]:
		window.finish_writing()
	last_ask = now
	var with = ask.with
	var answer: Dictionary = await tools.use(tool, with) if with is Dictionary else {"ok": false, "text": "\"with\" has entries with names, inside { }."}
	_working = false
	# Behind a battle the window stands still and keeps no copies by itself.
	if tool in ["change", "take_back"] and not window.can_process():
		window.keep()
	if not on:
		return
	_box.answer(file, answer)
	changed.emit()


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
