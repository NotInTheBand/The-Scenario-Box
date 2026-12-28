extends RefCounted
## The tab "Files" of the sheet "Sounds and faces": every sound and picture with who uses it. A sound can be opened, with
## a picture of how loud it is: there its silence is cut off and it gets louder or softer.
##
## The file itself never changes. What is set here stands under "clips" in pack.json, at once and not as a part of undo, because
## all missions of a pack share its files. "As recorded" takes it back.

const MOST_SHOWN := 40                  # at first, and more with each press
const CLIPS_MOST := 12.0                # dB. As loud as evening out makes anything, MOST in edit/clips.gd
const FEW := 8                          # so many need no search
const TOGETHER := 32 * 1024 * 1024      # what can be sent to joining players, as in send/parcel.gd

var media: Control                      # media.gd, the sheet around this
var opened := ""                        # the sound that is open
var all_in: VBoxContainer                # what the tab is made in
var wave: OurWave                        # of the sound that is open

var _finds := ""                        # only names with this in them, or what is used by such
var _voices := []                       # the files in which somebody speaks, while the rows are made
var newest := []                         # what was added last stands at the top
var _unused_only := false
var _shown := MOST_SHOWN
var _lists: VBoxContainer               # the rows, which follow while somebody types

var _levels := {}                       # file and date -> {"levels", "peak", "seconds"}

var look: RefCounted:
	get: return media.look
var parts: RefCounted:
	get: return media.parts
var files: RefCounted:
	get: return media.files


func say(key: String, values := {}) -> String:
	return media.say(key, values)


func fill(into: VBoxContainer) -> void:
	all_in = into
	var used: Dictionary = media.used_files()
	var all: Array = files.media()
	var sounds := all.filter(func(f: Dictionary) -> bool: return f.sound)
	var title: Label = look.heading(say("media.sounds"))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	all_in.add_child(title)
	all_in.add_child(look.paragraph(say("clip.about"), 5, 14, look.SOFT))
	if not sounds.is_empty() and files.is_mine():
		var some := voices().filter(func(file: String) -> bool: return files.clip(file).is_empty())
		if not some.is_empty():
			var even: Button = parts.button(say("clip.even_all", {"count": some.size()}), even_out.bind(some), "", say("clip.even_tip"))
			even.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			all_in.add_child(even)
	var bytes: int = all.reduce(func(sum: int, f: Dictionary) -> int: return sum + f.bytes, 0)
	if bytes > TOGETHER * 0.75:
		all_in.add_child(look.paragraph(say("clip.together", {"mb": "%.1f" % (bytes / 1048576.0), "most": TOGETHER / 1048576}), 4, 14, look.WARN if bytes > TOGETHER else look.SOFT))
	if all.size() > FEW or _finds != "" or _unused_only:
		var row: HFlowContainer = look.flow(10)
		all_in.add_child(row)
		var find: LineEdit = parts.field(_finds, Callable(), say("clip.find"), 60)
		find.size_flags_horizontal = Control.SIZE_FILL
		find.custom_minimum_size.x = 260
		find.text_changed.connect(func(now: String) -> void:
			_finds = now
			_shown = MOST_SHOWN
			_fill_lists())
		row.add_child(find)
		row.add_child(parts.choice([[false, say("clip.all")], [true, say("clip.unused")]], _unused_only, func(now: Variant) -> void:
			_unused_only = now
			_shown = MOST_SHOWN
			media.fill.call_deferred(), true))
	# With many files only where they can be seen: the first thing after adding 200 shouldn't be a button that deletes them.
	var idle := sounds.filter(func(f: Dictionary) -> bool: return not used.has(f.file))
	if idle.size() > 1 and files.is_mine() and (_unused_only or all.size() <= FEW):
		var clear: Button = parts.button(say("clip.remove_unused", {"count": idle.size()}), ask_remove_unused, "trash", say("clip.remove_unused_tip"))
		clear.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		all_in.add_child(clear)
	_lists = look.column(int(all_in.get_theme_constant("separation")))
	all_in.add_child(_lists)
	_fill_lists()


func _fill_lists() -> void:
	_voices = voices()
	parts.clear(_lists)
	var used: Dictionary = media.used_files()
	var all: Array = files.media()
	var some := all.filter(func(f: Dictionary) -> bool: return _is_wanted(f, used))
	var is_part := some.size() < all.size()
	some = some.filter(func(f: Dictionary) -> bool: return f.file in newest) + some.filter(func(f: Dictionary) -> bool: return not f.file in newest)
	if is_part and some.is_empty():
		_lists.add_child(look.paragraph(say("clip.none_like_it"), 2, 14, look.FAINT))
		return
	_rows(some.filter(func(f: Dictionary) -> bool: return f.sound), used, is_part)
	var faces := some.filter(func(f: Dictionary) -> bool: return not f.sound)
	if is_part and faces.is_empty():
		return
	_lists.add_child(look.gap(12))
	_lists.add_child(look.heading(say("media.faces")))
	_lists.add_child(look.paragraph(say("media.about_faces"), 5, 14, look.SOFT))
	_rows(faces, used)


func _is_wanted(f: Dictionary, used: Dictionary) -> bool:
	var by: Array = used.get(f.file, [])
	if _unused_only and not by.is_empty():
		return false
	var what := _finds.strip_edges().to_lower()
	return what == "" or f.file.get_file().to_lower().contains(what) or by.any(func(one: Variant) -> bool: return str(one).to_lower().contains(what))


## The files that somebody speaks in, in the open mission.
func voices() -> Array:
	var out := {}
	for l in media.tab("voices").lines():
		if files.reader_script().is_sound(l.voice):
			out[l.voice] = true
	return out.keys().filter(func(file: String) -> bool: return files.why_not_media(file) == "" and FileAccess.file_exists(files.folder.path_join(file)))


func _rows(all: Array, used: Dictionary, is_part := false) -> void:
	if all.is_empty() and not is_part:
		_lists.add_child(look.paragraph(say("media.none"), 2, 14, look.FAINT))
	for f in all.slice(0, _shown):
		_row(f, used.get(f.file, []))
	if all.size() > _shown:
		var more: Button = parts.button(say("clip.more", {"count": mini(MOST_SHOWN * 2, all.size() - _shown), "all": all.size()}), func() -> void:
			_shown += MOST_SHOWN * 2
			_fill_lists.call_deferred())
		more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_lists.add_child(more)


func _row(f: Dictionary, by: Array) -> void:
	var is_sound: bool = f.sound
	var why: String = files.why_not_media(f.file)
	var is_open: bool = is_sound and f.file == opened and why == ""
	var row: HBoxContainer = media.panel(_lists, is_open)
	var inside: VBoxContainer = look.column(8)
	var box: Control = row.get_parent()
	box.remove_child(row)
	box.add_child(inside)
	inside.add_child(row)
	row.add_child(media.play_button(f.file) if is_sound else media.face(f.file))
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	words.add_child(look.paragraph(f.file.get_file(), 1, 15, look.INK, 560))
	var about: String = (look.clock(roundf(f.seconds)) if f.seconds >= 9.95 else say("clip.seconds", {"seconds": parts.number_text(maxf(0.1, snappedf(f.seconds, 0.1)))})) if is_sound else "%d × %d" % [f.size.x, f.size.y]
	if is_sound and not files.clip(f.file).is_empty():
		about += " · " + _changed_words(files.clip(f.file))
	if f.file in newest:
		about = say("clip.new") + " · " + about
	words.add_child(look.paragraph(about + " · " + (say("value.used", {"by": ", ".join(by.slice(0, 4)) + (" …" if by.size() > 4 else "")}) if not by.is_empty() else say("value.unused")), 2, 13, look.SOFT if not by.is_empty() else look.FAINT))
	var warn := why
	if warn == "" and f.bytes > files.most_to_send(f.kind):
		warn = say("media.too_large_to_send", {"mb": int(files.most_to_send(f.kind) / 1048576)})
		if f.kind == "wav":
			warn += " " + say("clip.wav_is_large")
	if warn == "" and is_sound and (is_open or files.clip(f.file).get("gain", 0.0) >= CLIPS_MOST) and f.file in _voices:
		warn = _soft_words(f.file)
	if warn != "":
		words.add_child(look.paragraph(warn, 3, 13, look.WARN))
	if is_sound and why == "":
		var open: Button = parts.button(say("clip.close" if is_open else "clip.open"), _open.bind("" if is_open else f.file), "", say("clip.open_tip"))
		open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(open)
	if by.is_empty() and files.is_mine():
		var remove: Button = parts.button("", ask_remove.bind(f.file), "trash", say("menu.remove"))
		remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(remove)
	if is_open:
		_inside(inside, f)


# Why this voice stays softer than the others, or "".
func _soft_words(file: String) -> String:
	var about := _heard_of(file)
	var clips: GDScript = media.window.late.call("edit/clips.gd")
	var soft: String = clips.stays_soft(about.levels, about.peak)
	# Whoever made it louder by hand than it would be by itself has decided.
	if soft == "" or files.clip(file).get("gain", 0.0) > clips.gain_for(about.levels, about.peak) + 0.25:
		return ""
	return say("clip.soft." + soft)


# "trimmed, 3.5 dB louder"
func _changed_words(clip: Dictionary) -> String:
	var out := []
	if clip.has("from") or clip.has("to"):
		out.append(say("clip.trimmed"))
	if clip.has("gain"):
		out.append(say("clip.louder" if clip.gain > 0.0 else "clip.softer", {"db": parts.number_text(absf(clip.gain))}))
	return ", ".join(out)


func _open(file: String) -> void:
	window_quiet()
	opened = file
	media.fill()


## The next time the tab is made, it has only this one, open. Emptying the search field brings the others back.
func open_alone(file: String) -> void:
	window_quiet()
	opened = file
	_unused_only = false
	_finds = file.get_file() if files.media().size() > FEW else ""


func window_quiet() -> void:
	if media.window.sound.is_talking():
		media.window.sound.let_go()


# --- One sound -----------------------------------------------------------------------------------

func _inside(into: VBoxContainer, f: Dictionary) -> void:
	var file: String = f.file
	var about := levels_of(file)
	var clip: Dictionary = files.clip(file)
	var mine: bool = files.is_mine()
	wave = OurWave.new()
	wave.look = look
	wave.levels = about.levels
	wave.seconds = about.seconds
	wave.from = clip.get("from", 0.0)
	wave.to = clip.get("to", about.seconds)
	wave.gain = clip.get("gain", 0.0)
	wave.can_change = mine
	wave.plays_at = _plays_at
	wave.custom_minimum_size = Vector2(200, 84)
	wave.tooltip_text = say("clip.wave_tip")
	wave.trimmed.connect(func(from: float, to: float) -> void: _trim(file, from, to))
	wave.pressed_at.connect(func(at: float) -> void: media.play_from(file, at - files.clip(file).get("from", 0.0)))
	into.add_child(wave)
	if not mine:
		into.add_child(look.paragraph(say("clip.not_mine"), 3, 13, look.SOFT))
		return
	var row: HFlowContainer = look.flow(10)
	into.add_child(row)
	var least := 0.1
	row.add_child(_pair(say("clip.from"), parts.number(wave.from, 0.0, maxf(0.0, wave.to - least), 0.01, func(now: float) -> void: _trim(file, now, _to_of(file))), "s"))
	row.add_child(_pair(say("clip.to"), parts.number(wave.to, wave.from + least, about.seconds, 0.01, func(now: float) -> void: _trim(file, files.clip(file).get("from", 0.0), now)), "s"))
	var gain: HBoxContainer = look.row(8)
	gain.add_child(look.label(say("clip.gain"), 14, look.SOFT))
	var pull: HSlider = media.window._details._slider(wave.gain, -24.0, 12.0, 0.5, func(now: float) -> void: _put(file, {"gain": now if absf(now) >= 0.25 else null}))
	pull.custom_minimum_size.x = 150
	var shown := wave
	pull.value_changed.connect(func(now: float) -> void:
		shown.gain = now
		shown.queue_redraw())
	gain.add_child(pull)
	gain.add_child(parts.number(wave.gain, -24.0, 12.0, 0.5, func(now: float) -> void: _put(file, {"gain": now if absf(now) >= 0.25 else null})))
	gain.add_child(look.label("dB", 13, look.FAINT))
	row.add_child(gain)
	var ways: HFlowContainer = look.flow(8)
	into.add_child(ways)
	ways.add_child(parts.button(say("clip.even"), func() -> void: _put(file, _evened_of(file)), "", say("clip.even_tip")))
	if not clip.is_empty():
		ways.add_child(parts.button(say("clip.as_recorded"), func() -> void: _put(file, {}), "undo", say("clip.as_recorded_tip")))
	if clip.get("gain", 0.0) + _heard_of(file).peak > 0.5:
		into.add_child(look.paragraph(say("clip.breaks_up"), 3, 13, look.WARN))


func _pair(name_: String, what: Control, unit: String) -> HBoxContainer:
	var made: HBoxContainer = look.row(6)
	made.add_child(look.label(name_, 14, look.SOFT))
	made.add_child(what)
	made.add_child(look.label(unit, 13, look.FAINT))
	return made


func _to_of(file: String) -> float:
	return files.clip(file).get("to", levels_of(file).seconds)


func _trim(file: String, from: float, to: float) -> void:
	_put(file, {"from": from if from > 0.005 else null, "to": to if to < levels_of(file).seconds - 0.005 else null})


# {} takes everything away.
func _put(file: String, changes: Dictionary) -> void:
	window_quiet()
	if not files.set_clips({file: changes if not changes.is_empty() else null}):
		media.sheet.desk.tell(say("saved.failed"))
	media.window._wait_check = 0.0
	# A field or slider of this very row may still be at work.
	media.fill.call_deferred()


## Loudness over time: {"levels", "peak", "peaks", "seconds"}. Worked out once for each file.
func levels_of(file: String) -> Dictionary:
	var full: String = files.folder.path_join(file) if files.folder != "" else files.pack_reader().folder.path_join(file)
	var key := "%s %d %d" % [full, FileAccess.get_size(full), FileAccess.get_modified_time(full)]
	if not _levels.has(key):
		if _levels.size() > 300:
			_levels.clear()
		var stream: AudioStream = files.media_reader.sound(files.pack_reader(), file)
		var about := {}
		var made: PackedFloat32Array = files.media_reader.loudness_over_time(stream, media.window.late.call("edit/clips.gd").STEP, about) if stream != null else PackedFloat32Array()
		_levels[key] = {"levels": made, "peak": about.get("peak", 0.0), "peaks": about.get("peaks", PackedFloat32Array()), "seconds": stream.get_length() if stream != null else 0.0}
	return _levels[key]


# The same, only for what is left between the two lines: {"levels", "peak"}.
func _heard_of(file: String) -> Dictionary:
	var clip: Dictionary = files.clip(file)
	var about := levels_of(file)
	return media.window.late.call("edit/clips.gd").within(about, clip.get("from", 0.0), clip.get("to", about.seconds))


func _evened_of(file: String) -> Dictionary:
	var about := levels_of(file)
	var made: Dictionary = media.window.late.call("edit/clips.gd").evened(about, about.seconds)
	return {"gain": made.get("gain"), "from": made.get("from"), "to": made.get("to")}


## Cuts the silence off these recordings and makes them about as loud as each other. Only those that nobody has set by hand.
func even_out(some: Array, quiet := false) -> void:
	var paths := some.filter(func(file: String) -> bool: return files.clip(file).is_empty() and files.why_not_media(file) == "").map(func(file: String) -> String: return files.folder.path_join(file))
	if paths.is_empty() or not files.is_mine():
		return
	media.work(paths, func(all: Array) -> void:
		var changes := {}
		for x in all:
			if x.why == "" and not x.evened.is_empty():
				changes[x.path.trim_prefix(files.folder + "/")] = x.evened
		if not changes.is_empty():
			files.set_clips(changes)
		media.window._wait_check = 0.0
		if not quiet:
			media.sheet.desk.tell((say("clip.evened", {"count": changes.size()}) if not changes.is_empty() else say("clip.even_already")) + soft_ones(all.map(func(x: Dictionary) -> Array: return [x.path.get_file(), x.soft])))
		if media.is_visible_in_tree():
			media.fill())


## What is said about those that stay soft: [[name of the file, "far"]].
func soft_ones(all: Array) -> String:
	var some := all.filter(func(one: Array) -> bool: return one[1] != "")
	if some.is_empty():
		return ""
	return " " + say("clip.soft_ones", {"names": ", ".join(some.slice(0, 3).map(func(one: Array) -> String: return look.plain(one[0], 48))) + (" …" if some.size() > 3 else "")})


## Makes the tracks of a queue about as loud as each other, beginning and end stay. One file in a picture, because each takes a moment.
func make_alike(some: Array) -> void:
	var folder: String = files.folder
	var paths := []
	for file: Variant in some:
		if file is String and not file in paths and files.why_not_media(file) == "" and FileAccess.file_exists(folder.path_join(file)):
			paths.append(file)
	if paths.size() < 2 or not files.is_mine():
		media.sheet.desk.tell(say("clip.not_mine") if not files.is_mine() else say("media.cant_play"))
		return
	window_quiet()
	var all := []
	for file: String in paths:
		media.sheet.desk.tell(say("clip.working", {"done": all.size(), "count": paths.size()}))
		await media.get_tree().process_frame
		if not is_instance_valid(media) or not media.is_inside_tree() or files.folder != folder:
			return                       # closed meanwhile, or another mission is open
		all.append(_heard_of(file))
	var gains: Array = media.window.late.call("edit/clips.gd").alike(all)
	var changes := {}
	for i in paths.size():
		if absf(gains[i] - float(files.clip(paths[i]).get("gain", 0.0))) > 0.25:
			changes[paths[i]] = {"gain": gains[i] if gains[i] != 0.0 else null}
	if not changes.is_empty() and not files.set_clips(changes):
		media.sheet.desk.tell(say("saved.failed"))
		return
	media.window._wait_check = 0.0
	media.sheet.desk.tell(say("clip.evened", {"count": changes.size()}) if not changes.is_empty() else say("clip.even_already"))
	if media.is_visible_in_tree():
		media.fill()


func ask_remove(file: String) -> void:
	media.window.ask_people(say("media.remove", {"what": file.get_file()}), say("media.remove_text"), [[say("menu.remove"), func() -> void:
		media.window.sound.let_go()
		if files.remove_media(file):
			media.fill()
		else:
			media.window.desk.tell(say("saved.failed"))], [say("pick.cancel"), Callable()]], true)


## All sounds that nothing in the pack uses, such as the older recordings of lines that were recorded once more.
func ask_remove_unused() -> void:
	var some: Array = _unused()
	var bytes: int = some.reduce(func(sum: int, f: Dictionary) -> int: return sum + f.bytes, 0)
	media.window.ask_people(say("clip.remove_unused", {"count": some.size()}), ", ".join(some.slice(0, 8).map(func(f: Dictionary) -> String: return look.plain(f.file.get_file(), 48))) + (" …" if some.size() > 8 else "") + " · %.1f MB\n\n" % (bytes / 1048576.0) + say("clip.remove_unused_text"), [[say("menu.remove"), func() -> void:
		media.window.sound.let_go()
		var stayed := 0
		for f in _unused():
			if not files.remove_media(f.file):
				stayed += 1
		_unused_only = false
		media.fill()
		if stayed > 0:
			media.window.desk.tell(say("saved.failed"))], [say("pick.cancel"), Callable()]], true)


func _unused() -> Array:
	files.look_again()
	var used: Dictionary = media.used_files()
	return files.media().filter(func(f: Dictionary) -> bool: return f.sound and not used.has(f.file))


# Where in the open sound it plays now, in seconds, or -1.
func _plays_at() -> float:
	var sound: Node = media.window.sound
	return sound.voice_at() if sound.is_talking() and media.playing() == opened else -1.0


## How loud a sound is from its beginning to its end. What is cut off is dim, and the two lines can be pulled.
class OurWave extends Control:
	signal trimmed(from: float, to: float)
	signal pressed_at(at: float)

	const NEAR := 9.0                # pixels
	const QUIET := -54.0             # dB at the lowest line

	var look: RefCounted
	var levels := PackedFloat32Array()
	var seconds := 0.0
	var from := 0.0
	var to := 0.0
	var gain := 0.0
	var now := -1.0
	var can_change := true
	var plays_at: Callable
	var _pulls := ""

	func _process(_seconds: float) -> void:
		var at: float = plays_at.call()
		if at != now:
			now = at
			queue_redraw()

	func _x(at: float) -> float:
		return at / maxf(seconds, 0.001) * size.x

	func _at(x: float) -> float:
		return clampf(x / maxf(size.x, 1.0), 0.0, 1.0) * seconds

	func _near(x: float) -> String:
		if not can_change:
			return ""
		var a := absf(x - _x(from))
		var b := absf(x - _x(to))
		return "" if minf(a, b) > NEAR else "from" if a < b or a == b and x < _x(from) else "to"

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			if _pulls == "":
				mouse_default_cursor_shape = Control.CURSOR_HSIZE if _near(event.position.x) != "" else Control.CURSOR_POINTING_HAND
				return
			if _pulls == "from":
				from = clampf(_at(event.position.x), 0.0, to - 0.1)
			else:
				to = clampf(_at(event.position.x), from + 0.1, seconds)
			queue_redraw()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				_pulls = _near(event.position.x) if seconds > 0.2 else ""
				if _pulls == "":
					pressed_at.emit(clampf(_at(event.position.x), from, to))
			elif _pulls != "":
				_pulls = ""
				trimmed.emit(from, to)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.28))
		var middle := size.y * 0.5
		var wide := int(size.x / 2.0)
		if levels.is_empty() or wide < 1:
			return
		var step := 0.01
		for i in wide:
			var at := (i + 0.5) / wide * seconds
			var first := int(float(i) / wide * seconds / step)
			var loud := -100.0
			for k in range(first, maxi(first + 1, mini(int(float(i + 1) / wide * seconds / step), first + 4000))):
				if k < levels.size():
					loud = maxf(loud, levels[k])
			var high := clampf((loud + gain - QUIET) / -QUIET, 0.0, 1.0) * (middle - 4.0)
			var tone: Color = look.ACCENT if at >= from and at <= to else Color(look.FAINT, 0.4)
			draw_rect(Rect2(i * 2.0, middle - maxf(high, 0.5), 1.4, maxf(high, 0.5) * 2.0), tone)
		for edge in [from, to] if can_change else []:
			var x := clampf(_x(edge), 1.0, size.x - 1.0)
			draw_line(Vector2(x, 0), Vector2(x, size.y), look.INK, 1.5)
			draw_circle(Vector2(clampf(x, 4.0, size.x - 4.0), size.y - 5.0), 4.0, look.INK, true, -1, true)
		if now >= 0.0:
			draw_line(Vector2(_x(now), 0), Vector2(_x(now), size.y), look.GOLD, 1.5)
