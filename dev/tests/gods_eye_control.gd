extends SceneTree
# Tests of gods_eye/control.gd: orders one after the other, the AI for a side, and who may lead. The battle is made up, the
# story engine is the real one, so this shows that both understand each other.
#   godot --headless --no-header --path . --script dev/tests/gods_eye_control.gd

const HOME := "res://scenario_box/"

var bad := 0
var ran := 0


# What the story engine asks about a battle. Everybody is well.
class Facts:
	func group(_n): return {"men": 8, "vehicles": 0, "men_at_start": 8, "vehicles_at_start": 0}
	func inside(_n, _place): return 0
	func side_inside(_n, _place): return 0
	func person(_n): return "well"


# Groups are where they were sent as soon as `arrive` says so.
class Battle extends Node:
	signal told(message)
	signal player_ordered(group)
	signal player_refused(group)
	var e
	var s: Dictionary
	var at := {}               # group -> [x, z]
	var orders := {}           # group -> the last message
	var owners := {}
	var seats := {}
	var lent := {}
	var aims := {}
	var words_of_players := {}
	func scenario() -> Dictionary: return s
	func words(text) -> String: return str(text)
	func hand_on() -> void:
		e.tick(0.0)
		for m in e.for_game():
			match m.m:
				"order":
					orders[m.group] = m
					if m["do"] == "stop": e.hear({"m": "done", "id": m.id})
				"owner":
					owners[m.group] = m.who
					if m.who == "player": seats[m.group] = m.get("seat", "")
					if m.who == "player": lent.erase(m.group)
					if orders.has(m.group): e.hear({"m": "failed", "id": orders[m.group].id, "why": "replaced"})
					e.hear({"m": "done", "id": m.id})
				_: e.hear({"m": "done", "id": m.id})
		e.for_screens()
	func arrive(n: String) -> void:
		if orders[n].has("at"): at[n] = orders[n].at
		e.hear({"m": "done", "id": orders[n].id})
	func lend(n: String, on: bool) -> void:
		lent[n] = on
		if on: still_theirs(n)
	func is_lent(n: String) -> bool: return lent.get(n, false)
	var sprung := {}           # group that lies in wait -> whether it fires
	func ambushes() -> Dictionary: return sprung.duplicate()
	func has_sprung(n: String) -> bool: return sprung.get(n, false)
	func still_theirs(n: String) -> void: e.hear({"m": "lent", "group": n})
	func last_word(n: String) -> Dictionary: return words_of_players.get(n, {})
	var men := {}
	var cover := []            # [Vector2]
	func knows_cover() -> bool: return true
	func cover_near(near: Vector3, radius: float, _foe := Vector3.INF) -> Array: return cover.filter(func(p): return p.distance_to(Vector2(near.x, near.z)) <= radius)
	func about(n) -> Dictionary: return {"men": men.get(n, 8), "vehicles": 0, "men_at_start": 8, "vehicles_at_start": 0}
	func seat_of(n) -> String: return seats.get(n, "")
	func is_anothers(n: String) -> bool: return n == "theirs"
	func seat_is_taken(_n: String) -> bool: return true
	func aim_ai(n: String, to: Vector3) -> void: aims[n] = [to.x, to.z]
	func middle_of(n: String) -> Vector3: return Vector3(at[n][0], 0, at[n][1]) if at.has(n) else Vector3.INF
	func place_at(n: String) -> Vector3: return Vector3(s.places[n].at[0], 0, s.places[n].at[1])
	func nearest_enemies(_n) -> Vector3: return Vector3(5000, 0, 0)
	func go_on(_n) -> void: pass


# Steps, done at once.
class Story:
	var battle
	var asked := 0
	var refuses := ""          # a group that can't do anything
	func add(part: String, n: String, entry: Dictionary) -> String:
		battle.s[part][n] = entry
		return ""
	func do(steps: Array) -> String:
		asked += 1
		if refuses != "" and steps.any(func(x): return x.get("order") == refuses): return "Not this one."
		for step in steps:
			for word in ["order", "owner", "may_lead"]:
				if step.has(word):
					if step.get("do") == "dance": return "Nobody can dance."
					battle.e.call("_step_" + word, {"event": "", "stack": [{"fill": {}}]}, step)
					break
		battle.hand_on()
		battle.hand_on()            # the engine reads the answers in its next step
		return ""


class Mode extends Node:
	signal told(message)
	var battle
	var story
	var units
	var inside := false
	var desk                   # battle_desk.gd, only where there is more than one
	var own_side := func() -> String: return "west"
	func is_inside() -> bool: return inside
	func engine(): return battle.e


var b: Battle
var c
var mode: Mode
var notes := []


func _init() -> void:
	for m in get_method_list():
		if m.name.begins_with("test_"):
			_new_battle()
			call(m.name)
			mode.free()
			b.free()
	print("%d checks, %d failed" % [ran, bad])
	quit(mini(bad, 1))


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func same(a, wanted, what: String) -> void:
	check(a == wanted, "%s: %s, and should be %s" % [what, a, wanted])


func _new_battle() -> void:
	b = Battle.new()
	b.s = {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "story"}}, "seats": {"one": {"side": "west", "name": "One"}, "two": {"side": "west", "name": "Two"}, "them": {"side": "east", "name": "Them"}},
		"places": {"hill": {"at": [300, 0], "radius": 50}, "mill": {"at": [0, 300], "radius": 50}},
		"groups": {"a": {"side": "west", "units": ["rifles"], "at": [0, 0], "seat": "one"}, "c": {"side": "west", "units": ["rifles"], "at": [0, 5], "players": true},
			"theirs": {"side": "west", "units": ["rifles"], "at": [0, 10], "seat": "one"}, "told": {"side": "west", "units": ["rifles"], "at": [9, 9], "order": {"do": "hold", "place": "mill"}},
			"foe": {"side": "east", "units": ["rifles"], "at": [900, 0]}, "later": {"side": "west", "units": ["rifles"], "at": [0, 0], "waits": true}},
		"people": {}, "values": {}, "goals": {"g": {"do": "take", "place": "hill", "text": "x"}, "h": {"do": "take", "place": "mill", "text": "y"}},
		"talks": {}, "events": {}, "ends_by": "events", "sums": {}}
	for n in b.s.groups: b.at[n] = b.s.groups[n].at
	b.e = load(HOME + "story/engine.gd").new()
	b.e.setup(b.s, Facts.new(), {"seats": {"one": "player", "two": "player"}})
	b.e.hear({"m": "placed", "missing": []})
	mode = Mode.new()
	mode.battle = b
	mode.story = Story.new()
	mode.story.battle = b
	b.e.tick(0.1)
	b.hand_on()
	c = load(HOME + "gods_eye/control.gd").new()
	c.setup(mode)
	notes = []
	mode.told.connect(func(m): notes.append(m.text))


func act(action: Dictionary) -> Dictionary:
	var got: Dictionary = c.call("act_" + action.a, action)
	check(JSON.parse_string(JSON.stringify(got)) != null, "plain data")
	if got.ok:
		for x in got.undo:
			same(load(HOME + "gods_eye/actions.gd").wrong(x), "", "an action as any other: %s" % x)
	return got


func undo(got: Dictionary) -> void:
	for x in got.undo:
		var y := act(x)
		check(y.ok, "undo of %s: %s" % [x, y.get("why", "")])


func pass_time(seconds: float) -> void:
	for i in ceili(seconds / 0.1):
		b.e.tick(0.1)
		b.hand_on()
		c.tick(0.1)


# --- Tests -------------------------------------------------------------------------------------

func test_queue() -> void:
	act({"a": "order", "who": ["c"], "do": "move", "at": [100, 0]})
	act({"a": "order", "who": ["c"], "do": "wait", "seconds": 2, "queue": true})
	act({"a": "order", "who": ["c"], "do": "hold", "place": "hill", "queue": true})
	same(c.about("c").queue.map(func(x): return x["do"]), ["wait", "hold"], "what comes next")
	same(c.about("c").queue[1].to, [300.0, 0.0], "and where")
	pass_time(1)
	same(b.orders.c.at, [100.0, 0.0], "not before they are there")
	b.arrive("c")
	pass_time(1)
	same(c.about("c").order["do"], "wait", "they wait")
	pass_time(2)
	same(b.orders.c["do"], "hold", "and go on")
	b.arrive("c")
	pass_time(1)
	same(c.about("c").queue, [], "done")
	same(notes, [], "nothing to say")


func test_queue_behind_a_trigger() -> void:
	act({"a": "order", "who": ["told"], "do": "attack", "place": "hill", "queue": true})
	pass_time(1)
	same(b.orders.told["do"], "hold", "first what the trigger said")
	b.arrive("told")
	pass_time(1)
	same(b.orders.told["do"], "attack", "then the host's")
	mode.story.do([{"order": "told", "do": "move", "place": "mill"}])
	act({"a": "order", "who": ["told"], "do": "stop", "queue": true})
	mode.story.do([{"order": "told", "do": "withdraw", "place": "mill"}])
	pass_time(1)
	same(c.about("told").queue, [], "a new word from a trigger ends the queue")
	check(notes.size() == 1, "and the host hears of it: %s" % [notes])


func test_a_failed_order() -> void:
	act({"a": "order", "who": ["c"], "do": "move", "at": [100, 0]})
	act({"a": "order", "who": ["c"], "do": "move", "at": [200, 0], "queue": true})
	b.e.hear({"m": "failed", "id": b.orders.c.id, "why": "stuck"})
	pass_time(1)
	same(b.orders.c.at, [200.0, 0.0], "the next one")
	same(notes.size(), 1, "and the host is told")


func test_a_player_takes_over() -> void:
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	act({"a": "order", "who": ["a"], "do": "move", "at": [200, 0], "queue": true})
	same([b.owners.a, b.lent.get("a")], ["story", true], "on loan")
	b.e.hear({"m": "taken", "group": "a"})
	b.player_ordered.emit("a")
	pass_time(1)
	same([c.about("a").owner, c.about("a").queue], ["player", []], "theirs, and nothing planned any more")
	same(b.orders.a.at, [100.0, 0.0], "no other order came")
	same(notes.size(), 1, "told once")
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	b.arrive("a")
	pass_time(1)
	same(b.owners.a, "player", "back by itself when it's done")
	act({"a": "order", "who": ["a"], "do": "hold", "at": [100, 0]})
	b.arrive("a")
	pass_time(1)
	same(b.owners.a, "story", "whoever holds a place goes on holding it")


func test_undo() -> void:
	b.words_of_players["a"] = {"do": "move", "place": [70.0, 0.0]}
	undo(act({"a": "order", "who": ["a", "c", "told"], "do": "attack", "at": [100, 0]}))
	same([b.owners.a, b.orders.a.at], ["player", [70.0, 0.0]], "the player's order")
	same(b.orders.c["do"], "stop", "none before")
	same([b.orders.told["do"], b.orders.told.place], ["hold", "mill"], "a trigger's")
	act({"a": "order", "who": ["c"], "do": "move", "at": [100, 0]})
	act({"a": "order", "who": ["c"], "do": "move", "at": [200, 0], "queue": true})
	undo(act({"a": "own", "who": ["c"], "owner": "ai"}))
	same([b.owners.c, b.orders.c.at, c.about("c").queue.size()], ["story", [100.0, 0.0], 1], "with the queue")
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	undo(act({"a": "order", "who": ["a"], "do": "move", "at": [900, 0]}))
	same([b.orders.a.at, b.lent.get("a"), c._of.a.back], [[100.0, 0.0], true, "player"], "still on loan")
	undo(act({"a": "players", "who": ["a", "c"], "on": false}))
	same([c.about("a").players, c.about("c").players], [true, true], "the box")


func test_ai_group_on_loan() -> void:
	mode.story.do([{"owner": "foe", "to": "ai"}])
	act({"a": "order", "who": ["foe"], "do": "search", "at": [100, 0]})
	same([b.owners.foe, c.about("foe").why], ["story", "Does what you told it, and then the AI leads it again"], "it does as told")
	b.arrive("foe")
	pass_time(1)
	same(b.owners.foe, "ai", "then the AI has it again")
	undo(act({"a": "order", "who": ["foe"], "do": "move", "at": [300, 0]}))
	same([b.owners.foe, c.about("foe").order], ["ai", {}], "undo")
	act({"a": "side_ai", "side": "west", "on": true})
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	undo(act({"a": "order", "who": ["a"], "do": "move", "at": [300, 0]}))
	same([b.orders.a.at, c._of.a.back], [[100.0, 0.0], "player"], "from the AI of a side, and still the player's in the end")
	b.arrive("a")
	pass_time(8)
	same(c.about("a").ai_by, "side", "once it's done, the AI of its side takes it again")
	undo(act({"a": "side_ai", "side": "west", "on": false}))
	same(c.about("a").ai_by, "side", "off and undone")
	act({"a": "side_ai", "side": "west", "on": false})
	same(b.owners.a, "player", "back to the player")


func test_the_box() -> void:
	act({"a": "players", "who": ["a", "c"], "on": false})
	same([c.about("a").players, c.about("c").players], [false, false], "nobody")
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	same(c.about("a").players, false, "not while the host leads it either")
	b.player_refused.emit("a")
	same(notes.size(), 1, "the host is told")
	undo(act({"a": "own", "who": ["a"], "owner": "ai"}))
	same(c.about("a").players, false, "undo keeps it")
	check(not act({"a": "clear_queue", "who": ["c"]}).ok, "nothing queued, nothing to take back")
	check(act({"a": "own", "who": ["a"], "owner": "player"}).ok and c.about("a").players, "giving it back opens it")


func test_one_order_less() -> void:
	for x in [100, 200, 300, 400]:
		act({"a": "order", "who": ["c"], "do": "move", "at": [x, 0], "queue": x > 100})
	var where := func() -> Array: return c.about("c").queue.map(func(q): return q.to[0])
	var got := act({"a": "unqueue", "who": ["c"], "behind": 1})
	same([got.ok, where.call()], [true, [200.0, 400.0]], "one order is left out: " + got.text)
	b.arrive("c")
	pass_time(1)
	same(where.call(), [400.0], "the next has begun")
	undo(got)
	same(where.call(), [300.0, 400.0], "undo puts it back before the same one")
	check(not act({"a": "unqueue", "who": ["c"], "behind": 2}).ok, "the one that began isn't waiting any more")


func test_to_another_player() -> void:
	var got := act({"a": "own", "who": ["a"], "owner": "player", "seat": "two"})
	same([b.owners.a, b.seats.a, got.text], ["player", "two", "\"a\": led by Two now"], "theirs")
	undo(got)
	same(b.seats.a, "one", "back to the other")
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	act({"a": "own", "who": ["a"], "owner": "player", "seat": "two"})
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	b.arrive("a")
	pass_time(1)
	same([b.owners.a, b.seats.a], ["player", "two"], "and it stays so after an order of the host")
	same(c.act_own({"a": "own", "who": ["c"], "owner": "player", "seat": "two"}).undo, null, "what was everybody's can't be everybody's again")
	for x in [{"owner": "player", "seat": "nobody"}, {"owner": "ai", "seat": "two"}, {"owner": "player", "seat": "them"}]:
		check(not act({"a": "own", "who": ["a"]}.merged(x)).ok, "not %s" % [x])


func test_ai_for_a_side() -> void:
	act({"a": "order", "who": ["c"], "do": "move", "at": [100, 0]})
	var got := act({"a": "side_ai", "side": "west", "on": true})
	same([b.owners.a, b.owners.c, b.owners.theirs, b.owners.told], ["ai", "story", "player", "story"], "only who may be led and has nothing from the host")
	pass_time(2)
	same(b.aims.get("a"), [300.0, 0.0], "to a goal")
	same([c.about("a").ai_by, c.about("a").aim], ["side", [300.0, 0.0]], "says why")
	check(c.about("a").why.ends_with("goes for: x"), c.about("a").why)
	mode.battle.s.groups["eye_group_1"] = {"side": "west", "units": ["rifles"], "at": [0, 0]}
	b.e._m.groups["eye_group_1"] = {"is": "here", "owner": "story", "place": "", "order": 0, "went": "", "aim": ""}
	b.at["eye_group_1"] = [0, 0]
	pass_time(3)
	same([b.owners.eye_group_1, b.aims.get("eye_group_1")], ["ai", [0.0, 300.0]], "whoever comes later joins, and takes the other goal")
	b.e.hear({"m": "taken", "group": "a"})
	b.player_ordered.emit("a")
	pass_time(7)
	same(c.about("a").owner, "player", "whom a player took stays theirs")
	undo(got)
	same([b.owners.eye_group_1, c.side("west").ai], ["story", false], "off")
	check(act({"a": "side_ai", "side": "east", "on": true, "aim": "enemies"}).ok, "the other side")
	pass_time(2)
	same([b.owners.foe, b.aims.foe], ["ai", [5000.0, 0.0]], "goes for the enemies")


# Whoever gives everybody to the AI still plays.
func test_nobody_loses_by_it() -> void:
	for i in 2:
		for n in ["theirs", "c"]:
			b.e._m.groups[n]["is"] = "gone"
		act({"a": "side_ai", "side": "west", "on": true} if i == 0 else {"a": "own", "who": ["a"], "owner": "story"})
		pass_time(40)
		check(not b.e.ended(), "the AI has the last one" if i == 0 else "and so has the host")
		if i == 0: act({"a": "side_ai", "side": "west", "on": false})


func test_many_at_once() -> void:
	mode.story.asked = 0
	var got := act({"a": "order", "who": ["a", "c", "theirs", "told"], "do": "move", "at": [100, 0]})
	same([got.ok, mode.story.asked], [true, 1], "one question for all of them")
	same([b.owners.a, b.lent.get("a"), absf(b.orders.told.at[0] - 100.0) < 30.0], ["story", true, true], "as if one after the other")
	undo(got)
	same([b.owners.a, b.owners.told], ["player", "story"], "and back")
	mode.story.refuses = "theirs"
	got = act({"a": "order", "who": ["a", "theirs", "told"], "do": "move", "at": [50, 0]})
	check(got.ok and got.text.begins_with("2 of 3 groups") and got.text.contains("Not this one."), "one that can't doesn't hold up the others: %s" % [got.get("text")])
	same([absf(b.orders.a.at[0] - 50.0) < 30.0, c.about("theirs").owner], [true, "player"], "who can goes, who can't stays with their player")


# Somebody took back their yes, so the host can't give anything back any more.
func test_giving_all_back() -> void:
	var before := [b.owners.a, b.owners.theirs, b.owners.told, b.owners.foe]
	check(c.holders().is_empty(), "nothing yet")
	act({"a": "players", "who": ["a", "c"], "on": false})
	act({"a": "own", "who": ["a"], "owner": "frozen"})
	act({"a": "own", "who": ["foe"], "owner": "frozen"})
	act({"a": "order", "who": ["theirs"], "do": "move", "at": [100, 0]})
	act({"a": "order", "who": ["theirs"], "do": "move", "at": [200, 0], "queue": true})
	act({"a": "side_ai", "side": "west", "on": true})
	pass_time(1)
	c.load_state(JSON.parse_string(JSON.stringify(c.save())))
	check(not c.holders().is_empty(), "it is kept, also in a saved battle")
	c.give_back_from(0)
	pass_time(1)
	same([b.owners.a, b.owners.theirs, b.owners.told], before.slice(0, 3), "led as before")
	same([c.about("a").players, c.about("c").players, c.side("west").ai], [true, true, false], "players may lead them, and the AI has let go")
	same(b.owners.foe, "frozen", "what no player led stays")
	check(c.holders().is_empty(), "nothing is left")
	act({"a": "own", "who": ["a"], "owner": "frozen"})
	undo(act({"a": "own", "who": ["a"], "owner": "ai"}))
	check(act({"a": "own", "who": ["a"], "owner": "player"}).ok and c.holders().is_empty(), "what the host gave back by hand isn't kept in mind")


# Who is changing something, and who hears what.
class Desk extends RefCounted:
	var acting = 0
	var said := []
	func seat_of(who) -> String: return {0: "one", 1: "two", 2: "them"}.get(who, "")
	func note(who, message: Dictionary) -> void: said.append([who, message.text])
	func whoever_has(seat: String) -> int: return {"two": -1, "": -2}[seat]


func test_words_for_every_order_around_a_unit() -> void:
	for how in ["attack", "hold", "move", "search", "patrol", "withdraw"]:
		check(c._in_words({"do": how, "place": "eye_near_a"}, false).contains("\""), "a sentence for " + how)


func test_several_people() -> void:
	var desk := Desk.new()
	mode.desk = desk
	desk.acting = 1
	act({"a": "own", "who": ["a"], "owner": "frozen"})
	act({"a": "order", "who": ["theirs"], "do": "move", "at": [100, 0]})
	act({"a": "order", "who": ["theirs"], "do": "move", "at": [200, 0], "queue": true})
	desk.acting = 2
	act({"a": "own", "who": ["c"], "owner": "frozen"})
	act({"a": "side_ai", "side": "east", "on": true})
	desk.acting = 0
	var them := c.holders() as Array
	them.sort()
	same(them, [1, 2], "two of them hold something, and the host nothing")
	b.player_ordered.emit("theirs")
	check(desk.said.size() == 1 and desk.said[0][0] == 1 and notes.is_empty(), "the one whose plan is off hears of it: %s" % [desk.said])
	c.give_back_from(1)
	pass_time(1)
	same([b.owners.a, b.owners.c, c.side("east").ai], ["player", "frozen", true], "the first one has lost it, and what the second one said counts on")
	desk.acting = 2
	act({"a": "own", "who": ["a"], "owner": "frozen"})
	desk.acting = 0
	act({"a": "own", "who": ["a"], "owner": "ai"})
	desk.acting = 2
	c.give_back_from(2)
	desk.acting = 0
	pass_time(1)
	same([b.owners.a, c.side("east").ai], ["ai", false], "the host's later word counts, and the AI lets go of that side")
	same(c.holders(), [0], "only the host is left")


# The AI of a side leaves other players theirs. Who counts as another one depends on who asked for it.
func test_the_ai_for_somebody_else() -> void:
	var desk := Desk.new()
	mode.desk = desk
	b.seats.merge({"a": "one", "theirs": "two"}, true)
	desk.acting = 1
	act({"a": "side_ai", "side": "west", "on": true})
	desk.acting = 0
	pass_time(3)
	same([b.owners.a, b.owners.theirs], ["player", "ai"], "their own group goes to the AI, the host's doesn't, also with the next looks")


func test_saving() -> void:
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	act({"a": "order", "who": ["a"], "do": "move", "at": [200, 0], "queue": true})
	act({"a": "side_ai", "side": "east", "on": true, "aim": "here"})
	var before := str([c.about("a"), c.about("foe"), c.side("east")])
	var saved = JSON.parse_string(JSON.stringify(c.save()))
	c = load(HOME + "gods_eye/control.gd").new()
	c.setup(mode)
	c.load_state(saved)
	same(str([c.about("a"), c.about("foe"), c.side("east")]), before, "the same as before")
	pass_time(1)
	b.arrive("a")
	pass_time(1)
	same(b.orders.a.at, [200.0, 0.0], "and it goes on")


# A save names seats, because the persons are others in the next match.
func test_saving_what_a_friend_led() -> void:
	b.s["seats"] = {"two": {}}
	mode.desk = Desk.new()
	mode.desk.acting = 1
	act({"a": "own", "who": ["a"], "owner": "frozen"})
	act({"a": "side_ai", "side": "east", "on": true})
	mode.desk.acting = 0
	act({"a": "own", "who": ["theirs"], "owner": "frozen"})
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.save()))
	same([saved.by, saved.side_by], [{"a": "two"}, {"east": "two"}], "the seat of whoever led them, and nothing about the host")
	c.load_state(saved)
	check(-1 in c.holders() and 0 in c.holders() and not 1 in c.holders(), "nobody's yet: %s" % [c.holders()])
	c.hand_over(-1, 7)
	same([c._by, c._side_by], [{"a": 7}, {"east": 7}], "then of whoever has the seat")
	c.load_state(saved.merged({"by": {"a": "nobody", "theirs": 5, "gone": "two"}, "side_by": []}, true))
	same([c._by, c._side_by], [{"a": -2, "theirs": -2}, {}], "a damaged one: they wait for nobody")
	c.give_back_from(-2)
	pass_time(1)
	same([b.owners.a, b.owners.theirs], ["player", "player"], "and go back")


func test_a_damaged_save() -> void:
	act({"a": "order", "who": ["a"], "do": "move", "at": [100, 0]})
	var good: Dictionary = c.save()
	for wrong in [{"of": 3, "ai": [], "side": "x", "by_hand": null, "taken": 1.0, "clock": "now"},
			{"of": {"a": 3, "c": {"now": 1}, "nobody": good.of.a}, "ai": {"foe": {"kind": "goals"}}, "side": {"west": 4, "north": "goals"}, "by_hand": {"a": "x"}, "taken": {"a": []}},
			{"of": {"a": good.of.a.merged({"queue": [{"do": "wait"}]}, true), "c": good.of.a.merged({"queue": ["x"]}, true)}}]:
		c.load_state(wrong)
		same([not c.holders().is_empty(), c.save().of, c.save().ai], [false, {}, {}], "nothing of it is taken: %s" % str(wrong).left(60))
		pass_time(1)
	c.load_state(good)
	check(not c.holders().is_empty(), "a good one is")


func test_beside_each_other() -> void:
	b.at = {"a": [0, 0], "c": [1, 1], "told": [2, 0], "foe": [900, 0], "theirs": [0, 9]}
	act({"a": "order", "who": ["a", "c", "told"], "do": "move", "at": [500, 0]})
	var to := ["a", "c", "told"].map(func(n): return Vector2(b.orders[n].at[0], b.orders[n].at[1]))
	check(to[0].distance_to(to[1]) >= 11.9 and to[1].distance_to(to[2]) >= 11.9, "room for each: %s" % [to])
	act({"a": "order", "who": ["a", "c"], "do": "move", "at": [500, 0], "together": true})
	same(b.orders.a.at, b.orders.c.at, "unless they are to stand together")
	act({"a": "order", "who": ["a", "c"], "do": "move", "at": [700, 0], "radius": 12})
	same([b.orders.a.radius, b.orders.c.radius], [12.0, 12.0], "and as near to it as the order says")
	act({"a": "order", "who": ["a"], "do": "hold", "at": [700, 0], "radius": 1.0e9, "queue": true})
	same(c._as_before("a").filter(func(x): return x.has("radius")).map(func(x): return x.radius), [12.0, 200.0], "also when it is taken back, and never without end")


func test_into_cover() -> void:
	b.at = {"a": [0, 0], "c": [0, 40], "told": [2, 0], "foe": [900, 0], "theirs": [0, 9]}
	var rocks := func(x: float, z: float) -> Array: return range(9).map(func(i): return Vector2(x + i % 3 * 2, z + i / 3 * 2))
	b.cover = rocks.call(520.0, 10.0)
	var order := {"a": "order", "who": ["a"], "do": "hold", "at": [500, 0], "radius": 20}
	act(order)
	same(b.orders.a.at, [500.0, 0.0], "nobody goes elsewhere unasked")
	act(order.merged({"cover": true, "against": [100, 0]}))
	var to := Vector2(b.orders.a.at[0], b.orders.a.at[1])
	check(to.distance_to(Vector2(522, 12)) < 8.0 and b.orders.a.radius == 11.0, "right behind the rocks close by: %s" % to)
	same(Vector2(c.aimed.a.hold[0], c.aimed.a.hold[1]), to, "and it is told where")
	check(c.has_cover(to, 8) and not c.has_cover(Vector2(480, 0), 8), "there is cover there, and none in the open")
	act(order.merged({"who": ["c"], "cover": true}, true))
	check(Vector2(b.orders.c.at[0], b.orders.c.at[1]).distance_to(to) >= 11.9, "nobody goes where others are already: %s" % [b.orders.c.at])
	act(order.merged({"cover": true, "against": [600, 0]}))
	same(b.orders.a.at, [500.0, 0.0], "nor towards the enemy")
	act(order.merged({"do": "attack", "cover": true}, true))
	same(b.orders.a.at, [500.0, 0.0], "an attack goes to the point itself")
	act({"a": "order", "who": ["a"], "do": "stop"})
	act({"a": "order", "who": ["c"], "do": "stop"})
	b.cover = rocks.call(560.0, 0.0)
	act(order.merged({"cover": true}))
	same(b.orders.a.at, [500.0, 0.0], "not far out of the way")
	b.at.a = [0, -13]
	b.at.c = [0, 13]
	b.cover = rocks.call(498.0, 11.0)          # where the second one goes anyway
	act(order.merged({"who": ["a", "c"], "cover": true}, true))
	same([b.orders.a.at, b.orders.c.at], [[500.0, -13.0], [500.0, 13.0]], "nor to a spot that another one of the same order gets")
	act({"a": "order", "who": ["a"], "do": "stop"})
	act({"a": "order", "who": ["c"], "do": "stop"})
	b.at.a = [0, 0]
	b.cover = rocks.call(498.0, -2.0) + rocks.call(520.0, 0.0) + rocks.call(522.0, 0.0)
	act(order.merged({"cover": true}))
	same([b.orders.a.at, b.orders.a.radius], [[500.0, 0.0], 11.0], "whoever has enough there stays, but comes right up to it")
	b.cover = range(8000).map(func(i): return Vector2(450 + i % 100, -40 + i / 100))
	var began := Time.get_ticks_usec()
	act(order.merged({"cover": true, "at": [440, 0]}, true))
	check(Time.get_ticks_usec() - began < 60000, "and a town full of it takes no time: %d us" % (Time.get_ticks_usec() - began))
	var found: Array = c.most_cover(rocks.call(30.0, 0.0) + rocks.call(100.0, 0.0) + [Vector2(0, 0)], Vector2.ZERO, 8, 5)
	same(found.size(), 2, "the spots for a whole squad: %s" % [found])
	b.cover = []


func test_losses() -> void:
	b.men = {"a": 7}
	pass_time(3)
	mode.inside = true
	pass_time(3)
	same(notes, [], "what was before the host came up is no news")
	b.men = {"a": 5, "c": 2, "foe": 1, "theirs": 0}
	pass_time(1.9)
	same(notes, ["\"c\" is losing people, 2 left"], "the worst first, and nobody else's")
	pass_time(2)
	same(notes.size(), 2, "then the next")
	b.men = {"a": 5, "c": 0}
	pass_time(10)
	same(notes.size(), 2, "not all the time")
	pass_time(25)
	same(notes[-1], "\"c\" is lost", "but in the end")
	pass_time(60)
	same(notes.size(), 3, "once")


func test_near_another_unit() -> void:
	var got := act({"a": "order", "who": ["c"], "do": "attack", "near": "foe"})
	same([got.text.contains("goes after"), b.orders.c.place, b.s.places.eye_near_foe.around], [true, "eye_near_foe", "foe"], "hunts it")
	act({"a": "order", "who": ["told"], "do": "hold", "near": "c"})
	same(b.orders.told.place, "eye_near_c", "stays with it")
	undo(got)
	got = act({"a": "order", "who": ["c", "told"], "do": "hold", "near": "told"})
	same([got.ok, b.orders.c.place, b.orders.get("told", {}).get("place") != "eye_near_told"], [true, "eye_near_told", true], "the others stay with the one of them that was clicked")
	undo(got)
	same(c.act_order({"who": ["eye_group_9"], "do": "stop"}).why, "This group isn't there any more.", "nobody reads the name behind it")
	for a in [{"do": "hold", "near": "c"}, {"do": "patrol", "near": "a"}, {"do": "attack", "near": "nobody"}]:
		check(not c.act_order({"a": "order", "who": ["c"]}.merged(a)).ok, str(a))


func test_the_box_after_holding() -> void:
	act({"a": "order", "who": ["a"], "do": "hold", "at": [100, 0]})
	b.arrive("a")
	pass_time(1)
	same([c._of.has("a"), c.about("a").owner, c.about("a").players], [false, "story", true], "whoever holds for the host can still be taken back")
	var got := act({"a": "own", "who": ["a"], "owner": "story"})
	same(c.about("a").players, false, "handed over for good")
	undo(got)
	same([c.about("a").owner, b.is_lent("a")], ["story", true], "on loan again")


func test_lying_in_wait() -> void:
	act({"a": "order", "who": ["c"], "do": "hold", "near": "told"})
	var got := act({"a": "order", "who": ["c", "told"], "do": "hold", "quiet": true})
	check(got.ok and got.text.contains("in wait"), got.text)
	same([b.orders.c.get("quiet"), b.orders.c.get("place"), b.orders.told.get("place")], [true, "eye_near_told", "mill"], "each where it holds")
	undo(got)
	same([b.orders.c.get("place"), b.orders.c.get("quiet") == true], ["eye_near_told", false], "and back")


func test_an_ambush_opens_fire() -> void:
	mode.inside = true
	b.sprung = {"c": false}
	pass_time(3)
	same(notes, [], "they wait")
	b.sprung.c = true
	pass_time(3)
	same(notes, ["\"c\" has opened fire from where it lay in wait"], "the host reads it")
	for i in 10:
		b.sprung.c = i % 2 == 0
		pass_time(5)
	same(notes.size(), 1, "once, while the fight goes on")
	b.sprung.c = false
	pass_time(40)
	b.sprung.c = true
	pass_time(1)
	same(notes.size(), 2, "and again after a quiet while")
	b.sprung = {}
	mode.inside = false
	pass_time(60)
	b.sprung = {"c": true}
	pass_time(3)
	same(notes.size(), 2, "not while the host plays")


func test_what_makes_no_sense() -> void:
	for a in [{"who": [], "do": "stop"}, {"who": ["later"], "do": "stop"}, {"who": ["x"], "do": "stop"}, {"who": ["a"], "do": "dance"}, {"who": ["a"], "do": "wait", "seconds": 5},
			{"who": ["a"], "do": "wait", "seconds": INF, "queue": true}, {"who": ["a"], "do": "move", "at": [NAN, 0]}]:
		var got: Dictionary = c.act_order({"a": "order"}.merged(a))
		check(not got.ok and got.why != "", "%s: %s" % [a, got])
	act({"a": "order", "who": ["c"], "do": "patrol", "place": "hill"})
	check(not act({"a": "order", "who": ["c"], "do": "move", "at": [0, 0], "queue": true}).ok, "nothing after a patrol without end")
	act({"a": "order", "who": ["c", "told"], "do": "patrol", "at": [100, 100]})
	same([b.orders.c["do"], b.orders.c.has("along"), b.orders.c.at != b.orders.told.at], ["patrol", false, true], "to a point and back, beside each other")
	act({"a": "order", "who": ["told"], "do": "stop"})
	for i in 30:
		act({"a": "order", "who": ["told"], "do": "move", "at": [i, 0], "queue": true})
	same(c.about("told").queue.size(), 20, "a queue has an end")
	check(not act({"a": "own", "who": ["foe"], "owner": "player"}).ok, "nobody plays on that side")
