extends SceneTree
# Tests of what the Scenarios page gets to see, of the player's progress and of the copy of their saved war. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/library.gd [-- a part of a test's name, and a number for other dice]
# Any script error counts as a failure, also with damaged packs.

const HOME := "res://scenario_box/"
const BATTLES := "res://scenario_box/examples/small_battles"
const PACKS := ["res://dev/tests/night_bridge", "res://dev/tests/waves", "res://dev/tests/lookout", BATTLES, "res://test_scenarios/test_range"]
const HERE := "user://library_test"

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

var catcher := Catcher.new()
var words := {}
var ran := 0
var bad := 0


func _initialize() -> void:
	OS.add_logger(catcher)
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			catcher.errors.clear()
			remove(HERE)
			DirAccess.make_dir_recursive_absolute(HERE)
			var before := bad
			await call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	remove(HERE)
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func same(a, b, what: String) -> void:
	check(a == b, "%s: %s, and should be %s" % [what, str(a), str(b)])


func library() -> RefCounted:
	var lib = load(HOME + "format/library.gd").new()
	lib.load_part = func(path): return load(HOME + path)
	lib.words_list = words
	lib.progress_file = HERE + "/progress.json"
	lib.campaign_file = HERE + "/campaigns.json"
	lib.patience = 60000
	return lib


func copied(from: String, name: String) -> String:
	copy(from, HERE + "/" + name)
	return HERE + "/" + name


func copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from + "/" + f, to + "/" + f)        # as a text, a picture would break
	for d in DirAccess.get_directories_at(from):
		copy(from + "/" + d, to + "/" + d)


func remove(folder: String) -> void:
	if DirAccess.dir_exists_absolute(folder):
		for f in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder + "/" + f)
		for d in DirAccess.get_directories_at(folder): remove(folder + "/" + d)
		DirAccess.remove_absolute(folder)


func put(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func read(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))


# --- The page

## Packs damaged in many ways, shown on the page: every one of their scenarios is looked at.
func test_damaged_packs_on_the_page() -> void:
	var args := OS.get_cmdline_user_args()
	var dice := RandomNumberGenerator.new()
	dice.seed = int(args[1]) if args.size() > 1 else 5
	var odd := [null, true, 0, -1, 2.5, "@INF@", 1e300, "", "x", "won", [], {}, [1], ["x"], [1, "x"], [[]], {"a": 1}, {"a": {}}, "@x", "x".repeat(3000), [{"a": []}], 1e18]
	var lib := library()
	var screens = load(HOME + "screens/screens.gd").new()
	screens.setup(func(file): return load(HOME + "screens/" + file), read(HOME + "text/en.json"))
	root.add_child(screens)
	await process_frame
	var seen := []
	for i in 400:
		var from: String = PACKS[i % PACKS.size()]
		var to := copied(from, "pack")
		var files := ["pack.json", "mod.json"]
		for folder in ["scenarios", "campaigns", "text"]:
			for f in DirAccess.get_files_at(to.path_join(folder)):
				files.append(folder + "/" + f)
				if folder == "scenarios":
					files.append(folder + "/" + f)
		for k in dice.randi_range(1, 3):
			var file: String = to + "/" + files[dice.randi() % files.size()]
			var data = read(file)
			if data != null:
				damage(data, dice, odd)
				put(file, JSON.stringify(data).replace("\"@INF@\"", "1e999"))
		var id: String = "pack"
		var progress := {}
		for f in DirAccess.get_files_at(to + "/scenarios"):
			progress[id + "/" + f.get_basename()] = {"times": 2, "won": true, "best": 100.0, "endings": ["won", "x"]}
		damage(progress, dice, odd)
		put(HERE + "/progress.json", JSON.stringify(progress).replace("\"@INF@\"", "1e999"))
		catcher.errors.clear()
		var entries: Array = lib.entries([{"folder": to, "name": "Damaged"}], [])
		screens.show_page(entries)
		for n in entries.size():
			screens._page.choose(n)
			await process_frame
		# A file that isn't JSON is told by Godot itself, too.
		for text in catcher.errors.filter(func(e): return not e.begins_with("core/")):
			if not text in seen:
				seen.append(text)
				check(false, "damage %d: %s" % [i, text])
		remove(to)
	catcher.errors.clear()
	screens.queue_free()
	check(seen.is_empty(), "%d kinds of script errors" % seen.size())


## A mistake in one scenario stops that one, and nothing else. The battle asks the same question (`stops`).
func test_a_mistake_stops_only_its_own_scenario() -> void:
	var to := copied(PACKS[0], "pack")
	var s = read(to + "/scenarios/long_way.json")
	s["title"] = "@no_such_text"
	put(to + "/scenarios/long_way.json", JSON.stringify(s))
	var checker = checked(to)
	same(checker.stops("bridge"), [], "what stops the other one")
	check(checker.stops("long_way").size() > 0, "the mistake stops its own scenario")
	same(shown(to), {"bridge": false, "long_way": true}, "which are broken")
	var pack = read(to + "/pack.json")
	pack["people"]["hale"]["name"] = "@no_such_text"
	put(to + "/pack.json", JSON.stringify(pack))
	check(checked(to).stops("bridge").size() > 0, "a mistake in pack.json stops all of them")


## What can't be shown is named with its reason. It never just isn't there.
func test_nothing_is_left_out_silently() -> void:
	var to := copied(BATTLES, "pack")
	var pack = read(to + "/pack.json")
	var all := {}
	for n in pack["scenarios"]:
		all[n] = n == pack["scenarios"][0]
	put(to + "/scenarios/%s.json" % pack["scenarios"][0], "{ \"format\": 1, ")
	same(shown(to), all, "with a file that breaks off")
	copy(BATTLES + "/scenarios", to + "/scenarios")
	var file := "scenarios/%s.json" % pack["scenarios"].pop_front()
	put(to + "/pack.json", JSON.stringify(pack))
	check(checked(to).found.any(func(f): return f.level != "error" and f.file == file and f.text.contains("doesn't name")), "the checker tells of a scenario that nobody named")
	pack["scenarios"] = []
	put(to + "/pack.json", JSON.stringify(pack))
	var entries: Array = library().entries([{"folder": to, "name": "Pack"}], [])
	check(entries.size() == 1 and not entries[0].problems.is_empty(), "a pack that names none of its scenarios is shown with the reason")


func checked(folder: String) -> RefCounted:
	var reader = load(HOME + "format/reader.gd").new()
	var checker = load(HOME + "format/checker.gd").new()
	reader.words_list = words
	reader.open(folder)
	checker.setup(reader, func(path): return load(HOME + path))
	checker.check()
	return checker


func shown(folder: String) -> Dictionary:
	var out := {}
	for e in library().entries([{"folder": folder, "name": "Pack"}], []):
		out[e.scenario] = e.problems.any(func(p): return not p.contains("chosen a map"))
	return out


## The page checks every pack when it opens, also a stranger's. So none may keep it busy for long.
# The sketch may not give away what is only found out during the battle.
func test_the_sketch_keeps_secrets() -> void:
	var lib := library()
	var s := {"seats": {"one": {"side": "west"}}, "places": {"camp": {"at": [0, 0]}, "hill": {"at": [9, 9]}, "wood": {"at": [5, 5]}, "ambush": {"at": [7, 7]}, "later": {"at": [3, 3]}, "road": {"path": [[0, 0], [9, 9]]}},
		"groups": {"a": {"side": "west", "at": "camp"}, "b": {"side": "east", "at": "ambush"}, "c": {"side": "west", "at": "later", "waits": true}},
		"goals": {"take": {"place": "hill"}, "then": {"place": "later", "after": "take"}, "more": {"place": "later", "waits": true}, "theirs": {"place": "ambush", "side": "east"}}}
	var plan: Dictionary = lib.plan_of("x", s, "one")
	same(plan.places.keys(), ["camp", "hill"], "where they start and where they have to go")
	same(plan.goals, ["hill"], "goals from the start")
	s["briefing"] = [{"say": "x", "look": "wood"}, {"draw": "arrow", "from": "camp", "to": "road"}, 5, {"look": [1]}]
	same(lib.plan_of("x", s, "one").places.keys(), ["camp", "hill", "wood", "road"], "and what the briefing speaks of")
	same(lib.plan_of("x", {}, "").places, {}, "a scenario without anything")
	s.groups["only_easy"] = {"side": "west", "units": ["mg"], "at": "camp", "with": {"difficulty": ["easy"]}}
	same("only_easy" in lib.plan_of("x", s, "one").groups, false, "a group that is only there on easy isn't in the sketch")
	s.level = "easy"
	same("only_easy" in lib.plan_of("x", s, "one").groups, true, "but on easy it is")
	var says := func(t: Variant) -> String: return str(t)
	s.places["mill"] = {"at": [9, 9]}
	s["events"] = {"first": {"when": {"after": "0:02"}, "do": [{"mark": "The mill", "place": "mill"}, {"mark": "For them", "place": "wood", "to": "east"}, {"mark": "{left} left", "place": "road"}]},
		"later": {"when": {"after": "4:00"}, "do": [{"mark": "Ambush", "place": "road"}]}, "perhaps": {"when": {"after": "0:02"}, "if": {"value": "x"}, "do": [{"mark": "Maybe", "place": "road"}]}}
	same(lib.plan_of("x", s, "one", says).names, {"mill": "The mill"}, "names that stand on the map at once, and nothing that comes later or is for others")
	check("mill" in lib.plan_of("x", s, "one", says).places, "such a place is on the sketch")
	s.briefing.append_array([{"draw": "circle", "at": "wood", "text": "The wood"}, {"draw": "circle", "at": "mill", "text": "Old name"}, {"draw": "circle", "at": "road", "text": "Theirs", "to": "east"}])
	same(lib.plan_of("x", s, "one", says).names, {"wood": "The wood", "mill": "The mill"}, "and what the briefing writes there")
	s.erase("level")
	s.groups["easy"] = {"side": "west", "at": "road", "with": {"difficulty": "easy"}}
	check(not lib.plan_of("x", s, "one").groups.has("easy"), "nobody who is only there on another difficulty")
	var three := {"seats": {"a": {"side": "west"}, "b": {"side": "west"}, "c": {"side": "west", "if_empty": "b"}, "d": {"side": "west", "if_empty": "ai"}, "e": {"side": "east"}}}
	same(lib.led_with(three, "a"), ["a", "b", "c"], "alone they lead the men of every role on their side, but not what the AI gets")
	same(lib.led_with(three, "b", ["a", "b"]), ["b", "c"], "with others only what falls to them")
	same(lib.led_with(three, "a", ["a", "b"]), ["a"], "and nothing that goes to somebody else")
	same(lib.led_with({"seats": {"a": {"side": "west", "if_empty": "b"}, "b": {"side": "west", "if_empty": "a"}, "c": {"side": "west"}}}, "c"), ["a", "b", "c"], "roles that stand in for each other fall to whoever is there")
	# The page and the story engine have to agree about it, for every number of players.
	for pack in ["side_by_side", "face_to_face"]:
		var folder: String = "res://scenario_box/examples/%s/scenarios" % pack
		for file in DirAccess.get_files_at(folder):
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))
			var engine = load("res://scenario_box/story/engine.gd").new()
			engine.s = data
			var names: Array = data.seats.keys()
			for count in range(1, names.size() + 1):
				var there := names.slice(0, count)
				engine._m = {"seats": {}}
				for one in names:
					engine._m.seats[one] = "player" if one in there else "empty"
				for one in there:
					same(lib.led_with(data, one, there), names.filter(func(x: String) -> bool: return engine._who_has(x) == one), "%s: whom %s leads with %d there, as in the story" % [file, one, count])
	s.places.hill["name"] = "The hill"
	s.places.ambush["name"] = "Ambush"
	s.places.camp["name"] = "Camp"
	same(lib.plan_of("x", s, "one", says).names, {"wood": "The wood", "mill": "The mill", "hill": "The hill"}, "a goal's place has the name from its maker, and only those of which players hear")


# Whoever plays alone reads whether somebody leads the other side.
func test_who_leads_the_others() -> void:
	var lib := library()
	var event := {"when": {"players": "east", "at_most": 0.0}, "do": []}
	check(lib._ai_leads({"events": {"a": event}}, ["east"]), "an event waits for a side without players")
	check(lib._ai_leads({"events": {"a": {"when": {"all": [event.when, {"after": "0:30"}]}}}}, ["east"]), "also together with something else")
	check(not lib._ai_leads({"events": {"a": event}}, ["east", "west"]), "not if only one side is thought of")
	check(not lib._ai_leads({"events": 5}, ["east"]) and not lib._ai_leads({"events": {"a": {"when": {"all": [3], "players": 4}}}}, ["east"]), "a damaged scenario")


# A role that leads only from above: whoever plays alone may choose it, but nobody gets it without being asked.
func test_a_role_from_above() -> void:
	var lib := library()
	var god := {"name": "God", "gods_eye": "yes"}
	var one := {"side": "west", "name": "One"}
	same(lib.first_seat({"seats": {"god": god, "one": one}}), "one", "the first with a side")
	same(lib.first_seat({"seats": {"god": god}}), "god", "or the only one there is")
	same(lib._alone_as({"seats": {"god": god, "one": one, "two": one}}), ["god", "one"], "who can be chosen alone")
	var folder := copied("res://dev/tests/roles", "above")
	var file := folder + "/scenarios/ridge.json"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	s.seats = {"god": god}.merged(s.seats)
	FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(s, "", false))
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = words
	reader.open(folder)
	var e := {"seats": 3}
	lib._tell_of_it(e, reader.scenarios.ridge, reader)
	same([e.versus, e.players, e.alone_as.map(func(x): return x.seat)], [false, [1, 3], ["god", "commander"]], "what the page says of it")
	same(reader.for_play("ridge").seats.god.side, "", "in a battle everybody can ask for its side")
	check(not reader.scenarios.ridge.seats.god.has("side"), "but the scenario stays as it was written")


func test_huge_packs_are_quick() -> void:
	var many := {}
	for i in 20000:
		many["n%d" % i] = {"side": "us", "units": 1, "at": "n%d" % (i + 1)}
	for part in ["groups", "places", "events", "people"]:
		var to := copied(PACKS[0], "pack")
		var s = read(to + "/scenarios/bridge.json")
		s[part] = many
		put(to + "/scenarios/bridge.json", JSON.stringify(s))
		quick(to, part)
		remove(to)
	var to := copied(PACKS[0], "pack")
	var file: String = DirAccess.get_files_at(to + "/campaigns")[0]
	var c = read(to + "/campaigns/" + file)
	c["missions"] = many
	put(to + "/campaigns/" + file, JSON.stringify(c))
	quick(to, "missions of a campaign")


## Any number of remarks may stand before a mistake. The mistake still stops its scenario, or the engine would get it.
func test_remarks_hide_no_mistakes() -> void:
	var many := {}
	for i in 600:
		many["unknown_%d" % i] = 1
	var to := copied(PACKS[0], "pack")
	for n in ["bridge", "long_way"]:
		var s = read(to + "/scenarios/%s.json" % n)
		s.merge(many)
		s["events"]["broken"] = {"when": {"no_such_word": 1}, "do": [{"talk": 5}]}
		put(to + "/scenarios/%s.json" % n, JSON.stringify(s))
	same(shown(to), {"bridge": true, "long_way": true}, "broken behind 600 remarks each")
	copy(PACKS[0], to)
	var s = read(to + "/scenarios/bridge.json")
	s["map"].merge(many)
	s["map"]["works"] = {"ditch": {"kind": "trench", "points": "x"}}
	put(to + "/scenarios/bridge.json", JSON.stringify(s))
	same(shown(to), {"bridge": true, "long_way": false}, "broken behind 600 remarks about the map")
	# The same mistakes with and without remarks around them.
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for i in 40:
		copy(PACKS[0], to)
		s = read(to + "/scenarios/bridge.json")
		damage(s, dice, [null, 0, "", "x", [], {}, [1], {"a": 1}])
		put(to + "/scenarios/bridge.json", JSON.stringify(s))
		var before: bool = checked(to).stops("bridge").is_empty()
		put(to + "/scenarios/bridge.json", JSON.stringify(many.merged(s)))
		same(checked(to).stops("bridge").is_empty(), before, "damage %d, good behind 600 remarks" % i)


## A sound or picture that is missing or damaged is a mistake for the maker, and everybody else plays without it. What isn't even
## the name of one still stops the mission.
func test_missing_files_stop_nobody() -> void:
	var to := copied(PACKS[0], "pack")
	var written = read(to + "/scenarios/bridge.json")
	var with := func(music, voice, face) -> RefCounted:
		var s = written.duplicate(true)
		s["music"] = {"calm": {"files": ["media/gone.ogg", music], "for": "battle"}}
		s["sounds"] = {"rain": {"file": "media/rain.wav", "for": "battle"}}
		s["people"] = {"new_man": {"name": "Pvt. New", "side": "west", "picture": face}}
		s["talks"]["lost"] = {"lines": [{"who": "hale", "say": "Hello.", "voice": voice}]}
		put(to + "/scenarios/bridge.json", JSON.stringify(s))
		return checked(to)
	DirAccess.make_dir_recursive_absolute(to + "/media")
	put(to + "/media/broken.ogg", "This is no sound.")
	var got: RefCounted = with.call("media/broken.ogg", "media/hello.mp3", "media/new_man.png")
	var named: Array = got.found.filter(func(f): return f.level == "error").map(func(f): return f.where)
	named.sort()
	same(named, ["music.calm.files[0]", "music.calm.files[1]", "people.new_man.picture", "sounds.rain.file", "talks.lost.lines[0].voice"], "the maker hears of each")
	same(got.stops("bridge"), [], "and it can be played")
	same(shown(to), {"bridge": false, "long_way": false}, "also from the page")
	for odd in [7, null, {}, "", "media/calm", "media/calm.exe", "../calm.ogg", "media/../../calm.ogg", "/media/calm.ogg", "media/../calm.png"]:
		check(not with.call(odd, "media/a.mp3", "media/a.png").stops("bridge").is_empty(), "music called %s stops it" % [odd])
		check(not with.call("media/a.ogg", odd, "media/a.png").stops("bridge").is_empty(), "a voice called %s stops it" % [odd])
		check(not with.call("media/a.ogg", "media/a.mp3", odd).stops("bridge").is_empty(), "a picture called %s stops it" % [odd])
	check(not with.call("media/a.png", "media/a.mp3", "media/a.png").stops("bridge").is_empty(), "a picture is no music")
	# Behind hundreds of missing sounds a real mistake still counts.
	var s = written.duplicate(true)
	s["talks"]["lost"] = {"lines": range(600).map(func(_i): return {"who": "hale", "say": "Hello.", "voice": "media/gone.ogg"})}
	s["events"]["zz_broken"] = {"when": {"no_such_word": 1}, "do": [{"talk": 5}]}
	put(to + "/scenarios/bridge.json", JSON.stringify(s))
	check(not checked(to).stops("bridge").is_empty(), "broken behind 600 missing sounds")


## Files made to keep the page busy. Before the limits, most of these took from twenty seconds to more than a minute.
func test_hostile_packs_are_quick() -> void:
	var list := func(n: int, what: Callable) -> Array: return range(n).map(what)
	var named := func(n: int, what: Callable) -> Dictionary:
		var out := {}
		for i in n:
			out["n%d" % i] = what.call(i)
		return out
	for text in ["{\"a\":\"" + "\\\"".repeat(900000), "{" + "\"a\":1,".repeat(290000) + "\"b\":1}"]:
		var to := copied(PACKS[0], "pack")
		put(to + "/scenarios/bridge.json", text)
		quick(to, "quotes or entries with one name")
		same(shown(to).get("bridge"), true, "a file of nothing but quotes, or one name, is broken")
	var hold := {"when": {"after": "0:10"}, "do": [{"wait": "0:01"}]}
	var scenarios := {
		"stages": {"stages": list.call(100000, func(i): return "s%d" % i), "events": named.call(300, func(_i): return {"when": {"after": "0:10"}, "stage": "s1", "do": list.call(100, func(_k): return {"stage": "s2"})})},
		"units and people of one group": {"people": {"p": {"name": "A", "soldier": true}}, "groups": {"g": {"side": "us", "units": list.call(60000, func(_i): return "truck"), "people": list.call(60000, func(_i): return "p")}}},
		"own steps that use each other": {"own_steps": named.call(1000, func(i): return {"blanks": {}, "do": list.call(60, func(k): return {"use": "n%d" % ((i * 7 + k * 13) % 1000)})})},
		"who gives up": {"people": {"p": {"name": "A", "soldier": true}}, "events": {"e": {"when": {"any": list.call(40000, func(_i): return {"dead": "p"})}, "do": list.call(30000, func(_i): return {"surrender": "p"})}}},
		"names in steps": {"events": {"e": {"when": {"after": "0:10"}, "do": list.call(30000, func(i): return {"let": "a%d" % i, "to": 1}) + list.call(20000, func(_i): return {"if": {}, "then": []})}}},
	}
	scenarios.merge({
		"groups and unknown words": {"lists": {"l": list.call(40, func(i): return "n%d" % i)}, "groups": named.call(200, func(_i): return {"side": "us", "units": ["truck"], "waits": true}),
			"events": {"e": {"when": {"after": "0:10"}, "do": [{"each": {"list": "l"}, "as": "g", "do": [named.call(80000, func(_i): return "$g").merged({"send": "$g"})]}]}}},
		"blanks of one own step": {"own_steps": {"u": {"blanks": named.call(20000, func(_i): return "text"), "do": [{"wait": "0:01"}]}}, "events": {"e": {"when": {"after": "0:10"}, "do": list.call(20000, func(_i): return {"use": "u"})}}},
		"endings and moments": {"endings": named.call(1000, func(_i): return {"result": "won", "title": "x", "text": "x"}), "music": {"m": {"file": "x.ogg", "for": list.call(150000, func(_i): return "won")}}},
		"people in one post": {"people": {"p": {"name": "A", "soldier": true}}, "posts": {"p": {"side": "us", "held_by": ["q"] + list.call(150000, func(_i): return "p")}}},
		"places that name one text": {"values": named.call(100, func(_i): return {"type": "number", "start": 1}), "people": named.call(1000, func(_i): return {"name": "@much", "soldier": true}),
			"talks": named.call(400, func(_i): return {"lines": list.call(100, func(_k): return {"who": "n1", "say": "@much"})})},
	})
	for what in scenarios:
		var to := copied(PACKS[0], "pack")
		if what == "places that name one text":
			var languages: Array = list.call(40, func(i): return "l%s%s" % [char(97 + i / 26), char(97 + i % 26)])
			put(to + "/pack.json", JSON.stringify(read(to + "/pack.json").merged({"languages": languages}, true)))
			for l in languages:
				put(to + "/text/%s.json" % l, JSON.stringify({"much": "".join(list.call(100, func(i): return "{n%d}" % i))}))
		var s = read(to + "/scenarios/bridge.json")
		s.merge(scenarios[what], true)
		put(to + "/scenarios/bridge.json", JSON.stringify(s))
		quick(to, what)
		remove(to)
	var packs := {
		"scenarios": list.call(100000, func(i): return "s%d" % i),
		"languages": ["en"] + list.call(100000, func(i): return "l%d" % i),
		"people": named.call(40000, func(_i): return {"name": "A"}),
	}
	for what in packs:
		var to := copied(PACKS[0], "pack")
		var pack = read(to + "/pack.json")
		pack[what] = packs[what]
		put(to + "/pack.json", JSON.stringify(pack))
		var s = read(to + "/scenarios/bridge.json")
		s["events"].merge(named.call(200, func(_i): return hold.merged({"when": {"any": list.call(100, func(_k): return {"dead": "p1"})}}, true)))
		put(to + "/scenarios/bridge.json", JSON.stringify(s))
		quick(to, what)
		check(not library().entries([{"folder": to, "name": "Huge"}], [])[0].problems.is_empty(), "too many %s are refused" % what)
		remove(to)


## Every file may be small enough, and all of them together still too much.
func test_a_pack_has_a_limit_as_a_whole() -> void:
	var to := copied(PACKS[0], "pack")
	var pack = read(to + "/pack.json")
	for i in 10:
		pack["scenarios"].append("more_%d" % i)
		put(to + "/scenarios/more_%d.json" % i, "{\"format\": 1, \"x\": \"%s\"}" % "x".repeat(1000000))
	put(to + "/pack.json", JSON.stringify(pack))
	var checker = checked(to)
	same(checker.stops("bridge"), [], "what was read before the limit can still be played")
	check(checker.stops("more_9").any(func(f): return f.text.contains("too large together")), "what comes after it is named")
	to = copied(PACKS[0], "folders")
	for i in 2100:
		DirAccess.make_dir_absolute(to + "/f%d" % i)
	check(checked(to).found.any(func(f): return f.level == "error" and f.text.contains("files and folders")), "folders count, too")


func test_a_huge_mod_json_is_left_alone() -> void:
	var to := copied(PACKS[0], "pack")
	var lib := library()
	same(lib.mod_in(to).get("id"), read(to + "/mod.json").id, "a normal one")
	put(to + "/mod.json", JSON.stringify({"id": "x", "depends": range(20000).map(func(i): return "mod_%d" % i)}))
	same(lib.mod_in(to), {}, "a huge one")
	put(to + "/mod.json", JSON.stringify({"id": "x", "depends": range(1000).map(func(i): return "mod_%d" % i)}))
	same(lib._shelf().card(to).needs.size(), 50, "mods it can need")


## A big pack is checked beside the game. Until that is done nothing of it can be seen or played, and the player needn't wait.
func test_checked_beside_the_game() -> void:
	var big := copied(PACKS[0], "big")
	var s = read(big + "/scenarios/bridge.json")
	for i in 150:
		s["events"]["more_%d" % i] = {"when": {"after": "0:10"}, "do": range(150).map(func(_k): return {"show": "x", "at": [0, 0]})}
	put(big + "/scenarios/bridge.json", JSON.stringify(s))
	var small := copied(PACKS[1], "small")
	var places := [{"folder": big, "name": "Big"}, {"folder": small, "name": "Small"}]
	var lib := library()
	lib.reader_for(small)
	load(HOME + "format/check_job.gd").new().begin(small, [], words, lib.load_part)          # loads the scripts
	var all_words := hash(words)
	lib.patience = 0
	var from := Time.get_ticks_msec()
	var list: Array = lib.entries(places, [])
	check(Time.get_ticks_msec() - from < 150, "the list is there at once: %d ms" % (Time.get_ticks_msec() - from))
	same(list.map(func(e): return [e.pack, e.scenario, e.title, e.checking]), [[big, "", "Big", "waits"], [small, "", "Small", "waits"]], "only the names of the mods are known")
	check(list.all(func(e): return not e.problems.is_empty() and not e.has("plan")), "and nothing of it can be played")
	same(lib.checked(places[0]), null, "nobody gets the pack")
	var longest := 0
	var done := []
	var until := Time.get_ticks_msec() + 60000
	while done.size() < 2 and Time.get_ticks_msec() < until:
		from = Time.get_ticks_usec()
		if lib.tick():
			list = lib.entries(places, [], false)
			for e in list:
				if not e.has("checking") and not e.pack in done:
					done.append(e.pack)
		longest = maxi(longest, Time.get_ticks_usec() - from)
		await process_frame
	same(done, [small, big], "the small one comes first")
	check(longest < 100000, "no frame waits for it: %d us" % longest)
	same(hash(words), all_words, "the list of words is only read")
	check(lib.checked(places[1]).good and lib.reader_for(small) == lib.checked(places[1]).reader, "what was checked is what is played")
	from = Time.get_ticks_msec()
	lib.entries(places, [])
	check(Time.get_ticks_msec() - from < 300, "nothing is checked twice: %d ms" % (Time.get_ticks_msec() - from))
	# A file that changes makes it unknown again, also between the page and Play.
	s["title"] = "Something else entirely"
	put(big + "/scenarios/bridge.json", JSON.stringify(s))
	same(lib.checked(places[0]), null, "a changed file isn't what was checked")
	same(lib.entries(places, [], false)[0].checking, "waits", "and the page says so")
	# The player doesn't want to wait.
	lib.tick()
	same(lib.entries(places, [], false)[0].checking, "now", "it is checked anew")
	lib.skip(big)
	same(lib.entries(places, [], false)[0].checking, "stopped", "until the player stops it")
	lib.patience = 1500
	same(lib.entries(places, [])[0].checking, "stopped", "it stays like that")
	same(lib.checked(places[0]), null, "and can't be played")
	# Whoever leaves the page doesn't have a check going on in a battle. Asking for one brings it back.
	lib.want(places[0])
	lib.rest()
	until = Time.get_ticks_msec() + 60000
	while lib.checked(places[0]) == null and Time.get_ticks_msec() < until:
		lib.tick()
		OS.delay_msec(1)
	check(lib.checked(places[0]) != null and lib.checked(places[0]).reader.scenarios.bridge.title == s.title, "one that somebody waits for goes on")
	put(big + "/scenarios/bridge.json", JSON.stringify(s) + " ")
	lib.want(places[0])
	lib.rest(true)
	lib.tick()
	same(lib._known[big].is, "waits", "unless they have left as well")
	lib = library()
	lib.patience = 0
	lib.entries(places, [])
	lib.tick()
	lib.rest()
	lib.tick()
	check(lib._known.values().all(func(k): return k.is == "waits"), "the others rest")
	# The mod can be switched off in the middle of it.
	lib.entries(places, [], false)
	lib.tick()
	from = Time.get_ticks_msec()
	lib = null
	check(Time.get_ticks_msec() - from < 3000, "it ends with the mod: %d ms" % (Time.get_ticks_msec() - from))


## Open packs take a lot of memory, so only some stay open. Their entries stay.
func test_checked_before_the_page_opens() -> void:
	var lib = library()
	var places := [{"folder": PACKS[0], "name": "Night Bridge"}, {"folder": "res://not_there", "name": "Nothing"}]
	lib.prepare(places)
	check(lib.is_busy(), "it begins before anybody asks for the list")
	var until := Time.get_ticks_msec() + 60000
	while lib.is_busy() and Time.get_ticks_msec() < until:
		lib.tick()
		OS.delay_msec(1)
	lib.rest()
	lib.patience = 0
	check(not lib.entries(places, []).any(func(e): return e.has("checking")), "and then the page has everything at once")
	lib = library()
	lib.prepare(places)
	lib.rest()
	lib.tick()
	check(not lib._known.values().any(func(k): return k.is == "now"), "a battle that begins meanwhile has the cores for itself")


func test_not_every_pack_stays_open() -> void:
	var places := []
	for i in 4:
		var to := copied(PACKS[1], "pack%d" % i)
		put(to + "/text/xx.json", "{\"x\": \"%s\"}" % "x".repeat(1900000))
		places.append({"folder": to, "name": str(i)})
	var lib := library()
	var list: Array = lib.entries(places, [])
	check(lib._known.values().filter(func(k): return k.job != null).size() in [1, 2], "some were closed")
	same(lib.entries(places, []), list, "and the list is the same")
	var closed: Array = places.filter(func(p): return lib.checked(p) == null)
	check(not closed.is_empty(), "a closed one isn't there for playing")
	lib.want(closed[0])
	check(lib.entries(places, [], false).any(func(e): return e.pack == closed[0].folder and e.get("checking") == "now" and e.scenario != "" and not e.problems.is_empty()), "it is checked again, and its name stays")
	lib.entries(places, [])
	check(lib.checked(closed[0]) != null, "then it can be played")


## The player changes the language while packs are open or closed, or a mod comes that one needs.
func test_the_list_in_another_language() -> void:
	var to := copied(PACKS[1], "speaks")
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(to + "/pack.json"))
	pack.languages = ["en", "fr"]
	put(to + "/pack.json", JSON.stringify(pack))
	put(to + "/mod.json", JSON.stringify({"id": "speaks", "depends": ["scenario_box", "other"]}))
	var lib := library()
	var place := {"folder": to, "name": "Speaks"}
	var n: String = pack.scenarios[0]
	var title: String = JSON.parse_string(FileAccess.get_file_as_string("%s/scenarios/%s.json" % [to, n])).title
	put(to + "/text/fr.json", JSON.stringify({title.trim_prefix("@"): "Le pont"}))
	var says := func(installed := []) -> Array:
		var e: Dictionary = lib.entries([place], installed).filter(func(x): return x.scenario == n)[0]
		return [e.title, e.lacks]
	var english: String = says.call()[0]
	for closed in [false, true]:
		for code in ["fr", "it"]:
			if closed:
				lib._give_up(lib._known[to])
			lib.language = code
			same(says.call()[0], "Le pont" if code == "fr" else english, "%s, %s" % [code, "closed" if closed else "open"])
	lib._give_up(lib._known[to])
	same(says.call(["other"])[1], [], "a mod that came meanwhile isn't missing any more")


class Saves extends RefCounted:
	var clock = null
	func all_of(_id: String, scenario: String) -> Array:
		return [{"slot": "a", "made": clock, "clock": clock, "start": {}, "seats": []}] if clock != null and scenario == "bridge" else []
	func fits(_note: Dictionary, _s: Dictionary) -> bool:
		return true
	func is_for_lobby(_note: Dictionary, _s: Dictionary) -> bool:
		return false


## A battle is saved or deleted while its pack is closed.
func test_a_save_of_a_closed_pack() -> void:
	var to := copied("res://dev/tests/night_bridge", "keeps")
	var lib := library()
	lib.saves = Saves.new()
	var says := func() -> Variant:
		if lib._known.has(to):
			lib._give_up(lib._known[to])
		lib.entries([{"folder": to, "name": "Keeps"}], [])
		var list: Array = lib.entries([{"folder": to, "name": "Keeps"}], [])
		return list.filter(func(e): return e.scenario == "bridge")[0].get("saved", {}).get("time")
	same(says.call(), null, "nothing is saved")
	lib.saves.clock = 12.5
	same(says.call(), 12.5, "then it is")
	lib.saves.clock = 20.0
	same(says.call(), 20.0, "later")
	lib.saves.clock = null
	same(says.call(), null, "and it was deleted")


## A pack that is updated or removed in the game while it is being checked.
func test_a_pack_is_let_go() -> void:
	var to := copied(PACKS[1], "goes")
	put(to + "/text/xx.json", "{\"x\": \"%s\"}" % "x".repeat(1900000))
	var lib := library()
	var place := {"folder": to, "name": "Goes"}
	lib.want(place)
	check(lib._known[to].is == "now", "it is being checked")
	lib.let_go_of(to)
	check(lib._ending.all(func(job): return job.is_done()) and not lib._known.has(to), "nobody reads in it any more")
	DirAccess.rename_absolute(to, to + "_away")
	same(lib.entries([place], []), [], "it is gone from the list")
	DirAccess.rename_absolute(to + "_away", to)
	check(lib.entries([place], []).all(func(e): return not e.has("checking")), "and comes back checked")


func quick(folder: String, what: String) -> void:
	var from := Time.get_ticks_msec()
	var entries: Array = library().entries([{"folder": folder, "name": "Huge"}], [])
	var took := Time.get_ticks_msec() - from
	check(took < 15000, "%s take %d ms" % [what, took])
	check(not entries.is_empty(), "the pack with many %s is on the page" % what)


# --- What the player keeps

func test_progress() -> void:
	var lib := library()
	check(not lib.has_played(), "nobody has played anything")
	check(lib.remember("p", "a", "won", true, 90.0), "it is written down")
	check(lib.has_played() and library().has_played(), "now somebody has, also in the next game")
	check(lib.remember("p", "a", "lost", false, 10.0), "and again")
	check(library().remember("p", "b", "won", true, 5.0), "by the next game, too")
	var p = read(lib.progress_file)
	same([p["p/a"].times, p["p/a"].won, p["p/a"].best, p["p/a"].endings], [2.0, true, 90.0, ["won", "lost"]], "what is known of the first")
	same(p["p/b"].times, 1.0, "how often the second was played")
	check(library().began("p", "c") and library().began("p", "a"), "a battle that begins")
	p = read(lib.progress_file)
	same([p["p/c"].times, p["p/c"].won, p["p/c"].endings], [0.0, false, []], "one that was left before its end")
	same([p["p/a"].times, p["p/a"].best], [2.0, 90.0], "one that was played before keeps what is known")
	same(p["p/a"].has("level"), false, "nothing about the level where there is only one")
	for level in ["normal", "hard", "easy"]:
		lib.remember("p", "l", "won", true, 90.0, level)
	lib.remember("p", "m", "lost", false, 90.0, "hard")
	p = read(lib.progress_file)
	same([p["p/l"].level, p["p/m"].has("level")], ["hard", false], "the hardest level that was won")
	check(p["p/a"].last >= p["p/c"].last and p["p/c"].last > 0.0, "which was played last")


func test_achievements() -> void:
	var lib := library()
	var reader = lib.reader_for(HOME.replace("scenario_box/", "") + "dev/tests/night_bridge")
	reader.scenarios.bridge["achievements"] = {"a": {"title": "A", "about": "How"}, "b": {"title": "B", "about": "Hidden", "secret": true}, "c": {"title": "C"}}
	same([lib.earn("p", "bridge", reader, "b"), lib.earn("p", "bridge", reader, "b"), lib.earn("p", "bridge", reader, "x"), lib.earn("p", "nowhere", reader, "a")], ["new", "", "", ""], "written down once, and only what there is")
	check(lib.remember("p", "bridge", "won", true, 90.0), "the end comes later")
	var p = read(lib.progress_file)["p/bridge"]
	check(p.earned.keys() == ["b"] and p.earned.b > 0.0 and p.times == 1.0 and p.won, "both are kept")
	same(library().earn("p", "bridge", reader, "b"), "", "also in the next game")
	var s: Dictionary = reader.scenarios.bridge
	same(lib._achievements(s, reader, {}).map(func(a): return [a.title, a.about, a.earned, a.secret]), [["A", "How", false, false], ["", "", false, true], ["C", "", false, false]], "a secret one says nothing")
	same(lib._achievements(s, reader, p.earned).map(func(a): return [a.title, a.earned]), [["B", true], ["A", false], ["C", false]], "until it is earned, and then it comes first")
	for damaged in [[], "x", {"a": 3, "b": {"title": [1], "secret": {}}}]:
		check(lib._achievements({"achievements": damaged}, reader, {}).size() <= 1, "a damaged one breaks nothing")
	FileAccess.open(lib.progress_file, FileAccess.WRITE).store_string(JSON.stringify({"p/bridge": {"times": 1.0, "won": true, "best": 9.0, "endings": [], "earned": ["b"]}}))
	same(library().earn("p", "bridge", reader, "b"), "new", "a damaged list is empty")


# A battle saved in the middle: the text of its story, the note for the page, and whether the scenario still fits.
func test_saves() -> void:
	var saves = load(HOME + "format/saves.gd").new()
	saves.load_part = func(path): return load(HOME + path)
	saves.folder = HERE + "/saves"
	var folder := copied("res://dev/tests/night_bridge", "night_bridge")
	var lib := library()
	lib.saves = saves
	var s: Dictionary = lib.reader_for(folder).for_play("bridge")
	var story := {"version": saves.VERSION, "id": "night_bridge", "title": "T", "print": saves.print_of(s), "start": {"scenario": "bridge", "seat": "assault"}, "engine": {"a": 1, "b": 1.0, "c": null},
		"groups": {"x": {"aim": Vector3.INF, "men": 3}}, "orders": {"x": {"left": INF, "way": [Vector3(1.5, 0, -2)]}}, "shells": [], "falling": [], "people": {"orlov": "no"}, "were": {}, "seen": {},
		"said": [{"time": 1.0, "name": "inf", "text": "s:\"\n", "colour": Color.RED}], "clock": 12.5, "fog": ""}
	var text: String = saves.to_text(story)
	check(var_to_str(saves.from_text(text)) == var_to_str(story), "it comes back as it was, whole numbers, INF and texts too")
	same([saves.why_not(story, s), saves.why_not({}, s) != "", saves.why_not(story.merged({"version": 99}, true), s) != "", saves.why_not({"version": 1, "test": true}, s) != ""], ["", true, true, true], "why it can't go on")
	for bad_ in ["", "[]", "{", "null", text.left(200), text.replace("s:clock", "s:clocks"), saves.to_text(story.merged({"clock": "x"}, true)), saves.to_text(story.merged({"start": {"scenario": 3}}, true)), "[".repeat(5000)]:
		same(saves.from_text(bad_), {}, "damaged: " + bad_.left(30))
	var odd: Dictionary = story.merged({"start": {"scenario": "bridge", "seat": "assault", "others": ["support"], "reader": {}, "pack": "/elsewhere"}}, true)
	same(saves.from_text(saves.to_text(odd)).start, story.start, "a save can't say that others are playing, or name another pack")

	var entry := func() -> Dictionary: return lib.entries([{"folder": folder, "name": "N"}], []).filter(func(e): return e.scenario == "bridge")[0].get("saved", {})
	var short := func() -> Array:
		var now: Dictionary = entry.call()
		return [now.get("time"), now.get("changed"), now.get("count")]
	var slot: String = saves.slot("night_bridge", "bridge")
	same(entry.call(), {}, "nothing is saved")
	check(saves.write_note("night_bridge", story, slot), "the note is written")
	same(entry.call(), {}, "a note without a battle counts for nothing")
	var place: String = saves.folder + "/" + slot
	DirAccess.make_dir_recursive_absolute(place)
	put(place + "/g1.dsav", "x")
	same(short.call(), [12.5, false, 1], "the page knows of the save")
	put(folder + "/text/en.json", FileAccess.get_file_as_string(folder + "/text/en.json").replace("The Bridge", "A Bridge"))
	same(entry.call().changed, false, "other words are the same scenario")
	var file := folder + "/scenarios/bridge.json"
	put(file, FileAccess.get_file_as_string(file).replace("\"radius\": 45", "\"radius\": 46"))
	same(entry.call().changed, true, "another place isn't")
	var good := FileAccess.get_file_as_string(file)
	put(file, JSON.stringify(read(file).merged({"talks": {"x": {"lines": ["x", 5]}}}, true)))
	same(short.call(), [12.5, true, 1], "nor is a new version full of mistakes")
	put(file, good)
	put(place + ".json", FileAccess.get_file_as_string(place + ".json").replace("\"seat\"", "\"others\": [], \"seat\""))
	same(saves.about("night_bridge", "bridge", slot).start, story.start, "nor can its note")
	for bad_ in ["", "[]", "{\"start\": 3}", FileAccess.get_file_as_string(place + ".json").replace("bridge", "other"), FileAccess.get_file_as_string(place + ".json").replace("12.5", "\"x\"")]:
		put(place + ".json", bad_)
		same(entry.call(), {}, "a damaged note")
	saves.forget_note(slot)
	check(not FileAccess.file_exists(place + ".json"), "the note is gone")
	check(saves.slot("a", "b/c") != saves.slot("a/b", "d") and saves.slot("../x", "y").is_valid_hex_number(), "no name leads out of the folder")


# Several saves of one scenario, and the list of all of them.
func test_several_saves() -> void:
	var saves = load(HOME + "format/saves.gd").new()
	saves.load_part = func(path): return load(HOME + path)
	saves.folder = HERE + "/several"
	var folder := copied("res://dev/tests/night_bridge", "night_bridge")
	var lib := library()
	lib.saves = saves
	var places := [{"folder": folder, "name": "N"}]
	var begun := {"scenario": "bridge", "seat": "assault", "chosen": {"difficulty": "hard"}}
	var good: String = saves.print_of(lib.reader_for(folder).for_play("bridge", "", begun))
	var put_one := func(id: String, scenario: String, slot: String, clock: float, print_: String) -> void:
		DirAccess.make_dir_recursive_absolute(saves.folder + "/" + slot)
		put(saves.folder + "/" + slot + "/g1.dsav", "xyz")
		check(saves.write_note(id, {"title": "Of " + id, "start": begun.merged({"scenario": scenario}, true), "print": print_, "clock": clock}, slot), "a note")
		OS.delay_msec(3)               # so that each has a time of its own
	same(saves.slots("a", "b")[0], ("a/b").sha256_text().left(16), "saves from before there were several are found")
	var used := []
	for i in saves.PLACES:
		var slot: String = saves.free_slot("night_bridge", "bridge")
		check(slot != "" and not slot in used, "place %d" % i)
		used.append(slot)
		put_one.call("night_bridge", "bridge", slot, 10.0 + i, good if i < 3 else "another")
	same(saves.free_slot("night_bridge", "bridge"), "", "then it is full")
	var entries: Array = lib.entries(places, [])
	var saved: Dictionary = entries.filter(func(e): return e.scenario == "bridge")[0].saved
	same([saved.time, saved.changed, saved.count, saved.slot], [12.0, false, 5, used[2]], "the newest one that can go on")
	var before := func() -> bool: return lib.entries(places, []).filter(func(e): return e.scenario == "bridge")[0].saved.get("before_win", false)
	check(not before.call(), "and it wasn't won since")
	lib.remember(lib.id_of(folder), "bridge", "lost", false, 50.0)
	check(not before.call(), "nor by a defeat")
	OS.delay_msec(3)
	lib.remember(lib.id_of(folder), "bridge", "won", true, 60.0)
	check(before.call(), "but by a victory")
	put_one.call("night_bridge", "bridge", used[4], 14.0, "another")
	check(not before.call(), "until the next save")
	same(saved.all.map(func(one): return [one.time, one.changed]), [[14.0, true], [13.0, true], [12.0, false], [11.0, false], [10.0, false]], "all of them, the newest first")
	put_one.call("gone", "away", saves.slot("gone", "away"), 99.0, "x")
	put(saves.folder + "/0123456789abcdef.json", "{}")
	put(saves.folder + "/notes.json", "{}")
	var all: Array = lib.all_saves(entries)
	same(all.map(func(one): return [one.pack == folder, one.title, one.time, one.has("why")]),
		[[false, "Of gone", 99.0, true]] + [14.0, 13.0, 12.0, 11.0, 10.0].map(func(t): return [true, "The Bridge", t, t > 12.5]), "the list of all")
	same([all[1].size, all[1].level], [3, "hard"], "what it says about one")
	# The pack is closed meanwhile, and one save goes.
	lib._give_up(lib._known[folder])
	DirAccess.remove_absolute(saves.folder + "/" + used[1] + "/g1.dsav")
	saves.forget_note(used[1])
	lib.entries(places, [])
	saved = lib.entries(places, []).filter(func(e): return e.scenario == "bridge")[0].saved
	same([saved.count, saved.all.any(func(one): return one.slot == used[1])], [4, false], "one that was deleted is noticed, although it wasn't the newest")
	same(lib.all_saves(lib.entries([], [])).all(func(one): return one.pack == "" and one.has("why")), true, "without its pack nothing goes on, but everything can be seen")
	# One in notes, for a lobby.
	var notes := {"id": "night_bridge", "title": "N", "start": begun, "print": good, "clock": 60.0, "from": {}, "states": {}, "seats": ["assault", "guns"]}
	check(saves.write_notes(notes, used[1]) == "", "notes")
	saved = lib.entries(places, []).filter(func(e): return e.scenario == "bridge")[0].saved
	same(saved.all.map(func(one): return [one.people, one.for_lobby])[0], [2, true], "how many played, and that a lobby can go on from it")
	same(saved.all.slice(1).any(func(one): return one.for_lobby or one.people != 1), false, "a battle of the game's own can't")
	var listed: Dictionary = lib.all_saves(lib.entries(places, [])).filter(func(one): return one.slot == used[1])[0]
	same([listed.people, listed.for_lobby], [2, true], "the same in the list of all")
	check(not saves.is_for_lobby(saves.about("night_bridge", "bridge", used[1]).merged({"start": begun.merged({"campaign": "c"})}, true), {"seats": {"a": {}, "b": {}}}), "a campaign goes on for one")
	check(not saves.is_for_lobby(saves.about("night_bridge", "bridge", used[1]), {"seats": {"a": {}}}), "one role is no lobby")
	saves.forget_note("../../x")


# What the closing screen says about this time and the times before.
func test_record() -> void:
	var lib := library()
	var reader = lib.reader_for(HOME.replace("scenario_box/", "") + "dev/tests/night_bridge")
	reader.scenarios.bridge["endings"] = {"clean": {"result": "won"}, "price": {"result": "won"}}
	var names: Array = reader.scenarios.bridge.endings.keys()
	var first: Dictionary = lib.record("night_bridge", "bridge", reader, names[0], false, 50.0)
	check(not first.has("best") and not first.new_best, "no best time without a victory")
	same(first.endings.map(func(e): return [e.seen, e.new]), names.map(func(n): return [n == names[0], n == names[0]]), "the endings")
	lib.remember("night_bridge", "bridge", names[0], true, 100.0)
	var slower: Dictionary = lib.record("night_bridge", "bridge", reader, names[0], true, 120.0)
	same([slower.best, slower.before, slower.new_best, slower.endings[0].new], [100.0, 100.0, false, false], "a slower victory")
	var faster: Dictionary = lib.record("night_bridge", "bridge", reader, "won", true, 80.0)
	same([faster.best, faster.before, faster.new_best], [80.0, 100.0, true], "a faster one")


# What the page gets to see: a mission that was only lost has no best time.
func test_no_best_time_after_losing() -> void:
	var pack := HOME.replace("scenario_box/", "") + "dev/tests/night_bridge"
	for won in [false, true]:
		library().remember("night_bridge", "bridge", "x", won, 100.0)
		var all: Array = library().entries([{"folder": pack, "name": "Night Bridge"}], []).filter(func(e): return e.scenario == "bridge")
		same([all[0].progress.times, all[0].progress.get("best")], [2 if won else 1, 100.0 if won else null], "after a %s" % ("victory" if won else "defeat"))


# A win with help from above counts, but its time is never a best one, on the closing screen or on the page.
func test_helped_wins_have_no_best_time() -> void:
	var pack := HOME.replace("scenario_box/", "") + "dev/tests/night_bridge"
	var lib := library()
	var reader = lib.reader_for(pack)
	var shown := func() -> Array:
		var on_page: Dictionary = library().entries([{"folder": pack, "name": "Night Bridge"}], []).filter(func(e): return e.scenario == "bridge")[0].progress
		return [on_page.won, on_page.get("best")]
	check(not lib.record("night_bridge", "bridge", reader, "won", true, 80.0, true).has("best"), "the first win, with help: no best time")
	lib.remember("night_bridge", "bridge", "won", true, 80.0, "", true)
	same(shown.call(), [true, null], "what the page says after it")
	check(not lib.record("night_bridge", "bridge", reader, "lost", false, 50.0).has("best"), "nor is there one after the next defeat")
	var own: Dictionary = lib.record("night_bridge", "bridge", reader, "won", true, 120.0)
	same([own.get("best"), own.new_best, own.has("before")], [120.0, false, false], "the first win of one's own, although it is slower")
	lib.remember("night_bridge", "bridge", "won", true, 120.0)
	var again: Dictionary = lib.record("night_bridge", "bridge", reader, "won", true, 60.0, true)
	same([again.get("best"), again.new_best], [120.0, false], "help doesn't beat it")
	lib.remember("night_bridge", "bridge", "won", true, 60.0, "", true)
	same(shown.call(), [true, 120.0], "and the page agrees")


func test_next_mission() -> void:
	var lib := library()
	var pack := HOME.replace("scenario_box/", "") + "dev/tests/night_bridge"
	var reader = lib.reader_for(pack)
	var here := {"pack": pack, "scenario": "bridge"}
	var to: Dictionary = lib.next_mission(here, reader, "won", true, {"bridge_blown": true, "trucks_saved": 3.0}, [])
	same([to.scenario, to.campaign, to.mission, to.remember], ["long_way", "night_bridge", "long_way", {"bridge_blown": true, "trucks_saved": 3.0}], "after the first mission of a campaign")
	same(lib.next_mission(here, reader, "lost", false, {}, []), {}, "after a defeat that has to be tried again")
	same(lib.next_mission(to, reader, "won", true, {}, []), {}, "after the last mission")
	same(lib.campaign_over(here, reader, "won", true, {}), {}, "it goes on")
	var over: Dictionary = lib.campaign_over(to, reader, "won", true, {})
	same([over.campaign != "", over.unseen.size()], [true, 1], "the campaign is over, and what is left to find")
	var beside := {"pack": pack, "problems": [], "chapter": {"campaign": over.campaign}}
	var after := [beside.merged({"scenario": "long_way", "title": "x"}), beside.merged({"scenario": "bridge", "title": "y"}), {"pack": pack, "scenario": "other", "title": "z", "problems": []}]
	same(lib.next_mission(to, reader, "won", true, {}, after).get("scenario"), "other", "then something that isn't in this campaign")
	# Ways with a condition, and one for an ending of its own.
	reader.campaigns.night_bridge.missions.bridge.next = [{"ended": "won", "if": {"value": "trucks_saved", "at_least": 3.0}, "to": "long_way"}, {"ended": "won", "to": "end"},
		{"ended": "price", "if": {"value": "bridge_blown"}, "to": "long_way"}, {"ended": "lost", "to": "retry"}]
	var leads := func(ending: String, remember: Dictionary) -> bool: return not lib.next_mission(here, reader, ending, true, remember, []).is_empty()
	same([leads.call("won", {"trucks_saved": 3.0}), leads.call("won", {"trucks_saved": 2.0}), leads.call("price", {"trucks_saved": 0.0, "bridge_blown": true}), leads.call("price", {"trucks_saved": 0.0, "bridge_blown": false})],
		[true, false, true, false], "where the ways with a condition lead")
	# A sum in the scenario gives a whole number, the file has 3.0.
	reader.campaigns.night_bridge.missions.bridge.next[0]["if"] = {"value": "trucks_saved", "equals": 3.0}
	same([3, 3.0, 2, true, "3"].map(func(x): return leads.call("won", {"trucks_saved": x})), [true, true, false, false, false], "a way for exactly three")
	for odd in [null, 3, [], {}, {"scenario": "bridge"}, {"scenario": "bridge", "next": 1}, {"scenario": "bridge", "next": [1]}, {"scenario": "bridge", "next": [{"if": 2}]}, {"scenario": "bridge", "next": [{"ended": "won", "to": "nowhere"}]},
			{"scenario": "bridge", "next": [{"ended": "won", "if": {"value": "trucks_saved", "at_least": []}, "to": "odd"}]}]:
		reader.campaigns.night_bridge.missions = {"odd": odd}
		same(lib.next_mission(here, reader, "won", true, {"trucks_saved": 3.0}, []), {}, "a mission that is %s" % [odd])
	# Without a campaign: the next in the list, from the same mod or from ours.
	reader.campaigns = {}
	var entry := func(pack_: String, n: String, more := {}) -> Dictionary: return {"pack": pack_, "scenario": n, "title": n, "problems": []}.merged(more, true)
	var list := [entry.call("x", "before"), entry.call(pack, "bridge", {"ours": true}), entry.call(pack, "won", {"progress": {"won": true}}), entry.call(pack, "broken", {"problems": ["?"]}), entry.call("x", "strange"), entry.call("y", "ours", {"ours": true}), entry.call(pack, "last")]
	same(lib.next_mission(here, reader, "won", true, {}, list).scenario, "ours", "the next of ours")
	list[1].erase("ours")
	same(lib.next_mission(here, reader, "won", true, {}, list).scenario, "last", "the next of the same mod")
	same(lib.next_mission(here, reader, "lost", false, {}, list), {}, "nothing after a defeat")
	# The one that the scenario names itself.
	var own: Dictionary = reader.scenarios[here.scenario]
	reader.scenarios["mill"] = {"title": "The Mill"}
	own["next"] = "mill"
	list.append({"pack": here.pack, "scenario": "mill", "title": "The Mill", "problems": [], "progress": {"won": true}})
	same(lib.next_mission(here, reader, "won", true, {}, list), {"pack": here.pack, "scenario": "mill", "title": "The Mill"}, "the one it names, also if it was won before")
	same(lib.next_mission(here, reader, "won", true, {}, []).get("scenario"), "mill", "also without the list")
	same(lib.next_mission(here, reader, "lost", false, {}, list), {}, "but not after a defeat")
	list.back().problems = ["x"]
	same([lib.named_next(here, reader, list), lib.next_mission(here, reader, "won", true, {}, list).scenario], [{}, "last"], "one that can't be played isn't offered")
	list.pop_back()
	for odd in ["gone", here.scenario, 3, ["mill"], null, {}]:
		own["next"] = odd
		same([lib.named_next(here, reader, list), lib.next_mission(here, reader, "won", true, {}, list).scenario], [{}, "last"], "nor %s" % [odd])
	own.erase("next")


func test_a_briefing_says_what_hard_means() -> void:
	var pack := copied(HOME.replace("scenario_box/", "") + "dev/tests/night_bridge", "hard")
	var file := pack + "/scenarios/long_way.json"
	var s = read(file)
	s["briefing"] = [{"draw": "circle", "at": "farm"}, {"draw": "cross", "at": "farm", "if": {"value": "difficulty", "equals": "hard"}}]
	put(file, JSON.stringify(s))
	var reader = library().reader_for(pack)
	var drawn := func(chosen) -> int: return reader.for_play("long_way", "", {"chosen": chosen}).briefing.size()
	same([drawn.call({"difficulty": "hard"}), drawn.call({"difficulty": "easy"}), drawn.call({}), drawn.call({"difficulty": 3})], [2, 1, 1, 1], "only on hard")


## Somebody who died doesn't come along, and the briefing knows what happened before.
func test_a_number_is_the_same_however_it_is_written() -> void:
	var fits: Callable = load(HOME + "format/reader.gd").fits
	for pair in [[3, 3.0, true], [3.0, 3, true], [2, 3.0, false], ["left", "left", true], [true, true, true], [false, true, false]]:
		same(fits.call({"value": "x", "equals": pair[1]}, {"x": pair[0]}), pair[2], "%s equals %s" % [str(pair[0]), str(pair[1])])


func test_who_died_stays_dead() -> void:
	var pack := copied(HOME.replace("scenario_box/", "") + "dev/tests/night_bridge", "gone")
	var file := pack + "/scenarios/long_way.json"
	var s = read(file)
	s.groups["scout"] = {"side": "west", "units": [], "at": "start", "people": ["ilse"], "seat": "assault"}
	s["briefing"] = [{"say": "@long.tanks", "who": "hale", "if": {"value": "bridge_blown"}}, {"say": "@long.tanks", "who": "hale", "if": {"value": "trucks_saved", "at_most": 2}},
		{"draw": "circle", "at": "farm"}]
	s.goals["keep"] = {"do": "keep_alive", "person": "orlov", "optional": true, "text": "@long.take"}
	s.talks.tanks.lines[0].who = "orlov"
	s.events["mourn"] = {"when": {"failed": "keep"}, "do": []}
	put(file, JSON.stringify(s))
	var p = read(pack + "/pack.json")
	p.people["ilse"] = {"name": "Ilse", "side": "west", "soldier": true, "class": "medic"}
	put(pack + "/pack.json", JSON.stringify(p))
	var c = read(pack + "/campaigns/night_bridge.json")
	c.carry.people = ["orlov", "ilse"]
	put(pack + "/campaigns/night_bridge.json", JSON.stringify(c))
	var lib := library()
	var reader = lib.reader_for(pack)
	var here := {"pack": pack, "scenario": "bridge"}
	var people := {"orlov": "dead", "ilse": "dead", "hale": "dead", "somebody": "dead"}
	var to: Dictionary = lib.next_mission(here, reader, "won", true, {"bridge_blown": true, "trucks_saved": 3.0}, [], people)
	same(to.gone, {"orlov": "gone", "ilse": "gone"}, "who doesn't come along")
	check(not lib.next_mission(here, reader, "won", true, {}, [], {"orlov": "wounded"}).has("gone"), "the wounded come back")
	same(lib.next_mission(to.merged({"scenario": "bridge", "mission": "bridge"}, true), reader, "won", true, {}, []).gone, to.gone, "gone for good")
	var campaign = lib.campaign()
	campaign.ended("gone", reader, campaign.leads(here, reader, "won", true, {}, people), {})
	same(library().campaign().start_of("gone", reader, "long_way").get("gone"), to.gone, "also after the game was closed")

	var plays: Dictionary = reader.for_play("long_way", "night_bridge", to)
	same([plays.groups.platoon.people, plays.groups.scout.get("left_out", false)], [[], true], "a nameless man stands in, and a group of nobody isn't there")
	same(plays.briefing.size(), 2, "one line for what happened")
	same(reader.for_play("long_way").briefing.size(), 2, "and another one without a campaign")
	check(not reader.for_play("long_way").groups.scout.has("left_out"), "played by itself everybody is there")
	for n in reader.campaigns:
		reader.campaigns[n].carry.if_dead = "replaced"
	to = lib.next_mission(here, reader, "won", true, {}, [], people)
	same(reader.for_play("long_way", "night_bridge", to).groups.scout.units, ["medic:1"], "somebody else in their place")
	for n in reader.campaigns:
		reader.campaigns[n].carry.if_dead = "wounded"
	check(not lib.next_mission(here, reader, "won", true, {}, [], people).has("gone"), "or only wounded")

	var dry = load(HOME + "story/dry_run.gd").new()
	var plan := {"scenario": "long_way", "minutes": 4, "gone": ["orlov", "ilse"], "remember": {"trucks_saved": 2}, "expect": {"remember": {"trucks_saved": 2.0}, "never": ["mourn"]}}
	same(dry.mistakes(plan, reader.scenarios, reader.pack.people), [], "a dry run says so as well")
	var report: Dictionary = dry.play(load(HOME + "story/engine.gd").new(), reader.for_play("long_way", "", dry.before(plan)), plan, words, reader.words)
	same(report.wrong, [], "nobody mourns them twice")
	check(report.told.any(func(x): return x.text.begins_with("Capt. Hale")), "his lines are said by whoever stands in")
	check(not report.told.any(func(x): return x.text.contains("scout")), "she isn't there")
	plan.remember = {"truks": 1}
	plan.expect = {"remember": {"trucks_saved": 5}}
	report = load(HOME + "story/dry_run.gd").new().play(load(HOME + "story/engine.gd").new(), reader.for_play("long_way", "", dry.before(plan)), plan, words, reader.words)
	same(report.wrong.size(), 2, "two mistakes: " + str(report.wrong))


func test_campaign_is_kept() -> void:
	var lib := library()
	var pack := HOME.replace("scenario_box/", "") + "dev/tests/night_bridge"
	var reader = lib.reader_for(pack)
	var id := "night_bridge"
	var c = lib.campaign()
	var ends := func(scenario: String, won: bool, remember: Dictionary) -> void:
		var playing: Dictionary = {"pack": pack, "scenario": scenario}.merged(c.start_of(id, reader, scenario))
		c.ended(id, reader, c.leads(playing, reader, "won" if won else "lost", won, remember), remember)
	same(c.start_of(id, reader, "bridge"), {}, "before the first mission")
	ends.call("long_way", true, {})
	same(read(c.file) if FileAccess.file_exists(c.file) else null, null, "a later mission played by itself begins no campaign")
	ends.call("bridge", false, {"trucks_saved": 1.0})
	same(c.where(id, reader), {}, "after a defeat that has to be tried again")
	ends.call("bridge", true, {"bridge_blown": true, "trucks_saved": 3.0})
	same(library().campaign().start_of(id, reader, "long_way"), {"campaign": "night_bridge", "mission": "long_way", "remember": {"bridge_blown": true, "trucks_saved": 3.0}}, "what the next game knows")
	var page: Array = lib.entries([{"folder": pack, "name": "x"}], [])
	same(page.filter(func(e): return e.has("campaign")).map(func(e): return e.scenario), ["long_way"], "where the page shows it")
	var step: Dictionary = c.leads({"pack": pack, "scenario": "bridge"}, reader, "won", true, {})
	same(c.anew(id, reader, step), "long_way", "what the first mission again would leave")
	# Any older mission says so, not only the first.
	var longer: Dictionary = reader.campaigns.night_bridge.missions.duplicate(true)
	reader.campaigns.night_bridge.missions["last"] = {"scenario": "bridge", "next": [{"ended": "won", "to": "end"}]}
	reader.campaigns.night_bridge.missions.long_way.next = [{"ended": "won", "to": "last"}]
	step = c.leads({"pack": pack, "scenario": "long_way"}, reader, "won", true, {})
	same(c.anew(id, reader, step), "", "the mission where it stands warns of nothing")
	c.begin_anew(id, "night_bridge", "last", {"trucks_saved": 5.0})
	same(c.anew(id, reader, step), "last", "a mission in the middle warns, too")
	check(c.ended(id, reader, step, {"trucks_saved": 0.0}), "it ends")
	same(c.where(id, reader)["night_bridge"].remember, {"trucks_saved": 5.0}, "without Next nothing is replaced")
	reader.campaigns.night_bridge.missions = longer
	c.begin_anew(id, "night_bridge", "long_way", {"bridge_blown": true, "trucks_saved": 3.0})
	ends.call("bridge", true, {"bridge_blown": false})
	same(c.where(id, reader)["night_bridge"].remember.bridge_blown, true, "after the first mission again")
	ends.call("long_way", false, {"bridge_blown": false})
	same(c.where(id, reader)["night_bridge"].remember.bridge_blown, true, "after a defeat in the second")
	ends.call("long_way", true, {})
	same(c.where(id, reader), {}, "after the last mission")
	# Older or damaged: harmless, and the next victory writes it anew.
	var good := {"mission": "long_way", "remember": {}, "last": 5.0}
	for odd in ["", "{", "[]", "null", "7", JSON.stringify({"night_bridge/night_bridge": 3}), JSON.stringify({"night_bridge/night_bridge": {"mission": 3, "remember": {}}}),
			JSON.stringify({"night_bridge/night_bridge": good.merged({"mission": "gone"}, true)}), JSON.stringify({"night_bridge/night_bridge": good.merged({"remember": []}, true)})]:
		put(c.file, odd)
		same(c.where(id, reader), {}, "with %s in the file" % odd)
	ends.call("bridge", true, {})
	same(c.where(id, reader).keys(), ["night_bridge"], "a damaged file is written anew")
	put(c.file, '{"night_bridge/night_bridge": {"mission": "long_way", "last": "x", "remember": {"bridge_blown": 1, "trucks_saved": 99, "strange": true}}, "other/one": 5}')
	same(c.where(id, reader)["night_bridge"], {"mission": "long_way", "scenario": "long_way", "remember": {"trucks_saved": 5.0}, "last": 0.0}, "values that don't fit")
	put(c.file, '{"night_bridge/night_bridge": {"mission": "long_way", "remember": {"trucks_saved": 2}}}')
	for odd in [[], {}, null, "x"]:
		var broken = lib.reader_for(pack)
		broken.campaigns.night_bridge.remember.trucks_saved.least = odd
		same(c.where(id, broken)["night_bridge"].remember, {}, "a limit that is %s" % [odd])
	put(c.file, '{"night_bridge/night_bridge": {"mission": "long_way", "remember": {"trucks_saved": 1e999}}}')
	same(c.where(id, reader)["night_bridge"].remember, {}, "a number without end")
	catcher.errors.clear()          # Godot itself complains about that number


## On a full disk nothing is lost, and the player hears of it.
func test_progress_on_a_full_disk() -> void:
	if OS.get_name() != "Linux":
		print("  left out: only Linux has a disk that is always full")
		return
	var lib := library()
	lib.remember("p", "a", "won", true, 90.0)
	var before := FileAccess.get_file_as_string(lib.progress_file)
	DirAccess.open(HERE).create_link("/dev/full", lib.progress_file + ".part")
	same(library().remember("p", "b", "won", true, 5.0), false, "whether it says that it was saved")
	same(FileAccess.get_file_as_string(lib.progress_file), before, "what was there before")
	catcher.errors.clear()


## What can't be read is never lost without a trace.
func test_damaged_progress_is_put_aside() -> void:
	var lib := library()
	lib.remember("p", "a", "won", true, 90.0)
	var half := FileAccess.get_file_as_string(lib.progress_file).left(-20)
	put(lib.progress_file, half)
	check(lib.remember("p", "b", "won", true, 5.0), "the next result is written down")
	same(FileAccess.get_file_as_string(lib.progress_file + ".damaged"), half, "what was there")
	var c = lib.campaign()
	put(c.file, half)
	check(c.begin_anew("p", "c", "m", {}), "a campaign, too")
	same(FileAccess.get_file_as_string(c.file + ".damaged"), half, "what was there")
	# Something else holds the file. A folder can't be opened as a file either.
	for path in [lib.progress_file, c.file]:
		DirAccess.remove_absolute(path)
		DirAccess.make_dir_recursive_absolute(path)
	var writer = load(HOME + "format/writer.gd")
	same([writer.own(c.file).state, writer.own(HERE + "/nothing.json").state, writer.own(HERE + "/no/folder.json").state], ["shut", "none", "none"], "how a file is")
	same([lib.remember("p", "b", "won", true, 5.0), c.begin_anew("p", "c", "m", {})], [false, false], "whether it says that it was saved")
	catcher.errors.clear()


# --- The saved war

func war() -> RefCounted:
	var w = load(HOME + "game/war.gd").new()
	w.file = HERE + "/campaigns/front.json"
	w.copies = HERE + "/war"
	return w


## A war file that another program holds on to.
class Unreadable extends "res://scenario_box/game/war.gd":
	func _print_of(_path: String) -> String:
		return ""


func test_war_is_put_back() -> void:
	DirAccess.make_dir_recursive_absolute(HERE + "/campaigns")
	var w := war()
	check(w.remember() and not w.can_put_back(), "without a war there is nothing to lose")
	put(w.file, "my war")
	check(w.remember() and w.unchanged() and not w.can_put_back(), "a war that stays")
	put(w.file, "another war")
	check(w.can_put_back() and w.put_back(), "it can be put back")
	same(FileAccess.get_file_as_string(w.file), "my war", "the war")
	same(FileAccess.get_file_as_string(w.copies + "/replaced.json"), "another war", "the one that was there")
	DirAccess.remove_absolute(w.file)
	check(w.can_put_back() and w.put_back(), "also when it was deleted")
	same(FileAccess.get_file_as_string(w.file), "my war", "the war")
	for i in 9:
		put(w.file, "war %d" % i)
		check(w.remember(), "a copy of war %d" % i)
	check(DirAccess.get_files_at(w.copies).size() <= w.KEEP + 2, "only the newest copies are kept")
	# The one that is there now may be the one the player wants. If it can't be kept, it stays where it is.
	put(w.file, "a newer war")
	remove(w.copies + "/replaced.json")
	DirAccess.remove_absolute(w.copies + "/replaced.json")
	DirAccess.make_dir_recursive_absolute(w.copies + "/replaced.json")
	same([w.put_back(), FileAccess.get_file_as_string(w.file)], [false, "a newer war"], "a war that can't be kept")
	DirAccess.remove_absolute(w.copies + "/replaced.json")
	check(w.put_back() and w.put_back(), "pressed twice")
	same(FileAccess.get_file_as_string(w.copies + "/replaced.json"), "a newer war", "what is kept then")
	catcher.errors.clear()
	# A damaged copy is never put in the war's place.
	put(w.file, "changed")
	put(w._copy, "damaged")
	same(w.put_back(), false, "whether a damaged copy is put back")
	same(FileAccess.get_file_as_string(w.file), "changed", "the war")


## The scenario begins anew from its map, and the war was changed in the round before.
func test_war_of_the_first_round() -> void:
	DirAccess.make_dir_recursive_absolute(HERE + "/campaigns")
	var w := war()
	put(w.file, "my war")
	check(w.remember() and w.remember(true) and not w.can_put_back(), "nothing happened to it")
	put(w.file, "another war")
	check(w.remember(true) and w.can_put_back() and w.put_back(), "the one from before the first round is still offered")
	same(FileAccess.get_file_as_string(w.file), "my war", "the war")
	put(w.file, "a newer war")
	check(w.remember() and not w.can_put_back(), "another scenario begins with what is there")
	put(w.file, "changed")
	put(w._copy, "damaged")
	check(w.remember(true) and not w.can_put_back(), "a damaged copy is no use, so what is there now is copied")


## A war that can't be read can't be copied, so nothing may start.
func test_war_that_cannot_be_copied() -> void:
	DirAccess.make_dir_recursive_absolute(HERE + "/campaigns")
	var w := war()
	put(w.file, "my war")
	put(w.copies, "a file where the folder should be")
	same(w.remember(), false, "whether to start when the copy can't be written")
	DirAccess.remove_absolute(w.copies)
	check(w.remember(), "with the folder it goes")
	w = Unreadable.new()
	w.file = HERE + "/campaigns/front.json"
	w.copies = HERE + "/war"
	same(w.remember(), false, "whether to start when the war can't be read")
	catcher.errors.clear()


# --- Sounds

func test_length_of_sounds() -> void:
	var reader = load(HOME + "format/reader.gd").new()
	var to := HERE + "/sounds"
	DirAccess.make_dir_recursive_absolute(to)
	reader.folder = to
	for size in [0, 10, 58, 200, 90000]:
		var f := FileAccess.open("%s/%d.ogg" % [to, size], FileAccess.WRITE)
		f.store_buffer(ogg(48000, 48000 * 3, size))
		f.close()
		reader.files["%d.ogg" % size] = size
		check(absf(reader.sound_seconds("%d.ogg" % size) - (3.0 if size >= 58 else 0.0)) < 0.01, "%d bytes between: %f s" % [size, reader.sound_seconds("%d.ogg" % size)])


## The first page of a sound, `size` bytes of sound and its last page, which says how long it is. Below 58 bytes: only that many.
func ogg(rate: int, last: int, size: int) -> PackedByteArray:
	var first := PackedByteArray()
	first.resize(58)
	for i in 4: first[i] = "OggS".unicode_at(i)
	first[26] = 1
	first[27] = 30
	first[28] = 1
	for i in 6: first[29 + i] = "vorbis".unicode_at(i)
	first.encode_u32(40, rate)
	if size < 58:
		return first.slice(0, size)
	var middle := PackedByteArray()
	middle.resize(size)
	var end := first.duplicate()
	end[5] = 4
	end.encode_s64(6, last)
	return first + middle + end


func damage(data, dice: RandomNumberGenerator, odd: Array) -> void:
	while (data is Dictionary or data is Array) and not data.is_empty():
		var key = data.keys()[dice.randi() % data.size()] if data is Dictionary else dice.randi() % data.size()
		if (data[key] is Dictionary or data[key] is Array) and not data[key].is_empty() and dice.randf() < 0.7:
			data = data[key]
		elif data is Dictionary and dice.randf() < 0.2:
			data.erase(key)
			return
		else:
			data[key] = odd[dice.randi() % odd.size()]
			return
