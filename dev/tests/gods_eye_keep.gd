extends SceneTree
# Tests of keeping what the host built from above as a scenario (scenario_box/gods_eye/keep.gd). Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/gods_eye_keep.gd [-- a part of a test's name]
# Any script error counts as a failure. The battle is made up: it only consists of what keep.gd is told.

const HOME := "res://scenario_box/"
const HERE := "user://keep_test"

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

var catcher := Catcher.new()
var words := {}
var ran := 0
var bad := 0
var keep: RefCounted
var reader: RefCounted
var live := {}                 # the running scenario, as the engine has it


func _initialize() -> void:
	OS.add_logger(catcher)
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			catcher.errors.clear()
			_remove(HERE)
			_fresh()
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	_remove(HERE)
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func same(a, b, what: String) -> void:
	# JSON makes 2.0 of 2.
	check(JSON.stringify(JSON.parse_string(JSON.stringify([a]))) == JSON.stringify(JSON.parse_string(JSON.stringify([b]))), "%s: %s, and should be %s" % [what, str(a), str(b)])


func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(d))
	DirAccess.remove_absolute(folder)


func _fresh(pack := "res://dev/tests/night_bridge", scenario := "bridge") -> void:
	keep = load(HOME + "gods_eye/keep.gd").new()
	reader = load(HOME + "format/reader.gd").new()
	reader.words_list = words
	reader.open(pack)
	live = reader.for_play(scenario)


# The host does something, and it worked.
func _host(t: float, action: Dictionary, text := "", made := [], undo = [{"a": "x"}]) -> void:
	keep.did(action, {"ok": true, "made": made, "undo": undo, "text": text}, t)


func _place(n: String, t: float, more := {}) -> void:
	live.groups[n] = {"side": "east", "units": ["rifles"], "at": [100, 50], "waits": true, "counted_in": "men"}.merged(more, true)
	_host(t, {"a": "place"}, "Rifle squad placed", [n])


func _write(how: String, state := {}, title := "", scenario := "bridge") -> Dictionary:
	return keep.write(reader, scenario, live, state, how, title, _part, words)


func _part(path: String) -> GDScript:
	var s: GDScript = load(HOME + path)
	return s


# What was written, read again from the disk and checked like any other pack.
func _read(made: Dictionary) -> Dictionary:
	if made.why != "":
		check(false, "it was kept: " + made.why)
		return {}
	var again = load(HOME + "format/reader.gd").new()
	again.words_list = words
	check(again.open(made.folder), "the pack can be opened")
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(again, _part)
	checker.check()
	var stops: Array = checker.stops(made.name)
	check(stops.is_empty(), "it can be played: %s" % str(stops.map(func(f): return [f.where, f.text])))
	_remove(made.folder)
	return again.scenarios.get(made.name, {})


func _state(more := {}) -> Dictionary:
	var groups := {}
	for n in live.groups:
		var sent: bool = live.groups[n].get("waits", false) != true or n.begins_with("eye_")
		groups[n] = {"sent": sent, "owner": "story" if live.groups[n].side == "east" else "player", "men": 6 if sent else 0, "vehicles": 0, "at": [10.0, 20.0] if sent else null,
			"people": live.groups[n].get("people", []).duplicate(), "rides": ""}
	return {"groups": groups, "time": 200.0, "values": {"warned": true}, "stage": "attack", "goals": {"take_bridge": "done", "hold_bridge": "open", "save_orlov": "open"},
		"events": {"opening": {"on": true, "runs": 1}, "counterattack": {"on": true, "runs": 1}, "pressure": {"on": true, "runs": 1}, "they_break": {"on": true, "runs": 0}}}.merged(more, true)


func test_from_the_start() -> void:
	_place("eye_1", 4.0)
	_place("eye_2", 203.4, {"order": {"do": "attack", "at": [40, -120], "radius": 45}})
	_host(203.9, {"a": "say", "text": "They are coming!", "to": "west", "how": "card", "seconds": 6.0}, "Told west", [], null)
	_host(240.0, {"a": "order", "who": ["eye_2"], "do": "move", "at": [5.2, 7.7]}, "Go there")
	_host(241.0, {"a": "order", "who": ["eye_2"], "do": "hold", "place": "bridge", "queue": true}, "Then hold")
	_host(300.0, {"a": "do", "steps": [{"fire": [12, 13], "size": "small"}]}, "Shells", [], null)
	var made := _write("start", {}, "My bridge")
	same(made.left, [], "nothing is left out")
	var s := _read(made)
	same(s.title, "My bridge", "the title")
	check(not s.groups.eye_1.has("waits") and not s.groups.eye_1.has("counted_in"), "what came at once stands there")
	check(s.groups.eye_2.waits, "what came later waits")
	same(s.places[s.groups.eye_2.order.place], {"at": [40, -120], "radius": 45}, "the point of its order is a place")
	same(s.events.eye_03_23["do"], [{"send": "eye_2"}, {"card": "They are coming!", "to": "west", "for": "0:06"}], "both at once in one event")
	same(s.events.eye_03_23.when, {"after": "3:23"}, "at that minute")
	var chain: Array = s.events.eye_04_00["do"]
	check(chain.size() == 2 and chain[0].and_wait and chain[1].place == "bridge" and not chain[1].has("and_wait"), "a queue waits for each order: %s" % str(chain))
	same(s.places[s.events.eye_05_00["do"][0].fire].at, [12, 13], "shells fall where they fell")
	same(s.goals.keys(), reader.scenarios.bridge.goals.keys(), "the goals are as before")


func test_who_leads_and_what_is_said() -> void:
	_place("eye_1", 4.0, {"side": "west"})
	_host(5.0, {"a": "players", "who": ["eye_1"], "on": false}, "Locked")
	_place("eye_2", 60.0, {"side": "west"})
	_host(61.0, {"a": "own", "who": ["eye_2"], "owner": "player"}, "The player leads them")
	_host(70.0, {"a": "players", "who": ["eye_2"], "on": false}, "Locked")
	_host(80.0, {"a": "say", "text": "Hold on!", "from": "Major Lind"}, "Told", [], null)
	live["goals"]["eye_goal_1"] = {"do": "take", "place": "ridge", "text": "Take the ridge, too"}
	_host(90.0, {"a": "goal", "goal": live.goals.eye_goal_1}, "New goal", ["eye_goal_1"])
	_host(95.0, {"a": "side_ai", "side": "west", "on": true}, "The AI leads")
	var made := _write("start")
	same(made.left, ["the AI for a whole side"], "what can't be kept is named")
	var s := _read(made)
	check(s.groups.eye_1.players == false, "locked from the start")
	same(s.events.eye_01_01["do"], [{"owner": "eye_2", "to": "player"}], "handed to the player")
	same(s.events.eye_01_10["do"], [{"may_lead": "eye_2", "on": false}], "and locked later")
	var talk: Dictionary = s.talks[s.events.eye_01_20["do"][0].talk]
	check(talk.lines[0].say == "Hold on!" and s.people[talk.lines[0].who].name == "Major Lind", "by radio, with the name")
	check(s.goals.eye_goal_1.waits, "the goal opens later")
	same(s.events.eye_01_30["do"], [{"start": "eye_goal_1"}], "at its minute")


func test_times_go_on() -> void:
	live["events"]["eye_1"] = {"when": {"after": "5:00"}, "do": [{"card": "Soon"}]}
	live.events["eye_2"] = {"when": {"after": "0:00"}, "do": [{"wait": "2:00"}, {"card": "Now"}]}
	live.events["eye_3"] = {"when": {"all": [{"after": "1:00", "since": "opening"}, {"after": "0:10", "since": "eye_1"}]}, "do": [{"card": "Then"}]}
	_host(150.0, {"a": "trigger"}, "Added", ["eye_1", "eye_2", "eye_3"])
	var state := _state()
	state.events.opening["last"] = 180.0
	state.events["eye_1"] = {"on": true, "runs": 0, "last": -1.0}
	state.events["eye_2"] = {"on": true, "runs": 1, "last": 150.0}
	state.events["eye_3"] = {"on": true, "runs": 0, "last": -1.0}
	state["waiting"] = [{"event": "eye_2", "next": 1, "left": 70.0}]
	var s := _read(_write("now", state))
	same(s.events.eye_1.when, {"after": "1:40"}, "what was to come after five minutes comes sooner")
	check(s.events.eye_2.off, "what has begun doesn't begin again")
	same([s.events.eye_2_rest.when, s.events.eye_2_rest["do"]], [{"after": "1:10"}, [{"card": "Now"}]], "but goes on")
	same(s.events.eye_3.when.all, [{"after": "0:40"}, {"after": "0:10", "since": "eye_1"}], "times since something that has been, and since something to come")
	s = _read(_write("start"))
	check(s.events.eye_1.off and s.events.eye_2.off, "made later, they listen later")
	same(s.events.eye_02_30["do"].size(), 3, "from the minute in which they were made")


func test_what_comes_again_comes_once() -> void:
	live["events"]["eye_1"] = {"when": {"after": "0:00"}, "do": [{"wait": "1:00"}, {"card": "Wave"}], "repeat": {"rest": "3:00", "most": 3}}
	live.events["eye_2"] = {"when": {"after": "2:00"}, "do": [{"card": "Bell"}], "repeat": {"rest": "0:30"}}
	live.events["eye_3"] = {"when": {"half": "guards"}, "do": [{"card": "Twice"}], "repeat": {"rest": "0:10", "most": 2}}
	_host(150.0, {"a": "trigger"}, "Added", ["eye_1", "eye_2", "eye_3"])
	var state := _state()
	state.events["eye_1"] = {"on": true, "runs": 1, "last": 180.0}
	state.events["eye_2"] = {"on": true, "runs": 3, "last": 185.0}
	state.events["eye_3"] = {"on": true, "runs": 2, "last": 100.0}
	state["waiting"] = [{"event": "eye_1", "next": 1, "left": 40.0}]
	var s := _read(_write("now", state))
	same(s.events.eye_1_rest.when, {"after": "0:40"}, "the wave under way")
	same([s.events.eye_1.when, int(s.events.eye_1.repeat.most)], [{"after": "2:40"}, 2], "two more of them, the next one in time")
	same(s.events.eye_2.when, {"after": "0:15"}, "what rests goes on resting")
	check(s.events.eye_3.get("off", false), "what has happened often enough is over")


func test_what_the_host_changed() -> void:
	live["places"]["ridge"] = {"at": [7, 8], "radius": 30}
	_host(20.0, {"a": "place_mark", "name": "ridge", "place": live.places.ridge}, "Moved", ["ridge"])
	live["events"]["pressure"]["name"] = "Mine"
	_host(21.0, {"a": "trigger", "name": "pressure", "event": live.events.pressure}, "Changed", ["pressure"])
	for how in ["start", "now"]:
		var s := _read(_write(how, _state()))
		same(s.places.ridge.at, [7, 8], "a place that the host moved")
		same(s.events.pressure["name"], "Mine", "a trigger that the host changed")


func test_a_skirmish_becomes_a_scenario() -> void:
	reader.scenarios = {"skirmish": {"format": 1, "title": "Skirmish", "map": {"code": ""}, "places": {}, "groups": {}, "events": {}, "ends_by": "events", "wiped_out": "goes_on",
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"host": {"side": "west", "name": "You"}}}}
	live = reader.for_play("skirmish")
	live.groups = {"was_1": {"side": "west", "units": [], "at": [1, 2], "players": true}, "was_2": {"side": "east", "units": [], "at": [90, 2]}}
	var state := _state({"events": {}, "goals": {}, "values": {}, "skirmish": {"code": "", "side": "west", "units": {"was_1": ["rifles:8"], "was_2": ["mg"]}}})
	for how in ["start", "now"]:
		var made := _write(how, state, "", "skirmish")
		check(made.left.size() == 1 and made.left[0].begins_with("the map"), "the player hears that the map is missing")
		var s := _read(made)
		same(s.goals.win.group, "east", "it can be won")
		check(s.groups.was_1.units[0].begins_with("rifles") and s.groups.was_2.units[0].begins_with("mg"), "and everybody is something")


func test_what_was_taken_back_stays_out() -> void:
	_host(20.0, {"a": "order", "who": ["guards"], "do": "attack", "place": "ridge"}, "Attack the ridge")
	_host(30.0, {"a": "order", "who": ["guards"], "do": "move", "place": "road"}, "Go to the road")
	_host(31.0, {"a": "undo"}, "Taken back")
	_host(32.0, {"a": "undo"}, "Taken back")
	_host(33.0, {"a": "redo"}, "Again")
	same(keep.diary(), [{"t": 20.0, "text": "Attack the ridge"}], "undo goes back from the last, redo forward from the first")
	var s := _read(_write("start"))
	check(s.events.has("eye_00_20") and not s.events.has("eye_00_30"), "only what counted")


func test_the_diary() -> void:
	for i in 3:
		_place("eye_%d" % (i + 1), 10.0 + i)
	_host(20.0, {"a": "keep"}, "Kept")
	same(keep.diary(), [{"t": 10.0, "text": "Rifle squad placed", "times": 3}], "the same thing is one line, and keeping isn't in it")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(keep.save()))
	var other = load(HOME + "gods_eye/keep.gd").new()
	other.load_state(saved)
	same(other.diary(), keep.diary(), "it can be saved")


class Mode extends RefCounted:
	var _actions: GDScript = load(HOME + "gods_eye/actions.gd")


# A save is a file. What the host can't have done isn't taken from it, and the rest can still be kept.
func test_a_damaged_diary() -> void:
	_host(20.0, {"a": "order", "who": ["platoon"], "do": "move", "at": [5.0, 7.0]}, "Go there")
	var good: Dictionary = JSON.parse_string(JSON.stringify(keep.save()))
	var damaged := good.duplicate(true)
	for change in [{"at": "x"}, {"do": []}, {"who": [["x"]]}, {"a": "trigger", "event": "x"}, {"a": "many", "actions": ["x"]}, {"a": 5}]:
		var e: Dictionary = good.log[0].duplicate(true)
		e.action.merge(change, true)
		e.a = str(e.action.a)
		damaged.log.push_front(e)
	keep.mode = Mode.new()
	keep.load_state(damaged)
	same(keep.diary().map(func(e): return [e.text, e.get("times", 1)]), [["Go there", 1]], "only what the host can have done is there")
	keep.mode = null
	check(_read(_write("start", {}, "Mended")).title == "Mended", "and it can be kept")


func test_from_now_on() -> void:
	_place("eye_1", 100.0, {"units": ["rifles", "mg", "tank:2"], "order": {"do": "attack", "place": "bridge"}})
	var state := _state()
	state.groups.eye_1.merge({"men": 7, "vehicles": 1}, true)
	state.groups.guards.merge({"men": 0, "at": [1, 1]}, true)
	state.groups.platoon.merge({"men": 9, "people": []}, true)
	var made := _write("now", state)
	var s := _read(made)
	same(s.groups.eye_1.units, ["rifles:5", "mg:2", "tank"], "fewer men and vehicles")
	same(s.groups.eye_1.at, [10, 20], "where they stand")
	check(not s.groups.eye_1.has("waits") and not s.groups.eye_1.has("order"), "there from the start, without the old order")
	check(s.groups.guards.waits, "who fell doesn't come back")
	same(s.groups.platoon.people, [], "a dead man isn't there")
	same(s.groups.platoon.units, ["rifles:5", "rifles:4"], "nine men left")
	check(s.groups.column.waits, "who was still to come may still come")
	check(not s.goals.has("take_bridge") and s.goals.has("hold_bridge") and not s.goals.hold_bridge.has("after"), "a reached goal is gone, the next one is open")
	same(s.stages[0], "attack", "the chapter it was in")
	check(s.events.opening.off and not s.events.pressure.get("off", false), "what ran once is off, what comes again isn't")
	same(s["values"].warned.start, true, "values")
	check(not s.has("briefing"), "no briefing about the beginning")


# A copy has no files beside it. The checker would refuse whatever still names one.
func test_without_recordings_and_music() -> void:
	var raw: Dictionary = reader.scenarios.bridge
	raw["music"] = {"night": {"file": "media/night.ogg", "for": "battle"}}
	raw["endings"] = raw.get("endings", {}).merged({"quiet": {"result": "won", "text": "Quiet.", "voice": "media/quiet.ogg"}})
	raw.events.opening["do"].append({"if": {"after": "0:01"}, "then": [{"music": "night"}, {"next_track": true}, {"music_loudness": 50}, {"card": "On"}]})
	raw.events.opening["do"].append({"music": "none"})
	raw["sounds"] = {"rain": {"file": "media/rain.ogg", "for": "battle", "repeat": true}}
	raw.events.opening["do"].append({"if": {"after": "0:01"}, "then": [{"sound": "rain"}, {"stop_sound": "all"}, {"card": "Off"}]})
	live = reader.for_play("bridge")
	for how in ["start", "now"]:
		_host(5.0, {"a": "say"}, "Told", [], null)
		var made := _write(how, _state())
		check("voices, music, sounds and pictures" in made.left, "%s: named: %s" % [how, made.left])
		var s := _read(made)
		check(not JSON.stringify(s).contains("media/") and not s.has("music") and not s.has("sounds") and not JSON.stringify(s).contains("\"sound\"") and not JSON.stringify(s).contains("stop_sound") and not JSON.stringify(s).contains("\"music") and not JSON.stringify(s).contains("next_track"), how + ": nothing names a file any more")
		if how == "start":
			check(JSON.stringify(s.events.opening).contains("\"card\":\"On\""), "only the music is gone")


func test_every_pack_can_be_kept() -> void:
	for pack in ["res://dev/tests/night_bridge", "res://dev/tests/waves", "res://dev/tests/lookout", "res://dev/tests/roles", "res://dev/tests/two_sides"] \
			+ Array(DirAccess.get_directories_at(HOME + "examples")).map(func(n): return HOME + "examples/" + n):
		_fresh(pack, "")
		if load(HOME + "format/reader.gd").new() == null or reader.scenarios.is_empty():
			continue
		for n in reader.scenarios:
			live = reader.for_play(n)
			var checker = load(HOME + "format/checker.gd").new()
			checker.setup(reader, _part)
			checker.check()
			if not checker.stops(n).is_empty():
				continue
			live = reader.for_play(n)
			keep.begin()
			_place("eye_1", 50.0, {"side": live.sides.keys()[-1]})
			for how in ["start", "now"]:
				var state := _state({"values": {}, "goals": {}, "events": {}, "stage": ""})
				# Half of them fell.
				var i := 0
				for g in state.groups:
					i += 1
					if i % 2 == 0:
						state.groups[g].merge({"men": 0, "vehicles": 0, "people": []}, true)
				var made := _write(how, state, "", n)
				check(made.why == "", "%s %s, %s: %s" % [pack.get_file(), n, how, made.why])
				if made.why == "":
					_read(made)


func test_points_become_places() -> void:
	var made := {"places": {"farm": {"at": [1, 2], "radius": 30}}}
	var steps := [{"put": "a", "at": [10.4, 20], "facing": 90}, {"send": "b", "anew": true, "at": "farm"}, {"lay_mines": [30, 40], "side": "east"}, {"if": {"alive": "a"}, "then": [{"put": "a", "at": [10, 20]}]}, {"order": "a", "do": "move", "at": [50, 60], "radius": 20}]
	for step in steps:
		keep._name_points(made, step)
	check(JSON.stringify(steps) == JSON.stringify([{"put": "a", "at": "eye_spot_1", "facing": 90}, {"send": "b", "anew": true, "at": "farm"}, {"lay_mines": "eye_spot_1_2", "side": "east"}, {"if": {"alive": "a"}, "then": [{"put": "a", "at": "eye_spot_1"}]}, {"order": "a", "do": "move", "place": "eye_spot_1_3"}]), "each step names its place where it wants one: %s" % [steps])
	check(made.places.size() == 4 and made.places.eye_spot_1.at == [10.0, 20.0], "and one spot is one place: %s" % [made.places])


func test_units_shrink() -> void:
	var shrunk: Callable = keep.shrunk
	same(shrunk.call(["rifles"], 8, 0, words, {}), ["rifles:8"], "all")
	same(shrunk.call(["rifles", "rifles"], 1, 0, words, {}), ["rifles:1"], "one")
	same(shrunk.call(["snipers"], 1, 0, words, {}), ["snipers:2"], "a sniper never comes alone")
	same(shrunk.call(["truck", "rifles"], 0, 1, words, {}), ["truck"], "only the truck")
	# As a running battle has them: worked out by the reader.
	var own: Dictionary = reader.unit_types({"unit_types": {"guard": {"from": "rifles", "men": ["rifleman", "gunner", "rifleman"]}, "elite": {"from": "guard"}, "big_truck": {"from": "truck"}}})
	same(shrunk.call(["guard", "elite", "big_truck"], 6, 1, words, own), ["guard:3", "elite:3", "big_truck"], "the scenario's own types, also one made from another")
	same(shrunk.call(["truck"], 2, 0, words, {}), ["rifles:2"], "a crew without a truck")
