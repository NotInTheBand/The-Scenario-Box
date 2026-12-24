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
var saves: RefCounted      # battles saved in the middle
var store: RefCounted      # what came from other players
var settings: RefCounted   # what the player has set
var eye: Node              # Gods Eye View: the host changes the running battle
var eye_screen: Node       # its screen
var eye_card: Node         # its switch in the lobby of a normal skirmish
var manager: RefCounted    # the line to our mod manager, which may not be there
var atlas: RefCounted      # copies of the maps the player has seen, for the World Editor
var words_list := {}

var _parts := {}
var _playing := {}         # the entry that is being played
var _next := {}                   # where "Next" on the closing screen leads, from `next_mission` in library.gd
var _reader: RefCounted
var _unknown := {}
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
	battle.pack_of = _pack_of
	battle.said_so_far = screens.said_so_far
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
	_add_eye()
	_add_eye_card()
	set_process(true)


# DefiladeSE calls this when the mod is switched off and on Reload Mods, and frees us right afterwards. So nothing here may
# wait for a later frame. The player gets back whatever we had taken: the menu, their mouse, and a game with its own rules.
func _mod_unload() -> void:
	# When the game closes, all of that ends anyway, and parts of the game may already be gone.
	if not is_processing() or api.get_se().get("_shutting_down") == true:
		return
	set_process(false)
	if eye != null:
		eye.let_go()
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
	for path in ["screens/screens.gd", "game/battle.gd", "game/walk.gd", "game/main_menu.gd", "format/library.gd", "format/saves.gd", "format/reader.gd", "format/checker.gd",
			"format/map_data.gd", "format/map_check.gd", "format/pieces.gd", "story/engine.gd", "screens/editor/editor.gd", "send/parcel.gd", "send/store.gd", "online/online.gd", "manager/link.gd", "settings.gd", "format/writer.gd", "format/atlas.gd"]:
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
	saves = _part("format/saves.gd").new()
	saves.load_part = _part
	library.saves = saves
	atlas = _part("format/atlas.gd").new()
	settings = _part("settings.gd").new()
	settings.writer = _part("format/writer.gd")
	settings.open()
	store.parcels = _part("send/parcel.gd")
	library.load_part = _part
	library.words_list = words_list
	library.language = TranslationServer.get_locale().left(2)
	return not words_list.is_empty() and screens.setup(func(file): return _part("screens/" + file), words) \
		and battle.setup(_part, words_list, api.get_game, api.get_tree()) \
		and walk.setup(_part, battle.field, battle.land.map_data, battle.teams_of, battle.maps) \
		and editor.setup(_part, _editor_look(), words_list) \
		and online.setup(_part, battle, words_list, store, _reader_for, _packs_with, str(api.load_json("mod.json", {}).get("version", "?")))


func _editor_look() -> RefCounted:
	return screens.look.twin()


func _use_settings() -> void:
	screens.use_settings(settings)
	settings.changed.connect(func(key: String) -> void:
		if key == "reading":
			battle.hear({"m": "pace", "times": _pace()}))


# How much longer lines and questions stay than the maker thought.
func _pace() -> float:
	return settings.value("reading") / 100.0


func _part(path: String) -> GDScript:
	if not _parts.has(path):
		_parts[path] = api.load_script(path) if FileAccess.file_exists(api.mod_dir.path_join(path)) else null
	return _parts[path]


# A mod manager can answer this for us with "no" once everybody agreed to Gods Eye View in a skirmish. That answer is only for
# gods_eye/skirmish.gd. Everything else has to know how it really is.
func _online() -> bool:
	return api.get_se().is_online_mp()


func _process(seconds: float) -> void:
	_make_room()
	screens.pause(battle.field.pause_menu_is_open())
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
	var in_lobby: bool = _online()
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


# --- Gods Eye View -----------------------------------------------------------------------------

# Without it everything else works as before.
func _add_eye() -> void:
	var script := _part("gods_eye/mode.gd")
	if script == null:
		return
	eye = script.new()
	eye.alone = func() -> bool: return not _playing.has("others") and not _playing.has("guest") and not _online() and (eye.skirmish == null or eye.skirmish.is_alone())
	eye.own_side = func() -> String: return battle.scenario().get("seats", {}).get("host" if battle.is_adopted() else str(_playing.get("seat", "")), {}).get("side", "")
	eye.settings = settings
	eye.api = api
	eye.key = _eye_key
	add_child(eye)
	if not eye.setup(_part, battle, words_list):
		eye.queue_free()
		eye = null
		return
	if eye.rights != null:
		eye.rights.online = online
	battle.above = eye.save
	eye.log_line.connect(api.log_info)
	online.watch(eye)
	online.eye.not_yours.connect(func() -> void: screens.tell_briefly(screens.look.say("eye.not_yours")))
	screens.signs_there = func() -> Array: return eye.view.signs_there() if eye != null and eye.view != null else []
	var panel := _part("screens/gods_eye/panel.gd")
	if panel == null:
		return
	eye_screen = panel.new()
	add_child(eye_screen)
	eye_screen.setup(eye, screens.look)
	eye_screen.said.connect(eye.hear)
	eye_screen.covers_goals.connect(screens.cover_goals)
	eye_screen.keys_elsewhere = screens.answers_with_keys
	eye.told.connect(eye_screen.show_message)


# The switch in the lobby of a normal skirmish.
func _add_eye_card() -> void:
	var script := _part("screens/gods_eye/skirmish_card.gd")
	if eye == null or eye.skirmish == null or script == null:
		return
	eye_card = script.new()
	add_child(eye_card)
	eye_card.setup(screens.look)
	eye_card.key = _eye_key
	eye_card.said.connect(eye.skirmish.want)
	eye.skirmish.changed.connect(_show_eye_card)
	settings.changed.connect(func(_key: String) -> void: eye_card.build_anew())


func _show_eye_card() -> void:
	eye_card.show_state(eye.skirmish.look())


# The key the player chose, or else the first one that no other mod has asked DefiladeSE for. Never F6, which answers questions.
func _eye_key() -> String:
	var chosen: String = settings.value("eye_key")
	if chosen != "auto":
		return chosen
	var taken := []
	var all = api.get_se().get("registered_hotkeys")
	for x in all if all is Array else []:
		if x is Dictionary and x.get("mod_id") != api.mod_id:
			taken.append(OS.get_keycode_string(int(x.get("keycode", 0))))
	for n in ["F7", "Home", "Insert", "F10", "F5"]:
		if not n in taken:
			return n
	return "F7"


# Before the game hears of the key, but not while somebody writes.
func _input(event: InputEvent) -> void:
	if eye == null or not is_processing() or not event is InputEventKey or not event.pressed or event.echo or OS.get_keycode_string(event.keycode) != _eye_key():
		return
	if eye_card != null and eye_card.is_there() and not get_viewport().gui_get_focus_owner() is LineEdit:
		get_viewport().set_input_as_handled()
		return eye_card.toggle()
	if not eye.is_near() and not online.is_guest() or battle.field.pause_menu_is_open():
		return
	var writes := get_viewport().gui_get_focus_owner()
	if (writes is LineEdit or writes is TextEdit) and event.keycode in [KEY_HOME, KEY_INSERT]:
		return                             # these belong to the text
	if _playing.has("guest"):
		return screens.tell_briefly(screens.look.say("eye.only_host"))
	get_viewport().set_input_as_handled()
	if not eye.is_open() and eye.rights != null:
		var may: Dictionary = eye.rights.now()
		if not may.on and may.get("can_ask", false):
			screens.offer_eye(may.why)
			return
	eye.toggle(event.shift_pressed)


# --- Our mod manager ---------------------------------------------------------------------------

# The player pressed something in the manager. It can only open our windows or search once, and only from the main menu:
# whatever is open stays as it is.
func _hear_manager() -> void:
	if not manager.is_there() or not battle.field.menu_is_up() or not menu.works or not menu.menu_is_back() or battle.is_ != battle.Is.IDLE \
			or walk.is_open() or editor.is_open() or screens.page_is_open() or screens.together_is_open() or _online() or online.is_in():
		return
	var wish: Dictionary = manager.wish()
	match wish.get("what", ""):
		"scenario":
			menu.open()
			for place in _folders():
				if library.id_of(place.folder) == wish.pack:
					screens.choose(place.folder, wish.scenario)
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
	if message.m == "room" and online.is_playing():
		screens.tell_eye(message.view.eye, message.view.role == "host")


# --- The page ----------------------------------------------------------------------------------

func _open_page() -> void:
	# From the game's own lobby page back into our lobby, not to the page in front of it.
	if online.is_in() and not online.is_playing():
		return _open_together()
	if menu.font() != null:
		screens.look.use_font(menu.font())
	_was_online = _online()
	if not api.is_in_match() and not online.is_playing():
		for title in store.clean_up(online.busy()):
			api.log_info("\"%s\" from another player was deleted, because it wasn't played for a long time or there was too much." % title)
	_show_page()


func _show_page() -> void:
	_page_is = _folders_now()
	var gone: Array = battle.field.missing()
	screens.show_page(library.entries(_folders() + _received(), _running().keys()),
		"" if gone.is_empty() else "Defilade has changed, and The Scenario Box needs an update before it can start battles again.")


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


# What the player made, our own examples, and every mod with a pack in it.
func _folders() -> Array:
	var out := []
	if DirAccess.dir_exists_absolute(MINE):
		for n in DirAccess.get_directories_at(MINE):
			out.append({"folder": MINE.path_join(n), "name": screens.look.say("page.yours"), "mine": true})
	var examples: String = api.mod_dir.path_join("examples")
	for n in DirAccess.get_directories_at(examples):
		out.append({"folder": examples.path_join(n), "name": _name_of(examples.path_join(n), n), "ours": true})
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
		"start", "continue":
			_start(message)
		"forget":
			_forget(message)
		"build":
			_open_editor()
		"together":
			screens.close_page()
			_open_together()
		"keep_work":
			var kept: Dictionary = eye.keep.act_keep({"a": "keep", "how": "start"}) if eye != null and eye.keep != null else {"ok": false, "why": ""}
			screens.show({"m": "kept", "good": kept.ok, "text": kept.get("text", kept.get("why", ""))})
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
		"find", "open", "choose", "join", "leave_lobby", "invite", "say", "sit", "cast", "level", "who_picks", "ready_mark", "eye_parts", "eye_answer", "start_together", "go_in", "remove", "get", "get_not", "get_media", "compare_mods":
			if message.m == "level":
				settings.put("difficulty", message.level)
			online.hear(message.merged({"level": settings.value("difficulty")}))
		"keep", "delete":
			var place := _received_as(message.pack)
			if not place.is_empty():
				if message.m == "keep":
					store.keep(place.key, message.on)
				else:
					store.delete(place.key)
			_show_page()
		_:
			if not _said_online(message):
				battle.hear(message)


# --- The map editor ----------------------------------------------------------------------------

func _open_editor() -> void:
	screens.close_page()
	screens.look.share(editor.look)
	_was_online = _online()
	editor.examples = _folders().map(func(place): return place.folder).filter(func(folder): return not folder.begins_with(MINE))
	editor.open()


func _edit_said(message: Dictionary) -> void:
	match message.m:
		"settings", "roll", "survey":
			battle.maps.hear(message)
		"play":
			_play_from_editor(message)
		"walk":
			walk.use(editor.edits(), editor.stage())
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
	if _online() or api.is_in_match():
		return "Leave the lobby or match first."
	return "Leave the scenario first." if battle.is_ != battle.Is.IDLE else ""


func _start(message: Dictionary) -> void:
	# A lobby or a match of others is never touched.
	if not message.has("others") and (_online() or api.is_in_match()):
		return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "Leave the lobby or match first."})
	var from_others := _received_as(message.pack)
	_reader = library.reader_for(message.pack, from_others.get("absent", []))
	if _reader == null or not _reader.scenarios.has(message.scenario):
		return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "This scenario can't be read any more."})
	_playing = message.duplicate()
	_playing["pace"] = _pace()
	if not _playing.has("chosen"):
		_playing["chosen"] = {"difficulty": settings.value("difficulty")}
	if not from_others.is_empty():
		_playing["absent"] = from_others.absent
		store.played(from_others.key)
	_playing["id"] = library.id_of(message.pack)
	if message.m == "continue":
		var note: Dictionary = saves.about(_playing.id, message.scenario)
		if note.is_empty():
			return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "The saved battle isn't there any more."})
		_playing.merge(note.start, true)
		_playing["slot"] = saves.slot(_playing.id, message.scenario)
		return battle.hear(_playing)
	if not _playing.has("seat"):
		_playing["seat"] = library.first_seat(_reader.scenarios[message.scenario])
	if not _playing.has("others") and not _playing.has("campaign"):
		_playing.merge(library.campaign().start_of(library.id_of(message.pack), _reader, message.scenario))
	battle.hear(_playing)


# The player loads a battle on the game's own page, and it is one of ours. Which pack was it?
func _pack_of(story: Dictionary) -> Dictionary:
	for place in _folders() + _received():
		if library.id_of(place.folder) != story.id:
			continue
		var reader = library.reader_for(place.folder, place.get("absent", []))
		if reader != null and reader.scenarios.has(story.start.scenario):
			_reader = reader
			var found := {"pack": place.folder, "id": story.id, "absent": place.get("absent", []), "pace": _pace()}
			_playing = story.start.merged(found).merged({"m": "continue"})
			return found
	return {"text": "The scenario isn't there any more."}


# Only the saved battle goes. What was won stays.
func _forget(message: Dictionary) -> void:
	var id: String = library.id_of(message.pack)
	if battle.is_ != battle.Is.IDLE:
		return
	if await battle.field.delete_saved(saves.folder, saves.slot(id, message.scenario)):
		saves.forget_note(id, message.scenario)
	else:
		api.log_error("The saved battle couldn't be deleted.")
	if screens.page_is_open():
		_show_page()


# The save of the scenario being played, if one can go on from it.
func _saved_now() -> Dictionary:
	if _playing.has("others") or _playing.has("test") or _playing.has("guest"):
		return {}
	var saved: Dictionary = library.saved_in(library.id_of(_playing.pack), _playing.scenario, _reader)
	return {} if saved.get("changed", false) else saved


func _told(message: Dictionary) -> void:
	# A skirmish that Gods Eye View took over. Only the screens for messages come up: there is no story, no page and no progress.
	if message.m == "adopted":
		_playing = {"pack": "", "scenario": "skirmish", "seat": "host", "skirmish": true}
		return screens.begin_scenario({"pack": "", "scenario": "skirmish", "data": battle.scenario(), "people": {}, "seat": "host", "alone": true, "host": true,
			"testing": false, "words": battle.words, "picture": func(_file): return null, "units": _unit_names(), "plan": {}, "where": battle.where})
	if message.m == "released":
		_playing = {}
		return screens.end_scenario()
	if _playing.has("skirmish"):
		if message.m != "paused":
			screens.show(message)
		return
	# A try from the editor is no progress.
	if message.m in ["ready", "continued"] and not _playing.has("guest") and not _playing.has("test"):
		library.began(library.id_of(_playing.pack), _playing.scenario)
	# The host may have ended it from above. The closing screen waits until that is written down, too.
	if message.m == "end" and eye != null and eye.is_busy():
		_told.call_deferred(message)
		return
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
				screens.close_page()
				_begin_screens(not _playing.has("others"))
		"end":
			# A try from the editor is no progress. The closing screen comes all the same.
			if not _playing.has("test"):
				own = _remember(message)
				var saved := _saved_now()
				if not saved.is_empty():
					own["saved"] = saved.time
			# Everybody reads what the host changed from above. Only the host can keep it.
			if eye != null and eye.keep != null and eye.keep.has_work():
				message = message.duplicate()
				message["above"] = eye.keep.lines()
				own["keep"] = true
		"left":
			_left(message)
		"problem":
			_problem(message)
			return
	if message.m == "end" and _was_helped():
		message = message.merged({"helped": true})
	if not online.pass_on(message, str(_playing.get("seat", ""))):
		return
	if not screens.show(message.merged(own)) and not _unknown.has(message.m):
		_unknown[message.m] = true
		api.log_info("The screens don't know the message \"%s\"." % message.m)


func _was_helped() -> bool:
	return eye != null and eye.used


# Writes the result down. Gives what the closing screen says besides, only on this player's screen: the others have a record of their own.
func _remember(message: Dictionary) -> Dictionary:
	var mine: Array = screens.how_it_ended(message)
	var id: String = library.id_of(_playing.pack)
	var own := {"record": library.record(id, _playing.scenario, _reader, mine[0], mine[1], float(message.seconds), _was_helped())}
	_next = {} if _playing.has("others") else library.next_mission(_playing, _reader, mine[0], mine[1], message.get("remember", {}), screens._entries, message.get("people", {}))
	if not _next.is_empty():
		own["next"] = _next.title
	if not _playing.has("others"):
		own.merge(_keep_campaign(id, mine, message.get("remember", {}), message.get("people", {})))
	var level: String = str(_playing.get("chosen", {}).get("difficulty", "")) if not _reader.levels(_reader.scenarios[_playing.scenario]).is_empty() else ""
	if not library.remember(id, _playing.scenario, mine[0], mine[1], float(message.seconds), level, _was_helped()):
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
	screens.eye_key = _eye_key()
	screens.begin_scenario({"pack": _playing.pack, "scenario": _playing.scenario, "data": data, "people": data.get("people", {}),
		"seat": _playing.seat, "alone": alone, "host": host, "host_name": online.host_name(), "testing": _playing.has("test"), "may_save": battle.may_save if host else Callable(), "saved": _saved_now().get("time", -1.0), "words": _reader.words, "picture": _picture, "units": _unit_names(), "plan": library.plan_of(library.id_of(_playing.pack) + "/" + _playing.scenario, data, _playing.seat),
		"where": battle.where if host else online.match_.where, "can_look": battle.field.can_look()})
	if not alone:
		online.show_again()


func _unit_names() -> Dictionary:
	var out := {}
	for n in words_list.get("units", {}):
		out[n] = words_list.units[n].get("says", n)
	return out


func _left(message: Dictionary) -> void:
	screens.end_scenario()
	if message.then == "loaded":
		# The player's own battle comes next. What isn't saved in the editor is kept.
		_playing = {}
		return editor.close()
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
	elif message.then == "saved":
		# By way of the page, like the next one.
		menu.open()
		if not message.has("warning"):
			_start.call_deferred({"m": "continue", "pack": _playing.pack, "scenario": _playing.scenario})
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
	if not screens.page_is_open():
		return screens.tell(message.text)      # in a battle that goes on without its story
	screens.show(message)


# --- Playing together ------------------------------------------------------------------------------

func _connect_online() -> void:
	online.window.connect(_online_window)
	online.page_of = _page_of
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
	screens.eye_key = _eye_key()
	screens.show_together(library.entries(_folders() + _received(), mods.keys()), why, _lobby_picture)
	online.show_again()


# The host: the same battle as alone, only that it waits for the others and tells them the story.
func _start_together(message: Dictionary) -> void:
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
			"eye_call":
				_call_host()
			"leave":
				online.leave_match()
			"put_back":
				return false
		return true
	if message.m == "eye_ask":
		screens.eye_asked(online.ask_eye([]))
		return true
	# The others would have to go through the loading once more. So "again" leads back to the lobby, where the host starts it.
	if message.m == "again" and _playing.has("others"):
		battle.hear({"m": "leave", "then": "together"})
		return true
	return false


# A joined player would like the host to look at what they see now.
func _call_host() -> void:
	var looks: Dictionary = _part("game/aside.gd").looks_now(battle.field.game())
	var wait: int = online.eye.call_host([snappedf(looks.at.x, 1.0), snappedf(looks.at.y, 1.0)] if looks.has("at") else [])
	screens.tell_briefly(screens.look.say("eye_sign.called" if wait == 0 else "eye_sign.called_just_now", {"host": screens.host_name(), "seconds": str(wait)}))


# The page of a mod on Nexus Mods, if the manager noted it. 0 if not.
func _page_of(id: String) -> int:
	var mods: Dictionary = api.get_se().mods
	return manager.page_in(mods[id].dir) if mods.has(id) else 0


func _reader_for(folder: String) -> RefCounted:
	return library.reader_for(folder, _received_as(folder).get("absent", []))


# Packs with this id: the player's own, those that came with mods, and none that came from others.
func _packs_with(id: String) -> Array:
	return _folders().map(func(place): return place.folder).filter(func(folder): return library.id_of(folder) == id)


# A picture from the pack, decoded from its bytes, never through the engine's own loading.
func _picture(file: String) -> Texture2D:
	return _picture_in(_reader, file)


# From the scenario of the lobby we are in.
func _lobby_picture(file: String) -> Texture2D:
	return _picture_in(online.room.reader(), file)


func _picture_in(reader, file: String) -> Texture2D:
	if reader == null:
		return null
	var size: Vector2i = reader.png_size(file)
	if size.x < 1 or size.y < 1 or maxi(size.x, size.y) > reader.MOST_PIXELS:
		return null
	var image := Image.new()
	return ImageTexture.create_from_image(image) if image.load_png_from_buffer(reader.bytes(file)) == OK else null
