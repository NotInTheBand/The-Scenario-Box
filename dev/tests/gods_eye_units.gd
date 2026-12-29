extends SceneTree
# Gods Eye View, units: what is counted, said and refused before anybody is placed, and what undo would do. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/gods_eye_units.gd [-- a part of a test's name]
# Battle, field and hand are made up here. Placing itself is tried with the whole mod, outside of the repository.

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

class Man extends Node3D:
	var dead := false
	var is_man := true
	var number := 0
	var carrier = null

class Field:
	const MEN := {"rifles": [0, 0, 1], "medic": [3]}
	const HULLS := {"tank": ["A", "B"], "truck": ["C", "C"]}
	var all := []
	var walls := []                  # places where nobody can stand
	func on_field() -> Array: return all.filter(func(u): return not u.dead)
	func there(units: Array) -> Array: return units
	func is_man(u) -> bool: return u.is_man
	func riders(_v) -> Array: return []
	func aboard(units: Array) -> Array: return units.filter(func(u): return u.carrier != null)
	func value(_file: String, _list: String, n: String) -> int: return {"A": 1, "B": 2, "C": 3}[n]
	func asked_as(number: int) -> int: return 1 if number == 4 else number        # 4 is what one side gets for "A"
	func word_for(number: int) -> String: return "tank" if number in [1, 2, 4] else "truck"
	func has_fog() -> bool: return false
	func can_place(number: int) -> bool: return number != 5
	func open_near(at: Vector3, _room := 0.0) -> Vector3: return at + Vector3(5, 0, 0) if at in walls else at
	func is_open_ground(at: Vector3, _room := 0.0) -> bool: return not at in walls
	func average(units: Array) -> Vector3:
		var sum := Vector3.ZERO
		for u in units:
			sum += u.position
		return sum / maxf(1.0, units.size())
	func stay(_units: Array, _but_back := false) -> void: pass

class Hand extends RefCounted:
	static var moved := []
	func begin() -> void: pass
	func setup(_f, _t, _h) -> void: pass
	func missing() -> Array: return []
	func newest(n: String) -> String: return n
	func number(u) -> String: return "#%d" % u.number
	func health(_u) -> float: return 1.0
	func facing(_u) -> float: return 90.0
	func seen_from(_men: Array, _at: Vector3) -> bool: return true
	func around(units: Array, at: Vector3, _turned := 0.0, _most := 25.0) -> Dictionary:
		var out := {}
		for u in units:
			out[u] = [at, 0.0]
		return out
	func put(places: Dictionary) -> void:
		moved.append(places)
		for u in places:
			u.global_position = places[u][0]

class Types:
	func of(_u): return null
	func missing() -> Array: return []

class Land:
	func ground_at(_p: Vector2) -> float: return 0.0

class Battle:
	var before_going := Callable()
	var brings := Callable()
	var field := Field.new()
	var types := Types.new()
	var land := Land.new()
	var words_list := {}
	var load_part := func(_path: String): return Hand
	var brought := {}
	var _reader = self
	var _start := {"seat": "second"}
	var _people := {}
	var _were := {}
	var _orders := {}
	var _groups := {}
	var _s := {}
	func scenario() -> Dictionary: return _s
	func _units(n: String) -> Array: return _groups[n].men + _groups[n].vehicles
	func words(text): return "Old Guard" if text == "@guard" else text

class Mode:
	var battle := Battle.new()
	var control = null
	var story = null
	func new_name() -> String: return "eye_1"

var catcher := Catcher.new()
var ran := 0
var bad := 0
var mode: Mode
var units


func _initialize() -> void:
	OS.add_logger(catcher)
	await process_frame
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			catcher.errors.clear()
			_fresh()
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			for u in mode.battle.field.all:
				u.free()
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


func _fresh() -> void:
	mode = Mode.new()
	var b := mode.battle
	b.words_list = load("res://scenario_box/format/reader.gd").read_words("res://scenario_box/format/words.json")
	b._s = {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}, "south": {"led_by": "story"}},
		"seats": {"first": {"side": "west"}, "second": {"side": "west"}},
		"unit_types": {"guard_x": {"unit": "rifles", "says": "@guard", "men": 8, "vehicle": false, "with": {}}, "pair": {"unit": "rifles", "says": "Pair", "men": 2, "vehicle": false, "with": {}}},
		"groups": {"alpha": {"side": "west", "units": ["rifles"]}, "red": {"side": "east", "units": ["tank"]}}}
	b._groups = {"alpha": _group("west", 3), "red": _group("east", 1)}
	units = load("res://scenario_box/gods_eye/units.gd").new()
	units.setup(mode)


func _group(side: String, men: int) -> Dictionary:
	var g := {"side": side, "owner": "story", "men": [], "vehicles": [], "men_at_start": men, "vehicles_at_start": 0, "general": null}
	for i in men:
		var m := Man.new()
		root.add_child(m)
		m.number = mode.battle.field.all.size() + 1
		m.position = Vector3(i * 2, 0, 0)
		m.set_meta(&"scenario_group", "alpha" if side == "west" else "red")
		mode.battle.field.all.append(m)
		g.men.append(m)
	return g


# --- The tests ---------------------------------------------------------------------------------

# A role above the battle has no side.
func test_a_role_without_a_side() -> void:
	mode.battle._s = {"sides": {"west": {"led_by": "players"}, "east": {"led_by": "players"}}, "seats": {"god": {"name": "God"}, "one": {"side": "west", "name": "One"}}}
	mode.battle._start = {"seat": "god"}
	check(units.seat_for("west") == "one" and units.seat_for("west", "god") == "one" and units.seat_for("east") == "", "nobody is led by it")
	check(units._owner_for("west") == "player" and units._owner_for("east") == "story", "sides know who leads them")


func test_counting() -> void:
	var rifles: int = mode.battle.words_list.units.rifles.men
	same(units.count(["rifles"]), {"men": rifles, "vehicles": 0}, "a squad as the word list has it")
	same(units.count(["rifles:4", "tank", "truck:2"]), {"men": 4, "vehicles": 3}, "numbers in it")
	same(units.count(["pair"]).men, 2, "an own type with men of its own")
	for wrong in [[], null, "rifles", ["dragons"], ["rifles:0"], ["rifles:-3"], ["rifles:x"], ["rifles:1000"], [7]]:
		check(units.count(wrong).has("why"), "refused: " + str(wrong))
	for n in units.SETS:
		check(not units.count(units.SETS[n]).has("why") and units.count(units.SETS[n]).men <= units.MOST_AT_ONCE, "the ready-made one \"%s\" can be placed" % n)


func test_cards() -> void:
	var cards: Array = units.kinds()
	same(cards.size(), mode.battle.words_list.units.size() + 2, "every unit and every own type")
	for c in cards:
		check(c.title != "" and c.off == "" and (c.men > 0 or c.vehicle), "a title and somebody in it: " + str(c))
	same(units.title(["guard_x"]), "Old Guard", "an own type by its name")
	check(units.title(["rifles", "mg", "medic"]).ends_with(" and 2 more"), "several")


func test_limits() -> void:
	same(units.limits().men, [4, units.LIMITS.men[0], units.LIMITS.men[1]], "everybody counts")
	same(units.fits(["rifles:8"], "west", [10, 20]).at, [10.0, 20.0], "room for a squad")
	same(units.fits(["rifles:8"], "west", [10, 20]).note, "", "and nothing to say about it")
	var most: Array = units.LIMITS.men.duplicate()
	for i in most[0] - 6:
		_more()
	check(units.fits(["rifles:8"], "west", [10, 20]).ok and str(most[0] + 6) in units.fits(["rifles:8"], "west", [10, 20]).note, "a warning with the number")
	for i in most[1] - most[0]:
		_more()
	var no: Dictionary = units.fits(["rifles:8"], "west", [10, 20])
	check(not no.ok and str(most[1]) in no.why, "the end with the number")
	check(units.fits(["tank"], "west", [10, 20]).ok, "a vehicle still fits")
	mode.battle.field.all[-1].dead = true
	same(units.limits().men[0], most[1] - 3, "the dead don't count")


func _more() -> void:
	var m := Man.new()
	root.add_child(m)
	mode.battle.field.all.append(m)


func test_room() -> void:
	mode.battle.field.walls = [Vector3(10, 0, 20), Vector3(50, 0, 50), Vector3(55, 0, 50)]
	var f: Dictionary = units.fits(["rifles"], "west", [10, 20])
	check(f.ok and f.at == [15.0, 20.0] and f.note != "", "beside a wall, and it is said")
	check(not units.fits(["rifles"], "west", [50, 50]).ok, "no room at all")
	check(not units.act_put({"a": "put", "who": ["alpha"], "at": [50, 50]}).ok, "nobody is moved into a wall")


func test_seen() -> void:
	check(units.fits(["tank"], "east", [0, 0]).seen, "players on the other side see it")
	check(not units.fits(["tank"], "west", [0, 0]).seen, "their own don't count")


func test_owner_and_seat() -> void:
	same([units._owner_for("west"), units._owner_for("east"), units._owner_for("south")], ["player", "ai", "story"], "who leads a new group")
	var entry := {"side": "west", "owner": "player"}
	units._seat(entry, "")
	same(entry.get("seat"), "second", "it goes to the host")
	units._seat(entry, "first")
	same(entry.get("seat"), "first", "or to whom the host says")
	entry = {"side": "east", "owner": "ai"}
	units._seat(entry, "")
	check(not entry.has("seat"), "the AI has no seat")
	mode.battle._s.erase("seats")
	same(units._owner_for("west"), "story", "without seats no player can have it")


func test_who() -> void:
	same(units.things(["alpha"]).size(), 3, "a group")
	same(units.things(["#1", "alpha"]).size(), 3, "nobody twice")
	same(units.things(["#2"]).map(func(m): return m.number), [2], "one man")
	same(units.names_of(units.things(["#2"])[0]), ["alpha", "#2"], "and back")
	mode.battle._groups.alpha.men[0].dead = true
	same(units.things(["alpha"]).size(), 2, "the dead aren't among them")
	for a in ["put", "turn", "copy", "heal", "remove", "kill", "split", "join"]:
		check(not units.call("act_" + a, {"a": a, "who": ["nobody", "#77", "#x"], "at": [0, 0], "facing": 0}).ok, "%s without anybody" % a)


func test_put_and_undo() -> void:
	var a: Dictionary = units.act_put({"a": "put", "who": ["alpha"], "at": [100, 50]})
	check(a.ok and units.things(["alpha"]).all(func(m): return m.position == Vector3(100, 0, 50)), "moved")
	var undo = JSON.parse_string(JSON.stringify(a.undo))
	check(units.act_put(undo[0]).ok, "taken back")
	same(units.things(["alpha"]).map(func(m): return m.position.x), [0.0, 2.0, 4.0], "each where he was")


func test_words_for_who_is_there() -> void:
	var was := {"men": [], "vehicles": [{"kind": 2}, {"kind": 3}, {"kind": 1, "type": "pair"}]}
	for i in 2:
		was.men.append({"squad": 0, "kind": 0})
	was.men.append({"squad": 1, "kind": 3})
	was.men.append({"squad": 2, "kind": 0, "type": "guard_x"})
	same(units.words_for(was), ["rifles:2", "medic:1", "guard_x:1", "tank", "truck", "pair"], "the nearest words")
	same(units.words_for({"men": [], "vehicles": [{"kind": 4}]}), ["tank"], "also for what one side gets of its own")
	same(units._spelled(["truck:2", "rifles:60", "medic", "guard_x"]), ["truck", "truck", "rifles:40", "rifles:20", "medic", "guard_x"], "as a scenario has to spell it")


func test_two_of_the_same_name() -> void:
	for x in [["a", "rifles", null], ["b", "rifles", null], ["c", "", "Alpha 1"], ["d", "", "Alpha 1"]]:
		mode.battle._s.groups[x[0]] = {"side": "east", "units": ["rifles", "mg"] if x[2] == null else ["rifles"]}
		if x[2] != null:
			mode.battle._s.groups[x[0]]["name"] = x[2]
	var says := ["a", "b", "c", "d"].map(units.called)
	check(says[0].ends_with("and 1 more") and says[1] == says[0] + " (2)", str(says))
	same(says.slice(2), ["Alpha 1", "Alpha 1 (2)"], "a number beside a number")
