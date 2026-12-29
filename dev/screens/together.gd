extends Node
## Shows and tries the window for playing together, with made-up lobbies. See README.md:
##   godot --path dev/screens together.tscn -- --shots=/some/folder
## --text=150, --contrast and --calm work here as well.

const BOX := "../../scenario_box"

var screens: Node
var words := {}
var said := []
var failed := 0
var shots := ""
var box := ""


func _ready() -> void:
	var options := {}
	for part in OS.get_cmdline_user_args():
		var halves := part.trim_prefix("--").split("=", true, 1)
		options[halves[0]] = halves[1] if halves.size() > 1 else ""
	shots = options.get("shots", "")
	box = ProjectSettings.globalize_path("res://").path_join(BOX).simplify_path()
	words = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("text/en.json")))
	words = load("res://main.gd")._translated(words, options.get("language", ""), box)
	if "--long" in OS.get_cmdline_user_args():
		words = load("res://main.gd")._longer(words)
	screens = _script("screens/screens.gd").new()
	if not "--no-art" in OS.get_cmdline_user_args():
		screens.art_home = ProjectSettings.globalize_path("res://").path_join("../../scenario_box/art").simplify_path()
	_check("all scripts load", screens.setup(func(file: String) -> GDScript: return _script("screens/" + file), words))
	screens.said.connect(func(m: Dictionary) -> void: said.append(m))
	var settings: RefCounted = _script("settings.gd").new()
	settings.file = "user://together_settings.json"
	settings.writer = _script("format/writer.gd")
	DirAccess.remove_absolute(settings.file)
	settings.put("text_size", int(options.get("text", "100")))
	settings.put("contrast", options.has("contrast"))
	settings.put("calm", options.has("calm"))
	settings.put("side_shapes", options.has("shapes"))
	screens.use_settings(settings)
	add_child(screens)
	screens.know_manager("", "nexusmods.com/defilade/mods/208", true)
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("FAILED  the tries stopped on the way")
		get_tree().quit(1))
	await _wait(0.3)
	await _list()
	await _pick()
	await _host()
	await _roles_of_mine()
	await _guest()
	await _eye()
	await _manager()
	await _no_radio()
	await _hostile()
	await _eye_in_battle()
	print("All tries passed." if failed == 0 else "%d tries failed." % failed)
	get_tree().quit(mini(failed, 1))


func _list() -> void:
	screens.show_together(_entries())
	await _wait(0.3)
	_check("it asks for the lobbies at once", said.any(func(m): return m.m == "find"))
	_check("and says that it searches", _shows(words["together.searching"]))
	await _shot("0-searching")
	screens.tell_together({"m": "lobbies", "list": []})
	await _shot("1-none")
	_check("none", _shows(words["together.none"]))
	_check("a tip about the mod manager", _shows(words["tip.lobbies"]))
	screens.tell_together({"m": "lobbies", "list": [_lobby(1, "The last truck", "Mira", 2, 3, {"needs": [{"id": "better_roads", "page": 0}], "roles": [{"side": "West", "roles": [{"name": "Commander Riker", "taken": true}, {"name": "Tank platoon", "taken": false}]}, {"side": "East", "roles": [{"name": "Colonel Voss", "taken": true}]}]}), _lobby(2, "Night Bridge", "Oskar", 1, 2, {"locked": true, "have": true}),
		_lobby(3, "King of the hill", "Ines", 5, 6, {"versus": true, "state": "playing"}), _lobby(4, "Cold engine", "Tariq", 1, 1, {"same_game": false, "box": false})]})
	await _shot("2-lobbies")
	said.clear()
	_press_on("row2")
	await _wait(0.1)
	_check("the chosen one is on the right", _shows(words["together.locked"]) and _shows(words["together.have"]))
	_press_on("join")
	_press_on("join")
	_check("joining, once", said == [{"m": "join", "lobby": 2}])
	screens.tell_together({"m": "out", "text": "The lobby is full."})
	said.clear()
	_button("row1").grab_focus()
	await _wait(0.1)
	await _key(KEY_ENTER)
	_check("Enter on a lobby joins it", said == [{"m": "join", "lobby": 1}])
	screens.tell_together({"m": "out", "text": ""})
	said.clear()
	await _double("row2")
	_check("so does a double click", said == [{"m": "join", "lobby": 2}])
	screens.tell_together({"m": "out", "text": ""})
	_press_on("together.refresh")
	await _wait(0.1)
	_check("searching again says so, and the list stays", _shows(words["together.searching"]) and _button("row1") != null)
	screens.tell_together({"m": "out", "text": "The lobby is full."})
	screens.tell_together({"m": "lobbies", "list": screens._together._list})
	await _wait(0.1)
	_check("why it didn't work", _shows("The lobby is full."))
	_press_on("row4")
	await _shot("3-other-version")
	var find: LineEdit = _all("LineEdit")[0]
	find.grab_focus()
	find.text = "ines"
	find.text_changed.emit("ines")
	await _wait(0.1)
	_check("searching", _button("row3") != null and _button("row1") == null and find.has_focus())
	find.text = ""
	find.text_changed.emit("")
	_button("together.only.no_password").button_pressed = true
	await _wait(0.1)
	_check("without a password", _button("row2") == null and _button("row1") != null and _shows("3 of 4"))
	_button("together.only.no_password").button_pressed = false
	_press_on("together.kind.")
	_press_on("together.kind.")
	await _wait(0.1)
	_check("against each other", _button("row3") != null and _button("row1") == null)
	await _shot("3b-filtered")
	_press_on("together.kind.")
	await _wait(0.1)
	var order := _all("Button").map(func(b): return b.get_meta("id", "")).filter(func(n): return n.begins_with("row"))
	_check("those that wait first, most players before others, and what can't be joined last: %s" % [order], order == ["row1", "row2", "row3", "row4"])
	_press_on("together.sort.")
	await _wait(0.1)
	order = _all("Button").map(func(b): return b.get_meta("id", "")).filter(func(n): return n.begins_with("row"))
	_check("A to Z: %s" % [order], order == ["row2", "row1", "row3", "row4"])
	find.grab_focus()
	said.clear()
	await _key(KEY_ESCAPE)
	_check("Escape leaves the text field first", said.is_empty() and not find.has_focus())
	await _key(KEY_ESCAPE)
	_check("then the window", said == [{"m": "together_closed"}])


# Two quick clicks. The first one builds the list anew.
func _double(id: String) -> void:
	for i in 2:
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			event.double_click = down and i == 1
			event.position = get_window().get_final_transform() * _button(id).get_global_rect().get_center()
			event.global_position = event.position
			Input.parse_input_event(event)
			await _wait(0.05)


func _pick() -> void:
	_press_on("together.open")
	await _wait(0.2)
	_check("only what can be played, and that there is more", _button("row1") != null and _button("row2") == null and _shows(words["together.cant_one"]))
	_check("one for several is chosen, although the last one played was for one", not _shows(words["together.one_role"]) and _shows(words["together.for_several"]) and screens._together._picked == 0)
	await _shot("4-pick")
	await _key(KEY_DOWN)
	_check("a scenario for one says so", _shows(words["together.one_role"]))
	await _shot("4a-pick-for-one")
	await _key(KEY_UP)
	# More packs are checked while this is open.
	var more := _entries()
	more.insert(0, {"pack": "c", "scenario": "", "title": "Thirty Years", "about": "", "group": "Thirty Years", "problems": ["not yet"], "checking": "now"})
	screens.renew_together(more.duplicate())
	await _wait(0.1)
	_check("one that is still being checked isn't called broken", _shows(words["together.still_one"]) and _shows(words["together.cant_one"]) and _button("row2") == null)
	await _shot("4b-pick-checking")
	more[0] = {"pack": "c", "scenario": "one", "title": "The First Winter", "about": "", "group": "Thirty Years", "seats": 2, "problems": []}
	screens.renew_together(more.duplicate())
	await _wait(0.1)
	_check("then it is there, and what was picked stays picked", _button("row2") != null and not _shows(words["together.still_one"]) and _shows("The First Winter") and screens._together._picked == 1)
	# It was saved with others: the lobby can go on from there.
	more[2] = more[2].duplicate()
	var now := Time.get_unix_time_from_system()
	more[2]["saved"] = {"all": [{"slot": "new", "time": 1510.0, "made": now, "level": "hard", "changed": false, "people": 3, "for_lobby": true}, {"slot": "old", "time": 272.0, "made": now - 90000, "level": "", "changed": false, "people": 1, "for_lobby": true},
		{"slot": "other", "time": 60.0, "made": now - 400000, "level": "", "changed": true, "people": 2, "for_lobby": false}]}
	screens.renew_together(more.duplicate())
	await _wait(0.1)
	_check("its saves are offered, but not one that can't go on", _button("from.") != null and _button("from.new") != null and _button("from.old") != null and _button("from.other") == null)
	_press_on("from.new")
	await _wait(0.1)
	await _shot("4c-pick-save")
	await _key(KEY_DOWN)
	await _key(KEY_UP)
	_check("another scenario, and back: from the start again", screens._together._from == "")
	screens.pick_together("b", "truck", "old")
	await _wait(0.1)
	_check("from the page with all saves", screens._together._from == "old" and screens._together._picked == 1)
	said.clear()
	_press_on("together.open_now")
	_check("it goes along", said.size() == 1 and said[0].slot == "old")
	screens._together._opening = false
	_press_on("from.")
	await _wait(0.1)
	said.clear()
	_press_on("together.open_now")
	_check("opening, with what was chosen", said == [{"m": "open", "pack": "b", "scenario": "truck", "kind": "everyone", "eye": false, "slot": ""}])
	screens.tell_together({"m": "note", "text": "Steam doesn't answer. Try again in a moment."})


func _host() -> void:
	screens.tell_together({"m": "room", "view": _view("host")})
	await _shot("5-host")
	var saved := _view("host")
	saved["saved"] = {"time": 1510}
	for s in saved.seats:
		s.choices = []
	saved.advice.push_front(["together.advice.not_in_save", {"names": "Hill clans"}])
	screens.tell_together({"m": "room", "view": saved})
	await _shot("5-host-saved")
	_check("it goes on from a save: the difficulty stands", _shows(words["together.saved_help"].format({"time": "25:10"})) and _button("level_easy") == null)
	said.clear()
	_press_on("from_start")
	_check("the host can begin anew", said == [{"m": "from_start"}])
	screens.tell_together({"m": "room", "view": _view("host")})
	await _wait(0.1)
	said.clear()
	var write: LineEdit = _all("LineEdit")[0]
	write.grab_focus()
	write.text = "two minutes"
	var v := _view("host")
	v.people[1].share = 0.71
	v.lines.append(["Oskar", "nearly there"])
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("news about others doesn't take the text away", write.has_focus() and write.text == "two minutes" and _shows("Gets the scenario, 71 %"))
	write.text_submitted.emit(write.text)
	_check("writing", said == [{"m": "say", "text": "two minutes"}] and write.text == "")
	said.clear()
	await _wait(0.1)
	_check("the text field keeps the focus for the next line", write.has_focus())
	_press_on("change0")
	await _wait(0.1)
	_check("nobody removes themselves", _button("remove0") == null and _button("give_scouts") != null)
	await _key(KEY_ESCAPE)
	_check("Escape closes the sheet, and the focus is back", _button("give_scouts") == null and _button("change0").has_focus())
	_press_on("change3")
	await _wait(0.1)
	_check("no role for somebody without the Box", _button("give_scouts") == null and _shows(words["together.no_role_for"]))
	_press_on("remove3")
	await _wait(0.1)
	_check("asks once more", said.is_empty() and _shows_button(words["together.remove_sure"]))
	await _shot("5b-remove")
	_press_on("remove3")
	_check("removing", said == [{"m": "remove", "number": 3}])
	said.clear()
	_press_on("done")
	await _roles_of_others(v)
	_press_on("together.leave")
	await _wait(0.1)
	_check("the host's Leave asks first", said.is_empty() and _shows_button(words["together.leave_sure"]))
	await _shot("5e-leave-asked")
	_press_on("together.leave")
	_check("then the lobby closes", said == [{"m": "leave_lobby"}])
	said.clear()
	_press_on("sit_scouts")
	_press_on("start")
	_check("who isn't ready is named, and starting without them isn't what the page suggests", _shows(words["together.waits_one"].format({"name": "Oskar"})) and _button("start").text == words["together.start_anyway"].to_upper())
	_check("a free role, and starting", said == [{"m": "sit", "seat": "scouts", "picks": {}}, {"m": "start_together"}])
	_button("start").grab_focus()
	v = v.duplicate(true)
	v.advice = []
	v.mods.shared = true
	v.mods.with = [{"name": "Oskar", "list": [{"kind": "version", "name": "Smoothbore", "mine": "0.1.0", "theirs": "0.1.1"}, {"kind": "missing", "name": "Better sounds", "mine": "", "theirs": "2.0"}], "all": [["smoothbore", "Smoothbore", "0.1.1"], ["better_sounds", "Better sounds", "2.0"]]}]
	screens.tell_together({"m": "room", "view": v})
	await _shot("6-host-mods")
	_check("the focus stays", _button("start").has_focus())
	var before := said.size()
	_press_on("copy_mods")
	_check("a list to copy", said.size() == before + 1 and said.back() == {"m": "copy_mods", "name": "Oskar", "list": v.mods.with[0].all})
	said.pop_back()
	_button("start").grab_focus()
	await _key(KEY_ESCAPE)
	_check("Escape doesn't close a lobby", said.size() == 2 and _button("together.leave").has_focus())
	_press_on("change")
	await _wait(0.1)
	screens.tell_together({"m": "room", "view": v})
	_press_on("together.take")
	await _wait(0.1)
	_check("another scenario", said.back().m == "choose" and _button("start") != null)


# What the host does with roles.
func _roles_of_others(v: Dictionary) -> void:
	v = v.duplicate(true)
	v.people[1].wish = "Tank platoon"
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("what somebody would like", _shows("Would like Tank platoon"))
	_press_on("change1")
	await _shot("5c-change-role")
	_press_on("give_scouts")
	_press_on("give_hunters")
	_press_on("give_none")
	_press_on("pick_truck_way_ride")
	_button("together.keep").button_pressed = true
	_check("give, swap, take away, pick inside, keep: %s" % [said], said == [{"m": "cast", "do": "give", "number": 1, "seat": "scouts"}, {"m": "cast", "do": "give", "number": 1, "seat": "hunters"},
		{"m": "cast", "do": "give", "number": 1, "seat": ""}, {"m": "cast", "do": "pick", "number": 1, "choice": "way", "answer": "ride"}, {"m": "cast", "do": "keep", "number": 1, "on": true}])
	for k in 12:
		await _key(KEY_DOWN)
	_check("the keys stay on the sheet", screens._together._over.is_ancestor_of(get_viewport().gui_get_focus_owner()))
	v.people.remove_at(1)
	v.seats[1].merge({"who": "", "free": true}, true)
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("whoever leaves takes their sheet along", screens._together._over == null)
	said.clear()
	_press_on("level_easy")
	_check("how difficult", said == [{"m": "level", "level": "easy"}])
	said.clear()
	_press_on("picks_host")
	_check("only the host", said == [{"m": "who_picks", "by_host": true}])
	said.clear()
	_press_on("turn")
	_check("another round the other way round", said == [{"m": "cast", "do": "turn"}])
	var after := _view("host")
	after.played = true
	screens.tell_together({"m": "room", "view": after})
	await _wait(0.1)
	await _shot("5f-another-round")
	said.clear()
	_press_on("turn")
	_check("on top after a match", said == [{"m": "cast", "do": "turn"}])
	after = _view("guest")
	after.moved = "Colonel Voss"
	screens.tell_together({"m": "room", "view": after})
	await _wait(0.1)
	_check("whoever was moved reads it", _shows("Mira gave you another role: Colonel Voss.") or "--long" in OS.get_cmdline_user_args())
	await _shot("5g-moved")
	screens.tell_together({"m": "room", "view": _view("host")})
	await _wait(0.1)
	said.clear()


# Reading and taking roles, as somebody who joined.
func _roles_of_mine() -> void:
	var v := _view("guest")
	screens.tell_together({"m": "room", "view": v})
	await _shot("8b-guest-roles")
	said.clear()
	_press_on("pick_truck_way_ride")
	_check("picking inside of one's own", said == [{"m": "sit", "seat": "truck", "picks": {"way": "ride"}}])
	said.clear()
	_press_on("role_scouts")
	await _wait(0.1)
	_press_on("pick_scouts_load_he")
	await _wait(0.1)
	_check("picking before taking says nothing yet", said.is_empty() and _shows("Loud, slow to turn and very hard to stop."))
	_press_on("read_role")
	await _wait(0.1)
	_press_on("other_escort")
	await _shot("8c-role-in-full")
	_check("a role in full", _shows("If he falls, they lose heart.") and _shows("Mira has this role") and _button("take_role") == null and _button("pick_escort_brings_gun").disabled)
	screens.tell_together({"m": "room", "view": v})
	_check("news don't close it", _button("other_scouts") != null)
	_press_on("other_scouts")
	await _wait(0.1)
	_press_on("take_role")
	_check("taken, with what was picked", said == [{"m": "sit", "seat": "scouts", "picks": {"load": "he"}}])
	await _key(KEY_ESCAPE)
	_check("Escape leads back to the lobby", _button("ready") != null)
	_check("no briefing is offered where there is none", _button("briefing") == null)
	v = v.duplicate(true)
	v.can_brief = true
	screens.tell_together({"m": "room", "view": v})
	await _shot("8c-with-briefing")
	said.clear()
	_press_on("briefing")
	_check("the briefing is asked for, with the role that is looked at", said.size() == 1 and said[0].m == "read_briefing" and said[0].seat != "")
	screens.read_briefing({"data": {"title": "The last truck", "minutes": 15, "seats": {"scouts": {"side": "west", "troops": "3 tanks"}}, "goals": {"home": {"text": "Bring the truck home"}},
		"briefing": [{"say": "One truck is still out there. Bring it home before dawn.", "who": "hale"}]}, "people": {"hale": {"name": "Capt. Hale", "side": "west"}}, "seat": "scouts", "plan": {}, "units": {}})
	await _shot("8c-briefing")
	_check("it lies over the lobby and begins nothing", screens._reading != null and not screens._together.visible and not _all("Button").any(func(b): return b.is_visible_in_tree() and b.text == screens.look.say("briefing.begin").to_upper()))
	screens.tell_together({"m": "room", "view": v})
	said.clear()
	await _key(KEY_ESCAPE)
	await _wait(0.1)
	_check("Escape leads back to the lobby from there, too", screens._reading == null and screens._together.visible and said.is_empty() and _button("briefing").has_focus())
	v = v.duplicate(true)
	v.may_pick = false
	v.given = ["The Quiet Ones", "Tank platoon"]
	v.seats[1].merge({"who": "", "free": true, "mine": false}, true)
	v.seats[2].merge({"who": "Oskar", "free": false, "mine": true, "kept": true}, true)
	v.people[1].seat = "scouts"
	screens.tell_together({"m": "room", "view": v})
	await _shot("8d-given")
	_check("told what the host did", _shows("Mira gave you this role: Tank platoon. You had picked The Quiet Ones.") and _button("sit_truck").text == words["together.wish"].to_upper())
	v = v.duplicate(true)
	v.seats[4].full = true
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("a full side", _button("sit_clans") == null and _shows(words["together.full"]))


func _guest() -> void:
	var v := _view("guest")
	v.question = {"state": "offered", "why": "", "title": "The last truck", "version": "1.4", "host": "Mira", "data": 48000, "media": 6400000, "have": "1.3", "needs": ["better_roads"], "print": "abc"}
	screens.tell_together({"m": "room", "view": v})
	await _shot("7-guest-asked")
	_check("a tip where mods are missing", _shows(words["tip.question"]))
	said.clear()
	_press_on("together.get_only")          # mods are missing, so it can't be played yet
	_press_on("together.get_without")
	_press_on("together.get_not")
	_check("three answers", said == [{"m": "get", "media": true, "to": "abc"}, {"m": "get", "media": false, "to": "abc"}, {"m": "get_not"}])
	v = _view("guest")
	v.can_media = true
	screens.tell_together({"m": "room", "view": v})
	await _shot("8-guest-ready")
	v = v.duplicate(true)
	v.question = {"state": "checking", "why": "", "title": "The last truck", "version": "1.4", "host": "Mira", "data": 48000, "media": 6400000, "have": "", "needs": []}
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	said.clear()
	_press_on("together.get_not")
	_check("nobody has to wait for the check", _shows(words["together.question.checking"]) and said == [{"m": "get_not"}])
	await _shot("7b-checking")
	v.question = {"state": "missing", "why": "", "title": "The last truck", "version": "", "host": "Mira", "data": 0, "media": 0, "have": "", "needs": []}
	screens.tell_together({"m": "room", "view": v})
	await _shot("9-guest-by-hand")
	v = v.duplicate(true)
	v.question = {}
	v.can_go_in = true
	v.state = "playing"
	screens.tell_together({"m": "room", "view": v})
	said.clear()
	await _wait(0.1)
	_press_on("go_in")
	_check("into the battle again", said == [{"m": "go_in"}])
	v = v.duplicate(true)
	v.begun = true
	v.seats[1].merge({"who": "", "free": true, "mine": false, "full": false, "for_host": false}, true)
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("while the match runs, a free role is for the time after it", _shows_button(words["together.sit_later"]) and not _shows_button(words["together.sit"]))
	await _shot("9b-role-after-match")
	v = v.duplicate(true)
	v.door = true
	screens.tell_together({"m": "room", "view": v})
	await _shot("10-guest-password")
	_check("a password is asked for by the game", _shows(words["together.door"]) and not _shows(words["together.question.missing"]))
	screens.tell_together({"m": "out", "text": "The host has left, so the lobby is closed."})
	await _wait(0.1)
	_check("back in the list, with the reason", _shows("The host has left, so the lobby is closed.") and _button("together.open") != null)
	screens.tell_together({"m": "note", "text": "This battle can't begin."})
	screens.tell_together({"m": "room", "view": _view("host")})
	await _wait(0.1)
	_check("a reason stays when the lobby comes back by itself", _shows("This battle can't begin.") and _button("start") != null)
	screens.tell_together({"m": "out", "text": ""})


# Gods Eye View: the host switches it on, the others agree.
func _eye() -> void:
	screens.close_together()
	screens.show_together(_entries())
	screens.tell_together({"m": "lobbies", "list": [_lobby(1, "The last truck", "Mira", 2, 3, {"eye": true}), _lobby(2, "Night Bridge", "Oskar", 1, 2)]})
	await _shot("20-eye-list")
	_check("the list says it before anybody joins", _shows(words["together.eye.in_list"]))
	_button("together.only.no_eye").button_pressed = true
	await _wait(0.1)
	_check("and can leave such lobbies out", _button("row1") == null and _button("row2") != null)
	_button("together.only.no_eye").button_pressed = false
	_press_on("together.open")
	await _wait(0.1)
	_button("together.eye.open_with").button_pressed = true
	await _shot("21-eye-open")
	_press_on("row1")
	await _wait(0.1)
	_check("one role is enough then", _shows(words["together.one_role_above"]) and not _shows(words["together.one_role"]))
	screens._together.entries[1]["no_eye"] = true
	_press_on("row0")
	await _wait(0.1)
	_check("a scenario whose maker doesn't want it says so here", _shows(words["together.eye.not_with_this"]))
	_press_on("row0")
	said.clear()
	_press_on("together.open_now")
	_check("a lobby with it from the start", said.size() == 1 and said[0].eye)
	screens.close_together()
	screens.show_together(_entries())
	_press_on("together.open")
	await _wait(0.1)
	_check("the next lobby is opened the same way", _button("together.eye.open_with").button_pressed)
	var v := _view("host")
	v.advice = []
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	said.clear()
	_press_on("eye_on")
	_check("the host switches it on", said == [{"m": "eye_parts", "parts": v.eye.may}])
	v = v.duplicate(true)
	v.eye.on = v.eye.may.duplicate()
	v.eye.missing = [{"name": "Oskar", "why": "open"}, {"name": "Tariq", "why": "no"}, {"name": "Ines", "why": "no_box"}]
	v.people[2].eye = "no"
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_scroll_to("eye_messages")
	await _shot("22-eye-host")
	_check("the start says what it means", _shows_button(words["together.eye.start_without"]) and _shows("Tariq") and _shows(words["together.eye.person_no"]))
	said.clear()
	_press_on("eye_play")
	_press_on("eye_only")
	_check("a host who leads only from above", said == [{"m": "cast", "do": "give", "number": 0, "seat": ""}])
	said.clear()
	_press_on("eye_effects")
	_press_on("eye_off")
	_press_on("eye_commander")
	_check("an AI is added by itself", said.pop_back().parts == v.eye.may + ["commander"])
	_check("less, or nothing", said == [{"m": "eye_parts", "parts": ["units", "control", "triggers", "messages"]}, {"m": "eye_parts", "parts": []}])
	v = v.duplicate(true)
	v.eye.on = v.eye.may + ["commander"]
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_scroll_to("eye_commander")
	await _shot("22b-eye-host-ai")
	said.clear()
	_press_on("eye_effects")
	_press_on("eye_commander")
	_check("the host reads what an AI may do, and can take it out", said == [{"m": "eye_parts", "parts": ["units", "control", "triggers", "messages", "commander"]}, {"m": "eye_parts", "parts": v.eye.may}] and _shows(words["together.eye.does.commander"]))
	v = v.duplicate(true)
	v.eye.on = ["units"]
	v.eye.missing = []
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	said.clear()
	_press_on("eye_units")
	_check("the last part stays", said == [{"m": "eye_parts", "parts": ["units"]}] and _shows(words["together.eye.all_agree"]) and _shows_button(words["together.start_anyway"]))
	v = v.duplicate(true)
	await _eye_for_others(v)
	v.eye.on = []
	v.eye.may = []
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("a scenario that forbids it", _shows(words["together.eye.not_here"]) and _button("eye_on") == null)
	v = _view("guest")
	v.eye.on = ["units", "control", "triggers", "effects", "messages"]
	v.eye.question = "3.truck"
	screens.tell_together({"m": "room", "view": v})
	await _shot("23-eye-guest")
	_nothing_cut()
	_check("a guest reads all of it", _shows(words["together.eye.does.effects"]) and _shows("Mira also plays for West"))
	said.clear()
	_press_on("ready")
	_press_on("ready_without")
	_check("ready with it or without it", said == [{"m": "ready_mark", "on": true, "eye": true, "to": "3.truck"}, {"m": "ready_mark", "on": true, "eye": false, "to": "3.truck"}])
	v = v.duplicate(true)
	v.eye.again = true
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("asked once more, and why", _shows(words["together.eye.again"]))
	v = v.duplicate(true)
	v.ready = true
	v.eye.mine = "yes"
	screens.tell_together({"m": "room", "view": v})
	await _shot("24-eye-agreed")
	_check("short once they have answered", _shows("You have agreed that Mira may use it.") and not _shows(words["together.eye.does.effects"]) and _shows_button(words["together.not_ready"]))
	v = v.duplicate(true)
	v.ready = false
	v.eye.merge({"mine": "", "in_match": "on", "holds": true}, true)
	v.state = "playing"
	screens.tell_together({"m": "room", "view": v})
	await _shot("25-eye-late")
	said.clear()
	_press_on("eye_agree")
	_check("whoever comes later is asked first", said == [{"m": "eye_answer", "yes": true, "to": "3.truck"}] and _button("go_in") == null)
	screens.tell_together({"m": "out", "text": ""})


func _has_it(number: int, name_: String, more := {}) -> Dictionary:
	return {"number": number, "name": name_, "me": false, "host": false, "on": true, "named": true, "parts": ["units", "control"], "how": "with", "side_name": ""}.merged(more, true)


const LITTLE := {"do": [{"do": "bring", "part": "units", "name": "Send a squad", "most": -1, "places": true}, {"do": "smoke", "part": "effects", "name": "", "most": 2, "places": false}],
	"have": [{"name": "Infantry", "start": 60, "most": 60, "each": 0.0}, {"name": "Supplies", "start": 10, "most": 40, "each": 2.5}]}


# The host gives it to players and roles. Only there once joined players can use it.
func _eye_for_others(before: Dictionary) -> void:
	var v := before.duplicate(true)
	v.eye.merge({"others_too": true, "switched": true, "wants": ["units", "control"], "on": ["units", "control"], "roles": [{"seat": "god", "name": "God", "on": false, "maker": true}, {"seat": "truck", "name": "Truck crew", "on": false, "maker": false}],
		"who": [_has_it(0, "Mira", {"me": true, "host": true, "named": false, "on": false}), _has_it(1, "Oskar", {"how": "against", "side_name": "East"}), _has_it(2, "Tariq", {"named": false, "on": false})]}, true)
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_scroll_to("eye_who_0")
	await _shot("22c-eye-for-others")
	_nothing_cut()
	said.clear()
	for id in ["eye_who_0", "eye_who_1", "eye_role_truck"]: _press_on(id)
	_check("the host gives it to somebody, takes it back, or marks a role", said == [{"m": "eye_who", "number": 0, "on": true}, {"m": "eye_who", "number": 1, "on": false}, {"m": "eye_who", "seat": "truck", "on": true}])
	_check("and reads what matters", _shows("Oskar also plays for East") and _shows("In this scenario it comes with a role: God") and _shows(words["together.above.has"]) and _button("eye_role_god") == null)
	v = v.duplicate(true)
	v.eye.on = []
	for w in v.eye.who: w.named = false
	screens.tell_together({"m": "room", "view": v})
	await _wait(0.1)
	_check("switched on, but nobody has it yet", _shows(words["together.eye.nobody"]) and _button("eye_units") != null and not _shows(words["together.eye.all_agree"]))
	v = _view("guest")
	v.eye.merge({"on": ["units", "control"], "question": "5.truck", "who": [_has_it(1, "Oskar", {"me": true}), _has_it(2, "Tariq", {"how": "against", "side_name": "East", "parts": ["units"]})]}, true)
	screens.tell_together({"m": "room", "view": v})
	await _shot("23b-eye-guest-others")
	_nothing_cut()
	_check("a guest reads who would have it, and what", _shows("Tariq would like to use it.") and not _shows("Oskar, Tariq would") and _shows("Oskar (you)") and _shows("Tariq also plays for East") and _shows("Mira can do it instead") and not _shows("Mira would like"))
	_check("and that they would have it themselves", _shows("You will have Gods Eye View in this battle, beside your own team."))
	var free: Dictionary = v
	v = v.duplicate(true)
	v.eye.on = ["units", "effects"]
	v.eye.who = [_has_it(1, "Oskar", {"me": true, "parts": ["units", "effects"], "limits": LITTLE}), _has_it(2, "Tariq", {"parts": ["units"], "limits": {}})]
	screens.tell_together({"m": "room", "view": v})
	await _shot("23e-eye-guest-limits")
	_check("with limits a guest reads what there is, how often and how much", _shows("Oskar (you), only what the maker") and _shows("Smoke, at most 2 times") and _shows(": Send a squad") and _shows("only in certain places") and _shows("Infantry 60, Supplies 10 (2.5 more each minute, at most 40)") or "--long" in OS.get_cmdline_user_args())
	_check("not all that Gods Eye View could do", not _shows(words["together.eye.does.units"]) and not _shows(words["together.eye.does.effects"]))
	_check("and that there are some, if they can't be read here", _shows("Tariq: Units. The maker of this mission sets limits") or "--long" in OS.get_cmdline_user_args())
	_nothing_cut()
	v = free.duplicate(true)
	for s in v.seats: s.mine = false
	v.seats.append(v.seats[1].merged({"seat": "god", "name": "God", "side": "", "side_name": "", "above": true, "eye": ["units", "messages"], "empty": "above", "mine": true, "free": false, "who": "Oskar", "troops": "", "wins": "", "choices": [], "face": false, "unit": ""}, true))
	v.people[1].seat = "god"
	v.eye.who = [_has_it(1, "Oskar", {"me": true, "how": "above"})]
	v.eye.refused = true
	screens.tell_together({"m": "room", "view": v})
	await _shot("23c-eye-guest-above")
	_check("whoever has it alone reads what they can do, and isn't asked about themselves", _shows(words["together.above.you_can"]) and not _shows("Oskar would like to use") and not _shows("Oskar can see"))
	_nothing_cut()
	_check("a role from above stands first, and says what it is for", _shows(words["together.above"]) and _shows(words["together.above.wins"]) and _shows("From above you can: ") and _shows("As God you could only watch."))
	v.travels = true
	screens.tell_together({"m": "room", "view": v})
	await _shot("23d-on-the-way")
	_check("on the way to the next map they read that it goes on by itself", _shows("It begins by itself once everybody is back"))
	_nothing_cut()
	screens.tell_together({"m": "room", "view": before})


# The same in the battle.
func _eye_for_others_in_battle(none: Dictionary) -> void:
	var who := [_has_it(1, "Oskar", {"me": true, "on": false}), _has_it(0, "Mira", {"host": true})]
	var some := none.merged({"on": ["units", "effects"], "question": "5.truck", "others_too": true, "in_match": "asked", "more": false, "mine": "", "who": [_has_it(1, "Oskar", {"parts": ["units", "effects"], "limits": LITTLE})]}, true)
	screens.tell_eye(some, false)
	await _shot("33a-eye-asked-limits")
	_nothing_cut()
	_check("asked in the battle they read the limits, too", _shows("Smoke, at most 2 times") and _shows("Infantry 60") and not _shows(words["together.eye.does.units"]) and _button("eye_no") != null or "--long" in OS.get_cmdline_user_args())
	screens.tell_eye(some.merged({"in_match": "off", "on": []}, true), false)
	await _wait(0.1)
	var eye := none.merged({"on": ["units", "control"], "question": "6.truck", "others_too": true, "in_match": "asked", "more": true, "who": who, "mine": ""}, true)
	screens.tell_eye(eye, false)
	await _shot("33-eye-asked-person")
	_nothing_cut()
	_check("asked about somebody new", _shows("Mira would like to give Gods Eye View to Oskar, too.") and _shows("Oskar (you)") and _shows(words["eye_sign.silence_more"]))
	said.clear()
	screens._eye._asked_at -= 2000          # they have had time to read it
	_press_on("eye_yes")
	_check("with a yes to just that", said == [{"m": "eye_answer", "yes": true, "to": "6.truck"}])
	eye = eye.merged({"in_match": "on", "more": false, "mine": "yes", "who": [_has_it(1, "Oskar", {"me": true}), who[1]]}, true)
	screens.tell_eye(eye, false)
	await _wait(0.1)
	_check("they read that they have it", _shows("Mira has given you Gods Eye View."))
	screens.cover_goals(true)
	await _wait(0.1)
	_check("until they have opened it", not _shows("Mira has given you Gods Eye View."))
	screens.show({"m": "eye", "on": true, "used": true, "names": ["Oskar", "Mira"]})
	await _wait(0.1)
	_check("no sign for somebody who is above themselves", not _shows("Oskar, Mira are looking from above"))
	screens._eye.card()
	await _shot("33b-eye-card-above")
	var between: Rect2 = screens._eye._box.get_global_rect()
	var panel: float = 316.0 * (1.0 + (screens.look.big - 1.0) * 0.45) + 12.0
	_check("a card keeps between the panels: %s" % [between], between.position.x >= panel and between.end.x <= screens._eye._root.size.x - panel)
	_check("who has it calls nobody", _button("eye_call") == null)
	screens.tell_briefly("Tariq is having a look.")
	await _wait(0.1)
	_check("what is said meanwhile stands below the card up there, too", not screens._talk._notice.get_global_rect().intersects(screens._eye._box.get_global_rect()))
	_nothing_cut()
	screens.cover_goals(false)
	screens._eye.card()
	await _shot("34-eye-card-others")
	_check("and can look at what they agreed to", _shows("You agreed to Gods Eye View for: Oskar, Mira") and _button("eye_no") != null)
	_press_on("eye_keep")
	await _wait(0.1)
	_check("the sign has the names", _shows("Oskar, Mira are looking from above"))
	screens._eye._came_down = -10000          # they left it a while ago
	screens.tell_eye(eye.merged({"who": [_has_it(1, "Oskar", {"me": true, "on": false}), who[1]]}, true), false)
	await _wait(0.1)
	_check("taken back, they read that, too", _shows("Mira has taken Gods Eye View back."))
	screens._eye._state = ""
	screens.show({"m": "card", "text": "A long title of a mission that needs two lines", "sub": "at dawn", "seconds": 3})
	await _wait(0.1)
	_check("the sign goes below a title", screens._eye._box != null and screens._eye._box.position.y > screens._eye._root.size.y * 0.52)
	await _shot("35-eye-below-title")
	await _wait(3.3)
	_check("and up again after it", screens._eye._box != null and screens._eye._box.position.y < 120.0)
	screens.show({"m": "eye", "on": false, "used": true})


# The sign and the question over a battle.
func _eye_in_battle() -> void:
	screens.close_together()
	screens.begin_scenario({"data": {"title": "The last truck"}, "people": {}, "seat": "truck", "alone": false, "host": false, "host_name": "Mira"})
	var none := {"on": [], "may": [], "mine": "", "in_match": "", "holds": false, "missing": []}
	screens.tell_eye(none, false)
	await _wait(0.4)
	_check("nothing over the battle at first", _all("Label").all(func(l): return not l.is_visible_in_tree()))
	screens.show({"m": "eye", "on": true, "used": false})
	await _shot("26-eye-sign")
	_check("a sign while the host uses it", _shows("Mira is using Gods Eye View"))
	var apart := func() -> bool: return not screens._talk._notice.get_global_rect().intersects(screens._eye._box.get_global_rect())
	screens.tell_briefly(words["eye.not_yours"])
	await _wait(0.1)
	_check("what is said meanwhile stands below the sign", apart.call())
	screens.show({"m": "eye", "on": false, "used": true})
	screens.tell_briefly(words["eye.not_yours"])
	await _wait(0.1)
	screens.show({"m": "eye", "on": true, "used": true})
	await _wait(0.1)
	_check("and makes way when the sign comes later", apart.call())
	await _shot("26b-eye-sign-and-words")
	screens.show({"m": "eye", "on": false, "used": true})
	await _wait(0.1)
	_check("and gone afterwards", not _shows("Mira is using Gods Eye View"))
	var asked := none.merged({"on": ["units", "messages"], "in_match": "asked", "question": "4.truck", "plays": {"how": "against", "side": "east", "side_name": "East"}}, true)
	screens.tell_eye(asked, false)
	screens.tell_briefly(words["eye.not_yours"])
	await _shot("27-eye-asked")
	_check("what is said meanwhile stands below the question", apart.call())
	_check("and right below it", screens._talk._notice.get_global_rect().position.y - screens._eye._box.get_global_rect().end.y < 20.0)
	_nothing_cut()
	_check("asked in the middle of a battle, with what it is about", _shows("Mira would like to change this battle from above.") and _shows(words["together.eye.does.units"]) and _shows("Mira also plays for East") and get_viewport().gui_get_focus_owner() == null)
	said.clear()
	screens._eye._asked_at = Time.get_ticks_msec()
	await _key(KEY_F7)
	_press_on("eye_yes")
	_check("a press in the first second isn't an answer", said.is_empty() and _button("eye_yes") != null)
	screens._eye._asked_at -= 2000          # they have had time to read it
	await _key(KEY_F7)
	_check("the key says yes, once", said == [{"m": "eye_answer", "yes": true, "to": "4.truck"}] and _button("eye_yes") == null)
	screens.tell_eye(asked.merged({"mine": "yes"}, true), false)
	await _key(KEY_F7)
	_check("and is free again afterwards", said.size() == 1)
	said.clear()
	var on := asked.merged({"in_match": "on", "mine": "yes"}, true)
	screens.show({"m": "eye", "on": true, "used": false})
	screens.tell_eye(on, false)
	await _wait(0.1)
	_check("whoever agreed reads how to call the host", _shows("Mira is using Gods Eye View.  F7: ask them to look"))
	screens.show({"m": "eye_led", "quiet": true})
	await _wait(0.4)
	_check("and why their men don't shoot", _shows("Mira told some of your units to hold their fire until an enemy is close. Give them an order to take them back."))
	await _shot("30b-eye-led")
	_check("to the end", _all("Label").filter(func(l): return l.is_visible_in_tree() and l.text.begins_with("Mira told")).all(func(l): return l.get_line_count() <= l.max_lines_visible))
	screens.show({"m": "eye", "on": false, "used": true})
	await _key(KEY_F7)
	await _shot("30-eye-take-back")
	_nothing_cut()
	_check("whoever agreed can look at that again", _button("eye_no") != null and said.is_empty())
	_press_on("eye_keep")
	_check("and leave it so", _button("eye_no") == null and said.is_empty())
	await _key(KEY_F7)
	await _key(KEY_F7)
	_check("or call the host with the same key", _button("eye_no") == null and said == [{"m": "eye_call"}] and not _shows("Taken back."))
	screens.show({"m": "eye_heard"})
	await _wait(0.1)
	_check("and reads that the host has a look", _shows("Mira is having a look."))
	screens.show({"m": "eye_heard", "name": "Tariq"})
	await _wait(0.1)
	_check("or somebody else who has it", _shows("Tariq is having a look."))
	said.clear()
	await _key(KEY_F7)
	_press_on("eye_no")
	_check("or take it back", said == [{"m": "eye_answer", "yes": false}] and _shows("Taken back."))
	screens.tell_eye(on.merged({"in_match": "off", "mine": "no"}, true), false)
	await _shot("31-eye-taken-back")
	said.clear()
	await _key(KEY_F7)
	_check("and give it again with the key", said == [{"m": "eye_answer", "yes": true, "to": "4.truck"}] and _button("eye_yes") == null)
	screens.tell_eye(on, false)
	await _key(KEY_F7)
	_check("then the card is as before", _button("eye_call") != null)
	_press_on("eye_keep")
	screens.tell_eye(asked, false)
	said.clear()
	screens._eye._asked_at -= 2000          # they have had time to read it
	_press_on("eye_no")
	_check("or no", said == [{"m": "eye_answer", "yes": false}])
	screens.tell_eye(on, false)
	var ai := asked.merged({"on": ["units", "control", "triggers", "effects", "messages", "commander"], "more": true}, true)
	screens.tell_eye(ai, false)
	await _shot("32-eye-asked-ai")
	_nothing_cut()
	_check("asked for an AI on top, and what a no means", _shows(words["eye_sign.ask_more"].format({"host": "Mira"})) and _shows(words["together.eye.does.commander"]) and _shows(words["eye_sign.silence_more"]) and _shows(words["together.eye.part.triggers"]))
	screens._eye._asked_at -= 2000          # they have had time to read it
	_press_on("eye_no")
	screens.tell_eye(on, false)
	await _eye_for_others_in_battle(none)
	screens.end_scenario()
	screens.begin_scenario({"data": {"title": "The last truck"}, "people": {}, "seat": "escort", "alone": false, "host": true, "host_name": "Mira"})
	screens.offer_eye("Gods Eye View wasn't switched on in the lobby.")
	await _shot("28-eye-offer")
	said.clear()
	await _key(KEY_F7)
	_check("the host can ask then and there", said == [{"m": "eye_ask"}])
	screens.eye_asked("")
	screens.tell_eye(asked, true)
	await _wait(0.1)
	_check("waiting for the others", _shows(words["eye_sign.waiting"]))
	screens.tell_eye(asked.merged({"in_match": "on"}, true), true)
	await _shot("29-eye-agreed")
	_check("everybody agreed", _shows("Everybody has agreed."))
	for led in [false, true]:
		screens.eye_asked("")
		screens.tell_eye(ai, true)
		screens.tell_eye(ai.merged({"in_match": "on", "more": false, "on": ai.on if led else on.on}, true), true)
		await _wait(0.1)
		_check("what came of asking for an AI", _shows(words["eye_sign.commander_yes" if led else "eye_sign.commander_no"]))
	var list := none.merged({"on": ["units", "control"], "others_too": true, "in_match": "on", "who": [_has_it(0, "Mira", {"me": true, "host": true}), _has_it(1, "Oskar"), _has_it(2, "Tariq", {"on": false, "named": false})]}, true)
	screens.tell_eye(list, true)
	screens._eye.card()
	await _shot("35-eye-list-in-battle")
	_nothing_cut()
	said.clear()
	_press_on("eye_who_1")
	_check("the host takes it back in the middle of a battle", said == [{"m": "eye_who", "number": 1, "on": false}])
	_press_on("eye_who_2")
	screens.eye_asked("")
	screens.tell_eye(list.merged({"in_match": "asked", "more": true, "who": [list.who[0], list.who[1], _has_it(2, "Tariq", {"on": false})]}, true), true)
	screens.tell_eye(list.merged({"who": [list.who[0], list.who[1], _has_it(2, "Tariq")]}, true), true)
	await _wait(0.1)
	_check("and hears whether all agreed to somebody new", _shows("Gods Eye View is there for: Tariq"))
	screens.eye_asked("")
	screens.tell_eye(list.merged({"in_match": "asked", "more": true, "who": [list.who[0], list.who[1], _has_it(2, "Tariq", {"on": false})]}, true), true)
	screens.tell_eye(list, true)
	await _wait(0.1)
	_check("or didn't", _shows(words["eye_sign.person_no"]))
	screens.end_scenario()


# Whoever is asked has to be able to read all of it.
func _nothing_cut() -> void:
	for l in _all("Label"):
		if l.is_visible_in_tree() and l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.max_lines_visible == 6:
			_check("can be read to the end: " + l.text.left(30), l.get_line_count() <= 6)


func _scroll_to(id: String) -> void:
	var b := _button(id)
	var up: Node = b
	while up != null and not up is ScrollContainer:
		up = up.get_parent()
	if up != null:
		up.ensure_control_visible(b)
		up.scroll_vertical = 100000


# Nobody plays our sound on this PC. That concerns only this player.
func _no_radio() -> void:
	screens.close_together()
	screens.know_radio({"trouble": "missing"})
	screens.show_together(_entries())
	await _wait(0.2)
	var line: String = words["radio.lobby"].replace("{line}", words["radio.missing.line"])
	_check("the lobby list says that Radio is missing", _shows(line))
	await _shot("13-no-radio")
	screens.know_radio({"trouble": "off"})
	await _wait(0.1)
	_check("or off", _shows(words["radio.lobby"].replace("{line}", words["radio.off.line"])))
	screens.know_radio({})
	await _wait(0.1)
	_check("and when it is there", _shows(words["radio.back"]))
	screens.close_together()
	screens.show_together(_entries())
	await _wait(0.2)


# The sheet about our mod manager, over this window.
func _manager() -> void:
	screens.tell_together({"m": "lobbies", "list": []})
	await _wait(0.1)
	said.clear()
	_press_on("tip.more")
	await _wait(0.2)
	await _shot("12-manager")
	_check("the sheet about it", _shows(words["manager.title"]) and screens._manager != null)
	await _key(KEY_ESCAPE)
	_check("Escape closes only the sheet", screens._manager == null and screens.together_is_open() and said.is_empty())
	_press_on("tip.hide")
	await _wait(0.1)
	_check("hidden, and that is remembered", said == [{"m": "tips", "on": false}] and not _shows(words["tip.lobbies"]))
	screens.tips.want(true)
	screens.know_manager("0.6.1", screens.manager_page, true)


func _hostile() -> void:
	var long := "[b]W[/b]{host}".repeat(60)
	screens.tell_together({"m": "lobbies", "list": [_lobby(9, long, long, 1, 2)]})
	var v := _view("host")
	v.title = long
	v.about = long
	v.people[0].name = long
	v.lines = [[long, long]]
	for s in v.seats:
		s.name = long
		s.kind = long
		s.troops = long
		s.about = [long, long]
	v.advice = [["together.advice.no_box", {"names": long}]]
	screens.tell_together({"m": "room", "view": v})
	await _shot("11-long")
	_press_on("change1")
	await _shot("11b-long")
	_press_on("done")
	_press_on("read_role")
	await _shot("11c-long")
	_check("a long name leaves the page of a role as wide as it was", _all("Label").all(func(l): return not l.is_visible_in_tree() or l.get_global_rect().end.x <= get_viewport().get_visible_rect().end.x))
	_check("no text can hold a picture or a link in it", _all("RichTextLabel").is_empty())
	await _key(KEY_ESCAPE)
	_check("no text can hold a picture or a link", _all("RichTextLabel").is_empty())
	_check("nothing leaves the window", _all("Button").all(func(b): return get_viewport().get_visible_rect().encloses(b.get_global_rect()) or not b.is_visible_in_tree() or _scrolls(b)))
	screens.show_together(_entries(), "This version of Defilade has changed.")
	await _wait(0.1)
	await _shot("13-not-possible")
	_check("not possible: says why", _button("together.open").disabled and _shows("This version of Defilade has changed."))
	screens.close_together()
	await _wait(0.1)
	_check("gone", not screens.together_is_open())


# --- Made up ------------------------------------------------------------------------------------------------------

func _entries() -> Array:
	return [{"pack": "a", "scenario": "bridge", "title": "Night Bridge", "about": "Take the bridge before the column gets there.", "group": "Night Bridge", "minutes": 12, "players": [1, 2], "seats": 1, "problems": []},
		{"pack": "b", "scenario": "truck", "title": "The last truck", "about": "One truck is still out there, and it carries what everybody waits for. Bring it home before dawn.", "group": "Examples", "minutes": 15, "players": [2, 3], "versus": true, "seats": 4, "problems": [],
			"roles": [{"name": "Commander Riker", "side": "West", "leads": "Riker himself, two rifle squads, and what he brings"}, {"name": "The Quiet Ones", "side": "West", "leads": "1 sniper team, 2 scout teams"}, {"name": "Colonel Voss", "side": "East", "leads": ""}]},
		{"pack": "b", "scenario": "x", "title": "Broken", "about": "", "group": "Examples", "problems": ["no"]}]


func _lobby(id: int, title: String, host: String, people: int, seats: int, more := {}) -> Dictionary:
	var out := {"lobby": id, "title": title, "host": host, "people": people, "seats": seats, "versus": false, "about": "Hold out until help comes.", "minutes": 10 + id, "state": "open", "same_game": true, "locked": false, "removed": false, "box": true, "have": false, "needs": []}
	out.merge(more, true)
	return out


func _roles(role: String) -> Array:
	var one := func(seat, name_, kind, side, unit, who, more := {}) -> Dictionary:
		var out := {"seat": seat, "name": name_, "kind": kind, "side": side, "side_name": side.capitalize(), "unit": unit, "who": who, "about": [], "troops": "", "wins": "", "strong": "", "weak": "", "choices": [], "picks": {},
			"empty": "ai", "picture": "", "face": false, "number": -1, "mine": who == ("Mira" if role == "host" else "Oskar"), "free": who == "", "full": false, "kept": false}
		out.merge(more, true)
		return out
	return [one.call("escort", "Commander Riker", "Character", "west", "rifles", "Mira", {"face": true, "about": ["Riker held this road last winter and lost it. He knows every ditch along it, and his men would follow him anywhere.", "If he falls, they lose heart."],
			"troops": "Riker himself, two rifle squads, and what he brings", "wins": "The truck is home at dawn, and Riker is alive", "strong": "Holding ground, keeping men alive", "weak": "Armour. You have nothing against it.",
			"choices": [{"choice": "brings", "name": "Riker brings", "of": [{"answer": "medic", "name": "A second medic", "about": "More of the wounded come back."}, {"answer": "engineers", "name": "Engineers", "about": "They clear wire and mines."}, {"answer": "gun", "name": "A machine gun", "about": "For holding what you take."}]}], "picks": {"brings": "medic"}}),
		one.call("truck", "The Quiet Ones", "Class", "west", "recon", "Oskar", {"about": ["Six scouts who see far and hit hard once. Find the guns before the truck gets there."], "troops": "1 sniper team, 2 scout teams", "wins": "The truck is home at dawn",
			"choices": [{"choice": "way", "name": "How you go in", "of": [{"answer": "foot", "name": "On foot", "about": "Slow, and hard to notice."}, {"answer": "ride", "name": "By truck", "about": "There in two minutes, and heard by everybody in the valley."}]}], "picks": {"way": "foot"}}),
		one.call("scouts", "Tank platoon", "Class", "west", "tank", "", {"troops": "3 tanks", "about": ["Loud, slow to turn and very hard to stop."], "choices": [{"choice": "load", "name": "Loaded with", "of": [{"answer": "ap", "name": "Shells for armour", "about": ""}, {"answer": "he", "name": "Shells for men", "about": ""}]}], "picks": {"load": "ap"}}),
		one.call("hunters", "Colonel Voss", "Character", "east", "rifles", "Tariq", {"face": true}), one.call("clans", "Hill clans", "Faction", "east", "rifles", "", {"empty": "leave_out"})]


func _view(role: String) -> Dictionary:
	var person := func(i, name_, state, seat, more := {}) -> Dictionary:
		var p := {"number": i, "name": name_, "me": i == (0 if role == "host" else 1), "state": state, "share": 0.0, "ready": false, "seat": seat, "wish": "", "eye": ""}
		p.merge(more, true)
		return p
	return {"role": role, "title": "The last truck", "about": "One truck is still out there, and it carries what everybody waits for. Bring it home before dawn.", "invited": false,
		"people": [person.call(0, "Mira", "host", "escort"), person.call(1, "Oskar", "getting" if role == "host" else "ready", "truck", {"share": 0.42}), person.call(2, "Tariq", "ready", "hunters", {"ready": true}), person.call(3, "Ines", "no_box", "")],
		"seats": _roles(role), "levels": ["easy", "normal", "hard"], "level": "hard", "levels_say": {"hard": "Twelve seconds to stop whoever has seen you, and more men sleep in the barracks by the road"}, "eye": {"on": [], "may": ["units", "control", "triggers", "effects", "messages"] if role == "host" else [], "mine": "", "in_match": "", "holds": false, "missing": [], "plays": {"how": "against", "side": "west", "side_name": "West"}}, "by_host": false, "may_pick": true, "given": [], "turns": "sides" if role == "host" else "", "print": "0123456789abcdef",
		"lines": [["Mira", "This is a Scenario Box game. You need the free mod The Scenario Box to play it."], ["Tariq", "hi"], ["Ines", "one moment, I'm getting it"]],
		"advice": [["together.advice.waiting_one", {"count": 1}], ["together.advice.no_box", {"names": "Ines"}], ["together.advice.empty_ai", {"roles": "Tank platoon"}], ["together.advice.empty_leave_out", {"roles": "Hill clans"}]] if role == "host" else [], "question": {}, "door": false, "running": false, "can_go_in": false, "state": "open",
		"ready": false, "can_media": false, "can_remove": role == "host", "mods": {"done": true, "shared": false, "wants": ["Oskar"], "differs": ["Oskar"], "with": []}}


func _scrolls(what: Node) -> bool:
	while what != null and not what is ScrollContainer:
		what = what.get_parent()
	return what != null


# --- Help -----------------------------------------------------------------------------------------------------------

func _script(path: String) -> GDScript:
	var made := GDScript.new()
	made.source_code = FileAccess.get_file_as_string(box.path_join(path))
	return made if made.reload() == OK else null


func _check(what: String, good: bool) -> void:
	print("%s  %s" % ["ok    " if good else "FAILED", what])
	failed += int(not good)


func _all(kind: String) -> Array:
	return screens.find_children("*", kind, true, false).filter(func(n): return not n.is_queued_for_deletion())


func _button(id: String) -> Button:
	for b in _all("Button"):
		if b.get_meta("id", "") == id:
			return b
	return null


func _press_on(id: String) -> void:
	var b := _button(id)
	_check("there is a button " + id, b != null and not b.disabled)
	if b != null and not b.disabled:
		b.pressed.emit()


func _shows_button(text: String) -> bool:
	return _all("Button").any(func(b): return b.text == text.to_upper())


func _shows(text: String) -> bool:
	return _all("Label").any(func(l): return text in l.text and l.is_visible_in_tree())


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _key(key: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
	await _wait(0.05)


func _shot(name_: String) -> void:
	await _wait(0.35)
	var out: Array = load("res://main.gd")._outside(screens)
	if not out.is_empty():
		_check("%s: nothing sticks out of the window: %s" % [name_, ", ".join(out)], false)
	var far: Array = load("res://main.gd")._not_by_key(screens)
	if not far.is_empty():
		_check("%s: the keys reach every button: %s" % [name_, ", ".join(far)], false)
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join("together-%s.png" % name_))
