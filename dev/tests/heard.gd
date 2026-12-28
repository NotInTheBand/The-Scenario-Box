extends SceneTree
## Tries the one door for sound (screens/heard.gd) and the players that hand lines and music to Radio (by_radio/sound.gd, music.gd and
## media.gd), with a made-up Radio that only notes what it hears. The sounds around have their tries in radio.gd, the question in steer.gd.
##   godot --headless --no-header --path . --script dev/tests/heard.gd

var bad := 0
var done := 0
var door: RefCounted
var there: MadeUpRadio
var _scripts := {}


class MadeUpDoor extends RefCounted:
	signal came
	signal went
	signal unheard
	var radio: RefCounted
	func now() -> RefCounted: return radio
	func miss() -> void: unheard.emit()


class MadeUpSound extends RefCounted:
	var what: Variant
	var how := {}
	func is_loading() -> bool: return false


class MadeUpVoice extends RefCounted:
	signal finished
	var is_over := false
	var place := -1.0                  # as long as it is being read
	func is_playing() -> bool: return not is_over
	func at() -> float: return place
	func stop(_fade := 0.0) -> void:
		if not is_over:
			is_over = true
			finished.emit()


class MadeUpTake extends RefCounted:
	signal changed
	signal song_changed
	var log := []
	var state := "yes"
	var asked := {}
	var plays := {}
	var is_read := true
	func answer() -> String: return state
	func is_heard() -> bool: return state == "yes"
	func reply(yes: bool) -> bool:
		if state != "asking":
			return false
		log.append(["reply", yes])
		state = "yes" if yes else "no"
		changed.emit()
		return true
	func widget(_how: String) -> bool: return true
	func lend(_on: bool) -> bool: return true
	func playing(_with_pauses := false) -> Dictionary: return plays if is_read else {}
	func play(list: String, how: Dictionary) -> bool:
		log.append(["play", list, how])
		plays = {"list": list, "song": 0, "place": 0, "at": 0.0, "seconds": 9.0, "rests": 0.0} if asked.lists.get(list) is Dictionary else {}
		return true
	func next(_how: Dictionary) -> bool:
		log.append(["next"])
		return true
	func set_loudness(value: float, _how: Dictionary) -> bool:
		log.append(["loudness", value])
		return true
	func change_list(list: String, how: Dictionary) -> bool:
		log.append(["change", list, how.songs.size()])
		return true
	func near_end(place: int, seconds: float) -> bool:
		if is_read:
			log.append(["near_end", place, seconds])
		return is_read
	func end() -> void:
		state = "over"
		log.append(["end"])


class MadeUpRadio extends RefCounted:
	var loaded := []
	var said := []
	var tones := []
	var volumes := {}
	var take: MadeUpTake
	var takes := []
	var asks := false                  # the player has to answer
	func listen_from(_where := Callable()) -> void: pass
	func prepare_noises(_what: Variant) -> void: pass
	func add_station(_what: Dictionary) -> RefCounted: return null
	func is_open() -> bool: return true
	func volume(kind: String) -> float: return volumes.get(kind, 1.0)
	func clock(_seconds: float) -> void: pass
	func load_bytes(what: Variant, how: Dictionary) -> RefCounted:
		var made := MadeUpSound.new()
		made.what = what
		made.how = how
		loaded.append(made)
		return made
	func say(sound: RefCounted, how: Dictionary) -> RefCounted:
		var made := MadeUpVoice.new()
		said.append([sound, how, made])
		return made
	func chime(kind: String, _urgent := false) -> bool:
		tones.append(kind)
		return true
	func take_over(what: Dictionary) -> RefCounted:
		take = MadeUpTake.new()
		take.asked = what
		take.state = "asking" if asks else "yes"
		takes.append(take)
		return take


class MadeUpReader extends RefCounted:
	var folder := "somewhere"
	var clips := {}
	func has_sound(file: String) -> bool: return file.begins_with("media/")
	func clip(file: String) -> Dictionary: return clips.get(file, {})
	func sound_seconds(_file: String) -> float: return 4.0
	func bytes(file: String) -> PackedByteArray: return file.to_utf8_buffer()


func check(ok: bool, what: String) -> void:
	done += 1
	if not ok:
		bad += 1
		print("  FAIL: ", what)


func same(is_: Variant, should: Variant, what: String) -> void:
	check(is_ == should, "%s: %s, not %s" % [what, is_, should])


func _part(file: String) -> GDScript:
	if not _scripts.has(file):
		_scripts[file] = load("res://scenario_box/" + file)
	return _scripts[file]


func _initialize() -> void:
	await process_frame
	for name in get_method_list().map(func(m): return m.name).filter(func(n): return n.begins_with("test_")):
		var before := bad
		there = MadeUpRadio.new()
		door = _part("screens/heard.gd").new()
		door.load_part = _part
		door.radio = MadeUpDoor.new()
		door.radio.radio = there
		door.by_radio = true
		await call(name)
		for child in root.get_children():
			if child.has_meta("ours"):
				child.free()
		print("ok    " if bad == before else "FAIL  ", name.trim_prefix("test_").replace("_", " "))
	print("%d checks, %d failed" % [done, bad])
	quit(1 if bad > 0 else 0)


func _in_the_tree(made: Node) -> Node:
	made.set_meta("ours", true)
	root.add_child(made)
	return made


func test_both_ways_have_the_same_functions() -> void:
	# What only the Box's own players ask of each other. `voices_of` and the like only work something out and stay where they are.
	var own_only := {"sound": ["not_for_music", "play_music", "looped", "gain_of"], "music": [], "around": ["nearness", "long", "gain_of", "looped"], "noises": ["voice_of", "voices_of", "times"], "chime": []}
	for what in own_only:
		var names := func(file: String) -> Array: return _part(file).get_script_method_list().map(func(m: Dictionary) -> String: return m.name).filter(func(n: String) -> bool: return not n.begins_with("_") and not n.begins_with("@"))
		var there_too: Array = names.call("by_radio/%s.gd" % what)
		var misses: Array = names.call("screens/%s.gd" % what).filter(func(n: String) -> bool: return not n in there_too and not n in own_only[what] and not n.begins_with("music_"))
		same(misses, [], what)
	door.by_radio = false
	same([door.sound(), door.chime()].map(func(o: Object) -> String:
		var from: String = o.get_script().resource_path.get_base_dir().get_file()
		if o is Node:
			o.free()
		return from), ["screens", "screens"], "without the switch the Box plays by itself")


func test_a_line() -> void:
	var reader := MadeUpReader.new()
	reader.clips["media/a.ogg"] = {"from": 1.5, "to": 5.0, "gain": 3.0}
	var sound := _in_the_tree(door.sound())
	var one: RefCounted = door.of(RefCounted.new()).sound(reader, "media/a.ogg")
	check(door.of(RefCounted.new()).sound(reader, "elsewhere.ogg") == null, "what isn't in the pack is no sound")
	check(sound.say_line(one, "radio", 0.5), "it is said")
	var how: Dictionary = there.loaded[0].how
	same([how.get("from"), how.get("to"), how.get("gain"), how.get("seconds")], [1.5, 5.0, 3.0, 4.0], "cut and as loud as the maker wants it")
	check(there.loaded[0].what is Callable and there.loaded[0].what.call() == "media/a.ogg".to_utf8_buffer(), "Radio gets the bytes, never a path")
	same([there.said[0][1].by, there.said[0][1].from], ["radio", 0.5], "over the radio, from where it would be by now")
	same(sound.voice_at(), 2.0, "while it is being read, it stands where it is going to begin")
	there.said[0][2].place = 1.0
	same(sound.voice_at(), 2.5, "then it counts in the file")
	var over := [0]
	sound.line_over.connect(func() -> void: over[0] += 1)
	sound.stop_line()
	same([sound.is_talking(), over[0]], [false, 0], "stopped by us, it isn't over by itself")
	sound.say_line(one)
	there.said[1][2].stop()
	same([sound.is_talking(), over[0], there.loaded.size()], [false, 1, 1], "at its end it says so, and nothing was read twice")
	check(not sound.say_line(one, "near", 3.98), "what is nearly over isn't begun")


func test_without_radio() -> void:
	door.radio.radio = null
	var reader := MadeUpReader.new()
	var sound := _in_the_tree(door.sound())
	var one: RefCounted = door.of(RefCounted.new()).sound(reader, "media/a.ogg")
	check(not sound.say_line(one) and not sound.is_talking() and not sound.is_on("voices"), "nobody waits for a line that nobody says")
	var music := _in_the_tree(door.music(sound))
	music.begin({"calm": {"file": "media/calm.ogg"}}, func(_file: String) -> RefCounted: return one)
	music.play("calm")
	check(music.now().is_empty() and not music.can_play({"file": "media/calm.ogg"}), "and music is silent")
	door.radio.radio = there
	door.radio.came.emit()
	same(music.now().get("name"), "calm", "when Radio comes, it plays what was asked for")
	same(music.now().get("file"), "media/calm.ogg", "and says which file")


func test_radio_goes_in_the_middle_of_a_line() -> void:
	var sound := _in_the_tree(door.sound())
	var over := [0]
	sound.line_over.connect(func() -> void: over[0] += 1)
	sound.say_line(door.of(RefCounted.new()).sound(MadeUpReader.new(), "media/a.ogg"))
	door.radio.radio = null
	door.radio.went.emit()
	same([sound.is_talking(), over[0]], [false, 1], "the line is over, and the briefing goes on")


func test_what_is_off() -> void:
	there.volumes["voices"] = 0.0
	var sound := _in_the_tree(door.sound())
	same([sound.is_on("voices"), sound.is_on("music")], [false, true], "the player's volumes on the radio count")


func test_music_in_the_editor() -> void:
	var sound := _in_the_tree(door.sound())
	var music := _in_the_tree(door.music(sound))
	var media: RefCounted = door.of(RefCounted.new())
	var all := {"queue": {"files": ["media/a.ogg", "media/b.ogg"], "fade": "0:02"}}
	music.begin(all, func(file: String) -> RefCounted: return media.sound(MadeUpReader.new(), file))
	there.take.is_read = false
	music.play("queue", 0.0)
	check(music.can_play(all.queue), "it can be played, although Radio still reads it")
	music.to_the_change(1, 4.0)
	await process_frame
	check(not there.take.log.any(func(l: Array) -> bool: return l[0] == "near_end"), "nothing plays yet")
	there.take.is_read = true
	await process_frame
	await process_frame
	same(there.take.log.filter(func(l: Array) -> bool: return l[0] == "near_end"), [["near_end", 1, 4.0]], "then it goes to the end of the track, once")
	music.changed({"files": ["media/b.ogg"]})
	same(there.take.log.back(), ["change", "queue", 1], "what the maker changes is heard at once")
	sound.let_go()
	same([there.take.log.back(), music.now()], [["end"], {}], "whoever ends all sound ends the music, too")


func test_a_piece_that_went_on_into_the_battle() -> void:
	var sound := _in_the_tree(door.sound())
	var music := _in_the_tree(door.music(sound))
	var media: RefCounted = door.of(RefCounted.new())
	music.begin({"calm": {"file": "media/a.ogg"}, "mixed": {"files": ["media/a.ogg", "media/b.ogg"], "shuffle": true}}, func(file: String) -> RefCounted: return media.sound(MadeUpReader.new(), file))
	music.play("calm")
	await create_timer(0.1).timeout
	check(music.began_before("calm") > 0.05 and music.began_before("mixed") == 0.0, "it says since when it plays")
	music.hear({"m": "music", "music": "mixed", "seed": 3})
	same(music.began_before("calm"), 0.0, "until the story asks for another")


func _screens() -> Node:
	var made := _in_the_tree(_part("screens/screens.gd").new())
	made.heard = door
	made.setup(func(file: String) -> GDScript: return _part("screens/" + file), JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/text/en.json")))
	return made


func _mission() -> Dictionary:
	return {"pack": "p", "scenario": "s", "seat": "first", "alone": true, "people": {}, "data": {"title": "Night", "seats": {"first": {"side": "west"}}, "briefing": [{"say": "Hold the bridge."}], "music": {"calm": {"file": "media/a.ogg", "for": ["briefing"]}}}}


func test_a_whole_mission_asks_once_and_gives_the_radio_back() -> void:
	there.asks = true
	var screens := _screens()
	check(screens.sound_door() != null and screens.sound_door() == screens.sound_door(), "all mods get the same door, so no two sounds have one number")
	screens.begin_scenario(_mission())
	same([there.takes.size(), there.take.state], [1, "asking"], "the radio is asked for once, and nobody answers for the player")
	screens.show({"m": "ready"})
	await create_timer(0.1).timeout
	check(screens._briefing.question != null and screens._briefing.question.visible, "the question stands on the briefing")
	check(there.take.log.any(func(l: Array) -> bool: return l[0] == "play" and l[1] == "calm"), "the music goes through the same hold on the radio")
	screens._briefing.question._yes.pressed.emit()
	same(there.take.state, "yes", "the player says yes")
	screens.end_scenario()
	same([there.takes.size(), there.take.state], [1, "over"], "afterwards the radio is the player's again")


func _click(on: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = on.get_global_rect().get_center()
		event.global_position = event.position
		root.push_input(event, true)
	await process_frame


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func test_enter_begins_after_a_click_on_the_answer() -> void:
	there.asks = true
	root.size = Vector2i(1280, 720)
	var screens := _screens()
	screens.begin_scenario(_mission())
	screens.show({"m": "ready"})
	await create_timer(0.1).timeout
	var page: CanvasLayer = screens._briefing
	var begun := [0]
	page.begun.connect(func() -> void: begun[0] += 1)
	page.question._no.grab_focus()
	await _press(KEY_ENTER)
	same([there.take.state, begun[0], page.question._no.has_focus()], ["no", 0, true], "with the keys one stays at the answer")
	await _click(page.question._yes)
	same([there.take.state, begun[0], page._go.has_focus()], ["yes", 0, true], "a click answers, and Begin is next")
	await _press(KEY_ENTER)
	same(begun[0], 1, "Enter begins the battle")
	screens.end_scenario()


func test_radio_comes_while_the_briefing_is_read() -> void:
	there.asks = true
	door.radio.radio = null
	var screens := _screens()
	screens.begin_scenario(_mission())
	screens.show({"m": "ready"})
	await create_timer(0.1).timeout
	check(not screens._briefing.question.visible, "without Radio there is nothing to choose")
	door.radio.radio = there
	door.radio.came.emit()
	await process_frame
	check(screens._briefing.question.visible and there.take.state == "asking", "it comes, and the player is asked")
	screens._briefing._end(screens._briefing.begun)
	await create_timer(0.6).timeout
	same(there.take.state, "no", "whoever begins without an answer keeps their own radio")
	screens.end_scenario()
	same(there.takes.map(func(t: MadeUpTake) -> String: return t.state), ["over"], "nothing is held afterwards")
