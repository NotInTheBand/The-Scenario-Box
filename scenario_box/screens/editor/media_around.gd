extends RefCounted
## The tab "Sounds around" of the sheet for sounds: what the world of the mission sounds like. Each entry is a file, or several that
## take turns, with where it is heard, how often, and when. The panel at the right changes one (`_sound` in `mission_details.gd`).
##
## Files that are called alike but for a number (thunder_1, thunder_2) become one sound, because that is why people number them.

const MOST_SHOWN := 60
const LONGEST_PAUSE := 2.0          # seconds, while a maker listens: nobody wants to wait for the next thunder
## Ready-made sounds for whoever has none, and how each is played. Only those are offered whose files lie in scenario_box/sounds,
## where README.md says how they are called. There are none yet (December 2026).
# `loudness` was chosen for the files in dev/sounds/made, which are equally loud by numbers. Look at it again for others.
const READY := {
	"rain": {"repeat": true, "for": "battle", "loudness": 50},
	"wind": {"repeat": true, "for": "battle", "loudness": 50},
	"thunder": {"repeat": true, "for": "battle", "shuffle": true, "pause": "0:08", "pause_up_to": "0:30", "loudness": 70},
	"guns": {"repeat": true, "for": "battle", "shuffle": true, "pause": "0:05", "pause_up_to": "0:25", "loudness": 60},
	"birds": {"repeat": true, "for": "battle", "loudness": 40},
	"crickets": {"repeat": true, "for": "battle", "loudness": 35},
	"water": {"repeat": true, "for": "battle", "reach": 60, "loudness": 60},
	"fire": {"repeat": true, "for": "battle", "reach": 60, "loudness": 60},
	"siren": {"repeat": 3, "reach": 600, "loudness": 50},
	"bell": {"repeat": 6, "reach": 400, "loudness": 60},
	"static": {"one": true, "loudness": 50},
}

var media: Control                 # media.gd, the sheet
var mission: RefCounted:
	get: return media.mission
var parts: RefCounted:
	get: return media.parts
var look: RefCounted:
	get: return media.look
var window: CanvasLayer:
	get: return media.window
var files: RefCounted:
	get: return media.files

var ready_in := "":                 # the folder with the ready-made ones
	get: return ready_in if ready_in != "" else window.home.path_join("sounds")
var _player: Node                   # screens/around.gd, made when somebody first listens
var _heard := ""                    # the sound that a maker listens to
var _buttons := []                  # those that say "listen" or "stop"


func say(key: String, values := {}) -> String:
	return media.say(key, values)


func fill(all: VBoxContainer) -> void:
	var some := entries()
	if some.is_empty():
		all.add_child(parts.nothing_yet(say("around.none_yet") + ("" if ready_ones().is_empty() else " " + say("around.some_ready")), [[say("new.sounds"), ask_new]]))
		return
	all.add_child(look.paragraph(say("around.about"), 5, 14, look.SOFT))
	all.add_child(look.gap(4))
	for id: String in some.slice(0, MOST_SHOWN):
		_row(all, id)
	var add: Button = parts.button(say("new.sounds"), ask_new, "plus")
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	all.add_child(look.gap(4))
	all.add_child(add)
	_heard_from(all)
	var warn: Button = parts.button(say("ready.warning") + " …", func() -> void: window.ready_made.open("warning"), "plus", say("ready.warning.about"))
	warn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	all.add_child(warn)


# From the camera, or as the player's own character.
func _heard_from(all: VBoxContainer) -> void:
	var own: bool = is_same(media.sheet.desk.edits.scenario.get("hear_from"), "own")
	all.add_child(look.gap(6))
	all.add_child(look.heading(say("around.heard_from")))
	all.add_child(parts.choice([[false, say("around.from_camera")], [true, say("around.from_own")]], own, func(now: bool) -> void:
		if now != own:
			media.sheet.desk.edits.set_part(["hear_from"], "own" if now else null)))
	all.add_child(look.paragraph(say("around.about_own"), 5, 14, look.SOFT))


func tools() -> Array:
	return [parts.button(say("media.add"), media.ask_for_files, "plus")]


func entries() -> Array:
	return mission.ids_of("sounds")


func hint() -> String:
	return say("hint.sounds")


func _row(all: VBoxContainer, id: String) -> void:
	var e: Dictionary = mission.entry(id)
	var row: HBoxContainer = media.panel(all, id in window.desk.chosen)
	row.get_parent().gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			window._let_go()
			window.desk.choose.call_deferred([id]))
	row.add_child(listen_button(id, false))
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(look.paragraph(mission.title(id), 1, 16, look.INK, 600))
	words.add_child(look.paragraph(" · ".join([_what(e), where(e), how_often(e)]), 2, 13, look.SOFT))
	var when := begins(id, e)
	words.add_child(look.paragraph(when if when != "" else say("music.never"), 2, 13, look.SOFT if when != "" else look.WARN))
	for f in window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id and str(f.text) != say("problem.sound_never")).slice(0, 3):
		words.add_child(look.paragraph(f.text, 2, 13, look.THEIRS if f.level == "error" else look.WARN))


# --- What an entry says --------------------------------------------------------------------------

## Its files as a list, whichever way they are written.
static func files_of(e: Dictionary) -> Array:
	if e.get("files") is Array:
		return e.files.filter(func(f: Variant) -> bool: return f is String)
	return [e.file] if e.get("file") is String and e.file != "" else []


## The fields for these files: a single one stands in `file`.
static func as_files(all: Array) -> Dictionary:
	if all.size() > 1:
		return {"files": all, "file": null}
	return {"file": all[0] if not all.is_empty() else null, "files": null, "shuffle": null, "one": null}


func _what(e: Dictionary) -> String:
	var all := files_of(e)
	return media.called(all[0] if not all.is_empty() else null) if all.size() < 2 else say("around.files", {"count": all.size()})


func where(e: Dictionary) -> String:
	return say("around.at", {"place": mission.shown("place", e.at)}) if e.get("at") is String else say("around.everywhere")


func how_often(e: Dictionary) -> String:
	var again: Variant = e.get("repeat")
	if again is float or again is int:
		return say("around.times", {"count": int(again)}) if again > 1 else say("around.once")
	return say("around.always") if mission._yes(again) else say("around.once")


## When it plays, or "" for never.
func begins(id: String, e: Dictionary) -> String:
	var out: Array = media.moments_of(e).map(media.moment_name)
	for one in mission.used_by(id):
		if mission.part_of(one.id) in ["events", "own_steps"] and _plays(mission.at_spot(mission.entry(one.id), str(one.spot).trim_suffix(".sound"))) and not mission.title(one.id) in out:
			out.append(mission.title(one.id))
	return ", ".join(out.slice(0, 4)) + (" …" if out.size() > 4 else "")


static func _plays(step: Variant) -> bool:
	return step is Dictionary and step.has("sound")


# --- New ones ------------------------------------------------------------------------------------

## A sound begins with its file and is called like it. `then` gets its id.
func ask_new(then := Callable()) -> void:
	ask_files(func(some: Array, more: Dictionary) -> void:
		if then.is_valid():
			more.erase("for")            # the trigger that asked plays it
		var id := make(some, more)
		if id != "":
			if then.is_valid():
				then.call(id)
			else:
				window.desk.choose([id])
				window._details.focus_name.call_deferred())


## `done` gets the files and, for a ready-made sound, the fields that go well with it.
func ask_files(done: Callable) -> void:
	var ready := ready_ones().map(func(n: String) -> Array: return [n, say("ready_sound." + n), say("ready_sound"), true])
	media.choose(Rect2(window._root.size * 0.5 - Vector2(165, 200), Vector2.ZERO), "sound", null, func(file: Variant) -> void:
		if file is String:
			done.call([file], {}), true, false, false, ready, func(n: String) -> void: media.when_saved(func() -> void:
				var some := _take_ready(n)
				if not some.is_empty():
					done.call(some, READY[n].duplicate())))


## The names of the ready-made sounds that are there.
func ready_ones() -> Array:
	return READY.keys().filter(func(n: String) -> bool: return not _ready_files(n).is_empty())


# rain.ogg, or thunder_1.ogg, thunder_2.ogg and so on.
func _ready_files(n: String) -> Array:
	var some := Array(DirAccess.get_files_at(ready_in)).filter(func(file: String) -> bool:
		var called := file.get_basename()
		return file.get_extension() in ["ogg", "mp3", "wav", "qoa"] and (called == n or called.begins_with(n + "_") and called.trim_prefix(n + "_").is_valid_int()))
	some.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return some


# Copies them into the pack, so that whoever gets the mission has them, too. [] with a word to the maker if that fails.
func _take_ready(n: String) -> Array:
	var some := []
	for from in _ready_files(n):
		var file: String = files.add_clip(from, FileAccess.get_file_as_bytes(ready_in.path_join(from)))
		if file == "":
			window.desk.tell(say(files.why))
			return []
		some.append(file)
	files.look_again()
	return some


func named(file: String) -> String:
	return _stem(file)


func make(some: Array, more := {}) -> String:
	var fields := as_files(some)
	for key in fields.keys():
		if fields[key] == null:
			fields.erase(key)
	if some.size() > 1 and not more.has("shuffle"):
		fields["one"] = true
	var id: String = mission.add("sounds", fields.merged(more), _stem(some[0]))
	if id == "":
		window.desk.tell(window.desk.edits.why)
	return id


## Files that were dropped onto this tab. With a sound chosen they go into that one.
func came(some: Array) -> int:
	some = some.filter(func(file: String) -> bool: return file.get_extension() in files.reader_script().SOUNDS)
	if some.is_empty() or media.open_tab != "around" or not media.is_visible_in_tree():
		return 0
	var most := int(mission.words.get("limits", {}).get("files_in_sound", 12))
	var chosen: String = window.desk.chosen[0] if window.desk.chosen.size() == 1 and mission.part_of(window.desk.chosen[0]) == "sounds" else ""
	if chosen != "":
		var have := files_of(mission.entry(chosen))
		mission.change(chosen, as_files((have + some.filter(func(f: String) -> bool: return not f in have)).slice(0, most)))
		fit(chosen)
		return 0
	var made := []
	mission._as_one(say("do.add", {"what": say("one.sound")}), func() -> void:
		for group: Array in together(some):
			made.append(make(group.slice(0, most))))
	made = made.filter(func(id: String) -> bool: return id != "")
	if made.size() == 1:
		window.desk.choose(made)
	return 0                         # that is for those that found a place of their own


## [["thunder_1.ogg", "thunder_2.ogg"], ["rain.ogg"]]
static func together(some: Array) -> Array:
	var by := {}
	for file: String in some:
		var stem := _stem(file)
		if not by.has(stem):
			by[stem] = []
		by[stem].append(file)
	for all: Array in by.values():
		all.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return by.values()


static func _stem(file: String) -> String:
	var name := file.get_file().get_basename()
	var stem := name.rstrip("0123456789").rstrip("_- ")
	return stem if stem != "" else name


## A trigger that plays it: first the list of what can happen.
func play_when(id: String, near: Rect2) -> void:
	window.quick.ask_what_happens(near, {"sound": mission.name_of(id)})


# --- Sounds with a kind --------------------------------------------------------------------------

func _kinds() -> Dictionary:
	return mission.words.get("sound_kinds", {}).get("of", {})


## An entry with all that its kind fills in.
func whole(e: Dictionary) -> Dictionary:
	return files.reader_script().whole_sound(e, _kinds())


## What counts for this field when the entry leaves it out.
func usual(e: Dictionary, field: String, otherwise: float) -> float:
	return float(whole({"kind": e.get("kind")}).get(field, otherwise))


func set_kind(id: String, kind: Variant) -> void:
	var e: Dictionary = mission.entry(id)
	var was := str(e.get("kind", ""))
	var fields := {"kind": kind}
	if kind == null:
		fields["vary"] = null
		if is_same(e.get("one"), false):         # only needed beside a kind
			fields["one"] = null
	elif is_same(e.get("one"), true):
		fields["one"] = null                     # so by itself
	mission.change(id, fields)
	fit(id, was)


## Cuts the files of a sound with a kind and makes them as loud as the others of it. What the maker set by hand stays, unless they ask
## for it (`again`). `was`: the kind before, because what that one did may go. How a file is cut belongs to the file, so one that
## something else uses, too, stays as it is.
func fit(id: String, was := "", again := false) -> void:
	var e: Variant = mission.entry(id)
	if not e is Dictionary or not files.is_mine():
		return
	var clips: GDScript = window.late.call("edit/clips.gd")
	var before: Dictionary = clips.with_kind({"it": e.merged({"kind": was}, true)}, _kinds())
	var wanted: Dictionary = clips.with_kind({"it": e}, _kinds())
	var folder: String = files.folder
	var levels: RefCounted = media.tab("files")
	var changes := {}
	var shared := []
	var used: Dictionary = media.used_files()
	for file: String in files_of(e):
		if files.why_not_media(file) != "" or not wanted.has(file) and not before.has(file):
			continue
		if used.get(file, []).size() > 1:
			shared.append(look.plain(file.get_file(), 48))
			continue
		media.sheet.desk.tell(say("clip.working", {"done": changes.size(), "count": files_of(e).size()}))
		await media.get_tree().process_frame
		if not is_instance_valid(media) or not media.is_inside_tree() or files.folder != folder:
			return                           # closed meanwhile, or another mission is open
		var about: Dictionary = levels.levels_of(file)
		if about.levels.is_empty():
			continue
		var has: Dictionary = files.clip(file)
		var by_itself: bool = has.is_empty() or before.has(file) and _is_alike(has, clips.standard(about, about.seconds, before[file].level, before[file].loops))
		if not again and not by_itself:
			continue
		var made: Dictionary = clips.standard(about, about.seconds, wanted[file].level, wanted[file].loops) if wanted.has(file) else {}
		if not _is_alike(has, made):
			changes[file] = null if made.is_empty() else {"gain": made.get("gain"), "from": made.get("from"), "to": made.get("to")}
	if not changes.is_empty() and not files.set_clips(changes):
		media.sheet.desk.tell(say("saved.failed"))
		return
	window._wait_check = 0.0
	if not shared.is_empty():
		media.sheet.desk.tell(say("around.shared", {"files": ", ".join(shared.slice(0, 3))}))
	else:
		media.sheet.desk.tell(say("clip.evened", {"count": changes.size()}) if not changes.is_empty() else say("clip.even_already"))
	if media.is_visible_in_tree():
		media.fill()


static func _is_alike(a: Dictionary, b: Dictionary) -> bool:
	return ["gain", "from", "to"].all(func(key: String) -> bool: return a.has(key) == b.has(key) and absf(a.get(key, 0.0) - b.get(key, 0.0)) < 0.02)


# --- Listening -----------------------------------------------------------------------------------

func listen_button(id: String, with_words: bool) -> Button:
	var made: Button = parts.button(say("around.listen") if with_words else "", func() -> void: listen(id), "play", say("around.listen_tip"))
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_buttons.append([made, id, with_words])
	_show_playing()
	return made


## Plays an entry as players hear it from close by, with its files in their order. Once more stops it.
func listen(id: String) -> void:
	var was := _heard
	media.hush()
	var e: Variant = mission.entry(id)
	if was == id or not e is Dictionary:
		return
	var streams := []
	for file in files_of(e):
		var stream: Variant = window.heard.of(files.media_reader).sound(files.pack_reader(), file)
		if stream != null:
			streams.append(stream)
	if streams.is_empty():
		window.desk.tell(say("media.cant_play"))
		return
	window.sound.let_go()
	if _player == null:
		_player = window.heard.around()
		media.add_child(_player)
		if "only_now" in _player:        # of the one that Radio plays
			_player.only_now = true
		_player.all_over.connect(stop)
	var shown: Dictionary = whole(e).duplicate()
	for key in ["pause", "pause_up_to"]:
		if _player.seconds(e.get(key)) > LONGEST_PAUSE:
			shown[key] = "0:%02d" % int(LONGEST_PAUSE)
	_player.play({"n": 1, "seed": randi(), "sound": "it", "starts": 0.0}, shown, streams, false)
	_heard = id
	_show_playing()


func stop() -> void:
	if _player != null:
		_player.let_go()
	_heard = ""
	_show_playing()


func _show_playing() -> void:
	_buttons = _buttons.filter(func(b: Array) -> bool: return is_instance_valid(b[0]) and not b[0].is_queued_for_deletion())
	for b in _buttons:
		var on: bool = b[1] == _heard
		b[0].get_meta("sign").kind = "stop" if on else "play"
		b[0].get_meta("sign").queue_redraw()
		if b[2]:
			b[0].text = say("around.stop" if on else "around.listen")
