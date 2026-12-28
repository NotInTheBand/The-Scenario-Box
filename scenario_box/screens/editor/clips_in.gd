extends RefCounted
## "Which clip is which line?" Clips whose names say nothing are put on lines by the order in which they were made and by how long each
## line takes to say. One long recording is cut at its pauses. Here the maker listens and corrects that, before anything is written.
## What it works with is edit/which_clip.gd.

const MOST_BYTES := 100 * 1024 * 1024
const MOST_SECONDS := 600.0

var voices: RefCounted              # voices.gd

var window: CanvasLayer:
	get: return voices.window
var parts: RefCounted:
	get: return voices.parts
var look: RefCounted:
	get: return voices.look

var clips: RefCounted
var _rows: VBoxContainer
var _foot: HBoxContainer
var _head: VBoxContainer
var _scroll: ScrollContainer
var _wrong := []
var _paths := []
var _looks := false                 # files are looked through right now


func say(key: String, values := {}) -> String:
	return voices.say("in." + key, values)


## True if this window looks after them.
func takes(paths: Array) -> bool:
	var all: Array = voices.lines()
	var sounds := paths.filter(func(p: Variant) -> bool: return str(p).get_extension().to_lower() in window.late.call("edit/take_in.gd").SOUNDS)
	if sounds.is_empty() or sounds.size() < paths.size() or all.is_empty():
		return false
	if voices.media.is_visible_in_tree() and voices.media.open_tab != "voices":
		return false                 # they are for what the maker looks at: music, or sounds around
	# A name of ours says where it belongs.
	var strange := sounds.filter(func(p: String) -> bool: return voices._lines.line_for(voices.files.media_name(p).trim_prefix("media/").get_basename(), all).is_empty())
	if strange.is_empty():
		return false
	var theirs := strange.filter(func(p: String) -> bool: return voices._lines.from_name(p).at != "")
	if theirs.is_empty() and strange.size() < 2 and not voices._out and not all.any(func(l: Dictionary) -> bool: return l.get("again", false)):
		return false                 # one sound with a name of its own is music, or something for later
	open(sounds)
	return true


## They are looked through beside the window, one after the other. What comes meanwhile belongs to them.
func open(paths: Array) -> void:
	if _looks:
		_paths.append_array(paths.filter(func(p: String) -> bool: return not p in _paths))
		return
	_looks = true
	_paths = paths.duplicate()
	_wrong = []
	window._let_go()
	var folder: String = voices.files.folder
	var got := []
	var i := 0
	while i < _paths.size():
		var path: String = _paths[i]
		i += 1
		window.toast(voices.media.say("clip.working", {"done": i, "count": _paths.size()}), 30.0)
		var taker: RefCounted = voices.files.taker(window.late.call("edit/take_in.gd").needs_m4a(path))
		var media: GDScript = window.scripts["format/media.gd"]
		var out := {}
		var id := WorkerThreadPool.add_task(func() -> void: out.merge(_read(path, taker, media)))
		await window.get_tree().process_frame
		while not WorkerThreadPool.is_task_completed(id):
			await window.get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(id)
		# Another mission may be open by now.
		if voices.sheet.desk.edits == null or voices.files.folder != folder:
			_looks = false
			window._put_toast_away()
			return
		if out.why != "":
			_wrong.append("%s: %s" % [look.plain(path.get_file(), 60), voices.media.say(out.why) if out.why.begins_with("media.") or out.why.begins_with("lines.") else out.why])
		else:
			out["voice"] = voices._lines.from_name(path).voice
			got.append(out)
	_looks = false
	window._put_toast_away()
	if got.is_empty():
		window.ask_people(voices.media.say("media.not_added", {"count": _wrong.size()}), "\n".join(_wrong.slice(0, 6)), [[voices.media.say("close"), Callable()]])
		return
	clips = window.late.call("edit/which_clip.gd").new()
	clips.setup(voices._lines, window.late.call("format/cut.gd"), voices.lines(), voices.noted().said, voices.names_known())
	clips.went_out(voices.texts)
	clips.take(got)
	_show()


# Runs beside the window, so it touches neither window nor pack.
static func _read(path: String, taker: RefCounted, media: GDScript) -> Dictionary:
	var size := FileAccess.get_size(path) if FileAccess.file_exists(path) else 0
	if size <= 0:
		return {"why": "media.unreadable"}
	if size > MOST_BYTES:
		return {"why": "media.too_large"}
	var x: Dictionary = taker.take(FileAccess.get_file_as_bytes(path))
	if x.why != "":
		return {"why": x.why}
	var stream: AudioStream = media.sound_from(x.data)
	if stream == null:
		return {"why": "media.cant_play"}
	if stream.get_length() > MOST_SECONDS:
		return {"why": "lines.in.too_long"}
	var loud := PackedFloat32Array()
	for db in media.loudness_over_time(stream):
		loud.append(db_to_linear(db))
	return {"why": "", "name": path, "data": x.data, "kind": x.kind, "seconds": stream.get_length(), "loud": loud}


# --- The window ----------------------------------------------------------------------------------

func _show() -> void:
	window._drop_sheet()
	window._sheet = window._over()
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	window._sheet.add_child(middle)
	var pane: PanelContainer = parts.floating()
	middle.add_child(pane)
	var room: Vector2 = window._root.size
	var all: VBoxContainer = look.column(10)
	all.custom_minimum_size = Vector2(minf(900.0, room.x - 90.0), minf(760.0, room.y - 90.0))
	pane.add_child(parts.padded(all, 24, 18))
	_head = look.column(8)
	all.add_child(_head)
	_rows = look.column(4)
	_scroll = parts.scroll(parts.padded(_rows, 0, 0, 12, 8))
	all.add_child(_scroll)
	_foot = look.row(8)
	all.add_child(_foot)
	_fill()
	# Enter takes them, and Tab leads to the top. One undo takes all of it back.
	var go: Button = _foot.get_child(-1)
	if not go.disabled:
		window.by_keys.ready(go, true)


func _fill() -> void:
	window.by_keys.keep(window._sheet, _fill_now)


func _fill_now() -> void:
	var before := _scroll.scroll_vertical
	for one in [_head, _rows, _foot]:
		parts.clear(one)
	_head.add_child(look.paragraph(say("title_long" if clips.together else "title"), 2, 20, look.INK, 640))
	_head.add_child(look.paragraph(say("text_long" if clips.together else "text"), 4, 14, look.SOFT))
	if not _wrong.is_empty():
		_head.add_child(look.paragraph("\n".join(_wrong.slice(0, 3)) + ("\n…" if _wrong.size() > 3 else ""), 4, 13, look.WARN))
	var who := [["", say("everybody")]]
	for one in clips.speakers():
		who.append([one, voices.who_says({"who": one})])
	var asks: HFlowContainer = look.flow(14)
	for voice in clips.by_voice.keys().slice(0, 8):
		var one: HBoxContainer = look.row(8)
		var name: Label = look.label(say("voice_is", {"voice": look.plain(voice, 30)}) if voice != "" else say("whose"), 14, look.SOFT)
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.add_child(name)
		var pick: OptionButton = parts.chooser(who, clips.by_voice[voice], func(now: String) -> void:
			clips.choose(voice, now)
			_from_the_top())
		pick.custom_minimum_size.x = 170
		one.add_child(pick)
		asks.add_child(one)
	if clips.lines.any(func(l: Dictionary) -> bool: return l.state == "there"):
		asks.add_child(parts.check(say("with_done"), clips.with_done, func(on: bool) -> void:
			clips.with_done = on
			clips.take_all()
			_from_the_top()))
	if clips.together or clips.clips.all(func(c: Dictionary) -> bool: return clips.cut.can_cut("x." + c.kind)):
		asks.add_child(parts.check(say("together"), clips.together, func(on: bool) -> void:
			clips.set_together(on)
			_from_the_top()))
	_head.add_child(asks)
	var speed: float = clips.speed()
	for i in clips.rows.size():
		_row(i, speed)
	if clips.rows.is_empty():
		_rows.add_child(look.paragraph(say("no_lines"), 3, 15, look.WARN))
	elif clips.together and clips.rows.all(func(r: Dictionary) -> bool: return r.clip < 0):
		_head.add_child(look.paragraph(say("no_pauses"), 4, 14, look.WARN))
	if clips.read_aloud:
		_head.add_child(look.paragraph(say("read_aloud"), 4, 14, look.WARN))
	if clips.cant_cut():
		_head.add_child(look.paragraph(say("cant_cut"), 3, 14, look.WARN))
	if not clips.only.is_empty():
		var note: HFlowContainer = look.flow(10)
		var told_: Label = look.paragraph(say("one_text" if clips.together else "last_text", {"count": clips.rows.size()}), 2, 14, look.SOFT, 300)
		note.add_child(told_)
		note.add_child(parts.button(say("all_theirs" if clips.together else "all_waiting"), func() -> void:
			clips.take_all()
			_from_the_top()))
		_head.add_child(note)
	var free: Array = clips.unused()
	if not free.is_empty() and not clips.together:
		_rows.add_child(look.gap(4))
		_rows.add_child(look.heading(say("unused")))
		for i in free.slice(0, 50):
			var row := _panel(false)
			row.add_child(_play(func() -> PackedByteArray: return clips.clips[i].data))
			var name: Label = look.paragraph(_clip_name(i), 1, 14, look.SOFT)
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(name)
	var count := _good_rows().size()
	var told: Label = look.paragraph(say("nothing_yet"), 2, 13, look.FAINT)
	told.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	told.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_foot.add_child(told)
	_foot.add_child(parts.button(say("no_voices"), func() -> void:
		var all: Array = _paths
		_close()
		voices.media.add_as_files(all), "", say("no_voices_tip")))
	_foot.add_child(parts.button(voices.media.say("pick.cancel"), _close))
	var go: Button = parts.main_button(say("take", {"count": count}), take)
	go.disabled = count == 0
	_foot.add_child(go)
	_scroll.set_deferred("scroll_vertical", before)


func _from_the_top() -> void:
	_scroll.scroll_vertical = 0
	_fill()


func _panel(warns: bool) -> HBoxContainer:
	var box := PanelContainer.new()
	var style: StyleBoxFlat = look.box(Color(1, 1, 1, 0.035), 10, 6)
	style.set_corner_radius_all(5)
	style.border_width_left = 3
	style.border_color = look.WARN if warns else Color(1, 1, 1, 0.12)
	box.add_theme_stylebox_override("panel", style)
	_rows.add_child(box)
	var row: HBoxContainer = look.row(8)
	box.add_child(row)
	return row


func _row(i: int, speed: float) -> void:
	var r: Dictionary = clips.rows[i]
	var odd: bool = r.clip >= 0 and voices._lines.is_odd(clips.seconds(r), voices._lines.seconds_for(r.line.text, speed))
	var row := _panel(odd)
	var play := _play(func() -> PackedByteArray: return clips.sound_of(clips.rows[i]))
	play.disabled = r.clip < 0
	play.modulate.a = 0.3 if r.clip < 0 else 1.0
	row.add_child(play)
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	words.add_child(look.paragraph(r.line.text, 3, 15, look.INK, 480))
	var about: String = voices.who_says(r.line)
	if r.clip >= 0:
		about += " · %s s" % snappedf(clips.seconds(r), 0.1)
	if odd:
		about += " · " + say("odd_short" if clips.seconds(r) < voices._lines.seconds_for(r.line.text, speed) else "odd_long")
	words.add_child(look.paragraph(about, 2, 13, look.WARN if odd else look.SOFT))
	if clips.together:
		if r.clip >= 0:
			for one in [["from", say("begins")], ["to", say("ends")]]:
				var box: VBoxContainer = look.column(1)
				box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var name: Label = look.label(one[1], 12, look.FAINT)
				name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				box.add_child(name)
				var both: HBoxContainer = look.row(2)
				for by in [-1, 1]:
					both.add_child(_small("left" if by < 0 else "right", say("earlier" if by < 0 else "later"), func() -> void:
						if clips.move_edge(i, one[0], by):
							_fill()
							_listen(clips.sound_of(clips.rows[i]))
						else:
							window.toast(say("no_further"))))
				box.add_child(both)
				row.add_child(box)
		row.add_child(_small("cross" if not clips.left_out.has(r.line.called) else "undo", say("not_in_it") if not clips.left_out.has(r.line.called) else say("is_in_it"), func() -> void:
			if clips.left_out.has(r.line.called):
				clips.left_out.erase(r.line.called)
			else:
				clips.left_out[r.line.called] = true
			clips.settle()
			_fill()))
		return
	var pick: Button = parts.button(_clip_name(r.clip) if r.clip >= 0 else say("without"), Callable(), "", _clip_name(r.clip) if r.clip >= 0 else "")
	pick.custom_minimum_size.x = 200
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pick.pressed.connect(func() -> void: _choose(pick.get_global_rect(), i))
	row.add_child(pick)
	row.add_child(_small("up", say("all_up"), func() -> void:
		clips.shift(i, -1)
		_fill()))
	row.add_child(_small("down", say("all_down"), func() -> void:
		clips.shift(i, 1)
		_fill()))


func _small(sign: String, tip: String, press: Callable) -> Button:
	var made: Button = parts.button("", press, sign, tip)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


# With the hour of ElevenLabs' names, because the rest is the same for all of them.
func _clip_name(i: int) -> String:
	var c: Dictionary = clips.clips[i]
	var known: Dictionary = voices._lines.from_name(c.name)
	var name: String = look.plain(c.name.get_file().get_basename(), 48)
	if known.at != "":
		name = "%s %s:%s:%s" % [look.plain(known.voice, 24), known.at.substr(8, 2), known.at.substr(10, 2), known.at.substr(12, 2)]
		if c.name.get_basename().ends_with(")"):
			name += " " + c.name.get_basename().get_slice(" ", c.name.get_basename().get_slice_count(" ") - 1)
	return "%s · %s s" % [name, snappedf(c.seconds, 0.1)]


func _choose(near: Rect2, i: int) -> void:
	var all := [["-", say("without"), "", ""]]
	for k in clips.clips.size():
		var has: Array = clips.rows.filter(func(r: Dictionary) -> bool: return r.clip == k)
		all.append([str(k), _clip_name(k), look.plain(has[0].line.text, 24) if not has.is_empty() else say("free"), ""])
	window.blank.choose_from(near, all, voices.media.say("list.search"), func(one: String) -> void:
		clips.give(i, -1 if one == "-" else int(one))
		_fill())


func _play(sound: Callable) -> Button:
	return _small("play", voices.media.say("media.play"), func() -> void: _listen(sound.call()))


func _listen(bytes: PackedByteArray) -> void:
	var stream: AudioStream = window.scripts["format/media.gd"].sound_from(bytes) if not bytes.is_empty() else null
	window.sound.volumes.voices = 100.0
	if not window.sound.say_line(stream, "near", 0.0, false):
		window.toast(voices.media.say("media.cant_play"))


func _close() -> void:
	window.sound.let_go()
	window._drop_sheet()


func _good_rows() -> Array:
	return clips.rows.filter(func(r: Dictionary) -> bool: return r.clip >= 0)


## Writes the clips into the pack under the names of their lines, and gives them to the lines.
func take() -> void:
	var to := []
	var wrong := []
	for r in _good_rows():
		var file: String = voices.files.add_clip("%s.%s" % [voices._lines.file_of(r.line), clips.clips[r.clip].kind], clips.sound_of(r))
		if file != "":
			to.append([r.line, file])
		else:
			wrong.append("%s: %s" % [voices._lines.file_of(r.line), voices.media.say(voices.files.why) if voices.files.why.begins_with("media.") else voices.files.why])
	_close()
	voices.files.look_again()
	voices.give(to, clips.voices_heard())
	voices.media.tab("files").even_out(to.map(func(one: Array) -> String: return one[1]), true)
	window._wait_check = 0.0
	clips = null
	var next := _go_on()
	voices.media.fill()
	if not wrong.is_empty():
		window.ask_people(voices.media.say("media.not_added", {"count": wrong.size()}), "\n".join(wrong.slice(0, 6)) + ("\n…" if wrong.size() > 6 else ""), [[voices.media.say("close"), Callable()]])
	else:
		window.toast(say("taken", {"count": to.size()}) + next, 5.0)


# Whoever goes from person to person finds the next one chosen. Gives the words that say so.
func _go_on() -> String:
	var said: Dictionary = voices.noted().said
	var open_: Array = voices.lines().filter(func(l: Dictionary) -> bool: return voices._lines.waits(voices._lines.state(l, said)))
	if open_.is_empty():
		return " " + voices.say("all_there")
	if not voices._out or voices._who == "" or open_.any(func(l: Dictionary) -> bool: return l.who is String and l.who == voices._who):
		return ""
	voices._who = voices.next_to_speak()
	voices.media._scroll.scroll_vertical = 0         # to the button that copies their text
	return "" if voices._who == "" else " " + say("next", {"name": voices.who_says({"who": voices._who})})
