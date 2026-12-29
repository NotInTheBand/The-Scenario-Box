extends SceneTree
## Tests how high the land is where hills are drawn (scenario_box/format/relief.gd) and what the checks say about it:
##   godot --headless --no-header --path . --script dev/tests/relief.gd

const HOME := "res://scenario_box/"

var bad := 0
var relief: GDScript = load(HOME + "format/relief.gd")


func _init() -> void:
	quit(2)
	for name in ["_round", "_stroke", "_hollow", "_flat_places", "_roads", "_never_steep", "_near", "_sight", "_nonsense", "_far_too_much", "_long_lines", "_checks", "_told", "_picture"]:
		call(name)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func _ok(what: String, good: bool) -> void:
	if not good:
		bad += 1
	print("%-5s %s" % ["ok" if good else "FAIL", what])


func _of(hills: Dictionary, more := {}, survey := {}, own := {}) -> RefCounted:
	var r = relief.new()
	r.make({"hills": hills}.merged(more), survey, 560.0, own)
	return r


func _hill(points: Array, width := 160.0, height := 12.0, more := {}) -> Dictionary:
	return {"kind": "hill", "points": points, "width": width, "height": height}.merged(more)


func _round() -> void:
	var r := _of({"a": _hill([[100, 50]])})
	_ok("a hill is as high as asked in the middle", absf(r.at(Vector2(100, 50)) - 12.0) < 0.5)
	_ok("and lies on the plain at its edge", r.at(Vector2(181, 50)) == 0.0 and r.at(Vector2(100, -31)) == 0.0)
	_ok("it is the same on all sides", absf(r.at(Vector2(140, 50)) - r.at(Vector2(60, 50))) < 0.4 and absf(r.at(Vector2(140, 50)) - r.at(Vector2(100, 90))) < 0.4)
	var flat := _of({"a": _hill([[0, 0]], 160, 8, {"top": 60})})
	_ok("a flat top is flat", absf(flat.at(Vector2(40, 0)) - flat.at(Vector2.ZERO)) < 0.1)
	_ok("nothing is raised without hills", not relief.new().make({"towns": {}}) and relief.new().at(Vector2.ZERO) == 0.0)


func _stroke() -> void:
	var r := _of({"a": _hill([[-200, 0], [0, 0], [100, 150]], 80, 8)})
	_ok("a ridge is as high all along", absf(r.at(Vector2(-150, 0)) - r.at(Vector2(-50, 0))) < 0.2 and r.at(Vector2(60, 90)) > 7.0)
	var two := _of({"a": _hill([[0, 0]], 200, 8), "b": _hill([[60, 0]], 200, 8)})
	_ok("hills that overlap add up", two.at(Vector2(30, 0)) > 9.0)


func _hollow() -> void:
	var r := _of({"cut": {"kind": "hollow", "points": [[0, -200], [0, 200]], "width": 60, "height": 30}, "a": _hill([[-150, 0], [150, 0]], 200, 12)})
	_ok("a hollow makes a pass, in whatever order they stand", r.at(Vector2.ZERO) == 0.0 and r.at(Vector2(100, 0)) > 11.0)
	_ok("a hollow by itself does nothing", _of({"cut": {"kind": "hollow", "points": [[0, 0]], "width": 60, "height": 9}}).width == 0)


func _flat_places() -> void:
	var wide := {"a": _hill([[0, 0]], 300, 20)}
	_ok("a river stays on the plain", _of(wide, {"rivers": {"r": {"points": [[0, -300], [0, 300]], "width": 20}}}).at(Vector2(14, 5)) == 0.0)
	_ok("and a house of the map", _of(wide, {}, {"houses": [{"at": [40, 0], "size": [10, 10]}]}).at(Vector2(44, 4)) == 0.0)
	_ok("and one that the maker built", _of(wide, {}, {}, {"buildings": {"b": {"at": [40, 0], "size": [10, 10]}}}).at(Vector2(44, 4)) == 0.0)
	_ok("and a trench", _of(wide, {}, {}, {"works": {"t": {"kind": "trench", "points": [[20, 0], [60, 0]]}}}).at(Vector2(40, 3)) == 0.0)
	_ok("and a starting place", _of(wide, {"starts": {"s": {"at": [0, 0]}}}).at(Vector2(30, 0)) == 0.0)
	_ok("and the edge of the map", _of({"a": _hill([[550, 0]], 200, 20)}).at(Vector2(558, 0)) == 0.0)


func _roads() -> void:
	var steep := {"a": _hill([[0, 0]], 160, 28)}
	var over := {"roads": {"r": {"points": [[-300, 0], [300, 0]]}, "s": {"points": [[0, 0], [30, 300]]}}}
	var r := _of(steep, over)
	var up := 0.0
	var tilt := 0.0
	for x in range(-150, 150, 4):
		up = maxf(up, absf(r.at(Vector2(x + 4, 0)) - r.at(Vector2(x, 0))) / 4.0)
		tilt = maxf(tilt, absf(r.at(Vector2(x, 3)) - r.at(Vector2(x, -3))) / 6.0)
	_ok("a road leads over a hill (%.1f m high)" % r.at(Vector2.ZERO), r.at(Vector2.ZERO) > 8.0)
	_ok("not too steeply (%.2f), and level from side to side (%.2f)" % [up, tilt], up < 0.26 and tilt < 0.12)
	_ok("beside it the hill is as high as it was", r.at(Vector2(-10, -30)) > 13.0)
	var along := _of({"a": _hill([[0, 40]], 200, 20)}, {"roads": {"r": {"points": [[-300, 0], [300, 0]]}}})
	var lean := 0.0
	for x in range(-90, 90, 4):
		lean = maxf(lean, absf(along.at(Vector2(x, 3)) - along.at(Vector2(x, -3))) / 6.0)
	_ok("on a side of a hill, too (%.2f)" % lean, lean < 0.15 and along.at(Vector2.ZERO) > 3.0)
	var bridge := _of({"a": _hill([[0, 0]], 300, 20)}, {"roads": {"r": {"points": [[-300, 0], [300, 0]]}}, "rivers": {"w": {"points": [[0, -300], [0, 300]], "width": 20}}})
	_ok("a bridge has flat ground around it", bridge.at(Vector2(40, 0)) == 0.0 and bridge.at(Vector2(70, 0)) > 1.0)


func _never_steep() -> void:
	var r := _of({"a": _hill([[0, 0]], 30, 30), "b": _hill([[200, 0]], 100, 30, {"top": 80}), "c": _hill([[230, 20]], 60, 30)}, {"roads": {"r": {"points": [[180, -300], [180, 300]]}}})
	var worst := 0.0
	for x in range(-60, 320, 3):
		for z in range(-80, 90, 3):
			worst = maxf(worst, r.steepness(Vector2(x, z)))
	_ok("nothing is steeper than men can climb (%.2f)" % worst, worst < 0.72)
	var many := {}
	for k in 40:
		many["h%d" % k] = _hill([[k, 0]], 600, 30)
	_ok("nothing is higher than the limit", _of(many).top <= relief.HIGHEST)


func _near() -> void:
	var r := _of({"a": _hill([[0, 0]], 100, 10)})
	_ok("near is near", r.is_near(Vector2(0, 0)) and r.is_near(Vector2(60, 0), 20.0) and not r.is_near(Vector2(100, 0), 20.0) and r.is_near(Vector2(400, 0), 400.0))


func _sight() -> void:
	var r := _of({"a": _hill([[0, 0]], 120, 10)})
	_ok("a hill hides what is behind it", r.hides(Vector2(-100, 0), Vector2(100, 0)) and not r.hides(Vector2(-100, 100), Vector2(100, 100)))
	_ok("from its top one sees down", not r.hides(Vector2(0, 0), Vector2(100, 0), 3.0))


func _nonsense() -> void:
	var good := true
	for x in [null, 7, "x", [], {}, [1], [[0, 0]], [[INF, 0]], [["a", "b"]], NAN, -5, 1e30]:
		for f in ["points", "width", "height", "top", "kind"]:
			var r := _of({"a": _hill([[0, 0]]).merged({f: x}, true), "b": x}, {"roads": {"r": x, "s": {"points": x}}, "rivers": x, "towns": {"t": {"at": x, "radius": x}}},
				{"houses": x, "streets": [x, {"points": x, "width": x}], "grounds": [{"at": [0, 0], "size": x}]}, {"works": {"w": x}, "buildings": x, "craters": {"c": {"at": x, "radius": x}}})
			good = good and is_finite(r.at(Vector2(3, 3)))
	_ok("nonsense makes no hill and no noise", good)


func _far_too_much() -> void:
	var line := []
	for i in 64:
		line.append([500.0 * sin(i * 2.4), 500.0 * cos(i * 2.4)])
	var hills := {}
	for i in 60:
		hills["h%d" % i] = _hill(line, 600, 30)
	var began := Time.get_ticks_msec()
	var r := _of(hills)
	var took := Time.get_ticks_msec() - began
	_ok("far too many hills are left out in time (%d ms)" % took, r.left_out > 0 and took < 12000)


# Long lines cost as much as they are long. And whatever has to stay flat counts, too, not only the hills.
func _long_lines() -> void:
	var hill := {"a": _hill([[-540, -540], [540, 540]], 100, 10)}
	var across := func(many: int, pieces: int) -> Dictionary:
		var roads := {}
		for n in many:
			var line := []
			for i in pieces + 1:
				line.append([540.0 * (1 - 2 * (i % 2)), (540.0 - n) * (1 - 2 * (i % 2))])
			roads["r%d" % n] = {"points": line}
		return roads
	var began := Time.get_ticks_msec()
	var r := _of(hill, {"roads": across.call(1, 10)})
	_ok("a few long roads are no trouble (%d ms)" % (Time.get_ticks_msec() - began), r.left_out == 0 and r._spent < 600000 and Time.get_ticks_msec() - began < 1500)
	for what in ["roads", "rivers", "streets", "works"]:
		var lines: Dictionary = across.call(80, 63)
		var slow := maxf(1.0, load("res://dev/tests/pace.gd").slowness())          # each time anew: a shared computer changes its speed within seconds
		began = Time.get_ticks_msec()
		r = _of(hill, {what: lines} if what in ["roads", "rivers"] else {}, {"streets": lines.values()} if what == "streets" else {}, {"works": lines} if what == "works" else {})
		var took := Time.get_ticks_msec() - began
		_ok("far too many long %s end in time (%d ms, limit %d)" % [what, took, 6000 * slow], took < 6000 * slow and r._spent < 4100000 and (r.left_out > 0) == (r.width == 0))
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json")))
	data.relief = relief
	var checker = load(HOME + "format/map_check.gd").new()
	checker.setup(data)
	began = Time.get_ticks_msec()
	var found: Array = checker.check({"map": {"code": "W1-A", "country": {"hills": hill, "roads": across.call(80, 63)}}})
	_ok("the check of such a map ends in time and refuses it (%d ms)" % (Time.get_ticks_msec() - began), found.any(func(f): return f.level == "error") and Time.get_ticks_msec() - began < 8000)


func _checks() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json"))
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(words)
	data.relief = relief
	var checker = load(HOME + "format/map_check.gd").new()
	checker.setup(data)
	var say := func(hills: Dictionary, more := {}) -> Array: return checker.check({"map": {"code": "W1-A", "country": {"hills": hills}.merged(more)}})
	_ok("a good hill has nothing wrong", say.call({"a": _hill([[100, 100]])}).is_empty())
	_ok("too steep is told", say.call({"a": _hill([[100, 100]], 40, 25)}).any(func(f): return f.level == "note" and "steep" in f.text))
	_ok("a hill in a river is told", say.call({"a": _hill([[100, 100]])}, {"rivers": {"r": {"points": [[-900, 100], [900, 100]], "width": 20}}}).any(func(f): return f.level == "warning" and "are left" in f.text))
	_ok("a hollow without a hill is told", say.call({"a": {"kind": "hollow", "points": [[0, 0]], "width": 60, "height": 5}}).any(func(f): return "no hill" in f.text))
	_ok("limits hold", say.call({"a": _hill([[0, 0]], 5, 99)}).filter(func(f): return f.level == "error").size() == 2)
	_ok("a kind is needed", say.call({"a": {"points": [[0, 0]], "width": 60, "height": 5}}).any(func(f): return f.level == "error"))
	_ok("a new one is complete", say.call({"a": data.fresh("country.hills", "hill", Vector2(100, 100))}).is_empty())
	_ok("it can be asked for the height", data.relief_of({"code": "W1-A", "country": {"hills": {"a": _hill([[0, 0]])}}}).at(Vector2.ZERO) > 11.0
		and data.relief_of({"code": "W1-A"}) == null)


func _told() -> void:
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(JSON.parse_string(FileAccess.get_file_as_string(HOME + "format/words.json")))
	data.relief = relief
	var house := {"at": [0, 0], "size": [10, 10], "kind": "house"}
	var survey := {"half": 560.0, "country": {}, "houses": [house]}
	var map := {"code": "W1-A", "country": {"hills": {"a": _hill([[0, 0]])}}}
	_ok("a house of the map keeps its ground flat", data.relief_of(map, survey).at(Vector2.ZERO) == 0.0)
	map.changes = {"x": {"at": [1, 1], "gone": true}}
	_ok("and none once it is gone", data.relief_of(map, survey).at(Vector2.ZERO) > 11.0)
	var ground = load(HOME + "edit/ground.gd").new()
	ground.setup(data, {"map": map}, {})
	_ok("whoever asks hears that it is a hill", "on a hill, 12 m high" in ground.around(Vector2.ZERO, 50.0)[0])
	var seen: Dictionary = ground.line(Vector2(-200, 0), Vector2(200, 0))
	_ok("and that nobody sees through it", not seen.clear and seen.far > 100.0 and seen.far < 205.0 and "hill" in seen.why)
	_ok("but past it", ground.line(Vector2(-200, 200), Vector2(200, 200)).clear)


# The hills on the flat map have to be those of the check and the game, also beside a bridge.
func _picture() -> void:
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(load(HOME + "format/reader.gd").read_words(HOME + "format/words.json"))
	data.relief = relief
	var hills = load(HOME + "screens/editor/hills.gd").new()
	hills.map_data = data
	var map := {"code": "W1-T1", "country": {"hills": {"a": _hill([[0, 0]])}}, "props": {"tree": {"kind": "tree", "at": [5, 5]}}}
	var survey := {"half": 560.0, "country": {}}
	hills.want(map, survey)
	hills.finish()
	_ok("the flat map has the hill", hills.height(Vector2(0, 30)) > 5.0)
	var before: int = hills._asked
	map.props["other"] = {"kind": "tree", "at": [9, 9]}
	hills.want(map, survey)
	_ok("another tree doesn't have it worked out anew", hills._asked == before)
	map.props["b"] = {"kind": "bridge", "points": [[-40, 30], [40, 30]]}
	hills.want(map, survey)
	hills.finish()
	_ok("it lies flat under a bridge there, too", hills.height(Vector2(0, 30)) < 0.5)
