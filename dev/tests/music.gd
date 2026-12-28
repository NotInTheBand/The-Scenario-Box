extends SceneTree
## Tries the music queue (screens/music_queue.gd) by numbers alone, and music.gd with sound.gd on a computer without loudspeakers.
##   godot --headless --no-header --path . --script dev/tests/music.gd

const HOME := "res://scenario_box/screens/"
const LONG := {"a": 10.0, "b": 20.0, "c": 30.0, "d": 8.0, "horn": 4.0, "short": 0.001}

var checks := 0
var failed := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for m in get_method_list().map(func(x): return x.name).filter(func(n): return n.begins_with("test_")):
		var before := failed
		await call(m)
		print("%s  %s" % ["ok  " if failed == before else "FAIL", m.trim_prefix("test_").replace("_", " ")])
	await wait(0.2)                   # the sound goes on in a thread of its own
	print("%d checks, %d failed" % [checks, failed])
	quit(1 if failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("  FAIL: ", what)


func same(is_: Variant, should: Variant, what: String) -> void:
	check(is_ == should, "%s\n    is:     %s\n    should: %s" % [what, is_, should])


func queue(music: Dictionary) -> RefCounted:
	var q: RefCounted = load(HOME + "music_queue.gd").new()
	q.all = music
	q.length = func(file: String) -> float: return LONG.get(file, 0.0)
	return q


## What plays when, up to `end`: [[seconds, file], ...], in steps like those of a picture.
func heard(q: RefCounted, end: float, step := 0.02) -> Array:
	var out := []
	var t := 0.0
	var last: Variant = null
	while t < end:
		var file: String = "" if q.is_silent() else q.now.file
		var tag := [file, q.now.get("i", 0), q.now.get("round", 0)]
		if tag != last:
			out.append([roundi(t), file])
			last = tag
		q.pass_by(step)
		t += step
	return out


func test_one_after_the_other() -> void:
	var q := queue({"m": {"files": ["a", "b", "c"]}})
	q.play("m")
	same(heard(q, 75), [[0, "a"], [10, "b"], [30, "c"], [60, "a"], [70, "b"]], "in order, and from the start again")
	q = queue({"m": {"files": ["a", "b"], "once": true}})
	q.play("m")
	same(heard(q, 60), [[0, "a"], [10, "b"], [30, ""]], "once, then silence")
	q = queue({"m": {"files": ["a", "b"], "fade": "0:02"}})
	q.play("m")
	same(heard(q, 40), [[0, "a"], [8, "b"], [26, "a"], [34, "b"]], "each goes over into the next")
	q = queue({"m": {"files": ["a", "b"], "pause": "0:05"}})
	q.play("m")
	same(heard(q, 45), [[0, "a"], [10, ""], [15, "b"], [35, ""], [40, "a"]], "with silence between two")
	q = queue({"m": {"file": "a"}})
	q.play("m")
	check(q.turns_round(), "one file goes round by itself")
	q.pass_by(25.0)
	check(absf(q.now.at - 5.0) < 0.01, "and one knows where it is")


func test_mixed() -> void:
	var files := ["a", "b", "c", "d"]
	for number in 40:
		var q := queue({"m": {"files": files, "shuffle": true}})
		q.play("m", number)
		var order := []
		for i in 40:
			order.append(q.now.file)
			q.next()
		for i in 39:
			check(order[i] != order[i + 1], "never the same twice running")
		for round_ in 10:
			var one := order.slice(round_ * 4, round_ * 4 + 4)
			one.sort()
			same(one, files, "each once in a round")
		var other := queue({"m": {"files": files, "shuffle": true}})
		other.play("m", number)
		var second := []
		for i in 40:
			second.append(other.now.file)
			other.next()
		same(second, order, "the same number gives the same order")


func test_what_waits() -> void:
	var all := {"m": {"files": ["a", "b"]}, "n": {"file": "c"}, "o": {"file": "d"}}
	var q := queue(all)
	q.play("m")
	q.pass_by(4.0)
	check(not q.play("n", 0, 0.0, true) and not q.play("o", 0, 0.0, true) and q.now.file == "a", "it waits")
	same(q.waiting(), ["n", "o"], "one behind the other")
	same(heard(q, 60), [[0, "a"], [6, "c"], [36, "d"]], "each begins at the end of a track")
	q = queue(all)
	check(q.play("n", 0, 0.0, true) and q.now.file == "c", "in silence it begins at once")
	check(not q.play("", 0, 0.0, true), "silence can wait, too")
	same(heard(q, 40), [[0, "c"], [30, ""]], "and comes at the end")
	q = queue(all)
	q.play("m")
	q.play("n", 0, 0.0, true)
	q.next()
	same(q.now.file, "c", "the next track is what waits")
	q.play("m")
	q.play("n", 0, 0.0, true)
	q.play("o")
	same([q.now.file, q.waiting()], ["d", []], "another music at once ends the waiting")


func test_back_again() -> void:
	var all := {"m": {"files": ["a", "b"]}, "one": {"file": "c"}, "horn": {"file": "horn"}, "n": {"file": "d"}, "gone": {"file": "nowhere"}}
	var q := queue(all)
	q.play("m")
	q.pass_by(6.0)
	check(q.play("horn", 0, 0.0, false, true) and q.now.file == "horn", "something short")
	q.pass_by(3.5)
	same([q.now.file, snappedf(q.now.at, 0.1)], ["a", 6.5], "then on where it was, a second before the short one ends")
	q.play("horn", 0, 0.0, false, true)
	q.play("n", 0, 0.0, true)
	same(heard(q, 10), [[0, "horn"], [4, "d"]], "unless something else waits behind it")
	q = queue(all)
	q.play("m")
	q.play("horn", 0, 0.0, true, true)
	same(heard(q, 20), [[0, "a"], [10, "horn"], [13, "b"]], "after a track, then the next one")
	q = queue(all)
	q.play("m")
	q.pass_by(3.0)
	q.play("horn", 0, 2.0, false, true)
	q.play("m")
	same([q.now.file, q.now.at], ["a", 5.0], "what gets softer for two seconds goes on after them")
	q = queue(all)
	q.play("horn", 0, 0.0, false, true)
	same(heard(q, 10), [[0, "horn"], [4, ""]], "from silence back to silence")
	q.play("one")
	q.pass_by(5.0)
	q.play("horn", 0, 0.0, false, true)
	q.play("horn", 0, 0.0, false, true)
	q.pass_by(3.5)
	same([q.now.file, snappedf(q.now.at, 0.1)], ["c", 5.5], "twice running, it still leads back")
	check(not q.play("gone", 0, 0.0, false, true) and q.now.file == "c", "a missing file changes nothing")
	q.play("horn", 0, 0.0, false, true)
	q.play("one")
	same([q.now.file, snappedf(q.now.at, 0.1)], ["c", 5.5], "asked for what comes after it: there it is")


func test_what_is_missing() -> void:
	var q := queue({"m": {"files": ["a", "nowhere", "b", "short"]}, "n": {"files": ["nowhere"]}, "o": {}, "p": 7, "q": {"files": [1, {}, null]}, "s": {"files": ["a", "nowhere", "b", "c", "d"], "shuffle": true}, "t": {"files": ["a", "b"], "fade": 7, "pause": "x:y", "loudness": "loud", "shuffle": "yes"}})
	q.play("m")
	same(heard(q, 35), [[0, "a"], [10, "b"], [30, "a"]], "is left out")
	for n in ["n", "o", "p", "q", "nothing"]:
		q.play("m")
		check(q.play(n) and q.now.is_empty(), "nothing to hear in %s is silence" % n)
		check(not q.pass_by(100.0) and not q.next(), "and stays so")
	q.play("t")
	same(q.now.loudness, 100.0, "wrong values count as left out")
	var rest := queue(q.all)
	var whole := queue(q.all)
	whole.length = func(_file: String) -> float: return 5.0
	rest.play("s", 9)
	whole.play("s", 9)
	var order := func(one: RefCounted) -> Array: return one.now.order.map(func(i: int) -> String: return one.now.files[i])
	same(order.call(rest), order.call(whole).filter(func(f: String) -> bool: return f != "nowhere"), "whoever lacks a file hears the others in the same order")


## Whoever goes through it at once is where somebody is who heard all of it.
func test_to_the_change() -> void:
	var q := queue({"m": {"files": ["a", "b", "d"], "fade": "0:02"}, "p": {"files": ["a", "b"], "pause": "0:05"}})
	q.to_the_change(1, 4.0)
	check(q.now.is_empty(), "in silence there is none")
	q.play("m")
	q.to_the_change(1, 4.0)
	same([q.now.file, q.now.at], ["b", 14.0], "a few seconds before it goes over")
	same(heard(q, 5), [[0, "b"], [4, "d"]], "then comes the next")
	q.to_the_change(9, 40.0)
	same([q.now.file, q.now.at], ["d", 0.0], "never outside")
	q.play("p")
	q.to_the_change(0, 4.0)
	same(heard(q, 10), [[0, "a"], [4, ""], [9, "b"]], "also with a pause")


## The maker changes what they are listening to.
func test_changed_while_it_plays() -> void:
	var q := queue({"m": {"files": ["a", "b", "d"]}})
	q.play("m")
	q.next()
	q.pass_by(3.0)
	check(not q.changed({"files": ["a", "b", "d"], "loudness": 40}), "nothing else plays with another loudness")
	check(not q.changed({"files": ["b", "a", "d"]}), "nor in another order")
	same([q.now.file, q.now.at, q.now.i], ["b", 3.0, 0], "the track goes on where it is")
	q.next()
	same(q.now.file, "a", "and the next is the one that stands behind it now")
	check(q.changed({"files": ["b", "d"]}), "taken out, it ends")
	same([q.now.file, q.now.at], ["d", 0.0], "and the one in its place begins")
	check(q.changed({"files": ["b"]}) and q.now.file == "b", "the last one, too")
	check(q.changed({"files": ["nowhere"]}) and q.now.is_empty(), "with nothing left it is silent")
	check(not q.changed({"files": ["a"]}), "and stays silent")
	q = queue({"m": {"files": ["a", "b"], "pause": "0:05"}})
	q.play("m")
	q.pass_by(q.now.long + 1.0)
	check(q.now.rests > 0.0 and q.changed({"files": ["a", "b"]}) and not q.is_silent(), "without its pause the next one begins")
	q = queue({"m": {"files": ["a", "b", "a"]}})
	q.play("m")
	q.next()
	q.next()
	q.changed({"files": ["a", "b", "a", "d"]})
	same(q.now.i, 2, "a file that is there twice keeps its place")


func test_the_same_file_goes_on() -> void:
	var q := queue({"m": {"files": ["a", "b"]}, "n": {"file": "a"}, "o": {"files": ["b", "a"]}})
	q.play("m")
	q.pass_by(4.0)
	q.play("n")
	same([q.now.name, q.now.at], ["n", 4.0], "another entry with the same file goes on in it")
	q.play("o", 0, 0.0, true)
	q.pass_by(26.0)
	same([q.now.name, q.now.file, snappedf(q.now.at, 0.01)], ["o", "a", 0.0], "what waited begins at the front")


func test_begins_with_its_turn() -> void:
	var q := queue({"m": {"files": ["a", "missing", "c"]}, "n": {"file": "d"}, "mixed": {"files": ["a", "b", "c"], "shuffle": true}})
	for x in [[0, "a"], [1, "c"], [2, "c"], [3, "a"], [7, "c"]]:
		q.play("")
		q.play("m", 0, 0.0, false, false, x[0])
		same(q.now.file, x[1], "turn %d" % x[0])
	q.play("n", 0, 0.0, false, false, 5)
	same(q.now.file, "d", "a single file has only one beginning")
	q.play("mixed", 7)
	var first: String = q.now.file
	q.play("")
	q.play("mixed", 7, 0.0, false, false, 2)
	same(q.now.file, first, "what is mixed goes by its seed")


func test_late_is_the_same() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var all := {"m": {"files": ["a", "b", "c", "d"], "shuffle": true, "fade": "0:02"}, "n": {"files": ["b", "d"], "pause": "0:03"}, "o": {"file": "c"}, "horn": {"file": "horn", "once": true}}
	for i in 200:
		var slow := queue(all)
		var quick := queue(all)
		for k in 6:
			var name: String = ["m", "n", "o", "horn", ""][dice.randi() % 5]
			var how := dice.randi() % 5
			for q in [slow, quick]:
				if how == 4:
					q.next()
				else:
					q.play(name, i, 1.0, how == 1 or how == 3, how >= 2, k)
			var seconds := dice.randf_range(0.0, 80.0)
			quick.pass_by(seconds)
			for part in 100:
				slow.pass_by(seconds / 100.0)
		var where := func(q: RefCounted) -> Array: return [] if q.now.is_empty() else [q.now.name, q.now.file, q.now.i, q.now.round, snappedf(q.now.at, 0.1), snappedf(q.now.rests, 0.1)]
		var x: Array = where.call(slow)
		var y: Array = where.call(quick)
		check(x.size() == y.size() and (x.is_empty() or x.slice(0, 4) == y.slice(0, 4) and absf(x[4] - y[4]) < 0.25 and absf(x[5] - y[5]) < 0.25), "run %d: %s and %s" % [i, x, y])
	var long := queue({"m": {"files": ["d", "horn"]}})
	long.play("m")
	var before := Time.get_ticks_msec()
	long.pass_by(360000.0)
	check(Time.get_ticks_msec() - before < 500, "a hundred hours take no time: %d ms" % (Time.get_ticks_msec() - before))


# --- With sound.gd -------------------------------------------------------------------------------

func tone(seconds: float) -> AudioStreamWAV:
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_8_BITS
	out.mix_rate = 8000
	var bytes := PackedByteArray()
	bytes.resize(int(8000 * seconds))
	out.data = bytes
	return out


func wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func until(what: Callable, most := 3.0) -> bool:
	var end := Time.get_ticks_msec() + most * 1000.0
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await process_frame
	return false


func player(music: Dictionary, sounds: Dictionary) -> Array:
	var sound: Node = load(HOME + "sound.gd").new()
	root.add_child(sound)
	var leads: Node = load(HOME + "music.gd").new()
	leads.queue = load(HOME + "music_queue.gd").new()
	leads.sound = sound
	root.add_child(leads)
	leads.begin(music, func(file: Variant) -> AudioStream: return sounds.get(file))
	return [leads, sound]


func test_played() -> void:
	var before := AudioServer.bus_count
	var sounds := {"a": tone(0.5), "b": tone(0.6), "c": tone(30.0), "horn": tone(0.4)}
	var p := player({"m": {"files": ["a", "b"], "loudness": 50}, "one": {"file": "c"}, "other": {"file": "c", "loudness": 30}, "horn": {"file": "horn"}}, sounds)
	var leads: Node = p[0]
	var sound: Node = p[1]
	leads.hear({"m": "music", "music": "m", "fade": 0.0})
	same([sound.music_now(), sound._music.volume_linear], ["a", 0.5], "the first begins, as loud as it should be")
	check(sound._music.stream == sounds.a, "a song isn't copied for it, that takes too long")
	sound.say_line(sounds.a, "near", 0.0, false)
	check(sound._voice.stream != sounds.a, "whoever says the same recording gets a copy, so music may turn round")
	sound.stop_line()
	check(await until(func() -> bool: return sound.music_now() == "b"), "the second follows")
	check(await until(func() -> bool: return sound.music_now() == "a"), "and the first again")
	leads.hear({"m": "music", "music": "one", "fade": 0.1, "after": true})
	same(sound.music_now(), "a", "what waits is not heard yet")
	check(await until(func() -> bool: return sound.music_now() == "c") and sound._music.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "then it is, and turns round by itself")
	await wait(0.5)
	var long_one: AudioStreamPlayer = sound._music
	leads.hear({"m": "music", "music": "horn", "fade": 0.0, "back": true})
	same([sound.music_now(), sound._music.stream.loop_mode], ["horn", AudioStreamWAV.LOOP_DISABLED], "a horn")
	check(await until(func() -> bool: return sound.music_now() == "c") and sound.music_at() > 0.3, "and on where it was: %s" % sound.music_at())
	check(sound._music == long_one and not long_one.stream_paused, "it only stood still, so nothing had to be looked for in the file")
	leads.hear({"m": "music", "music": "horn", "fade": 0.1, "back": true})
	await wait(0.2)
	check(long_one.stream_paused and sound.music_now() == "horn", "it stands still once it is silent")
	leads.hear({"m": "music", "music": "a", "fade": 0.0})
	check(long_one.is_queued_for_deletion() and sound._rests == null, "and goes if something else comes instead")
	leads.hear({"m": "music", "music": "one", "fade": 0.0})
	await wait(0.7)
	leads.hear({"m": "music", "music": "other", "fade": 0.0})
	check(sound.music_now() == "c" and sound.music_at() > 0.3 and absf(sound._music.volume_linear - 0.3) < 0.01, "the same file under another name goes on, with its loudness")
	leads.hear({"m": "music_loudness", "loudness": 40, "fade": 0.1})
	check(await until(func() -> bool: return absf(sound._level - 0.4) < 0.001), "all of it softer")
	check(absf(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index("ScenarioBoxMusic")) - 0.7 * 0.4) < 0.01, "on top of the player's own")
	leads.hear({"m": "next_track", "fade": 0.0})
	check(sound.music_now() == "c" and sound.music_at() < 0.3, "the next track of one file is that file from the start")
	leads.play("", 0.0)
	leads.hear({"m": "music", "music": "one", "fade": 0.6})
	check(await until(func() -> bool: return sound.music_loudness_now() > 38.0), "it fades in")
	leads.changed({"file": "c", "loudness": 40})
	await wait(0.8)
	check(absf(sound.music_loudness_now() - 40.0) < 0.5, "a loudness set in the middle of that stays: %s" % sound.music_loudness_now())
	leads.changed({"file": "horn"})
	check(sound.music_now() == "horn", "another file in its place is heard at once")
	leads.play("", 0.0)
	check(sound.music_now() == "" and sound._level_to == 1.0, "silence")
	leads.hear({"m": "music", "music": "nothing", "fade": 0.0})
	leads.hear({"m": "next_track"})
	leads.hear({"m": "music", "music": null, "fade": NAN, "seed": INF})
	leads.hear({"m": "music_loudness", "loudness": "x", "fade": -3})
	check(sound.music_now() == "", "strange messages change nothing")
	sound.let_go()
	same(AudioServer.bus_count, before, "nothing of it stays")
	leads.free()
	sound.free()


## "clips" in pack.json can cut the silence off a file and even its loudness out.
func test_cut_and_evened_out() -> void:
	var cut := tone(1.0)
	cut.set_meta("from", 0.2)
	cut.set_meta("to", 0.7)
	cut.set_meta("gain", 6.0)
	var p := player({"m": {"files": ["a", "b"]}, "one": {"file": "a", "loudness": 50}}, {"a": cut, "b": tone(5.0)})
	var leads: Node = p[0]
	var sound: Node = p[1]
	leads.hear({"m": "music", "music": "m", "fade": 0.0})
	check(absf(leads.now().long - 0.5) < 0.01, "only what is heard counts: %s" % leads.now().long)
	check(sound._music.get_playback_position() >= 0.19 and sound.music_at() < 0.1, "it begins behind the silence")
	check(absf(sound._music.volume_linear - db_to_linear(6.0)) < 0.01 and absf(sound.music_loudness_now() - 100.0) < 0.5, "louder, as its entry says")
	var from := Time.get_ticks_msec()
	check(await until(func() -> bool: return sound.music_now() == "b") and Time.get_ticks_msec() - from < 800, "and the next comes before the silence at its end")
	leads.hear({"m": "music", "music": "one", "fade": 0.0})
	sound.music_loudness(40.0, 0.0)
	check(absf(sound._music.volume_linear - 0.4 * db_to_linear(6.0)) < 0.01, "another loudness keeps what evens it out")
	var mine: AudioStreamPlayer = sound._music
	var latest := 0.0
	for i in 80:
		await wait(0.02)
		latest = maxf(latest, mine.get_playback_position() if is_instance_valid(mine) else 9.0)
	check(sound._music == mine and latest < 0.76, "alone it goes round without its silence: %s" % latest)
	leads.free()
	sound.free()


func test_coming_in_late() -> void:
	var sounds := {"a": tone(10.0), "b": tone(20.0), "c": tone(30.0), "horn": tone(4.0)}
	var music := {"m": {"files": ["a", "b"]}, "one": {"file": "c"}, "horn": {"file": "horn"}}
	var cases := [
		[[{"m": "music", "music": "m", "gone": 15.0}], "b", 5.0],
		[[{"m": "music", "music": "one", "gone": 65.0}], "c", 5.0],
		[[{"m": "music", "music": "m", "gone": 15.0}, {"m": "next_track", "gone": 12.0}], "b", 12.0],
		[[{"m": "music", "music": "one", "gone": 20.0}, {"m": "music", "music": "horn", "back": true, "gone": 2.0}], "horn", 2.0],
		[[{"m": "music", "music": "one", "gone": 20.0}, {"m": "music", "music": "horn", "back": true, "gone": 10.0}], "c", 19.0],      # it was heard for two more seconds while it got softer
		[[{"m": "music", "music": "m", "gone": 20.0}, {"m": "music", "music": "one", "after": true, "fade": 0.0, "gone": 18.0}], "c", 10.0],
		[[{"m": "music", "music": "m", "gone": 28.0}, {"m": "music", "music": "one", "after": true, "fade": 4.0, "gone": 16.0}, {"m": "music_loudness", "loudness": 40.0, "fade": 50.0, "gone": 1.0}], "c", 2.0],
		[[{"m": "music", "music": "m", "gone": 20.0}, {"m": "music", "music": "", "gone": 1.0}], "", -1.0]]
	for x in cases:
		var p := player(music, sounds)
		for message in x[0]:
			p[0].hear(message)
		await process_frame
		await process_frame
		check(p[1].music_now() == x[1] and absf(p[1].music_at() - x[2]) < 1.1, "%s: %s at %s" % [x, p[1].music_now(), p[1].music_at()])
		if x[1] == "b":
			var player_: AudioStreamPlayer = p[1]._music
			for message in x[0]:
				p[0].hear(message.merged({"gone": message.gone + 0.1}, true))
			await process_frame
			await process_frame
			check(p[1]._music == player_, "the same picture once more changes nothing that is heard")
		p[0].free()
		p[1].free()
