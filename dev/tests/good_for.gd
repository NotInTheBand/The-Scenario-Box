extends SceneTree
# Tests of edit/good_for.gd, which says what a map is good for. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/good_for.gd
# Any script error counts as a failure.

const HOME := "res://scenario_box/"

var good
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
	good = load(HOME + "edit/good_for.gd").new()
	good.map_data = data
	_each()
	_texts()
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


func square(x: float, z: float, r: float) -> Array:
	return [[x - r, z - r], [x + r, z - r], [x + r, z + r], [x - r, z + r]]


func kinds(survey: Dictionary) -> Array:
	return good.read(survey).map(func(one: Dictionary) -> String: return one.what)


func survey(country: Dictionary, more := {}) -> Dictionary:
	return {"half": 500.0, "country": country}.merged(more)


func _each() -> void:
	var over: Array = good.read(survey({"woods": {"a": {"outline": square(0, 0, 160)}}, "fords": {"f": {"at": [50, 0]}}}, {"bridges": [{"at": [200, 0]}]}))
	check(over.size() == 1 and over[0].what == "crossing" and over[0].count == 2 and over[0].at == Vector2(50, 0), "with a ford the bridge isn't the only way over")
	check(kinds(survey({"towns": {}})) == ["open"], "a map with nothing on it is open")
	check(kinds(survey({"woods": {"a": {"outline": square(0, 0, 250)}}})) == ["wooded"], "a quarter of wood is a wooded map")
	check(kinds(survey({"woods": {"a": {"outline": square(0, 0, 160)}}})) == [], "a tenth is neither")
	var wood := {"a": {"outline": square(0, -100, 160)}}
	var road: Array = good.read(survey({"woods": wood, "roads": {"r": {"points": [[-400, 80], [400, 80]]}}}))
	check(road.size() == 1 and road[0].what == "ambush" and absf(road[0].metres - 340) <= 40 and road[0].at.distance_to(Vector2(0, 80)) < 30.0, "a road beside a wood is one for an ambush, and it says where")
	check(kinds(survey({"woods": wood, "roads": {"r": {"points": [[-400, 200], [400, 200]]}}})) == [], "one further off isn't")
	check(kinds(survey({"woods": wood}, {"bridges": [{"at": [300, 0]}, {"at": [10, 0]}]})) == ["bridge"], "two bridges are worth holding")
	check(good.read(survey({"woods": wood}, {"bridges": [{"at": [300, 0]}, {"at": [10, 0]}]}))[0].at == Vector2(10, 0), "the one nearer the middle is shown")
	check(kinds(survey({"woods": wood}, {"bridges": [{"at": [0, 0]}, {"at": [1, 0]}, {"at": [2, 0]}, {"at": [3, 0]}]})) == [], "of many none matters")
	var houses := range(24).map(func(i: int) -> Dictionary: return {"at": [300 + i, 300]})
	var town: Array = good.read(survey({"woods": wood, "towns": {"t": {"at": [310, 300], "radius": 60, "name": "Weir"}, "u": {"at": [-300, 300], "radius": 60}}}, {"houses": houses}))
	check(town.size() == 1 and town[0].town == "Weir" and town[0].houses == 24, "a town with many houses is named")
	check(kinds(survey({"woods": wood, "plateaus": {"p": {"outline": square(300, 300, 70)}}})) == ["high"], "a plateau is high ground")
	check(good.minutes(1500.0) == [9, 15] and good.minutes(10.0) == [1, 1], "minutes on foot")


func _texts() -> void:
	var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/en.json"))
	for what in ["bridge", "ambush", "town", "open", "wooded", "high"]:
		check(texts.has("map.pick.good." + what) and texts.has("map.pick.good.%s.tip" % what), "\"%s\" has its words" % what)


func _damaged() -> void:
	check(good.read({}) == [] and good.read({"half": 500.0, "country": 7}) == [], "without land it says nothing")
	var odd := {"woods": {"a": 3, "b": {"outline": [[0, 0]]}, "c": {}}, "roads": {"a": {"points": "x"}, "b": null}, "towns": {"t": {"at": "here"}, "u": 1}, "plateaus": []}
	good.read(survey(odd, {"bridges": 4, "houses": [1, {"at": [0]}]}))
	check(true, "odd entries are left out")


func _large() -> void:
	seed(3)
	var land := {"woods": {}, "roads": {}, "towns": {}}
	for i in 120:
		var x := randf_range(-900, 900)
		var z := randf_range(-900, 900)
		land.woods[str(i)] = {"outline": range(24).map(func(k: int) -> Array: return [x + 90 * cos(k * TAU / 24), z + 90 * sin(k * TAU / 24)])}
		land.roads[str(i)] = {"points": range(20).map(func(_k: int) -> Array: return [randf_range(-900, 900), randf_range(-900, 900)])}
	var began := Time.get_ticks_msec()
	good.read(survey(land, {"half": 900.0}))
	var took := Time.get_ticks_msec() - began
	check(took < 2500, "a map crowded with roads and woods takes no long time (%d ms)" % took)
