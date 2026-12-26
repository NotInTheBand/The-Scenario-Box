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
	_check("both scripts compile", land.can_instantiate() and maps.can_instantiate())
	if bad > 0:
		quit(1)
		return
	_points()
	_roads()
	_rivers()
	_woods()
	_order()
	_half_done()
	_too_much()
	_missing()
	_handed_over()
	_own_names()
	_lakes_of_the_map()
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
	_check("crossings are counted", land._crossings(_line([[0, -9], [5, 9], [9, -9]]), _line([[-9, 0], [20, 0]]), 13) == 2)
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
	# The players' side is the game's first one, also when it stands second in the scenario.
	_check("the players' side comes first", m.first_first({"east": {"led_by": "ai"}, "west": {"led_by": "players"}}) == ["west", "east"])
	_check("otherwise the order stays", m.first_first({"a": {"led_by": "ai"}, "b": {}}) == ["a", "b"] and m.first_first(null) == [])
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
	var chosen: Dictionary = land.usable({"rivers": {"r": {"points": [[0, 0], [90, 0]], "banks": "reeds"}, "s": {"points": [[0, 50], [90, 50]], "banks": "usual"}, "t": {"points": [[0, 90], [90, 90]], "banks": ["reeds"]}},
		"lakes": {"l": {"kind": "lake", "points": [[200, 0]], "banks": "stones"}, "m": {"kind": "lake", "points": [[200, 300]], "banks": "gold"}}})
	var looks: Array = land._banks(chosen)
	_check("banks that were chosen go along, and nothing else: %s" % [looks], looks.size() == 2 and looks[0].look == "reeds" and looks[0].line.size() == 2 and looks[1].look == "stones")
	_check("without rivers there are none", land._banks({}).is_empty() and land._banks({"rivers": {}}).is_empty())
	_check("how wide a river ends stays", land.usable({"rivers": {"r": {"points": [[0, 0], [90, 0]], "width": 12, "mouth": 26}}}).rivers.get("r", {}).get("mouth") == 26)
	_check("what is good stays, without its bad parts", kept.towns.a == {"at": [1, 2]} and kept.plateaus.a.ramps.size() == 1 and kept.size() == 2)


func _too_much() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/format/words.json"))
	_check("the limits are the ones in words.json", land.MOST.keys().all(func(k): return land.MOST[k] == int(words.map.starts[1] if k == "starts" else words.limits[k]))
		and land.FARTHEST == words.map.halves.values().max() + land.OUTSIDE)
	var country := {}
	for layer in land.LAYERS:
		country[layer] = {}
		for i in 20000:
			country[layer]["n%d" % i] = {"at": [i % 500, 5], "points": [[0, 0], [i % 500, 90]], "outline": [[0, 0], [90, 0], [90, 90]]}
	var ramps := []
	ramps.resize(50000)
	ramps.fill({"at": [0, 0]})
	country.plateaus.n0.ramps = ramps
	var began := Time.get_ticks_msec()
	var left_out := []
	var kept: Dictionary = land.usable(country, land.MOST, land.FARTHEST, left_out)
	_check("far too much of everything is cut to the limits, and quickly", land.LAYERS.all(func(l): return kept[l].size() == land.MOST[l])
		and kept.plateaus.n0.ramps.size() == land.MOST_RAMPS and Time.get_ticks_msec() - began < 200)
	_check("it says what was left out", left_out.size() == land.LAYERS.size() + 1 and left_out.all(func(p): return p.text.contains("left out")))
	var long := []
	for i in 65:
		long.append([i, i % 2])
	left_out = []
	kept = land.usable({"roads": {"long": {"points": long}, "far": {"points": [[0, 0], [0, 961]]}, "good": {"points": [[0, 0], [0, 960]]}}}, land.MOST, 960.0, left_out)
	var wound := []
	for i in 40:
		wound.append([-500 + i * 25, 900 if i % 2 else -900])
	_check("a river that crosses itself or winds without end is left out", land.usable({"rivers": {"loop": {"points": [[0, 0], [90, 0], [90, 90], [50, -50]]},
		"wound": {"points": wound}, "good": {"points": [[-600, 0], [0, 90], [600, 0]]}}}, land.MOST, 960.0).rivers.keys() == ["good"])
	_check("lines that are too long or go too far are left out", kept.roads.keys() == ["good"] and left_out.map(func(p): return p.id) == ["country.roads.long", "country.roads.far"])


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


## What stands in for the parts that `begin` in game/maps.gd asks for.
class Stand:
	extends RefCounted
	var tree: SceneTree
	var parts := {}

	func _made(text: String) -> GDScript:
		var s := GDScript.new()
		s.source_code = text
		s.reload()
		return s

	func script(path: String) -> GDScript:
		if not parts.has(path):
			var text: String = {
				"world/map_gen.gd": "static func from_code(_c):\n\treturn new()\nfunc code():\n\treturn 'W3-ABC'\nconst Settings = 1\n",
				"core/load_slices.gd": "static var slice_us := 5\n",
				"modes/campaign_build.gd": "static var slice_us := 7\n",
				"world/front_stage.gd": "static var front = 1\n",
			}.get(path, "")
			parts[path] = _made(text) if text != "" else null
		return parts[path]

	func missing(_needs: Variant, _values: Variant, _game: Variant) -> Array:
		return []

	func game() -> Node:
		return null


## Drawn land has to be there still when the game comes to build it. It once was not: the plain map was built, and nobody was told.
func _handed_over() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/format/words.json"))
	var data: RefCounted = load("res://scenario_box/format/map_data.gd").new()
	data.setup(words)
	var map := {"code": "W3-ABC", "country": {"hills": {"a": {"points": [[0, 0]], "width": 100, "height": 10}}, "roads": {"b": {"points": [[0, 0], [90, 0]]}},
		"fields": {"c": {"kind": "green", "outline": [[0, 0], [50, 0], [50, 50]]}}}}
	for early in [false, true]:
		var part: Node = maps.new()
		var stand := Stand.new()
		stand.tree = self
		part.maker = land.new()
		part.field = stand
		part.map_data = data
		if early:
			part.get_ready()
		var how := "made ready before" if early else "all at once"
		_check("a drawn map can be begun, " + how, part.begin({"map": map, "sides": {}}, Callable(), early) == "")
		_check("and what is drawn waits for the game, " + how, part._drawn.size() == 3 and part._drawn.has("hills") and part._to_lay.has("c"))
		_check("and the game waits for it, " + how, stand.script("core/load_slices.gd").slice_us == 1 and stand.script("world/front_stage.gd").front == null)
		_check("not built means not good, " + how, not part.end())
		_check("and everything is as before, " + how, stand.script("core/load_slices.gd").slice_us == 5 and stand.script("modes/campaign_build.gd").slice_us == 7 and not process_frame.is_connected(part._look))
		part.free()
	# Without the part for heights, hills on a standing map came to nothing without a word.
	var told := FileAccess.get_file_as_string("res://scenario_box/game/battle.gd")
	_check("a battle's map data knows heights and fords", "map_data.relief = load_part" in told and "map_data.fords = load_part" in told)


## Our water is a script on top of the game's. If the game gives its own a variable that ours has, too, nothing of ours compiles:
## in December 2026 an update brought one called `lakes`, and fords and marshes were gone.
func _own_names() -> void:
	var water: String = load("res://scenario_box/game/fords.gd").WATER
	var plain := Array(water.split("\n")).filter(func(l: String) -> bool: return l.begins_with("var ") and not l.begins_with("var our_") and not l.begins_with("var _"))
	_check("what others set in our water begins with our_ %s" % [plain], plain.is_empty())


class MadeOfThisMap:
	var pools := PackedVector3Array()
	var ridges := []


class SettingsOfTheMap:
	var autumn_v2 := true
	var lakes := 2
	var made := MadeOfThisMap.new()

	func survey() -> Object:
		return made


## The kind of map that has lakes and mountains by itself.
func _lakes_of_the_map() -> void:
	var settings := SettingsOfTheMap.new()
	for i in 2:
		for k in 11:
			settings.made.pools.append(Vector3(i * 400 + k * 10, sin(k) * 9.0, 40.0 - absf(k - 5) * 5.0))
	settings.made.ridges = [{"shape": _line([[-300, 0], [-200, 0], [-200, 60], [-300, 60]])}, {"none": 1}]
	var of := {"lakes": {}, "plateaus": {}}
	var one = land.new()
	one._survey_v2(settings, of)
	_check("a lake comes in three parts", of.lakes.size() == 6 and of.lakes.has("lake_2_c"))
	_check("that hang together", of.lakes.lake_1.points[-1] == of.lakes.lake_1_b.points[0] and of.lakes.lake_1_b.points[-1] == of.lakes.lake_1_c.points[0])
	_check("wide in the middle", of.lakes.lake_1_b.width > of.lakes.lake_1.width and of.lakes.lake_1_b.width <= 80.0)
	_check("a mountain is a plateau without a way up", of.plateaus.size() == 1 and of.plateaus.mountain_1.ramps.is_empty() and of.plateaus.mountain_1.outline.size() == 4)
	settings.lakes = 0
	settings.made.pools.clear()
	of.lakes = {}
	one._survey_v2(settings, of)
	_check("no lakes, none told", of.lakes.is_empty())
	_check("other maps have none of this", not land.is_autumn_v2(MadeOfThisMap.new()))
