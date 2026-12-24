extends RefCounted
## Looks whether the program works on this PC, without anybody at the mouse:
##   "Scenario Box World Editor.exe" -- --check=<folder> --home=<folder> --own=<folder> [--stay=<seconds>]
## It opens the example, shows it in 3D, saves it, opens the file again and compares. What came out is in result.json in
## the folder of --check, with pictures. With --stay the window then waits that long with Claude turned on, so that a
## program can try the letterbox. --home and --own keep it away from everybody's missions.

const PATIENCE := 40.0

var main: Node
var w: CanvasLayer
var out := ""
var found := {}


func run(the_main: Node, folder: String) -> void:
	main = the_main
	out = folder
	DirAccess.make_dir_recursive_absolute(out)
	if not main.options.has("home") or not main.options.has("own"):
		_note("needs --home and --own", false)
		return _end()
	w = main.editor.window
	_note("window opened after ms", Time.get_ticks_msec())
	_note("system", "%s %s" % [OS.get_name(), OS.get_version()])
	_note("graphics", "%s, %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])
	_note("window size", str(main.get_window().size))
	_note("game folder found", main.home.game != "")
	await _picture("1-start")
	w.open_file("res://example", "commander_riker", true)
	_note("example opened", await _until(func() -> bool: return not w.desk.survey.is_empty()))
	w.set_work("mission")
	await _picture("2-mission")
	w._walk_or_back()
	_note("3D view opened", await _until(func() -> bool: return w.mode == "walking"))
	await _picture("3-in-3d")
	w._walk_or_back()
	await _until(func() -> bool: return w.mode == "map")
	var edits: RefCounted = main.editor.edits()
	var id: String = edits.add("groups", {"side": "west", "units": ["rifles:8"], "at": [-250, 60]})
	_note("squad placed", id != "")
	var before := _plain(edits.scenario)
	w.save()
	_note("saved", w.is_saved())
	w.open_file(w.files.folder, w.files.name)
	_note("opened again from the file", main.editor.edits() != edits)
	_note("nothing lost on the way", _plain(main.editor.edits().scenario) == before)
	_note("no mistakes in it", w.files.to_play(main.editor.edits().scenario).wrong.is_empty())
	_note("file", w.files.folder)
	var stay := float(main.options.get("stay", "0"))
	if stay > 0.0:
		_note("Claude turned on", w.link.turn_on())
		_write(false)
		await main.get_tree().create_timer(stay).timeout
		_note("changes made by Claude", w.link.tools.made.size())
		await _picture("4-with-claude")
	_end()


func _note(what: String, value: Variant) -> void:
	found[what] = value


# The same mission in the same letters, wherever numbers and orders come from.
func _plain(scenario: Dictionary) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(scenario)), "", true)


func _until(good: Callable) -> bool:
	var end := Time.get_ticks_msec() + PATIENCE * 1000.0
	while not good.call() and Time.get_ticks_msec() < end:
		await main.get_tree().process_frame
	return good.call()


func _picture(name: String) -> void:
	await main.get_tree().create_timer(1.0).timeout
	if DisplayServer.window_can_draw():
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))


func _write(done: bool) -> bool:
	var good: bool = not found.values().any(func(v: Variant) -> bool: return v is bool and not v)
	var file := FileAccess.open(out.path_join("result.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"done": done, "good": good, "found": found}, "\t", false))
		file.close()
	return good


func _end() -> void:
	main.get_tree().quit(0 if _write(true) else 1)
