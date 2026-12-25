extends SceneTree
## Tests edit/sight.gd against ground.gd, which works out one line of sight at a time.
##   godot --headless --no-header --path . --script dev/tests/sight.gd

const BOX := "res://scenario_box/"

var _failed := 0


func _check(what: String, good: bool) -> void:
	print("%s  %s" % ["ok    " if good else "FAILED", what])
	_failed += 0 if good else 1


func _init() -> void:
	seed(7)
	var data: RefCounted = load(BOX + "format/map_data.gd").new()
	data.setup(JSON.parse_string(FileAccess.get_file_as_string(BOX + "format/words.json")))
	var ground: RefCounted = load(BOX + "edit/ground.gd").new()
	var sight: RefCounted = load(BOX + "edit/sight.gd").new()
	ground.setup(data, {}, {})
	sight.setup(ground)
	_check("on an empty map nothing is in the way", Array(sight.far(Vector2(3, 4), 300.0)).all(func(d: float) -> bool: return d == 300.0))

	var survey := {"houses": [], "country": {"woods": {}, "plateaus": {}}}
	for i in 220:
		survey.houses.append({"at": [randf_range(-700, 700), randf_range(-700, 700)], "size": [randf_range(6, 30), randf_range(6, 30)], "kind": "house"})
	for i in 200:
		survey.country.woods["w%d" % i] = {"outline": _blob(randf_range(12, 60))}
	for i in 6:
		survey.country.plateaus["p%d" % i] = {"outline": _blob(randf_range(40, 120)), "level": 1 + i % 2}
	var props := {}
	for i in 60:
		var p := Vector2(randf_range(-600, 600), randf_range(-600, 600))
		var q := p + Vector2.from_angle(randf_range(0.0, TAU)) * randf_range(10, 60)
		props["wall%d" % i] = {"kind": "stone_wall", "points": [[p.x, p.y], [q.x, q.y]], "tall": 2.2}
		props["truck%d" % i] = {"kind": "truck", "at": [q.x + 15.0, q.y], "facing": i * 6}
	ground.setup(data, {"map": {"props": props}}, survey)
	sight.setup(ground)
	_check("the made-up land has houses, walls, woods and high ground", ground.houses.size() == 220 and ground.screens.size() == 180 and sight._raised.woods.size() == 200 and sight._raised.plateaus.size() == 6)
	var others := 0
	var looked := 0
	var ended := 0
	var worst := 0
	for i in 60:
		var from := Vector2(randf_range(-500, 500), randf_range(-500, 500))
		var t := Time.get_ticks_usec()
		var far: PackedFloat32Array = sight.far(from, 400.0)
		worst = maxi(worst, Time.get_ticks_usec() - t)
		for ray in range(0, sight.RAYS, 9):
			var to: Vector2 = from + sight.ahead(ray) * 400.0
			if ground.level(to) > ground.level(from) or ground.houses.any(func(h: Dictionary) -> bool: return h.box.grow(0.5).has_point(to)):
				continue        # for a line that ends up there ground.gd makes an exception
			looked += 1
			var one: Dictionary = ground.line(from, to)
			ended += 0 if one.clear else 1
			if absf(minf(one.far, 400.0) - far[ray]) > 0.5:
				others += 1
	print("        %d lines, %d of them end somewhere, %d differ, at most %.1f ms for all around" % [looked, ended, others, worst / 1000.0])
	_check("it says what ground.gd says", looked > 1000 and ended > looked / 2 and others <= looked / 200)
	_check("without hills nothing is hidden in between", sight.gaps(Vector2.ZERO, sight.far(Vector2.ZERO, 400.0)).is_empty())
	ground = Hilly.new()
	sight.ground = ground
	var all := PackedFloat32Array()
	all.resize(sight.RAYS)
	all.fill(400.0)
	var t := Time.get_ticks_usec()
	var gaps: Array = sight.gaps(Vector2.ZERO, all)
	print("        hills all around take %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	print("        behind the ridge: ", gaps[0])
	_check("the land behind a ridge is hidden, the slope behind it is not, and the top of that is", gaps[0].size() == 4 and absf(gaps[0][0] - 108.0) < 9.0 and absf(gaps[0][1] - 268.0) < 9.0)
	_check("and nothing on the other side", gaps[180].is_empty())
	ground.relief = null
	print("All good." if _failed == 0 else "%d failed." % _failed)
	quit(mini(_failed, 1))


# A ridge 10 m high at 100 m in the east, and a plain 40 m high from 300 m on, with a slope before it.
class Hilly extends RefCounted:
	var relief: RefCounted = self
	func is_near(_p: Vector2, _room := 0.0) -> bool:
		return true
	func at(p: Vector2) -> float:
		return 10.0 if absf(p.x - 100.0) < 8.0 else clampf((p.x - 220.0) * 0.5, 0.0, 40.0)


func _blob(wide: float) -> Array:
	var at := Vector2(randf_range(-700, 700), randf_range(-700, 700))
	var out := []
	for i in 12:
		var p := at + Vector2.from_angle(TAU * i / 12.0) * wide * randf_range(0.6, 1.0)
		out.append([p.x, p.y])
	return out
