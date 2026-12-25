extends SceneTree
## Tests where the fords and marshes of a map lie (scenario_box/format/fords.gd) and what the checks say about them and about lakes:
##   godot --headless --no-header --path . --script dev/tests/fords.gd

const HOME := "res://scenario_box/"

var bad := 0
var fords: GDScript = load(HOME + "format/fords.gd")
var river := {"points": PackedVector2Array([Vector2(-300, 0), Vector2(0, 0), Vector2(200, 100)]), "half": 10.0}


# Not in `_init`: the made-up vehicles have to be in the tree.
func _process(_delta: float) -> bool:
	quit(2)
	for name in ["_on_a_river", "_share", "_bends", "_nonsense", "_checks", "_lakes", "_vehicles"]:
		call(name)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)
	return false


func _ok(what: String, good: bool) -> void:
	if not good:
		bad += 1
	print("%-5s %s" % ["ok" if good else "FAIL", what])


func _on_a_river() -> void:
	var lonely := []
	var found: Array = fords.find({"a": {"at": [-100, 20], "width": 30}, "b": {"at": [-100, 80]}}, [river], lonely)
	_ok("a ford finds the river beside it", found.size() == 1 and found[0].id == "a" and found[0].at == Vector2(-100, 0))
	_ok("and is as long as it says", is_equal_approx(found[0].line[0].distance_to(found[0].line[-1]), 30.0))
	_ok("one without a river is told", lonely == ["b"])
	_ok("without any river there is none", fords.find({"a": {"at": [0, 0]}}, []).is_empty())
	var wide := {"points": river.points, "half": PackedFloat32Array([10, 40, 10])}
	_ok("a river can be wider in one place than in another", fords.find({"a": {"at": [-30, 60]}}, [wide]).size() == 1)
	_ok("at the end of a river it is shorter", fords.find({"a": {"at": [-300, 0], "width": 40}}, [river])[0].line[-1].x < -279.0)


func _share() -> void:
	var ford: Dictionary = fords.find({"a": {"at": [-100, 0], "width": 30}}, [river])[0]
	_ok("the water and the banks belong to it", fords.share(ford, Vector2(-100, 0)) == 1.0 and fords.share(ford, Vector2(-110, 20)) == 1.0)
	_ok("it fades at its ends", fords.share(ford, Vector2(-82, 0)) < 1.0 and fords.share(ford, Vector2(-82, 0)) > 0.0)
	_ok("and is nowhere else", fords.share(ford, Vector2(-70, 0)) == 0.0 and fords.share(ford, Vector2(-100, 60)) == 0.0)
	var way: Array = fords.way(ford, 5.0)
	_ok("the way through goes from bank to bank", is_equal_approx(way[0].distance_to(way[1]), 30.0) and absf(way[0].x + 100.0) < 0.1)


func _bends() -> void:
	var ford: Dictionary = fords.find({"a": {"at": [0, 0], "width": 100}}, [river])[0]
	_ok("a long one follows the bend", fords.share(ford, Vector2(-40, 0)) == 1.0 and fords.share(ford, Vector2(36, 18)) == 1.0)
	_ok("with points close together", range(1, ford.line.size()).all(func(i): return ford.line[i].distance_to(ford.line[i - 1]) <= 3.01))


func _nonsense() -> void:
	for wrong in [null, [], "a", {"a": 1}, {"a": {}}, {"a": {"at": "x"}}, {"a": {"at": [1]}}]:
		_ok("nonsense is no ford: %s" % [wrong], fords.find(wrong, [river]).is_empty())
	_ok("nor does a river without length matter", fords.find({"a": {"at": [0, 0]}}, [{"points": PackedVector2Array([Vector2.ZERO, Vector2.ZERO]), "half": 10.0}]).is_empty())


func _checks() -> void:
	var words: Dictionary = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(words)
	data.relief = load(HOME + "format/relief.gd")
	data.fords = fords
	var check = load(HOME + "format/map_check.gd").new()
	check.setup(data)
	var survey := {"code": "W1-A", "half": 560.0, "bridges": [{"at": [-200, 0]}], "country": {"rivers": {"r": {"points": [[-300, 0], [300, 0]], "width": 20}}}}
	var tell := func(made: Dictionary) -> String:
		var found: Array = check.check({"map": {"code": "W1-A", "country": {"fords": made}}}, survey)
		return " ".join(found.filter(func(f): return str(f.get("id", "")).begins_with("country.fords")).map(func(f): return f.level + ": " + f.text))
	_ok("a good ford is fine", tell.call({"a": {"at": [0, 0], "width": 30}}) == "")
	_ok("one without a river is a warning", tell.call({"a": {"at": [0, 200], "width": 30}}).begins_with("warning: There is no river here"))
	_ok("and one under a bridge", tell.call({"a": {"at": [-200, 0], "width": 30}}).begins_with("warning: A bridge stands"))
	_ok("two in one place are too many", tell.call({"a": {"at": [0, 0], "width": 30}, "b": {"at": [5, 0], "width": 30}}).begins_with("note: This ford and"))
	var crossed: Dictionary = survey.duplicate(true)
	crossed.country["roads"] = {"way": {"points": [[-200, -200], [-200, 200]]}}
	_ok("one that is too long is a mistake", tell.call({"a": {"at": [0, 0], "width": 500}}).contains("error"))
	var standing := func(at: Array) -> bool:
		return check.check({"map": {"code": "W1-A", "country": {"fords": {"a": {"at": [0, 0], "width": 30}}}}, "groups": {"g": {"at": at, "units": ["rifles"]}}}, crossed).any(func(f: Dictionary) -> bool: return "in the river" in f.text)
	_ok("a group can't stand in the river", standing.call([100, 3]))
	_ok("but in a ford, on a bridge and on the bank", not standing.call([2, 3]) and not standing.call([-200, 3]) and not standing.call([100, 14]))


func _lakes() -> void:
	var marsh: Dictionary = fords.marsh("m", PackedVector2Array([Vector2(-50, 0), Vector2(50, 0)]), 40.0)
	_ok("a marsh is one all over, with its banks", fords.share(marsh, Vector2.ZERO) == 1.0 and fords.share(marsh, Vector2(0, 54)) == 1.0 and fords.share(marsh, Vector2(88, 0)) == 1.0)
	_ok("and ends beside them", fords.share(marsh, Vector2(0, 62)) == 0.0 and fords.share(marsh, Vector2(120, 0)) == 0.0)
	_ok("one point is a round one", fords.share(fords.marsh("m", PackedVector2Array([Vector2(9, 9)]), 40.0), Vector2(9, -30)) == 1.0)
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(load(HOME + "format/reader.gd").read_words(HOME + "format/words.json"))
	data.relief = load(HOME + "format/relief.gd")
	data.fords = fords
	var widths: PackedFloat32Array = data.widths_of({"width": 12, "mouth": 26}, PackedVector2Array([Vector2.ZERO, Vector2(50, 0), Vector2(100, 0)]))
	_ok("a river gets wider evenly", widths == PackedFloat32Array([12, 19, 26]) and data.width_of("country.rivers", {"width": 12, "mouth": 26}) == 26.0)
	_ok("or stays as it is", data.widths_of({"width": 15}, PackedVector2Array([Vector2.ZERO, Vector2(50, 0)])) == PackedFloat32Array([15, 15]))
	var on_it: Array = data.fords_of({"code": "W1-A", "country": {"rivers": {"r": {"points": [[-500, 0], [500, 0]], "width": 12, "mouth": 26}}, "fords": {"f": {"at": [490, 5], "width": 20}, "g": {"at": [-490, 5], "width": 20}}}})
	_ok("a ford is as wide as the river there", on_it.size() == 2 and absf(on_it[0].half - on_it[1].half) > 5.0)
	var one := {"kind": "lake", "points": [[0, 0]], "width": 100}
	_ok("its rim is a circle", data.rim("country.lakes", one).size() == 1 and data.rim("country.lakes", one)[0][7].length() > 49.0)
	_ok("or goes around a line", data.rim("country.lakes", {"kind": "lake", "points": [[0, 0], [100, 0]], "width": 100}, 10.0).size() == 1)
	_ok("nothing has none", data.rim("country.lakes", {"points": "x"}).is_empty())
	var check = load(HOME + "format/map_check.gd").new()
	check.setup(data)
	var survey := {"code": "W1-A", "half": 560.0, "streets": [], "country": {"roads": {"r": {"points": [[-300, 0], [300, 0]]}},
		"towns": {"t": {"at": [0, 300], "radius": 64, "kind": "town"}}, "starts": {"s": {"at": [-400, 300]}, "s2": {"at": [400, -400]}}}}
	var tell := func(made: Dictionary, more := {}, units := ["rifles"]) -> String:
		var found: Array = check.check({"map": {"code": "W1-A", "country": {"lakes": made}}.merged(more), "groups": {"g": {"at": [200, 200], "units": units}}}, survey)
		return " ".join(found.map(func(f): return "%s %s: %s" % [f.level, f.get("id", ""), f.text]))
	_ok("a lake in the open is fine", tell.call({"a": {"kind": "lake", "points": [[-100, -200]], "width": 100}}) == "")
	_ok("more water than land is a mistake", "more than half" in tell.call({"a": {"kind": "lake", "points": [[-500, -400], [500, -400]], "width": 300}, "b": {"kind": "marsh", "points": [[-500, 0], [500, 0]], "width": 300}, "c": {"kind": "marsh", "points": [[-500, 400], [500, 400]], "width": 300}}))
	_ok("one on a road is a warning", "A road runs into this lake" in tell.call({"a": {"kind": "lake", "points": [[0, -40]], "width": 100}}))
	_ok("and one beside a town", "too close to the town" in tell.call({"a": {"kind": "marsh", "points": [[80, 250]], "width": 40}}))
	_ok("in a starting place it is a mistake", tell.call({"a": {"kind": "lake", "points": [[-400, 300]], "width": 100}}).contains("error country.lakes.a"))
	_ok("a group can't stand in a lake", "stands in the lake" in tell.call({"a": {"kind": "lake", "points": [[200, 200]], "width": 100}}))
	var route := func(kind: String, path: Array) -> Array:
		return check.check({"map": {"code": "W1-A", "country": {"lakes": {"a": {"kind": kind, "points": [[200, 200]], "width": 100}}}}, "places": {"r": {"path": path}}}, survey).filter(func(f: Dictionary) -> bool: return "of this route" in f.text)
	_ok("a route can't have a corner in a lake", route.call("lake", [[0, 200], [200, 210], [200, 190], [400, 200]]).map(func(f: Dictionary) -> String: return f.text) == ["Point 2 of this route lies in the lake \"a\". Only helicopters get there."])
	_ok("in a marsh it can, and past a lake too", route.call("marsh", [[0, 200], [200, 210]]).is_empty() and route.call("lake", [[0, 200], [200, 300]]).is_empty())
	_ok("but in a marsh", not "stands in" in tell.call({"a": {"kind": "marsh", "points": [[200, 200]], "width": 100}}))
	var in_marsh := func(units: Array) -> bool: return "don't get through" in tell.call({"a": {"kind": "marsh", "points": [[200, 200]], "width": 100}}, {}, units)
	_ok("where only men get through", in_marsh.call(["rifles", "tank"]) and in_marsh.call(["truck"]) and not in_marsh.call(["rifles:8", 7, "gunship"]))
	_ok("what flies may be over a lake", tell.call({"a": {"kind": "lake", "points": [[200, 200]], "width": 100}}, {}, ["gunship"]) == "")
	_ok("a wall that ends in one, too, is told", "part of it is left out" in tell.call({"a": {"kind": "lake", "points": [[200, -200]], "width": 60}}, {"props": {"w": {"kind": "stone_wall", "points": [[190, -200], [260, -200]]}}}))
	_ok("a trench can't be dug in one", "in the water" in tell.call({"a": {"kind": "marsh", "points": [[200, -200]], "width": 100}}, {"works": {"w": {"kind": "trench", "points": [[190, -200], [210, -200]]}}}))
	var relief = data.relief_of({"code": "W1-A", "country": {"lakes": {"a": one}, "hills": {"h": {"kind": "hill", "points": [[0, 0]], "width": 400, "height": 20}}}})
	_ok("a hill comes down to a lake", relief == null or relief.at(Vector2(20, 0)) == 0.0)


## What takes vehicles down into a ford, with a made-up river whose bed lies 2.6 m deep in the middle and rises to both sides.
func _vehicles() -> void:
	var hull_script := _made("extends Node3D\nvar heli = null\nvar pit = null\nvar _pose_live := false\n")
	var water = _made("extends Node\nvar shape\nfunc belongs(f, p): return shape.share(f, p) > 0.0\nfunc ground_y(p): return minf(-2.6 + maxf(absf(p.y) - 10.0, 0.0) * 0.3, 0.035)\n").new()
	water.shape = fords
	var game = _made("extends Node\nvar vehicles := []\n").new()
	var maker = load(HOME + "game/fords.gd").new()
	var found: Array = fords.find({"a": {"at": [-100, 0], "width": 30}}, [river])
	var marsh: Dictionary = fords.marsh("m", PackedVector2Array([Vector2(-50, 200), Vector2(50, 200)]), 40.0)
	maker.setup(Callable(), fords)
	_ok("without the game's vehicles nothing is taken down", maker.ride(water, found) == null)
	_game = game
	maker.setup(Callable(), fords, _the_game)
	_ok("nor on a map that only has marshes", maker.ride(water, [marsh]) == null)
	var down: Node = maker.ride(water, found + [marsh])
	_ok("the vehicles' own step comes first", down.process_physics_priority > 0)
	var at := func(where: Vector3, more := {}) -> Node3D:
		var hull: Node3D = hull_script.new()
		root.add_child(hull)
		hull.position = where
		for key in more:
			hull.set(key, more[key])
		game.vehicles.append(hull)
		return hull
	var wet: Node3D = at.call(Vector3(-100, 0, 0))
	var bank: Node3D = at.call(Vector3(-100, 0, 15))
	var dry: Node3D = at.call(Vector3(-100, 0, 24))
	var beside: Node3D = at.call(Vector3(-40, 0, 0))
	var bridge: Node3D = at.call(Vector3(-100, 1.2, 0))
	var flying: Node3D = at.call(Vector3(-100, 0, 0), {"heli": water})
	var gone: Node3D = at.call(Vector3(-100, 0, 0))
	gone.free()
	for i in 2:
		down._physics_process(0.03)
	_ok("a tank in a ford stands on its bed", absf(wet.position.y + 2.6) < 0.01 and wet._pose_live)
	_ok("and is on its way down on the bank", absf(bank.position.y + 1.1) < 0.01)
	_ok("on dry land and in the river beside it nothing changes", dry.position.y == 0.0 and beside.position.y == 0.0 and not dry._pose_live)
	_ok("nor on a bridge or in the air", absf(bridge.position.y - 1.2) < 0.001 and flying.position.y == 0.0)
	wet.position = Vector3(-100, 0, 24)
	down._physics_process(0.03)
	_ok("on the other side it is up again", wet.position.y == 0.0)
	water.free()
	down._physics_process(0.03)
	_ok("and without the water it rests", true)
	down.free()
	for hull in game.vehicles:
		if is_instance_valid(hull):
			hull.free()
	game.free()


var _game


func _the_game():
	return _game


func _made(text: String) -> GDScript:
	var out := GDScript.new()
	out.source_code = text
	out.reload()
	return out
