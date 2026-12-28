extends SceneTree
## Every order in a battle has to end some time, or a mission that waits for its end waits for ever. Needs nothing from the
## game: men are points that go where a try puts them. Run it after a change to how battle.gd follows orders.

const HOME := "res://scenario_box/game/"
const STEP := 0.5
const HOUR := 3600.0


class Man extends Node3D:
	var dead := false


## Stands in for field.gd: whom it is told to send goes nowhere.
class Field:
	var sent := 0
	func able(units: Array) -> Array: return units.filter(func(u): return not u.dead)
	func there(units: Array) -> Array: return units
	func flat(at: Vector3) -> Vector2: return Vector2(at.x, at.z)
	func middle(units: Array) -> Vector3: return average(able(units))
	func average(units: Array) -> Vector3: return units.reduce(func(sum, u): return sum + u.position, Vector3.ZERO) / maxf(units.size(), 1.0)
	func aboard(_men, _in_these := []) -> Array: return []
	func go(_units, _how, _at) -> void: sent += 1
	func press(_units, _at, _again, _led, _halted, _alone) -> bool: return false
	func walk_on(_units, _how, _at) -> void: pass
	func drive_on(_units, _at, _reach) -> void: pass
	func stop_pushing(_units) -> void: pass
	func stop_falling_back(_units) -> void: pass
	func fall_back(_units, _at, _now, _shot_at := false) -> bool: return false
	func fall_back_still(_units) -> bool: return false
	func stay(_units, _but_back := false) -> void: pass
	func leave_guns(_units) -> void: pass
	func is_artillery(_x) -> bool: return true


class Noticing:
	func is_shot_at(_n) -> bool: return false
	var battle
	func near(n: String, at: Vector3, radius: float) -> int:
		return battle._units(n).filter(func(u): return not u.dead and Vector2(u.position.x, u.position.z).distance_to(Vector2(at.x, at.z)) <= radius).size()
	func sees(_n) -> bool: return false
	func look_for(_n) -> void: pass


class Engine_:
	var heard := []
	func hear(m: Dictionary) -> void: heard.append(m)


var _failed := 0
var _battle_script = load(HOME + "battle.gd")
var b


func _check(what: String, good: bool) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	_failed += int(not good)


func _initialize() -> void:
	try.call_deferred()


# Eight of ours at `ours`, four of theirs at `theirs`. "goal" is a place around the group "guide", which is on nobody's list.
func _begin(ours: float, theirs: float, guide := 0.0) -> void:
	if b != null:
		_end()
	b = _battle_script.new()
	b.field = Field.new()
	b.noticing = Noticing.new()
	b.noticing.battle = b
	b._engine = Engine_.new()
	b._s = {"places": {"goal": {"around": "guide", "radius": 20}, "point": {"at": [0, 0], "radius": 20}}, "groups": {}}
	for x in [["ours", 0, 8, ours], ["theirs", 1, 4, theirs], ["guide", 0, 1, guide]]:
		var men := []
		for i in x[2]:
			men.append(Man.new())
			men[-1].position = Vector3(x[3], 0, 0)
			root.add_child(men[-1])
		b._groups[x[0]] = {"men": men, "vehicles": [], "team": x[1], "owner": "story", "quiet": false, "general": null, "players": false, "lent": false, "seat": ""}


func _end() -> void:
	for n in b._groups:
		for m in b._groups[n].men:
			m.free()
	b.free()
	b = null


func _put(n: String, at: float) -> void:
	for m in b._groups[n].men:
		m.position.x = at


func _give(what: String, place := "point") -> void:
	b._order("ours", {"id": 1, "do": what, "place": place})


# Lets the time pass until there is an answer. `each` is told the time before every step.
func _answer(each := Callable(), most := HOUR) -> Array:
	var from: float = b._clock
	while b._engine.heard.is_empty() and b._clock - from < most:
		if each.is_valid():
			each.call(b._clock - from)
		b._clock += STEP
		if b._orders.has("ours"):
			b._follow("ours", b._orders.ours)
	var said: Dictionary = b._engine.heard[0] if not b._engine.heard.is_empty() else {"m": "nothing"}
	return [said.m, said.get("why", ""), b._clock - from]


# What a step said about players stays true for those who come anew, as in the engine. And what a save may say about a group.
func _groups_keep() -> void:
	_begin(0, 5)
	b._s["groups"] = {"ours": {"side": "west", "players": true}, "theirs": {"side": "east"}, "guide": {"side": "west"}}
	b._teams = {"west": 0, "east": 1}
	var before: Dictionary = b._groups.ours
	b._groups.erase("ours")
	b._groups["ours"] = b._new_group("ours")
	_check("at first it is as the scenario says", b._groups.ours.players == true)
	b._carry_out({"m": "may_lead", "id": 1, "group": "ours", "on": false})
	b._groups["ours"] = b._new_group("ours")
	_check("whoever comes anew is as closed to players as those before", b._groups.ours.players == false)
	var save := {"orders": {}, "shells": [], "falling": [], "people": {}, "were": {}, "said": []}
	_check("a save says who leads a group", b._is_ours(save.merged({"groups": {"ours": {"owner": "ai", "players": false}}})) == true)
	for x in ["men", "vehicles", "side", "team"]:
		_check("a save can't bring its own \"%s\"" % x, b._is_ours(save.merged({"groups": {"ours": {x: b._groups.ours[x]}}})) == false)
	b._groups["ours"] = before


func try() -> void:
	_groups_keep()
	_begin(0, 5)
	_give("attack")
	var got := _answer()
	_check("both in the place and nobody falls: %s" % [got], got[1] == "stuck" and got[2] > 170 and got[2] < 200)
	_check("they were sent once more before that", b.field.sent == 2)

	_begin(0, 5)
	_give("attack")
	got = _answer(func(t): if int(t) % 80 == 79: b._groups.theirs.men[int(t) / 80 % 4].dead = true)
	_check("a fight in which men fall goes on until it's won: %s" % [got], got[0] == "done" and got[2] > 300)

	_begin(0, 5)
	_give("attack")
	got = _answer(func(t): b._groups.theirs.men[0].dead = int(t / 40) % 2 == 0)
	_check("new men again and again, and still an end: %s" % [got], got[1] == "stuck" and got[2] > 800 and got[2] < 920)

	_begin(100, 60)
	_give("attack")
	got = _answer()
	_check("halted in front of an enemy: %s" % [got], got[1] == "stuck" and got[2] > 340 and got[2] < 380)

	_begin(24, 100)
	_give("attack")
	got = _answer()
	_check("at the edge of a place that nobody holds any more, it is taken: %s" % [got], got[0] == "done" and got[2] > 55 and got[2] < 75)

	_begin(24, 28)
	_give("attack")
	got = _answer()
	_check("but not with an enemy still beside it: %s" % [got], got[1] == "stuck")

	_begin(40, 5000)
	_give("attack")
	got = _answer()
	_check("and not from further away: %s" % [got], got[1] == "stuck")

	_begin(300, 5000)
	_give("move")
	got = _answer()
	_check("nobody near and no way: %s" % [got], got[1] == "stuck" and got[2] > 110 and got[2] < 140)

	_begin(200, 5000)
	_give("move", "goal")
	got = _answer(func(t): _put("guide", -4.0 * t); _put("ours", 200.0 - 2.0 * t))
	_check("after somebody who is quicker: %s" % [got], got[1] == "stuck" and got[2] < 920)

	_begin(200, 5000)
	_give("move", "goal")
	got = _answer(func(t): _put("guide", -4.0 * minf(t, 200.0)); _put("ours", 200.0 - 2.0 * t))
	_check("who stops in the end, so they get there: %s" % [got], got[0] == "done")

	_begin(0, 5000)
	_give("hold", "goal")
	got = _answer()
	b._engine.heard.clear()
	var later := _answer(func(t): _put("guide", 3.0 * t); _put("ours", 3.0 * t - 60.0), 2000.0)
	_check("whoever stays with somebody goes on for good: %s, then %s" % [got, later], got[0] == "done" and later[0] == "nothing" and b._orders.has("ours"))

	var open := []
	for i in 60:
		var dice := RandomNumberGenerator.new()
		dice.seed = i
		var what: String = ["move", "attack", "hold", "withdraw", "search"][i % 5]
		_begin(dice.randf_range(-300, 300), dice.randf_range(-100, 100))
		_give(what, "goal" if i % 2 == 0 else "point")
		got = _answer(func(_t):
			for n in b._groups:
				for m in b._groups[n].men:
					m.position.x += dice.randf_range(-3, 3)
			var some: Man = b._groups.theirs.men[dice.randi() % 4]
			some.dead = dice.randf() < 0.5)
		if got[0] == "nothing":
			open.append([i, what])
	var two := [Vector3(0, 0, -236), Vector3(-100, 0, -280)]
	_check("a battle begins with the view between two groups of ours", b.middle_to_see(two).is_equal_approx(Vector3(-50, 0, -258)))
	two = [Vector3(0, 0, 0), Vector3(20, 0, 0), Vector3(900, 0, 0)]
	_check("or on one of them, if they are far apart", b.middle_to_see(two) == Vector3(20, 0, 0))
	_check("60 battles by chance, and every order has an end: %s" % [open], open.is_empty())
	_end()
	print("All good." if _failed == 0 else "%d FAILED" % _failed)
	quit(int(_failed > 0))
