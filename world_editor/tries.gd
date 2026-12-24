extends RefCounted
## Goes through the program as a maker does, checks what comes out and takes pictures. It isn't in the download.
## dev/world_editor.py starts it. It needs --home and --own, so that it never touches anybody's missions.

var main: Node
var w: CanvasLayer                   # the editor's window
var out := ""
var failed := 0
var catcher := Catcher.new()

## A mistake inside a script is only a line in the log. Here it counts as a failure.
class Catcher extends Logger:
	var errors := []
	func _log_error(_f: String, file: String, line: int, code: String, why: String, _e: bool, type: int, _b: Array) -> void:
		if type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s %s" % [file, line, code, why])


func run(the_main: Node, folder: String) -> void:
	main = the_main
	out = folder
	if not main.options.has("home") or not main.options.has("own"):
		print("The tries need --home and --own.")
		return main.get_tree().quit(1)
	OS.add_logger(catcher)
	DirAccess.make_dir_recursive_absolute(out)
	w = main.editor.window
	await _bring()
	await _example()
	await _view()
	await _new_land()
	await _seen()
	await _unknown()
	for error in catcher.errors.slice(0, 12):
		ok("script error: " + error, false)
	print("All tries passed." if failed == 0 else "%d tries failed." % failed)
	main.get_tree().quit(1 if failed > 0 else 0)


func ok(what: String, good: bool) -> void:
	print("ok      " if good else "FAILED  ", what)
	if not good:
		failed += 1


func wait(seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout


func until(good: Callable, most := 15.0) -> bool:
	var end := Time.get_ticks_msec() + most * 1000.0
	while not good.call() and Time.get_ticks_msec() < end:
		await main.get_tree().process_frame
	return good.call()


func picture(name: String) -> void:
	await wait(0.4)
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))


func pull(from: Vector2, to: Vector2) -> void:
	for i in 8:
		var e: InputEventMouse = InputEventMouseMotion.new() if i in range(2, 7) or i == 0 else InputEventMouseButton.new()
		e.position = main.get_viewport().get_final_transform() * from.lerp(to, clampf((i - 1) / 5.0, 0.0, 1.0))      # a small screen shrinks the window
		e.global_position = e.position
		if e is InputEventMouseButton:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = i == 1
		elif i > 0:
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await wait(0.2)


func press(text: String) -> bool:
	for b in w.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text == text:
			b.pressed.emit()
			await wait(0.1)
			return true
	return false


# --- What a maker does

func _bring() -> void:
	ok("the folder of the game is found", main.home.game != "" and main.home.folder.begins_with(main.options.home))
	ok("a mission from before is offered", w._sheet != null)
	await picture("1-bring")
	await press(main._say("bring.yes"))
	ok("it is copied, and the old one stays", FileAccess.file_exists(main.home.folder.path_join("mine/old_one/pack.json")) and FileAccess.file_exists(main.own.path_join("scenario_box/mine/old_one/pack.json")))
	ok("only data is copied", not FileAccess.file_exists(main.home.folder.path_join("mine/old_one/main.gd")))
	ok("and it is not offered again", main.home.left_behind(main.own).is_empty())
	await picture("2-start")


func _example() -> void:
	w.open_file("res://example", "commander_riker", true)
	ok("the example opens with its land", await until(func() -> bool: return not w.desk.survey.is_empty()) and w.desk.survey.country.towns.size() == 3 and w._picker == null)
	await picture("3-example")
	w.set_work("mission")
	await picture("4-mission")
	w.set_work("map")
	w.play_it()
	await until(func() -> bool: return w._sheet != null)
	await picture("5-play")
	ok("Play it says how", w._sheet != null)
	await press(w._say("close"))


func _view() -> void:
	w._start_walk()
	ok("the 3D view opens", await until(func() -> bool: return w.mode == "walking"))
	var eye: Camera3D = main.walk._eye
	eye.look(Vector2(120, 0), 300, 130.0)
	await wait(1.5)
	await picture("6-view")
	eye.look(Vector2(-345, 10), 90, 40.0)
	await wait(1.5)
	await picture("7-near")
	eye.look(Vector2(-230, 480), 0, 160.0)
	await wait(1.5)
	await picture("8-hill")
	var land: RefCounted = main.land
	var edits: RefCounted = main.editor.edits()
	var hill: Vector2 = w.desk.map_data.middle_of("country.plateaus", edits.entry("country.plateaus.hill_1"))
	ok("high ground is higher", land.ground_at(hill) > 4.0 and land.ground_at(Vector2(-300, 0)) == 0.0)
	var down: Vector3 = land.ground_on_ray(Vector3(hill.x, 90, hill.y), Vector3.DOWN)
	ok("and the mouse meets it there", is_equal_approx(down.y, land.ground_at(hill)))
	var id: String = edits.add("works", {"kind": "trench", "points": [[-300, 80], [-260, 90]]})
	ok("a trench drawn there is built", await until(func() -> bool: return land._parts.has(id)))
	edits.undo()
	ok("and undo takes it away", await until(func() -> bool: return not land._parts.has(id)))
	var before: int = land.scenery.get_instance_id()
	edits.change("country.towns.town_1", {"radius": 90})
	ok("land that changes is built again", await until(func() -> bool: return land.scenery.get_instance_id() != before) and land._parts.size() == 4)
	edits.undo()
	await wait(0.5)
	var people: int = land._people.get_instance_id()
	edits.change("groups.patrol", {"at": [40, 60]})
	ok("so are the people on it", await until(func() -> bool: return is_instance_valid(land._people) and land._people.get_instance_id() != people))
	edits.undo()
	# With the same hand as on the map.
	w.set_work("mission")
	eye.look(Vector2(edits.entry("groups.patrol").at[0], edits.entry("groups.patrol").at[1]), 0, 90.0)
	await wait(0.4)
	var sign_: Rect2 = w.field_view._signs.get("groups.patrol", Rect2())
	ok("a group has its sign in 3D", sign_.has_area())
	var was: Array = edits.entry("groups.patrol").at.duplicate()
	var from: Vector2 = w.field_view.get_global_transform() * sign_.get_center()
	await pull(from, from + Vector2(80, 30))
	ok("and is moved by it", edits.entry("groups.patrol").at != was and w.desk.chosen == ["groups.patrol"])
	await picture("9-by-hand")
	edits.undo()
	w.set_work("map")
	main.editor.said.emit({"m": "back"})
	ok("and back to the map", await until(func() -> bool: return w.mode == "map" and not main.walk.is_open()))
	ok("with nothing left behind", not is_instance_valid(land.scenery))
	var done := [false]
	w.save(func() -> void: done[0] = true)
	await until(func() -> bool: return w.is_saved())
	var at: String = main.home.folder.path_join("mine/commander_riker/scenarios")
	ok("saving puts it into the game's list", DirAccess.dir_exists_absolute(at) and not DirAccess.get_files_at(at).is_empty())


func _new_land() -> void:
	w.work_on(w.files.fresh("New land"), false)
	ok("a new mission asks for a map", await until(func() -> bool: return w._picker != null and w._picker._settings.get_child_count() > 5))
	w._picker.roll()
	ok("land is made", await until(func() -> bool: return not w._picker._use.disabled))
	await picture("9-pick")
	w._picker._take()
	await wait(0.3)
	var map: Dictionary = main.editor.edits().scenario.map
	ok("and is in the mission as drawn land", map.country.size() == 6 and w._picker == null)
	ok("which our own checks like", w.found.all(func(f: Dictionary) -> bool: return f.level != "error"))
	w.undo()
	ok("undo takes all of it back", not main.editor.edits().scenario.map.has("country"))
	main.editor.edits().redo()
	w._changed([])
	w.set_work("map")
	await picture("10-new")


func _seen() -> void:
	var made: Dictionary = main.stand_in.own_land.make({"size": 1, "season": "D", "dusk": 0, "towns": 1, "rivers": 1, "hills": 1, "woods": 1}, 5)
	made.erase("own")
	made.houses = [{"at": [10, 10], "size": [10, 8], "facing": 0, "kind": "house", "floors": 2}]
	made.code = "D1-SEEN-1"
	ok("a copy from the game is kept", main.stand_in.atlas.keep({"code": "D1-SEEN-1"}, made))
	w.open_picker()
	await until(func() -> bool: return w._picker._settings.get_child_count() > 2)
	w._picker._choose("seen", "land")
	await until(func() -> bool: return w._picker._settings.get_child_count() < 5)
	w._picker.roll()
	ok("it can be chosen here", await until(func() -> bool: return not w._picker._use.disabled))
	await picture("11-seen")
	w._picker._take()
	await wait(0.3)
	var map: Dictionary = main.editor.edits().scenario.map
	ok("and the mission only keeps its code", map.code == "D1-SEEN-1" and not map.has("country"))


func _unknown() -> void:
	main.editor.edits().set_part(["map", "code"], "W2-UNKNOWN")
	w._toast_text.text = ""
	w.ask_survey()
	ok("a map that nobody here has seen is said to be unknown", await until(func() -> bool: return w._toast_text.text != "", 3.0))
	w._start_walk()
	ok("and has no 3D view", await until(func() -> bool: return w._sheet != null) and w.mode == "map")
	await picture("12-unknown")
