extends "res://dev/tests/story.gd"
# Changing a mission while it runs: what the host does in Gods Eye View, as the story engine sees it. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/live.gd [-- a part of a test's name]

var _changes := 0
const OWN := "live_"             # the tests of this file. Those of story.gd run there


func _init() -> void:
	OS.add_logger(catcher)
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_" + OWN) and (only.is_empty() or m.name.contains(only[0])):
			catcher.errors.clear()
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_live_").replace("_", " ")])
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


## A battle under way, with a game layer that says what changes.
func begun(change := {}, start := {}) -> Play:
	return play(change, start, true).run(1.0)


func squad(more := {}) -> Dictionary:
	return {"side": "east", "units": ["rifles"], "at": [100, 0], "waits": true}.merged(more, true)


func test_live_a_trigger_comes_true() -> void:
	var p := begun()
	same(p.e.live_add("events", "eye_1", ev({"enters": "farm", "who": "them"}, [{"card": "They are here"}])), "", "added")
	same(marks(p.run(1)), [], "nobody is there yet")
	p.f.places["them farm"] = 3
	p.f.tell()
	same(marks(p.run(1)), ["They are here"], "it runs")
	same(marks(p.run(5)), ["They are here"], "only once")


func test_live_what_runs_goes_on() -> void:
	var p := begun({"events": {"slow": ev({"after": "0:00"}, [{"wait": "0:05"}, {"card": "slow"}]), "waits": ev({"after": "0:00"}, [{"wait_until": {"half": "them"}}, {"card": "half"}]),
		"used": ev({"after": "0:00"}, [{"card": "used"}])}})
	same(marks(p), ["used"], "before")
	p.e.live_add("events", "eye_1", ev({"after": "0:03"}, [{"card": "new"}]))
	same(marks(p.run(2.5)), ["used", "new"], "the new one, and the old one doesn't run again")
	p.f.men("them", 5)
	p.f.tell()
	same(marks(p.run(4)), ["used", "new", "half", "slow"], "both that were under way end")


func test_live_the_scenario_stays_as_it_was() -> void:
	var s := base()
	s.events["a"] = ev({"after": "0:00"}, [{"card": "a"}])
	s["sums"] = {}
	var before := JSON.stringify(s)
	var p := Play.new()
	p.e = load(HOME + "story/engine.gd").new()
	p.e.setup(s, p.f)
	p.run(1)
	p.e.live_change({"groups": {"eye_1": squad(), "late": null}, "events": {"a": null}, "values": {"n": {"type": "number", "start": 2}}})
	p.e.live_do([{"send": "eye_1"}])
	p.run(1)
	same(JSON.stringify(s), before, "what was handed over")


func test_live_a_group_comes_and_goes() -> void:
	var p := begun({"goals": {"win": {"do": "destroy", "group": "east", "text": "x"}}, "ends_by": "goals"})
	p.e.live_add("groups", "eye_1", squad({"order": {"do": "hold", "place": "farm"}}))
	same(p.orders("send"), [], "it waits")
	p.e.live_do([{"send": "eye_1"}])
	p.take()
	same(p.orders("send").map(func(m): return m.group), ["eye_1"], "it is sent at once, without a tick")
	p.run(0.5)
	same(p.orders("order").map(func(m): return m.group), ["eye_1"], "its first order")
	p.f.men("them", 0)
	p.f.tell()
	p.run(5)
	check(not p.e.ended(), "the new group counts for the goal")
	p.e.live_remove("groups", "eye_1")
	p.take()
	same(p.orders("remove").map(func(m): return m.group), ["eye_1"], "it is taken away")
	p.e.live_add("groups", "eye_1", squad())
	p.e.live_do([{"send": "eye_1"}])
	p.run(1)
	same(p.orders("send").size(), 2, "and comes back")
	p.f.men("eye_1", 0)
	p.f.tell()
	p.run(5)
	check(p.e.ended(), "won when it is gone")
	same(p.shown("end")[0].losses.east.men, 20, "losses")


func test_live_people_come_back() -> void:
	var p := begun({"groups": {"heroes": {"side": "west", "units": ["rifles"], "at": "farm", "people": ["ben"]}}})
	p.e.live_remove("groups", "heroes")
	p.run(0.5)
	p.e.live_add("groups", "heroes", {"side": "west", "units": ["rifles"], "at": "farm", "people": ["ben"], "waits": true})
	p.e.live_do([{"send": "heroes"}])
	p.run(0.5)
	same(p.orders("send").size(), 1, "somebody with a name, after an undo")


func test_live_orders_in_a_pause() -> void:
	var p := begun()
	p.e.live_add("groups", "eye_1", squad())
	p.e.live_do([{"send": "eye_1"}])
	p.take()
	p.e.live_do([{"order": "eye_1", "do": "move", "place": [5, 5]}])
	p.take()
	same(p.orders("order").map(func(m): return [m.group, m.at]), [["eye_1", [5, 5]]], "no tick between both")


func test_live_an_event_is_replaced_or_taken() -> void:
	var p := begun({"events": {"slow": ev({"after": "0:00"}, [{"wait": "0:05"}, {"card": "old"}])}})
	p.e.live_add("events", "slow", ev({"after": "0:03"}, [{"card": "new"}]))
	same(marks(p.run(8)), ["new"], "the old one is over")
	p.e.live_add("events", "eye_1", ev({"after": "0:00"}, [{"wait": "0:02"}, {"card": "never"}]))
	p.run(1)
	p.e.live_remove("events", "eye_1")
	same(marks(p.run(4)), ["new"], "taken while it ran")
	same(p.e.live_remove("events", "nobody") != "", true, "there is no such event")
	p.e.live_add("events", "eye_1", ev({"after": "0:00"}, [{"card": "back"}]))
	same(marks(p.run(1)), ["new", "back"], "undo")


func test_live_the_same_again_changes_nothing() -> void:
	var one := ev({"after": "0:00"}, [{"card": "x"}])
	var p := begun({"events": {"a": one}})
	p.e.live_add("events", "a", one.duplicate(true))
	same(marks(p.run(2)), ["x"], "it isn't new")


func test_live_run_stop_and_listen() -> void:
	var p := begun({"events": {"a": ev({"gone": "them"}, [{"card": "1"}, {"wait": "0:03"}, {"card": "2"}])}})
	same(p.e.live_run("a"), "", "run")
	p.take()
	same(marks(p), ["1"], "at once")
	same(p.e.live_events()[0].running, true, "under way")
	p.e.live_stop("a")
	same(marks(p.run(5)), ["1"], "stopped")
	p.f.men("them", 0)
	p.f.tell()
	same(marks(p.run(2)), ["1"], "and off")
	p.e.live_listen("a", true)
	same(marks(p.run(5)), ["1", "1", "2"], "on again, although it was used up")


func test_live_a_timer_set_off_early() -> void:
	var p := begun()
	p.e.live_add("events", "a", ev({"after": "0:00"}, [{"wait": "1:00"}, {"card": "x"}, {"wait": "0:02"}, {"card": "y"}]))
	p.run(1)
	p.e.live_run("a")
	same(marks(p.run(0.2)), ["x"], "it doesn't wait for its minute")
	p.e.live_run("a")
	same(marks(p.run(0.2)), ["x", "x"], "once more, also without the minute")
	same(marks(p.run(70)).size(), 4, "both go on, and nothing comes later")


func test_live_too_much_stops_only_that() -> void:
	var p := begun({"events": {"mine": ev({"after": "0:05"}, [{"card": "mission"}])}})
	var loop := [{"repeat": [{"repeat": [{"add": "n", "by": 1}], "times": 100}], "times": 100}]
	p.e.live_do(loop)
	p.e.live_add("events", "eye_1", ev({"after": "0:02"}, loop))
	p.run(6)
	same(p.e.report().stopped, "", "the mission goes on")
	same(marks(p), ["mission"], "and its events run")
	same(p.shown("trouble").size(), 2, "the host hears of both")
	same(p.e.live_events().filter(func(x): return x.event == "eye_1")[0].on, false, "it is off")


func test_live_too_many_lists_are_the_hosts() -> void:
	var p := begun({"events": {"mine": ev({"after": "0:20"}, [{"card": "mission"}, {"wait": "0:01"}, {"card": "end"}])}})
	p.e.live_add("events", "eye_1", ev({"after": "0:02"}, [{"repeat": [{"wait": "2:00", "meanwhile": true}], "times": 100}, {"repeat": [{"wait": "2:00", "meanwhile": true}], "times": 100}, {"repeat": [{"wait": "2:00", "meanwhile": true}], "times": 55}]))
	p.run(25)
	same([p.e.report().stopped, marks(p)], ["", ["mission", "end"]], "the mission's event has room")


func test_live_goals() -> void:
	var p := begun({"goals": {"first": {"do": "story", "text": "x"}}, "ends_by": "goals", "events": {"win": ev({"after": "0:05"}, [{"finish": "first"}])}})
	p.e.live_add("goals", "eye_1", {"do": "story", "text": "Get back"})
	p.run(6)
	same(p.shown("goal").map(func(m): return [m.goal, m.state]), [["first", "open"], ["eye_1", "open"], ["first", "done"]], "a new goal is shown")
	check(not p.e.ended(), "and counts")
	p.e.live_remove("goals", "eye_1")
	same(p.run(3).shown("goal").back().state, "gone", "the screens hear that it is gone")
	check(p.e.ended(), "without it, the mission is won")
	same(p.shown("end")[0].goals, {"first": "done"}, "the closing screen doesn't name it")


func test_live_places_reach_everybody() -> void:
	var p := begun()
	p.e.live_change({"places": {"eye_1": {"at": [7, 8], "radius": 20}, "eye_2": {"around": "them", "radius": 9}}})
	p.e.live_do([{"mark": "Here", "place": "eye_1"}, {"look": "hill"}, {"look": "eye_2"}])
	p.f.spots["them"] = [1, 2]
	p.f.spots["eye_2"] = [1, 2]
	p.e.live_do([{"look": "eye_2"}])
	p.take()
	same(p.shown("mark").map(func(m): return [m.get("place"), m.get("at"), m.get("radius")]), [[null, [7, 8], 20]], "as a point")
	same(p.shown("look").map(func(m): return [m.get("place"), m.get("at")]), [["hill", null], [null, [1, 2]]], "one of the mission's own has its name, and one that is nowhere is left out")


func test_live_sums_are_read() -> void:
	var p := begun()
	var script = load(HOME + "format/script.gd").new()
	script.setup(words)
	var sums := {"=n * 2": script.sum("=n * 2"), "=n > 2": script.sum("=n > 2")}
	p.e.live_add("events", "eye_1", ev({"is": "=n > 2"}, [{"card": "three"}]), sums)
	p.e.live_do([{"add": "n", "by": 1}, {"add": "n", "by": "=n * 2"}], "host", sums)
	same(marks(p.run(1)), ["three"], "1 + 2")


func test_live_waiting_in_steps_of_the_moment() -> void:
	var p := begun()
	p.e.live_do([{"wait_until": {"shot_at": "late"}}, {"card": "now"}])
	p.run(1)
	p.f.known["shot_at late"] = true
	p.f.tell()
	same(marks(p.run(1)), ["now"], "the game layer was told what is asked")
	p.run(1)
	same(p.e.save().live.now, {}, "and it is forgotten when it is over")


func test_live_not_before_and_not_after() -> void:
	var p := play({"events": {"over": ev({"after": "0:02"}, [{"end": "won"}])}})
	check(p.e.live_do([{"card": "x"}]) != "", "before the first tick")
	p.run(3)
	check(p.e.live_do([{"card": "x"}]) != "" and p.e.live_add("groups", "eye_1", squad()) != "", "after the end")
	same(marks(p), [], "nothing is shown")


func test_live_changes_are_saved() -> void:
	var change := {"events": {"a": ev({"after": "0:09"}, [{"card": "a"}]), "b": ev({"after": "0:04"}, [{"card": "b"}])}}
	var act := func(p: Play) -> void:
		p.e.live_change({"groups": {"eye_1": squad()}, "places": {"eye_2": {"at": [1, 1], "radius": 5}},
			"events": {"eye_3": ev({"all": [{"alive": "eye_1"}, {"after": "0:06"}]}, [{"card": "c"}, {"wait": "0:02"}, {"order": "eye_1", "do": "hold", "place": "eye_2"}]), "b": null}})
		p.e.live_do([{"send": "eye_1"}, {"wait": "0:05"}, {"card": "d"}])
	var whole := begun(change)
	act.call(whole)
	whole.run(12)
	for at in [0.05, 2.0, 5.5, 7.0]:
		var p := begun(change)
		act.call(p)
		p.run(at)
		var text := JSON.stringify(p.e.save())
		var q := play(change, {}, true)
		q.e.load_state(JSON.parse_string(text))
		q.take()
		q.run(12 - at)
		same(marks(p) + marks(q), marks(whole), "saved after %s seconds" % at)
		var orders := {}
		for m in p.orders("order") + q.orders("order"): orders[int(m.id)] = m.get("place")
		same(orders.values(), whole.orders("order").map(func(m): return m.get("place")), "its orders")


## The random battles of story.gd, with and without sleeping, while the host changes the mission all the time.
func test_live_sleeping_changes_nothing() -> void:
	_changes = 0
	test_sleeping_changes_nothing()
	print("      %d changes" % _changes)


func between(p: Play, dice: RandomNumberGenerator, i: int) -> void:
	if i % 60 != 59 or p.e.ended():
		return
	_changes += 1
	var some := ["e%d" % (dice.randi() % 14), "eye_%d" % (dice.randi() % 4)]
	var one: String = some[dice.randi() % 2]
	match dice.randi() % 9:
		0, 1: p.e.live_add("events", one, random_event(dice))
		2: p.e.live_remove("events", one)
		3: p.e.live_do(random_event(dice)["do"])
		4: p.e.live_run(one)
		5: p.e.live_stop(one)
		6: p.e.live_listen(one, dice.randi() % 2 == 0)
		7: p.e.live_change({"groups": {"eye_g": squad() if dice.randi() % 3 else null}, "places": {"eye_p": {"at": [dice.randi() % 9, 0], "radius": 9}}})
		8: p.e.live_do([{"send": "eye_g"}, {"wait_until": {"half": "eye_g"}, "give_up": "0:09"}, {"add": "n", "by": 1}] if p.e.s.groups.has("eye_g") else [{"remove": "late"}])


## Limits of Gods Eye View pay with a value, and no step of the mission says so. Whatever waits for that can still happen, or the
## battle would end too early.
func test_live_what_waits_for_a_resource_can_happen() -> void:
	for limits in [true, false]:
		var seat := {"side": "west", "name": "One"}
		if limits: seat["gods_eye"] = {"resources": {"men": {"name": "Men"}}, "can": {}}
		var p := begun({"seats": {"one": seat}, "values": {"men": {"type": "number", "start": 60, "least": 0, "most": 60}},
			"events": {"help": ev({"value": "men", "at_most": 50}, [{"card": "{men} left"}, {"send": "late"}])}})
		same(p.e._any_to_come(["late"]), limits, "limits: %s" % limits)
		p.e.live_do([{"add": "men", "by": -12}])
		same(p.e._value("men"), 48, "paid at once, without a tick")
		same(marks(p.run(0.5)), ["{men} left"], "and what waits for it comes true")


func test_live_cost() -> void:
	var events := {}
	for i in 200: events["e%d" % i] = ev({"all": [{"enters": ["hill", "farm"][i % 2], "who": "them"}, {"half": "us"}]}, [{"if": {"alive": "them"}, "then": [{"card": "x"}]}])
	var p := begun({"events": events})
	# The best of ten and fitted to the computer, because other checks run beside this one.
	var best := INF
	for i in 10:
		var from := Time.get_ticks_usec()
		p.e.live_add("events", "eye_%d" % i, ev({"half": "them"}, [{"card": "x"}]))
		best = minf(best, (Time.get_ticks_usec() - from) / 1000.0)
	var limit: float = 20.0 * maxf(1.0, load("res://dev/tests/pace.gd").slowness())
	print("      %.2f ms for one change among 200 events, and %.1f may be" % [best, limit])
	check(best < limit, "%.1f ms" % best)


func test_live_a_call_comes_and_goes() -> void:
	var p := begun()
	var seat: String = p.e.s.seats.keys()[0]
	var event := ev({"called": "Flare"}, [{"card": "Light"}])
	var told := func() -> Array: return p.shown("call").map(func(m): return m.state)
	same(p.e.live_change({"events": {"flare": event}}), "", "added")
	p.run(1)
	same(told.call(), ["ready"], "the button is there")
	same(p.e.live_change({"events": {"flare": null}}), "", "taken away")
	p.run(1)
	same(told.call(), ["ready", "gone"], "and gone with it")
	same(p.e.live_change({"events": {"flare": event}}), "", "back")
	p.run(1)
	p.e.hear({"m": "call", "call": "flare", "seat": seat})
	same(marks(p.run(1)), ["Light"], "and works")
