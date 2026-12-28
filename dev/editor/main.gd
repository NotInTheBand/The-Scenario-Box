extends Node
## Tries the editor's window without the game, with the mouse and the keys, and can take pictures. See README.md.

const BOX := "../../scenario_box"

var editor: Node
var game: Node
var look: RefCounted
var options := {}
var box := ""
var with_radio: Node                 # dev/with_radio.gd, with --radio=<folder>
var failed := 0
var at := ""
var catcher := Catcher.new()
var _scripts := {}

## A mistake inside a script is only a line in the log. Here it counts as a failure.
class Catcher extends Logger:
	var errors := []
	func _log_error(_f: String, file: String, line: int, code: String, why: String, _e: bool, _t: int, _b: Array) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, why])


func _ready() -> void:
	OS.add_logger(catcher)
	for part in OS.get_cmdline_user_args():
		options[part.get_slice("=", 0).trim_prefix("--")] = part.get_slice("=", 1)
	box = ProjectSettings.globalize_path("res://").path_join(BOX).simplify_path()
	at = OS.get_cache_dir().path_join("scenario-box-editor-tries-%d" % OS.get_process_id())
	# With --play only: the tries empty their folder at the end.
	if options.has("play") and options.get("files", "") != "":
		at = options.files
	var words = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("text/en.json")))
	var list = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("format/words.json")))
	list["box_version"] = "0.1.0"
	if options.has("soon"):
		_take_off_soon(list)
	look = _part("screens/look.gd").new()
	look.art_home = box.path_join("art") if not options.has("no-art") else ""
	look.words = _longer(words) if options.has("long") else words
	if options.has("language"):
		var language: RefCounted = _part("format/language.gd").new()
		language.own = at.path_join("no_translations")
		language.setup(words, box.path_join("text"))
		language.use(options.language)
		look.words = language.words
		look.language = language
	look.larger = float(options.get("text", "100")) / 100.0
	look.strong = options.has("contrast")
	look.shapes = options.has("shapes")
	for colour in look.STRONG if look.strong else {}:
		look.set(colour, look.STRONG[colour])
	game = preload("res://made_up_game.gd").new()
	add_child(game)
	editor = _part("screens/editor/editor.gd").new()
	add_child(editor)
	if options.has("radio"):             # everything is heard through Radio, whose folder this is
		with_radio = load(box.path_join("../dev/with_radio.gd").simplify_path()).new()
		add_child(with_radio)
		editor.heard = with_radio.start(options.radio, _part)
	editor.folders = {"mine": at.path_join("mine"), "kept": at.path_join("kept"), "pieces": at.path_join("pieces"), "assistant": at.path_join("assistant")}
	editor.home = box
	editor.examples = [box.path_join("examples/last_truck"), box.path_join("examples/cold_engine")]
	_check("all scripts load", editor.setup(_part, look, list) and editor.load_all())
	editor.said.connect(game.hear)
	game.told.connect(editor.hear)
	if options.has("play"):
		editor.open()
		editor.closed.connect(get_tree().quit)
		if options.has("assistant"):
			await _play_with_assistant()
		return
	get_tree().create_timer(600.0 if options.has("only") else 2400.0).timeout.connect(func() -> void:
		print("FAILED  the tries stopped on the way")
		_end(1))
	await _wait(0.2)
	var tries = preload("res://tries.gd").new()
	tries.t = self
	await tries.run(options.get("only", ""))
	for error in catcher.errors.slice(0, 12):
		_check("script error: " + error, false)
	print("All tries passed." if failed == 0 else "%d tries failed." % failed)
	_end(mini(failed, 1))


## A new mission on a made-up map, with the letterbox open in a folder of your choice, so that an assistant can join in.
func _play_with_assistant() -> void:
	var w: CanvasLayer = editor.window
	w.link.folder = options.assistant
	w.make_new()
	await write("Try with an assistant")
	await key(KEY_ENTER)
	await _wait(0.4)
	await push(look.say("map.pick.roll"))
	await _wait(0.4)
	await push(look.say("map.pick.use"))
	await _wait(0.4)
	print("The letterbox is open: ", w.link.path() if w.link.turn_on() else w.link.why)


## Words that aren't built yet can be tried in the window, too.
func _take_off_soon(value: Variant) -> void:
	if value is Dictionary:
		value.erase("soon")
		value.erase("soon_fields")
		for one in value.values():
			_take_off_soon(one)


func _end(code: int) -> void:
	for folder in ["mine", "kept", "pieces", "strange", "assistant", "shared"]:
		_empty(at.path_join(folder))
	DirAccess.remove_absolute(at)
	get_tree().quit(code)


func _empty(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for n in DirAccess.get_directories_at(folder):
		_empty(folder.path_join(n))
	for n in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(n))
	DirAccess.remove_absolute(folder)


# Compiled from text, as DefiladeSE does it.
func _part(path: String) -> GDScript:
	if not _scripts.has(path):
		var made := GDScript.new()
		var file := box.path_join(path)
		made.source_code = FileAccess.get_file_as_string(file)
		_scripts[path] = made if made.reload() == OK else null
		if _scripts[path] == null:
			print("        can't be compiled: ", path)
	return _scripts[path]


# --- Like a person -------------------------------------------------------------------------------

func key(code: Key, ctrl := false, shift := false, alt := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.alt_pressed = alt
		Input.parse_input_event(event)
		await _wait(0.02)


func press_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	await _wait(0.05)


## `p` in window coordinates (1600 by 900).
func move_to(p: Vector2, held := 0, shift := false, alt := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = get_window().get_final_transform() * p
	event.global_position = event.position
	event.button_mask = held
	event.shift_pressed = shift
	event.alt_pressed = alt
	Input.parse_input_event(event)
	await _wait(0.02)


func press(p: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, twice := false, shift := false, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.double_click = twice and down
	event.position = get_window().get_final_transform() * p
	event.global_position = event.position
	event.button_mask = (1 << (button - 1)) if down else 0
	event.shift_pressed = shift
	event.alt_pressed = alt
	Input.parse_input_event(event)
	await _wait(0.02)


func click(p: Vector2, button := MOUSE_BUTTON_LEFT, shift := false) -> void:
	await move_to(p, 0, shift)
	await press(p, true, button, false, shift)
	await press(p, false, button, false, shift)


func drag(line: Array, button := MOUSE_BUTTON_LEFT, shift := false) -> void:
	await move_to(line[0])
	await press(line[0], true, button, false, shift)
	for i in range(1, line.size()):
		for part in 4:
			await move_to(line[i - 1].lerp(line[i], (part + 1) / 4.0), 1 << (button - 1), shift)
	await press(line[-1], false, button, false, shift)


func write(text: String) -> void:
	for c in text:
		var event := InputEventKey.new()
		event.unicode = c.unicode_at(0)
		event.pressed = true
		Input.parse_input_event(event)
		await get_tree().process_frame


## The button with these words, or with this tip.
func button(text: String) -> Button:
	for node in editor.window.find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and (node.text.nocasecmp_to(text) == 0 or node.tooltip_text == text):
			return node
	return null


## The check runs a moment after a change, and the lines with what it found move the rest of a page. A person sees that and
## aims anew. A try that aimed just before would press beside the button.
func still() -> void:
	for i in 40:
		if editor.window._wait_check < 0.0:
			break
		await _wait(0.05)


func push(text: String) -> bool:
	await still()
	var found := button(text)
	# A page that was just filled moves for a moment, on a busy computer longer. Nobody would press before it stands still.
	for i in 10:
		var at := found.global_position if found != null else Vector2.INF
		await get_tree().process_frame
		await get_tree().process_frame
		found = button(text)
		if found != null and found.global_position == at:
			break
	if found == null or found.disabled:
		return false
	# As a person would, scroll to what is further down. What the check finds can push it on, up to the moment of the press.
	for i in 10:
		var above := found.get_parent()
		while above is Control and not above is ScrollContainer:
			above = above.get_parent()
		if above is ScrollContainer:
			above.ensure_control_visible(found)
			await _wait(0.05)
			# And a bit more, because a bar can lie over the lower edge.
			if is_instance_valid(found) and found.get_global_rect().end.y > above.get_global_rect().end.y - 60.0:
				above.scroll_vertical += 60
				await _wait(0.05)
		if not is_instance_valid(found):
			found = button(text)
			if found == null:
				return false
			continue
		var aim := found.get_global_rect().get_center()
		await move_to(aim)
		var still := button(text)
		if still == null:
			return false
		if still == found and found.get_global_rect().get_center().is_equal_approx(aim) and (not above is ScrollContainer or above.get_global_rect().has_point(aim)):
			break
		found = still
	var there := found.get_global_rect().get_center()
	await press(there, true)
	await press(there, false)
	await _wait(0.05)
	return true


func shot(name: String) -> void:
	await _wait(0.12)
	if options.has("shots"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(options.shots.path_join(name + ".png"))


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.01


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	# A long list shows its first entries at once and the others in the pictures after that, on a slow computer some time later.
	var window = editor.get("window") if editor != null else null
	for i in 600:
		if window == null or not is_instance_valid(window) or window.get("_mission_sheet") == null or not window._mission_sheet.is_filling():
			return
		await get_tree().process_frame


func _check(what: String, good: bool) -> bool:
	print(("ok      " if good else "FAILED  ") + what)
	if not good:
		failed += 1
	return good


## Words 40% longer than the English ones, as other languages have them.
func _longer(all: Dictionary) -> Dictionary:
	var out := {}
	for key: String in all:
		var text: String = all[key]
		var more := ""
		while more.length() < text.length() * 0.4:
			more += "ßäöéü "[more.length() % 6]
		# What other parts say is found again by its English words, so those stay.
		if key.begins_with("why.") or key.begins_with("unit."):
			out[key] = text
			continue
		out[key] = text + " " + more.strip_edges() if text.length() > 1 else text
	return out
