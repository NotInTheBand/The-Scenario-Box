extends RefCounted
## The music of a mission, on the sheet "Sounds and faces": each piece with its tracks, and a player that lets the maker hear
## a whole queue as the battle plays it. Changes go through mission.gd, and nothing here keeps anything of its own.

const MOST_SHOWN := 50
const READY := "music"               # the folder of the Box for ready-made music
const MOST_READY := 60

var media: Control                   # the sheet
var player: Node                     # music.gd, once something was played
var _shown_last := ""                # whose panel was there last
var _hears := ""                     # the id of what is played
var _bars := {}                      # id -> {"line": Label, "row": Control}: what tells how far it is
var _follows := []                   # [id, place, "up" or "down"]: the track that the keys have just moved, so that they go with it
var _keys_on: Button                 # its button, while the panel is built
var _spots := []                     # the same for the tracks in the panel: [{id, i, line}]


func say(key: String, values := {}) -> String:
	return media.say(key, values)


# --- The list ------------------------------------------------------------------------------------

func fill(all: VBoxContainer) -> void:
	_bars.clear()
	var ids: Array = media.mission.ids_of("music")
	all.add_child(media.look.paragraph(say("music.none_yet" if ids.is_empty() else "queue.about"), 4, 15 if ids.is_empty() else 14, media.look.SOFT))
	for id in ids.slice(0, MOST_SHOWN):
		_row(all, id)
	if not ids.is_empty():
		all.add_child(media.look.gap(6))
		var fight: Button = media.parts.button(say("ready.fight_music") + " …", func() -> void: media.window.ready_made.open("fight_music"), "plus", say("ready.fight_music.about"))
		fight.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		all.add_child(fight)
	media.tab("radio").fill(all)


func _row(all: VBoxContainer, id: String) -> void:
	var look: RefCounted = media.look
	var e: Dictionary = media.mission.entry(id)
	var row: HBoxContainer = media.panel(all, id in media.sheet.desk.chosen)
	row.get_parent().gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			media.window._let_go()
			media.sheet.desk.choose.call_deferred([id]))
	row.add_child(play_button(id))
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(look.paragraph(media.mission.title(id), 1, 16, look.INK, 600))
	words.add_child(look.paragraph("%s · %s" % [in_short(e), _when(id, e)], 2, 13, look.SOFT))
	var now: Label = look.label("", 13, look.ACCENT)
	now.visible = false
	words.add_child(now)
	_bars[id] = now
	for f in media.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id).slice(0, 3):
		words.add_child(look.paragraph(f.text, 2, 13, look.THEIRS if f.level == "error" else look.WARN))
	var skip: Button = media.parts.button("", next, "next", say("queue.next"))
	skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skip.visible = id == _hears and tracks(e).size() > 1
	row.add_child(skip)
	_tell()


func _when(id: String, e: Dictionary) -> String:
	var out: Array = media.moments_of(e).map(media.moment_name)
	if media.mission.used_by(id).any(func(one: Dictionary) -> bool: return media.mission.part_of(one.id) in ["events", "own_steps"]):
		out.append(say("goal.by_trigger"))
	return ", ".join(out) if not out.is_empty() else say("music.never")


## "3 tracks, mixed · 6:40", or the name of its one file.
func in_short(e: Dictionary) -> String:
	var all := tracks(e)
	if all.size() == 1 and not e.has("files"):
		return media.called(all[0])
	var out := say("queue.one_track") if all.size() == 1 else say("queue.tracks", {"count": all.size()})
	if media.mission._yes(e.get("shuffle")) and all.size() > 1:
		out += ", " + say("queue.mixed")
	var seconds := 0.0
	for file in all:
		seconds += seconds_of(file)
	return out + (" · " + media.look.clock(roundf(seconds)) if seconds > 0.0 else "")


func seconds_of(file: Variant) -> float:
	var reader: RefCounted = media.files.pack_reader()
	return reader.sound_seconds(file) if reader != null and file is String else 0.0


# --- Its tracks ----------------------------------------------------------------------------------

## The files of an entry, whatever somebody has written there.
static func tracks(e: Dictionary) -> Array:
	var all: Variant = e.get("files")
	return (all if all is Array else ([e.file] if e.has("file") else [])).filter(func(f: Variant) -> bool: return f is String).slice(0, 100)


## What has to change in an entry so that it has these tracks. One alone is written as `file`, as before there were queues.
static func with_tracks(all: Array) -> Dictionary:
	if all.size() == 1:
		return {"file": all[0], "files": null, "shuffle": null}
	return {"file": null, "files": all.duplicate()}


func most() -> int:
	return int(media.mission.words.get("limits", {}).get("tracks", 20))


## Files at the end of the queue. Says so if there is no room for all.
func add_tracks(id: String, files: Array) -> void:
	var e: Variant = media.mission.entry(id)
	if not e is Dictionary or files.is_empty():
		return
	var all := tracks(e)
	var room := most() - all.size()
	if room < files.size():
		media.sheet.desk.tell(say("queue.full", {"count": most()}))
	if room > 0:
		media.mission.change(id, with_tracks(all + files.slice(0, room)))


## Music that comes with the Box: whatever sounds lie in its folder `music`, called as they are there. Without any nobody hears of it.
func ready_made() -> Array:
	var from: String = media.window.home.path_join(READY)
	if not DirAccess.dir_exists_absolute(from):
		return []
	var out := Array(DirAccess.get_files_at(from)).filter(func(n: String) -> bool: return n.get_extension().to_lower() in media.files.reader_script().SOUNDS)
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out.slice(0, MOST_READY)


## Asks for a sound of the pack, from the maker's PC or ready-made. `done` gets the files, all in the pack by then.
func ask_tracks(near: Rect2, done: Callable) -> void:
	var ready := ready_made().map(func(n: String) -> Array: return [n, media.look.plain(n.get_basename(), 48), say("queue.ready"), true])
	media.choose(near, "sound", null, func(some: Variant) -> void:
		if some is Array:
			done.call(some), false, false, true, ready, func(n: String) -> void:
				if n in ready_made():
					media.add_ready(media.window.home.path_join(READY).path_join(n), done))


func move_track(id: String, from: int, to: int) -> void:
	var all := tracks(media.mission.entry(id))
	if from < 0 or from >= all.size() or to < 0 or to >= all.size() or from == to:
		return
	var file: Variant = all.pop_at(from)
	all.insert(to, file)
	media.mission.change(id, with_tracks(all))


func drop_track(id: String, i: int) -> void:
	var all := tracks(media.mission.entry(id))
	if i >= 0 and i < all.size() and all.size() > 1:
		all.remove_at(i)
		media.mission.change(id, with_tracks(all))


## Sounds that came in while this tab is in front: into the queue that is chosen, or as a new one. Says how many.
func came(files: Array) -> int:
	files = files.filter(func(f: Variant) -> bool: return f is String and f.get_extension() in media.files.reader_script().SOUNDS)
	if media.open_tab != "music" or not media.is_visible_in_tree() or files.is_empty():
		return 0
	var chosen: Array = media.sheet.desk.chosen
	if chosen.size() == 1 and media.mission.part_of(chosen[0]) == "music":
		var before := tracks(media.mission.entry(chosen[0])).size()
		add_tracks(chosen[0], _by_number(files))
		return tracks(media.mission.entry(chosen[0])).size() - before
	return mini(files.size(), most()) if begin_with(files) != "" else 0


## A new piece with these tracks. Gives its id, or "" with a word to the maker.
func begin_with(files: Array) -> String:
	files = _by_number(files).slice(0, most())
	var made := with_tracks(files)
	for key in made.keys():
		if made[key] == null:
			made.erase(key)
	var id: String = media.mission.add("music", made, _title_of(files))
	if id == "":
		media.sheet.desk.tell(media.sheet.desk.edits.why)
		return ""
	media.sheet.desk.choose([id])
	return id


# Several files that all have a number at one end of their names come in that order. A window hands them over in any.
static func _by_number(files: Array) -> Array:
	var names := files.map(func(f: String) -> String: return f.get_file().get_basename())
	if not names.all(func(n: String) -> bool: return n != "" and (n[0].is_valid_int() or n[-1].is_valid_int())):
		return files
	var out := files.duplicate()
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


# One file gives its name to the music. Several that differ only in their number give what they share: "night_patrol".
static func _title_of(files: Array) -> String:
	var name: String = str(files[0]).get_file().get_basename()
	var without := func(f: Variant) -> String: return str(f).get_file().get_basename().rstrip("0123456789").rstrip("_- ")
	var stem: String = without.call(files[0])
	return stem if files.size() > 1 and stem != "" and files.all(func(f: Variant) -> bool: return without.call(f) == stem) else name


# What tells long names apart is mostly at their end, so it is the middle that goes.
static func _short(name: String) -> String:
	return name if name.length() <= 11 else name.left(3) + "…" + name.right(7)


# --- The panel at the right ----------------------------------------------------------------------

## `details`: mission_details.gd, which has the panel and changes the entry.
func panel(details: Object, e: Dictionary) -> void:
	var look: RefCounted = details.look
	var parts: RefCounted = details.parts
	var id: String = details._id
	var all := tracks(e)
	_spots.clear()
	# Whoever chooses music, from wherever, sees it in the list. After that they may look at the other tabs.
	if id != _shown_last and media.is_visible_in_tree() and media.open_tab != "music":
		media.show_tab.call_deferred("music")
	_shown_last = id
	var row: HBoxContainer = look.row(8)
	row.add_child(play_button(id, say("queue.play") if id != _hears else say("queue.stop")))
	if all.size() > 1 and id == _hears:
		row.add_child(parts.button(say("queue.next"), next, "next"))
	details._all.add_child(row)
	# Before the tracks: below twenty of them nobody finds it.
	var when: VBoxContainer = look.column(2)
	var now: Array = media.moments_of(e)
	for moment in ["briefing", "battle"] + details.mission.options("ending").slice(0, 12).map(func(o: Array) -> String: return o[0]):
		when.add_child(parts.check(media.moment_name(moment), moment in now, func(on: bool) -> void:
			var moments: Array = now.duplicate()
			moments.erase(moment)
			if on:
				moments.append(moment)
			details._change({"for": null if moments.is_empty() else (moments[0] if moments.size() == 1 else moments)})))
	details._tall(say("music.begins"), when)
	var by_trigger: Button = parts.button(say("queue.trigger"), Callable(), "plus", say("queue.trigger_tip"))
	by_trigger.pressed.connect(func() -> void: media.window.quick.ask_what_happens(by_trigger.get_global_rect(), {"music": media.mission.name_of(id)}))
	details._all.add_child(by_trigger)
	details._all.add_child(look.paragraph(say("music.file" if all.size() < 2 else ("queue.any_order" if details.mission._yes(e.get("shuffle")) else "queue.order")), 2, 14, look.SOFT))
	for i in mini(all.size(), most() + 5):
		_track(details, id, all, i)
	var add: Button = parts.button(say("queue.add"), Callable(), "plus", say("queue.add_tip"))
	add.pressed.connect(func() -> void: ask_tracks(add.get_global_rect(), func(some: Array) -> void: add_tracks(id, some)))
	add.disabled = all.size() >= most()
	details._all.add_child(add)
	if all.size() > 1:
		details._yes_no(say("queue.shuffle"), details.mission._yes(e.get("shuffle")), func(on: bool) -> void: details._change({"shuffle": true if on else null}))
	if all.size() > 1 or e.has("fade") or e.has("pause"):
		_between(details, e)
	if all.size() > 1:
		var alike: Button = parts.button(say("queue.alike"), func() -> void: media.tab("files").make_alike(all), "", say("queue.alike_tip"))
		alike.alignment = HORIZONTAL_ALIGNMENT_LEFT
		details._all.add_child(alike)
	var loud: Variant = e.get("loudness")
	details._all.add_child(parts.pair(say("music.loudness"), parts.number(clampf(float(loud), 1.0, 100.0) if loud is float or loud is int else 100.0, 1, 100, 1, func(now: float) -> void: details._change({"loudness": int(now) if now < 100 else null})), "%"))
	details._yes_no(say("music.again" if all.size() < 2 else "queue.again"), not details.mission._yes(e.get("once")), func(on: bool) -> void: details._change({"once": null if on else true}))
	details._all.add_child(look.paragraph(say("queue.by_step"), 6, 13, look.FAINT))
	_tell()
	if _keys_on != null:
		media.window.by_keys.go.call_deferred(_keys_on)
	_keys_on = null
	_follows = []


func _track(details: Object, id: String, all: Array, i: int) -> void:
	var look: RefCounted = details.look
	var parts: RefCounted = details.parts
	var row: HBoxContainer = look.row(2)
	var hear: Button = media.play_button(all[i], media.mission.entry(id).get("loudness", 100))
	row.add_child(hear)
	var name_: Button = parts.button(("%d  " % (i + 1) if all.size() > 1 else "") + _short(media.called(all[i]).get_basename()), Callable(), "", str(all[i]).get_file())
	name_.clip_text = true
	name_.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_.pressed.connect(func() -> void: media.choose(name_.get_global_rect(), "sound", all[i], func(file: Variant) -> void:
		var now := tracks(media.mission.entry(id))
		if file is String and i < now.size():
			now[i] = file
			media.mission.change(id, with_tracks(now)), false))
	row.add_child(name_)
	var long: Label = look.label(look.clock(roundf(seconds_of(all[i]))), 13, look.FAINT)
	long.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(long)
	_spots.append({"id": id, "i": i, "name": name_, "long": long})
	if all.size() > 1:
		for way in [["up", -1], ["down", 1]]:
			var made: Button = parts.button("", func() -> void:
				_follows = [id, i + way[1], way[0]] if media.window.by_keys.part != null else []
				move_track(id, i, i + way[1]), way[0], say("queue." + way[0]))
			made.disabled = i + way[1] < 0 or i + way[1] >= all.size()
			row.add_child(made)
			if _follows.slice(0, 2) == [id, i] and not made.disabled and (_keys_on == null or way[0] == _follows[2]):
				_keys_on = made
		row.add_child(parts.button("", drop_track.bind(id, i), "cross", say("queue.drop")))
	# Five buttons and a name stand in one line of the narrow panel.
	for one in row.get_children():
		if one is Button and one != name_:
			one.custom_minimum_size.x = 28
	details._all.add_child(row)


# One directly after the other, over into each other, or with silence between.
func _between(details: Object, e: Dictionary) -> void:
	var parts: RefCounted = details.parts
	var how := "pause" if e.has("pause") else ("fade" if e.has("fade") else "none")
	details._tall(say("queue.between"), parts.choice([["none", say("queue.at_once")], ["fade", say("queue.over")], ["pause", say("queue.silence")]], how, func(to: String) -> void:
		details._change({"fade": "0:03" if to == "fade" else null, "pause": "0:10" if to == "pause" else null})))
	if how != "none":
		var limit: int = int(details.mission.words.get("limits", {}).get("track_" + how, 20))
		details._all.add_child(parts.pair(say("queue.seconds"), parts.number(seconds_in(e[how]), 0, limit, 1, func(now: float) -> void:
			details._change({how: "%d:%02d" % [int(now) / 60, int(now) % 60] if now > 0 else null})), say("queue.s")))


	if tracks(e).size() > 1:
		details._all.add_child(parts.button(say("queue.change"), play_change.bind(details._id), "play", say("queue.change_tip")))


static func seconds_in(text: Variant) -> float:
	return clampf(text.get_slice(":", 0).to_float() * 60.0 + text.get_slice(":", 1).to_float(), 0.0, 3600.0) if text is String and text.get_slice_count(":") == 2 else 0.0


# --- Listening to it -----------------------------------------------------------------------------

func play_button(id: String, text := "") -> Button:
	var made: Button = media.parts.button(text, play.bind(id), "stop" if id == _hears else "play", say("queue.play" if id != _hears else "queue.stop"))
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


## The whole queue, as it is heard in the battle. Once more stops it.
func play(id: String) -> void:
	var stops := id == _hears
	media.hush()
	if stops:
		return
	media.window.heard.wanted()
	if player == null:
		player = media.window.heard.music(media.window.sound)
		player.moved.connect(_moved)
		media.add_child(player)
	media.window.sound.let_go()
	media.window.sound.volumes.music = 100.0
	var sounds: RefCounted = media.window.heard.of(media.files.media_reader)
	sounds.prepare(media.files.pack_reader(), tracks(media.mission.entry(id)))      # a queue asks for the length of each
	player.begin(media.mission.all_of("music"), func(file: Variant) -> Variant: return sounds.sound(media.files.pack_reader(), file),
		func(file: Variant) -> float: return sounds.seconds(media.files.pack_reader(), file))
	player.play(media.mission.name_of(id), 0.0)
	if not player.can_play(media.mission.entry(id)):
		media.sheet.desk.tell(say("media.cant_play"))
		return
	_hears = id
	var edits: Object = media.window.desk.edits          # another one for each mission
	if not edits.changed.is_connected(_changed):
		edits.changed.connect(_changed)
	_show_anew()


## The last seconds of the track that plays, or of the first, and what comes after it. With everything as it is set now.
func play_change(id: String) -> void:
	var track: int = player.now().get("i", 0) if id == _hears else 0
	stop()
	play(id)
	if _hears == id:
		player.to_the_change(track)
		_tell()


func next() -> void:
	if player != null and _hears != "":
		player.hear({"m": "next_track", "fade": 1.0})
		_tell()


func stop() -> void:
	if _hears == "":
		return
	_hears = ""
	player.let_go()
	media.window.sound.let_go()
	_show_anew()


func hears() -> String:
	return _hears


# What the maker changes is heard at once, also by undo, and what they delete is silent.
func _follow() -> void:
	if _hears == "" or player == null:
		return
	var e: Variant = media.mission.entry(_hears)
	if e is Dictionary:
		player.changed(e)
	else:
		stop()


func _changed(_ids: Array) -> void:
	_follow.call_deferred()              # several changes at once count as one


func _moved() -> void:
	if _hears == "":
		return
	if player.now().is_empty():          # it was to be played once, or something else took the sound
		_hears = ""
		media.window.sound.let_go()
		_show_anew()
	else:
		_tell()


func _show_anew() -> void:
	if media.is_visible_in_tree():
		media.fill.call_deferred()
		media.window._details.fill.call_deferred()


## How far it is, without building anything anew.
func _tell() -> void:
	var one: Dictionary = player.now() if player != null and _hears != "" else {}
	for id in _bars:
		var line: Variant = _bars[id]     # gone when another tab is in front
		if is_instance_valid(line):
			line.visible = id == _hears and not one.is_empty()
			if line.visible:
				line.text = say("queue.silent_now") if one.rests > 0.0 else "%s  %s / %s" % [media.called(one.file), media.look.clock(floorf(one.at)), media.look.clock(roundf(one.long))]
	for spot in _spots:
		if is_instance_valid(spot.name):
			var on: bool = spot.id == _hears and not one.is_empty() and one.rests <= 0.0 and one.get("song", one.order[one.i] if one.has("order") else -1) == spot.i
			media.parts.ink(spot.name, media.look.ACCENT if on else media.look.INK)
