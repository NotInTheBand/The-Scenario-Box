extends SceneTree
## Hearing as one's own character, and the marks around them (scenario_box/screens/hearing.gd), and what another mod may do with the sounds
## (sound_door.gd). Run: godot --headless --no-header --path . --script dev/tests/hearing.gd

var bad := 0
var done := 0
var kinds: Dictionary
var hearing_script: GDScript


class Around:
	extends Node
	var going := []
	func names() -> Array:
		return going


class Look:
	extends RefCounted
	var calm := false
	var strong := false
	var big := 1.0
	var INK := Color.WHITE
	var GLASS := Color.BLACK


func check(ok: bool, what: String) -> void:
	done += 1
	if not ok:
		bad += 1
		print("  FAIL: ", what)


func _initialize() -> void:
	hearing_script = load("res://scenario_box/screens/hearing.gd")
	kinds = JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/format/words.json")).sound_kinds.of
	await process_frame                            # the window is there from now on
	for name in get_method_list().map(func(m): return m.name).filter(func(n): return n.begins_with("test_")):
		var before := bad
		await call(name)
		print("ok    " if bad == before else "FAIL  ", name.trim_prefix("test_").replace("_", " "))
	print("%d checks, %d failed" % [done, bad])
	quit(1 if bad > 0 else 0)


func new_hearing(at: Variant = [0.0, 0.0, 0.0]) -> CanvasLayer:
	var made: CanvasLayer = hearing_script.new()
	made.look = Look.new()
	made.kinds = kinds
	made.around = Around.new()
	made.add_child(made.around)
	made.who = "ann"
	made.where = func(_what: String, n: String) -> Variant: return at if n == "ann" else null
	root.add_child(made)
	return made


func sound(x: float, z: float, more := {}) -> Dictionary:
	return {"m": "sound", "sound": "bang", "n": 0, "starts": 0.0, "loudness": 100, "spot": [x, 0.0, z], "radius": 0.0}.merged(more, true)


func test_who_it_is() -> void:
	var data := {"hear_from": "own", "seats": {"a": {"side": "west", "person": "ann"}, "b": {"side": "west"}, "c": {}},
		"groups": {"x": {"seat": "a", "people": ["zoe"]}, "y": {"seat": "b"}, "z": {"seat": "b", "people": ["ben", "cat"]}}}
	check(hearing_script.person_of(data, "a") == "ann", "the person of the role")
	check(hearing_script.person_of(data, "b") == "ben", "or the first who comes with its groups")
	check(hearing_script.person_of(data, "c") == "" and hearing_script.person_of(data, "nobody") == "", "or nobody")
	for wish in [null, "camera", 5, ["own"]]:
		check(hearing_script.person_of(data.merged({"hear_from": wish}, true), "a") == "", "not without the mission's wish: %s" % [wish])
	for odd in [{"seats": 3}, {"seats": {"a": 3}}, {"groups": []}, {"seats": {}, "groups": {"x": {"seat": "a", "people": [4]}}}]:
		hearing_script.person_of(data.merged(odd, true), "a")


func test_where_one_listens() -> void:
	var made := new_hearing([5.0, 1.0, 7.0])
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 40, 0)
	camera.make_current()
	check(made.ear() == {"at": Vector3(5, 1, 7), "high": 0.0, "side": true, "wide": made.WIDE}, "at the character: %s" % [made.ear()])
	made.on = false
	check(made.spot() == null and made.ear().at == Vector3(0, 40, 0), "at the camera when the player doesn't want it")
	made.on = true
	made.who = "nobody"
	check(made.ear().at == Vector3(0, 40, 0), "and while the character isn't there")
	made.instead = func() -> Variant: return Vector3(1, 2, 3)
	check(made.ear().at == Vector3(1, 2, 3), "a mod can say where")
	made.instead = func() -> Variant: return "here"
	check(made.spot() == null, "but only with a place")
	made.free()
	camera.free()


func test_from_which_side() -> void:
	var made := new_hearing()
	var straight := Basis.IDENTITY                 # looks to -z, with x at the right
	var down := Basis.from_euler(Vector3(-1.4, 0, 0))
	var turned := Basis.from_euler(Vector3(-0.8, PI / 2, 0))        # looks to -x, with -z at the right
	for x in [[20.0, 0.0, straight, 0.0], [0.0, -20.0, straight, -PI / 2], [0.0, 20.0, straight, PI / 2], [-20.0, 0.0, straight, PI], [0.0, -20.0, down, -PI / 2], [0.0, -20.0, turned, 0.0], [-20.0, 0.0, turned, -PI / 2]]:
		made._all.clear()
		made.add(sound(x[0], x[1]), {"kind": "shot", "reach": 100}, 0.5)
		var got: Array = made._shown(Vector3.ZERO, x[2])
		check(got.size() == 1 and absf(angle_difference(got[0].angle, x[3])) < 0.01, "%s" % [[x, got]])
	made.free()


func test_which_get_one() -> void:
	var made := new_hearing()
	var count := func(message: Dictionary, entry: Dictionary) -> int:
		made._all.clear()
		made.add(message, entry, 0.5)
		return made._shown(Vector3.ZERO, Basis.IDENTITY).size()
	check(count.call(sound(20, 0), {"kind": "steps", "reach": 30}) == 1, "steps close by")
	check(count.call(sound(31, 0), {"kind": "steps", "reach": 30}) == 0, "not those out of reach")
	check(count.call(sound(1, 0), {"kind": "steps", "reach": 30}) == 0, "not the player's own")
	check(count.call(sound(20, 0), {"reach": 300}) == 0, "nothing without a kind")
	check(count.call({"sound": "bang", "n": 0}, {"kind": "shot"}) == 0, "nothing without a place")
	check(count.call(sound(20, 0, {"radius": 25.0}), {"kind": "alarm", "reach": 300}) == 0, "nothing from inside of the place")
	check(count.call(sound(20, 0, {"spot": ["a", 0, 0]}), {"kind": "alarm", "reach": 300}) == 0, "nothing damaged")
	made.on = false
	check(count.call(sound(20, 0), {"kind": "shot", "reach": 100}) == 0, "none at all for whoever switched it off")
	for kind in kinds:
		check(kinds[kind].mark in hearing_script.OurMarks.SIGNS, "%s has a sign" % kind)
	made.free()


func test_how_long() -> void:
	var made := new_hearing()
	made.add(sound(20, 0), {"kind": "shot", "reach": 100}, 0.1)
	var left := []
	for t in [0.0, 0.7, 1.4, 1.9, 2.1]:
		made.step(t)
		var got: Array = made._shown(Vector3.ZERO, Basis.IDENTITY)
		left.append(snappedf(got[0].left, 0.01) if not got.is_empty() else 0.0)
	check(left[0] == 1.0 and left[1] == 1.0 and left[2] > left[3] and left[3] > 0.0 and left[4] == 0.0, "full, then it fades: %s" % [left])
	made.look.calm = true
	made.step(3.0)
	made.add(sound(20, 0, {"starts": 3.0}), {"kind": "shot", "reach": 100}, 0.1)
	made.step(4.2)
	check(made._shown(Vector3.ZERO, Basis.IDENTITY)[0].left == 1.0, "without fading for whoever wants it calm")
	made.around.going = ["horn"]
	made.add(sound(-20, 0, {"sound": "horn", "n": 4}), {"kind": "alarm", "reach": 100}, 0.0, true)
	made.step(60.0)
	check(made._shown(Vector3.ZERO, Basis.IDENTITY).size() == 1, "what goes on keeps its mark")
	made.move({"n": 4, "spot": [0, 0, -20]})
	check(absf(made._shown(Vector3.ZERO, Basis.IDENTITY)[0].angle + PI / 2) < 0.01, "which goes along with it")
	made.around.going = []
	check(made._shown(Vector3.ZERO, Basis.IDENTITY).is_empty(), "until it ends")
	made.step(1.0)
	check(made._all.is_empty(), "an earlier moment begins anew")
	made.free()


func test_what_the_story_stops() -> void:
	var made := new_hearing()
	var effects: RefCounted = load("res://scenario_box/screens/effects.gd").new()
	var player: Node = load("res://scenario_box/screens/around.gd").new()
	effects.around = player
	effects.hearing = made
	for i in 3:
		made.add(sound(10.0 * (i + 1), 0.0, {"n": i + 1, "sound": "siren", "place": "abc"[i]}), {"kind": "alarm", "reach": 400}, 30.0)
	effects.move({"n": 2, "spot": [0.0, 0.0, 50.0]})
	check(made._all[1].spot == Vector3(0, 0, 50), "a mark goes along")
	effects.end({"sound": "siren", "place": "a"})
	check(made._all.map(func(e): return e.n) == [2, 3], "only the one at that place: %s" % [made._all])
	effects.end({"sound": ""})
	check(made._all.is_empty(), "and all of them")
	player.free()
	made.free()


func test_not_too_many() -> void:
	var made := new_hearing()
	for i in 40:
		made.mark(["steps", "voice", "creature", "breaking", "shot", "engine"][i % 6], Vector3(cos(i * 0.9), 0, sin(i * 0.9)) * (20 + i), 1.0, 200.0)
	var got: Array = made._shown(Vector3.ZERO, Basis.IDENTITY)
	check(got.size() == made.MOST, "only so many")
	check(range(1, got.size()).all(func(i): return got[i - 1].strong >= got[i].strong), "the strongest")
	made._all.clear()
	for i in 5:
		made.mark("steps", Vector3(20, 0, i), 1.0, 200.0)
	made.mark("voice", Vector3(20, 0, 0), 1.0, 200.0)
	check(made._shown(Vector3.ZERO, Basis.IDENTITY).size() == 2, "the same from one side is one mark")
	for i in 500:
		made.mark("steps", Vector3(20, 0, i), 1.0, 200.0)
	check(made._all.size() <= made.MOST_KNOWN, "and nothing piles up")
	made.free()


func test_drawing() -> void:
	var made := new_hearing()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 30, 20)
	camera.look_at(Vector3.ZERO)
	camera.make_current()
	made.add(sound(20, 0), {"kind": "shot", "reach": 100}, 5.0)
	await process_frame
	await process_frame
	check(made._page.marks.size() == 1, "there is one around the character")
	camera.look_at(Vector3(0, 30, 400))
	await process_frame
	await process_frame
	check(made._page.marks.is_empty(), "none while the player looks elsewhere")
	made.let_go()
	await process_frame
	check(made._page.marks.is_empty(), "nothing is left")
	made.free()
	camera.free()


class Screens:
	extends Node
	var hearing: CanvasLayer
	var played := []
	func sound_entry(name: String) -> Variant:
		return {"file": "a", "kind": "shot", "loudness": 100, "reach": 600, "repeat": true} if name == "bang" else null
	func play_for_mod(message: Dictionary, entry: Dictionary, with_mark: bool) -> bool:
		played.append([message, entry, with_mark])
		return true
	func use_ears() -> void:
		pass


func test_for_other_mods() -> void:
	var screens := Screens.new()
	screens.hearing = new_hearing()
	var door: RefCounted = load("res://scenario_box/screens/sound_door.gd").new()
	door.setup(screens)
	check(door.about("bang").reach == 600 and door.about("nothing") == {}, "what a sound is")
	check(door.kinds().shot.mark == "shot", "what the kinds are")
	check(door.play("bang", Vector3(1, 2, 3), {"loudness": 40, "seen": true}), "it plays one")
	var got: Array = screens.played[0]
	check(got[0].spot == [1.0, 2.0, 3.0] and got[0].loudness == 40 and not got[1].has("repeat") and not got[2], "there, once, without a mark: %s" % [got])
	check(not door.play("nothing", Vector3.ZERO) and not door.play("bang", Vector3(NAN, 0, 0)), "not what isn't there")
	check(door.is_from_person() and door.mark("shot", Vector3(20, 0, 0), 0.5) and screens.hearing._all.size() == 1, "only a mark")
	check(not door.mark("nonsense", Vector3(20, 0, 0)), "of a kind that there is")
	screens.hearing.on = false
	check(not door.is_from_person() and not door.mark("shot", Vector3(20, 0, 0)), "none for whoever doesn't want them")
	screens.hearing.on = true
	screens.hearing.who = ""
	door.hear_from(func() -> Variant: return Vector3(9, 0, 9))
	check(screens.hearing.spot() == Vector3(9, 0, 9), "from where it says")
	door.hear_from()
	check(not door.is_from_person(), "and no longer")
	var asked := 0
	for i in 500:
		asked += 1 if door.play("bang", Vector3.ZERO) else 0
	check(asked <= 2 * door.MOST_A_SECOND, "never more than a computer can bear: %d" % asked)
	screens.hearing.free()
	screens.free()
	check(door.about("bang") == {} and door.kinds() == {} and not door.play("bang", Vector3.ZERO) and not door.is_from_person(), "after the Box is gone it is silent")
