extends SceneTree
## Sounds with a kind: what a kind fills in, how files are cut and evened out, and which of them are played (scenario_box/screens/effects.gd).
## Nothing here says how it sounds. Run: godot --headless --no-header --path . --script dev/tests/effects.gd

const RATE := 22050

var bad := 0
var done := 0
var kinds: Dictionary
var reader_script: GDScript
var clips: GDScript
var media: GDScript


class Heard:
	extends Node
	var played := []
	var ended := []
	func play(message: Dictionary, entry: Dictionary, sounds: Array, with_battle := true) -> void:
		played.append({"message": message, "entry": entry, "sounds": sounds, "with_battle": with_battle})
	func end(message: Dictionary) -> void:
		ended.append(message.get("n", message.get("sound")))
	func move(_message: Dictionary) -> void:
		pass


func check(ok: bool, what: String) -> void:
	done += 1
	if not ok:
		bad += 1
		print("  FAIL: ", what)


func _initialize() -> void:
	reader_script = load("res://scenario_box/format/reader.gd")
	clips = load("res://scenario_box/edit/clips.gd")
	media = load("res://scenario_box/format/media.gd")
	kinds = JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/format/words.json")).sound_kinds.of
	for name in get_method_list().map(func(m): return m.name).filter(func(n): return n.begins_with("test_")):
		var before := bad
		call(name)
		print("ok    " if bad == before else "FAIL  ", name.trim_prefix("test_").replace("_", " "))
	print("%d checks, %d failed" % [done, bad])
	quit(1 if bad > 0 else 0)


## A tone between two silences, as the bytes of a .wav.
func tone(before: float, long: float, after: float, loud: float) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(int((before + long + after) * RATE) * 2)
	for i in int(long * RATE):
		data.encode_s16((int(before * RATE) + i) * 2, int(sin(i * TAU * 440.0 / RATE) * loud * 32000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = data
	var path := "user://tone.wav"
	made.save_to_wav(path)
	return FileAccess.get_file_as_bytes(path)


func levels(bytes: PackedByteArray) -> Dictionary:
	var stream: AudioStream = media.sound_from(bytes)
	var about := {"seconds": stream.get_length()}
	about["levels"] = media.loudness_over_time(stream, clips.STEP, about)
	return about


func new_effects(ear := Vector3.ZERO) -> Array:
	var heard := Heard.new()
	var made: RefCounted = load("res://scenario_box/screens/effects.gd").new()
	made.around = heard
	made.kinds = kinds
	made.ear = func() -> Dictionary: return {"at": ear, "high": 0.0}
	return [made, heard]


func entry(more := {}) -> Dictionary:
	return reader_script.whole_sound({"files": ["a", "b", "c"], "kind": "steps"}.merged(more, true), kinds)


func message(n: int, starts: float, x := 0.0) -> Dictionary:
	return {"m": "sound", "sound": "step", "n": n, "seed": n * 7919, "starts": starts, "loudness": 45, "fade": 0.0, "at": [x, 0], "spot": [x, 0.0, 0.0], "radius": 0.0}


func test_a_kind_fills_in() -> void:
	check(entry() == {"files": ["a", "b", "c"], "kind": "steps", "loudness": kinds.steps.loudness, "reach": kinds.steps.reach, "vary": kinds.steps.vary, "carries": kinds.steps.carries, "one": true}, "all that is left out: %s" % entry())
	check(entry({"loudness": 9, "one": false}).loudness == 9 and entry({"one": false}).one == false, "but never what the maker wrote")
	check(entry({"shuffle": true}).one == false, "all of them, mixed, stay that")
	for odd in [{"file": "a"}, {"file": "a", "kind": "nonsense"}, {"kind": 5}, {"kind": null}, "x", null, 7]:
		check(is_same(reader_script.whole_sound(odd, kinds), odd), "nothing else changes: %s" % [odd])


func test_every_kind_is_whole() -> void:
	for n in kinds:
		var k: Dictionary = kinds[n]
		check(k.loudness >= 1 and k.loudness <= 100 and k.reach >= 10 and k.reach <= 2000 and k.vary >= 0 and k.vary <= 30, "%s fits what an entry may have" % n)
		check(k.at_once >= 1 and k.gap >= 0 and k.level < -6 and k.level > -40, "%s has sensible limits" % n)


func test_cut_and_evened_out() -> void:
	var soft := levels(tone(0.5, 0.3, 1.0, 0.05))
	var loud := levels(tone(0.0, 0.3, 0.0, 0.9))
	var one: Dictionary = clips.standard(soft, soft.seconds, -26.0)
	check(one.from > 0.45 and one.from <= 0.5, "it begins at once: %s" % one)
	check(one.to >= 0.8 and one.to < 0.9, "and ends when it is over")
	var other: Dictionary = clips.standard(loud, loud.seconds, -26.0)
	check(not other.has("from") and not other.has("to"), "without silence nothing is cut: %s" % other)
	var heard := []
	for x in [[soft, one], [loud, other]]:
		var part: Dictionary = clips.within(x[0], x[1].get("from", 0.0), x[1].get("to", x[0].seconds))
		heard.append(clips.average(part.levels) + x[1].get("gain", 0.0))
	check(absf(heard[0] - heard[1]) < 1.5, "both are as loud then: %s" % [heard])
	check(absf(heard[0] + 26.0) < 1.5, "as loud as their kind")
	var loops: Dictionary = clips.standard(soft, soft.seconds, -26.0, true)
	check(not loops.has("from") and not loops.has("to"), "what goes on without a gap keeps its ends")
	for made in [one, other, loops]:
		check(reader_script.clip_from(made, 2.0) == made, "pack.json takes it: %s" % made)
	check(clips.standard(levels(tone(1.0, 0.0, 0.0, 0.0)), 1.0, -20.0).is_empty(), "silence stays silence")
	var click := levels(tone(0.5, 0.01, 0.5, 0.8))
	var short: Dictionary = clips.standard(click, click.seconds, -20.0)
	check(short.to - short.from >= 0.1 and reader_script.clip_from(short, click.seconds) == short, "a click stays long enough to be allowed: %s" % short)


func test_which_files() -> void:
	var some := {"w": {"files": ["a", "b"], "kind": "shot"}, "x": {"file": "b", "kind": "steps"}, "y": {"file": "c", "kind": "engine", "repeat": true}, "z": {"file": "d"}, "odd": 3, "worse": {"kind": "shot"}}
	var out: Dictionary = clips.with_kind(some, kinds)
	check(out.keys() == ["a", "b", "c"], "only those with a kind, each once: %s" % [out.keys()])
	check(out.b.kind == "shot" and out.c.loops and not out.a.loops, "by the first that has it, and what goes on is known")
	check(clips.with_kind(null, kinds).is_empty(), "nothing at all")
	var twice: Dictionary = clips.with_kind({"horn": {"file": "a", "kind": "alarm"}, "siren": {"file": "a", "kind": "alarm", "repeat": true}}, kinds)
	check(twice.a.loops and not twice.a.has("also"), "played once here and without end there, it keeps its ends")
	var all := {"a": {"kind": "alarm", "level": -20.0, "loops": false}}
	clips.both(all, twice)
	clips.both(all, {"a": {"kind": "shot", "level": -16.0, "loops": false}})
	check(all.a.loops and all.a.also and all.a.kind == "alarm", "the same across missions")


func test_never_the_same_twice() -> void:
	var made := new_effects()
	var before = null
	var seen := {}
	var louds := {}
	for i in 40:
		made[0].step(i * 1.0)
		made[0].play(message(i + 1, i * 1.0), entry(), [10, 20, 30], [0.4, 0.4, 0.4])
		var last: Dictionary = made[1].played[-1]
		check(last.sounds.size() == 1 and last.sounds[0] != before, "another one each time")
		check(last.message.loudness <= 45.0 and last.message.loudness >= 45.0 * 0.92 - 0.01, "a little softer now and then: %s" % last.message.loudness)
		check(absf(last.message.speed - 1.0) <= 0.08, "and a little higher or lower: %s" % last.message.speed)
		before = last.sounds[0]
		seen[before] = true
		louds[last.message.loudness] = true
	check(seen.size() == 3 and louds.size() > 20, "all of them have their turn")
	var twin := new_effects()
	for i in 40:
		twin[0].step(i * 1.0)
		twin[0].play(message(i + 1, i * 1.0), entry(), [10, 20, 30], [0.4, 0.4, 0.4])
	check(twin[1].played.map(func(p): return [p.sounds, p.message.loudness]) == made[1].played.map(func(p): return [p.sounds, p.message.loudness]), "and the others in the match hear the same")
	made[0].play(message(99, 40.0), entry(), [null, 20, null], [0.4, 0.4, 0.4])
	check(made[1].played[-1].sounds == [20], "a file that is missing is left out")
	made[1].free()
	twin[1].free()


func test_not_too_many() -> void:
	var made := new_effects()
	made[0].step(5.0)
	var most := int(kinds.steps.at_once)
	for i in most:
		check(made[0].play(message(i + 1, 5.0 + i * 0.1, 20.0 - i), entry(), [10], [3.0]), "there is room for %d" % most)
	check(not made[0].play(message(50, 5.6, 29.0), entry(), [10], [3.0]) and made[1].ended.is_empty(), "one that is softer than all of them stays away")
	check(made[0].play(message(51, 5.6, 1.0), entry(), [10], [3.0]) and made[1].ended == [1], "one that is closer takes the place of the softest: %s" % [made[1].ended])
	made[0].play(message(52, 5.7, 1.0), entry({"kind": "shot"}).merged({"loudness": 100}, true), [10], [3.0])
	check(made[1].played.size() == most + 2, "other kinds have room of their own")
	made[0].step(20.0)
	check(made[0].play(message(53, 20.0, 29.0), entry(), [10], [3.0]), "and later there is room again")
	check(made[0].play(message(54, 1.0, 1.0), entry(), [10], [3.0]) and made[1].played.size() == most + 3, "what was over before isn't played")
	made[1].free()


func test_steady_fire() -> void:
	for vary in [0, 4, 10]:
		var made := new_effects()
		var last := 0.0
		var hole := 0.0
		for i in 100:
			made[0].step(i * 0.1)
			if made[0].play(message(i + 1, i * 0.1, 30.0), entry({"kind": "shot", "vary": vary}), [10, 20], [2.0, 2.0]):
				hole = maxf(hole, i * 0.1 - last)
				last = i * 0.1
		check(hole < 0.25 and last > 9.7, "never silent for long, with %d%%: %.1f s, the last at %.1f" % [vary, hole, last])
		made[1].free()


func test_what_the_story_stops() -> void:
	var made := new_effects()
	var alarm := entry({"kind": "alarm"})
	var most := int(kinds.alarm.at_once)
	var said := func(n: int, more := {}) -> Dictionary: return message(n, made[0]._now).merged({"sound": "a%d" % n, "spot": [n * 10.0, 0.0, 0.0]}, true).merged(more, true)
	for i in most:
		made[0].play(said.call(i + 1), alarm, [10], [60.0])
	check(made[0]._going.size() == most, "all of them are heard")
	made[0].end({"m": "sound_end", "sound": "a1", "at": [5, 5]})
	check(made[0]._going.size() == most, "at another place it goes on")
	made[0].move({"m": "sound_moves", "n": 1, "spot": [300.0, 0.0, 0.0]})
	check(made[0]._going[0].spot.x == 300.0 and made[0]._going[1].spot.x == 20.0, "one goes along with somebody")
	made[0].end({"m": "sound_end", "sound": "a1", "fade": 2.0})
	check(made[0]._going.size() == most - 1 and made[1].ended == ["a1", "a1"], "it makes room, and the player hears of both")
	check(made[0].play(said.call(9, {"loudness": 5}), alarm, [10], [60.0]), "so even a soft one is heard")
	made[0].end({"m": "sound_end", "sound": "", "fade": 0.0})
	check(made[0]._going.is_empty(), "all of them")
	made[1].free()


func test_one_moment() -> void:
	var made := new_effects()
	made[0].play(message(1, 0.0, 5.0), entry(), [10], [0.3])
	check(not made[0].play(message(2, 0.02, 6.0), entry(), [10], [0.3]), "the same at the same spot in the same moment is one")
	check(made[0].play(message(3, 0.02, 12.0), entry(), [10], [0.3]), "but not somewhere else")
	check(made[0].play(message(4, 0.1, 6.0), entry(), [10], [0.3]), "and not a moment later")
	made[1].free()


func test_the_rest_passes_through() -> void:
	var made := new_effects()
	for e in [{"files": ["a", "b"], "shuffle": true}, entry({"repeat": true}), entry({"repeat": 3.0}), {"file": "a", "kind": "nonsense"}]:
		var before: Dictionary = message(7, 1.0)
		made[0].play(before, e, [10, 20], [1.0, 1.0])
		var last: Dictionary = made[1].played[-1]
		check(last.message == before and last.entry == e and last.sounds == [10, 20], "as before: %s" % [e])
	made[0].play(message(8, 1.0), entry(), [10, 20], [1.0, 1.0], false)
	check(made[1].played[-1].sounds == [10, 20] and not made[1].played[-1].with_battle, "in a briefing, too")
	made[0].play(message(9, 1.0), entry({"one": false}), [10, 20], [1.0, 1.0])
	check(made[1].played[-1].sounds == [10, 20], "all in turn stays that")
	made[1].free()


func test_who_hears_it() -> void:
	var folder := "user://a_watch"
	for part in ["media", "scenarios"]:
		DirAccess.make_dir_recursive_absolute(folder.path_join(part))
	FileAccess.open(folder.path_join("media/a.wav"), FileAccess.WRITE).store_buffer(tone(0.0, 0.3, 0.0, 0.5))
	FileAccess.open(folder.path_join("pack.json"), FileAccess.WRITE).store_string(JSON.stringify({"format": 1, "name": "A watch", "scenarios": ["one"]}))
	var s := {"format": 1, "title": "One", "seats": {"one": {"side": "west", "name": "One"}}, "map": {"code": "x"}, "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "places": {"near": {"at": [30, 0], "radius": 10}, "far": {"at": [200, 0], "radius": 10}},
		"groups": {"guards": {"side": "east", "units": ["rifles"], "at": [0, 0]}, "others": {"side": "east", "units": ["rifles"], "at": [900, 0]}},
		"sounds": {"glass": {"file": "media/a.wav", "kind": "breaking"}, "horn": {"file": "media/a.wav", "kind": "alarm", "at": "far", "repeat": true}, "rain": {"file": "media/a.wav"}},
		"events": {"play": {"when": {"after": "0:05"}, "do": [{"sound": "glass", "at": "far"}, {"wait": "0:10"}, {"sound": "glass", "at": "near"}, {"wait": "0:20"}, {"sound": "horn", "at": "near"}, {"wait": "0:20"}, {"stop_sound": "horn"}]},
			"glass": {"when": {"hears": "guards", "sound": "glass"}, "do": []}, "any": {"when": {"hears": "east"}, "do": []}, "others": {"when": {"hears": "others"}, "do": []}, "rain": {"when": {"hears": "guards", "sound": "rain"}, "do": []}}}
	FileAccess.open(folder.path_join("scenarios/one.json"), FileAccess.WRITE).store_string(JSON.stringify(s))
	var reader: RefCounted = reader_script.new()
	reader.words_list = reader.read_words("res://scenario_box/format/words.json")
	reader.open(folder)
	var checker: RefCounted = load("res://scenario_box/format/checker.gd").new()
	checker.setup(reader, func(path): return load("res://scenario_box/" + path))
	checker.check()
	check(reader.found.filter(func(f): return str(f.where).ends_with(".when")).map(func(f): return [f.level, f.where]) == [["warning", "events.rain.when"]], "only what carries nowhere is named: %s" % [reader.found])
	var dry: RefCounted = load("res://scenario_box/story/dry_run.gd").new()
	var plan := {"scenario": "one", "seed": 1, "minutes": 2}
	dry.begin(load("res://scenario_box/story/engine.gd").new(), reader.for_play("one", "", dry.before(plan)), plan, reader.words_list, reader.words)
	var first := {}
	var heard := []
	while dry.t < 90.0:
		dry.step()
		for n in s.events:
			if not first.has(n) and dry.engine._m.events[n].runs > 0:
				first[n] = dry.t
		heard.append(dry.engine.noises().size())
	check(first.get("glass", 0.0) >= 15.0 and first.get("glass", 0.0) < 16.5, "glass close by, not far away: %s" % first)
	check(first.has("any") and not first.has("others") and not first.has("rain"), "a side hears what one of its groups hears")
	check(heard.max() == 1 and heard[-1] == 0, "nothing is left after it has ended")


func test_none_takes_the_room_of_another() -> void:
	var engine: Object = load("res://scenario_box/story/engine.gd").new()
	engine.s = {"sounds": {"siren": {"repeat": true, "carries": 120.0}, "gun": {"carries": 60.0}, "glass": {"carries": 25.0}}}
	engine._m = {"t": 100.0, "sounds": [{"sound": "siren", "place": "town", "starts": 1.0}, {"sound": "glass", "at": [5, 5], "starts": 97.5}]}
	for i in 40:
		engine._m.sounds.append({"sound": "gun", "place": "hill", "starts": 98.0 + i * 0.04})
	check(engine.noises().map(func(x): return x.sound) == ["gun", "glass", "siren"], "a volley from one place is one: %s" % [engine.noises()])
	for i in 40:
		engine._m.sounds.append({"sound": "gun", "at": [i, 0], "starts": 99.0})
	var now: Array = engine.noises()
	check(now.size() == engine.MOST_NOISES + 2 and now.any(func(x): return x.sound == "siren") and now.any(func(x): return x.sound == "glass") and now[0].at == [39, 0], "and from many places the newest: %d" % now.size())


func test_near_enough_in_the_battle() -> void:
	var watch: Object = load("res://scenario_box/game/watch.gd").new()
	var man := OurMan.new()
	root.add_child(man)
	var one := {"sound": "glass", "at": Vector3(24, 9, 0), "far": 25.0}
	watch.field = OurField.new()
	watch.noises = func(): return [one]
	watch.groups = {"guards": {"side": "east", "men": [man], "vehicles": []}}
	var ask := func(who: String, sound := "") -> bool:
		watch._clock += 1.0
		return watch._hears(who, sound)
	check(ask.call("guards") and ask.call("east", "glass"), "24 of 25 metres, whatever the height")
	check(not ask.call("guards", "horn") and not ask.call("west"), "another sound, and the other side")
	one.at = Vector3(26, 0, 0)
	check(not ask.call("guards"), "26 metres are too far")
	one.at = Vector3.ZERO
	man.dead = true
	check(not ask.call("guards"), "the dead hear nothing")
	watch.groups.guards.vehicles = [OurMan.new(), OurMan.new()]
	check(ask.call("guards"), "a crew does")
	watch.field.crews = 0
	check(not ask.call("guards"), "an empty vehicle doesn't")
	watch.groups.guards.vehicles.map(func(v): v.free())
	watch.groups.guards.vehicles = []
	man.dead = false
	watch.noises = Callable()
	check(not ask.call("guards"), "without sounds")
	man.free()
	if not watch is RefCounted: watch.free()


class OurMan extends Node3D:
	var dead := false


class OurField extends RefCounted:
	func able(units: Array) -> Array: return units.filter(func(u): return not u.dead)
	var crews := 2
	func crew_of(_v) -> int: return crews


func test_a_mission() -> void:
	var folder := "user://a_pack"
	DirAccess.make_dir_recursive_absolute(folder.path_join("media"))
	DirAccess.make_dir_recursive_absolute(folder.path_join("scenarios"))
	for i in 2:
		FileAccess.open(folder.path_join("media/step_%d.wav" % i), FileAccess.WRITE).store_buffer(tone(0.3, 0.2, 0.3, 0.1))
	var words := {"format": 1}
	FileAccess.open(folder.path_join("pack.json"), FileAccess.WRITE).store_string(JSON.stringify({"format": 1, "name": "A pack", "scenarios": ["one"]}))
	var s := {"title": "One", "map": {"code": "x"}, "sounds": {"walk": {"files": ["media/step_0.wav", "media/step_1.wav"], "kind": "steps", "vary": 12}, "bad": {"file": "media/step_0.wav", "kind": "stepz"}, "odd": {"file": "media/step_0.wav", "kind": "steps", "vary": 80}, "lost": {"file": "media/step_0.wav", "vary": 3}}}
	FileAccess.open(folder.path_join("scenarios/one.json"), FileAccess.WRITE).store_string(JSON.stringify(s))
	var reader: RefCounted = reader_script.new()
	reader.words_list = reader.read_words("res://scenario_box/format/words.json")
	check(reader.open(folder), "it can be read")
	var checker: RefCounted = load("res://scenario_box/format/checker.gd").new()
	checker.setup(reader, func(path): return load("res://scenario_box/" + path))
	checker.check()
	var about := {}
	for f in reader.found:
		if str(f.where).begins_with("sounds."):
			about[str(f.where)] = f.level
	check(about.get("sounds.bad.kind") == "error", "an unknown kind is a mistake: %s" % [about])
	check(about.get("sounds.odd.vary") == "error" and about.get("sounds.lost.vary") == "warning", "so is a number out of range")
	check(not about.keys().any(func(at): return at.begins_with("sounds.walk.")), "a good one has none: %s" % [about])
	var play: Dictionary = reader.for_play("one")
	check(play.sounds.walk.loudness == kinds.steps.loudness and play.sounds.walk.vary == 12 and play.sounds.walk.one, "the battle gets it whole")
	check(not reader.scenarios.one.sounds.walk.has("loudness"), "and the maker's own stays as it is")
	for x in [["own", {"a": {"side": "west"}}, "seats.a", "warning"], ["own", {"a": {"side": "west", "person": "ann"}}, "seats.a", null], ["ann", {}, "hear_from", "error"], [["own"], {}, "hear_from", "error"], ["camera", {"a": {}}, "hear_from", null]]:
		s["hear_from"] = x[0]
		s["seats"] = x[1]
		FileAccess.open(folder.path_join("scenarios/one.json"), FileAccess.WRITE).store_string(JSON.stringify(s))
		reader.open(folder)
		checker.check()
		var got: Array = reader.found.filter(func(f): return str(f.where) == x[2] and (x[2] == "hear_from" or str(f.what if f.has("what") else f).contains("camera"))).map(func(f): return f.level)
		check(got == ([] if x[3] == null else [x[3]]), "who hears: %s %s" % [x, got])
