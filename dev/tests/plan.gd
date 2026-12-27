extends SceneTree
# Tests of the see-through land in the walk view, screens/editor/plan.gd. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/plan.gd
# Any script error counts as a failure.

const HOME := "res://scenario_box/"

var bad := 0
var catcher := Catcher.new()


class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	OS.add_logger(catcher)
	quit(2)                 # a part that can't be loaded stops this function, and then this counts
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(load(HOME + "format/reader.gd").read_words(HOME + "format/words.json"))
	var plan: Node3D = load(HOME + "screens/editor/plan.gd").new()
	plan.map_data = data
	plan.ground = func(p: Vector2) -> float: return 5.0 if p.x > 100.0 else 0.0
	root.add_child(plan)
	var square := [[0, 0], [40, 0], [40, 40], [0, 40]]
	var land := [["country.roads.a", "country.roads", {"points": [[0, 0], [150, 0]], "width": 7}], ["country.woods.w", "country.woods", {"outline": square}],
		["country.starts.s", "country.starts", {"at": [0, 0], "side": "west"}]]
	plan.built(land)
	check(plan._shown.is_empty(), "what was built needs no plan")
	var now := land.duplicate(true)
	now[0][2]["name"] = "Main road"
	now[0][2]["points"] = [[0.0, 0.0], [150.01, 0.0]]
	plan.show_land(now)
	check(plan._shown.is_empty(), "a name or a hair's breadth changes nothing")
	now[0][2]["points"] = [[0, 0], [150, 30]]
	now.append(["country.plateaus.p", "country.plateaus", {"outline": square, "level": 2, "ramps": [{"at": [20, 0], "width": 14}]}])
	now.append(["country.rivers.r", "country.rivers", {"points": [[0, 90], [90, 90]], "width": 12}])
	now.append(["country.towns.t", "country.towns", {"at": [0, 200], "radius": 60}])
	plan.show_land(now)
	check(plan._shown.size() == 4, "what is new or different is shown: %s" % [plan._shown.keys()])
	check(plan._shown["country.roads.a"].nodes.size() == 2, "a road that moved, with red where it was")
	var high: AABB = plan._shown["country.plateaus.p"].nodes[0].mesh.get_aabb()
	check(high.end.y > 9.0 and high.end.y < 11.0 and high.position.z < -10.0, "high ground is high and has its ramp: %s" % high)
	var same: Node = plan._shown["country.towns.t"].nodes[0]
	now[0][2]["points"] = [[0, 0], [150, 40]]
	plan.show_land(now)
	check(is_same(plan._shown["country.towns.t"].nodes[0], same), "only what changed is made anew")
	now.remove_at(1)
	plan.show_land(now)
	check(plan._shown["country.woods.w"].entry.is_empty(), "a wood that is gone lies under red")
	check(plan.waiting().get("country.woods.w") == true and plan.waiting().get("country.towns.t") == false, "and both are named as waiting: %s" % plan.waiting())
	plan.show_land(land + [["country.fords.f", "country.fords", {"at": [40, 90], "width": 20}]])
	check(not plan.is_empty(), "a ford that isn't built yet is shown")
	plan.show_land(land)
	check(plan._shown.is_empty(), "back as it was: nothing")
	# Whatever may stand in a file that somebody else wrote.
	var odd := [null, true, "x", -1, 1e9, [], {}, [1], [[0, 0], "a"], [[0, 0], [0, 0], [0, 0]], [[1e9, 0], [0, 1e9], [-1e9, 0]], [[0, 0], [10, 10], [10, 0], [0, 10]]]
	for layer in ["roads", "rivers", "woods", "plateaus", "towns", "fords"]:
		for value in odd:
			for key in ["points", "outline", "at", "width", "radius", "density", "level", "ramps"]:
				var e := {"points": [[0, 0], [50, 0]], "outline": square, "at": [5, 5], "level": 1}
				e[key] = value
				var thing := ["country.%s.odd" % layer, "country." + layer, e]
				if not data.points_of(thing[1], e).is_empty():
					plan.show_land([thing])
	var began := Time.get_ticks_msec()
	plan.show_land([["country.woods.big", "country.woods", {"outline": [[-1500, -1500], [1500, -1500], [1500, 1500], [-1500, 1500]], "density": 100}]])
	check(Time.get_ticks_msec() - began < 500, "a wood as big as the map takes %d ms" % (Time.get_ticks_msec() - began))
	for text in catcher.errors.slice(0, 5):
		check(false, "script error: " + text)
	OS.remove_logger(catcher)
	print("All good." if bad == 0 else "%d failed" % bad)
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	print("ok    " if good else "FAIL  ", what)
	if not good:
		bad += 1
