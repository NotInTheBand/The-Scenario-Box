extends SceneTree
## Finding Defilade - Radio and handing it the sounds around (scenario_box/game/radio.gd, by_radio/around.gd), against a made-up Radio
## that only notes what it is asked for. Run: godot --headless --no-header --path . --script dev/tests/radio.gd

var bad := 0
var done := 0
var se: MadeUpSE
var radio: RefCounted
var around: Node
var seen := []


class MadeUpSE extends Node:
	var mods := {}
	var events := []


class MadeUpApi extends RefCounted:
	var se: Node
	var mod_id := "scenario_box"
	func get_se() -> Node: return se
	func on(what: String, callback: Callable) -> void: se.events.append([what, callback])
	func emit(what: String, payload: Variant = null) -> void:
		for e in se.events.duplicate():
			if e[0] == what:
				e[1].call(payload)


class MadeUpPlaying extends RefCounted:
	signal finished
	var sounds := []
	var options := {}
	var is_over := false
	func is_playing() -> bool: return not is_over
	func is_heard() -> bool: return not is_over
	func set_loudness(value: float, _fade := 0.0) -> void: options.loudness = value
	func move_to(at: Vector3) -> void: options.at = at
	func stop(fade := 0.0) -> void:
		if fade <= 0.0:
			over()
	func over() -> void:
		if not is_over:
			is_over = true
			finished.emit()


class MadeUpRadio extends RefCounted:
	signal closed
	var open := true
	var time := -1.0
	var ear := Callable()
	var playing := []
	var rooms := []
	func is_open() -> bool: return open
	func make_room(what: Variant) -> void: rooms.append(what)
	func clock(seconds: float) -> void: time = seconds
	func listen_from(where := Callable()) -> void: ear = where
	func play(sounds: Array, options: Dictionary) -> RefCounted:
		var made := MadeUpPlaying.new()
		made.sounds = sounds
		made.options = options.duplicate()
		playing.append(made)
		return made
	# As the real one: first everything ends, then it says that it is gone.
	func close() -> void:
		open = false
		for one in playing.duplicate():
			one.over()
		closed.emit()


var there: MadeUpRadio
var answer := {}


func check(ok: bool, what: String) -> void:
	done += 1
	if not ok:
		bad += 1
		print("  FAIL: ", what)


func same(is_: Variant, should: Variant, what: String) -> void:
	check(is_ == should, "%s: %s, not %s" % [what, is_, should])


func _initialize() -> void:
	await process_frame
	for name in get_method_list().map(func(m): return m.name).filter(func(n): return n.begins_with("test_")):
		var before := bad
		_begin()
		await call(name)
		around.free()
		radio.let_go()
		se.events.clear()
		se.free()
		print("ok    " if bad == before else "FAIL  ", name.trim_prefix("test_").replace("_", " "))
	print("%d checks, %d failed" % [done, bad])
	quit(1 if bad > 0 else 0)


func _begin() -> void:
	se = MadeUpSE.new()
	var api := MadeUpApi.new()
	api.se = se
	there = null
	answer = {}
	seen = []
	radio = load("res://scenario_box/game/radio.gd").new()
	radio.came.connect(func() -> void: seen.append("came"))
	radio.went.connect(func() -> void: seen.append("went"))
	radio.setup(api)
	around = load("res://scenario_box/by_radio/around.gd").new()
	root.add_child(around)
	around.setup(radio, func(what: Variant) -> Variant: return what if what is String and what != "broken" else null)


func _start_radio() -> void:
	there = MadeUpRadio.new()
	se.mods["defilade_radio"] = {"status": "loaded", "manifest": {"version": "0.1.0"}}
	if not se.events.any(func(e: Array) -> bool: return e[0] == radio.CONNECT):
		se.events.append([radio.CONNECT, _connect_mod])
	for e in se.events.duplicate():
		if e[0] == radio.HERE:
			e[1].call({"version": 1, "minor": 0})


func _connect_mod(ask: Dictionary) -> void:
	check(ask.get("api") is MadeUpApi, "it says who asks")
	ask.merge({"radio": there if there != null and there.open else null, "radio_version": "0.1.0", "why": ""}, true)
	ask.merge(answer, true)


func storm(more := {}) -> Dictionary:
	return {"m": "sound", "sound": "storm", "n": 1, "seed": 77, "starts": 1.0, "loudness": 50, "fade": 0.0}.merged(more, true)


func test_room_for_our_screens() -> void:
	radio.keep_room(true)
	_start_radio()
	same(there.rooms, [true], "Radio comes after us and hears that a window of ours fills the screen")
	radio.keep_room(true)
	var places: Array[Rect2] = [Rect2(1288, 292, 300, 400)]
	radio.keep_room(places)
	radio.keep_room([Rect2(1288, 292, 300, 400)] as Array[Rect2])
	same(there.rooms, [true, places], "then places to keep free, each said once")
	radio.keep_room(false)
	same(there.rooms.back(), false, "and nothing any more")


func test_places_of_a_battle() -> void:
	var look: RefCounted = load("res://scenario_box/screens/look.gd").new()
	if look.has_method("setup"):
		look.setup("res://scenario_box/")
	var talk: CanvasLayer = load("res://scenario_box/screens/talk.gd").new()
	talk.look = look
	root.size = Vector2i(1600, 900)
	root.add_child(talk)
	await process_frame
	var speaks := Rect2(480, 612, 640, 150)
	same(talk.places(), [speaks] as Array[Rect2], "without goals only the place where somebody speaks")
	for i in 5:
		talk.show_goal({"goal": "g%d" % i, "text": "Hold the bridge until the trucks are across", "state": "open", "order": i})
	for i in 3:
		await process_frame
	var most: Rect2 = talk.places()[0]
	check(talk.places().size() == 2 and most.end.x == 1588.0 and most.position.y == 292.0 and most.size.y > 100.0, "the goals at the right: %s" % most)
	talk.clear()
	for i in 3:
		await process_frame
	same(talk.places()[0], most, "a shorter list keeps its place")
	talk.free()


func test_there_or_not() -> void:
	same([radio.now(), radio.trouble()], [null, "missing"], "nobody answers and it isn't among the mods")
	_start_radio()
	same([radio.now() == there, radio.trouble(), seen], [true, "", ["came"]], "it starts after us")
	radio.look()
	same(seen, ["came"], "asking again changes nothing")
	there.close()
	same([radio.now(), seen], [null, ["came", "went"]], "it goes in the middle")
	se.mods.defilade_radio.status = "disabled"
	se.events = se.events.filter(func(e: Array) -> bool: return e[0] != radio.CONNECT)
	same(radio.trouble(), "off", "switched off")
	se.mods.defilade_radio.status = "error"
	same([radio.trouble(), radio.version()], ["broken", "0.1.0"], "it is there and didn't start")
	_start_radio()
	same([radio.trouble(), seen], ["", ["came", "went", "came"]], "and back")
	there.open = false                   # gone without a word
	same([radio.now(), radio.trouble() != "", seen.size()], [null, true, 4], "nobody plays on one that is closed")


func test_answers_that_make_no_sense() -> void:
	for odd in [{"radio": null, "why": "radio_too_old", "radio_version": "0.0.9"}, {"radio": 5}, {"radio": "x", "why": []}, {"radio": RefCounted.new()}, {"radio": {}, "radio_version": null}]:
		answer = odd
		_start_radio()
		same([radio.now(), radio.trouble()], [null, "old" if odd.get("why") is String else "broken"], "%s" % [odd])
	check(seen.is_empty(), "and nothing came")


func test_a_maker_listens_without_radio() -> void:
	var told := []
	around.all_over.connect(func() -> void: told.append("over"))
	radio.unheard.connect(func() -> void: told.append("unheard"))
	around.only_now = true
	around.play({"sound": "it", "n": 1}, {"repeat": true}, ["a"], false)
	await process_frame
	same([told, around.names()], [["unheard", "over"], []], "they hear why, and the button is back")


func test_what_radio_is_told() -> void:
	_start_radio()
	around.step(5.0)
	around.play(storm({"at": "truck", "spot": [1.0, 2.0, 3.0], "radius": 7.0}), {"repeat": true, "shuffle": true, "pause": "0:10", "pause_up_to": "0:30", "reach": 90.0}, ["a", "broken", "b"])
	var one: MadeUpPlaying = there.playing[0]
	same(one.sounds, ["a", "b"], "what can't be played is left out")
	same(one.options, {"loudness": 0.5, "fade": 0.0, "radius": 7.0, "reach": 90.0, "repeat": true, "one": false, "shuffle": true, "pause": 10.0, "pause_up_to": 30.0, "seed": 77, "pauses": true, "at": Vector3(1, 2, 3), "starts": 1.0}, "all of it")
	same(there.time, 5.0, "the time of the battle")
	around.move({"n": 1, "spot": [4.0, 5.0, 6.0]})
	same(one.options.at, Vector3(4, 5, 6), "where it is now")
	around.play(storm({"loudness": 20, "at": "truck", "spot": [4.0, 5.0, 6.0]}), {}, ["a"])
	same([there.playing.size(), one.options.loudness], [1, 0.2], "the same one gets softer")
	around.play(storm({"n": 3, "sound": "step", "speed": 3}), {}, ["a"])
	same(there.playing[1].options.speed, 1.25, "a little faster, never more")
	there.playing.pop_back()
	around.end({"n": 3})
	around.play(storm({"n": 2, "place": "farm"}), {}, ["a"])
	same(there.playing.size(), 1, "nothing that is nowhere")
	around.play({"sound": "rain"}, {"loudness": 40}, ["c"], false)
	same([there.playing[1].options.pauses, there.playing[1].options.has("starts"), there.playing[1].options.repeat], [false, false, 1.0], "in a briefing no battle runs")
	around.end_all(false, 0.0)
	same(around.names(), ["storm"], "the briefing's end")
	around.end({"sound": "", "at": "truck", "fade": 2.0})
	same([around.names(), around.heard()], [[], ["storm"]], "it goes slowly")
	one.over()
	same(around.heard(), [], "and is gone")


func test_radio_comes_and_goes() -> void:
	around.step(3.0)
	around.play(storm(), {"repeat": true}, ["a"])
	for i in 200:
		around.play(storm({"n": i + 2, "sound": "shot %d" % i}), {}, ["a"])
	check(around.names().size() == around.MOST_KNOWN and "storm" in around.names() and "shot 199" in around.names(), "without Radio, old short ones make room")
	same(around.heard(), [], "and it is quiet")
	around.end({"sound": "shot 199"})
	_start_radio()
	same([there.playing.size(), there.time, there.playing[0].options.starts], [around.MOST_KNOWN - 1, 3.0, 1.0], "it is told of all as they began")
	for one in there.playing.slice(1):
		one.over()
	same(around.names(), ["storm"], "short ones are over")
	there.close()
	same([around.names(), around.heard()], [["storm"], []], "noted while it is gone")
	_start_radio()
	same([there.playing.size(), around.heard()], [1, ["storm"]], "and heard again")
	around.let_go()
	same([around.names(), there.playing[0].is_over], [[], true], "all of it ends")


func test_the_last_one_is_over() -> void:
	var told := [0]
	around.all_over.connect(func() -> void: told[0] += 1)
	_start_radio()
	around.play(storm(), {}, ["a"])
	around.play(storm({"n": 2}), {}, ["a"])
	there.playing[0].over()
	await process_frame
	same(told[0], 0, "one still goes on")
	there.playing[1].over()
	await process_frame
	same(told[0], 1, "now they are over")
	around.play(storm(), {}, ["a"])
	around.end({"sound": "storm"})
	around.play(storm(), {}, ["a"])
	there.close()
	await process_frame
	same(told[0], 1, "nobody hears it for one that was stopped, or for Radio's end")
