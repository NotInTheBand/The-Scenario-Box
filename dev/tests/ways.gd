extends SceneTree
# Tests of edit/ways.gd, which rounds bends and leads a road to a town. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/ways.gd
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
	ways = load(HOME + "edit/ways.gd").new()
	_bends()
	_to_a_road()
	_at_random()
	OS.remove_logger(catcher)
	for text in catcher.errors.slice(0, 5):
		check(false, "script error: " + text)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	if not good:
		bad += 1


func _bends() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(200, 0), Vector2(200, 200)])
	var now: PackedVector2Array = ways.rounded(line)
	check(now.size() > 3 and now[0] == line[0] and now[-1] == line[-1], "a corner gets more points, and the ends stay")
	check(not ways.has_corners(now), "nothing is left to round afterwards")
	check(ways.rounded(now) == now, "so a second time changes nothing")
	var straight := PackedVector2Array([Vector2(0, 0), Vector2(100, 5), Vector2(200, 0)])
	check(not ways.has_corners(straight) and ways.rounded(straight) == straight, "a soft bend is left alone")
	check(ways.rounded(line, [Vector2(200, 0)]) == line, "a corner where another road meets it stays")
	var others := [PackedVector2Array([Vector2(200, 1), Vector2(400, 0)]), PackedVector2Array([Vector2(0, 90), Vector2(90, 90)])]
	check(ways.meetings(line, others) == [Vector2(200, 0)], "and it is found where they meet")
	check(ways.rounded(PackedVector2Array()).is_empty() and ways.rounded(PackedVector2Array([Vector2.ZERO])).size() == 1, "too few points are no trouble")


func _to_a_road() -> void:
	var road := PackedVector2Array([Vector2(-300, 100), Vector2(300, 100)])
	var way: PackedVector2Array = ways.to_roads(Vector2.ZERO, [road], [], [], [])
	check(way.size() == 2 and way[0] == Vector2.ZERO and way[1].distance_to(Vector2(0, 100)) < 7.0, "the nearest spot of the road is taken")
	check(ways.is_reached(Vector2(0, 95), 20.0, [road]) and not ways.is_reached(Vector2.ZERO, 20.0, [road]), "whether a road leads there is told by the distance")
	var river := PackedVector2Array([Vector2(-100, 50), Vector2(100, 50)])
	way = ways.to_roads(Vector2.ZERO, [road], [], [river], [])
	check(way.size() == 2 and absf(way[1].x) > 100.0, "it goes around the end of a river rather than over it")
	way = ways.to_roads(Vector2.ZERO, [road], [], [PackedVector2Array([Vector2(-900, 50), Vector2(900, 50)])], [])
	check(way.size() == 2, "and over it where there is no other way")
	var lake := PackedVector2Array([Vector2(-40, 30), Vector2(40, 30), Vector2(40, 70), Vector2(-40, 70)])
	way = ways.to_roads(Vector2.ZERO, [road], [], [], [lake])
	check(way.size() == 2 and Geometry2D.intersect_polyline_with_polygon(way, lake).is_empty(), "never through a lake")
	var ring := PackedVector2Array([Vector2(-50, -50), Vector2(50, -50), Vector2(50, 50), Vector2(-50, 50)])
	check(ways.to_roads(Vector2.ZERO, [road], [], [], [ring]).is_empty(), "and none is made up where there is no way")
	check(ways.to_roads(Vector2.ZERO, [], [Vector2(80, 0)], [], []) == PackedVector2Array([Vector2.ZERO, Vector2(80, 0)]), "without a road it leads to the next place")
	check(ways.to_roads(Vector2.ZERO, [], [], [], []).is_empty(), "and nowhere if there is nothing")


func _at_random() -> void:
	seed(7)
	var good := true
	var longest := 0
	for i in 400:
		var line := PackedVector2Array([Vector2.ZERO])
		for k in randi_range(1, 63):
			line.append(line[-1] + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 260.0))
		var now: PackedVector2Array = ways.rounded(line, [line[line.size() / 2]], 64)
		longest = maxi(longest, now.size())
		good = good and now.size() <= 64 and now[0] == line[0] and now[-1] == line[-1] and Array(now).any(func(p: Vector2) -> bool: return p.distance_to(line[line.size() / 2]) < 0.1)
	check(good, "400 random lines keep their ends and their meeting point, with at most 64 points (%d)" % longest)
	var roads := []
	for i in 60:
		var road := PackedVector2Array()
		for k in 64:
			road.append(Vector2(randf_range(-900, 900), randf_range(-900, 900)))
		roads.append(road)
	var began := Time.get_ticks_msec()
	ways.to_roads(Vector2.ZERO, roads, [], roads.slice(0, 12), [])
	var took := Time.get_ticks_msec() - began
	check(took < 3000, "a map full of roads takes no long time (%d ms)" % took)
