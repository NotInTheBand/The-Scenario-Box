extends Control
## The sheet for sounds and faces. It has a tab for each kind of thing, in a file of its own, and what all of them need is here.
## Files come in through `add_files` alone, by a button or dropped onto the window, and the tabs hear of them.
##
## A file is written when it is added, a mission only when it is saved. So a mission that has no folder yet is saved first.

const MEDIA := ["ogg", "mp3", "wav", "qoa", "png"]     # as in reader.gd
## The tabs and their files. Each has `media` and fill(all), and may have came(files): files came into the pack, how many of them found
## their place?
const TABS := {"voices": "voices", "music": "media_music", "around": "media_around", "files": "media_files"}
const UNDER := {"radio": "media_radio"}      # what stands at the end of a tab
const SHOWN_IN := {"music": "music", "sounds": "around"}     # part of the mission -> the tab that opens with one of it
const MOST_AT_ONCE := 500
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
	hush()


## A queue of music or a sound that a maker listens to ends.
func hush() -> void:
	for one in _tabs.values():
		if one.has_method("stop"):
			one.stop()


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
		_tabs[which] = window.late.call(TABS[which] if TABS.has(which) else UNDER[which]).new()
		_tabs[which].media = self
	return _tabs[which]


func show_tab(which: String) -> void:
	_shown = _shown and open_tab == which
	if which != open_tab:
		hush()
	open_tab = which
	if window.desk.chosen.any(func(id: String) -> bool: return SHOWN_IN.get(mission.part_of(id), which) != which):
		window.desk.choose([])                   # it is on the tab that was left
	sheet.fill()
	window._fill_list()


## Shows this sound under Files, open, from wherever the maker is.
func open_file(file: String) -> void:
	if not visible:
		window.desk.take_layer("music")
	tab("files").open_alone(file)
	show_tab("files")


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
	window.by_keys.keep(sheet, _fill_now)


func _fill_now() -> void:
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
	hush()
	if sound.is_talking() and _playing == file:
		sound.let_go()
		return
	_playing = str(file)
	window.heard.wanted()
	sound.volumes.voices = clampf(float(loudness), 1.0, 100.0) if loudness is float or loudness is int else 100.0
	if not sound.say_line(window.heard.of(files.media_reader).sound(files.pack_reader(), file), "near", 0.0, false):
		sheet.desk.tell(say("media.cant_play"))


## The same from this second on, counted from where it begins to be heard.
func play_from(file: String, at: float) -> void:
	window.sound.let_go()
	window.heard.wanted()
	_playing = file
	window.sound.volumes.voices = 100.0
	window.sound.say_line(window.heard.of(files.media_reader).sound(files.pack_reader(), file), "near", at, false)


## The file that `play` played last.
func playing() -> String:
	return _playing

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
	made.pressed.connect(func() -> void: choose(made.get_global_rect(), "sound", voice, done, true, true))
	return made


# --- Files come and go ---------------------------------------------------------------------------

## `done` gets the name of the file in the pack, if one came, or with `several` a list of names. `speaks`: it is for something that
## somebody says.
func ask_for_files(done := Callable(), only := "", speaks := false, several := false) -> void:
	when_saved(func() -> void:
		if is_instance_valid(_asked):
			_asked.queue_free()
		_asked = FileDialog.new()
		_asked.access = FileDialog.ACCESS_FILESYSTEM
		_asked.file_mode = FileDialog.FILE_MODE_OPEN_FILES if several or not done.is_valid() else FileDialog.FILE_MODE_OPEN_FILE
		_asked.title = say("media.add")
		var about: GDScript = window.late.call("edit/take_in.gd")
		var kinds: Array = {"sound": about.SOUNDS, "png": about.PICTURES}.get(only, about.SOUNDS + about.PICTURES)
		if several or not done.is_valid():
			kinds = kinds + ["zip"]
		_asked.filters = [", ".join(kinds.map(func(k: String) -> String: return "*." + k))]
		_asked.current_dir = _last_folder if _last_folder != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		_asked.files_selected.connect(func(some: PackedStringArray) -> void: add_files(some, done, speaks, several))
		_asked.file_selected.connect(func(one: String) -> void: add_files([one], done, speaks, several))
		window.add_child(_asked)
		_asked.popup_centered_clamped(Vector2i(900, 600), 0.9))

static var _last_folder := ""


func _dropped(some: PackedStringArray) -> void:
	if not window.visible or not window.can_process() or window.mode != "map" or window.desk.edits == null or window.desk.work != "mission" or window._sheet != null or window._empty != null:
		return
	when_saved(func() -> void: add_files(some))


## Files need a folder of the maker's own.
func when_saved(then: Callable) -> void:
	if files.is_mine():
		then.call()
	else:
		window.ask_people(say("media.save_first"), say("media.save_first_text"), [[say("media.save"), window.save.bind(then)], [say("pick.cancel"), Callable()]])


## Takes files from the maker's PC into the pack. They are looked through beside the window. What is there under the same name is
## replaced only if they say so.
func add_files(some: Array, done := Callable(), speaks := false, several := false) -> void:
	some = _with_folders(some)
	if some.size() > MOST_AT_ONCE:
		window.ask_people(say("media.too_many", {"count": some.size(), "most": MOST_AT_ONCE}), "", [[say("close"), Callable()]])
	elif done.is_valid() or not "voices" in _who_gets() or not tab("voices").takes(some):
		add_as_files(some, done, speaks, several)


## The same without asking whether they are clips for lines.
func add_as_files(some: Array, done := Callable(), speaks := false, several := false) -> void:
	if some.is_empty():
		return
	var from := str(some[0])
	var zip := from.to_lower().find(".zip/")
	_last_folder = (from if zip < 0 else from.left(zip)).get_base_dir()
	work(some, func(all: Array) -> void: _looked_through(all, done, speaks, several))


## Takes a file that comes with the Box into the pack, so that whoever gets the mission has it, too. `done` gets [its name there].
func add_ready(path: String, done: Callable) -> void:
	when_saved(func() -> void: work([path], func(all: Array) -> void: _looked_through(all, done, false, true)))


# In place of a folder or a .zip what lies in it, as far as the editor can use it.
func _with_folders(some: Array) -> Array:
	var kinds: GDScript = window.late.call("edit/take_in.gd")
	var out := []
	for path in some:
		if not DirAccess.dir_exists_absolute(path):
			var inside: Array = kinds.in_zip(path, files.load_part.call("share/unzip.gd"), MOST_AT_ONCE + 1) if str(path).get_extension().to_lower() == "zip" else []
			out.append_array(inside if not inside.is_empty() else [path])
			continue
		for file in DirAccess.get_files_at(path):
			if file.get_extension().to_lower() in kinds.SOUNDS + kinds.PICTURES and out.size() <= MOST_AT_ONCE:
				out.append(str(path).path_join(file))
	return out


## The sounds of the pack that have the name of this new one, but another ending: gate_1.mp3 for a new gate_1.wav.
func _same_name(x: Dictionary) -> Array:
	if x.why != "" or not x.kind in files.reader_script().SOUNDS:
		return []
	var usual: String = files.media_name(x.path, x.kind)
	return files.reader_script().SOUNDS.map(func(kind: String) -> String: return usual.get_basename() + "." + kind).filter(func(file: String) -> bool:
		return file != usual and FileAccess.file_exists(files.folder.path_join(file)))


func _looked_through(all: Array, done: Callable, speaks: bool, several: bool) -> void:
	files.look_again()
	var there := all.filter(func(x: Dictionary) -> bool: return files.is_other_media(x) or not done.is_valid() and not _same_name(x).is_empty())
	if there.is_empty():
		_add(all, false, done, speaks, several)
		return
	# Missions of a campaign share their files, and both can have a "briefing_1".
	var used := used_files()
	var elsewhere: bool = there.any(func(x: Dictionary) -> bool: return say("media.elsewhere") in used.get(files.media_name(x.path, x.kind), []))
	window.ask_people(say("media.there"), say("media.there_text", {"names": ", ".join(there.slice(0, 5).map(func(x: Dictionary) -> String: return files.media_name(x.path, x.kind).get_file())) + (" …" if there.size() > 5 else "")}) + (" " + say("media.there_elsewhere") if elsewhere else ""),
		[[say("media.replace"), _add.bind(all, true, done, speaks, several)], [say("media.keep_both"), _add.bind(all, false, done, speaks, several)], [say("pick.cancel"), Callable()]])


# The tabs that hear of new files. What is dropped onto the open one with music or sounds is meant for that, not for a line.
func _who_gets() -> Array:
	var all := TABS.keys().filter(func(which: String) -> bool: return tab(which).has_method("came"))
	return [open_tab] if is_visible_in_tree() and open_tab in ["music", "around"] and open_tab in all else all


func _add(all: Array, replace: bool, done: Callable, speaks: bool, several: bool) -> void:
	window.sound.let_go()
	var came := []
	var wrong := []
	var evened := {}
	var soft := {}              # stays softer than the others, whatever is done
	var instead := {}           # the file of before -> the one that takes its place
	for x in all:
		var is_new: bool = x.why == "" and not FileAccess.file_exists(files.folder.path_join(files.media_name(x.path, x.kind))) or files.is_other_media(x)
		# Two that come at the same time never replace each other.
		var file: String = files.put_media(x, replace and not files.media_name(x.path, x.kind) in came)
		if file != "":
			if replace and not done.is_valid():
				for old in _same_name(x):
					if not old in came:
						instead[old] = file
			came.append(file)
			if is_new and not x.evened.is_empty():
				evened[file] = x.evened
			if is_new and x.soft != "":
				soft[file] = x.soft
		else:
			wrong.append("%s: %s" % [look.plain(str(x.path).get_file(), 48), say(files.why) if files.why.begins_with("media.") else files.why])
	files.look_again()
	tab("files").newest = came
	var found := []             # what somebody says
	var found_a_place := 0
	var as_told := ""
	if done.is_valid():
		if not came.is_empty():
			done.call(came if several else came[0])
			found = [came[0]] if speaks else []
	else:
		var replaced := _take_place(instead)
		for which in _who_gets():
			found_a_place += tab(which).came(came)
		if _who_gets() == ["music"]:
			# Tracks have no lines. The maker only hears of those that found no room.
			if found_a_place > 0 and found_a_place < came.size():
				as_told = say("queue.came_some", {"count": came.size(), "found": found_a_place, "most": tab("music").most()})
			found_a_place = 0
		found_a_place += replaced
		var said: Array = tab("files").voices()
		found = came.filter(func(file: String) -> bool: return file in said)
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
		if as_told == "":
			as_told = say("media.came_found" if found_a_place > 0 else "media.came", {"count": came.size(), "found": found_a_place})
		sheet.desk.tell(as_told + (" " + say("clip.evened", {"count": evened.size()}) if not evened.is_empty() else "")
			+ tab("files").soft_ones(soft.keys().filter(func(file: String) -> bool: return file in found).map(func(file: String) -> Array: return [file.get_file(), soft[file]])))


# The mission names the new files where it named the old ones, which stay in the pack. Gives how many did so.
func _take_place(instead: Dictionary) -> int:
	var scenario: Dictionary = window.desk.edits.scenario
	var changed := {}
	for part in scenario:
		var now: Variant = _with_others(scenario[part], instead, 0)
		if now != scenario[part]:
			changed[part] = now
	if changed.is_empty():
		return 0
	mission._as_one(say("do.voices", {"count": instead.size()}), func() -> void:
		for part in changed:
			window.desk.edits.set_part([part], changed[part])
		# What they say now is noted, or the lines would count as changed since.
		var spoken: RefCounted = tab("voices")
		spoken.give(spoken.lines().filter(func(l: Dictionary) -> bool: return l.voice in instead.values()).map(func(l: Dictionary) -> Array: return [l, l.voice])))
	return instead.size()


## Another file for one that is missing, wherever the mission names it.
func choose_instead(file: String, near: Rect2) -> void:
	choose(near, "png" if file.get_extension() == "png" else "sound", null, func(other: Variant) -> void:
		if other is String and other != "":
			_take_place({file: other}), false)


static func _with_others(value: Variant, instead: Dictionary, deep: int) -> Variant:
	if value is String:
		return instead.get(value, value)
	if deep < 40 and value is Dictionary:
		var out := {}
		for key_ in value:
			out[key_] = _with_others(value[key_], instead, deep + 1)
		return out
	if deep < 40 and value is Array:
		return value.map(func(one: Variant) -> Variant: return _with_others(one, instead, deep + 1))
	return value


# --- Work beside the window ----------------------------------------------------------------------

var _job := {}                      # {"id", "count", "done", "out", "stop", "of", "since"} while something is looked through
var _waiting := []                  # [[paths, then, the pack]]

## Looks through these files on the PC, several at once (`from_file` in edit/take_in.gd), and calls `then` with all that came out, in
## their order. One after the other: what comes meanwhile waits, also while the maker is asked something.
func work(paths: Array, then: Callable) -> void:
	set_process(true)
	if not _job.is_empty() or not _waiting.is_empty() or window._sheet != null:
		_waiting.append([paths, then, files.folder])
		return
	var job := {"count": paths.size(), "then": then, "out": [], "stop": false, "of": files.folder, "since": Time.get_ticks_msec()}
	job.out.resize(paths.size())
	var lock := Mutex.new()
	var taker: RefCounted = files.taker(paths.any(func(path: String) -> bool: return window.late.call("edit/take_in.gd").needs_m4a(path)))
	taker.stopped = func() -> bool: return job.stop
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
	return not _job.is_empty() or not _waiting.is_empty()


func _process(_seconds: float) -> void:
	if _job.is_empty():
		if _waiting.is_empty():
			set_process(false)
		elif window._sheet == null:
			var next: Array = _waiting.pop_front()
			if next[2] == files.folder:
				var others := _waiting
				_waiting = []
				work(next[0], next[1])
				_waiting = others
			else:
				_other_mission(next[0].size())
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
	else:
		_other_mission(job.count)


func _other_mission(count: int) -> void:
	window.desk.tell(say("media.not_added", {"count": count}) + ". " + say("media.other_mission"))


func _drop_work() -> void:
	_waiting.clear()
	if not _job.is_empty():
		_job.stop = true
		WorkerThreadPool.wait_for_group_task_completion(_job.id)
		_job = {}


func _exit_tree() -> void:
	_drop_work()


# --- Choosing one --------------------------------------------------------------------------------

## The list of files of one kind, "sound" or "png". `done` gets the name in the pack, or null for none. With `several` it gets a
## list, and many can come from the PC at once. `others` are rows that aren't files, each with
## what `other` gets when it is chosen. One with a fourth value stands below the files.
func choose(near: Rect2, kind: String, now: Variant, done: Callable, can_go := true, speaks := false, several := false, others := [], other := Callable()) -> void:
	files.look_again()
	var all := [["+", say("media.from_pc"), "", ""]]
	if kind == "png" and look.art and not files.faces().is_empty():
		all.append(["*", say("media.from_box"), "", ""])
	if now is String and now != "" and kind == "sound":
		all.append([">", say("media.play"), "", ""])
		if files.is_mine() and files.why_not_media(now) == "":
			all.append(["~", say("clip.change"), "", ""])
	if now is String and can_go:
		all.append(["-", say("media.without"), "", ""])
	for one in others:
		if one.size() < 4:
			all.append(["=" + one[0], one[1], one[2], ""])
	for f in files.media():
		if f.sound == (kind == "sound"):
			all.append([f.file, look.plain(f.file.get_file(), 48), look.clock(ceilf(f.seconds)) if f.sound else "", ""])
	for one in others:
		if one.size() == 4:
			all.append(["=" + one[0], one[1], one[2], ""])
	window.blank.choose_from(near, all, say("list.search"), func(one: String) -> void:
		if one == "+":
			ask_for_files.call_deferred(done, kind, speaks, several)
		elif one == "*":
			choose_face.call_deferred(near, done)
		elif one == ">":
			play(now)
		elif one == "~":
			open_file.call_deferred(now)
		elif one.begins_with("="):
			other.call(one.substr(1))
		else:
			done.call(null if one == "-" else ([one] if several else one)))


## The faces that come with the Box, each with its picture. The one that is taken is copied into the maker's pack, so the mission
## doesn't depend on ours being there.
func choose_face(near: Rect2, done: Callable) -> void:
	var all := []
	for f in files.faces():
		all.append([f.file, say("face." + f.name), "", say("face.of." + f.of), _our_face.bind(f.file), say("face.also." + f.name)])
	window.blank.choose_from(near, all, say("face.search"), func(file: String) -> void:
		when_saved(func() -> void:
			var came: String = files.add_face(file)
			files.look_again()
			if came != "":
				done.call(came)
			else:
				sheet.desk.tell(say(files.why))))


func _our_face(file: String) -> Control:
	var made: Control = window.late.call("screens/portrait.gd").new()
	made.look = look
	made.person = {"picture": files.face_picture(file), "colour": look.OURS}
	made.custom_minimum_size = FACE
	made.size = FACE
	return made
