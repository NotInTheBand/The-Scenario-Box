extends SceneTree
# Gods Eye View: what the host adds to a running mission is checked, named, undone and told. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/gods_eye_story.gd [-- a part of a test's name]

const HOME := "res://scenario_box/"
const PACK := "res://dev/tests/night_bridge"

var words: Dictionary
var bad := 0
var ran := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


## Stands in for battle.gd and the game: everybody is there, orders are done at once.
class Battle:
	var reader
	var story
	var men := {}
	var parts := []
	var orders := []
	var shown := []
	var lacks := ""
	func engine(): return story
	var called := "bridge"
	func live_source() -> Array: return [reader, called]
	func is_adopted() -> bool: return false
	func live_lacks(_data) -> String: return lacks
	func live_parts(more: Dictionary) -> void: parts.append(more)
	var slow := false
	var _later := []
	func nudge() -> void:
		for m in story.for_game():
			orders.append(m)
			if slow: _later.append(m)
			elif m.m != "end": story.hear({"m": "done", "id": m.id})
		shown.append_array(story.for_screens())
	func late() -> void:
		for m in _later: story.hear({"m": "done", "id": m.id})
		_later.clear()
	func group(n): return {"men": men.get(n, 8), "vehicles": 0, "men_at_start": 8, "vehicles_at_start": 0}
	func inside(_n, _p): return 0
	func time() -> float: return story._m.t
	func side_inside(_n, _p): return 0
	func person(_n): return "well"
	func run(seconds: float) -> void:
		for i in roundi(seconds * 20):
			story.tick(0.05)
			nudge()
	func of(kind: String) -> Array: return orders.filter(func(m): return m.m == kind) + shown.filter(func(m): return m.m == kind)


func _init() -> void:
	OS.add_logger(catcher)
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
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
	check(a == b, "%s: %s, and should be %s" % [what, str(a), str(b)])


func part(path: String): return load(HOME + path)


## [the story, the battle], a second after the start
func begun(pack := PACK, scenario := "bridge", seconds := 1.0) -> Array:
	var b := Battle.new()
	b.called = scenario
	b.reader = part("format/reader.gd").new()
	b.reader.words_list = words
	b.reader.open(pack)
	var checker = part("format/checker.gd").new()
	checker.setup(b.reader, part)
	checker.check()
	b.story = part("story/engine.gd").new()
	if not checker.stops(scenario).is_empty():
		return []
	b.story.setup(b.reader.for_play(scenario), b, {"seats": {"assault": "player"} if pack == PACK else {}})
	b.story.hear({"m": "placed", "missing": []})
	b.run(seconds)
	var story = part("gods_eye/live_story.gd").new()
	story.start(part, b, words)
	return [story, b]


## What the mode does with an action.
func act(o: Array, action: Dictionary) -> Dictionary:
	var actions: GDScript = part("gods_eye/actions.gd")
	return {"ok": false, "why": actions.wrong(action)} if actions.wrong(action) != "" else o[0].call("act_" + action.a, action)


func group(more := {}) -> Dictionary:
	return {"side": "east", "units": ["rifles"], "at": [10, 20], "waits": true}.merged(more, true)


func test_a_trigger_at_a_point() -> void:
	var o := begun()
	var event := {"name": "Ambush", "when": {"enters": [40, 50, 25], "who": "platoon"}, "do": [{"order": "guards", "do": "attack", "place": [40, 50, 25]}]}
	var did: Dictionary = act(o, {"a": "trigger", "event": event})
	check(did.ok, str(did))
	var n: String = did.made[0]
	same(o[0].scenario().places.values().filter(func(p): return p == {"at": [40, 50], "radius": 25}).size(), 1, "one place for both")
	same(o[0].events()[n].name, "Ambush", "its name")
	check(o[0].events()[n].when.contains("Rifle squad"), "a sentence: " + o[0].events()[n].when)
	same(o[0].events()[n].state, "waiting", "its state")
	check(o[1].parts.back().places.size() == 1, "the battle hears of the place")
	var back: Dictionary = act(o, did.undo[0])
	check(back.ok, str(back))
	check(not o[0].events().has(n) and o[0].scenario().places.size() == 4, "undo takes the place along")
	check(act(o, back.undo[0]).ok and o[0].events().has(n) and o[0].scenario().places.size() == 5, "redo brings both back")


func test_mistakes_change_nothing() -> void:
	var o := begun()
	var before := JSON.stringify(o[0].scenario())
	var saved := JSON.stringify(o[1].story.save())
	for event in [{"when": {"gone": "gards"}, "do": []}, {"when": {"gone": "guards"}, "do": [{"order": "nobody", "do": "stop"}]}, {"do": []}, {"when": {"gone": "guards"}, "do": [{"boom": "bridge"}]},
			{"when": 5, "do": 5}, {"when": {"after": 5}, "do": [{"wait": "x"}]}, {"when": {"gone": "guards"}, "do": [{"send": "guards"}]}]:
		var did: Dictionary = act(o, {"a": "trigger", "event": event})
		check(not did.ok and did.why != "", str(event))
	for steps in [[{"explode": "nowhere"}], [{"order": "guards", "do": "move"}], [{"set": "x", "to": 1}], [5], [{"card": "a", "wait": "0:05"}]]:
		check(o[0].do(steps) != "", str(steps))
	check(o[0].add("groups", "eye_1", {"side": "north", "units": ["rifles"], "at": [0, 0]}) != "", "a side that isn't there")
	check(o[0].add("groups", "Eye 1", group()) != "", "a bad name")
	check(act(o, {"a": "trigger", "name": "x", "event": null}).ok == false, "nothing to take away")
	same(JSON.stringify(o[0].scenario()), before, "the scenario")
	same(JSON.stringify(o[1].story.save()), saved, "the engine")
	same(o[1].parts, [], "the battle")


func test_a_group_and_its_orders() -> void:
	var o := begun()
	same(o[0].add("groups", "eye_1", group()), "", "added")
	same(o[0].do([{"send": "eye_1"}]), "", "sent")
	same(o[1].of("send").size(), 1, "at once")
	same(o[0].do([{"order": "eye_1", "do": "move", "place": [70, 80]}, {"fire": [1, 2, 60], "for": "0:10"}]), "", "ordered")
	same(o[1].of("order").back().at, [70, 80], "to a point")
	same([o[1].of("fire")[0].at, o[1].of("fire")[0].radius], [[1, 2], 60], "with its radius")
	same(o[0].scenario().places.size(), 4, "points of the moment leave no places")
	same(o[0].do([{"remove": "eye_1"}]), "", "removed")
	same(o[0].add("groups", "eye_1", group()), "", "back")
	same(o[0].do([{"send": "eye_1"}]), "", "sent once more")
	same(o[1].of("send").size(), 2, "twice in all")


func test_what_is_used_stays() -> void:
	var o := begun()
	o[0].add("groups", "eye_1", group())
	var did: Dictionary = act(o, {"a": "trigger", "event": {"name": "Help", "when": {"gone": "guards"}, "do": [{"send": "eye_1"}]}})
	check(did.ok, str(did))
	same(o[0].take_out("groups", "eye_1"), "This is still used by: Help.", "who uses it")
	same(o[0].add_all({"groups": {"eye_1": null}, "events": {did.made[0]: null}}), "", "both together")


func test_ready_made_steps_of_the_box() -> void:
	var o := begun()
	var did: Dictionary = act(o, {"a": "trigger", "event": {"when": {"half": "guards"}, "do": [{"use": "guard_person", "who": "guards", "near": [5, 5]}]}})
	check(did.ok, str(did))
	o[1].men["guards"] = 2
	o[1].run(1)
	same(o[1].of("order").back().group, "guards", "it runs")


func test_messages() -> void:
	var o := begun()
	check(act(o, {"a": "say", "text": "Hold on", "to": "west", "from": "Colonel"}).ok, "a line")
	o[1].run(4)
	same(o[1].of("line").map(func(m): return [m.who, m.say, m.to]), [["Colonel", "Hold on", "west"]], "with a name that everybody can read")
	check(act(o, {"a": "say", "text": "Again", "from": "Colonel"}).ok, "once more")
	same(o[0].scenario().people.size(), 1, "the same person")
	check(act(o, {"a": "say", "text": "@bridge.title", "how": "card", "seconds": 4.0}).ok, "a title")
	same(o[1].of("card").back().seconds, 4.0, "for as long as asked")
	same(o[1].of("card").back().text, " @bridge.title", "isn't looked up")
	for text in ["", "  ", "x".repeat(500), "a\u202eb"]:
		check(not act(o, {"a": "say", "text": text}).ok, "refused: %d letters" % text.length())
	check(not act(o, {"a": "say", "text": "x", "to": "north"}).ok, "to nobody")


func test_goals() -> void:
	var o := begun()
	var did := act(o, {"a": "goal", "goal": {"text": "Hold the mill", "side": "west", "kind": "story"}})
	check(not did.ok, "a wrong word is refused")
	did = act(o, {"a": "goal", "goal": {"text": "Hold the mill", "side": "west", "do": "hold", "place": [5, 5, 40], "for": "2:00"}})
	check(did.ok, str(did))
	o[1].run(1)
	same(o[1].of("goal").back().text, "Hold the mill", "they see it")
	same(o[0].goals()[did.made[0]], {"text": "Hold the mill", "state": "open", "side": "west", "by_host": true, "ends": {"finish": "", "fail": ""}}, "the host too")
	same(o[0].do([{"finish": did.made[0]}]), "", "done")
	same(o[0].goals()[did.made[0]].state, "done", "is done")
	check(act(o, did.undo[0]).ok, "taken away")
	same(o[1].of("goal").back().state, "gone", "it goes")


func test_undo_right_away() -> void:
	var o := begun()
	o[1].slow = true                       # the answers come later
	o[0].add("groups", "eye_1", group())
	o[0].do([{"send": "eye_1"}])
	same(o[0].take_out("groups", "eye_1"), "", "taken out while they come")
	o[1].late()
	o[1].run(1)
	same(o[0].add("groups", "eye_1", group()), "", "back")
	o[0].do([{"send": "eye_1"}])
	o[1].late()
	o[1].run(1)
	same(o[1].story.why_not("pressure").is_empty(), false, "the story goes on")
	# One of the scenario's own, too.
	var own: Dictionary = o[0].scenario().groups.guards
	same(o[0].do([{"remove": "guards"}]), "", "removed")
	same(o[0].take_out("groups", "eye_1"), "", "and the other")
	o[1].late()
	o[1].run(1)
	same(o[0].add("groups", "guards", own), "", "the same entry again")
	var before: int = o[1].of("send").size()
	same(o[0].do([{"send": "guards"}]), "", "sent")
	same(o[1].of("send").size(), before + 1, "it comes")


func test_steering() -> void:
	var o := begun()
	var act := func(a: Dictionary) -> Dictionary: return act(o, a)
	var did: Dictionary = act.call({"a": "listen", "event": "opening", "on": false})
	same([did.ok, did.undo], [true, [{"a": "listen", "event": "opening", "on": true}]], "off")
	same(o[0].events().opening.state, "off", "state")
	o[1].run(4)
	same(o[1].of("card"), [], "it doesn't come")
	check(act.call({"a": "run", "event": "opening"}).ok, "by hand")
	same(o[1].of("card").size(), 1, "now")
	check(not act.call({"a": "run", "event": "nothing"}).ok, "one that isn't there")
	var why: Array = o[0].why_not("pressure")
	check(why.size() == 1 and not why[0].met, str(why))


func test_turned_off_in_the_countdown() -> void:
	var o := begun()
	var n: String = act(o, {"a": "trigger", "event": {"when": {"after": "0:00"}, "do": [{"wait": "0:04"}, {"card": "Late"}, {"wait": "0:04"}, {"card": "Later"}]}}).made[0]
	o[1].run(1)
	same(o[0].events()[n].state, "running", "it counts down")
	var did := act(o, {"a": "listen", "event": n, "on": false})
	same([did.ok, did.undo], [true, [{"a": "listen", "event": n, "on": true}]], "off")
	o[1].run(6)
	same([o[1].of("card").filter(func(m): return m.text == "Late").size(), o[0].events()[n].state], [0, "off"], "nothing comes")
	act(o, {"a": "listen", "event": n, "on": true})
	o[1].run(5)
	same(o[1].of("card").filter(func(m): return m.text == "Late").size(), 1, "on again it begins anew")
	act(o, {"a": "listen", "event": n, "on": false})
	o[1].run(5)
	same(o[1].of("card").filter(func(m): return m.text == "Later").size(), 1, "what has begun goes on")


func test_a_new_battle_starts_clean() -> void:
	var o := begun()
	o[0].add("groups", "eye_1", group())
	var again := begun()
	o[1].story = again[1].story
	check(not o[0].scenario().groups.has("eye_1"), "nothing is left")
	o[1].story = null
	same(o[0].do([{"card": "x"}]), "No battle is running.", "none")


func test_a_version_that_lacks_something() -> void:
	var o := begun()
	o[1].lacks = "Not in this version."
	same(o[0].do([{"card": "x"}]), "Not in this version.", "said")
	same(o[1].of("card"), [], "and not done")


func test_the_example_is_a_scenario() -> void:
	var o := begun()
	o[0].add("groups", "eye_1", group())
	act(o, {"a": "trigger", "event": {"when": {"enters": [40, 50, 25], "who": "platoon"}, "do": [{"send": "eye_1"}]}})
	act(o, {"a": "say", "text": "Hold on"})
	var reader = o[0]._reader_for(o[0].scenario())
	reader.words_list = words
	var checker = part("format/checker.gd").new()
	checker.setup(reader, part)
	checker.check()
	check(not checker.as_text().contains("error   scenarios/"), checker.as_text())


func test_cost() -> void:
	var o := begun()
	var from := Time.get_ticks_usec()
	for i in 10: o[0].do([{"order": "guards", "do": "move", "place": [i, 5]}])
	print("      %.1f ms for one order" % ((Time.get_ticks_usec() - from) / 10000.0))


func test_what_came_along_goes_along() -> void:
	var o := begun()
	var quick: GDScript = part("gods_eye/quick.gd")
	var about := {"who": ["guards"], "own": "east", "others": "west", "players": "west", "at": null}
	var draft: Dictionary = quick.ready_one("reserve", about)
	same(quick.missing(draft), ["do.0.at"], "one blank is left")
	draft.do[0].at = [300, 40]
	draft.do.append(quick.then_of("say", about, {"say": "More of them!"}))
	draft.do.append(quick.then_of("goal", about, {"goal": "Hold out"}))
	var before := JSON.stringify(o[0].scenario())
	var did := act(o, quick.action(draft, {}))
	check(did.ok, str(did))
	var s: Dictionary = o[0].scenario()
	same([s.groups.size(), s.talks.values().back().lines[0].say, s.goals.values().back().text], [JSON.parse_string(before).groups.size() + 1, "More of them!", "Hold out"], "everything is there")
	var gone := act(o, did.undo[0])
	check(gone.ok, str(gone))
	var after: Dictionary = o[0].scenario()
	same([after.groups.size(), after.goals.size(), after.get("talks", {}).size(), after.places.size()], [JSON.parse_string(before).groups.size(), JSON.parse_string(before).goals.size(), JSON.parse_string(before).get("talks", {}).size(), JSON.parse_string(before).places.size()], "all of it goes")
	did = act(o, gone.undo[0])
	check(did.ok, "again: " + str(did))
	o[1].men["guards"] = 0
	o[1].run(8)
	same(o[1].of("send").size(), 1, "they come")
	same(o[1].of("order").back()["do"], "hold", "with their order")
	check(o[1].of("line").size() == 1 and o[1].of("goal").back().text == "Hold out", "words and goal")
	check(act(o, did.undo[0]).ok, "taken away afterwards")
	same(o[1].of("remove").size(), 0, "those who came stay")


func test_every_ready_made_one() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var about := {"who": ["guards"], "own": "east", "others": "west", "players": "west", "at": [10, 10, 30]}
	var fill := func(draft: Dictionary) -> void:
		for spot in quick.missing(draft):
			var at: PackedStringArray = spot.split(".")
			var entry: Dictionary = draft.when if at[0] == "when" else draft.do[int(at[1])]
			entry[at[-1]] = {"dead": "orlov", "called": "Flare", "done": "take_bridge", "finish": "take_bridge", "card": "Hi", "say": "Hi", "goal": "Go", "from": "x"}.get(at[-1], [5, 5])
	for id in quick.READY:
		var draft: Dictionary = quick.ready_one(id, about)
		fill.call(draft)
		var o := begun()
		var did := act(o, quick.action(draft, {"guards": {"owner": "ai"}}))
		check(did.ok, "%s: %s" % [id, did])
	var o := begun()
	for w in quick.WHENS:
		for t in ["attack"] if w != "sees" else quick.THENS.keys():
			var draft := {"when": quick.when_of(w, about), "do": [quick.then_of(t, about)], "again": "0:10", "who": ["guards"]}
			fill.call(draft)
			var did := act(o, quick.action(draft, {}))
			check(did.ok, "%s, %s: %s" % [w, t, did])
			if did.ok:
				var back: Dictionary = quick.draft_of(o[0].scenario().events[did.made[0]])
				same(quick.missing(back), [], "%s, %s: can be changed" % [w, t])
				check(act(o, {"a": "trigger", "name": did.made[0], "event": quick.action(back, {}).event}).ok, "changed")
				check(act(o, {"a": "trigger", "name": did.made[0], "event": null}).ok, "taken away")
	# Several units get one each.
	var many: Dictionary = quick.action({"when": quick.when_of("half", about.merged({"who": ["guards", "platoon"]}, true)), "do": [{"card": "x"}], "again": null, "who": ["guards", "platoon"]}, {})
	same(many.actions.map(func(a): return a.event.when), [{"half": "guards"}, {"half": "platoon"}], "one each")
	check(part("gods_eye/actions.gd").wrong(many) == "", "the mode takes it")


# The host reads names and never numbers for a place, or a name that the game layer made up.
func test_no_numbers_for_places() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var p: Dictionary = o[0].scenario().places.bridge
	var inside := [p.at[0] + 1.0, p.at[1], 10]
	var beside := [p.at[0] + p.get("radius", 0) + 40.0, p.at[1], 10]
	var bridge: String = o[0]._title("places.bridge")
	var said: Dictionary = act(o, {"a": "do", "steps": [{"fire": beside, "size": "medium"}]})
	check(said.ok and said.text.contains("a place near " + bridge), str(said))
	said = act(o, {"a": "do", "steps": [{"fire": inside, "size": "medium"}]})
	check(said.ok and said.text.contains("on " + bridge), str(said))
	said = act(o, {"a": "do", "steps": [{"fire": [9000.5, 9000, 10], "size": "medium"}]})
	check(not said.ok or said.text.contains("the marked place"), str(said))
	var about := {"who": ["guards"], "own": "east", "others": "west", "players": "west", "at": beside}
	for id in quick.READY:
		var draft: Dictionary = quick.ready_one(id, about)
		for spot in quick.missing(draft):
			var at: PackedStringArray = spot.split(".")
			(draft.when if at[0] == "when" else draft.do[int(at[1])])[at[-1]] = {"called": "Flare", "say": "Hi"}.get(at[-1], beside)
		var did := act(o, quick.action(draft, {}))
		check(did.ok, id + ": " + str(did))
		if not did.ok:
			continue
		var e: Dictionary = o[0].events()[did.made[0]]
		var all := "%s: %s" % [e.when, e.then]
		if OS.get_cmdline_user_args().has("show"):
			print("%s  |  %s" % [all, did.text])
		check(not all.contains("eye_") and not all.contains("eye ") and not all.contains("$") and RegEx.create_from_string("-?[0-9]+\\.?[0-9]*, -?[0-9]").search(all) == null, all)


func test_the_map_says_what_waits_where() -> void:
	var o := begun()
	act(o, {"a": "trigger", "event": {"when": {"enters": [40, 50, 25], "who": "platoon"}, "do": [{"wait": "0:02"}, {"fire": [80, 50, 25], "size": "small"}]}})
	same(o[0].spots().values(), ["Trigger: Artillery", "Artillery"], "both places")
	var n: String = o[0].scenario().events.keys()[-1]
	act(o, {"a": "listen", "event": n, "on": false})
	same(o[0].spots().values(), ["", ""], "nothing for one that is off")
	act(o, {"a": "listen", "event": n, "on": true})
	act(o, {"a": "run", "event": n})
	o[1].run(1)
	same(o[0].spots().values().size(), 2, "still known")
	act(o, {"a": "do", "steps": [{"smoke": [10, 10, 5]}]})
	same(o[0].spots().values().size(), 2, "what is done at once leaves no place")


# The panel hands a group over before it gets an order. The host didn't ask for that step, so nobody tells them about it.
func test_told_the_way_it_was_made() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var draft: Dictionary = quick.ready_one("ambush", {"who": ["guards"], "own": "east", "others": "west", "players": "west", "at": null})
	var did := act(o, quick.action(draft, {"guards": {"owner": "ai"}}))
	var n: String = did.made[0]
	check(o[0].scenario().events[n]["do"].size() == 2, "handed over first")
	check(o[0].events()[n].then.begins_with("order") and not o[0].events()[n].then.contains("hand"), o[0].events()[n].then)


func test_a_switch_named_like_its_trigger() -> void:
	var o := begun(ProjectSettings.globalize_path("res://scenario_box/examples/small_battles"), "last_stand")
	check(o[0].events().mines_north.when.contains("mines north"), str(o[0].events().mines_north))


func test_people_of_the_pack() -> void:
	var o := begun()
	check(o[0].people().orlov.here and not o[0].people().hale.here, str(o[0].people()))
	var did := act(o, {"a": "trigger", "event": {"when": {"dead": "orlov"}, "do": [{"card": "x"}]}})
	check(did.ok and o[0].events()[did.made[0]].when == "Sgt. Orlov is dead", str(o[0].events().values()[-1].when))


# Player orders go before a trigger's, unless the host has said that players can't lead a unit.
func test_players_may_overrule() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var about := {"who": ["platoon"], "own": "west", "others": "east", "players": "west", "at": null}
	var draft: Dictionary = quick.ready_one("fall_back", about)
	draft["do"][0].to = [5, 5, 20]
	var free: Dictionary = quick.action(draft, {"platoon": {"owner": "player"}})
	same(free.event["do"].slice(0, 1), [{"owner": "platoon", "to": "story", "lend": true}], "they may")
	same(quick.draft_of(free.event)["do"].size(), 1, "and the host reads one step")
	check(act(o, free).ok, "added")
	same(quick.action(draft, {"platoon": {"owner": "player", "players": false}}).event["do"].size(), 2, "the box of the host counts when it goes off")
	var wave: Dictionary = quick.ready_one("wave", about)
	wave["do"][0].merge({"at": [5, 5], "place": [9, 9, 20], "side": "west"}, true)
	var made: Dictionary = quick.action(wave, {}, "", ["west"])
	check(made.with.groups.values()[0].players and act(o, made).ok, "reinforcements of the players listen to them")


func test_a_save_with_changes() -> void:
	var o := begun()
	var did := act(o, {"a": "trigger", "event": {"when": {"enters": [40, 50, 25], "who": "platoon"}, "do": [{"fire": [80, 50, 25], "size": "small"}, {"send": "new_group_1"}]}, "with": {"groups": {"new_group_1": group()}}})
	check(did.ok, str(did))
	act(o, {"a": "do", "steps": [{"wait": "1:00"}, {"smoke": [10, 10, 5]}]})
	var state: Dictionary = JSON.parse_string(JSON.stringify(o[1].story.save()))
	var fresh := begun()
	var story = part("gods_eye/live_story.gd").new()
	story.start(part, fresh[1], words)
	var got: Array = story.check_saved(state.live, fresh[1].live_source())
	same(got[1], "", "a good save")
	state.live = got[0]
	fresh[1].story.load_state(state)
	check(fresh[0].events().size() == o[0].events().size(), "known before the first look")
	# As after loading in the game: a story that begins with the loaded engine.
	check(story.events().has(did.made[0]) and story.scenario().places.size() == o[0].scenario().places.size(), "the host's changes are there")
	for damaged in [{}, {"brought": 5}, {"brought": {"eye_x": {}, "taken": {"goals": ["take_bridge"]}, did.made[0]: {"goals": ["take_bridge", 5], "nothing": ["x"], "sides": 5}}}]:
		story.load_state(damaged)
	same(story._brought.values().filter(func(parts): return not parts.is_empty() and parts.values() != [[]]), [], "nothing damaged is taken")
	story.load_state(JSON.parse_string(JSON.stringify(o[0].save())))
	var away: Dictionary = story.act_trigger({"a": "trigger", "name": did.made[0], "event": null})
	check(away.ok and not story.events().has(did.made[0]), str(away))
	same([story.scenario().groups.size(), story.scenario().places.size()], [fresh[1].reader.scenarios.bridge.groups.size(), fresh[1].reader.scenarios.bridge.places.size()], "what came with it goes with it, also after loading")
	# Damaged ones, in every place.
	var good: Dictionary = JSON.parse_string(JSON.stringify(o[1].story.save())).live
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var refused := 0
	for i in 150:
		var bad_one: Dictionary = good.duplicate(true)
		var at = bad_one
		while true:
			var keys: Array = at.keys() if at is Dictionary else range(at.size())
			var key = keys[dice.randi() % keys.size()]
			if (at[key] is Dictionary or at[key] is Array) and not at[key].is_empty() and dice.randf() < 0.85:
				at = at[key]
				continue
			at[key] = [null, 5, "x", {}, [], {"do": 5}, [{}], INF][dice.randi() % 8]
			break
		var answer: Array = story.check_saved(bad_one, fresh[1].live_source())
		if answer[1] != "":
			refused += 1
			continue
		var again := begun()
		var all: Dictionary = JSON.parse_string(JSON.stringify(o[1].story.save()))
		all.live = answer[0]
		again[1].story.load_state(all)
		again[1].run(3)
	check(refused > 60, "%d of 150 refused" % refused)


# A lorry brings men, they are taken away, and it still has to drive off. A save may not end that.
func test_a_save_keeps_the_rest_of_the_steps() -> void:
	var o := begun()
	var did := act(o, {"a": "trigger", "event": {"when": {"after": "9:00"}, "do": [{"send": "new_group_1"}]}, "with": {"groups": {"new_group_1": group()}}})
	check(did.ok, str(did))
	var gone: String = o[0].scenario().events[did.made[0]]["do"][0].send
	check(act(o, {"a": "do", "steps": [{"wait": "0:10"}, {"order": gone, "do": "move", "place": [10, 10]}, {"card": "Still here", "to": "everyone"}]}).ok, "under way")
	o[1].run(1)
	check(act(o, {"a": "trigger", "name": did.made[0], "event": null}).ok and not o[0].scenario().groups.has(gone), "the group is taken away")
	var state: Dictionary = JSON.parse_string(JSON.stringify(o[1].story.save()))
	var fresh := begun()
	var story = part("gods_eye/live_story.gd").new()
	story.start(part, fresh[1], words)
	var got: Array = story.check_saved(state.live, fresh[1].live_source())
	same(got[1], "", "a good save")
	same([got[0].now.size(), got[0].now.values()[0].size()], [1, 3], "every step has its place")
	state.live = got[0]
	fresh[1].story.load_state(state)
	fresh[1].story.tick(15.0)
	check("Still here" in str(fresh[1].story.for_screens()), "what names nobody who is gone still happens")


# Only something taken away, or a word of the Box's own: both have to come back as in the scenario's file.
func test_a_save_is_as_written() -> void:
	for how in ["away", "said"]:
		var o := begun()
		if how == "away":
			var n: String = o[0].events().keys()[0]
			check(act(o, {"a": "trigger", "name": n, "event": null}).ok, "taken away")
		else:
			check(act(o, {"a": "say", "text": "Hold on", "to": "everyone", "how": "line", "from": ""}).ok, "said")
			check(act(o, {"a": "trigger", "event": {"when": {"after": "3:00"}, "do": [{"send": "new_group_1"}]}, "with": {"groups": {"new_group_1": group()}}}).ok, "a trigger")
		var state: Dictionary = JSON.parse_string(JSON.stringify(o[1].story.save()))
		var fresh := begun()
		var story = part("gods_eye/live_story.gd").new()
		story.start(part, fresh[1], words)
		var got: Array = story.check_saved(state.live, fresh[1].live_source())
		state.live = got[0]
		fresh[1].story.live_from_save(got[0])
		check(got[1] == "" and fresh[1].story.is_whole(state), "whole " + got[1])
		fresh[1].story.load_state(state)
		same(JSON.stringify(JSON.parse_string(JSON.stringify(story.scenario())), "", true), JSON.stringify(JSON.parse_string(JSON.stringify(o[0].scenario())), "", true), how)


## The words of a message, or the units that come, can be changed later. Nothing of before stays behind, and undo brings it back.
func test_what_was_made_for_a_trigger_can_be_changed() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var before: Dictionary = o[0].scenario()
	var draft := {"when": {"in": "5:00"}, "do": [{"say": "Go", "from": "Mercer", "to": "west"}, {"bring": ["rifles", "tank"], "side": "west", "at": [5, 6], "do": "attack", "place": [30, 40, 20]},
		{"bring": "rifles", "side": "east", "at": [7, 6], "do": "stop"}, {"goal": "Hold", "side": "west"}], "again": null, "lead": false}
	var did := act(o, quick.action(draft, {}, "", ["west"]))
	check(did.ok, "added: %s" % did.get("why", ""))
	var n: String = did.made[0]
	var one: Dictionary = o[0].scenario()
	var back: Dictionary = quick.draft_of(one.events[n], one)
	same(back.do[1].place, [30, 40, 20], "a place is a point again")
	same(back.do[0], draft.do[0], "the message reads as it was written")
	same([back.do[1].bring, back.do[1].side, back.do[1].at, back.do[1]["do"]], [["rifles", "tank"], "west", [5, 6], "attack"], "the units")
	same(back.do[2], draft.do[2], "those that only wait")
	same([back.do[3], back.when, back.lead, back.do.size()], [draft.do[3], draft.when, false, 4], "goal, time, and whose word goes first")
	same(quick.missing(back), [], "nothing is left open")
	back.do[0].say = "Stop"
	var changed := act(o, quick.action(back, {}, n, ["west"]))
	check(changed.ok, "changed: %s" % changed.get("why", ""))
	var two: Dictionary = o[0].scenario()
	for p in ["talks", "groups", "goals", "people", "places"]:
		same(two[p].size(), one[p].size(), "nothing of before stays in " + p)
	check(str(two.talks).contains("Stop") and not str(two.talks).contains("\"Go\""), "the new words")
	check(act(o, changed.undo[0]).ok, "undone")
	same(quick.draft_of(o[0].scenario().events[n], o[0].scenario()).do[0].say, "Go", "the old words are back")
	same(o[0].scenario().talks.size(), one.talks.size(), "and not the new ones as well")
	check(act(o, {"a": "trigger", "name": n, "event": null}).ok, "taken away")
	for p in ["talks", "groups", "goals", "people", "events"]:
		same(o[0].scenario().get(p, {}).size(), before.get(p, {}).size(), "as before: " + p)
	# A copy stands on its own.
	did = act(o, quick.action(quick.ready_one("help", {"who": ["guards"], "own": "east", "others": "west", "players": "west"}).merged({"do": [{"bring": "rifles", "side": "east", "at": [5, 5], "do": "attack", "place": "$where_they_are"}]}, true), {}))
	check(did.ok, "help: %s" % did.get("why", ""))
	back = quick.draft_of(o[0].scenario().events[did.made[0]], o[0].scenario())
	same(back.do[0].place, "$where_they_are", "where they are then")
	check(act(o, {"a": "trigger", "name": did.made[0], "event": null}).ok, "the first one goes")
	check(act(o, quick.action(back, {})).ok, "and the copy can still be added")
	# Units of a player: whose word goes first.
	var order := {"when": {"after": "0:00"}, "do": [{"order": "platoon", "do": "hold", "place": [1, 2, 20]}, {"card": "x"}], "again": null, "lead": false}
	var groups := {"platoon": {"owner": "player"}}
	check(quick.leads_players(order, groups, []) and not quick.leads_players(order, {"platoon": {"owner": "ai"}}, ["west"]), "asked only where it matters")
	did = act(o, quick.action(order, groups))
	check(did.ok, "locked: %s" % did.get("why", ""))
	o[1].run(0.5)
	check(o[1].of("owner").any(func(m): return m.group == "platoon" and m.who == "story" and not m.get("lend", false)), "the battle hears that they aren't only on loan")
	same([quick.draft_of(o[0].scenario().events[did.made[0]]).lead, quick.draft_of(o[0].scenario().events[did.made[0]]).do.size()], [false, 2], "and the draft still knows")


func test_orders_about_units_that_move() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var before: int = o[0].scenario().places.size()
	var draft := {"when": {"half": "guards"}, "do": [{"order": "guards", "do": "attack", "place": quick.NEAR + "platoon"}, {"fire": quick.NEAR + "platoon", "size": "small"},
		{"bring": "rifles", "side": "east", "at": [5, 5], "do": "attack", "place": "$where_they_are"}], "again": null}
	var did := act(o, quick.action(draft, {}))
	check(did.ok, "added: %s" % did.get("why", ""))
	var all: Dictionary = o[0].scenario()
	same(all.places.size(), before + 2, "one place for each group they go to")
	same(all.places[all.events[did.made[0]]["do"][0].place].around, "platoon", "it moves with them")
	check(o[0].events()[did.made[0]].then.contains("the position of"), o[0].events()[did.made[0]].then)
	var back: Dictionary = quick.draft_of(all.events[did.made[0]], all)
	same([back.do[0].place, back.do[1].fire, back.do[2].place], [quick.NEAR + "platoon", quick.NEAR + "platoon", "$where_they_are"], "and can be changed")
	check(act(o, {"a": "trigger", "name": did.made[0], "event": null}).ok and o[0].scenario().places.size() == before, "nothing is left")


func test_handing_over_and_names_with_an_at() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var side: String = o[0].scenario().groups.platoon.side
	var groups := {"platoon": {"side": side, "owner": "story"}}
	var did := act(o, quick.action({"when": {"called": "@everyone"}, "do": [{"owner": "platoon", "to": "player"}], "again": null}, groups, "", [side]))
	check(did.ok, "a group without a seat, and a button with an at: %s" % did.get("why", ""))
	var back: Dictionary = quick.draft_of(o[0].scenario().events[did.made[0]], o[0].scenario())
	same(back.do, [{"owner": "platoon", "to": "player"}], "changed later it is one step again")


func test_all_usual_ones_are_on_the_screen() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var tab: Dictionary = part("screens/gods_eye/triggers.gd").get_script_constant_map()
	for pair in [[quick.WHENS, tab.WHEN_GROUPS], [quick.THENS, tab.THEN_GROUPS]]:
		var shown := []
		for title in pair[1]:
			shown.append_array(pair[1][title])
		var all: Array = pair[0].keys()
		shown.sort()
		all.sort()
		same(shown, all, "each once")


func test_waves_with_a_pause_and_an_end() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	for pair in [["0:05", "0:10"], ["0:20", "0:05"]]:
		var o := begun()
		var draft := {"when": {"in": pair[0]}, "do": [{"card": "Wave"}], "again": pair[1], "most": 3}
		var did := act(o, quick.action(draft, {}, "", [], 1.0))
		check(did.ok, "added: %s" % did.get("why", ""))
		var n: String = did.made[0]
		var began := []
		var runs := 0
		for i in 700:
			o[1].run(0.1)
			if o[1].of("card").filter(func(m): return m.text == "Wave").size() > runs:
				runs += 1
				began.append((i + 1) * 0.1)
		same(began.size(), 3, "three and no more: %s" % [began])
		if began.size() == 3:
			var first: float = quick._seconds(pair[0])
			var pause: float = quick._seconds(pair[1])
			check(absf(began[0] - first) < 1.3 and absf(began[1] - began[0] - pause) < 0.4 and absf(began[2] - began[1] - pause) < 0.4, "%s from now, then every %s: %s" % [pair[0], pair[1], began])
		same(o[0].events()[n].state, "done", "it is over")
		same(quick.draft_of(o[0].scenario().events[n], o[0].scenario()).most, 3, "and can be changed")


func test_a_copy_of_a_wave_counts_from_now() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var did := act(o, quick.action({"when": {"in": "5:00"}, "do": [{"card": "Wave"}], "again": "1:00"}, {}, "", [], 60.0))
	var event: Dictionary = o[0].scenario().events[did.made[0]]
	same(event.when, {"after": "6:00"}, "a time of the battle")
	same(quick.draft_of(event, {}, 90.0).when, {"in": "4:30"}, "what is left of it")
	same(quick.draft_of(event, {}, 900.0).when, {"in": "1:00"}, "long since: its pause")
	same(quick.draft_of(event).when, {"after": "6:00"}, "told as it is")


func test_a_text_is_never_a_place() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var did := act(o, quick.action({"when": {"called": "near:guards"}, "do": [{"card": "near:guards"}, {"say": "near:guards"}, {"goal": "near:guards", "side": "west"}], "again": null}, {}))
	check(did.ok, did.get("why", ""))
	var event: Dictionary = o[0].scenario().events[did.made[0]]
	same([event.when.called, event["do"][0].card], ["near:guards", "near:guards"], "what was written")


func test_what_went_off_is_told_once() -> void:
	var o := begun()
	var quick: GDScript = part("gods_eye/quick.gd")
	var heard := []
	var run := func(seconds: float) -> void:
		for i in roundi(seconds * 2):
			o[1].run(0.5)
			var went: Dictionary = o[0].went_off()
			if not went.is_empty():
				heard.append([snappedf(o[1].time(), 0.5), went.text])
	run.call(1.0)
	same(heard, [], "nothing of the mission's own")
	var from: float = o[1].time()
	act(o, quick.action({"when": {"in": "0:05"}, "do": [{"card": "Wave"}], "again": "0:10"}, {}))
	run.call(4.0)
	same(heard, [], "the minute before isn't it")
	run.call(30.0)
	same(heard.size(), 1, "once, not with every wave: %s" % [heard])
	check(absf(heard[0][0] - from - 5.0) < 1.1 and heard[0][1].contains("Wave"), str(heard))
	run.call(40.0)
	same(heard.size(), 2, "and again after a minute")
	heard.clear()
	var did := act(o, quick.action({"when": {"half": "guards"}, "do": [{"order": "guards", "do": "attack", "place": "bridge"}], "again": null}, {}))
	run.call(1.0)
	act(o, {"a": "run", "event": did.made[0]})
	run.call(2.0)
	same(heard, [], "whoever pressed knows it")
	did = act(o, quick.action({"when": {"half": "guards"}, "do": [{"order": "guards", "do": "attack", "place": "bridge"}], "again": null}, {}))
	run.call(1.0)
	o[1].men["guards"] = 2
	o[1].run(1.0)
	var went: Dictionary = o[0].went_off()
	check(went.get("text", "").contains("half") and went.who.has("guards"), "who it is about: %s" % went)


func test_what_is_gone_has_no_name() -> void:
	var o := begun()
	var did := act(o, {"a": "trigger", "event": {"when": {"half": "guards"}, "do": [{"send": "eye_group_30"}]}})
	check(not did.ok and not did.why.contains("eye_"), did.get("why", ""))


func test_goals_of_the_host_end_nothing() -> void:
	var o := begun()
	var quick: GDScript = part("gods_eye/quick.gd")
	var did := act(o, {"a": "goal", "goal": {"text": "Rescue the pilot", "side": "west", "do": "story"}})
	var later := act(o, quick.action({"when": {"in": "0:01"}, "do": [{"goal": "Hold the farm", "side": "west"}], "again": null}, {}))
	check(did.ok and later.ok, "added")
	o[1].run(3.0)
	var goals: Dictionary = o[0].goals()
	same(goals[did.made[0]].ends, {"finish": "", "fail": ""}, "the battle goes on")
	same(goals.take_bridge.ends, {"finish": "", "fail": "lost"}, "one of the mission decides")
	o[0].do([{"fail": did.made[0]}, {"fail": goals.keys().filter(func(g): return goals[g].text == "Hold the farm")[0]}])
	o[1].run(12.0)
	check(o[1].story._m.end == null and o[0].goals()[did.made[0]].state == "failed", "failed, and nothing is over")
	o[0].do([{"fail": "take_bridge"}])
	o[1].run(12.0)
	check(o[1].story._m.end != null, "this one ends it")


func test_another_when_leaves_no_step_without_its_place() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var draft: Dictionary = quick.ready_one("help", {"who": ["guards"], "own": "east", "others": "west", "players": "west"})
	quick.fit(draft, ["west", "east"])
	same(draft.do[0].place, "$where_they_are", "it still fits")
	draft.when = {"notices": "guards"}
	draft.do.append({"fire": "$seen_at", "size": "small"})
	quick.fit(draft, ["west", "east"])
	same([draft.do[0].place, draft.do[1].fire], [null, "$seen_at"], "only what is lost is asked for again")
	check("do.0.place" in quick.missing(draft), "as a blank")
	draft.when = {"half": "west"}
	draft.do[0].place = "$where_they_are"
	quick.fit(draft, ["west", "east"])
	same(draft.do[0].place, null, "a whole side is nowhere")


## What the host presses in every mission that comes with the Box, for every kind of group in it.
func test_ready_made_ones_everywhere() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var here := ProjectSettings.globalize_path("res://")
	var strange := RegEx.create_from_string("eye[_ ][a-z]+[_ ][0-9]|new_|\\$|@|-?[0-9.]+, -?[0-9]")
	for pack in ["scenario_box/examples", "scenario_box/starters", "test_scenarios", "dev/tests"].map(func(x): return here.path_join(x)).reduce(func(all, x): return all + ([x] if FileAccess.file_exists(x.path_join("pack.json")) else Array(DirAccess.get_directories_at(x)).map(func(d): return x.path_join(d))), []):
		if not FileAccess.file_exists(pack.path_join("pack.json")):
			continue
		for file in DirAccess.get_files_at(pack.path_join("scenarios")):
			var o := begun(pack, file.get_basename(), 0.05)
			if o.is_empty():
				continue
			var s: Dictionary = o[0].scenario()
			for g in s.get("groups", {}).keys().slice(0, 4):
				var own: String = s.groups[g].side
				var others: String = "east" if own == "west" else "west"
				for id in quick.READY:
					# Nobody fights here, so some missions are over at once.
					if o[1].of("end").size() > 0:
						o = begun(pack, file.get_basename(), 0.05)
					var draft: Dictionary = quick.ready_one(id, {"who": [g] if quick.READY[id].needs == "who" else [], "own": own, "others": others, "players": "west", "at": null})
					for spot in quick.missing(draft):
						var at: PackedStringArray = spot.split(".")
						(draft.when if at[0] == "when" else draft.do[int(at[1])])[at[-1]] = {"called": "Flare %s %s" % [g, id], "say": "Hi", "goal": "Go"}.get(at[-1], [20, 30, 15])
					var did := act(o, quick.action(draft, {g: {"owner": "player"}}, "", ["west"]))
					check(did.ok, "%s/%s, %s for %s: %s" % [pack.get_file(), file, id, g, did.get("why", "")])
					if did.ok:
						var e: Dictionary = o[0].events()[did.made[0]]
						check(strange.search(e.when + ": " + e.then) == null, e.when + ": " + e.then)
						check(act(o, {"a": "run", "event": did.made[0]}).ok, "set off")
						o[1].run(0.5)
						if o[1].of("end").is_empty():
							check(act(o, did.undo[0]).ok, "%s/%s, %s for %s: taken back" % [pack.get_file(), file, id, g])


## Two triggers without names that turn each other on are told in finite words, and quickly also when there are many.
func test_triggers_that_name_each_other() -> void:
	var o := begun()
	var all := ["round_a", "round_b", "round_c", "round_d", "round_e", "round_f", "round_g", "round_h", "round_i"]
	o[0]._raw.events = {}
	for id in all:
		o[0]._raw.events[id] = {"when": {"after": "9:00"}, "do": all.map(func(other): return {"event": other, "on": true})}
	var start := Time.get_ticks_msec()
	var title: String = o[0]._title("events.round_a")
	check(title.contains("9:00") and title.length() < 70, title)
	check(Time.get_ticks_msec() - start < 1000, "it took %d ms" % (Time.get_ticks_msec() - start))
	check(o[0]._tell.event(o[0]._raw.events.round_a).then.length() < 2000, "and the whole trigger")


## The host builds for a long time in one pause and saves there.
func test_a_long_pause_can_be_saved() -> void:
	var o := begun()
	for i in 201:                          # the battle's clock stands still
		if o[0].do([{"card": "x"}]) != "":
			check(false, "refused")
			return
		o[1].story.tick(0.0)               # as `nudge` in battle.gd does
	var state: Dictionary = JSON.parse_string(JSON.stringify(o[1].story.save()))
	var fresh := begun()
	var story = part("gods_eye/live_story.gd").new()
	story.start(part, fresh[1], words)
	same(story.check_saved(state.live, fresh[1].live_source())[1], "", "a good save")


## A message is still being said (or waits for its turn) when the host deletes its trigger and saves.
func test_a_message_outlives_its_trigger_in_a_save() -> void:
	var quick: GDScript = part("gods_eye/quick.gd")
	var o := begun()
	var did := act(o, quick.action({"when": {"in": "0:01"}, "do": [{"say": "Hold on", "from": "Mercer", "to": "west"}], "again": null}, {}))
	check(did.ok, str(did))
	var talk: String = o[0].scenario().events[did.made[0]]["do"][1].talk
	o[1].run(2)
	check(act(o, {"a": "trigger", "name": did.made[0], "event": null}).ok, "the trigger is taken away")
	var state: Dictionary = JSON.parse_string(JSON.stringify(o[1].story.save()))
	check(talk in str([state.speaking, state.queue]), "its message is still on its way")
	var fresh := begun()
	var story = part("gods_eye/live_story.gd").new()
	story.start(part, fresh[1], words, func(kind := "group") -> String: return "eye_%s_90" % kind)
	var got: Array = story.check_saved(state.live, fresh[1].live_source())
	same(got[1], "", "a good save")
	state.live = got[0]
	fresh[1].story.live_from_save(got[0])
	fresh[1].story.load_state(state)
	fresh[1].run(8)                        # script errors here count as failures
	check(not talk in str([fresh[1].story.save().speaking, fresh[1].story.save().queue]), "it is over some time")
	check(act([story, fresh[1]], {"a": "say", "text": "Still there?", "to": "west"}).ok, "said")
	fresh[1].run(20)
	check(fresh[1].of("line").any(func(m): return m.say == "Still there?"), "and people can speak after it")
