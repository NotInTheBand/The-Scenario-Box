extends Node
## DefiladeSE starts this. It loads the parts of the mod and passes messages between them, nothing more.
## What the parts say to each other is in docs/messages.md of the repository.

const SOUNDS_FOR_MODS := "scenario_box_sounds"      # the event with which another mod asks for the sounds of a mission
const MINE := "user://scenario_box/mine"      # what the player builds
const STUCK := 300.0       # seconds without a step while a battle loads, until we give up
# What nobody needs before the main menu stands there. First what the Scenarios page asks for.
const LATER := ["format/reader.gd", "format/checker.gd", "format/map_check.gd", "format/script.gd", "format/check_job.gd", "format/relief.gd", "format/fords.gd", "format/pieces.gd", "story/engine.gd",
	"share/shelf.gd", "share/versions.gd", "share/unzip.gd", "game/dismount.gd",
	"format/media.gd", "game/country.gd", "game/hills.gd", "game/fords.gd", "game/fields.gd", "format/atlas.gd", "format/photos.gd", "game/second.gd"]
# "share/packer.gd", and "game/surface.gd" and "game/troops.gd" for the walk view, come when they are first used. Few need them, and it takes long then anyway.
# What Gods Eye View consists of, apart from everything in the folders `EYE_IN`. It is half of what the mod loads, and nobody can open it
# at the main menu. One that is missing here still works, but then it is loaded together with others in one picture.
const EYE := ["story/tell.gd", "edit/mentions.gd", "game/normal.gd", "game/live_view.gd", "game/eye.gd", "game/ghosts.gd", "game/marks.gd", "game/tags.gd", "game/spare.gd", "screens/editor/symbols.gd",
	"assistant/commander.gd", "assistant/commander_eyes.gd", "assistant/commander_orders.gd", "assistant/folder.gd"]
const EYE_IN := ["gods_eye", "screens/gods_eye"]
const LOADS_FOR := 6        # milliseconds in a picture, for what is loaded at the main menu
const IDLE_FOR := 1.0       # seconds without mouse or keys on the page, until the editor's parts are loaded ahead
const OPENS_FOR := 20.0     # seconds that Gods Eye View is tried by itself, for a role from above that leads nobody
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
var shelf: RefCounted:     # what the player added from a file; made when somebody first asks for it
	get:
		return _shelf if _shelf != null else _make_shelf()
var _shelf: RefCounted
var settings: RefCounted   # what the player has set
var language      # format/language.gd: our own words, in the player's language
var eye: Node              # Gods Eye View: the host changes the running battle
var eye_screen: Node       # its screen
var far_eye: Node          # the same in somebody else's battle (gods_eye/far.gd), null while the switch in online/way_switch.gd is off
var eye_card: Node         # its switch in the lobby of a normal skirmish
var diary: RefCounted      # what is going on, for a report after a crash
var health: RefCounted     # which parts an update of the game has switched off
var dismount: RefCounted   # the line to Dismount, whose window a scenario can switch on. Null until `_ask_dismount`
var radio: RefCounted      # the line to Defilade - Radio, which plays all our sound, and may not be there
var manager: RefCounted    # the line to our mod manager, which may not be there
# Copies of the maps the player has seen, for the World Editor, and pictures of them from above. Both are made when somebody first asks.
var atlas: RefCounted:
	get:
		if atlas == null:
			atlas = _part("format/atlas.gd").new()
		return atlas
var photos: RefCounted:
	get:
		if photos == null:
			photos = _part("format/photos.gd").new()
			photos.atlas = atlas
		return photos
var words_list := {}
var heard: RefCounted      # hands out everything that plays something
var media: RefCounted:     # sounds and pictures of the scenarios, looked through and ready
	get:
		if media == null:
			media = _part("format/media.gd").new()
		return media

var _parts := {}
var _playing := {}         # the entry that is being played
var _next := {}                   # where "Next" on the closing screen leads, from `next_mission` in library.gd
var _reader: RefCounted
var _to_above := 0.0       # how many seconds longer it tries to open Gods Eye View by itself
var _to_start := {}        # the start that waits until its pack is checked
var _to_choose := []       # pack and scenario that the manager asked for, until they are in the list
var _unknown := {}
var _news := false          # a pack is checked, and the page or window doesn't show it yet
var _next_fill := 0         # when it may, in milliseconds
var _looked := {}          # what the shelf found in the files that were chosen last
var _looking := false      # it isn't done with them yet
var _next_wish := 0.0
var _next_look := 0.0
var _no_step := 0.0        # seconds since the loading battle said something
var _hidden_notice := ""
var _page_is := 0          # what the folders held when the page was filled
var _choice: RefCounted      # solo.gd, see `_solo`
var _eye_later := []       # and those of Gods Eye View
var _has_eye := false      # it is there, or can't be
var _is_prepared := false  # see `_prepare_page`
var _prepares := false     # it is still going on
var _idle_for := 0.0       # seconds
var _mouse_was := Vector2.ZERO
var _later := []          # parts still to load, see LATER
var _pill: Variant = null  # DefiladeSE's button
var _time_for_pill := 0
var _was_online := false   # a lobby was already there when our page or the editor opened


func _mod_init(the_api) -> void:
	api = the_api
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	# The game may run a battle in a second process without a window. We have something to do there only if it's a battle of ours.
	if DisplayServer.get_name() == "headless" and not OS.has_environment("SCENARIO_BOX_TEST"):
		return _run_second()
	if not _load_parts():
		api.log_error("A part of The Scenario Box is missing or broken. Install it again.")
		_say_broken()
		return
	diary.open()
	if diary.stopped_in != "":
		_note("The game stopped without closing last time, during: " + diary.stopped_in)
	menu.get_game = api.get_game
	menu.text = screens.look.say("menu.button")
	menu.opened.connect(_open_page)
	screens.said.connect(_said)
	screens.know_manager(manager.version, manager.PAGE, manager.tips)
	_use_settings()
	radio.setup(api)
	api.on(SOUNDS_FOR_MODS, _let_in)
	# A moment later, because DefiladeSE notes only after that what it has switched off.
	radio.came.connect(_tell_radio, CONNECT_DEFERRED)
	radio.went.connect(_tell_radio, CONNECT_DEFERRED)
	radio.unheard.connect(_tell_unheard, CONNECT_DEFERRED)
	_connect_online()
	battle.companions.wants_save.connect(func(): _save(false))
	battle.companions.wants_to_go.connect(_travel)
	battle.companions.open(api)
	battle.told.connect(_told)
	battle.ticked.connect(screens.tick)
	battle.log_line.connect(_note)
	battle.busy = func():
		if walk.is_open():                 # first, because the game counts that as a match, too
			return "Go back from the map to the editor first."
		return "Leave the lobby or match first." if not _playing.has("others") and (_online() or api.is_in_match()) else ""
	battle.pack_of = _pack_of
	# One program is what everybody gets for now. The switch is only for tests.
	battle.wants_second = func() -> bool: return _part("online/way_switch.gd").ON and _solo().keeps_here() == ""
	screens.two_programs = func() -> bool: return _part("online/way_switch.gd").ON and _solo().can_choose()
	battle.joining = func(): return online.joining if online != null else null
	battle.said_so_far = screens.said_so_far
	battle.music_began = screens.music_began
	walk.may_start = _why_no_walk
	walk.wants_picture = func(map: Dictionary) -> bool: return not photos.has(map)
	walk.pictured.connect(_keep_picture)
	walk.log_line.connect(_note)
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
	health.setup(battle, online)          # and once more with Gods Eye View, see `_finish_eye`
	set_process(true)


# What says whether the player's choice or another mod keeps a battle in this window.
func _solo() -> RefCounted:
	if _choice == null:
		_choice = _part("gods_eye/solo.gd").new()
		_choice.setup(null, api, settings)
	return _choice


# In the second program: the battle of a scenario, and nothing of ours that needs a window (docs/second-program.md).
func _run_second() -> void:
	if not OS.has_environment("DEFILADE_BATTLE"):
		return
	var starter: GDScript = _part("game/second.gd")
	if starter.is_early():
		# The game stands still until it knows what for, and builds the map right after that. The first thing it adds to the tree
		# is our moment.
		if _part("online/way_switch.gd").ON:
			api.get_tree().node_added.connect(_look_what_for)
		return
	_begin_second(starter.handed())


# Other mods that play along find our door over here as in the window, and have their part in the battle.
func _let_mods_in(joining: RefCounted, there: Node) -> bool:
	var way: GDScript = _part("game/mod_way.gd")
	var carrier: GDScript = _part("online/carrier.gd")
	if way == null or carrier == null:
		return false
	var theirs: RefCounted = way.new()
	theirs.object_of = battle.companions.taking_part
	theirs.why_not = battle.saves.why_not_plain
	theirs.log_line = battle.log_line.emit
	battle.companions.way = theirs
	joining.add(theirs)
	var line: RefCounted = _part("game/wire.gd").new()
	line.field = battle.field
	var carries: RefCounted = carrier.new()
	carries.log_line = battle.log_line.emit
	there.let_mods_in(carries, line)
	battle.companions.open(api)
	return true


# Gods Eye View beside the battle, for the player's window (gods_eye/far.gd). Without it everything else works.
func _add_second_eye(joining: RefCounted, there: Node) -> void:
	var mode := _part("gods_eye/mode.gd")
	var here := _part("gods_eye/at_battle.gd")
	if mode == null or here == null:
		return
	settings = _part("settings.gd").new()
	settings.open()
	eye = mode.new()
	eye.without = ["view", "skirmish", "commander"]        # what the player sees, and what is chosen before a battle
	eye.settings = settings
	eye.home = api.mod_dir
	eye.api = api
	eye.own_side = there._side
	eye.only_above = _only_above
	add_child(eye)
	var part: RefCounted = here.new()
	if not eye.setup(_part, battle, words_list) or eye.rights == null or not part.setup(eye, _part):
		eye.queue_free()
		eye = null
		return
	eye.rights.one_window = there.match_ == null
	if there.match_ != null:
		eye.alone = func() -> bool: return false
		eye.rights.online = there.match_
		eye.others = there.match_.others.bind(there.signs.HEAVY)
		eye.take_call = there.match_.take_call
		eye.mute = there.match_.mute
		there.match_.eye = eye
	there.eye = eye
	eye.log_line.connect(func(text: String) -> void: api.log_info(text))
	battle.above = eye.save
	there.was_helped = func() -> bool: return eye.used
	joining.add(part)


func _look_what_for(_node: Node) -> void:
	var starter: GDScript = _part("game/second.gd")
	if not starter.is_early():
		api.get_tree().node_added.disconnect(_look_what_for)
		_begin_second(starter.handed())


func _begin_second(hand: Dictionary) -> void:
	if hand.is_empty():
		return
	words_list = api.load_json("format/words.json", {})
	words_list["box_version"] = str(api.load_json("mod.json", {}).get("version", ""))
	battle = _part("game/battle.gd").new()
	if not battle.setup(_part, words_list, api.get_game, api.get_tree()):
		return api.log_error("A part of The Scenario Box is missing or broken. Install it again.")
	battle.log_line.connect(func(text: String) -> void: api.log_info(text))
	var there: Node = _part("online/second_battle.gd").new()
	there.left_alone.connect(func() -> void:
		_note("The player's window is gone and didn't come back, so this program ends.")
		get_tree().quit())
	var joining: RefCounted = _part("online/joining.gd").new()
	joining.log_line = battle.log_line.emit
	if not joining.setup(_part, func() -> Object:
			var wire = _part("game/wire.gd").new()
			wire.kind = wire.WAY
			wire.field = battle.field
			return wire):
		return api.log_error("A part of The Scenario Box is missing or broken. Install it again.")
	there.setup(battle, joining)
	if not _let_mods_in(joining, there):       # whoever needs one hears that it isn't there, everybody else can play
		api.log_error("A part of The Scenario Box is missing or broken, the one for mods that play along. Install it again.")
	there.signs = _part("online/gods_eye.gd").new()
	there.signs.battle = battle
	if hand.get("people") is Dictionary:       # with others
		there.match_ = _part("online/second_match.gd").new()
		there.match_.battle = battle
		there.match_.signs = there.signs
		there.match_.way = joining.battle
	add_child(battle)
	_add_second_eye(joining, there)
	add_child(there)
	there.prepare(hand)


# Without all of its files there is no button and no page, so the reason has to stand in the main menu itself. No part of ours
# is sure to be there, and neither is a translation. A click takes it away.
func _say_broken() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	var words := Button.new()
	words.text = "The Scenario Box can't start: some of its files are missing or damaged.\nClose Defilade, delete the folder \"scenario_box\" from your \"mods\" folder and copy it there again from the download.\nWhat you built and how far you are stays. Click here to close this."
	words.alignment = HORIZONTAL_ALIGNMENT_LEFT
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.focus_mode = Control.FOCUS_NONE
	words.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	words.grow_vertical = Control.GROW_DIRECTION_BEGIN
	words.pressed.connect(layer.queue_free)
	layer.add_child(words)
	add_child(layer)


# When the game closes. After a crash this never comes, and that is how the next start knows.
func _exit_tree() -> void:
	if diary != null:
		diary.close()


func _note(text: String) -> void:
	api.log_info(diary.for_log(text))
	diary.note(text)


func _note_error(text: String) -> void:
	api.log_error(diary.for_log(text))
	diary.note("ERROR " + text)


# DefiladeSE calls this when the mod is switched off and on Reload Mods, and frees us right afterwards. So nothing here may
# wait for a later frame. The player gets back whatever we had taken: the menu, their mouse, and a game with its own rules.
func _mod_unload() -> void:
	# When the game closes, all of that ends anyway, and parts of the game may already be gone.
	if not is_processing() or api.get_se().get("_shutting_down") == true:
		return
	set_process(false)
	if api.get_tree().root.files_dropped.is_connected(_dropped):
		api.get_tree().root.files_dropped.disconnect(_dropped)
	if eye != null:
		eye.let_go()
	if far_eye != null:
		far_eye.let_go()
	online.let_go()
	battle.let_go()
	battle.companions.close()
	walk.let_go()
	photos.finish()
	battle.maps.end()      # a map may have been on its way
	editor.close()
	screens.end_scenario()
	screens.close_page()
	screens.close_together()
	menu.let_go()
	radio.let_go()
	if dismount != null:
		dismount.let_go()
	# Not only in _exit_tree: on Reload Mods the new one of us opens the notes before the old one is freed.
	diary.close()


# Another mod asks for the sounds of the mission (screens/sound_door.gd).
func _let_in(ask: Variant = null) -> void:
	if ask is Dictionary and not ask.has("sounds"):
		ask["sounds"] = screens.sound_door()


func _load_parts() -> bool:
	words_list = api.load_json("format/words.json", {})
	var words = api.load_json("text/en.json", {})
	for path in ["screens/screens.gd", "game/battle.gd", "game/walk.gd", "game/main_menu.gd", "format/library.gd", "format/saves.gd", "format/map_data.gd",
			"screens/editor/editor.gd", "send/parcel.gd", "send/store.gd", "online/online.gd", "manager/link.gd", "settings.gd", "format/writer.gd",
			"format/language.gd", "care/diary.gd", "care/health.gd", "game/radio.gd"]:
		if _part(path) == null:
			return false
	_later = LATER + _part("screens/screens.gd").FILES.map(func(file: String) -> String: return "screens/%s.gd" % file)
	_eye_later = EYE.duplicate()
	for folder in EYE_IN:
		for file in DirAccess.get_files_at(api.mod_dir.path_join(folder)):
			if file.ends_with(".gd"):
				_eye_later.append(folder.path_join(file))
	if not _later.all(func(path: String) -> bool: return FileAccess.file_exists(api.mod_dir.path_join(path))):
		return false
	screens = _part("screens/screens.gd").new()
	screens.land = _land_below
	screens.in_the_way = _mods_button
	screens.marks_there = func() -> Array: return battle.field.marks_there() if _above() == null or not _above().is_open() else []
	heard = _part("screens/heard.gd").new()
	heard.load_part = _part
	radio = _part("game/radio.gd").new()
	heard.radio = radio
	screens.heard = heard
	battle = _part("game/battle.gd").new()
	walk = _part("game/walk.gd").new()
	menu = _part("game/main_menu.gd").new()
	editor = _part("screens/editor/editor.gd").new()
	editor.home = api.mod_dir
	editor.heard = heard
	editor.in_the_way = _mods_button
	library = _part("format/library.gd").new()
	online = _part("online/online.gd").new()
	store = _part("send/store.gd").new()
	manager = _part("manager/link.gd").new()
	saves = _part("format/saves.gd").new()
	saves.load_part = _part
	library.saves = saves
	diary = _part("care/diary.gd").new()
	health = _part("care/health.gd").new()
	settings = _part("settings.gd").new()
	settings.writer = _part("format/writer.gd")
	settings.open()
	store.parcels = _part("send/parcel.gd")
	words_list["box_version"] = str(api.load_json("mod.json", {}).get("version", ""))
	library.load_part = _part
	library.words_list = words_list
	language = _part("format/language.gd").new()
	language.setup(words, api.mod_dir.path_join("text"))
	library.translations = language
	battle.speak = library._speak
	_speak()
	screens.art_home = api.mod_dir.path_join("art")
	return words_list.size() > 1 and screens.setup(func(file): return _part("screens/" + file), language.words) \
		and battle.setup(_part, words_list, api.get_game, api.get_tree()) \
		and walk.setup(_part, battle.field, battle.land.map_data, battle.teams_of, battle.maps) \
		and editor.setup(_part, _editor_look(), words_list) \
		and online.setup(_part, battle, words_list, store, _reader_for, _packs_with, str(api.load_json("mod.json", {}).get("version", "?")))


# The land below the sketch of a scenario: what its maker drew, and what the game made if this PC has a copy of the map.
func _land_below() -> Control:
	var parts := {}
	for file in ["little_map", "map_view", "symbols", "hills"]:
		parts[file] = _part("screens/editor/%s.gd" % file)
		if parts[file] == null:
			return null              # the sketch does without
	_open_atlas()
	var made: Control = parts.little_map.new()
	made.look = screens.look
	made.map_data = editor.map_data()
	made.view_script = parts.map_view
	made.hills_script = parts.hills
	made.symbols = parts.symbols.new()
	made.symbols.map_data = made.map_data
	made.symbols.shapes = screens.look.shapes
	made.find = atlas.find
	return made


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
		if key == "together":
			online.use(settings.value("together"))
		if key == "reading":
			battle.hear({"m": "pace", "times": _pace()}))


# The player's language: what they have set, or else the game's.
func _speak() -> void:
	var locale := TranslationServer.get_locale()
	language.use(language.pick(settings.value("language"), locale))
	# A scenario may speak a language that the Box doesn't.
	library.language = language.codes(locale)[0] if settings.value("language") == "auto" else settings.value("language")
	if _shelf != null:
		_shelf.language = library.language


func _make_shelf() -> RefCounted:
	_shelf = _part("share/shelf.gd").new()
	_shelf.load_part = _part
	_shelf.words_list = words_list
	_shelf.ours = Array(DirAccess.get_directories_at(api.mod_dir.path_join("examples")))
	_shelf.language = library.language
	return _shelf


# How much longer lines and questions stay than the maker thought.
func _pace() -> float:
	return settings.value("reading") / 100.0


# Nobody should wait for these before the main menu, so they come afterwards, a few in a frame. Whoever needs one sooner gets it at once.
func _load_later() -> void:
	if battle.is_ != battle.Is.IDLE or api.is_in_match() or online.is_in():
		# A battle or lobby came first. There the host may want to look from above, or others ask for it.
		_finish_eye()
		return
	var until := Time.get_ticks_msec() + LOADS_FOR
	while not _later.is_empty():
		var path: String = _later.pop_front()
		if _part(path) == null:
			_later = []
			menu.let_go()              # a button that leads nowhere helps nobody
			_note_error("A part of The Scenario Box is broken (%s). Install it again." % path)
		if Time.get_ticks_msec() >= until:
			return
	while not _eye_later.is_empty():
		_part(_eye_later.pop_front())  # without one of them only that part of the mode is off
		if Time.get_ticks_msec() >= until:
			return
	_finish_eye()


func _finish_eye() -> void:
	if _has_eye:
		return
	_has_eye = true
	_eye_later = []
	_add_eye()
	_add_far_eye()
	_add_eye_card()
	health.setup(battle, online, eye)


# Most who open the editor have looked at the page before. So its parts are loaded while they read and don't move anything, one in a frame.
func _load_editor_ahead(seconds: float) -> void:
	var mouse := get_viewport().get_mouse_position()
	if not screens.page_is_in_front() or Input.is_anything_pressed() or mouse != _mouse_was or library.is_busy() or not _has_eye:
		_idle_for = 0.0
	_mouse_was = mouse
	_idle_for += seconds
	if _idle_for > IDLE_FOR:
		editor.load_next()


# While the main menu stands there, our own scenarios are checked on another core, so that the page is complete when it opens.
func _prepare_page() -> void:
	var at_menu: bool = menu.works and menu.menu_is_back() and battle.is_ == battle.Is.IDLE and not api.is_in_match() and not online.is_in()
	if at_menu and _has_eye and not _is_prepared:
		_is_prepared = true
		_prepares = true
		library.prepare(_folders().filter(func(place: Dictionary) -> bool: return place.get("ours", false)))
	_prepares = _prepares and at_menu and library.is_busy()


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
	_keep_dismount()
	screens.pause(battle.field.pause_menu_is_open())
	screens.make_way(battle.field.wheel_place())
	_go_on_checking()
	_go_on_looking()
	_load_later()
	_load_editor_ahead(seconds)
	_next_look -= seconds
	if _next_look <= 0.0:
		_next_look = 0.5
		radio.keep_room(true if (editor.is_open() and editor.window.visible) or walk.is_open() or (_above() != null and _above().is_inside()) else screens.room())
		diary.doing(_going_on())
		_keep_second_ahead()
	if battle.is_ == battle.Is.IDLE and not (online.is_going() and battle.field.menu_is_up()):
		screens.nothing_loads()
	_no_step = _no_step + minf(seconds, 1.0) if battle.is_ == battle.Is.LOADING else 0.0
	if _no_step > STUCK:
		_no_step = 0.0
		battle.give_up_waiting()
	_next_wish -= seconds
	if _next_wish <= 0.0:
		_next_wish = 1.0
		_hear_manager()
	if _to_above > 0.0 and battle.is_ == battle.Is.RUNNING and eye != null and eye.rights != null:
		_go_above(seconds)
	if screens.together_is_open() and menu.menu_is_back():
		screens.close_together()
	if screens.page_is_open() and menu.menu_is_back():
		screens.close_page()
	# The game brought its menu back by itself, for example for an invitation. What isn't saved is kept.
	if editor.is_open() and not walk.is_open() and battle.is_ == battle.Is.IDLE and menu.menu_is_back():
		editor.close()


# While somebody looks at the Scenarios page, the second program gets ready (docs/second-program.md).
func _keep_second_ahead() -> void:
	if (screens.page_is_open() and not editor.is_open() and not _online() or battle.is_ == battle.Is.LOADING) and battle.wants_second.call():
		battle.second.keep_ahead()
	else:
		battle.second.forget_ahead()


# An invitation can lead straight into a match, without the menu in between. Nothing of ours may lie over it.
# Maps and battles that we started ourselves don't count. What isn't saved is kept.
func _make_room() -> void:
	var in_lobby: bool = _online()
	var called: bool = in_lobby and not _was_online
	_was_online = in_lobby and _was_online
	if walk.is_open() or battle.is_ != battle.Is.IDLE or online.is_in() or not (called or api.is_in_match()):
		return
	if editor.is_open() or screens.page_is_open() or screens.together_is_open():
		_note("Closed the window of The Scenario Box, because a lobby or match began.")
		editor.close()
		screens.close_page()
		screens.close_together()
		menu.give_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY and is_processing() and not menu.works:
		menu.open()


# --- Gods Eye View -----------------------------------------------------------------------------

# Whether somebody's role has a side, but nobody there to lead.
func _only_above(who) -> bool:
	return _part("online/cast.gd").only_from_above(battle.scenario(), eye.desk.seat_of(who))


# Without it everything else works as before.
func _add_eye() -> void:
	var script := _part("gods_eye/mode.gd")
	if script == null:
		return
	eye = script.new()
	eye.alone = func() -> bool: return not _playing.has("others") and not _playing.has("guest") and not _online() and (eye.skirmish == null or eye.skirmish.is_alone())
	eye.own_side = func() -> String: return battle.scenario().get("seats", {}).get("host" if battle.is_adopted() else str(_playing.get("seat", "")), {}).get("side", "")
	eye.only_above = _only_above
	eye.settings = settings
	eye.home = api.mod_dir
	eye.api = api
	eye.key = _eye_key
	add_child(eye)
	if not eye.setup(_part, battle, words_list):
		eye.queue_free()
		eye = null
		return
	if eye.rights != null:
		eye.rights.online = online
	if eye.commander != null:
		eye.commander.asked.connect(screens.eye_asked)
	battle.above = eye.save
	eye.log_line.connect(_note)
	online.watch(eye)
	online.eye.looks_down = func() -> bool: return _above() != null and _above().is_open()
	online.eye.not_yours.connect(func() -> void: screens.tell_briefly(screens.look.say("eye.not_yours")))
	screens.signs_there = func() -> Array: return _above().view.signs_there() if _above() != null and _above().view != null else []
	eye_screen = _screen_for(eye)
	if eye_screen == null:
		return
	eye.told.connect(func(message: Dictionary) -> void:
		# Whoever plays their first mission has enough to learn, so its key isn't named before they have seen an end.
		if message.get("m") != "hint" or library.has_played():
			eye_screen.show_message(message))


func _screen_for(mode: Node) -> Node:
	var panel := _part("screens/gods_eye/panel.gd")
	if panel == null:
		return null
	var out: Node = panel.new()
	add_child(out)
	out.setup(mode, screens.look)
	out.said.connect(mode.hear)
	out.covers_goals.connect(screens.cover_goals)
	out.wants_list.connect(func() -> void: _said({"m": "eye_card"}))
	out.covers_top.connect(screens.top_is_taken)
	out.keys_elsewhere = screens.answers_with_keys
	out.covers_bottom.connect(screens.bottom_is_taken)
	out.calls_for = screens.call_for
	out.mission = screens.for_above
	return out


# Gods Eye View for windows that don't hold the battle: what such a window asks, and this one if it is one. Only with the way between windows and battle (online/joining.gd).
func _add_far_eye() -> void:
	if online.joining == null or eye == null:
		return
	var here := _part("gods_eye/at_battle.gd")
	if here != null and eye.rights != null:
		var part = here.new()
		if part.setup(eye, _part):
			online.joining.add(part)
	var script := _part("gods_eye/far.gd")
	if script == null:
		return
	var way = online.joining.window
	far_eye = script.new()
	far_eye.settings = settings
	far_eye.alone = func() -> bool: return battle.is_ == battle.Is.APART and not _playing.has("others")
	far_eye.home = api.mod_dir
	far_eye.key = _eye_key
	far_eye.number_of = func(unit) -> int: return way.wire.number_of(unit) if way.wire != null else 0
	far_eye.unit = func(number: int): return way.wire.unit(number) if way.wire != null else null
	far_eye.words = func(text) -> String: return _reader.words(text) if _reader != null else str(text)
	far_eye.survey = battle.maps.survey_now
	add_child(far_eye)
	var screen: Node = _screen_for(far_eye) if far_eye.setup(way, battle.field, battle.land, _part, words_list) else null
	if screen == null:
		far_eye.queue_free()
		far_eye = null
		return
	far_eye.log_line.connect(_note)
	far_eye.told.connect(screen.show_message)
	far_eye.showed.connect(func(on: bool) -> void: if on: screens.eye_opened())
	online.joining.add(self)


# From online/joining.gd: this window belongs to a battle now, and doesn't any more.
func window_begins(_way, scenario: Dictionary) -> void:
	if not _is_far():                      # the host's own window has the mode itself
		return
	far_eye.begin(scenario)
	if _playing.has("guest") and online.room.cast.only_from_above(scenario, str(_playing.get("seat", ""))):
		_rise_once_in(scenario)


# Whoever leads nobody has nothing to do on the ground, so their view opens by itself, as soon as this window is in the battle.
func _rise_once_in(scenario: Dictionary) -> void:
	while far_eye != null and is_same(far_eye._scenario, scenario):
		if online.match_.is_ready() and far_eye.is_near():
			return far_eye.open_by_itself()
		await get_tree().process_frame


func window_ends(why: String) -> void:
	far_eye.end(why)


# Whether the battle on the screen runs elsewhere: at a friend's, or in the second program.
func _is_far() -> bool:
	return _playing.has("guest") or battle.is_ == battle.Is.APART


# Gods Eye View as this window has it at the moment, or null.
func _above() -> Node:
	return far_eye if far_eye != null and _is_far() else eye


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
	eye_card.chose.connect(eye.skirmish.choose)
	eye.skirmish.changed.connect(_show_eye_card)
	settings.changed.connect(func(_key: String) -> void: eye_card.build_anew())


func _show_eye_card() -> void:
	eye_card.show_state(eye.skirmish.look())


# The key the player chose, or else the first one that no other mod has asked DefiladeSE for. Never F6, which answers questions.
# Home and F10 come last, because Defilade uses them itself: for a look into buildings and, since 0.1.275, for the light.
func _eye_key() -> String:
	var chosen: String = settings.value("eye_key")
	if chosen != "auto":
		return chosen
	var taken := []
	var all = api.get_se().get("registered_hotkeys")
	for x in all if all is Array else []:
		if x is Dictionary and x.get("mod_id") != api.mod_id:
			taken.append(OS.get_keycode_string(int(x.get("keycode", 0))))
	for n in ["F7", "Insert", "F5", "Home", "F10"]:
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
	if not eye.is_near() and not online.is_guest() and battle.is_ != battle.Is.APART or battle.field.pause_menu_is_open():
		return
	var writes := get_viewport().gui_get_focus_owner()
	if (writes is LineEdit or writes is TextEdit) and event.keycode in [KEY_HOME, KEY_INSERT]:
		return                             # these belong to the text
	if _playing.has("guest") and far_eye == null:
		return screens.tell_briefly(screens.look.say("eye.only_host"))
	get_viewport().set_input_as_handled()
	if battle.is_ == battle.Is.APART and far_eye == null:
		return
	if _is_far():
		return far_eye.toggle(event.shift_pressed)
	if not eye.is_open() and eye.rights != null:
		var may: Dictionary = eye.rights.now()
		if not may.on and may.get("can_ask", false):
			screens.offer_eye(may.why)
			return
	if not eye.is_open() and eye_card != null and eye.skirmish.is_far():
		return eye_card.tell(eye.skirmish.look_far())
	_to_above = 0.0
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
					_to_choose = [place.folder, wish.scenario]
					_choose_wanted()
					break
		"edit":
			menu.open()
			_edit_wanted(wish)
		"lobbies":
			menu.open()
			_said({"m": "together"})
		"find":
			# Steam does one search at a time, and a new one ends the last. So only while the game isn't after a lobby itself.
			if online.look() == "" and online.lobby.why_not() == "":
				online.hear({"m": "find"})


# A mission of the player's own can have the same id as the mod they made of it, so the manager says which one is meant.
# Anything else opens as a copy. Without it the page stays, which shows what there is.
func _edit_wanted(wish: Dictionary) -> void:
	for place in _folders():
		if library.id_of(place.folder) == wish.pack and place.get("mine", false) == wish.mine:
			_said({"m": "edit", "pack": place.folder, "scenario": wish.scenario, "copy": not wish.mine})
			return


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
			_note("\"%s\" from another player was deleted, because it wasn't played for a long time or there was too much." % title)
		shelf.clean_up()
	_show_page()
	_tell_waiting()


func _show_page() -> void:
	_page_is = _folders_now()
	_fill_page(true)


func _fill_page(wait := false) -> void:
	var gone: Array = battle.field.missing()
	if not screens.page_is_open():
		screens.tell_notice(_notice(gone.is_empty()))
		_tell_radio()
		_tell_dismount()
	screens.show_page(library.entries(_folders() + _received(), _running().keys(), wait),
		"" if gone.is_empty() else "Defilade has changed, and The Scenario Box needs an update before it can start battles again. Look for a newer version where you got this one.")
	if screens.saves_are_open():
		screens.show_saves(library.all_saves(screens._entries))


# Packs are checked beside the game (format/check_job.gd), and the page or window hears of each that is done.
func _go_on_checking() -> void:
	var page: bool = screens.page_is_open()
	if not page:
		_to_choose = []
		_to_start = {}
	_prepare_page()
	if not page and not screens.together_is_open() and not _prepares:
		library.rest(not online.is_playing())        # a match may be waiting for its pack
	_news = library.tick() or _news
	if not _news or Time.get_ticks_msec() < _next_fill and not _is_awaited():
		return
	_news = false
	var from := Time.get_ticks_msec()
	if page:
		_fill_page()
		_choose_wanted()
		if not _to_start.is_empty() and library.checked(_place_of(_to_start.pack)) != null:
			_start(_to_start)
	elif screens.together_is_open():
		screens.renew_together(library.entries(_folders() + _received(), _running().keys(), false))
	# With many packs one is done in every other picture, and showing them all takes longer than a picture. So most pictures stay free for it.
	var now := Time.get_ticks_msec()
	_next_fill = now + mini((now - from) * 8, 1000) if library.is_busy() else 0


# Whether the player waits for just the pack that is ready now, or for the last one.
func _is_awaited() -> bool:
	return not library.is_busy() or not _to_start.is_empty() and library.checked(_place_of(_to_start.pack)) != null \
		or not _to_choose.is_empty() and library.checked(_place_of(_to_choose[0])) != null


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


# Whether we can be heard. Asked when the page opens, not at the start of the game: Radio may start after us.
func _tell_radio() -> void:
	var trouble: String = radio.trouble() if screens.plays_by_radio() else ""
	screens.steer.use(radio.now() if screens.plays_by_radio() else null)
	if trouble == "no_screen":
		trouble = ""
	screens.know_radio({} if trouble == "" else {"trouble": trouble, "version": radio.version(), "address": radio.PAGE, "folder": api.mod_dir.trim_suffix("/").get_base_dir()})


# Whether Dismount is there, for the page and the briefing. Nobody is kept from playing without it.
func _tell_dismount() -> void:
	if not _ask_dismount():
		return
	var trouble: String = dismount.trouble()
	screens.know_dismount({} if trouble == "" else {"trouble": trouble, "version": dismount.version(), "address": dismount.PAGE, "folder": api.mod_dir.trim_suffix("/").get_base_dir()})


# Nobody needs it before the page or a battle, so the main menu doesn't wait for it.
func _ask_dismount() -> bool:
	if dismount == null and _part("game/dismount.gd") != null:
		dismount = _part("game/dismount.gd").new()
		dismount.setup(api)
		dismount.changed.connect(_tell_dismount, CONNECT_DEFERRED)
	return dismount != null


# In every frame, by what goes on now, so that no way out of a battle can forget to give it back.
func _keep_dismount() -> void:
	if not walk.is_open() and battle.is_ == battle.Is.IDLE and online.match_.is_ == online.match_.Is.IDLE:
		if dismount != null:
			dismount.let_go()
		return
	if not _ask_dismount():
		return
	if walk.is_open():                     # the game counts that as a match, but nobody is there to get out
		dismount.keep(true)
	elif battle.is_ != battle.Is.IDLE:
		dismount.keep(not battle.has_dismount(), battle.may_choose)
	else:
		dismount.keep(not online.match_.has_dismount, online.eye.may_choose)


# Somebody in the editor wants to listen to something, and nobody plays it.
func _tell_unheard() -> void:
	var trouble: String = radio.trouble()
	if trouble in ["missing", "off", "old", "broken"]:
		editor.tell(screens.look.say("radio.%s.line" % trouble))


# The one thing worth saying above the list, "" for nothing. The worst comes first.
func _notice(battles_work: bool) -> String:
	var text := ""
	var from := Time.get_ticks_msec()
	var off: Dictionary = health.gone()
	if not _unknown.has("looked"):
		_unknown["looked"] = true
		diary.note("Looked at Defilade %s in %d ms, mark %s" % [battle.maps.version(), Time.get_ticks_msec() - from, health.mark()])
	for part in off:
		if not _unknown.has(part):
			_unknown[part] = true
			_note("Off in this version of Defilade: %s. Missing: %s" % [part, ", ".join(off[part])])
	var other := _other_copy()
	if not other.is_empty():
		text = screens.look.say("care.two_newer" if other.newer else "care.two", other)
	elif diary.stopped_in != "":
		text = screens.look.say("care.stopped", {"what": diary.stopped_in})
	elif not off.is_empty() and battles_work:
		text = screens.look.say("care.gone", {"parts": ", ".join(off.keys().map(func(p): return screens.look.say("care.part." + p)))})
	elif health.is_new():
		text = screens.look.say("care.new")
	return "" if text == _hidden_notice else text


# Whoever puts a new copy beside the old one, instead of in its place, goes on playing the old one and can't know: DefiladeSE
# takes the first it finds. {} if there is none in another version, or else {here, old, there, new, newer}.
func _other_copy() -> Dictionary:
	if _unknown.has("other_copy"):
		return _unknown.other_copy
	_unknown["other_copy"] = {}
	var ours: String = str(words_list.get("box_version", ""))
	var places = api.get_se().get("mod_search_dirs")
	for place in places if places is Array else []:
		for folder in _copies_in(str(place), 0):
			var version := str(library.mod_in(folder).get("version", "")).left(24)
			if version != ours and _unknown.other_copy.is_empty():
				_unknown.other_copy = {"here": api.mod_dir, "old": ours, "there": folder, "new": version, "newer": _part("share/versions.gd").compare(version, ours) > 0}
				_note("Another copy of The Scenario Box, version %s, isn't used." % version)
	return _unknown.other_copy


# Other folders with our id, as deep as DefiladeSE looks. Never into other mods.
func _copies_in(place: String, depth: int) -> Array:
	var out := []
	for n in DirAccess.get_directories_at(place):
		var folder := place.path_join(n)
		if FileAccess.file_exists(folder.path_join("mod.json")):
			if folder.simplify_path() != str(api.mod_dir).simplify_path() and str(library.mod_in(folder).get("id", n)) == api.mod_id:
				out.append(folder)
		elif depth < 2 and not n.begins_with(".") and not n in ["DefiladeSE", "dumps", "__MACOSX"]:
			out.append_array(_copies_in(folder, depth + 1))
	return out


# How the scenario that is being played or started is called.
func _title_now() -> String:
	if _reader == null or not _reader.scenarios.has(_playing.get("scenario", "")):
		return ""
	return _reader.words(_reader.scenarios[_playing.scenario].get("title", _playing.scenario)).left(80)


# What a report says was going on when the game stopped. "" while nothing of ours is.
func _going_on() -> String:
	var title := "\"%s\"" % _title_now() if _title_now() != "" else ""
	if battle.is_ != battle.Is.IDLE:
		return "%s, %s%s" % [title, {battle.Is.LOADING: "loading", battle.Is.READY: "before its start", battle.Is.LEAVING: "leaving"}.get(battle.is_, "the battle"),
			", with other players" if _playing.has("others") else ", from the editor" if _playing.has("test") else ""]
	if _playing.has("guest"):
		return title + ", as a guest of another player"
	if walk.is_open():
		return "the walk over a map"
	if editor.is_open():
		return "the editor"
	return "a lobby of The Scenario Box" if online.is_in() else ""


# Only versions, mods and our own notes. Nothing that names the player.
func _report() -> String:
	var se = api.get_se()
	var mods := _running()
	var off: Dictionary = health.gone()
	var card := RenderingServer.get_video_adapter_name()
	return diary.report([
		["The Scenario Box", api.load_json("mod.json", {}).get("version", "?")],
		["Defilade", battle.maps.version()],
		["DefiladeSE", se.get_script().get_script_constant_map().get("SE_VERSION", "") if is_instance_valid(se) and se.get_script() != null else ""],
		["System", "%s, %s, %d cores, %s" % [OS.get_name(), OS.get_processor_name(), OS.get_processor_count(), card]],
		["Language", TranslationServer.get_locale()],
		["Defilade - Radio", "%s %s" % [radio.version(), radio.trouble()]],
		["Dismount", "%s %s" % [dismount.version(), dismount.trouble()] if _ask_dismount() else ""],
		["Mark of the game", health.mark()],
		["Off in this version", "; ".join(off.keys().map(func(p): return "%s (%s)" % [p, ", ".join(off[p])]))],
		["Other mods", ", ".join(mods.keys().filter(func(id): return id != api.mod_id).map(func(id): return "%s %s" % [id, mods[id].manifest.get("version", "")]))],
	])


# Somebody who comes back to the game may have put a scenario into the mods folder or mended one, also the one that a lobby needs.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_processing() and screens.page_is_in_front() and _folders_now() != _page_is:
		_show_page()
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_processing() and online != null and online.room != null and online.room.role == "guest":
		online.room.look_anew()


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
		"start", "continue":
			_start(message)
		"check":
			library.want(_place_of(message.pack))
			_fill_page()
		"check_not":
			if _to_start.get("pack", "") == message.pack:
				_to_start = {}
			library.skip(message.pack)
			_fill_page()
		"forget":
			_forget(message)
		"saves":
			screens.show_saves(library.all_saves(screens._entries), [message.pack, message.scenario])
		"save":
			_save(message.get("new", false))
		"build":
			_open_editor()
		"edit":
			_open_editor()
			editor.open_file(message.pack, message.scenario, message.copy)
		"together":
			screens.close_page()
			_open_together()
			if message.has("slot"):
				screens.pick_together(message.pack, message.scenario, message.slot)
		"keep_work":
			var kept: Dictionary = eye.keep.act_keep({"a": "keep", "how": "start"}) if eye != null and eye.keep != null else {"ok": false, "why": ""}
			screens.show({"m": "kept", "good": kept.ok, "text": kept.get("text", kept.get("why", ""))})
		"copy_report":
			DisplayServer.clipboard_set(_report())
		"notice_hidden":
			diary.stopped_in = ""
			_hidden_notice = _notice(true)
		"tips":
			manager.want_tips(message.on)
		"look_at":
			battle.field.look_at(Vector3(message.spot[0], message.spot[1], message.spot[2]))
		"copy_mods":
			DisplayServer.clipboard_set(manager.list_text(message.name, message.list))
		"together_closed":
			screens.close_together()
			_open_page()
		"read_briefing":
			_read_briefing(str(message.seat))
		"game_page":
			# The game's own page has the password and who may stay. Our button leads back here.
			screens.close_together()
			menu.give_back()
		"find", "open", "choose", "join", "leave_lobby", "invite", "say", "sit", "cast", "level", "from_start", "who_picks", "ready_mark", "eye_parts", "eye_who", "eye_answer", "start_together", "go_in", "remove", "get", "get_not", "get_media", "compare_mods":
			if message.m == "level":
				_pick_level(online.room.pack, online.room.scenario, _reader_for(online.room.pack), message.level)
			if message.m == "eye_who" and online.is_playing():
				return _give_eye(message)
			online.hear(message)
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
			if message.m == "again" and message.has("level") and not _playing.has("others"):
				# It stays chosen, on the page too. The player reads there which one it is.
				_pick_level(_playing.pack, _playing.scenario, _reader, message.level)
				_playing["chosen"] = _playing.get("chosen", {}).merged({"difficulty": message.level}, true)
			if not _said_online(message):
				battle.hear(message)
			if message.m == "begin" and _to_above and battle.is_ == battle.Is.APART and far_eye != null:
				_to_above = false
				far_eye.open_by_itself()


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
	if not editor.load_all():
		_note_error("A part of the editor is missing or broken. Install The Scenario Box again.")
		return screens.tell_page({"text": screens.look.say("editor.broken")})
	screens.close_page()
	screens.look.share(editor.look)
	editor.map_look = settings.value("map_look")
	editor.wants_beside = settings.value("map_beside")
	_open_atlas()
	editor.photos = photos
	_was_online = _online()
	editor.examples = _folders().map(func(place): return place.folder).filter(func(folder): return not folder.begins_with(MINE))
	editor.open()


func _edit_said(message: Dictionary) -> void:
	match message.m:
		"settings", "roll", "survey":
			battle.maps.hear(message)
		"map_look":
			settings.put("map_look", message.to)
		"beside":
			settings.put("map_beside", message.on)
		"play":
			_play_from_editor(message)
		"walk":
			walk.use(editor.edits(), editor.stage())
			walk.hear(message)
		_:
			walk.hear(message)


# The World Editor opens the same map without the game (docs/world-editor.md). A copy that can't be written costs nothing here.
func _keep_copy(map: Dictionary, survey: Dictionary) -> void:
	_open_atlas()
	atlas.keep(map, survey)


func _open_atlas() -> void:
	if atlas.map_data == null:
		atlas.setup(editor.map_data())
		atlas.sign(str(api.load_json("mod.json", {}).get("version", "")), battle.maps.version())


func _keep_picture(map: Dictionary, picture: Image) -> void:
	photos.keep(map, picture)
	editor.hear({"m": "pictured"})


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
	if _reader.scenarios[message.scenario].get("seats", {}).has(message.get("seat", "")):
		_playing["seat"] = message.seat
	if message.has("from"):
		_playing["from"] = message.from
		_playing.chosen.merge(message.get("chosen", {}), true)
	# What the missions before have left behind, if the maker tries one of a campaign.
	_playing.merge(message.get("before", {}))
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
		"seconds": how.get("seconds", 0.0), "never_ran": how.get("never_ran", []), "waited": how.get("waited", {}), "fell": how.get("fell", {}), "there": how.get("there", {}), "goals": how.get("goals", {}),
		"ending": how.get("ending", ""), "remember": how.get("remember", {}), "people": how.get("people", {}), "log": how.get("log", [])})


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
	if battle.is_ != battle.Is.IDLE:
		return                             # pressed once more while the first one is on its way
	# A lobby or a match of others is never touched.
	if not message.has("others") and (_online() or api.is_in_match()):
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
		_playing["chosen"] = {"difficulty": _level_of(message.pack, message.scenario, _reader)}.merged(message.get("picks", {}))
	if not from_others.is_empty():
		_playing["absent"] = from_others.absent
		store.played(from_others.key)
	_playing["id"] = library.id_of(message.pack)
	if message.has("others") and message.get("slot", "") != "":
		# Everybody has the role they took in the lobby. The rest is as it was saved.
		var note: Dictionary = saves.about(_playing.id, message.scenario, message.slot)
		if note.is_empty() or not saves.is_for_lobby(note, _reader.scenarios[message.scenario]):
			return _told({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "The saved battle isn't there any more."})
		_playing.merge(note.start.merged({"seat": message.seat}, true), true)
		_playing["notes"] = true
		return battle.hear(_playing)
	if message.m == "continue":
		var slot: String = message.get("slot", library.saved_in(_playing.id, message.scenario, _reader).get("slot", ""))
		var note: Dictionary = saves.about(_playing.id, message.scenario, slot)
		if note.is_empty():
			return screens.show({"m": "problem", "pack": message.pack, "scenario": message.scenario, "text": "The saved battle isn't there any more."})
		_playing.merge(note.start, true)
		_playing["slot"] = slot
		_playing["notes"] = note.get("notes") == true
		return battle.hear(_playing)
	if not _reader.scenarios[message.scenario].get("seats", {}).has(_playing.get("seat")):
		_playing["seat"] = library.first_seat(_reader.scenarios[message.scenario])
	if not _playing.has("others") and not _playing.has("campaign"):
		_playing.merge(library.campaign().start_of(library.id_of(message.pack), _reader, message.scenario))
	battle.hear(_playing)


# The player loads a battle on the game's own page, and it is one of ours. Which pack was it?
func _pack_of(story: Dictionary) -> Dictionary:
	for place in _folders() + _received():
		if library.id_of(place.folder) != story.id:
			continue
		var job: RefCounted = library.checked(place)
		var reader = library.reader_for(place.folder, place.get("absent", []))
		if reader != null and reader.scenarios.has(story.start.scenario):
			_reader = reader
			var found := {"pack": place.folder, "id": story.id, "absent": place.get("absent", []), "pace": _pace()}
			# Checked already, so the battle needn't do it again. Otherwise it does, and says what is wrong.
			if job != null and job.good and job.wrong(story.start.scenario).is_empty():
				found["reader"] = reader
			_playing = story.start.merged(found).merged({"m": "continue"})
			return found
	return {"text": "The scenario isn't there any more."}


# Only the saved battle goes. What was won stays. Without a `slot` it is the one that the page shows.
func _forget(message: Dictionary) -> void:
	if battle.is_ != battle.Is.IDLE:
		return
	var slot: String = message.get("slot", "")
	for e in screens._entries if slot == "" else []:
		if e.pack == message.pack and e.scenario == message.scenario:
			slot = e.get("saved", {}).get("slot", "")
	if not saves.is_slot(slot):
		return
	if not DirAccess.dir_exists_absolute(saves.folder.path_join(slot)) or await battle.field.delete_saved(saves.folder, slot):
		saves.forget_notes(slot)
		saves.forget_note(slot)
	else:
		_note_error("The saved battle couldn't be deleted.")
	if screens.page_is_open():
		_show_page()


# Where the battle being played is saved: `new` takes a free place, otherwise the one it was saved in or loaded from last.
func _save(new: bool) -> void:
	var id: String = library.id_of(_playing.get("pack", ""))
	var free: String = saves.free_slot(id, _playing.scenario)
	var last: String = _saved_now().get("slot", "")
	battle.hear({"m": "save", "slot": free if free != "" and (new or last == "") else last})


# The level that is chosen for a scenario, on the page and in a lobby.
func _level_of(folder: String, scenario: String, reader) -> String:
	return settings.level_for(reader.begins_on(reader.scenarios[scenario]), library.id_of(folder) + "/" + scenario)


func _pick_level(folder: String, scenario: String, reader, to: String) -> void:
	if reader != null and reader.scenarios.has(scenario):
		settings.pick_level(reader.begins_on(reader.scenarios[scenario]), library.id_of(folder) + "/" + scenario, to)


# A save for a lobby, or {} if nobody can go on from it with others.
func _saved_of(folder: String, scenario: String, slot: String) -> Dictionary:
	var reader := _reader_for(folder)
	if reader == null or not reader.scenarios.has(scenario):
		return {}
	var found: Array = library.saved_in(library.id_of(folder), scenario, reader).get("all", []).filter(func(one): return one.slot == slot and one.for_lobby)
	return {} if found.is_empty() else {"slot": slot, "time": found[0].time, "level": found[0].level, "seats": saves.about(library.id_of(folder), scenario, slot).get("seats", [])}


# The save of the scenario being played, if one can go on from it: the one this battle was saved in or loaded from last, or else the
# newest. `full`: there is no place for another one.
func _saved_now() -> Dictionary:
	if _playing.has("test") or _playing.has("guest") or _playing.has("others") and _reader.scenarios[_playing.scenario].get("saved_as") != "notes":
		return {}
	var id: String = library.id_of(_playing.pack)
	var saved: Dictionary = library.saved_in(id, _playing.scenario, _reader)
	if saved.is_empty():
		return {}
	for one in saved.all:
		if one.slot == _playing.get("slot", "") and not one.changed:
			saved.merge(one, true)
	saved["full"] = saves.free_slot(id, _playing.scenario) == ""
	return {} if saved.changed and not saved.full else saved


func _told(message: Dictionary) -> void:
	_no_step = 0.0
	# A skirmish that Gods Eye View took over. Only the screens for messages come up: there is no story, no page and no progress.
	if message.m == "adopted":
		_playing = {"pack": "", "scenario": "skirmish", "seat": "host", "skirmish": true}
		return screens.begin_scenario({"pack": "", "scenario": "skirmish", "data": battle.scenario(), "people": {}, "seat": "host", "alone": true, "host": true,
			"builds": true, "testing": false, "words": battle.words, "picture": func(_file): return null, "units": _unit_names(), "plan": {}, "where": battle.where})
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
		"ready":
			_next = {}                   # that of the battle before
		"saved":
			if message.good:
				_playing["slot"] = message.slot
				own["full"] = _saved_now().get("full", false)
				if _playing.has("others"):
					online.room.saved_in(message.slot)
		"loading":
			own = {"pack": _playing.get("pack", ""), "scenario": _playing.get("scenario", ""), "title": _title_now()}
			# The checks are behind us: now the page can go.
			if message.part == "map":
				own["hides"] = true              # beneath the game's own picture, so that nothing shows in between when that goes
				screens.close_page()
				screens.close_together()
				if _playing.has("test"):
					editor.step_aside()
			if message.part == "placing":
				screens.close_page()
				_begin_screens(not _playing.has("others"))
		"end":
			# A try from the editor is no progress. The closing screen comes all the same.
			if not _playing.has("test") and not screens.on_no_side():      # nothing was won or lost for them
				own = _remember(message)
				var saved := _saved_now()
				if not saved.get("changed", true) and not _playing.has("others"):
					own["saved"] = saved.time
			if _playing.has("others"):
				own["played"] = online.room.who_played()
				# After a victory there is nothing to go on with. After a defeat the lobby offers the save once more.
				if message.get("result") == "won" if screens.on_no_side() else screens.how_it_ended(message)[1]:
					online.room.saved_in("")
			# Everybody reads what the host changed from above. Only the host can keep it.
			if eye != null and eye.keep != null and eye.keep.has_work():
				message = message.duplicate()
				message["above"] = eye.keep.lines()
				own["keep"] = true
		"achievement":
			own = _earned(message)
		"left":
			_left(message)
		"problem":
			_problem(message)
			return
	if message.m in ["ready", "continued"]:
		var role: Dictionary = battle.scenario().get("seats", {}).get(str(_playing.get("seat", "")), {})
		_to_above = OPENS_FOR if not _playing.has("guest") and role.has("gods_eye") and battle.leads_nobody(str(_playing.get("seat", ""))) else 0.0
	if message.m == "end" and _was_helped():
		message = message.merged({"helped": true})
		if online != null and online.is_playing() and not online.helped_by().is_empty():
			message["helped_by"] = online.helped_by()
	if not online.pass_on(message, str(_playing.get("seat", "")), battle.scenario().get("seats", {})):
		return
	if not screens.show(message.merged(own)) and not _unknown.has(message.m):
		_unknown[message.m] = true
		_note("The screens don't know the message \"%s\"." % message.m)


# Whoever has a role from above and leads nobody has nothing else to do in the battle, so it begins up there. What keeps it from
# opening is only said if it goes on, and a key press goes first, as `open_by_itself` in gods_eye/far.gd does for a joined window.
func _go_above(seconds: float) -> void:
	var before := _to_above
	_to_above -= seconds
	if eye.is_open():
		_to_above = 0.0
	elif ceili(_to_above) < ceili(before) or before == OPENS_FOR:          # at once, then every second
		var why: String = eye.open()
		if why == "":
			_to_above = 0.0
		elif _to_above <= 0.0:
			screens.tell_briefly(why)


func _was_helped() -> bool:
	return eye != null and eye.used


# Writes the result down. Gives what the closing screen says besides, only on this player's screen: the others have a record of their own.
func _remember(message: Dictionary) -> Dictionary:
	var mine: Array = screens.how_it_ended(message)
	var id: String = library.id_of(_playing.pack)
	var own := {"record": library.record(id, _playing.scenario, _reader, mine[0], mine[1], float(message.seconds), _was_helped())}
	_next = (library.named_next(_playing, _reader, screens._entries) if mine[1] else {}) if _playing.has("others") else library.next_mission(_playing, _reader, mine[0], mine[1], message.get("remember", {}), screens._entries, message.get("people", {}))
	if not _next.is_empty():
		own["next"] = _next.title
		for e in screens._entries:
			if e.pack == _next.pack and e.scenario == _next.scenario:
				own["next_is"] = e
	if not _playing.has("others"):
		var over: Dictionary = library.campaign_over(_playing, _reader, mine[0], mine[1], message.get("remember", {}), message.get("people", {}))
		if not over.is_empty():
			own["over"] = over
	var level: String = str(_playing.get("chosen", {}).get("difficulty", "")) if not _reader.levels(_reader.scenarios[_playing.scenario]).is_empty() else ""
	if not library.remember(id, _playing.scenario, mine[0], mine[1], float(message.seconds), level, _was_helped()):
		_note_error("Your progress couldn't be saved. Is the disk full? What was saved before is still there.")
	# After the mission itself, so that the page takes the campaign for what was played last.
	if not _playing.has("others"):
		own.merge(_keep_campaign(id, mine, message.get("remember", {}), message.get("people", {})))
	return own


# Writes an achievement down if it is this player's. Everybody keeps their own, also in a match that somebody else hosts.
func _earned(message: Dictionary) -> Dictionary:
	if _playing.has("test") or _reader == null or not _playing.has("scenario") or not screens.is_mine(message.get("for")):
		return {}
	var how: String = library.earn(library.id_of(_playing.pack), _playing.scenario, _reader, str(message.get("achievement")))
	if how == "failed":
		_note_error("Your progress couldn't be saved. Is the disk full? What was saved before is still there.")
	return {"new": true} if how == "new" else {}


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
		_note_error("How far you are in the campaign couldn't be saved. Is the disk full? What was saved before is still there.")
	return {}


func _begin_screens(alone := true, host := true) -> void:
	var data: Dictionary = _reader.for_play(_playing.scenario, str(_playing.get("campaign", "")), _playing)
	screens.eye_key = _eye_key()
	media.forget()             # the maker may have changed a file since the last time
	var tracks := []
	for one in ([] if heard.by_radio else data.get("music", {}).values()) + data.get("sounds", {}).values():
		tracks.append_array(one.get("files", [one.get("file")]))
	heard.of(media).prepare(_reader, tracks)          # now, while the player waits anyway
	screens.begin_scenario({"pack": _playing.pack, "scenario": _playing.scenario, "data": data, "people": data.get("people", {}), "shared": _shared_people(_reader),
		"seat": _playing.seat, "alone": alone, "host": host, "host_name": online.host_name(), "testing": _playing.has("test"), "level": str(_playing.get("chosen", {}).get("difficulty", "")), "may_save": battle.may_save if host else Callable(), "needs_map": battle.again_needs_map if host else Callable(), "saved": _saved_now().get("time", -1.0), "full": _saved_now().get("full", false), "words": _reader.words, "picture": _picture, "sound": func(file): return heard.of(media).sound(_reader, file), "sounds_soon": func(files): heard.soon(media, _reader, files), "sound_bytes": func(file): return _reader.bytes.bind(file), "sound_clip": func(file): return _reader.clip(file).merged({"seconds": _reader.sound_seconds(file)}),
		"sound_seconds": func(file): return heard.of(media).seconds(_reader, file), "sound_kinds": _reader.words_list.get("sound_kinds", {}).get("of", {}), "units": _unit_names(), "plan": library.plan_of(library.id_of(_playing.pack) + "/" + _playing.scenario, data, _playing.seat, _reader.words, _roles_taken(alone)),
		"where": battle.where if host else online.match_.where, "can_look": battle.field.can_look()})
	if not alone:
		online.show_again()


func _shared_people(reader) -> Array:
	var all: Variant = reader.pack.get("people")
	return all.keys() if all is Dictionary else []


# For somebody who waits in a lobby. `seat`: the role they are looking at.
func _read_briefing(seat: String) -> void:
	var reader = online.room.reader()
	if reader == null or not reader.scenarios.has(online.room.scenario):
		return
	var data: Dictionary = reader.for_play(online.room.scenario)
	if not data.get("seats", {}).has(seat):
		seat = library.first_seat(data)
	screens.read_briefing({"pack": reader.folder, "scenario": online.room.scenario, "data": data, "people": data.get("people", {}), "shared": _shared_people(reader), "seat": seat, "words": reader.words,
		"picture": _lobby_picture, "units": _unit_names(), "plan": library.plan_of(library.id_of(reader.folder) + "/" + online.room.scenario, data, seat, reader.words, online.room.cast.roles.keys())})


# The roles with a player. The men of the others fall to somebody else.
func _roles_taken(alone: bool) -> Array:
	return [_playing.seat] if alone else online.room.cast.roles.keys()


func _unit_names() -> Dictionary:
	var out := {}
	for n in words_list.get("units", {}):
		out[n] = language.again(words_list.units[n].get("says", n))
	return out


# A mod that plays along leads on to another map: like "Next", without a closing screen.
func _travel(to: Dictionary) -> void:
	var along := {"carry": to.carry, "windows": to.windows}
	_next = {"pack": _playing.pack, "scenario": to.scenario, "title": _reader.words(_reader.scenarios[to.scenario].get("title", to.scenario))}
	if _playing.has("others"):
		_next["along"] = along
	else:
		_next.merge(along)
		if _reader.scenarios[to.scenario].get("seats", {}).has(_playing.get("seat", "")):
			_next["seat"] = _playing.seat
		var level: String = str(_playing.get("chosen", {}).get("difficulty", ""))
		if level in _reader.levels(_reader.scenarios[to.scenario]):
			_next["chosen"] = {"difficulty": level}
	battle.hear({"m": "leave", "then": "next"})


func _left(message: Dictionary) -> void:
	screens.end_scenario()
	if message.then == "again" and far_eye != null and battle.is_ == battle.Is.APART:
		far_eye.begin(battle.scenario())           # the battle begins anew over there, and this window stays on its way
	heard.forget()
	media.forget()                       # its music alone can be 100 MB
	# Whoever comes back from the end of a mission finds the next one of the campaign chosen, not the one they have just played.
	# The same goes for whoever begins the next one and leaves its briefing.
	if not _next.is_empty() and (message.then == "next" or message.then in ["page", "menu"] and _next.has("campaign") and not _next.get("anew", false)):
		screens.come_back_to(_next.pack, _next.scenario)
	if message.then == "loaded":
		# The player's own battle comes next. What isn't saved in the editor is kept.
		if _playing.has("others"):
			online.battle_over()
		_playing = {}
		return editor.close()
	if _playing.has("test"):
		if message.then != "again":
			_back_to_editor()
		return
	if _playing.has("others"):
		online.battle_over()
		if message.then in ["page", "together", "next"] or online.is_in():
			_open_together()
			# Everybody stays in the lobby, and the host has the next one chosen there.
			if message.then == "next" and not _next.is_empty():
				if _next.has("along"):
					online.room.travel(_next.pack, _next.scenario, _next.along)
				else:
					online.room.choose(_next.pack, _next.scenario)
				online.show_again()
			var why: String = online.last_words()
			if why != "":
				screens.tell_together({"m": "note", "text": why})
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
				_note_error("How far you are in the campaign couldn't be saved. Is the disk full? What was saved before is still there.")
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
	online.room.saved_of = _saved_of
	online.room.level_for = _level_of
	online.room.again = language.again
	online.log_line.connect(_note)
	online.arrived.connect(func() -> void:
		if battle.is_ == battle.Is.IDLE and not walk.is_open():
			_open_together())
	online.start.connect(_start_together)
	online.joined.connect(_joined)
	online.show.connect(func(message: Dictionary) -> void: screens.show(message.merged(_earned(message)) if message.get("m") == "achievement" else message))
	online.clock.connect(screens.tick)
	online.said_before.connect(screens.was_said)
	online.aside.connect(func(text: String) -> void: screens.tell_briefly(screens.look.again(text), 8.0))
	online.silent.connect(func(on: bool) -> void: screens.tell_briefly(screens.look.say("together.trouble.silent" if on else "together.trouble.back", {"host": online.host_name()}), 10.0 if on else 4.0))
	online.to_engine.connect(battle.hear)
	online.use(settings.value("together"))
	battle.others_in = online.may_go_on
	battle.others_lost = online.broke_off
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
	var why: String = online.look() if gone.is_empty() else "Defilade has changed, and The Scenario Box needs an update before it can start battles again. Look for a newer version where you got this one."
	screens.eye_key = _eye_key()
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
	_start({"m": "start", "pack": message.pack, "scenario": message.scenario, "seat": message.seat, "others": message.seats, "chosen": message.chosen, "slot": message.slot}.merged(message.get("along", {})))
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
			screens.show(message.merged({"title": _title_now(), "host": online.host_name()}))
		"in":
			_begin_screens(false, false)
			screens.show({"m": "loading", "part": "host"})
			if message.get("seat", _playing.get("seat", "")) == "" and not online.room.view().seats.is_empty() and online.room.eye_rights().why != "":
				screens.tell_briefly(screens.look.say("together.watching"), 12.0)
		"left":
			screens.end_scenario()
			screens.show(message)
			_playing = {}
			_open_together()
			if message.why != "":
				screens.tell_together({"m": "note", "text": message.why})
		"problem":
			_playing = {}
			_open_together()
			screens.tell_together({"m": "note", "text": message.why})
			if message.has("warning"):
				screens.show({"m": "left", "warning": message.warning})


# The host gives Gods Eye View to somebody in the middle of a battle, or takes it back. Only somebody new makes it a question.
func _give_eye(message: Dictionary) -> void:
	var asks: bool = online.room.eye.in_match() != "asked"
	var why: String = online.room.give_eye(int(message.get("number", -1)), message.get("on") == true)
	if why != "" or asks and online.room.eye.in_match() == "asked":
		screens.eye_asked(why)


# What a player does during a battle together. True if that settles it.
func _said_online(message: Dictionary) -> bool:
	if message.m == "eye_card":
		battle.field.close_pause_menu()        # its menu would lie over the card
		screens.eye_card()
		return true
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
	if message.m == "leave" and _playing.has("others") and battle.is_ == battle.Is.LOADING:
		online.stop_waiting()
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
	screens.tell_briefly(screens.look.say("eye_sign.called" if wait == 0 else "eye_sign.called_just_now", {"host": screens.who_hears(), "seconds": str(wait)}))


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
	return screens.look.face(media, _reader, file)


# Where DefiladeSE's "Mods" button lies. It is above our windows, and the player can move it or switch it off.
func _mods_button() -> Rect2:
	if not is_instance_valid(_pill):
		if _time_for_pill > Time.get_ticks_msec():
			return Rect2()
		_time_for_pill = Time.get_ticks_msec() + 2000
		var its_window = api.get_se().get("_mod_menu")
		_pill = its_window.find_child("ModDockPill", true, false) if is_instance_valid(its_window) and its_window is Node else null
	if not _pill is Control or not _pill.is_visible_in_tree():
		return Rect2()
	return _pill.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _pill.size)


# From the scenario of the lobby we are in.
func _lobby_picture(file: String) -> Texture2D:
	return screens.look.face(media, online.room.reader(), file)
