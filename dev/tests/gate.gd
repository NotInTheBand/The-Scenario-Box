extends SceneTree
# Tests of gods_eye/gate.gd: what the battle refuses when somebody at another window asks for a change. With the real list of
# actions and a made-up mission.
#   godot --headless --no-header --path . --script dev/tests/gate.gd

const HOME := "res://scenario_box/"
const ALL := ["units", "control", "triggers", "effects", "messages"]
const GOD := {"who": 1, "seat": "scout", "side": "blue", "leader": false}
const OTHER := {"who": 2, "seat": "scout", "side": "blue", "leader": false}
const ABOVE := {"who": 4, "seat": "god", "side": "", "leader": false}
const LEADER := {"who": 3, "leader": true}

var gate
var actions
var mission := {}
var bad := 0
var ran := 0


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, _file, line, _code, why, _e, _t, _b) -> void:
		errors.append("line %d: %s" % [line, why])


func _init() -> void:
	var catcher := Catcher.new()
	OS.add_logger(catcher)
	actions = load(HOME + "gods_eye/actions.gd")
	for m in get_method_list():
		if m.name.begins_with("test_"):
			mission = {"events": {"victory": {}, "eye_event_1": {}}, "goals": {"hold": {}}, "places": {"farm": {}, "eye_place_1": {}}}
			gate = load(HOME + "gods_eye/gate.gd").new()
			gate.setup(actions, load(HOME + "send/parcel.gd").shown, func(): return mission)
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
		print("      " + what)


# "" if it goes through, or the code of the refusal.
func code(action, who := GOD, may := ALL) -> String:
	var answer: Dictionary = gate.look(who, action, may)
	if answer.ok:
		return ""
	check(answer.why is String and answer.why != "", "a reason in words for %s" % str(action).left(80))
	return answer.code


func is_code(action, wanted: String, what: String, who := GOD, may := ALL) -> void:
	var got := code(action, who, may)
	check(got == wanted, "%s: \"%s\" in place of \"%s\"" % [what, got, wanted])


func place(more := {}) -> Dictionary:
	return {"a": "place", "units": ["rifles"], "side": "blue", "at": [10, 20]}.merged(more, true)


func trigger(more := {}) -> Dictionary:
	return {"a": "trigger", "event": {"when": [{"after": "0:10"}], "do": [{"card": "Now"}]}}.merged(more, true)


func test_what_a_window_sends_goes_through() -> void:
	for action in [place(), place({"facing": 90, "owner": "player", "seat": "god"}), {"a": "order", "who": ["alpha", "@412"], "do": "move", "at": [5, 5], "queue": true},
			{"a": "own", "who": ["alpha"], "owner": "player", "seat": "god"}, {"a": "change", "who": ["alpha"], "name": "Red One"}, {"a": "person", "who": ["@7"], "name": "Anna"},
			{"a": "board", "who": ["alpha"], "vehicle": "truck"}, trigger(), trigger({"name": "victory"}), trigger({"with": {"places": {"new_1": {"at": [1, 1]}, "eye_place_1": {}}}}),
			{"a": "trigger", "name": "eye_event_1", "event": null}, {"a": "goal", "goal": {"text": "Hold"}}, {"a": "say", "text": "Hello"}, {"a": "many", "actions": [place(), {"a": "say", "text": "Hi"}]}]:
		is_code(action, "", str(action).left(60))
	var sent := place({"facing": 90})
	check(gate.look(GOD, sent, ALL).action == sent, "nothing about it changes")


func test_shapes_that_make_no_sense() -> void:
	for x in [null, 5, "place", [], {}, {"a": "fly"}, {"a": 3}, {"a": "place"}, place({"more": 1}), place({"at": [1]}), {"a": "many", "actions": [5]}, {"a": "many", "actions": [{"a": "many", "actions": [place()]}]},
			place({"at": Vector2.ZERO}), place({3: 4})]:
		is_code(x, "wrong", str(x).left(60))
	var deep := {}
	for i in 60:
		deep = {"x": deep}
	is_code(trigger({"event": deep}), "wrong", "far too deep")


func test_what_only_the_battle_fills_in() -> void:
	var inner := [place({"was": {}}), place({"name": "alpha"}), place({"people": {}}), {"a": "arrive", "units": ["rifles"], "side": "blue", "at": [1, 1], "gone": ["alpha"]},
		{"a": "arrive", "units": ["rifles"], "side": "blue", "at": [1, 1], "names": ["alpha"]}, {"a": "arrive", "units": ["rifles"], "side": "blue", "at": [1, 1], "were": ["alpha"]},
		{"a": "put", "who": ["alpha"], "at": [1, 1], "back": {}}, {"a": "board", "who": ["alpha"], "vehicle": "truck", "again": true}, {"a": "split", "who": ["alpha"], "name": "bravo"},
		{"a": "person", "who": ["alpha"], "name": "Anna", "person": "anna"}, {"a": "own", "who": ["alpha"], "owner": "ai", "order": {}}, {"a": "own", "who": ["alpha"], "owner": "ai", "lend": true},
		{"a": "unqueue", "who": ["alpha"], "behind": 1, "back": []}, {"a": "heal", "who": ["#412"]}, {"a": "board", "who": ["alpha"], "vehicle": "#4"}]
	for action in inner:
		check(actions.wrong(action) == "", "the list of actions knows it, so the gate has to: %s" % str(action).left(60))
		is_code(action, "wrong", str(action).left(60))
		is_code({"a": "many", "actions": [{"a": "say", "text": "Hi"}, action]}, "wrong", "inside of several: %s" % str(action).left(60))
		is_code(action, "wrong", "the leader's window, too: %s" % str(action).left(60), LEADER)


## Whoever adds a field to an action decides here whether a window may send it.
func test_every_field_was_looked_at() -> void:
	var known := "a units side at facing owner players order name people seat was by from stay gone names were who back vehicle again skill safe ammo person do queue place near radius cover against along rounds for seconds together quiet behind lend on aim event with goal steps text to how title paused actions".split(" ")
	for a in actions.LIST:
		for field in actions.LIST[a]["with"]:
			check(field in known, "\"%s\" in \"%s\" is new: may a window send it? See INNER in gate.gd" % [field, a])
	check(actions.LIST.size() == 31, "%d actions: is a new one for everybody? See LEADER_ONLY in gate.gd" % actions.LIST.size())


func test_names_in_the_mission() -> void:
	is_code(trigger({"name": "made_up"}), "wrong", "a name for something new")
	is_code({"a": "goal", "name": "made_up", "goal": {}}, "wrong", "a goal")
	is_code({"a": "place_mark", "name": "made_up", "place": {}}, "wrong", "a place")
	is_code(trigger({"with": {"places": {"farm": {}}}}), "wrong", "writes over a place of the mission")
	is_code(trigger({"with": {"places": {"eye_place_9": {}}}}), "wrong", "a name that only the battle gives")
	is_code({"a": "do", "steps": [{"card": "Hi"}], "with": {"groups": {"alpha": {}}}}, "wrong", "steps that write over a group")


func test_who_may_what() -> void:
	is_code({"a": "keep", "how": "start"}, "not_yours", "writes to the leader's disk")
	is_code({"a": "time", "paused": true}, "not_yours", "holds everybody up")
	is_code({"a": "many", "actions": [{"a": "time", "paused": true}]}, "not_yours", "the same inside of several")
	is_code({"a": "time", "paused": true}, "", "the leader", LEADER)
	is_code(place(), "not_yours", "without the right", GOD, ["control"])
	is_code(trigger({"event": {"do": [{"explode": "farm"}]}}), "not_yours", "a trigger that does what they may not", GOD, ["triggers"])
	is_code(place(), "not_yours", "the leader keeps to the maker's limits", LEADER, [])
	is_code(place(), "not_yours", "nobody without rights", {}, [])


func test_who_may_end_the_battle() -> void:
	mission.events.victory = {"do": [{"if": [], "then": [{"use": "finale"}]}]}
	mission.own_steps = {"finale": {"do": [{"use": "finale"}, {"end": "won"}]}, "round": {"do": [{"use": "round"}]}}
	var ends := [{"a": "do", "steps": [{"end": "won"}]}, trigger({"event": {"do": [{"if": [], "then": [{"end": "lost"}]}]}}), trigger({"event": {"do": [{"use": "finale"}]}}),
		{"a": "run", "event": "victory"}, {"a": "many", "actions": [place(), {"a": "run", "event": "victory"}]}]
	for action in ends:
		is_code(action, "not_yours", "on a side: %s" % str(action).left(60))
		is_code(action, "not_yours", "a tagged watcher without a role", {"who": 5, "seat": "", "side": ""})
		is_code(action, "", "a role above the sides", ABOVE)
		is_code(action, "", "the leader", LEADER)
	var wakes := [{"a": "listen", "event": "victory", "on": true}, {"a": "do", "steps": [{"event": "victory", "on": true}]}, trigger({"event": {"do": [{"event": "victory"}]}})]
	for action in wakes:
		is_code(action, "not_yours", "waking a trigger that ends the battle: %s" % str(action).left(60))
		is_code(action, "", "a role above the sides wakes it", ABOVE)
	for action in [{"a": "listen", "event": "victory", "on": false}, {"a": "do", "steps": [{"event": "victory", "on": false}]}, {"a": "stop", "event": "victory"}]:
		is_code(action, "", "putting it to sleep: %s" % str(action).left(60))
	is_code({"a": "listen", "event": "eye_event_1", "on": true}, "", "waking any other")
	is_code({"a": "do", "steps": [{"use": "round"}]}, "", "a step that uses itself ends the search")
	is_code({"a": "run", "event": "eye_event_1"}, "", "any other trigger")
	is_code({"a": "trigger", "name": "victory", "event": null}, "", "taking it out ends nothing")


func test_numbers_and_texts() -> void:
	is_code(place({"facing": 1e300}), "wrong", "a huge number")
	is_code(place({"facing": NAN}), "wrong", "no number")
	is_code(trigger({"event": {"do": [{"wait": -1e9}]}}), "wrong", "deep inside")
	var said: Dictionary = gate.look(GOD, {"a": "say", "text": "Hel\u202elo\u200b\nthere"}, ALL)
	check(said.ok and said.action.text == "Hello there", "letters that can't be seen are taken out: %s" % said)
	said = gate.look(GOD, {"a": "say", "text": "Grüße, Zoë, привет"}, ALL)
	check(said.ok and said.action.text == "Grüße, Zoë, привет", "other languages stay: %s" % said)
	is_code(trigger({"with": {"places": {"new_\u200b1": {}}}}), "wrong", "a name that looks like another")


func test_the_purse() -> void:
	gate.took(GOD, 0.1)
	is_code(place(), "", "there is some left")
	gate.took(GOD, 0.2)
	is_code(place(), "busy", "used up")
	is_code(["nonsense"], "busy", "not even looked at")
	is_code(place(), "", "somebody else has their own", OTHER)
	gate.tick(0.5)
	is_code(place(), "busy", "not back yet")
	gate.tick(0.6)
	is_code(place(), "", "back again")
	gate.took(GOD, 60.0)
	gate.tick(21.0)
	is_code(place(), "", "one bad request locks nobody out for long")
	gate.tick(1000.0)
	check(is_equal_approx(gate.left(1), gate.IN_HAND), "nobody saves up more than the purse holds")
	gate.took(LEADER, 60.0)
	is_code(place(), "", "the leader has none", LEADER)
	gate.took(GOD, 60.0)
	gate.begin()
	is_code(place(), "", "a new battle")


func test_one_picture() -> void:
	gate.tick(0.016)
	check(gate.has_room(), "a new picture")
	gate.took(LEADER, 0.05)
	check(not gate.has_room(), "one large request fills it, also the leader's")
	gate.tick(0.016)
	check(gate.has_room(), "the next one")


func test_many_at_once() -> void:
	var many := {"a": "many", "actions": []}
	for i in 12:
		many.actions.append(place())
	is_code(many, "", "twelve")
	many.actions.append(place())
	is_code(many, "wrong", "thirteen")
	is_code(many, "", "the leader may", LEADER)


func test_how_much_one_person_leaves() -> void:
	mission.goals["hold2"] = {}
	for i in 40:
		check(code({"a": "goal", "goal": {}}) == "", "goal %d" % i)
		mission.goals["eye_goal_%d" % i] = {}
		gate.took(GOD, 0.0)
	is_code({"a": "goal", "goal": {}}, "no", "one too many")
	is_code({"a": "goal", "name": "eye_goal_3", "goal": {}}, "", "changing one still works")
	is_code({"a": "goal", "name": "eye_goal_3", "goal": null}, "", "taking one out, too")
	is_code({"a": "goal", "goal": {}}, "", "somebody else has room", OTHER)
	mission.goals.erase("eye_goal_3")
	is_code({"a": "goal", "goal": {}}, "", "room again once one is gone")
	is_code(trigger({"with": {"goals": {"new_1": {}, "new_2": {}}}}), "no", "what comes with a trigger counts")


# All of them are taken back, something is asked for, and then they are done again: none of them may be forgotten meanwhile.
func test_taking_back_and_doing_again_is_no_way_around() -> void:
	for i in 40:
		code({"a": "goal", "goal": {}})
		mission.goals["eye_goal_%d" % i] = {}
		gate.took(GOD, 0.0)
	var goals: Dictionary = mission.goals
	mission.goals = {"hold": {}}
	is_code({"a": "goal", "goal": {}}, "", "there is room while they are gone")
	gate.took(GOD, 0.0)
	mission.goals = goals
	is_code({"a": "goal", "goal": {}}, "no", "they are back, and count")
