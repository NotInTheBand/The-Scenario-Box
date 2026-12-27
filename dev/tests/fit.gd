extends SceneTree
# Tests of the starters and of edit/fit.gd, which puts a mission on a map it wasn't made for. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/fit.gd [-- a part of a test's name]
# Any script error counts as a failure. The maps are the made-up ones of dev/editor.

const HOME := "res://scenario_box/"
const STARTERS := HOME + "starters/scenarios/"
const MAPS := 12
const LONGEST := 1500             # ms for one mission; about 40 on a quick computer

var data                          # map_data.gd
var lands: Array
var made_up                       # made_up_land.gd
var starters := {}                # file -> scenario
var bad := 0
var ran := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)                 # a part that can't be loaded stops this function, and then this counts
	data = load(HOME + "format/map_data.gd").new()
	data.setup(load(HOME + "format/reader.gd").read_words(HOME + "format/words.json"))
	lands = _json(HOME + "edit/lands.json").lands
	made_up = load("res://dev/editor/made_up_land.gd").new()
	for file in DirAccess.get_files_at(STARTERS):
		starters[file] = _json(STARTERS + file)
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


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _survey(i: int) -> Dictionary:
	return made_up.survey({"code": "W%d-T%d" % [i % 3 + 1, i]})


func _fit(scenario: Dictionary, survey: Dictionary) -> Dictionary:
	var fit = load(HOME + "edit/fit.gd").new()
	fit.map_data = data
	fit.lands = lands
	return fit.fit(scenario, survey)


## Every pair of two numbers in an entry, which is how all spots and lines are written.
func _points(value, into: Array) -> Array:
	if value is Dictionary:
		for key in value:
			_points(value[key], into)
	elif value is Array:
		if value.size() == 2 and value.all(func(n) -> bool: return n is float or n is int):
			into.append(Vector2(value[0], value[1]))
		else:
			for one in value:
				_points(one, into)
	return into


func test_starters_know_what_they_want() -> void:
	check(starters.size() == 8, "there are eight starters")
	for file in starters:
		var places: Dictionary = starters[file].places
		check(lands.any(func(l: Dictionary) -> bool: return l.places.has_all(places.keys())),
				file + " has an entry in lands.json with all its places")
		check(starters[file].get("about", "") != "", file + " says what it teaches")


func test_everything_lands_on_the_map() -> void:
	var missed := 0
	for i in MAPS:
		var survey := _survey(i)
		for file in starters:
			var result := _fit(starters[file], survey)
			check(not result.get("entries", {}).is_empty(), "%s finds a place on map %d" % [file, i])
			var half: float = data.half_of({}, survey)
			for id in result.get("entries", {}):
				for p in _points(result.entries[id], []):
					check(p.is_finite() and maxf(absf(p.x), absf(p.y)) <= half, "%s, %s stays on map %d" % [file, id, i])
			missed += result.get("missed", []).size()
	check(missed <= 1, "hardly a spot without good ground, but there are %d" % missed)


## The maker's West begins in the west if the map's West does, as long as the ground allows it.
func test_sides_begin_on_their_own_side() -> void:
	var right := 0
	var all := 0
	for i in MAPS:
		var survey := _survey(i)
		for file in starters:
			var moved: Dictionary = starters[file].duplicate(true)
			var result: Dictionary = _fit(moved, survey).get("entries", {})
			for id in result:
				moved[id.get_slice(".", 0)][id.get_slice(".", 1)] = result[id]
			var fit = load(HOME + "edit/fit.gd").new()
			fit.map_data = data
			fit._find_sides(moved, survey)
			if fit._own_way != Vector2.ZERO and fit._base_way != Vector2.ZERO:
				all += 1
				right += 1 if fit._own_way.dot(fit._base_way) > 0.0 else 0
	print("  %d of %d missions face the right way" % [right, all])
	check(all > 40 and right >= all * 0.8, "%d of %d missions face the right way" % [right, all])


func test_nobody_lands_in_a_lake() -> void:
	var wet := 0
	for i in MAPS:
		var survey := _survey(i)
		var half: float = data.half_of({}, survey)
		# Lakes all over the map, drawn by the maker: the map itself was made without them.
		var lakes := {}
		for k in 9:
			var at := Vector2(k % 3 - 1, k / 3 - 1) * half * 0.55
			lakes["lake_%d" % k] = {"kind": "marsh" if k % 2 else "lake", "points": [[at.x, at.y], [at.x + 60.0, at.y + 30.0]], "width": 110.0}
		for file in starters:
			var scenario: Dictionary = starters[file].duplicate(true)
			var map: Dictionary = scenario.get("map", {}) if scenario.get("map") is Dictionary else {}
			map["country"] = {"lakes": lakes}
			scenario["map"] = map
			var result := _fit(scenario, survey)
			check(not result.get("entries", {}).is_empty(), "%s finds a place on map %d with lakes" % [file, i])
			for id in result.get("entries", {}):
				var e: Dictionary = result.entries[id]
				if id.begins_with("groups.") and not result.missed.has(id):
					for lake in lakes.values():
						if data.distance_to("country.lakes", lake, data.point(e.at)) <= 0.0:
							wet += 1
	check(wet == 0, "nobody stands in a lake, but %d do" % wet)


## As in the editor: put on a map, "Play it through" has to show a way to victory, with orders that take as long as their way.
func test_played_through_on_the_map() -> void:
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = reader.read_words(HOME + "format/words.json")
	check(reader.open("res://scenario_box/starters"), "the starters can be opened")
	for n in reader.scenarios:
		for i in 3:
			var survey := _survey(i)
			var s: Dictionary = reader.for_play(n).duplicate(true)
			var moved: Dictionary = _fit(s, survey).get("entries", {})
			check(not moved.is_empty(), n + " is moved")
			for id in moved:
				s[id.get_slice(".", 0)][id.get_slice(".", 1)] = moved[id]
			var plan := {"scenario": n, "then": [], "answers": {}, "travel": "distance"}
			var run = load(HOME + "story/dry_run.gd").new()
			var player = load(HOME + "story/play_through.gd").new()
			player.answer_all(s, plan)
			run.begin(load(HOME + "story/engine.gd").new(), s, plan, reader.words_list, reader.words)
			player.setup(run)
			while run.is_running():
				run.step()
				player.go_on(plan)
			var report: Dictionary = run.finish()
			check(report.result == "won", "%s on map %d: %s after %d s" % [n, i, report.result, report.seconds])


func test_same_map_same_place_and_nothing_changed() -> void:
	for file in starters:
		var scenario: Dictionary = starters[file].duplicate(true)
		var survey := _survey(3)
		var before := JSON.stringify([scenario, survey])
		var first := JSON.stringify(_fit(scenario, survey))
		check(first == JSON.stringify(_fit(scenario, survey)), file + " lands in the same place again")
		check(before == JSON.stringify([scenario, survey]), file + ": scenario and map stay as they were")


func test_nothing_to_do() -> void:
	check(_fit({}, _survey(0)).is_empty(), "an empty mission")
	check(_fit(starters.values()[0], {}).is_empty(), "a map nobody knows")


## The editor may open a damaged file, and what the game tells about a map isn't checked either.
func test_damaged_ones_do_no_harm() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 150:
		var both := [starters.values()[i % starters.size()].duplicate(true), _survey(i % MAPS).duplicate(true)]
		for n in 1 + i % 4:
			_damage(both[(i + n) % 2], dice)
		_fit(both[0], both[1])
		if catcher.errors.size() > 0:
			check(false, "damaged pair %d" % i)
			return
	check(true, "")


func _damage(table: Dictionary, dice: RandomNumberGenerator) -> void:
	var at = table
	while true:
		var keys: Array = at.keys() if at is Dictionary else range(at.size())
		if keys.is_empty():
			return
		var key = keys[dice.randi() % keys.size()]
		if (at[key] is Dictionary or at[key] is Array) and dice.randf() < 0.75:
			at = at[key]
			continue
		at[key] = [null, "x", -1, 1e30, [], {}, [1], ["a", "b"], [[]], true, NAN][dice.randi() % 11]
		return


func test_cost() -> void:
	var slowest := 0
	for file in starters:
		var began := Time.get_ticks_msec()
		_fit(starters[file], _survey(1))
		slowest = maxi(slowest, Time.get_ticks_msec() - began)
	check(slowest < LONGEST, "the slowest took %d ms" % slowest)
	var big: Dictionary = starters.values()[0].duplicate(true)
	for i in 1000:
		big.places["more_%d" % i] = {"at": [i % 40 * 20 - 400, i / 40 * 20 - 250], "radius": 20}
	var start := Time.get_ticks_msec()
	_fit(big, _survey(1))
	check(Time.get_ticks_msec() - start < 6 * LONGEST, "a thousand places more took %d ms" % (Time.get_ticks_msec() - start))
