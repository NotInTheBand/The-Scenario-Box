extends RefCounted
## The briefing as players will see it, right from the editor: the game's own screen for it with what is open now, saved or
## not. It is only read, so nothing begins from there and nothing is changed.

var window
## Loads a script by its path, like everywhere in the Box.
var load_part: Callable
var _page: CanvasLayer


func is_open() -> bool:
	return is_instance_valid(_page)


## `near` is where a list of roles comes up if there are several, because each role may lead other troops.
func open(near: Rect2) -> void:
	window.finish_writing()
	if window.mission.briefing().is_empty():
		return window.toast(window._say("briefing.none"))
	var seats: Array = window.mission.ids("seats")
	if seats.size() < 2:
		return show_to(seats[0].get_slice(".", 1) if not seats.is_empty() else "")
	window.blank.ask(near, "seat", null, show_to)


func show_to(seat: String) -> void:
	close()
	var files: RefCounted = window.files
	var reader: RefCounted = files.to_play(window.desk.edits.scenario).reader if files.wrong_shape(window.desk.edits.scenario) == "" else null
	var name: String = files.check_name()
	var parts := {}
	for one in ["screens/screens.gd", "screens/briefing.gd", "screens/plan.gd", "screens/portrait.gd", "format/library.gd"]:
		parts[one] = load_part.call(one)
	if reader == null or not reader.scenarios.has(name) or parts.values().has(null):
		return window.toast(window._say("briefing.cannot_show"))
	var data: Dictionary = reader.for_play(name)
	var units := {}
	for kind in window.mission.words.get("units", {}):
		units[kind] = window.mission.unit_name(kind)
	var screens: Node = parts["screens/screens.gd"].new()
	screens._scripts = parts["screens/screens.gd"].Parts.new()
	screens._scripts.load_script = func(file: String) -> Variant: return load_part.call("screens/" + file)
	# The editor draws its whole window larger. Players get larger letters instead, so this one does, too.
	screens.look = window.look.twin()
	window.look.share(screens.look)
	screens.look.big = window.look.larger
	screens.look.larger = 1.0
	screens.heard = window.heard
	screens.sound = window.sound
	if window.heard.trouble() != "":
		screens.know_radio({"trouble": window.heard.trouble()})
	screens.land = _land
	_page = screens.briefing_to_read({"pack": reader.folder, "scenario": name, "data": data, "people": data.get("people", {}), "seat": seat, "words": reader.words, "units": units,
		"picture": func(file: Variant) -> Variant: return window.look.face(files.media_reader, files.pack_reader(), file),
		"sound": func(file: Variant) -> Variant: return window.heard.of(files.media_reader).sound(files.pack_reader(), file),
		"plan": parts["format/library.gd"].plan_of(name, data, seat, reader.words)})
	screens.free()
	_page.keys_say = "briefing.keys_editor"
	_page.left.connect(close)
	window.sound.line_over.connect(_page.go_on)
	window.add_child(_page)
	_page.layer = window.layer + 5


func close() -> void:
	if is_open():
		window.sound.let_go()
		_page.queue_free()
	_page = null


# As in the game, where `_land_below` in main.gd makes it.
func _land() -> Control:
	var made: Control = window._little_map({}, false)
	made.says_unknown = false
	made.position = Vector2.ZERO
	made.size = Vector2.ZERO
	made.symbols = window.scripts.symbols.new()          # the editor's own go with the look chosen there
	made.symbols.map_data = made.map_data
	made.symbols.shapes = window.look.shapes
	# The game keeps a copy of a map once it has made it, and the editor has seen this one.
	var survey: Dictionary = window.desk.survey
	made.find = func(_map: Dictionary) -> Dictionary: return survey
	return made
