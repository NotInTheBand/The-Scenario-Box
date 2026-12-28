extends SceneTree
## Sounds of the surroundings (scenario_box/screens/around.gd): which file plays when, from where, and that everybody hears the same.
## Nothing here says how it sounds. Run: godot --headless --no-header --path . --script dev/tests/around.gd

var bad := 0
var done := 0
var around: GDScript


func check(ok: bool, what: String) -> void:
	done += 1
	if not ok:
		bad += 1
		print("  FAIL: ", what)


func _initialize() -> void:
	around = load("res://scenario_box/screens/around.gd")
	await process_frame
	for name in get_method_list().map(func(m): return m.name).filter(func(n): return n.begins_with("test_")):
		var before := bad
		await call(name)
		print("ok    " if bad == before else "FAIL  ", name.trim_prefix("test_").replace("_", " "))
	print("%d checks, %d failed" % [done, bad])
	quit(1 if bad > 0 else 0)


func sound(seconds: float) -> AudioStreamWAV:
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_8_BITS
	made.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(int(seconds * 8000))
	made.data = data
	return made


func new_around() -> Node:
	var made: Node = around.new()
	root.add_child(made)
	made.set_process(false)          # the tests make the frames themselves
	return made


## Lets the battle go on from `from` to `to`. `each` is asked after every frame.
func run(a: Node, from: float, to: float, each := Callable(), beat := 0.05) -> void:
	var t := from
	while t < to - 0.0001:
		t = minf(t + beat, to)
		a.step(t)
		a._process(beat)
		if each.is_valid():
			each.call(t)


func message(more := {}) -> Dictionary:
	return {"m": "sound", "sound": "storm", "n": 1, "seed": 77, "starts": 1.0, "loudness": 100, "fade": 0.0}.merged(more, true)


## What begins when: [[time, which file], ...].
func diary(entry: Dictionary, streams: Array, from: float, to: float, more := {}) -> Array:
	var a := new_around()
	a.step(from)
	a.play(message(more), entry, streams)
	var out := []
	run(a, from, to, func(_t):
		for e in a._all:
			var now := [snappedf(e.begins, 0.001), streams.find(e.stream)]
			if e.stream != null and (out.is_empty() or out[-1] != now):
				out.append(now))
	a.free()
	return out


func test_a_queue() -> void:
	var three := [sound(1.0), sound(2.0), sound(0.5)]
	check(diary({"files": []}, three, 0, 10) == [[1.0, 0], [2.0, 1], [4.0, 2]], "one after the other, and once: %s" % [diary({}, three, 0, 10)])
	check(diary({"repeat": 2.0, "pause": "0:01"}, three, 0, 30) == [[1.0, 0], [3.0, 1], [6.0, 2], [7.5, 0], [9.5, 1], [12.5, 2]], "twice, with silence between: %s" % [diary({"repeat": 2.0, "pause": "0:01"}, three, 0, 30)])
	check(diary({"repeat": true}, [three[0]], 0, 5) == [[1.0, -1]] or diary({"repeat": true}, [three[0]], 0, 5)[0][0] == 1.0, "one without end begins once")


func test_everybody_hears_the_same() -> void:
	var four := [sound(1.0), sound(2.0), sound(0.5), sound(3.0)]
	for entry in [{"repeat": true, "shuffle": true, "pause": "0:02", "pause_up_to": "0:09"}, {"repeat": true, "one": true, "pause_up_to": "0:04"}, {"repeat": true, "shuffle": true}]:
		var first := diary(entry, four, 0, 300)
		check(first == diary(entry, four, 0, 300, {}), "the same once more")
		var late := diary(entry, four, 200, 300)
		check(late.size() > 5 and first.slice(-late.size()) == late, "who comes later hears what the others hear: %s" % [entry])
		check(first != diary(entry, four, 0, 300, {"seed": 78}), "another time it is different")
		for i in range(1, first.size()):
			if first[i][1] == first[i - 1][1]:
				check(false, "twice the same in a row: %s" % [entry])
				break
	var all := diary({"repeat": true, "shuffle": true}, four, 0, 27).slice(0, 4).map(func(x): return x[1])
	all.sort()
	check(all == [0, 1, 2, 3], "a round has each once: %s" % [all])
	var picked := {}
	for seed_ in 40:
		var one := diary({"one": true}, four, 0, 6, {"seed": seed_})
		check(one.size() == 1, "only one of them")
		picked[one[0][1]] = true
	check(picked.size() == 4, "but any")


func test_it_plays() -> void:
	var a := new_around()
	a.bus = "Master"
	a.step(0.0)
	a.play(message(), {}, [sound(2.0)])
	run(a, 0.0, 0.9)
	check(a.heard().is_empty() and a.names() == ["storm"], "nothing before its time")
	run(a, 0.9, 1.2)
	check(a.heard() == ["storm"] and a._all[0].player.playing, "then it is heard")
	for i in 12:
		a._process(0.05)
	check(a._all[0].player.stream_paused, "it waits when the battle stands still")
	run(a, 1.2, 1.3)
	check(not a._all[0].player.stream_paused, "and goes on with it")
	run(a, 1.3, 3.5)
	check(a.names().is_empty(), "and is over at its end")
	a.play(message({"starts": 0.0, "n": 2}), {}, [sound(2.0)])
	run(a, 3.5, 4.0)
	check(a.heard().is_empty() and a.names().is_empty(), "what is over isn't played for whoever comes later")
	a.free()


func test_clips() -> void:
	var a := new_around()
	var one := sound(3.0)
	one.set_meta("from", 1.0)
	one.set_meta("to", 2.0)
	one.set_meta("gain", -6.0)
	a.step(1.0)
	a.play(message(), {"repeat": true}, [one])
	run(a, 1.0, 1.1)
	check(absf(a._all[0].player.volume_linear - 0.501) < 0.01, "a clip is as loud as pack.json says: %s" % a._all[0].player.volume_linear)
	check(a._all[0].player.get_playback_position() >= 1.0, "and begins where it says")
	run(a, 1.1, 2.5)
	check(is_equal_approx(a._all[0].begins, 2.0), "and is over there, too: %s" % a._all[0].begins)
	a.free()
	await process_frame


func test_louder_and_softer() -> void:
	var a := new_around()
	a.step(1.0)
	a.play(message({"loudness": 50, "fade": 2.0}), {"repeat": true}, [sound(1.0)])
	run(a, 1.0, 2.0)
	check(absf(a._all[0].loud - 0.25) < 0.03, "it comes slowly: %s" % a._all[0].loud)
	run(a, 2.0, 4.0)
	check(is_equal_approx(a._all[0].loud, 0.5), "as loud as it should be")
	var player: Node = a._all[0].player
	a.play(message({"loudness": 100, "fade": 1.0}), {"repeat": true}, [sound(1.0)])
	run(a, 4.0, 4.5)
	check(a._all.size() == 1 and a._all[0].player == player and absf(a._all[0].loud - 0.75) < 0.05, "the running one gets louder")
	a.end({"sound": "storm", "fade": 1.0})
	check(a.names().is_empty() and a.heard() == ["storm"], "it goes slowly")
	for i in 30:
		a._process(0.05)            # also when the battle is over and its clock stands still
	check(a.heard().is_empty() and a._all.is_empty(), "and is gone")
	a.free()


func test_a_place() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var ear := AudioListener3D.new()
	root.add_child(ear)
	ear.make_current()
	camera.position = Vector3(0, 20, 20)
	var a := new_around()
	a.step(1.0)
	var here := {"place": "town", "spot": [0.0, 5.0, 0.0], "radius": 20.0}
	a.play(message(here), {"repeat": true, "reach": 100.0}, [sound(1.0)])
	a.play(message({"n": 2, "sound": "siren", "place": "farm", "spot": [500.0, 0.0, 0.0], "radius": 10.0}), {"repeat": true, "reach": 100.0}, [sound(1.0)])
	a.play(message({"n": 3, "sound": "gone", "place": "truck"}), {"repeat": true}, [sound(1.0)])
	run(a, 1.0, 1.2)
	check(a.heard() == ["storm"] and a.names() == ["storm", "siren"], "only what is near is heard, and nothing that is nowhere: %s" % [a.heard()])
	check(a._all[0].player is AudioStreamPlayer3D and a._all[0].player.panning_strength == 0.0, "inside of the place it is all around")
	var inside: float = a._all[0].now
	ear.position.x = 70.0
	run(a, 1.2, 1.3)
	check(a._all[0].now < inside * 0.4 and a._all[0].now > 0.05 and a._all[0].player.panning_strength > 0.5, "farther away it is softer: %s" % a._all[0].now)
	camera.position.y = 160.0
	run(a, 1.3, 1.4)
	check(a._all[0].now < 0.06, "from high above, too")
	ear.position.x = 500.0
	camera.position.y = 10.0
	run(a, 1.4, 1.5)
	check(a.heard() == ["siren"], "it goes with the player")
	var from: float = a._all[1].player.get_playback_position()
	check(from >= 0.0, "somewhere in the middle: %s" % from)
	a.end({"sound": "", "place": "farm", "fade": 0.0})
	check(a.names() == ["storm"], "only the one at this place ends")
	a.free()
	ear.free()
	camera.free()
	await process_frame
	a = new_around()
	a.play(message(here), {"repeat": true}, [sound(1.0)])
	run(a, 1.0, 2.0)
	check(a.heard().is_empty(), "without a battlefield nothing comes from a place")
	a.free()


func test_faster_and_slower() -> void:
	var a := new_around()
	var on := func(n: int) -> bool: return a._all.any(func(e: Dictionary) -> bool: return e.n == n)
	a.step(0.0)
	a.play(message({"n": 1, "starts": 0.0, "speed": 1.25}), {"repeat": 3}, [sound(1.0)])
	a.play(message({"n": 2, "starts": 0.0, "speed": 0.8}), {}, [sound(1.0)])
	a.play(message({"n": 3, "starts": 0.0, "speed": 9}), {"repeat": true}, [sound(1.0)])
	a.play(message({"n": 4, "starts": 0.0, "speed": "x"}), {}, [sound(1.0)])
	run(a, 0.0, 0.1)
	check(a._all.map(func(e): return snappedf(e.player.pitch_scale, 0.01)) == [1.25, 0.8, 1.25, 1.0], "no faster or slower than that")
	check(a._all.slice(0, 2).map(func(e): return snappedf(e.until, 0.01)) == [0.8, 1.25], "and over sooner or later")
	run(a, 0.1, 1.1)
	check(not on.call(4) and on.call(2) and on.call(1), "the usual one is over, the slow one isn't")
	run(a, 1.1, 2.3)
	check(on.call(1) and not on.call(2), "the fast one still has its third time to go")
	run(a, 2.3, 2.5)
	check(not on.call(1), "that is over after 2.4 s, not 3")
	a.play(message({"n": 5, "starts": 0.5, "speed": 1.25}), {}, [sound(5.0)])
	a.step(2.5)
	a._process(0.05)
	check(absf(a._all[-1].player.get_playback_position() - 2.5) < 0.1, "whoever comes 2 s late hears it from the right place: %s" % a._all[-1].player.get_playback_position())
	a.free()


# Somebody in the picture hears it, not the camera, and left and right are as on the screen.
func test_heard_from_somebody() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var a := new_around()
	var says := {"at": Vector3(500, 0, 300), "high": 0.0, "side": true, "wide": 15.0}
	a.ear = func(): return says
	a.step(1.0)
	a.play(message({"at": "shot", "spot": [520.0, 0.0, 300.0]}), {"repeat": true}, [sound(1.0)])
	var e: Dictionary = a._all[0]
	# Whichever way the camera looks, also straight down, and whoever's ears Godot takes: where it is for those ears.
	for ears in [null, Vector3(1, 2, 0)]:
		var other: AudioListener3D = null
		if ears != null:
			other = AudioListener3D.new()
			root.add_child(other)
			other.rotation = ears
			other.position = Vector3(3, 4, 5)
			other.make_current()
		for steep in [0.0, -60.0, -90.0]:
			for turned in [[0.0, Vector3.RIGHT], [90.0, Vector3.BACK], [180.0, Vector3.LEFT], [-90.0, Vector3.FORWARD]]:
				camera.rotation_degrees = Vector3(steep, turned[0], 0)
				camera.position = Vector3(500, 40, 300) + camera.basis.z * 20.0
				run(a, 1.0, 1.1)
				var by: Node3D = other if other != null else camera
				var there: Vector3 = (by.global_transform.affine_inverse() * e.player.global_position).normalized()
				check(there.distance_to(turned[1]) < 0.01, "%s, camera %s: %s" % [ears, camera.rotation_degrees, there])
		if other != null:
			other.free()
	check(is_equal_approx(e.player.panning_strength, a.ONE_SIDE / 0.5), "fully from one side: %s" % e.player.panning_strength)
	check(is_equal_approx(e.now, 0.81), "as loud as it is 20 m away: %s" % e.now)
	says.wide = 40.0
	run(a, 1.1, 1.2)
	check(is_equal_approx(e.player.panning_strength, a.ONE_SIDE), "half of it")
	says.at.x = 520.0
	run(a, 1.2, 1.3)
	check(e.player.panning_strength == 0.0 and e.player.position.is_finite() and e.now == 1.0, "right where they stand it has no side")
	# From one way of listening to the other, while it plays.
	says.erase("side")
	run(a, 1.3, 1.4)
	check(e.player is AudioStreamPlayer, "without `side` none is heard")
	says.side = true
	run(a, 1.4, 1.5)
	check(e.player is AudioStreamPlayer3D and e.beside, "and with it again")
	check(e.player.get_playback_position() > 0.3, "it goes on where it was: %s" % e.player.get_playback_position())
	camera.current = false
	camera.free()
	run(a, 1.5, 1.6)
	check(e.player is AudioStreamPlayer, "without a camera it is heard all the same")
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.position = Vector3(500, 0, 300)
	run(a, 1.6, 1.7)
	check(e.beside, "and has a side with the next one")
	a.ear = Callable()
	run(a, 1.7, 1.8)
	check(e.player is AudioStreamPlayer3D and not e.beside and e.player.position == Vector3(520, 0, 300) and is_equal_approx(e.player.panning_strength, 20.0 / 60.0), "the camera listens again")
	says.erase("side")
	a.ear = func(): return says
	run(a, 1.8, 1.8)
	a.step(1.8)
	a._process(0.05)
	check(e.player is AudioStreamPlayer, "from the camera to a place without `side`: none is heard at once")
	a.ear = Callable()
	a.step(1.8)
	a._process(0.05)
	check(e.player is AudioStreamPlayer3D and not e.beside, "and back")
	for bad in [null, 4, {}, {"at": 3}, {"at": Vector3(NAN, 0, 0)}, {"at": Vector3.ZERO}]:
		a.ear = func(): return bad
		run(a, 1.8, 1.9)
		check(a.heard().is_empty(), "nonsense is heard from nowhere: %s" % [bad])
	for bad in [{"high": "x"}, {"side": 1}, {"side": true, "wide": "x"}, {"side": true, "wide": 0}, {"side": true, "wide": INF}, {"side": true, "wide": -3.0}]:
		a.ear = func(): return {"at": Vector3(500, 0, 300)}.merged(bad)
		run(a, 1.9, 2.0)
		check(a.heard() == ["storm"] and (not e.beside or is_finite(e.player.panning_strength)), "a wrong value does no harm: %s" % [bad])
	a.free()
	camera.free()
	await process_frame


func test_it_goes_along() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var a := new_around()
	a.step(1.0)
	a.play(message({"place": "truck", "spot": [0.0, 0.0, 0.0], "radius": 5.0}), {"repeat": true, "reach": 100.0}, [sound(1.0)])
	run(a, 1.0, 1.2)
	a.move({"m": "sound_moves", "n": 1, "spot": [20.0, 0.0, 0.0]})
	run(a, 1.2, 1.7)
	var x: float = a._all[0].player.position.x
	check(x > 5.0 and x < 15.0, "half a second later it is about half way: %s" % x)
	run(a, 1.7, 2.4)
	check(is_equal_approx(a._all[0].player.position.x, 20.0), "and then there")
	a.move({"n": 1, "spot": [2000.0, 0.0, 0.0]})
	run(a, 2.4, 2.5)
	check(a._all[0].spot.x == 2000.0, "whoever is set down far away doesn't glide there")
	a.move({"n": 1, "spot": [20.0, 0.0, 0.0]})
	run(a, 2.5, 2.6)
	check(a.heard() == ["storm"], "it is heard again when it comes back")
	for bad in [{}, {"n": 1}, {"n": 1, "spot": "x"}, {"n": 1, "spot": [1, NAN, 2]}, {"n": 9, "spot": [1, 2, 3]}, {"n": [], "spot": [1, 2, 3]}]:
		a.move(bad)
	check(a._all[0].there.x == 20.0, "and nonsense moves nothing")
	a.free()
	camera.free()
	await process_frame


func test_not_too_many() -> void:
	var a := new_around()
	a.step(1.0)
	for i in 300:
		a.play(message({"n": i + 1, "loudness": 1 + i % 100}), {"repeat": true}, [sound(1.0)])
	run(a, 1.0, 1.2)
	check(a._all.size() == a.MOST_KNOWN and a.heard().size() == a.MOST, "no more than %d at once" % a.MOST)
	check(a._all.filter(func(e): return e.player != null).all(func(e): return e.loud > 0.8), "and those are the loudest")
	a.let_go()
	await process_frame
	check(a.get_child_count() == 0 and a.names().is_empty(), "all of it goes at once")
	a.free()


# A stranger's scenario may ask for a great many short ones, and somebody comes in hours later.
func test_hours_later() -> void:
	var a := new_around()
	a.step(3600.0)
	var short := sound(0.1)
	for i in 40:
		a.play(message({"n": i + 1}), {"repeat": true, "pause_up_to": "0:01"}, [short])
	a._process(0.05)
	check(a._all.any(func(e): return e.until < 3000.0) and a.get_child_count() == 0, "not all of it is worked out in one frame, and nothing is heard meanwhile")
	for i in 400:
		a._process(0.0)
	check(a._all.all(func(e): return e.until > 3600.0), "then all are where they belong")
	a.let_go()
	var long := sound(20.0)
	for i in 5:
		a.play(message({"n": i + 1}), {"repeat": true}, [long])
	check(a._all.all(func(e): return is_same(e.stream, a._all[0].stream)), "whatever goes on without an end is there once, however many play it")
	a.free()


func test_a_briefing() -> void:
	var a := new_around()
	a.play({"sound": "rain"}, {"repeat": true, "loudness": 40}, [sound(1.0)], false)
	for i in 20:
		a._process(0.05)
	check(a.heard() == ["rain"] and is_equal_approx(a._all[0].loud, 0.4) and not a._all[0].player.stream_paused, "is heard without a battle")
	a.play(message({"starts": 0.0}), {"repeat": true}, [sound(1.0)])
	a.end_all(false, 0.0)
	check(a.names() == ["storm"], "and ends without the battle's")
	a.free()


func test_whatever_a_file_says() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var odd := [null, true, false, -1, 0, 1e300, INF, NAN, "", "0:01", "9999999:99", "x:y", [], {}, [1, 2, 3], [NAN, 0.0, INF], ["a", "b", "c"]]
	var begun := Time.get_ticks_msec()
	for i in 600:
		var a := new_around()
		var entry := {}
		var m := message()
		for key in ["repeat", "shuffle", "one", "pause", "pause_up_to", "loudness", "reach"]:
			if dice.randi() % 2: entry[key] = odd[dice.randi() % odd.size()]
		for key in ["n", "seed", "starts", "loudness", "fade", "place", "at", "spot", "radius", "sound"]:
			if dice.randi() % 3 == 0: m[key] = odd[dice.randi() % odd.size()]
		a.step(5.0)
		a.play(m, entry, [sound(0.01), null, "x", AudioStreamWAV.new()] if dice.randi() % 2 else [sound(0.01)])
		run(a, 5.0, 5.3)
		a.end(m)
		a.free()
	var a := new_around()
	a.step(1e6)
	a.play(message(), {"repeat": true}, [sound(0.01), sound(0.01)])
	var one := Time.get_ticks_msec()
	run(a, 1e6, 1e6 + 0.05)
	check(Time.get_ticks_msec() - one < 200, "nobody waits for a million files: %d ms" % (Time.get_ticks_msec() - one))
	a.free()
	check(Time.get_ticks_msec() - begun < 20000, "and none of it takes long")
