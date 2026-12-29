extends Node
## The door to the editor. Others call `open`, `hear` and `close`, and listen to `said` and `closed`.
## The messages are described in docs/map.md.

signal said(message: Dictionary)
signal closed

const FILES := ["parts", "symbols", "map_view", "hills", "view_3d", "plan", "land_look", "overview", "little_map", "hand", "eyes", "desk", "map_houses", "files", "details", "window",
	"mission", "mission_details", "blank", "trigger_sheet", "sheets", "first_steps", "begin", "guided", "dry_view", "dry_tests",
	"quick", "missions", "advice", "leads", "listen", "by_keys", "aim", "icons"]
const OTHERS := ["format/map_data.gd", "edit/edits.gd", "edit/mentions.gd", "format/map_check.gd", "format/pieces.gd", "format/writer.gd", "format/reader.gd", "format/checker.gd",
	"story/engine.gd", "edit/ground.gd", "edit/sight.gd", "edit/street.gd", "edit/rolling.gd", "edit/detour.gd", "edit/ways.gd", "edit/good_for.gd", "edit/by_road.gd", "assistant/link.gd", "assistant/marks.gd", "assistant/panel.gd", "story/tell.gd", "story/links.gd", "screens/heard.gd", "screens/sound.gd", "screens/talk.gd", "format/media.gd"]
## What nobody needs in the first moment. It is loaded once the window is there, one file in a picture, or at once by whoever asks
## `window.late` for it first. So whatever is in here may not be used while the window is being built, or opening takes longer.
const LATE := ["trigger_lines", "trigger_nodes", "trigger_script", "role_sheet", "briefing_sheet", "difficulty_sheet", "limits_sheet", "unit_sheet", "media", "voices", "clips_in", "media_music", "media_radio", "media_around", "media_files", "campaign_sheet", "handbook", "share", "seen_by_players", "ready", "carry", "anything", "with_it", "place_here", "dry_sound", "same_for", "trigger_all", "last_try", "lesson", "mend", "picker", "resize", "talking",
	"dry_above", "story/dry_run.gd", "story/from_above.gd", "gods_eye/limits.gd", "story/play_through.gd", "story/review.gd", "edit/fit.gd", "edit/ready_limits.gd", "edit/own_land.gd", "edit/take_in.gd", "edit/clips.gd", "edit/lines.gd", "edit/which_clip.gd", "format/cut.gd", "assistant/tools.gd", "screens/portrait.gd", "screens/noises.gd", "screens/around.gd", "screens/effects.gd", "screens/music.gd", "screens/music_queue.gd", "screens/chime.gd", "screens/steer.gd", "format/script.gd"]

var look: RefCounted
## Hands out everything that plays something, see screens/heard.gd. Set it before `open` to share it.
var heard: RefCounted
var window: CanvasLayer
## Folders of packs that can be opened as a copy.
var examples := []
## The folder of the mod, for the files that aren't scripts.
var home := ""
## Says where something of others lies over the window, as a Rect2.
var in_the_way := Callable()
## Other places for the maker's files, for tests.
var folders := {}
var map_look := "game"            # how the land looks at first, see land_look.gd
var wants_beside := false         # the flat map and the 3D view side by side, where there is room
## Finds and reads pictures of battlefields: photos.gd. Without it there is only what is drawn.
## True in the World Editor: a map that has no copy on this PC was made there, so there is no other land to go back to.
var makes_land := false
var photos: RefCounted

var _load: Callable
var _scripts := {}
var _words_list := {}
var _map_data: RefCounted
var _is_loaded := false


## `load_part` gets a path such as "format/map_data.gd" and returns the script. The rest waits for `load_all`.
func setup(load_part: Callable, the_look: RefCounted, words_list: Dictionary) -> bool:
	_load = load_part
	look = the_look
	_words_list = words_list
	var map_data_script: Variant = load_part.call("format/map_data.gd")
	if not map_data_script is GDScript:
		return false
	_map_data = map_data_script.new()
	_map_data.setup(words_list)
	_map_data.relief = load_part.call("format/relief.gd")
	_map_data.fords = load_part.call("format/fords.gd")
	return true


## The editor is a third of the mod, so it is loaded when somebody first opens it and not at every start of the game.
## False if a file is missing or broken.
func load_all() -> bool:
	if _is_loaded:
		return true
	while load_next():
		pass
	_is_loaded = _scripts.values().all(func(s: Variant) -> bool: return s is GDScript)
	return _is_loaded


## Loads one more of the parts that the editor needs when it opens. False if all are there.
func load_next() -> bool:
	for file in FILES + OTHERS if not _is_loaded and _load.is_valid() else []:
		if not _scripts.has(file):
			_scripts[file] = _load.call(file if file.contains("/") else "screens/editor/%s.gd" % file)
			return true
	return false


## A part from `LATE`. Null if its file is missing or broken.
func _late(file: String) -> GDScript:
	if not _scripts.get(file) is GDScript:
		_scripts[file] = _load.call(file if file.contains("/") else "screens/editor/%s.gd" % file)
	return _scripts[file]


func is_open() -> bool:
	return window != null


## What the walk view needs for the mission side: view_3d.gd, which works with the window's own hand.
func stage() -> Control:
	return window.field_view if window != null else null


## The scenario being worked on, shared with the walk view. Null when nothing is open.
func edits() -> RefCounted:
	return window.desk.edits if window != null else null


func map_data() -> RefCounted:
	return _map_data


# The word list as the maker reads it. Checks, the script and an assistant go on with the English one.
func _in_their_language() -> Dictionary:
	return look.language.over(_words_list) if look.language != null else _words_list


## Does nothing if a file is missing: ask `load_all` first to tell the player.
func open() -> void:
	if window != null or not load_all():
		return
	var parts = _scripts.parts.new()
	parts.look = look
	parts.icons = _scripts.icons.new()
	parts.icons.look = look
	_scripts.parts.Sign.icons = parts.icons
	var symbols = _scripts.symbols.new()
	symbols.map_data = _map_data
	symbols.look = look
	symbols.shapes = look.shapes
	var writer = _scripts["format/writer.gd"].new()
	var pieces = _scripts["format/pieces.gd"].new()
	var checker = _scripts["format/map_check.gd"].new()
	checker.setup(_map_data)
	var reader = _scripts["format/reader.gd"].new()
	reader.words_list = _words_list
	pieces.setup(reader, checker, writer)
	var files = _scripts.files.new()
	files.load_part = _load
	files.home = home
	files.words_list = _words_list
	files.writer = writer
	files.mine = folders.get("mine", files.mine)
	files.kept = folders.get("kept", files.kept)
	var tell = _scripts["story/tell.gd"].new()
	var list := _in_their_language()
	tell.setup(list)
	var links = _scripts["story/links.gd"].new()
	links.setup(_words_list, tell)
	var mission = _scripts.mission.new()
	mission.look = look
	mission.words = list
	mission.tell = tell
	mission.map_data = _map_data
	tell.names = mission.shown
	var desk = _scripts.desk.new()
	desk.mission = mission
	desk.look = look
	desk.symbols = symbols
	desk.map_data = _map_data
	desk.pieces = pieces
	desk.houses = _scripts.map_houses.new()
	desk.houses.desk = desk
	desk.rolling = _scripts["edit/rolling.gd"].new()
	desk.rolling.map_data = _map_data
	desk.by_road = _scripts["edit/by_road.gd"].new()
	desk.by_road.map_data = _map_data
	desk.good_for = _scripts["edit/good_for.gd"].new()
	desk.good_for.map_data = _map_data
	desk.detour = _scripts["edit/detour.gd"].new()
	desk.detour.map_data = _map_data
	desk.ways = _scripts["edit/ways.gd"].new()
	desk.ways.map_data = _map_data
	desk.street = _scripts["edit/street.gd"].new()
	desk.street.map_data = _map_data
	desk.street.check = _scripts["format/map_check.gd"].new()
	desk.street.check.setup(_map_data)
	var mentions = _scripts["edit/mentions.gd"].new()
	mentions.setup(_words_list, _map_data)
	desk.make_edits = func(scenario: Dictionary) -> RefCounted:
		var made = _scripts["edit/edits.gd"].new()
		made.setup(_map_data, scenario)
		made.mentions = mentions
		return made
	window = _scripts.window.new()
	window.look = look
	window.ground = _scripts.land_look.new()
	window.ground.symbols = symbols
	window.ground.now = map_look
	if photos != null:
		window.ground.find = photos.find
		window.ground.read = photos.read
		window.find_survey = photos.atlas.find
		window.makes_land = makes_land
	window.wants_beside = wants_beside
	window.parts = parts
	window.symbols = symbols
	window.desk = desk
	window.files = files
	window.checker = checker
	window.mission = mission
	window.tell = tell
	window.links = links
	window.late = _late
	window.wanted_late = LATE.filter(func(file: String) -> bool: return not _scripts.has(file))
	window.load_part = _load
	window.blank = _scripts.blank.new()
	window.blank.window = window
	window.scripts = _scripts
	if heard == null:
		heard = _scripts["screens/heard.gd"].new()
		heard.by_radio = false           # the World Editor, or a try: there is no radio there
		heard.load_part = func(file: String) -> GDScript: return _late(file)
	window.heard = heard
	window.sound = heard.sound()
	window.add_child(window.sound)
	window.listen = _scripts.listen.new()
	window.listen.window = window
	window.add_child(window.listen)
	# Nothing of ours stays among the game's channels longer than it is heard.
	window.sound.line_over.connect(window.sound.let_go)
	window.examples = examples
	window.home = home
	window.in_the_way = in_the_way
	window.pieces_folder = folders.get("pieces", window.pieces_folder)
	window.said.connect(func(message: Dictionary) -> void: said.emit(message))
	var link = _scripts["assistant/link.gd"].new()
	link.home = home
	link.folder = folders.get("assistant", link.folder)
	window.link = link
	window.make_link = func() -> void: link.setup(window, _words_list, _load)
	window.closed.connect(func() -> void:
		close()
		closed.emit())
	add_child(window)


## One line for the maker, at the foot of the window.
func tell(text: String) -> void:
	if window != null and window.visible:
		window.toast(text, 6.0)


## This scenario, as if it had been pressed on the editor's first page. With `copy` it stays as it is, and a new one is opened.
func open_file(folder: String, scenario: String, copy: bool) -> void:
	if window != null:
		window.open_file(folder, scenario, copy)


## A battle is tried. The window stays as it is behind it, and hears and shows nothing until `come_back`.
func step_aside() -> void:
	if window != null:
		window.listen.stop()
		window.sound.let_go()
		window._mission_sheet.hush()
		window.visible = false
		window.process_mode = Node.PROCESS_MODE_DISABLED


func come_back() -> void:
	if window != null:
		window.process_mode = Node.PROCESS_MODE_ALWAYS
		window.visible = true


func hear(message: Dictionary) -> void:
	if window != null:
		window.hear(message)


## What isn't saved is kept beside the file, so closing the game costs nothing.
func close() -> void:
	if window == null:
		return
	window.put_away()
	window.queue_free()
	window = null
	_scripts.parts.Sign.icons = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _scripts.has("parts"):
		_scripts.parts.Sign.icons = null           # it is kept by the script itself, and holds on to all fonts and pictures
	if window == null:
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		window.put_away()
	elif what == NOTIFICATION_EXIT_TREE and not window.is_saved():
		window.keep()
