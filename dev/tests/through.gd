extends SceneTree
# Tests of story/play_through.gd, which plays a mission by itself: every mission that comes with the mod has to come to a good
# end that way, and a mission that can't end has to be found. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/through.gd [-- part of a mission's name]

const HOME := "res://scenario_box/"
const PACKS := ["scenario_box/examples/cold_engine", "scenario_box/examples/face_to_face", "scenario_box/examples/last_truck", "scenario_box/examples/send_somebody", "scenario_box/examples/seven_more", "scenario_box/examples/side_by_side", "scenario_box/examples/small_battles", "scenario_box/examples/up_there",
	"scenario_box/starters", "test_scenarios/test_range", "dev/tests/night_bridge", "dev/tests/two_sides", "dev/tests/roles", "dev/tests/lookout"]
# Four trucks go to and fro there, and which one goes where is for the players to decide.
# In the other one the players only have to stay and fight, and it goes out to meet the enemy.
const TOO_MUCH := ["nine_loads", "one_more_trip"]

var checks := 0
var wrong := 0
var words: Dictionary


func _init() -> void:
	var only := "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	for pack in PACKS:
		var reader = load(HOME + "format/reader.gd").new()
		reader.words_list = reader.read_words(HOME + "format/words.json")
		words = reader.words_list
		reader.with_pieces = true
		check(reader.open("res://" + pack), pack + " can be opened")
		var checker = load(HOME + "format/checker.gd").new()
		checker.setup(reader, func(path): return load(HOME + path))
		checker.check()
		check(not reader.scenarios.is_empty(), pack + " has missions")
		for n in reader.scenarios:
			if only != "" and not n.contains(only):
				continue
			var whole: Dictionary = reader.for_play(n)
			var got := play(whole, {}, reader.words)
			check(got.report.result == "won" or n in TOO_MUCH, "%s: %s after %d s, open: %s" % [n, got.report.ending, got.report.seconds, got.report.goals.keys().filter(func(g): return got.report.goals[g] == "open")])
			check(load(HOME + "story/dry_run.gd").mistakes(got.plan, {"x": whole}).is_empty(), n + ": its plan is one that a file could hold")
			# The plan alone gives the same once more, because the editor plays it anew for every way back.
			var again := play(whole, got.plan, reader.words, false)
			check(again.report.seconds == got.report.seconds and again.report.events == got.report.events, n + ": the plan alone comes to the same")
	if only == "" or only == "hunt":
		test_hunt()
	if only == "":
		test_stuck()
		test_never_ours()
		test_left_over()
		test_walking()
		test_little_time()
	test_ambush()
	test_missed()
	test_led_by_the_story()
	test_stays_where_it_counts()
	test_two_players()
	test_the_last_one_left()
	print("%d checks, %d wrong" % [checks, wrong])
	quit(1 if wrong > 0 else 0)


func play(scenario: Dictionary, with := {}, words_of := func(text): return text, by_itself := true, whose := "") -> Dictionary:
	var plan := {"scenario": scenario.get("id", "x"), "then": [], "answers": {}}.merged(with.duplicate(true), true)
	var dry = load(HOME + "story/dry_run.gd").new()
	var script = load(HOME + "story/play_through.gd")
	script.answer_all(scenario, plan)
	dry.begin(load(HOME + "story/engine.gd").new(), scenario, plan, words, words_of)
	var player = script.new()
	player.side = whose
	player.setup(dry)
	while dry.is_running():
		dry.step()
		if by_itself:
			player.go_on(plan)
	plan.erase("scenario")
	var report: Dictionary = dry.finish()
	return {"report": report, "plan": {"scenario": with.get("scenario", "x")}.merged(plan)}


func small() -> Dictionary:
	return {"name": "Small", "minutes": 10, "map": {"code": "W2-MADE-UP-1"}, "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}},
		"seats": {"first": {"name": "Commander", "side": "west"}}, "places": {"well": {"at": [300, 0], "radius": 30}, "gate": {"at": [150, 0], "radius": 30}},
		"groups": {"squad": {"side": "west", "seat": "first", "units": ["rifles"], "at": [0, 0]}, "guards": {"side": "east", "units": ["rifles"], "at": [300, 0]}},
		"goals": {"take": {"do": "take", "place": "well", "text": "Take the well"}}, "events": {}}


# A goal that only a trigger finishes, and none does.
func test_stuck() -> void:
	var s := small()
	s.goals["never"] = {"do": "story", "text": "Never"}
	var got := play(s)
	check(not got.report.ended or got.report.result != "won", "a mission that can't be won isn't")
	check(got.report.goals.take == "done" and got.report.goals.never == "open", "it does what can be done, and the other goal stays open")


func test_never_ours() -> void:
	var s := small()
	s.groups["friend"] = {"side": "west", "owner": "frozen", "units": ["rifles"], "at": [0, 50]}
	s.goals["never"] = {"do": "story", "text": "Never"}
	s.events = {"lost_them": {"when": {"gone": "friend"}, "do": [{"card": "x"}]}, "bad": {"when": {"enters": "gate", "who": "guards"}, "do": [{"fail": "take"}]}}
	var got := play(s)
	check(not got.plan.then.any(func(x): return x.get("kill") in ["friend", "squad"]), "nobody of ours falls, not even to see what happens then")
	check(got.report.never_ran == ["lost_them", "bad"], "and nothing is set off that loses a goal")


# Whoever wins often leaves an extra goal over, which the same event closes. That is no reason not to win.
func test_left_over() -> void:
	var s := small()
	s.goals = {"home": {"do": "story", "text": "Home"}, "more": {"do": "story", "optional": true, "text": "More"}}
	s.endings = {"well": {"result": "won"}}
	s.events = {"back": {"when": {"enters": "gate", "who": "squad"}, "do": [{"finish": "home"}, {"fail": "more"}, {"end": "well"}]},
		"dropped": {"when": {"enters": "well", "who": "squad"}, "do": [{"fail": "more"}]}}
	var got := play(s)
	check(got.report.ending == "well" and got.report.goals == {"home": "done", "more": "failed"}, "an extra goal that is left over keeps nobody from winning")
	check(got.report.never_ran == ["dropped"], "but it isn't lost for nothing")


# They pass what lies in between, need as long as the way is, and an order of a trigger ends the walk.
func test_walking() -> void:
	var s := small()
	s.events = {"passed": {"when": {"enters": "gate", "who": "squad"}, "do": [{"card": "x"}]}}
	var plan := {"then": [{"at": "0:10", "walk": "squad", "to": "well"}, {"at": "0:20", "kill": "guards"}]}
	var got := play(s, plan, func(text): return text, false)
	check(got.report.events.passed == 1, "a walk passes the places on its way")
	check(got.report.result == "won" and got.report.seconds > 110.0 and got.report.seconds < 135.0, "at 2.5 metres in a second (%s)" % got.report.seconds)
	var mistakes: Callable = load(HOME + "story/dry_run.gd").mistakes
	for to in [[1], ["a", 2], "nowhere", 5, null, [1e9, 0], [NAN, 0]]:
		check(not mistakes.call({"scenario": "x", "then": [{"at": "0:10", "walk": "squad", "to": to}]}, {"x": s}).is_empty(), "\"to\" can't be %s" % [to])
	check(mistakes.call({"scenario": "x", "then": [{"at": "0:10", "walk": "squad", "to": [5, 6.5]}, {"at": "0:12", "walk": "squad", "to": "guards"}]}, {"x": s}).is_empty(), "a point and a group are ways to say where")


# Enemies who drive past ours on their way, and must not get through.
func test_ambush() -> void:
	var s := small()
	s.places["far"] = {"at": [900, 40], "radius": 30}
	s.groups = {"squad": {"side": "west", "seat": "first", "units": ["rifles"], "at": [0, 0]}, "trucks": {"side": "east", "units": ["truck", "truck"], "at": [-600, 40]}}
	s.goals = {"stop": {"do": "destroy", "group": "trucks", "text": "Stop them"}}
	s.events = {"drive": {"when": {"after": "0:10"}, "do": [{"order": "trucks", "do": "hold", "place": "far"}]}, "through": {"when": {"enters": "far", "who": "trucks"}, "do": [{"fail": "stop"}]}}
	var got := play(s, {"travel": "3:00"})
	check(got.report.result == "won" and got.report.events.through == 0, "trucks that drive past an ambush don't get by (%s)" % [got.plan.then])
	check(not got.plan.then.any(func(x): return x.has("walk")), "and nobody runs after them")


# Whom the game's AI leads goes for the players, also in a dry run, as far as a fight would begin.
func test_hunt() -> void:
	var s := small()
	s.groups = {"squad": {"side": "west", "seat": "first", "units": ["rifles"], "at": [0, 0]}, "counter": {"side": "east", "units": ["rifles"], "at": [500, 0], "waits": true},
		"wait": {"side": "east", "owner": "story", "units": ["rifles"], "at": [0, 700]}}
	s.goals = {"stay": {"do": "story", "text": "Stay"}}
	s.events = {"come": {"when": {"after": "0:10"}, "do": [{"send": "counter"}]}}
	for travel in ["distance", "0:30"]:
		var run: RefCounted = load(HOME + "story/dry_run.gd").new()
		run.begin(load(HOME + "story/engine.gd").new(), s, {"travel": travel, "then": [], "answers": {}, "until": "6:00"}, words, func(text): return text)
		while run.is_running():
			run.step()
		var far: float = absf(run.groups.counter.at[0])
		check(far > 50 and far < 70 if travel == "distance" else far == 500.0, "a counterattack comes near, if orders go by distance (%s: %s)" % [travel, far])
		check(run.groups.wait.at == [0, 700], "whom triggers lead waits")
		check(run.seen.filter(func(x): return x.has("hunts")).size() == int(travel == "distance"), "and it is told once")


# Why a trigger that waits in an area never ran.
func test_missed() -> void:
	var review: GDScript = load(HOME + "story/review.gd")
	var s := small()
	s.groups = {"trucks": {"side": "west", "at": [0, 0]}, "raiders": {"side": "east", "at": [200, 60]}}
	s.places = {"cross": {"at": [200, 100], "radius": 30}, "moving": {"around": "trucks", "radius": 30}}
	var tracks := {"trucks": PackedVector2Array([Vector2(0, 0), Vector2(400, 0)]), "raiders": PackedVector2Array([Vector2(200, 80)])}
	check(review.missed(s, {"when": {"enters": "cross", "who": "west"}}, tracks) == {"who": "west", "place": "cross", "far": 70.0}, "70 m were missing, on the way and not at its ends")
	check(review.missed(s, {"when": {"all": [{"after": "1:00"}, {"enters": "cross", "who": "trucks"}]}}, tracks).get("far") == 70.0, "also as one of several conditions")
	check(review.missed(s, {"when": {"enters": "cross", "who": "east"}}, tracks).is_empty(), "somebody was near enough, so it is something else")
	for odd in [null, {}, {"when": []}, {"when": {"enters": "moving", "who": "west"}}, {"when": {"enters": "nowhere", "who": "west"}}, {"when": {"enters": "cross", "who": {}}}, {"when": {"after": "1:00"}}]:
		check(review.missed(s, odd, tracks).is_empty(), "nothing is said about %s" % [odd])


# Trucks that the story sends once the guards are gone don't drive off before, although the goal is about them.
func test_led_by_the_story() -> void:
	var s := small()
	s.groups["trucks"] = {"side": "west", "owner": "story", "units": ["truck"], "at": [0, 60]}
	s.goals = {"clear": {"do": "destroy", "group": "guards", "text": "Clear the way"}, "home": {"do": "reach", "group": "trucks", "place": "gate", "text": "Bring the trucks to the gate"}}
	s.events = {"off_they_go": {"when": {"gone": "guards"}, "do": [{"order": "trucks", "do": "move", "place": "gate"}]}}
	var got := play(s)
	check(not got.plan.then.any(func(x): return x.get("walk") == "trucks") and got.report.events.off_they_go == 1 and got.report.result == "won", "whom the story sends isn't moved before: %s" % [got.plan.then])
	# Without a trigger that sends them, somebody has to.
	s.events = {}
	got = play(s)
	check(got.plan.then.any(func(x): return x.get("walk") == "trucks") and got.report.result == "won", "whom nobody sends is moved")


func test_stays_where_it_counts() -> void:
	var s := small()
	s.places["home"] = {"at": s.groups[s.groups.keys().filter(func(n): return s.groups[n].side == "west")[0]].at, "radius": 50}
	s.goals = {"clear": {"do": "destroy", "group": "guards", "text": "Beat them"}}
	s.events = {"they_come": {"when": {"after": "0:20"}, "do": [{"order": "guards", "do": "attack", "place": "home"}]},
		"fallen": {"when": {"holds": "home", "side": "east"}, "stays_true": "0:20", "do": [{"end": "lost"}]}}
	var got := play(s)
	check(got.report.result == "won" and not got.plan.then.any(func(x): return x.has("walk")), "nobody leaves a place that mustn't fall: %s" % [got.plan.then])
	# If they never come, somebody has to go.
	s.events.erase("they_come")
	got = play(s)
	check(got.report.result == "won" and got.plan.then.any(func(x): return x.has("walk")), "but not for ever: %s" % [got.plan.then])


# Two players against each other. It plays for one of them, so it never moves the other's men, and it doesn't leave the place that
# it has to hold only because something else could still happen elsewhere.
# A clock that leaves no time for a fight on the way.
func test_little_time() -> void:
	var review = load(HOME + "story/review.gd")
	var s := {"events": {"up": {"when": {"any": [{"ran_out": "clock"}]}, "do": [{"end": "lost"}]}, "wave": {"when": {"ran_out": "next"}, "do": []}}}
	var report := {"ended": true, "result": "won", "seconds": 500.0, "counting": ["next", "clock"], "values": {"clock": 35, "next": 5}}
	var loses := func(n: String) -> bool: return n == "up"
	check(review.little_time(s, report, loses) == ["clock", 35], "only the clock that loses the mission is short")
	report["values"]["clock"] = 150
	check(review.little_time(s, report, loses).is_empty(), "enough time says nothing")


func test_two_players() -> void:
	var s := small()
	for side in s.sides:
		s.sides[side] = {"led_by": "players"}
	s.places["town"] = {"at": [150, 100], "radius": 50}
	s.places["mill"] = {"at": [0, 300], "radius": 40}
	s.goals = {}
	s.events = {}
	for side in ["west", "east"]:
		s.goals[side + "_holds"] = {"side": side, "do": "hold", "place": "town", "for": "4:00", "text": "Hold the town"}
		s.events[side + "_mill"] = {"when": {"holds": "mill", "side": side}, "do": [{"card": "The mill"}]}
	for side in ["west", "east"]:
		var got := play(s, {}, func(text): return text, true, side)
		var walks: Array = got.plan.then.filter(func(x): return x.has("walk"))
		check(got.report.winner == side, "%s can win: %s" % [side, got.report])
		check(walks.size() == 1 and s.groups[walks[0].walk].side == side, "and only moves its own, once: %s" % [walks])


func test_the_last_one_left() -> void:
	var s := small()
	s.sides["north"] = {}
	s.places["camp"] = {"at": [-150, 100], "radius": 40}
	s.groups["northern"] = {"side": "north", "units": ["rifles"], "at": "camp"}
	s.goals = {}
	s.events = {}
	for side in s.sides:
		s.sides[side] = {"led_by": "players"}
		s.goals["last_" + side] = {"side": side, "do": "story", "text": "Be the last one left"}
	for side in s.sides:
		var got := play(s, {}, func(text): return text, true, side)
		check(got.report.winner == side, "%s can be the last one left: %s" % [side, got.report])


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		wrong += 1
		printerr("WRONG  " + what)
