extends Control
## The tab "Sounds around" of the sheet for sounds: what the world of the mission sounds like. Each entry is a file, or several that
## take turns, with where it is heard, how often, and when. The panel at the right changes one (`_sound` in `mission_details.gd`).
##
## Files that are called alike but for a number (thunder_1, thunder_2) become one sound, because that is why people number them.

const MOST_SHOWN := 60
const LONGEST_PAUSE := 2.0          # seconds, while a maker listens: nobody wants to wait for the next thunder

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
var media: Control:
	get: return sheet.media

var _scroll: ScrollContainer
var _all: VBoxContainer
var _player: Node                   # screens/around.gd, made when somebody first listens
var _heard := ""                    # the sound that a maker listens to
var _buttons := []                  # those that say "listen" or "stop"


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	_all = look.column(6)
	_scroll = parts.scroll(parts.padded(_all, 26, 20, 26, 60))
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	set_process(false)


func fill() -> void:
	var before := _scroll.scroll_vertical
	parts.clear(_all)
	_all.custom_minimum_size.x = clampf(size.x - 60.0, 300.0, 900.0)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var some := entries()
	if some.is_empty():
		_all.add_child(parts.nothing_yet(say("around.none_yet"), [[say("new.sounds"), ask_new]]))
		return
	_all.add_child(look.paragraph(say("around.about"), 5, 14, look.SOFT))
	_all.add_child(look.gap(4))
	for id: String in some.slice(0, MOST_SHOWN):
		_row(id)
	var add: Button = parts.button(say("new.sounds"), ask_new, "plus")
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_all.add_child(look.gap(4))
	_all.add_child(add)
	_scroll.set_deferred("scroll_vertical", before)


func entries() -> Array:
	return mission.all_of("sounds").keys().map(func(n: Variant) -> String: return "sounds." + str(n)).filter(func(id: String) -> bool: return mission.entry(id) != null)


func left() -> void:
	stop()


func hint() -> String:
	return say("hint.sounds")


func _row(id: String) -> void:
	var e: Dictionary = mission.entry(id)
	var row: HBoxContainer = media._panel(id in sheet.desk.chosen, _all)
	row.get_parent().gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			window._let_go()
			sheet.desk.choose.call_deferred([id]))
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
	return media._called(all[0] if not all.is_empty() else null) if all.size() < 2 else say("around.files", {"count": all.size()})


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
	ask_file(func(file: String) -> void:
		var id := make([file])
		if id != "":
			if then.is_valid():
				then.call(id)
			else:
				sheet.desk.choose([id])
				window._details.focus_name.call_deferred())


func ask_file(done: Callable) -> void:
	media.choose(Rect2(window._root.size * 0.5 - Vector2(165, 200), Vector2.ZERO), "ogg", null, func(file: Variant) -> void:
		if file is String:
			done.call(file))


func named(file: String) -> String:
	return _stem(file)


func make(some: Array, more := {}) -> String:
	var fields := as_files(some)
	for key in fields.keys():
		if fields[key] == null:
			fields.erase(key)
	if some.size() > 1:
		fields["one"] = true
	var id: String = mission.add("sounds", fields.merged(more), _stem(some[0]))
	if id == "":
		sheet.desk.tell(sheet.desk.edits.why)
	return id


## Files that were dropped onto this tab. With a sound chosen they go into that one.
func came(some: Array) -> void:
	some = some.filter(func(file: String) -> bool: return not file.get_extension() in ["png", "jpg", "jpeg"])
	if some.is_empty():
		return
	var most := int(mission.words.get("limits", {}).get("files_in_sound", 12))
	var chosen: String = sheet.desk.chosen[0] if sheet.desk.chosen.size() == 1 and mission.part_of(sheet.desk.chosen[0]) == "sounds" else ""
	if chosen != "":
		var have := files_of(mission.entry(chosen))
		mission.change(chosen, as_files((have + some.filter(func(f: String) -> bool: return not f in have)).slice(0, most)))
		return
	var made := []
	mission._as_one(say("do.add", {"what": say("one.sound")}), func() -> void:
		for group: Array in together(some):
			made.append(make(group.slice(0, most))))
	made = made.filter(func(id: String) -> bool: return id != "")
	if made.size() == 1:
		sheet.desk.choose(made)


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
	stop()
	var e: Variant = mission.entry(id)
	if was == id or not e is Dictionary:
		return
	var streams := []
	for file in files_of(e):
		var stream: Variant = files.media_reader.sound(files.pack_reader(), file)
		if stream is AudioStream:
			streams.append(stream)
	if streams.is_empty():
		sheet.desk.tell(say("media.cant_play"))
		return
	window.sound.let_go()
	if _player == null:
		_player = window.late.call("screens/around.gd").new()
		add_child(_player)
	var shown: Dictionary = e.duplicate()
	for key in ["pause", "pause_up_to"]:
		if _player.seconds(e.get(key)) > LONGEST_PAUSE:
			shown[key] = "0:%02d" % int(LONGEST_PAUSE)
	_player.play({"n": 1, "seed": randi(), "sound": "it", "starts": 0.0}, shown, streams, false)
	_heard = id
	set_process(true)
	_show_playing()


func stop() -> void:
	if _player != null:
		_player.let_go()
	_heard = ""
	set_process(false)
	_show_playing()


func _process(_passed: float) -> void:
	if _player == null or _player.names().is_empty() or not window.visible or mission.entry(_heard) == null:
		stop()


func _show_playing() -> void:
	_buttons = _buttons.filter(func(b: Array) -> bool: return is_instance_valid(b[0]) and not b[0].is_queued_for_deletion())
	for b in _buttons:
		var on: bool = b[1] == _heard
		b[0].get_meta("sign").kind = "stop" if on else "play"
		b[0].get_meta("sign").queue_redraw()
		if b[2]:
			b[0].text = say("around.stop" if on else "around.listen")
