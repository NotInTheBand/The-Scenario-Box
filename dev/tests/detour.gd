extends SceneTree
# Tests of edit/detour.gd, which leads roads around a lake. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/detour.gd
# Any script error counts as a failure.

const HOME := "res://scenario_box/"

var data
var detour
var bad := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)
	data = load(HOME + "format/map_data.gd").new()
	data.setup(load(HOME + "format/reader.gd").read_words(HOME + "format/words.json"))
	detour = load(HOME + "edit/detour.gd").new()
	detour.map_data = data
	_through()
	_meeting_in_it()
	_water_beside_it()
	_edge_of_the_map()
	_on_a_bridge()
	_at_random()
	OS.remove_logger(catcher)
	for text in catcher.errors.slice(0, 5):
		check(false, "script error: " + text)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	bad += int(not good)


func _line(points: Array) -> PackedVector2Array:
	return data.points_of("country.roads", {"points": points})


func _road(points: Array) -> Dictionary:
	return {"points": points}


# How near the road comes to the water, below zero in it.
func _dry(lake: Dictionary, line: PackedVector2Array) -> float:
	var least := INF
	for i in range(1, line.size()):
		for k in 41:
			least = minf(least, data.distance_to_line(data.points_of("country.lakes", lake), line[i - 1].lerp(line[i], k / 40.0)) - data.width_of("country.lakes", lake) * 0.5)
	return least


func _through() -> void:
	var lake := {"kind": "lake", "points": [[0, 0], [60, 0]], "width": 100}
	var roads := {"through": _road([[-300, 10], [300, 10]]), "beside": _road([[-300, 200], [300, 200]])}
	var before := JSON.stringify([lake, roads])
	var out: Dictionary = detour.around(lake, roads)
	check(out.keys() == ["through"], "only the road that runs into the lake changes")
	var line: PackedVector2Array = out.through
	check(line[0] == Vector2(-300, 10) and line[-1] == Vector2(300, 10), "its ends stay")
	check(_dry(lake, line) > 5.0, "it keeps %.1f m from the water" % _dry(lake, line))
	check(Array(line).all(func(p: Vector2) -> bool: return p.y >= 9.9), "it takes the shorter side")
	check(line.size() <= 14, "with few points: %d" % line.size())
	check(before == JSON.stringify([lake, roads]), "what it got stays as it was")


func _meeting_in_it() -> void:
	var lake := {"kind": "marsh", "points": [[0, 0], [0, 40]], "width": 120}
	var out: Dictionary = detour.around(lake, {"west": _road([[-300, 0], [0, 0]]), "east": _road([[0, 0], [300, 0]]), "north": _road([[0, -300], [0, 0]])})
	check(out.size() == 3 and out.values().all(func(l: PackedVector2Array) -> bool: return l.size() > 1 and _dry(lake, l) > 5.0), "three roads that met in it stay dry")
	var met := func(a: String, b: String) -> bool:
		return Array(out[a]).any(func(p: Vector2) -> bool: return data.distance_to_line(out[b], p) < 4.0) or Array(out[b]).any(func(p: Vector2) -> bool: return data.distance_to_line(out[a], p) < 4.0)
	check(int(met.call("west", "east")) + int(met.call("west", "north")) + int(met.call("east", "north")) >= 2, "and still meet")
	out = detour.around(lake, {"inside": _road([[-20, 0], [20, 0]])})
	check(out.get("inside", [1]).is_empty(), "a road that lies in it whole has nothing left")


func _water_beside_it() -> void:
	var lake := {"kind": "lake", "points": [[0, 0]], "width": 100}
	var marsh := {"kind": "marsh", "points": [[20, 100], [90, 100]], "width": 100}
	var far := {"kind": "lake", "points": [[0, -260]], "width": 100}
	var line: PackedVector2Array = detour.around(lake, {"a": _road([[-300, 10], [300, 10]])}, INF, [marsh, far, {}, 3]).a
	check(_dry(lake, line) > 5.0 and _dry(marsh, line) > 5.0, "it stays out of the marsh beside the lake, too")
	check(Array(line).all(func(p: Vector2) -> bool: return p.y > -100.0), "and goes between the lake and one farther off")


func _edge_of_the_map() -> void:
	var lake := {"kind": "lake", "points": [[0, 480]], "width": 120}
	var line: PackedVector2Array = detour.around(lake, {"a": _road([[-300, 490], [300, 490]])}, 560.0).a
	check(Array(line).all(func(p: Vector2) -> bool: return absf(p.y) < 560.0), "it stays on the map where the shorter side is beyond the edge")


func _on_a_bridge() -> void:
	var lake := {"kind": "lake", "points": [[0, 0]], "width": 100}
	var road: PackedVector2Array = _line([[-300, 0], [-90, 10], [-20, 40], [10, -20], [80, 0], [300, 30]])
	var ends: PackedVector2Array = detour.banks(lake, road)
	check(ends.size() == 2 and ends[0].x < 0.0 and ends[1].x > 0.0 and absf(ends[0].length() - 50.0) < 8.0, "it knows where the road goes in and comes out: %s" % [ends])
	var way := (ends[1] - ends[0]).normalized()
	var span := PackedVector2Array([ends[0] - way * 24.0, ends[1] + way * 24.0])
	var line: PackedVector2Array = detour.over(road, span)
	check(line[0] == road[0] and line[-1] == road[-1] and Array(line).has(span[0]) and Array(line).has(span[1]), "the road goes over the bridge: %s" % [line])
	check(line.find(span[1]) == line.find(span[0]) + 1, "and straight from one end to the other")
	check(range(1, line.size()).all(func(i: int) -> bool: return (line[i] - line[i - 1]).normalized().dot(way) > 0.0), "never back")
	check(detour.banks(lake, _line([[-300, 0], [0, 0]])).is_empty(), "no bridge for a road that ends in the water")
	check(detour.banks(lake, _line([[-300, 90], [300, 90]])).is_empty(), "nor for one that passes by")


func _at_random() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var wet := 0
	var most := 0
	for i in 300:
		var spot := func(far: float) -> Array: return [roundi(dice.randf_range(-far, far)), roundi(dice.randf_range(-far, far))]
		var lake := {"kind": "lake", "points": range(dice.randi_range(1, 4)).map(func(_n: int) -> Array: return spot.call(150.0)), "width": dice.randi_range(3, 20) * 10}
		var roads := {}
		for k in 4:
			roads["r%d" % k] = _road(range(dice.randi_range(2, 5)).map(func(_n: int) -> Array: return spot.call(450.0)))
		var out: Dictionary = detour.around(lake, roads)
		for n in out:
			most = maxi(most, out[n].size())
			if out[n].size() > 1 and _dry(lake, out[n]) < 3.0:
				wet += 1
	check(wet == 0, "1,200 roads at random: %d still in the water" % wet)
	check(most <= 60, "none of them gets more than %d points" % most)
