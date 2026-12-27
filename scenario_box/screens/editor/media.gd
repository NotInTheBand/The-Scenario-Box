extends Control
## The sheet for sounds and faces. It has a tab for each kind of thing, in a file of its own, and what all of them need is here.
## Files come in through `add_files` alone, by a button or dropped onto the window, and the tabs hear of them.
##
## A file is written when it is added, a mission only when it is saved. So a mission that has no folder yet is saved first.

const PICTURES := ["png", "jpg", "jpeg"]
const MEDIA := ["ogg", "mp3", "wav", "png"]     # as in reader.gd
## The tabs and their files. Each has `media` and fill(all), and may have came(files): files came into the pack, how many of them found their place?
const TABS := {"voices": "voices", "music": "media_music", "around": "media_around", "files": "media_files"}
const SHOWN_IN := {"music": "music", "sounds": "around"}     # part of the mission -> the tab that opens with one of it
const MOST_AT_ONCE := 200
const FACE := Vector2(52, 62)

var sheet: Control
var mission: RefCounted:
	get: return sheet.mission
var parts: RefCounted:
	get: return sheet.parts
var look: RefCounted:
	get: return sheet.look
var window: CanvasLayer:
	get: return sheet.window
var files: RefCounted:
	get: return sheet.window.files

var _scroll: ScrollContainer
var _all: VBoxContainer
var _shown := false
var open_tab := "voices"
var _tabs := {}
var _asked: FileDialog


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = look.column(6)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	resized.connect(func() -> void:
		if visible:
			fill.call_deferred())
	get_window().files_dropped.connect(_dropped)


func _notification(what: int) -> void:
	# The maker comes back, perhaps from the program they record with.
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready() and is_visible_in_tree() and window.desk.edits != null:
		files.look_again()
		fill()


func tools() -> Array:
	if tab(open_tab).has_method("tools"):
		return tab(open_tab).tools()
	return [parts.button(say("media.add"), ask_for_files, "plus")]


func left() -> void:
	for one in _tabs.values():
		if one.has_method("left"):
			one.left()


func hint() -> String:
	return tab(open_tab).hint() if tab(open_tab).has_method("hint") else say("hint.music")


func key(_event: InputEventKey) -> bool:
	return false


func show_problems() -> void:
	pass


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


## A tab's own script, which other sheets may ask, too.
func tab(which: String) -> RefCounted:
	if not _tabs.has(which):
		_tabs[which] = window.late.call(TABS[which]).new()
		_tabs[which].media = self
	return _tabs[which]


func show_tab(which: String) -> void:
	_shown = _shown and open_tab == which
	open_tab = which
	if window.desk.chosen.any(func(id: String) -> bool: return SHOWN_IN.get(mission.part_of(id), which) != which):
		window.desk.choose([])                   # it is on the tab that was left
	left()
	sheet.fill()
	window._fill_list()


# What is chosen, in the list at the left perhaps, is on one of the tabs.
func _follow_chosen() -> void:
	var chosen: Array = window.desk.chosen
	if chosen.size() == 1 and SHOWN_IN.has(mission.part_of(chosen[0])):
		_shown = _shown and open_tab == SHOWN_IN[mission.part_of(chosen[0])]
		open_tab = SHOWN_IN[mission.part_of(chosen[0])]


## What a new entry is on the open tab: "music" or "sounds".
func new_kind() -> String:
	_follow_chosen()
	return "sounds" if open_tab == "around" else "music"


func fill() -> void:
	_follow_chosen()
	var before := _scroll.scroll_vertical if _shown else 0
	_shown = true
	parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_all.add_child(parts.choice(TABS.keys().map(func(which: String) -> Array: return [which, say("media.tab." + which)]), open_tab, func(which: Variant) -> void: show_tab.call_deferred(which)))
	_all.add_child(look.gap(6))
	tab(open_tab).fill(_all)
	_scroll.set_deferred("scroll_vertical", before)


## A row in a frame, at the end of `all`. `on`: it is chosen.
func panel(all: VBoxContainer, on: bool) -> HBoxContainer:
	var box := PanelContainer.new()
	var style: StyleBoxFlat = look.box(Color(1, 1, 1, 0.06 if on else 0.035), 12, 7)
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = look.ACCENT if on else Color(1, 1, 1, 0.1)
	box.add_theme_stylebox_override("panel", style)
	all.add_child(box)
	var row: HBoxContainer = look.row(10)
	box.add_child(row)
	return row


static func moments_of(e: Dictionary) -> Array:
	var when: Variant = e.get("for")
	return when.filter(func(m: Variant) -> bool: return m is String).slice(0, 20) if when is Array else ([when] if when is String else [])


func moment_name(moment: String) -> String:
	return say("music.at_" + moment) if moment in ["briefing", "battle"] else say("music.at_end", {"what": mission.shown("ending", moment)})


func called(file: Variant) -> String:
	return look.plain(file.get_file(), 48) if file is String and file != "" else say("media.no_file")


## A small face, as a talk shows it.
func face(file: Variant) -> Control:
	var made: Control = window.late.call("screens/portrait.gd").new()
	made.look = look
	made.person = {"picture": files.media_reader.picture(files.pack_reader(), file), "colour": look.OURS}
	made.custom_minimum_size = FACE
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


func play_button(file: Variant, loudness: Variant = 100) -> Button:
	var made: Button = parts.button("", play.bind(file, loudness), "play", say("media.play"))
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


## Plays a file of the pack, or stops it when it is playing.
func play(file: Variant, loudness: Variant = 100) -> void:
	var sound: Node = window.sound
	if sound.is_talking() and _playing == file:
		sound.let_go()
		return
	_playing = str(file)
	sound.volumes.voices = clampf(float(loudness), 1.0, 100.0) if loudness is float or loudness is int else 100.0
	if not sound.say_line(files.media_reader.sound(files.pack_reader(), file), "near", 0.0, false):
		sheet.desk.tell(say("media.cant_play"))

var _playing := ""


# --- Who uses which ------------------------------------------------------------------------------

## file -> names of what uses it, also in the other missions of the pack.
func used_files() -> Dictionary:
	var out := {}
	var s: Dictionary = sheet.desk.edits.scenario
	for part in ["people", "seats", "talks", "music", "sounds", "endings"]:
		for n in mission.all_of(part):
			_files_in(mission.all_of(part)[n], mission.title("%s.%s" % [part, n]), out, 0)
	_files_in(s.get("briefing"), say("music.at_briefing"), out, 0)
	_files_in(files.rest_of_pack(), say("media.elsewhere"), out, 0)
	return out


static func _files_in(value: Variant, by: String, into: Dictionary, deep: int) -> void:
	if value is String:
		if value.get_extension() in MEDIA:
			if not into.has(value):
				into[value] = []
			if not by in into[value]:
				into[value].append(by)
	elif deep < 12 and (value is Dictionary or value is Array):
		for one in value.values() if value is Dictionary else value:
			_files_in(one, by, into, deep + 1)


## The loudspeaker beside something that can be read aloud. `done` gets the file, or null for none.
func voice_button(voice: Variant, done: Callable) -> Button:
	var made: Button = sheet.parts.button("", Callable(), "sound", say("talk.voice", {"file": look.plain(voice.get_file(), 48)}) if voice is String else say("talk.no_voice"))
	made.get_meta("sign").colour = look.ACCENT if voice is String else look.FAINT
	made.pressed.connect(func() -> void: choose(made.get_global_rect(), "sound", voice, done))
	return made


# --- Files come and go ---------------------------------------------------------------------------

## `done` gets the names of the files in the pack, if any came.
func ask_for_files(done := Callable(), only := "") -> void:
	_when_saved(func() -> void:
		if is_instance_valid(_asked):
			_asked.queue_free()
		_asked = FileDialog.new()
		_asked.access = FileDialog.ACCESS_FILESYSTEM
		_asked.file_mode = FileDialog.FILE_MODE_OPEN_FILES if not done.is_valid() else FileDialog.FILE_MODE_OPEN_FILE
		_asked.title = say("media.add")
		var kinds: Array = {"sound": files.reader_script().SOUNDS, "png": PICTURES}.get(only, files.reader_script().SOUNDS + PICTURES)
		_asked.filters = [", ".join(kinds.map(func(k: String) -> String: return "*." + k))]
		_asked.current_dir = _last_folder if _last_folder != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		_asked.files_selected.connect(func(some: PackedStringArray) -> void: add_files(some, done))
		_asked.file_selected.connect(func(one: String) -> void: add_files([one], done))
		window.add_child(_asked)
		_asked.popup_centered_clamped(Vector2i(900, 600), 0.9))

static var _last_folder := ""


func _dropped(some: PackedStringArray) -> void:
	if not window.visible or not window.can_process() or window.mode != "map" or window.desk.edits == null or window.desk.work != "mission" or window._sheet != null or window._empty != null:
		return
	_when_saved(func() -> void: add_files(some))


func _when_saved(then: Callable) -> void:
	if files.is_mine():
		then.call()
	else:
		window.ask_people(say("media.save_first"), say("media.save_first_text"), [[say("media.save"), window.save.bind(then)], [say("pick.cancel"), Callable()]])


## Takes files from the maker's PC into the pack. What is there under the same name is replaced only if they say so.
func add_files(some: Array, done := Callable()) -> void:
	some = some.slice(0, MOST_AT_ONCE)
	if not some.is_empty():
		_last_folder = str(some[0]).get_base_dir()
	files.look_again()
	if not done.is_valid() and "voices" in _who_gets() and tab("voices").takes(some):
		return
	var there := some.filter(func(path: String) -> bool: return files.is_other_media(path))
	if there.is_empty():
		_add(some, false, done)
		return
	window.ask_people(say("media.there"), say("media.there_text", {"names": ", ".join(there.slice(0, 5).map(func(path: String) -> String: return files.media_name(path).get_file())) + (" …" if there.size() > 5 else "")}),
		[[say("media.replace"), _add.bind(some, true, done)], [say("media.keep_both"), _add.bind(some, false, done)], [say("pick.cancel"), Callable()]])


# The tabs that hear of new files. What is dropped onto the open one with music or sounds is meant for that, not for a line.
func _who_gets() -> Array:
	var all := TABS.keys().filter(func(which: String) -> bool: return tab(which).has_method("came"))
	return [open_tab] if is_visible_in_tree() and open_tab in ["music", "around"] and open_tab in all else all


func _add(some: Array, replace: bool, done: Callable) -> void:
	window.sound.let_go()
	var came := []
	var wrong := []
	for path in some:
		var file: String = files.add_media(path, replace)
		if file != "":
			came.append(file)
		else:
			wrong.append("%s: %s" % [look.plain(str(path).get_file(), 48), say(files.why) if files.why.begins_with("media.") else files.why])
	files.look_again()
	var found := 0
	if done.is_valid():
		if not came.is_empty():
			done.call(came[0])
	else:
		for which in _who_gets():
			found += tab(which).came(came)
	window._wait_check = 0.0
	if visible:
		fill()
	if not wrong.is_empty():
		window.ask_people(say("media.not_added", {"count": wrong.size()}), "\n".join(wrong.slice(0, 6)) + ("\n…" if wrong.size() > 6 else ""), [[say("close"), Callable()]])
	elif not came.is_empty():
		sheet.desk.tell(say("media.came_found" if found > 0 else "media.came", {"count": came.size(), "found": found}))


# --- Choosing one --------------------------------------------------------------------------------

## The list of files of one kind, "sound" or "png". `done` gets the name in the pack, or null for none. `others` are
## rows that aren't files, each with what `other` gets when it is chosen.
func choose(near: Rect2, kind: String, now: Variant, done: Callable, can_go := true, others := [], other := Callable()) -> void:
	files.look_again()
	var all := [["+", say("media.from_pc"), "", ""]]
	if now is String and now != "" and kind == "sound":
		all.append([">", say("media.play"), "", ""])
	if now is String and can_go:
		all.append(["-", say("media.without"), "", ""])
	for one in others:
		all.append(["=" + one[0], one[1], one[2], ""])
	for f in files.media():
		if f.sound == (kind == "sound"):
			all.append([f.file, look.plain(f.file.get_file(), 48), look.clock(ceilf(f.seconds)) if f.sound else "", ""])
	window.blank.choose_from(near, all, say("list.search"), func(one: String) -> void:
		if one == "+":
			ask_for_files.call_deferred(done, kind)
		elif one == ">":
			play(now)
		elif one.begins_with("="):
			other.call(one.substr(1))
		else:
			done.call(null if one == "-" else one))
