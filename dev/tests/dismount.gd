extends SceneTree
## Finding our mod Dismount and telling it how it is to be (scenario_box/game/dismount.gd), against a made-up one that only notes what
## it hears. With the real door instead: -- --door=<the folder dismount of its repository>
## Run: godot --headless --no-header --path . --script dev/tests/dismount.gd

const Us := preload("res://scenario_box/game/dismount.gd")

var bad := 0
var done := 0
var se: MadeUpSE
var ours: RefCounted
var door: RefCounted
var news := 0
var real := ""


class MadeUpSE extends Node:
	var mods := {}
	var events := []


class MadeUpApi extends RefCounted:
	var se: Node
	var mod_id := "scenario_box"
	func get_se() -> Node: return se
	func on(what: String, callback: Callable) -> void: se.events.append([what, callback])
	func emit(what: String, payload: Variant = null) -> void:
		for e in se.events.duplicate():
			if e[0] == what:
				e[1].call(payload)


class MadeUpDoor extends RefCounted:
	signal closed
	var open := true
	var resting := {}
	var asked := {}
	var told := 0
	func is_open() -> bool: return open
	func rest(id: String, on: bool) -> void:
		told += 1
		if on:
			resting[id] = true
		else:
			resting.erase(id)
	func only(id: String, may := Callable()) -> void:
		if may.is_valid():
			asked[id] = may
		else:
			asked.erase(id)
	func leave(id: String) -> void:
		told += 1
		resting.erase(id)
		asked.erase(id)
	func rests() -> bool: return not resting.is_empty()
	func may(unit) -> bool: return asked.values().all(func(one: Callable) -> bool: return one.call(unit))
	func close() -> void:
		open = false
		closed.emit()


func check(ok: bool, what: String) -> void:
	done += 1
	if not ok:
		bad += 1
		print("  FAIL: ", what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--door="):
			real = a.trim_prefix("--door=").path_join("door.gd")
	for name in get_method_list().map(func(m): return m.name).filter(func(n): return n.begins_with("test_")):
		var before := bad
		se = MadeUpSE.new()
		door = null
		news = 0
		ours = Us.new()
		call(name)
		ours.let_go()
		se.events.clear()
		se.free()
		print("ok    " if bad == before else "FAIL  ", name.trim_prefix("test_").replace("_", " "))
	print("%d checks, %d failed" % [done, bad])
	quit(1 if bad > 0 else 0)


func _we_start() -> void:
	var api := MadeUpApi.new()
	api.se = se
	ours.changed.connect(func() -> void: news += 1)
	ours.setup(api)


func _it_starts() -> void:
	se.mods["dismount"] = {"status": "loaded", "manifest": {"version": "0.1.0"}}
	if real != "":
		var api := MadeUpApi.new()
		api.se = se
		api.mod_id = "dismount"
		se.events = se.events.filter(func(e: Array) -> bool: return e[0] != Us.CONNECT)
		door = load(real).new()
		door.open(api)
		return
	door = MadeUpDoor.new()
	se.events = se.events.filter(func(e: Array) -> bool: return e[0] != Us.CONNECT)
	se.events.append([Us.CONNECT, func(ask: Dictionary) -> void: ask.merge({"door": door if door.open else null, "version": "0.1.0"}, true)])
	for e in se.events.duplicate():
		if e[0] == Us.HERE:
			e[1].call({"door": door, "version": "0.1.0"})


func test_it_is_there_before_us() -> void:
	_it_starts()
	_we_start()
	check(ours.now() == door and ours.trouble() == "" and ours.version() == "0.1.0", "it is found at once")
	check(not door.rests() and door.may(se), "and left as the player has it")


func test_it_comes_later() -> void:
	_we_start()
	check(ours.trouble() == "missing", "nobody knows it: " + ours.trouble())
	ours.keep(true)
	_it_starts()
	check(ours.trouble() == "" and news == 1, "it comes, and that is said once")
	check(door.rests(), "and it hears that it rests")


func test_why_it_is_not_there() -> void:
	_we_start()
	se.mods["dismount"] = {"status": "disabled"}
	check(ours.trouble() == "off", "switched off")
	for damaged in [{"status": "error"}, {"status": "loaded"}, {}]:
		se.mods["dismount"] = damaged
		check(ours.trouble() == "broken" and ours.version() == "", "%s" % [damaged])
	se.mods["dismount"] = 5
	check(ours.trouble() == "missing", "nonsense in the list")


func test_strange_answers() -> void:
	_we_start()
	var api := MadeUpApi.new()
	api.se = se
	for one in [null, 3, {}, {"door": 3}, {"door": RefCounted.new()}, {"door": null}]:
		api.emit(Us.HERE, one)
	check(ours.now() == null and news == 0, "nothing of it is taken for a door")


func test_scenarios_and_after() -> void:
	_it_starts()
	_we_start()
	ours.keep(true)
	check(door.rests(), "a scenario without the switch: it rests")
	var mine := func(unit) -> bool: return unit == se
	ours.keep(false, mine)
	check(not door.rests() and door.may(se) and not door.may(self), "one with it: only what the player leads")
	if real == "":
		var before: int = door.told
		for i in 5:
			ours.keep(false, mine)
		check(door.told == before, "the same said again isn't passed on")
	ours.let_go()
	check(not door.rests() and door.may(self), "afterwards it is as the player has it")


func test_reload() -> void:
	_it_starts()
	_we_start()
	ours.keep(true)
	var old := door
	_it_starts()
	old.close()
	check(ours.now() == door and door.rests() and ours.trouble() == "", "the new one is taken, and the old one's end changes nothing")
	door.close()
	check(ours.now() == null, "gone is gone")
