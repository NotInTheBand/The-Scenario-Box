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
	if main.options.has("how-to"):
		await _how_to()
		return main.get_tree().quit(0 if catcher.errors.is_empty() else 1)
	if main.options.get("only") == "manager":
		await _from_manager()
		print("All tries passed." if failed == 0 and catcher.errors.is_empty() else "Tries failed: %s" % [catcher.errors])
		return main.get_tree().quit(1 if failed > 0 or not catcher.errors.is_empty() else 0)
	await _bring()
	await _first_time()
	await _example()
	if main.options.get("only") == "beside":          # one part alone, for whoever works on it
		w._start_walk()
		await until(func() -> bool: return w.mode == "walking")
		var edits: RefCounted = main.editor.edits()
		main.walk._eye.look(w.desk.map_data.point(edits.entry("groups.patrol").at), 0, 90.0)
		await _side_by_side(edits, main.walk._eye)
	elif main.options.get("only") == "music":
		await _with_music()
	elif main.options.get("only") == "sizes":
		await _sizes()
	else:
		await _view()
		await _new_land()
		await _seen()
		await _unknown()
		await _damaged()
		await _with_music()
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


func right_click(at: Vector2, shift := false) -> void:
	for i in 3:
		var e: InputEventMouse = InputEventMouseMotion.new() if i == 0 else InputEventMouseButton.new()
		e.position = main.get_viewport().get_final_transform() * at
		e.global_position = e.position
		e.shift_pressed = shift
		if e is InputEventMouseButton:
			e.button_index = MOUSE_BUTTON_RIGHT
			e.pressed = i == 1
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await wait(0.2)


func key(code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await wait(0.1)


func press(text: String) -> bool:
	for b in w.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text == text:
			b.pressed.emit()
			await wait(0.1)
			return true
	return false


# Our mod manager started the program with a scenario (dev/world_editor.py, --only=manager).
func _from_manager() -> void:
	var pack: String = main.options.pack
	var mine: bool = pack.get_base_dir().get_file() == "mine"
	if main.options.scenario == "gone":
		ok("a scenario that is gone is named as such", w._sheet != null and w.desk.edits == null)
		await picture("gone")
		return
	ok("the scenario is open", w.desk.edits != null and w._sheet == null)
	ok("one's own is worked on itself, a stranger's as a copy", w.files.is_mine() == mine and w._is_copy == not mine)
	await wait(0.3)
	ok("the map fills its place", w.view.whole().size.y * w.view.zoom > w.view.size.y * 0.7)
	w.desk.edits.add("groups", {"side": "west", "units": ["rifles:8"], "at": [-250, 60]})
	await picture("mine" if mine else "copy")
	w.save()
	ok("it is saved where the manager looks", w.is_saved() and w.files.folder.begins_with(main.options.data + "/scenario_box/mine/"))
	ok("and a stranger's file stays as it was", mine or w.files.folder != pack)


# --- What a maker does

func _bring() -> void:
	var packs := DirAccess.get_directories_at(main.box.path_join("examples"))
	ok("all Demo Missions are offered", main.editor.examples.size() == packs.size() + 1)
	ok("the folder of the game is found", main.home.game != "" and main.home.folder.begins_with(main.options.home))
	ok("a mission from before is offered", w._sheet != null)
	await picture("1-bring")
	await press(main._say("bring.yes"))
	ok("it is copied, and the old one stays", FileAccess.file_exists(main.home.folder.path_join("mine/old_one/pack.json")) and FileAccess.file_exists(main.own.path_join("scenario_box/mine/old_one/pack.json")))
	ok("only data is copied", not FileAccess.file_exists(main.home.folder.path_join("mine/old_one/main.gd")))
	ok("and it is not offered again", main.home.left_behind(main.own).is_empty())
	await picture("2-start")


# Where somebody new to it got stuck or was sent the wrong way.
func _first_time() -> void:
	w.open_file("res://example", "commander_riker", true)
	await until(func() -> bool: return not w.desk.survey.is_empty())
	var left := [false]
	w._ask_leave(func() -> void: left[0] = true)
	ok("an example that was only looked at is left without a question", left[0] and w._sheet == null)
	w.set_work("mission")
	w.new_entry("triggers")
	await wait(0.3)
	var sheet: Control = w._mission_sheet
	var id: String = sheet.id
	sheet.next_blank("when")
	ok("the list of conditions opens", await until(func() -> bool: return w.blank.is_open(), 2.0))
	await wait(0.2)
	var under: Rect2 = sheet.chip_rect("when")
	ok("under the blank and not over it", w.blank._over.get_child(0).get_global_rect().position.y >= under.end.y)
	var names: Array = w.blank._all.map(func(one: Array) -> String: return one[1])
	ok("with the usual ones first", "A group is gone" in names and names.find("A group is gone") < names.find("A group notices an enemy"))
	w.blank.close()
	w._helper.pressed.emit()
	ok("the sheet about Claude opens", w._helper_panel.box.visible)
	w._escape()
	ok("and Escape closes it", not w._helper_panel.box.visible and w._mission_sheet.visible)
	w.check()
	w._walk_or_back()
	ok("an unfinished trigger doesn't hold up the 3D view", w._sheet == null and await until(func() -> bool: return w.mode == "walking"))
	ok("and the list of triggers doesn't lie over it", not w._mission_sheet.visible)
	w._walk_or_back()
	await until(func() -> bool: return w.mode == "map")
	main.editor.edits().remove([id])
	w.play_it()
	var offers: Array = w._sheet.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == w._say("top.save"))
	ok("Play it offers to save", offers.size() == 1)
	offers[0].pressed.emit()
	ok("and saves", await until(func() -> bool: return w.is_saved()))
	ok("in words that fit this program", w._toast_text.text == main._say("saved.with_game"))
	main.get_window().mode = Window.MODE_WINDOWED
	main.get_window().size = Vector2i(1366, 740)
	w.dry_run()
	await wait(0.4)
	var out_of: Array = w.dry._let.filter(func(b: Button) -> bool: return b.get_global_rect().end.x > w.dry.get_global_rect().end.x + 1.0)
	ok("in a small window every button of the dry run can be reached", w.mode == "dry" and out_of.is_empty())
	await picture("2-small-dry-run")
	w.leave_dry_run()
	main.get_window().size = Vector2i(1600, 900)
	await wait(0.2)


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


# Two tracks from the maker's PC. They come into the pack, are heard here, and are still there after opening it again.
func _with_music() -> void:
	w.open_file("res://example", "commander_riker", true)
	await until(func() -> bool: return not w.desk.survey.is_empty())
	var from: String = main.options.box.path_join("../test_scenarios/test_range/media").simplify_path()
	w.set_work("mission")
	w._layer_rows["music"].pressed.emit()
	await wait(0.3)
	var media: Control = w._mission_sheet.media
	media.show_tab("music")
	main.get_window().files_dropped.emit(PackedStringArray([from.path_join("calm.ogg"), from.path_join("tense.ogg")]))
	ok("music for an example asks to save it first", w._sheet != null and await press(w._say("media.save")))
	await until(func() -> bool: return not media.is_working() and not w.desk.chosen.is_empty())
	var id: String = w.desk.chosen[0] if not w.desk.chosen.is_empty() else ""
	var edits: RefCounted = main.editor.edits()
	ok("two tracks become one piece", id != "" and edits.entry(id) == {"files": ["media/calm.ogg", "media/tense.ogg"]})
	var sounds := func() -> Array: return main.find_children("*", "AudioStreamPlayer", true, false).filter(func(p: AudioStreamPlayer) -> bool: return p.playing)
	await press(w._say("queue.play"))
	ok("it can be heard here", await until(func() -> bool: return not sounds.call().is_empty(), 3.0))
	await picture("16-music")
	w.set_work("map")
	await wait(0.5)
	ok("and is silent once the sheet is left", sounds.call().is_empty())


func _view() -> void:
	w._start_walk()
	ok("the 3D view opens", await until(func() -> bool: return w.mode == "walking"))
	var eye: Camera3D = main.walk._eye
	var sees: Rect2 = Rect2(Vector2.ZERO, eye.get_viewport().get_visible_rect().size)
	ok("it begins where somebody of the mission stands", w.desk.ids("groups").any(func(id: String) -> bool:
		var there: Vector2 = w.desk.points_of(id)[0]
		return not eye.is_position_behind(Vector3(there.x, 0, there.y)) and sees.has_point(eye.unproject_position(Vector3(there.x, 0, there.y)))))
	_names_keep_apart(eye)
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
	var trees: Array = land.scenery._trees
	var tree: Vector2 = trees[trees.size() / 2][2]
	var stands := func() -> bool: return trees[trees.size() / 2][0].get_instance_transform(trees[trees.size() / 2][1]).basis.get_scale().x > 0.1
	ok("a tree stands in a wood", stands.call())
	edits.add("props", {"kind": "clearing", "outline": [[tree.x - 30, tree.y - 20], [tree.x + 30, tree.y - 20], [tree.x + 30, tree.y + 20], [tree.x - 30, tree.y + 20]]})
	ok("a clearing takes it away", await until(func() -> bool: return not stands.call()))
	# One of every thing in it.
	var kinds: Array = w.desk.map_data.kinds("props").filter(func(kind: String) -> bool: return kind != "clearing")
	edits.begin("things")
	for i in kinds.size():
		var at := [tree.x - 24 + i % 5 * 11, tree.y - 10 + i / 5 * 16]
		var entry := {"kind": kinds[i]}
		if w.desk.map_data.shape_of("props", entry) == "line":
			entry.points = [at, [at[0] + 8, at[1]]]
		else:
			entry.at = at
		edits.add("props", entry)
	edits.finish()
	ok("each of the %d kinds of things is built" % kinds.size(), await until(func() -> bool: return land._parts.keys().filter(func(id: String) -> bool: return id.begins_with("props.")).size() == kinds.size() + 1))
	eye.look(tree, 0, 75.0)
	await wait(1.0)
	await picture("8-clearing")
	edits.undo()
	edits.undo()
	ok("undo brings it back", await until(stands))
	edits.add("buildings", {"kind": "house", "at": [tree.x, tree.y], "size": [10, 8], "facing": 0})
	ok("a house put there does the same", await until(func() -> bool: return not stands.call()))
	edits.undo()
	ok("and undo again", await until(stands))
	edits.begin("things")
	edits.add("buildings", {"kind": "house", "at": [-300, 40], "size": [10, 8], "facing": 0, "yard": "garden"})
	edits.add("buildings", {"kind": "farm", "at": [-270, 40], "size": [12, 9], "facing": 0, "yard": "farmyard"})
	# Over the river, where it is.
	var river: PackedVector2Array = w.desk.map_data.points_of("country.rivers", edits.entry("country.rivers." + edits.scenario.map.country.rivers.keys()[0]))
	var bend := river[river.size() / 2]
	for kind in ["bridge", "causeway"]:
		var line: PackedVector2Array = w.desk.over_water(PackedVector2Array([bend + Vector2(0, 0 if kind == "bridge" else 30)]))
		edits.add("props", {"kind": kind, "points": Array(line).map(w.desk.map_data.to_data)})
	edits.finish()
	await wait(0.5)
	eye.look(Vector2(-285, 45), 150, 60.0)
	await wait(1.0)
	await picture("8-yards")
	eye.look(bend, 30, 80.0)
	await wait(1.0)
	await picture("8-bridges")
	ok("yards, a bridge and a causeway are built", ["buildings.house_1", "buildings.farm_1", "props.bridge_1", "props.causeway_1"].all(func(id: String) -> bool: return land._parts.has(id)))
	edits.undo()
	eye.look(tree, 0, 75.0)
	await wait(1.0)
	var before: int = land.scenery.get_instance_id()
	edits.change("country.towns.town_1", {"radius": 90})
	ok("land that changes is built again", await until(func() -> bool: return land.scenery.get_instance_id() != before) and land._parts.size() == 4)
	before = land.scenery.get_instance_id()
	edits.undo()
	var top: String = edits.add("country.hills", {"kind": "hill", "points": [[-140, 300], [-60, 330]], "width": 160, "height": 14, "top": 10})
	ok("a hill stands there at once", await until(func() -> bool: return land.ground_at(Vector2(-100, 315)) > 10.0))
	var met: Vector3 = land.ground_on_ray(Vector3(-100, 120, 415), Vector3(0, -120, -100).normalized())
	ok("and the mouse meets its slope", absf(met.y - land.ground_at(Vector2(met.x, met.z))) < 0.6 and met.y > 5.0)
	w.desk.choose([top])
	eye.look(Vector2(-100, 300), 20, 170.0)
	await wait(0.8)
	var row: String = w.desk.layer
	w.desk.take_layer("country.towns")
	ok("height lines are only there while hills are worked on", w.field_view._lines.mesh == null)
	w.desk.take_layer("country.hills")
	ok("then they lie on the slopes", await until(func() -> bool: return w.field_view._lines.mesh != null))
	w.desk.take_layer(row)
	w.desk.choose([top])
	await picture("8-raised")
	var arrows: Dictionary = w.hand._hill_handles()
	var up: Vector2 = w.field_view.get_global_transform() * arrows.high
	await pull(up, up - Vector2(0, 30))
	ok("pulled up by its arrow, it is higher", edits.entry(top).height == 24)
	ok("and the ground follows", await until(func() -> bool: return land.ground_at(Vector2(-100, 315)) > 18.0))
	await wait(0.5)
	await picture("8-raised-more")
	edits.undo()
	w.desk.choose([])
	edits.undo()
	# The same brush as on the flat map.
	w.desk.take_tool("country.hills", "hill")
	var was_high: float = w.desk.brush_value("height")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.ctrl_pressed = true
	wheel.position = main.get_viewport().get_visible_rect().size * 0.5
	wheel.global_position = wheel.position
	Input.parse_input_event(wheel)
	await wait(0.2)
	ok("Ctrl and the wheel make the brush higher in 3D", w.desk.brush_value("height") > was_high)
	await pull(wheel.position, wheel.position + Vector2(60, 40))
	var drawn: Array = edits.ids("country.hills")
	ok("and a pull raises a ridge", drawn.size() == 1)
	ok("which stands there at once", await until(func() -> bool: return land.ground_at(w.desk.map_data.middle_of("country.hills", edits.entry(drawn[0]))) > 5.0))
	await picture("8-brushed")
	w.desk.take_tool("", "")
	edits.undo()
	ok("undo makes it flat again", await until(func() -> bool: return land.ground_at(Vector2(-100, 315)) == 0.0))
	await wait(0.5)
	await until(func() -> bool: return land.scenery.get_instance_id() != before)
	await wait(1.0)
	# With the first entry of a layer the whole land is built again, which would forget these made-up houses.
	edits.add("changes", {"at": [200, 200], "gone": true})
	await wait(2.0)
	# Two houses, as if this map had been seen in the game.
	land.scenery._all_houses = [{"at": [10, 10], "size": [10, 8], "facing": 0, "kind": "house", "floors": 2}, {"at": [40, 10], "size": [10, 8], "facing": 0, "kind": "house"}]
	land.scenery.without([])
	edits.add("changes", {"at": [11, 9], "gone": true})
	ok("a house of the map that is taken away is gone here, too", await until(func() -> bool: return land.scenery.houses.size() == 1 and land.scenery.houses[0].at == [40, 10]))
	edits.undo()
	ok("and stands again", await until(func() -> bool: return land.scenery.houses.size() == 2))
	edits.undo()
	await wait(1.0)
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
	await _way_by_hand()
	await _from_above(edits, eye)
	if main.options.get("only") != "rest":
		await _side_by_side(edits, eye)
	eye = main.walk._eye          # it has been to the flat map and back
	w.set_work("map")
	await _works_by_hand(eye)
	main.editor.said.emit({"m": "back"})
	ok("and back to the map", await until(func() -> bool: return w.mode == "map" and not main.walk.is_open()))
	ok("with nothing left behind", not is_instance_valid(land.scenery))
	var done := [false]
	w.save(func() -> void: done[0] = true)
	await until(func() -> bool: return w.is_saved())
	var at: String = main.home.folder.path_join("mine/commander_riker/scenarios")
	ok("saving puts it into the game's list", DirAccess.dir_exists_absolute(at) and not DirAccess.get_files_at(at).is_empty())


# Shift and the right button lead a group from place to place, and T and G open their lists, all as on the flat map.
func _names_keep_apart(eye: Camera3D) -> void:
	var land: RefCounted = main.land
	var ahead: Vector3 = land.ground_on_ray(eye.global_position, -eye.global_basis.z)
	var at := Vector2(ahead.x, ahead.z)
	for i in 12:
		land._name("One of twelve %d" % i, at + Vector2(i % 4, i / 4) * 3.0, 5.0, i < 3)
	land.show_names(true)
	land._seen_from = Transform3D()
	land.part_names(eye)
	var made: Array = land._names.get_children().slice(-12)
	var shown: Array = made.filter(func(one: Label3D) -> bool: return one.visible).map(func(one: Label3D) -> float: return one.offset.y)
	ok("names in one place go below each other, and those without room stay away: %s" % [shown], made.slice(0, 3).all(func(one: Label3D) -> bool: return one.visible) and shown.size() < 12 and shown.size() > 2)
	for one in made:
		one.free()
	land._seen_from = Transform3D()


func _way_by_hand() -> void:
	var edits: RefCounted = main.editor.edits()
	var steps: int = edits._done.size()
	var first: Rect2 = w.field_view._signs.get("groups.patrol", Rect2())
	w.desk.choose(["groups.patrol"])
	for by in [Vector2(120, 60), Vector2(-90, 90)]:
		await right_click(w.field_view.get_global_transform() * (first.get_center() + by), true)
	var way: Array = w.quick.way_of("groups.patrol")
	ok("two places by Shift and the right button in 3D", way.size() == 2 and w.desk.chosen == ["groups.patrol"])
	await picture("9-way")
	await right_click(w.field_view.get_global_transform() * (first.get_center() + Vector2(150, 0)))
	ok("without Shift the menu asks", w._menu != null)
	await key(KEY_ESCAPE)
	await key(KEY_T)
	ok("T asks what happens to it", w.blank.is_open())
	await key(KEY_ESCAPE)
	await key(KEY_G)
	ok("and G what its goal is", w.blank.is_open())
	await key(KEY_ESCAPE)
	await key(KEY_K, true)
	ok("Ctrl+K has everything here, too", w.blank.is_open())
	await key(KEY_ESCAPE)
	var trigger: String = w.quick.chain_of("groups.patrol")
	w.desk.choose([trigger])
	await wait(0.3)
	ok("its trigger opens over the 3D view", w._mission_sheet.visible)
	await picture("9-trigger")
	await key(KEY_ESCAPE)
	ok("Esc leads to the list of triggers", w._mission_sheet.visible and w.desk.chosen.is_empty())
	await key(KEY_ESCAPE)
	ok("Esc leads back to the view, and not out of it", not w._mission_sheet.visible and w.mode == "walking")
	while edits._done.size() > steps:
		edits.undo()
	w.desk.choose([])
	w.desk.take_layer("groups")
	await wait(0.2)


## The flat map over the same land, and back.
func _from_above(edits: RefCounted, eye: Camera3D) -> void:
	var group: Vector2 = w.desk.map_data.point(edits.entry("groups.patrol").at)
	var tilt: int = eye.leans()
	await tab()
	await wait(0.4)
	ok("Tab leads to the map over the battlefield", w.flat and w.view.visible and not w.field_view.visible and eye.projection == Camera3D.PROJECTION_ORTHOGONAL)
	ok("at the same place", w.view.centre.distance_to(group) < 6.0)
	# What the map says has to be what the camera sees there.
	for p in [group, group + Vector2(-60, 25), group + Vector2(50, -30)]:
		var on: Vector2 = w.view.get_global_transform_with_canvas() * w.view.to_screen(p)
		ok("the ground lies where the map says", eye.unproject_position(Vector3(p.x, 0.0, p.y)).distance_to(on) < 1.0)
	await picture("9-above")
	var at: Vector2 = w.view.get_global_transform() * w.view.to_screen(group)
	await pull(at, at + Vector2(80, 30))
	ok("a group is pulled there", w.desk.map_data.point(edits.entry("groups.patrol").at).distance_to(group + Vector2(80, 30) / w.view.zoom) < 6.0 and w.desk.chosen == ["groups.patrol"])
	edits.undo()
	w.set_work("map")
	w.desk.take_layer("country.roads")
	w.view.fit(w.view.whole(), 0.0)
	await wait(0.4)
	await picture("9-above-whole")
	var trench: String = edits.add("works", {"kind": "trench", "points": [[-300, 80], [-260, 90]]})
	ok("what is built shows there, too", await until(func() -> bool: return main.land._parts.has(trench)))
	edits.undo()
	w.view.zoom = 4.0
	w.view.go_to(group + Vector2(30, 0))
	var spot := Vector2(800, 600)                 # on the screen, on the map with a low row of tools and with a high one
	var under: Vector2 = w.view.to_map(w.view.get_global_transform().affine_inverse() * spot)
	w.set_work("mission")
	await wait(0.2)
	# The row of tools has another height now, and the ground stayed where it was on the screen.
	var middle: Vector2 = w.view.to_map(w.view.size * 0.5)
	ok("the ground stays under a row of tools that grows", w.view.to_map(w.view.get_global_transform().affine_inverse() * spot).distance_to(under) < 1.0)
	await tab()
	await wait(0.4)
	ok("and back, still in the same place", not w.flat and w.field_view.visible and eye.projection == Camera3D.PROJECTION_PERSPECTIVE and eye.aim().distance_to(middle) < 4.0)
	ok("with the camera leaning as before", absi(eye.leans() - tilt) < 3)


## The flat map and the 3D view next to each other.
func _side_by_side(edits: RefCounted, eye: Camera3D) -> void:
	var steps: int = edits._done.size()
	var map: Control = w.view
	var field: Control = w.field_view
	w.set_work("mission")
	w.desk.take_layer("groups")
	w.desk.choose([])
	if w.flat:
		await tab()
	await wait(0.3)
	var look_at: Vector2 = eye.aim()
	await key(KEY_U)
	await wait(0.4)
	ok("U shows both side by side", w.beside and map.visible and field.visible and map.get_global_rect().end.x <= field.get_global_rect().position.x + 1.0)
	ok("the camera still looks at the same spot", eye.aim().distance_to(look_at) < 1.0)
	var there := func(p: Vector2) -> Vector2: return field.get_global_transform() * field.to_screen(p)
	var here := func(p: Vector2) -> Vector2: return map.get_global_transform() * map.to_screen(p)
	ok("and has it in the middle of its half", absf(there.call(look_at).x - field.get_global_rect().get_center().x) < 3.0)
	for by in [Vector2.ZERO, Vector2(12, 6), Vector2(-9, -20)]:
		ok("a spot in the 3D view is the spot that the mouse means", field.to_map(field.to_screen(look_at + by)).distance_to(look_at + by) < 0.1)
	ok("it is on the map, too", map.seen().has_point(look_at))
	# Pulled on the map, and pulled in 3D.
	var group: Vector2 = w.desk.map_data.point(edits.entry("groups.patrol").at)
	w.go_to(group)
	await wait(1.0)
	ok("a place in a list is shown in both", map.seen().has_point(group) and eye.aim().distance_to(group) < 3.0)
	await picture("9-beside")
	await pull(here.call(group), here.call(group) + Vector2(60, 24))
	var now: Vector2 = w.desk.map_data.point(edits.entry("groups.patrol").at)
	ok("a group is pulled on the map: %s to %s, %s" % [group, now, map.zoom], now.distance_to(group + Vector2(60, 24) / map.zoom) < 6.0 and not w.is_in_3d())
	await wait(0.2)
	var sign_: Rect2 = field._signs.get("groups.patrol", Rect2())
	ok("and its sign goes along in 3D", (sign_.get_center() + Vector2(0, field.UP)).distance_to(field.to_screen(now)) < 14.0)
	w.go_to(now)          # it may have left the narrow picture
	await wait(1.0)
	sign_ = field._signs.get("groups.patrol", Rect2())
	var from: Vector2 = field.get_global_transform() * sign_.get_center()
	await pull(from, from + Vector2(-70, 20))
	var then: Vector2 = w.desk.map_data.point(edits.entry("groups.patrol").at)
	ok("and pulled in 3D it moves on the map: %s to %s, %s" % [now, then, w.is_in_3d()], then.distance_to(now) > 1.0 and w.is_in_3d() and map._mission.is_visible_in_tree())
	# Over the border, and what is pulled stays in the hand.
	sign_ = field._signs.get("groups.patrol", Rect2())
	from = field.get_global_transform() * sign_.get_center()
	await pull(from, Vector2(map.get_global_rect().get_center().x, from.y))
	ok("a pull from 3D goes on over the map", w.desk.map_data.point(edits.entry("groups.patrol").at).distance_to(then) > 5.0 and w.hand.doing == "" and map.mouse_filter == Control.MOUSE_FILTER_STOP)
	# The two stay together.
	w._work_in(map)
	map.zoom = 6.0
	map.go_to(group + Vector2(150, 0))
	await wait(1.2)
	ok("the 3D view comes along with the map: %s, %s" % [map.centre, eye.aim()], map.seen().has_point(eye.aim()) and map.centre.distance_to(group + Vector2(150, 0)) < 1.0)
	w.said.emit({"m": "go", "at": [group.x, group.y], "as_high": true})
	await wait(1.2)
	ok("and the map with the 3D view: %s, %s" % [map.centre, eye.aim()], map.seen().has_point(eye.aim()) and eye.aim().distance_to(group) < 3.0)
	# A line begun on one side is finished on the other.
	map.zoom = 2.0
	map.go_to(group)
	w.set_work("map")
	w.desk.take_layer("works")
	w.desk.take_tool("works", "trench")
	await wait(0.4)
	var count: int = edits.ids("works").size()
	await click(here.call(group + Vector2(-20, 30)))
	ok("a line begins on the map", w.hand.draft.size() == 1)
	await picture("9-beside-line")
	await click(there.call(group + Vector2(10, 5)))
	ok("and goes on in 3D", w.hand.draft.size() == 2 and w.hand.view == field)
	await key(KEY_ENTER)
	var line: PackedVector2Array = w.desk.points_of(edits.ids("works")[-1]) if edits.ids("works").size() > count else PackedVector2Array()
	ok("as one trench: %s" % [line], line.size() == 2 and line[0].distance_to(group + Vector2(-20, 30)) < 4.0 and line[1].distance_to(group + Vector2(10, 5)) < 4.0)
	await wait(0.5)
	await picture("9-beside-trench")
	w.desk.take_tool("", "")
	# From above, and back to both.
	var middle: Vector2 = eye.aim()
	await tab()
	await wait(0.3)
	ok("Tab leads to the map from above alone", w.flat and not w.beside and eye.projection == Camera3D.PROJECTION_ORTHOGONAL and map.centre.distance_to(middle) < 4.0)
	await tab()
	await wait(0.4)
	ok("and back to both", w.beside and not w.flat and eye.aim().distance_to(middle) < 4.0 and map.seen().has_point(middle))
	# Without room there is only one, and both are back as soon as there is.
	w._share = 0.6
	w._share_out()
	await wait(0.2)
	ok("the border can be moved", absf(there.call(eye.aim()).x - field.get_global_rect().get_center().x) < 3.0)
	w._share = 0.5
	w._share_out()
	w._left.custom_minimum_size.x += 200
	await wait(0.4)
	ok("in a narrow window only the 3D view is there", not w.beside and field.visible and not map.visible and not w._beside_switch.visible and w.is_in_3d() and eye.projection == Camera3D.PROJECTION_PERSPECTIVE)
	w._left.custom_minimum_size.x -= 200
	await wait(0.4)
	ok("and with room both are back", w.beside and map.visible)
	await key(KEY_U)
	await wait(0.2)
	ok("U leads back to one", not w.beside and not map.visible and w.hand.view == field and eye.projection == Camera3D.PROJECTION_PERSPECTIVE)
	# From the flat map alone, U leads to both.
	w.set_work("mission")
	w.desk.take_layer("groups")
	await wait(1.0)
	w._walk_or_back()
	await until(func() -> bool: return w.mode == "map")
	await wait(0.3)
	ok("the flat map alone has the whole width again", map.visible and not field.visible and map.size.x == map.get_parent().size.x and w.hand.view == map)
	map.fit(map.whole(), 24.0)
	await key(KEY_U)
	ok("from there U leads to both", await until(func() -> bool: return w.beside) and map.visible and field.visible)
	ok("who saw all of the map still does, in half the room", map.seen(4.0).encloses(map.whole()))
	eye = main.walk._eye
	await wait(0.5)
	group = w.desk.map_data.point(edits.entry("groups.patrol").at)
	w.go_to(group)
	await wait(1.0)
	await pull(here.call(group), here.call(group) + Vector2(60, 24))
	ok("where everything works as before", w.desk.map_data.point(edits.entry("groups.patrol").at) != group and not w.is_in_3d() and field.camera == eye)
	await key(KEY_U)
	while edits._done.size() > steps:
		edits.undo()
	w.set_work("mission")
	w.desk.take_layer("groups")
	w.desk.choose([])
	await wait(0.2)


func click(at: Vector2) -> void:
	for i in 3:
		var e: InputEventMouse = InputEventMouseMotion.new() if i == 0 else InputEventMouseButton.new()
		e.position = main.get_viewport().get_final_transform() * at
		e.global_position = e.position
		if e is InputEventMouseButton:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = i == 1
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await wait(0.2)


func tab() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.physical_keycode = KEY_TAB
		event.pressed = down
		Input.parse_input_event(event)
		await wait(0.05)


# What stands on the land, with the same hand: a house is pulled by its wall, and a trench drawn.
func _works_by_hand(eye: Camera3D) -> void:
	var edits: RefCounted = main.editor.edits()
	var steps: int = edits._done.size()
	var at := Vector2(-250, 60)
	var barn: String = edits.add("buildings", {"kind": "barn", "at": [at.x, at.y], "size": [12, 7.5], "facing": 0})
	var trench: String = edits.add("works", {"kind": "trench", "points": [[at.x - 30, at.y + 20], [at.x, at.y + 26], [at.x + 25, at.y + 18]], "side": "west"})
	eye.look(at + Vector2(0, 8), 20, 60.0, -28.0)
	await wait(0.6)
	var wall: Vector2 = eye.unproject_position(Vector3(at.x, 3.5, at.y + 3.7))
	main.get_viewport().warp_mouse(wall)
	w.desk.choose([barn])
	await wait(0.3)
	await picture("9-house")
	await pull(wall, wall + Vector2(90, 0))
	ok("a house is moved by its wall: %s" % [edits.entry(barn).at], w.desk.map_data.point(edits.entry(barn).at).distance_to(at) > 3.0 and w.desk.chosen == [barn])
	w.desk.choose([trench])
	await wait(0.2)
	await picture("9-trench")
	w.desk.take_tool("buildings", "church")
	await wait(0.3)
	await picture("9-placing")
	w.desk.take_tool("", "")
	while edits._done.size() > steps:
		edits.undo()


func _new_land() -> void:
	w.work_on(w.files.fresh("New land"), false)
	ok("a new mission asks for a map", await until(func() -> bool: return w._picker != null and w._picker._settings.get_child_count() > 5))
	w._picker.roll()
	ok("land is made", await until(func() -> bool: return not w._picker._use.disabled))
	await picture("9-pick")
	w._picker._take()
	await wait(0.3)
	var map: Dictionary = main.editor.edits().scenario.map
	ok("and is in the mission as drawn land", map.country.size() == main.editor.map_data().COUNTRY.size() and w._picker == null)
	ok("which our own checks like", w.found.all(func(f: Dictionary) -> bool: return f.level != "error"))
	w.undo()
	ok("undo takes all of it back", not main.editor.edits().scenario.map.has("country"))
	main.editor.edits().redo()
	w._changed([])
	w.set_work("map")
	await picture("10-new")


# The narrowest and the widest map: made, looked at from everywhere, and one changed into the other.
func _sizes() -> void:
	var land: RefCounted = main.land
	var data: RefCounted = main.editor.map_data()
	for across in [800, 4000]:
		var name := "%d m" % across
		w.work_on(w.files.fresh(name), false)
		await until(func() -> bool: return w._picker != null and w._picker._settings.get_child_count() > 5)
		w._picker._choose(across, "size")
		var began := Time.get_ticks_msec()
		w._picker.roll()
		ok(name + ": land is made", await until(func() -> bool: return not w._picker._use.disabled and w._picker.seen[w._picker.at].survey.get("across") == across, 40.0))
		print("        made after %d ms" % (Time.get_ticks_msec() - began))
		await picture("20-pick-%d" % across)
		w._picker._take()
		await wait(1.0)
		var map: Dictionary = main.editor.edits().scenario.map
		var half: float = data.half_of(map)
		ok(name + ": it is in the mission", map.get("across") == across and absf(half * 2.0 - across) < 8.0)
		ok(name + ": which our own checks like", w.found.all(func(f: Dictionary) -> bool: return f.level != "error"))
		w.set_work("map")
		await picture("21-map-%d" % across)
		began = Time.get_ticks_msec()
		w._start_walk()
		ok(name + ": the 3D view opens", await until(func() -> bool: return w.mode == "walking", 60.0))
		print("        3D after %d ms, %d trees" % [Time.get_ticks_msec() - began, land.scenery._trees.size()])
		var eye: Camera3D = main.walk._eye
		ok(name + ": it is as large as the map", land.scenery.half == half and eye.half == half)
		var bare: Array = map.country.woods.values().filter(func(wood: Dictionary) -> bool:
			var box: Rect2 = data.bounds_of("country.woods", wood).intersection(Rect2(-half, -half, half * 2.0, half * 2.0))
			return box.get_area() > 6000.0 and land.scenery._trees_in(box).is_empty())
		ok(name + ": trees stand in every wood (%d of %d are bare)" % [bare.size(), map.country.woods.size()], bare.is_empty())
		eye.look(Vector2.ZERO, 0, 200.0)
		await wait(1.0)
		await picture("22-view-%d" % across)
		eye.look(Vector2(half - 60.0, half - 60.0), 315, 300.0)
		await wait(1.0)
		await picture("23-corner-%d" % across)
		eye.look(Vector2.ZERO, 0, 9000.0, -89.0)
		await wait(1.0)
		print("        highest ", eye.position)
		await picture("24-above-%d" % across)
		main.editor.said.emit({"m": "back"})
		ok(name + ": and back to the map", await until(func() -> bool: return w.mode == "map" and not main.walk.is_open()))


	# One mission, first as wide as can be and then as narrow as can be.
	w.work_on(w.files.fresh("Resized"), false)
	await until(func() -> bool: return w._picker != null and w._picker._settings.get_child_count() > 5)
	w._picker.roll()
	await until(func() -> bool: return not w._picker._use.disabled)
	w._picker._take()
	await wait(0.5)
	var edits: RefCounted = main.editor.edits()
	var towns: int = edits.scenario.map.country.towns.size()
	w.resize.put(4000, true)
	await wait(1.5)
	ok("a map is made as wide as can be, with more land", edits.scenario.map.across == 4000 and edits.scenario.map.country.towns.size() > towns)
	ok("and is shown that wide", w.desk.survey.get("across") == 4000 and w.view.whole().size.x > 3980.0)
	ok("no name of a field stands in the list of problems", w.find_children("*", "Label", true, false).all(func(l: Label) -> bool: return not l.text.contains("map.across")))
	await picture("25-wider")
	w._start_walk()
	await until(func() -> bool: return w.mode == "walking")
	ok("in 3D, too", land.scenery.half > 1990.0)
	w.undo()
	ok("and there undo makes it small again", await until(func() -> bool: return land.scenery.half < 1000.0))
	ok("the camera, too", main.walk._eye.half == land.scenery.half)
	main.editor.said.emit({"m": "back"})
	await until(func() -> bool: return w.mode == "map")
	w.resize.put(800, true)
	await wait(1.0)
	ok("made as narrow as can be, it says what lies outside", w._toast_text.text != "")
	await picture("26-narrower")
	# A map from the game, full to the edge: as many houses as 25 towns can have.
	var full: Dictionary = main.stand_in.own_land.make({"size": 4000, "season": "A", "dusk": 0, "towns": 2, "rivers": 1, "hills": 1, "woods": 2}, 5)
	full.erase("own")
	full.houses = []
	for x in 100:
		for y in 70:
			full.houses.append({"at": [x * 38.0 - 1900.0, y * 54.0 - 1890.0], "size": [10, 8], "facing": 0, "kind": "house", "floors": 2})
	full.code = "A3-FULL-1"
	main.stand_in.atlas.keep({"code": "A3-FULL-1", "across": 4000, "country": full.country}, full)
	edits.set_part(["map"], {"code": "A3-FULL-1", "across": 4000, "country": full.country})
	w._changed([])
	w.ask_survey()
	ok("a full map from the game is taken whole", await until(func() -> bool: return w.desk.survey.get("houses", []).size() == 7000))
	var began_at := Time.get_ticks_msec()
	w._start_walk()
	ok("and stands in 3D", await until(func() -> bool: return w.mode == "walking") and land.scenery.houses.size() == 7000)
	print("        3D after %d ms" % (Time.get_ticks_msec() - began_at))
	main.walk._eye.look(Vector2.ZERO, 0, 400.0)
	await wait(1.0)
	await picture("27-full")
	main.editor.said.emit({"m": "back"})
	await until(func() -> bool: return w.mode == "map")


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


# --- The pictures of the page "How to"

# A file that is damaged or half done. What can't be shown is left out, and the rest stands there.
func _damaged() -> void:
	w.open_file("res://example", w.files.in_folders(["res://example"])[0].name, true)
	w._close_over()
	var edits: RefCounted = main.editor.edits()
	var good: int = edits.scenario.map.country.roads.size()
	for part in ["roads", "lakes", "hills", "towns", "woods", "plateaus"]:
		var all: Dictionary = edits.scenario.map.country.get(part, {}).duplicate(true)
		var junk := [null, "x", {}, {"points": [[null, 3]], "outline": "x", "at": 5}]
		for i in junk.size():
			all["junk_%d" % i] = junk[i]
		edits.set_part(["map", "country", part], all)
	edits.set_part(["map", "buildings"], {"odd": {"kind": {}, "at": [60, 60], "size": [12, 9], "floors": [], "damage": "x"}})
	edits.set_part(["map", "works"], {"odd": {"kind": "mines", "points": [[90, 90], [120, 90]], "rows": {}}})
	edits.set_part(["map", "props"], {"odd": {"kind": "car", "at": [80, 80], "burnt": {}, "tall": []}})
	w._start_walk()
	ok("a damaged mission can be seen in 3D", await until(func() -> bool: return w.mode == "walking"))
	await wait(0.5)
	ok("with the roads that are sound", main.stand_in.survey_of(edits.scenario.map).country.roads.size() == good and is_instance_valid(main.land.scenery))
	w.said.emit({"m": "back"})
	await until(func() -> bool: return w.mode == "map")


func _how_to() -> void:
	w._drop_sheet()
	main.get_window().mode = Window.MODE_WINDOWED
	main.get_window().size = Vector2i(1280, 720)
	await wait(0.3)
	w.show_start()
	await wait(1.5)                     # the small maps are drawn one by one
	await _shot("1-open", _button("Commander Riker"))
	w.open_file("res://example", "commander_riker", true)
	await until(func() -> bool: return not w.desk.survey.is_empty())
	w.set_work("mission")
	w.desk.take_tool("groups", "rifles")
	await wait(0.2)
	var at: Vector2 = w.view.get_global_transform() * w.view.to_screen(Vector2(-480, 140))
	var had: int = main.editor.edits().ids("groups").size()
	await pull(at, at)
	if main.editor.edits().ids("groups").size() != had + 1:
		catcher.errors.append("no squad in the picture")
	await _shot("2-units", Rect2(at - Vector2(34, 30), Vector2(68, 74)), _button(w._say("tool.groups.rifles")))
	w.desk.choose([])
	w.new_entry("triggers")
	await until(func() -> bool: return w.blank.is_open(), 2.0)       # its list of conditions opens by itself
	w.blank.close()
	var id: String = w._mission_sheet.id
	main.editor.edits().change(id, {"name": "Corrin is ours", "when": {"holds": "corrin", "side": "west"}, "do": [{"talk": main.editor.edits().scenario.talks.keys()[0]}, {"wait": "0:05"}]})
	await wait(0.3)
	w._mission_sheet.id = id
	await _shot("3-trigger", w._mission_sheet.now().get_global_rect().grow_side(SIDE_RIGHT, -w._mission_sheet.now().size.x * 0.4).grow_side(SIDE_BOTTOM, -w._mission_sheet.now().size.y * 0.5))
	main.editor.edits().change(id, {"when": null})
	w.desk.choose([])                   # while a new trigger is being written, nothing in it counts as a problem
	await wait(0.3)
	w.desk.choose([id])
	if not await until(func() -> bool: return not w.found.is_empty(), 5.0):
		catcher.errors.append("no problem in the picture")
	await wait(0.4)
	w.blank.close()
	await _shot("4-check", w._problem_box.get_global_rect())
	main.editor.edits().undo()
	await wait(0.8)
	w.set_work("mission")
	w.desk.take_layer("groups")
	w.save()
	await wait(0.3)
	await _shot("5-save", _button(w._say("top.save")))
	w.play_it()
	await wait(0.3)
	await _shot("6-play", Rect2())
	w._drop_sheet()
	w.link.turn_on()
	w._helper_panel.box.visible = true
	w._helper_panel.fill()
	await wait(0.4)
	await _shot("7-claude", w._helper.get_global_rect())
	w._helper_panel.box.visible = false
	w.link.turn_off()
	w._start_walk()
	await until(func() -> bool: return w.mode == "walking")
	w.set_work("map")
	var edits: RefCounted = main.editor.edits()
	edits.add("country.hills", {"kind": "hill", "points": [[-370, 110], [-340, 100]], "width": 110, "height": 14, "top": 10})
	edits.add("country.lakes", {"kind": "lake", "points": [[-500, 60]], "width": 70})
	w.desk.take_tool("buildings", "house")
	await wait(0.2)
	await press(w._say("many.street"))
	w.desk.add_many(PackedVector2Array([Vector2(-460, -40), Vector2(-350, -50)]))
	w.desk.choose([])
	await wait(1.5)
	main.walk._eye.look(Vector2(-415, 45), 0, 240.0, -38.0)
	await _shot("8-land", w._side_box.get_global_rect(), _button(w._say("top.back")))
	w._walk_or_back()
	await until(func() -> bool: return w.mode == "map")
	w.desk.take_tool("", "")
	w.set_work("mission")
	w.desk.take_layer("music")
	await wait(0.5)
	await _shot("9-sounds", _button(w._say("layer.music")))


func _button(text: String) -> Rect2:
	for b in w.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and (b.text == text or b.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == text)):
			return b.get_global_rect()
	return Rect2()


## A picture with rings around what the text beside it is about.
func _shot(name: String, first: Rect2, second := Rect2()) -> void:
	var over := CanvasLayer.new()
	over.layer = 120
	var rings := Control.new()
	rings.draw.connect(func() -> void:
		for r: Rect2 in [first, second]:
			if r.has_area():
				rings.draw_rect(r.grow(5), Color("ffb347"), false, 4.0, true))
	over.add_child(rings)
	main.add_child(over)
	w._toast_left = 0.01
	await wait(0.4)
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.85)
	over.queue_free()
