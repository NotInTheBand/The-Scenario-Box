extends SceneTree
## Tests the hills that are laid all over a map with dice (scenario_box/edit/rolling.gd):
##     godot --headless --no-header --path . --script dev/tests/rolling.gd

const HOME := "res://scenario_box/"

var bad := 0


func _init() -> void:
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json")))
	data.relief = load(HOME + "format/relief.gd")
	var check = load(HOME + "format/map_check.gd").new()
	check.setup(data)
	var rolling = load(HOME + "edit/rolling.gd").new()
	rolling.map_data = data
	var cliff := {"outline": [[200, 200], [400, 200], [400, 400], [200, 400]], "height": 6}
	var survey := {"code": "W1-A", "half": 560.0, "country": {"roads": {"r": {"points": [[-560, 0], [560, 30]]}}, "rivers": {"w": {"points": [[-100, -560], [-60, 560]], "width": 20}},
		"towns": {"t": {"at": [-300, 300], "radius": 80, "kind": "town"}}, "starts": {"s": {"at": [-400, -400]}, "e": {"at": [450, 80]}}, "plateaus": {"p": cliff}}}
	var map := {"code": "W1-A"}
	var how := {"seed": 5, "amount": "some", "width": 160, "height": 12, "top": 0, "most": 60}
	var one: Array = rolling.roll(map, survey, how)
	_ok("a map gets a handful of hills (%d)" % one.size(), one.size() in range(6, 12))
	_ok("the same dice give the same", one == rolling.roll(map, survey, how) and one != rolling.roll(map, survey, how.merged({"seed": 6}, true)))
	_ok("fewer and more", rolling.roll(map, survey, how.merged({"amount": "few"}, true)).size() < one.size() and rolling.roll(map, survey, how.merged({"amount": "many"}, true)).size() > one.size())
	_ok("never more than allowed", rolling.roll(map, survey, how.merged({"most": 2}, true)).size() == 2 and rolling.roll(map, survey, how.merged({"most": 0}, true)).is_empty())
	var complaints := 0
	var most := 0
	for n in 12:
		var made: Array = rolling.roll(map, survey, {"seed": n, "amount": "many", "width": [40, 160, 400][n % 3], "height": [4, 12, 30][n % 4 % 3], "top": [0, 60][n % 2], "most": 60})
		var hills := {}
		for i in made.size():
			hills["hill_%d" % i] = made[i]
		var found: Array = check.check({"map": {"code": "W1-A", "country": {"hills": hills}}}, survey).filter(func(f): return "hills" in str(f.get("id")) or "hills" in str(f.get("where")))
		complaints += found.size()
		for f in found.slice(0, 2):
			print("      ", f.text)
		most = maxi(most, made.size())
	_ok("the checks have nothing against any of them", complaints == 0 and most > 8)
	# Two throws that laid a high, narrow hill across the road, which cut it down to half.
	for how_many in [["many", 160, 12], ["few", 40, 67]]:
		var over: Array = rolling.roll(map, survey, {"seed": how_many[2], "amount": how_many[0], "width": how_many[1], "height": 30, "top": 0, "most": 60})
		var laid := {}
		for i in over.size():
			laid["hill_%d" % i] = over[i]
		_ok("a hill across a road is only as high as the road lets it be (%d)" % over.size(), not over.is_empty() and check.check({"map": {"code": "W1-A", "country": {"hills": laid}}}, survey).all(func(f): return not "hills" in str(f.get("id"))))
	var full := map.merged({"country": {"hills": {"a": {"kind": "hill", "points": [[-500, -300], [500, -300]], "width": 500, "height": 10}, "b": {"kind": "hill", "points": [[-500, 300], [500, 300]], "width": 500, "height": 10}}}})
	_ok("they keep off hills that are there", rolling.roll(full, survey, how).all(func(e): return e.points.all(func(p): return absf(absf(p[1]) - 300.0) > 160.0)))
	_ok("no map, no hills", rolling.roll({}, {}, how).is_empty())
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func _ok(what: String, good: bool) -> void:
	if not good:
		bad += 1
	print("%-5s %s" % ["ok" if good else "FAIL", what])
