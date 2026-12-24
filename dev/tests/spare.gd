extends SceneTree
## From above, men are animated less often if the player wants it, shadows reach as far as one sees, and everything is put back
## (game/spare.gd). Needs nothing from the game: a few men stand in for its own.

const HOME := "res://scenario_box/"


class Man extends Node3D:
	var _anim_on := true
	var _anim_deferred := true
	var _anim_phase := 0
	var _pose_due := false
	var _pose_accum := 0.0
	var frame_posed := false
	var throwing := false
	var animated := 0
	var caught_up := 0.0
	var longest := 0
	var _since := 0
	func step(seconds: float) -> void:
		_since += 1
		if _anim_on:
			_pose_due = true
			_pose_accum += seconds
	func serve() -> void:
		if _pose_due:
			_pose_due = false
			animated += 1
			caught_up += _pose_accum
			_pose_accum = 0.0
			longest = maxi(longest, _since)
			_since = 0


class Game extends Node3D:
	var soldiers := []
	var _sun := DirectionalLight3D.new()
	var _sun_dist := 62.0
	var _sun_dist_set := false
	var zoom := 100.0
	var biased := 0
	func _init() -> void:
		add_child(_sun)
		_sun.directional_shadow_max_distance = _shadow_distance()
	func _shadow_distance() -> float: return _sun_dist if _sun_dist_set else zoom * 5.0
	func _apply_sun_bias() -> void: biased += 1


class Field extends RefCounted:
	var g = Game.new()
	var lost := []
	func game(): return g
	func missing(needs, _b, _c) -> Array: return needs.keys().filter(func(n: String) -> bool: return n in lost)


var _failed := 0


func _check(what: String, good: bool) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	if not good:
		_failed += 1


func _initialize() -> void:
	await process_frame
	var spare = load(HOME + "game/spare.gd").new()
	var script: GDScript = spare.get_script()
	_check("sizes: near, small, tiny, and in a crowd", [script.every(20.0, false), script.every(6.0, false), script.every(3.0, false), script.every(20.0, true), script.every(6.0, true)] == [1, 2, 4, 2, 4])

	var field := Field.new()
	var g: Game = field.g
	root.add_child(g)
	var eye := Camera3D.new()
	eye.fov = 48.0
	root.add_child(eye)
	eye.position = Vector3(0, 0, 0)
	# 60 near, 60 as large but beyond the nearest 90, 60 small, 60 tiny.
	var all := [[], [], [], []]
	for i in 240:
		var m := Man.new()
		m._anim_phase = i % 8
		g.add_child(m)
		m.position = Vector3(0, 0, -[30.0, 90.0, 160.0, 320.0][i / 60] - (i % 60) * 0.1)
		all[i / 60].append(m)
		g.soldiers.append(m)
	spare.begin(field, eye)
	_check("it works with everything there", spare.men_on and spare.sun_on)

	var seconds := eye.get_physics_process_delta_time()
	var most := [0]
	var run := func(steps: int, serve_every := 1) -> void:
		for m in g.soldiers:
			m.animated = 0
			m.caught_up = 0.0
			m.longest = 0
		most[0] = 0
		for i in steps:
			for m in g.soldiers: m.step(seconds)
			spare._tick = -1                  # one more step of the battle
			spare._men()
			if i % serve_every == 0:
				most[0] = maxi(most[0], g.soldiers.filter(func(m): return m._pose_due).size())
				for m in g.soldiers: m.serve()
	var often := func(of: Array) -> float: return of.reduce(func(s, m): return s + m.animated, 0) / float(of.size())
	run.call(80)
	_check("every man in every step, unless the player chose otherwise", spare.fewer == spare.Fewer.NONE and g.soldiers.all(func(m): return m.animated == 80))
	spare.fewer = spare.Fewer.MANY
	run.call(16)
	run.call(80)
	_check("the nearest in every step: %.1f of 80" % often.call(all[0]), often.call(all[0]) == 80.0)
	_check("large ones beyond the nearest 90 in every second: %.1f" % often.call(all[1].slice(31)), absf(often.call(all[1].slice(31)) - 40.0) < 1.5)
	_check("small and tiny ones in the crowd in every fourth: %.1f, %.1f" % [often.call(all[2]), often.call(all[3])], absf(often.call(all[2]) - 20.0) < 1.5 and absf(often.call(all[3]) - 20.0) < 1.5)
	_check("no time gets lost", g.soldiers.all(func(m): return absf(m.caught_up + m._pose_accum - 80 * seconds) < 4.5 * seconds))
	_check("they don't all come in the same step: at most %d of 240" % most[0], most[0] > 90 and most[0] < 155)
	run.call(80, 3)
	_check("when the game has no time in most steps, nobody is forgotten: at most %d steps" % g.soldiers.map(func(m): return m.longest).max(), g.soldiers.all(func(m): return m.longest <= 12))

	spare.fewer = spare.Fewer.SMALL
	run.call(16)
	run.call(80)
	_check("only small ones: large ones in every step, small in every second, tiny in every fourth: %.1f, %.1f, %.1f" % [often.call(all[1]), often.call(all[2]), often.call(all[3])],
		often.call(all[1]) == 80.0 and absf(often.call(all[2]) - 40.0) < 1.5 and absf(often.call(all[3]) - 20.0) < 1.5)
	spare.fewer = spare.Fewer.MANY

	var thrower: Man = all[3][0]
	var posed: Man = all[3][1]
	thrower.throwing = true
	posed.frame_posed = true
	all[3][2]._anim_on = false
	all[3][3].free()
	spare._tick = -1
	spare._men()
	g.soldiers = g.soldiers.filter(is_instance_valid)
	run.call(8)
	_check("who throws, or is animated in every picture, is left alone, and one who is gone does no harm", thrower.animated == 8 and posed.animated == 8)

	var usec := Time.get_ticks_usec()
	for i in 100:
		spare._tick = -1
		spare._men()
	usec = Time.get_ticks_usec() - usec
	_check("a step costs little: %.2f ms for 240 men" % (usec / 100000.0), usec / 100000.0 < 1.0 * maxf(load("res://dev/tests/pace.gd").slowness(), 1.0))

	# Shadows
	var half := deg_to_rad(24.0)
	_check("straight down one sees as far as one is high, over the horizon without end", absf(script.seen(100.0, PI / 2.0, half) - 102.0) < 0.1 and script.seen(100.0, 0.3, half) == INF)
	eye.position = Vector3(0, 74, 0)
	eye.rotation = Vector3(deg_to_rad(-42.0), 0, 0)
	spare.look()
	var now: float = g._sun.directional_shadow_max_distance
	var needs: float = script.seen(74.0, deg_to_rad(42.0), half)
	_check("shadows reach as far as one sees: %d m, needed %d, usually 500" % [now, needs], now * g._sun.directional_shadow_fade_start >= needs and now < 400.0 and g.biased == 1)
	eye.position.y = 78.0
	spare.look()
	eye.position.y = 71.0
	spare.look()
	_check("they don't change with every step of the camera", g._sun.directional_shadow_max_distance == now and g.biased == 1)
	eye.rotation.x = deg_to_rad(-14.0)
	spare.look()
	_check("over the horizon they are as the game has them", g._sun.directional_shadow_max_distance == 500.0 and not g._sun_dist_set)
	g.zoom = 20.0
	eye.rotation.x = deg_to_rad(-42.0)
	spare.look()
	_check("and never further than the game has them", not g._sun_dist_set)
	g.zoom = 100.0
	spare.look()
	var men: Array = all[0] + all[1]
	spare.end()
	_check("afterwards all is as before", g._sun.directional_shadow_max_distance == 500.0 and not g._sun_dist_set and g._sun_dist == 62.0 and not process_frame.is_connected(spare._men))
	for m in men: m.animated = 0
	_check("a second end does no harm", spare.end() == null)

	field.lost = ["units/soldier.gd"]
	spare.begin(field, eye)
	_check("a version of the game without these names keeps its men as they are, the shadows still work", not spare.men_on and spare.sun_on and spare.missing(field) == ["units/soldier.gd"] and not process_frame.is_connected(spare._men))
	spare.look()
	g.free()
	field.g = null
	spare.look()
	spare.end()
	_check("the battle may be gone first", true)
	print("All good" if _failed == 0 else "%d failed" % _failed)
	quit(1 if _failed > 0 else 0)
