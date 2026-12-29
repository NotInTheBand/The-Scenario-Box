extends SceneTree
# Tests of gods_eye/absent.gd: how long the men of somebody who dropped out wait for them.
#   godot --headless --no-header --path . --script dev/tests/absent.gd

var absent
var lost := []
var bad := 0
var ran := 0


func _init() -> void:
	absent = load("res://scenario_box/gods_eye/absent.gd").new()
	absent.lost.connect(func(who): lost.append(who))
	for m in get_method_list():
		if m.name.begins_with("test_"):
			lost.clear()
			absent.begin()
			call(m.name)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 or ran == 0 else 0)


func check(ok: bool, what: String) -> void:
	ran += 1
	if not ok:
		bad += 1
		print("FAILED  ", what)


func pass_by(seconds: float) -> void:
	for i in roundi(seconds * 10.0):
		absent.tick(0.1)


func test_back_in_time() -> void:
	absent.went(1)
	pass_by(14.0)
	check(absent.waits(1) and lost.is_empty(), "their men wait")
	absent.came(1)
	pass_by(60.0)
	check(not absent.waits(1) and lost.is_empty(), "back in time, and nothing is lost")
	absent.went(1)
	pass_by(14.0)
	check(lost.is_empty(), "after a minute it is forgotten")


func test_too_late() -> void:
	absent.went(1)
	absent.went(2)
	pass_by(5.0)
	absent.came(2)
	pass_by(30.0)
	check(lost == [1] and not absent.waits(1), "lost once, and only the one who is away")
	absent.came(1)
	check(not absent.waits(1), "they can come back later")
	absent.came(9)
	check(not absent.waits(9), "somebody new was never away")


func test_a_pause_costs_nothing() -> void:
	absent.went(1)
	for i in 1000:
		absent.tick(0.0)
	for odd in [-5.0, NAN]:
		absent.tick(odd)
	pass_by(14.0)
	check(lost.is_empty(), "only battle time counts")
	pass_by(2.0)
	check(lost == [1], "and it does count")


func test_who_leaves() -> void:
	absent.went(1, true)
	check(lost == [1] and not absent.waits(1), "nobody waits for somebody who left")
	absent.went(2)
	absent.went(2, true)
	check(lost == [1, 2], "also when they dropped out before")
	pass_by(60.0)
	check(lost == [1, 2], "each only once")


# A line that breaks again and again may not hold on to men for the whole battle.
func test_again_and_again() -> void:
	for i in 4:
		absent.went(1)
		pass_by(5.0)
		absent.came(1)
		pass_by(1.0)
	check(lost == [1], "it adds up: %s" % [lost])
	absent.went(1, true)
	check(lost == [1, 1], "leaving is still told")


func test_a_new_battle() -> void:
	absent.went(1)
	pass_by(10.0)
	absent.begin()
	check(not absent.waits(1), "nobody is away")
	pass_by(30.0)
	check(lost.is_empty(), "and nothing of the last one counts")


func test_whoever_hears_it_calls_back() -> void:
	var again := func(who): absent.went(who, true)
	absent.lost.connect(again, CONNECT_ONE_SHOT)
	absent.went(1)
	absent.went(2)
	pass_by(20.0)
	check(lost.has(1) and lost.has(2) and lost.size() == 3, "no harm: %s" % [lost])
