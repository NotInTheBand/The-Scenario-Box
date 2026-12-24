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
var online: Node           # playing together
var store: RefCounted      # what came from other players
var shelf: RefCounted      # what the player added from a file
var settings: RefCounted   # what the player has set
var language      # format/language.gd: our own words, in the player's language
var manager: RefCounted    # the line to our mod manager, which may not be there
var atlas: RefCounted      # copies of the maps the player has seen, for the World Editor
var words_list := {}
var media: RefCounted      # sounds and pictures of the scenarios, looked through and ready

var _parts := {}
var _playing := {}         # the entry that is being played
var _next := {}                   # where "Next" on the closing screen leads, from `next_mission` in library.gd
var _reader: RefCounted
var _to_start := {}        # the start that waits until its pack is checked
var _to_choose := []       # pack and scenario that the manager asked for, until they are in the list
var _unknown := {}
var _looked := {}          # what the shelf found in the files that were chosen last
var _looking := false      # it isn't done with them yet
var _next_wish := 0.0
var _page_is := 0          # what the folders held when the page was filled
var _was_online := false   # a lobby was already there when our page or the editor opened


func _mod_init(the_api) -> void:
	api = the_api
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	# The game may run a battle in a second process without a window. There is nothing to do for us there.
	if DisplayServer.get_name() == "headless" and not OS.has_environment("SCENARIO_BOX_TEST"):
		return
	if not _load_parts():
		api.log_error("A part of The Scenario Box is missing or broken. Install it again.")
		return
	menu.get_game = api.get_game
	menu.text = screens.look.say("menu.button")
	menu.opened.connect(_open_page)
	screens.said.connect(_said)
	screens.know_manager(manager.version, manager.PAGE, manager.tips)
	_use_settings()
	_connect_online()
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
	battle.maps.seen.connect(_keep_copy)
	add_child(editor)
	# DefiladeSE puts us into the tree only after this, so the window comes from there.
	api.get_tree().root.files_dropped.connect(_dropped)
	set_process(true)


# DefiladeSE calls this when the mod is switched off and on Reload Mods, and frees us right afterwards. So nothing here may
# wait for a later frame. The player gets back whatever we had taken: the menu, their mouse, and a game with its own rules.
func _mod_unload() -> void:
	# When the game closes, all of that ends anyway, and parts of the game may already be gone.
	if not is_processing() or api.get_se().get("_shutting_down") == true:
		return
	set_process(false)
	if api.get_tree().root.files_dropped.is_connected(_dropped):
		api.get_tree().root.files_dropped.disconnect(_dropped)
	online.let_go()
	battle.let_go()
	walk.let_go()
	battle.maps.end()      # a map may have been on its way
	editor.close()
	screens.end_scenario()
	screens.close_page()
	screens.close_together()
	menu.let_go()


func _load_parts() -> bool:
	words_list = api.load_json("format/words.json", {})
	var words = api.load_json("text/en.json", {})
	for path in ["screens/screens.gd", "game/battle.gd", "game/walk.gd", "game/main_menu.gd", "format/library.gd", "format/reader.gd", "format/checker.gd", "format/check_job.gd", "format/script.gd",
			"format/map_data.gd", "format/map_check.gd", "format/pieces.gd", "story/engine.gd", "screens/editor/editor.gd", "send/parcel.gd", "send/store.gd", "online/online.gd", "manager/link.gd", "settings.gd", "format/writer.gd", "format/atlas.gd", "format/media.gd", "format/language.gd",
			"share/shelf.gd", "share/versions.gd", "share/unzip.gd", "share/packer.gd"]:
		if _part(path) == null:
			return false
	screens = _part("screens/screens.gd").new()
	battle = _part("game/battle.gd").new()
	walk = _part("game/walk.gd").new()
	menu = _part("game/main_menu.gd").new()
	editor = _part("screens/editor/editor.gd").new()
	editor.home = api.mod_dir
	library = _part("format/library.gd").new()
	online = _part("online/online.gd").new()
	store = _part("send/store.gd").new()
	manager = _part("manager/link.gd").new()
	atlas = _part("format/atlas.gd").new()
	media = _part("format/media.gd").new()
	settings = _part("settings.gd").new()
	settings.writer = _part("format/writer.gd")
	settings.open()
	store.parcels = _part("send/parcel.gd")
	words_list["box_version"] = str(api.load_json("mod.json", {}).get("version", ""))
	shelf = _part("share/shelf.gd").new()
	shelf.load_part = _part
	shelf.words_list = words_list
	shelf.ours = Array(DirAccess.get_directories_at(api.mod_dir.path_join("examples")))
	library.load_part = _part
	library.words_list = words_list
	language = _part("format/language.gd").new()
	language.setup(words, api.mod_dir.path_join("text"))
	library.translations = language
	battle.speak = library._speak
	_speak()
	return words_list.size() > 1 and screens.setup(func(file): return _part("screens/" + file), language.words) \
		and battle.setup(_part, words_list, api.get_game, api.get_tree()) \
		and walk.setup(_part, battle.field, battle.land.map_data, battle.teams_of, battle.maps) \
		and editor.setup(_part, _editor_look(), words_list) \
		and online.setup(_part, battle, words_list, store, _reader_for, _packs_with, str(api.load_json("mod.json", {}).get("version", "?")))


func _editor_look() -> RefCounted:
	return screens.look.twin()


func _use_settings() -> void:
	screens.look.language = language
	screens.use_settings(settings)
	settings.changed.connect(func(key: String) -> void:
		if key == "language":
			_speak()
			menu.text = screens.look.say("menu.button")
			if _reader != null:
				library._speak(_reader)
			if screens.page_is_open():
				screens.take_entries(library.entries(_folders() + _received(), _running().keys()))
		if key == "reading":
			battle.hear({"m": "pace", "times": _pace()}))


# The player's language: what they have set, or else the game's.
func _speak() -> void:
	var locale := TranslationServer.get_locale()
	language.use(language.pick(settings.value("language"), locale))
	# A scenario may speak a language that the Box doesn't.
	library.language = language.codes(locale)[0] if settings.value("language") == "auto" else settings.value("language")
	shelf.language = library.language


# How much longer lines and questions stay than the maker thought.
func _pace() -> float:
	return settings.value("reading") / 100.0


func _part(path: String) -> GDScript:
	if not _parts.has(path):
		_parts[path] = api.load_script(path)
	return _parts[path]


func _process(seconds: float) -> void:
	_make_room()
	screens.pause(battle.field.pause_menu_is_open())
	_go_on_checking()
	_go_on_looking()
	_next_wish -= seconds
	if _next_wish <= 0.0:
		_next_wish = 1.0
		_hear_manager()
	if screens.together_is_open() and menu.menu_is_back():
		screens.close_together()
	if screens.page_is_open() and menu.menu_is_back():
		screens.close_page()
	# The game brought its menu back by itself, for example for an invitation. What isn't saved is kept.
	if editor.is_open() and not walk.is_open() and battle.is_ == battle.Is.IDLE and menu.menu_is_back():
		editor.close()


# An invitation can lead straight into a match, without the menu in between. Nothing of ours may lie over it.
# Maps and battles that we started ourselves don't count. What isn't saved is kept.
func _make_room() -> void:
	var in_lobby: bool = api.is_online_mp()
	var called: bool = in_lobby and not _was_online
	_was_online = in_lobby and _was_online
	if walk.is_open() or battle.is_ != battle.Is.IDLE or online.is_in() or not (called or api.is_in_match()):
		return
	if editor.is_open() or screens.page_is_open() or screens.together_is_open():
		api.log_info("Closed the window of The Scenario Box, because a lobby or match began.")
		editor.close()
		screens.close_page()
		screens.close_together()
		menu.give_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY and is_processing() and not menu.works:
		menu.open()


# --- Our mod manager ---------------------------------------------------------------------------

# The player pressed something in the manager. It can only open our windows or search once, and only from the main menu:
# whatever is open stays as it is.
func _hear_manager() -> void:
	if not manager.is_there() or not battle.field.menu_is_up() or not menu.works or not menu.menu_is_back() or battle.is_ != battle.Is.IDLE \
			or walk.is_open() or editor.is_open() or screens.page_is_open() or screens.together_is_open() or api.is_online_mp() or online.is_in():
		return
	var wish: Dictionary = manager.wish()
	match wish.get("what", ""):
		"scenario":
			menu.open()
			for place in _folders():
				if library.id_of(place.folder) == wish.pack:
					_to_choose = [place.folder, wish.scenario]
					_choose_wanted()
					break
		"lobbies":
			menu.open()
			_said({"m": "together"})
		"find":
			# Steam does one search at a time, and a new one ends the last. So only while the game isn't after a lobby itself.
			if online.look() == "" and online.lobby.why_not() == "":
				online.hear({"m": "find"})


func _online_window(message: Dictionary) -> void:
	if message.m == "lobbies":
		manager.tell_lobbies(message.list)
	screens.tell_together(message)


# --- The page ----------------------------------------------------------------------------------

func _open_page() -> void:
	# From the game's own lobby page back into our lobby, not to the page in front of it.
	if online.is_in() and not online.is_playing():
		return _open_together()
	if menu.font() != null:
		screens.look.use_font(menu.font())
	_was_online = api.is_online_mp()
	if not api.is_in_match() and not online.is_playing():
		for title in store.clean_up(online.busy()):
			api.log_info("\"%s\" from another player was deleted, because it wasn't played for a long time or there was too much." % title)
		shelf.clean_up()
	_show_page()
	_tell_waiting()


func _show_page() -> void:
	_page_is = _folders_now()
	_fill_page(true)


func _fill_page(wait := false) -> void:
	var gone: Array = battle.field.missing()
	screens.show_page(library.entries(_folders() + _received(), _running().keys(), wait),
		"" if gone.is_empty() else "Defilade has changed, and The Scenario Box needs an update before it can start battles again.")


# Packs are checked beside the game (format/check_job.gd), and the page or window hears of each that is done.
func _go_on_checking() -> void:
	var page: bool = screens.page_is_open()
	if not page:
		_to_choose = []
		_to_start = {}
	if not page and not screens.together_is_open():
		library.rest(not online.is_playing())        # a match may be waiting for its pack
	if not library.tick():
		return
	if page:
		_fill_page()
		_choose_wanted()
		if not _to_start.is_empty() and library.checked(_place_of(_to_start.pack)) != null:
			_start(_to_start)
	elif screens.together_is_open():
		screens.renew_together(library.entries(_folders() + _received(), _running().keys(), false))


# Without a scenario it is the first one of the pack, which has no name before the check is done.
func _choose_wanted() -> void:
	if not _to_choose.is_empty() and _to_choose[1] == "":
		for e in screens._entries:
			if e.pack == _to_choose[0]:
				if e.get("checking", "") != "":
					screens.choose(e.pack, e.scenario)
					return
				_to_choose = [e.pack, e.scenario]
				break
	if not _to_choose.is_empty() and screens.choose(_to_choose[0], _to_choose[1]):
		_to_choose = []


func _place_of(folder: String) -> Dictionary:
	return {"folder": folder, "absent": _received_as(folder).get("absent", [])}


# Somebody who comes back to the game may have put a scenario into the mods folder or mended one.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_processing() and screens.page_is_in_front() and _folders_now() != _page_is:
		_show_page()


# A number that changes when a pack comes, goes or is saved anew. It goes by when files were written, so it is quick.
func _folders_now() -> int:
	var out := []
	for place in _folders() + _received():
		var files := [place.folder.path_join("pack.json"), place.folder.path_join("mod.json")]
		if FileAccess.file_exists(files[0]):
			for part in ["scenarios", "text", "campaigns"]:
				var inside: String = place.folder.path_join(part)
				for f in DirAccess.get_files_at(inside) if DirAccess.dir_exists_absolute(inside) else PackedStringArray():
					files.append(inside.path_join(f))
			out.append_array(files.map(func(f): return [f, FileAccess.get_modified_time(f)]))
	return hash(out)


# What the player made, our own examples, what they added, and every mod with a pack in it.
func _folders() -> Array:
	var out := []
	if DirAccess.dir_exists_absolute(MINE):
		for n in DirAccess.get_directories_at(MINE):
			out.append({"folder": MINE.path_join(n), "name": screens.look.say("page.yours"), "mine": true})
	var examples: String = api.mod_dir.path_join("examples")
	for n in DirAccess.get_directories_at(examples):
		out.append({"folder": examples.path_join(n), "name": _name_of(examples.path_join(n), n), "ours": true})
	return out + shelf.places(_from_mods())


# Every mod with a pack in it, also those that were put into the mods folder since the game started.
func _from_mods() -> Array:
	var out := []
	var mods: Dictionary = api.get_se().mods
	for id in mods:
		if id != api.mod_id:
			out.append({"folder": mods[id].dir, "name": str(mods[id].manifest.get("name", id)).left(100)})
	return out + _new_packs(mods)


# DefiladeSE looks for mods when the game starts and on Reload Mods. Packs that were put there since then are only data,
# so they can be played at once. One with a script of its own has to wait until DefiladeSE has started it.
func _new_packs(mods: Dictionary) -> Array:
	var out := []
	var known := mods.keys()
	var places = api.get_se().get("mod_search_dirs")
	for place in places if places is Array else []:
		for n in DirAccess.get_directories_at(str(place)):
			var folder: String = str(place).path_join(n)
			if not FileAccess.file_exists(folder.path_join("pack.json")) or not FileAccess.file_exists(folder.path_join("mod.json")):
				continue
			var mod: Dictionary = library.mod_in(folder)
			if mod.is_empty() or str(mod.get("id", n)) in known or FileAccess.file_exists(folder.path_join(str(mod.get("entry", "main.gd")))):
				continue
			known.append(str(mod.get("id", n)))
			out.append({"folder": folder, "name": str(mod.get("name", n)).left(100)})
	return out


# The mods that really run. DefiladeSE also lists those that are switched off or didn't start.
func _running() -> Dictionary:
	var mods: Dictionary = api.get_se().mods
	var out := {}
	for id in mods:
		if mods[id].get("status", "loaded") == "loaded":
			out[id] = mods[id]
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
	return str(library.mod_in(folder).get("name", otherwise)).left(100)


# --- Messages ----------------------------------------------------------------------------------

func _said(message: Dictionary) -> void:
	match message.m:
		"page_closed":
			screens.close_page()
			menu.give_back()
		"start":
			_start(message)
		"check":
			library.want(_place_of(message.pack))
			_fill_page()
		"check_not":
			if _to_start.get("pack", "") == message.pack:
				_to_start = {}
			library.skip(message.pack)
			_fill_page()
		"build":
			_open_editor()
		"together":
			screens.close_page()
			_open_together()
		"tips":
			manager.want_tips(message.on)
		"look_at":
			battle.field.look_at(Vector3(message.spot[0], message.spot[1], message.spot[2]))
		"copy_mods":
			DisplayServer.clipboard_set(manager.list_text(message.name, message.list))
		"together_closed":
			screens.close_together()
			_open_page()
		"game_page":
			# The game's own page has the password and who may stay. Our button leads back here.
			screens.close_together()
			menu.give_back()
		"find", "open", "choose", "join", "leave_lobby", "invite", "say", "sit", "cast", "level", "who_picks", "ready_mark", "start_together", "go_in", "remove", "get", "get_not", "get_media", "compare_mods":
			if message.m == "level":
				settings.put("difficulty", message.level)
			online.hear(message.merged({"level": settings.value("difficulty")}))
		"add_ask":
			screens.show_add(_waiting())
		"add_look":
			_look_at(message.paths)
		"add":
			_add(message.chosen)
		"remove_pack", "go_back":
			_change_added(message.m, message.pack)
		"keep", "delete":
			var place := _received_as(message.pack)
			if not place.is_empty():
				if message.m == "keep":
					store.keep(place.key, message.on)
				else:
					library.let_go_of(message.pack)
					store.delete(place.key)
			_show_page()
		_:
			if not _said_online(message):
				battle.hear(message)


# --- Adding scenarios ------------------------------------------------------------------------------

# A file or folder was dropped onto the game's window. Only the Scenarios page takes it.
func _dropped(paths: PackedStringArray) -> void:
	if screens.page_is_open() and not editor.is_open() and battle.is_ == battle.Is.IDLE:
		_look_at(Array(paths))


func _look_at(paths: Array) -> void:
	_looked = {}
	_looking = true
	shelf.look_into(paths, _from_mods(), _running().keys())
	# Usual scenarios are checked at once, so that nothing flickers.
	var until: int = Time.get_ticks_msec() + library.patience
	while _looking and Time.get_ticks_msec() < until:
		if not _take_found():
			OS.delay_msec(1)
	if _looking:
		screens.show_add(_waiting(), {}, true)


# A huge one is checked beside the game, and the sheet says so meanwhile. Whoever closes it doesn't want it any more.
func _go_on_looking() -> void:
	if _looking and not screens.add_is_open():
		_looking = false
		shelf.stop_looking()
	_take_found()


func _take_found() -> bool:
	var found: Dictionary = shelf.found()
	if found.is_empty():
		return false
	_looking = false
	_looked = found
	screens.show_add(_waiting(), _looked)
	return true


func _add(chosen: Array) -> void:
	var last := ""
	var done := []
	for one in chosen:
		if _looked.packs[one[0]].has("to"):
			library.let_go_of(shelf.home + "/added/" + _looked.packs[one[0]].to)
		last = shelf.add(_looked.packs[one[0]], one[1])
		if last == "":
			break
		done.append(last)
	if not done.is_empty():
		_to_choose = [done[0], ""]
		library.want(_place_of(done[0]))
		_show_page()
		screens.close_add()
	if last == "":
		if done.is_empty():
			return screens.add_failed()
		return screens.tell_page({"text": screens.look.say("added.failed")})
	var pack: Dictionary = _looked.packs[chosen[0][0]]
	var key := "added.done" if pack.change != "newer" else "added.updated"
	screens.tell_page({"text": screens.look.say(key if done.size() == 1 else "added.done_all", {"name": pack.name, "version": pack.version, "count": done.size()})})
	_choose_wanted()


func _change_added(what: String, folder: String) -> void:
	var id: String = library.id_of(folder)
	# From the button on the page, so it may be gone already.
	if not shelf.is_added(folder) and what == "remove_pack":
		return
	library.let_go_of(folder)
	var name: String = shelf.card(folder).name
	var good: bool = shelf.remove(id) if what == "remove_pack" else shelf.back(id)
	_show_page()
	if not good:
		return screens.tell_page({"text": screens.look.say("added.failed")})
	if what == "go_back":
		var now: Dictionary = shelf.card(folder)
		return screens.tell_page({"text": screens.look.say("added.returned" if name == "" else "added.updated", {"name": now.name, "version": now.version if now.version != "" else "?"})})
	screens.tell_page({"text": screens.look.say("added.removed", {"name": name}), "button": screens.look.say("added.put_back"),
		"does": _change_added.bind("go_back", folder)})


# Scenarios that somebody put into the mods folder without unpacking them, or one folder too deep.
func _waiting() -> Array:
	var dirs = api.get_se().get("mod_search_dirs")
	return shelf.waiting(dirs) if dirs is Array else []


func _tell_waiting() -> void:
	var paths := _waiting()
	if not paths.is_empty():
		screens.tell_page({"text": screens.look.say("add.waiting_line" if paths.size() == 1 else "add.waiting_lines", {"count": paths.size(), "file": str(paths[0]).get_file()}),
			"button": screens.look.say("add.look"), "does": _look_at.bind(paths)})


# --- The map editor ----------------------------------------------------------------------------

func _open_editor() -> void:
	screens.close_page()
	screens.look.share(editor.look)
	_was_online = api.is_online_mp()
	editor.examples = _folders().map(func(place): return place.folder).filter(func(folder): return not folder.begins_with(MINE))
	editor.open()


func _edit_said(message: Dictionary) -> void:
	match message.m:
		"settings", "roll", "survey":
			battle.maps.hear(message)
		"play":
			_play_from_editor(message)
		"walk":
			walk.use(editor.edits())
			walk.hear(message)
		_:
			walk.hear(message)


# The World Editor opens the same map without the game (docs/world-editor.md). A copy that can't be written costs nothing here.
func _keep_copy(map: Dictionary, survey: Dictionary) -> void:
	if atlas.map_data == null:
		atlas.setup(editor.map_data())
		atlas.sign(str(api.load_json("mod.json", {}).get("version", "")), battle.maps.version())
	atlas.keep(map, survey)


# The maker tries what they have open, saved or not. The editor waits behind the battle, so that everything in it is as they
# left it when they come back.
func _play_from_editor(message: Dictionary) -> void:
	var why := _why_no_walk()
	if why == "" and walk.is_open():
		why = "Go back from the map to the editor first."
	if why != "":
		return editor.hear({"m": "played", "text": why})
	_reader = message.reader
	_playing = {"m": "start", "pack": _reader.folder, "scenario": message.scenario, "reader": _reader, "test": true, "pace": _pace(), "chosen": {"difficulty": message.get("difficulty", "normal")},
		"seat": library.first_seat(_reader.scenarios[message.scenario])}
	battle.hear(_playing)


# However the battle was left, also through the game's own menu.
func _back_to_editor(text := "") -> void:
	_playing = {}
	if not editor.is_open():
		return
	menu.hide_new()
	var how: Dictionary = battle.report
	editor.come_back()
	editor.hear({"m": "played", "text": text, "ended": how.get("ended", false), "won": how.get("result", "") == "won",
		"seconds": how.get("seconds", 0.0), "never_ran": how.get("never_ran", [])})


func _walk_told(message: Dictionary) -> void:
	# After a map that couldn't be built the game's menu is back, too.
	if message.m in ["left", "problem"] and editor.is_open():
		menu.hide_new()
	editor.hear(message)


# The walk view loads a map of its own, so the same holds for it as for a battle.
func _why_no_walk() -> String:
	if api.is_online_mp() or api.is_in_match():
		return "Leave the lobby or match first."
	return "Leave the scenario first." if battle.is_ != battle.Is.IDLE else ""


func _start(message: Dictionary) -> void:
	# A lobby or a match of others is never touched.
	if not message.has("others") and (api.is_online_mp() or api.is_in_match()):
		return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "Leave the lobby or match first."})
	var from_others := _received_as(message.pack)
	var job: RefCounted = library.checked(_place_of(message.pack))
	if job == null:
		# Its files have changed, or it was closed to save memory. The page shows that it is being checked, and then it starts.
		_to_start = message
		library.want(_place_of(message.pack))
		_fill_page(true)
		job = library.checked(_place_of(message.pack))
		if job == null:
			return
	_to_start = {}
	# A mistake in another scenario of the pack doesn't matter here. The page sees it the same way.
	var wrong: Array = job.wrong(message.scenario)
	if not wrong.is_empty():
		_playing = message.duplicate()
		return _told({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "This scenario has mistakes, so it can't be played.", "found": wrong})
	_reader = job.reader
	if not _reader.scenarios.has(message.scenario):
		return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "This scenario can't be read any more."})
	_playing = message.duplicate()
	_playing["pace"] = _pace()
	_playing["reader"] = _reader
	if not _playing.has("chosen"):
		_playing["chosen"] = {"difficulty": settings.value("difficulty")}
	if not from_others.is_empty():
		_playing["absent"] = from_others.absent
		store.played(from_others.key)
	if not _playing.has("seat"):
		_playing["seat"] = library.first_seat(_reader.scenarios[message.scenario])
	if not _playing.has("others") and not _playing.has("campaign"):
		_playing.merge(library.campaign().start_of(library.id_of(message.pack), _reader, message.scenario))
	battle.hear(_playing)


func _told(message: Dictionary) -> void:
	# A try from the editor is no progress.
	if message.m == "ready" and not _playing.has("guest") and not _playing.has("test"):
		library.began(library.id_of(_playing.pack), _playing.scenario)
	var own := {}
	match message.m:
		"loading":
			# The checks are behind us: now the page can go.
			if message.part == "map":
				screens.close_page()
				screens.close_together()
				if _playing.has("test"):
					editor.step_aside()
			if message.part == "placing":
				_begin_screens(not _playing.has("others"))
		"end":
			# A try from the editor is no progress. The closing screen comes all the same.
			if not _playing.has("test"):
				own = _remember(message)
		"left":
			_left(message)
		"problem":
			_problem(message)
			return
	if not online.pass_on(message, str(_playing.get("seat", ""))):
		return
	if not screens.show(message.merged(own)) and not _unknown.has(message.m):
		_unknown[message.m] = true
		api.log_info("The screens don't know the message \"%s\"." % message.m)


# Writes the result down. Gives what the closing screen says besides, only on this player's screen: the others have a record of their own.
func _remember(message: Dictionary) -> Dictionary:
	var mine: Array = screens.how_it_ended(message)
	var id: String = library.id_of(_playing.pack)
	var own := {"record": library.record(id, _playing.scenario, _reader, mine[0], mine[1], float(message.seconds))}
	_next = {} if _playing.has("others") else library.next_mission(_playing, _reader, mine[0], mine[1], message.get("remember", {}), screens._entries, message.get("people", {}))
	if not _next.is_empty():
		own["next"] = _next.title
	if not _playing.has("others"):
		own.merge(_keep_campaign(id, mine, message.get("remember", {}), message.get("people", {})))
	var level: String = _playing.chosen.difficulty if not _reader.levels(_reader.scenarios[_playing.scenario]).is_empty() else ""
	if not library.remember(id, _playing.scenario, mine[0], mine[1], float(message.seconds), level):
		api.log_error("Your progress couldn't be saved. Is the disk full? What was saved before is still there.")
	return own


# How far the campaign has come. Gives what the closing screen has to say about it.
func _keep_campaign(id: String, mine: Array, remember: Dictionary, people: Dictionary) -> Dictionary:
	var campaign: RefCounted = library.campaign()
	var step: Dictionary = campaign.leads(_playing, _reader, mine[0], mine[1], remember, people)
	if step.is_empty():
		return {}
	var stands: String = campaign.anew(id, _reader, step)
	if stands != "" and not _next.is_empty():
		_next["anew"] = true
		return {"anew": _reader.words(_reader.scenarios[campaign.scenario_of(_reader, step.campaign, stands)].get("title", stands))}
	if not campaign.ended(id, _reader, step, remember):
		api.log_error("How far you are in the campaign couldn't be saved. Is the disk full? What was saved before is still there.")
	return {}


func _begin_screens(alone := true, host := true) -> void:
	var data: Dictionary = _reader.for_play(_playing.scenario, str(_playing.get("campaign", "")), _playing)
	media.forget()             # the maker may have changed a file since the last time
	for one in data.get("music", {}).values():
		media.sound(_reader, one.file)          # now, while the player waits anyway
	screens.begin_scenario({"pack": _playing.pack, "scenario": _playing.scenario, "data": data, "people": data.get("people", {}),
		"seat": _playing.seat, "alone": alone, "host": host, "testing": _playing.has("test"), "words": _reader.words, "picture": _picture, "sound": func(file): return media.sound(_reader, file), "units": _unit_names(), "plan": library.plan_of(library.id_of(_playing.pack) + "/" + _playing.scenario, data, _playing.seat),
		"where": battle.where if host else online.match_.where, "can_look": battle.field.can_look()})


func _unit_names() -> Dictionary:
	var out := {}
	for n in words_list.get("units", {}):
		out[n] = language.again(words_list.units[n].get("says", n))
	return out


func _left(message: Dictionary) -> void:
	screens.end_scenario()
	if _playing.has("test"):
		if message.then != "again":
			_back_to_editor()
		return
	if _playing.has("others"):
		online.battle_over()
		if message.then in ["page", "together"] or online.is_in():
			_open_together()
	elif message.then == "page":
		menu.open()
	elif message.then == "next":
		# By way of the page: if the next one can't start, the reason stands there. A warning about the saved war comes first.
		menu.open()
		if not message.has("warning") and not _next.is_empty():
			if _next.get("anew", false) and not library.campaign().begin_anew(library.id_of(_next.pack), _next.campaign, _next.mission, _next.remember, _next.get("gone", {})):
				api.log_error("How far you are in the campaign couldn't be saved. Is the disk full? What was saved before is still there.")
			_start.call_deferred({"m": "start"}.merged(_next))


func _problem(message: Dictionary) -> void:
	screens.end_scenario()
	if _playing.has("test"):
		return _back_to_editor(message.text)
	if _playing.has("others"):
		online.battle_over()
		_open_together()
		screens.tell_together({"m": "note", "text": message.text if message.get("found", []).is_empty() else "%s %s" % [message.text, message.found[0].text]})
		return
	if not screens.page_is_open() and menu.menu_is_back():
		menu.open()
	screens.show(message)


# --- Playing together ------------------------------------------------------------------------------

func _connect_online() -> void:
	online.window.connect(_online_window)
	online.page_of = _page_of
	online.room.again = language.again
	online.log_line.connect(api.log_info)
	online.arrived.connect(func() -> void:
		if battle.is_ == battle.Is.IDLE and not walk.is_open():
			_open_together())
	online.start.connect(_start_together)
	online.joined.connect(_joined)
	online.show.connect(func(message: Dictionary) -> void: screens.show(message))
	online.clock.connect(screens.tick)
	online.to_engine.connect(battle.hear)
	battle.others_in = online.may_go_on
	add_child(online)


func _open_together() -> void:
	if not battle.field.menu_is_up():
		return
	if menu.font() != null:
		screens.look.use_font(menu.font())
	# After an invitation the editor or the page may be there. What isn't saved is kept.
	editor.close()
	screens.close_page()
	if menu.menu_is_back():
		menu.hide_new()
	_was_online = true
	var gone: Array = battle.field.missing()
	var mods := _running()
	online.know_mods(mods.keys().map(func(id): return {"id": id, "name": mods[id].manifest.get("name", id), "version": mods[id].manifest.get("version", ""), "folder": mods[id].dir}))
	var why: String = online.look() if gone.is_empty() else "Defilade has changed, and The Scenario Box needs an update before it can start battles again."
	screens.show_together(library.entries(_folders() + _received(), mods.keys()), why, _lobby_picture)
	online.show_again()


# The host: the same battle as alone, only that it waits for the others and tells them the story.
func _start_together(message: Dictionary) -> void:
	# It was checked when the lobby was opened. If that was forgotten meanwhile, the others wait until it is done again.
	var place := _place_of(message.pack)
	if library.checked(place) == null:
		library.want(place)
		screens.tell_together({"m": "note", "text": screens.look.say("together.checking")})
		while library.checked(place) == null:
			await get_tree().process_frame
			if not online.is_playing():
				library.skip(message.pack)
				return online.battle_over()
	_start({"m": "start", "pack": message.pack, "scenario": message.scenario, "seat": message.seat, "others": message.seats, "chosen": message.chosen})
	if battle.is_ == battle.Is.IDLE:
		return online.battle_over()
	online.begin_host(_reader.for_play(message.scenario), message.seats)


# A match on another computer.
func _joined(message: Dictionary) -> void:
	match message.m:
		"entering":
			_reader = _reader_for(message.pack)
			_playing = {"pack": message.pack, "scenario": message.scenario, "seat": message.seat, "guest": true}
		"loading":
			screens.close_together()
		"in":
			_begin_screens(false, false)
			screens.show({"m": "loading", "part": "host"})
		"left":
			screens.end_scenario()
			screens.show(message)
			_playing = {}
			_open_together()
		"problem":
			_playing = {}
			_open_together()
			screens.tell_together({"m": "note", "text": message.text})


# What a player does during a battle together. True if that settles it.
func _said_online(message: Dictionary) -> bool:
	if _playing.has("guest"):
		match message.m:
			"answer":
				online.choose(int(message.ask), int(message.choice))
			"call":
				online.call_for(str(message.call))
			"leave":
				online.leave_match()
			"put_back":
				return false
		return true
	# The others would have to go through the loading once more. So "again" leads back to the lobby, where the host starts it.
	if message.m == "again" and _playing.has("others"):
		battle.hear({"m": "leave", "then": "together"})
		return true
	return false


# The page of a mod on Nexus Mods, if the manager noted it. 0 if not.
func _page_of(id: String) -> int:
	var mods: Dictionary = api.get_se().mods
	return manager.page_in(mods[id].dir) if mods.has(id) else 0


func _reader_for(folder: String) -> RefCounted:
	return library.reader_for(folder, _received_as(folder).get("absent", []))


# Packs with this id: the player's own, those that came with mods, and none that came from others.
func _packs_with(id: String) -> Array:
	return _folders().map(func(place): return place.folder).filter(func(folder): return library.id_of(folder) == id)


func _picture(file: String) -> Texture2D:
	return media.picture(_reader, file)


# From the scenario of the lobby we are in.
func _lobby_picture(file: String) -> Texture2D:
	return media.picture(online.room.reader(), file)
