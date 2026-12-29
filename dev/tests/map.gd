extends SceneTree
# Tests of everything about maps: data, edits with undo, checks, pieces, writing files. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/map.gd [-- a part of a test's name]
# Any script error counts as a failure. All maps in here are made up.

const HOME := "res://scenario_box/"

var words: Dictionary
var data                    # map_data.gd
var checker                 # map_check.gd
var bad := 0
var ran := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)                 # a part that can't be loaded stops this function, and then this counts
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	data = load(HOME + "format/map_data.gd").new()
	data.setup(words)
	data.relief = load(HOME + "format/relief.gd")
	data.fords = load(HOME + "format/fords.gd")
	checker = load(HOME + "format/map_check.gd").new()
	checker.setup(data)
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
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
	check(JSON.stringify(a, "", false) == JSON.stringify(b, "", false), "%s: %s, and should be %s" % [what, str(a), str(b)])


func near(a, b, what: String) -> void:
	check(a.distance_to(b) < 0.11 if a is Vector2 else absf(a - b) < 0.11, "%s: %s, and should be %s" % [what, str(a), str(b)])


# --- A made-up scenario and a made-up look at its map

func scenario() -> Dictionary:
	return {
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "story"}},
		"places": {"farm": {"at": [100, 100], "radius": 40}, "way": {"path": [[0, 0], [50, 50]]}},
		"map": {
			"code": "W2-1C4T-R1H1W1-F-ABC", "game": "0.1",
			"works": {
				"trench_1": {"kind": "trench", "side": "west", "points": [[-40, 0], [0, 0], [40, 0]]},
				"wire_1": {"kind": "wire", "side": "west", "points": [[-40, -30], [40, -30]], "something_new": 7},
				"nest": {"kind": "gun_nest", "side": "west", "at": [0, 8], "facing": 0}},
			"buildings": {
				"farmhouse": {"kind": "farm", "at": [100, 100], "size": [12, 8], "facing": 90, "floors": 1, "seed": 7}},
			"craters": {"hole": {"at": [60, 60], "radius": 3}}}}


func survey() -> Dictionary:
	return {
		"code": "W2-1C4T-R1H1W1-F-ABC", "game": "0.1", "half": 726.4,
		"country": {
			"towns": {"mill": {"kind": "town", "at": [300, 0], "radius": 64}, "ford": {"kind": "town", "at": [-300, 0], "radius": 64}},
			"roads": {"road_1": {"points": [[300, 0], [150, 0], [90, -90], [-90, -90], [-150, 0], [-300, 0.04]]}, "road_2": {"points": [[0, 500], [-70, 440], [-70, -90]]}, "road_3": {"points": [[300, 0], [300, -500]]}},
			"rivers": {"river_1": {"points": [[-800, 200], [800, 210]], "width": 20}},
			"woods": {"wood_1": {"outline": [[400, 400], [500, 400], [450, 500]], "density": 70}},
			"plateaus": {"hill": {"outline": [[-500, -500], [-300, -500], [-300, -300], [-500, -300]], "level": 1, "ramps": [{"at": [-300, -400], "width": 14}]}},
			"starts": {"south": {"at": [0, 500]}, "north": {"at": [300, -500]}}},
		"streets": [{"points": [[300, -40], [300, 40]], "width": 6}],
		"houses": [{"at": [320, 20], "size": [10, 8], "facing": 0, "kind": "house", "floors": 1}],
		"bridges": [], "problems": []}


func opened(s := {}):
	var e = load(HOME + "edit/edits.gd").new()
	e.setup(data, scenario() if s.is_empty() else s)
	return e


# --- The whole scenario: people, triggers and what names what

func mission() -> Dictionary:
	var s := scenario()
	s.merge({
		"people": {"riker": {"name": "Commander Riker", "side": "east", "soldier": true}, "voss": {"name": "Voss", "if_dead": "riker"}},
		"seats": {"first": {"name": "Commander", "side": "west"}},
		"unit_types": {"watchers": {"from": "recon", "name": "Watchers"}, "elite": {"from": "watchers", "name": "Elite"}},
		"values": {"waves": {"type": "number", "start": 0}},
		"groups": {
			"guard": {"side": "east", "units": ["rifles"], "at": "farm", "people": ["riker"], "order": {"do": "hold", "place": "farm"}},
			"patrol": {"side": "east", "units": ["rifles"], "at": [10, 20]},
			"squad": {"side": "west", "units": ["rifles", "watchers:3", "watchers"], "at": "farm", "seat": "first"}},
		"goals": {"kill": {"do": "destroy", "group": "guard", "text": "farm"}},
		"talks": {"call": {"heard_by": "west", "lines": [{"who": "riker", "say": "riker", "look": "farm"}],
			"then_ask": {"text": "?", "within": "0:30", "choices": [{"say": "a", "set": {"waves": 1}}, {"say": "b", "otherwise": true}]}}},
		"own_steps": {"fall_back": {"blanks": {"who": "group", "to": "place"}, "do": [{"order": "$who", "do": "withdraw", "place": "$to"}]}},
		"events": {
			"dies": {"when": {"all": [{"dead": "riker"}, {"not": {"gone": "guard"}}]}, "do": [
				{"talk": "call"}, {"order": "patrol", "do": "attack", "place": "farm", "note": "farm"},
				{"use": "fall_back", "who": "guard", "to": "farm"}, {"wait": "=30 + men(\"guard\") * waves"}, {"end": "won"}]},
			"later": {"when": {"after": "1:00", "since": "dies"}, "do": [{"add": "waves", "by": 1}]}},
		"briefing": [{"who": "riker", "say": "Hello"}, {"draw": "circle", "at": "farm"}],
		"desk": {"nodes": {"events.dies": {"do.0": [10, 20]}}}}, true)
	return s


func opened_mission():
	var e = opened(mission())
	e.mentions = load(HOME + "edit/mentions.gd").new()
	e.mentions.setup(words, data)
	return e


func test_mentions_follow_posts_and_moving_places() -> void:
	var m := mission()
	m.posts = {"command": {"side": "east", "held_by": ["riker", "voss"], "leads": ["guard", "patrol"]}}
	m.places.riker_spot = {"around": "riker", "radius": 30}
	m.places.last_seen = {"seen_by": "patrol", "radius": 40}
	m.events.headless = {"when": {"any": [{"vacant": "command"}, {"held": "command", "by": "voss"}]}, "do": [{"order": "patrol", "do": "attack", "place": "riker_spot"}]}
	m.events.sees = {"when": {"notices": "patrol", "what": "squad"}, "do": [{"warn": ["guard"], "about": "$seen"}]}
	var e = opened(m)
	e.mentions = load(HOME + "edit/mentions.gd").new()
	e.mentions.setup(words, data)
	for pair in [["people.riker", "boss"], ["groups.guard", "watch"], ["groups.patrol", "walkers"], ["posts.command", "lead"], ["places.riker_spot", "boss_spot"]]:
		same(e.rename(pair[0], pair[1]), "%s.%s" % [pair[0].get_slice(".", 0), pair[1]], "%s can be renamed" % pair[0])
	same(e.entry("posts.lead"), {"side": "east", "held_by": ["boss", "voss"], "leads": ["watch", "walkers"]}, "a post follows its people and groups")
	same(e.entry("places.boss_spot").around, "boss", "a place around somebody follows")
	same(e.entry("places.last_seen").seen_by, "walkers", "and one that shows what somebody saw")
	same(e.entry("events.headless"), {"when": {"any": [{"vacant": "lead"}, {"held": "lead", "by": "voss"}]}, "do": [{"order": "walkers", "do": "attack", "place": "boss_spot"}]}, "conditions about a post follow")
	same(e.entry("events.sees"), {"when": {"notices": "walkers", "what": "squad"}, "do": [{"warn": ["watch"], "about": "$seen"}]}, "noticing and warning follow")


func test_lists_of_groups_follow_new_names() -> void:
	var m := mission()
	m.lists = {"front": ["guard", "patrol"], "all_of_them": ["squad", "guard"]}
	m.events.lost = {"when": {"any": [{"gone": "front"}, {"notices": "front", "what": "squad"}]}, "do": [
		{"each": {"list": "front"}, "as": "g", "do": [{"order": "$g", "do": "hold", "place": "farm"}]}, {"warn": "front", "about": "squad"}, {"wait": "=men(\"front\") + men(\"guard\")"}]}
	var e = opened(m)
	e.mentions = load(HOME + "edit/mentions.gd").new()
	e.mentions.setup(words, data)
	var before := JSON.stringify(e.scenario)
	same(e.rename("groups.guard", "watch"), "groups.watch", "a group in two lists")
	same(e.scenario.lists, {"front": ["watch", "patrol"], "all_of_them": ["squad", "watch"]}, "both lists follow")
	same(e.used_by("lists.front").size(), 5, "how often the list is named")
	same(e.rename("lists.front", "line"), "lists.line", "a list")
	same(e.scenario.lists.keys(), ["line", "all_of_them"], "it keeps its place")
	same(e.entry("events.lost"), {"when": {"any": [{"gone": "line"}, {"notices": "line", "what": "squad"}]}, "do": [
		{"each": {"list": "line"}, "as": "g", "do": [{"order": "$g", "do": "hold", "place": "farm"}]}, {"warn": "line", "about": "squad"}, {"wait": "=men(\"line\") + men(\"watch\")"}]}, "whoever asks about it follows")
	same(e.rename("lists.line", "all_of_them"), "", "a name that is taken")
	same(e.rename("lists.nothing", "x"), "", "one that isn't there")
	same(e.rename("lists.line", "../x"), "", "no name")
	e.undo()
	e.undo()
	same(JSON.stringify(e.scenario), before, "all of it can be undone")
	for bad_lists in [3, [], {"a": 3}, {"a": [null, 4, {}]}, {"a": {"b": "guard"}}]:
		e.set_part(["lists"], bad_lists)
		ok_damaged(e)


func ok_damaged(e) -> void:
	same(e.rename("groups.guard", "watch"), "groups.watch", "damaged lists don't stop a new name")
	e.undo()


func test_a_value_in_texts_is_renamed() -> void:
	var m := mission()
	m.values = {"n": {"type": "number", "start": 0}}
	m.events = {"x": {"when": {"ran_out": "n"}, "do": [{"card": "{n} of {n:time}, {m} n"}, {"show": "n", "text": "@a.{n}"}]}}
	m.goals = {"g": {"do": "story", "text": "Wave {n}"}}
	m.talks = {"t": {"lines": [{"who": "x", "say": "{n}!"}], "then_ask": {"text": "{n}?", "choices": [{"say": "to {n}"}]}}}
	var e = opened(m)
	e.mentions = load(HOME + "edit/mentions.gd").new()
	e.mentions.setup(words, data)
	same(e.rename("values.n", "waves"), "values.waves", "a value")
	same(e.entry("events.x").do[0].card, "{waves} of {waves:time}, {m} n", "in a card")
	same([e.entry("events.x").when, e.entry("events.x").do[1].show, e.entry("goals.g").text, e.entry("talks.t").lines[0].say, e.entry("talks.t").then_ask], [{"ran_out": "waves"}, "waves", "Wave {waves}", "{waves}!", {"text": "{waves}?", "choices": [{"say": "to {waves}"}]}], "everywhere else")


func test_new_names_stay_clear() -> void:
	var m := mission()
	m.values = {"way": {"type": "word", "start": "guard"}}
	m.people = {"riker": {"name": "Riker"}}
	m.events = {"lost": {"when": {"is": "=way == \"guard\" and men(\"guard\") > 2 and \"guard\" ~= way"}, "do": [{"wait": "=math.max(notices(\"guard\", \"guard\"), 1)"}]}}
	var e = opened(m)
	e.mentions = load(HOME + "edit/mentions.gd").new()
	e.mentions.setup(words, data)
	same(e.rename("groups.guard", "watch"), "groups.watch", "a group whose name is also a word")
	same(e.entry("events.lost"), {"when": {"is": "=way == \"guard\" and men(\"watch\") > 2 and \"guard\" ~= way"}, "do": [{"wait": "=math.max(notices(\"watch\", \"watch\"), 1)"}]}, "a word that is compared stays")
	var before := JSON.stringify(e.scenario)
	for one in [["groups.watch", m.sides.keys()[0]], ["groups.watch", "riker"], ["people.riker", "watch"], ["sides." + m.sides.keys()[0], "watch"]]:
		same(e.rename(one[0], one[1]), "", "%s can't be called %s" % one)
		check(e.why.contains("already"), "and the reason is told")
	same(JSON.stringify(e.scenario), before, "nothing was changed")


func test_dry_runs_follow_new_names() -> void:
	var m = load(HOME + "edit/mentions.gd")
	var plan := {"scenario": "x", "note": "guard", "seats": {"guard": true}, "answers": {"guard": 1, "call": 2},
		"then": [{"at": "1:00", "kill": "guard"}, {"at": "1:10", "notice": "guard", "what": "squad"}, {"at": "2:00", "die": "guard"}, {"at": "3:00", "put": "squad", "place": "guard"}, {"at": "3:00", "shoot_at": "guard"}, 7],
		"expect": {"ending": "guard", "ran": ["guard", "dies"], "never": ["later"], "done": ["guard"]}}
	var before := plan.duplicate(true)
	var made: Dictionary = m.renamed_in_dry_run(plan, "groups", "guard", "watch")
	same(plan, before, "the old one stays as it is")
	same([made.then[0].kill, made.then[1].notice, made.then[2].die, made.then[3].place, made.then[4].shoot_at], ["watch", "watch", "guard", "guard", "watch"], "a group, not what else has its name")
	same([made.expect, made.answers, made.seats, made.note], [plan.expect, plan.answers, plan.seats, plan.note], "nothing else")
	same(m.renamed_in_dry_run(plan, "places", "guard", "p").then[3].place, "p", "a place")
	same(m.renamed_in_dry_run(plan, "events", "guard", "e").expect, {"ending": "guard", "ran": ["e", "dies"], "never": ["later"], "done": ["guard"]}, "an event")
	same(m.renamed_in_dry_run(plan, "goals", "guard", "g").expect.done, ["g"], "a goal")
	same(m.renamed_in_dry_run({"gone": ["guard", "x"]}, "people", "guard", "z").gone, ["z", "x"], "who died before")
	same(m.renamed_in_dry_run(plan, "endings", "guard", "z").expect.ending, "z", "an ending")
	same(m.renamed_in_dry_run(plan, "talks", "guard", "t").answers, {"t": 1, "call": 2}, "a talk, in its place")
	var paid := {"then": [{"at": "1:00", "above": "guard", "by": "guard", "units": ["guard"], "place": "guard", "side": "guard", "as": "guard"}, {"at": "2:00", "above": "guard", "group": "guard"}]}
	for part in [["seats", "by"], ["unit_types", "units"], ["places", "place"], ["sides", "side"], ["groups", "group"]]:
		var after: Dictionary = m.renamed_in_dry_run(paid, part[0], "guard", "new")
		var changed := []
		for i in 2:
			for field in after.then[i]:
				if after.then[i][field] != paid.then[i][field]:
					changed.append(field)
		same(changed, [part[1]], "from above, %s" % part[0])
	for bad_plan in [{}, {"then": 3, "expect": [], "answers": "x"}, {"then": [null, []], "expect": {"ran": 4, "ending": []}}]:
		same(m.renamed_in_dry_run(bad_plan, "events", "a", "b"), bad_plan, "a damaged one stays as it is")


func test_every_part_can_be_edited() -> void:
	var known: Array = load(HOME + "format/checker.gd").get_script_constant_map().PARTS.keys() + ["unit_types"]
	var parts: Array = data.SCENARIO_LAYERS.duplicate()
	known.sort()
	parts.sort()
	same(parts, known, "the parts are those of the checker")
	var e = opened_mission()
	for part in parts:
		var before := JSON.stringify(e.scenario)
		var id: String = e.add(part, {"name": "New"}, "brand_new")
		same(id, part + ".brand_new", "added to " + part)
		check(e.change(id, {"name": "Other"}) and e.entry(id).name == "Other", "changed in " + part)
		check(e.remove([id]) and e.entry(id) == null, "taken out of " + part)
		for i in 3:
			e.undo()
		check(not e.scenario.has(part) or e.entry(id) == null, "undone in " + part)
		same(JSON.stringify(e.scenario), before, "as before in " + part)
	check(e.move(["groups.patrol"], Vector2(5, 5)), "a group with a spot of its own moves")
	same(e.entry("groups.patrol").at, [15, 25], "to there")


func test_renaming_changes_every_mention() -> void:
	var e = opened_mission()
	var before := JSON.stringify(e.scenario)
	var new_names := {"places.farm": 7, "people.riker": 5, "groups.guard": 4, "groups.patrol": 1, "values.waves": 3, "talks.call": 1, "events.dies": 1,
		"own_steps.fall_back": 1, "sides.west": 6, "seats.first": 1, "unit_types.watchers": 3}
	for id in new_names:
		same(e.used_by(id).size(), new_names[id], "how often %s is named" % id)
		var to: String = e.rename(id, "zzz")
		same(to, id.get_slice(".", 0) + ".zzz", "renamed")
		same(e.used_by(id).size(), 0, "nobody names %s any more" % id)
		same(e.used_by(to).size(), new_names[id], "all name the new one")
		var text := JSON.stringify(e.scenario)
		check(not text.contains(id + "\""), "nothing of the old id is left")
		e.undo()
		same(JSON.stringify(e.scenario), before, "one step back")
	e.rename("places.farm", "mill")
	same(e.entry("goals.kill").text, "farm", "texts stay")
	same(e.entry("events.dies").do[1].note, "farm", "notes stay")
	e.rename("groups.guard", "watch")
	e.rename("values.waves", "rounds")
	same(e.entry("events.dies").do[3].wait, "=30 + men(\"watch\") * rounds", "inside a sum")
	same(e.entry("talks.call").then_ask.choices[0]["set"], {"rounds": 1}, "in an answer")
	e.rename("events.dies", "riker_dies")
	check(e.scenario.desk.nodes.has("events.riker_dies"), "the nodes go along")
	same(e.entry("events.later").when.since, "riker_dies", "in another event")
	e.rename("unit_types.watchers", "eyes")
	same(e.entry("groups.squad").units, ["rifles", "eyes:3", "eyes"], "with the number of men")
	e.add("places", {"around": "watch", "radius": 60, "seen_by": "patrol"}, "near_them")
	e.rename("groups.watch", "watchmen")
	e.rename("groups.patrol", "riders")
	same(e.entry("places.near_them"), {"around": "watchmen", "radius": 60, "seen_by": "riders"}, "in a place that moves along")
	e.undo()
	e.undo()
	same(e.rename("groups.watch", "patrol"), "", "a name that is taken")
	same(e.rename("groups.watch", "../x"), "", "no name")


func test_inside_an_entry() -> void:
	var e = opened_mission()
	var before := JSON.stringify(e.scenario)
	check(e.put_in("events.dies", "do.1.place", "way"), "a field")
	same(e.entry("events.dies").do[1].place, "way", "is set")
	check(e.put_in("events.dies", "do.1", {"wait": "0:05"}, true), "a line comes in")
	same(e.entry("events.dies").do.map(func(s): return s.keys()[0]), ["talk", "wait", "order", "use", "wait", "end"], "before the other")
	check(e.move_in("events.dies", "do.1", "do.4"), "down")
	same(e.entry("events.dies").do.map(func(s): return s.keys()[0]), ["talk", "order", "use", "wait", "wait", "end"], "before what was there")
	same(e.entry("events.dies").do[3].wait, "0:05", "the right one")
	check(e.move_in("events.dies", "do.5", "do.0"), "up")
	same(e.entry("events.dies").do[0].keys()[0], "end", "to the top")
	check(e.take_out("events.dies", "do.0"), "out")
	check(e.take_out("events.dies", "do.0.talk"), "a field out")
	check(e.move_in("events.dies", "do.1", "when.all.0"), "into another list")
	for wrong in ["", "do.99", "do.x.y", "nothing.here", "do.-1", "when.all.5.dead"]:
		check(not e.put_in("events.dies", wrong, 1) and e.why != "", "no spot: " + wrong)
		check(not e.take_out("events.dies", wrong + ".z"), "nothing to take out: " + wrong)
	e.put_in("events.dies", "do.0", {"if": true, "then": [{"wait": "0:01"}]})
	check(not e.move_in("events.dies", "do.0", "do.0.then.0"), "not into itself")
	check(e.move_in("events.dies", "do.1", "do.0.then.1"), "into a step inside")
	while e.can_undo():
		e.undo()
	same(JSON.stringify(e.scenario), before, "all undone")


func test_two_work_on_it() -> void:
	var e = opened_mission()
	e.begin("Claude: a reserve", "claude", 4)
	e.add("groups", {"side": "east", "units": ["rifles"], "at": "farm"}, "reserve")
	e.change("groups.guard", {"units": ["rifles:4"]})
	e.finish()
	var theirs: int = e.last_step()
	same(e.steps()[-1], {"id": theirs, "text": "Claude: a reserve", "by": "claude", "request": 4, "ids": ["groups.reserve", "groups.guard"]}, "who and why")
	e.change("places.farm", {"radius": 50})
	e.change("groups.guard", {"units": ["rifles:9"]})
	same(e.since(theirs), {"places.farm": "maker", "groups.guard": "maker"}, "what came after it")
	var back: Dictionary = e.take_back(theirs)
	same(back, {"ids": ["groups.reserve"], "kept": ["groups.guard"]}, "only what nobody changed since")
	same(e.entry("groups.guard").units, ["rifles:9"], "the maker's work stays")
	same(e.entry("places.farm").radius, 50, "and this")
	e.undo()
	check(e.entry("groups.reserve") != null, "and that can be undone")
	same(e.take_back(9999), {}, "no such step")
	e.change("places.farm", {"radius": 51})
	var mine: int = e.last_step()
	e.change("places.farm", {"radius": 52})
	same(e.take_back(mine), {"ids": [], "kept": ["places.farm"]}, "nothing left of it")
	same(e.entry("places.farm").radius, 52, "untouched")


# --- Data

func test_every_kind_can_be_made() -> void:
	for layer in data.layers():
		for kind in data.kinds(layer) if not data.kinds(layer).is_empty() else [""]:
			var e: Dictionary = data.fresh(layer, kind, Vector2(3, 4))
			var fields: Dictionary = data.fields_of(layer, e)
			for f in fields:
				check(not fields[f].needed or e.has(f) or fields[f].type == "side", "%s %s has its %s" % [layer, kind, f])
				check(fields[f].has("type") and fields[f].has("text"), "%s %s says what %s is" % [layer, kind, f])
			check(data.about(layer, e).has("one") and data.about(layer, e).has("many"), "%s %s has names" % [layer, kind])
			near(data.middle_of(layer, e), Vector2(3, 4), "%s %s is where it was put" % [layer, kind])


func test_directions_and_footprints() -> void:
	near(data.direction(0), Vector2(0, -1), "north")
	near(data.direction(90), Vector2(1, 0), "east")
	near(data.degrees(Vector2(-1, 0)), 270.0, "west")
	var b := {"kind": "house", "at": [10, 20], "size": [12, 8], "facing": 0}
	same(data.footprint(b), Rect2(4, 16, 12, 8), "house to the north")
	b.facing = 270
	same(data.footprint(b), Rect2(6, 14, 8, 12), "house to the west")
	same(data.size_of({"kind": "block", "sections": 3}), Vector2(45, 12), "a block")
	near(data.facing_of({"kind": "trench", "points": [[0, 0], [10, 0]]}), 0.0, "drawn to the east, it looks north")
	near(data.facing_of({"kind": "trench", "points": [[0, 0], [0, 0]]}), 0.0, "no direction")
	near(data.half_of({"code": "W2-1C4T-R1H1W1-F-ABC"}), 726.0, "size from the code")
	near(data.half_of({"code": "NOT-CHOSEN-YET"}), 0.0, "no size")
	near(data.half_of({"code": 5}), 0.0, "no code")


func test_hitting_things() -> void:
	var s := scenario()
	var trench: Dictionary = s.map.works.trench_1
	check(data.is_hit("works", trench, Vector2(10, 0.5)), "on the trench")
	check(not data.is_hit("works", trench, Vector2(10, 4)), "beside the trench")
	check(data.is_hit("works", trench, Vector2(10, 4), 4), "near the trench")
	check(data.is_hit("buildings", s.map.buildings.farmhouse, Vector2(103, 105)), "in the house, which is turned")
	check(not data.is_hit("buildings", s.map.buildings.farmhouse, Vector2(105, 100)), "beside the turned house")
	check(data.is_hit("country.woods", survey().country.woods.wood_1, Vector2(450, 430)), "in the wood")
	check(data.is_hit("places", s.places.farm, Vector2(130, 100)), "in a place")
	check(is_inf(data.distance_to("groups", {"at": "farm"}, Vector2.ZERO)), "a group has no place of its own")


func test_snapping() -> void:
	var s := scenario()
	same(data.snap(Vector2(38, 3), s).to, "point", "the end of the trench")
	same(data.snap(Vector2(20, 3), s, {}, {"to": ["trench"]}), {"at": Vector2(20, 0), "to": "trench", "facing": 90.0}, "the trench")
	same(data.snap(Vector2(20, 3), s, {}, {"to": ["trench"], "without": ["works.trench_1"]}).to, "", "not to itself")
	same(data.snap(Vector2(200, 5), s, survey(), {"to": ["road"]}).at.round(), Vector2(200, 0), "a road of the map")
	same(data.snap(Vector2(302, 30), s, survey(), {"to": ["road"]}).at, Vector2(300, 30), "a street")
	same(data.snap(Vector2(-302, -350), s, survey(), {"to": ["edge"]}).at, Vector2(-300, -350), "a cliff")
	same(data.snap(Vector2(203, 299), s), {"at": Vector2(205, 300), "to": "grid", "facing": 0.0}, "the grid")


func test_the_map_in_words() -> void:
	var s := scenario()
	s.map["country"] = survey().country
	var all: Array = data.told(s).map(func(t): return t.text)
	check("works.trench_1: %s of west, 80 m from [-40, 0] to [40, 0], faces 0" % data.about("works", {"kind": "trench"}).one in all, "the trench: " + str(all))
	check("places.farm: Place at [100, 100], radius 40 m" in all, "the place: " + str(all))
	same(all.size(), 17, "everything is named")


func test_fingerprint() -> void:
	var a := survey()
	var b: Dictionary = JSON.parse_string(JSON.stringify(a))
	same(data.fingerprint(a), data.fingerprint(b), "the same after a file")
	b.country.towns = {"ford": b.country.towns.ford, "mill": b.country.towns.mill}
	same(data.fingerprint(a), data.fingerprint(b), "in another order")
	b.country.towns.mill.at[0] = 301
	check(data.fingerprint(a) != data.fingerprint(b), "a moved town changes it")


# --- Edits

func test_adding_changing_removing() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	var told := []
	e.changed.connect(func(ids): told.append(ids))
	same(e.add("works", {"kind": "trench", "points": [Vector2(1.04, 2), Vector2(9, 9)]}), "works.trench_2", "a free name")
	same(e.entry("works.trench_2").points, [[1, 2], [9, 9]], "written neatly")
	check(e.change("works.trench_2", {"side": "east", "shape": "zigzag"}), "changed")
	check(e.change("works.trench_2", {"shape": null}), "a field taken away")
	same(e.entry("works.trench_2"), {"kind": "trench", "points": [[1, 2], [9, 9]], "side": "east"}, "what is left")
	check(e.remove(["works.trench_1", "buildings.farmhouse"]), "removed two")
	same(told, [["works.trench_2"], ["works.trench_2"], ["works.trench_2"], ["works.trench_1", "buildings.farmhouse"]], "who was told")
	same(e.undo_text(), "Delete 2 things", "its name")
	for i in 4:
		check(not e.undo().is_empty(), "undo %d" % i)
	same(e.scenario, before, "everything as before, in the same order")
	same(e.undo(), [], "nothing left")
	for i in 4:
		e.redo()
	check(not e.scenario.map.works.has("trench_1") and e.scenario.map.works.has("trench_2"), "all done again")
	check(not e.can_redo() and e.can_undo(), "nothing to do again")


func test_what_cannot_be_done_changes_nothing() -> void:
	var e = opened()
	var before: String = JSON.stringify(e.scenario)
	same(e.add("nothing", {}), "", "no such layer")
	same(e.add("works", {"kind": "wire"}, "nest"), "", "a name that is taken")
	same(e.add("works", {"kind": "wire"}, "Bad Name"), "", "not a name")
	same(e.add("country.roads", {"points": []}), "", "a road on the code's own")
	check(e.why.contains("Take them over"), "says why: " + e.why)
	check(not e.change("works.gone", {"a": 1}), "no such thing")
	check(not e.remove([]) and not e.move(["works.gone"], Vector2.ONE), "nothing chosen")
	same(e.rename("works.nest", "wire_1"), "", "renamed to a taken name")
	same(e.rename("places.farm", "yard"), "", "a place that events may name")
	check(not e.set_point("works.trench_1", 3, Vector2.ZERO) and not e.set_point("works.nest", 0, Vector2.ZERO), "no such point")
	check(not e.remove_point("works.wire_1", 0), "too few points")
	check(not e.give_back("country.roads") and not e.take_over("works"), "nothing to give back")
	check(not e.set_part(["no", "such", "part"], 1), "no such part")
	same(JSON.stringify(e.scenario), before, "nothing changed")
	check(not e.can_undo(), "no step")
	e.change("works.nest", {"locked": true})
	check(not e.move(["works.nest"], Vector2.ONE) and e.why.contains("locked"), "locked")


func test_a_drag_is_one_step_and_stays_exact() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	e.begin("Move the trench")
	for i in 1000:
		e.move(["works.trench_1"], Vector2(0.013, 0))
	e.finish()
	same(e.entry("works.trench_1").points, [[-27, 0], [13, 0], [53, 0]], "13 metres")
	same(e.undo_text(), "Move the trench", "name")
	e.undo()
	same(e.scenario, before, "back")
	check(not e.can_undo(), "one step only")
	e.begin()
	e.turn(["works.trench_1"], 45, Vector2.ZERO)
	e.cancel()
	same(e.scenario, before, "called off")
	e.begin("Nothing")
	e.finish()
	e.begin("There and back")
	e.move(["works.nest"], Vector2(5, 5))
	e.move(["works.nest"], Vector2(-5, -5))
	e.finish()
	check(not e.can_undo(), "nothing happened, so there is no step")


func test_turning_and_mirroring() -> void:
	var e = opened()
	e.turn(["works.trench_1", "works.nest"], 90, Vector2.ZERO)
	same(e.entry("works.trench_1").points, [[0, -40], [0, 0], [0, 40]], "clockwise")
	same(e.entry("works.nest"), {"kind": "gun_nest", "side": "west", "at": [-8, 0], "facing": 90}, "the gun turns with it")
	near(data.facing_of(e.entry("works.trench_1")), 90.0, "the trench looks east")
	e.undo()
	e.turn(["buildings.farmhouse", "works.nest"], 50, Vector2(100, 100))
	same(e.entry("buildings.farmhouse").facing, 180, "with a building only quarters")
	same(e.entry("works.nest").facing, 90, "the gun too")
	e.undo()
	e.mirror(["works.trench_1", "works.nest"], Vector2(10, 0))
	same(e.entry("works.trench_1").points, [[60, 0], [20, 0], [-20, 0]], "mirrored")
	near(data.facing_of(e.entry("works.trench_1")), 0.0, "still looks north")
	same(e.entry("works.nest").at, [20, 8], "the gun is mirrored")


func test_points_names_and_other_parts() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	check(e.add_point("works.wire_1", 1, Vector2(0, -35)), "a point between")
	check(e.set_point("works.wire_1", 0, Vector2(-50, -30)), "a point moved")
	check(e.remove_point("works.wire_1", 2), "a point gone")
	same(e.entry("works.wire_1").points, [[-50, -30], [0, -35]], "the points")
	same(e.entry("works.wire_1").something_new, 7, "what nobody knows is kept")
	same(e.rename("works.wire_1", "front_wire"), "works.front_wire", "renamed")
	same(e.scenario.map.works.keys(), ["trench_1", "front_wire", "nest"], "in its old place")
	check(e.set_part(["map", "code"], "W1-X"), "another code")
	check(e.set_part(["title"], "New"), "a title")
	check(e.move(["places.way", "places.farm"], Vector2(1, 1)), "places move as well")
	same(e.scenario.places.way.path, [[1, 1], [51, 51]], "the path")
	while e.can_undo():
		e.undo()
	same(e.scenario, before, "back to the start")


func test_layers_of_the_land() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	e.begin("Draw a road")
	check(e.take_over("country.roads", survey()), "taken over")
	var id: String = e.add("country.roads", {"points": [[0, 0], [90, 90]]})
	e.finish()
	same(e.ids("country.roads").size(), 4, "three from the map and one of our own")
	same(e.entry("country.roads.road_1").points[-1], [-300, 0], "neatly")
	same(id, "country.roads.road_4", "its name")
	var ids: Array = e.undo()
	same(e.scenario, before, "one step back, and the land comes from the code")
	check("country.roads.road_1" in ids and id in ids, "all roads were told: " + str(ids))
	e.redo()
	same(e.ids("country.roads").size(), 4, "and again")
	check(e.give_back("country.roads"), "given back")
	check(not e.scenario.map.has("country"), "no land left: " + str(e.scenario.map.get("country")))
	e.undo()
	same(e.ids("country.roads").size(), 4, "undone")
	e.scenario.map["country"] = null
	check(e.take_over("country.woods"), "empty, on a null")
	same(e.scenario.map.country, {"woods": {}}, "an empty layer")
	e.undo()
	check(e.scenario.map.has("country") and e.scenario.map.country == null, "null again")


func test_saved_or_not_and_history() -> void:
	var e = opened()
	check(e.is_saved(), "saved at first")
	e.move(["works.nest"], Vector2(1, 0))
	check(not e.is_saved(), "not after a step")
	e.mark_saved()
	e.move(["works.nest"], Vector2(1, 0))
	e.undo()
	check(e.is_saved(), "saved again after undo")
	e.undo()
	check(not e.is_saved(), "and not before it")
	e.move(["works.nest"], Vector2(0, 3))
	check(not e.is_saved(), "another way on isn't the saved one")
	var h: Dictionary = JSON.parse_string(JSON.stringify(e.history()))
	var other = opened(JSON.parse_string(JSON.stringify(e.scenario)))
	check(other.take_history(h), "taken after a battle: " + other.why)
	other.undo()
	near(data.middle_of("works", other.entry("works.nest")), Vector2(0, 8), "undone after a battle")
	check(not other.take_history(h), "not for another scenario")
	e = opened()
	for i in 250:
		e.move(["works.nest"], Vector2(1, 0))
	var steps := 0
	while e.can_undo():
		e.undo()
		steps += 1
	same(steps, 200, "steps that are kept")
	check(not e.is_saved(), "the saved one was too long ago")


func test_copy_and_place() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	var piece: Dictionary = e.copy(["works.trench_1", "works.nest", "buildings.farmhouse", "places.farm"])
	same(piece.works.trench_1.side, "own", "whose it is")
	same(piece.buildings.farmhouse.has("side"), false, "a house is nobody's")
	check(not piece.has("places"), "places stay")
	var ids: Array = e.place(piece, Vector2(200, 200), 90)
	same(ids.size(), 3, "three things: " + str(ids))
	same(e.entry(ids[0]).part_of, e.entry(ids[2]).part_of, "they belong together")
	same(e.with_parts([ids[0]]).size(), 3, "chosen together")
	same(e.entry("buildings.farmhouse_1").facing, 180, "turned")
	var a: Vector2 = data.middle_of("works", e.entry("works.nest_1")) - data.middle_of("buildings", e.entry("buildings.farmhouse_1"))
	near(a, Vector2(92, -100), "turned as a whole")
	same(e.entry("works.trench_2").side, "west", "the same side again")
	e.place(piece, Vector2(0, 200), 0, false, {"own": "east"})
	same(e.entry("works.trench_3").side, "east", "for the other side")
	check(e.entry("works.trench_3").part_of != e.entry("works.trench_2").part_of, "a piece of its own")
	e.undo()
	e.undo()
	same(e.scenario, before, "gone in two steps")
	same(e.copy(["places.farm"]), {}, "nothing to copy")
	same(e.place({"works": {}}, Vector2.ZERO), [], "an empty piece")


## Many random edits, undone and done again: it always has to come out the same.
func test_long_random_work() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for round in 60:
		var e = opened()
		var states := [JSON.stringify(e.scenario, "", false)]
		var spot := func(): return Vector2(dice.randf_range(-300, 300), dice.randf_range(-300, 300))
		for i in 60:
			var ids: Array = e.ids()
			var some := ids.filter(func(_x): return dice.randf() < 0.3)
			var one: String = ids[dice.randi() % ids.size()] if not ids.is_empty() else ""
			var grouped := dice.randf() < 0.2
			if grouped:
				e.begin("Several")
			for k in dice.randi_range(2, 5) if grouped else 1:
				match dice.randi() % 11:
					0, 1: e.add("works", data.fresh("works", data.kinds("works")[dice.randi() % 13], spot.call()))
					2: e.add("buildings", data.fresh("buildings", "house", spot.call()))
					3: e.remove(some)
					4: e.move(some, spot.call())
					5: e.turn(some, dice.randf_range(0, 360), spot.call())
					6: e.mirror(some, spot.call())
					7: e.place(e.copy(some), spot.call(), dice.randf_range(0, 360), dice.randf() < 0.5)
					8: e.rename(one, "name_%d" % i)
					9: e.take_over(["country.roads", "country.woods"][dice.randi() % 2], survey()) or e.give_back("country.roads")
					10: e.change(one, {"note": str(i), "locked": dice.randf() < 0.2})
			e.finish()
			if JSON.stringify(e.scenario, "", false) != states[-1]:
				states.append(JSON.stringify(e.scenario, "", false))
		for i in range(states.size() - 2, -1, -1):
			e.undo()
			if JSON.stringify(e.scenario, "", false) != states[i]:
				return check(false, "round %d, undo to %d:\n%s\n%s" % [round, i, JSON.stringify(e.scenario, "", false), states[i]])
		check(not e.can_undo(), "no more steps than changes")
		while e.can_redo():
			e.redo()
		same(JSON.stringify(e.scenario, "", false).length(), states[-1].length(), "and forward again")


# --- Checks

## Damages the scenario with `how`, and looks for a find with these words in it.
func test_what_hides_a_man() -> void:
	var ground = load("res://scenario_box/edit/ground.gd").new()
	var s := scenario()
	s.map = {"code": "W1-X", "props": {"low": {"kind": "stone_wall", "points": [[0, 300], [40, 300]]}, "high": {"kind": "stone_wall", "points": [[0, 280], [20, 280], [40, 270]], "tall": 2},
		"fence": {"kind": "fence", "points": [[60, 280], [90, 280]]}, "truck": {"kind": "truck", "at": [120, 280], "facing": 90}, "car": {"kind": "car", "at": [150, 280], "facing": 90}}}
	ground.setup(data, s, {})
	var from_to := func(x: float, a: float, b: float) -> Dictionary: return ground.line(Vector2(x, a), Vector2(x, b))
	check(from_to.call(10.0, 310.0, 290.0).clear and not from_to.call(10.0, 290.0, 260.0).clear and from_to.call(10.0, 290.0, 260.0) == {"clear": false, "far": 10.0, "why": "props.high"}, "a man looks over a low wall and not over a high one")
	check(not from_to.call(30.0, 290.0, 260.0).clear and from_to.call(48.0, 290.0, 260.0).clear, "along all of it, and not beside it")
	check(not from_to.call(75.0, 290.0, 260.0).clear and not from_to.call(120.0, 290.0, 260.0).clear and from_to.call(150.0, 290.0, 260.0).clear, "a fence and a truck hide him, a car doesn't")


func finds(how: Callable, text: String, survey := {}, id := "") -> void:
	var s := scenario()
	how.call(s)
	var found: Array = checker.check(s, survey)
	var hit := found.filter(func(f): return f.text.contains(text) and (id == "" or f.get("id", "") == id))
	check(not hit.is_empty(), "missed \"%s\" %s: %s" % [text, id, str(found.map(func(f): return [f.get("id", ""), f.text]))])


func fine(how: Callable, survey := {}, what := "") -> void:
	var s := scenario()
	how.call(s)
	var found: Array = checker.check(s, survey).filter(func(f): return f.level != "note")
	check(found.is_empty(), "nothing wrong %s: %s" % [what, str(found)])


func test_a_good_map_has_no_mistakes() -> void:
	fine(func(_s): pass)
	fine(func(_s): pass, survey(), "with a survey")
	fine(func(s): s.map = {"code": "X"}, {}, "only a code")
	fine(func(s): s.map["country"] = null, survey(), "no land")
	fine(func(s): s.map["country"] = survey().country, survey(), "all of it drawn, the same as before")
	fine(func(s): s.map["country"] = survey().country, {}, "and without a survey")
	fine(func(s): s.map["land"] = data.fingerprint(survey()), survey(), "the same land")


func test_mistakes_in_one_thing() -> void:
	finds(func(s): s.map.works.trench_1.kind = "trnch", "no kind called", {}, "works.trench_1")
	finds(func(s): s.map.works.trench_1.erase("kind"), "kind is missing")
	finds(func(s): s.map.works.trench_1.points = [[0, 0]], "It has 1 points")
	finds(func(s): s.map.works.trench_1.points[1] = [0, "x"], "Point 2 isn't a position")
	finds(func(s): s.map.works.trench_1.points = [[0, 0], [1, 1]], "only 1.4 m long")
	finds(func(s): s.map.works.trench_1.points[0] = [-900, 0], "outside the map")
	finds(func(s): s.map.works.trench_1.side = "wset", "no side called")
	finds(func(s): s.map.works.nest.erase("side"), "needs \"side\"")
	finds(func(s): s.map.works.trench_1["shape"] = "round", "can be \"as_drawn\"")
	finds(func(s): s.map.works.trench_1["fcing"] = 5, "isn't known here")
	finds(func(s): s.map.works["Bad"] = {}, "isn't a name")
	finds(func(s): s.map.works.nest.facing = 400, "\"facing\" is 400")
	finds(func(s): s.map.works["m"] = {"kind": "mines", "side": "east", "points": [[0, 90], [20, 90]], "rows": 2.5}, "whole number")
	finds(func(s): s.map.works.nest["locked"] = 1, "true or false")
	finds(func(s): s.map.buildings.farmhouse.facing = 45, "stand square")
	finds(func(s): s.map.buildings.farmhouse.size = [50, 8], "The front can be")
	finds(func(s): s.map.buildings.farmhouse["damage"] = 50, "Only a block")
	finds(func(s): s.map.craters.hole.radius = 40, "can be 1 to 12")
	finds(func(s): s.map.craters.hole.erase("at"), "needs \"at\"")
	finds(func(s): s.map["wroks"] = {}, "isn't known here")
	finds(func(s): s.map.works = [], "entries with names")
	finds(func(s): s.map["country"] = {"clouds": {}}, "no layer of the land")
	finds(func(s): s.map["country"] = {"woods": {"w": {"outline": [[0, 0], [90, 90], [90, 0], [0, 90]]}}}, "crosses itself")
	finds(func(s): s.map["country"] = {"plateaus": {"p": {"outline": [[0, 0], [90, 0], [90, 90]], "level": 1, "ramps": [{"at": [45, 45], "width": 14}, {"at": [70, 10], "width": 14}]}}}, "Ramp 2 isn't on the edge")
	finds(func(s):
		for i in 600: s.map.craters["c%d" % i] = {"at": [i, 0], "radius": 2}, "at most 500")


func test_things_in_each_others_way() -> void:
	finds(func(s): s.map.buildings["b"] = {"kind": "house", "at": [103, 103], "size": [10, 8], "facing": 0}, "stands in \"farmhouse\"", {}, "buildings.b")
	finds(func(s): s.map.buildings["b"] = {"kind": "house", "at": [109.5, 100], "size": [10, 8], "facing": 0}, "too close to")
	finds(func(s): s.map.works.wire_1.points = [[80, 100], [130, 100]], "through a building")
	finds(func(s): s.map.craters.hole.at = [100, 100], "under a building")
	finds(func(s): s.map.works["bags"] = {"kind": "sandbags", "at": [0, 60]}, "only holds on a fire trench")
	fine(func(s): s.map.works["bags"] = {"kind": "sandbags", "at": [0, 3]}, {}, "bags on the trench")
	finds(func(s): s.map.works["t"] = {"kind": "trench", "points": [[-20, 0.5], [30, 0.5]]}, "along another trench")
	fine(func(s): s.map.works["t"] = {"kind": "trench", "points": [[-20, -20], [30, 30]]}, {}, "trenches that cross")
	fine(func(s): s.map.works["t"] = {"kind": "trench", "points": [[40, 0], [90, 10]]}, {}, "trenches that meet")


# Whatever is planned in one go, the checker finds nothing wrong with it.
func test_ready_pieces() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/en.json"))
	var files := DirAccess.get_files_at(HOME + "pieces")
	check(files.size() >= 8, "there are ready-made pieces")
	for file in files:
		var piece: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "pieces/" + file))
		var found: Array = pieces().check(piece)
		check(found.is_empty(), "nothing wrong with %s: %s" % [file, found])
		var key := "map.piece." + file.get_basename()
		check(words.get(key) == piece.name and words.get(key + ".about") == piece.about, "its words can be translated: " + file)


# Milliseconds that something takes. Over the limit it gets two more goes: GitHub's computers stand still now and then,
# and work of 0.14 s once took 4.3 s there. What is really too slow is so every time.
func quickest(limit: int, work: Callable) -> int:
	var best := 1 << 30
	for i in 3:
		var began := Time.get_ticks_msec()
		work.call()
		best = mini(best, Time.get_ticks_msec() - began)
		if best < limit:
			break
	return best


func test_many_things_at_once() -> void:
	var street = load(HOME + "edit/street.gd").new()
	street.map_data = data
	street.check = checker
	var line := PackedVector2Array([Vector2(-60, 250), Vector2(60, 250), Vector2(140, 300)])
	for kind in ["tree", "bush", "car", "truck", "bale", "crates"]:
		for how in [{}, {"sides": "both", "gap": "wide"}, {"sides": "left", "gap": "tight"}, "strewn"]:
			var s := scenario()
			checker.check(s, survey())
			var wish: Dictionary = {"kind": kind, "seed": 7}.merged(how if how is Dictionary else {})
			var all: Array = street.row(line, wish) if how is Dictionary else street.strewn(Rect2(-100, 240, 200, 130), wish)
			check(all.size() > 8 and all.size() <= 600, "%d of %s %s" % [all.size(), kind, how])
			s.map["props"] = {}
			for i in all.size():
				s.map.props["new_%d" % i] = all[i]
			var found: Array = checker.check(s, survey()).filter(func(f): return f.where.contains("new_"))
			check(found.is_empty(), "nothing wrong with them: %s" % [found.slice(0, 2)])
	checker.check(scenario(), survey())
	for area in [false, true]:
		var how := {"kind": "house", "seed": 3, "road": true, "gap": "usual"}
		var through := PackedVector2Array([Vector2(-150, 270), Vector2(60, 300)])
		var box := Rect2(-150, 240, 210, 130)
		var houses: Array = street.inside(box, how) if area else street.along(through, how)
		var roads: Array = street.ways_inside(box, how) if area else street.ways(through)
		var built := scenario()
		built.map.country = survey().country.duplicate(true)
		for i in houses.size():
			built.map.buildings["new_%d" % i] = houses[i]
		for i in roads.size():
			built.map.country.roads["new_%d" % i] = {"points": Array(roads[i]).map(func(p): return [p.x, p.y])}
		var bad: Array = checker.check(built, survey()).filter(func(f): return f.level == "error" and f.where.contains("new_"))
		check(houses.size() > 12 and (roads.size() > 1 if area else roads.size() == 1) and bad.is_empty(), "houses with roads of their own: %d, %d %s" % [houses.size(), roads.size(), bad.slice(0, 2)])
	checker.check(scenario(), survey())
	var lone := [PackedVector2Array([Vector2(0, 300), Vector2(50, 300)])]
	var led: Array = street.joined(lone, [], func(p): return Vector2(p.x + 20.0, 330) if p.x > 10.0 else Vector2(0, 500))
	check(led == [PackedVector2Array([Vector2(0, 300), Vector2(50, 300), Vector2(70, 330)])] and lone[0].size() == 2, "the nearest end is led on to a road")
	var in_between := {"kind": "house", "at": [60, 315], "size": [10, 10], "facing": 0, "floors": 1, "seed": 1}
	check(street.joined(lone, [in_between], func(p): return Vector2(p.x + 20.0, 330) if p.x > 10.0 else null) == lone, "but not through a house")
	var told: Array = checker._found.duplicate()
	var stands: Array = scenario().map.buildings.values()
	check(stands.all(func(e): return checker.trouble("buildings", e).contains("This building stands in")) and checker.trouble("props", {"kind": "tree", "at": stands[0].at, "tall": 6, "seed": 1}) == "This stands in a building, so it is left out.", "a new thing in a house of the maker's is named beforehand")
	check(checker.trouble("craters", {"at": stands[0].at, "radius": 3}) != "" and checker.trouble("craters", {"at": [0, 5000], "radius": 3}) == "" and checker._found == told, "and nothing of that stays in what was found")
	var village: Dictionary = {"at": [0, 5000], "size": "town"}
	check(checker.trouble("country.towns", village).contains("edge of the map"), "a new town outside of the map is named beforehand: %s" % checker.trouble("country.towns", village))
	var holes: Array = street.strewn(Rect2(-100, 240, 200, 130), {"layer": "craters", "kind": "", "seed": 7})
	var shelled := scenario()
	for i in holes.size():
		shelled.map.craters["new_%d" % i] = holes[i]
	check(holes.size() > 40 and holes.any(func(x): return x.radius > 3.5) and checker.check(shelled, survey()).all(func(f): return not f.where.contains("new_")), "craters of all sizes: %d" % holes.size())
	checker.check(scenario(), survey())
	var one: Array = street.row(line, {"kind": "tree", "seed": 7})
	check(one == street.row(line, {"kind": "tree", "seed": 7}) and one != street.row(line, {"kind": "tree", "seed": 8}), "the same wish gives the same trees")
	check(street.row(line, {"kind": "car", "seed": 7})[0].facing == 90, "cars stand along the line")
	var huge: Array = street.strewn(Rect2(-900, -900, 1800, 1800), {"kind": "bush", "gap": "tight", "seed": 1})
	var took := quickest(4000, func() -> void:
		street.strewn(Rect2(-900, -900, 1800, 1800), {"kind": "bush", "gap": "tight", "seed": 1})
		street.row(PackedVector2Array([Vector2(-1e6, 0), Vector2(1e6, 3)]), {"kind": "bush"}))
	check(huge.size() <= 600 and took < 4000, "a huge area is no trouble: %d in %d ms" % [huge.size(), took])
	check(huge.any(func(x): return x.at[1] > 200) and huge.any(func(x): return x.at[1] < -200), "and is strewn all over")


func test_many_houses_at_once() -> void:
	var street = load(HOME + "edit/street.gd").new()
	street.map_data = data
	street.check = checker
	var lines := [PackedVector2Array([Vector2(-60, 250), Vector2(140, 250)]), PackedVector2Array([Vector2(150, 0), Vector2(90, -90), Vector2(-90, -90), Vector2(-150, 0)]),
		PackedVector2Array([Vector2(-600, 60), Vector2(-520, 140), Vector2(-400, 60)]), PackedVector2Array([Vector2(300, -60), Vector2(300, 60)]), PackedVector2Array([Vector2(0, 150), Vector2(0, 260)])]
	var many := []
	for line in lines:
		for kind in ["house", "farm", "barn", "church", "block", "mixed"]:
			for how in [{}, {"sides": "left", "gap": "tight"}, {"sides": "right", "gap": "wide"}]:
				var s := scenario()
				checker.check(s, survey())
				var wish: Dictionary = {"kind": "house" if kind == "mixed" else kind, "mixed": kind == "mixed", "seed": 7}.merged(how)
				var all: Array = street.along(line, wish)
				many.append(all.size())
				check(all == street.along(line, wish), "the same wish gives the same houses")
				for i in all.size():
					s.map.buildings["new_%d" % i] = all[i]
				var found: Array = checker.check(s, survey()).filter(func(f): return f.where.contains("new_") or f.level == "error")
				check(found.is_empty(), "nothing wrong with %s %s %s: %s" % [kind, how, line, found.slice(0, 2)])
	check(many[0] >= 14 and many[1] >= 7 and many[2] >= 5 and many[1] < many[0], "both sides, one side, and wide apart: %s" % [many.slice(0, 3)])
	check(many.count(0) < 4 and many.max() < 60, "every line gets some: %s" % [many])
	var s := scenario()
	checker.check(s, survey())
	var row: Array = street.along(PackedVector2Array([Vector2(-100, 300), Vector2(100, 300)]), {"kind": "house", "sides": "left"})
	check(not row.is_empty() and row.all(func(h): return h.at[1] < 300 and h.facing == 180), "on the left of a line to the east is the north, and the doors look at the line: %s" % [row.slice(0, 1)])
	row = street.along(PackedVector2Array([Vector2(100, -200), Vector2(100, -500)]), {"kind": "house", "sides": "right"})
	check(not row.is_empty() and row.all(func(h): return h.at[0] > 100 and h.facing == 270), "and to the north, the right is the east")
	for area in [Rect2(-100, 240, 200, 130), Rect2(-100, 240, 60, 200), Rect2(-100, 240, 20, 20), Rect2(250, -60, 100, 120)]:
		for kind in ["house", "block"]:
			var all: Array = street.inside(area, {"kind": kind, "seed": 3})
			s = scenario()
			for i in all.size():
				s.map.buildings["new_%d" % i] = all[i]
			check(all.all(func(h): return area.grow(1.1).encloses(data.footprint(h))), "all of them in the area")
			check(checker.check(s, survey()).all(func(f): return not f.where.contains("new_")), "and nothing wrong with them")
	check(street.inside(Rect2(-100, 240, 200, 130), {"kind": "house"}).size() >= 16, "an area is well filled: %d" % street.inside(Rect2(-100, 240, 200, 130), {"kind": "house"}).size())
	check(street.along(lines[0], {"kind": "house", "most": 3}).size() == 3, "never more than asked for")
	var took := quickest(1500, func() -> void:
		street.inside(Rect2(-700, -700, 1400, 1400), {"kind": "house", "gap": "tight"})
		street.along(PackedVector2Array([Vector2(-1e6, 0), Vector2(1e6, 3)]), {"kind": "house"}))
	check(took < 1500, "a wish without end has one: %d ms" % took)


func test_against_the_land_that_is_there() -> void:
	var v := survey()
	finds(func(s): s.map.buildings.farmhouse.at = [150, 6], "stands on a road", v)
	finds(func(s): s.map.buildings.farmhouse.at = [305, 30], "stands on a road", v)
	finds(func(s): s.map.buildings.farmhouse.at = [322, 22], "another building", v)
	finds(func(s): s.map.buildings.farmhouse.at = [100, 205], "in the water", v)
	finds(func(s): s.map.buildings.farmhouse.at = [-300, -350], "edge of a plateau", v)
	finds(func(s): s.map.buildings.farmhouse.at = [12, 500], "starting place \"south\"", v)
	finds(func(s): s.map.works.trench_1.points = [[50, 180], [50, 230]], "in the water", v)
	finds(func(s): s.map.works.trench_1.points = [[-320, -350], [-280, -350]], "crosses the edge", v)
	finds(func(s): s.map.works.trench_1.points = [[150, -20], [150, 20]], "cuts through a road", v)
	finds(func(s): s.map["changes"] = {"c": {"at": [0, 100], "damage": 100}}, "no building here", v)
	finds(func(s): s.map["changes"] = {"c": {"at": [320, 20], "damage": 40}}, "Only a block", v)
	finds(func(s): s.map["changes"] = {"c": {"at": [320, 20], "damage": 100, "was": {"kind": "church"}}}, "Another building", v)
	finds(func(s): s.map["changes"] = {"c": {"at": [320, 20], "damage": 100}, "d": {"at": [321, 20], "damage": 0}}, "already changes", v)
	finds(func(s): s.map["changes"] = {"c": {"at": [100, 100], "damage": 100}}, "you added yourself")
	fine(func(s): s.map["changes"] = {"c": {"at": [320, 20], "damage": 100, "was": {"kind": "house", "size": [10, 8]}}}, v, "a good change")
	fine(func(s): s.map["changes"] = {"c": {"at": [320, 20], "gone": true, "keep_yard": true, "was": {"kind": "house", "size": [10, 8]}}}, v, "a house taken away")
	fine(func(s):
		s.map["changes"] = {"c": {"at": [320, 20], "gone": true}}
		s.map.buildings.farmhouse.at = [322, 22], v, "and another on its ground")
	finds(func(s): s.map["changes"] = {"c": {"at": [320, 20]}}, "needs \"damage\" or \"gone\"", v)
	finds(func(s): s.map["changes"] = {"c": {"at": [320, 20], "gone": "yes"}}, "true or false", v)
	finds(func(s): s.map["changes"] = {"c": {"at": [320, 20], "gone": true, "damage": 100}}, "does nothing", v)
	finds(func(s): s.map["land"] = "0123", "looks different", v)
	# Who waits for buildings where none stand waits for ever.
	var waits := func(s, at: Array, radius: float) -> void:
		s.map.code = v.code
		s.places["depot"] = {"at": at, "radius": radius}
		s["events"] = {"gone": {"when": {"all": [{"after": "0:05"}, {"ruined": "depot"}]}, "do": [{"collapse": "depot"}]}}
	finds(func(s): waits.call(s, [-600, 600], 20.0), "never comes true", v)
	finds(func(s): waits.call(s, [-600, 600], 20.0), "nothing comes down", v)
	finds(func(s):
		waits.call(s, [320, 20], 20.0)
		s.map["changes"] = {"c": {"at": [320, 20], "gone": true}}, "never comes true", v)
	var quiet := func(s: Dictionary, look: Dictionary) -> bool:
		return not checker.check(s, look).any(func(f): return f.text.contains("No building stands"))
	for how in [[[320, 20], 3.0, v], [[312, 20], 9.0, v], [[-600, 600], 20.0, {}]]:
		var s := scenario()
		waits.call(s, how[0], how[1])
		check(quiet.call(s, how[2]), "no word about buildings at %s" % str(how[0]))


func test_mistakes_in_the_land() -> void:
	var with := func(change: Callable) -> Callable:
		return func(s):
			s.map["country"] = survey().country
			change.call(s.map.country)
	finds(with.call(func(c): c.towns.mill.at = [700, 0]), "too close to the edge")
	finds(with.call(func(c): c.towns.mill.at = [-100, 0]), "They need at least 270")
	finds(with.call(func(c): c.towns.mill.at = [300, 150]), "runs through the town")
	finds(with.call(func(c): c.towns.ford.at = [-300, -300]), "Towns lie on low ground")
	finds(with.call(func(c): c.rivers.river_1.points[1] = [0, 200]), "ends in the middle")
	finds(with.call(func(c): c.rivers["r"] = {"points": [[-200, -800], [-200, 800]], "width": 20}), "cross. One river")
	fine(with.call(func(c): c.rivers["r"] = {"points": [[-450, 800], [-450, 203]], "width": 20}), {}, "a river that ends in another")
	finds(with.call(func(c): c.rivers.river_1.points = [[-800, 200], [800, 210], [-800, 250], [800, 300]]), "On a map of this size")
	finds(with.call(func(c): c.roads["r"] = {"points": range(12).map(func(i): return [-600 + 1200 * (i % 2), 250 + i * 10])}), "On a map of this size")
	finds(with.call(func(c): c.plateaus.hill.ramps = []), "nobody can get up")
	finds(with.call(func(c): c.plateaus["p"] = {"outline": [[-350, -350], [-200, -350], [-200, -250]], "level": 1, "ramps": [{"at": [-250, -350], "width": 14}]}), "lie on each other")
	finds(with.call(func(c): c.plateaus["p"] = {"outline": [[-350, -350], [-200, -350], [-200, -250]], "level": 2, "ramps": [{"at": [-250, -350], "width": 14}]}), "has to lie on one of level 1")
	fine(with.call(func(c): c.plateaus["p"] = {"outline": [[-450, -450], [-350, -450], [-350, -350]], "level": 2, "ramps": [{"at": [-400, -450], "width": 14}]}), {}, "one on top of the other")
	finds(with.call(func(c): c.plateaus["p"] = {"outline": [[-490, -450], [-350, -450], [-350, -350]], "level": 2, "ramps": [{"at": [-400, -450], "width": 14}]}), "cuts it back")
	finds(with.call(func(c): c.towns.mill = {"kind": "city", "at": [200, 0], "radius": 176}; c.towns.ford = {"kind": "industry", "at": [-300, 0], "radius": 176}), "at least 560")
	finds(with.call(func(c): c.starts.erase("south")), "at least 2")
	finds(with.call(func(c): c.starts.south.at = [0, 209]), "is in the river")
	finds(with.call(func(c): c.starts.south.at = [0, 280]), "too close to the river")
	finds(with.call(func(c): c.starts.south.at = [0, 700]), "too close to the edge")
	finds(with.call(func(c): c.starts.south.at = [250, -300]), "only 206 m apart")
	finds(with.call(func(c): c.roads.road_2.points = [[0, 500], [0, 90]]), "leads nowhere")
	var to_house := scenario()
	with.call(func(c): c.roads.road_2.points = [[0, 500], [0, 90]]).call(to_house)
	to_house.map.buildings = {"last": {"kind": "house", "at": [0, 78], "size": [10, 10], "facing": 0, "floors": 1, "seed": 1}}
	check(not checker.check(to_house, survey()).any(func(f): return f.get("id") == "country.roads.road_2" and f.text.contains("nowhere")), "a road may end at a house")
	finds(with.call(func(c): c.roads.erase("road_1")), "No road leads from the")
	# What the map's own code left so is no news, also once the roads are the maker's.
	var loose := survey()
	loose.country.roads.erase("road_1")
	loose.country.roads["alone"] = {"points": [[-60, 420], [40, 430]]}
	var taken := scenario()
	taken.map["country"] = {"roads": loose.country.roads.duplicate(true)}
	var about_roads := func() -> Array: return checker.check(taken, loose).filter(func(f): return f.text.contains("leads nowhere") or f.text.contains("No road leads")).map(func(f): return f.text)
	check(about_roads.call().is_empty(), "nothing about roads that the map had: %s" % [about_roads.call()])
	taken.map.country.roads["mine"] = {"points": [[100, 420], [160, 430]]}
	check(about_roads.call().size() == 2, "only about both ends of the maker's: %s" % [about_roads.call()])
	# Once the game has looked at the map with that road, it is in the survey as well. It is still the maker's.
	var by_code: Dictionary = loose.country.duplicate(true)
	loose.country.roads["mine"] = taken.map.country.roads.mine
	check(checker.check(taken, loose, by_code).filter(func(f): return f.text.contains("leads nowhere")).size() == 2, "also when the survey knows the road")
	loose.country.roads.erase("mine")
	taken.map.country.roads.clear()
	check(about_roads.call().size() > 0, "and about places that the maker cut off")
	fine(with.call(func(c): c.towns.mill.at = [300, 100]), {}, "a road beside a town")
	fine(with.call(func(c): c.roads["r"] = {"points": [[-300, 0], [-290, -200], [-290, -800]]}), {}, "a road 10 m from a plateau")
	fine(with.call(func(c): c.plateaus["p"] = {"outline": [[-471, -450], [-400, -471], [-350, -450], [-350, -350]], "level": 2, "ramps": [{"at": [-350, -400], "width": 30}]}), {}, "29 m between two levels")
	finds(with.call(func(c): c.plateaus["p"] = {"outline": [[-302, -400], [-200, -400], [-200, -320], [-302, -320]], "level": 1, "ramps": [{"at": [-250, -400], "width": 40}]}), "touch each other")
	# Corners in line with corners of the lower one.
	fine(with.call(func(c):
		c.plateaus.hill.outline = [[-500, -500], [-300, -500], [-280, -400], [-300, -300], [-500, -300], [-520, -400]]
		c.plateaus.hill.ramps = [{"at": [-400, -300], "width": 14}]
		c.plateaus["p"] = {"outline": [[-440, -400], [-400, -440], [-360, -400], [-400, -360]], "level": 2, "ramps": [{"at": [-380, -380], "width": 14}]}), {}, "corners in line")
	finds(with.call(func(c): c.roads.road_2.points = [[0, 500], [0, 190], [20, 260]]), "twice in a short")
	finds(with.call(func(c): c.starts.south.at = [-280, -400]), "too close to the plateau")
	finds(with.call(func(c): c.roads["r"] = {"points": [[-300, 0], [-350, -400]]}), "runs over the edge of the plateau")
	finds(with.call(func(c): c.roads["r"] = {"points": [[-300, 0], [-290, -720]]}), "too close to the plateau")
	finds(with.call(func(c): c.rivers["r"] = {"points": [[30, 800], [30, 203]], "width": 20}; c.roads.road_2.points = [[-90, 500], [0, 240], [80, 0]]), "where it meets another")
	finds(with.call(func(c): c.towns["a"] = {"kind": "town", "at": [0, 0], "radius": 64}; c.towns["b"] = {"kind": "town", "at": [20, 0], "radius": 64}), "Only one town")
	# Only one layer drawn, the others from the code: complaints are pinned to what was drawn.
	finds(func(s): s.map["country"] = {"rivers": {"r": {"points": [[-800, 0], [800, 0]], "width": 20}}}, "runs through the town", survey(), "country.rivers.r")


# --- Pieces and files

func pieces():
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = words
	var p = load(HOME + "format/pieces.gd").new()
	p.setup(reader, checker, load(HOME + "format/writer.gd").new())
	return p


func piece() -> Dictionary:
	return {"format": 1, "name": "Strong point", "about": "A trench and a gun", "works": {
		"trench": {"kind": "trench", "side": "own", "points": [[-20, 0], [20, 0]]}, "gun": {"kind": "gun_nest", "side": "own", "at": [0, 6], "facing": 0}}}


func test_pieces_are_checked() -> void:
	var p = pieces()
	same(p.check(piece()), [], "a good piece")
	var wrong := func(what: Callable, words_: String) -> void:
		var one := piece()
		what.call(one)
		var got: Dictionary = p.from_text(JSON.stringify(one), "x.json")
		check(got.piece.is_empty() and got.found.any(func(f): return f.text.contains(words_)), "missed \"%s\": %s" % [words_, str(got.found)])
	wrong.call(func(o): o.erase("name"), "needs a \"name\"")
	wrong.call(func(o): o.name = 5, "needs a \"name\"")
	wrong.call(func(o): o.name = "   ", "needs a \"name\"")
	wrong.call(func(o): o.about = [], "is a text of")
	wrong.call(func(o): o.format = 2, "has format 2")
	wrong.call(func(o): o.format = "1", "has to be the number 1")
	wrong.call(func(o): o["sides"] = {"own": 1}, "can only name")
	wrong.call(func(o): o.works = {}, "is empty")
	wrong.call(func(o): o.works.gun.side = "west", "no side called")
	wrong.call(func(o): o.works.gun.at = [3000, 0], "away from the middle")
	wrong.call(func(o): o["changes"] = {"c": {"at": [0, 0], "damage": 100}}, "belong to the buildings of one map")
	check(not p.from_text("{ \"format\": 1, ").found.is_empty(), "no JSON")
	check(not p.from_text("[1]").found.is_empty(), "a list")
	check(not p.from_text("").found.is_empty(), "nothing")
	check(p.from_text("[".repeat(3000)).piece.is_empty(), "deep")


func test_pieces_are_kept_and_placed() -> void:
	var folder := "user://map_test/pieces"
	for f in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray(): DirAccess.remove_absolute(folder.path_join(f))
	var p = pieces()
	same(p.list(folder), [], "no folder yet")
	var e = opened()
	var one: Dictionary = e.copy(["works.trench_1", "works.wire_1", "works.nest", "buildings.farmhouse"])
	one.name = "Tränch: 1/2"
	var path: String = p.save(folder, one)
	same(path, folder + "/tr_nch_1_2.json", "its file" + p.why)
	same(p.save(folder, one), folder + "/tr_nch_1_2_2.json", "the second")
	check(one.has("sides") and not p.read(path).piece.has("sides"), "sides are not kept")
	var f := FileAccess.open(folder + "/broken.json", FileAccess.WRITE)
	f.store_string("{")
	f.close()
	var all: Array = p.list(folder)
	same(all.map(func(x): return x.name), ["broken", "Tränch: 1/2", "Tränch: 1/2"], "the list")
	check(all[0].get("broken", false) and not all[0].found.is_empty(), "the broken one is named")
	same(all[1].things, 4, "things in it")
	var ids: Array = e.place(p.read(path).piece, Vector2(200, 200), 90, false, {"own": "east", "enemy": "west"})
	same(ids.size(), 4, "placed")
	same(ids.map(func(id): return e.entry(id).get("side")).count("east"), 3, "the new side")
	fine(func(s): s.map = e.scenario.map, {}, "after placing")
	check(p.read(folder + "/none.json").piece.is_empty(), "a missing file")
	for name in ["con", "NUL", "Com1"]:
		one.name = name
		same(p.save(folder, one), folder + "/piece_%s.json" % name.to_lower(), "a name that Windows keeps for itself")
	one.name = ""
	same(p.save(folder, one), "", "no name")
	check(p.why.contains("name"), "and it says why")


func test_writing_files() -> void:
	var writer = load(HOME + "format/writer.gd").new()
	var s := scenario()
	s.map["country"] = survey().country
	s["odd"] = {"t": "a\"b\\ \n\u0001 ü", "n": [1.0, 2.5, -3, 1e20, 0.1, true, null], "empty": {}, "none": [], "long": range(200).map(func(i): return [i * 7.5, -i])}
	var text: String = writer.to_text(s)
	check(JSON.stringify(JSON.parse_string(text), "", false) == JSON.stringify(JSON.parse_string(JSON.stringify(s, "", false)), "", false), "read again, it is the same, in the same order")
	check(text.contains("\"at\": [0, 8]") and text.contains("[2.5") == false and text.contains("2.5, -3"), "numbers are short")
	check(not Array(text.split("\n")).any(func(l): return l.length() > 150), "no long lines")
	check(text.contains("\"nest\": { \"kind\": \"gun_nest\", \"side\": \"west\", \"at\": [0, 8], \"facing\": 0 }"), "one thing, one line")
	same(writer.to_text(JSON.parse_string(text)), text, "written twice, it is the same")
	same(writer.to_text({}), "{}\n", "nothing")
	var path := "user://map_test/w/s.json"
	check(writer.save(path, s) and writer.save(path, {"a": 1}), "saved over: " + writer.why)
	same(FileAccess.get_file_as_string(path), "{\n  \"a\": 1\n}\n", "the new one")
	check(not FileAccess.file_exists(path + ".part"), "nothing left beside it")
	check(not writer.save(path + "/x.json", {"a": 1}) and writer.why != "", "it says when it can't")
	same(FileAccess.get_file_as_string(path), "{\n  \"a\": 1\n}\n", "and the old one is still there")
	catcher.errors.clear()      # Godot itself complains about the folder that can't be


## Whatever shape the data has, looking at it may not fail.
func test_damaged_maps_break_nothing() -> void:
	try_damaged_maps(5)


func test_damaged_maps_again() -> void:
	try_damaged_maps(6)


func test_damaged_maps_once_more() -> void:
	try_damaged_maps(7)


func try_damaged_maps(number: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	var odd := [null, true, 0, -1, 2.5, 1e300, "", "x", "trench", "block", "west", [], {}, [1], [0, 0], [[]], [[0, 0], [1, 1]], {"a": 1}, {"at": [0, 0]}, -1e300]
	var e = load(HOME + "edit/edits.gd").new()
	for i in 1000:
		var s := scenario()
		s.map["country"] = survey().country
		s.map["changes"] = {"c": {"at": [320, 20], "damage": 100, "was": {"kind": "house", "size": [10, 8]}}, "g": {"at": [320, 20], "gone": true}}
		s.map.country["hills"] = {"h": {"kind": "hill", "points": [[-100, 300], [100, 330]], "width": 140, "height": 12, "top": 10}, "l": {"kind": "hollow", "points": [[0, 300]], "width": 60, "height": 8}}
		s.map.country["lakes"] = {"l": {"kind": "lake", "points": [[-100, -300], [100, -330]], "width": 100, "banks": "reeds"}, "m": {"kind": "marsh", "points": [[500, 0]], "width": 60}}
		s.map.country["fords"] = {"f": {"at": [100, 200], "width": 25}}
		s.map["props"] = {"b": {"kind": "bridge", "points": [[0, 160], [0, 250]]}, "w": {"kind": "stone_wall", "points": [[0, -20], [20, -20]], "tall": 2}, "c": {"kind": "car", "at": [30, 9], "facing": 90}}
		for k in dice.randi_range(1, 4):
			damage(s.map if s.get("map") is Dictionary and dice.randf() < 0.95 else s, dice, odd)
		checker.check(s, survey() if i % 2 == 0 else {})
		for layer in data.layers():
			for n in data.layer_in(s, layer):
				if data.layer_in(s, layer)[n] is Dictionary:
					data.is_hit(layer, data.layer_in(s, layer)[n], Vector2.ZERO, 1.0)
					data.bounds_of(layer, data.layer_in(s, layer)[n])
		data.snap(Vector2.ZERO, s, survey(), {"to": ["point", "trench", "road", "edge", "grid"]})
		if i % 4 == 0:
			var ground = load(HOME + "edit/ground.gd").new()
			ground.setup(data, s, survey())
			ground.around(Vector2(100, 100), 400.0)
			ground.line(Vector2.ZERO, Vector2(300, 300))
		e.setup(data, s)
		var some: Array = e.ids()
		e.move(some, Vector2.ONE)
		e.turn(some, 10, Vector2.ZERO)
		e.mirror(some, Vector2.ZERO)
		e.place(e.copy(some), Vector2.ZERO)
		e.with_parts(some)
		e.remove(some)
		while e.can_undo():
			e.undo()
		if not catcher.errors.is_empty():
			return check(false, "damage %d: %s" % [i, str(s)])
	check(true, "all of them")


func damage(from, dice: RandomNumberGenerator, odd: Array) -> void:
	while from is Dictionary or from is Array:
		if from.is_empty():
			return
		var key = from.keys()[dice.randi() % from.size()] if from is Dictionary else dice.randi() % from.size()
		if (from[key] is Dictionary or from[key] is Array) and not from[key].is_empty() and dice.randf() < 0.85:
			from = from[key]
			continue
		var value = odd[dice.randi() % odd.size()]
		if from is Dictionary and dice.randf() < 0.3:
			from.erase(key)
		else:
			from[key] = value.duplicate(true) if value is Array or value is Dictionary else value
		return


# These stopped the check halfway without a word: what came after them was never looked at.
func test_a_size_of_its_own() -> void:
	var map := {"code": "W2-1C2T-R1H1W1-F-AB12"}
	near(data.half_of(map), 726.0, "the size of the code")
	same(data.across_of(map), 0, "which nobody chose")
	map["across"] = 3200
	near(data.half_of(map), 1597.6, "half of 3.2 km, in the game's steps")
	near(data.half_of(map, {"code": map.code, "half": 726.0}), 1597.6, "whatever an older survey says")
	check(not data.is_map_of({"code": map.code, "half": 726.0}, map), "a survey of the size before is another map")
	fine(func(s) -> void: s.map["across"] = 1500, {}, "a size below the game's largest")
	finds(func(s) -> void: s.map["across"] = 3200, "takes longer to load")
	for wrong in [799, 4001, -5, 1500.5, "3000", null, [], INF]:
		finds(func(s) -> void: s.map["across"] = wrong, "whole metres from 800 to 4000")
	for typed in [["3000", 3000], ["3000 m", 3000], ["3.2 km", 3200], ["3,2", 3200], ["1 km", 1000], ["", 0], ["wide", 0], ["-5", -5000], ["1e99", 0]]:
		same(data.metres_from(typed[0]), typed[1], "typed: " + typed[0])


func test_odd_values_dont_end_the_check() -> void:
	for odd in [{}, [], "x", null, true, INF]:
		var s := scenario()
		s.map["country"] = survey().country
		s.map.country["hills"] = {"h": {"kind": "hill", "points": [[0, 300]], "width": 100, "height": 8}}
		s.map.country["fords"] = {"f": {"at": [100, 200], "width": odd}}
		s.map["changes"] = {"c": {"at": [320, 20], "gone": odd}}
		s.map["props"] = {"b": {"kind": "bridge", "points": [[0, 0]]}}
		check(checker.check(s, {}).any(func(f): return str(f.get("id")) == "props.b"), "%s: the bridge behind it is still looked at" % [odd])
		check(catcher.errors.is_empty(), "%s: no script error" % [odd])


# Buildings, cars and trucks stand square to the map, or the check refuses them.
func test_square_things_turn_by_quarters() -> void:
	var s := scenario()
	s.map["props"] = {"c": {"kind": "car", "at": [30, 9], "facing": 90}, "t": {"kind": "truck", "at": [60, 9], "facing": 0}, "tree": {"kind": "tree", "at": [90, 9]}}
	var e = opened(s)
	for id in ["props.c", "props.t", "buildings.farmhouse"]:
		same(e.turn_step([id]), 90, id)
	check(e.turn_step(["props.tree"]) < 90, "a tree turns freely")


## The largest map the limits allow, with everything in one heap: a stranger's file may not stop the game for long.
# Every few metres of these are something of their own in the game, so a stranger's file may not ask for hundreds of kilometres.
func test_too_much_wall() -> void:
	var says := func(props: Dictionary, what: String) -> bool:
		var s := scenario()
		s.map["props"] = props
		return checker.check(s, {}).any(func(f): return f.level == "error" and f.text.contains(what))
	var zigzag := range(64).map(func(i): return [-500 if i % 2 else 500, -400 + i * 5])
	check(says.call({"a": {"kind": "hedge", "points": zigzag}}, "at most 1000"), "one hedge of 63 km")
	var many := {}
	for i in 5:
		many["w%d" % i] = {"kind": ["stone_wall", "fence", "hedge"][i % 3], "points": [[-450, i * 20], [450, i * 20]]}
	check(says.call(many, "together are 4500 m long, at most 4000"), "five long ones together")
	many.erase("w4")
	check(not says.call(many, "together are"), "four of them are fine")
	var bare := {}
	for i in 25:
		bare["c%d" % i] = {"kind": "clearing", "outline": [[i * 10, 0], [i * 10 + 9, 0], [i * 10, 9]]}
	check(says.call(bare, "25 clearings, at most 24"), "too many clearings")
	bare.erase("c0")
	check(not says.call(bare, "clearings, at most"), "24 are fine")


func test_yards() -> void:
	var house := {"kind": "house", "at": [20, 30], "size": [10, 8], "facing": 90, "seed": 7}
	check(data.yard_of(house).is_empty(), "no yard unless it is asked for")
	for kind in data.YARDS:
		for facing in [0, 90, 180, 270]:
			var e: Dictionary = house.merged({"yard": kind, "facing": facing}, true)
			var parts: Array = data.yard_of(e)
			check(parts.size() > 1 and str(parts) == str(data.yard_of(e.duplicate(true))), "%s comes out the same every time" % kind)
			var own: Rect2 = data.footprint(e)
			var gate: Vector2 = data.point(e.at) + data.direction(facing) * (data.size_of(e).y * 0.5 + data.YARDS[kind].room[1])
			for part in parts:
				var line: PackedVector2Array = data.points_of("props", part)
				check(Array(line).all(func(p: Vector2) -> bool: return not own.has_point(p)), "%s %d: nothing in the house" % [kind, facing])
				check(data.kinds("props").has(part.kind) and data.distance_to_line(line, gate) > 1.2, "%s %d: %s leaves the way in open" % [kind, facing, part.kind])
	for odd in [null, 3, [], "castle", {}]:
		check(data.yard_of(house.merged({"yard": odd}, true)).is_empty(), "nonsense has no yard: %s" % [odd])
	check(data.yard_of({"yard": "garden"}).is_empty() and data.yard_of({"kind": "house", "yard": "garden", "at": [INF, "x"]}).is_empty(), "a house without a place neither")
	var says := func(count: int) -> Array:
		var s := scenario()
		s.map.buildings.clear()
		for i in count:
			s.map.buildings["b%d" % i] = {"kind": "house", "at": [-400 + i % 8 * 40, -400 + i / 8 * 40], "size": [10, 8], "facing": 0, "yard": "garden"}
		return checker.check(s, {}).filter(func(f): return f.text.contains("yard"))
	check(says.call(41).any(func(f): return f.level == "error" and f.text == "41 buildings have a yard, at most 40 can."), "41 yards are too many")
	check(says.call(40).is_empty(), "40 are fine")


func test_streets_with_yards() -> void:
	var street = load(HOME + "edit/street.gd").new()
	street.map_data = data
	street.check = checker
	var s := scenario()
	for n in ["works", "buildings", "craters", "props"]:
		s.map[n] = {}
	checker.check(s, {})
	var line := PackedVector2Array([Vector2(-200, -300), Vector2(200, -300)])
	for area in [false, true]:
		for yard in data.YARDS:
			var how := {"kind": "house", "gap": "tight", "sides": "both", "faces": "road", "road": true, "yard": yard, "yards": 5}
			var houses: Array = street.inside(Rect2(-200, -400, 400, 250), how) if area else street.along(line, how)
			var with: Array = houses.filter(func(e: Dictionary) -> bool: return e.get("yard") == yard)
			check(with.size() == 5 and houses.size() > 5, "%s: five of %d houses have one" % [yard, houses.size()])
			var room: Array = data.YARDS[yard].room
			var clash := false
			for a in houses.size():
				for b in a:
					clash = clash or data.footprint(houses[a]).grow(room[0] - 0.1).intersects(data.footprint(houses[b]).grow(room[0] - 0.1))
			check(not clash, "%s: and room for it" % yard)


func test_bridges() -> void:
	var with := func(props: Dictionary, more := {}) -> Dictionary:
		var s := scenario()
		s.map["country"] = {"rivers": {"r": {"points": [[-300, -500], [-300, 500]], "width": 20}}, "lakes": {"l": {"kind": "marsh", "points": [[300, 300]], "width": 100}}, "roads": {"road": {"points": [[200, 300], [400, 300]], "width": 7}}}
		s.map.country.merge(more, true)
		s.map.props = props
		return s
	var says := func(props: Dictionary, what: String, more := {}) -> bool:
		return checker.check(with.call(props, more), {}).any(func(f): return f.text.contains(what))
	var good := {"kind": "bridge", "points": [[-330, 0], [-270, 0]]}
	for one in ["no water", "far enough", "in the way of this"]:
		check(not says.call({"a": good}, one), "a good bridge: %s" % one)
	check(says.call({"a": {"kind": "bridge", "points": [[-315, 0], [-285, 0]]}}, "doesn't reach far enough"), "one that is too short is told")
	check(says.call({"a": {"kind": "causeway", "points": [[-200, 0], [-150, 0]]}}, "no water under this"), "one on dry land, too")
	check(says.call({"a": {"kind": "bridge", "points": [[-330, 0], [-300, 5], [-270, 0]]}}, "It has 3 points"), "a bridge has no bends")
	check(says.call({"a": {"kind": "bridge", "points": [[-400, 0], [0, 0]]}}, "It is 400 m long, at most 340"), "and an end")
	check(says.call({"a": good, "b": {"kind": "bridge", "points": [[-330, 20], [-270, -20]]}}, "Another bridge is in the way"), "two in one place")
	# Where a road crosses the river it gets a bridge by itself, and nobody needs a survey to know that.
	var over := {"roads": {"road": {"points": [[-500, 0], [-100, 0]], "width": 7}}}
	check(says.call({"a": good}, "gets a bridge by itself", over), "a bridge where a road crosses the river is told without a survey")
	check(not says.call({"a": {"kind": "bridge", "points": [[-330, 60], [-270, 60]]}}, "bridge by itself", over), "one further along isn't")
	check(not says.call({"a": good}, "bridge by itself", {"roads": {"road": {"points": [[-500, 0], [-340, 0]], "width": 7}}}), "and neither is one whose road stops at the bank")
	var known: Array = checker.check(with.call({"a": good}, over), {"country": {}, "bridges": [{"at": [-300, 0]}]})
	check(known.filter(func(f): return f.text.contains("Another bridge is in the way") or f.text.contains("bridge by itself")).size() == 1, "with a survey it is told once")
	known = checker.check(with.call({"a": good}, over), {"country": {}, "bridges": []})
	check(not known.any(func(f): return f.text.contains("bridge by itself")), "and a survey that names no bridge there is believed")
	var knot := {"roads": {}, "rivers": {}}
	for i in 80:
		knot.roads["r%d" % i] = {"points": range(50).map(func(k): return [-300 + (k % 2) * 40 - 20, i + k]), "width": 7}
	for i in 4:
		knot.rivers["r%d" % i] = {"points": range(60).map(func(k): return [-300 + (k % 2) * 30 - 15, i * 20 + k * 2]), "width": 20}
	var crowd := {}
	for i in 16:
		crowd["b%d" % i] = {"kind": "bridge", "points": [[-330, 500 + i * 2], [-270, 0 + i * 2]]}
	var from := Time.get_ticks_msec()
	says.call(crowd, "-", knot)
	var took := Time.get_ticks_msec() - from
	print("  bridges in a knot: %d ms" % took)
	check(took < 8000, "and a knot of roads, rivers and bridges doesn't take long")
	var many := {}
	for i in 17:
		many["b%d" % i] = {"kind": "bridge", "points": [[-330, -450 + i * 30], [-270, -450 + i * 30]]}
	check(says.call(many, "There are 17 bridges and causeways, at most 16."), "too many bridges")
	many.erase("b0")
	check(not says.call(many, "bridges and causeways, at most"), "16 are fine")
	# A road through a marsh.
	check(says.call({}, "no bridge leads over it"), "a road into a marsh is told")
	check(not says.call({"a": {"kind": "causeway", "points": [[230, 300], [370, 300]]}}, "no bridge leads over it"), "not with a causeway under it")
	check(says.call({"a": {"kind": "causeway", "points": [[230, 330], [370, 330]]}}, "no bridge leads over it"), "but with one beside it")
	# Across the water.
	checker.check(with.call({}), {})
	var line: PackedVector2Array = checker.across(PackedVector2Array([Vector2(-298, 40)]))
	check(line.size() == 2 and absf(line[0].y - line[1].y) < 1.0 and line[0].distance_to(line[1]) < 62.0, "one click finds the shortest way: %s" % [line])
	check(not says.call({"a": {"kind": "bridge", "points": Array(line).map(data.to_data)}}, "far enough"), "and that is a good bridge")
	checker.check(with.call({}), {})
	line = checker.across(PackedVector2Array([Vector2(-312, 0), Vector2(-288, 0)]))
	check(line[0].x < -325 and line[1].x > -275 and absf(line[0].y) < 0.01, "ends in the water go on to the banks: %s" % [line])
	check(checker.across(PackedVector2Array([Vector2(0, 0)])).size() == 1, "a click on dry land stays one point")
	check(checker.across(PackedVector2Array()).is_empty(), "nothing stays nothing")


func test_cost() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	for heap in [600.0, 40.0]:
		var spot := func(): return [dice.randf_range(-heap, heap), dice.randf_range(-heap, heap)]
		# As long as a road or river may be, all in knots.
		var tangle := func(count: int, wide: float) -> Array:
			var a: Array = spot.call()
			var w: float = minf(wide, heap)
			return range(count).map(func(_k): return [a[0] + dice.randf_range(-w, w), a[1] + dice.randf_range(-w, w)])
		var s := scenario()
		s.map["country"] = {"roads": {}, "rivers": {}, "woods": {}, "plateaus": {}, "towns": {}, "starts": {}}
		for i in 500:
			var a: Array = spot.call()
			s.map.works["w%d" % i] = {"kind": "trench", "points": [a, [a[0] + 20, a[1] + 5], [a[0] + 40, a[1]]]}
			s.map.craters["c%d" % i] = {"at": a, "radius": 3}
		s.map.craters.erase("hole")
		for n in ["trench_1", "wire_1", "nest"]: s.map.works.erase(n)
		s.map.buildings.clear()
		for i in 200:
			s.map.buildings["b%d" % i] = {"kind": "house", "at": spot.call(), "size": [10, 8], "facing": 0}
		for i in 80:
			s.map.country.roads["r%d" % i] = {"points": tangle.call(50, 90.0)}
		for i in 4:
			s.map.country.rivers["r%d" % i] = {"points": tangle.call(60, 40.0), "width": 20}
		for i in 24:
			var a: Array = spot.call()
			s.map.country.plateaus["p%d" % i] = {"outline": range(30).map(func(k): return [a[0] + 60 * sin(k * TAU / 30), a[1] + 60 * cos(k * TAU / 30)]), "level": 1, "ramps": []}
		for i in 500:
			var a: Array = spot.call()
			s.map.country.woods["w%d" % i] = {"outline": range(15).map(func(k): return [a[0] + 30 * sin(k * TAU / 15), a[1] + 30 * cos(k * TAU / 15)]), "density": 70}
		var from := Time.get_ticks_msec()
		var found: Array = checker.check(s, {})
		var took := Time.get_ticks_msec() - from
		check(not found.any(func(f): return f.text.contains("On a map of this size") or f.text.contains("together have")), "everything in the heap is looked at")
		print("  %d m, %d finds: %d ms" % [heap, found.size(), took])
		check(took < 4000, "a heap of %d m took %d ms" % [heap, took])


# Every road over every lake has to be on a bridge or causeway. As many of all three as a map may have, in one place.
func test_cost_of_roads_over_lakes() -> void:
	var s := scenario()
	s.map = {"code": s.map.code, "country": {"roads": {}, "lakes": {}}, "props": {}}
	for i in 16:
		s.map.props["b%d" % i] = {"kind": "causeway", "points": [[-150, i * 0.1], [150, i * 0.1]]}
	for i in 24:
		s.map.country.lakes["l%d" % i] = {"kind": "lake", "width": 100, "points": range(64).map(func(k): return [k % 2 * 3 - 60 + k, k % 3])}
	for i in 80:
		s.map.country.roads["r%d" % i] = {"points": range(64).map(func(k): return [50 * (1 if k % 2 else -1), 0.01 * k])}
	var from := Time.get_ticks_msec()
	var found: Array = checker.check(s, {})
	var took := Time.get_ticks_msec() - from
	print("  roads over lakes: %d ms" % took)
	check(took < 10000, "it took %d ms" % took)
	check(found.any(func(f): return f.level == "error" and f.text.contains("so much in one place")), "and it says that it's too much")


# In the 3D view the hills are made anew for whatever the land is flat around.
func test_bridges_move_the_hills_in_3d() -> void:
	var s := scenario()
	s.map["country"] = {"hills": {"h": {"kind": "hill", "points": [[0, 0]], "width": 100, "height": 8}}}
	s.map["props"] = {"b": {"kind": "bridge", "points": [[-30, 0], [30, 0]]}, "tree": {"kind": "tree", "at": [9, 9]}}
	var walk = load(HOME + "game/walk.gd").new()
	walk.map_data = data
	walk.edits = opened(s)
	check(walk._moves_hills("props.b"), "a bridge does")
	check(walk._moves_hills("props.gone"), "one that was deleted could have been one")
	check(not walk._moves_hills("props.tree"), "a tree doesn't")
	walk.free()
