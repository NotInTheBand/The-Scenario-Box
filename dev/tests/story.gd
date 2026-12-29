extends SceneTree
# Tests of reader, checker, story engine and dry run. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/story.gd [-- a part of a test's name, and a number for other dice]
# A name with a minus before it leaves those tests out: "-damaged" skips the slow one, which takes about half a minute.
# Any script error counts as a failure, also in the tests with damaged files.

const HOME := "res://scenario_box/"
const PACK := "res://dev/tests/night_bridge"
const WAVES := "res://dev/tests/waves"       # if, repeats, results and sums
const LOOKOUT := "res://dev/tests/lookout"   # noticing, warnings, moving places and named soldiers
const TWO_SIDES := "res://dev/tests/two_sides"       # people lead both sides
const ROLES := "res://dev/tests/roles"       # roles, what is picked inside of them, and groups that depend on it
const S := "scenarios/bridge.json"
const L := "scenarios/long_way.json"
const C := "campaigns/night_bridge.json"
const P := "pack.json"

# file, what to replace, with what, and a part of what the checker has to say
const PLANTED := [
	[S, "\"send\": \"column\"", "\"send\": \"colunm\"", "colunm"],
	[S, "\"wait\": \"0:40\"", "\"wait\": 40", "minutes and seconds"],
	[S, "\"who\": \"hale\", \"say\": \"@talk.taken.2\"", "\"who\": \"hail\", \"say\": \"@talk.taken.2\"", "hail"],
	[S, "\"after\": \"take_bridge\"", "\"after\": \"hold_bridge\"", "waits for itself"],
	[S, "\"do\": \"attack\"", "\"do\": \"atack\"", "atack"],
	[S, ", \"otherwise\": true", "", "otherwise"],
	[S, "{ \"send\": \"column\" },", "", "no event ever sends"],
	[S, "\"at\": \"ridge\", \"waits\"", "\"at\": \"hill\", \"waits\"", "hill"],
	[S, "@talk.taken.1", "@talk.taken.9", "not in text"],
	[S, "\"talk\": \"bridge_taken\"", "\"tlak\": \"bridge_taken\"", "tlak"],
	[S, "\"done\": \"take_bridge\"", "\"doen\": \"take_bridge\"", "doen"],
	[L, "\"value\": \"bridge_blown\"", "\"value\": \"bridge_blow\"", "bridge_blow"],
	[L, "\"text\": \"@long.take\" }", "\"text\": \"@long.take\", \"optional\": true }", "Nothing can end"],
	[C, "\"to\": \"long_way\"", "\"to\": \"long_road\"", "long_road"],
	[C, "{ \"ended\": \"lost\", \"to\": \"retry\" }", "{ \"ended\": \"won\", \"to\": \"retry\" }", "is lost"],
	[S, ", \"to\": \"ridge\" }]", " }]", "filled in"],
	[S, "\"stage\": \"attack\",", "\"stage\": \"atack\",", "atack"],
	[S, "\"seat\": \"support\"", "\"seat\": \"suport\"", "suport"],
	[L, "\"side\": \"east\", \"units\": [\"ifv\"]", "\"side\": \"north\", \"units\": [\"ifv\"]", "north"],
	[S, "\"rest\": \"1:30\"", "\"note\": \"\"", "needs \"rest\""],
	[S, "\"stays_true\": \"0:10\"", "\"stays_true\": 10", "minutes and seconds"],
	[S, "\"to\": \"ai\"", "\"to\": \"aii\"", "aii"],
	[S, "\"needs\": []", "\"needs\": [\"fogg\"]", "fogg"],
	[S, "\"heard_by\"", "\"herd_by\"", "herd_by"],
	[S, "\"alive\": \"column\"", "\"alive\": \"colum\"", "colum"],
	[S, "\"opening\": {", "\"counterattack\": {", "here twice"],
	[S, "{ \"wait\": \"0:40\" },\n        { \"send\": \"column\" },", "{ \"wait\": \"0:40\", \"send\": \"column\" },", "two steps in one"],
	[S, "\"units\": [\"mg\"]", "\"units\": [\"mgs\"]", "mgs"],
	[S, "\"units\": [\"mg\"]", "\"units\": [\"apc:3\"]", "no number of men"],
	[S, "\"fire\": \"bridge\"", "\"fire\": \"road\"", "is a path"],
	[S, "\"owner\": \"$it\"", "\"owner\": \"$who\"", "no blank"],
	[S, "\"owner\": \"$it\", \"to\": \"ai\"", "\"owner\": \"$it\", \"to\": \"ai\", \"seat\": \"assault\"", "goes with"],
	[S, "\"owner\": \"$it\", \"to\": \"ai\"", "\"owner\": \"column\", \"to\": \"player\", \"seat\": \"assault\"", "on another side"],
	[S, "\"owner\": \"$it\", \"to\": \"ai\"", "\"owner\": \"$it\", \"to\": \"player\", \"seat\": \"asault\"", "asault"],
	[S, "\"half\": \"column\"", "\"half\": \"$it\"", "no blank"],
	[S, "\"warned\": {", "\"bridge_blown\": {", "already remembers"],
	[S, "\"to\": true }", "\"to\": 1 }", "is a switch"],
	[S, "\"do\": \"withdraw\", \"place\": \"$to\"", "\"do\": \"withdraw\"", "needs \"place\" or"],
	[S, "{ \"smoke\": \"$to\" }", "{ \"use\": \"fall_back\", \"who\": \"$who\", \"to\": \"$to\" }", "uses itself"],
	[P, "\"if_dead\": \"hale\"", "\"note\": \"\"", "may be dead"],
	[P, "\"format\": 1", "\"format\": 2", "newer Scenario Box"],
	[S, "\"version\": \"1.0\",", "\"version\": \"1.0\"", "isn't valid JSON"],
	[S, "\"look\": \"ridge\"", "\"voice\": \"../../secret.ogg\"", "no sound file"],
	[S, "\"type\": \"switch\"", "\"type\": \"most\"", "It can be \"switch\" or \"number\" or \"word\""],
	[S, "\"who\": \"column\" },\n      \"stays", "\"who\": \"column\", \"share\": 0.8 },\n      \"stays", "name of a choice, not 0.8. It can be \"any\" or \"half\" or \"all\""],
	[S, "\"people\": [\"orlov\"]", "\"units\": [\"medic\"], \"people\": [\"orlov\", \"orlov\"]", "more people (2) than men in this group (1)"],
	[S, "\"do\": \"take\", \"place\": \"bridge\"", "\"do\": \"reach\", \"place\": \"start\"", "already in this place"],
	[S, "\"stage\": \"attack\" }", "\"stage\": \"quiet\" }", "ever goes to the stage"],
	[S, "\"from\": \"guard\"", "\"from\": \"gard\"", "gard"],
	[S, "\"from\": \"guard\"", "\"from\": \"old_guard\"", "goes in a circle"],
	[S, "\"old_guard:8\"", "\"old_gard:8\"", "old_gard"],
	[S, "\"old_guard:8\"", "\"carrier:8\"", "no number of men"],
	[S, "\"health\": 150", "\"health\": 1500", "100 is the normal unit"],
	[S, "\"health\": 150", "\"healt\": 150", "healt"],
	[S, "\"health\": 150", "\"model\": \"t90\"", "Only vehicles can have this"],
	[S, "\"health\": 150", "\"rockets\": 4", "Nobody in this unit has a launcher"],
	[S, "\"health\": 150", "\"grenades\": 2.5", "whole number from 0 to 12"],
	[S, "\"skill\": \"elite\"", "\"skill\": \"elit\"", "elit"],
	[S, "\"skill\": \"elite\"", "\"special\": \"yes\"", "true or false"],
	[S, "\"mark\": \"recon\"", "\"mark\": \"skull\"", "skull"],
	[S, "\"model\": \"stryker\"", "\"model\": \"t90\"", "made from \"tank\""],
	[S, "\"model\": \"stryker\"", "\"sight\": 120", "Only men can have this"],
	[S, "\"carrier\": {", "\"tank\": {", "comes with the Box"],
	[P, "\"name\": \"@unit.guard\", ", "", "Text is missing"],
	[P, "\"gunner\"", "\"guner\"", "guner"],
	[P, "\"medic\", \"rifleman\", \"rifleman\"", "\"medic\", \"mortar\", \"mortar\", \"mortar\", \"mortar\", \"mortar\"", "between 1 and 12 men"],
	[P, "\"soldier\": true, \"if_dead\"", "\"soldier\": true, \"class\": \"gaurd\", \"if_dead\"", "gaurd"],
	[P, "\"soldier\": true, \"if_dead\"", "\"soldier\": true, \"class\": \"tank\", \"if_dead\"", "a person is a man"],
	[P, "\"soldier\": true, \"if_dead\"", "\"soldier\": true, \"class\": \"snipers\", \"if_dead\"", "never comes alone"],
	[P, "\"soldier\": true, \"if_dead\"", "\"soldier\": true, \"class\": \"old_guard\", \"if_dead\"", "no unit called"],
	[P, "\"soldier\": true, \"if_dead\"", "\"class\": \"guard\", \"if_dead\"", "only a soldier is on the field"],
]

var words: Dictionary
var bad := 0
var ran := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


## The stand-in for the game layer: numbers that a test sets by hand.
class Facts:
	var groups := {}
	var places := {}        # "group place" or "side place" -> number
	var people := {}
	func group(n): return groups.get(n, {"men": 10, "vehicles": 0, "men_at_start": 10, "vehicles_at_start": 0})
	func inside(n, place): return places.get(n + " " + place, 0)
	func side_inside(n, place): return places.get(n + " " + place, 0)
	func person(n): return people.get(n, "well")
	var brings := []
	func may_yet_come(side: String) -> bool: return side in brings
	func men(n: String, count: int): groups[n] = {"men": count, "vehicles": 0, "men_at_start": 10, "vehicles_at_start": 0}


## The same, but it says when an answer has changed, as the real game layer does.
class Watching extends Facts:
	var engine: WeakRef
	var list := []
	var last := []
	var known := {}        # "notices who of how kind", "shot_at who" or "captured who" -> answer
	var spots := {}        # group, person or place -> [x, z]
	func where(n): return spots.get(n)
	func watch(what: Array): list = what
	func watched(i: int):
		var x: Dictionary = list[i]
		match x.what:
			"group": return group(x.who)
			"person": return person(x.who)
			"inside": return inside(x.who, x.place)
			"notices": return known.get("notices %s %s %s %s" % [x.who, x.get("of", "-"), x.how, x.kind], {"count": 0})
			"ruined": return known.get("ruined " + x.place, false)
			"hears": return known.get("hears %s %s" % [x.who, x.get("sound", "-")], false)
			"shot_at", "low_ammo", "captured": return known.get("%s %s" % [x.what, x.who], false)
		return null
	func tell() -> void:
		for i in list.size():
			var now := str(watched(i))
			if i >= last.size(): last.append(now)
			elif last[i] == now: continue
			last[i] = now
			engine.get_ref().hear({"m": "changed", "watch": i})


## An engine with its stand-in, and what came out of it.
class Play:
	var e
	var f := Facts.new()
	var game := []
	var screens := []
	var answer_orders := true
	func run(seconds: float) -> Play:
		for i in roundi(seconds * 20):
			e.tick(0.05)
			take()
		return self
	func take() -> void:
		for m in e.for_game():
			game.append(m)
			if answer_orders and m.m != "end": e.hear({"m": "done", "id": m.id})
		screens.append_array(e.for_screens())
	func orders(kind: String) -> Array: return game.filter(func(m): return m.m == kind)
	func shown(kind: String) -> Array: return screens.filter(func(m): return m.m == kind)
	func ran(n: String) -> int: return e.report().events[n]
	func when(n: String) -> Array: return e.what_happened().filter(func(x): return x.event == n and x.step == "").map(func(x): return x.t)


func _init() -> void:
	OS.add_logger(catcher)
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0].trim_prefix("-")) != only[0].begins_with("-")):
			catcher.errors.clear()
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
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


# --- Helpers

func opened(folder: String, with_pieces := false) -> Array:
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = words
	reader.with_pieces = with_pieces
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(reader, func(path): return load(HOME + path))
	if reader.open(folder):
		checker.check()
	return [reader, checker]


## A copy of the example in a folder of its own.
func copied(name: String) -> String:
	var to := "user://story_test/" + name
	remove(to)
	copy(PACK, to)
	return ProjectSettings.globalize_path(to)


func copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		put(to + "/" + f, FileAccess.get_file_as_string(from + "/" + f))
	for d in DirAccess.get_directories_at(from):
		copy(from + "/" + d, to + "/" + d)


func remove(folder: String) -> void:
	if DirAccess.dir_exists_absolute(folder):
		for f in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder + "/" + f)
		for d in DirAccess.get_directories_at(folder): remove(folder + "/" + d)
		DirAccess.remove_absolute(folder)


func put(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func base() -> Dictionary:
	return {
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "story"}},
		"seats": {"one": {"side": "west", "name": "One"}, "two": {"side": "west", "name": "Two", "if_empty": "one"}},
		"places": {"hill": {"at": [0, 0], "radius": 50}, "farm": {"at": [500, 0], "radius": 50}},
		"groups": {
			"us": {"side": "west", "units": ["rifles"], "at": "farm", "seat": "one"}, "more": {"side": "west", "units": ["mg"], "at": "farm", "seat": "two"},
			"them": {"side": "east", "units": ["rifles"], "at": "hill"}, "late": {"side": "east", "units": ["rifles"], "at": "hill", "waits": true}},
		"people": {"ann": {"name": "Ann"}, "ben": {"name": "Ben", "soldier": true, "if_dead": "ann"}, "cat": {"name": "Cat", "soldier": true}},
		"values": {"alarm": {"type": "switch", "start": false}, "n": {"type": "number", "start": 0, "least": 0, "most": 3}},
		"goals": {}, "talks": {}, "events": {}, "ends_by": "events"}


func play(change: Dictionary, start := {}, watching := false) -> Play:
	var s := base()
	for key in change:
		if s.get(key) is Dictionary: s[key].merge(change[key], true)
		else: s[key] = change[key]
	s["sums"] = {}
	find_sums(s.events, s["sums"])
	find_sums(s.get("own_steps", {}), s["sums"])
	var p := Play.new()
	p.e = load(HOME + "story/engine.gd").new()
	if watching:
		p.f = Watching.new()
		p.f.engine = weakref(p.e)
	p.e.setup(s, p.f, start)
	p.e.hear({"m": "placed", "missing": []})
	return p


# What the checker does for a real scenario.
func find_sums(x, sums: Dictionary) -> void:
	if x is String and sums.has(x):
		return
	if x is String and x.begins_with("="):
		var script = load(HOME + "format/script.gd").new()
		script.setup(words)
		var tree: Dictionary = script.sum(x)
		if not tree.is_empty():
			sums[x] = tree
	elif x is Dictionary or x is Array:
		for part in (x.values() if x is Dictionary else x):
			find_sums(part, sums)


func line(who: String, seconds := 2.0) -> Dictionary:
	return {"who": who, "say": "...", "seconds": seconds}


# --- Reader and checker

func test_the_example_has_no_mistakes() -> void:
	var c = opened(PACK)[1]
	same(c.errors(), 0, c.as_text())
	same(c.found.size(), 2, "only the two maps are open: " + c.as_text())


func test_planted_mistakes_are_found() -> void:
	for i in PLANTED.size():
		var plan: Array = PLANTED[i]
		var to := copied("planted")
		var text := FileAccess.get_file_as_string(to + "/" + plan[0])
		check(text.contains(plan[1]), "nothing to replace for %s" % str(plan))
		var at := text.find(plan[1])
		put(to + "/" + plan[0], text.substr(0, at) + plan[2] + text.substr(at + plan[1].length()))
		var c = opened(to)[1]
		check(c.found.any(func(f): return f.text.contains(plan[3])), "missed %s: %s" % [plan[3], c.as_text()])


func test_unit_types_build_on_each_other() -> void:
	var r = opened(PACK)[0]
	var s: Dictionary = r.for_play("bridge")
	var old: Dictionary = s.unit_types.old_guard
	same(old, {"unit": "rifles", "pair": false, "vehicle": false, "says": "@unit.old_guard", "men": 6, "with": {"health": 150.0, "skill": "elite", "uniform": 3.0, "mark": "recon", "accuracy": 130.0},
		"roles": ["rifleman", "gunner", "rifleman", "medic", "rifleman", "rifleman"]}, "a type made from a type")
	same([s.unit_types.carrier.unit, s.unit_types.carrier.vehicle, s.groups.column.counted_in], ["apc", true, "men"], "a vehicle")
	same(r.for_play("long_way").unit_types.keys(), ["guard"], "a scenario sees only its own and those of the pack")
	r.scenarios.bridge.groups.column.units = ["carrier"]
	same(r.for_play("bridge").groups.column.counted_in, "vehicles", "a group with only our vehicle")
	r.scenarios.bridge.unit_types = {"guard": {"from": "snipers", "name": "Other"}}
	same(r.for_play("bridge").unit_types.guard.with, {}, "the scenario's own goes before the pack's, as a whole")
	r.scenarios.bridge.unit_types = {"a": {"from": "b"}, "b": {"from": "a"}, "c": {"from": 5}, "d": [], "e": {"from": "tank", "men": ["medic"]}, "rifles": {"from": "tank"},
		"f": {"from": "mg", "men": ["sniper", "mortar", "medic"]}}
	var odd: Dictionary = r.for_play("bridge").unit_types
	same(odd.keys(), ["guard", "e", "f"], "what leads nowhere is left out, and no word of the Box changes")
	same([odd.e.men, odd.e.has("roles"), odd.f.men], [1, false, 5], "pairs count as two, and a vehicle has no roles")
	var many := {}
	for i in 61:
		many["t%d" % i] = {"from": "mg", "name": "T"}
	r.scenarios.bridge.unit_types = many
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(r, func(path): return load(HOME + path))
	r.found.clear()
	checker.check()
	check(r.found.any(func(f): return f.text.contains("at most 60")), "too many: " + checker.as_text())


func test_a_person_can_be_a_unit_of_their_own() -> void:
	var r = opened(PACK)[0]
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(r, func(path): return load(HOME + path))
	var told := func(text: String) -> bool:
		r.found.clear()
		checker.check()
		return r.found.any(func(f): return f.text.contains(text))
	var orlov: Dictionary = r.pack.people.orlov
	var men := func() -> int:
		var dry = load(HOME + "story/dry_run.gd").new()
		dry.s = r.for_play("bridge")
		dry.units = dry.s.unit_types.merged(words.units, true)
		dry._place("platoon")
		return dry.groups.platoon.men
	same(men.call(), 16, "without a class he is one of the men")
	orlov["class"] = "guard"
	same(men.call(), 17, "with one he comes in addition")
	check(not told.call("orlov") and checker.errors() == 0, "nothing to complain about: " + checker.as_text())
	r.scenarios.bridge.groups.platoon.units = ["rifles:1"]
	check(not told.call("more people"), "he takes no place among the men")
	r.scenarios.bridge.groups.platoon.units = []
	check(not told.call("units.") and men.call() == 1, "a group can hold nobody else: " + checker.as_text())
	r.scenarios.bridge.groups.platoon.units = ["tank"]
	same(r.for_play("bridge").groups.platoon.counted_in, "men", "a tank and a person are counted in men")
	r.scenarios.bridge.unit_types.guard = {"from": "rifles", "name": "x", "men": ["mortar"]}
	check(told.call("never comes alone"), "the scenario's own guard begins with two men: " + checker.as_text())
	for odd in [null, 5, "", [], {}, ["guard"], {"from": "guard"}, true]:
		orlov["class"] = odd
		r.found.clear()
		checker.check()
		check(checker.errors() > 0, "%s is no class" % str(odd))


func test_every_field_of_a_unit_type_is_explained() -> void:
	var about: Dictionary = words.unit_types
	for n in about.fields:
		var f: Dictionary = about.fields[n]
		check(f.get("says", "") != "" and f.get("menu", "") != "" and f.has("example"), n + " has an explanation, a label and an example")
	check(about.mistakes.size() in range(1, 4), "common mistakes")
	var r = opened(PACK)[0]
	r.scenarios.bridge.unit_types = {"whole": about.example}
	for n in about.fields:
		var f: Dictionary = about.fields[n]
		r.scenarios.bridge.unit_types["with_" + n] = {"from": "rifles" if "men" in f["for"] else "tank", "name": "x", n: f.example}
	r.scenarios.bridge.unit_types.with_rockets.men = ["rocket"]
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(r, func(path): return load(HOME + path))
	r.found.clear()
	checker.check()
	var wrong: Array = r.found.filter(func(f): return "with_" in f.where or "whole" in f.where).map(func(f): return f.where + ": " + f.text)
	check(wrong.is_empty(), "every example is right: " + str(wrong))


func test_the_dry_run_knows_unit_types() -> void:
	var r = opened(PACK)[0]
	var dry = load(HOME + "story/dry_run.gd").new()
	dry.s = r.for_play("bridge")
	dry.units = dry.s.unit_types.merged(words.units, true)
	dry._place("guards")
	dry._place("column")
	same([dry.groups.guards.men, dry.groups.column.men, dry.groups.column.vehicles], [6, 10, 1], "men and vehicles")


func test_the_map_is_checked_too() -> void:
	var to := copied("map")
	var file := to + "/scenarios/bridge.json"
	var s = JSON.parse_string(FileAccess.get_file_as_string(file))
	s.map = {"code": "W2-X", "works": {"t": {"kind": "trench", "points": [[0, 0], [800, 0]]}}}
	s.places["far"] = {"at": [3000, 0], "radius": 10}
	put(file, JSON.stringify(s))
	var pack = JSON.parse_string(FileAccess.get_file_as_string(to + "/pack.json"))
	pack["pieces"] = ["wall"]
	put(to + "/pack.json", JSON.stringify(pack))
	DirAccess.make_dir_absolute(to + "/pieces")
	put(to + "/pieces/wall.json", "{\"format\": 1, \"works\": {}}")
	check(opened(to)[0].pieces.is_empty(), "a battle and the page don't read pieces")
	var c = opened(to, true)[1]
	var trench: Array = c.found.filter(func(f): return f.get("id") == "works.t" and f.level == "error" and f.file == "scenarios/bridge.json" and f.where == "map.works.t")
	check(trench.size() == 1 and trench[0].at is Array, "the trench outside: " + c.as_text())
	check(c.found.any(func(f): return f.where == "places.far" and f.level == "warning"), "the place outside: " + c.as_text())
	check(c.found.any(func(f): return f.file == "pieces/wall.json" and f.level == "warning"), "the piece: " + c.as_text())
	same(c.errors(), 1, "a broken piece stops nobody from playing")
	pack.pieces = range(105).map(func(i): return "p%d" % i)
	for n in pack.pieces:
		put(to + "/pieces/%s.json" % n, "{}")
	put(to + "/pack.json", JSON.stringify(pack))
	var many = opened(to, true)
	same(many[0].pieces.size(), 100, "no more than the limit")
	check(many[1].found.any(func(f): return f.text.contains("only the first 100")), "and it says so")


func test_only_data_counts() -> void:
	for n in ["main.gd", "x.tres", "x.tscn", "x.pck", "x.dll", "X.GD", "x.gd.remap", "x.zip"]:
		var to := copied("code")
		put(to + "/" + n, "x")
		var c = opened(to)[1]
		check(c.errors() == 1 and c.found[-1].text.contains("only data") or c.found[0].text.contains("only data"), n + " was let through")
	var to := copied("link")
	DirAccess.open(to).create_link("/etc", to + "/media")
	DirAccess.open(to).create_link("/etc/hostname", to + "/text/de.json")
	same(opened(to)[1].found.filter(func(f): return f.text.contains("links")).size(), 2, "links")
	DirAccess.remove_absolute(to + "/media")
	DirAccess.remove_absolute(to + "/text/de.json")
	var r = opened(PACK)[0]
	for path in ["../pack.json", "/etc/passwd.ogg", "\\\\server\\x.ogg", "text/../pack.json", "C:\\x.ogg", "user://x.ogg"]:
		check(not r.has_file(path, path.get_extension()) and r.bytes(path).is_empty(), path + " could be opened")


func test_sounds_and_pictures() -> void:
	var to := copied("media")
	DirAccess.make_dir_absolute(to + "/media")
	var ogg := PackedByteArray()
	ogg.resize(100)
	ogg.fill(0)
	for part in [[0, "OggS"], [29, "vorbis"], [70, "OggS"]]:
		for i in part[1].length(): ogg[part[0] + i] = part[1].unicode_at(i)
	ogg.encode_u32(40, 44100)
	ogg.encode_s64(76, 44100 * 5)
	FileAccess.open(to + "/media/a.ogg", FileAccess.WRITE).store_buffer(ogg)
	put(to + "/media/b.ogg", "not a sound")
	var image := Image.create(20, 10, false, Image.FORMAT_RGB8)
	image.save_png(to + "/media/a.png")
	put(to + "/media/b.png", "not a picture, but long enough to look at")
	var o := opened(to)
	same(o[0].sound_seconds("media/a.ogg"), 5.0, "length of a sound")
	same(o[0].sound_seconds("media/b.ogg"), 0.0, "length of something else")
	same(o[0].png_size("media/a.png"), Vector2i(20, 10), "size of a picture")
	check(o[1].found.any(func(f): return f.file == "media/b.png" and f.level == "error"), "a broken picture")
	same(o[0].line_seconds({"say": "@x", "voice": "media/a.ogg"}), 5.3, "a line with a voice")
	same(o[0].line_seconds({"say": "ten letter"}), 2.1, "a line without")
	same([o[0].letters_of("桥上有两个人。"), o[0].letters_of("Двое на мосту."), o[0].letters_of("")], [13, 14, 0], "a sign takes as long to read as two letters")


# --- Recordings and music

const RANGE := "res://test_scenarios/test_range"
const WRONG_MUSIC := [      # where in the scenario, what to put there, and a part of what the checker says
	["music.calm.file", "media/clam.ogg", "no sound file"],
	["music.calm.file", null, "no sound file"],
	["music.calm.file", 7, "no sound file"],
	["music.calm.loudness", 0, "from 1 to 100"],
	["music.calm.loudness", "loud", "from 1 to 100"],
	["music.calm.once", "yes", "true or false"],
	["music.calm.for", "batle", "batle"],
	["music.calm.for", [["battle"]], "moment"],
	["music.calm.volume", 5, "volume"],
	["music.calm", [], "an entry with"],
	["music.none", {"file": "media/calm.ogg", "for": "won"}, "means silence"],
	["music.more", {"file": "media/calm.ogg"}, "Nothing ever plays"],
	["music.calm.files", ["media/calm.ogg"], "not both"],
	["music.more", {"files": [], "for": "lost"}, "1 to 20"],
	["music.more", {"files": "media/calm.ogg", "for": "lost"}, "has to be a list"],
	["music.more", {"files": ["media/calm.ogg", "media/clam.ogg"], "for": "lost"}, "no sound file"],
	["music.more", {"files": ["media/calm.ogg", {}], "for": "lost"}, "no sound file"],
	["music.more", {"files": ["media/calm.ogg", "media/tense.ogg"], "shuffle": 1, "for": "lost"}, "true or false"],
	["music.more", {"files": ["media/calm.ogg", "media/tense.ogg"], "fade": 3, "for": "lost"}, "minutes and seconds"],
	["music.more", {"files": ["media/calm.ogg", "media/tense.ogg"], "fade": "0:21", "for": "lost"}, "at most 20 seconds"],
	["music.more", {"files": ["media/calm.ogg", "media/tense.ogg"], "pause": "10:01", "for": "lost"}, "at most 600 seconds"],
	["music.more", {"files": ["media/calm.ogg", "media/tense.ogg"], "pause": "0:05", "fade": "0:02", "for": "lost"}, "does nothing here"],
	["music.more", {"file": "media/calm.ogg", "shuffle": true, "for": "lost"}, "nothing to shuffle"],
	["events.listen.do", [{"music": "calm", "after": "soon"}], "true or false"],
	["events.listen.do", [{"next_track": true, "to": "wset"}], "wset"],
	["events.listen.do", [{"music_loudness": 101}], "100"],
	["events.listen.do", [{"music_loudness": "loud"}], "number"],
	["events.listen.do", [{"music": "clam"}], "clam"],
	["events.listen.do", [{"music": "calm", "fade": "soon"}], "minutes and seconds"],
	["events.listen.do", [{"music": "calm", "to": "wset"}], "wset"],
]


func test_mistakes_about_music() -> void:
	var o := opened(RANGE)
	var clean: Dictionary = o[0].scenarios.sound_check
	same(o[1].errors(), 0, "the example is right")
	for x in WRONG_MUSIC:
		o[0].scenarios.sound_check = clean.duplicate(true)
		var spot: Dictionary = o[0].scenarios.sound_check
		var way: PackedStringArray = x[0].split(".")
		for i in way.size() - 1: spot = spot[way[i]]
		spot[way[-1]] = x[1]
		o[0].found.clear()
		o[1].check()
		check(o[0].found.any(func(f): return not f.text.contains("No map has been chosen") and f.text.contains(x[2])), "%s\n    says: %s" % [x, o[0].found.map(func(f): return "%s: %s" % [f.where, f.text])])
	o[0].scenarios.sound_check = clean.duplicate(true)
	for i in 21: o[0].scenarios.sound_check.music["m%d" % i] = {"file": "media/calm.ogg", "for": "won"}
	o[0].found.clear()
	check(not o[1].check(), "far too much music")


func test_noises_instead_of_voices() -> void:
	var said := []
	for how in [null, "voices", "noises", "mixed", "text"]:
		for by in ["ann", "ben"]:
			var one := line(by)
			one.merge({"voice": "media/a.ogg"})
			if how != null: one["heard"] = how
			var p := play({"talks": {"t": {"lines": [one]}}, "events": {"a": {"when": {"after": "0:01"}, "do": [{"talk": "t"}]}}})
			p.f.people["ben"] = "dead"
			var message: Dictionary = p.run(4).shown("line")[0]
			said.append([message.has("voice"), message.get("noises") == true])
	same(said, [[true, false], [false, false], [true, false], [false, false], [false, true], [false, true], [true, true], [false, true], [false, false], [false, false]],
		"recording and noises, for each way to talk, with the speaker and with a stand-in")
	var late := play({"talks": {"t": {"lines": [line("ann").merged({"heard": "noises", "seconds": 6.0}, true)]}}, "events": {"a": {"when": {"after": "0:01"}, "do": [{"talk": "t"}]}}})
	late.run(3)
	var there: Dictionary = late.e.picture().filter(func(m): return m.m == "line")[0]
	check(there.noises and there.gone > 1.0 and absf(there.gone + there.seconds - 6.0) < 0.02, "whoever comes in the middle of a line hears how much of it is over: %s" % there)
	# The line counts first, then whoever speaks, then the scenario.
	var o := opened(RANGE)
	var s: Dictionary = o[0].scenarios.sound_check
	var talk: String = s.talks.keys().filter(func(t): return s.talks[t].lines.any(func(l): return l.has("voice")))[0]
	var at: int = range(s.talks[talk].lines.size()).filter(func(i): return s.talks[talk].lines[i].has("voice"))[0]
	var it: Dictionary = s.talks[talk].lines[at]
	var long: float = o[0].for_play("sound_check").talks[talk].lines[at].seconds
	same(o[0].for_play("sound_check").talks[talk].lines[at].heard, "voices", "as before when nobody says anything")
	s["talking"] = "noises"
	same(o[0].for_play("sound_check").talks[talk].lines[at].heard, "noises", "the scenario")
	same(o[0].for_play("sound_check").talks[talk].lines[at].seconds, o[0].line_seconds({"say": it.say}), "the length of a recording that isn't played doesn't count")
	s.people[it.who]["talking"] = "text"
	same(o[0].for_play("sound_check").talks[talk].lines[at].heard, "text", "whoever speaks")
	it["talking"] = "mixed"
	same(o[0].for_play("sound_check").talks[talk].lines[at].heard, "mixed", "the line")
	same(o[0].for_play("sound_check").talks[talk].lines[at].seconds, long, "and its recording counts again")
	s.people[it.who].merge({"noise": "gruff", "noise_pitch": 80})
	o[0].found.clear()
	o[1].check()
	same(o[1].errors(), 0, "nothing wrong with that")
	for x in [["noise", "grufff"], ["noise", 3], ["noise_pitch", 10], ["noise_pitch", "high"], ["talking", "voice"], ["talking", []]]:
		var was = s.people[it.who][x[0]]
		s.people[it.who][x[0]] = x[1]
		o[0].found.clear()
		o[1].check()
		check(o[1].errors() > 0, "%s is a mistake" % [x])
		s.people[it.who][x[0]] = was


func test_damaged_music_breaks_nothing() -> void:
	damaged(RANGE, "sound_check", "sound_check", 1000)


func test_only_usual_sounds_are_loaded() -> void:
	var media = load(HOME + "format/media.gd")
	var good := FileAccess.get_file_as_bytes(RANGE + "/media/low.ogg")
	same(media.why_no_sound(good), "", "an ordinary sound")
	check(media.sound_from(good) != null, "and it is loaded")
	check(media.why_no_sound(huge_tables()).contains("unusual way"), "3 KB that ask for gigabytes")
	same(media.sound_from(huge_tables()), null, "are never handed on")
	var long := PackedByteArray([5]) + "vorbis".to_ascii_buffer() + PackedByteArray([0, 0x42, 0x43, 0x56, 1, 0, 1, 0, 0, 1])
	long.resize(400000)
	var before := Time.get_ticks_msec()
	check(media._why_no_head([PackedByteArray([3]) + "vorbis".to_ascii_buffer(), long] as Array[PackedByteArray]) != "", "tables far longer than usual")
	check(Time.get_ticks_msec() - before < 100, "are refused without going through them")
	check(media.why_no_sound(good.slice(0, good.size() - 9)).contains("damaged"), "a file that was cut off")
	check(media.why_no_sound(good + good).contains("damaged"), "the same sound twice")
	var other := good.duplicate()
	for at in pages(other): other.encode_u32(at + 14, 99)
	for at in pages(other): sum_up(other, at)
	check(media.why_no_sound(good + other).contains("more than one"), "two sounds in one file")
	var opus := good.duplicate()
	for i in 8: opus[28 + i] = "OpusHead".unicode_at(i)
	check(media.why_no_sound(opus).contains("isn't an Ogg Vorbis"), "another kind of sound")
	for x in [[39, 6, "6 channels"], [40, 0x00ffffff, "samples a second"]]:
		var wrong := good.duplicate()
		if x[0] == 39: wrong[39] = x[1]
		else: wrong.encode_u32(40, x[1])
		sum_up(wrong, 0)
		check(media.why_no_sound(wrong).contains(x[2]), x[2])
	for bytes in [PackedByteArray(), good.slice(0, 58), "OggS".to_ascii_buffer()]:
		check(media.why_no_sound(bytes) != "", "%d bytes" % bytes.size())


## Whatever is wrong in a file: no script error, no crash, and never an endless length. The sums are put right again, so that
## the damage gets as far as it can.
func test_damaged_sounds_break_nothing() -> void:
	var media = load(HOME + "format/media.gd")
	var good := FileAccess.get_file_as_bytes(RANGE + "/media/low.ogg")
	var starts := pages(good)
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var through := 0
	OS.remove_logger(catcher)          # the engine itself complains about some of them, which is fine
	for i in 400:
		var b := good.duplicate()
		for k in dice.randi_range(1, 4):
			b[dice.randi() % (starts[2] if i % 4 else b.size())] = dice.randi() % 256
		for at in starts: sum_up(b, at)
		var made = media.sound_from(b)
		if made != null:
			through += 1
			check(is_finite(made.get_length()), "damage %d has a length" % i)
	OS.add_logger(catcher)
	check(through > 20 and through < 400, "some get through, some don't: %d" % through)


func test_a_recording_can_be_too_long() -> void:
	var o := opened(RANGE)
	var s: Dictionary = o[0].scenarios.sound_check
	var talk: String = s.talks.keys()[0]
	o[1].w.limits["voice_seconds"] = 0
	o[0].found.clear()
	o[1].check()
	o[1].w.limits["voice_seconds"] = 180
	check(o[0].found.any(func(f): return f.where.contains(talk) and f.text.contains("Cut it into several lines")), "a long recording is an error")


func test_music() -> void:
	var tune := {"music": {"calm": {"file": "a.ogg", "for": "battle"}, "tense": {"file": "b.ogg"}, "last": {"file": "b.ogg", "for": ["won"]}}}
	var at := func(when: String, step: Dictionary): return {"when": {"after": when}, "do": [step]}
	var p := play(tune.merged({"events": {
		"a": at.call("0:02", {"music": "tense", "fade": "0:05", "to": "west"}), "b": at.call("0:04", {"music": "tense", "to": "one"}),
		"c": at.call("0:06", {"music": "none"}), "d": at.call("0:08", {"music": "calm", "to": "west"})}}))
	var seen := func(): return p.shown("music").map(func(m): return [m.music, m.to, m.fade])
	p.run(1)
	same(seen.call(), [["calm", "everyone", 0.0]], "the battle's own music begins with it")
	p.run(4)
	same(seen.call().slice(1), [["tense", "west", 5.0], ["tense", "one", 2.0]], "steps change it, also for some alone")
	var now := func(e): return e.picture().filter(func(m): return m.m == "music").map(func(m): return [m.music, m.to])
	same(now.call(p.e), [["calm", "everyone"], ["tense", "west"], ["tense", "one"]], "who comes later hears the same")
	var kept = JSON.parse_string(JSON.stringify(p.e.save()))
	p.run(2)
	same(now.call(p.e), [["", "everyone"]], "silence for everyone")
	p.run(2)
	same(now.call(p.e), [["", "everyone"], ["calm", "west"]], "and something for one side again")
	var again := play(tune.merged({"events": {}}))
	again.e.load_state(kept)
	same(now.call(again.e), [["calm", "everyone"], ["tense", "west"], ["tense", "one"]], "a saved battle still knows it")


const WRONG_SOUNDS := [
	["sounds.rain.file", "media/rian.ogg", "no sound file"],
	["sounds.rain.file", null, "no sound file"],
	["sounds.rain.files", ["media/calm.ogg"], "both"],
	["sounds.storm.files", [], "a list of 1 to 12"],
	["sounds.storm.files", "media/calm.ogg", "a list of 1 to 12"],
	["sounds.storm.files", ["media/low.ogg", 7], "no sound file"],
	["sounds.storm.pause", 5, "minutes and seconds"],
	["sounds.storm.pause_up_to", "0:01", "shorter"],
	["sounds.storm.repeat", 0, "whole number"],
	["sounds.storm.repeat", 2.5, "whole number"],
	["sounds.storm.repeat", "yes", "whole number"],
	["sounds.storm.shuffle", 1, "true or false"],
	["sounds.rain.loudness", 101, "from 1 to 100"],
	["sounds.siren.reach", 5, "from 10 to 2000"],
	["sounds.siren.at", "twon", "twon"],
	["sounds.rain.for", "batle", "batle"],
	["sounds.rain.volume", 5, "volume"],
	["sounds.rain", [], "an entry with"],
	["sounds.all", {"file": "media/calm.ogg", "for": "won"}, "means every sound"],
	["sounds.more", {"file": "media/calm.ogg"}, "Nothing ever plays"],
	["events.listen.do", [{"sound": "siern"}], "siern"],
	["events.listen.do", [{"sound": "media/calm.ogg"}], "media/calm.ogg"],
	["events.listen.do", [{"sound": "siren", "at": "nowhere"}], "nowhere"],
	["events.listen.do", [{"sound": "siren", "loudness": 0}], "from 1 to 100"],
	["events.listen.do", [{"sound": "siren", "delay": 3}], "minutes and seconds"],
	["events.listen.do", [{"stop_sound": "none"}], "none"],
]


func _with_sounds(s: Dictionary) -> Dictionary:
	s = s.duplicate(true)
	s["sounds"] = {"rain": {"file": "media/calm.ogg", "repeat": true, "for": ["briefing", "battle"], "loudness": 40}, "siren": {"file": "media/low.ogg", "at": "west_end", "reach": 300, "repeat": 3},
		"storm": {"files": ["media/low.ogg", "media/high.ogg"], "shuffle": true, "repeat": true, "pause": "0:05", "pause_up_to": "0:20", "for": "battle"}}
	s.events["listen"]["do"].push_front({"sound": "siren", "delay": "0:02", "fade": "0:01", "to": "west"})
	s.events["listen"]["do"].push_front({"stop_sound": "all"})
	return s


func test_mistakes_about_sounds() -> void:
	var o := opened(RANGE)
	var clean := _with_sounds(o[0].scenarios.sound_check)
	o[0].scenarios.sound_check = clean
	o[0].found.clear()
	o[1].check()
	same(o[0].found.filter(func(f): return f.level != "note").map(func(f): return f.text), [], "sounds as they should be")
	for x in WRONG_SOUNDS:
		o[0].scenarios.sound_check = clean.duplicate(true)
		var spot: Dictionary = o[0].scenarios.sound_check
		var way: PackedStringArray = x[0].split(".")
		for i in way.size() - 1: spot = spot[way[i]]
		spot[way[-1]] = x[1]
		o[0].found.clear()
		o[1].check()
		check(o[0].found.any(func(f): return f.text.contains(x[2])), "%s\n    says: %s" % [x, o[0].found.map(func(f): return "%s: %s" % [f.where, f.text])])
	o[0].scenarios.sound_check = clean.duplicate(true)
	for i in 41: o[0].scenarios.sound_check.sounds["m%d" % i] = {"file": "media/calm.ogg", "for": "won"}
	o[0].found.clear()
	check(not o[1].check(), "far too many sounds")


func test_sounds() -> void:
	var all := {"sounds": {"rain": {"file": "a.ogg", "for": "battle", "repeat": true, "loudness": 40}, "siren": {"file": "b.ogg", "at": "hill", "repeat": true}, "bang": {"files": ["b.ogg", "a.ogg"]}, "bells": {"file": "b.ogg", "repeat": 3}}}
	var at := func(when: String, steps: Array): return {"when": {"after": when}, "do": steps}
	var p := play(all.merged({"events": {
		"a": at.call("0:02", [{"sound": "siren"}, {"sound": "siren", "at": "farm", "to": "west"}, {"sound": "bang", "delay": "0:03"}, {"sound": "bang"}, {"sound": "bells"}]),
		"b": at.call("0:04", [{"sound": "rain", "loudness": 90, "fade": "0:05"}]),
		"c": at.call("0:06", [{"stop_sound": "siren", "at": "hill"}]), "d": at.call("0:08", [{"stop_sound": "siren", "fade": "0:00"}, {"stop_sound": "rain", "to": "west"}]),
		"e": at.call("0:10", [{"stop_sound": "all"}])}}))
	var now := func(e): return e.picture().filter(func(m): return m.m == "sound").map(func(m): return [m.sound, m.get("place", ""), m.loudness])
	p.run(1)
	same(now.call(p.e), [["rain", "", 40]], "what belongs to the battle begins with it")
	p.run(2)
	var bangs: Array = p.shown("sound").filter(func(m): return m.sound == "bang")
	check(is_equal_approx(bangs[0].starts, bangs[1].starts + 3.0), "one begins later: %s" % [bangs])
	check(bangs[0].n != bangs[1].n and bangs[0].seed != bangs[1].seed, "each is one of its own")
	same(now.call(p.e).map(func(x): return x.slice(0, 2)), [["rain", ""], ["siren", "hill"], ["siren", "farm"], ["bang", ""], ["bang", ""], ["bells", ""]], "one sound at two places")
	var rain: Dictionary = p.shown("sound")[0]
	p.run(2)
	var louder: Dictionary = p.shown("sound")[-1]
	check(louder.n == rain.n and louder.seed == rain.seed and louder.starts == rain.starts and louder.loudness == 90 and louder.fade == 5.0, "the running one gets louder and doesn't begin anew")
	var kept = JSON.parse_string(JSON.stringify(p.e.save()))
	p.run(2)
	same(now.call(p.e).filter(func(x): return x[0] == "siren").map(func(x): return x[1]), ["farm"], "only the one at this place stops")
	p.run(2)
	same(now.call(p.e).map(func(x): return x[0]), ["rain", "bang", "bang", "bells"], "every siren stops, and rain that everybody hears isn't one of a side alone")
	p.run(2)
	same(now.call(p.e), [], "and then all")
	same(p.shown("sound_end")[-1].sound, "", "which is said without a name")
	var again := play(all.merged({"events": {}}))
	again.e.load_state(kept)
	same(now.call(again.e).size(), 6, "a saved battle still knows them")
	var old: Dictionary = JSON.parse_string(JSON.stringify(play({}).e.save()))
	old.erase("sounds")
	old.erase("sound")
	again = play({})
	again.e.load_state(old)
	again.run(1)
	same(now.call(again.e), [], "and one from before there were any goes on")
	var many := play(all.merged({"events": {"a": {"when": {"after": "0:01"}, "do": [{"repeat": [{"sound": "bang"}], "times": 100}, {"wait": "0:01"}, {"repeat": [{"sound": "bang"}], "times": 90}]}}}))
	many.run(5)
	check(now.call(many.e).size() <= 100 and now.call(many.e)[0][0] == "rain", "far too many don't push out the rain: %d" % now.call(many.e).size())
	many.e._m.t += 700.0
	same(now.call(many.e).size(), 1, "whoever comes later hears nothing of what is over")


func test_music_queue() -> void:
	var tune := {"music": {"calm": {"files": ["a.ogg", "b.ogg", "c.ogg"], "shuffle": true, "for": "battle"}, "tense": {"file": "b.ogg"}, "horn": {"file": "h.ogg", "once": true}}}
	var at := func(when: String, steps: Array): return {"when": {"after": when}, "do": steps}
	var p := play(tune.merged({"events": {
		"a": at.call("0:02", [{"next_track": true, "to": "west"}, {"music_loudness": 40, "fade": "0:03"}]), "b": at.call("0:04", [{"music": "horn", "back": true}, {"music": "tense", "after": true}]),
		"c": at.call("0:06", [{"music": "calm"}]), "d": at.call("0:08", [{"music": "none"}, {"music_loudness": 100}]), "e": at.call("0:10", [{"music": "tense"}]), "f": at.call("0:12", [{"music": "tense"}])}}))
	var now := func(e, keys: Array): return e.picture().filter(func(m): return m.m in ["music", "next_track", "music_loudness"]).map(func(m): return keys.map(func(k): return m.get(k)))
	p.run(1)
	var seed_ = p.shown("music")[0].get("seed")
	check(seed_ is int and seed_ > 0, "a shuffled queue has a number from the engine: %s" % [seed_])
	p.run(4)
	same(p.shown("next_track").map(func(m): return [m.to, m.fade]), [["west", 2.0]], "a step skips a track")
	same(p.shown("music_loudness").map(func(m): return [m.loudness, m.fade]), [[40.0, 3.0]], "and one makes all of it softer")
	same(now.call(p.e, ["m", "music", "after", "back"]), [["music", "calm", null, null], ["next_track", null, null, null], ["music_loudness", null, null, null], ["music", "horn", null, true], ["music", "tense", true, null]], "whoever comes later gets all of it in its order")
	check(now.call(p.e, ["fade"]).all(func(x): return x[0] != null), "with the fades")
	var ago = now.call(p.e, ["gone"]).map(func(x): return roundi(x[0]))
	same(ago, [5, 3, 3, 1, 1], "with how long ago it was")
	var again := play(tune.merged({"events": {}}))
	again.e.load_state(JSON.parse_string(JSON.stringify(p.e.save())))
	same(now.call(again.e, ["m", "music", "seed"]), now.call(p.e, ["m", "music", "seed"]), "and a saved battle keeps it")
	p.run(2)
	same(now.call(p.e, ["m", "music"])[-1], ["music", "calm"], "the first music once more goes behind what was asked since")
	p.run(2)
	same(now.call(p.e, ["m", "music", "loudness"]), [["music", "", null], ["music_loudness", null, 100.0]], "silence ends all that")
	p.run(5)
	same(now.call(p.e, ["music", "gone"]).map(func(x): return [x[0], roundi(x[1]) if x[1] != null else -1])[-1], ["tense", 4], "music that plays already still counts from its beginning")
	var twin := play(tune.merged({"events": {}}))
	twin.run(1)
	same(twin.shown("music")[0].get("seed"), seed_, "the same battle has the same order")


func test_music_begins_again_with_the_next_track() -> void:
	var tune := {"music": {"calm": {"files": ["a.ogg", "b.ogg", "c.ogg"], "for": "battle"}, "tense": {"file": "b.ogg"}, "short": {"files": ["a.ogg", "b.ogg"], "once": true}, "mixed": {"files": ["a.ogg", "b.ogg"], "shuffle": true}}}
	var p := play(tune.merged({"events": {"a": {"when": {"after": "0:01"}, "do": [{"music": "calm"}, {"music": "tense"}, {"music": "calm"}, {"music": "short"}, {"music": "mixed"}, {"music": "short"}, {"music": "mixed"}, {"music": "calm", "after": true}, {"music": "none"}, {"music": "calm"}]}}}))
	p.run(4)
	var kept = JSON.parse_string(JSON.stringify(p.e.save()))
	var turns := func(all: Array, n: String): return all.filter(func(m): return m.music == n).map(func(m): return m.get("turn", 0))
	var calm: Array = turns.call(p.shown("music"), "calm")
	same(calm, [0, 0, 1, 2, 0], "what plays already just goes on, and after another music comes the next track")
	same(["tense", "short", "mixed"].map(func(n): return turns.call(p.shown("music"), n)), [[0], [0, 0], [0, 0]], "a single file, what plays once and what is mixed have no turns")
	var again := play(tune.merged({"events": {}}))
	again.e.load_state(kept)
	same(int(again.e.save().music_turns.calm), int(kept.music_turns.calm), "a saved battle knows it")
	kept.music_turns = {"calm": "x", "tense": []}
	again = play(tune.merged({"events": {"b": {"when": {"after": "0:06"}, "do": [{"music": "none"}, {"music": "calm"}]}}}))
	again.e.load_state(kept)
	again.run(8)
	check(again.shown("music").size() > 0, "a damaged one breaks nothing")


func test_long_music_keeps_its_beginning() -> void:
	var p := play({"music": {"calm": {"files": ["a.ogg", "b.ogg"]}}, "events": {"a": {"when": {"after": "0:01"}, "do": [{"music_loudness": 40}, {"music": "calm"}, {"repeat": [{"next_track": true}], "times": 90}]}}})
	p.run(3)
	var kept: Array = p.e.picture().filter(func(m): return m.m in ["music", "next_track", "music_loudness"]).map(func(m): return m.get("music", m.m))
	same([kept.size() <= 61, kept.slice(0, 3)], [true, ["music_loudness", "calm", "next_track"]], "whoever comes late still hears the piece, however often the track changed: %d kept" % kept.size())


## Whoever comes late goes through what the picture says and has to land where the others are, whatever the story asked for before.
func test_music_is_the_same_for_latecomers() -> void:
	var tune := {"calm": {"files": ["a.ogg", "b.ogg", "c.ogg"], "shuffle": true, "for": "battle"}, "tense": {"files": ["b.ogg", "d.ogg"]}, "march": {"files": ["e.ogg", "f.ogg"], "pause": "0:02"}, "horn": {"file": "h.ogg", "once": true}}
	var long := {"a.ogg": 7.0, "b.ogg": 11.0, "c.ogg": 5.0, "d.ogg": 9.0, "e.ogg": 6.0, "f.ogg": 8.0, "h.ogg": 3.0}
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var ends := func(messages: Array, now: float) -> Array:
		var q: RefCounted = load(HOME + "screens/music_queue.gd").new()
		q.all = tune
		q.length = func(file: String) -> float: return long.get(file, 0.0)
		var t := 0.0
		for m in messages:
			q.pass_by(m.t - t)
			t = m.t
			if m.m == "next_track":
				q.next(m.fade)
			else:
				q.play(m.music, int(m.get("seed", 0)), m.fade, m.has("after"), m.has("back"), int(m.get("turn", 0)))
		q.pass_by(now - t)
		return [q.now.name, q.now.file, snappedf(q.now.at, 0.1), snappedf(q.now.rests, 0.1)] if not q.now.is_empty() else []
	for i in 60:
		var events := {}
		var when := 0
		for k in 8:
			when += dice.randi_range(1, 6)
			var step := {"next_track": true}
			if dice.randf() < 0.85:
				step = {"music": ["calm", "tense", "march", "horn", "none"][dice.randi() % 5], "fade": "0:00"}
				var how := dice.randi() % 4
				if how > 1 and step.music != "none":
					step["after" if how == 2 else "back"] = true
			events["e%d" % k] = {"when": {"after": "0:%02d" % when}, "do": [step]}
		var p := play({"music": tune, "events": events})
		p.run(when + 2)
		var music := func(m: Dictionary) -> bool: return m.m in ["music", "next_track"]
		var heard: Array = p.screens.filter(music)
		var now: float = p.e._m.t
		var here: Array = ends.call(heard, now)
		var late: Array = ends.call(p.e.picture().filter(music).map(func(m): return m.merged({"t": now - m.gone}, true)), now)
		check(here.size() == late.size() and (here.is_empty() or here.slice(0, 2) == late.slice(0, 2) and absf(here[2] - late[2]) < 0.3 and absf(here[3] - late[3]) < 0.3), "run %d: %s, and who comes late %s after %s" % [i, here, late, events.values().map(func(e): return [e.when.after, e.do[0]])])


## The trigger that `_make_fight_music` in the editor's ready.gd makes.
func test_music_for_a_fight() -> void:
	var shot := {"shot_at": "us"}
	var p := play({"music": {"calm": {"file": "a.ogg", "for": "battle"}, "fight": {"file": "b.ogg"}}, "events": {"e": {"when": shot, "repeat": {"rest": "0:01"}, "do": [
		{"music": "fight"}, {"while": shot, "do": [{"wait_until": {"not": shot}, "give_up": "0:30"}, {"wait_until": shot, "give_up": "0:20"}]}, {"music": "calm"}]}}}, {}, true)
	var heard := func(): return p.shown("music").map(func(m): return m.music)
	p.run(2)
	for part in [[true, 70, ["calm", "fight"], "a long fight has its music all the time"], [false, 15, ["calm", "fight"], "a lull doesn't end it"], [true, 3, ["calm", "fight"], "with the next shot it goes on"],
			[false, 17, ["calm", "fight"], "and the quiet counts anew"], [false, 6, ["calm", "fight", "calm"], "then it is over"], [false, 60, ["calm", "fight", "calm"], "and stays so"], [true, 2, ["calm", "fight", "calm", "fight"], "until somebody shoots again"]]:
		p.f.known["shot_at us"] = part[0]
		p.f.tell()
		p.run(part[1])
		same(heard.call(), part[2], part[3])


## The trigger that `_make_warning` in the editor's ready.gd makes.
func test_a_siren_that_warns() -> void:
	var there := {"enters": "hill", "who": "us"}
	var p := play({"sounds": {"siren": {"file": "a.ogg", "repeat": true}}, "events": {"e": {"when": there, "repeat": {"rest": "0:01"}, "do": [
		{"sound": "siren", "at": "hill"}, {"while": there, "do": [{"wait_until": {"not": there}, "give_up": "0:30"}]}, {"stop_sound": "siren", "at": "hill", "fade": "0:03"}, {"wait": "0:10"}]}}})
	for part in [[false, 5, 0, 0, "nobody is there"], [true, 60, 1, 0, "one siren while they are there"], [false, 3, 1, 1, "it ends when they are gone"],
			[true, 3, 1, 1, "back at once they don't start it again"], [true, 10, 2, 1, "but a little later"]]:
		p.f.places["us hill"] = 3 if part[0] else 0
		p.run(part[1])
		same([p.shown("sound").size(), p.shown("sound_end").size()], [part[2], part[3]], part[4])


func test_the_music_log_stays_small() -> void:
	var p := play({"music": {"calm": {"files": ["a.ogg", "b.ogg"], "for": "battle"}}, "events": {"a": {"when": {"after": "0:01"}, "do": [{"repeat": [{"next_track": true}, {"music": "calm"}, {"music": "calm", "after": true}], "times": 100}]}}})
	p.run(3)
	check(p.shown("next_track").size() == 100, "all of them ran: %d" % p.shown("next_track").size())
	check(p.e._m.music.size() <= 60 and p.e._m.music[0].music == "calm" and p.e._m.music[0].t < 0.5, "only the last ones are kept, and the first: %d" % p.e._m.music.size())


func pages(b: PackedByteArray) -> Array:
	var list := []
	var at := 0
	while at + 27 < b.size():
		list.append(at)
		var size := 27 + b[at + 26]
		for i in b[at + 26]: size += b[at + 27 + i]
		at += size
	return list


## Puts the sum of a page right after it was changed.
func sum_up(b: PackedByteArray, at: int) -> void:
	if at + 27 > b.size(): return
	var size := 27 + b[at + 26]
	for i in b[at + 26]:
		if at + 27 + i < b.size(): size += b[at + 27 + i]
	b.encode_u32(at + 22, load(HOME + "format/media.gd")._sum_of(b.slice(at, at + size)))


## A small sound file whose tables for unpacking say that they are huge.
func huge_tables() -> PackedByteArray:
	var bits := ""
	var add := func(x: int, count: int) -> String:
		var text := ""
		for i in count: text += str((x >> i) & 1)
		return text
	bits += add.call(99, 8)
	for i in 100:
		for x in [[0x564342, 24], [1, 16], [8388607, 24], [1, 1], [22, 5], [8388607, 23], [0, 4]]: bits += add.call(x[0], x[1])
	var setup := PackedByteArray([5]) + "vorbis".to_ascii_buffer()
	for i in range(0, bits.length(), 8): setup.append(bits.substr(i, 8).reverse().bin_to_int())
	setup.append(1)
	var title := PackedByteArray([3]) + "vorbis".to_ascii_buffer() + PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 1])
	var first := FileAccess.get_file_as_bytes(RANGE + "/media/low.ogg").slice(28, 58)
	var file := PackedByteArray()
	var part := [[first], [title, setup], [PackedByteArray([0]), PackedByteArray([0]), PackedByteArray([0]), PackedByteArray([0])]]
	for n in part.size():
		var lengths := PackedByteArray()
		var inside := PackedByteArray()
		for x in part[n]:
			for k in x.size() / 255: lengths.append(255)
			lengths.append(x.size() % 255)
			inside.append_array(x)
		var head := PackedByteArray()
		head.resize(27)
		for i in 4: head[i] = "OggS".unicode_at(i)
		head[5] = [2, 0, 4][n]
		head.encode_u32(18, n)
		head[26] = lengths.size()
		var at := file.size()
		file.append_array(head + lengths + inside)
		sum_up(file, at)
	return file


func test_hidden_letters_and_long_texts() -> void:
	for text in ["a\\u0007b", "a\\u202eb", "x".repeat(700)]:
		var to := copied("letters")
		var file := to + "/text/en.json"
		put(file, FileAccess.get_file_as_string(file).replace("Take the bridge", text))
		same(opened(to)[1].errors(), 1, "text " + text.left(10))


## What looks right to the checker and does something else in the battle.
func test_small_ways_past_the_checker() -> void:
	for value in ["=1 + 1", "$it", "=nonsense("]:
		var o := opened(PACK)
		var talk: Dictionary = o[0].scenarios.bridge.talks.values().filter(func(t): return t.has("then_ask"))[0]
		for c in talk.then_ask.choices:
			c["set"] = {o[0].scenarios.bridge["values"].keys()[0]: value}
		o[0].found = []
		check(not o[1].check(), "an answer that sets a value to %s" % value)
	var script = load(HOME + "format/script.gd").new()
	script.setup(words)
	same(script.sum("=1e999"), {}, "a number without end")
	check(not script.read("x = 1e999").found.is_empty(), "a number without end in a script")
	catcher.errors.clear()          # Godot warns of such numbers itself
	check(not script.sum("=1e9").is_empty(), "a large number")
	var r = opened(PACK)[0]
	check(not r.is_name("camp\n") and r.is_name("camp"), "a name that ends in a new line")
	check(not opened(PACK)[1]._is_time("1:00\n"), "a time that ends in a new line")


## Damages the example in many ways. Whatever the checker lets through, the engine has to be able to play.
func test_damaged_files_break_nothing() -> void:
	damaged(PACK, "bridge", "hold", 1500)


func test_damaged_steps_inside_steps_break_nothing() -> void:
	damaged(WAVES, "waves", "both_beaten", 1200)


func test_damaged_noticing_breaks_nothing() -> void:
	damaged(LOOKOUT, "lookout", "found", 1200)


func test_damaged_roles_break_nothing() -> void:
	damaged(ROLES, "ridge", "engineers", 1200)


func test_damaged_two_sides_break_nothing() -> void:
	damaged(TWO_SIDES, "mill", "west_holds", 1200)


# --- People on both sides

const TWO_SIDES_MISTAKES := [
	["goals.west_holds.side", null, "say whose goal this is"],
	["goals.west_holds.side", "wset", "wset"],
	["goals.west_holds.side", 4, "not 4"],
	["sides.east.led_by", "story", "No player is on this side"],
	["sides.north", {"led_by": "players"}, "but it has no seat"],
	["seats.voss.side", "west", "it has no seat"],
	["events.burnt.do", [{"end": "won"}], "say who has won"],
	["events.burnt.do", [{"end": "won", "side": "wset"}], "wset"],
	["endings.burnt_down.result", "won", "say who has won"],
	["endings.burnt_down.side", "wset", "wset"],
	["events.begins.do", [{"card": "@mill.title"}], "the enemy does as well"],
	["events.begins.do", [{"card": "@mill.title", "to": "wset"}], "wset"],
	["events.shown_the_way.do", [{"mark": "@mark.north", "place": "north"}], "the enemy does as well"],
	["events.shown_the_way.do", [{"look": "north"}], "the enemy does as well"],
	["talks.east_begins.heard_by", null, "the enemy does as well"],
	["talks.west_begins.then_ask.asked", null, "say who is asked"],
	["goals.east_holds.optional", true, "wins only when the others fail"],
]


func test_mistakes_with_two_sides() -> void:
	var o := opened(TWO_SIDES)
	same(o[0].found.filter(func(f): return not f.where.begins_with("map")).map(func(f): return f.text), [], "the example is right")
	for wrong in TWO_SIDES_MISTAKES:
		var s: Dictionary = _changed(o[0], wrong[0], wrong[1], "mill")
		if wrong[1] == null:          # left out
			var way: PackedStringArray = wrong[0].split(".")
			var into: Dictionary = o[0].scenarios.mill
			for key in way.slice(0, -1):
				into = into[key]
			into.erase(way[-1])
			o[0].found.clear()
			var checker = load(HOME + "format/checker.gd").new()
			checker.setup(o[0], func(path): return load(HOME + path))
			checker.check()
		check(o[0].found.any(func(f): return (f.text + str(f.get("near", ""))).contains(wrong[2])), "%s = %s is found. Said was: %s" % [wrong[0], wrong[1], o[0].found.map(func(f): return f.text)])
		o[0].scenarios.mill = s
	for right in [["events.shown_the_way.do", [{"end": "won", "side": "west"}]], ["endings.burnt_down", {"result": "won", "side": "east", "text": "@truce", "title": "@truce.title"}], ["events.begins.do", [{"card": "@mill.title", "to": "hale"}, {"talk": "east_begins"}, {"talk": "west_begins"}]]]:
		var s: Dictionary = _changed(o[0], right[0], right[1], "mill")
		same(o[0].found.filter(func(f): return f.level in ["error", "warning"] and not f.where.begins_with("map")).map(func(f): return f.text), [], "%s = %s is right" % right)
		o[0].scenarios.mill = s
	o[0].campaigns["war"] = {"start": "a", "missions": {"a": {"scenario": "mill", "next": [{"ended": "won", "to": "end"}, {"ended": "lost", "to": "retry"}]}}}
	_changed(o[0], "minutes", 10, "mill")
	check(o[0].found.any(func(f): return f.text.contains("players lead only one side")), "not in a campaign")


# Two sides, each with a hill to take and a group of its own.
func versus(change := {}, start := {}, watching := false) -> Play:
	var s := {
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "players"}},
		"seats": {"one": {"side": "west", "name": "One"}, "two": {"side": "east", "name": "Two", "if_empty": "ai"}},
		"groups": {"more": {"side": "east", "units": ["mg"], "at": "hill", "seat": "two"}, "them": {"side": "east", "units": ["rifles"], "at": "hill", "seat": "two"}},
		"goals": {"w": {"do": "take", "side": "west", "place": "hill", "text": "W"}, "e": {"do": "take", "side": "east", "place": "farm", "text": "E"}}, "ends_by": "goals"}
	for key in change:
		if s.get(key) is Dictionary: s[key].merge(change[key], true)
		else: s[key] = change[key]
	if change.has("goals"):
		s.goals = change.goals
	return play(s, {"seats": {"one": "player", "two": "player"}}.merged(start, true), watching)


func test_who_leaves_and_comes_back() -> void:
	var seats := {"three": {"side": "east", "name": "Three", "if_empty": "two", "about": ["Hold the hill.", "Once a baker."]}, "four": {"side": "east", "name": "Four", "if_empty": "leave_out"}}
	var all := {"seats": {"one": "player", "two": "player", "three": "player", "four": "player"}}
	var p := versus({"seats": seats}, all)
	var turn := func(seat: String, state: String) -> Array:
		var before: int = p.shown("card").size()
		p.e.hear({"m": "seat", "seat": seat, "state": state})
		p.run(1)
		return p.shown("card").slice(before).map(func(m): return [m.to, p.e.filled(m.text, m.get("names", {})), p.e.filled(m.sub, m.get("names", {}))])
	same(turn.call("three", "empty"), [], "at the start people come and go without a word")
	turn.call("three", "player")
	p.run(15)
	same(turn.call("three", "empty"), [["east", "Three has left the battle", "Their men listen to Two now."]], "who stands in")
	same(turn.call("three", "empty"), [], "the same news again")
	same(turn.call("three", "player"), [["three", "Three", "Hold the hill."], ["two", "Three is back in the battle", "They lead their own men again."], ["four", "Three is back in the battle", "They lead their own men again."]], "back again: they read who they are, the others that they're back")
	same(turn.call("four", "empty"), [["east", "Four has left the battle", "Their men leave with them."]], "left out")
	same(turn.call("one", "empty"), [], "nobody is left on that side to hear it")
	same(turn.call("two", "empty"), [["east", "Two has left the battle", "The AI leads their men now."]], "the AI")


# A name can be the key of a text. Then only the player's own screen can say it, in their language, also for whoever joined.
func test_a_seat_named_by_a_key() -> void:
	var seats := {"three": {"side": "east", "name": "@mill.left", "if_empty": "two"}, "two": {"side": "east", "name": "@mill.right", "if_empty": "ai"}}
	var who := {"type": "word", "words": ["ann", "ben"], "start": "ann"}
	var p := versus({"seats": seats, "values": {"who": who}}, {"seats": {"one": "player", "two": "player", "three": "player"}}).run(15)
	p.e.hear({"m": "seat", "seat": "three", "state": "empty"})
	p.run(1)
	p.e.hear({"m": "seat", "seat": "three", "state": "player"})
	p.run(1)
	var cards: Array = p.shown("card").filter(func(m): return m.text != "@mill.left")
	same(cards.map(func(m): return [m.text, m.sub]), [["{_who} has left the battle", "Their men listen to {_other} now."], ["{_who} is back in the battle", "They lead their own men again."]], "the names stay out of the sentences")
	same(cards.map(func(m): return m.names), [{"_who": "@mill.left", "_other": "@mill.right"}, {"_who": "@mill.left"}], "and come beside them")
	var there: Dictionary = load(HOME + "online/story.gd").clean(JSON.parse_string(JSON.stringify(cards[0])))
	same([there.text, there.sub, there.names], [cards[0].text, cards[0].sub, cards[0].names], "whoever joined gets all of it")
	var names := {"@mill.left": "Left bank", "@mill.right": "Right bank"}
	var dry = load(HOME + "story/dry_run.gd").new()
	dry.engine = p.e
	dry.s = p.e.s
	dry._show(cards[0], {}, func(text): return names.get(text, text))
	check(dry.told.any(func(x): return x.text.contains("Left bank has left the battle  /  Their men listen to Right bank now.")), "a dry run says them: %s" % [dry.told])


func result(p: Play) -> Array:
	var end: Array = p.shown("end")
	return [end[0].ending, end[0].results.get("west"), end[0].results.get("east"), p.e.report().winner] if end.size() == 1 else [end.size()]


func test_each_side_has_its_goals() -> void:
	var p := versus().run(5)
	same(p.shown("goal").map(func(m): return [m.goal, m.to]), [["w", "west"], ["e", "east"]], "each side sees its own")
	p.f.places = {"west hill": 3, "east hill": 1}
	check(not p.run(5).e.ended(), "the other side is there too")
	p.f.places = {"east farm": 3}
	same(result(p.run(5)), ["won", "lost", "won", "east"], "east took the farm")
	check(not p.shown("end")[0].has("nobody_left"), "nothing about nobody being left")
	same(p.orders("end")[0].results, {"west": "lost", "east": "won"}, "the game layer hears it too")
	p = versus()
	p.f.places = {"west hill": 3}
	same(result(p.run(5)), ["won", "won", "lost", "west"], "west took the hill")
	p = versus()
	p.f.places = {"west hill": 3, "east farm": 3}
	same(result(p.run(5)), ["lost", "lost", "lost", ""], "both at the same moment: nobody wins")
	p = versus({"goals": {"w": {"do": "reach", "side": "west", "place": "hill", "text": "W"}, "e": {"do": "reach", "side": "east", "place": "hill", "text": "E"}}}, {}, true)
	p.f.places = {"east hill": 1}
	p.f.tell()
	same(result(p.run(5)), ["won", "lost", "won", "east"], "reached by the side whose goal it is")


func test_a_side_that_fails_makes_the_other_win() -> void:
	var goals := {"w": {"do": "hold", "side": "west", "place": "hill", "for": "5:00", "text": "W"}, "ben": {"do": "keep_alive", "side": "east", "person": "ben", "text": "Ben"}}
	var p := versus({"goals": goals}).run(3)
	p.f.people["ben"] = "dead"
	same(result(p.run(5)), ["won", "won", "lost", "west"], "east lost Ben")
	p = versus({"goals": {"w": {"do": "survive", "side": "west", "for": "0:30", "text": "W"}}})
	same(result(p.run(40)), ["won", "won", "lost", "west"], "only one side has a goal, and did it")
	p = versus({"goals": {"w": {"do": "story", "side": "west", "text": "W"}, "e": {"do": "story", "side": "east", "text": "E"}}, "events": {"x": {"when": {"after": "0:02"}, "do": [{"fail": "w"}, {"fail": "e"}]}}})
	same(result(p.run(5)), ["lost", "lost", "lost", ""], "both failed at once")
	p = versus({"goals": {"w": {"do": "story", "side": "west", "text": "W", "optional": true}, "e": {"do": "story", "side": "east", "text": "E"}}, "events": {"x": {"when": {"after": "0:02"}, "do": [{"fail": "w"}]}}})
	check(not p.run(5).e.ended(), "an optional goal decides nothing")


func test_a_side_without_anybody_left_has_lost() -> void:
	var p := versus()
	p.f.men("us", 0)
	check(not p.run(9).e.ended(), "not at once")
	same(result(p.run(3)), ["won", "lost", "won", "east"], "west has nobody left")
	same(p.shown("end")[0].nobody_left, "west", "and the screens hear why")
	p = versus()
	p.f.men("more", 0)
	check(not p.run(20).e.ended(), "east still has a group")
	p.f.men("them", 0)
	p.run(5)
	p.f.men("us", 0)
	same(result(p.run(8)), ["lost", "lost", "lost", ""], "both are gone")
	same(p.shown("end")[0].nobody_left, "everyone", "nobody is left on either side")
	p = versus({"groups": {"late": {"side": "east", "units": ["rifles"], "at": "hill", "waits": true, "seat": "two"}}, "events": {"x": {"when": {"after": "0:40"}, "do": [{"send": "late"}]}}})
	p.f.men("more", 0)
	p.f.men("them", 0)
	check(not p.run(39).e.ended(), "east still gets somebody")
	p = versus({"wiped_out": "goes_on"})
	p.f.men("us", 0)
	check(not p.run(30).e.ended(), "turned off")
	p = versus({}, {"seats": {"one": "player"}})
	check(not p.run(60).e.ended(), "the AI fights on for a side without players")
	p.f.men("more", 0)
	p.f.men("them", 0)
	same(result(p.run(12)), ["won", "won", "lost", "west"], "and can be beaten")


# --- More than two sides, each against all others

const ALL_SIDES := ["west", "east", "north", "south", "fifth", "sixth"]

## `count` sides with a player, a group and a goal that nothing settles by itself: men "m_west", goal "g_west" and so on.
func each_alone(count: int, change := {}, start := {}) -> Play:
	var s := {"sides": {}, "seats": {}, "groups": {}, "goals": {}, "ends_by": "goals"}
	var here := {}
	for n in ALL_SIDES.slice(0, count):
		s.sides[n] = {"led_by": "players"}
		s.seats["p_" + n] = {"side": n, "name": "Player " + n, "if_empty": "ai"}
		s.groups["m_" + n] = {"side": n, "units": ["rifles"], "at": "hill", "seat": "p_" + n}
		s.goals["g_" + n] = {"do": "story", "side": n, "text": n}
		here["p_" + n] = "player"
	for key in change:
		if s.get(key) is Dictionary: s[key].merge(change[key], true)
		else: s[key] = change[key]
	var whole := base()
	for key in ["sides", "seats", "groups", "goals"]:
		whole[key] = s[key]
		s.erase(key)
	whole.merge(s, true)
	whole["people"] = {}
	whole["sums"] = {}
	find_sums(whole.events, whole["sums"])
	var p := Play.new()
	p.e = load(HOME + "story/engine.gd").new()
	p.e.setup(whole, p.f, {"seats": here}.merged(start, true))
	return p


func after(seconds: String, steps: Array) -> Dictionary:
	return {"when": {"after": seconds}, "do": steps}


func test_the_last_side_left_wins() -> void:
	for count in range(3, 7):
		var p := each_alone(count)
		var sides := ALL_SIDES.slice(0, count)
		for i in count - 1:
			p.f.men("m_" + sides[i], 0)
			p.run(12)
			if i < count - 2:
				check(not p.e.ended(), "%d sides: goes on with %d left" % [count, count - 1 - i])
				same(p.shown("card").filter(func(m): return m.text == "You are out").map(func(m): return m.to), sides.slice(0, i + 1), "each one that is out hears it, once")
				same(p.e.goal_states()["g_" + sides[i]], "failed", "their goals are over")
		var results := {}
		for n in sides:
			results[n] = "won" if n == sides[-1] else "lost"
		check(p.e.ended(), "%d sides: over" % count)
		same(p.shown("end").map(func(m): return m.results), [results], "one side has won, all others haven't")


func test_a_failed_goal_puts_only_that_side_out() -> void:
	var p := each_alone(3, {"events": {"x": after("0:05", [{"fail": "g_west"}])}}).run(10)
	check(not p.e.ended(), "two are left")
	same(p.shown("card").map(func(m): return [m.to, m.text]), [["west", "You are out"], ["east", "{_who} is out"], ["north", "{_who} is out"]], "everybody hears what it means for them")
	same(p.e.about_group("m_west").owner, "ai", "the AI has their men now")
	same(p.e.about_group("m_east").owner, "player", "nobody else's")
	p = each_alone(3, {"events": {"x": after("0:05", [{"fail": "g_west"}]), "y": after("0:15", [{"fail": "g_north"}])}}).run(25)
	same(p.shown("end")[0].results, {"west": "lost", "east": "won", "north": "lost"}, "the last one wins")
	p = each_alone(4, {"events": {"x": after("0:05", [{"finish": "g_south"}])}}).run(12)
	same(p.shown("end")[0].results, {"west": "lost", "east": "lost", "north": "lost", "south": "won"}, "the first with all its goals wins")


func test_the_winner_has_done_the_goal() -> void:
	var p := each_alone(3)
	p.f.men("m_west", 0)
	p.run(12)
	p.f.men("m_north", 0)
	p.run(14)
	same(p.shown("end")[0].goals, {"g_west": "failed", "g_east": "done", "g_north": "failed"}, "\"Be the last one left\" is done by the one who is")


func test_several_out_at_once() -> void:
	var p := each_alone(4, {"events": {"x": after("0:05", [{"fail": "g_west"}, {"fail": "g_east"}])}}).run(12)
	check(not p.e.ended(), "two of four are left")
	p = each_alone(3, {"events": {"x": after("0:05", [{"fail": "g_west"}, {"fail": "g_east"}])}}).run(12)
	same(p.shown("end")[0].results, {"west": "lost", "east": "lost", "north": "won"}, "only one was left")
	p = each_alone(3)
	for n in ["west", "east", "north"]:
		p.f.men("m_" + n, 0)
	p.run(14)
	same(p.shown("end")[0].results, {"west": "lost", "east": "lost", "north": "lost"}, "nobody is left, so nobody wins")


func test_an_end_step_with_several_sides() -> void:
	var p := each_alone(3, {"ends_by": "events", "events": {"x": after("0:05", [{"end": "lost", "side": "west"}])}}).run(10)
	check(not p.e.ended() and p.shown("card").any(func(m): return m.text == "You are out" and m.to == "west"), "lost for one of three: that one is out")
	p = each_alone(3, {"ends_by": "events", "events": {"x": after("0:05", [{"end": "lost", "side": "west"}]), "y": after("0:09", [{"end": "lost", "side": "east"}])}}).run(20)
	same(p.shown("end")[0].results, {"west": "lost", "east": "lost", "north": "won"}, "the second one ends it")
	p = each_alone(3, {"ends_by": "events", "events": {"x": after("0:05", [{"end": "won", "side": "east"}])}}).run(10)
	same(p.shown("end")[0].results, {"west": "lost", "east": "won", "north": "lost"}, "won by one is lost by all others")


func test_a_side_that_is_out_stays_out() -> void:
	var p := each_alone(3, {"events": {"x": after("0:05", [{"fail": "g_west"}]), "y": after("0:30", [{"owner": "m_west", "to": "player"}])}}).run(10)
	var saved = JSON.parse_string(JSON.stringify(p.e.save()))
	var q := each_alone(3, {"events": {"x": after("0:05", [{"fail": "g_west"}]), "y": after("0:30", [{"owner": "m_west", "to": "player"}])}})
	q.e.load_state(saved)
	for one in [p, q]:
		one.run(30)
		same(one.e.about_group("m_west").owner, "ai", "nobody of theirs leads again")
		one.f.men("m_east", 0)
		one.run(14)
		same(one.shown("end")[0].results, {"west": "lost", "east": "lost", "north": "won"}, "and that one can't win any more")


func test_no_sides_against_each_other() -> void:
	# One side alone: nobody to fight, only the goals.
	var p := each_alone(1, {"events": {"x": after("0:05", [{"finish": "g_west"}])}}).run(12)
	same(p.shown("end").map(func(m): return m.result), ["won"], "a mission without any enemy")


func test_an_end_step_says_who_won() -> void:
	for x in [[{"end": "won", "side": "west"}, ["won", "won", "lost", "west"]], [{"end": "lost", "side": "west"}, ["lost", "lost", "won", "east"]], [{"end": "lost"}, ["lost", "lost", "lost", ""]],
			[{"end": "price"}, ["price", "lost", "won", "east"]], [{"end": "price", "side": "west"}, ["price", "won", "lost", "west"]]]:
		var p := versus({"endings": {"price": {"result": "won", "side": "east", "text": "So many"}, "won": {"text": "Well done"}}, "events": {"x": {"when": {"after": "0:02"}, "do": [x[0]]}}})
		same(result(p.run(4)), x[1], str(x[0]))
		same(p.shown("end")[0].why, "So many" if x[0].end == "price" else "", "\"won\" and \"lost\" have another text for each side, so the screens look it up")


func test_who_sees_what_between_two_sides() -> void:
	var steps := [{"card": "A"}, {"card": "B", "to": "west"}, {"mark": "C", "place": "hill"}, {"mark": "D", "place": "hill", "to": "two"}, {"look": "hill"}, {"look": "hill", "to": "east"}]
	var see := func(p: Play) -> Array: return ["card", "mark", "look"].map(func(k): return p.shown(k).map(func(m): return m.to))
	same(see.call(versus({"events": {"x": {"when": {"after": "0:02"}, "do": steps}}}).run(4)), [["everyone", "west"], ["everyone", "two"], ["everyone", "east"]], "two sides")
	same(see.call(play({"events": {"x": {"when": {"after": "0:02"}, "do": steps}}}, {"seats": {"one": "player", "two": "player"}}).run(4)), [["everyone", "west"], ["west", "two"], ["west", "east"]], "one side, as before")


func earned(p: Play) -> Array:
	return p.shown("achievement").map(func(m): return [m.achievement, m["for"], m.to])


func test_achievements() -> void:
	var all := {"goals": {"hold": {"do": "survive", "for": "0:05", "text": "H"}, "clean": {"do": "keep_alive", "group": "us", "text": "C", "optional": true}},
		"values": {"well": {"type": "number", "start": 3}},
		"achievements": {
			"by_goal": {"title": "Goal", "about": "How", "goal": "hold"}, "quick": {"title": "Quick", "goal": "hold", "within": "0:03"},
			"any_win": {"title": "Win", "ending": "won"}, "lost": {"title": "Lost", "ending": "lost"}, "own": {"title": "Own", "ending": "great"}, "both": {"title": "Both", "ending": "won", "goal": "clean"},
			"no_loss": {"title": "None", "ending": "won", "lost_at_most": 0}, "few": {"title": "Few", "ending": "won", "lost_at_most": 3}, "hard": {"title": "Hard", "ending": "won", "level": "hard"}, "easy": {"title": "Easy", "ending": "won", "level": "easy"},
			"found": {"title": "{well} wells", "secret": true}, "hers": {"title": "Hers"}},
		"endings": {"great": {"result": "won", "title": "G"}},
		"events": {"a": {"when": {"after": "0:02"}, "do": [{"award": "found"}, {"award": "found"}, {"award": "hers", "to": "one"}, {"award": "hers", "to": "one"}]}, "z": {"when": {"after": "0:08"}, "do": [{"end": "great"}]}}}
	var p := play(all, {"seats": {"one": "player", "two": "player"}})
	p.run(3)
	same(earned(p), [["found", "everyone", "everyone"], ["hers", "one", "everyone"]], "awarded once each")
	same([p.shown("achievement")[0]["with"], p.shown("achievement")[0].text], [{"well": 3}, "{well} wells"], "with its values")
	p.f.men("us", 8)
	var saved = JSON.parse_string(JSON.stringify(p.e.save()))
	check(p.e.is_whole(saved), "it can be saved")
	var q := play(all, {"seats": {"one": "player", "two": "player"}})
	q.f = p.f
	q.e.facts = p.f
	q.e.load_state(saved)
	q.run(10)
	p.run(10)
	same(earned(q), earned(p).slice(2), "after loading nothing is earned a second time")
	same(earned(p).slice(2).map(func(x): return x[0]), ["by_goal", "any_win", "own", "both", "few", "easy"], "by goal and by ending, within what is asked for")
	same(q.shown("end")[0].achieved, p.shown("end")[0].achieved, "the closing screen gets all, also those from before the save")
	same(p.shown("end")[0].achieved.hers, "one", "and who has it")
	same(p.e.report().achieved.size(), 8, "the report has them")
	saved.erase("achieved")
	check(p.e.is_whole(saved), "a save from before there were any is whole")
	# The seat of somebody who isn't here belongs to whoever leads their men.
	all.events.a["do"] = [{"award": "hers", "to": "two"}, {"end": "lost"}]
	p = play(all, {"seats": {"one": "player", "two": "empty"}}).run(4)
	same(earned(p), [["hers", "one", "everyone"], ["lost", "everyone", "everyone"]], "an empty seat, and a defeat")


func test_achievements_with_two_sides() -> void:
	var all := {"achievements": {"take": {"title": "T", "goal": "w"}, "win": {"title": "W", "ending": "won"}, "lose": {"title": "L", "ending": "lost"}, "all": {"title": "A"}, "few": {"title": "F", "ending": "won", "lost_at_most": 0}},
		"events": {"a": {"when": {"after": "0:01"}, "do": [{"award": "all"}]}}}
	var p := versus(all)
	p.f.men("us", 9)
	p.run(2)
	same(earned(p), [["all", "west", "west"], ["all", "east", "east"]], "each side hears only of its own")
	p.f.places = {"west hill": 2}
	p.run(5)
	same(earned(p).slice(2), [["take", "west", "west"], ["win", "west", "west"], ["lose", "east", "east"]], "winner and loser")
	var story = load(HOME + "online/story.gd")
	same(story.clean(p.shown("achievement")[0].merged({"evil": 1})).keys(), ["m", "achievement", "for", "text"], "the others get what they need")
	same(story.clean(p.shown("end")[0]).achieved, {"all": "west east", "take": "west", "win": "west", "lose": "east"}, "also at the end")


func test_mistakes_with_achievements() -> void:
	var o := opened(ROLES)
	var before: int = o[0].found.size()
	var good := {"a": {"title": "A", "about": "B", "ending": "won", "within": "9:00", "level": "hard", "lost_at_most": 4, "secret": true}}
	var s: Dictionary = _changed(o[0], "achievements", good)
	same(o[0].found.size(), before, "a good one is fine")
	o[0].scenarios.ridge = s
	for wrong in [[{"title": null}, "title is missing"], [{"about": null}, "Without \"about\""], [{"ending": null}, "Nothing gives this"], [{"ending": "win"}, "win"], [{"goal": "no_goal"}, "no_goal"], [{"within": 5}, "minutes and seconds"], [{"within": "0:00"}, "this quick"],
		[{"level": "brutal"}, "brutal"], [{"lost_at_most": -1}, "from 0 to"], [{"lost_at_most": 1.5}, "from 0 to"], [{"lost_at_most": [1]}, "from 0 to"], [{"secret": "yes"}, "true or false"], [{"steam": true}, "steam"], [{"title": "x".repeat(49)}, "49 letters"]]:
		var one: Dictionary = good.a.merged(wrong[0], true)
		for key in wrong[0]:
			if wrong[0][key] == null: one.erase(key)
		s = _changed(o[0], "achievements", {"a": one})
		check(o[0].found.any(func(f): return (f.text + str(f.get("near", ""))).contains(wrong[1])), "%s is found. Said was: %s" % [wrong[0], o[0].found.map(func(f): return f.text)])
		o[0].scenarios.ridge = s
	for shape in [[], "a", {"a": []}, {"a": {"title": [1], "about": {}, "goal": [], "ending": {}, "level": 3, "within": {}}}, {"A b": {}}]:
		s = _changed(o[0], "achievements", shape)
		check(o[0].found.any(func(f): return f.level == "error"), "a wrong shape is a mistake: %s" % [shape])
		o[0].scenarios.ridge = s
	var many := {}
	for i in 51: many["a%d" % i] = good.a
	_changed(o[0], "achievements", many)
	check(o[0].found.any(func(f): return f.text.contains("51 achievements")), "not too many")


func test_two_sides_can_be_saved() -> void:
	for i in 40:
		var p := versus({"goals": {"w": {"do": "hold", "side": "west", "place": "hill", "for": "0:20", "text": "W"}, "e": {"do": "hold", "side": "east", "place": "farm", "for": "0:20", "text": "E"}}})
		p.f.places = {"east farm": 2}
		if i % 2 == 1:
			p.f.men("us", 0)
		p.run(i * 0.6)
		var saved = JSON.parse_string(JSON.stringify(p.e.save()))
		var q := versus({"goals": p.e.s.goals})
		q.f = p.f
		q.e.facts = p.f
		q.e.load_state(saved)
		p.run(30)
		q.run(30)
		if p.shown("end").size() == q.shown("end").size():
			same(q.shown("end"), p.shown("end"), "saved after %.1f seconds" % (i * 0.6))
		same(q.e.report().winner, "east", "the same winner after loading")


func test_the_screens_look_at_their_own_side() -> void:
	var battle = load(HOME + "game/battle.gd")
	var teams := {"west": 0, "east": 1}
	same([{"result": "won"}, {"result": "lost", "results": {"west": "lost"}}, {"result": "lost", "results": {"west": "lost", "east": "won"}}, {"result": "won", "results": {"west": "won", "east": "lost"}},
		{"result": "lost", "results": {"west": "lost", "east": "lost"}}].map(func(m): return battle.winner_of(m, teams)), [0, 1, 1, 0, -1], "which team has won")
	var story = load(HOME + "online/story.gd")
	same(story.clean({"m": "end", "results": {"west": "won", "east": "lost"}}).results, {"west": "won", "east": "lost"}, "the others get it")


# --- Roles

const ROLE_MISTAKES := [
	["seats.commander.kind", "@role.riker.more", "at most 24 fit"],
	["seats.commander.about", [], "list of 1 to 6"],
	["seats.commander.about", ["a", "b", "c", "d", "e", "f", "g"], "list of 1 to 6"],
	["seats.commander.person", "rikr", "rikr"],
	["seats.commander.picture", "media/none.png", "no picture"],
	["seats.commander.wins", 4, "Text is missing"],
	["seats.commander.weak", "@role.none", "not in text"],
	["seats.commander.join_late", "free", "planned"],
	["join_late", "back", "planned"],
	["seats.commander.choices", [1], "{ }"],
	["seats.commander.choices.brings.value", "bring", "bring"],
	["seats.commander.choices.brings.of", {"medic": {"name": "A"}}, "between 2 and 6"],
	["seats.commander.choices.brings.of", {"medic": {"name": "A"}, "gun": {"name": "B"}}, "the same words"],
	["seats.scouts.choices", {"too": {"name": "Too", "value": "brings", "of": {"medic": {"name": "A"}, "gun": {"name": "B"}, "engineers": {"name": "C"}}}}, "another choice already"],
	["values.brings", {"type": "number", "start": 1}, "isn't a value of the type"],
	["groups.medics.with", {}, "what has to be picked"],
	["groups.medics.with", {"brings": []}, "one of the answers"],
	["groups.medics.with", {"brings": "medics"}, "medics"],
	["groups.medics.with", {"alarm": "medic"}, "alarm"],
	["goals.take_ridge", {"do": "reach", "text": "@ridge.goal", "place": "ridge", "group": "medics"}, "may be missing"],
	["difficulty", "hard", "This is \"none\""],
	["difficulty", 3, "This is \"none\""],
	["difficulty", {"esay": {}}, "easy"],
	["difficulty", {"normal": {"ours": {"health": 120}}}, "nothing can be changed here"],
	["difficulty", {"easy": 5}, "{ }"],
	["difficulty", {"begins": "medium"}, "There is no level called \"medium\""],
	["difficulty", {"begins": ["easy"]}, "name of a level"],
	["difficulty", {"begins": null}, "missing"],
	["next", "ridge", "can't be followed by itself"],
	["next", 3, "name of a scenario"],
	["next", ["ridge"], "name of a scenario"],
	["difficulty", {"easy": {"our": {}}}, "ours"],
	["difficulty", {"says": "hard"}, "{ }"],
	["difficulty", {"says": {"hardest": "Good luck"}}, "hardest"],
	["difficulty", {"says": {"hard": 3}}, "Text is missing"],
	["difficulty", {"says": {"hard": "More come. More come. More come. More come. More come. More come. More come. More come. More come."}}, "at most 90"],
	["difficulty", {"easy": {"ours": [1]}}, "{ }"],
	["difficulty", {"easy": {"ours": {"helth": 120}}}, "health"],
	["difficulty", {"easy": {"ours": {"skill": "elite"}}}, "A level can only change"],
	["difficulty", {"easy": {"ours": {"health": 9000}}}, "from 25 to 250"],
	["difficulty", {"easy": {"ours": {"health": "120"}}}, "from 25 to 250"],
	["groups.medics.with", {"difficulty": "medium"}, "medium"],
	["values.difficulty", {"type": "number", "start": 1}, "This name is taken"],
	["events.level", {"when": {"value": "difficulty", "equals": "medium"}, "do": [{"card": "@ridge.goal"}]}, "medium"],
	["events.level", {"when": {"after": "0:05"}, "do": [{"set": "difficulty", "to": "easy"}]}, "can't change afterwards"],
]


func test_mistakes_in_roles() -> void:
	var o := opened(ROLES)
	same(o[0].found.filter(func(f): return not f.where.begins_with("map")).map(func(f): return f.text), [], "the example is right")
	for wrong in ROLE_MISTAKES:
		var s: Dictionary = _changed(o[0], wrong[0], wrong[1])
		check(o[0].found.any(func(f): return (f.text + str(f.get("near", ""))).contains(wrong[2])), "%s = %s is found. Said was: %s" % [wrong[0], wrong[1], o[0].found.map(func(f): return f.text)])
		o[0].scenarios.ridge = s
	var many := {}
	for i in 13:
		many["r%d" % i] = {"side": "west", "name": "R"}
		var before: Dictionary = _changed(o[0], "seats", many.duplicate(true))
		if i in [6, 11]:
			check(not o[0].found.any(func(f): return f.level == "error" and f.where == "seats"), "%d roles on one side are fine" % (i + 1))
		elif i == 12:
			check(o[0].found.any(func(f): return f.level == "error" and f.where.begins_with("seats")), "thirteen are too many: %s" % [o[0].found.filter(func(f): return "seat" in f.where)])
		o[0].scenarios.ridge = before


const ABOVE := {"name": "God", "gods_eye": "yes"}
# With such a role in the example: [what is changed, what it becomes, what has to be said]
const ABOVE_MISTAKES := [
	["seats.god.gods_eye", "no", "For a role this is"],
	["seats.god.gods_eye", true, "For a role this is"],
	["seats.god.gods_eye", {"units": true}, "Nothing is allowed here"],
	["seats.god.gods_eye", [], "Nothing is in this list"],
	["seats.god.gods_eye", ["unit"], "units"],
	["seats.god.gods_eye", ["units", "units", "units", "units", "units", "units"], "Name each once"],
	["seats.god.host", "yes", "true or false"],
	["seats.god.side", "norht", "no side called"],
	["seats.god.side", "east", "led by \"players\""],
	["seats.god.if_empty", "commander", "This does nothing"],
	["seats.scouts.if_empty", "god", "is on no side"],
	["seats.scouts.host", true, "is it already"],
	["seats", {"god": {"name": "God", "gods_eye": "yes"}}, "it has no seat"],
	["seats.god", {"name": "God"}, "side"],
	["groups.medics.seat", "god", "on another side"],
]


# A role that leads from above, also one on no side. While the words are marked as not built, no scenario may use them.
func test_roles_from_above() -> void:
	var o := opened(ROLES)
	for field in ["gods_eye", "host"]:
		if words.parts.seats.fields[field].has("soon"):
			var before := _changed(o[0], "seats.commander." + field, {"gods_eye": "yes", "host": true}[field])
			check(o[0].found.any(func(f): return f.level == "error" and f.where == "seats.commander." + field), "%s isn't there yet: %s" % [field, o[0].found])
			o[0].scenarios.ridge = before
	o[0].words_list = words.duplicate(true)
	o[0].words_list.gods_eye.limits.erase("soon")
	for field in ["gods_eye", "host"]:
		o[0].words_list.parts.seats.fields[field].erase("soon")
	for eye in ["yes", ["units", "messages"]]:
		_changed(o[0], "seats.god", ABOVE.merged({"host": true, "gods_eye": eye}, true))
		same(o[0].found.filter(func(f): return not f.where.begins_with("map")).map(func(f): return f.text), [], "a role on no side, %s" % [eye])
	for wrong in ABOVE_MISTAKES:
		var s: Dictionary = _changed(o[0], wrong[0], wrong[1])
		check(o[0].found.any(func(f): return (f.text + str(f.get("near", ""))).contains(wrong[2])), "%s = %s is found. Said was: %s" % [wrong[0], wrong[1], o[0].found.map(func(f): return f.text)])
		o[0].scenarios.ridge = s
	_changed(o[0], "seats.commander.gods_eye", "yes")
	check(not o[0].found.any(func(f): return f.level == "error"), "with a side it leads soldiers as well")
	# Nobody but whoever leads from above: then the sides belong to the AI and the story.
	_changed(o[0], "sides.west.led_by", "ai")
	for g in o[0].scenarios.ridge.groups.values():
		g.erase("seat")
		g.erase("with")
	_changed(o[0], "seats", {"god": ABOVE.duplicate()})
	check(not o[0].found.any(func(f): return f.where.begins_with("seats") or f.where.begins_with("sides")), "alone in a battle to watch: %s" % [o[0].found.map(func(f): return [f.where, f.text])])


# Somebody who leads only from above is on no side: they decide nothing for those who play, lose nothing and win nothing.
func test_who_leads_from_above_in_a_battle() -> void:
	var god := {"seats": {"god": {"side": "", "name": "God", "gods_eye": "yes"}}}
	var all := {"seats": {"one": "player", "two": "player", "god": "player"}, "host": "god"}
	var p := play(ask("everyone").merged(god), all).run(5)
	same(p.shown("ask")[0].seats, ["one", "two"], "a question to everyone is for those with a side")
	p = play(ask("god").merged(god), all).run(5)
	same(p.shown("ask")[0].seats, ["god"], "unless they are asked by name")
	var alone := {"seats": {"one": "empty", "two": "empty", "god": "player"}, "host": "god"}
	p = play(ask("everyone").merged(god), alone).run(5)
	same(p.shown("ask")[0].seats, ["god"], "or nobody else is there")
	var nobody := {"us": {"side": "west", "units": ["rifles"], "at": "farm", "owner": "player"}}
	p = play({"groups": nobody}.merged(god), alone).run(3)
	check(p.orders("owner").filter(func(m): return m.group == "us").all(func(m): return m.who != "player"), "men of a side without players aren't theirs: %s" % [p.orders("owner")])
	p.f.men("us", 0); p.f.men("more", 0); p.run(20)
	same(p.shown("end").size(), 0, "with nobody but them no side is wiped out")
	p = play(god, all).run(3)
	p.f.men("us", 0); p.f.men("more", 0); p.run(20)
	same(p.shown("end").map(func(m): return [m.result, m.has("nobody_left")]), [["lost", true]], "with others it's lost as always")
	check(not p.shown("end")[0].get("results", {}).has(""), "and no result for no side")
	p = play(god, all).run(30)
	var before: int = p.shown("card").size()
	p.e.hear({"m": "seat", "seat": "god", "state": "empty"}); p.run(2)
	same(p.shown("card").size(), before, "nobody hears that their men have a new leader")
	p = play({"talks": {"t": {"lines": [line("ann", 30.0)]}}, "events": {"e": {"when": {"after": "0:01"}, "do": [{"talk": "t"}, {"card": "x"}]}}}.merged(god), {"seats": {"one": "player", "god": "player"}}).run(3)
	p.e.hear({"m": "skip", "talk": "t", "line": 1}); p.run(2)
	same(p.shown("card").size(), 1, "the only one with soldiers skips what is said without asking them")
	same(play({"seats": {"god": god.seats.god, "one": base().seats.one}}).e.save().seats.find_key("player") != "god", true, "nobody is taken for them by mistake")
	# A battle to watch: no side is led by people.
	p = play({"sides": {"west": {"led_by": "ai"}, "east": {"led_by": "ai"}}, "events": {"e": {"when": {"after": "0:05"}, "do": [{"end": "won"}]}}}.merged(god), alone).run(10)
	same(p.shown("end").size(), 1, "a battle between two AIs begins and ends")


# Checks with one thing changed. Gives the scenario as it was, to put back.
func _changed(reader, spot: String, value, n := "ridge") -> Dictionary:
	var before: Dictionary = reader.scenarios[n]
	var s: Dictionary = before.duplicate(true)
	var into := s
	var way := spot.split(".")
	for key in way.slice(0, -1):
		into = into[key]
	into[way[-1]] = value
	reader.scenarios[n] = s
	reader.found.clear()
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(reader, func(path): return load(HOME + path))
	checker.check()
	return before


func test_men_are_counted_for_the_largest_answer() -> void:
	var o := opened(ROLES)
	var crowd := []
	crowd.resize(26)
	crowd.fill("rifles:12")                 # 312 men
	var s: Dictionary = o[0].scenarios.ridge
	s.groups.medics.units = crowd
	s.groups.builders.units = crowd.duplicate()
	_changed(o[0], "minutes", 5)
	check(not o[0].found.any(func(f): return f.text.contains("men and vehicles")), "two crowds of which one comes: %s" % str(o[0].found))
	s.groups.builders["with"] = {"brings": ["medic", "gun"]}
	o[0].scenarios.ridge = s
	_changed(o[0], "minutes", 5)
	check(o[0].found.any(func(f): return f.text.contains("men and vehicles")), "both come with the medic")


func test_what_a_player_picks() -> void:
	var reader = opened(ROLES)[0]
	var s: Dictionary = reader.for_play("ridge")
	for x in [[{}, "medic", ["builders", "late_help"]], [{"brings": "gun"}, "gun", ["medics", "builders"]], [{"brings": "engineers"}, "engineers", ["medics"]],
			[{"brings": "tanks"}, "medic", ["builders", "late_help"]], [{"brings": 4, "other": "gun"}, "medic", ["builders", "late_help"]]]:
		var e = load(HOME + "story/engine.gd").new()
		var f := Facts.new()
		e.setup(s, f, {"seats": {"commander": "player", "scouts": "player"}, "chosen": x[0]})
		var kept: Dictionary = e.save()
		same(kept["values"].brings, x[1], "the value after %s" % x[0])
		same(kept.groups.keys().filter(func(n): return kept.groups[n]["is"] == "left_out"), x[2], "left out after %s" % x[0])
		for i in 400:
			e.tick(0.1)
		var told: Array = e.for_game()
		same(told.filter(func(m): return m.get("group", "") in x[2]), [], "nobody is told about a group that isn't there, after %s" % x[0])
		same(told.any(func(m): return m.m == "send" and m.group == "late_help"), x[1] != "medic", "the late ones come after %s" % x[0])
		e.let_go()


func test_difficulty() -> void:
	var o := opened(ROLES)
	var usual: Dictionary = words.difficulty.usual
	same(o[0].for_play("ridge").levels, {"easy": usual.easy, "normal": {}, "hard": usual.hard}, "without a word about it, as in the list")
	for level in usual:
		for whose in usual[level]:
			for f in usual[level][whose]:
				check(words.unit_types.fields[f].type == "percent" and usual[level][whose][f] >= words.unit_types.fields[f].least and usual[level][whose][f] <= words.unit_types.fields[f].most, "%s of %s" % [f, level])
	var s: Dictionary = o[0].scenarios.ridge
	s["difficulty"] = {"hard": {"theirs": {"health": 120}}}
	s.groups.quiet["with"] = {"difficulty": ["easy", "normal"]}
	s["events"]["level"] = {"when": {"all": [{"value": "difficulty", "equals": "hard"}, {"is": "=difficulty == \"hard\""}]}, "do": [{"card": "@ridge.goal"}]}
	_changed(o[0], "minutes", 5)
	same(o[0].found.filter(func(f): return f.level == "error").map(func(f): return f.text), [], "a mission that asks for it has no mistake")
	s = o[0].for_play("ridge")
	same(s.levels, {"easy": usual.easy, "normal": {}, "hard": {"theirs": {"health": 120}}}, "what the scenario says goes first, for each level")
	s = o[0].scenarios.ridge
	same(o[0].levels_say(s), {}, "nobody says anything about the levels")
	s.difficulty["says"] = {"easy": "@ridge.goal", "hard": "  Six more come  ", "normal": ""}
	_changed(o[0], "minutes", 5)
	same(o[0].found.filter(func(f): return f.level == "error" and f.where != "difficulty.says.normal").map(func(f): return f.text), [], "a level may have a sentence")
	same(o[0].levels_say(s), {"easy": o[0].words("@ridge.goal"), "hard": "Six more come"}, "which is found, in the player's language")
	for damaged in [{"says": 3}, {"says": {"hard": [1]}}, "none", 7]:
		same(o[0].levels_say(s.merged({"difficulty": damaged}, true)), {}, "a damaged one says nothing: %s" % [damaged])
	o[0].scenarios.ridge.difficulty.erase("says")
	s = o[0].scenarios.ridge
	same(o[0].begins_on(s), "", "no level is named to begin with")
	s.difficulty["begins"] = "easy"
	_changed(o[0], "minutes", 5)
	same([o[0].begins_on(s), o[0].found.filter(func(f): return f.level == "error").size(), o[0].levels(s)], ["easy", 0, {"easy": usual.easy, "normal": {}, "hard": {"theirs": {"health": 120}}}], "one can be, and changes no level")
	for damaged in [{"begins": "brutal"}, {"begins": 3}, "none", 7]:
		same(o[0].begins_on(s.merged({"difficulty": damaged}, true)), "", "a damaged one names nothing: %s" % [damaged])
	s.difficulty.erase("begins")
	s = o[0].for_play("ridge")
	for x in [["easy", "easy", 0], ["hard", "hard", 1], ["none", "normal", 0], [7, "normal", 0], [null, "normal", 0]]:
		var e = load(HOME + "story/engine.gd").new()
		e.setup(s, Facts.new(), {"seats": {"commander": "player"}, "chosen": {} if x[0] == null else {"difficulty": x[0]}})
		same(e.save()["values"].difficulty, x[1], "the value after %s" % [x[0]])
		same(e.save().groups.quiet["is"] == "left_out", x[1] == "hard", "the quiet ones after %s" % [x[0]])
		for i in 20:
			e.tick(0.1)
		same(e.save().events.level.runs, x[2], "the event after %s" % [x[0]])
		e.let_go()
	var dry = load(HOME + "story/dry_run.gd")
	same(dry.mistakes({"scenario": "ridge", "chosen": {"difficulty": "hard"}}, o[0].scenarios, o[0].pack.people), [], "a dry run picks one")
	check("".join(dry.mistakes({"scenario": "ridge", "chosen": {"difficulty": "hardest"}}, o[0].scenarios, o[0].pack.people)).contains("can be"), "but only one that there is")
	o[0].scenarios.ridge.difficulty = "none"
	s = o[0].for_play("ridge")
	same([s.levels, load(HOME + "story/engine.gd").chosen_in(s, {"difficulty": "hard"}).difficulty], [{}, "normal"], "only one level")
	check(not dry.mistakes({"scenario": "ridge", "chosen": {"difficulty": "hard"}}, o[0].scenarios, o[0].pack.people).is_empty(), "then a dry run can't pick")
	o[0].scenarios.ridge.erase("difficulty")
	o[0].scenarios.ridge.sides.east = {"led_by": "players"}
	same(o[0].for_play("ridge").levels, {}, "nor with players on both sides")


func test_gods_eye() -> void:
	var rights = load(HOME + "gods_eye/rights.gd")
	rights.limits = load(HOME + "gods_eye/limits.gd")
	same(words.gods_eye.parts.keys(), rights.PARTS, "the list and the part that answers know the same")
	for x in [[null, rights.PARTS, true], ["yes", rights.PARTS, true], ["no", [], true], [["messages", "units"], ["units", "messages"], true],
			["maybe", [], false], [[], [], false], [["units", "units"], ["units"], true], [["tanks"], [], false], [[1, {}], [], false], [7, [], false], [{"units": true}, [], false], [{"can": 7}, [], false], [{"can": {"x": 1}}, [], false], [true, [], false]]:
		var o := opened(ROLES)
		if x[0] != null:
			o[0].scenarios.ridge["gods_eye"] = x[0]
		_changed(o[0], "minutes", 5)
		var found: Array = o[0].found.filter(func(f): return f.level == "error").map(func(f): return f.text)
		check(found.is_empty() == x[2], "%s in a scenario: %s" % [x[0], found])
		same(rights.allowed(o[0].scenarios.ridge), x[1], "%s allows" % [x[0]])


const LIMITS := {"resources": {"men_left": {"name": "Men", "sign": "men", "each_minute": 2.5}},
	"can": {"squads": {"do": "bring", "units": ["rifles", "mg"], "side": "west", "costs": {"men_left": 8}, "for_each": "man", "places": ["ridge_top"], "led_by": {"ridge_top": "commander"}},
		"tanks": {"do": "bring", "units": ["tank"], "side": ["west", "east"], "led_by": "ai", "most": 1}, "smoke": {"do": "smoke", "for": "0:25", "rest": "1:00"}}}
# [where in the limits of a role on no side, what stands there, what has to be said]
const LIMITS_WRONG := [
	["can", {}, "Nothing is allowed here"], ["can", 5, "entries with names"], ["resources", [], "entries with names"], ["money", 1, "isn't known here"],
	["resources.gold", {"name": "Gold"}, "no value called \"gold\""], ["resources.men_left.name", null, "Text is missing"], ["resources.men_left.sign", "gold", "no sign called"],
	["resources.men_left.each_minute", -1, "from 0 to 1000"], ["resources.men_left.each_minute", "5", "has to be a number"], ["resources.men_left", 3, "an entry with { }"],
	["can.squads.do", "kill", "no kind of help"], ["can.squads.do", null, "missing"], ["can.squads.costs.gold", 1, "no resource called"], ["can.squads.costs.men_left", 61, "Nobody can ever pay"],
	["can.squads.costs.men_left", 1.5, "whole number"], ["can.squads.costs.men_left", -1, "whole number"], ["can.squads.costs", [], "entries with names"], ["can.squads.for_each", "squad", "no way to count"], ["can.squads.for_each", "vehicle", "is a squad on foot"], ["can.squads.units", ["rifles", "truck"], "is a vehicle, so it costs"],
	["can.squads.most", 0, "from 1 to 1000"], ["can.squads.most", 1.5, "whole number"], ["can.squads.rest", 60, "minutes and seconds"], ["can.squads.places", ["moon"], "no place called"],
	["can.squads.places", [], "Nothing is in this list"], ["can.squads.places", null, "goes by \"places\""], ["can.squads.enemy_at_least", 501, "from 0 to 500"], ["can.squads.units", ["rifels"], "no unit called"],
	["can.squads.units", null, "which units"], ["can.squads.units", "rifles", "has to be a list"], ["can.squads.side", null, "on no side"], ["can.squads.side", "moon", "no side called"],
	["can.squads.led_by", "nobody", "no seat called"], ["can.squads.led_by", {"moon": "me"}, "isn't one of"], ["can.squads.led_by", {}, "doesn't say who leads"], ["can.squads.side", "east", "isn't on the side"],
	["can.squads.led_by", ["ai"], "name of a seat"], ["can.tanks.units", ["tank", "mg"], "which price counts"], ["can.smoke.size", "large", "does nothing together"], ["can.smoke.for", 20, "minutes and seconds"],
	["can.x", 7, "an entry with { }"], ["can.Bad Name", {"do": "say"}, "isn't a name"], ["can.mines", {"do": "lay_mines"}, "on no side"], ["can.mines", {"do": "lay_mines", "side": ["west"], "count": 61}, "belong to one side"],
	["can", {"talk": {"do": "say"}}, "ever runs out"], ["can", {"talk": {"do": "say", "most": 2}}, "Nothing costs this"],
]


func _limited(limits: Dictionary) -> Array:
	var o := opened(ROLES)
	o[0].words_list = words.duplicate(true)
	o[0].words_list.gods_eye.limits.erase("soon")
	o[0].scenarios.ridge["values"] = o[0].scenarios.ridge.get("values", {}).merged({"men_left": {"type": "number", "start": 60, "least": 0, "most": 60}})
	o[0].scenarios.ridge["places"] = o[0].scenarios.ridge.get("places", {}).merged({"ridge_top": {"at": [0, 0], "radius": 50}})
	o[0].scenarios.ridge["gods_eye"] = "no"
	o[0].scenarios.ridge["wiped_out"] = "goes_on"
	_changed(o[0], "seats.god", {"name": "God", "gods_eye": limits})
	return o


func test_limits_from_above() -> void:
	var about := func(o: Array) -> Array: return o[0].found.filter(func(f): return "gods_eye" in f.where)
	var o := _limited(LIMITS.duplicate(true))
	same(about.call(o).map(func(f): return f.text), [], "limits of a role")
	o[0].words_list = words
	if words.gods_eye.limits.has("soon"):
		_changed(o[0], "minutes", 5)
		check(about.call(o).any(func(f): return f.level == "error" and f.text.contains("planned")), "not before it is built")
	for x in LIMITS_WRONG:
		var limits: Dictionary = LIMITS.duplicate(true)
		var into := limits
		var path: PackedStringArray = x[0].split(".")
		for step in path.slice(0, -1):
			into = into[step]
		if x[1] == null:
			into.erase(path[-1])
		else:
			into[path[-1]] = x[1]
		o = _limited(limits)
		check(about.call(o).any(func(f): return f.text.contains(x[2])), "%s = %s is found. Said was: %s" % [x[0], x[1], about.call(o).map(func(f): return f.text)])
	# What such a number has to be, and who else has the view.
	o = _limited(LIMITS.duplicate(true))
	_changed(o[0], "gods_eye", "yes")
	check(o[0].found.any(func(f): return f.level == "remark" and f.text.contains("in another role still has")), "the host without limits is mentioned")
	_changed(o[0], "values.men_left.least", 5)
	check(o[0].found.any(func(f): return f.text.contains("needs \"least\": 0")), "it has to go down to 0")
	_changed(o[0], "values.men_left", {"type": "switch", "start": true})
	check(o[0].found.any(func(f): return f.text.contains("isn't a number in")), "it has to be a number")
	o = _limited(LIMITS.duplicate(true))
	_changed(o[0], "events.ticking", {"do": [{"countdown": "men_left", "for": "0:30"}]})
	check(o[0].found.any(func(f): return f.text.contains("can't be a countdown, too")), "no countdown: %s" % [o[0].found.map(func(f): return f.text)])
	# Men who can still be sent don't keep a battle going by themselves.
	var about_help := func(all: Array) -> bool: return all[0].found.any(func(f): return f.level == "remark" and f.text.contains("if help may still come"))
	o = _limited(LIMITS.duplicate(true))
	check(not about_help.call(o), "it goes on")
	o[0].scenarios.ridge.erase("wiped_out")
	_changed(o[0], "minutes", 5)
	check(about_help.call(o), "lost although somebody could still send men")
	var only_theirs: Dictionary = LIMITS.duplicate(true)
	only_theirs.can.erase("squads")
	only_theirs.can.tanks.side = "east"
	_changed(o[0], "seats.god.gods_eye", only_theirs)
	check(not about_help.call(o), "not for men of the enemy")
	# One resource, two roles: it comes back once.
	o = _limited(LIMITS.duplicate(true))
	var more: Dictionary = LIMITS.duplicate(true)
	more.resources.men_left.each_minute = 4
	_changed(o[0], "seats.other_god", {"name": "Another", "gods_eye": more})
	same(o[0].found.filter(func(f): return f.text.contains("the larger number counts")).map(func(f): return f.where), ["seats.god.gods_eye.resources.men_left.each_minute"], "said once, at the smaller one")
	# The same for the scenario. Its own role has a side, so it can be left out.
	o = _limited(LIMITS.duplicate(true))
	var own: Dictionary = LIMITS.duplicate(true)
	own.can.squads.erase("side")
	_changed(o[0], "gods_eye", own)
	same(o[0].found.filter(func(f): return f.where.begins_with("gods_eye")).map(func(f): return f.text), [], "limits of a scenario")
	var rights = load(HOME + "gods_eye/rights.gd")
	rights.limits = load(HOME + "gods_eye/limits.gd")
	same(rights.allowed(o[0].scenarios.ridge), ["units", "effects"], "the parts that these need")
	same(rights.of_role(o[0].scenarios.ridge, "god"), ["units", "effects"], "of a role, too")
	# Every name in it is known by whoever renames something.
	var mentions = load(HOME + "edit/mentions.gd").new()
	mentions.setup(words, load(HOME + "format/map_data.gd").new())
	var got := {}
	for m in mentions.of(o[0].scenarios.ridge):
		if m.id == "gods_eye" or m.id == "seats.god":
			got[m.to] = got.get(m.to, 0) + 1
	same([got.get("values.men_left"), got.get("places.ridge_top"), got.get("seats.commander")], [4, 4, 2], "names in both limits: %s" % got)


func test_dismount() -> void:
	for x in [[null, true], [true, true], [false, true], ["yes", false], [1, false], [[true], false], [{}, false]]:
		var o := opened(ROLES)
		if x[0] != null:
			o[0].scenarios.ridge["dismount"] = x[0]
		_changed(o[0], "minutes", 5)
		var found: Array = o[0].found.filter(func(f): return f.level == "error").map(func(f): return f.text)
		check(found.is_empty() == x[1], "dismount %s in a scenario: %s" % [x[0], found])


# What costs something from above, in a dry run: [the lines of the plan, what is said about its shape].
const PAID_ABOVE := {
	"resources": {"supplies": {"name": "Supplies", "each_minute": 20}},
	"can": {
		"squads": {"do": "bring", "units": ["rifles", "mg"], "side": "west", "costs": {"supplies": 2}, "for_each": "man", "places": ["camp", "ridge"], "led_by": {"camp": "commander", "ridge": "me"}, "enemy_at_least": 50},
		"trucks": {"do": "bring", "units": ["truck"], "side": "west", "led_by": "ai", "most": 1},
		"smoke": {"do": "smoke", "for": "0:25", "costs": {"supplies": 5}, "rest": "1:00"},
		"lead": {"do": "order"}, "well": {"do": "heal", "costs": {"supplies": 1}, "for_each": "man"}, "fill": {"do": "refill"}, "off": {"do": "remove"},
	},
}
const PAID_ABOVE_WRONG := [
	[{"above": "tanks"}, "no \"tanks\" under"], [{"above": "smoke"}, "needs \"place\""], [{"above": "smoke", "place": "moon"}, "no place called"], [{"above": "smoke", "place": [1]}, "two numbers"],
	[{"above": "smoke", "place": "camp", "by": "commander"}, "has no \"smoke\""], [{"above": "smoke", "place": "camp", "units": ["mg"]}, "isn't known here"], [{"above": "lead", "group": "nobody", "place": "camp"}, "no group called"],
	[{"above": "squads", "units": ["tank"], "place": "camp"}, "isn't one of"], [{"above": "squads", "units": "mg", "place": "camp"}, "is a list"], [{"above": "squads", "units": ["mg:0"], "place": "camp"}, "isn't one of"],
	[{"above": "squads", "units": ["mg"], "place": "camp", "side": "north"}, "no side called"], [{"above": "squads", "units": ["mg"], "place": "camp", "as": "guard"}, "another group"], [{"above": "squads", "units": ["mg"], "place": "camp", "as": "A b"}, "small letters"],
	[{"above": "off", "group": "guard", "refused": 1}, "true or false"], [{"above": 7}, "under"], [{"above": "squads", "units": ["mg", "rifles:3"], "place": [3, 4.5], "by": "god", "as": "help", "refused": true, "note": "x"}, ""],
]


func _paid_above(plan: Array, change := Callable()) -> Dictionary:
	var o := opened(ROLES)
	var s: Dictionary = o[0].for_play("ridge").duplicate(true)
	s["values"] = s.values.merged({"supplies": {"type": "number", "start": 20, "least": 0, "most": 30}})
	s.seats["god"] = {"side": "", "name": "God", "gods_eye": PAID_ABOVE.duplicate(true)}
	s["gods_eye"] = "no"
	s.events["spent"] = {"when": {"is": "=supplies < 5"}, "do": [{"wait": "0:01"}]}
	s.events["they_came"] = {"when": {"enters": "ridge", "who": "west"}, "do": [{"wait": "0:01"}]}
	if change.is_valid():
		change.call(s)
	s["sums"] = {}
	find_sums(s.events, s["sums"])
	var dry = load(HOME + "story/dry_run.gd").new()
	dry.know_limits(load(HOME + "story/from_above.gd"), load(HOME + "gods_eye/limits.gd"))
	var whole := {"scenario": "ridge", "minutes": 4, "then": plan}
	same(dry.mistakes(whole, {"ridge": s}, o[0].pack.people), [], "the plan has the right shape")
	dry.begin(load(HOME + "story/engine.gd").new(), s, whole, words, func(x): return str(x))
	return {"dry": dry, "s": s}


func _said(dry) -> String:
	return "\n".join(dry.told.map(func(x): return x.text))


func test_somebody_above_in_a_dry_run() -> void:
	var got := _paid_above([])
	got.dry.finish()
	var s: Dictionary = got.s
	for x in PAID_ABOVE_WRONG:
		var said: Array = load(HOME + "story/dry_run.gd").mistakes({"scenario": "ridge", "then": [x[0].merged({"at": "1:00"})]}, {"ridge": s})
		check(said == [] if x[1] == "" else "".join(said).contains(x[1]), "%s: %s" % [x[0], said])
	# 20 are there, a machine gun with four men costs 8, and one comes back every three seconds.
	got = _paid_above([{"at": "0:01", "above": "squads", "units": ["mg"], "place": "camp", "as": "help"}, {"at": "0:02", "above": "smoke", "place": [0, 0]}, {"at": "0:03", "above": "squads", "units": ["rifles"], "place": "camp", "refused": true},
		{"at": "0:30", "above": "smoke", "place": "camp", "refused": true}, {"at": "0:31", "kill": "help", "leave": 1}, {"at": "0:32", "above": "well", "group": "help"}, {"at": "0:33", "above": "fill", "group": "help"},
		{"at": "1:05", "above": "smoke", "place": "camp"}, {"at": "1:06", "above": "lead", "group": "help", "place": "ridge", "refused": true}, {"at": "1:07", "above": "off", "group": "help"}])
	var dry = got.dry
	var seen := {}
	while dry.is_running():
		dry.step()
		if absf(dry.t - 0.5) < 0.01:
			seen["start"] = dry.above.state(dry, "god")
		if absf(dry.t - 2.5) < 0.01:
			seen["paid"] = dry.above.state(dry, "god")
			seen["group"] = [dry.groups.help.men, dry._where("help").map(roundi), dry.engine.about_group("help").owner, dry.engine.about_group("help").seat]
		if absf(dry.t - 33.5) < 0.01:
			seen["full"] = dry.groups.help.men
		if absf(dry.t - 230.0) < 0.05:
			seen["late"] = dry.above.state(dry, "god")
	var said := _said(dry)
	var report: Dictionary = dry.finish()
	same(report.wrong, [], "it goes as the plan says: %s" % said)
	same(seen.start.resources.supplies, {"has": 20.0, "most": 30.0}, "what is there at first")
	check(seen.start.can.squads == {"left": -1, "lacks": {}} and seen.start.can.trucks.left == 1, "what it can afford then: %s" % seen.start)
	same(seen.group, [4, [0, 200], "player", "commander"], "they are there, and belong to whom the maker says")
	same(seen.paid.resources.supplies.has, 7.0, "both are paid")
	check(seen.paid.can.squads.lacks.why == "costs" and absf(seen.paid.can.squads.lacks["in"] - 0.5) < 0.2, "the next one can be paid in a moment: %s" % seen.paid.can.squads)
	check(seen.paid.can.smoke.lacks.why == "waits" and absf(seen.paid.can.smoke.lacks["in"] - 59.5) < 0.3, "and smoke has to wait: %s" % seen.paid.can.smoke)
	same(seen.full, 4, "filled up")
	same(seen.late.resources.supplies.has, 30.0, "never more than fits")
	check(said.contains("it costs 16 supplies, and there are 7") and said.contains("led by somebody else") and not dry.groups.has("help"), "it says why not: %s" % said)
	# A plan that is wrong about it says so, both ways.
	dry = _paid_above([{"at": "0:01", "above": "trucks", "units": ["truck"], "place": "camp"}, {"at": "0:02", "above": "trucks", "units": ["truck"], "place": "camp"}, {"at": "0:03", "above": "squads", "units": ["mg"], "place": "ridge"},
		{"at": "0:04", "above": "squads", "units": ["mg"], "place": [900, 900]}, {"at": "0:05", "above": "smoke", "place": "camp", "refused": true}]).dry
	while dry.is_running():
		dry.step()
	report = dry.finish()
	same(report.wrong.map(func(x): return x.get_slice(": ", 0) if "should have worked" in x else x), ["At 0:02 \"trucks\" from above should have worked, but", "At 0:03 \"squads\" from above should have worked, but",
		"At 0:04 \"squads\" from above should have worked, but", "At 0:05 \"smoke\" from above should have been refused, and it worked."], "what came out otherwise: %s" % [report.wrong])
	same(dry.groups.keys().filter(func(n): return n.begins_with("eye_")), ["eye_group_1"], "one truck, with a name of its own")
	# The story hears of all of it.
	dry = _paid_above([{"at": "0:01", "kill": "enemy"}, {"at": "0:02", "above": "squads", "units": ["mg", "mg"], "place": "ridge"}, {"at": "0:10", "above": "squads", "units": ["mg"], "place": "ridge", "refused": true}, {"at": "0:20", "above": "squads", "units": ["mg:1"], "place": "ridge"}],
		func(s_): s_.seats.god.gods_eye.resources.supplies.erase("each_minute")).dry
	while dry.is_running():
		dry.step()
	report = dry.finish()
	check(report.events.spent == 1 and report.events.they_came == 1 and report.goals.take_ridge == "done", "events and goals: %s" % report)
	# Who is brought back is paid for, not who still stands.
	dry = _paid_above([{"at": "0:01", "above": "squads", "units": ["mg"], "place": "camp", "as": "help"}, {"at": "0:02", "kill": "help", "leave": 1}, {"at": "0:03", "above": "fill", "group": "help"}], func(s_):
		s_.seats.god.gods_eye.resources.supplies.erase("each_minute")
		s_.seats.god.gods_eye.can.fill.merge({"costs": {"supplies": 1}, "for_each": "man"})).dry
	while dry.is_running():
		dry.step()
	var left = dry.engine.value("supplies")
	same([dry.finish().wrong, dry.groups.help.men, left], [[], 4, 9], "3 of 4 were lost, and 3 are paid")
	# Without the limits at hand a plan with them isn't good by accident.
	var bare = load(HOME + "story/dry_run.gd").new()
	report = bare.play(load(HOME + "story/engine.gd").new(), got.s, {"scenario": "ridge", "minutes": 1, "then": [{"at": "0:01", "above": "smoke", "place": "camp"}]}, words, func(x): return str(x))
	check(report.wrong.size() == 1 and report.wrong[0].contains("doesn't know the limits"), "said: %s" % [report.wrong])


func test_the_dry_run_knows_choices() -> void:
	var reader = opened(ROLES)[0]
	var dry = load(HOME + "story/dry_run.gd")
	for x in [[{"brings": "gun"}, ""], [{"brings": "tanks"}, "can be"], [{"brings": 1}, "can be"], [{"other": "gun"}, "no role"], [3, "entries with names"]]:
		var said: String = "".join(dry.mistakes({"scenario": "ridge", "chosen": x[0]}, reader.scenarios, reader.pack.people))
		check(said == "" if x[1] == "" else said.contains(x[1]), "chosen %s: %s" % [x[0], said])


func test_renaming_follows_roles() -> void:
	var reader = opened(ROLES)[0]
	var mentions = load(HOME + "edit/mentions.gd").new()
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(words)
	mentions.setup(words, data)
	var spots: Array = mentions.used_by(reader.scenarios.ridge, "values.brings").map(func(m): return m.id + " " + m.spot)
	for spot in ["seats.commander choices.brings.value", "groups.medics with.brings", "events.cleared when.all.0.value"]:
		check(spot in spots, "%s is known: %s" % [spot, spots])


func damaged(pack: String, scenario: String, dry_run: String, times: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 7
	var odd := [null, true, false, 0, -1, 2.5, 1e300, "", "x", "$it", "$who", "0:10", "bridge", "column", "won", [], {}, [1], ["bridge"], {"a": 1}, [[]], "@", "@x",
		"=", "=wave", "=wave > 1", "=men(\"first\")", "=1 / 0", "=lost", "=helper", "=i", "$i", "$g", "$seen", "$seen_at", "riker", "lookout", "riker_spot", "contact", "=notices(\"guard\")", 41, {"return": true}, {"break": true}, {"let": "i", "to": 1}, {"note": "x"}]
	var o := opened(pack)
	var reader = o[0]
	var checker = o[1]
	var clean := {"pack": reader.pack.duplicate(true), "campaigns": reader.campaigns.duplicate(true), "scenarios": reader.scenarios.duplicate(true)}
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/dry/%s.json" % [pack, dry_run]))
	var played := 0
	var seen := []
	for i in times:
		reader.pack = clean.pack.duplicate(true)
		reader.campaigns = clean.campaigns.duplicate(true)
		reader.scenarios = clean.scenarios.duplicate(true)
		reader.found.clear()
		for k in dice.randi_range(1, 3):
			damage([reader.scenarios[scenario], reader.scenarios[scenario], reader.scenarios[scenario], reader.pack, reader.campaigns.get("night_bridge", reader.pack)][dice.randi() % 5], dice, odd)
		var was := catcher.errors.size()
		if checker.check() and played < 200:
			played += 1
			var dry = load(HOME + "story/dry_run.gd").new()
			var one := plan.duplicate(true)
			one["minutes"] = 6
			if dry.mistakes(one, reader.scenarios, reader.pack.get("people", {}) if reader.pack.get("people") is Dictionary else {}).is_empty():
				dry.play(load(HOME + "story/engine.gd").new(), reader.for_play(scenario), one, words, reader.words)
		for text in catcher.errors.slice(was):
			if not text in seen:
				seen.append(text)
				check(false, "damage %d: %s" % [i, text])
	catcher.errors.clear()
	check(played > 50, "enough damaged files were played: %d" % played)


# --- Steps inside steps, results and sums

func marks(p: Play) -> Array: return p.shown("card").map(func(m): return m.text)


func steps(list: Array, more := {}) -> Play:
	return play({"events": {"e": {"when": {"after": "0:01"}, "do": list}}}.merged(more))


func test_if_and_repeats() -> void:
	var card := func(x): return {"card": x}
	same(marks(steps([{"if": {"value": "alarm"}, "then": [card.call("yes")], "else": [card.call("no")]}, card.call("after")]).run(2)), ["no", "after"], "if")
	same(marks(steps([{"if": {"value": "alarm"}, "then": [card.call("yes")]}, card.call("after")]).run(2)), ["after"], "without else")
	same(steps([{"repeat": [{"add": "n", "by": "$i"}], "times": 2, "as": "i"}]).run(2).e.report()["values"].n, 3, "the round has a number")
	same(marks(steps([{"repeat": [{"repeat": [card.call("x"), {"if": {"is": "=j == 2"}, "then": [{"break": true}]}, card.call("y")], "times": 3, "as": "j"}], "times": 2}, card.call("z")]).run(2)),
		["x", "y", "x", "x", "y", "x", "z"], "break leaves the inner one only")
	same(marks(steps([{"repeat": [card.call("x"), {"return": true}], "times": 3}, card.call("z")]).run(2)), ["x"], "return leaves the event")
	same(marks(steps([{"use": "a"}, card.call("z")], {"own_steps": {"a": {"do": [{"repeat": [card.call("x"), {"if": {"alive": "us"}, "then": [{"return": true}]}], "times": 3}, card.call("y")]}}}).run(2)),
		["x", "z"], "return leaves only the own step")
	same(marks(steps([{"aside": [card.call("x")]}, {"note": "words"}, {"repeat": [], "times": 100}, card.call("z")]).run(2)), ["z"], "set aside, a comment, nothing to repeat")
	same(steps([{"repeat": [{"wait": "0:10"}, {"add": "n", "by": 1}], "times": 3}]).run(22).e.report()["values"].n, 2, "waiting inside")
	same(marks(steps([{"repeat": [{"wait": "0:02", "meanwhile": true}, card.call("x")], "times": 2}]).run(1.2)), ["x", "x"], "meanwhile inside")


func test_each() -> void:
	var each := func(who): return [{"each": who, "as": "g", "do": [{"order": "$g", "do": "hold", "place": "hill"}, {"wait": "0:01"}]}]
	same(steps(each.call(["us", "them"])).run(5).orders("order").map(func(m): return m.group), ["us", "them"], "a list")
	same(steps(each.call({"of": "west"})).run(5).orders("order").map(func(m): return m.group), ["us", "more"], "a side")
	same(steps(each.call({"of": "east"})).run(5).orders("order").map(func(m): return m.group), ["them"], "only those on the field")


func test_while() -> void:
	var p := steps([{"while": {"alive": "them"}, "do": [{"card": "x"}]}, {"card": "over"}])
	p.run(3)
	var rounds: int = marks(p).size()
	check(rounds in [8, 9], "four rounds in a second: %d in two" % rounds)
	p.f.men("them", 0)
	p.run(1)
	same(marks(p).back(), "over", "it ends")
	same(marks(steps([{"while": {"gone": "them"}, "do": [{"card": "x"}]}, {"card": "over"}]).run(2)), ["over"], "not once")
	same(marks(steps([{"while": {"alive": "them"}, "do": []}, {"card": "over"}]).run(249)), [], "nearly 1,000 rounds")
	same(marks(steps([{"while": {"alive": "them"}, "do": []}, {"card": "over"}]).run(253)), ["over"], "at most 1,000 rounds")


func test_sums() -> void:
	var sums := {"=1 + 2 * 3": 7, "=(1 + 2) * 3": 9, "=7 / 2": 3.5, "=-7 % 3": 2, "=1 / 0": 0, "=5 % 0": 0, "=2 - 3 - 4": -5, "=n + 1": 3, "=men(\"us\") * 2": 20, "=men(\"late\")": 0,
		"=vehicles(\"us\")": 0, "=math.min(3, 4) + math.max(3, 4)": 7, "=math.floor(-1.5)": -2, "=math.abs(-3)": 3, "=1000000 * 1000000": 1000000, "=n > 1 and not alarm": true,
		"=n == 2 or alarm": true, "=way == \"north\"": true, "=way ~= \"south\"": true, "=0.1 + 0.2 == 0.3": true, "=n >= 3": false, "=left + 1": 6, "=1 < 2 and 2 < 3": true}
	var list := [{"let": "left", "to": 5}]
	for x in sums:
		list.append({"let": "r%d" % list.size(), "to": x})
	var p := steps(list + [{"wait": "0:10"}], {"values": {"n": {"type": "number", "start": 2}, "way": {"type": "word", "start": "north", "of": ["north", "south"]}}})
	p.run(2)
	var fill: Dictionary = p.e._m.runs[0].stack[0].fill
	for i in sums.size():
		var want = sums.values()[i]
		check(typeof(fill["r%d" % (i + 1)]) == typeof(want) and fill["r%d" % (i + 1)] == want, "%s gives %s" % [sums.keys()[i], str(fill["r%d" % (i + 1)])])
	same(steps([{"wait": "=2 + n"}, {"card": "== Night =="}]).run(2.5).shown("card"), [], "a wait")
	same(marks(steps([{"wait": "=2 + n"}, {"card": "== Night =="}]).run(3.5)), ["== Night =="], "a title may begin with =")
	same(play({"events": {"f": {"when": {"is": "=n > 1"}, "do": [{"card": "x"}]},
		"e": {"when": {"after": "0:01"}, "do": [{"add": "n", "by": 1}, {"wait": "0:02"}, {"add": "n", "by": 1}]}}}).run(5).when("f").size(), 1, "an event can wait for a sum")
	var dice := steps([{"repeat": [{"let": "d", "to": "=math.random(1, 6)"}, {"set": "n", "to": "=d"}, {"card": "x", "for": "=n"}], "times": 50}], {"values": {"n": {"type": "number", "start": 0}}}).run(2)
	var got := dice.shown("card").map(func(m): return int(m.seconds))
	check(got.min() == 1 and got.max() == 6, "a die: %s" % str(got))


func test_results_of_orders() -> void:
	var list := [{"order": "them", "do": "hold", "place": "hill", "and_wait": true, "give_up": "0:05", "as": "done"}, {"if": {"is": "=done"}, "then": [{"card": "yes"}], "else": [{"card": "no"}]}]
	same(marks(steps(list).run(2)), ["yes"], "it was done")
	var p := steps(list)
	p.answer_orders = false
	same(marks(p.run(3)), [], "waiting")
	same(marks(p.run(6)), ["no"], "given up")
	p = steps(list)
	p.f.men("them", 0)
	same(marks(p.run(3)), ["no"], "nobody to order")


func test_steps_inside_steps_can_be_saved() -> void:
	var o := opened(WAVES)
	same(o[1].errors(), 0, o[1].as_text())
	var s: Dictionary = o[0].for_play("waves")
	var run := func(at: float) -> Array:
		var p := Play.new()
		p.e = load(HOME + "story/engine.gd").new()
		p.e.setup(s, p.f, {"seed": 3})
		for i in 2600:
			if absf(i * 0.05 - at) < 0.001:
				var saved: String = JSON.stringify(p.e.save())
				p.take()
				p.e = load(HOME + "story/engine.gd").new()
				p.e.setup(s, p.f, {"seed": 3})
				p.e.load_state(JSON.parse_string(saved))
				p.screens.append_array([])
				p.e.for_screens()
				p.e.for_game()
			if i == 1300: p.f.men("first", 0)
			if i == 2000: p.f.men("second", 0)
			p.e.tick(0.05)
			p.take()
		return JSON.parse_string(JSON.stringify([p.game, p.screens, p.e.report()["values"]]))
	var whole: Array = run.call(-1.0)
	check(whole[0].size() > 4 and whole[1].size() > 4, "something happened: %d, %d" % [whole[0].size(), whole[1].size()])
	for at in [0.1, 11.0, 20.0, 27.0, 40.0, 55.0, 62.0, 70.0, 90.0, 101.0]:
		check(run.call(at) == whole, "saved at %s" % at)


func test_names_and_comments_change_nothing() -> void:
	for pack in [PACK, WAVES]:
		var o := opened(pack)
		for n in o[0].scenarios:
			var out := []
			for i in 2:
				if i == 1: strip(o[0].scenarios[n])
				var plan := {"scenario": n, "minutes": 5}
				var dry = load(HOME + "story/dry_run.gd").new()
				out.append(JSON.stringify(dry.play(load(HOME + "story/engine.gd").new(), o[0].for_play(n), plan, words, o[0].words)))
			check(out[0] == out[1], "%s plays the same without its comments" % n)


func strip(x) -> void:
	if x is Dictionary:
		for part in ["events", "own_steps"]:
			for e in x.get(part, {}).values() if x.get(part) is Dictionary else []:
				e.erase("name")
				e.erase("folder")
		x.erase("desk")
		x.erase("note")
		for key in x: strip(x[key])
	elif x is Array:
		for y in x: strip(y)


## Many rounds inside of many rounds stop the events, not the game.
func test_endless_repeats_are_stopped() -> void:
	var deep := []
	for i in 7: deep = [{"repeat": deep, "times": 100}]
	var from := Time.get_ticks_msec()
	var p := steps(deep).run(2)
	check(p.e.report().stopped != "" and Time.get_ticks_msec() - from < 1000, "stopped after %d ms: %s" % [Time.get_ticks_msec() - from, p.e.report().stopped])


const WRONG_STEPS := [      # steps of an event, and a part of what the checker says about them
	[[{"if": {"alive": "platoon"}}], "needs \"then\""],
	[[{"if": {"alive": "platon"}, "then": [{"wait": "0:01"}]}], "platon"],
	[[{"if": {"alive": "platoon"}, "then": [{"sned": "first"}]}], "sned"],
	[[{"repeat": [{"wait": "0:01"}], "times": 101}], "from 0 to 100"],
	[[{"repeat": [{"wait": "0:01"}], "times": 2.5}], "whole number"],
	[[{"repeat": [{"wait": "0:01"}], "times": "=lost"}], "has to give a number"],
	[[{"each": ["platoon", "nobody"], "as": "g", "do": [{"wait": "0:01"}]}], "nobody"],
	[[{"each": [], "as": "g", "do": [{"wait": "0:01"}]}], "1 to 40"],
	[[{"each": {"of": "south"}, "as": "g", "do": [{"wait": "0:01"}]}], "south"],
	[[{"each": ["platoon"], "do": [{"wait": "0:01"}]}], "needs \"as\""],
	[[{"each": ["platoon"], "as": "g", "do": [{"wait": "$g"}]}], "is a group"],
	[[{"each": ["platoon"], "as": "wave", "do": [{"wait": "0:01"}]}], "a value called \"wave\""],
	[[{"break": true}], "none around it"],
	[[{"return": true}, {"wait": "0:01"}], "never reached"],
	[[{"return": false}], "\"return\": true"],
	[[{"let": "left", "to": 1}, {"let": "left", "to": 2}], "is there already"],
	[[{"if": {"alive": "platoon"}, "then": [{"let": "left", "to": 1}]}, {"wait": "=left"}], "called \"left\""],
	[[{"let": "it", "to": 1}], "can't be a name"],
	[[{"wait": "=wave +"}], "can't be read"],
	[[{"wait": "=waev + 1"}], "waev"],
	[[{"wait": "=lost + 1"}], "a switch"],
	[[{"wait": "=men(\"nobody\")"}], "nobody"],
	[[{"set": "lost", "to": "=wave + 1"}], "\"lost\" is a switch"],
	[[{"set": "wave", "to": "=wave > 1"}], "\"wave\" is a number"],
	[[{"if": {"is": "=wave"}, "then": [{"wait": "0:01"}]}], "neither true nor false"],
	[[{"if": {"is": "=not wave"}, "then": [{"wait": "0:01"}]}], "Compare the number"],
	[[{"if": {"is": "=wave or 5"}, "then": [{"wait": "0:01"}]}], "Compare the number"],
	[[{"if": {"is": "=wave == lost"}, "then": [{"wait": "0:01"}]}], "never be the same"],
	[[{"wait_until": {"is": "=math.random(1, 6) == 6"}}], "dice"],
	[[{"while": {"is": "=math.random(1, 6) == 6"}, "do": [{"wait": "0:01"}]}], "dice"],
	[[{"order": "first", "do": "hold", "place": "farm", "as": "done"}], "and_wait"],
	[[{"order": "first", "do": "hold", "place": "farm", "spread": 5000}], "from 0 to 1000"],
	[[{"order": "first", "do": "hold", "place": "farm", "spread": 20}], "doesn't know it yet"],
	[[{"order": "first", "do": "move", "place": "farm", "forced": true}], "doesn't know it yet"],
	[[{"send": "second", "by": "walk"}], "doesn't know it yet"],
	[[{"aside": [5]}], "entry with { }"],
	[[{"note": 5}], "A comment is text"],
	[[{"send": "=wave"}], "=wave"],
	[[{"warn": ["first"], "about": "$seen"}], "no blank called"],
	[[{"order": "first", "do": "move", "place": "farm", "quiet": true}], "has no \"quiet\""],
	[[{"order": "first", "do": "hold", "place": "farm", "for": "0:10"}], "has no \"for\""],
	[[{"order": "first", "do": "search"}], "needs \"place\""],
	[[{"nearest": ["first"], "to": "farm"}], "\"as\""],
	[[{"wait": "=men_at_start(\"nobody\")"}], "nobody"],
	[[{"wait": "=notices(5)"}], "can't be read"],
	[[{"wait": "=notices(\"nobody\")"}], "nobody"],
	[[{"protect": "hale", "how": "very"}], "very"],
	[[{"repeat": [{"repeat": [{"repeat": [{"repeat": [{"repeat": [{"repeat": [{"repeat": [{"repeat": [{"wait": "0:01"}], "times": 1}], "times": 1}], "times": 1}], "times": 1}], "times": 1}], "times": 1}], "times": 1}], "times": 1}], "too deeply"],
]


func test_mistakes_in_steps_inside_steps() -> void:
	var o := opened(WAVES)
	var clean: Dictionary = o[0].scenarios.waves
	var right := [[{"if": {"is": "=math.random(1, 6) == 6"}, "then": [{"wait": "0:01"}]}], [{"if": {"alive": "platoon"}, "then": [{"let": "x", "to": 1}, {"wait": "=x"}], "else": [{"let": "x", "to": 2}, {"wait": "=x"}]}],
		[{"note": "only words"}, {"wait": "=30 + 10 * wave"}], [{"set": "lost", "to": "=wave > 2 and not lost"}], [{"let": "who", "to": "$it"}, {"order": "$who", "do": "hold", "place": "farm"}]]
	for i in WRONG_STEPS.size() + right.size():
		var list: Array = WRONG_STEPS[i][0] if i < WRONG_STEPS.size() else right[i - WRONG_STEPS.size()]
		o[0].scenarios.waves = clean.duplicate(true)
		o[0].scenarios.waves.events["x"] = {"when": {"alive": "platoon"}, "do": list}
		o[0].found.clear()
		o[1].check()
		var said: Array = o[0].found.filter(func(f): return f.level == "error").map(func(f): return "%s: %s" % [f.where, f.text])
		if i < WRONG_STEPS.size():
			check(said.any(func(x): return x.contains(WRONG_STEPS[i][1])), "%s\n    says: %s" % [JSON.stringify(list), said])
		else:
			check(said.is_empty(), "%s\n    says: %s" % [JSON.stringify(list), said])


func own(x): return x.duplicate(true) if x is Array or x is Dictionary else x


func damage(data, dice: RandomNumberGenerator, odd: Array) -> void:
	while true:
		if (not data is Dictionary and not data is Array) or data.is_empty():
			return
		var key = data.keys()[dice.randi() % data.size()] if data is Dictionary else dice.randi() % data.size()
		if (data[key] is Dictionary or data[key] is Array) and not data[key].is_empty() and dice.randf() < 0.85:
			data = data[key]
			continue
		var how := dice.randi() % 4
		if how == 0 and data is Dictionary:
			data.erase(key)
		elif how == 1 and data is Dictionary:
			data[data.keys()[dice.randi() % data.size()]] = own(data[key])
		elif how == 2 and data is Dictionary:
			data[["x", "note", "meanwhile", "waits", "Bad Name", "all", "not"][dice.randi() % 7]] = own(odd[dice.randi() % odd.size()])
		else:
			data[key] = own(odd[dice.randi() % odd.size()])
		return


# --- Events

func test_once_repeat_and_rest() -> void:
	var see := {"enters": "hill", "who": "us"}
	var p := play({"events": {
		"once": {"when": see, "do": []}, "often": {"when": see, "repeat": {"rest": "0:02"}, "do": []},
		"twice": {"when": see, "repeat": {"rest": "0:01", "most": 2}, "do": []}}})
	p.run(1)
	same(p.ran("once"), 0, "nobody there yet")
	p.f.places["us hill"] = 1
	p.run(9.5)
	same([p.ran("once"), p.ran("often"), p.ran("twice")], [1, 5, 2], "runs")


# An area that goes along with somebody always has them in it. "West is near Ben" asks for others of West.
func test_who_goes_along_with_an_area_doesnt_come_near() -> void:
	for around in ["us", "ben"]:
		for watching in [false, true]:
			var p := play({"places": {"near": {"around": around, "radius": 30}}, "groups": {"us": {"side": "west", "units": ["rifles"], "at": "farm", "seat": "one", "people": ["ben"]}},
				"events": {"side": {"when": {"enters": "near", "who": "west"}, "do": [{"owner": "$it", "to": "ai"}]}, "self": {"when": {"enters": "near", "who": "us"}, "do": []}, "enemy": {"when": {"enters": "near", "who": "east"}, "do": []}},
				"goals": {"meet": {"do": "reach", "place": "near", "text": "x"}}}, {}, watching)
			var put_in := func(group: String, side: String, own: int, all: int) -> void:
				p.f.places["%s near" % group] = own
				p.f.places["%s near" % side] = all
				if watching: p.f.tell()
			put_in.call("us", "west", 10, 10)
			p.run(2)
			same([p.ran("side"), p.ran("self"), p.ran("enemy"), p.e.report().goals.meet], [0, 1, 0, "open"], "only they themselves are there: %s" % around)
			put_in.call("more", "west", 1, 11)
			p.run(2)
			same([p.ran("side"), p.e.report().goals.meet], [1, "done"], "another group of theirs comes: %s" % around)
			same(p.orders("owner")[-1].group, "more", "and it is the one that came")


func test_stays_true_is_not_wait() -> void:
	var see := {"enters": "hill", "who": "us"}
	var p := play({"events": {
		"stays": {"when": see, "stays_true": "0:03", "do": []},
		"waits": {"when": see, "do": [{"wait": "0:03"}, {"card": "a"}, {"wait": "0:02"}, {"card": "b"}]}}})
	p.f.places["us hill"] = 1
	p.run(1)
	p.f.places["us hill"] = 0
	p.run(4)
	p.f.places["us hill"] = 1
	p.run(4)
	check(p.when("stays").size() == 1 and p.when("stays")[0] >= 7.9, "stays_true starts anew: %s" % str(p.when("stays")))
	var cards := p.shown("card").map(func(m): return m.t)
	check(cards.size() == 2 and absf(cards[0] - 3.0) < 0.4 and absf(cards[1] - cards[0] - 2.0) < 0.11, "two waits in a row: %s" % str(cards))


func test_time_since_another_event() -> void:
	var p := play({"events": {"first": {"when": {"after": "0:02"}, "do": []}, "second": {"when": {"after": "0:03", "since": "first"}, "do": []}}})
	p.run(8)
	check(absf(p.when("second")[0] - p.when("first")[0] - 3.0) < 0.3, str(p.when("second")))


func test_counting_groups() -> void:
	var conditions := {
		"gone": {"gone": "us"}, "half": {"half": "us"}, "alive": {"alive": "us"}, "few": {"men": "us", "at_most": 4}, "many": {"men": "us", "at_least": 9},
		"share": {"enters": "hill", "who": "us", "share": "half"}, "all_there": {"enters": "hill", "who": "us", "share": "all"},
		"late_gone": {"gone": "late"}, "late_half": {"half": "late"}, "late_not_alive": {"not": {"alive": "late"}}}
	var events := {}
	for n in conditions: events[n] = {"when": conditions[n], "do": []}
	var p := play({"events": events})
	var now := func() -> Array: return conditions.keys().filter(func(n): return p.ran(n) > 0)
	p.run(1)
	same(now.call(), ["alive", "many", "late_not_alive"], "everyone is well")
	p.f.men("us", 6)
	p.f.places["us hill"] = 2
	p.run(1)
	same(now.call(), ["alive", "many", "late_not_alive"], "six left, two there")
	p.f.men("us", 4)
	p.run(1)
	same(now.call(), ["half", "alive", "few", "many", "share", "late_not_alive"], "four left, two there")
	p.f.men("us", 0)
	p.f.places["us hill"] = 0
	p.run(1)
	check("gone" in now.call() and not "all_there" in now.call() and not "late_gone" in now.call(), "nobody left: %s" % str(now.call()))


func test_groups_of_vehicles_count_vehicles() -> void:
	var p := play({"groups": {"cars": {"side": "west", "units": ["truck", "truck", "truck"], "at": "farm", "counted_in": "vehicles"}},
		"events": {"lost_one": {"when": {"vehicles": "cars", "at_most": 2}, "do": []}, "half": {"when": {"half": "cars"}, "do": []}, "gone": {"when": {"gone": "cars"}, "do": []}}})
	p.f.groups["cars"] = {"men": 6, "vehicles": 2, "men_at_start": 6, "vehicles_at_start": 3}
	p.run(1)
	same([p.ran("lost_one"), p.ran("half"), p.ran("gone")], [1, 0, 0], "one of three lost")
	p.f.groups["cars"] = {"men": 2, "vehicles": 0, "men_at_start": 6, "vehicles_at_start": 3}
	p.run(1)
	same([p.ran("half"), p.ran("gone")], [1, 1], "all lost, two drivers alive")


func test_it_is_whoever_set_it_off() -> void:
	var p := play({"events": {
		"side": {"when": {"enters": "hill", "who": "east"}, "do": [{"remove": "$it"}]},
		"none": {"when": {"after": "0:01"}, "do": [{"remove": "$it"}, {"wait_until": {"gone": "$it"}}, {"card": "x"}]}}})
	p.f.places["them hill"] = 3
	p.f.places["east hill"] = 3
	p.run(2)
	same(p.orders("remove").map(func(m): return m.group), ["them"], "only the group that was there")
	same(p.shown("card").size(), 1, "steps go on")


func test_steps_side_by_side_and_own_steps() -> void:
	var p := play({
		"talks": {"t": {"lines": [line("ann", 5.0)]}},
		"own_steps": {"hit": {"blanks": {"where": "place", "who": "group"}, "do": [{"fire": "$where"}, {"wait": "0:01"}, {"order": "$who", "do": "attack", "place": "$where"}]}},
		"events": {"e": {"when": {"after": "0:01"}, "do": [{"talk": "t", "meanwhile": true}, {"use": "hit", "where": "hill", "who": "them"}, {"card": "after"}, {"talk": "t"}, {"card": "last"}]}}})
	p.run(3)
	same(p.orders("fire")[0].place, "hill", "the blank is filled")
	same(p.orders("order")[0].place, "hill", "after its wait")
	same(p.shown("card").size(), 1, "the talk doesn't hold it up")
	p.run(10)
	check(p.shown("card").size() == 2 and p.shown("card")[1].t > 10.9, "the second talk waits for the first and is waited for")


func test_waiting_for_orders_and_conditions() -> void:
	var go := {"order": "them", "do": "move", "place": "farm"}
	var p := play({"events": {
		"a": {"when": {"after": "0:01"}, "do": [go.merged({"and_wait": true, "give_up": "0:05"}), {"card": "a"}]},
		"b": {"when": {"after": "0:20"}, "do": [{"wait_until": {"value": "alarm"}, "give_up": "0:04"}, {"card": "b"}, {"wait_until": {"value": "alarm"}}, {"card": "c"}]},
		"c": {"when": {"after": "0:30"}, "do": [{"set": "alarm", "to": true}]},
		"there": {"when": {"arrived": "them"}, "do": []}, "lost": {"when": {"gave_up": "them"}, "do": []}}})
	p.answer_orders = false
	p.run(8)
	check(p.shown("card").size() == 1 and absf(p.shown("card")[0].t - 6.0) < 0.4, "gives up: %s" % str(p.shown("card")))
	same(p.ran("there"), 0, "not there yet")
	p.e.hear({"m": "done", "id": p.orders("order")[0].id})
	p.run(1)
	same([p.ran("there"), p.ran("lost")], [1, 0], "arrived")
	p.run(24)
	same(p.shown("card").map(func(m): return m.text), ["a", "b", "c"], "wait_until")
	check(absf(p.shown("card")[2].t - 30.0) < 0.6, "as soon as it is true")


## Whoever gets another leader or is taken away in the middle of an order hasn't given up.
func test_replaced_is_no_giving_up() -> void:
	for step in [{"owner": "them", "to": "ai"}, {"remove": "them"}]:
		for why in ["replaced", "group_gone", "stuck"]:
			var p := play({"events": {"a": {"when": {"after": "0:01"}, "do": [{"order": "them", "do": "move", "place": "farm"}, {"wait": "0:02"}, step]},
				"x": {"when": {"gave_up": "them"}, "do": []}, "y": {"when": {"arrived": "them"}, "do": []}}})
			p.answer_orders = false
			p.run(4)
			p.e.hear({"m": "failed", "id": p.orders("order")[0].id, "why": why})
			p.run(1)
			same([p.ran("x"), p.ran("y")], [0 if why == "replaced" or step.has("remove") else 1, 0], "%s, %s" % [step, why])


func test_orders_to_nobody() -> void:
	var p := play({"events": {"e": {"when": {"after": "0:01"}, "do": [
		{"order": "late", "do": "move", "place": "farm", "and_wait": true}, {"owner": "late", "to": "ai"}, {"card": "on"}]}, "x": {"when": {"gave_up": "late"}, "do": []}}})
	p.run(2)
	same(p.orders("order").size(), 0, "no order goes out")
	same(p.shown("card").size(), 1, "the steps go on")
	same(p.ran("x"), 1, "gave_up")


## A patrol goes round and round for as long as there is one, and somebody who comes later can still be waited for.
func test_a_round_ends_with_its_group() -> void:
	var round_ := {"when": {"any": [{"arrived": "them"}, {"gave_up": "them"}]}, "repeat": {"rest": "0:02"}, "do": [{"order": "them", "do": "move", "place": "hill", "and_wait": true}, {"order": "them", "do": "move", "place": "farm"}]}
	var p := play({"events": {"a": {"when": {"after": "0:01"}, "do": [{"order": "them", "do": "move", "place": "farm"}]}, "round": round_, "gone": {"when": {"after": "0:40"}, "do": [{"remove": "them"}]}}})
	p.run(39)
	var before: int = p.ran("round")
	check(before > 3, "it goes round: %d" % before)
	p.run(60)
	check(p.ran("round") <= before + 2, "and ends with them: %d, then %d" % [before, p.ran("round")])
	p = play({"events": {"first": {"when": {"after": "0:01"}, "do": [{"order": "late", "do": "move", "place": "farm"}]},
		"try": {"when": {"gave_up": "late"}, "do": [{"order": "late", "do": "move", "place": "farm"}], "repeat": {"rest": "0:02"}}}})
	p.run(20)
	check(p.ran("try") > 5, "whoever waits may still come: %d" % p.ran("try"))


func test_sending_a_group() -> void:
	var p := play({"groups": {"late": {"side": "east", "units": ["rifles"], "at": "hill", "waits": true, "order": {"do": "attack", "place": "farm"}, "owner": "ai"}},
		"events": {"e": {"when": {"after": "0:01"}, "do": [{"send": "late"}, {"send": "late"}, {"card": "x"}]}, "here": {"when": {"alive": "late"}, "do": []}}})
	p.answer_orders = false
	p.run(2)
	same([p.orders("send").size(), p.ran("here"), p.shown("card").size()], [1, 0, 0], "under way")
	p.e.hear({"m": "done", "id": p.orders("send")[0].id})
	p.run(1)
	same(p.game.filter(func(m): return m.get("group") == "late").map(func(m): return m.m), ["send", "owner", "order"], "first owner, then order")
	same([p.ran("here"), p.shown("card").size()], [1, 1], "here")


func test_dice() -> void:
	var hits := 0
	for i in 200:
		var p := play({"events": {"e": {"when": {"chance": 30}, "do": []}}}, {"seed": i})
		p.run(3)
		hits += p.ran("e")
	check(hits > 40 and hits < 80, "thrown once and not at every look: %d of 200" % hits)
	var often := play({"events": {"e": {"when": {"chance": 50}, "repeat": {"rest": "0:01"}, "do": []}}}, {"seed": 3}).run(60)
	check(often.ran("e") > 15 and often.ran("e") < 50, "a repeating one is thrown again: %d" % often.ran("e"))


func test_values_and_their_limits() -> void:
	var p := play({"remember": {"old": {"type": "switch", "start": false}}, "events": {
		"add": {"when": {"after": "0:01"}, "repeat": {"rest": "0:01"}, "do": [{"add": "n", "by": 1}]},
		"two": {"when": {"value": "n", "at_least": 2, "at_most": 2}, "do": []}, "three": {"when": {"value": "n", "equals": 3}, "do": [{"set": "old", "to": false}]},
		"old": {"when": {"value": "old"}, "do": []}}}, {"remember": {"old": true, "unknown": 5}})
	p.run(9)
	same([p.ran("two"), p.ran("three"), p.ran("old")], [1, 1, 1], "runs")
	same(p.e.report()["values"].n, 3, "stays within its limits")
	same(p.e.report().remember, {"old": false}, "remembered")


func test_stages_and_switched_off_events() -> void:
	var p := play({"stages": ["quiet", "loud"], "events": {
		"loud_only": {"stage": "loud", "when": {"after": "0:01"}, "do": []}, "asleep": {"off": true, "when": {"after": "0:01"}, "do": []},
		"go": {"stage": "quiet", "when": {"after": "0:03"}, "do": [{"stage": "loud"}, {"event": "asleep", "on": true}, {"wait": "0:01"}, {"card": "x"}]}}})
	p.run(2)
	same([p.ran("loud_only"), p.ran("asleep")], [0, 0], "deaf")
	p.run(3)
	same([p.ran("loud_only"), p.ran("asleep"), p.shown("card").size()], [1, 1, 1], "listening, and steps under way go on")
	same(play({"stages": ["quiet", "loud"]}, {"stage": "loud"}).run(1).shown("stage")[0].stage, "loud", "started in the middle")


func test_a_storm_of_events_is_stopped() -> void:
	var many := {}
	for i in 300: many["e%d" % i] = {"when": {"after": "0:01"}, "do": [{"card": "x"}]}
	var p := play({"events": many}).run(3)
	check(p.e.report().stopped == "", "300 events at once are spread out: " + p.e.report().stopped)
	var steps := []
	steps.resize(200)
	steps.fill({"add": "n", "by": 1})
	p = play({"own_steps": {"a": {"do": steps}}, "events": {"e": {"when": {"after": "0:01"}, "do": [{"use": "a"}, {"use": "a"}, {"use": "a"}]}, "later": {"when": {"after": "0:05"}, "do": []}}}).run(8)
	same([p.shown("trouble").size(), p.ran("later")], [1, 0], "too many steps stop the events")
	p = play({"events": {"e": {"when": {"after": "0:00"}, "repeat": {"rest": "0:01"}, "do": [{"wait": "9:00"}]}}}).run(300)
	same([p.shown("trouble").size(), p.ran("e")], [0, 1], "a repeating event doesn't pile up")


# --- Talks

func test_who_may_speak() -> void:
	var p := play({"talks": {
		"story": {"kind": "story", "lines": [line("ann", 3.0), line("ann", 3.0)]}, "battle": {"kind": "battle", "lines": [line("ann", 2.0)]},
		"chat": {"kind": "chatter", "lines": [line("ann", 20.0)]}, "long": {"lines": [line("ann", 15.0)]}},
		"events": {
			"a": {"when": {"after": "0:01"}, "do": [{"talk": "chat"}]}, "b": {"when": {"after": "0:03"}, "do": [{"talk": "story"}]},
			"c": {"when": {"after": "0:04"}, "do": [{"talk": "battle"}]}, "d": {"when": {"after": "0:05"}, "do": [{"talk": "chat"}, {"card": "on"}]},
			"e": {"when": {"after": "0:20"}, "do": [{"talk": "long"}]}, "f": {"when": {"after": "0:21"}, "do": [{"talk": "battle"}]}}})
	p.run(40)
	same(p.shown("line").map(func(m): return [m.talk, m.line]), [["chat", 1], ["story", 1], ["story", 2], ["battle", 1], ["long", 1]], "order of lines")
	same(p.shown("line_end").map(func(m): return m.cut), [true, false, false, false, false], "chatter is cut, nothing else")
	same(p.shown("card").size(), 1, "chatter that isn't said holds nothing up")


func test_who_speaks_for_the_dead() -> void:
	var p := play({"talks": {"t": {"lines": [line("ben"), line("cat"), line("ann")]}}, "events": {"e": {"when": {"after": "0:01"}, "do": [{"talk": "t"}]}, "said": {"when": {"said": "t"}, "do": []}}})
	p.f.people = {"ben": "dead", "cat": "wounded"}
	p.run(8)
	same(p.shown("line").map(func(m): return [m.line, m.who]), [[1, "ann"], [3, "ann"]], "stand-in, left out, alive")
	same(p.ran("said"), 1, "said")


func ask(asked := "west") -> Dictionary:
	return {"talks": {"t": {"lines": [line("ann")], "then_ask": {"text": "?", "within": "0:10", "asked": asked, "choices": [
		{"say": "a", "set": {"n": 1}}, {"say": "b", "set": {"n": 2}}, {"say": "c", "set": {"n": 3}, "otherwise": true}]}}},
		"events": {"e": {"when": {"after": "0:01"}, "do": [{"talk": "t"}, {"card": "x"}]}}}


func test_choices() -> void:
	var both := {"seats": {"one": "player", "two": "player"}}
	var p := play(ask()).run(5)
	var a: Dictionary = p.shown("ask")[0]
	same([a["default"], a.seats, a.talk, a.until], [3, ["one"], "t", snappedf(a.t + 10.0, 0.01)], "the question")
	for wrong in [{"choice": 9}, {"choice": 0}, {"seat": "two"}, {"ask": 99}, {"seat": "nobody"}]:
		p.e.hear({"m": "answer", "ask": a.ask, "choice": 1, "seat": "one"}.merged(wrong, true))
	p.run(1)
	same(p.shown("answered").size(), 0, "wrong answers don't count")
	p.e.hear({"m": "answer", "ask": a.ask, "choice": 2, "seat": "one"})
	p.run(1)
	same([p.shown("answered")[0].choice, p.shown("answered")[0].by, p.e.report()["values"].n, p.shown("card").size()], [2, "one", 2, 1], "answered")
	p = play(ask()).run(20)
	same([p.shown("answered")[0].choice, p.shown("answered")[0].by, p.e.report()["values"].n], [3, "nobody", 3], "nobody answers")
	for votes in [[[1, 1], 1], [[1, 2], 1], [[2, 1], 2]]:
		p = play(ask(), both).run(5)
		for i in 2: p.e.hear({"m": "answer", "ask": p.shown("ask")[0].ask, "choice": votes[0][i], "seat": ["one", "two"][i]})
		p.run(1)
		same([p.shown("answered")[0].choice, p.shown("answered")[0].by], [votes[1], "vote"], "a vote, where the host breaks a tie")
	var tie := {"seats": {"one": "player", "two": "player"}}
	for host in ["one", "two", ""]:            # the host may sit in any seat, or in none
		p = play(ask(), tie.merged({"host": host})).run(5)
		var number = p.shown("ask")[0].ask
		for v in [["one", 1], ["two", 2]]: p.e.hear({"m": "answer", "ask": number, "choice": v[1], "seat": v[0]})
		p.run(1)
		same(p.shown("answered")[0].choice, {"one": 1, "two": 2, "": p.shown("ask")[0]["default"]}[host], "a tie goes by the host in seat \"%s\"" % host)
	p = play(ask(), tie).run(5)
	p.e.hear({"m": "answer", "ask": p.shown("ask")[0].ask, "choice": 2, "seat": "one"}); p.run(1)
	same(p.shown("answered").size(), 0, "the other one is still thinking")
	p.e.hear({"m": "seat", "seat": "two", "state": "empty"}); p.run(1)
	same(p.shown("answered").map(func(m): return m.choice), [2], "and nobody waits for somebody who left")
	var alone: Dictionary = ask("two")
	alone["seats"] = {"two": {"side": "west", "name": "Two", "if_empty": "ai"}}
	p = play(alone).run(5)
	same(p.shown("answered")[0].by, "nobody", "asked of an empty seat for which nobody stands in")


func test_more_time_to_read() -> void:
	var talk: Dictionary = ask()
	var usual: Dictionary = play(talk).run(12).shown("line")[0]
	var p := play(talk, {"pace": 2.0}).run(8)
	same(p.shown("line")[0].seconds, usual.seconds * 2.0, "a line stays twice as long")
	var a: Dictionary = p.shown("ask")[0]
	same(snappedf(a.until - a.t, 0.1), 20.0, "and so does a question")
	p.e.hear({"m": "pace", "times": 1.5}); p.run(1)
	same(p.shown("ask")[0].until, a.until, "a question that is asked keeps its time")
	for wrong in [0.0, -3, null, "x", 0.2]:
		p = play(talk, {"pace": wrong}).run(12)
		same(p.shown("line")[0].seconds, usual.seconds, "never less than the maker gave, with %s" % str(wrong))
	p = play(talk, {"pace": 2.0}).run(3)
	var saved: Dictionary = p.e.save()
	p = play(talk)
	p.e.load_state(saved); p.run(20)
	same(p.shown("answered").size(), 1, "after loading, what the player wants now counts")


func test_skipping() -> void:
	var talk := {"talks": {"t": {"lines": [line("ann", 30.0), line("ann", 30.0)]}}, "events": {"e": {"when": {"after": "0:01"}, "do": [{"talk": "t"}]}}}
	var p := play(talk).run(3)
	p.e.hear({"m": "skip", "talk": "t", "line": 1, "seat": "one"})
	p.run(1)
	same(p.shown("line").size(), 2, "alone, it goes on")
	p = play(talk, {"seats": {"one": "player", "two": "player"}}).run(3)
	p.e.hear({"m": "skip", "talk": "t", "line": 1, "seat": "one"})
	p.run(1)
	same(p.shown("line").size(), 1, "with others, nobody loses the line")


# --- Seats, goals and the end

func test_empty_seats() -> void:
	var owners := func(p: Play, n: String) -> Array: return p.orders("owner").filter(func(m): return m.group == n).map(func(m): return [m.who, m.get("seat", "")])
	var p := play({}).run(1)
	same(owners.call(p, "more"), [["player", "one"]], "goes to the seat that stands in")
	p.e.hear({"m": "seat", "seat": "two", "state": "player"})
	p.run(1)
	same(owners.call(p, "more")[-1], ["player", "two"], "given back")
	p.e.hear({"m": "seat", "seat": "one", "state": "empty"})
	p.run(1)
	same(owners.call(p, "us")[-1], ["player", "two"], "the other player of the side takes over")
	var out := play({"seats": {"two": {"side": "west", "name": "Two", "if_empty": "leave_out"}}}).run(1)
	same(out.orders("remove").map(func(m): return m.group), ["more"], "left out")
	same(owners.call(play({"seats": {"two": {"side": "west", "name": "Two", "if_empty": "ai"}}}).run(1), "more"), [["ai", ""]], "led by the AI")


# A save goes on with other people than were there when it was made.
func test_others_go_on_from_a_save() -> void:
	var owners := func(p: Play, n: String) -> Array: return p.orders("owner").filter(func(m): return m.group == n).map(func(m): return [m.who, m.get("seat", "")])
	var again := func(changes: Dictionary, then: Dictionary, now: Dictionary) -> Play:
		var p := play(changes, {"seats": then}).run(20)
		var kept: Dictionary = JSON.parse_string(JSON.stringify(p.e.save()))
		var q := play(changes, {"seats": now, "host": "two"})
		q.e.load_state(kept, true)
		return q.run(1)
	var q: Play = again.call({}, {"one": "player", "two": "player"}, {"two": "player"})
	same([q.e.save().seats, q.e.save().host], [{"one": "empty", "two": "player"}, "two"], "who plays now counts")
	same([owners.call(q, "us"), owners.call(q, "more")], [[["player", "two"]], [["player", "two"]]], "one is missing: the other leads both")
	same(q.shown("card"), [], "nobody left this battle, so nobody is told so")
	q = again.call({}, {"one": "player"}, {"one": "player", "two": "player"})
	same([owners.call(q, "us"), owners.call(q, "more")], [[["player", "one"]], [["player", "two"]]], "one is new and gets the men of their role")
	q = again.call({}, {"one": "player", "two": "player"}, {"two": "player", "one": "player"})
	same(owners.call(q, "us") + owners.call(q, "more"), [], "the same people: nothing to hand out")
	q = again.call({"seats": {"two": {"side": "west", "name": "Two", "if_empty": "leave_out"}}}, {"one": "player", "two": "player"}, {"one": "player"})
	same(q.orders("remove").map(func(m): return m.group), ["more"], "a role that is left out without a player")
	# A question that was open when it was saved.
	var asks := {"talks": {"t": {"lines": [{"who": "ann", "say": "Go?"}], "then_ask": {"asked": "one", "text": "Go?", "within": "5:00", "choices": [{"say": "Yes", "set": {"n": 1}}, {"say": "No", "otherwise": true, "set": {"n": 2}}]}}}, "values": {"n": {"type": "number", "start": 0, "least": 0, "most": 3}},
		"events": {"e": {"when": {"after": "0:01"}, "do": [{"talk": "t"}]}}}
	var p := play(asks, {"seats": {"one": "player", "two": "player"}}).run(20)
	same(p.shown("ask").size(), 1, "it is asked")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(p.e.save()))
	q = play(asks, {"seats": {"two": "player"}})
	q.e.load_state(kept, true)
	q.run(1)
	same([q.e.save().ask, q.e.save().values.n], [null, 2], "whoever was asked isn't here: nobody waits for them")
	q = play(asks, {"seats": {"one": "player"}})
	q.e.load_state(kept, true)
	q.run(1)
	q.e.hear({"m": "answer", "ask": kept.ask.shown.ask, "choice": 1, "seat": "one"})
	q.run(1)
	same(q.e.save().values.n, 1, "whoever is here can still answer")


## What is meant for an empty seat reaches whoever leads its men.
func test_an_empty_seat_is_spoken_for() -> void:
	var seats := {"one": {"side": "west", "name": "One"}, "two": {"side": "west", "name": "Two"}}
	var change := {"seats": seats, "values": {"yes": {"type": "switch", "start": false}, "n": {"type": "number", "start": 3}},
		"talks": {"q": {"kind": "story", "heard_by": "two", "lines": [{"who": "ann", "say": "Well?"}],
			"then_ask": {"text": "Go?", "within": "0:20", "asked": "two", "choices": [{"say": "Yes", "set": {"yes": true}}, {"say": "No", "set": {"yes": false}, "otherwise": true}]}}},
		"events": {"e": {"when": {"after": "0:01"}, "do": [{"mark": "Here", "place": "hill", "to": "two"}, {"show": "n", "text": "Left", "to": "two"}, {"talk": "q"}]},
			"help": {"when": {"called": "Help", "to": "two"}, "do": [{"card": "help"}]}}}
	var p := play(change).run(9)
	same(["line", "mark", "ask", "call", "counter"].map(func(m): return p.shown(m).map(func(x): return x.to)), [["one"], ["one"], ["one"], ["one"], ["one"]], "it reaches the one who is there")
	same(p.shown("ask")[0].seats, ["one"], "who can answer")
	p.e.hear({"m": "answer", "ask": p.shown("ask")[0].ask, "choice": 1, "seat": "one"})
	p.e.hear({"m": "call", "call": "help", "seat": "one"})
	p.run(1)
	same([p.e._m.values.yes, p.ran("help")], [true, 1], "and the answer counts, like the call")
	change.events.help["repeat"] = {"rest": "0:05"}
	p = play(change).run(1)
	p.e.hear({"m": "seat", "seat": "two", "state": "player"})
	p.run(1)
	same(p.shown("call").map(func(m): return [m.to, m.state]), [["one", "ready"], ["one", "gone"], ["two", "ready"]], "the button goes to the one who takes the seat")
	seats.two["if_empty"] = "ai"
	same(play(change).run(9).shown("ask").map(func(m): return m.seats), [[]], "nobody is asked for a seat that the AI fills")


## New words at a place take the place of the old ones, for the same people.
func test_new_words_at_the_same_place() -> void:
	var p := play({"events": {"e": {"when": {"after": "0:01"}, "do": [{"mark": "Nobody's", "place": "hill"}, {"mark": "Farm", "place": "farm"},
		{"mark": "Only One", "place": "hill", "to": "one"}, {"wait": "0:02"}, {"mark": "Ours", "place": "hill", "ink": "red"}]}}}).run(5)
	same(p.shown("mark").map(func(m): return [m.mark, m.text]), [[1, "Nobody's"], [2, "Farm"], [3, "Only One"], [1, "Ours"]], "the same number again")
	same(p.e.picture().filter(func(m): return m.m == "mark").map(func(m): return m.text), ["Farm", "Only One", "Ours"], "somebody who comes later sees only what is there now")


## Who may give orders: `players` in a group, the step `may_lead`, and a player who takes a group over.
func test_who_may_lead() -> void:
	var p := play({"events": {
		"go": {"when": {"after": "0:01"}, "do": [{"order": "them", "do": "hold", "place": "hill"}, {"may_lead": "them", "on": false}]},
		"there": {"when": {"arrived": "them"}, "do": [{"message": "there"}]}, "gave": {"when": {"gave_up": "them"}, "do": [{"message": "gave up"}]}}}).run(2)
	same(p.orders("may_lead").map(func(m): return [m.group, m.on]), [["them", false]], "the step goes to the game layer")
	var id: int = p.orders("order")[-1].id
	p.e.hear({"m": "taken", "group": "them"})
	p.e.hear({"m": "failed", "id": id, "why": "replaced"})
	p.run(2)
	same(p.e._m.groups.them.owner, "player", "taken over")
	same(p.e._m.groups.them.order, 0, "its order counts no longer")
	same(p.shown("message"), [], "and it neither arrived nor gave up")
	for odd in [{"m": "taken"}, {"m": "taken", "group": 4}, {"m": "taken", "group": "nobody"}]:
		p.e.hear(odd)
	p.run(1)
	# Nobody's in particular, but on a side that players lead.
	var free := play({"groups": {"us": {"side": "west", "units": ["rifles"], "at": "farm", "owner": "player", "players": true}}}).run(1)
	same(free.orders("owner").filter(func(m): return m.group == "us").map(func(m): return [m.who, m.get("seat", "")]), [["player", ""]], "everybody's")


## The men of an empty role go to whoever has the least to look after.
func test_who_takes_over_for_an_empty_seat() -> void:
	var seats := {"one": {"side": "west", "name": "One"}, "two": {"side": "west", "name": "Two"}, "three": {"side": "west", "name": "Three"}}
	var group := func(seat: String) -> Dictionary: return {"side": "west", "units": ["rifles"], "at": "farm", "seat": seat}
	var change := {"seats": seats, "groups": {"a": group.call("one"), "b": group.call("one"), "us": group.call("one"), "c": group.call("two"), "more": group.call("two"), "d": group.call("three")}}
	var who := func(here: Array, seat: String) -> String:
		var states := {}
		for n in seats:
			states[n] = "player" if n in here else "empty"
		return play(change, {"seats": states}).run(1).e._who_has(seat)
	same([who.call(["one", "two"], "three"), who.call(["one", "three"], "two"), who.call(["two", "three"], "one"), who.call(["one"], "three")], ["two", "three", "three", "one"], "the one with fewer groups, or the only one")
	seats.two["if_empty"] = "three"; seats.three["if_empty"] = "two"
	same([who.call(["one"], "two"), who.call(["one", "three"], "two")], ["one", "three"], "two that stand in for each other, and neither is there")


func test_a_number_follows_its_player() -> void:
	var change := {"seats": {"one": {"side": "west", "name": "One"}, "two": {"side": "west", "name": "Two", "if_empty": "one"}}, "values": {"left": {"type": "number", "start": 3}},
		"events": {"e": {"when": {"after": "0:02"}, "do": [{"show": "left", "text": "Left", "to": "two"}]}}}
	var p := play(change, {"seats": {"one": "player", "two": "empty"}}).run(5)
	var last := func() -> Array: return p.shown("counter").slice(-2).map(func(m): return [m.to, m.state])
	same(last.call(), [["one", "open"]], "whoever stands in reads it")
	p.e.hear({"m": "seat", "seat": "two", "state": "player"})
	p.run(2)
	same(last.call(), [["one", "gone"], ["two", "open"]], "and the player, once there")
	check(p.e.picture().any(func(m): return m.m == "counter" and m.to == "two"), "also in the whole picture")


func test_who_shares_their_men() -> void:
	var group := func(seat: String) -> Dictionary: return {"side": "west", "units": ["rifles"], "at": "farm", "seat": seat}
	var change := {"sides": {"west": {"led_by": "players", "shares": true}}, "seats": {"one": {"side": "west", "name": "One"}, "two": {"side": "west", "name": "Two"}, "three": {"side": "west", "name": "Three", "if_empty": "ai"}},
		"groups": {"us": group.call("one"), "a": group.call("one"), "more": group.call("two"), "c": group.call("three")}}
	var leads := func(p) -> Array: return ["us", "a", "more", "c"].map(func(n): return p.e._seat_of_group(n))
	var p := play(change, {"seats": {"one": "player", "two": "player", "three": "player"}}).run(12)
	p.f.men("more", 0)
	p.run(15)
	same(leads.call(p), ["one", "one", "two", "three"], "not at once")
	p.run(10)
	same(leads.call(p), ["one", "two", "two", "three"], "from whoever has the most")
	same([p.orders("owner")[-1].group, p.orders("owner")[-1].seat], ["a", "two"], "and the game hears of it")
	check(p.shown("card").any(func(m): return p.e.filled(m.text, m.names) == "Two has nobody left" and p.e.filled(m.sub, m.names) == "Some of One's men listen to them now." and m.to == "west" and m.names == {"_who": "Two", "_other": "One"}), "their side reads it: %s" % [p.shown("card")])
	p.f.men("a", 0)
	p.run(40)
	same(leads.call(p), ["one", "two", "two", "three"], "everybody keeps their last group")
	p = play(change, {"seats": {"one": "player", "two": "player", "three": "empty"}}).run(12)
	p.f.men("more", 0)
	p.run(25)
	same(leads.call(p), ["one", "one", "two", "two"], "the AI's first")
	change.sides.west.erase("shares")
	p = play(change, {"seats": {"one": "player", "two": "player", "three": "player"}}).run(12)
	p.f.men("more", 0)
	p.run(40)
	same(leads.call(p), ["one", "one", "two", "three"], "only where the maker wants it")


func test_owner_with_a_seat() -> void:
	var change := {"seats": {"one": {"side": "west", "name": "One"}, "two": {"side": "west", "name": "Two", "if_empty": "one"}},
		"groups": {"us": {"side": "west", "units": ["rifles"], "at": "farm", "seat": "one"}, "more": {"side": "west", "units": ["mg"], "at": "farm", "owner": "story"}},
		"events": {"e": {"when": {"after": "0:02"}, "do": [{"owner": "more", "to": "player", "seat": "two"}]}}}
	var p := play(change, {"seats": {"one": "player", "two": "player"}}).run(3)
	var last := func() -> Array: return [p.orders("owner")[-1].group, p.orders("owner")[-1].get("seat")]
	same(last.call(), ["more", "two"], "to this one")
	p.e.hear({"m": "seat", "seat": "two", "state": "empty"})
	p.run(1)
	same(last.call(), ["more", "one"], "to whoever stands in")
	p.e.hear({"m": "seat", "seat": "two", "state": "player"})
	p.run(1)
	same(last.call(), ["more", "two"], "and back")
	# To everybody on its side, once a step has opened it. Without that the checker refuses it.
	change.groups.erase("us")
	change.events.e.do = [{"may_lead": "more", "on": true}, {"owner": "more", "to": "player"}]
	p = play(change, {"seats": {"one": "player", "two": "player"}}).run(3)
	same([p.orders("owner")[-1].who, p.orders("owner")[-1].get("seat")], ["player", null], "nobody's in particular")
	change = {"events": {"e": {"when": {"after": "0:02"}, "do": [{"owner": "us", "to": "story", "lend": true}, {"order": "us", "do": "move", "place": "hill"}]}}}
	p = play(change).run(3)
	same([p.orders("owner")[-1].who, p.orders("owner")[-1].get("lent")], ["story", true], "on loan")
	p.e.hear({"m": "taken", "group": "us"})
	p.run(1)
	same([p.e.about_group("us").owner, p.e._m.groups.us.has("lent")], ["player", false], "and taken back")
	# The loan was for those who are gone.
	change = {"groups": {"more": {"side": "west", "units": ["mg"], "at": "farm", "seat": "one", "owner": "story"}},
		"events": {"e": {"when": {"after": "0:02"}, "do": [{"owner": "more", "to": "player"}, {"owner": "more", "to": "story", "lend": true}]}, "f": {"when": {"after": "0:05"}, "do": [{"send": "more", "anew": true}]}}}
	p = play(change).run(3)
	check(p.e._m.groups.more.get("lent", false), "on loan again")
	p.f.men("more", 0)
	p.run(3)
	same([p.orders("send").size(), p.e._m.groups.more.has("lent")], [1, false], "those who come anew aren't on loan")


func test_goals() -> void:
	var p := play({"ends_by": "goals", "goals": {
		"take": {"do": "take", "place": "hill", "text": "Take"}, "hold": {"do": "hold", "place": "hill", "for": "0:10", "after": "take", "text": "Hold"},
		"ben": {"do": "keep_alive", "person": "ben", "text": "Ben"}, "extra": {"do": "destroy", "group": "them", "optional": true, "text": "Extra"}},
		"talks": {"t": {"lines": [line("ann", 6.0)]}}, "events": {"bye": {"when": {"done": "hold"}, "do": [{"talk": "t"}]}}})
	p.f.places = {"west hill": 5, "east hill": 1}
	p.run(2)
	same(p.shown("goal").map(func(m): return m.goal), ["take", "ben", "extra"], "open from the start")
	p.f.places["east hill"] = 0
	p.run(6)
	p.f.places["east hill"] = 2
	p.run(5)
	p.f.places["east hill"] = 0
	p.run(3)
	check(not p.e.ended() and p.e.report().goals.hold == "open", "the time stood still while they were there")
	var last: Dictionary = p.shown("goal")[-1]
	check(last.unit == "seconds" and last.need == 10 and last.have >= 8, "progress %s" % str(last))
	p.run(4)
	check(not p.e.ended() and p.ran("bye") == 1, "last words first")
	p.run(8)
	same(p.shown("end").map(func(m): return [m.ending, m.goals.ben, m.goals.extra]), [["won", "done", "open"]], "won")
	same(p.orders("end").size(), 1, "one end")
	same(p.shown("line_end").size(), 1, "the line was finished")
	var before := p.screens.size()
	p.run(2)
	same(p.screens.size(), before, "silent after the end")


## "One more group on hard": the list with both of them is gone when those who are in this battle are.
func test_one_more_on_hard() -> void:
	for level in ["normal", "hard"]:
		var p := play({"ends_by": "events", "levels": {"easy": {}, "normal": {}, "hard": {}}, "lists": {"both": ["wave", "more"]},
			"groups": {"wave": {"side": "east", "units": ["rifles"], "at": "farm", "waits": true}, "more": {"side": "east", "units": ["rifles"], "at": "farm", "waits": true, "with": {"difficulty": "hard"}}},
			"events": {"wave": {"when": {"after": "0:01"}, "do": [{"send": "wave"}, {"send": "more"}]}, "beaten": {"when": {"gone": "both"}, "do": [{"set": "warned", "to": true}]}}}, {"chosen": {"difficulty": level}})
		p.run(3)
		same(p.ran("beaten"), 0, "nobody has fallen yet, " + level)
		p.f.men("wave", 0)
		p.run(2)
		same(p.ran("beaten"), 1 if level == "normal" else 0, "the first is gone, " + level)
		p.f.men("more", 0)
		p.run(2)
		same(p.ran("beaten"), 1, "both are gone, " + level)


## In the editor a run in which nobody does anything is cut short. A countdown that is running has its say all the same.
func test_a_short_run_waits_for_the_clock() -> void:
	for clock in [true, false]:
		var r = opened(PACK)[0]
		var s: Dictionary = r.for_play("bridge")
		s.merge({"ends_by": "events", "goals": {}, "talks": {}, "values": {"left": {"type": "number", "start": 0}}, "events": {"up": {"when": {"ran_out": "left"}, "do": [{"end": "lost"}]}}}, true)
		if clock:
			s.events["go"] = {"when": {"after": "0:01"}, "do": [{"countdown": "left", "for": 180}]}
		var dry = load(HOME + "story/dry_run.gd").new()
		dry.begin(load(HOME + "story/engine.gd").new(), s, {"minutes": 1, "then": []}, r.words_list, r.words)
		while dry.is_running() or dry.wait_for_clocks(600.0):
			dry.step()
		same(dry.engine.ended(), clock, "it ends by its clock")
		check(dry.t > (180.0 if clock else 59.0) and dry.t < (185.0 if clock else 61.0), "and not much later: %s" % dry.t)
		check(not dry.wait_for_clocks(600.0), "nothing more to wait for")


## "Get everybody out": without a group it asks about all whom the players lead then, and one man isn't enough.
func test_everybody_has_to_be_there() -> void:
	for share in ["any", "half", "all"]:
		var p := play({"ends_by": "events", "goals": {"out": {"do": "reach", "place": "hill", "share": share, "text": "Out"}}})
		p.run(1)
		var ours: Array = p.e.s.groups.keys().filter(func(n: String) -> bool: return p.e.s.groups[n].side == "west" and p.e.about_group(n).get("owner") == "player")
		check(not ours.is_empty(), "somebody is led by the players")
		p.f.places["west hill"] = 1
		for n in ours:
			p.f.places[n + " hill"] = 1 if n == ours[0] else 0
		p.run(2)
		same(p.e.report().goals.out, "done" if share == "any" else "open", "one man, %s of %s" % [share, ours])
		for n in ours:
			p.f.places[n + " hill"] = 100
		p.run(2)
		same(p.e.report().goals.out, "done", "all are there, " + share)


## "Hold the mill, or go home?" Nobody knows before whether the second goal will be there. So it doesn't hold up the victory
## while it waits, and the mission goes on once an answer has opened it.
func test_a_goal_that_counts_once_it_is_open() -> void:
	for answer in [1, 2]:
		var p := play({"ends_by": "goals", "goals": {
			"take": {"do": "take", "place": "hill", "text": "Take"}, "hold": {"do": "hold", "place": "hill", "for": "0:20", "waits": true, "once_open": true, "text": "Hold"}},
			"values": {"stay": {"type": "switch", "start": false}},
			"talks": {"t": {"lines": [line("ann", 2.0)], "then_ask": {"text": "Stay?", "within": "0:30", "choices": [{"say": "Yes", "set": {"stay": true}}, {"say": "No", "otherwise": true}]}}},
			"events": {"ask": {"when": {"done": "take"}, "do": [{"talk": "t"}]}, "yes": {"when": {"value": "stay"}, "do": [{"start": "hold"}, {"send": "late"}]}},
			"groups": {"late": {"side": "east", "units": ["rifles"], "at": [90, 0], "waits": true}}})
		p.f.places = {"west hill": 5, "east hill": 0}
		p.run(6)
		check(not p.e.ended() and p.e._m.ask != null, "the question comes first")
		p.e.hear({"m": "answer", "ask": p.shown("ask")[-1].ask, "choice": answer, "seat": "one"})
		p.run(4)
		if answer == 2:
			same([p.e.ended(), p.e.report().ending], [true, "won"], "without it the mission is won")
			continue
		check(not p.e.ended() and p.e.report().goals.hold == "open" and p.ran("yes") == 1, "with it the mission goes on")
		p.run(20)
		check(p.e.ended() and p.e.report().ending == "won", "until that one is reached, too")


func test_goals_that_only_last() -> void:
	var goals := {"goals": {"unseen": {"do": "story", "unless_failed": true, "optional": true, "text": "Stay unseen"}, "whole": {"do": "story", "unless_failed": true, "text": "Lose no truck"},
		"away": {"do": "story", "text": "Get away"}}, "ends_by": "goals"}
	var away := {"away": {"when": {"after": "0:05"}, "do": [{"finish": "away"}]}}
	var end: Dictionary = play(goals.merged({"events": away})).run(8).shown("end")[0]
	same([end.ending, end.goals], ["won", {"unseen": "done", "whole": "done", "away": "done"}], "nothing failed them")
	end = play(goals.merged({"events": away.merged({"seen": {"when": {"after": "0:02"}, "do": [{"fail": "unseen"}]}})})).run(8).shown("end")[0]
	same([end.ending, end.goals.unseen, end.goals.whole], ["won", "failed", "done"], "an extra one failed")
	end = play(goals.merged({"events": away.merged({"seen": {"when": {"after": "0:02"}, "do": [{"fail": "whole"}]}})})).run(8).shown("end")[0]
	same([end.ending, end.goals.whole], ["lost", "failed"], "one that counts failed")
	var p := play({"goals": {"unseen": goals.goals.unseen}, "events": {}, "ends_by": "goals"}).run(20)
	check(not p.e.ended(), "alone it ends nothing")


# A choice can make a goal pointless. Then it goes without a cross, and nothing waits for it.
func test_a_goal_taken_away() -> void:
	var goals := {"goals": {"who": {"do": "story", "text": "Find out who it is"}, "then": {"do": "story", "after": "who", "text": "Tell Hale"}, "home": {"do": "story", "text": "Get home"}}, "ends_by": "goals"}
	var drop := {"when": {"after": "0:02"}, "do": [{"drop": "who"}]}
	var home := {"when": {"after": "0:05"}, "do": [{"finish": "home"}]}
	var asked := {"done": {"when": {"done": "who"}, "do": [{"card": "done"}]}, "failed": {"when": {"failed": "who"}, "do": [{"card": "failed"}]}}
	var p := play(goals.merged({"events": {"drop": drop, "home": home}.merged(asked)})).run(3)
	same(p.shown("goal").filter(func(m: Dictionary) -> bool: return m.goal == "who").map(func(m: Dictionary) -> String: return m.state), ["open", "gone"], "it leaves the list")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.e.save()))
	check(not p.e.ended(), "home is still to do")
	var end: Dictionary = p.run(5).shown("end")[0]
	same([end.ending, end.goals], ["won", {"home": "done"}], "nothing waits for it, or for what comes after it")
	same(p.shown("card").size(), 0, "it is neither done nor failed")
	var again := play(goals.merged({"events": {"drop": drop, "home": home}.merged(asked)}))
	again.e.load_state(saved)
	same([again.run(6).e.ended(), again.shown("end")[0].goals], [true, {"home": "done"}], "a saved battle still knows")
	p = play(goals.merged({"events": {"drop": drop, "home": home, "open": {"when": {"after": "0:03"}, "do": [{"start": "then"}]}}})).run(9)
	check(not p.e.ended(), "what a step opens counts")
	p = play(goals.merged({"events": {"home": home, "done": {"when": {"after": "0:01"}, "do": [{"finish": "who"}]}, "drop": drop}})).run(3)
	same(p.shown("goal").filter(func(m: Dictionary) -> bool: return m.goal == "who").back().state, "done", "what is done stays done")
	p = play(goals.merged({"events": {"drop": {"when": {"after": "0:02"}, "do": [{"drop": "then"}]}, "seen": {"when": {"started": "then"}, "do": [{"card": "x"}]}}})).run(4)
	same([p.shown("card").size(), p.shown("goal").filter(func(m: Dictionary) -> bool: return m.goal == "then").size()], [0, 0], "nobody hears of one that never opened")


# A story goal may say where it has to be done. That gives it a sign and an aim, and decides nothing.
func test_a_story_goal_with_a_place() -> void:
	var goals := {"goals": {"meet": {"do": "story", "place": "hill", "text": "Meet them on the hill"}}, "ends_by": "goals"}
	var p := play(goals.merged({"events": {"met": {"when": {"after": "0:05"}, "do": [{"finish": "meet"}]}}})).run(1)
	same(p.e.open_aims().map(func(aim: Dictionary) -> String: return aim.get("place", "")), ["hill"], "where it is")
	p.f.places = {"west hill": 3}
	check(not p.run(2).e.ended(), "being there isn't enough")
	same(p.run(5).shown("end")[0].ending, "won", "only a trigger finishes it")


func test_a_failed_goal_loses() -> void:
	var goals := {"goals": {"ben": {"do": "keep_alive", "person": "ben", "text": "Ben"}, "hold": {"do": "hold", "place": "hill", "for": "5:00", "text": "Hold"}}, "ends_by": "goals"}
	var p := play(goals).run(2)
	p.f.people["ben"] = "dead"
	same(p.run(3).shown("end")[0].ending, "lost", "Ben died")
	p = play(goals)
	p.f.places = {"east hill": 3}
	check(not p.run(50).e.ended(), "it can't be lost before it was held")
	p.f.places = {"west hill": 3}
	p.run(2)
	p.f.places = {"east hill": 3}
	check(not p.run(25).e.ended(), "half a minute to take it back")
	same(p.run(10).shown("end")[0].ending, "lost", "retaken")


func test_named_endings() -> void:
	var endings := {"endings": {"price": {"result": "won", "title": "Price", "text": "So many"}, "won": {"text": "Well done"}}}
	var p := play(endings.merged({"events": {"e": {"when": {"after": "0:02"}, "do": [{"end": "price"}, {"card": "never"}]}}})).run(4)
	var end: Dictionary = p.shown("end")[0]
	same([end.result, end.ending, end.why, end.title, p.shown("card").size()], ["won", "price", "So many", "Price", 0], "price")
	p = play(endings.merged({"events": {"e": {"when": {"after": "0:02"}, "do": [{"end": "won", "why": "Because"}]}}})).run(4)
	same(p.shown("end")[0].why, "Because", "why")


func test_nobody_left() -> void:
	var send := {"groups": {"late": {"side": "west", "units": ["rifles"], "at": "farm", "waits": true, "seat": "one"}}, "events": {"e": {"when": {"after": "0:30"}, "do": [{"send": "late"}]}}}
	var p := play(send)
	p.f.men("us", 0)
	p.f.men("more", 0)
	check(not p.run(29).e.ended(), "somebody is still to come")
	p.run(5)
	p.f.men("late", 0)
	same(p.run(15).shown("end").map(func(m): return m.ending), ["lost"], "lost by itself")
	p = play({"wiped_out": "goes_on"})
	p.f.men("us", 0)
	p.f.men("more", 0)
	check(not p.run(100).e.ended(), "turned off")
	p = play({})
	p.f.men("us", 0)
	p.f.men("more", 0)
	p.run(5)
	p.f.men("us", 1)
	check(not p.run(30).e.ended(), "a medic helped somebody up")
	p = play({})
	p.f.brings = ["west"]
	p.f.men("us", 0)
	p.f.men("more", 0)
	check(not p.run(60).e.ended(), "the host above can still bring somebody")
	p.f.brings = []
	check(not p.run(9).e.ended(), "and then ten seconds as always")
	same(p.run(4).shown("end").map(func(m): return m.ending), ["lost"], "nobody came")


func test_men_the_story_leads_keep_nobody_in_the_battle() -> void:
	var change := {"groups": {"more": {"side": "west", "units": ["mg"], "at": "farm", "seat": "two", "owner": "story"}}}
	var p := play(change)
	p.f.men("us", 0)
	same(p.run(15).shown("end").map(func(m): return m.ending), ["lost"], "only the story's men are left")
	p = play(change.merged({"events": {"e": {"when": {"after": "0:40"}, "do": [{"owner": "more", "to": "player"}]}}}))
	p.f.men("us", 0)
	check(not p.run(60).e.ended(), "they are handed over later")
	p = play({"groups": {"us": {"side": "west", "units": ["rifles"], "at": "farm", "seat": "one", "owner": "frozen"}}.merged(change.groups)})
	check(not p.run(60).e.ended(), "a player who never led anyone only watches")


## A rescue: the men who are to be found are handed over by an event that waits for something. Can it still come?
func test_what_can_still_happen() -> void:
	var hand := [{"owner": "more", "to": "player"}]
	var rescue := {
		"groups": {"more": {"side": "west", "units": ["mg"], "at": "farm", "seat": "two", "owner": "story"},
			"late": {"side": "west", "units": ["mg"], "at": "farm", "waits": true, "owner": "story"}},
		"goals": {"find": {"do": "reach", "place": "bridge", "group": "us", "text": "Find them"}, "home": {"do": "story", "after": "find", "text": "Home"}},
		"values": {"load": {"type": "switch"}, "n": {"type": "number"}},
		"talks": {"found": {"lines": [{"who": "us", "say": "Well?"}], "then_ask": {"text": "Load it?", "within": "0:20", "choices": [{"say": "Yes", "set": {"load": true}}, {"say": "No", "otherwise": true}]}}},
		"own_steps": {"give": {"blanks": {"who": "group"}, "do": [{"owner": "$who", "to": "player"}]}},
		"ends_by": "events"}
	var found := {"when": {"done": "find"}, "do": [{"talk": "found"}]}
	var later := {"after": "9:00"}
	var tries := [
		# what it shows, the events, whether the battle goes on
		["the goal needs the dead", {"a": {"when": {"done": "find"}, "do": hand}}, false],
		["so does the goal after it", {"a": {"when": {"started": "home"}, "do": hand}}, false],
		["only an answer sets the value", {"a": found, "b": {"when": {"value": "load"}, "do": hand}}, false],
		["the talk never comes", {"a": found, "b": {"when": {"said": "found"}, "do": hand}}, false],
		["two events that wait for each other", {"a": {"when": {"after": "0:01", "since": "b"}, "do": hand}, "b": {"when": {"after": "0:01", "since": "a"}, "do": []}}, false],
		["dead men enter nothing", {"a": {"when": {"enters": "bridge", "who": "us"}, "do": hand}}, false],
		["both are needed", {"a": {"when": {"all": [later, {"alive": "us"}]}, "do": hand}}, false],
		["the value is set to something else", {"a": {"when": later, "do": [{"set": "load", "to": false}]}, "b": {"when": {"value": "load"}, "do": hand}}, false],
		["it is off", {"a": {"when": later, "off": true, "do": hand}}, false],
		["it gets stuck", {"a": {"when": later, "do": [{"wait_until": {"alive": "us"}}] + hand}}, false],
		["another way to finish the goal", {"a": {"when": {"done": "find"}, "do": hand}, "b": {"when": later, "do": [{"finish": "find"}]}}, true],
		["one is enough", {"a": {"when": {"any": [later, {"alive": "us"}]}, "do": hand}}, true],
		["the talk comes anyway", {"a": {"when": later, "do": [{"talk": "found"}]}, "b": {"when": {"value": "load"}, "do": hand}}, true],
		["somebody turns it on", {"a": {"when": later, "off": true, "do": hand}, "b": {"when": later, "do": [{"event": "a", "on": true}]}}, true],
		["it gives up waiting", {"a": {"when": later, "do": [{"wait_until": {"alive": "us"}, "give_up": "0:10"}] + hand}}, true],
		["others come and do it", {"a": {"when": later, "do": [{"send": "late"}]}, "b": {"when": {"enters": "bridge", "who": "late"}, "do": hand}}, true],
		["a number grows", {"a": {"when": later, "do": [{"add": "n", "by": 1}]}, "b": {"when": {"value": "n", "at_least": 1}, "do": hand}}, true],
		["in a step of one's own", {"a": {"when": later, "do": [{"use": "give", "who": "more"}]}}, true],
		["the group that sets it off", {"a": {"when": {"enters": "bridge", "who": "more"}, "do": [{"owner": "$it", "to": "player"}]}}, true],
	]
	for x in tries:
		var p := play(rescue.merged({"events": x[1]}))
		p.f.men("us", 0)
		check(p.run(16).e.ended() != x[2], x[0])


## Own steps that use each other many times multiply. The checker allows it, so the look ahead has to stop by itself.
func test_looking_ahead_has_a_limit() -> void:
	var same_again := {"s0": {"do": [{"set": "x", "to": true}]}}
	for i in range(1, 8):
		same_again["s%d" % i] = {"do": range(200).map(func(_k): return {"use": "s%d" % (i - 1)})}
	var each_different := {
		"s0": {"blanks": {"a": "place", "b": "place", "c": "place"}, "do": [{"smoke": "$a"}]},
		"s1": {"blanks": {"a": "place", "b": "place"}, "do": range(200).map(func(k): return {"use": "s0", "a": "$a", "b": "$b", "c": "p%d" % k})},
		"s2": {"blanks": {"a": "place"}, "do": range(200).map(func(k): return {"use": "s1", "a": "$a", "b": "p%d" % k})},
		"s7": {"do": range(200).map(func(k): return {"use": "s2", "a": "p%d" % k})}}
	var long := {"s7": {"blanks": {"a": "number"}, "do": [{"wait_until": {"any": range(5000).map(func(_k): return {"alive": "us"})}, "give_up": "0:10"}]}}
	# own steps, whether the battle goes on: what can't be told counts as possible
	var slowness: float = load("res://dev/tests/pace.gd").slowness()
	for x in [["same again", same_again, false], ["each different", each_different, true], ["long conditions", long, true]]:
		var steps := range(200).map(func(k): return {"use": "s7", "a": k})
		var p := play({"groups": {"more": {"side": "west", "units": ["mg"], "at": "farm", "seat": "two", "owner": "story"}},
			"values": {"x": {"type": "switch"}}, "own_steps": x[1], "events": {"e": {"when": {"after": "9:00"}, "do": steps}}})
		p.f.men("us", 0)
		var from := Time.get_ticks_usec()
		p.e._what_can_happen()
		var ms := (Time.get_ticks_usec() - from) / 1000.0
		# As in speed.gd: a computer that takes twice as long for everything may take twice as long here.
		check(ms < 500.0 * maxf(1.0, slowness), "%s took %.1f ms" % [x[0], ms])
		print("  %s: %.1f ms" % [x[0], ms])
		check(p.run(20).e.ended() != x[2], x[0])


func _slowest_moment(p) -> int:
	var slowest := 0
	for i in 100:
		var from := Time.get_ticks_usec()
		p.run(0.05)
		slowest = maxi(slowest, Time.get_ticks_usec() - from)
	return slowest


# Few steps can ask for a lot: long sums, and conditions with many parts.
func test_work_in_a_moment_has_a_limit() -> void:
	var long := "=" + "+".join(range(80).map(func(_i): return "men(\"west\")"))
	var asks := {"any": range(100).map(func(_i): return {"is": long + "<0"})}
	var limit := int(2000000 * maxf(load("res://dev/tests/pace.gd").slowness(), 1.0))     # microseconds, about four times what it takes
	for x in [["conditions", range(40).map(func(_k): return [asks, [{"set": "n", "to": 1}]])], ["steps", range(20).map(func(_k): return [{"after": "0:01"}, range(20).map(func(_i): return {"if": asks, "then": [], "else": [{"add": "n", "by": 1}]})])],
			["waiting", range(40).map(func(_k): return [{"after": "0:01"}, [{"wait_until": asks}, {"set": "n", "to": 1}]])]]:
		var events := {}
		for i in x[1].size(): events["e%d" % i] = {"when": x[1][i][0], "do": x[1][i][1]}
		var p := play({"values": {"n": {"type": "number", "start": 0}}, "events": events})
		var slowest := _slowest_moment(p)
		# Other programs can hold up a single moment, and then the clock says nothing about us. So a slow one has to be slow every time.
		for again in 2:
			if slowest >= limit:
				slowest = mini(slowest, _slowest_moment(play({"values": {"n": {"type": "number", "start": 0}}, "events": events})))
		print("  %s: %.0f ms" % [x[0], slowest / 1000.0])
		check(p.e.report().stopped == "Too much to work out in one moment.", "%s are stopped, not \"%s\"" % [x[0], p.e.report().stopped])
		check(p.shown("trouble").size() == 1 and not p.e.ended(), "%s: it is told once, and the battle goes on" % x[0])
		check(slowest < limit, "%s took %.0f ms in one moment" % [x[0], slowest / 1000.0])
	# asking why something hasn't happened isn't counted together, and what a scenario may well ask doesn't come near
	var q := play({"values": {"n": {"type": "number", "start": 0}}, "events": {"e": {"when": asks, "do": [{"add": "n", "by": 1}], "repeat": {"rest": "0:01"}}, "f": {"when": {"is": "=men(\"west\") > 0"}, "do": [{"set": "n", "to": 7}]}}})
	q.run(1)
	for i in 30: q.e.why_not("e")
	check(q.e.why_not("f").conditions[0].get("met", true) == true and q.e.report().stopped == "" and q.ran("f") == 1, "one long condition is fine")


func test_losses() -> void:
	var p := play({"events": {"e": {"when": {"after": "0:02"}, "do": [{"remove": "more"}, {"end": "won"}]}}})
	p.f.men("us", 7)
	p.f.men("more", 1)
	same(p.run(3).shown("end")[0].losses, {"west": {"men": 3, "vehicles": 0}, "east": {"men": 0, "vehicles": 0}}, "removed groups don't count")
	p = play({"losses": false, "events": {"e": {"when": {"after": "0:02"}, "do": [{"end": "won"}]}}})
	p.f.men("us", 7)
	same(p.run(3).shown("end")[0].losses, {}, "a scenario may keep them off the closing screen")


# --- Saving, looking, robustness

func test_saving_at_any_moment() -> void:
	var o := opened(PACK)
	var s: Dictionary = o[0].for_play("bridge")
	var whole := together(s, -1.0)
	check(whole.size() > 30, "something happened: %d" % whole.size())
	for at in [0.05, 4.0, 60.3, 61.5, 66.0, 70.2, 90.0, 107.6, 110.0, 150.0, 200.0]:
		var again := together(s, at)
		check(again == whole, "saved at %s" % at)
		if again != whole:
			for i in mini(again.size(), whole.size()):
				if again[i] != whole[i]:
					print("   ", whole[i], "\n   ", again[i])
					break


func again_from_text(saved: Dictionary) -> Dictionary:
	var saves = load(HOME + "format/saves.gd")
	return saves.from_text(saves.to_text({"version": 0, "engine": saved})).engine


## Plays the example, saved and loaded through a text at one moment if `at` isn't negative.
func together(s: Dictionary, at: float) -> Array:
	var p := Play.new()
	p.e = load(HOME + "story/engine.gd").new()
	p.answer_orders = false
	p.e.setup(s, p.f, {"seed": 5, "test": true})
	p.f.places = {"west bridge": 10, "east bridge": 3}
	var known := {}
	for i in 5000:
		var t := i * 0.05
		if i == 1200: p.f.places["east bridge"] = 0
		if i == 2800: p.f.places["column bridge"] = 4
		if i == 3400: p.f.men("column", 4)
		if at >= 0.0 and absf(t - at) < 0.001:
			# The way it goes in the game, see saves.gd.
			var saved: Dictionary = again_from_text(p.e.save())
			p.e = load(HOME + "story/engine.gd").new()
			p.e.setup(s, p.f, {"seed": 99, "test": true})
			check(p.e.is_whole(saved), "a save is whole at %s" % at)
			p.e.load_state(saved)
		p.e.tick(0.05)
		for m in p.e.for_game():
			if not known.has(int(m.id)):
				known[int(m.id)] = t
				p.game.append(m)
		for id in known.keys():
			if known[id] >= 0.0 and t - known[id] >= 3.0:
				p.e.hear({"m": "done", "id": id})
				known[id] = -1.0
		for m in p.e.for_screens():
			p.screens.append(m)
			if m.m == "ask": p.e.hear({"m": "answer", "ask": m.ask, "choice": 1, "seat": "assault"})
	return (p.game + p.screens).map(func(m): return JSON.stringify(JSON.parse_string(JSON.stringify(m))))


func test_the_picture_for_latecomers() -> void:
	var p := play(ask().merged({"stages": ["a"], "goals": {"g": {"do": "story", "text": "G"}, "w": {"do": "story", "waits": true, "text": "W"}}}))
	p.run(2)
	var picture: Array = p.e.picture()
	same(picture.map(func(m): return m.m), ["stage", "goal", "line"], "while somebody speaks")
	check(picture[2].seconds < 1.5, "only the rest of the line")
	p.run(3)
	same(p.e.picture().map(func(m): return m.m), ["stage", "goal", "ask"], "while a question is open")


func test_why_not() -> void:
	var p := play({"events": {"e": {"when": {"all": [{"gone": "them"}, {"not": {"value": "alarm"}}, {"any": [{"enters": "hill", "who": "us", "share": "all"}, {"chance": 1}]}]}, "do": []}}}).run(1)
	p.f.places["us hill"] = 4
	p.run(1)
	var why: Dictionary = p.e.why_not("e")
	same(why.conditions.map(func(c): return c.met), [false, true, false, false], "met")
	same([why.conditions[0].have, why.conditions[2].have, why.conditions[2].need], [10, 4, 10], "numbers")
	check(why.listens, "listens")


func test_every_message_survives_json() -> void:
	var p := play(ask().merged({"goals": {"g": {"do": "survive", "for": "0:20", "text": "G"}}, "ends_by": "goals"})).run(40)
	check(p.e.ended(), "it ended")
	for m in p.game + p.screens:
		check(plain(m) and m.has("m") and m.has("t") and (m.has("id") or m.has("to")), "not plain: %s" % str(m))


func plain(x) -> bool:
	if x is Dictionary: return x.keys().all(func(k): return k is String and plain(x[k]))
	if x is Array: return x.all(plain)
	return x is String or x is bool or x is int or (x is float and is_finite(x))


func test_facts_that_cannot_be_told() -> void:
	var p := play({"events": {"e": {"when": {"gone": "them"}, "do": []}}, "goals": {"g": {"do": "destroy", "group": "them", "text": "G"}}, "ends_by": "goals"})
	p.f.groups["them"] = null
	p.f.groups["us"] = null
	p.run(20)
	check(p.ran("e") == 0 and not p.e.ended(), "unknown isn't gone")
	same(p.e.what_happened().filter(func(x): return x.text.contains("can't tell")).size(), 2, "said once for each")


func test_every_word_of_the_list_is_built() -> void:
	var e = load(HOME + "story/engine.gd").new()
	for n in words.steps:
		check(words.steps[n].get("soon", false) or e.has_method("_step_" + n) or n in e.INNER, "step " + n)
	var text := FileAccess.get_file_as_string(HOME + "story/engine.gd")
	for n in words.conditions:
		check(words.conditions[n].get("soon", false) or text.contains("\"%s\"" % n), "condition " + n)
	for n in words.goals:
		check(n == "story" or text.contains("\"%s\":" % n), "goal " + n)


func test_the_examples_in_the_word_list() -> void:
	for part in ["conditions", "steps"]:
		for n in words[part]:
			check(words[part][n].example.has(n), "%s has an example of itself" % n)


func test_expectations() -> void:
	var p := play({"events": {"e": {"when": {"after": "0:01"}, "do": [
		{"expect": {"alive": "us"}}, {"expect": {"gone": "us"}, "within": "0:02"}, {"expect": {"value": "alarm"}, "within": "0:09"}, {"expect": {"gone": "us"}, "within": "9:00"},
		{"wait": "0:05"}, {"set": "alarm", "to": true}, {"wait": "0:02"}, {"end": "won"}]}}}, {"test": true}).run(12)
	same(p.e.report().expected.map(func(x): return x.result), ["passed", "failed", "passed", "unfinished"], "results")


# --- Sleeping

## Random events in random battles, once with every event asked in each lap, once with those asleep that nothing has changed for.
func test_groups_that_come_again() -> void:
	var p := play({"groups": {"late": {"side": "east", "units": ["rifles"], "at": "hill", "waits": true, "order": {"do": "attack", "place": "farm"}}}, "events": {
		"first": {"when": {"after": "0:01"}, "do": [{"send": "late"}, {"send": "late"}, {"send": "late", "anew": true}]},
		"wave": {"when": {"gone": "late"}, "repeat": {"rest": "0:01", "most": 2}, "do": [{"add": "n", "by": 1}, {"send": "late", "anew": true, "at": "farm"}]},
		"lost": {"when": {"is": "=men_lost(\"east\") >= 25"}, "do": []}, "warned": {"when": {"warned": "late"}, "do": []}}}, {}, true)
	p.run(2)
	same([p.orders("send").size(), p.ran("wave")], [1, 0], "sent once, because somebody is there")
	for i in 2:
		p.f.men("late", 0)
		p.f.tell()
		p.e.tick(0.05)
		for k in 6: p.e.tick(0.05)
		p.f.men("late", 10)
		p.take()
		p.f.tell()
		p.run(2)
	same(p.orders("send").map(func(m): return m.get("place", "")), ["", "farm", "farm"], "two more times, elsewhere")
	same([p.ran("wave"), p.e.report()["values"].n, p.ran("lost")], [2, 2, 0], "twice, as asked")
	same(p.orders("order").size(), 3, "each time with its first order")
	same(p.e._losses().east.men, 20, "those of both times are lost")
	p.f.men("late", 5)
	p.f.tell()
	same(p.run(1).ran("lost"), 1, "25 of all three")
	p.f.men("late", 0)
	p.f.tell()
	same(p.run(3).orders("send").size(), 3, "a third time isn't asked for")
	p = play({"groups": {"late": {"side": "east", "units": ["rifles"], "at": "hill", "waits": true, "people": ["cat"]}}, "events": {"e": {"when": {"after": "0:01"}, "do": [{"send": "late"}, {"remove": "late"}, {"send": "late", "anew": true}]}}})
	same(p.run(2).orders("send").size(), 1, "whoever has a name comes once")
	p = play({"events": {"e": {"when": {"after": "0:01"}, "do": [{"remove": "them"}, {"send": "them", "anew": true}, {"order": "them", "do": "stop"}]}}})
	same(p.run(2).game.filter(func(m): return m.get("group") == "them").map(func(m): return m.m), ["owner", "remove", "send", "owner", "order"], "taken away and back again")


func test_answers_to_the_time_before_dont_count() -> void:
	var p := play({"events": {"e": {"when": {"after": "0:01"}, "do": [{"meanwhile": true, "send": "late"}, {"remove": "late"}, {"send": "late", "anew": true}]}, "there": {"when": {"alive": "late"}, "do": []}}})
	p.answer_orders = false
	p.run(2)
	var ids: Array = p.orders("send").map(func(m): return m.id)
	same(ids.size(), 2, "sent, taken away, sent again")
	p.e.hear({"m": "failed", "id": ids[0], "why": "group_gone"})
	same(p.run(1).ran("there"), 0, "the first answer says nothing about the second")
	p.e.hear({"m": "done", "id": ids[1]})
	same(p.run(1).ran("there"), 1, "now they are there")


func test_nobody_loses_while_help_can_come_again() -> void:
	for again in [true, false]:
		var p := play({"events": {"e": {"when": {"all": [{"gone": "us"}, {"gone": "more"}]}, "stays_true": "0:30", "do": [{"send": "us", "anew": true} if again else {"send": "us"}]}}})
		p.f.men("us", 0)
		p.f.men("more", 0)
		p.run(20)
		same(p.e.ended(), not again, "again: %s" % again)
		p.run(15)
		same(p.orders("send").size(), int(again), "they come: %s" % again)


func test_a_whole_side() -> void:
	var p := play({"ends_by": "goals", "goals": {"all": {"do": "destroy", "group": "east", "count": true, "text": "g"}, "both": {"do": "destroy", "group": "enemies", "text": "h", "optional": true}}, "lists": {"enemies": ["them", "late"]}, "events": {
		"few": {"when": {"men": "east", "at_most": 4}, "do": []}, "gone": {"when": {"gone": "east"}, "do": [{"mark": "$it", "place": "hill"}]}, "half": {"when": {"half": "east"}, "do": []},
		"sum": {"when": {"is": "=men(\"east\") + men_lost(\"west\") == 3"}, "do": []},
		"help": {"when": {"all": [{"gone": "them"}, {"value": "alarm"}]}, "do": [{"send": "late"}]}, "alarm": {"when": {"after": "0:20"}, "do": [{"set": "alarm", "to": true}]}}}, {}, true)
	p.run(2)
	same(p.shown("goal").filter(func(m): return m.goal == "all")[0].get("need"), 10, "ten to fight")
	p.f.men("them", 3)
	p.f.tell()
	p.run(2)
	same([p.ran("few"), p.ran("half"), p.ran("sum"), p.ran("gone")], [1, 1, 1, 0], "few are left")
	var last: Dictionary = p.shown("goal").filter(func(m): return m.goal == "all").back()
	same([last.have, last.need, last.unit], [7, 10, "count"], "counted")
	p.f.men("them", 0)
	p.f.tell()
	p.run(5)
	same([p.ran("gone"), p.e.report().goals.all, p.e.report().goals.both], [1, "open", "open"], "others may still come")
	p.run(14)
	last = p.shown("goal").filter(func(m): return m.goal == "all").back()
	same([p.orders("send").size(), last.have, last.need], [1, 10, 20], "they came, so there are more to fight")
	p.f.men("late", 0)
	p.f.tell()
	p.run(3)
	same([p.e.report().goals.all, p.e.report().goals.both, p.e.report().result], ["done", "done", "won"], "nobody is left or can come")


func test_whoever_is_picked_gets_sent() -> void:
	for only in ["waiting", "there"]:
		var folder := copied("picked")
		var path := folder + "/scenarios/bridge.json"
		var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		s.groups["late"] = {"side": s.groups.values()[0].side, "units": ["rifles"], "at": s.groups.values()[0].at, "waits": true}
		s.events["late"] = {"when": {"after": "0:01"}, "do": [{"pick": ["late"], "only": only, "as": "next"}, {"send": "$next"}]}
		put(path, JSON.stringify(s))
		same(opened(folder)[1].found.any(func(one): return str(one).contains("no event ever sends")), only == "there", "picked among those who are %s" % only)


func test_picking_by_chance() -> void:
	var got := {}
	for seed_ in 40:
		var p := play({"events": {"e": {"when": {"after": "0:01"}, "do": [{"remove": "more"}, {"pick": ["us", "them", "more", "late"], "as": "a"}, {"order": "$a", "do": "stop"},
			{"pick": ["us", "late"], "only": "waiting", "as": "b"}, {"send": "$b"}, {"pick": ["us", "late"], "only": "waiting", "as": "c"}, {"send": "$c"},
			{"pick": ["us", "more"], "only": "away", "as": "d"}, {"pick_place": ["hill", "farm"], "as": "where"}, {"send": "$d", "anew": true, "at": "$where"}]}}}, {"seed": seed_}).run(2)
		same(p.orders("send").map(func(m): return m.group), ["late", "more"], "only one waits, and only one is away")
		got[p.orders("order")[0].group] = true
		got[p.orders("send")[1].place] = true
	var names := got.keys()
	names.sort()
	same(names, ["farm", "hill", "them", "us"], "each of those who are there, and each place")


func test_an_event_is_stopped() -> void:
	var p := play({"events": {
		"count": {"when": {"value": "alarm"}, "repeat": {"rest": "0:01"}, "do": [{"set": "alarm", "to": false}, {"meanwhile": true, "wait_until": {"gone": "us"}}, {"wait": "0:05"}, {"card": "late"}]},
		"on": {"when": {"after": "0:01"}, "do": [{"set": "alarm", "to": true}, {"wait": "0:02"}, {"cancel": "count"}, {"set": "alarm", "to": true}, {"wait": "0:08"}, {"cancel": "on"}, {"card": "still here"}]}}}).run(14)
	same([p.ran("count"), p.shown("card").map(func(m): return m.text)], [2, ["late", "still here"]], "the first one was stopped, the second one wasn't, and nobody stops themselves")


func test_who_plays() -> void:
	var p := play({"events": {"two": {"when": {"played": "two"}, "do": []}, "alone": {"when": {"players": "west", "at_most": 1}, "repeat": {"rest": "0:01", "most": 9}, "do": [{"wait_until": {"players": "west", "at_least": 2}}]},
		"left": {"when": {"all": [{"not": {"played": "two"}}, {"after": "0:01", "since": "two"}]}, "do": []}, "sum": {"when": {"is": "=2 * players(\"west\") > 3"}, "do": []}}}, {"seats": {"one": "player"}}).run(3)
	same([p.ran("two"), p.ran("alone"), p.ran("sum")], [0, 1, 0], "one player")
	p.e.hear({"m": "seat", "seat": "two", "state": "player"})
	p.run(3)
	same([p.ran("two"), p.ran("alone"), p.ran("sum"), p.ran("left")], [1, 1, 1, 0], "two players")
	p.e.hear({"m": "seat", "seat": "two", "state": "empty"})
	same([p.run(3).ran("alone"), p.ran("left")], [2, 1], "one has left")


func test_lists_of_groups() -> void:
	var p := play({"lists": {"ours": ["us", "more"], "rest": ["them", "late"]}, "events": {
		"gone": {"when": {"gone": "rest"}, "do": [{"mark": "$it", "place": "hill"}]}, "half": {"when": {"half": "ours"}, "do": []}, "few": {"when": {"men": "ours", "at_most": 7}, "do": []},
		"alive": {"when": {"not": {"alive": "ours"}}, "do": []}, "sum": {"when": {"is": "=men(\"ours\") < men_at_start(\"ours\") / 2"}, "do": []},
		"in": {"when": {"enters": "hill", "who": "ours", "at_least": 6}, "do": [{"order": "$it", "do": "hold", "place": "hill"}]}, "most": {"when": {"enters": "hill", "who": "ours", "share": "half"}, "do": []},
		"shot": {"when": {"shot_at": "ours"}, "do": [{"order": "$it", "do": "stop"}]}, "side": {"when": {"shot_at": "west"}, "do": []}, "up": {"when": {"captured": "west"}, "do": []},
		"see": {"when": {"notices": "ours", "what": "rest", "at_least": 3}, "do": [{"order": "$it", "do": "attack", "place": "$seen_at"}]}, "see_sum": {"when": {"is": "=notices(\"ours\") > 4"}, "do": []}}}, {}, true)
	p.run(1)
	same(p.e.report().events.values().max(), 0, "nothing yet")
	p.f.places["more hill"] = 4
	p.f.places["us hill"] = 2
	p.f.tell()
	p.run(1)
	same([p.ran("in"), p.ran("most"), p.orders("order").back().group], [1, 0, "us"], "6 of 20 are there, and the first of them did it")
	p.f.places["more hill"] = 8
	p.f.known["shot_at more"] = true
	p.f.tell()
	p.run(1)
	same([p.ran("most"), p.ran("shot"), p.ran("side"), p.orders("order").back().group], [1, 1, 1, "more"], "half are there, and one is shot at")
	seen(p, "us them seen any", 2)
	seen(p, "more them seen any", 2, "more")
	same(p.run(1).ran("see"), 0, "two groups may see the same two")
	seen(p, "more late seen any", 1, "more", "late")
	p.run(1)
	same([p.ran("see"), p.orders("order").back().group], [1, "more"], "one of them sees three")
	seen(p, "us - seen any", 5)
	same(p.run(1).ran("see_sum"), 1, "in a sum")
	p.f.men("us", 0)
	p.f.men("more", 10)
	p.f.tell()
	p.run(1)
	same([p.ran("half"), p.ran("sum"), p.ran("few")], [1, 0, 0], "just half")
	p.f.men("more", 7)
	p.f.men("them", 0)
	p.f.known["captured more"] = true
	p.f.tell()
	p.run(1)
	same([p.ran("sum"), p.ran("few"), p.ran("alive"), p.ran("gone"), p.ran("up")], [1, 1, 0, 1, 1], "all on the field are gone, and nobody is left who hasn't given up")
	p.f.men("more", 0)
	p.f.tell()
	same(p.run(1).ran("alive"), 1, "nobody is left")
	p = play({"lists": {"ours": ["us", "more"], "all": ["them", "late", "us"]}, "events": {"e": {"when": {"after": "0:01"}, "do": [{"each": {"list": "all"}, "as": "g", "do": [{"order": "$g", "do": "stop"}]}, {"nearest": "ours", "to": "hill", "as": "one"}, {"order": "$one", "do": "attack", "place": "hill"}]},
		"w": {"when": {"notices": "us"}, "do": [{"warn": "all", "about": "$seen"}]}}}, {}, true)
	p.f.spots = {"us": [100, 0], "more": [50, 0], "hill": [0, 0]}
	seen(p, "us - seen any", 2)
	p.run(3)
	same(p.orders("order").map(func(m): return [m.group, m["do"]]), [["them", "stop"], ["us", "stop"], ["more", "attack"]], "one after the other, and only those on the field")
	same(p.orders("warn").map(func(m): return m.group), ["them"], "warned")


func test_a_stop_is_no_arrival() -> void:
	var p := play({"places": {"way": {"path": [[0, 0], [900, 0]]}}, "events": {"go": {"when": {"after": "0:01"}, "do": [{"order": "us", "do": "move", "along": "way"}]},
		"halt": {"when": {"value": "alarm"}, "repeat": {"rest": "0:01"}, "do": [{"set": "alarm", "to": false}, {"order": "us", "do": "stop", "and_wait": true, "as": "good"}, {"if": {"is": "=good"}, "then": [{"add": "n", "by": 1}]}]},
		"on": {"when": {"any": [{"after": "0:05"}, {"after": "0:08"}]}, "repeat": {"most": 2, "rest": "0:03"}, "do": [{"set": "alarm", "to": true}]},
		"back": {"when": {"after": "0:15"}, "do": [{"resume": "us"}]}, "there": {"when": {"arrived": "us"}, "do": []}, "not": {"when": {"gave_up": "us"}, "do": []}}})
	p.answer_orders = false
	p.run(2)
	p.f.places = {}
	p.answer_orders = true
	p.run(11)
	same([p.ran("there"), p.ran("not"), p.e.report()["values"].n], [0, 0, 2], "stopped twice, neither there nor given up")
	p.answer_orders = false
	p.run(5)
	same([p.orders("order").back()["do"], p.orders("order").back().along, p.ran("there")], ["move", "way", 0], "on with the way, although they stopped twice")
	p.e.hear({"m": "done", "id": p.orders("order").back().id})
	same(p.run(1).ran("there"), 1, "there")


func test_stopping_in_the_dry_run() -> void:
	var s := base()
	s.places["way"] = {"path": [[500, 0], [500, 1000]]}
	s.events = {"e": {"when": {"after": "0:01"}, "do": [{"order": "us", "do": "move", "along": "way"}, {"wait": "0:15"}, {"order": "us", "do": "stop"}, {"wait": "0:40"}, {"resume": "us"}]}, "there": {"when": {"arrived": "us"}, "do": [{"end": "won"}]}}
	var dry = load(HOME + "story/dry_run.gd")
	var report: Dictionary = dry.new().play(load(HOME + "story/engine.gd").new(), s, {"minutes": 5}, words, func(x): return str(x))
	check(report.seconds > 80 and report.seconds < 95, "there only after going on: %s" % report.seconds)
	same([dry._rest_of(s.places.way.path, [500, 400]), dry._rest_of(s.places.way.path, [480, -50])], [[[500, 1000]], [[500, 0], [500, 1000]]], "on from where they are")


func test_sleeping_changes_nothing() -> void:
	var happened := {"runs": 0, "messages": 0}
	for seed_ in range(1, 121):
		var out := []
		for never in [true, false]:
			var dice := RandomNumberGenerator.new()
			dice.seed = seed_
			var events := {}
			for i in 14: events["e%d" % i] = random_event(dice)
			for i in 3:
				events["e%d" % i].when = {"all": [{"called": "{n}", "to": ["one", "west", "two"][i]}, events["e%d" % i].when]}
				events["e%d" % i].erase("stays_true")
			var goals := {"g1": {"do": "take", "place": "hill", "text": "1 {left}", "waits": true}, "g2": {"do": "keep_alive", "group": "more", "text": "2"}, "g3": {"do": "story", "text": "3", "waits": true}, "g4": {"do": "destroy", "group": pick_side(seed_), "count": true, "text": "4"}}
			var talks := {"t1": {"lines": [line("ann", 1.0)]}, "t2": {"lines": [line("ann", 0.5)], "question": {"to": "west", "text": "?", "seconds": "0:04", "if_nobody": "a", "choices": {"a": {"text": "a", "set": {"alarm": true}}, "b": {"text": "b"}}}}}
			var watching: bool = seed_ % 4 != 0
			var p := play({"lists": {"ours": ["us", "more"], "all": ["more", "them", "late"]}, "events": events, "goals": goals, "talks": talks, "stages": ["first", "second"], "achievements": {"a1": {"title": "{n}"}, "a2": {"title": "2", "goal": "g2", "lost_at_most": 3}, "a3": {"title": "3", "within": "0:20"}}, "music": {"tune": {"file": "a.ogg"}}, "sounds": {"rain": {"file": "a.ogg", "repeat": true}, "bang": {"file": "a.ogg", "at": "hill"}}, "places": {"way": {"path": [[0, 0], [9, 9]]}}, "posts": {"p": {"side": "east", "held_by": ["ben", "cat"], "takes": "0:05", "leads": ["them", "late"], "while_vacant": "hold"}},
				"values": {"n": {"type": "number", "start": 0, "least": 0, "most": 6}, "left": {"type": "number", "start": 3}}, "remember": {"r": {"type": "number", "start": 0}},
				"own_steps": {"own": {"blanks": {"who": "group"}, "do": [{"wait_until": {"half": "$who"}, "give_up": "0:07"}, {"add": "n", "by": 1}]}}}, {"never_sleep": never, "seed": seed_}, watching)
			if watching: p.f.spots = {"them": [5, 5], "us": [9, 9], "hill": [0, 0]}
			p.answer_orders = false
			var open := []            # orders that are answered later
			for i in 60 * 20:
				if dice.randi() % 12 == 0: p.f.men(["us", "more", "them", "late"][dice.randi() % 4], dice.randi() % 11)
				if dice.randi() % 12 == 0: p.f.places[["us", "more", "them", "late", "ben", "west", "east"][dice.randi() % 7] + [" hill", " farm"][dice.randi() % 2]] = dice.randi() % 4
				if dice.randi() % 9 == 0 and watching:
					var who: String = ["us", "east", "ben", "more"][dice.randi() % 4]
					p.f.known["notices %s %s" % [who, ["them seen any", "more seen any", "- heard any", "- seen any"][dice.randi() % 4]]] = [{"count": 0}, {"count": 1 + dice.randi() % 4, "by": "us", "seen": "them", "at": [dice.randi() % 90, 5]}][dice.randi() % 2]
				if dice.randi() % 30 == 0 and watching: p.f.known[["shot_at ", "captured ", "low_ammo "][dice.randi() % 3] + ["us", "more", "them", "ben"][dice.randi() % 4]] = dice.randi() % 2 == 0
				if dice.randi() % 40 == 0 and watching: p.f.known["hears %s -" % ["us", "more", "them", "ben"][dice.randi() % 4]] = dice.randi() % 2 == 0
				if dice.randi() % 40 == 0 and watching: p.f.known["ruined " + ["hill", "farm"][dice.randi() % 2]] = dice.randi() % 2 == 0
				if dice.randi() % 300 == 0: p.f.people[["ben", "cat"][dice.randi() % 2]] = ["well", "wounded", "dead"][dice.randi() % 3]
				if dice.randi() % 200 == 0: p.e.hear({"m": "seat", "seat": ["one", "two"][dice.randi() % 2], "state": ["player", "empty"][dice.randi() % 2]})
				if dice.randi() % 15 == 0: p.e.hear({"m": "call", "call": "e%d" % (dice.randi() % 4), "seat": ["one", "two"][dice.randi() % 2]})
				if watching: p.f.tell()
				between(p, dice, i)
				if seed_ % 5 == 0 and i == 500:
					var saved := again_from_text(p.e.save())
					check(p.e.is_whole(saved), "a save is whole, dice %d" % seed_)
					p.e.load_state(saved)
				p.e.tick(0.05)
				var before := p.game.size()
				p.take()
				open.append_array(p.game.slice(before).map(func(m): return m.id))
				if not open.is_empty() and dice.randi() % 25 == 0: p.e.hear({"m": "failed" if dice.randi() % 3 == 0 else "done", "id": open.pop_front(), "why": "no way"})
			out.append([p.game, p.screens, p.e.what_happened(), p.e.report()["values"]])
			happened.runs += p.e.what_happened().filter(func(x): return x.text.begins_with("runs")).size()
			happened.messages += p.game.size() + p.screens.size()
			p.e.let_go()
		for i in 4:
			if out[0][i] != out[1][i]:
				var at := 0
				while i < 3 and at < mini(out[0][i].size(), out[1][i].size()) and out[0][i][at] == out[1][i][at]: at += 1
				check(false, "battle %d, list %d, from entry %d:\n    %s\n    %s" % [seed_, i, at, str(out[0][i].slice(at, at + 2)) if i < 3 else "", str(out[1][i].slice(at, at + 2)) if i < 3 else ""])
				break
	print("  events ran %d times, %d messages" % [happened.runs, happened.messages])
	check(happened.runs > 2000, "enough happened")


## For live.gd, which changes the mission meanwhile.
func between(_p: Play, _dice: RandomNumberGenerator, _i: int) -> void:
	pass


func pick_side(i: int) -> String:
	return ["east", "west", "all", "them"][i % 4]


func random_condition(dice: RandomNumberGenerator, deep := 0) -> Dictionary:
	var pick := func(list: Array): return list[dice.randi() % list.size()]
	var groups := ["us", "more", "them", "late"]
	var some := groups + ["ours", "all"]        # two of them are lists
	match dice.randi() % (27 if deep < 2 else 24):
		0: return {"after": "0:%02d" % (dice.randi() % 40)}
		1: return {"after": "0:%02d" % (dice.randi() % 9), "since": "e%d" % (dice.randi() % 14)}
		2: return {"enters": pick.call(["hill", "farm"]), "who": pick.call(some + ["west", "east", "ben"])}
		3: return {"enters": pick.call(["hill", "farm"]), "who": pick.call(some), "share": pick.call(["any", "half", "all"])}
		4: return {"holds": pick.call(["hill", "farm"]), "side": pick.call(["west", "east"])}
		5: return {pick.call(["gone", "half", "alive"]): pick.call(some + ["west", "east"])}
		6: return {pick.call(["men", "vehicles"]): pick.call(some + ["west", "east"]), "at_most": dice.randi() % 8}
		7: return {"dead": pick.call(["ben", "cat"])}
		8: return {pick.call(["arrived", "gave_up"]): pick.call(groups)}
		9: return {pick.call(["started", "done", "failed"]): pick.call(["g1", "g2", "g3"])}
		10: return {"said": pick.call(["t1", "t2"])}
		11: return {"value": "alarm"}
		12: return {"value": "n", pick.call(["equals", "at_least", "at_most"]): dice.randi() % 5}
		13: return {"is": pick.call(["=n > 2 or alarm", "=men(\"them\") > men(\"us\") + n", "=n % 2 == 1", "=men(\"them\") < men_at_start(\"them\") / 2", "=not alarm and vehicles(\"us\") == 0", "=r % 3 == 1", "=men(\"ours\") < men_at_start(\"ours\") / 2", "=vehicles(\"all\") + men(\"all\") > 20", "=men_lost(\"east\") > men(\"west\") + vehicles_lost(\"us\")", "=men_lost(\"late\") > 9"])}
		14: return {"after": pick.call(["=5 * n", "=20 - 2 * n"])}
		15: return {"chance": dice.randi() % 100}
		16, 17: return [{"notices": pick.call(["us", "east", "ben", "ours"]), "what": pick.call(["them", "all"]), "at_least": 1 + dice.randi() % 3}, {"notices": pick.call(["us", "east", "ben"]), "how": "heard"}, {"is": "=notices(\"us\") + notices(\"ours\", \"them\") > n"}][dice.randi() % 3]
		18: return {pick.call(["hears", "shot_at", "captured", "low_ammo"]): pick.call(["us", "more", "them", "ben", "ours", "all", "west", "east"])}
		19: return pick.call([{"wounded": "ben"}, {"warned": "them"}, {"warned": "us"}])
		20: return pick.call([{"vacant": "p"}, {"held": "p"}, {"held": "p", "by": "cat"}])
		21: return pick.call([{"played": "two"}, {"not": {"played": "one"}}, {"players": "west", "at_least": 2}, {"is": "=players(\"west\") > n"}])
		22: return pick.call([{"ran_out": "n"}, {"ran_out": "left"}, {"value": "left", "at_most": dice.randi() % 5}])
		23: return {"ruined": pick.call(["hill", "farm"])}
		24: return {"not": random_condition(dice, deep + 1)}
	var list := []
	for i in 2 + dice.randi() % 2: list.append(random_condition(dice, deep + 1))
	return {pick.call(["all", "any"]): list}


func random_event(dice: RandomNumberGenerator) -> Dictionary:
	var pick := func(list: Array): return list[dice.randi() % list.size()]
	var e := {"when": random_condition(dice), "do": []}
	if dice.randi() % 3: e["repeat"] = {"rest": "0:%02d" % (1 + dice.randi() % 9)}
	if dice.randi() % 4 == 0 and e.has("repeat"): e.repeat["most"] = 1 + dice.randi() % 3
	if dice.randi() % 4 == 0: e["stays_true"] = "0:%02d" % (dice.randi() % 5)
	if dice.randi() % 6 == 0: e["stage"] = pick.call(["first", "second"])
	if dice.randi() % 6 == 0: e["off"] = true
	for i in 1 + dice.randi() % 3:
		e.do.append(pick.call([{"card": "x"}, {"set": "alarm", "to": dice.randi() % 2 == 0}, {"add": "r", "by": 1}, {"add": "n", "by": dice.randi() % 5 - 2}, {"event": "e%d" % (dice.randi() % 14), "on": dice.randi() % 3 > 0},
			{"stage": pick.call(["first", "second"])}, {"collapse": pick.call(["hill", "farm"])}, {"put": pick.call(["us", "them", "late"]), "at": "farm"}, {"lay_mines": "farm", "side": "east"}, {"resume": "us"}, {"wait": "0:%02d" % (dice.randi() % 4)}, {"order": pick.call(["us", "them", "late"]), "do": "hold", "place": "hill"}, {"send": "late"}, {"send": pick.call(["late", "them", "more"]), "anew": true, "at": "farm"}, {"cancel": "e%d" % (dice.randi() % 14)},
			{"if": {"value": "n", "at_most": 9}, "then": [{"pick": ["us", "them", "late", "more"], "only": pick.call(["there", "waiting", "away"]), "as": "g"}, {"pick_place": ["hill", "farm"], "as": "p"}, pick.call([{"order": "$g", "do": "move", "place": "$p"}, {"send": "$g", "at": "$p", "anew": true}]), {"wait_until": {"any": [{"gone": "$g"}, {"is": "=men_lost(g) > 4"}]}, "give_up": "0:06"}, {"add": "r", "by": 1}]},
			{"start": pick.call(["g1", "g3"])}, {"finish": "g3"}, {"drop": pick.call(["g1", "g3"])}, {"talk": pick.call(["t1", "t2"])}, {"wait_until": random_condition(dice), "give_up": "0:05"}, {"use": "own", "who": pick.call(["us", "them"])},
			{"countdown": pick.call(["left", "n"]), "for": "0:%02d" % (dice.randi() % 6)}, {"countdown": "left", "on": dice.randi() % 2 == 0}, pick.call([{"show": "left", "text": "{n} {alarm}", "like": "time"}, {"show": "n", "text": "{left:time}", "of": 6}]), {"hide": pick.call(["left", "n"])},
			{"if": random_condition(dice), "then": [{"add": "n", "by": 1}], "else": [{"card": "y"}]}, {"warn": ["them", "us"], "about": "late"}, {"resume": pick.call(["us", "them"])}, {"owner": pick.call(["them", "late"]), "to": pick.call(["ai", "ai", "story"])}, {"aside": [{"nearest": ["us", "them", "more"], "to": "hill", "calm": true, "at_least": 3, "as": "g"}, {"order": "$g", "do": "patrol", "along": "way"}]},
			{"order": "us", "do": "search", "place": "$seen_at", "for": "0:05", "and_wait": true}, {"remove": "more"} if dice.randi() % 5 == 0 else {"card": "z"}, {"music": pick.call(["none", "tune"]), "to": pick.call(["west", "one", "everyone"])},
			{"music": "tune", pick.call(["after", "back"]): true}, {"sound": pick.call(["rain", "bang"]), "delay": "0:02"}, {"stop_sound": pick.call(["rain", "all"])}, {"next_track": true}, {"music_loudness": dice.randi() % 101}, {"award": pick.call(["a1", "a2", "a3"]), "to": pick.call(["west", "one", "two", "everyone"])}]))
	return e


# --- Noticing and named soldiers

const WRONG_NOTICING := [      # where in the scenario, what to put there, and a part of what the checker says
	["places.contact", {"seen_by": "lookout", "at": [0, 0]}, "only one of"],
	["places.contact", {"seen_by": "lokout"}, "lokout"],
	["places.contact", {"seen_by": "lookout", "radius": 0}, "from 1 to 5000"],
	["places.riker_spot", {"around": "west"}, "called \"west\""],
	["groups.guard.at", "riker_spot", "nobody can start there"],
	["briefing", [{"draw": "circle", "at": "contact"}], "isn't anywhere yet"],
	["briefing", [{"draw": "circle", "at": "hill", "if": "later"}], "a question about one value"],
	["briefing", [{"draw": "circle", "at": "hill", "if": {"value": "nothing_like_it"}}], "nothing_like_it"],
	["briefing", [{"draw": "circle", "at": "hill", "if": {"value": "nothing_like_it", "at_most": "2"}}], "is a number"],
	["events.taken.when", {"men": "riker", "at_most": 3}, "no group or side called \"riker\""],
	["events.taken.when", {"arrived": "west"}, "no group called \"west\""],
	["events.taken.when", {"played": "nobody"}, "no seat called"],
	["events.taken.when", {"players": "guard", "at_least": 1}, "no side called"],
	["events.taken.when", {"players": "west"}, "\"at_least\" or \"at_most\""],
	["events.taken.when", {"is": "=players(\"guard\") > 1"}, "no side called"],
	["events.taken.when", {"is": "=men_lost(\"riker\") > 1"}, "no group or side called"],
	["events.taken.do", [{"cancel": "nothing"}], "no event called"],
	["events.taken.do", [{"pick": ["squad"]}], "only finds a group"],
	["events.taken.do", [{"pick_place": ["camp"]}], "only picks a place"],
	["events.taken.do", [{"pick_place": ["round"], "as": "p"}], "is a path"],
	["events.taken.do", [{"pick_place": [], "as": "p"}], "1 to 40 places"],
	["events.taken.do", [{"pick": ["squad"], "only": "dead", "as": "g"}], "dead"],
	["events.taken.do", [{"pick_place": ["camp"], "as": "p"}, {"order": "$p", "do": "stop"}], "is a place, and this has to be a group"],
	["events.taken.do", [{"send": "staff", "anew": true}], "come only once"],
	["events.taken.do", [{"send": "guard"}], "Add \"waits\""],
	["events.taken.do", [{"each": ["staff"], "as": "g", "do": [{"send": "$g", "anew": true}]}], "come only once"],
	["goals.won_by", {"do": "destroy", "group": "wst", "text": "x"}, "no group or side called \"wst\""],
	["events.taken.when", {"arrived": "all"}, "is a list of groups"],
	["events.taken.do", [{"order": "all", "do": "stop"}], "Go through it"],
	["events.taken.do", [{"each": {"list": "al"}, "as": "g", "do": [{"order": "$g", "do": "stop"}]}], "no list called \"al\""],
	["events.taken.do", [{"each": ["all"], "as": "g", "do": [{"order": "$g", "do": "stop"}]}], "is a list of groups"],
	["events.taken.when", {"is": "=men(\"al\") > 3"}, "no group or side called \"al\""],
	["events.taken.when", {"notices": "all", "what": "east"}, "Only enemies are noticed"],
	["lists", {"guard": ["squad"]}, "a group called \"guard\" too"],
	["lists", {"west": ["squad"]}, "a side called"],
	["lists", {"riker": ["squad"]}, "a person called"],
	["lists", {"more": []}, "1 to 40"],
	["lists", {"more": ["squad", "squad"]}, "twice"],
	["lists", {"more": ["squd"]}, "squd"],
	["lists", {"more": "squad"}, "list"],
	["lists", {"No": ["squad"]}, "isn't a name"],
	["groups.staff", {"side": "east", "units": ["tank"], "at": "camp", "people": ["voss"]}, "has only vehicles"],
	["events.taken.when", {"notices": "west", "what": "squad"}, "Only enemies are noticed"],
	["events.taken.when", {"notices": "lookout", "what": "squad", "at_least": 21}, "from 1 to 20"],
	["events.taken.when", {"enters": "$seen_at", "who": "west"}, "can't ask about"],
	["events.taken.when", {"vacant": "post"}, "no post called"],
	["events.taken.when", {"held": "command", "by": "hale"}, "isn't in \"held_by\""],
	["events.taken.do", [{"order": "guard", "do": "hold", "place": "camp", "spread": 5}], "doesn't know"],
	["posts.command", {"side": "east", "held_by": []}, "Between 1 and 6"],
	["posts.command", {"side": "east", "held_by": ["riker", "riker"]}, "twice"],
	["posts.command", {"side": "east", "held_by": ["hale"]}, "isn't a soldier"],
	["posts.command", {"side": "west", "held_by": ["riker"]}, "belongs to another side"],
	["posts.command", {"side": "east", "held_by": ["riker"], "takes": 20}, "minutes and seconds"],
	["posts.command", {"side": "east", "held_by": ["riker"], "leads": ["gard"]}, "gard"],
	["posts.command", {"side": "east", "held_by": ["riker"], "while_vacant": "run"}, "run"],
	["posts.command", {"side": "east", "helt_by": ["riker"]}, "helt_by"],
	["events.seen.when", {"alive": "lookout"}, "no blank called \"$seen_at\""],
	["events.seen.when", {"not": {"notices": "lookout"}}, "no blank called \"$seen_at\""],
	["events.taken.do", [{"order": "guard", "do": "patrol", "along": "round", "and_wait": true}], "never ends"],
	["events.taken", {"do": [{"warn": ["guard"], "about": "squad"}]}, "nobody can tell"],
	["events.taken.do", [{"surrender": "voss"}], "may be dead by then"],
	["events.taken", {"when": {"any": [{"not": {"dead": "voss"}}, {"alive": "guard"}]}, "do": [{"surrender": "voss"}]}, "may be dead by then"],
	["events.taken.do", [{"if": {"dead": "voss"}, "then": [{"surrender": "voss"}]}], "may be dead by then"],
	["map.code", "MY-OWN-MAP", "\"MY-OWN-MAP\" doesn't look like a map code"],
	["map.code", "NOT-CHOSEN-YET", "No map has been chosen"],
	["places.riker_spot", {"around": "riker", "name": "@no.such"}, "@no.such is not in"],
	["places.riker_spot", {"around": "riker", "name": 5}, "has to be text"],
	["groups.staff.people", [], "is in no group"],
	["groups.lookout.waits", true, "so nothing comes of this"],
	["people.riker", {"name": "Riker", "side": "east", "soldier": true, "skill": "elit"}, "elit"],
	["people.riker", {"name": "Riker", "side": "east", "soldier": true, "protected": true}, "protection"],
	["people.riker", {"name": "Riker", "side": "east", "soldier": true, "leader": "yes"}, "true or false"],
	["people.riker", {"name": "Riker", "side": "east", "soldier": true, "face": 5}, "doesn't know it yet"],
	["people.riker", {"name": "Riker; 7", "side": "east", "soldier": true}, "appears without the rest"],
	["people.hale", {"name": "Hale", "side": "west", "skill": "green"}, "Only somebody with"],
	["people.riker", {"name": "Riker", "side": "east", "soldier": true, "sign": "nevr"}, "nevr"],
]


func test_advice_about_who_leads_and_who_lives() -> void:
	var o := opened(LOOKOUT)
	var clean: Dictionary = o[0].scenarios.lookout
	var says := func(change: Callable, part: String) -> bool:
		var s := clean.duplicate(true)
		change.call(s)
		o[0].scenarios.lookout = s
		o[0].found.clear()
		o[1].check()
		return o[0].found.any(func(f): return f.text.contains(part))
	var leaves := "in its own way and may leave again"
	check(not says.call(func(_s): pass, leaves), "triggers lead the guard, so it stays")
	check(says.call(func(s): s.groups.guard["owner"] = "ai", leaves), "the game's AI may leave what it holds")
	check(says.call(func(s): s.sides.east.led_by = "ai", leaves), "also through its side")
	check(says.call(func(s):
		s.groups.lookout["owner"] = "ai"
		s.events.taken.do.append({"order": "lookout", "do": "hold", "place": "camp"}), leaves), "also by an order of a trigger")
	check(not says.call(func(s):
		s.groups.lookout["owner"] = "ai"
		s.events.taken.do.append_array([{"owner": "lookout", "to": "story"}, {"order": "lookout", "do": "hold", "place": "camp"}]), leaves), "not if the triggers take over")
	var dead := "\"mara\" may be dead by then"
	var speaks := func(s: Dictionary) -> void:
		s["people"] = {"mara": {"name": "Mara", "soldier": true}}
		s.groups.squad["people"] = ["mara"]
		s.talks["last"] = {"lines": [{"who": "mara", "say": "x"}]}
		s.events.taken.do.append({"talk": "last"})
	check(says.call(speaks, dead), "somebody who can die may not be there to speak")
	for more in [[{}, false], [{"optional": true}, true], [{"waits": true}, true]]:
		check(says.call(func(s):
			speaks.call(s)
			s.goals["alive"] = {"do": "keep_alive", "person": "mara", "text": "x"}.merged(more[0]), dead) == more[1], "a goal that keeps them alive: %s" % more[0])


func test_mistakes_about_noticing() -> void:
	var o := opened(LOOKOUT)
	var clean: Dictionary = o[0].scenarios.lookout
	o[0].found.clear()
	o[1].check()
	same(o[0].found.filter(func(f): return not f.text.contains("map code")), [], "the example is right")
	for x in WRONG_NOTICING:
		o[0].scenarios.lookout = clean.duplicate(true)
		var spot: Dictionary = o[0].scenarios.lookout
		spot["lists"] = {"all": ["guard", "reserve"]}
		if x[0].begins_with("people"): spot["people"] = {}
		var way: PackedStringArray = x[0].split(".")
		for i in way.size() - 1: spot = spot[way[i]]
		spot[way[-1]] = x[1]
		o[0].found.clear()
		o[1].check()
		check(o[0].found.any(func(f): return f.text.contains(x[2])), "%s\n    says: %s" % [x, o[0].found.map(func(f): return "%s: %s" % [f.where, f.text])])
	for x in [{"when": {"all": [{"alive": "guard"}, {"not": {"dead": "voss"}}]}, "do": [{"surrender": "voss"}]}, {"when": {"not": {"any": [{"dead": "voss"}, {"alive": "guard"}]}}, "do": [{"surrender": "voss"}]},
			{"when": {"alive": "guard"}, "do": [{"if": {"dead": "voss"}, "then": [{"kill": "voss"}], "else": [{"surrender": "voss"}]}, {"surrender": "riker"}, {"surrender": "guard"}]}]:
		o[0].scenarios.lookout = clean.duplicate(true)
		o[0].scenarios.lookout.events.taken = x
		o[0].scenarios.lookout.map.code = "W2-1C4T-R1H1W1-F-ABC"
		o[0].found.clear()
		o[1].check()
		check(not o[0].found.any(func(f): return f.text.contains("may be dead by then") or f.text.contains("map code")), "%s\n    says: %s" % [x, o[0].found.map(func(f): return f.text)])
	o[0].scenarios.lookout = clean.duplicate(true)
	o[0].scenarios.lookout["people"] = {"voss": {"name": "Voss", "side": "east", "soldier": true, "leader": true}}
	o[0].scenarios.lookout.groups.staff.people.append("voss")
	o[0].found.clear()
	check(not o[1].check() and o[0].found.any(func(f): return f.text.contains("A group has one")), "two leaders")


func seen(p: Play, key: String, count: int, by := "us", whom := "them", at := [12.34, 5.0]) -> void:
	p.f.known["notices " + key] = {"count": count, "by": by, "seen": whom, "at": at} if count > 0 else {"count": 0}
	p.f.tell()


# Before a battle the engine follows what each blank may stand for. Own steps that swap their blanks, and sums of several
# blanks, multiply that without end.
func test_blanks_that_multiply_dont_hold_up_the_start() -> void:
	var groups := {}
	var names := range(9).map(func(i): return "b%d" % i)
	var blanks := {}
	for i in 40:
		groups["g%d" % i] = {"side": "east", "units": ["rifles"], "at": "hill"}
	for b in names:
		blanks[b] = "group"
	var own := {"s30": {"blanks": blanks, "do": [{"wait": "0:01"}, {"if": {"captured": "ben"}, "then": [{"card": "x"}]}]}}
	for k in 30:
		var one := {"use": "s%d" % (k + 1)}
		var two := one.duplicate()
		for j in 9:
			one[names[j]] = "$" + names[j]
			two[names[j]] = "$" + names[k % 8 + 1 if j == k % 8 else k % 8 if j == k % 8 + 1 else j]
		own["s%d" % k] = {"blanks": blanks, "do": [one, two]}
	var first := {"use": "s0"}
	for j in 9:
		first[names[j]] = "g%d" % j
	var sum := [{"if": {"is": "=men(a) + men(b) + men(c) + men(d) > 3"}, "then": [{"card": "x"}]}]
	for n in ["a", "b", "c", "d"]:
		sum = [{"each": groups.keys(), "as": n, "do": sum}]
	for part in [{"groups": groups, "own_steps": own, "events": {"e": ev({"after": "9:01"}, [first])}}, {"groups": groups, "events": {"e": ev({"after": "9:01"}, sum)}}]:
		var from := Time.get_ticks_msec()
		var p := play(part, {}, true)
		check(Time.get_ticks_msec() - from < 4000, "ready in time")
		check(str(p.e.what_happened()).contains("too much to watch"), "and it says so")
		if part.has("own_steps"):
			check(p.f.list.any(func(x): return x.what == "captured" and x.who == "ben"), "what has no blank is watched all the same")


func test_noticing() -> void:
	var p := play({"events": {
		"two": {"when": {"notices": "west", "what": "them", "at_least": 2}, "do": [{"order": "$it", "do": "attack", "place": "$seen_at"}, {"owner": "$seen", "to": "ai", "place": "$seen_at"}, {"mark": "x", "place": "$seen_at"}, {"smoke": "$seen_at"}]},
		"heard": {"when": {"notices": "us", "how": "heard", "kind": "vehicles"}, "do": [{"card": "heard"}]},
		"sum": {"when": {"is": "=notices(\"us\") > 2"}, "do": [{"card": "three"}]},
		"both": {"when": {"any": [{"dead": "ben"}, {"notices": "west", "what": "them"}]}, "do": [{"look": "$seen_at"}]}}}, {}, true)
	same(p.f.list.filter(func(x): return x.what == "notices"), [{"what": "notices", "who": "west", "of": "them", "how": "seen", "kind": "any"}, {"what": "notices", "who": "us", "how": "heard", "kind": "vehicles"},
		{"what": "notices", "who": "us", "how": "seen", "kind": "any"}], "what is watched")
	p.f.people["ben"] = "dead"
	p.f.tell()
	p.run(1)
	same([p.ran("both"), p.shown("look").size()], [1, 0], "without somebody seen there is no spot")
	seen(p, "west them seen any", 1)
	same(p.run(1).ran("two"), 0, "one isn't enough")
	seen(p, "west them seen any", 2)
	p.run(1)
	var order: Dictionary = p.orders("order").back()
	same([order.group, order["do"], order.at, order.radius, order.has("place")], ["us", "attack", [12.3, 5.0], 30.0, false], "who saw it goes there")
	var owner: Dictionary = p.orders("owner").back()
	same([owner.group, owner.who, owner.at], ["them", "ai", [12.3, 5.0]], "who was seen")
	same([p.shown("mark")[0].at, p.orders("smoke")[0].at], [[12.3, 5.0], [12.3, 5.0]], "mark and smoke")
	p.f.people["ben"] = "well"
	seen(p, "us - heard vehicles", 1)
	seen(p, "us - seen any", 3)
	same(p.run(1).shown("card").map(func(m): return m.text), ["heard", "three"], "heard, and in a sum")


func test_where_they_are_now() -> void:
	var p := play({"events": {"e": {"when": {"all": [{"notices": "us"}, {"value": "alarm"}]}, "do": [{"look": "$seen_at"}]}, "on": {"when": {"after": "0:05"}, "do": [{"set": "alarm", "to": true}]}}}, {}, true)
	seen(p, "us - seen any", 1)
	p.run(3)
	p.f.known["notices us - seen any"] = {"count": 1, "by": "us", "seen": "them", "at": [70, 7]}     # they walked on, and nobody says so
	same(p.run(4).shown("look")[0].at, [70.0, 7.0], "not where they were first")


func test_a_game_that_cannot_notice() -> void:
	var p := play({"events": {"e": {"when": {"notices": "us"}, "do": []}, "f": {"when": {"shot_at": "us"}, "do": []}, "g": {"when": {"captured": "us"}, "do": []}}}).run(5)
	same([p.ran("e"), p.ran("f"), p.ran("g")], [0, 0, 0], "nothing is noticed")
	same(p.e.what_happened().filter(func(x): return x.text.contains("can't tell")).size(), 3, "and the log says so once each")


func test_warnings() -> void:
	var p := play({"events": {
		"e": {"when": {"notices": "us", "what": "them"}, "do": [{"warn": ["us", "more"], "about": "$seen"}]},
		"w": {"when": {"warned": "more"}, "do": [{"order": "$it", "do": "hold", "place": "hill"}]}}}, {}, true)
	p.answer_orders = false
	seen(p, "us them seen any", 1)
	p.run(1)
	same(p.orders("warn").map(func(m): return [m.group, m.about, m.from]), [["more", "them", "us"]], "everybody but the one who saw it")
	same(p.ran("w"), 0, "not told yet")
	p.e.hear({"m": "done", "id": p.orders("warn")[0].id})
	same([p.run(1).ran("w"), p.orders("order").back().group], [1, "more"], "told")


func test_back_to_the_old_order() -> void:
	var p := play({"places": {"way": {"path": [[0, 0], [9, 9]]}}, "events": {"e": {"when": {"after": "0:01"}, "do": [{"resume": "us"}, {"order": "us", "do": "patrol", "along": "way", "rounds": 2}, {"wait": "0:01"},
		{"order": "us", "do": "search", "place": "hill"}, {"wait": "0:01"}, {"resume": "us"}, {"wait": "0:01"}, {"resume": "us"}]}}}).run(6)
	var orders := p.orders("order").filter(func(m): return m.group == "us")
	same(orders.map(func(m): return m["do"]), ["patrol", "search", "patrol"], "the patrol goes on, once")
	same([orders[2].along, orders[2].rounds, orders[1].seconds, orders[2].id > orders[1].id], ["way", 2, 45.0, true], "as it was, with a new number")
	p = play({"events": {"e": {"when": {"after": "0:01"}, "do": [{"order": "us", "do": "patrol", "place": "hill"}]}}}).run(3)
	same([p.orders("order").back().get("place"), p.orders("order").back().has("along")], ["hill", false], "a patrol to a place and back")


func test_the_nearest_group() -> void:
	var p := play({"events": {"e": {"when": {"value": "alarm"}, "repeat": {"rest": "0:01"}, "do": [{"set": "alarm", "to": false}, {"nearest": ["us", "more", "them"], "to": "hill", "at_least": 4, "calm": true, "as": "g"}, {"if": {"is": "=g"}, "then": [{"order": "$g", "do": "hold", "place": "hill"}], "else": [{"card": "nobody"}]}]},
		"on": {"when": {"after": "0:01"}, "repeat": {"rest": "0:05"}, "do": [{"set": "alarm", "to": true}]}}}, {}, true)
	p.f.spots = {"us": [100, 0], "more": [50, 0], "them": [10, 0], "hill": [0, 0]}
	p.f.men("them", 3)
	p.f.tell()
	p.run(3)
	same(p.orders("order").map(func(m): return m.group), ["more"], "close and strong enough")
	p.f.known["shot_at more"] = true
	p.f.tell()
	p.run(5)
	same(p.orders("order").map(func(m): return m.group), ["more", "us"], "not the one under fire")
	p.f.known["shot_at us"] = true
	p.f.tell()
	same(p.run(5).shown("card").size(), 1, "nobody is left to choose")


func test_a_picked_group_is_sent() -> void:
	for plan in [["waiting", 0], ["there", 1]]:
		var to := copied("picked")
		var file := to + "/scenarios/bridge.json"
		var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
		s.groups["spare"] = {"side": "east", "units": ["rifles"], "at": s.places.keys()[0], "waits": true}
		s.events["gift"] = {"when": {"after": "0:01"}, "do": [{"pick": ["spare"], "only": plan[0], "as": "g"}, {"if": {"is": "=g"}, "then": [{"send": "$g"}]}]}
		put(file, JSON.stringify(s))
		var c = opened(to)[1]
		same(c.found.filter(func(f): return f.text.contains("no event ever sends it")).size(), plan[1], "picked from those %s: %s" % [plan[0], c.as_text()])


func command(more := {}) -> Play:
	var p := play({"posts": {"p": {"side": "east", "held_by": ["ben", "cat"], "takes": "0:10", "leads": ["them", "us"], "while_vacant": "hold"}}, "events": {
		"ai": {"when": {"after": "0:01"}, "do": [{"owner": "them", "to": "ai", "place": "farm"}]},
		"v": {"when": {"vacant": "p"}, "repeat": {"rest": "0:01"}, "do": [{"card": "vacant"}]}, "cat": {"when": {"held": "p", "by": "cat"}, "do": [{"card": "cat"}]}}.merged(more)}, {}, true)
	p.f.spots = {"them": [40, 0], "us": [0, 0]}
	p.run(3)
	return p


func test_men_at_the_start() -> void:
	var p := play({"events": {"e": {"when": {"is": "=men(\"us\") < men_at_start(\"us\") / 2"}, "do": [{"card": "few"}]}, "l": {"when": {"after": "0:01"}, "do": [{"set": "n", "to": "=men_at_start(\"late\") + vehicles_at_start(\"us\") + 1"}]}}}, {}, true)
	p.f.men("us", 5)
	p.f.tell()
	same([p.run(2).ran("e"), p.e._m["values"].n], [0, 1], "half isn't less than half, and who isn't there counts 0")
	p.f.men("us", 4)
	p.f.tell()
	same(p.run(1).ran("e"), 1, "more than half are lost")


func test_who_takes_over() -> void:
	var p := command()
	same([p.ran("v"), p.e._m.posts.p.holder], [0, "ben"], "the first one has it")
	p.f.people["ben"] = "dead"
	p.f.tell()
	p.run(5)
	same([p.shown("card").map(func(m): return m.text)[0], p.ran("cat")], ["vacant", 0], "nobody yet")
	same(p.orders("owner").back().who, "story", "the AI doesn't lead them now")
	same([p.orders("order").back()["do"], p.orders("order").back().at, p.orders("order").size()], ["hold", [40, 0], 1], "they stop where they are, but not the player's group")
	p.run(6)
	same(p.ran("cat"), 1, "the deputy")
	same([p.orders("owner").back().who, p.orders("owner").back().group, p.orders("owner").back().place], ["ai", "them", "farm"], "and they go on")
	p.f.people["ben"] = "well"
	p.f.people["cat"] = "away"
	p.f.tell()
	p.run(30)
	same(p.e._m.posts.p.holder, "", "nobody gets it back")


func test_a_wounded_commander() -> void:
	var p := command()
	p.f.people["ben"] = "wounded"
	p.f.tell()
	p.run(8)
	same(p.e._m.posts.p.holder, "ben", "a medic may still come")
	p.f.people["ben"] = "well"
	p.f.tell()
	p.run(8)
	p.f.people["ben"] = "wounded"
	p.f.tell()
	p.run(8)
	same(p.e._m.posts.p.holder, "ben", "the time begins anew")
	p.run(4)
	same(p.e._m.posts.p.holder, "", "too long")
	p.run(10)
	p.f.known["captured cat"] = true
	p.f.tell()
	p.run(1)
	same(p.e._m.posts.p.holder, "", "whoever gave up is out at once")


func test_a_stopped_group_that_gets_an_order() -> void:
	var p := command({"o": {"when": {"after": "0:06"}, "do": [{"order": "them", "do": "attack", "place": "hill"}]}})
	p.f.people["ben"] = "dead"
	p.f.tell()
	p.run(20)
	same([p.ran("cat"), p.orders("owner").back().who], [1, "story"], "the story keeps it")


func test_steps_for_people() -> void:
	var p := play({"groups": {"us": {"side": "west", "units": ["rifles"], "at": "farm", "seat": "one", "people": ["ben"]}}, "events": {
		"e": {"when": {"wounded": "ben"}, "do": [{"protect": "ben", "how": "full"}, {"kill": "ben"}, {"surrender": "$it"}]}, "c": {"when": {"captured": "us"}, "do": [{"card": "$it"}]}}}, {}, true)
	p.f.people["ben"] = "wounded"
	p.f.known["captured us"] = true
	p.f.tell()
	p.run(1)
	same(p.game.filter(func(m): return m.m in ["protect", "kill", "surrender"]).map(func(m): return [m.m, m.who]), [["protect", "ben"], ["kill", "ben"], ["surrender", "us"]], "orders")
	same(p.ran("c"), 1, "captured")


func test_the_dry_run_notices() -> void:
	var o := opened(LOOKOUT)
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LOOKOUT + "/dry/found.json"))
	for wrong in [[{"at": "0:10", "notice": "squad"}, "\"what\" is the group"], [{"at": "0:10", "notice": "squad", "what": "guard", "how": "smelt"}, "seen"], [{"at": "0:10", "wound": "riley"}, "riley"],
			[{"at": "0:10", "shoot_at": "riker", "for": 5}, "a time"], [{"at": "0:10", "capture": "west"}, "west"], [{"at": "0:10", "kill": "guard", "leav": 3}, "leav"]]:
		var odd := plan.duplicate(true)
		odd.then = [wrong[0]]
		check("".join(load(HOME + "story/dry_run.gd").mistakes(odd, o[0].scenarios, o[0].pack.people)).contains(wrong[1]), str(wrong))
	var report: Dictionary = load(HOME + "story/dry_run.gd").new().play(load(HOME + "story/engine.gd").new(), o[0].for_play("lookout"), plan, words, o[0].words)
	same(report.wrong, [], "comes out as expected")
	var said: Array = report.told.map(func(x): return x.text)
	check("(guard hears of squad)" in said and said.find("guard: hold riker_spot") < said.rfind("guard: hold riker_spot"), "guard is warned, looks, and returns")
	plan.then = [{"at": "0:10", "die": "riker"}]
	report = load(HOME + "story/dry_run.gd").new().play(load(HOME + "story/engine.gd").new(), o[0].for_play("lookout"), plan, words, o[0].words)
	check("(riker is protected and lives)" in report.told.map(func(x): return x.text), "protected")


## What a player would never notice, the maker is told.
func test_the_dry_run_tells_what_was_lost() -> void:
	var s := base()
	s.talks = {"long": {"lines": [line("ben", 20.0)]}, "small": {"kind": "chatter", "lines": [line("ben")]}, "late": {"kind": "battle", "lines": [line("ben")]}}
	s.events = {"e": {"when": {"after": "0:01"}, "do": [{"talk": "long", "meanwhile": true}, {"talk": "small", "meanwhile": true}, {"talk": "late", "meanwhile": true}, {"wait": "0:25"}, {"end": "won"}]}}
	var dry = load(HOME + "story/dry_run.gd")
	var play_it := func(then: Array) -> String:
		return "\n".join(dry.new().play(load(HOME + "story/engine.gd").new(), s, {"minutes": 2, "then": then}, words, func(x): return str(x)).told.map(func(x): return x.text))
	var said: String = play_it.call([])
	same(said.count("\"small\" isn't said"), 1, "chatter: " + said)
	same(said.count("\"late\" is dropped"), 1, "a line in battle: " + said)
	check(said.contains("doesn't show that the battle can be won"), "a victory without a fight")
	check(not play_it.call([{"at": "0:03", "kill": "them"}]).contains("doesn't show"), "with a fight")


func test_ready_made_steps() -> void:
	var o := opened(LOOKOUT)
	var clean: Dictionary = o[0].scenarios.lookout
	var list := [{"use": "take_a_look", "who": "guard", "at": "post"}, {"use": "fall_back", "who": "guard", "to": "camp"}, {"use": "raise_alarm", "who": "lookout", "other": "guard", "enemy": "squad", "after": "0:05"},
		{"use": "counter_attack", "first": "guard", "second": "reserve", "at": "post"}, {"use": "guard_person", "who": "guard", "near": "riker_spot"}]
	same(list.map(func(x): return x.use), words.ready.own_steps.keys(), "all of them")
	clean.events = {"e": {"when": {"after": "0:01"}, "do": list}}
	clean["values"] = {"helper": {"type": "number", "start": 0}}
	clean.own_steps = {}
	o[0].found.clear()
	check(o[1].check(), "nothing is wrong with them: %s" % str(o[0].found))
	var report: Dictionary = load(HOME + "story/dry_run.gd").new().play(load(HOME + "story/engine.gd").new(), o[0].for_play("lookout"), {"scenario": "lookout", "minutes": 10}, words, o[0].words)
	var said: Array = report.told.map(func(x): return x.text)
	check("guard: search post" in said and "smoke at camp" in said and "guard: attack post" in said and "guard: hold riker_spot" in said, "they do what they say: %s" % str(said))
	clean.own_steps = {"fall_back": {"blanks": {"who": "group", "to": "place"}, "do": [{"card": "own"}]}}
	same(o[0].for_play("lookout").own_steps.fall_back["do"], [{"card": "own"}], "one of the scenario's own goes before")
	same(o[0].for_play("lookout").own_steps.size(), 5, "the others are there")
	clean.events.e["do"] = [{"use": "fall_bak", "who": "guard", "to": "camp"}]
	o[0].found.clear()
	check(not o[1].check() and str(o[0].found).contains("fall_back"), "a slip is found")


func test_a_person_can_enter() -> void:
	var p := play({"groups": {"us": {"side": "west", "units": ["rifles"], "at": "farm", "seat": "one", "people": ["ben"]}}, "events": {"e": {"when": {"enters": "hill", "who": "ben"}, "do": [{"order": "$it", "do": "hold", "place": "hill"}]}}})
	same(p.run(1).ran("e"), 0, "not there")
	p.f.places["ben hill"] = 1
	same(p.run(1).orders("order").map(func(m): return m.group), ["us"], "it is the group they are in")


func test_cost() -> void:
	var events := {}
	var groups := {}
	for i in 40: groups["g%d" % i] = {"side": "east", "units": ["rifles"], "at": "hill"}
	for i in 200: events["e%d" % i] = {"when": {"all": [{"enters": "hill", "who": "g%d" % (i % 40)}, {"men": "g%d" % (i % 40), "at_most": 4}]}, "do": []}
	var p := play({"events": events, "groups": groups})
	p.run(1)
	var from := Time.get_ticks_usec()
	for i in 600: p.e.tick(1.0 / 60)
	var ms := (Time.get_ticks_usec() - from) / 600000.0
	print("  200 events, 40 groups: %.3f ms in a tick" % ms)
	check(ms < 2.0, "too slow: %.3f ms" % ms)


# --- When events run, and when not

func ev(when: Dictionary, steps_: Array, more := {}) -> Dictionary:
	return {"when": when, "do": steps_}.merged(more)


# At 30 or 120 looks a second, a time is sometimes met a thousandth of a second late, just after the event was woken for it.
func test_no_time_is_slept_through() -> void:
	var events := {}
	for t in range(5, 600, 5): events["t%d" % t] = ev({"after": "%d:%02d" % [t / 60, t % 60]}, [])
	events["rests"] = ev({"after": "0:01"}, [], {"repeat": {"rest": "1:40"}})
	events["stays"] = ev({"alive": "us"}, [], {"stays_true": "3:20"})
	for hz in [30.0, 75.0, 240.0]:
		var p := play({"events": events})
		for i in roundi(610 * hz): p.e.tick(1.0 / hz)
		same(p.e.report().never_ran, [], "every time is met with %d ticks a second" % hz)
		same(p.ran("rests"), 7, "and every rest")
	var alone := play({"events": {"a": ev({"after": "4:15"}, [])}})
	for i in 260 * 120: alone.e.tick(1.0 / 120)
	same(alone.ran("a"), 1, "also with one event alone")


## Every condition about the battle: [condition, what makes it true, what makes it untrue again].
func turns(p: Play) -> Array:
	var f = p.f
	var fact := func(key: String, value) -> void: f.known[key] = value
	var said := func(m: String) -> void: p.e.hear({"m": m, "id": p.orders("order").back().id, "why": "stuck"})
	var again := func() -> void: p.e._command("them", {"do": "hold", "place": "hill"})
	var seen_ := {"count": 3, "by": "us", "seen": "them", "at": [1, 2]}
	return [
		[{"enters": "hill", "who": "us"}, func(): f.places["us hill"] = 1, func(): f.places["us hill"] = 0],
		[{"enters": "hill", "who": "us", "share": "half"}, func(): f.places["us hill"] = 5, func(): f.places["us hill"] = 4],
		[{"enters": "hill", "who": "us", "share": "all"}, func(): f.places["us hill"] = 10, func(): f.places["us hill"] = 9],
		[{"enters": "hill", "who": "west", "at_least": 4}, func(): f.places["west hill"] = 4, func(): f.places["west hill"] = 3],
		[{"enters": "hill", "who": "ben"}, func(): f.places["ben hill"] = 1, func(): f.places["ben hill"] = 0],
		[{"enters": "hill", "who": "ours", "at_least": 4}, func(): f.places.merge({"us hill": 2, "more hill": 2}, true), func(): f.places["us hill"] = 1],
		[{"holds": "hill", "side": "west"}, func(): f.places["west hill"] = 1, func(): f.places["east hill"] = 1],
		[{"gone": "us"}, func(): f.men("us", 0), func(): f.men("us", 1)],
		[{"gone": "ours"}, func(): f.men("us", 0); f.men("more", 0), func(): f.men("more", 1)],
		[{"half": "us"}, func(): f.men("us", 5), func(): f.men("us", 6)],
		[{"not": {"alive": "us"}}, func(): f.men("us", 0), func(): f.men("us", 1)],
		[{"men": "us", "at_most": 3}, func(): f.men("us", 3), func(): f.men("us", 4)],
		[{"men": "ours", "at_most": 3}, func(): f.men("us", 0); f.men("more", 3), func(): f.men("us", 1)],
		[{"vehicles": "us", "at_least": 1}, func(): f.groups["us"] = {"men": 4, "vehicles": 1, "men_at_start": 4, "vehicles_at_start": 1}, func(): f.men("us", 4)],
		[{"arrived": "them"}, func(): said.call("done"), again],
		[{"gave_up": "them"}, func(): said.call("failed"), again],
		[{"dead": "ben"}, func(): f.people["ben"] = "dead", func(): f.people["ben"] = "well"],
		[{"wounded": "ben"}, func(): f.people["ben"] = "wounded", func(): f.people["ben"] = "well"],
		[{"notices": "us"}, func(): fact.call("notices us - seen any", seen_), func(): fact.call("notices us - seen any", {"count": 0})],
		[{"notices": "west", "what": "them", "how": "heard", "at_least": 3, "kind": "men"}, func(): fact.call("notices west them heard men", seen_), func(): fact.call("notices west them heard men", seen_.merged({"count": 2}, true))],
		[{"shot_at": "us"}, func(): fact.call("shot_at us", true), func(): fact.call("shot_at us", false)],
		[{"hears": "us", "sound": "bang"}, func(): fact.call("hears us bang", true), func(): fact.call("hears us bang", false)],
		[{"hears": "west"}, func(): fact.call("hears more -", true), func(): fact.call("hears more -", false)],
		[{"low_ammo": "us"}, func(): fact.call("low_ammo us", true), func(): fact.call("low_ammo us", false)],
		[{"low_ammo": "west"}, func(): fact.call("low_ammo more", true), func(): fact.call("low_ammo more", false)],
		[{"shot_at": "west"}, func(): fact.call("shot_at more", true), func(): fact.call("shot_at more", false)],
		[{"captured": "us"}, func(): fact.call("captured us", true), func(): fact.call("captured us", false)],
		[{"ruined": "hill"}, func(): fact.call("ruined hill", true), func(): fact.call("ruined hill", false)],
		[{"captured": "ben"}, func(): fact.call("captured ben", true), func(): fact.call("captured ben", false)],
		[{"value": "alarm"}, func(): p.e._set_value("alarm", true), func(): p.e._set_value("alarm", false)],
		[{"value": "n", "at_least": 2, "at_most": 2}, func(): p.e._set_value("n", 2), func(): p.e._set_value("n", 3)],
		[{"is": "=men(\"us\") < men_at_start(\"us\") / 2 and n == 0"}, func(): f.men("us", 4), func(): f.men("us", 5)],
		[{"is": "=notices(\"us\") > 2"}, func(): fact.call("notices us - seen any", seen_), func(): fact.call("notices us - seen any", {"count": 2})],
		[{"started": "g"}, func(): p.e._open("g"), null], [{"done": "g"}, func(): p.e._close("g", "done"), null], [{"failed": "g"}, func(): p.e._close("g", "failed"), null],
		[{"said": "t"}, func(): p.e._say("t"), null], [{"warned": "them"}, func(): p.e._order_is_over(str(p.e._order({"m": "warn", "group": "them"})), {"m": "done"}), null],
		[{"vacant": "p"}, func(): f.people["cat"] = "dead", null], [{"not": {"held": "p", "by": "cat"}}, func(): f.people["cat"] = "dead", null],
	]


func test_every_condition_is_noticed() -> void:
	var asked := {}
	var many := {"lists": {"ours": ["us", "more"]}, "goals": {"g": {"do": "story", "waits": true, "text": "g"}}, "talks": {"t": {"lines": []}}, "places": {"farm": {"at": [500, 0], "radius": 50}},
		"groups": {"them": {"side": "east", "units": ["rifles"], "at": "hill", "people": ["cat"], "order": {"do": "hold", "place": "hill"}}}, "posts": {"p": {"side": "east", "held_by": ["cat"]}}}
	for i in turns(play(many, {}, true)).size():
		var bare: Dictionary = turns(play(many, {}, true))[i][0]
		var what := JSON.stringify(bare)
		for word in words.conditions:
			if what.contains("\"%s\":" % word): asked[word] = true
		var events := {"e": ev(bare, [], {"repeat": {"rest": "0:01"}}), "turned": ev({"not": bare}, [], {"repeat": {"rest": "0:01"}}), "held": ev(bare, [], {"stays_true": "0:03"}),
			"waits": ev({"after": "0:00"}, [{"wait_until": bare}, {"card": "true"}, {"wait_until": {"not": bare}}, {"card": "untrue"}]),
			"asks": ev({"after": "0:02"}, [{"if": bare, "then": [{"card": "too early"}]}, {"expect": bare, "within": "0:04"}, {"while": {"not": bare}, "do": []}, {"card": "left"}])}
		var p := play(many.merged({"events": events}), {"test": true}, true)
		p.answer_orders = false
		p.f.spots = {"them": [0, 0]}
		var turn: Array = turns(p)[i]
		p.run(3)
		same([p.ran("e"), p.ran("turned") > 1, p.ran("held"), marks(p)], [0, true, 0, []], what + " isn't true yet")
		turn[1].call()
		p.f.tell()
		p.run(0.5)
		var before := p.ran("turned")
		check(p.ran("e") == 1 and marks(p).has("true"), what + " runs its event within half a second")
		p.run(2)
		check(p.ran("e") > 1 and p.ran("turned") == before and p.ran("held") == 0 and marks(p).has("left"), what + " goes on being true: %s" % str(marks(p)))
		if turn[2] != null:
			turn[2].call()
			p.f.tell()
			p.run(0.5)
			before = p.ran("e")
			p.run(3)
			check(p.ran("e") == before and p.ran("held") == 0 and marks(p).has("untrue"), what + " ends")
		else:
			p.run(3)
			same(p.ran("held"), 1, what + " stays true")
		same(p.e.report().expected.map(func(x): return x.result), ["passed"], what + " is what the test expected")
	var others: Array = words.conditions.keys().filter(func(w): return not asked.has(w) and not words.conditions[w].get("soon", false))
	others.sort()
	same(others, ["after", "all", "any", "called", "chance", "played", "players", "ran_out"], "the rest have tests of their own")


# What is only asked with a blank or a result has to be told to the game layer before the battle, too.
func test_blanks_can_be_asked_about() -> void:
	var own_ := {"tells": {"blanks": {"who": "group"}, "do": [{"if": {"notices": "$who"}, "then": [{"card": "sees"}]}, {"if": {"shot_at": "$who"}, "then": [{"card": "shot"}]}, {"if": {"captured": "$who"}, "then": [{"card": "captured"}]}, {"if": {"is": "=notices(who, \"them\") > 1"}, "then": [{"card": "sum"}]}]},
		"through": {"blanks": {"whom": "group"}, "do": [{"use": "tells", "who": "$whom"}]}}
	var known := {"notices us - seen any": {"count": 2, "by": "us", "seen": "them", "at": [1, 1]}, "notices us them seen any": {"count": 2, "by": "us", "seen": "them", "at": [1, 1]}, "shot_at us": true, "captured us": true}
	for way in [[{"use": "tells", "who": "us"}], [{"use": "through", "whom": "us"}], [{"use": "tells", "who": "$it"}], [{"each": ["us"], "as": "g", "do": [{"use": "tells", "who": "$g"}]}],
			[{"each": {"list": "ours"}, "as": "g", "do": [{"use": "tells", "who": "$g"}]}], [{"each": {"of": "west"}, "as": "g", "do": [{"use": "tells", "who": "$g"}]}], [{"nearest": ["us"], "to": "hill", "as": "g"}, {"let": "h", "to": "$g"}, {"use": "through", "whom": "$h"}]]:
		var p := play({"lists": {"ours": ["us", "more"]}, "own_steps": own_, "events": {"e": ev({"all": [{"after": "0:01"}, {"alive": "us"}]}, way)}}, {}, true)
		p.f.known = known
		same(marks(p.run(2)), ["sees", "shot", "captured", "sum"], str(way))
	var p := play({"own_steps": own_, "events": {"e": ev({"notices": "them", "what": "us"}, [{"use": "tells", "who": "$seen"}, {"wait_until": {"not": {"shot_at": "$seen"}}}, {"card": "over"}])}}, {}, true)
	p.f.known = known.merged({"notices them us seen any": {"count": 1, "by": "them", "seen": "us", "at": [1, 1]}})
	p.run(3).f.known["shot_at us"] = false
	p.f.tell()
	same(marks(p.run(1)), ["sees", "shot", "captured", "sum", "over"], "$seen")


func test_the_ready_made_steps_notice() -> void:
	var ready: Dictionary = words.ready.own_steps
	for sees in [false, true]:
		var p := play({"own_steps": {"look": ready.take_a_look}, "events": {"e": ev({"after": "0:01"}, [{"order": "them", "do": "hold", "place": "hill"}, {"use": "look", "who": "them", "at": "farm"}])}}, {}, true)
		if sees: p.f.known["notices them - heard any"] = {"count": 1, "by": "them", "seen": "us", "at": [1, 1]}
		same(p.run(3).orders("order").map(func(m): return m.do), ["hold", "search"] if sees else ["hold", "search", "hold"], "they go back only if they find nobody")
	var p := play({"own_steps": {"counter": ready.counter_attack}, "events": {"e": ev({"after": "0:01"}, [{"use": "counter", "first": "them", "second": "more", "at": "farm"}])}}, {}, true)
	p.f.known["shot_at them"] = true
	p.f.spots = {"farm": [0, 0], "them": [5, 0], "more": [90, 0]}
	same(p.run(3).orders("order").map(func(m): return m.group), ["more", "more"], "not the one under fire")


func test_nobody_is_no_mistake() -> void:
	var none := {"nearest": ["them"], "to": "hill", "at_least": 50, "as": "h"}
	var asks := []
	for word in ["alive", "gone", "half", "arrived", "gave_up", "warned", "notices", "shot_at", "low_ammo", "captured", "hears"]:
		asks.append({"if": {word: "$h"}, "then": [{"card": word}]})
	asks.append({"if": {"men": "$h", "at_most": 3}, "then": [{"card": "men"}]})
	asks.append({"if": {"enters": "hill", "who": "$h"}, "then": [{"card": "enters"}]})
	var p := play({"events": {"e": ev({"after": "0:01"}, [none] + asks + [{"wait_until": {"alive": "$h"}, "give_up": "0:01"}, {"card": "on"}]), "it": ev({"after": "0:05"}, [{"if": {"alive": "$it"}, "then": [{"card": "it"}], "else": [{"card": "no it"}]}])}}, {}, true)
	same(marks(p.run(7)), ["on", "no it"], "a result without a group, and an event that no group set off")


func test_nothing_runs_after_a_stop() -> void:
	var do := []
	for i in 6: do.append_array([{"repeat": [{"wait_until": {"value": "alarm"}, "meanwhile": true}], "times": 60}, {"wait": "0:01"}])
	var p := play({"events": {"a": ev({"after": "0:01"}, do), "b": ev({"after": "0:01"}, [{"wait": "0:07"}, {"card": "b"}])}})
	p.run(4)
	same([p.shown("trouble").size(), p.e._m.runs.size()], [0, 182], "so far it goes well")
	p.run(5)
	same([p.shown("trouble").size(), p.e._m.runs.size(), marks(p)], [1, 0, []], "said once, and nothing is left under way")


func test_nothing_is_ordered_after_the_end() -> void:
	var p := play({"ends_by": "goals", "goals": {"g": {"do": "story", "text": "g"}}, "posts": {"p": {"side": "east", "held_by": ["ben"], "leads": ["them"], "while_vacant": "hold"}},
		"groups": {"them": {"side": "east", "units": ["rifles"], "at": "hill", "owner": "ai", "people": ["ben"]}}, "events": {"e": ev({"after": "0:02"}, [{"finish": "g"}])}}, {}, true)
	p.f.spots = {"them": [1, 1]}
	while p.e._m.verdict == null: p.run(0.05)
	p.run(0.8)
	p.f.people["ben"] = "dead"
	p.f.tell()
	same(p.run(1).game.back().m, "end", "the last order there is")


func test_removed_on_the_way() -> void:
	var p := play({"events": {"e": ev({"after": "0:01"}, [{"send": "late", "meanwhile": true}, {"remove": "late"}]), "there": ev({"alive": "late"}, [])}})
	p.run(2)
	same([p.orders("remove").size(), p.e._m.groups.late["is"], p.ran("there")], [1, "removed", 0], "it doesn't come after all")


func test_what_really_set_it_off() -> void:
	var without := 0
	for i in 40:
		var p := play({"events": {"e": ev({"any": [{"all": [{"chance": 50}, {"alive": "us"}]}, {"all": [{"after": "0:02"}, {"alive": "them"}]}]}, [{"order": "$it", "do": "stop"}])}}, {"seed": i})
		p.run(3)
		var early: bool = p.when("e")[0] < 2
		if p.orders("order").map(func(m): return m.group) != ["us" if early else "them"]: without += 1
	same(without, 0, "the dice aren't thrown again to find out who it was")
	var p := play({"events": {"e": ev({"any": [{"all": [{"notices": "us"}, {"value": "alarm"}]}, {"half": "them"}]}, [{"order": "$it", "do": "stop"}, {"look": "$seen_at"}])}}, {}, true)
	p.f.known["notices us - seen any"] = {"count": 1, "by": "us", "seen": "late", "at": [1, 1]}
	p.f.men("them", 3)
	p.run(1)
	same([p.orders("order").map(func(m): return m.group), p.shown("look").size()], [["them"], 0], "not somebody from the half that isn't true")


func test_goals_do_what_the_list_says() -> void:
	var p := play({"ends_by": "goals", "goals": {"g": {"do": "survive", "for": "0:20", "text": "g"}}})
	p.run(15)
	p.f.men("us", 0)
	p.f.men("more", 0)
	same(p.run(30).e.report().result, "lost", "nobody survived")
	p = play({"goals": {"g": {"do": "hold", "place": "hill", "for": "5:00", "text": "g"}}})
	for i in 4:
		p.f.places = {"west hill": 3}
		p.run(5)
		p.f.places = {"east hill": 3}
		p.run(12)
	same(p.e.report().goals.g, "open", "taken back in time, again and again")
	same(p.run(20).e.report().goals.g, "failed", "30 seconds without a break")


func test_the_scenario_stays_as_it_was() -> void:
	var o := opened(LOOKOUT)
	var s: Dictionary = o[0].for_play("lookout")
	var before := JSON.stringify(s)
	var ends := []
	for i in 2:
		var report: Dictionary = load(HOME + "story/dry_run.gd").new().play(load(HOME + "story/engine.gd").new(), s, {"scenario": "lookout", "minutes": 10, "seed": 3}, words, o[0].words)
		ends.append(JSON.stringify(report.told))
	same(JSON.stringify(s), before, "a battle changes nothing in it")
	same(ends[0], ends[1], "so again is the same again")


func test_the_checker_warns_of_a_stop() -> void:
	var o := opened(LOOKOUT)
	var quick := {"card": "x"}
	for x in [[[{"repeat": [quick, quick, quick, quick], "times": 100}], true], [[{"repeat": [quick, quick, quick], "times": 100}], false], [[{"repeat": [quick, quick, quick, quick, {"wait": "0:01"}], "times": 100}], false],
			[[{"repeat": [{"repeat": [quick], "times": 50}], "times": 50}], true], [[{"repeat": [quick, quick, quick, quick, {"break": true}], "times": 100}], false]]:
		o[0].scenarios.lookout.events.taken["do"] = x[0]
		o[0].found.clear()
		o[1].check()
		var warned := str(o[0].found).contains("in one moment")
		same(warned, x[1], "a warning for %s" % str(x[0]).left(80))
		if not x[0][0].repeat.has({"break": true}):
			same(play({"events": {"e": ev({"after": "0:01"}, x[0])}}).run(2).e.report().stopped != "", x[1], "and the engine agrees")


func test_a_talk_handed_to_an_own_step_is_heard() -> void:
	for x in [[[{"talk": "$what"}], false], [[{"if": {"alive": "us"}, "then": [{"talk": "$what"}]}], false], [[{"card": "x"}], true]]:
		var o := opened(LOOKOUT)
		var s: Dictionary = o[0].scenarios.lookout
		s.get_or_add("talks", {})["handed"] = {"kind": "story", "lines": [{"who": s.talks.values()[0].lines[0].who, "say": "x"}]}
		s.get_or_add("own_steps", {})["says"] = {"blanks": {"what": "talk"}, "do": x[0]}
		s.events.taken["do"].append({"use": "says", "what": "handed"})
		o[1].check()
		same(o[0].found.any(func(f): return str(f).contains("talks.handed") and str(f).contains("starts this talk")), x[1], "with %s" % str(x[0]))


func test_a_repeating_event_waits_for_its_last_run() -> void:
	var p := play({"events": {
		"long": ev({"alive": "us"}, [{"wait": "0:05"}], {"repeat": {"rest": "0:01"}}),
		"short": ev({"alive": "us"}, [{"wait": "0:01"}], {"repeat": {"rest": "0:05"}}),
		"beside": ev({"alive": "us"}, [{"wait": "0:05", "meanwhile": true}, {"card": "x"}], {"repeat": {"rest": "0:01"}}),
		"most": ev({"alive": "us"}, [{"wait": "0:05"}], {"repeat": {"rest": "0:01", "most": 2}})}})
	p.run(16)
	same(["long", "short", "beside", "most"].map(func(n): return p.ran(n)), [4, 4, 4, 2], "the longer of the two counts")
	p.run(2)
	same(p.e.why_not("long").why, "Its last run isn't through yet.", "and it says why")
	p.run(600)
	same([p.e.report().stopped, p.e._m.runs.size() < 5], ["", true], "nothing piles up")
	var stuck := {"events": {"e": ev({"alive": "us"}, [{"wait_until": {"value": "alarm"}}, {"card": "x"}], {"repeat": {"rest": "0:01"}})}}
	p = play(stuck)
	p.run(130)
	var said := func() -> int: return p.e.what_happened().filter(func(x): return x.text.contains("still waits after a minute")).size()
	same([p.ran("e"), said.call()], [1, 1], "a run that is stuck is told once")
	var saved: String = JSON.stringify(p.e.save())
	p = play(stuck)
	p.e.load_state(JSON.parse_string(saved))
	p.run(5)
	same([p.ran("e"), said.call()], [1, 1], "also after loading")
	p.e._set_value("alarm", true)
	p.run(1)
	check(p.ran("e") > 1, "it goes on once that is over")


func test_the_checker_warns_of_enemies_after_the_end() -> void:
	var o := opened(LOOKOUT)
	var s: Dictionary = o[0].scenarios.lookout
	var more := {"do": "hold", "place": s.places.keys()[0], "for": "1:00", "text": "Hold it"}
	var sends := [{"send": "reserve"}]
	for x in [[{"done": "take_riker"}, sends, {}, true, "with the last goal"], [{"all": [{"done": "take_riker"}, {"gone": "guard"}]}, sends, {}, true, "with it and more"],
			[{"done": "take_riker"}, sends, {"h": more.merged({"after": "take_riker"})}, false, "another goal comes after it"], [{"done": "take_riker"}, sends, {"h": more}, false, "nobody knows which is last"],
			[{"done": "take_riker"}, sends, {"h": more.merged({"after": "take_riker", "optional": true})}, true, "an extra goal doesn't hold it up"],
			[{"done": "take_riker"}, [{"card": "x"}], {}, false, "nobody comes"], [{"notices": "guard"}, sends, {}, false, "another cause"], [{"any": [{"done": "take_riker"}, {"gone": "guard"}]}, sends, {}, false, "it may come earlier"]]:
		s.events["late"] = {"when": x[0], "do": x[1]}
		s.goals = {"take_riker": s.goals.take_riker}.merged(x[2])
		o[0].found.clear()
		o[1].check()
		same(str(o[0].found).contains("comes too late"), x[3], x[4])
	s["ends_by"] = "events"
	s.events.late = {"when": {"done": "take_riker"}, "do": sends}
	s.goals = {"take_riker": s.goals.take_riker}
	o[0].found.clear()
	o[1].check()
	same(str(o[0].found).contains("comes too late"), false, "events end it")


func test_the_checker_warns_of_a_wait_without_end() -> void:
	var o := opened(LOOKOUT)
	var wait := {"wait_until": {"alive": "guard"}}
	o[0].scenarios.lookout["own_steps"] = {"holds_up": {"do": [wait]}}
	for x in [[[wait], {"rest": "0:10"}, true], [[wait.merged({"give_up": "0:10"})], {"rest": "0:10"}, false], [[wait], {"rest": "0:10", "most": 1}, false], [[wait], null, false],
			[[{"if": {"alive": "guard"}, "then": [{"use": "holds_up"}]}], {"rest": "0:10", "most": 3}, true]]:
		var e: Dictionary = o[0].scenarios.lookout.events.taken
		e["do"] = x[0]
		e.erase("repeat")
		if x[1] != null: e["repeat"] = x[1]
		o[0].found.clear()
		o[1].check()
		same(str(o[0].found).contains("only when its steps are through"), x[2], "a warning for %s, %s" % [str(x[0]), str(x[1])])


func test_the_checker_warns_of_answers_nobody_hears() -> void:
	var o := opened(LOOKOUT)
	var s: Dictionary = o[0].scenarios.lookout
	s.values["said_yes"] = {"type": "switch", "start": false}
	s.talks["asks"] = {"kind": "story", "lines": [], "then_ask": {"text": "Go?", "within": "0:20", "choices": [{"say": "Yes", "set": {"said_yes": true}}, {"say": "No", "otherwise": true}]}}
	for x in [[[{"talk": "asks"}], true], [[{"talk": "asks"}, {"if": {"value": "said_yes"}, "then": [{"wait": "0:01"}]}], false], [[{"talk": "asks"}, {"if": {"is": "=not said_yes"}, "then": [{"wait": "0:01"}]}], false],
			[[{"talk": "asks"}, {"set": "said_yes", "to": false}], true]]:
		s.events["asks"] = {"when": {"after": "0:05"}, "do": x[0]}
		o[0].found.clear()
		o[1].check()
		same(str(o[0].found).contains("Nothing asks what was answered"), x[1], "answers in %s" % [x[0]])


func test_the_checker_warns_of_a_hidden_deadline() -> void:
	var o := opened(LOOKOUT)
	var s: Dictionary = o[0].scenarios.lookout
	s.values["left"] = {"type": "number", "start": 0}
	var late := {"when": {"after": "6:00"}, "do": [{"end": "lost"}]}
	for x in [[{"late": late}, true], [{"late": {"when": {"after": "0:30"}, "do": [{"end": "lost"}]}}, false], [{"late": {"when": {"after": "6:00"}, "do": [{"end": "won"}]}}, false],
			[{"late": late, "clock": {"when": {"after": "0:00"}, "do": [{"countdown": "left", "for": "6:00"}, {"show": "left", "text": "Left", "like": "time"}]}}, false],
			[{"late": late, "warns": {"when": {"after": "4:00"}, "do": [{"card": "Hurry."}]}}, false], [{"late": late, "warns": {"when": {"after": "0:10"}, "do": [{"card": "Hurry."}]}}, true]]:
		for n in ["late", "clock", "warns"]:
			s.events.erase(n)
		s.events.merge(x[0].duplicate(true))
		o[0].found.clear()
		o[1].check()
		same(str(o[0].found).contains("The players lose here because"), x[1], "a deadline in %s" % [x[0]])


func test_the_checker_reads_the_names_of_towns() -> void:
	var o := opened(LOOKOUT)
	var texts: Dictionary = o[0].texts[o[0].language]
	texts["place.mill"] = "Mill"
	var town := {"kind": "town", "at": [0, 0], "radius": 50, "name": "@place.mill", "seed": 1}
	o[0].scenarios.lookout.map["country"] = {"towns": {"mill": town}}
	o[0].found.clear()
	o[1].check()
	same(o[0].found.any(func(f): return f.get("spot", f.get("where", "")) == "place.mill"), false, "a town's name counts as used")
	town.name = "@place.nowhere"
	o[0].found.clear()
	o[1].check()
	same(o[0].found.any(func(f): return f.level == "error" and f.get("spot", f.get("where", "")) == "map.country.towns.mill.name"), true, "a town's name that no text has")
	for strange in [[], 7, "x", {"mill": 3}, {"mill": {"name": 4}}]:
		o[0].scenarios.lookout.map.country = {"towns": strange}
		o[1].check()


func test_countdowns() -> void:
	var values := {"left": {"type": "number", "start": 0}, "other": {"type": "number", "start": 2}}
	var p := play({"values": values, "events": {
		"go": ev({"after": "0:01"}, [{"countdown": "left", "for": "0:05"}, {"card": "at once"}]),
		"over": ev({"ran_out": "left"}, [{"card": "over"}]),
		"early": ev({"value": "left", "at_most": 2}, [])}})
	p.run(3)
	same([p.ran("go"), p.ran("over"), p.e.what_happened().any(func(x): return x.text.contains("has run out"))], [1, 0, false], "0 at the start isn't the end of a countdown")
	check(p.e._value("left") in [3, 4], "it falls by one a second: %s" % p.e._value("left"))
	p.e._step_add({}, {"add": "left", "by": 3})
	p.run(3.2)
	same(p.ran("over"), 0, "time can be added")
	var saved: String = JSON.stringify(p.e.save())
	p.e.load_state(JSON.parse_string(saved))
	p.run(3.5)
	same([p.ran("over"), p.e._value("left")], [1, 0], "it runs out once, also after loading")
	p.run(3)
	same(int(p.e._value("left")), 0, "and stays at 0")
	p.e._step_countdown({}, {"countdown": "left", "on": true})
	same(p.e._m.falling, {}, "going on doesn't bring it back")
	p.e._step_countdown({}, {"countdown": "left", "for": "0:03"})
	same(p.e._m.ran_out, {}, "another one begins anew")
	p.e._step_countdown({}, {"countdown": "left", "on": false})
	p.run(5)
	same(int(p.e._value("left")), 3, "it stands still")
	p.e._step_countdown({}, {"countdown": "left", "on": true})
	p.run(3.3)
	same(p.e._m.ran_out, {"left": true}, "and goes on")
	p.e._step_countdown({}, {"countdown": "other", "for": "0:00"})
	check(p.e._m.ran_out.has("other") and p.e._m.falling.is_empty(), "a countdown from 0 is over at once")


func test_numbers_on_the_screen() -> void:
	var p := play({"values": {"left": {"type": "number", "start": 90}, "waves": {"type": "number", "start": 1}, "who": {"type": "word", "words": ["ann", "ben"], "start": "ann"}},
		"goals": {"g": {"do": "story", "text": "Wave {waves}"}},
		"events": {"go": ev({"after": "0:01"}, [{"show": "left", "text": "Time", "like": "time"}, {"show": "waves", "text": "By {who}", "of": 5, "to": "west"}, {"card": "{waves} {left:time} {none}"}]),
			"more": ev({"after": "0:03"}, [{"add": "waves", "by": 1}]), "gone": ev({"after": "0:05"}, [{"hide": "waves"}, {"hide": "waves"}])}})
	var told := func(m: String) -> Array: return p.screens.filter(func(x): return x.m == m)
	p.run(2.5)
	var first: Array = told.call("counter")
	same(first.map(func(x): return [x.counter, x.have, x.get("need"), x.unit, x.state, x.to, x.get("with")]), [["left", 90, null, "seconds", "open", p.e._everybody(), null], ["waves", 1, 5, "count", "open", "west", {"who": "ann"}]], "both are told once, with what their text needs")
	same(told.call("card")[0].get("with"), {"waves": 1, "left": 90}, "a card brings its values, but none that don't exist")
	same(p.e.filled(told.call("card")[0].text, told.call("card")[0]["with"]), "1 1:30 {none}", "and they fill it in")
	same(p.e.filled("{n:time} {n} {h}", {"n": 65.0, "h": 2.5}), "1:05 65 2.5", "whole numbers have no decimals")
	same(p.e.picture().filter(func(x): return x.m == "counter").size(), 2, "someone who comes later gets them too")
	p.run(1.5)
	same([told.call("counter").size(), told.call("counter")[-1].have], [3, 2], "a change is told, and only that")
	same(told.call("goal").map(func(x): return x.get("with")), [{"waves": 1}, {"waves": 2}], "so is a goal with the value in its text")
	p.run(2)
	same(told.call("counter").slice(3).map(func(x): return [x.counter, x.state]), [["waves", "gone"]], "hiding it is told once")
	var back: Dictionary = load(HOME + "online/story.gd").clean(told.call("counter")[1])
	same([back.have, back.need, back["with"], back.state], [1, 5, {"who": "ann"}, "open"], "it arrives with the others")
	same(load(HOME + "online/story.gd").clean({"m": "card", "text": "x", "with": {"a": [1]}}).has("with"), false, "but nothing else does")


func test_a_mission_lives_while_a_countdown_runs() -> void:
	var late := {"late": {"side": "west", "units": ["rifles"], "at": "farm", "waits": true, "seat": "one"}}
	for x in [[[{"countdown": "left", "for": "0:40"}], ""], [[], "lost"]]:
		var p := play({"groups": late, "values": {"left": {"type": "number", "start": 0}}, "events": {"go": ev({"after": "0:01"}, x[0]), "come": ev({"ran_out": "left"}, [{"send": "late"}])}})
		p.run(2)
		for n in ["us", "more"]: p.f.men(n, 0)
		p.run(20)
		same(p.e.report().result, x[1], "help may still come")


func test_mistakes_about_countdowns() -> void:
	for x in [["do", [{"countdown": "on", "for": "1:00"}], "isn't a number"], ["do", [{"show": "on", "text": "x"}], "isn't a number"], ["do", [{"countdown": "nothing", "for": "1:00"}], "no value called \"nothing\""],
			["do", [{"countdown": "left"}], "\"for\""], ["do", [{"countdown": "left", "for": "9:00"}], "can't hold"], ["do", [{"countdown": "left", "for": "0:50"}, {"show": "left", "text": "{left:time} {left}", "of": 50}], ""],
			["do", [{"card": "{nothing}"}], "There is no value called \"nothing\""], ["do", [{"card": "{on}"}], "is a switch"], ["when", {"ran_out": "left"}, "ever lets"]]:
		var o := opened(LOOKOUT)
		var mission: Dictionary = o[0].scenarios.lookout
		mission["values"].merge({"on": {"type": "switch", "start": false}, "left": {"type": "number", "start": 0, "least": 0, "most": 60}})
		mission.events.taken[x[0]] = x[1]
		o[0].found.clear()
		o[1].check()
		var said: String = "\n".join(o[0].found.map(func(f): return f.text))
		check(said.contains(x[2]) if x[2] != "" else not said.contains("left"), "%s: %s" % [x, said.left(500)])
	var o := opened(LOOKOUT)
	o[0].scenarios.lookout["title"] = "The {known}"
	o[0].found.clear()
	o[1].check()
	check(str(o[0].found).contains("only filled in during the battle"), "not in the name of the mission")


func test_calls() -> void:
	var p := play({"values": {"n": {"type": "number", "start": 5}}, "events": {
		"smoke": ev({"all": [{"called": "Smoke {n}"}, {"alive": "us"}]}, [{"card": "smoke"}, {"wait": "0:08"}], {"repeat": {"rest": "0:05", "most": 2}}),
		"once": ev({"any": [{"called": "Help", "to": "west"}, {"after": "9:00"}]}, [{"card": "help"}]),
		"later": ev({"called": "Later"}, [], {"off": true}),
		"on": ev({"after": "0:30"}, [{"event": "later", "on": true}])}})
	var calls := func(n: String) -> Array: return p.screens.filter(func(m): return m.m == "call" and m.call == n)
	var states := func(n: String) -> Array: return calls.call(n).map(func(m): return m.state)
	var press := func(n: String, seat := "one") -> void: p.e.hear({"m": "call", "call": n, "seat": seat})
	p.run(2)
	same([p.ran("smoke"), states.call("smoke"), states.call("once"), states.call("later")], [0, ["ready"], ["ready"], []], "what there is to call for is told once")
	same([calls.call("smoke")[0].left, calls.call("smoke")[0]["with"], calls.call("once")[0].get("left"), calls.call("once")[0].to], [2, {"n": 5}, null, "west"], "with how often, and for whom")
	press.call("smoke", "nobody")
	press.call("nothing")
	p.e.hear({"m": "call", "call": ["smoke"], "seat": {}})
	press.call("later")
	p.run(1)
	same([p.ran("smoke"), p.ran("later")], [0, 0], "a stranger can't call, and nobody what isn't there")
	press.call("smoke")
	press.call("smoke")
	p.run(1)
	same([p.ran("smoke"), states.call("smoke"), calls.call("smoke")[-1].left], [1, ["ready", "rests"], 1], "a press runs it, once")
	press.call("smoke")
	p.run(6)
	same([p.ran("smoke"), states.call("smoke")], [1, ["ready", "rests", "busy"]], "it rests, and waits until its steps are through")
	var saved: String = JSON.stringify(p.e.save())
	p.e.load_state(JSON.parse_string(saved))
	p.run(3)
	same([p.ran("smoke"), states.call("smoke")[-1], states.call("smoke").size()], [1, "ready", 4], "then it is there again, also after loading")
	p.f.men("us", 0)
	p.run(1)
	press.call("smoke")
	p.run(1)
	same([p.ran("smoke"), states.call("smoke")[-1]], [1, "busy"], "not while the rest isn't true")
	p.f.men("us", 5)
	p.run(1)
	same(p.ran("smoke"), 1, "a press from before doesn't count later")
	press.call("smoke")
	press.call("once")
	p.run(1)
	same([p.ran("smoke"), states.call("smoke")[-1], p.ran("once"), states.call("once")[-1]], [2, "gone", 1, "gone"], "it goes when it is used up")
	p.run(20)
	same(states.call("later"), ["ready"], "and comes when its event is turned on")
	same(p.e.picture().filter(func(m): return m.m == "call").map(func(m): return m.call), ["later"], "someone who comes later sees it too")
	var x := load(HOME + "online/story.gd")
	same(x.clean(calls.call("smoke")[1]).keys().has("until"), true, "it arrives with the others")


func test_mistakes_about_calls() -> void:
	var yes := {"called": "Help"}
	for x in [[yes, [], ""], [{"all": [yes, {"alive": "guard"}]}, [], ""], [{"any": [yes, {"after": "1:00"}]}, [], ""], [{"not": yes}, [], "inside of"], [{"all": [{"not": {"any": [yes]}}]}, [], "inside of"], [{"all": [yes, yes]}, [], "only one call"],
			[{"after": "0:01"}, [{"wait_until": yes}], "only stands in"], [{"after": "0:01"}, [{"if": yes, "then": []}], "only stands in"], [{"called": "Help", "to": "nobody"}, [], "nobody"]]:
		var o := opened(LOOKOUT)
		o[0].scenarios.lookout.events.taken.merge({"when": x[0], "do": x[1]}, true)
		o[0].found.clear()
		o[1].check()
		var said: String = "\n".join(o[0].found.filter(func(f): return f.level == "error").map(func(f): return f.text))
		check(said.contains(x[2]) if x[2] != "" else not said.contains("call"), "%s: %s" % [x, said.left(400)])
	var o := opened(LOOKOUT)
	o[0].scenarios.lookout.events.taken.merge({"when": yes, "stays_true": "0:05"}, true)
	for i in 6: o[0].scenarios.lookout.events["c%d" % i] = {"when": yes, "do": []}
	o[0].found.clear()
	o[1].check()
	var said: String = "\n".join(o[0].found.map(func(f): return f.text))
	check(said.contains("7 events wait for a call"), "too many")
	check(said.contains("\"stays_true\" doesn't fit"), "stays_true")


func test_a_call_in_a_dry_run() -> void:
	var o := opened(LOOKOUT)
	o[0].scenarios.lookout.events["help"] = {"when": {"called": "Help"}, "do": [{"card": "It comes"}]}
	o[1].check()
	var dry := load(HOME + "story/dry_run.gd")
	var plan := {"scenario": "lookout", "minutes": 2, "then": [{"at": "0:05", "call": "help"}]}
	same(dry.mistakes(plan, o[0].scenarios), [], "the line is known")
	same(dry.mistakes({"scenario": "lookout", "then": [{"at": "0:05", "call": "taken"}]}, o[0].scenarios).size(), 1, "but only for an event that waits for a call")
	var told := str(dry.new().play(load(HOME + "story/engine.gd").new(), o[0].for_play("lookout"), plan, words, o[0].words).told)
	check(told.contains("CALL  Help") and told.contains("the player calls: help") and told.contains("TITLE  It comes") and told.contains("help is gone"), "and the call is told: %s" % told.left(600))


func test_ammunition_and_help() -> void:
	var p := play({"events": {"e": ev({"low_ammo": "west"}, [{"resupply": "$it"}, {"revive": "ben"}, {"resupply": "west"}])}}, {}, true)
	p.run(2)
	same(p.ran("e"), 0, "nobody is short")
	p.f.known["low_ammo more"] = true
	p.f.tell()
	p.run(1)
	same(p.game.filter(func(m): return m.m in ["resupply", "revive"]).map(func(m): return [m.m, m.who]), [["resupply", "more"], ["revive", "ben"], ["resupply", "west"]], "the group that is short gets it")
	var o := opened(LOOKOUT)
	o[0].scenarios.lookout.events["short"] = {"when": {"low_ammo": "guard"}, "repeat": {"rest": "0:05"}, "do": [{"card": "short"}, {"resupply": "guard"}, {"revive": "guard"}]}
	o[1].check()
	var plan := {"scenario": "lookout", "minutes": 2, "then": [{"at": "0:05", "run_low": "guard"}, {"at": "0:30", "run_low": "guard"}]}
	var dry := load(HOME + "story/dry_run.gd")
	same(dry.mistakes(plan, o[0].scenarios), [], "a dry run knows the line")
	var told := str(dry.new().play(load(HOME + "story/engine.gd").new(), o[0].for_play("lookout"), plan, words, o[0].words).told)
	same([told.count("TITLE  short"), told.count("guard gets new ammunition")], [2, 2], "and plays it: %s" % told.left(900))


# --- Buildings

func test_buildings_come_down() -> void:
	var p := play({"places": {"depot": {"at": [400, 0], "radius": 20}}, "events": {
		"down": {"when": {"ruined": "depot"}, "do": [{"card": "down"}]}, "still": {"when": {"not": {"ruined": "depot"}}, "do": [{"card": "still"}]},
		"bring": {"when": {"after": "0:05"}, "do": [{"collapse": "depot"}, {"collapse": [7, 8]}]}}}, {}, true).run(6)
	check(p.f.list.any(func(x): return x.what == "ruined" and x.place == "depot"), "the game layer hears what to look at")
	same([p.ran("still"), p.ran("down")], [1, 0], "it stands")
	same(p.orders("collapse").map(func(m): return m.get("place", m.get("at"))), ["depot", [7, 8]], "a place or a point")
	p.f.known["ruined depot"] = true
	p.f.tell()
	p.run(1)
	same(p.ran("down"), 1, "it is down")
	var plain := play({"events": {"e": {"when": {"ruined": "hill"}, "do": []}}}).run(3)
	same(plain.ran("e"), 0, "a game layer that can't tell")


func test_buildings_in_a_dry_run() -> void:
	var s := base()
	s.places.merge({"depot": {"at": [400, 0], "radius": 20}, "yard": {"at": [430, 0], "radius": 60}, "far": {"at": [900, 0], "radius": 20}})
	s.events = {"d": {"when": {"ruined": "depot"}, "do": [{"collapse": "far"}, {"card": "depot"}]}, "f": {"when": {"ruined": "far"}, "do": [{"card": "far"}]},
		"y": {"when": {"ruined": "yard"}, "do": [{"card": "yard"}]}}
	var dry = load(HOME + "story/dry_run.gd")
	var report: Dictionary = dry.new().play(load(HOME + "story/engine.gd").new(), s, {"minutes": 1, "then": [{"at": "0:10", "ruin": "depot"}]}, words, func(x): return str(x))
	var said := "\n".join(report.told.map(func(x): return x.text))
	check(said.contains("the buildings at depot come down") and said.contains("the buildings at far come down"), "by the plan and by a step: " + said)
	check(said.contains("TITLE  depot") and said.contains("TITLE  far") and not said.contains("TITLE  yard"), "only what lies in it: " + said)
	var wrong: Array = dry.mistakes({"scenario": "x", "then": [{"at": "0:10", "ruin": "nowhere"}]}, {"x": s}, s.get("people", {}))
	check("".join(wrong).contains("no place called"), "a place that isn't there: %s" % [wrong])


# --- What other editors have, too: setting a group down somewhere at once, and laying mines

func test_setting_down_at_once() -> void:
	var p := play({"events": {
		"go": ev({"after": "0:01"}, [{"order": "us", "do": "move", "place": "hill"}]),
		"there": ev({"arrived": "us"}, [{"card": "there"}], {"repeat": {"rest": "0:01"}}),
		"put": ev({"after": "0:05"}, [{"put": "us", "at": "farm", "facing": 450}, {"put": "us", "at": [7, 8]}, {"put": "late", "at": "farm"}]),
		"back": ev({"after": "0:15"}, [{"resume": "us"}])}}, {}, true)
	p.run(4)
	check(p.ran("there") > 0, "they arrived")
	p.run(3)
	var ran: int = p.ran("there")
	same(p.orders("put").map(func(m): return [m.group, m.get("place", m.get("at")), m.get("facing")]), [["us", "farm", 90.0], ["us", [7, 8], null]], "a place or a point, and only who is on the field")
	check(p.e.what_happened().any(func(x): return x.event == "put" and x.text.contains("on the field")), "the maker reads why the other did nothing")
	p.run(5)
	same(p.ran("there"), ran, "where they had arrived they aren't any more")
	p.run(5)
	same(p.orders("order").map(func(m): return [m["do"], m.get("place")]), [["move", "hill"], ["move", "hill"]], "and `resume` leads back to what they did")
	# An order right behind it counts, although the answer to `put` comes later.
	p = play({"events": {"e": ev({"after": "0:01"}, [{"put": "us", "at": "farm"}, {"order": "us", "do": "hold", "place": "hill"}]), "there": ev({"arrived": "us"}, [])}}, {}, true)
	p.answer_orders = false
	p.run(2)
	var put: Dictionary = p.orders("put")[0]
	var order: Dictionary = p.orders("order")[0]
	p.e.hear({"m": "done", "id": order.id})
	p.e.hear({"m": "done", "id": put.id})
	p.run(1)
	same(p.ran("there"), 1, "the newer order was carried out")
	# Without room they stay where they are and go on with what they did.
	p = play({"events": {"a": ev({"after": "0:01"}, [{"order": "us", "do": "move", "place": "hill"}]), "b": ev({"after": "0:02"}, [{"put": "us", "at": "farm"}]), "there": ev({"arrived": "us"}, [])}}, {}, true)
	p.answer_orders = false
	p.run(3)
	p.e.hear({"m": "failed", "id": p.orders("put")[0].id, "why": "no_room"})
	p.e.hear({"m": "done", "id": p.orders("order")[0].id})
	p.run(1)
	same(p.ran("there"), 1, "no room: the old order goes on")


func test_laying_mines() -> void:
	var p := play({"events": {"e": ev({"after": "0:01"}, [{"lay_mines": "hill", "side": "east"}, {"lay_mines": [7, 8], "side": "west", "count": 500}])}}).run(2)
	same(p.orders("lay_mines").map(func(m): return [m.get("place", m.get("at")), m.side, m.count]), [["hill", "east", 12], [[7, 8], "west", 60]], "whose, where, and never too many")
	for wrong in [[{"lay_mines": "hill"}, "side"], [{"lay_mines": "hill", "side": "north"}, "north"], [{"lay_mines": "hil", "side": "east"}, "hil"], [{"lay_mines": "hill", "side": "east", "count": 61}, "60"], [{"put": "us"}, "at"], [{"put": "us", "at": "hil"}, "hil"], [{"put": "uss", "at": "hill"}, "uss"], [{"put": "us", "at": "hill", "facing": "north"}, "facing"]]:
		var o := opened(LOOKOUT)
		var s: Dictionary = o[0].scenarios.lookout
		var named: String = JSON.stringify(wrong[0]).replace("\"hill\"", JSON.stringify(s.places.keys()[0])).replace("\"us\"", JSON.stringify(s.groups.keys()[0])).replace("\"east\"", JSON.stringify(s.sides.keys()[1]))
		s.events["x"] = {"when": {"after": "0:01"}, "do": [JSON.parse_string(named)]}
		o[1].check()
		check(o[0].found.any(func(f): return f.level == "error" and (f.text + f.where).contains(wrong[1])), "%s: %s" % [wrong[0], o[0].found.map(func(f): return f.text)])


func test_both_in_a_dry_run() -> void:
	var s := base()
	s.places["depot"] = {"at": [400, 0], "radius": 20}
	s.events = {"e": {"when": {"after": "0:05"}, "do": [{"order": "us", "do": "move", "place": "hill"}, {"wait": "0:01"}, {"put": "us", "at": "depot"}, {"lay_mines": "depot", "side": "east", "count": 5}]},
		"in": {"when": {"enters": "depot", "who": "us"}, "do": [{"card": "in"}]}, "no": {"when": {"arrived": "us"}, "do": [{"card": "arrived"}]}}
	var report: Dictionary = load(HOME + "story/dry_run.gd").new().play(load(HOME + "story/engine.gd").new(), s, {"minutes": 10}, words, func(x): return str(x))
	var said := "\n".join(report.told.map(func(x): return x.text))
	check(said.contains("us stands at depot at once") and said.contains("5 mines of east lie at depot"), "both are told: " + said)
	check(said.contains("TITLE  in") and not said.contains("TITLE  arrived"), "they are there at once, and the walk is over: " + said)


func test_prisoners() -> void:
	for x in [[{"prisoner": true, "owner": "frozen"}, 0], [{"prisoner": true}, 1], [{"prisoner": true, "owner": "frozen", "units": ["truck"]}, 1], [{"prisoner": "yes", "owner": "frozen"}, 1]]:
		var o := opened(LOOKOUT)
		var s: Dictionary = o[0].scenarios.lookout
		s.groups["held"] = {"side": s.sides.keys()[0], "units": ["rifles:2"], "at": s.places.keys()[0]}.merged(x[0], true)
		o[1].check()
		same(o[0].found.filter(func(f): return f.where.ends_with("groups.held.prisoner")).size(), x[1], "%s: %s" % [x[0], o[0].found.map(func(f): return f.text)])
