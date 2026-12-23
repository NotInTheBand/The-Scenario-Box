extends SceneTree
## Tries what the drawn land needs before the game comes into it: points, roads, rivers, woods, words.
##   godot --headless --no-header --path . --script dev/tests/country.gd
## The rest of game/country.gd and game/maps.gd needs the game, so it can't be tried from this repository.

var land: GDScript
var maps: GDScript
var bad := 0


func _init() -> void:
	land = load("res://scenario_box/game/country.gd")
	maps = load("res://scenario_box/game/maps.gd")
	_points()
	_roads()
	_rivers()
	_woods()
	_order()
	_half_done()
	_missing()
	print("All good." if bad == 0 else "%d failed." % bad)
	quit(mini(bad, 1))


func _check(what: String, good: bool) -> void:
	bad += int(not good)
	print("%s  %s" % ["ok    " if good else "FAILED", what])


static func _line(points: Array) -> PackedVector2Array:
	return PackedVector2Array(points.map(func(p): return Vector2(p[0], p[1])))


func _points() -> void:
	_check("north is 0, east 90, south 180, west 270", [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT].map(land.facing) == [0, 90, 180, 270])
	_check("a point survives JSON", land.to_list(land.to_point(JSON.parse_string("[12.34, -5]"))) == [12.3, -5.0])
	_check("points on a line are left out", land._thin(_line([[0, 0], [5, 0.1], [10, 0]]), 0.5).size() == 2)
	var ring := PackedVector2Array()
	for i in 400:
		ring.append(Vector2.from_angle(TAU * i / 400) * (100 + 10 * sin(i)))
	_check("an outline has at most 64 corners", land._corners(ring).size() <= 64)
	_check("nothing drawn", not land.is_drawn(null) and not land.is_drawn({}) and not land.is_drawn({"note": "x"}))
	_check("an empty layer counts as drawn", land.is_drawn({"woods": {}}))


func _roads() -> void:
	var parts: Array = land._split_at(_line([[0, -300], [10, 0], [0, 300]]), [Vector2(0, 5)])
	_check("a road through a town becomes two", parts.size() == 2 and parts[0][-1] == parts[1][0] and parts[0][-1].distance_to(Vector2(0, 5)) < 15)
	_check("a road past a town stays one", land._split_at(_line([[100, -300], [100, 300]]), [Vector2.ZERO]).size() == 1)
	_check("a road that ends in a town stays one", land._split_at(_line([[0, 0], [0, 300]]), [Vector2(5, 5)]).size() == 1)
	var line := _line([[0, 0], [200, 0], [200, 200]])
	var even: PackedVector2Array = land._even(line)
	var far := 0.0
	var step := 0.0
	for i in even.size():
		far = maxf(far, land._to_line(even[i], line))
		if i > 0:
			step = maxf(step, even[i].distance_to(even[i - 1]))
	_check("a road stays where it was drawn", far < 12.0 and step <= 28.3 and even[0] == line[0] and even[-1] == line[-1])


func _rivers() -> void:
	var soft: PackedVector2Array = land._soft(_line([[-700, 0], [0, 100], [700, 0]]))
	_check("a river keeps its ends", soft[0] == Vector2(-700, 0) and soft[-1] == Vector2(700, 0))
	var turn := 0.0
	for i in range(2, soft.size()):
		turn = maxf(turn, absf((soft[i - 1] - soft[i - 2]).angle_to(soft[i] - soft[i - 1])))
	_check("a river has no sharp corners", turn < 0.2)


func _woods() -> void:
	var square: Array = land._blob(_line([[-50, -50], [50, -50], [50, 50], [-50, 50]]), 32)
	_check("the edge of a wood is measured all around", square[1].size() == 32 and Array(square[1]).all(func(r): return r >= 49.9 and r < 71.0))
	_check("two woods that overlap become one", land._joined([_line([[0, 0], [50, 0], [50, 50], [0, 50]]), _line([[40, 40], [90, 40], [90, 90], [40, 90]])]).size() == 1)
	_check("two woods apart stay two", land._joined([_line([[0, 0], [50, 0], [50, 50], [0, 50]]), _line([[140, 40], [190, 40], [190, 90], [140, 90]])]).size() == 2)
	_check("points for ramps lie close together", land._dense(_line([[0, 0], [100, 0], [100, 60], [0, 60]])).size() == 128)


func _order() -> void:
	var country := {"starts": {"a": {"at": [0, 1], "side": "east"}, "b": {"at": [0, 2], "side": "west"}, "c": {"at": [0, 3]}},
		"towns": {"old_mill": {"at": [0, 0]}, "ford": {"at": [9, 9], "name": "@place.ford"}, "hill": {"at": [5, 5], "name": "Hill"}}}
	var m = maps.new()
	m.maker = land
	var got: Dictionary = m.in_order(country, ["west", "east"], func(t): return {"@place.ford": "The Ford"}.get(t, ""))
	_check("starts follow the order of the sides", got.starts.keys() == ["b", "a", "c"])
	_check("towns show their names", got.towns.old_mill.shown == "Old Mill" and got.towns.ford.shown == "The Ford" and got.towns.hill.shown == "Hill")
	m.free()
	_check("the scenario itself isn't changed", country.starts.keys() == ["a", "b", "c"] and not country.towns.ford.has("shown"))


func _half_done() -> void:
	var odd := [null, 7, "x", [], {}, [1], ["a", "b"], [INF, 0], [[0, 0]], [[0, 0], [0, 0], [0, 0]], {"at": "x"}]
	var left := 0
	for x in odd:
		var got: Dictionary = land.usable({"towns": {"a": x, "b": {"at": x}}, "starts": {"a": {"at": x}}, "roads": {"a": {"points": x}}, "rivers": {"a": {"points": [x, x]}},
			"woods": {"a": {"outline": x}}, "plateaus": {"a": {"outline": x, "ramps": x}}})
		for layer in got:
			left += got[layer].size() if layer != "roads" else 0
	_check("what is half done is left out", left == 0)
	var good := {"towns": {"a": {"at": [1, 2], "radius": "big"}}, "plateaus": {"a": {"outline": [[0, 0], [90, 0], [90, 90]], "ramps": [{"at": [0, 0]}, 5]}}}
	var kept: Dictionary = land.usable(good)
	_check("what is good stays, without its bad parts", kept.towns.a == {"at": [1, 2]} and kept.plateaus.a.ramps.size() == 1 and kept.size() == 2)


func _missing() -> void:
	var m = maps.new()
	var field = load("res://scenario_box/game/field.gd").new()
	field.get_game = func(): return null
	field.tree = self
	m.setup(func(path): return load("res://scenario_box/" + path), field)
	_check("without the game, everything is missing", m.missing().size() == m.maker.NEEDS.size() and m.missing(true).size() > m.missing().size())
	_check("a map from a code is never held up", m.begin({"map": {"code": "x"}}) == "" and m.end())
	_check("a drawn map is refused with a reason", m.begin({"map": {"code": "x", "country": {"woods": {}}}}) != "" and m.end())
	m.asks_later = false
	var heard := []
	m.told.connect(heard.append)
	m.hear({"m": "survey", "ask": 7, "map": {}})
	_check("a question is always answered", heard.size() == 1 and heard[0].m == "problem" and heard[0].ask == 7)
	m.free()
