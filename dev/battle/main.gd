extends Node
# Tries main.gd, battle.gd, field.gd and war.gd with the real story engine and screens in a stand-in for the game:
#   godot --headless --path dev/battle [-- a part of a test's name]
# Any script error counts as a failure.

const BOX := "../../scenario_box"
const FAST := 12.0

class Watch extends Logger:
	var errors := []
	func _log_error(_f: String, file: String, line: int, code: String, why: String, _e: bool, type: int, _t: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s" % [file, line, why if why != "" else code])

# What DefiladeSE gives a mod, as far as we use it.
class Api:
	var mod_id := "scenario_box"
	var mod_dir := ""
	var mods := {}
	var game: Node
	var online := false
	var said := []
	func get_se() -> Api: return self
	func get_game() -> Node: return game
	func get_tree() -> SceneTree: return game.get_tree()
	func is_online_mp() -> bool: return online
	func is_in_match() -> bool: return game.arena != null
	func load_script(path: String) -> GDScript:
		var s := GDScript.new()
		s.source_code = FileAccess.get_file_as_string(mod_dir.path_join(path))
		return s if s.reload() == OK else null
	func load_json(path: String, otherwise: Variant) -> Variant:
		var data = JSON.parse_string(FileAccess.get_file_as_string(mod_dir.path_join(path)))
		return otherwise if data == null else data
	func log_info(text: String) -> void: said.append(text)
	func log_warn(text: String) -> void: said.append(text)
	func log_error(text: String) -> void: said.append(text)

var watch := Watch.new()
var api := Api.new()
var game: Game
var box: Node
var heard := []            # what the screens were told
var failed := 0
var home := ""


func _ready() -> void:
	OS.add_logger(watch)
	OS.set_environment("SCENARIO_BOX_TEST", "1")
	home = ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()
	get_tree().create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		print("FAILED  it took too long")
		get_tree().quit(1))
	var only := "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	for m in get_method_list():
		if m.name.begins_with("test_") and (only == "" or only in m.name):
			await _fresh()
			await call(m.name)
			for e in watch.errors:
				_check(m.name + " without script errors: " + e, false)
			await _away()
	print("All good." if failed == 0 else "%d failed." % failed)
	get_tree().quit(mini(failed, 1))


func _check(what: String, good: bool) -> void:
	if not good:
		failed += 1
	print("%s  %s" % ["ok    " if good else "FAILED", what])


func _fresh() -> void:
	watch.errors.clear()
	heard.clear()
	seed(7)
	DirAccess.make_dir_recursive_absolute("user://campaigns")
	_write("user://campaigns/front.json", "{\"war\": 1}")
	_write("user://scenario_box/progress.json", "{}")
	game = Game.new()
	game.peace = true
	add_child(game)
	api.game = game
	api.online = false
	api.said.clear()
	api.mod_dir = home.path_join("scenario_box")
	api.mods = {"scenario_box": {"dir": api.mod_dir, "manifest": {}}, "night_bridge": {"dir": home.path_join("dev/tests/night_bridge"), "manifest": {"name": "Night Bridge"}}}
	box = api.load_script("main.gd").new()
	box._mod_init(api)
	add_child(box)
	box.battle.told.connect(func(m: Dictionary) -> void: heard.append(m))
	await _wait(0.7)


func _away() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	box.queue_free()
	game.queue_free()
	await _wait(0.1)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


# Until something is true, for at most this many real seconds.
func _until(what: Callable, seconds := 15.0) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await get_tree().process_frame
	return false


func _told(m: String) -> Array:
	return heard.filter(func(x): return x.m == m)


func _play(scenario := "bridge", more := {}) -> bool:
	box.menu.open()
	var start := {"m": "start", "pack": home.path_join("dev/tests/night_bridge"), "scenario": scenario, "seed": 3}
	start.merge(more)
	box.screens.said.emit(start)
	var runs := await _until(func(): return box.battle.is_ == box.battle.Is.RUNNING)
	return runs and await _until(func(): return box.battle._clock > 0.1)


func _men(n: String) -> Array:
	return box.battle.field.able(box.battle._groups[n].men)


func _kill(units: Array) -> void:
	for u in units.duplicate():
		if u is Soldier:
			u.take_damage(1000.0, null)
		else:
			u.dead = true


func _put(units: Array, x: float, z: float) -> void:
	for u in units:
		u.global_position = Vector3(x, 0, z)


# --- The tests ---------------------------------------------------------------------------------

func test_page() -> void:
	_check("the button is there", box.menu.works)
	box.menu.open()
	var entries: Array = box.screens._entries
	var bridge: Array = entries.filter(func(e): return e.scenario == "bridge")
	_check("the page lists the pack of another mod", bridge.size() == 1 and bridge[0].problems.is_empty() and bridge[0].group == "Night Bridge")
	_check("and our own examples", entries.any(func(e): return e.pack.ends_with("examples/last_truck")))
	_check("without a map it can't be played", entries.all(func(e): return not e.problems.is_empty() or not "NOT-CHOSEN" in FileAccess.get_file_as_string(e.pack + "/scenarios/" + e.scenario + ".json")))
	box.screens.said.emit({"m": "page_closed"})
	_check("closing brings the menu back", game.tester_menu.visible and not box.screens.page_is_open())


func test_whole_battle() -> void:
	_check("it starts", await _play())
	var b = box.battle
	_check("the page is gone", not box.screens.page_is_open())
	_check("16, 4 and 6 men stand there", [_men("platoon").size(), _men("gunners").size(), _men("guards").size()] == [16, 4, 6])
	_check("who waits isn't there", b.group("column") == {"men": 0, "vehicles": 0, "men_at_start": 0, "vehicles_at_start": 0})
	_check("nobody stands more than 30 metres from their place", _men("platoon").all(func(m): return m.global_position.distance_to(Vector3(40, 0, 400)) < 40))
	_check("the player leads the platoon, the story the guards", b._groups.platoon.owner == "player" and b._groups.guards.owner == "story")
	_check("orlov is well, hale isn't here", b.person("orlov") == "well" and b.person("hale") == "away")
	_check("no general of the game leads anyone", game.sandbox.general == null)
	_check("the game's own ending is off", not MatchEnd.enabled)
	_kill(_men("guards"))
	_put(_men("platoon"), 40, -120)
	Engine.time_scale = FAST
	_check("the goal is reached and people speak", await _until(func(): return not _told("line").is_empty()))
	_check("the column comes", await _until(func(): return b.group("column").vehicles == 1 and b.group("column").men == 10, 25))
	_check("and attacks: the vehicle moves", await _until(func(): return b._groups.column.vehicles[0].global_position.distance_to(Vector3(-180, 0, -260)) > 30))
	_put(b._units("column"), 60, -120)
	_check("in the place it goes to the AI", await _until(func(): return b._groups.column.owner == "ai" and b._groups.column.general != null))
	_check("shells fall, all in the place", await _until(func(): return game.rounds.size() >= 3) and
		game.rounds.all(func(r): return b.field.flat(r[1]).distance_to(Vector2(40, -120)) <= 45.1))
	_kill(b._units("column"))
	_check("the battle ends, won", await _until(func(): return not _told("end").is_empty(), 30) and _told("end")[0].result == "won")
	_check("the game stopped too", game.match_over and game.winner == 0)
	_check("no warning about the war", not _told("end")[0].has("warning"))
	box.screens.said.emit({"m": "leave", "then": "page"})
	_check("back at the menu with the page", await _until(func(): return not _told("left").is_empty() and box.screens.page_is_open()))
	_check("everything is as it was", MatchEnd.enabled and not SandboxTest.on and game.marks_left == 0 and game.fog == null and b.is_ == b.Is.IDLE)
	var bridge: Dictionary = box.screens._entries.filter(func(e): return e.scenario == "bridge")[0]
	_check("the page knows that it was won", bridge.progress.won and bridge.progress.times == 1)


func test_again() -> void:
	await _play()
	var nodes := game.get_child_count()
	for i in 3:
		_kill(_men("guards"))
		box.screens.said.emit({"m": "again"})
		_check("again, round %d" % (i + 1), await _until(func(): return box.battle.is_ == box.battle.Is.RUNNING))
		_check("the same men, nobody else", game.soldiers.size() == 26 and game.retired.is_empty() and _men("guards").size() == 6 and box.battle._clock < 2.0)
	_check("nothing piles up", absi(game.get_child_count() - nodes) <= 1)


func test_lost() -> void:
	await _play()
	Engine.time_scale = FAST
	_kill(_men("platoon") + _men("gunners"))
	_check("without anybody left it is lost", await _until(func(): return not _told("end").is_empty(), 20) and _told("end")[0].result == "lost")
	_check("the other side won", game.winner == 1)


func test_orders() -> void:
	await _play()
	var b = box.battle
	var f = b.field
	var id := [9000]
	var answers := []
	# Between us and the engine: what is said, and ours alone gets through.
	var give := func(more: Dictionary) -> int:
		id[0] += 1
		var m := {"m": "order", "id": id[0]}
		m.merge(more, true)
		b._carry_out(m)
		return id[0]
	var spy := Spy.new()
	spy.real = b._engine
	spy.answers = answers
	b._engine = spy
	var said := func(which: int) -> Array: return answers.filter(func(a): return a.id == which)
	var platoon := _men("platoon")
	var one: int = give.call({"m": "owner", "group": "platoon", "who": "story"})
	_check("a new owner is answered", said.call(one).size() == 1 and said.call(one)[0].m == "done")
	one = give.call({"group": "platoon", "do": "move", "along": "road"})
	var two: int = give.call({"group": "platoon", "do": "move", "place": "ridge"})
	_check("a second order replaces the first", said.call(one).size() == 1 and said.call(one)[0].why == "replaced" and said.call(two).is_empty())
	_put(platoon, -170, -250)
	_check("arrived is done, once", await _until(func(): return not said.call(two).is_empty(), 3) and said.call(two).size() == 1 and said.call(two)[0].m == "done")
	one = give.call({"group": "platoon", "do": "attack", "place": "bridge"})
	_put(platoon, 40, -120)
	await _wait(1.5)
	_check("an attack isn't done while enemies are there", said.call(one).is_empty())
	_kill(_men("guards"))
	_check("and is when they are gone", await _until(func(): return not said.call(one).is_empty(), 3) and said.call(one)[0].m == "done")

	# On board and out.
	give.call({"m": "send", "group": "column"})
	two = give.call({"group": "gunners", "do": "ride", "vehicle": "column"})
	_put(_men("gunners"), -180, -260)
	_check("everyone is aboard", await _until(func(): return not said.call(two).is_empty(), 5) and said.call(two)[0].m == "done" and f.aboard(_men("gunners")).size() == 4)
	two = give.call({"group": "gunners", "do": "unload"})
	_check("and out again", await _until(func(): return not said.call(two).is_empty(), 3) and f.aboard(_men("gunners")).is_empty())
	two = give.call({"group": "gunners", "do": "ride", "vehicle": "guards"})
	_check("no vehicle, no ride", said.call(two)[0].why == "no_room")

	# Owners.
	two = give.call({"m": "owner", "group": "column", "who": "ai", "place": "bridge"})
	var squads: int = f.squads_of(_men("column")).size()
	_check("the AI has them", b._groups.column.general != null and squads == 2)
	one = give.call({"group": "column", "do": "attack", "place": "ridge"})
	_check("an order gives the AI another aim", b._groups.column.owner == "ai" and b._groups.column.general.at.x == -180)
	give.call({"group": "column", "do": "withdraw", "place": "road"})
	_check("withdrawing is done by us", b._groups.column.owner == "story" and b._groups.column.general == null)
	give.call({"m": "owner", "group": "column", "who": "frozen"})
	_check("frozen stands still", b._units("column").all(func(u): return u.held))
	give.call({"m": "owner", "group": "column", "who": "story"})
	_check("and can move again", b._units("column").all(func(u): return not u.held))
	game.command.select_units(_men("column").map(func(m): return m.brain) + _men("gunners").map(func(m): return m.brain), [])
	await _wait(0.2)
	_check("only the player's own can be selected", game.command.selected_men.size() == 4)

	# Fire, smoke, gone, stuck.
	one = give.call({"m": "fire", "place": "ridge", "size": "large", "seconds": 1.0})
	two = give.call({"m": "smoke", "place": "ridge", "seconds": 0.5})
	give.call({"m": "explode", "place": "bridge", "size": "small"})
	_check("shells and smoke are finished", await _until(func(): return said.call(one).size() == 1 and said.call(two).size() == 1, 5) and
		["heavy_artillery_shell", "smoke", "mortar_bomb"].all(func(n): return game.rounds.any(func(r): return r[0] == n)))
	var dead := game.retired.size()
	one = give.call({"m": "remove", "group": "platoon"})
	_check("removed isn't dead", b.group("platoon").men == 0 and b.person("orlov") == "away" and game.retired.size() == dead)
	one = give.call({"group": "platoon", "do": "move", "place": "ridge"})
	_check("nobody left to order", said.call(one)[0].why == "group_gone")
	_put(b._units("gunners"), 3000, 3000)
	f.hold_still(b._units("gunners"), true)
	_kill(b._units("column"))
	one = give.call({"group": "gunners", "do": "move", "place": "ridge"})
	Engine.time_scale = 30.0
	_check("stuck is said after a second try", await _until(func(): return not said.call(one).is_empty(), 12) and said.call(one)[0].why == "stuck" and b._clock > 100.0)
	one = give.call({"m": "order", "group": "nobody", "do": "move", "place": "ridge"})
	_check("an unknown group is answered", said.call(one)[0].why == "unknown")
	_check("every order had one answer at most", answers.all(func(a): return said.call(a.id).size() == 1))
	b._engine = spy.real


class Spy:
	var real
	var answers := []
	func hear(message: Dictionary) -> void: answers.append(message)
	func tick(_seconds: float) -> void: pass
	func for_game() -> Array: return []
	func for_screens() -> Array: return []
	func let_go() -> void: real.let_go()


func test_pause_and_leaving_outside() -> void:
	await _play()
	box.screens.said.emit({"m": "pause", "on": true})
	await _wait(0.3)
	var at: float = box.battle._clock
	await _wait(0.5)
	_check("a pause stops the clock", box.battle._clock == at and _told("paused").size() == 1)
	box.screens.said.emit({"m": "pause", "on": false})
	await _wait(0.3)
	_check("and it goes on", box.battle._clock > at and _told("paused").size() == 2)
	game._quit_to_tester_menu()
	_check("leaving through the game's menu is noticed", await _until(func(): return not _told("left").is_empty()))
	_check("and cleaned up", MatchEnd.enabled and box.battle.is_ == box.battle.Is.IDLE and box.battle._engine == null and not box.screens.page_is_open())
	_check("another one can start", await _play())


func test_war() -> void:
	await _play()
	_write("user://campaigns/front.json", "{\"war\": 2}")
	Engine.time_scale = FAST
	_kill(_men("platoon") + _men("gunners"))
	await _until(func(): return not _told("end").is_empty(), 20)
	_check("a changed war is told", _told("end")[0].get("warning", "") != "")
	box.screens.said.emit({"m": "put_back"})
	_check("and put back", FileAccess.get_file_as_string("user://campaigns/front.json") == "{\"war\": 1}" and _told("war_back")[0].good)
	_check("the other one is kept", FileAccess.get_file_as_string("user://scenario_box/war/replaced.json") == "{\"war\": 2}")
	box.screens.said.emit({"m": "leave", "then": "menu"})
	await _until(func(): return not _told("left").is_empty())
	_check("then nothing is wrong any more", not _told("left")[0].has("warning"))
	DirAccess.remove_absolute("user://campaigns/front.json")
	_check("without a war it starts too", await _play())


func test_refusals() -> void:
	api.online = true
	box.menu.open()
	await _wait(0.1)
	box.screens.said.emit({"m": "start", "pack": home.path_join("dev/tests/night_bridge"), "scenario": "bridge"})
	await _wait(0.2)
	_check("not in a lobby", game.arena == null and box.battle.is_ == box.battle.Is.IDLE)
	api.online = false
	game.refuse = true
	_check("a map that doesn't load isn't played", not await _until(func(): return box.battle.is_ == box.battle.Is.RUNNING, 0.1))
	box.screens.said.emit({"m": "start", "pack": home.path_join("dev/tests/night_bridge"), "scenario": "bridge"})
	_check("the player is told, on the page", await _until(func(): return not _told("problem").is_empty()) and await _until(func(): return box.screens.page_is_open()))
	_check("and isn't left without a menu", is_instance_valid(game.tester_menu) and MatchEnd.enabled)
	game.refuse = false
	box.screens.said.emit({"m": "start", "pack": home.path_join("scenario_box/examples/last_truck"), "scenario": "nothing"})
	await _wait(0.2)
	_check("a scenario that isn't there", box.battle.is_ == box.battle.Is.IDLE)
	box.battle.field._scripts["ai/squad.gd"] = null
	_check("a part of the game that is gone is named", box.battle.field.missing() == ["ai/squad.gd"])
	heard.clear()
	box.screens.said.emit({"m": "start", "pack": home.path_join("dev/tests/night_bridge"), "scenario": "bridge"})
	_check("and nothing starts", _told("problem").size() == 1 and game.arena == null)


func test_units() -> void:
	var f = box.battle.field
	var words: Dictionary = box.words_list.units
	for n in words:
		_check(n + " is known to the game layer", f.HULLS.has(n) if words[n].get("vehicle", false) else f.MEN.has(n) and f.MEN[n].size() == int(words[n].men))
	_check("6 of 8", f.squads_for("rifles", 6) == [[0, 0, 1, 0, 3, 0]])
	_check("30 men are three squads", f.squads_for("rifles", 30).map(func(s): return s.size()) == [10, 10, 10])
	await _play()
	_check("a mortar team has 4 men", f.place_squad(0, f.squads_for("mortar", 0)[0], Vector3.ZERO).size() == 4)
	for n in f.HULLS:
		_check(n + " can be placed on both sides", f.place_vehicle(0, n, Vector3.ZERO).size() == 1 and f.place_vehicle(1, n, Vector3.ZERO).size() == 1)
