extends Control
## The sheet for sounds and faces: the pieces of music, and every file in the pack's `media` folder with who uses it.
## Files come in here, by a button or dropped onto the window. A recording that is called like its line finds it by itself.
##
## A file is written when it is added, a mission only when it is saved. So a mission that has no folder yet is saved first.

const MOST_AT_ONCE := 200
const MOST_TOGETHER := 256 * 1024 * 1024     # bytes that come in at once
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
var _asked: FileDialog
var _files: VBoxContainer           # media_files.gd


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
	return [parts.button(say("media.add"), ask_for_files, "plus")]


func left() -> void:
	pass


func hint() -> String:
	return say("hint.music")


func key(_event: InputEventKey) -> bool:
	return false


func show_problems() -> void:
	pass


func rect_of(_s: String) -> Rect2:
	return get_global_rect()


func fill() -> void:
	var before := _scroll.scroll_vertical if _shown else 0
	_shown = true
	if _files != null and _files.get_parent() != null:
		_files.get_parent().remove_child(_files)
	parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_all.add_child(look.heading(say("layer.music_only")))
	var music: Array = mission.ids("music")
	if music.is_empty():
		_all.add_child(look.paragraph(say("music.none_yet"), 4, 15, look.SOFT))
	for id in music.slice(0, 50):
		_music(id)
	_all.add_child(look.gap(12))
	_all.add_child(look.paragraph(say("media.about_sounds"), 5, 14, look.SOFT))
	var record: Button = parts.button(say("media.copy_lines"), copy_lines, "", say("media.copy_lines_tip"))
	record.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var asked: Array = lines()
	var with_it: HBoxContainer = look.row(12)
	with_it.add_child(record)
	if not asked.is_empty():
		var have: int = asked.filter(func(l: Dictionary) -> bool: return l.voice is String).size()
		with_it.add_child(look.label(say("media.recorded", {"have": have, "count": asked.size()}), 14, look.GOOD if have == asked.size() else look.SOFT))
	_all.add_child(with_it)
	_all.add_child(look.gap(12))
	_all.add_child(files_tab())
	_files.fill()
	_scroll.set_deferred("scroll_vertical", before)


## The tab with all files.
func files_tab() -> VBoxContainer:
	if _files == null:
		_files = window.late.call("media_files").new()
		_files.media = self
	return _files


func _panel(on: bool) -> HBoxContainer:
	var box := PanelContainer.new()
	var style: StyleBoxFlat = look.box(Color(1, 1, 1, 0.06 if on else 0.035), 12, 7)
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = look.ACCENT if on else Color(1, 1, 1, 0.1)
	box.add_theme_stylebox_override("panel", style)
	_all.add_child(box)
	var row: HBoxContainer = look.row(10)
	box.add_child(row)
	return row


func _music(id: String) -> void:
	var e: Dictionary = mission.entry(id)
	var row := _panel(id in sheet.desk.chosen)
	row.get_parent().gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			window._let_go()
			sheet.desk.choose.call_deferred([id]))
	row.add_child(_play_button(e.get("file"), e.get("loudness", 100)))
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(look.paragraph(mission.title(id), 1, 16, look.INK, 600))
	words.add_child(look.paragraph("%s · %s" % [_called(e.get("file")), _when(id, e)], 2, 13, look.SOFT))
	for f in window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id).slice(0, 3):
		words.add_child(look.paragraph(f.text, 2, 13, look.THEIRS if f.level == "error" else look.WARN))


func _when(id: String, e: Dictionary) -> String:
	var out := moments_of(e).map(moment_name)
	if mission.used_by(id).any(func(one: Dictionary) -> bool: return mission.part_of(one.id) in ["events", "own_steps"]):
		out.append(say("goal.by_trigger"))
	return ", ".join(out) if not out.is_empty() else say("music.never")


static func moments_of(e: Dictionary) -> Array:
	var when: Variant = e.get("for")
	return when.filter(func(m: Variant) -> bool: return m is String).slice(0, 20) if when is Array else ([when] if when is String else [])


func moment_name(moment: String) -> String:
	return say("music.at_" + moment) if moment in ["briefing", "battle"] else say("music.at_end", {"what": mission.shown("ending", moment)})


func _called(file: Variant) -> String:
	return look.plain(file.get_file(), 48) if file is String and file != "" else say("media.no_file")


## A small face, as a talk shows it.
func face(file: Variant) -> Control:
	var made: Control = window.late.call("screens/portrait.gd").new()
	made.look = look
	made.person = {"picture": files.media_reader.picture(files.pack_reader(), file), "colour": look.OURS}
	made.custom_minimum_size = FACE
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


func _play_button(file: Variant, loudness: Variant = 100) -> Button:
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


## The same from this second on, counted from where it begins to be heard.
func play_from(file: String, at: float) -> void:
	window.sound.let_go()
	_playing = file
	window.sound.volumes.voices = 100.0
	window.sound.say_line(files.media_reader.sound(files.pack_reader(), file), "near", at, false)


func playing() -> String:
	return _playing

var _playing := ""


# --- Who uses which ------------------------------------------------------------------------------

## file -> names of what uses it, also in the other missions of the pack.
func used_files() -> Dictionary:
	var out := {}
	var s: Dictionary = sheet.desk.edits.scenario
	for part in ["people", "seats", "talks", "music", "endings"]:
		for n in mission.all_of(part):
			_files_in(mission.all_of(part)[n], mission.title("%s.%s" % [part, n]), out, 0)
	_files_in(s.get("briefing"), say("music.at_briefing"), out, 0)
	_files_in(files.rest_of_pack(), say("media.elsewhere"), out, 0)
	return out


static func _files_in(value: Variant, by: String, into: Dictionary, deep: int) -> void:
	if value is String:
		if value.get_extension() in ["ogg", "mp3", "wav", "png"]:
			if not into.has(value):
				into[value] = []
			if not by in into[value]:
				into[value].append(by)
	elif deep < 12 and (value is Dictionary or value is Array):
		for one in value.values() if value is Dictionary else value:
			_files_in(one, by, into, deep + 1)


## Everything that somebody can record: [{called, words, who, by, text, voice, part, at}]. `called` is the name that a file needs
## to find its line: bridge_taken_2, briefing_1, ending_won. `words` are its first ones, for `_file_of`.
func lines() -> Array:
	var out := []
	for n in mission.all_of("talks"):
		var talk: Variant = mission.all_of("talks")[n]
		var all: Variant = talk.get("lines") if talk is Dictionary else null
		for i in all.size() if all is Array else 0:
			_line_into(out, all[i], "%s_%d" % [n, i + 1], "say", ["talks", n], i)
	var briefing: Variant = sheet.desk.edits.scenario.get("briefing")
	var number := 0
	for i in briefing.size() if briefing is Array else 0:
		if briefing[i] is Dictionary and briefing[i].has("say"):
			number += 1
			_line_into(out, briefing[i], "briefing_%d" % number, "say", ["briefing"], i)
	for n in mission.all_of("endings"):
		_line_into(out, mission.all_of("endings")[n], "ending_" + str(n), "text", ["endings", n], -1)
	return out


func _line_into(out: Array, line: Variant, called: String, key_: String, part: Array, at: int) -> void:
	if line is Dictionary and line.get(key_) is String and line[key_] != "" and out.size() < 2000:
		out.append({"called": called, "words": _first_words(mission.read(line[key_]), 47 - called.length()), "who": line.get("who"), "by": line.get("by"), "text": mission.read(line[key_]), "voice": line.get("voice"), "part": part, "at": at})


# "The road is watched." as "the_road_is_watched", for the name of a file.
func _first_words(text: String, room: int) -> String:
	var out := ""
	for word: String in files.media_name(text.left(60).replace("'", "").replace("’", "").replace(".", " ") + ".ogg").trim_prefix("media/").get_basename().split("_", false).slice(0, 4):
		if out.length() + word.length() + 1 > mini(room, 26):
			break
		out += ("_" if out != "" else "") + word
	return out if out != "file" else ""


## The name for a recording of this line, with its first words, so that it still finds the line after others were put in between.
func _file_of(l: Dictionary) -> String:
	return l.called + ("_" + l.words if l.words != "" else "")


## Which of these lines a recording with this name belongs to: the words count first, then the number alone. {} for none.
static func line_for(file: String, all: Array) -> Dictionary:
	for l in all:
		if l.words != "" and file == l.called + "_" + l.words:
			return l
	for l in all:
		var talk: String = l.called.left(l.called.rfind("_") + 1)
		var rest := file.trim_prefix(talk)
		if l.words != "" and talk != "" and rest != file and rest.get_slice("_", 0).is_valid_int() and rest.get_slice("_", 0) + "_" + l.words == rest:
			return l
	for l in all:
		if file == l.called:
			return l
	return {}


## The loudspeaker beside something that can be read aloud. `done` gets the file, or null for none.
func voice_button(voice: Variant, done: Callable) -> Button:
	var made: Button = sheet.parts.button("", Callable(), "sound", say("talk.voice", {"file": look.plain(voice.get_file(), 48)}) if voice is String else say("talk.no_voice"))
	made.get_meta("sign").colour = look.ACCENT if voice is String else look.FAINT
	made.pressed.connect(func() -> void: choose(made.get_global_rect(), "ogg", voice, done, true, true))
	return made


## For whoever records it: one line for each recording that is still missing, or for all if none is.
func copy_lines() -> void:
	var all := lines()
	var missing := all.filter(func(l: Dictionary) -> bool: return not l.voice is String)
	if not missing.is_empty():
		all = missing
	if all.is_empty():
		sheet.desk.tell(say("media.no_lines"))
		return
	var text := [say("media.lines_head")]
	for l in all:
		var who: String = mission.shown("person", l.who) if l.who is String else ""
		text.append("%s.ogg\t%s\t%s" % [_file_of(l), who + (" (%s)" % say("talk." + l.by) if l.by is String and l.by in ["radio", "shout", "thought"] else ""), look.plain(l.text, 600)])
	DisplayServer.clipboard_set("\n".join(text))
	sheet.desk.tell(say("media.lines_copied", {"count": all.size()}))


# --- Files come and go ---------------------------------------------------------------------------

## `done` gets the name of the file in the pack, if one came. `speaks`: it is for something that somebody says.
func ask_for_files(done := Callable(), only := "", speaks := false) -> void:
	_when_saved(func() -> void:
		if is_instance_valid(_asked):
			_asked.queue_free()
		_asked = FileDialog.new()
		_asked.access = FileDialog.ACCESS_FILESYSTEM
		_asked.file_mode = FileDialog.FILE_MODE_OPEN_FILES if not done.is_valid() else FileDialog.FILE_MODE_OPEN_FILE
		_asked.title = say("media.add")
		var about: GDScript = window.late.call("edit/take_in.gd")
		var kinds: Array = {"ogg": about.SOUNDS, "png": about.PICTURES}.get(only, about.SOUNDS + about.PICTURES)
		_asked.filters = [", ".join(kinds.map(func(k: String) -> String: return "*." + k))]
		_asked.current_dir = _last_folder if _last_folder != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		_asked.files_selected.connect(func(some: PackedStringArray) -> void: add_files(some, done, speaks))
		_asked.file_selected.connect(func(one: String) -> void: add_files([one], done, speaks))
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


## Takes files from the maker's PC into the pack. They are looked through beside the window. What is there under the same name is
## replaced only if they say so.
func add_files(some: Array, done := Callable(), speaks := false) -> void:
	some = some.slice(0, MOST_AT_ONCE)
	if some.is_empty():
		return
	_last_folder = str(some[0]).get_base_dir()
	work(some, func(all: Array) -> void: _looked_through(all, done, speaks))


func _looked_through(all: Array, done: Callable, speaks: bool) -> void:
	files.look_again()
	var there := all.filter(files.is_other_media)
	if there.is_empty():
		_add(all, false, done, speaks)
		return
	window.ask_people(say("media.there"), say("media.there_text", {"names": ", ".join(there.slice(0, 5).map(func(x: Dictionary) -> String: return files.media_name(x.path, x.kind).get_file())) + (" …" if there.size() > 5 else "")}),
		[[say("media.replace"), _add.bind(all, true, done, speaks)], [say("media.keep_both"), _add.bind(all, false, done, speaks)], [say("pick.cancel"), Callable()]])


func _add(all: Array, replace: bool, done: Callable, speaks: bool) -> void:
	window.sound.let_go()
	var came := []
	var wrong := []
	var evened := {}
	for x in all:
		var is_new: bool = x.why == "" and not FileAccess.file_exists(files.folder.path_join(files.media_name(x.path, x.kind))) or files.is_other_media(x)
		var file: String = files.put_media(x, replace)
		if file != "":
			came.append(file)
			if is_new and not x.evened.is_empty():
				evened[file] = x.evened
		else:
			wrong.append("%s: %s" % [look.plain(str(x.path).get_file(), 48), say(files.why) if files.why.begins_with("media.") else files.why])
	files.look_again()
	var found := []
	if done.is_valid():
		if not came.is_empty():
			done.call(came[0])
			found = [came[0]] if speaks else []
	else:
		found = _give_to_lines(came)
	# Only what somebody says is evened out by itself: music and noises may be as soft as they are.
	for file in evened.keys():
		if not file in found:
			evened.erase(file)
	if not evened.is_empty():
		files.set_clips(evened)
	window._wait_check = 0.0
	if visible:
		fill()
	if not wrong.is_empty():
		window.ask_people(say("media.not_added", {"count": wrong.size()}), "\n".join(wrong.slice(0, 6)) + ("\n…" if wrong.size() > 6 else ""), [[say("close"), Callable()]])
	elif not came.is_empty():
		sheet.desk.tell(say("media.came_found" if found.size() > 0 and not done.is_valid() else "media.came", {"count": came.size(), "found": found.size()}) + (" " + say("clip.evened", {"count": evened.size()}) if not evened.is_empty() else ""))


# --- Work beside the window ----------------------------------------------------------------------

var _job := {}                      # {"id", "count", "done", "out", "stop", "of", "since"} while something is looked through

## Looks through these files on the PC, several at once (`from_file` in edit/take_in.gd), and calls `then` with all that came out, in
## their order. What was begun before is given up.
func work(paths: Array, then: Callable) -> void:
	_drop_work()
	var job := {"count": paths.size(), "then": then, "out": [], "stop": false, "of": files.folder, "since": Time.get_ticks_msec()}
	job.out.resize(paths.size())
	var lock := Mutex.new()
	var taker: RefCounted = files.taker()
	var room := [MOST_TOGETHER]
	job["id"] = WorkerThreadPool.add_group_task(func(i: int) -> void:
		if job.stop:
			return
		var x: Dictionary = taker.from_file(paths[i])
		lock.lock()
		room[0] -= x.data.size()
		if room[0] < 0 and x.why == "":
			x.why = "media.too_much"
			x.data = PackedByteArray()
		job.out[i] = x
		lock.unlock(), paths.size(), clampi(OS.get_processor_count() - 1, 1, 4), true)
	_job = job
	set_process(true)


func is_working() -> bool:
	return not _job.is_empty()


func _process(_seconds: float) -> void:
	if _job.is_empty():
		set_process(false)
		return
	if not WorkerThreadPool.is_group_task_completed(_job.id):
		if Time.get_ticks_msec() - _job.since > 500:
			window.toast(say("clip.working", {"done": WorkerThreadPool.get_group_processed_element_count(_job.id), "count": _job.count}), 2.0)
		return
	WorkerThreadPool.wait_for_group_task_completion(_job.id)
	var job := _job
	_job = {}
	# Another mission may be open by now.
	if job.of == files.folder:
		job.then.call(job.out)


func _drop_work() -> void:
	if not _job.is_empty():
		_job.stop = true
		WorkerThreadPool.wait_for_group_task_completion(_job.id)
		_job = {}


func _exit_tree() -> void:
	_drop_work()


# Only to lines without a recording: what the maker has chosen themselves stays.
func _give_to_lines(came: Array) -> Array:
	var open := lines().filter(func(l: Dictionary) -> bool: return not l.voice is String)
	var to := []
	for file: String in came:
		var l := line_for(file.trim_prefix("media/").get_basename(), open) if file.get_extension() != "png" else {}
		if not l.is_empty():
			open.erase(l)
			to.append(l.merged({"file": file}))
	if to.is_empty():
		return []
	mission._as_one(say("do.voices", {"count": to.size()}), func() -> void:
		for l in to:
			var file: String = l.file
			var whole: Variant = sheet.desk.edits.scenario
			for key_ in l.part:
				whole = whole[key_]
			whole = whole.duplicate(true)
			match l.part[0]:
				"talks": whole.lines[l.at]["voice"] = file
				"briefing": whole[l.at]["voice"] = file
				_: whole["voice"] = file
			sheet.desk.edits.set_part(l.part, whole))
	return to.map(func(l: Dictionary) -> String: return l.file)


func _ask_remove(file: String) -> void:
	window.ask_people(say("media.remove", {"what": file.get_file()}), say("media.remove_text"), [[say("menu.remove"), func() -> void:
		window.sound.let_go()
		if files.remove_media(file):
			fill()
		else:
			sheet.desk.tell(say("saved.failed"))], [say("pick.cancel"), Callable()]], true)


# --- Choosing one --------------------------------------------------------------------------------

## The list of files of one kind, "png" for pictures and "ogg" for all sounds. `done` gets the name in the pack, or null for none.
func choose(near: Rect2, kind: String, now: Variant, done: Callable, can_go := true, speaks := false) -> void:
	files.look_again()
	var all := [["+", say("media.from_pc"), "", ""]]
	if now is String and now != "" and kind == "ogg":
		all.append([">", say("media.play"), "", ""])
	if now is String and can_go:
		all.append(["-", say("media.without"), "", ""])
	for f in files.media():
		if (f.kind == "png") == (kind == "png"):
			all.append([f.file, look.plain(f.file.get_file(), 48), look.clock(ceilf(f.seconds)) if kind == "ogg" else "", ""])
	window.blank.choose_from(near, all, say("list.search"), func(one: String) -> void:
		if one == "+":
			ask_for_files.call_deferred(done, kind, speaks)
		elif one == ">":
			play(now)
		else:
			done.call(null if one == "-" else one))
