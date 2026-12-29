extends SceneTree
# Tests of game/companions.gd (other mods that play along) and of saves in notes (format/saves.gd). Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/companions.gd

const HOME := "res://scenario_box/"
const HERE := "user://companions_test"

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

## As DefiladeSE does it: whoever hears gets the same dictionary.
class Api:
	var hears := {}
	func on(event: String, f: Callable) -> void: hears.get_or_add(event, []).append(f)
	func emit(event: String, x = null) -> void:
		for f in hears.get(event, []):
			f.call(x)

class Field:
	func able(units: Array) -> Array: return units.filter(func(u): return is_instance_valid(u) and not u.has_meta(&"dead"))

class Battle extends Node:
	var load_part: Callable
	var saves
	var field := Field.new()
	var _groups := {}
	var _people := {}
	var _engine = null
	var _adopted := false
	var saving := true
	func _units(n: String) -> Array: return _groups[n].men + _groups[n].vehicles
	func time() -> float: return 12.0
	func may_save() -> bool: return saving
	func why_not_to(scenario: String, _carry := {}) -> String: return "" if scenario == "map_2" else "There is no such map."

## A mod that plays along.
class Friend extends RefCounted:
	var heard := []
	var no := ""
	var state: Variant = {"rubles": 40, "bags": [["bandage", 2], []], "at": Vector2(3, 4), "never": INF, 7: "seven"}
	func battle_ready(about: Dictionary) -> String:
		heard.append(["ready", about])
		await Engine.get_main_loop().process_frame
		return no
	func battle_step(time: float, passed: float) -> void: heard.append(["step", time, passed])
	func battle_ended(message: Dictionary) -> void: heard.append(["ended", message])
	func battle_left() -> void: heard.append(["left"])
	func save() -> Variant: return state

class Silent extends RefCounted:
	pass

var catcher := Catcher.new()
var words := {}
var ran := 0
var bad := 0
var battle: Battle
var box: RefCounted
var saves: RefCounted


func _initialize() -> void:
	OS.add_logger(catcher)
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	for m in get_method_list():
		if m.name.begins_with("test_"):
			remove(HERE)
			DirAccess.make_dir_recursive_absolute(HERE)
			fresh()
			var before := bad
			await call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			catcher.errors.clear()
			battle.free()
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	remove(HERE)
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  not so: " + what)


func remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		remove(folder.path_join(d))
	DirAccess.remove_absolute(folder)


func fresh() -> void:
	saves = load(HOME + "format/saves.gd").new()
	saves.load_part = func(path: String): return load(HOME + path)
	saves.folder = HERE
	battle = Battle.new()
	battle.saves = saves
	battle.load_part = saves.load_part
	box = load(HOME + "game/companions.gd").new()
	box.setup(battle)


func test_finding_each_other() -> void:
	var api := Api.new()
	var early := {}
	api.on("scenario_box_here", func(x: Dictionary) -> void: early.merge(x))
	box.open(api)
	check(early.get("box") == box and early.get("version") == 1, "a mod that was there first is told")
	var ask := {}
	api.emit("scenario_box_connect", ask)
	check(ask.get("box") == box, "a mod that comes later asks")
	api.emit("scenario_box_connect")
	api.emit("scenario_box_connect", 5)
	var friend := Friend.new()
	check(box.join("dead_end", friend) == "" and box.join("dead_end", friend) == "", "joining, also twice")
	check(box.join("dead_end", Friend.new()) != "", "the name is taken")
	check(box.join("", friend) != "" and box.join("../x", friend) != "" and box.join("a\n", friend) != "" and box.join("Other-Mod.2", friend) == "", "only ids")
	check(box.join("nobody", null) != "", "nobody can't join")
	box.close()
	ask = {}
	api.emit("scenario_box_connect", ask)
	check(not ask.has("box") and not box.is_open() and box.join("late", friend) != "" and box.time() == 0.0 and not box.may_save(), "a closed door")


func test_a_battle() -> void:
	var friend := Friend.new()
	var s := {"with_mods": {"dead_end": {"scene": "yard"}, "quiet": {}}}
	check(box.why_missing(s).contains("dead_end") and box.why_missing({}) == "", "it says who is missing")
	box.join("dead_end", friend)
	box.join("other", Friend.new())
	check(box.why_missing(s) != "", "one of them is missing")
	var quiet := Silent.new()
	box.join("quiet", quiet)
	check(box.why_missing(s) == "", "everybody is there")
	check(await box.ready(s, {"scenario": "x"}) == "", "ready")
	var about: Dictionary = friend.heard[0][1]
	check(about.data.scene == "yard" and not about.saved and about.state == {} and about.scenario == "x", "what it hears")
	about.data.scene = "changed"
	check(s.with_mods.dead_end.scene == "yard", "the scenario stays as it is")
	box.step(1.0, 0.1)
	box.ended({"m": "end", "result": "won"})
	box.left()
	box.left()
	box.step(2.0, 0.1)
	check(friend.heard.slice(1) == [["step", 1.0, 0.1], ["ended", {"m": "end", "result": "won"}], ["left"]], "step, end, and left once")
	friend.no = "Your save is from a newer version."
	check(await box.ready(s, {}) == friend.no, "a sentence stops the start")
	friend.heard.clear()
	box.left()
	check(friend.heard == [["left"]], "also who refused hears that it is over")


func test_handing_over() -> void:
	var friend := Friend.new()
	var quiet := Silent.new()
	var s := {"with_mods": {"dead_end": {}, "quiet": {}}}
	box.join("dead_end", friend)
	box.join("quiet", quiet)
	await box.ready(s, {})
	var got: Dictionary = box.states(s)
	check(got.why == "" and got.states == {"dead_end": friend.state}, "what it handed over")
	friend.state.bags[0][1] = 9
	check(got.states.dead_end.bags[0][1] == 2, "a copy")
	var node := Node.new()
	var deep := {}
	for i in 60:
		deep = {"in": deep}
	var many := []
	many.resize(300000)
	for odd in [null, 5, {"a": {"b": [node]}}, {"f": check}, {"n": NAN}, {"text": "x".repeat(1100000)}, deep, {"m": many}]:
		friend.state = odd
		got = box.states(s)
		check(got.why.contains("dead_end") and got.states.is_empty(), "refused: " + str(odd).left(40))
	node.free()
	friend.state = {}
	check(box.states(s).why == "", "nothing to remember")
	box.leave("dead_end")
	check(box.states(s).why != "", "gone in the middle of it")
	box.step(1.0, 0.1)


func test_numbers() -> void:
	battle._engine = RefCounted.new()
	var all := range(4).map(func(_i): return Node.new())
	battle._groups = {"squad": {"men": all.slice(0, 3), "vehicles": [all[3]]}}
	battle._people = {"ivan": all[1], "dead": null}
	check(box.men("squad") == all and box.men("nobody") == [], "in their order")
	check(box.person("ivan") == all[1] and box.person("dead") == null and box.person("x") == null, "people")
	battle._groups.squad.men.reverse()
	check(box.men("squad") == all, "the same order after loading")
	all[0].set_meta(&"dead", true)
	check(box.men("squad").size() == 3, "only those who are able")
	box.left()
	box.know(all)
	var late := Node.new()
	check(box.number(late) == 5 and box.number(null) == 0, "nobody gets a number twice")
	late.free()
	for one in all:
		one.free()


func story() -> Dictionary:
	return {"id": "pack", "title": "Night", "print": "p", "start": {"scenario": "night", "seat": "assault", "others": ["x"]}, "clock": 30.5,
		"from": {"clock": 30.5, "engine": {"t": 1, "never": INF, "groups": {"squad": {"owner": ""}}}, "groups": {"squad": {"at": [1.0, 2.5], "in": "", "men": 3, "vehicles": 0, "men_at_start": 5, "vehicles_at_start": 0}},
			"dead": ["ivan"], "protected": {"olga": "full"}, "said": []}, "states": {"dead_end": Friend.new().state}}


func test_notes() -> void:
	var place: String = saves.slot("pack", "night")
	check(saves.write_notes(story(), place) == "", "written")
	var note: Dictionary = saves.about("pack", "night", place)
	check(note.get("notes") == true and note.clock == 30.5 and saves.size_of(place) > 100, "the page finds it")
	check(saves.free_slot("pack", "night") == saves.slot("pack", "night", 1) and saves.all().size() == 1, "its place is taken")
	var got: Dictionary = saves.read_notes(place)
	check(got.get("states") == story().states and got.get("from") == story().from, "it comes back as it was, whole numbers too")
	check(got.get("start") == {"scenario": "night", "seat": "assault"}, "nothing about others out of a file")
	check(not got.has("above"), "an older one, without what was done from above, can be read, too")
	var above := story()
	above["above"] = {"count": 3, "control": {"ai": {"squad": "west"}}}
	saves.write_notes(above, place)
	check(saves.read_notes(place).get("above") == above.above, "what the view from above remembers comes back")
	check(saves.read_notes("x").is_empty() and saves.read_notes(saves.slot("pack", "night", 3)).is_empty(), "nothing there")
	saves.forget_notes(place)
	check(saves.all_of("pack", "night").is_empty(), "a note alone is no save")


# Whatever is in the file, it is read whole or not at all.
func test_damaged_notes() -> void:
	var place: String = saves.slot("pack", "night")
	saves.write_notes(story(), place)
	var file := HERE.path_join(place + ".notes")
	var good := FileAccess.get_file_as_string(file)
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	for i in 300:
		var at := dice.randi() % good.length()
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(good.left(at) if i % 3 == 0 else good.left(at) + ["1", "{", "\"", "-", "null", "f:"][dice.randi() % 6] + good.substr(at + dice.randi() % 4))
		f.close()
		var got: Dictionary = saves.read_notes(place)
		check(got.is_empty() or got.version != 1 or got.from.groups.values().all(func(g): return g.men <= g.men_at_start), "damaged at %d" % at)
	catcher.errors = catcher.errors.filter(func(text: String) -> bool: return not text.begins_with("core/"))      # the engine complains about such a file, too
	for wrong in [["from", {}], ["states", {"a": 1}], ["start", {"scenario": 4}], ["clock", "late"], ["above", "all"], ["above", [1]]]:
		var all := story()
		all[wrong[0]] = wrong[1]
		saves.write_notes(all, place)
		check(saves.read_notes(place).is_empty(), "refused: %s" % wrong[0])
	for x in [["men", 9], ["men", -1], ["at", [NAN, 1.0]], ["at", [1.0]], ["in", null]]:
		var all := story()
		all.from.groups.squad[x[0]] = x[1]
		saves.write_notes(all, place)
		check(saves.read_notes(place).is_empty(), "refused: %s %s" % x)


## What online/carrier.gd is for the door.
class Carrier:
	class Wire:
		func number_of(one) -> int: return 8 if one != null else 0
		func unit(n: int) -> Object: return self if n == 8 else null
	var wire := Wire.new()
	var did := []
	var names := func() -> Dictionary: return {"a": "A", "b": "B"}
	func send(id: String, who: int, bytes: PackedByteArray, sure: bool) -> bool: did.append([id, who, bytes.size(), sure]); return true
	func drop(id: String, who: int) -> void: did.append(["drop", id, who])
	func players(_id: String) -> Array: return [{"who": 1, "seat": "a", "name": "A"}]
	func end() -> void: did.append("end")


class Guest extends RefCounted:
	var heard := []
	var no := ""
	func guest_ready(about: Dictionary) -> String:
		heard.append(about)
		await Engine.get_main_loop().process_frame
		return no
	func came(who: int, bytes: PackedByteArray) -> void: heard.append([who, bytes])
	func battle_left() -> void: heard.append("left")


func test_talking() -> void:
	var x := PackedByteArray([1])
	var c := Carrier.new()
	check(not box.send("zoo", 1, x) and box.players("zoo") == [] and box.names() == {} and box.match_number(c) == 0 and box.by_match_number(8) == null, "alone, nobody is there")
	box.drop("zoo", 1)
	box.carrier = c
	var zoo := Guest.new()
	var s := {"with_mods": {"zoo": {"rubles": 5}, "gone": {}, "friend": {}}}
	box.join("zoo", zoo); box.join("friend", Friend.new())
	check(not box.send("zoo", 1, x) and not box.can_talk("zoo"), "not before it has said yes")
	var why: Array = await box.guest_ready(s, {"seat": "a"})
	check(why.size() == 1 and "gone" in why[0] and zoo.heard == [{"seat": "a", "data": {"rubles": 5}}], "a guest's: %s %s" % [why, zoo.heard])
	check(box.can_talk("zoo") and not box.can_talk("friend") and not box.can_talk("gone"), "who has no guest_ready doesn't play along at a guest's")
	check(box.send("zoo", 0, x) and box.send("zoo", 0, x, false) and not box.send("friend", 0, x), "only who is ready")
	box.drop("zoo", 3); box.drop("friend", 3)
	check(c.did == [["zoo", 0, 1, true], ["zoo", 0, 1, false], ["drop", "zoo", 3]], "handed on: %s" % [c.did])
	check(box.match_number(c) == 8 and box.by_match_number(8) == c.wire, "numbers for all computers")
	check(box.names() == {"a": "A", "b": "B"}, "names of everybody")
	c.names = Callable()
	check(box.names() == {}, "no lobby, no names")
	box.tell("zoo", "came", [0, x]); box.tell("friend", "came", [0, x]); box.tell("zoo", "joined", [0, "", ""])
	check(zoo.heard.slice(1) == [[0, x]], "heard, and nothing it doesn't have")
	box.left()
	check(c.did[-1] == "end" and zoo.heard[-1] == "left" and not box.can_talk("zoo") and not box.send("zoo", 0, x), "over")
	zoo.no = "Another version."
	check(await box.guest_ready(s, {}) == [why[0], "Another version."] and not box.can_talk("zoo"), "a no")
	zoo.no = ""
	var late := []
	var wait := func() -> void: late.append(await box.guest_ready(s, {}))
	wait.call()
	box.left()
	await process_frame
	await process_frame
	check(late == [[]] and not box.can_talk("zoo"), "out of the match before it answered")
	await box.guest_ready(s, {})
	box.leave("zoo")
	check(not box.send("zoo", 0, x) and not box.can_talk("zoo"), "switched off")
	box.close()
	check(not box.send("zoo", 0, x) and box.players("zoo") == [], "closed")


## A mod with a half in the window and one in the battle.
class Halves extends RefCounted:
	var box
	var back := []
	var apart: Variant = true
	func can_be_apart() -> Variant: return apart
	func battle_ready(_about: Dictionary) -> String:
		box.put_board("dead_end", "bags", {"from": func(who): return {"mine": {"seat": who.seat}}})
		return ""
	func asked(who: Dictionary, verb: String, _with: Dictionary, _ticket: Dictionary) -> Variant:
		return {"ok": true, "verb": verb, "seat": who.seat}
	func heard(what: String, with: Dictionary) -> void: back.append([what, with])
	func window_save() -> Variant: return {"page": 3.5}
	func window_back(kept: Dictionary) -> void: back.append(["back", kept])


func test_window_and_battle() -> void:
	var mod := Halves.new()
	mod.box = box
	box.join("dead_end", mod)
	var s := {"with_mods": {"dead_end": {}}}
	var got := []
	check(not box.has_way() and not box.put_board("dead_end", "x", {}) and box.board("dead_end", "x") == {} and await box.window_parts() == {}, "without a way nothing happens")
	box.ask("dead_end", "buy", {}, func(a): got.append(a))
	check(got.is_empty(), "no answer in the middle")
	await process_frame
	check(got.size() == 1 and got[0].code == "no_door", "but a no")
	var line = load(HOME + "online/way_line.gd")
	var end = load(HOME + "online/way_battle.gd").new()
	end.line_script = line
	end.who_is = func(_id, _own): return {"seat": "medic", "side": "blue", "name": "Kim", "leader": true}
	end.begin()
	var window = load(HOME + "online/way_window.gd").new()
	window.line_script = line
	window.begin(end)
	var way = load(HOME + "game/mod_way.gd").new()
	way.battle = end
	way.window = window
	way.object_of = box.taking_part
	way.why_not = saves.why_not_plain
	box.way = way
	var go := func() -> void:
		for i in 20:
			end.tick(0.05); window.tick(0.05); way.tick(0.05)
	check(await box.ready(s, {}, {}, {"medic": {"dead_end": {"page": 2.5}}, "scout": {"dead_end": {"page": 9}}}) == "", "ready")
	box.want("dead_end", "bags")
	box.ask("dead_end", "buy", {}, func(a): got.append(a))
	go.call()
	check(got.size() == 2 and got[1] == {"ok": true, "verb": "buy", "seat": "medic"}, "asked and answered")
	check(box.board("dead_end", "bags") == {"mine": {"seat": "medic"}}, "a board from battle_ready")
	check(mod.back == [["back", {"page": 2.5}]], "the window gets back its own part, once: %s" % [mod.back])
	box.tell_all("dead_end", {"seat": "medic"}, "sold", {"n": 1.5})
	go.call()
	check(mod.back[-1] == ["sold", {"n": 1.5}], "news")
	go.call_deferred()
	var parts: Dictionary = await box.window_parts()
	check(parts == {"medic": {"dead_end": {"page": 3.5}}, "scout": {"dead_end": {"page": 9}}}, "for the save, and who isn't there keeps theirs: %s" % [parts])
	box.left()
	box.ask("dead_end", "buy", {}, func(a): got.append(a))
	go.call()
	check(got.size() == 3 and got[2].code == "over", "after the battle")
	check(box.who_needs_one_program(s) == "" and box.who_needs_one_program({}) == "", "it can be apart")
	for x in [false, "yes", null, 1]:
		mod.apart = x
		check(box.who_needs_one_program(s) == "dead_end", "only a clear yes counts")
	box.join("dead_end2", Friend.new())
	check(box.who_needs_one_program({"with_mods": {"dead_end2": {}}}) == "dead_end2" and box.who_needs_one_program({"with_mods": {"gone": {}}}) == "gone", "whoever says nothing stays in one program")
	box.close()
	check(box.way == null, "closed")
	mod.box = null
	window.end()
	end.end()


func test_travelling() -> void:
	var friend := Friend.new()
	var other := Friend.new()
	var s := {"with_mods": {"dead_end": {}, "quiet": {}}}
	box.join("dead_end", friend)
	box.join("quiet", other)
	var went := []
	box.wants_to_go.connect(func(to): went.append(to))
	check(box.travel("dead_end", "map_2") != "", "not without a battle")
	battle._engine = RefCounted.new()
	check(box.travel("dead_end", "map_2") != "", "nor before it is ready")
	check(await box.ready(s, {"carried": {"dead_end": {"echo": ["door"]}}}) == "", "ready")
	check(friend.heard[-1][1].carried == {"echo": ["door"]} and other.heard[-1][1].carried == {}, "each gets its own from the map before")
	check(box.travel("nobody", "map_2") != "" and box.travel("dead_end", "map_9") == "There is no such map." and box.travel("dead_end", "map_2", {"x": friend}) != "" and went.is_empty(), "what doesn't work")
	var carry := {"echo": ["door", "car"]}
	check(box.travel("dead_end", "map_2", carry) == "", "on the way")
	check(went == [{"scenario": "map_2", "carry": {"dead_end": {"echo": ["door", "car"]}}, "windows": {}}], "what goes along: %s" % [went])
	carry.echo.clear()
	check(went[0].carry.dead_end.echo.size() == 2, "a copy")
	check(box.travel("quiet", "map_2") != "", "only once")
	box.left()
	await box.ready(s, {})
	check(box.travel("quiet", "map_2") == "" and went.size() == 2, "and from there again")


func test_what_goes_along_in_a_save() -> void:
	var one := story()
	one.start["carry"] = {"dead_end": {"echo": [1, 2]}}
	check(saves.write_notes(one, "0123456789abcdef") == "", "written")
	check(saves.read_notes("0123456789abcdef").start.carry == {"dead_end": {"echo": [1, 2]}}, "read")
	check(not FileAccess.get_file_as_string(HERE + "/0123456789abcdef.json").contains("echo"), "the page's note does without it")
	one.start["carry"] = {"dead_end": 5}
	saves.write_notes(one, "0123456789abcdef")
	check(saves.read_notes("0123456789abcdef") == {}, "damaged")


func test_windows_in_a_save() -> void:
	var seats := {"medic": {}, "scout": {}, "lead": {}}
	check(saves.windows_of({}, seats) == {} and saves.windows_of({"windows": 5}, seats) == {}, "older and damaged saves")
	check(saves.windows_of({"windows": {"medic": {"a": {"x": 1}}, "scout": {"a": 3}, 4: {}, "lead": [], "gone": {"a": {}}}}, seats) == {"medic": {"a": {"x": 1}}}, "only what is whole, and only roles that there are")
	check(saves.windows_of({"windows": {"medic": {"a": {"x": "x".repeat(600000)}}, "scout": {"a": {"x": "x".repeat(600000)}}}}, seats).keys() == ["medic"], "one limit for all together")


func test_the_checker() -> void:
	for x in [[{}, 0], [{"with_mods": {"dead_end": {}}, "saved_as": "notes"}, 0], [{"saved_as": "battle"}, 0], [{"saved_as": "flash"}, 1], [{"saved_as": 5}, 1], [{"colours": "by_side"}, 0], [{"colours": "red"}, 1], [{"colours": []}, 1], [{"losses": false}, 0], [{"losses": true}, 0], [{"losses": "no"}, 1], [{"losses": 0}, 1], [{"with_mods": []}, 1],
			[{"with_mods": {"../x": {}}}, 1], [{"with_mods": {"a": 5}}, 1], [{"with_mods": {"a": {"b": "x".repeat(70000)}}}, 1], [{"with_mods": {"a": {"b": range(6000)}}}, 1],
			[{"with_mods": {"a": {}, "b": {}, "c": {}, "d": {}, "e": {}, "f": {}, "g": {}, "h": {}, "i": {}}}, 1]]:
		var reader: RefCounted = load(HOME + "format/reader.gd").new()
		reader.words_list = words
		reader.open("res://dev/tests/night_bridge")
		reader.scenarios.bridge.merge(x[0], true)
		var checker: RefCounted = load(HOME + "format/checker.gd").new()
		checker.setup(reader, saves.load_part)
		checker.check()
		var wrong: Array = checker.stops("bridge")
		check((wrong.size() > 0) == (x[1] > 0), "%s: %s" % [str(x[0]).left(60), wrong.map(func(f): return f.text).slice(0, 2)])
