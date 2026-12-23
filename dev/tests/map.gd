extends SceneTree
# Tests of everything about maps: data, edits with undo, checks, pieces, writing files. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/map.gd [-- a part of a test's name]
# Any script error counts as a failure. All maps in here are made up.

const HOME := "res://scenario_box/"

var words: Dictionary
var data                    # map_data.gd
var bad := 0
var ran := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	words = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	data = load(HOME + "format/map_data.gd").new()
	data.setup(words)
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
	check(JSON.stringify(a, "", false) == JSON.stringify(b, "", false), "%s: %s, and should be %s" % [what, str(a), str(b)])


func near(a, b, what: String) -> void:
	check(a.distance_to(b) < 0.11 if a is Vector2 else absf(a - b) < 0.11, "%s: %s, and should be %s" % [what, str(a), str(b)])


# --- A made-up scenario and a made-up look at its map

func scenario() -> Dictionary:
	return {
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "story"}},
		"places": {"farm": {"at": [100, 100], "radius": 40}, "way": {"path": [[0, 0], [50, 50]]}},
		"map": {
			"code": "W2-1C4T-R1H1W1-F-ABC", "game": "0.1",
			"works": {
				"trench_1": {"kind": "trench", "side": "west", "points": [[-40, 0], [0, 0], [40, 0]]},
				"wire_1": {"kind": "wire", "side": "west", "points": [[-40, -30], [40, -30]], "something_new": 7},
				"nest": {"kind": "gun_nest", "side": "west", "at": [0, 8], "facing": 0}},
			"buildings": {
				"farmhouse": {"kind": "farm", "at": [100, 100], "size": [12, 8], "facing": 90, "floors": 1, "seed": 7}},
			"craters": {"hole": {"at": [60, 60], "radius": 3}}}}


func survey() -> Dictionary:
	return {
		"code": "W2-1C4T-R1H1W1-F-ABC", "game": "0.1", "half": 726.4,
		"country": {
			"towns": {"mill": {"kind": "town", "at": [300, 0], "radius": 64}, "ford": {"kind": "town", "at": [-300, 0], "radius": 64}},
			"roads": {"road_1": {"points": [[300, 0], [-300, 0.04]]}, "road_2": {"points": [[0, 500], [0, 0]]}, "road_3": {"points": [[300, 0], [300, -500]]}},
			"rivers": {"river_1": {"points": [[-800, 200], [800, 210]], "width": 20}},
			"woods": {"wood_1": {"outline": [[400, 400], [500, 400], [450, 500]], "density": 70}},
			"plateaus": {"hill": {"outline": [[-500, -500], [-300, -500], [-300, -300], [-500, -300]], "level": 1, "ramps": [{"at": [-300, -400], "width": 14}]}},
			"starts": {"south": {"at": [0, 500]}, "north": {"at": [300, -500]}}},
		"streets": [{"points": [[300, -40], [300, 40]], "width": 6}],
		"houses": [{"at": [320, 20], "size": [10, 8], "facing": 0, "kind": "house", "floors": 1}],
		"bridges": [], "problems": []}


func opened(s := {}):
	var e = load(HOME + "edit/edits.gd").new()
	e.setup(data, scenario() if s.is_empty() else s)
	return e


# --- Data

func test_every_kind_can_be_made() -> void:
	for layer in data.layers():
		for kind in data.kinds(layer) if not data.kinds(layer).is_empty() else [""]:
			var e: Dictionary = data.fresh(layer, kind, Vector2(3, 4))
			var fields: Dictionary = data.fields_of(layer, e)
			for f in fields:
				check(not fields[f].needed or e.has(f) or fields[f].type == "side", "%s %s has its %s" % [layer, kind, f])
				check(fields[f].has("type") and fields[f].has("text"), "%s %s says what %s is" % [layer, kind, f])
			check(data.about(layer, e).has("one") and data.about(layer, e).has("many"), "%s %s has names" % [layer, kind])
			near(data.middle_of(layer, e), Vector2(3, 4), "%s %s is where it was put" % [layer, kind])


func test_directions_and_footprints() -> void:
	near(data.direction(0), Vector2(0, -1), "north")
	near(data.direction(90), Vector2(1, 0), "east")
	near(data.degrees(Vector2(-1, 0)), 270.0, "west")
	var b := {"kind": "house", "at": [10, 20], "size": [12, 8], "facing": 0}
	same(data.footprint(b), Rect2(4, 16, 12, 8), "house to the north")
	b.facing = 270
	same(data.footprint(b), Rect2(6, 14, 8, 12), "house to the west")
	same(data.size_of({"kind": "block", "sections": 3}), Vector2(45, 12), "a block")
	near(data.facing_of({"kind": "trench", "points": [[0, 0], [10, 0]]}), 0.0, "drawn to the east, it looks north")
	near(data.facing_of({"kind": "trench", "points": [[0, 0], [0, 0]]}), 0.0, "no direction")
	near(data.half_of({"code": "W2-1C4T-R1H1W1-F-ABC"}), 726.0, "size from the code")
	near(data.half_of({"code": "NOT-CHOSEN-YET"}), 0.0, "no size")
	near(data.half_of({"code": 5}), 0.0, "no code")


func test_hitting_things() -> void:
	var s := scenario()
	var trench: Dictionary = s.map.works.trench_1
	check(data.is_hit("works", trench, Vector2(10, 0.5)), "on the trench")
	check(not data.is_hit("works", trench, Vector2(10, 4)), "beside the trench")
	check(data.is_hit("works", trench, Vector2(10, 4), 4), "near the trench")
	check(data.is_hit("buildings", s.map.buildings.farmhouse, Vector2(103, 105)), "in the house, which is turned")
	check(not data.is_hit("buildings", s.map.buildings.farmhouse, Vector2(105, 100)), "beside the turned house")
	check(data.is_hit("country.woods", survey().country.woods.wood_1, Vector2(450, 430)), "in the wood")
	check(data.is_hit("places", s.places.farm, Vector2(130, 100)), "in a place")
	check(is_inf(data.distance_to("groups", {"at": "farm"}, Vector2.ZERO)), "a group has no place of its own")


func test_snapping() -> void:
	var s := scenario()
	same(data.snap(Vector2(38, 3), s).to, "point", "the end of the trench")
	same(data.snap(Vector2(20, 3), s, {}, {"to": ["trench"]}), {"at": Vector2(20, 0), "to": "trench", "facing": 90.0}, "the trench")
	same(data.snap(Vector2(20, 3), s, {}, {"to": ["trench"], "without": ["works.trench_1"]}).to, "", "not to itself")
	same(data.snap(Vector2(200, 5), s, survey(), {"to": ["road"]}).at.round(), Vector2(200, 0), "a road of the map")
	same(data.snap(Vector2(302, 30), s, survey(), {"to": ["road"]}).at, Vector2(300, 30), "a street")
	same(data.snap(Vector2(-302, -350), s, survey(), {"to": ["edge"]}).at, Vector2(-300, -350), "a cliff")
	same(data.snap(Vector2(203, 299), s), {"at": Vector2(205, 300), "to": "grid", "facing": 0.0}, "the grid")


func test_fingerprint() -> void:
	var a := survey()
	var b: Dictionary = JSON.parse_string(JSON.stringify(a))
	same(data.fingerprint(a), data.fingerprint(b), "the same after a file")
	b.country.towns = {"ford": b.country.towns.ford, "mill": b.country.towns.mill}
	same(data.fingerprint(a), data.fingerprint(b), "in another order")
	b.country.towns.mill.at[0] = 301
	check(data.fingerprint(a) != data.fingerprint(b), "a moved town changes it")


# --- Edits

func test_adding_changing_removing() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	var told := []
	e.changed.connect(func(ids): told.append(ids))
	same(e.add("works", {"kind": "trench", "points": [Vector2(1.04, 2), Vector2(9, 9)]}), "works.trench_2", "a free name")
	same(e.entry("works.trench_2").points, [[1, 2], [9, 9]], "written neatly")
	check(e.change("works.trench_2", {"side": "east", "shape": "zigzag"}), "changed")
	check(e.change("works.trench_2", {"shape": null}), "a field taken away")
	same(e.entry("works.trench_2"), {"kind": "trench", "points": [[1, 2], [9, 9]], "side": "east"}, "what is left")
	check(e.remove(["works.trench_1", "buildings.farmhouse"]), "removed two")
	same(told, [["works.trench_2"], ["works.trench_2"], ["works.trench_2"], ["works.trench_1", "buildings.farmhouse"]], "who was told")
	same(e.undo_text(), "Delete 2 things", "its name")
	for i in 4:
		check(not e.undo().is_empty(), "undo %d" % i)
	same(e.scenario, before, "everything as before, in the same order")
	same(e.undo(), [], "nothing left")
	for i in 4:
		e.redo()
	check(not e.scenario.map.works.has("trench_1") and e.scenario.map.works.has("trench_2"), "all done again")
	check(not e.can_redo() and e.can_undo(), "nothing to do again")


func test_what_cannot_be_done_changes_nothing() -> void:
	var e = opened()
	var before: String = JSON.stringify(e.scenario)
	same(e.add("nothing", {}), "", "no such layer")
	same(e.add("works", {"kind": "wire"}, "nest"), "", "a name that is taken")
	same(e.add("works", {"kind": "wire"}, "Bad Name"), "", "not a name")
	same(e.add("country.roads", {"points": []}), "", "a road on the code's own")
	check(e.why.contains("Take them over"), "says why: " + e.why)
	check(not e.change("works.gone", {"a": 1}), "no such thing")
	check(not e.remove([]) and not e.move(["works.gone"], Vector2.ONE), "nothing chosen")
	same(e.rename("works.nest", "wire_1"), "", "renamed to a taken name")
	same(e.rename("places.farm", "yard"), "", "a place that events may name")
	check(not e.set_point("works.trench_1", 3, Vector2.ZERO) and not e.set_point("works.nest", 0, Vector2.ZERO), "no such point")
	check(not e.remove_point("works.wire_1", 0), "too few points")
	check(not e.give_back("country.roads") and not e.take_over("works"), "nothing to give back")
	check(not e.set_part(["no", "such", "part"], 1), "no such part")
	same(JSON.stringify(e.scenario), before, "nothing changed")
	check(not e.can_undo(), "no step")
	e.change("works.nest", {"locked": true})
	check(not e.move(["works.nest"], Vector2.ONE) and e.why.contains("locked"), "locked")


func test_a_drag_is_one_step_and_stays_exact() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	e.begin("Move the trench")
	for i in 1000:
		e.move(["works.trench_1"], Vector2(0.013, 0))
	e.finish()
	same(e.entry("works.trench_1").points, [[-27, 0], [13, 0], [53, 0]], "13 metres")
	same(e.undo_text(), "Move the trench", "name")
	e.undo()
	same(e.scenario, before, "back")
	check(not e.can_undo(), "one step only")
	e.begin()
	e.turn(["works.trench_1"], 45, Vector2.ZERO)
	e.cancel()
	same(e.scenario, before, "called off")
	e.begin("Nothing")
	e.finish()
	e.begin("There and back")
	e.move(["works.nest"], Vector2(5, 5))
	e.move(["works.nest"], Vector2(-5, -5))
	e.finish()
	check(not e.can_undo(), "nothing happened, so there is no step")


func test_turning_and_mirroring() -> void:
	var e = opened()
	e.turn(["works.trench_1", "works.nest"], 90, Vector2.ZERO)
	same(e.entry("works.trench_1").points, [[0, -40], [0, 0], [0, 40]], "clockwise")
	same(e.entry("works.nest"), {"kind": "gun_nest", "side": "west", "at": [-8, 0], "facing": 90}, "the gun turns with it")
	near(data.facing_of(e.entry("works.trench_1")), 90.0, "the trench looks east")
	e.undo()
	e.turn(["buildings.farmhouse", "works.nest"], 50, Vector2(100, 100))
	same(e.entry("buildings.farmhouse").facing, 180, "with a building only quarters")
	same(e.entry("works.nest").facing, 90, "the gun too")
	e.undo()
	e.mirror(["works.trench_1", "works.nest"], Vector2(10, 0))
	same(e.entry("works.trench_1").points, [[60, 0], [20, 0], [-20, 0]], "mirrored")
	near(data.facing_of(e.entry("works.trench_1")), 0.0, "still looks north")
	same(e.entry("works.nest").at, [20, 8], "the gun is mirrored")


func test_points_names_and_other_parts() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	check(e.add_point("works.wire_1", 1, Vector2(0, -35)), "a point between")
	check(e.set_point("works.wire_1", 0, Vector2(-50, -30)), "a point moved")
	check(e.remove_point("works.wire_1", 2), "a point gone")
	same(e.entry("works.wire_1").points, [[-50, -30], [0, -35]], "the points")
	same(e.entry("works.wire_1").something_new, 7, "what nobody knows is kept")
	same(e.rename("works.wire_1", "front_wire"), "works.front_wire", "renamed")
	same(e.scenario.map.works.keys(), ["trench_1", "front_wire", "nest"], "in its old place")
	check(e.set_part(["map", "code"], "W1-X"), "another code")
	check(e.set_part(["title"], "New"), "a title")
	check(e.move(["places.way", "places.farm"], Vector2(1, 1)), "places move as well")
	same(e.scenario.places.way.path, [[1, 1], [51, 51]], "the path")
	while e.can_undo():
		e.undo()
	same(e.scenario, before, "back to the start")


func test_layers_of_the_land() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	e.begin("Draw a road")
	check(e.take_over("country.roads", survey()), "taken over")
	var id: String = e.add("country.roads", {"points": [[0, 0], [90, 90]]})
	e.finish()
	same(e.ids("country.roads").size(), 4, "three from the map and one of our own")
	same(e.entry("country.roads.road_1").points[1], [-300, 0], "neatly")
	same(id, "country.roads.road_4", "its name")
	var ids: Array = e.undo()
	same(e.scenario, before, "one step back, and the land comes from the code")
	check("country.roads.road_1" in ids and id in ids, "all roads were told: " + str(ids))
	e.redo()
	same(e.ids("country.roads").size(), 4, "and again")
	check(e.give_back("country.roads"), "given back")
	check(not e.scenario.map.has("country"), "no land left: " + str(e.scenario.map.get("country")))
	e.undo()
	same(e.ids("country.roads").size(), 4, "undone")
	e.scenario.map["country"] = null
	check(e.take_over("country.woods"), "empty, on a null")
	same(e.scenario.map.country, {"woods": {}}, "an empty layer")
	e.undo()
	check(e.scenario.map.has("country") and e.scenario.map.country == null, "null again")


func test_saved_or_not_and_history() -> void:
	var e = opened()
	check(e.is_saved(), "saved at first")
	e.move(["works.nest"], Vector2(1, 0))
	check(not e.is_saved(), "not after a step")
	e.mark_saved()
	e.move(["works.nest"], Vector2(1, 0))
	e.undo()
	check(e.is_saved(), "saved again after undo")
	e.undo()
	check(not e.is_saved(), "and not before it")
	e.move(["works.nest"], Vector2(0, 3))
	check(not e.is_saved(), "another way on isn't the saved one")
	var h: Dictionary = JSON.parse_string(JSON.stringify(e.history()))
	var other = opened(JSON.parse_string(JSON.stringify(e.scenario)))
	check(other.take_history(h), "taken after a battle: " + other.why)
	other.undo()
	near(data.middle_of("works", other.entry("works.nest")), Vector2(0, 8), "undone after a battle")
	check(not other.take_history(h), "not for another scenario")
	e = opened()
	for i in 250:
		e.move(["works.nest"], Vector2(1, 0))
	var steps := 0
	while e.can_undo():
		e.undo()
		steps += 1
	same(steps, 200, "steps that are kept")
	check(not e.is_saved(), "the saved one was too long ago")


func test_copy_and_place() -> void:
	var e = opened()
	var before: Dictionary = e.scenario.duplicate(true)
	var piece: Dictionary = e.copy(["works.trench_1", "works.nest", "buildings.farmhouse", "places.farm"])
	same(piece.works.trench_1.side, "own", "whose it is")
	same(piece.buildings.farmhouse.has("side"), false, "a house is nobody's")
	check(not piece.has("places"), "places stay")
	var ids: Array = e.place(piece, Vector2(200, 200), 90)
	same(ids.size(), 3, "three things: " + str(ids))
	same(e.entry(ids[0]).part_of, e.entry(ids[2]).part_of, "they belong together")
	same(e.with_parts([ids[0]]).size(), 3, "chosen together")
	same(e.entry("buildings.farmhouse_1").facing, 180, "turned")
	var a: Vector2 = data.middle_of("works", e.entry("works.nest_1")) - data.middle_of("buildings", e.entry("buildings.farmhouse_1"))
	near(a, Vector2(92, -100), "turned as a whole")
	same(e.entry("works.trench_2").side, "west", "the same side again")
	e.place(piece, Vector2(0, 200), 0, false, {"own": "east"})
	same(e.entry("works.trench_3").side, "east", "for the other side")
	check(e.entry("works.trench_3").part_of != e.entry("works.trench_2").part_of, "a piece of its own")
	e.undo()
	e.undo()
	same(e.scenario, before, "gone in two steps")
	same(e.copy(["places.farm"]), {}, "nothing to copy")
	same(e.place({"works": {}}, Vector2.ZERO), [], "an empty piece")


## Many random edits, undone and done again: it always has to come out the same.
func test_long_random_work() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for round in 60:
		var e = opened()
		var states := [JSON.stringify(e.scenario, "", false)]
		var spot := func(): return Vector2(dice.randf_range(-300, 300), dice.randf_range(-300, 300))
		for i in 60:
			var ids: Array = e.ids()
			var some := ids.filter(func(_x): return dice.randf() < 0.3)
			var one: String = ids[dice.randi() % ids.size()] if not ids.is_empty() else ""
			var grouped := dice.randf() < 0.2
			if grouped:
				e.begin("Several")
			for k in dice.randi_range(2, 5) if grouped else 1:
				match dice.randi() % 11:
					0, 1: e.add("works", data.fresh("works", data.kinds("works")[dice.randi() % 13], spot.call()))
					2: e.add("buildings", data.fresh("buildings", "house", spot.call()))
					3: e.remove(some)
					4: e.move(some, spot.call())
					5: e.turn(some, dice.randf_range(0, 360), spot.call())
					6: e.mirror(some, spot.call())
					7: e.place(e.copy(some), spot.call(), dice.randf_range(0, 360), dice.randf() < 0.5)
					8: e.rename(one, "name_%d" % i)
					9: e.take_over(["country.roads", "country.woods"][dice.randi() % 2], survey()) or e.give_back("country.roads")
					10: e.change(one, {"note": str(i), "locked": dice.randf() < 0.2})
			e.finish()
			if JSON.stringify(e.scenario, "", false) != states[-1]:
				states.append(JSON.stringify(e.scenario, "", false))
		for i in range(states.size() - 2, -1, -1):
			e.undo()
			if JSON.stringify(e.scenario, "", false) != states[i]:
				return check(false, "round %d, undo to %d:\n%s\n%s" % [round, i, JSON.stringify(e.scenario, "", false), states[i]])
		check(not e.can_undo(), "no more steps than changes")
		while e.can_redo():
			e.redo()
		same(JSON.stringify(e.scenario, "", false).length(), states[-1].length(), "and forward again")
