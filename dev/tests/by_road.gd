extends SceneTree
# Tests of edit/by_road.gd, which finds ways along the roads and around water. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/by_road.gd
# Any script error counts as a failure.

const HOME := "res://scenario_box/"

var ways
var bad := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(load(HOME + "format/reader.gd").read_words(HOME + "format/words.json"))
	data.fords = load(HOME + "format/fords.gd")
	ways = load(HOME + "edit/by_road.gd").new()
	ways.map_data = data
	_roads()
	_water()
	_high_ground()
	_hidden()
	_damaged()
	_large()
	OS.remove_logger(catcher)
	for text in catcher.errors.slice(0, 5):
		check(false, "script error: " + text)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func check(right: bool, what: String) -> void:
	print(("ok      " if right else "FAILED  ") + what)
	if not right:
		bad += 1


func read(country: Dictionary, more := {}) -> void:
	ways.read({"code": "W2-X", "country": country}.merged(more), {"half": 500.0})


func long(from: Vector2, way: PackedVector2Array) -> float:
	var out := 0.0
	for i in way.size():
		out += way[i].distance_to(way[i - 1] if i > 0 else from)
	return out


func _roads() -> void:
	# A road that goes round two corners.
	var bent := {"points": [[-300, 0], [-300, 200], [300, 200], [300, 0]]}
	var far := {"points": [[-300, 0], [-300, 450], [300, 450], [300, 0]]}
	read({"roads": {"a": far}})
	var from := Vector2(-300, 20)
	var way: PackedVector2Array = ways.way(from, Vector2(300, 20))
	check(way.is_empty(), "a long way round by road isn't worth it")
	read({"roads": {"a": bent}})
	way = ways.way(from, Vector2(290, 180))
	check(way.size() >= 2 and way[-1] == Vector2(290, 180) and Array(way).slice(0, -1).all(func(p: Vector2) -> bool: return absf(p.x) > 285.0 or absf(p.y - 200.0) < 15.0), "along the road and round its corner")
	check(way == ways.way(from, Vector2(290, 180)), "the same question has the same answer")
	check(way[0].distance_to(from) > 15.0 or way.size() == 1, "where they stand isn't part of it")
	read({"roads": {"a": {"points": [[-400, 0], [0, 0]]}, "b": {"points": [[10, 5], [10, 400]]}}})
	way = ways.way(Vector2(-380, 10), Vector2(20, 390))
	check(way.size() > 1 and Array(way).any(func(p: Vector2) -> bool: return p.distance_to(Vector2(5, 2)) < 20.0), "roads that nearly meet are one net")
	check(ways.way(Vector2(-380, 10), Vector2(-370, 10)).is_empty(), "a few steps need no road")
	read({})
	check(ways.way(from, Vector2(300, 20)).is_empty() and not ways.has_roads(), "without roads there is none")
	var many := {}
	for i in 40:
		many[str(i)] = {"points": [[i * 20 - 400, (i % 2) * 40], [i * 20 - 380, ((i + 1) % 2) * 40]]}
	read({"roads": many})
	check(ways.way(Vector2(-400, 0), Vector2(400, 0), 8).size() <= 8, "never more points than asked for")


func _water() -> void:
	var river := {"r": {"points": [[0, -500], [0, 500]], "width": 20}}
	var a := Vector2(-200, 0)
	var b := Vector2(200, 0)
	read({"rivers": river})
	check(ways.around(a, b).is_empty(), "nothing leads over a river without a bridge")
	check(ways.around(a, Vector2(-100, 90)) == PackedVector2Array([Vector2(-100, 90)]), "on this side the straight way is free")
	read({"rivers": river, "roads": {"a": {"points": [[-300, 200], [300, 200]]}}})
	var way: PackedVector2Array = ways.around(a, b)
	check(way.size() > 1 and long(a, way) < 650.0 and way[-1] == b, "a road carries men over it")
	way = ways.way(a, b)
	check(way.size() > 1 and long(a, way) < 850.0, "and vehicles, too")
	read({"rivers": river, "fords": {"f": {"at": [0, -150], "width": 24}}})
	check(ways.around(a, b, false).size() > 1, "so does a ford")
	read({"rivers": river}, {"props": {"b": {"kind": "bridge", "points": [[-30, 100], [30, 100]]}}})
	check(ways.around(a, b, false).size() > 1, "and a bridge of the maker")
	var lake := {"l": {"kind": "lake", "points": [[0, -100], [0, 100]], "width": 80}}
	read({"lakes": lake})
	way = ways.around(a, b)
	check(way.size() > 1 and long(a, way) > 420.0 and long(a, way) < 560.0, "around a lake")
	lake.l.kind = "marsh"
	read({"lakes": lake})
	check(ways.around(a, b) == PackedVector2Array([b]) and ways.around(a, b, false).size() > 1, "men wade through a marsh, vehicles go around")
	read({"lakes": lake, "roads": {"a": {"points": [[-300, 0], [300, 0]]}}})
	check(ways.way(Vector2(-290, 5), Vector2(290, 5)).is_empty(), "a road into a marsh leads nobody through it")


func _high_ground() -> void:
	var high := {"p": {"outline": [[-100, -100], [100, -100], [100, 100], [-100, 100]], "level": 1, "ramps": []}}
	read({"plateaus": high})
	check(ways.around(Vector2(-300, 0), Vector2.ZERO).is_empty(), "nobody climbs a plateau without a ramp")
	high.p.ramps = [{"at": [100, 0], "width": 14}]
	read({"plateaus": high})
	var way: PackedVector2Array = ways.around(Vector2(-300, 0), Vector2.ZERO)
	check(way.size() > 1 and Array(way).any(func(p: Vector2) -> bool: return p.x > 90.0), "the ramp is on the other side, so they go around")


func _hidden() -> void:
	read({})
	# Somebody at the goal looks west. A long wood in the south hides whoever goes behind it.
	var to := Vector2(300, 0)
	var seen := func(p: Vector2) -> bool: return p.y > -200.0 and p.y < 100.0
	var from := Vector2(-300, 0)
	var way: PackedVector2Array = ways.hidden(from, to, seen)
	check(way.size() > 1 and way[-1] == to and ways.in_sight(from, way, seen) < 260.0 and absf(ways.in_sight(from, PackedVector2Array([to]), seen) - 600.0) < 1.0, "a way round through the dead ground: %d m in sight, %s" % [ways.in_sight(from, way, seen), way])
	check(ways.around(from, to) == PackedVector2Array([to]), "and the next way is as short as ever")
	check(ways.hidden(from, to, func(_p: Vector2) -> bool: return true).is_empty() and ways.hidden(from, to, func(_p: Vector2) -> bool: return false).is_empty(), "none if everything is in sight, or nothing")
	read({"rivers": {"r": {"points": [[0, -600], [0, 600]], "width": 20}}})
	check(ways.hidden(from, to, seen).is_empty(), "nor over a river without a bridge")


func _damaged() -> void:
	read({"roads": {"a": 3, "b": {"points": "x"}, "c": {}}, "rivers": {"r": {"points": [[0, 0]]}}, "lakes": {"l": {"points": []}}, "plateaus": {"p": {"outline": [[0, 0]], "ramps": [4, {"at": 1}]}}}, {"props": {"b": {"kind": "bridge"}, "c": 7}})
	check(ways.around(Vector2(-90, 50), Vector2(90, 50)).size() == 1 and ways.way(Vector2(-90, 50), Vector2(90, 50)).is_empty(), "odd entries are left out")
	check(ways.way(Vector2.INF, Vector2.ZERO).is_empty() and ways.around(Vector2.ZERO, Vector2(NAN, 0)).is_empty(), "and odd places")


func _large() -> void:
	seed(3)
	var land := {"roads": {}, "rivers": {}, "lakes": {}}
	for i in 120:
		land.roads[str(i)] = {"points": range(20).map(func(_k: int) -> Array: return [randf_range(-1100, 1100), randf_range(-1100, 1100)])}
	for i in 12:
		land.rivers[str(i)] = {"points": range(64).map(func(_k: int) -> Array: return [randf_range(-1100, 1100), randf_range(-1100, 1100)]), "width": 20}
	var began := Time.get_ticks_msec()
	ways.read({"code": "W3-X", "country": land}, {"half": 1100.0})
	ways.way(Vector2(-900, -900), Vector2(900, 900))
	var first := Time.get_ticks_msec() - began
	began = Time.get_ticks_msec()
	for i in 20:
		ways.way(Vector2(-900, -900 + i), Vector2(900, 900))
		ways.around(Vector2(-900, -900 + i), Vector2(900, 900), false)
	var more := (Time.get_ticks_msec() - began) / 20
	check(first < 6000 and more < 600, "a map crowded beyond reason: %d ms to read, %d ms for each more" % [first, more])
