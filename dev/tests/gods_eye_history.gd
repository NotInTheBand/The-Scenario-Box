extends SceneTree
# Tests of what several people in Gods Eye View take back. The world here is a table: thing -> what -> value.
#   godot --headless --no-header --path . --script dev/tests/gods_eye_history.gd

var history: GDScript = load("res://scenario_box/gods_eye/history.gd")
var bad := 0


func _initialize() -> void:
	own_steps()
	same_thing()
	over_it()
	single_men()
	parts_of_the_story()
	room()
	quick()
	for i in 300:
		at_random(i)
	print("%d failed" % bad)
	quit(mini(bad, 1))


func order(n: String, how := "move") -> Dictionary:
	return {"a": "order", "who": [n], "do": how}


func who(h, n: int) -> Array:
	return h.since(h.step(n)).map(func(x): return x.who)


func own_steps() -> void:
	var h = history.new()
	check(h.next("ann").is_empty() and h.next("ann", true).is_empty() and h.list().is_empty(), "nothing at the beginning")
	var a: int = h.did("ann", order("alpha"), [], [order("alpha", "stop")], "Alpha moves")
	var b: int = h.did("ben", order("bravo"), [], [order("bravo", "stop")], "Bravo moves")
	check(h.next("ann").n == a and h.next("ben").n == b and h.next("cem").is_empty(), "everybody has their own last step")
	check(who(h, a) == [], "somebody else's order to somebody else is no matter")
	h.turned_round(a, [order("alpha")], "ann")
	check(h.next("ann").is_empty() and h.next("ann", true).n == a and h.next("ben").n == b, "taken back, and there to do again")
	h.did("ben", order("bravo", "hold"), [], [order("bravo")], "Bravo holds")
	check(h.next("ann", true).n == a, "what Ben does leaves Ann's \"do again\" alone")
	h.did("ann", order("alpha", "hold"), [], [order("alpha", "stop")], "Alpha holds")
	check(h.next("ann", true).is_empty(), "what she does herself doesn't")
	# Several back and again keep their order.
	h.begin()
	var all := range(4).map(func(i): return h.did("ann", order("g%d" % i), [], [order("g%d" % i, "stop")], str(i)))
	for i in [3, 2, 1]:
		check(h.next("ann").n == all[i], "back, the last one first")
		h.turned_round(all[i], [order("g%d" % i)], "ann")
	for i in [1, 2, 3]:
		check(h.next("ann", true).n == all[i], "again, the first one first")
		h.turned_round(all[i], [order("g%d" % i, "stop")], "ann")
	check(h.next("ann").n == all[3], "and as it was")
	check(h.list().map(func(x): return x.text) == ["3", "2", "1", "0"], "the list has all, the last one first")
	h.did("ann", {"a": "kill", "who": ["g3"]}, [], null, "Killed")
	check(h.next("ann").n == all[3] and h.list()[0].can == false, "what can't be taken back is passed over, and says so")


func same_thing() -> void:
	var h = history.new()
	var placed: int = h.did("ben", {"a": "place", "units": ["rifles"], "side": "west", "at": [1, 1]}, ["eye_group_1"], [{"a": "remove", "who": ["eye_group_1"]}], "Placed")
	var named: int = h.did("ben", {"a": "change", "who": ["eye_group_1"], "name": "Fox"}, [], [{"a": "change", "who": ["eye_group_1"], "name": ""}], "Named")
	var ordered: int = h.did("ann", order("eye_group_1"), [], [order("eye_group_1", "stop")], "Ordered")
	check(who(h, named) == [], "an order doesn't get in the way of a name")
	check(who(h, placed) == ["ann", "ben"], "but in the way of taking the group away, like whatever came after it")
	check(h.since(h.step(placed))[0] == {"thing": "groups.eye_group_1", "what": "order", "who": "ann"}, "and it says what it was")
	h.turned_round(ordered, [order("eye_group_1")], "ann")
	check(who(h, placed) == ["ben"], "taken back, her order no longer counts. His own later name does, for whoever takes it from the list")
	h.turned_round(named, [], "ben")
	check(who(h, placed) == [], "once that is back, nothing is in the way")
	# A group that went into another.
	h.begin()
	var x: int = h.did("ann", order("bravo"), [], [order("bravo", "stop")], "x")
	h.did("ben", {"a": "join", "who": ["alpha", "bravo"]}, ["alpha"], [{"a": "split", "name": "bravo", "who": ["#1", "#2"]}], "joined")
	var y: int = h.did("ann", order("alpha"), [], [order("alpha", "stop")], "y")
	check(who(h, x) == ["ben"], "Bravo went into another group since")
	check(who(h, y) == [], "Alpha is still there")
	# Triggers for a whole side and several at once.
	h.begin()
	x = h.did("ann", order("alpha"), [], [order("alpha", "stop")], "x")
	h.did("ben", {"a": "many", "actions": [order("delta"), order("alpha", "hold")]}, [], [order("alpha"), order("delta", "stop")], "many")
	check(who(h, x) == ["ben"], "one of several counts")
	h.did("cem", {"a": "side_ai", "side": "west", "on": true}, [], [{"a": "side_ai", "side": "west", "on": false}, order("alpha", "hold")], "ai")
	check(who(h, x) == ["cem", "ben"], "everybody once, the last one first, also through the AI of a side")


# Taking it back although somebody has changed it since is a change like any other for them.
func over_it() -> void:
	var h = history.new()
	var a: int = h.did("ann", order("alpha", "move"), [], [order("alpha", "stop")], "a")
	var b: int = h.did("ben", order("alpha", "hold"), [], [order("alpha", "move")], "b")
	check(who(h, a) == ["ben"], "she is asked")
	h.turned_round(a, [order("alpha", "hold")], "ann", true)
	check(who(h, b) == ["ann"], "and then he is")
	check(h.next("ann", true).n == a and who(h, a) == [], "she can do it again without a question")
	check(h.list().size() == 2, "it isn't a line of its own")
	# An ordinary one leaves everything as it was before, so nobody has to be asked.
	h.begin()
	a = h.did("ann", order("alpha", "move"), [], [order("alpha", "stop")], "a")
	b = h.did("ben", order("alpha", "hold"), [], [order("alpha", "move")], "b")
	h.turned_round(b, [order("alpha", "hold")], "ben")
	check(who(h, a) == [], "what he took back himself isn't in her way")
	h.turned_round(a, [order("alpha", "move")], "ann")
	check(who(h, b) == ["ann"], "but doing his again is no longer the same, because hers is gone")
	h.did("ann", order("alpha", "patrol"), [], [order("alpha", "stop")], "c")
	check(who(h, b) == ["ann"], "\"do again\" asks, too")
	h.left_over(b, [order("alpha", "x")])
	check(h.step(b).tried and h.step(b).back.size() == 1, "the rest is kept for one more try")
	# Only half of it worked: the half that did can be done again, the other one is tried once more.
	h.begin()
	a = h.did("ann", order("alpha"), [], [order("alpha", "stop"), order("bravo", "stop")], "both")
	var one: Dictionary = h.step(a)
	h.turned_round(a, [order("alpha")], "ann")
	h.rest_of(one, [order("bravo", "stop")])
	check(h.next("ann").back == [order("bravo", "stop")] and h.next("ann").tried and h.next("ann", true).n == a, "half and half")
	# Taken back for good. Others still hear of it if theirs came before.
	h.begin()
	a = h.did("ann", order("alpha"), [], [order("alpha", "stop")], "a")
	b = h.did("ben", {"a": "remove", "who": ["alpha"]}, [], [{"a": "place", "name": "alpha"}], "b")
	h.turned_round(a, [], "ann", true)
	check(h.next("ann", true).is_empty() and h.step(a).is_empty() and h.list().size() == 2, "nothing to do again, and still in the list")
	check(who(h, b) == ["ann"], "and it counts for him")


func single_men() -> void:
	var h = history.new()
	var now := {"#1": "alpha", "#2": "alpha", "#3": "bravo", "#11": "alpha"}
	h.groups_now = func(): return now
	h.newest = func(one): return {"#1": "#11"}.get(one, one)
	var put := func(n: String) -> Dictionary: return {"a": "put", "who": [n], "at": [1, 1], "back": {n: [0, 0, 0]}}
	var a: int = h.did("ann", put.call("#1"), [], [put.call("#1")], "1")
	h.did("ben", put.call("#2"), [], [put.call("#2")], "2")
	check(who(h, a) == [], "another man of the same group")
	h.did("ben", put.call("#11"), [], [put.call("#11")], "11")
	check(who(h, a) == ["ben"], "the same man under the number he has now")
	h.begin()
	a = h.did("ann", put.call("#1"), [], [put.call("#1")], "1")
	h.did("ben", {"a": "turn", "who": ["alpha"], "facing": 90}, [], [put.call("#2")], "all")
	check(who(h, a) == ["ben"], "the whole group with him in it")


func parts_of_the_story() -> void:
	var h = history.new()
	var a: int = h.did("ann", {"a": "trigger", "event": {}, "with": {"talks": {"eye_talk_1": {}}}}, ["eye_event_1"], [{"a": "trigger", "name": "eye_event_1", "event": null}], "t")
	h.did("ben", order("eye_event_1"), [], [order("eye_event_1", "stop")], "a group that is called the same")
	check(who(h, a) == [], "a trigger isn't a group")
	h.did("ben", {"a": "trigger", "name": "eye_event_1", "event": {}}, ["eye_event_1"], [{"a": "trigger", "name": "eye_event_1", "event": {}}], "t2")
	check(who(h, a) == ["ben"], "the same trigger")
	a = h.did("ann", {"a": "listen", "event": "x", "on": false}, [], [{"a": "listen", "event": "x", "on": true}], "off")
	h.did("ben", {"a": "run", "event": "x"}, [], null, "run")
	check(who(h, a) == ["ben"], "also through something that can't be taken back")
	a = h.did("ann", order("alpha"), [], [order("alpha", "stop")], "o")
	h.did("ben", {"a": "do", "steps": [{"if": {"chance": 5}, "then": [{"order": "alpha", "do": "hold"}]}]}, [], null, "steps")
	check(who(h, a) == ["ben"], "and through steps inside of steps")
	a = h.did("ann", {"a": "goal", "goal": {}}, ["eye_goal_1"], [{"a": "goal", "name": "eye_goal_1", "goal": null}], "g")
	h.did("ben", {"a": "do", "steps": [{"finish": "eye_goal_1"}]}, [], null, "done")
	check(who(h, a) == ["ben"], "a goal that somebody has settled")


func room() -> void:
	var h = history.new()
	var first: int = h.did("ben", order("alpha"), [], [order("alpha", "stop")], "ben")
	for i in 700:
		h.did("ann", order("alpha" if i == 0 else "bravo"), [], [order("bravo", "stop")], str(i))
	check(h.step(first).size() > 0, "whoever does a lot pushes nobody else out")
	check(who(h, first) == ["ann"], "and what she did first still counts")
	var many := 0
	while not h.next("ann").is_empty():
		h.turned_round(h.next("ann").n, [], "ann")
		many += 1
	check(many == h.MOST, "%d of her own" % many)
	h.begin()
	for i in h.MOST_ALL + 50:
		h.did("p%d" % (i % 40), order("a"), [], [order("a", "stop")], "")
	check(h._steps.size() <= h.MOST_ALL, "there is an end to it")


# The largest there can be: 600 men on both sides of the question, and a long evening behind it.
func quick() -> void:
	var h = history.new()
	var now := {}
	for i in 600:
		now["#%d" % i] = "g%d" % (i / 10)
	h.groups_now = func(): return now
	for i in 400:
		h.did("cem", order("g%d" % (i % 60)), [], [order("g1", "stop")], "")
	var put := {"a": "put", "who": now.keys(), "at": [1, 1], "back": {}}
	var from := Time.get_ticks_usec()
	var a: int = h.did("ann", put, [], [put], "all")
	h.did("ben", {"a": "change", "who": now.keys(), "skill": "x"}, [], [{"a": "change", "who": now.keys(), "skill": "y"}], "all")
	check(who(h, a) == [], "600 men, another matter")
	h.did("ben", {"a": "put", "who": ["#599"], "at": [1, 1]}, [], [put], "one")
	check(who(h, a) == ["ben"], "600 men, the last one")
	var took := (Time.get_ticks_usec() - from) / 1000.0
	check(took < 100.0, "it took %.1f ms" % took)


# Four people change a small world at random. Whenever nobody is named, taking back has to give exactly what was there before.
func at_random(seed_: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_
	var h = history.new()
	var world := {}
	var before := {}           # number of the step -> [key, value before, value after]
	var asked := 0
	var good := 0
	var wrong := 0
	for turn in 400:
		var me: String = ["ann", "ben", "cem", "dee"][random.randi() % 4]
		var again := random.randf() < 0.4
		if random.randf() < 0.5:
			var n := "g%d" % (random.randi() % 5)
			var what: String = ["order", "name", "players"][random.randi() % 3]
			var key := n + what
			var value := turn
			var a := {"order": {"a": "order", "who": [n], "do": str(value)}, "name": {"a": "change", "who": [n], "name": str(value)}, "players": {"a": "players", "who": [n], "on": true}}
			before[h.did(me, a[what], [], [a[what]], "x")] = [key, world.get(key), value]
			world[key] = value
			continue
		var one: Dictionary = h.next(me, again)
		if one.is_empty():
			continue
		var others: Array = h.since(one)
		var x: Array = before[one.n]
		if others.is_empty():
			good += 1
			if world.get(x[0]) != (x[1] if again else x[2]):
				wrong += 1
		else:
			asked += 1
			if random.randf() < 0.5:
				continue
		world[x[0]] = x[2] if again else x[1]
		h.turned_round(one.n, one.back, me, not others.is_empty())
	check(wrong == 0 and good > 20 and asked > 5, "at random %d: %d without a question, %d asked, %d wrong" % [seed_, good, asked, wrong])


func check(good: bool, what: String) -> void:
	if not good:
		bad += 1
	print(("ok    " if good else "BAD   ") + what)
