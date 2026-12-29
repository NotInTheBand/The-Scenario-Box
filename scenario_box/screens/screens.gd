extends Node
## The one door to all screens. Others call `show_page`, `begin_scenario`, `show`, `tick`
## and `close_page`, and listen to `said`. The messages are described in docs/messages.md.
##
## Nothing is decided here. What a player does goes out as a message, and only what comes
## back changes anything on the screen.

signal said(message: Dictionary)

const FILES := ["look", "around", "plan", "portrait", "page", "saves_page", "achievements_page", "briefing", "pause", "talk", "ending", "saved_war", "sheet", "signs", "together", "roles", "eye_room", "eye_sign", "tips", "manager", "testing", "add", "options", "sound", "music", "music_queue", "notice", "chime", "noises", "heard", "effects", "hearing", "sound_door", "no_radio", "steer", "radio_question"]
const AT_ONCE := ["look", "heard", "sound", "around", "effects", "hearing", "tips"]        # the rest is loaded when it is first shown, or by main.gd while the main menu stands there


## The scripts of the single screens by name, `_scripts.page`, each loaded when somebody first asks for it.
class Parts:
	var load_script: Callable
	var _made := {}

	func _get(file: StringName) -> Variant:
		if not FILES.has(String(file)):
			return null
		if not _made.has(file):
			_made[file] = load_script.call(file + ".gd")
		return _made[file]


## Shows a place that the story points to. The game uses F3, F4, F8 and F11, and F6 belongs to talk.gd.
const LOOK_KEY := KEY_F5
const LOOK_FOR := 20.0         # seconds of battle that a place to look at stays
const SHOWS_FIELD := ["ready", "continued", "problem", "left", "end"]      # what takes the curtain away
const COMES_IN := 0.3          # seconds until the briefing covers everything
const MOST_LOOKS := 3
const MOST_READY := 60         # recordings that Radio reads before the battle

var last_look := 1.8          # how long the closing screen shows only its headline, in seconds
var look: RefCounted
## Hands out everything that plays something (heard.gd). Set it before `setup` to share it.
var heard: RefCounted
## Plays recordings and music. `sound.use(...)` takes the player's settings.
var sound: Node
## The folder with our own pictures. Set it before `setup`.
var art_home := ""
## Plays what a scenario lets one hear of the surroundings.
var around: Node
var effects: RefCounted            # effects.gd: sounds with a kind go through it to `around`
var _door: RefCounted
var hearing: CanvasLayer           # hearing.gd: listening as one's own character, and the marks around them
## Says which track comes when (music.gd). There while something is played.
var music: Node
## What a mission has to do with the player's radio, the mod Defilade - Radio (steer.gd). Tell it with `steer.use` whether that is there.
var steer: RefCounted:
	get:
		if steer == null:
			steer = _scripts.steer.new()
		return steer
## The lines about our mod manager, and the sheet behind them.
var tips: RefCounted
## Gives an empty little_map.gd for the land below a sketch, see plan.gd. Not set without the editor's files.
var land := Callable()
## What the player has set (settings.gd).
var settings: RefCounted
## The manager that is there, "" for none, and where to get it.
var manager_version := ""
var manager_page := ""

var _scripts: Parts
var _page: CanvasLayer
var _achievements: CanvasLayer    # those of one scenario, over the page
var _new_ones := {}           # achievement -> true: earned for the first time in this battle
var _saves: CanvasLayer       # all saves in one place, over the page
var _talk: CanvasLayer
var _taken := 0.0                    # down to where the top of the middle is taken
var _signs: CanvasLayer
var _chime: RefCounted
var _noises: RefCounted          # noises.gd, once somebody talks that way
var signs_there := Callable()    # gives the Rect2 of signs that aren't ours, so that ours make way
var marks_there := Callable()    # the same for the game's own signs of units
var two_programs := Callable()    # whether the player can choose a second program for a battle (gods_eye/solo.gd)
var in_the_way := Callable()     # a Rect2: DefiladeSE's button, which lies above everything
var eye_key := "F7"            # the key for Gods Eye View
var _eye: CanvasLayer          # Gods Eye View with others: the sign, and the question
var _looks := []                # places to look at, oldest first: {"id", "spot", "until"}
var _look_number := 0
var _now := 0.0
var _ending: CanvasLayer
var _testing: CanvasLayer      # only for a battle started from the editor
var _briefing: CanvasLayer
var _reading: CanvasLayer      # the same, read in a lobby
var _pause: CanvasLayer
## What was said and answered in this battle, for the pause: [{time, name, text, colour}].
var _said_so_far := []
var _goes_on := false            # a saved battle was just loaded, and nobody has said anything since
var _asked := {}
var _skip_briefing := false   # who starts over has just read it
var _sheet: CanvasLayer
var _together: CanvasLayer
var _manager: CanvasLayer
var _add: CanvasLayer         # the sheet for adding a scenario
var _options: CanvasLayer
var _notice := ""             # what stands above the list on the page, "" for nothing
var _radio := {}              # {trouble, version, address, folder} while we can't be heard, see `know_radio`
var _radio_hidden := false    # the player knows, and doesn't want to read it again
var _no_radio: CanvasLayer   # the sheet about Radio, or about Dismount
var _dismount := {}          # the same for our mod Dismount, see `know_dismount`
var _dismount_hidden := false
var _line_about := ""        # whom the line above the page is about: "radio", "dismount" or ""
var _wait: CanvasLayer        # one line while a battle is being made ready
var _wait_from := -1.0
var _curtain: CanvasLayer     # from Play to the briefing, wherever the game has no picture of its own
var _entries := []
## Pack and scenario that were chosen on the page last. It is there again when the page comes back, and in "Open a lobby".
var _folders_open := {}        # on the page, kept until the game closes
var _last := []
## What is being played: `pack`, `scenario`, `data` (the scenario file), `people`, `seat`, `alone`,
## `words` (Callable: "@text" to words), `picture` (Callable: file name to Texture2D or null),
## `sound` (Callable: file name to a sound or null),
## `host_name` when others are in it, `where` (Callable: "person" and a name to [x, y, z] or null, on this computer), `can_look` (whether `look_at` can be done),
## and for the briefing: `plan` (see plan.gd) and `units` (name of a kind of unit to what it is called).
var _play := {}


## `load_script` gets a file name such as "page.gd" and returns the script. `words` holds our own texts.
func setup(load_script: Callable, words: Dictionary) -> bool:
	_scripts = Parts.new()
	_scripts.load_script = load_script
	for file in AT_ONCE:
		if not _scripts.get(file) is GDScript:
			return false
	look = _scripts.look.new()
	look.words = words
	look.art_home = art_home
	if heard == null:
		heard = _scripts.heard.new()
		heard.by_radio = false           # only in a try: main.gd hands us one that knows the radio
		heard.load_part = func(file: String) -> Variant: return load_script.call(file.trim_prefix("screens/"))
	sound = heard.sound()
	sound.line_over.connect(_line_was_heard)
	add_child(sound)
	around = heard.around(sound)
	if heard.by_radio and heard.radio != null:
		heard.radio.came.connect(_use_radio)
		heard.radio.went.connect(_use_radio)
	add_child(around)
	effects = _scripts.effects.new()
	effects.around = around
	effects.ear = _listens
	hearing = _scripts.hearing.new()
	hearing.look = look
	hearing.around = around
	effects.hearing = hearing
	add_child(hearing)
	tips = _scripts.tips.new()
	tips.setup(look, show_manager)
	tips.wanted.connect(func(yes: bool) -> void: said.emit({m = "tips", on = yes}))
	return true


func _use_radio() -> void:
	steer.use(heard.radio.now() if heard.radio != null else null)


func use_settings(the_settings: RefCounted) -> void:
	settings = the_settings
	look.follow(settings)
	settings.changed.connect(func(key: String) -> void:
		look.follow(settings)
		_use_volumes()
		hearing.on = settings.value("hear_from")
		use_ears()
		# So that one hears how loud it is. A line that waits in a pause isn't lost for that.
		if key == "signals":
			_sound_for("new", true)
		elif key == "noises" and not sound.is_talking():
			sound.say_noises(_noise_maker().line(look.say("options.noises.sample"), {"kind": "mumble", "pitch": 100}, INF), "near", false))
	hearing.on = settings.value("hear_from")
	_use_volumes()


# Also in the middle of a line: nobody is left with neither words nor voice.
func _use_volumes() -> void:
	sound.use({voices = settings.value("voices"), noises = settings.value("noises"), music = settings.value("music"), sounds = settings.value("sounds"), signals = settings.value("signals"), subtitles = settings.value("subtitles")})
	if _talk != null and (sound.subtitles or not sound.is_on("voices")):
		_talk.show_words()


func _sound_for(kind: String, urgent: bool) -> void:
	if _chime == null:
		_chime = heard.chime()
	sound.signal_with(_chime.of(kind), urgent)


## The sheet with the player's settings, from the page or in a pause. What lies behind it is built anew once it closes.
func show_options() -> void:
	if settings == null or _options != null:
		return
	_options = _scripts.options.new()
	_options.look = look
	_options.settings = settings
	_options.by_radio = plays_by_radio()
	_options.two_programs = two_programs.is_valid() and two_programs.call()
	_options.closed.connect(close_options)
	_options.report.connect(func() -> void: said.emit({m = "copy_report"}))
	add_child(_options)


func close_options() -> void:
	if _options == null:
		return
	_remove(_options)
	_options = null
	if _talk == null:
		sound.let_go()               # a tone to try the volume
	if _page != null:
		var blocked: String = _page.blocked
		close_page()
		show_page(_entries, blocked)
	if _talk != null:
		_talk.restyle()
	if _signs != null:
		_signs.restyle()
	if _pause != null:
		pause(false)
		pause(true)


## What `link.gd` knows about the manager.
func know_manager(version: String, page: String, want_tips: bool) -> void:
	manager_version = version
	manager_page = page
	tips.there = version != ""
	tips.on = want_tips


func show_manager() -> void:
	close_manager()
	# As a weak reference, because the page may be filled anew meanwhile.
	var before: WeakRef = weakref(get_viewport().gui_get_focus_owner())
	_manager = _scripts.manager.new()
	_manager.look = look
	_manager.tips = tips
	_manager.version = manager_version
	_manager.address = manager_page
	_manager.closed.connect(func() -> void:
		close_manager()
		var had = before.get_ref()
		if had != null and had.is_visible_in_tree():
			had.grab_focus()
		elif _page != null:
			_page.take_focus())
	add_child(_manager)


func close_manager() -> void:
	_remove(_manager)
	_manager = null


## Where the radio on the screen has to make way for us: see `keep_room` in game/radio.gd.
func room() -> Variant:
	if page_is_open() or together_is_open() or [_briefing, _ending, _wait, _curtain].any(func(one: Variant) -> bool: return one != null):
		return true
	return _talk.places() if _talk != null else false


## Whether our sound goes through Defilade - Radio already, or still through players of our own.
func plays_by_radio() -> bool:
	return heard.by_radio


## Whether Defilade - Radio plays what we want to be heard. {} if so, or else {"trouble", "version", "address", "folder"}, as in no_radio.gd.
## It may come and go while the page or a battle is there.
func know_radio(what: Dictionary) -> void:
	var before: String = _radio.get("trouble", "")
	_radio = what
	var now: String = _radio.get("trouble", "")
	if now == before:
		return
	close_no_radio()
	_radio_hidden = false
	if _briefing != null:
		_briefing.hear(_why_unheard())
	elif _together != null:
		if now == "":
			_together.note(look.say("radio.back"), true)
		_tell_lobby()
	elif _talk != null:
		if now == "":
			_talk.show_notice(look.say("radio.came"), look.ACCENT)
		elif before == "":
			_talk.show_notice(look.say("radio.went"), look.WARN)
	elif _page != null:
		if _page.before_all != null and _line_about == "radio":
			_page.before_all.hide()
		tell_page({"text": look.say("radio.back")} if now == "" else {"text": look.say("radio.%s.line" % now), "button": look.say("radio.what"), "does": show_no_radio})


## Whether our mod Dismount is there. {} if so, or else the same as for `know_radio`. Only the page and a briefing say something about it:
## a battle goes on as before, because men get out by the game's own keys, too.
func know_dismount(what: Dictionary) -> void:
	var before: String = _dismount.get("trouble", "")
	_dismount = what
	var now: String = _dismount.get("trouble", "")
	if now == before:
		return
	_dismount_hidden = false
	if _no_radio != null and _no_radio.of == "dismount":
		close_no_radio()
	if _briefing != null:
		_briefing.tell_lack(_why_no_dismount())
	elif _page != null and _together == null and _talk == null:
		if _page.before_all != null and _line_about == "dismount":
			_page.before_all.hide()
		tell_page({"text": look.say("dismount.back")} if now == "" else {"text": look.say("dismount.%s.line" % now), "button": look.say("radio.what"), "does": show_no_dismount})


# Only a mission that has Dismount switched on lacks something without it.
func _why_no_dismount() -> String:
	return look.say("dismount.%s.mission" % _dismount.trouble) if not _dismount.is_empty() and is_same(_table(_play.get("data")).get("dismount"), true) else ""


func _why_unheard() -> String:
	return "" if _radio.is_empty() else look.say("radio.%s.line" % _radio.trouble)


# In the lobby's own place for what isn't as it should be. Only this player reads it.
func _tell_lobby() -> void:
	if not _radio.is_empty():
		_together.note(look.say("radio.lobby", {"line": look.say("radio.%s.line" % _radio.trouble)}))


func show_no_radio() -> void:
	_show_lack("radio", _radio)


func show_no_dismount() -> void:
	_show_lack("dismount", _dismount)


func _show_lack(of: String, about: Dictionary) -> void:
	if about.is_empty() or _no_radio != null:
		return
	var before: WeakRef = weakref(get_viewport().gui_get_focus_owner())
	_no_radio = _scripts.no_radio.new()
	_no_radio.look = look
	_no_radio.of = of
	for key in ["trouble", "version", "address", "folder"]:
		_no_radio.set(key, about.get(key, ""))
	_no_radio.report.connect(func() -> void: said.emit({m = "copy_report"}))
	_no_radio.closed.connect(func() -> void:
		close_no_radio()
		var had = before.get_ref()
		if had != null and had.is_visible_in_tree():
			had.grab_focus()
		elif _page != null:
			_page.take_focus())
	add_child(_no_radio)


func close_no_radio() -> void:
	_remove(_no_radio)
	_no_radio = null


func show_page(entries: Array, blocked := "") -> void:
	_entries = entries
	_remove(_ending)
	_ending = null
	if _page == null:
		_page = _scripts.page.new()
		_page.look = look
		_page.plan_script = _scripts.plan
		_page.land = land
		_page.tips = tips
		_page.manager.connect(show_manager)
		_page.options.connect(show_options)
		_page.before_all = _make_notice()
		_page.entries = entries
		_page._chosen_name = _last
		_page.folders_open = _folders_open
		_page.blocked = blocked
		_page.closed.connect(func() -> void: said.emit({m = "page_closed"}))
		_page.together.connect(func() -> void: said.emit({m = "together"}))
		_page.build.connect(func() -> void: said.emit({m = "build"}))
		_page.edit.connect(func(pack: String, scenario: String, copy: bool) -> void:
			said.emit({m = "edit", pack = pack, scenario = scenario, copy = copy}))
		_page.keep.connect(func(pack: String, yes: bool) -> void: said.emit({m = "keep", pack = pack, on = yes}))
		_page.add.connect(func() -> void: said.emit({m = "add_ask"}))
		_page.remove.connect(func(pack: String) -> void: said.emit({m = "remove_pack", pack = pack}))
		_page.go_back.connect(func(pack: String) -> void: said.emit({m = "go_back", pack = pack}))
		_page.delete.connect(func(pack: String) -> void: said.emit({m = "delete", pack = pack}))
		_page.go_on.connect(func(pack: String, scenario: String) -> void:
			said.emit({m = "continue", pack = pack, scenario = scenario}))
		_page.forget.connect(func(pack: String, scenario: String) -> void:
			said.emit({m = "forget", pack = pack, scenario = scenario}))
		_page.achievements.connect(show_achievements)
		_page.saves.connect(func(pack: String, scenario: String) -> void: said.emit({m = "saves", pack = pack, scenario = scenario}))
		if settings != null:
			_page.level_of = func(entry: Dictionary) -> String: return settings.level_for(entry.get("begins", ""), entry.get("which", ""))
			_page.level_picked.connect(func(entry: Dictionary, to: String) -> void: settings.pick_level(entry.get("begins", ""), entry.get("which", ""), to))
		_page.check.connect(func(pack: String, yes: bool) -> void: said.emit({m = "check" if yes else "check_not", pack = pack}))
		_page.play.connect(func(pack: String, scenario: String) -> void:
			var picks: Dictionary = _page.picks(pack, scenario)
			said.emit({m = "start", pack = pack, scenario = scenario}.merged({} if picks.is_empty() else {picks = picks}).merged({} if _page.seat_for(pack, scenario) == "" else {seat = _page.seat_for(pack, scenario)})))
		add_child(_page)
		return
	# Why something didn't start is still true when the list comes anew.
	for old in _page.entries:
		for entry in entries if old.has("stopped") else []:
			if entry.pack == old.pack and entry.scenario == old.scenario:
				entry["stopped"] = old.stopped
	_page.entries = entries
	_page.blocked = blocked
	_page.fill()


## One line at the top of the page, with a button that does something about it. See `notice` in page.gd.
func tell_page(notice: Dictionary) -> void:
	if _page != null:
		_page.show_notice(notice)


## The sheet for adding a scenario (add.gd). `found` is what was in the files, or {} to ask for some.
## `busy`: they are still being checked.
func show_add(waiting: Array, found := {}, busy := false) -> void:
	if _page == null:
		return
	close_manager()
	close_options()
	if _add == null:
		_add = _scripts.add.new()
		_add.look = look
		_add.waiting = waiting
		_add._found = found
		_add._busy = busy
		_add.look_at.connect(func(paths: Array) -> void: said.emit({m = "add_look", paths = paths}))
		_add.add.connect(func(chosen: Array) -> void: said.emit({m = "add", chosen = chosen}))
		_add.closed.connect(func() -> void:
			close_add()
			if _page != null:
				_page.take_focus())
		add_child(_add)
	if busy:
		_add.wait()
	elif not found.is_empty():
		_add.tell(found)


func add_is_open() -> bool:
	return _add != null


func add_failed() -> void:
	if _add != null:
		_add.failed()


func close_add() -> void:
	_remove(_add)
	_add = null


## All saves of all scenarios (saves_page.gd), in the place of the page until it is closed. `entries` as in there.
## `only_of`: [pack, scenario] whose saves come first, or []. Once more with other `entries` while it is open: something was deleted.
func show_saves(entries: Array, only_of := []) -> void:
	if _page == null:
		return
	if _saves != null:
		_saves.entries = entries
		return _saves.fill()
	close_manager()
	close_add()
	_saves = _scripts.saves_page.new()
	_saves.look = look
	_saves.plan_script = _scripts.plan
	_saves.land = land
	_saves.entries = entries
	_saves.only_of = only_of if only_of != ["", ""] else []
	_saves.blocked = _page.blocked
	_saves.closed.connect(func() -> void:
		close_saves()
		if _page != null:
			_page.take_focus())
	_saves.go_on.connect(func(entry: Dictionary) -> void:
		# The page stands there again if it can't start, and says why.
		close_saves()
		said.emit({m = "continue", pack = entry.pack, scenario = entry.scenario, slot = entry.slot}))
	_saves.with_others.connect(func(entry: Dictionary) -> void:
		close_saves()
		said.emit({m = "together", pack = entry.pack, scenario = entry.scenario, slot = entry.slot}))
	_saves.forget.connect(func(entry: Dictionary) -> void: said.emit({m = "forget", pack = entry.pack, scenario = entry.scenario, slot = entry.slot}))
	_page.hide()
	add_child(_saves)


## The achievements of one entry of the page (achievements_page.gd), in the place of the page until it is closed.
func show_achievements(entry: Dictionary) -> void:
	if _page == null or _achievements != null:
		return
	close_manager()
	close_add()
	_achievements = _scripts.achievements_page.new()
	_achievements.look = look
	_achievements.entry = entry
	_achievements.closed.connect(func() -> void:
		close_achievements()
		if _page != null:
			_page.take_focus())
	_page.hide()
	add_child(_achievements)


func close_achievements() -> void:
	if _achievements == null:
		return
	_remove(_achievements)
	_achievements = null
	if _page != null:
		_page.show()


func saves_are_open() -> bool:
	return _saves != null


func close_saves() -> void:
	_remove(_saves)
	_saves = null
	if _page != null:
		_page.show()


## Something the player should know, above the list on the page. It stays until they hide it. Say it before `show_page`.
func tell_notice(text: String) -> void:
	_notice = text


func _make_notice() -> Control:
	var made: Control = _scripts.notice.new()
	made.look = look
	_line_about = ""
	if _notice == "":
		_line_about = "radio" if not _radio.is_empty() and not _radio_hidden else "dismount" if not _dismount.is_empty() and not _dismount_hidden else ""
		if _line_about == "":
			made.free()
			return null
		var of := _line_about
		made.text = look.say("%s.%s.line" % [of, (_radio if of == "radio" else _dismount).trouble])
		made.act = look.say("radio.what")
		made.acted.connect(show_no_radio if of == "radio" else show_no_dismount)
		made.hidden_by_player.connect(func() -> void:
			set("_%s_hidden" % of, true)
			made.hide()
			_page.take_focus())
		return made
	made.text = _notice
	made.copied.connect(func() -> void: said.emit({m = "copy_report"}))
	made.hidden_by_player.connect(func() -> void:
		_notice = ""
		made.hide()
		_page.take_focus()
		said.emit({m = "notice_hidden"}))
	return made


func close_page() -> void:
	close_saves()
	close_achievements()
	close_manager()
	close_no_radio()
	close_add()
	_remove(_options)
	_options = null
	if _page != null and not _page._chosen_name.is_empty():
		_last = _page._chosen_name
	_remove(_page)
	_page = null


## Chooses a scenario on the open page. `pack` is its folder. False if it isn't in the list, perhaps because its pack is still being checked.
func choose(pack: String, scenario: String) -> bool:
	for i in _entries.size() if _page != null else 0:
		if _entries[i].pack == pack and _entries[i].scenario == scenario:
			_page.choose(i)
			return true
	return false


## Which scenario is chosen when the page opens the next time.
func come_back_to(pack: String, scenario: String) -> void:
	_last = [pack, scenario]


## The same scenarios in another language, for when the page is built the next time.
func take_entries(entries: Array) -> void:
	_entries = entries


func page_is_open() -> bool:
	return _page != null


## Nothing of ours lies over the page.
func page_is_in_front() -> bool:
	return _page != null and _saves == null and _achievements == null and _sheet == null and _manager == null and _no_radio == null and _add == null and _options == null


## The window for playing together (together.gd). `blocked`: why that isn't possible. `picture`: a file of
## the scenario in the lobby -> Texture2D or null.
func show_together(entries: Array, blocked := "", picture := Callable()) -> void:
	close_together()
	_together = _scripts.together.new()
	_together.look = look
	_together.tips = tips
	_together.roles = _scripts.roles.new()
	_together.roles.look = look
	_together.roles.portrait_script = _scripts.portrait
	_together.roles.picture = picture
	_together.roles.win = _together
	_together.eye = _scripts.eye_room.new()
	_together.eye.look = look
	_together.eye.win = _together
	_together.eye.key_name = eye_key
	_together.entries = entries
	_together.wanted = _last
	_together.with_eye = settings != null and settings.value("eye_lobby")
	_together.blocked = look.again(blocked)
	_together.said.connect(func(message: Dictionary) -> void:
		if message.m == "open" and settings != null:
			settings.put("eye_lobby", message.eye)
		said.emit(message))
	add_child(_together)
	_tell_lobby()


## Opens it where a lobby is opened, with this save chosen.
func pick_together(pack: String, scenario: String, slot: String) -> void:
	if _together != null and _together.blocked == "":
		_together.pick_save(pack, scenario, slot)


func close_together() -> void:
	close_manager()
	_remove(_reading)
	_reading = null
	_remove(_together)
	_together = null


## More packs are checked, so there may be more to open a lobby for.
func renew_together(entries: Array) -> void:
	if _together != null:
		_together.renew(entries)


func together_is_open() -> bool:
	return _together != null


## What the window shows: lobbies, room, out, note. Without a window, nothing happens.
func tell_together(message: Dictionary) -> void:
	if _together == null:
		return
	match message.m:
		"lobbies":
			_together.lobbies(message.list)
		"room":
			_together.room(message.view)
		"out":
			_together.out(look.again(message.text))
		"note":
			_together.note(look.again(message.text))


func begin_scenario(play: Dictionary) -> void:
	end_scenario()
	_play = play
	effects.kinds = _table(play.get("sound_kinds"))
	hearing.kinds = effects.kinds
	hearing.where = play.get("where", Callable())
	hearing.who = hearing.person_of(_table(play.get("data")), str(play.get("seat", "")))
	use_ears()
	_now = 0.0
	music = heard.music(sound)
	add_child(music)
	if heard.by_radio:                  # its music goes through this one. Without it, it would take itself for the editor's, which asks nobody
		music.steer = steer
		_use_radio()
	music.begin(_table(play.get("data")).get("music"), _sound, _play.get("sound_seconds", Callable()))
	_ready_voices(_table(_table(play.get("data")).get("talks")).keys(), 0)
	steer.begin(play, _words(_table(play.get("data")).get("title", "")), _briefs())
	_talk = _scripts.talk.new()
	_talk.look = look
	_talk.portrait_script = _scripts.portrait
	_talk.at_left = play.get("builds", false)
	_talk.theirs = _side() == "" and _table(_table(play.get("data")).get("seats")).has(str(play.get("seat", "")))
	_talk.from_above = _table(_table(_table(play.get("data")).get("seats")).get(play.get("seat", ""))).has("gods_eye")
	if play.get("alone", true) and _table(play.get("data")).get("briefing") is Array:
		_talk.read_before = _briefing_of_play(false).goals.map(func(goal: Dictionary) -> String: return goal.text)
	_talk.news.connect(func(kind: String) -> void: _sound_for(kind, kind == "ask"))
	_talk.answered.connect(func(ask: int, choice: int) -> void:
		said.emit({m = "answer", ask = ask, choice = choice, seat = _play.get("seat", "")}))
	_talk.called.connect(func(what: String) -> void: said.emit({m = "call", call = what, seat = _play.get("seat", "")}))
	_talk.skipped.connect(func(talk: String, line: int) -> void:
		if _play.get("alone", true):
			said.emit({m = "skip", talk = talk, line = line, seat = _play.get("seat", "")})
		else:
			_talk.end_line()
			sound.stop_line())
	add_child(_talk)
	_prepare_noises()
	_signs = _scripts.signs.new()
	_signs.look = look
	_signs.where = play.get("where", Callable())
	_signs.others = signs_there
	_signs.marks = marks_there
	_signs.goals_left = _talk.at_left
	add_child(_signs)
	_eye = _scripts.eye_sign.new()
	_eye.look = look
	_eye.room = _scripts.eye_room.new()
	_eye.host = look.plain(play.get("host_name", ""), 40)
	_eye.said.connect(said.emit)
	_eye.grown.connect(func(_high: float) -> void: _notes_below())
	add_child(_eye)
	if play.get("testing", false):
		_testing = _scripts.testing.new()
		_testing.look = look
		_testing.steer = steer
		_testing.grown.connect(_notes_below)
		_testing.again.connect(func() -> void: said.emit({m = "again"}))
		_testing.back.connect(func() -> void: said.emit({m = "leave", then = "editor"}))
		add_child(_testing)


## Takes away everything that belongs to a battle.
func end_scenario() -> void:
	_waiting("")
	_draw_curtain({})
	_remove(_talk)
	_talk = null
	_remove(_signs)
	_signs = null
	_remove(_eye)
	_eye = null
	_looks.clear()
	_remove(_ending)
	_ending = null
	_remove(_testing)
	_testing = null
	_remove(_briefing)
	_briefing = null
	pause(false)
	_said_so_far = []
	_goes_on = false
	_asked = {}
	_new_ones = {}
	var was_empty := _play.is_empty()
	_play = {}
	effects.kinds = {}
	around.let_go()
	effects.let_go()
	hearing.let_go()
	use_ears()
	_remove(music)
	music = null
	if not was_empty:
		steer.over()
	sound.let_go()


func tick(battle_time: float) -> void:
	# A story may begin with nothing to show. Then the clock says that the battle goes on.
	if _wait != null:
		_wait_from = battle_time if _wait_from < 0.0 else _wait_from
		if battle_time > _wait_from + 1.0:
			_waiting("")
	sound.step(battle_time)
	around.step(battle_time)
	effects.step(battle_time)
	hearing.step(battle_time)
	if _talk != null:
		_talk.tick(battle_time)
	if _testing != null:
		_testing.tick(battle_time)
	_now = battle_time
	while not _looks.is_empty() and _looks[0].until <= battle_time:
		_drop_look()


## The wheel at B lies below the list of goals, so that one goes away while they would share a place. `main.gd` says it in every frame:
## x and y of its middle, z how far it reaches.
func make_way(wheel: Vector3) -> void:
	if _talk != null:
		_talk.make_way(wheel)


## Whether the game's own pause menu is open. `main.gd` says it in every frame.
func pause(open: bool) -> void:
	var wanted := open and _talk != null and _ending == null and _briefing == null and _wait == null and _curtain == null
	if (_pause != null) == wanted:
		return
	# The game's menu is gone, so nothing that belongs to it stays.
	_remove(_options)
	_options = null
	_remove(_pause)
	_pause = null
	# The bar of the pause has the same buttons.
	if _testing != null:
		_testing.visible = not wanted
	if not wanted:
		return
	var goals: Array = _talk._goals.values()
	goals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.get("order", 0) < b.get("order", 0))
	_pause = _scripts.pause.new()
	_pause.look = look
	_pause.in_the_way = in_the_way
	_pause.told = {title = _words(_table(_play.get("data")).get("title", "")), time = _talk.now, goals = goals, said = _said_so_far, alone = _play.get("alone", true), testing = _play.get("testing", false)}
	var may = _play.get("may_save")
	_pause.told.may_save = may is Callable and may.is_valid() and may.call()
	_pause.told.saved = float(_play.get("saved", -1.0))
	_pause.told.full = _play.get("full", false)
	_pause.save.connect(func(new: bool) -> void: said.emit({m = "save", new = new}))
	_pause.told.briefing = _briefing_of_play(false).lines if _play.get("data") is Dictionary else []
	_pause.told.new_map = _needs_map()
	_pause.again.connect(func() -> void: said.emit({m = "again"}))
	_pause.fresh.connect(func() -> void: said.emit({m = "again", fresh = true}))
	_pause.leave.connect(func() -> void: said.emit({m = "leave", then = "editor" if _play.get("testing", false) else "page"}))
	_pause.options.connect(show_options)
	_pause.told.eye = _eye != null and _eye._now.get("others_too", false)
	_pause.eye.connect(func() -> void: said.emit({m = "eye_card"}))
	add_child(_pause)


# Why starting over builds the map anew: "loaded", "down" or "".
func _needs_map() -> String:
	var ask = _play.get("needs_map")
	return str(ask.call()) if ask is Callable and ask.is_valid() else "loaded" if _play.get("loaded", false) else ""


## How long a piece of music has gone on from the briefing into the battle, in seconds.
func music_began(n: String) -> float:
	return music.began_before(n) if music != null else 0.0


## What the pause shows of the talks, for saving it with the battle.
func said_so_far() -> Array:
	return _said_so_far.duplicate(true)


## A saved battle goes on: what was said before is there again. It comes from a file, so only what has the right shape.
func _continued(message: Dictionary) -> void:
	tick(float(message.get("clock", 0.0)))
	_play.loaded = true
	_said_so_far = (message.get("said", []) as Array).filter(func(x: Variant) -> bool:
		return x is Dictionary and x.get("time") is float and x.get("name") is String and x.get("text") is String and x.get("colour") is Color).slice(-300)
	_goes_on = true


func _saved(message: Dictionary) -> void:
	var good: bool = message.get("good") == true
	if good:
		_play.saved = float(message.get("clock", 0.0))
		_play.full = message.get("full", false) == true
	if _pause != null:
		_pause.told.full = _play.get("full", false)
		_pause.answer(good, float(_play.get("saved", -1.0)), look.plain(str(message.get("text", ""))))
	elif _talk != null:
		_talk.show_notice(look.say("pause.saved", {time = look.clock(float(message.get("clock", 0.0)))}) if good else look.plain(str(message.get("text", ""))), look.GOLD if good else look.WARN)


func _note_said(message: Dictionary, name: String, text: String, colour: Color) -> void:
	if text != "":
		var time := float(message.get("t", _talk.now))
		# After loading, a line that is still on the screen comes once more.
		var repeats := _goes_on
		_goes_on = false
		if repeats and not _said_so_far.is_empty() and _said_so_far[-1].text == text and _said_so_far[-1].name == name and absf(_said_so_far[-1].time - time) < 0.01:
			return
		_said_so_far.append({time = time, name = name, text = text, colour = colour})
		if _said_so_far.size() > 300:
			_said_so_far.pop_front()


## What was said while this window wasn't there: {t, say, and either who (name, side, with) or by and asked}. It takes the place of
## what was heard here since the first of them.
func was_said(lines: Array) -> void:
	if lines.is_empty() or _play.is_empty():
		return
	_said_so_far = _said_so_far.filter(func(x: Dictionary) -> bool: return x.time < float(lines[0].t) - 0.01)
	var open := _asked
	for one in lines:
		if one.has("by"):
			_asked = {"ask": -1, "choices": [one.say], "text": one.get("asked", "")}
			_note_answer({"ask": -1, "choice": 1, "by": one.by, "t": one.t})
		else:
			var line := _line(one)
			_note_said(one, line.name, line.text, line.colour)
	_asked = open
	_goes_on = true                      # the line that is on the screen comes once more


func _note_answer(message: Dictionary) -> void:
	var choices: Array = _asked.get("choices") if _asked.get("choices") is Array else []
	var choice := int(message.get("choice", 0))
	if int(message.get("ask", -1)) != int(_asked.get("ask", -2)) or choice < 1 or choice > choices.size():
		return
	var by := str(message.get("by", ""))
	var seat := _table(_table(_table(_play.get("data")).get("seats")).get(by))
	var who: String = look.say("pause.you") if by == str(_play.get("seat", "")) else look.say("pause.vote") if by == "vote" else look.say("pause.nobody") if seat.is_empty() else _words(seat.get("name", by))
	var before := _said_so_far.size()
	_note_said(message, who, _words(choices[choice - 1]), look.ACCENT)
	if _said_so_far.size() > before or before == 300:
		_said_so_far[-1]["asked"] = _words(_asked.get("text", ""))


## The player is choosing an answer with the keys.
func answers_with_keys() -> bool:
	return _talk != null and _talk.has_keys()


## The numbers and calls of this player, for Gods Eye View, which lies over ours (talk.gd).
func for_above() -> Dictionary:
	return _talk.for_above() if _talk != null else {}


func call_for(name: String) -> void:
	if _talk != null:
		_talk.call_for(name)


## One line for the player over the battle, for a few seconds.
func tell_briefly(text: String, seconds := 4.0) -> void:
	if _talk != null:
		_talk.show_notice(text, look.GOLD, seconds)


## Returns false for a message we don't know, so that the caller can log it once.
func show(message: Dictionary) -> bool:
	var kind := str(message.get("m", ""))
	if kind in ["card", "end", "left", "war_back"]:
		message = message.duplicate()
		for key in ["text", "sub", "warning"]:
			if message.get(key) is String:
				message[key] = look.again(message[key])
	if kind == "loading":
		var part := str(message.get("part", ""))
		var covers: bool = part in ["works", "placing", "join"] or part == "map" and message.get("hides") == true or part == "checking" and (_page != null or _together != null)
		_waiting("wait." + part if not covers and part != "map" and look.words.has("wait." + part) else "", _why_longer(message))
		if part != "second":                 # that one is only a word, over whatever is there
			_draw_curtain(message if covers else {})
		return true
	if not kind in ["paused", "war_back"]:
		_waiting("")
		# While troops are placed, signs and marks are told already. The battlefield is shown only after the last of it.
		if kind in SHOWS_FIELD:
			_lift_curtain(kind == "ready" and _briefs())
	if kind == "problem":
		return _problem(message)
	if kind == "ready":
		# With others nobody is kept waiting: there the lobby says what each role is about.
		if _briefs():
			_show_briefing()
		else:
			said.emit({m = "begin"})
		_skip_briefing = false
		return true
	if kind == "left":
		_skip_briefing = str(message.get("then", "")) == "again"
		if str(message.get("warning", "")) != "":
			_show_sheet(str(message.warning))
		return true
	if kind == "war_back":
		for shown in [_sheet, _ending]:
			if shown != null:
				shown.answer(message.get("good") == true, str(message.get("text", "")))
		return true
	if kind == "kept":
		if _ending != null:
			_ending.kept(message.get("good") == true, str(message.get("text", "")))
		return true
	if _talk == null:
		return kind == "paused"
	# The last news of the battle come behind its end. They may not build the panel up again beside the closing screen.
	if _ending != null and kind in ["counter", "goal", "call"]:
		if kind == "counter" and message.has("need"):
			_ending.score(_counted(message))
		return true
	match kind:
		"card":
			var names := {}                        # of seats, in a sentence of ours: each is a text of the scenario
			for n in _table(message.get("names")):
				names[n] = _words(message.names[n])
			var card := _words(message.get("text", ""), names.merged(_table(message.get("with"))))
			if _talk.covered and str(message.get("to", "")) == str(_play.get("seat", "")) and _side() == "":      # meant for them
				var sub := _words(message.get("sub", ""), names.merged(_table(message.get("with"))))
				_talk.show_notice(card if sub == "" else card + "\n" + sub, look.ACCENT, float(message.get("seconds", 5)))
			elif _talk.covered:                    # its dark band would hide the battle from the host
				_talk.show_notice(look.say("eye.card", {"text": card}), look.ACCENT, float(message.get("seconds", 5)))
			else:
				_talk.show_card(card, _words(message.get("sub", ""), names.merged(_table(message.get("with")))), float(message.get("seconds", 5)))
				if _eye != null:
					_eye.title_is_up(float(message.get("seconds", 5)))
		"achievement":
			_achieved(message)
		"line":
			_ready_voices([message.get("talk")], int(message.get("line", 1)))
			var line := _line(message)
			line.at = _times(message, line)
			line.silent = _say_line(message, line) and not sound.subtitles and sound.is_on("voices")
			_talk.show_line(line)
			_note_said(message, line.name, line.text, line.colour)
		"line_end":
			_talk.end_line()
			# When the battle runs faster than usual, the line's time is up before the recording is. Then it may finish. Noises are nothing without their text.
			if message.get("cut") == true or sound.is_noise():
				sound.stop_line()
		"music", "next_track", "music_loudness":
			if music != null:
				music.hear(message)
		"radio_widget":
			steer.hear(message)
		"sound":
			var one := _table(_table(_table(_play.get("data")).get("sounds")).get(message.get("sound")))
			effects.play(message, one, _sounds_of(one), _lengths_of(one))
		"sound_moves":
			effects.move(message)
		"sound_end":
			effects.end(message)
		"ask":
			_asked = message
			_ask(message)
		"answered":
			_note_answer(message)
			_talk.close_ask()
		"continued":
			_continued(message)
		"saved":
			_saved(message)
		"goal":
			_talk.show_goal(_goal(message))
			_goal_sign(message)
		"call":
			var offered := message.duplicate()
			offered.text = _words(message.get("text", ""), message.get("with"))
			_talk.show_call(offered)
		"counter":
			_talk.show_counter(_counted(message))
		"sign":
			_sign(message)
		"mark":
			_mark(message)
		"look":
			_look_there(message)
		"trouble":
			_talk.show_notice(look.say("talk.trouble", {what = str(message.get("text", ""))}), look.WARN)
		"eye":
			_eye.show_sign(message.get("on") == true, message.get("names", []))
		"eye_heard":
			tell_briefly(look.say("eye_sign.heard", {"host": look.plain(message.name, 40) if message.get("name") is String else host_name()}))
		"eye_led":
			tell_briefly(look.say("eye_sign.quiet" if message.get("quiet") == true else "eye_sign.led", {"host": host_name()}), 8.0)
		"end":
			_eye.hide()
			_end(message)
		"stage", "paused":
			pass
		_:
			return false
	return true


## Whether something for everyone, a side or a seat is for this player. Whoever plays alone has every seat of their side.
func is_mine(who: Variant) -> bool:
	if not who is String or who == "":
		return false
	if on_no_side():                       # what the players do from below is theirs
		return who == str(_play.get("seat", ""))
	var seats := _table(_table(_play.get("data")).get("seats"))
	return who in ["everyone", _side(), str(_play.get("seat", ""))] or _play.get("alone", true) and seats.has(who) and str(_table(seats[who]).get("side", "")) == _side()


# Of others only a short word, because it isn't on this player's list. `new` is added by main.gd once it is written down.
func _achieved(message: Dictionary) -> void:
	var title := _words(message.get("text", ""), message.get("with"))
	if is_mine(message.get("for")):
		if message.get("new") == true:
			_new_ones[str(message.get("achievement"))] = true
		_talk.show_achievement(title, _words(message.get("sub", ""), message.get("with")))
	elif message.get("for") is String and _table(_table(_play.get("data")).get("seats")).has(message["for"]):
		tell_briefly(look.say("achievement.other", {"who": _words(_table(_play.data.seats[message["for"]]).get("name", "")), "what": title}))


# For the closing screen. Those of the others in a match stay out of it.
func _earned_here(message: Dictionary) -> Array:
	var out := []
	var known := _table(_table(_play.get("data")).get("achievements"))
	var achieved := _table(message.get("achieved"))
	for n in achieved:
		var a := _table(known.get(n))
		if not a.is_empty() and Array(str(achieved[n]).split(" ", false)).any(is_mine):
			out.append({title = _words(a.get("title", ""), message.get("with")), about = _words(a.get("about", ""), message.get("with")), earned = true, new = _new_ones.has(n)})
	return out


func host_name() -> String:
	return _eye.host if _eye != null else ""


## What the lobby says about Gods Eye View while a battle with others runs: `eye` from its view.
func tell_eye(eye: Dictionary, is_host: bool) -> void:
	if _eye != null:
		_eye.key_name = eye_key
		_eye.news(eye, is_host)


## The host pressed the key for it, but nobody has agreed yet. They can ask now.
func offer_eye(why: String) -> void:
	if _eye != null:
		_eye.key_name = eye_key
		_eye.offer(why)


## Who hears it when this player calls: names.
func who_hears() -> String:
	return _eye.who_hears() if _eye != null else ""


## This player has opened it in somebody else's match.
func eye_opened() -> void:
	if _eye != null:
		_eye.opened()


## Who has it in this match: for the host to change, for the others what they agreed to.
func eye_card() -> void:
	if _eye != null:
		_eye.key_name = eye_key
		_eye.card()


## What came of asking: "" or why not.
func eye_asked(why: String) -> void:
	if _eye != null:
		_eye.asked(why)


func _show_briefing() -> void:
	_remove(_briefing)
	_briefing = _new_briefing(_briefing_of_play())
	_briefing.unheard = _why_unheard()
	_briefing.lack = _why_no_dismount()
	if steer.wishes().values().has(true):        # out of sight as long as there is nothing to choose. Radio may come while they read
		_briefing.question = _scripts.radio_question.new()
		_briefing.question.look = look
		_briefing.question.steer = steer
		_briefing.question.mission = _briefing.briefing.scenario
	_briefing.begun.connect(func() -> void:
		steer.close_question(_briefing.question != null)
		_remove(_briefing)
		_briefing = null
		sound.stop_line()
		# What goes on in the battle isn't torn off to begin anew.
		if _music_for(["battle"]) == "" or _music_for(["battle"]) != _music_for(["briefing"]):
			music.play("", 2.5)
		around.end_all(false, 2.5)
		said.emit({m = "begin"}))
	_briefing.left.connect(func() -> void: said.emit({m = "leave", then = "page"}))
	add_child(_briefing)
	music.play(_music_for(["briefing"]), 1.0)
	_sound_around(["briefing"])


## The briefing for somebody in a lobby, over it. `play` as for `begin_scenario`, with the seat that is looked at.
func read_briefing(play: Dictionary) -> void:
	if _together == null or _talk != null:
		return
	_end_reading()
	_play = play
	var shown := _briefing_of_play()
	_play = {}
	for line in shown.lines:
		line.voice = null            # the lobby talks meanwhile
		line.noises = null
	_reading = _new_briefing(shown)
	_reading.reading = true
	_reading.left.connect(_end_reading)
	_together.hide()                 # so that no key and no Tab leads into it
	add_child(_reading)


## The same for the editor, which puts it on the screen itself. Nobody listens or talks meanwhile, so recordings are heard.
func briefing_to_read(play: Dictionary) -> CanvasLayer:
	_play = play
	var made := _new_briefing(_briefing_of_play())
	made.unheard = _why_unheard()
	_play = {}
	made.reading = true
	return made


func _end_reading() -> void:
	if _reading != null:
		_remove(_reading)
		_reading = null
		if _together != null:
			_together.show()
			_together.focus_on("briefing")


func _new_briefing(shown: Dictionary) -> CanvasLayer:
	var made: CanvasLayer = _scripts.briefing.new()
	made.look = look
	made.plan_script = _scripts.plan
	made.land = land
	made.portrait_script = _scripts.portrait
	made.sound = sound
	made.briefing = shown
	return made


# `heard`: with its recordings, which take a while to read.
func _briefing_of_play(heard := true) -> Dictionary:
	var data := _table(_play.data)
	var plan: Dictionary = _table(_play.get("plan")).duplicate()
	var shown := {scenario = _words(data.get("title", "")), lines = [], goals = [], troops = _troops(), wins = "", facts = "", plan = plan}
	if on_no_side():                       # they have no goals of their own, so what they are there for stands here
		var role := _table(_table(data.get("seats")).get(_play.get("seat", "")))
		shown.wins = _words(role.wins) if role.has("wins") else look.say("together.above.wins")
	if int(data.get("minutes", 0)) > 0:
		shown.facts = look.say("page.minutes", {count = int(data.minutes)})
	plan.drawings = []
	plan.spots = []
	for raw in (data.get("briefing", []) as Array).slice(0, 40):
		var entry := _table(raw)
		if entry.has("draw"):
			var drawing := entry.duplicate()
			drawing.text = _words(entry.get("text", ""))
			plan.drawings.append(drawing)
		elif entry.has("say"):
			var person := _table(_table(_play.get("people")).get(entry.get("who", "")))
			var spot := 0
			if entry.get("look") is String and _table(plan.get("places")).has(entry.look):
				if not entry.look in plan.spots:
					plan.spots.append(entry.look)
				spot = plan.spots.find(entry.look) + 1
			shown.lines.append({name = _words(person.get("name", entry.get("who", ""))), text = _words(entry.say), colour = _colour(person.get("side", "")), spot = spot,
				picture = _picture(person.get("picture")), soldier = person.get("soldier", false) == true, by = str(entry.get("by", "near")), voice = _sound(entry.get("voice")) if heard and entry.get("heard", "voices") in ["voices", "mixed"] else null})
			if heard and entry.get("heard") in ["noises", "mixed"]:
				shown.lines[-1].noises = _noises_later(_noise_maker(), _voice_of(person, str(entry.get("who", ""))), shown.lines[-1].text, shown.lines[-1].by)
	for goal in _table(data.get("goals")).values():
		# The others come up during the battle, and some are a surprise.
		if goal is Dictionary and not goal.get("waits", false) and not goal.has("after") and str(goal.get("side", _side())) == _side():
			shown.goals.append({text = _words(goal.get("text", "")), optional = goal.get("optional") == true})
	return shown


## What this player leads at the start: the maker's own words for the role, or the units counted. The men of a role that
## nobody plays may be theirs, too, so each role has a line.
func _troops() -> String:
	var seats := _table(_table(_play.data).get("seats"))
	var led = _table(_play.get("plan")).get("leads")
	var lines := PackedStringArray()
	for one in led if led is Array and str(_play.get("seat", "")) in led else [str(_play.get("seat", ""))]:
		var seat := _table(seats.get(one))
		var line: String = _words(seat.troops) if seat.has("troops") else _units_of(one)
		if line != "":
			lines.append(line)
	return "\n".join(lines)


func _units_of(seat: String) -> String:
	var data := _table(_play.data)
	var count := {}
	for group in _table(data.get("groups")).values():
		if not group is Dictionary or str(group.get("seat", "")) != seat or group.get("waits", false) or not _surely_there(group, str(data.get("level", "normal"))) or str(group.get("owner", "")) in ["ai", "story", "frozen"]:
			continue
		for unit in group.get("units", []) if group.get("units") is Array else []:
			var kind := str(unit).get_slice(":", 0)
			var own := _table(_table(data.get("unit_types")).get(kind))
			# As the maker wrote it, or as `unit_types` in the reader says it for a battle.
			var name := _words(own.get("name", own.get("says", ""))) if own.has("name") or own.has("says") else str(_table(_play.get("units")).get(kind, kind))
			count[name] = count.get(name, 0) + 1
	return ", ".join(count.keys().map(func(name: String) -> String: return name if count[name] == 1 else look.say("briefing.several", {name = name, count = count[name]})))


# A group that depends on what somebody picks may be missing. One that depends on the difficulty is there or not.
func _surely_there(group: Dictionary, level: String) -> bool:
	var asked := _table(group.get("with"))
	if not group.has("with"):
		return true
	return asked.size() == 1 and asked.has("difficulty") and (level in asked.difficulty if asked.difficulty is Array else str(asked.difficulty) == level)


# The entry of a person. Of somebody whom the host added while the battle runs, the message itself says name and side.
func _person(message: Dictionary) -> Dictionary:
	var people := _table(_play.get("people"))
	var who = message.get("who", "")
	return _table(people[who]) if people.has(who) else {name = str(message.get("name", who)), side = str(message.get("side", ""))}


func _line(message: Dictionary) -> Dictionary:
	var person := _person(message)
	var gone := clampf(float(message.get("gone", 0.0)), 0.0, 600.0)      # for somebody who comes in the middle of it
	return {
		talk = str(message.get("talk", "")), line = int(message.get("line", 1)),
		name = _words(person.get("name", message.get("who", ""))), text = _words(message.get("say", ""), message.get("with")),
		colour = _colour(person.get("side", "")), soldier = person.get("soldier", false) == true,
		picture = _picture(person.get("picture")), by = str(message.get("by", "near")), seconds = float(message.get("seconds", 0)) + gone, gone = gone,
	}


# Without `to` it is meant for this player: whoever sent it has looked already.
func _sign(message: Dictionary) -> void:
	var to := str(message.get("to", ""))
	if _signs == null or not (on_no_side() or to in ["", "everyone", _side(), str(_play.get("seat", ""))]):
		return
	var who := str(message.get("who", ""))
	if message.get("on") != true:
		return _signs.turn_off(who, to)
	var person := _person(message)
	var name := _words(person.get("name", who)).left(48)
	if name != "":
		_signs.turn_on(who, name, _colour(person.get("side", "")), to)


# The game layer says where something is on the ground: [x, y, z]. INF without it.
static func _spot(message: Dictionary) -> Vector3:
	var spot = message.get("spot")
	return Vector3(spot[0], spot[1], spot[2]) if spot is Array and spot.size() == 3 and spot.all(func(n) -> bool: return (n is float or n is int) and is_finite(n)) else Vector3.INF


# An open goal stands where it has to be done.
func _goal_sign(message: Dictionary) -> void:
	if _signs == null:
		return
	var id := ["goal", str(message.get("goal", ""))]
	var at := _spot(message)
	var words := _words(message.get("text", ""), message.get("with"))
	if message.get("state") == "open" and at != Vector3.INF and words != "":
		_signs.put(id, words, look.GOLD, at, false, "open")
	else:
		_signs.take(id)


const MOST_HELPERS := 8        # names on the closing screen
const NAMES_FIRST := 6.0       # until then words on the map are the names of places, and nothing new

# Words that stay on the map. They are also said once, because the place may be anywhere. Not at the beginning: there the
# title and the first goal need the room, and the sketch before the battle had these names already.
func _mark(message: Dictionary) -> void:
	var words := _words(message.get("text", ""), message.get("with"))
	var ink: Color = {"red": look.THEIRS, "black": look.INK}.get(message.get("ink"), look.OURS)
	var at := _spot(message)
	if _signs != null and at != Vector3.INF and words != "":
		var id := ["mark", int(message.get("mark", 0))]
		# A picture of the whole story brings those again that are there already.
		if _signs.says(id) == words:
			return
		_signs.put(id, words, ink, at)
		if message.get("known") == true or message.has("t") and float(message.t) < NAMES_FIRST:
			return
	_talk.show_notice(words, ink)


func _look_there(message: Dictionary) -> void:
	var words := _words(message.get("text", ""), message.get("with"))
	var at := _spot(message)
	if _signs == null or at == Vector3.INF:
		if words != "":
			_talk.show_notice(words, look.ACCENT)
		return
	while _looks.size() >= MOST_LOOKS:
		_drop_look()
	_look_number += 1
	var id := ["look", _look_number]
	_looks.append({"id": id, "spot": at, "until": _now + LOOK_FOR * look.pace})
	_signs.put(id, words if words != "" else look.say("look.here"), look.ACCENT, at, true, "", look.say("look.key") if _play.get("can_look", false) else "")


func _drop_look() -> void:
	var gone: Dictionary = _looks.pop_front()
	if _signs != null:
		_signs.take(gone.id)


# To the newest place first, and with each press to the one before it.
func _unhandled_key_input(event: InputEvent) -> void:
	if _looks.is_empty() or not event.pressed or event.echo or event.keycode != LOOK_KEY or _signs == null or not _play.get("can_look", false) \
			or _pause != null or _briefing != null:
		return
	var to: Dictionary = _looks.pop_back()
	_looks.push_front(to)
	said.emit({m = "look_at", spot = [to.spot.x, to.spot.y, to.spot.z]})
	get_viewport().set_input_as_handled()


func _ask(message: Dictionary) -> void:
	var seats: Array = message.get("seats", [])
	var choices := []
	for text in (message.get("choices", []) as Array).slice(0, 4):
		choices.append(_words(text, message.get("with")))
	_talk.show_ask({
		ask = message.get("ask", 0), text = _words(message.get("text", ""), message.get("with")), choices = choices,
		until = message.get("until", 0), default = message.get("default", 0),
		may = seats.is_empty() or _play.get("seat", "") in seats,
	})


func _goal(message: Dictionary) -> Dictionary:
	var goals := _table(_table(_play.get("data")).get("goals"))
	var name := str(message.get("goal", ""))
	var goal := _table(goals.get(name))
	var out := message.duplicate()
	out.goal = name
	var known: Dictionary = _talk._goals.get(name, {})
	# Goals that came up only in Gods Eye View follow the scenario's own, in their order.
	out.order = goals.keys().find(name) if goals.has(name) else known.get("order", 1000 + _talk._goals.size())
	out.state = str(message.get("state", "open"))
	out.text = _words(message.get("text", goal.get("text", "")), message.get("with"))
	out.optional = message.get("optional", goal.get("optional", false)) == true
	return out


# A counter in the player's words.
func _counted(message: Dictionary) -> Dictionary:
	var one := message.duplicate()
	one.text = _words(message.get("text", ""), message.get("with"))
	# A score with nothing but the name of this player's own side: which of the two is mine?
	if message.has("need") and _side() != "" and one.text.to_lower() == _side().replace("_", " "):
		one.text = "%s  ·  %s" % [one.text, look.say("end.you")]
	return one


## Whether the player at this computer plays for no side: they watch, or have a role without one. Nothing is won or lost for them.
func on_no_side() -> bool:
	var seats := _table(_table(_play.get("data")).get("seats"))
	return _side() == "" and (seats.has(_play.get("seat", "")) or not _play.get("alone", true))


# For them: who has won.
func _who_won(message: Dictionary) -> String:
	var results := _table(message.get("results"))
	if results.size() < 2:                 # people lead one side only
		return look.say("end.players_won" if message.get("result") == "won" else "end.players_lost")
	for one in results:
		if results[one] == "won":
			return look.say("end.side_won", {side = _name_of_side(str(one))})
	return look.say("end.nobody")


## [ending, whether it is won], for the player at this computer. Where people lead two sides, "won" for one is "lost" for the other.
func how_it_ended(message: Dictionary) -> Array:
	var name := str(message.get("ending", ""))
	var results := _table(message.get("results"))
	if on_no_side():
		return [name, false]
	if results.size() < 2:
		return [name, message.get("result") == "won"]
	var mine := str(results.get(_side(), message.get("result")))
	return [mine if name in ["won", "lost"] else name, mine == "won"]


func _end(message: Dictionary) -> void:
	var data := _table(_play.get("data"))
	var how := how_it_ended(message)
	var name: String = how[0]
	var won: bool = how[1]
	var against: bool = _table(message.get("results")).size() > 1
	var nobody: bool = against and not "won" in _table(message.results).values()
	var declared := _table(_table(data.get("endings")).get(name))
	var neither := on_no_side()
	var goals := []
	var states := _table(message.get("goals"))
	var known := _table(data.get("goals"))
	for goal in known:
		# A goal the player never heard of stays a secret.
		if states.has(goal) and (not against or neither or str(_table(known[goal]).get("side", "")) == _side()):
			goals.append({text = _words(_table(known[goal]).get("text", "")), state = str(states[goal]), optional = _table(known[goal]).get("optional", false) == true})
	for goal in _talk._goals.values():
		if not known.has(goal.goal) and states.has(goal.goal):
			goals.append({text = goal.text, state = str(states[goal.goal]), optional = goal.optional})
	var shown := {
		result = "over" if neither else "won" if won else "lost", scenario = _words(data.get("title", "")),
		title = _words(declared.title, message.get("with")) if declared.has("title") else look.say("end.won" if won else "end.nobody" if nobody else "end.lost"),
		why = _words(message.get("why") if message.get("why") else declared.get("text", ""), message.get("with")),
		seconds = float(message.get("seconds", 0)), goals = goals, may = _play.get("host", true),
		together = not _play.get("alone", true), testing = _play.get("testing", false),
		helped = message.get("helped") == true,
	}
	if neither:
		shown.title = look.say("end.over_for_all")
		shown.why = "\n".join([_who_won(message), shown.why].filter(func(x: String) -> bool: return x != ""))
	if message.get("helped_by") is Array:
		shown.helped_by = message.helped_by.slice(0, MOST_HELPERS).map(func(x: Variant) -> String: return str(x).left(40))
	var results := _table(message.get("results")) if against else {}
	if message.get("played") is Array:
		shown.played = message.played
		shown.results = results
	shown.achievements = _earned_here(message)
	var losses := _table(message.get("losses"))
	var side := _side()
	if shown.why == "" and not neither and message.get("nobody_left", "") != "":
		shown.why = look.say("end.nobody_left" if message.nobody_left in [side, "everyone"] else "end.nobody_left_theirs")
	if losses.has(side):
		var theirs := {men = 0, vehicles = 0}
		for other in losses:
			if other != side:
				theirs.men += int(_table(losses[other]).get("men", 0))
				theirs.vehicles += int(_table(losses[other]).get("vehicles", 0))
		shown.losses = {ours = _table(losses[side]), theirs = theirs}
	if message.get("warning", "") != "":
		shown.warning = str(message.warning)
	if message.get("record") is Dictionary:
		shown.record = message.record
	if str(message.get("next", "")) != "":
		shown.next = str(message.next)
		shown.next_is = _table(message.get("next_is"))
	if _talk != null:
		shown.scores = _talk.scores().slice(0, 4)
	if message.get("over") is Dictionary:
		shown.over = message.over
	shown.decided = _said_so_far.filter(func(x: Dictionary) -> bool: return x.get("asked") is String).slice(-_scripts.ending.MOST_DECIDED)
	if str(message.get("anew", "")) != "":
		shown.anew = str(message.anew)
	sound.stop_line()
	# The recording belongs to the ending's own text. An event may have given another reason.
	if declared.has("voice") and shown.why == _words(declared.get("text", "")):
		sound.say_line(_sound(declared.voice), "near", 0.0, false)
	var moments := [name, "won" if won else "lost"]
	if neither:                      # neither a triumph nor a dirge
		moments = moments.slice(0, 0 if name in ["won", "lost"] else 1)
	var closing := _music_for(moments)
	music.play(closing, 1.5)
	if closing == "":
		steer.give_back()
	around.end_all(true, 2.5)
	_sound_around(moments)
	if message.get("above") is Array:
		shown.above = message.above
		shown.keep = message.get("keep", false) == true
	if message.has("saved") and not won:
		shown.saved = float(message.saved)
	# "easy" comes before "normal", and that before "hard".
	var levels: Array = _table(_table(_play.get("data")).get("levels")).keys()
	var lower: int = levels.find(_play.get("level", "")) - 1
	if not won and not neither and _play.get("alone", true) and lower >= 0 and levels[lower] in ["easy", "normal"]:
		shown.easier = levels[lower]
		shown.easier_says = _words(_table(_table(_table(_play.data).get("difficulty")).get("says")).get(levels[lower], ""))
		if shown.easier_says == "":
			shown.easier_says = look.say("level.%s_help" % levels[lower])
	shown.fresh = _play.get("alone", true) and _play.has("needs_map") and _needs_map() == ""
	_talk.clear()
	_remove(_signs)
	_signs = null
	_looks.clear()
	_remove(_testing)
	_testing = null
	_remove(_ending)
	_ending = _scripts.ending.new()
	_ending.look = look
	_ending.saved_war_script = _scripts.saved_war
	_ending.tips = tips
	_ending.ending = shown
	_ending.last_look = last_look
	_ending.chosen.connect(func(what: String) -> void:
		if what == "lobby":
			what = "page"             # with others, main.gd opens the lobby in its place
		var goes: bool = what in ["page", "menu", "next", "editor", "saved"]
		said.emit({m = "leave", then = what} if goes else {m = "again", level = str(_ending.ending.easier)} if what == "easier" else {m = "again", fresh = true} if what == "fresh" else {m = what}))
	_ending.keep.connect(func() -> void: said.emit({m = "keep_work"}))
	add_child(_ending)


## Something the player has to know while our page isn't there.
func tell(text: String) -> void:
	_show_sheet(text, false)


## Stays when a battle's screens go, because it is shown after them. `war`: it is about the saved war.
func _show_sheet(text: String, war := true) -> void:
	# As a weak reference, because the menu may be gone by then.
	var before: WeakRef = weakref(get_viewport().gui_get_focus_owner())
	_remove(_sheet)
	_sheet = _scripts.sheet.new()
	_sheet.look = look
	_sheet.saved_war_script = _scripts.saved_war
	_sheet.tips = tips
	_sheet.text = text
	_sheet.war = war
	_sheet.put_back.connect(func() -> void: said.emit({m = "put_back"}))
	_sheet.closed.connect(func() -> void:
		_remove(_sheet)
		_sheet = null
		if _page != null:
			_page.take_focus()
		else:
			var had = before.get_ref()
			if had != null and had.is_visible_in_tree():
				had.grab_focus())
	add_child(_sheet)


## Nothing was started. The page says why, beside the scenario it is about.
func _problem(message: Dictionary) -> bool:
	if _page == null:
		return true
	var found := []
	for problem in message.get("found", []):
		found.append(str(problem.get("text", problem) if problem is Dictionary else problem))
	for entry in _entries:
		if entry.pack == message.get("pack") and entry.scenario == message.get("scenario"):
			# Mistakes in the files stay. Anything else may be over in a moment, so it can be tried again.
			if found.is_empty():
				entry["stopped"] = str(message.get("text", ""))
			else:
				entry.problems = found
			_page._chosen_name = [entry.pack, entry.scenario]
	_page.fill()
	return true


## One line at the top while there is nothing else to see. `key` in text/en.json, "" takes it away.
func _waiting(key: String, before := "") -> void:
	_remove(_wait)
	_wait = null
	_wait_from = -1.0
	if key == "":
		return
	_wait = CanvasLayer.new()
	_wait.layer = 13
	_wait.process_mode = Node.PROCESS_MODE_ALWAYS
	var pane: PanelContainer = look.pane(14, look.ACCENT)
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pane.offset_top = 108
	pane.custom_minimum_size.x = 420 * (1.0 + (look.big - 1.0) * 0.6)
	var words: Label = look.paragraph(before + look.say(key), 6, 15, look.INK, 500)
	if key == "wait.players":
		var all: VBoxContainer = look.column(10)
		all.add_child(words)
		all.add_child(_way_back())
		pane.add_child(all)
	else:
		pane.add_child(words)
	_wait.add_child(pane)
	add_child(_wait)


# While a battle is made ready: what comes, and how far it is. So nobody looks at half a battlefield, or at the page between two missions.
# Nobody knows how long another computer takes, so there is a way back while waiting for one.
func _way_back() -> Button:
	var stop: Button = look.button(look.say("together.trouble.stop"))
	stop.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stop.pressed.connect(func() -> void: said.emit({"m": "leave"}))
	stop.tree_entered.connect(func() -> void: stop.grab_focus.call_deferred())
	return stop


func _draw_curtain(message: Dictionary) -> void:
	if message.is_empty():
		_remove(_curtain)
		_curtain = null
		return
	if _curtain == null:
		var entry := {}
		for e in _entries:
			if e.pack == message.get("pack") and e.scenario == message.get("scenario"):
				entry = e
		_curtain = CanvasLayer.new()
		_curtain.layer = 51          # as the page, and above it, because it comes later
		_curtain.process_mode = Node.PROCESS_MODE_ALWAYS
		_curtain.add_child(look.shade(1.0))
		var middle := CenterContainer.new()
		middle.set_anchors_preset(Control.PRESET_FULL_RECT)
		_curtain.add_child(middle)
		var all: VBoxContainer = look.column(10)
		all.custom_minimum_size.x = 620
		middle.add_child(all)
		if entry.has("chapter"):
			all.add_child(look.heading(look.say("page.chapter", entry.chapter), look.ACCENT))
		all.add_child(look.paragraph(message.get("title", ""), 2, 44, look.INK, 700))
		all.add_child(look.gap(6))
		var bar: Control = look.gap(3)
		bar.draw.connect(func() -> void:
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), look.LINE)
			bar.draw_rect(Rect2(0, 0, bar.size.x * bar.get_meta("share", 0.0), bar.size.y), look.ACCENT))
		all.add_child(bar)
		_curtain.set_meta("bar", bar)
		var words: Label = look.paragraph("", 2, 16, look.SOFT)
		all.add_child(words)
		_curtain.set_meta("words", words)
		if message.part == "join":
			all.add_child(look.gap(6))
			all.add_child(_way_back())
		add_child(_curtain)
	_curtain.get_meta("words").text = _why_longer(message) + look.say("wait." + str(message.part), {"host": look.plain(message.get("host", ""), 40)})
	_curtain.get_meta("bar").set_meta("share", clampf(float(message.get("share", 0.0)), 0.04, 1.0))
	_curtain.get_meta("bar").queue_redraw()


# Starting over on a new map takes longer than on the ground that is there, so the player reads why.
func _why_longer(message: Dictionary) -> String:
	var why := "wait.fresh_" + str(message.get("why", ""))
	return look.say(why) + "\n" if look.words.has(why) else ""


func _briefs() -> bool:
	return _play.get("alone", true) and not _skip_briefing and _table(_play.get("data")).get("briefing") is Array and not _play.data.briefing.is_empty()


# `later`: once the briefing below it has come in, so that nothing is seen in between.
func _lift_curtain(later: bool) -> void:
	if _curtain == null or not later or look.calm:
		return _draw_curtain({})
	var it := _curtain
	await get_tree().create_timer(COMES_IN).timeout
	if _curtain == it:
		_draw_curtain({})


## Whoever starts battles has given up without a word, or never began. So nothing waits behind a curtain for ever.
func nothing_loads() -> void:
	if _curtain != null:
		_draw_curtain({})


func _side() -> String:
	return str(_table(_table(_table(_play.get("data")).get("seats")).get(_play.get("seat", ""))).get("side", ""))


# As the maker calls it.
func _name_of_side(side: String) -> String:
	var called := _words(_table(_table(_table(_play.get("data")).get("sides")).get(side)).get("name", ""))
	return called if called != "" else side.capitalize()


func _colour(side: Variant) -> Color:
	if side == null or str(side) == "":
		return look.SOFT
	var sides := _table(_table(_play.get("data")).get("sides"))
	var own := _side()
	if own == "" and on_no_side():         # from above, those who are led by people look like one's own, as in Gods Eye View
		var led := sides.keys().filter(func(n: Variant) -> bool: return _table(sides[n]).get("led_by") == "players")
		own = str(led[0]) if not led.is_empty() else ""
	return look.side_colour(str(side), own, sides.keys())


## `values` came with the message: what stands between { and } in its texts.
func _words(text: Variant, values: Variant = null) -> String:
	var words = _play.get("words")
	var found: Variant = words.call(text) if words is Callable and words.is_valid() else text
	if found is String:
		for n in _table(values):
			var v: Variant = values[n]
			var number: bool = v is int or v is float
			found = found.replace("{%s:time}" % n, look.clock(v) if number else str(v)).replace("{%s}" % n, str(int(v)) if number and v == floorf(v) else str(v))
	return look.plain(found)


func _picture(file: Variant) -> Texture2D:
	var read = _play.get("picture")
	return read.call(file) as Texture2D if file is String and read is Callable and read.is_valid() else null


# What `heard.of` gives for this file: only to be handed on to whoever plays it.
func _sound(file: Variant) -> RefCounted:
	var read = _play.get("sound")
	return read.call(file) as RefCounted if file is String and read is Callable and read.is_valid() else null


# Whether there is something to hear. Who comes in the middle of a line begins in the middle of its recording.
func _say_line(message: Dictionary, line: Dictionary) -> bool:
	var stream := _sound(message.get("voice"))
	if stream == null:
		sound.stop_line()
		if message.get("noises") == true and sound.is_on("noises"):
			sound.say_noises(_noise_maker().line(line.text, _voice_of(_person(message), str(message.get("who", ""))), line.seconds, line.by), line.by, true, line.gone)
		return false
	var gone: float = sound.length_of(stream) - float(message.get("seconds", 0.0))
	return sound.say_line(stream, str(message.get("by", "near")), gone if gone > 0.5 else 0.0)


# The recordings that come next: the first one of each talk before the battle, and then always the two after the one that is heard.
func _ready_voices(talks: Array, spoken: int) -> void:
	var soon: Variant = _play.get("sounds_soon")
	if not soon is Callable or not soon.is_valid():
		return
	var all := _table(_table(_play.get("data")).get("talks"))
	var files := []
	for talk in talks:
		var lines: Variant = _table(all.get(talk)).get("lines")
		for line in lines.slice(spoken, spoken + (2 if spoken > 0 else 1)) if lines is Array else []:
			if _table(line).get("voice") is String:
				files.append(line.voice)
	if spoken == 0 and _table(_play.get("data")).get("briefing") is Array:
		for line in _play.data.briefing:
			if _table(line).get("voice") is String:
				files.append(line.voice)
	if not files.is_empty():
		soon.call(files.slice(0, MOST_READY))


# The letters come with the noises, also for somebody who has them turned off: without a sound the text keeps its own pace.
func _times(message: Dictionary, line: Dictionary) -> PackedFloat32Array:
	if message.get("noises") != true or _sound(message.get("voice")) != null:
		return PackedFloat32Array()
	return _scripts.noises.times(line.text, line.seconds)


func _noise_maker() -> RefCounted:
	if _noises == null:
		_noises = heard.noises()
	return _noises


# Everybody's noises are worked out together, once, so that nobody sounds like somebody else and nobody changes in the middle.
# Whoever the host adds during the battle isn't among them.
func _voice_of(person: Dictionary, who: String) -> Dictionary:
	if not _play.has("noises_of"):
		_play["noises_of"] = _scripts.noises.voices_of(_table(_play.get("people")), _play.shared if _play.get("shared") is Array else [], _table(_play.get("data")).get("talks"))
	return _play.noises_of[who] if _play.noises_of.has(who) else _scripts.noises.voice_of(person, who)


# For a line that is perhaps never read aloud. Static, because in the editor the briefing outlives these screens.
static func _noises_later(maker: RefCounted, voice: Dictionary, text: String, by: String) -> Callable:
	return func() -> RefCounted: return maker.line(text, voice, INF, by)


# The noises of everybody who will talk that way, before the first of them does. `_process` makes them.
func _prepare_noises() -> void:
	var data := _table(_play.get("data"))
	var lines: Array = data.briefing.duplicate() if data.get("briefing") is Array else []
	for talk in _table(data.get("talks")).values():
		lines.append_array(talk.lines if _table(talk).get("lines") is Array else [])
	for line in lines:
		if _table(line).get("heard") in ["noises", "mixed"] and line.get("who") is String:
			_noise_maker().prepare(_voice_of(_table(_table(_play.get("people")).get(line.who)), line.who), str(line.get("by", "radio")))


func _process(_seconds: float) -> void:
	if _noises != null:
		_noises.make_some()


# Without a recording to listen to, a text that was hidden for it has to come back.
func _line_was_heard() -> void:
	if _talk != null:
		_talk.show_words()
	if _briefing != null:
		_briefing.go_on()


## The first music that a scenario has for one of these moments, "" for none.
func _music_for(moments: Array) -> String:
	var all := _table(_table(_play.get("data")).get("music"))
	for moment in moments:
		for name in all:
			var when: Variant = _table(all[name]).get("for")
			if moment in when if when is Array else when is String and when == moment:
				return str(name)
	return ""


## Every sound of the surroundings that belongs to the first of these moments that has any. No battle runs then, so none has a place.
func _sound_around(moments: Array) -> void:
	var all := _table(_table(_play.get("data")).get("sounds"))
	for moment in moments:
		var some := false
		for name in all:
			var one := _table(all[name])
			var when: Variant = one.get("for")
			if moment in when if when is Array else when is String and when == moment:
				around.play({"sound": str(name), "seed": hash(name), "fade": 1.0}, one, _sounds_of(one), false)
				some = true
		if some:
			return


func _sounds_of(entry: Dictionary) -> Array:
	var files: Variant = entry.get("files", [entry.get("file")])
	return files.map(_sound) if files is Array else []


func _lengths_of(entry: Dictionary) -> Array:
	var files: Variant = entry.get("files", [entry.get("file")])
	var length: Variant = _play.get("sound_seconds")
	return files.map(func(file: Variant) -> float: return float(length.call(file)) if length is Callable and length.is_valid() and file is String else 0.0) if files is Array else []


# Where the sounds of the world are heard from on this screen. null without a battlefield.
func _listens() -> Variant:
	return hearing.ear()


## The camera counts, unless the mission or a mod lets the player hear from their character.
func use_ears() -> void:
	var from: Callable = _listens if hearing.is_wanted() else Callable()
	if around.ear != from:
		around.ear = from


## What another mod may do with the sounds of this mission (sound_door.gd). The same one for all who ask, because it numbers the sounds
## and counts how many there are in a second.
func sound_door() -> RefCounted:
	if _door == null:
		_door = _scripts.sound_door.new()
		_door.setup(self)
	return _door


## An entry of `sounds` of the mission that runs, or null.
func sound_entry(name: String) -> Variant:
	return _table(_table(_play.get("data")).get("sounds")).get(name)


func play_for_mod(message: Dictionary, entry: Dictionary, with_mark: bool) -> bool:
	return _talk != null and effects.play(message.merged({"starts": _now}), entry, _sounds_of(entry), _lengths_of(entry), true, with_mark)


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


func _remove(what: Node) -> void:
	if what != null and is_instance_valid(what):
		what.queue_free()


## Something else stands at the top of the middle, down to there (Gods Eye View). Notes begin below it.
func top_is_taken(down_to: float) -> void:
	_taken = down_to
	_notes_below()


# Notes begin below whatever stands at the top of the middle: Gods Eye View, or the bar of a try from the editor.
func _notes_below() -> void:
	if _talk != null:
		var bar: float = _testing.bottom() if _testing != null else 0.0
		_talk.below = maxf(_eye.high if _eye != null else 0.0, maxf(_taken, bar) - _talk.NOTICE_TOP)


## The same at the lower edge of the middle: what people say and ask makes way.
func bottom_is_taken(up_to: float) -> void:
	if _talk != null:
		_talk.taken_below = up_to


## While somebody looks from above (Gods Eye View), the goals would lie over the battle.
func cover_goals(yes: bool) -> void:
	if _eye != null:
		_eye.between_panels(yes)
	if _talk != null and _talk.covered != yes:
		_talk.covered = yes
		_talk._show_boxes()
		if yes:
			_talk.end_card()
