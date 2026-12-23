extends Node
## DefiladeSE starts this. It loads the parts of the mod and passes messages between them, nothing more.
## What the parts say to each other is in docs/messages.md of the repository.

const MINE := "user://scenario_box/mine"      # what the player builds
const KEY := KEY_F7        # opens the page when the button can't be put into the menu

var api
var screens: Node
var battle: Node
var walk: Node             # the walk view of the map editor
var menu: Node
var editor: Node           # the map editor's window
var library: RefCounted
var store: RefCounted      # what came from other players
var words_list := {}

var _parts := {}
var _playing := {}         # the entry that is being played
var _reader: RefCounted
var _unknown := {}
var _was_online := false   # a lobby was already there when our page or the editor opened


func _mod_init(the_api) -> void:
	api = the_api
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	# The game may run a battle in a second process without a window. There is nothing to do for us there.
	if DisplayServer.get_name() == "headless" and OS.get_environment("SCENARIO_BOX_TEST") == "":
		return
	if not _load_parts():
		api.log_error("A part of The Scenario Box is missing or broken. Install it again.")
		return
	menu.get_game = api.get_game
	menu.text = screens.look.say("menu.button")
	menu.opened.connect(_open_page)
	screens.said.connect(_said)
	battle.told.connect(_told)
	battle.ticked.connect(screens.tick)
	battle.log_line.connect(api.log_info)
	battle.busy = func(): return "Go back from the map to the editor first." if walk.is_open() else ""
	walk.may_start = _why_no_walk
	walk.log_line.connect(api.log_info)
	add_child(screens)
	add_child(battle)
	add_child(walk)
	add_child(menu)
	editor.said.connect(_edit_said)
	editor.closed.connect(_open_page)
	walk.told.connect(_walk_told)
	battle.maps.told.connect(editor.hear)
	add_child(editor)
	set_process(true)


func _load_parts() -> bool:
	words_list = api.load_json("format/words.json", {})
	var words = api.load_json("text/en.json", {})
	for path in ["screens/screens.gd", "game/battle.gd", "game/walk.gd", "game/main_menu.gd", "format/library.gd", "format/reader.gd", "format/checker.gd",
			"format/map_data.gd", "format/map_check.gd", "format/pieces.gd", "story/engine.gd", "screens/editor/editor.gd", "send/parcel.gd", "send/store.gd"]:
		if _part(path) == null:
			return false
	screens = _part("screens/screens.gd").new()
	battle = _part("game/battle.gd").new()
	walk = _part("game/walk.gd").new()
	menu = _part("game/main_menu.gd").new()
	editor = _part("screens/editor/editor.gd").new()
	editor.home = api.mod_dir
	library = _part("format/library.gd").new()
	store = _part("send/store.gd").new()
	store.parcels = _part("send/parcel.gd")
	library.load_part = _part
	library.words_list = words_list
	library.language = TranslationServer.get_locale().left(2)
	return not words_list.is_empty() and screens.setup(func(file): return _part("screens/" + file), words) \
		and battle.setup(_part, words_list, api.get_game, api.get_tree()) \
		and walk.setup(_part, battle.field, battle.land.map_data, battle.teams_of, battle.maps) \
		and editor.setup(_part, screens.look, words_list)


func _part(path: String) -> GDScript:
	if not _parts.has(path):
		_parts[path] = api.load_script(path)
	return _parts[path]


func _process(_seconds: float) -> void:
	_make_room()
	if screens.page_is_open() and menu.menu_is_back():
		screens.close_page()
	# The game brought its menu back by itself, for example for an invitation. What isn't saved is kept.
	if editor.is_open() and not walk.is_open() and menu.menu_is_back():
		editor.close()


# An invitation can lead straight into a match, without the menu in between. Nothing of ours may lie over it.
# Maps and battles that we started ourselves don't count. What isn't saved is kept.
func _make_room() -> void:
	var online: bool = api.is_online_mp()
	var called: bool = online and not _was_online
	_was_online = online and _was_online
	if walk.is_open() or battle.is_ != battle.Is.IDLE or not (called or api.is_in_match()):
		return
	if editor.is_open() or screens.page_is_open():
		api.log_info("Closed the window of The Scenario Box, because a lobby or match began.")
		editor.close()
		screens.close_page()
		menu.give_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY and is_processing() and not menu.works:
		menu.open()


# --- The page ----------------------------------------------------------------------------------

func _open_page() -> void:
	if menu.font() != null:
		screens.look.use_font(menu.font())
	_was_online = api.is_online_mp()
	if not api.is_in_match():
		for title in store.clean_up():
			api.log_info("\"%s\" from another player was deleted, because it wasn't played for a long time or there was too much." % title)
	_show_page()


func _show_page() -> void:
	var gone: Array = battle.field.missing()
	screens.show_page(library.entries(_folders() + _received(), api.get_se().mods.keys()),
		"" if gone.is_empty() else "Defilade has changed, and The Scenario Box needs an update before it can start battles again.")


# What the player made, our own examples, and every mod with a pack in it.
func _folders() -> Array:
	var out := []
	if DirAccess.dir_exists_absolute(MINE):
		for n in DirAccess.get_directories_at(MINE):
			out.append({"folder": MINE.path_join(n), "name": screens.look.say("page.yours")})
	var examples: String = api.mod_dir.path_join("examples")
	for n in DirAccess.get_directories_at(examples):
		out.append({"folder": examples.path_join(n), "name": _name_of(examples.path_join(n), n)})
	var mods: Dictionary = api.get_se().mods
	for id in mods:
		if id != api.mod_id:
			out.append({"folder": mods[id].dir, "name": str(mods[id].manifest.get("name", id))})
	return out


# What came from other players. It stays out of the editor, because somebody else made it.
func _received() -> Array:
	var out := []
	for e in store.list():
		var since: int = int(Time.get_unix_time_from_system()) - maxi(e.came, e.played)
		out.append({"folder": e.folder, "name": screens.look.say("page.received"), "title": e.title, "absent": e.absent, "key": e.key,
			"received": {"keep": e.keep, "days": maxi(0, store.DAYS - since / store.DAY)}})
	return out


# {} for a pack that didn't come from another player.
func _received_as(folder: String) -> Dictionary:
	for place in _received():
		if place.folder == folder:
			return place
	return {}


func _name_of(folder: String, otherwise: String) -> String:
	var mod = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("mod.json")))
	return str(mod.get("name", otherwise)) if mod is Dictionary else otherwise


# --- Messages ----------------------------------------------------------------------------------

func _said(message: Dictionary) -> void:
	match message.m:
		"page_closed":
			screens.close_page()
			menu.give_back()
		"start":
			_start(message)
		"build":
			_open_editor()
		"keep", "delete":
			var place := _received_as(message.pack)
			if not place.is_empty():
				if message.m == "keep":
					store.keep(place.key, message.on)
				else:
					store.delete(place.key)
			_show_page()
		_:
			battle.hear(message)


# --- The map editor ----------------------------------------------------------------------------

func _open_editor() -> void:
	screens.close_page()
	_was_online = api.is_online_mp()
	editor.examples = _folders().map(func(place): return place.folder).filter(func(folder): return not folder.begins_with(MINE))
	editor.open()


func _edit_said(message: Dictionary) -> void:
	match message.m:
		"settings", "roll", "survey":
			battle.maps.hear(message)
		"walk":
			walk.use(editor.edits())
			walk.hear(message)
		_:
			walk.hear(message)


func _walk_told(message: Dictionary) -> void:
	if message.m == "left" and editor.is_open():
		menu.hide_new()
	editor.hear(message)


# The walk view loads a map of its own, so the same holds for it as for a battle.
func _why_no_walk() -> String:
	if api.is_online_mp() or api.is_in_match():
		return "Leave the lobby or match first."
	return "Leave the scenario first." if battle.is_ != battle.Is.IDLE else ""


func _start(message: Dictionary) -> void:
	# A lobby or a match of others is never touched.
	if api.is_online_mp() or api.is_in_match():
		return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "Leave the lobby or match first."})
	var from_others := _received_as(message.pack)
	_reader = library.reader_for(message.pack, from_others.get("absent", []))
	if _reader == null or not _reader.scenarios.has(message.scenario):
		return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "This scenario can't be read any more."})
	_playing = message.duplicate()
	if not from_others.is_empty():
		_playing["absent"] = from_others.absent
		store.played(from_others.key)
	if not _playing.has("seat"):
		_playing["seat"] = library.first_seat(_reader.scenarios[message.scenario])
	battle.hear(_playing)


func _told(message: Dictionary) -> void:
	match message.m:
		"loading":
			# The checks are behind us: now the page can go.
			if message.part == "map":
				screens.close_page()
			if message.part == "placing":
				_begin_screens()
		"end":
			library.remember(library.id_of(_playing.pack), _playing.scenario, message.ending, message.result == "won", float(message.seconds))
		"left":
			_left(message)
		"problem":
			_problem(message)
			return
	if not screens.show(message) and not _unknown.has(message.m):
		_unknown[message.m] = true
		api.log_info("The screens don't know the message \"%s\"." % message.m)


func _begin_screens() -> void:
	var data: Dictionary = _reader.for_play(_playing.scenario)
	screens.begin_scenario({"pack": _playing.pack, "scenario": _playing.scenario, "data": data, "people": data.get("people", {}),
		"seat": _playing.seat, "alone": true, "host": true, "words": _reader.words, "picture": _picture, "where": battle.where})


func _left(message: Dictionary) -> void:
	screens.end_scenario()
	if message.then == "page":
		menu.open()


func _problem(message: Dictionary) -> void:
	screens.end_scenario()
	if not screens.page_is_open() and menu.menu_is_back():
		menu.open()
	screens.show(message)


# A picture from the pack, decoded from its bytes, never through the engine's own loading.
func _picture(file: String) -> Texture2D:
	var size: Vector2i = _reader.png_size(file)
	if size.x < 1 or size.y < 1 or maxi(size.x, size.y) > _reader.MOST_PIXELS:
		return null
	var image := Image.new()
	return ImageTexture.create_from_image(image) if image.load_png_from_buffer(_reader.bytes(file)) == OK else null
