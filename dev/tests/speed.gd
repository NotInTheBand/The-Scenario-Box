extends SceneTree
# How much of a frame the story engine takes in a big battle: 400 men in 40 groups, 200 events, 20 lists of steps under way.
# Run it with: godot --headless --no-header --path . --script dev/tests/speed.gd
# The battle is a stand-in, and its own work isn't counted. The aim is 0.1 ms on average on a player's PC, which nobody has
# measured in the game yet. So the limits here only notice when the engine gets slower: they are a third above what it
# took in December 2026, and pace.gd fits them to the computer. Raise one only with a reason in the commit.
# The second line is for a game layer that can't tell what changes. The engine then has to ask, and may take four times as long.

const HOME := "res://scenario_box/"
const LIMITS := {"told what changes": [0.36, 1.1], "asking by itself ": [1.3, 2.6]}       # milliseconds: average, 99 of 100 ticks
const TICKS := 20 * 180


class Facts:
	var men := {}
	var places := {}
	func group(n): return {"men": men[n], "vehicles": 0, "men_at_start": 10, "vehicles_at_start": 0}
	func inside(n, place): return places.get(n + " " + place, 0)
	func side_inside(n, place): return places.get(n + " " + place, 0)
	func person(_n): return "well"
	func notices(_who): return null
	func shot_at(_who): return null


## The game layer to come: it says what has changed.
class Watching extends Facts:
	var list := []
	var numbers := {}
	var known := {}
	var shot := {}
	func notices(who): return known.get(who, {"count": 0})
	func shot_at(who): return shot.get(who, false)
	func where(_n): return [0, 0]
	func watch(what: Array) -> void:
		list = what
		for i in list.size(): numbers["%s %s %s" % [list[i].what, list[i].who, list[i].get("place", "")]] = i
	func watched(i: int):
		var x: Dictionary = list[i]
		if x.what == "notices": return notices(x.who)
		if x.what == "shot_at": return shot_at(x.who)
		return group(x.who) if x.what == "group" else (person(x.who) if x.what == "person" else inside(x.who, x.place))


func _init() -> void:
	var bad := 0
	var slowness: float = load("res://dev/tests/pace.gd").slowness()
	for facts in [Watching.new(), Facts.new()]:
		var got := measure(facts)
		for i in 2:                          # the best of three, because the computer has other things to do as well
			var again := measure(facts.get_script().new())
			if again[0] < got[0]: got = again
		var name := "told what changes" if facts is Watching else "asking by itself "
		var limit: Array = LIMITS[name].map(func(x): return x * maxf(slowness, 0.5))
		var good: bool = got[0] <= limit[0] and got[1] <= limit[1]
		print("%s  %s: %.3f ms on average (limit %.2f), %.3f ms for 99 of 100 ticks (limit %.2f), %.3f ms at most. %d events ran" % ["ok   " if good else "FAIL ", name, got[0], limit[0], got[1], limit[1], got[2], got[3]])
		bad += int(not good)
	quit(1 if bad else 0)


func scenario() -> Dictionary:
	var s := {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "story"}}, "seats": {"one": {"side": "west", "name": "One"}},
		"places": {}, "groups": {}, "values": {"alarm": {"type": "switch", "start": false}, "n": {"type": "number", "start": 0}}, "goals": {}, "talks": {}, "events": {}, "ends_by": "events",
		"own_steps": {}, "people": {}, "sums": {}}
	for i in 10: s.places["p%d" % i] = {"at": [i * 100, 0], "radius": 50}
	for i in 40:
		s.groups["g%d" % i] = {"side": "west" if i < 20 else "east", "units": ["rifles"], "at": "p0"}
		if i < 20: s.groups["g%d" % i]["seat"] = "one"
	var script = load(HOME + "format/script.gd").new()
	script.setup(JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json")))
	var conditions := [
		func(i): return {"enters": "p%d" % (i % 10), "who": "g%d" % (i % 40)},
		func(i): return {"all": [{"half": "g%d" % (i % 40)}, {"value": "alarm"}]},
		func(i): return {"any": [{"gone": "g%d" % (i % 40)}, {"holds": "p%d" % (i % 10), "side": "east"}, {"after": "9:00"}]},
		func(i): return {"is": "=men(\"g%d\") + men(\"g%d\") < n + 6" % [i % 40, (i + 7) % 40]},
		func(i): return {"all": [{"not": {"arrived": "g%d" % (i % 40)}}, {"men": "g%d" % (i % 40), "at_most": 4}, {"enters": "p%d" % (i % 10), "who": "west", "at_least": 5}]},
		func(i): return {"all": [{"notices": "g%d" % (i % 40)}, {"not": {"shot_at": "g%d" % (i % 40)}}]}]
	for i in 200:
		s.events["e%d" % i] = {"when": conditions[i % 6].call(i), "repeat": {"rest": "0:20"}, "do": [
			{"if": {"alive": "g%d" % (i % 40)}, "then": [{"order": "g%d" % (i % 40), "do": "hold", "place": "p%d" % (i % 10)}], "else": [{"add": "n", "by": 1}]}, {"wait": "0:02"}, {"set": "alarm", "to": i % 2 == 0}]}
	for i in 20:
		s.events["w%d" % i] = {"when": {"after": "0:01"}, "do": [{"while": {"after": "0:00"}, "do": [{"wait_until": {"all": [{"half": "g%d" % i}, {"enters": "p1", "who": "g%d" % i}]}, "give_up": "0:30"}]}]}
	for e in s.events.values():
		if e.when.has("is"): s.sums[e.when["is"]] = script.sum(e.when["is"])
	return s


func measure(facts: Facts) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var s := scenario()
	for n in s.groups: facts.men[n] = 10
	var e = load(HOME + "story/engine.gd").new()
	e.setup(s, facts, {"seed": 1})
	e.hear({"m": "placed", "missing": []})
	var took := []
	var runs := 0
	for tick in TICKS:
		var changed := []
		for i in 1:                          # 20 changes in a second: men who fall, and men who walk in and out of places
			var n := "g%d" % (dice.randi() % 40)
			if dice.randi() % 3 == 0:
				facts.men[n] = clampi(facts.men[n] + dice.randi() % 5 - 2, 0, 10)
				changed.append("group %s " % n)
			elif facts is Watching and dice.randi() % 3 == 0:
				if dice.randi() % 2:
					facts.known[n] = {"count": dice.randi() % 4, "by": n, "seen": "g0", "at": [5, 5]}
					changed.append("notices %s " % n)
				else:
					facts.shot[n] = dice.randi() % 2 == 0
					changed.append("shot_at %s " % n)
			else:
				var place := "p%d" % (dice.randi() % 10)
				var who: String = n if dice.randi() % 3 else ["west", "east"][dice.randi() % 2]
				facts.places[who + " " + place] = dice.randi() % 8
				changed.append("inside %s %s" % [who, place])
		var messages := []
		if facts is Watching:
			for key in changed:
				if facts.numbers.has(key): messages.append({"m": "changed", "watch": facts.numbers[key]})
		var from := Time.get_ticks_usec()
		for m in messages: e.hear(m)
		e.tick(0.05)
		var orders: Array = e.for_game()
		e.for_screens()
		took.append((Time.get_ticks_usec() - from) / 1000.0)
		for m in orders: e.hear({"m": "done", "id": m.id})
	runs = e.report().events.values().reduce(func(a, b): return a + b, 0)
	if e.report().stopped != "": print("stopped: ", e.report().stopped)
	e.let_go()
	var sum: float = took.reduce(func(a, b): return a + b, 0.0)
	took.sort()
	return [sum / took.size(), took[int(took.size() * 0.99)], took.back(), runs]
