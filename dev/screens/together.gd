extends Node
## Shows and tries the window for playing together, with made-up lobbies. See README.md:
##   godot --path dev/screens together.tscn -- --shots=/some/folder

const BOX := "../../scenario_box"

var screens: Node
var words := {}
var said := []
var failed := 0
var shots := ""
var box := ""


func _ready() -> void:
	for part in OS.get_cmdline_user_args():
		if part.begins_with("--shots="):
			shots = part.trim_prefix("--shots=")
	box = ProjectSettings.globalize_path("res://").path_join(BOX).simplify_path()
	words = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("text/en.json")))
	screens = _script("screens/screens.gd").new()
	_check("all scripts load", screens.setup(func(file: String) -> GDScript: return _script("screens/" + file), words))
	screens.said.connect(func(m: Dictionary) -> void: said.append(m))
	add_child(screens)
	screens.know_manager("", "nexusmods.com/defilade/mods/208", true)
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("FAILED  the tries stopped on the way")
		get_tree().quit(1))
	await _wait(0.3)
	await _list()
	await _pick()
	await _host()
	await _guest()
	await _manager()
	await _hostile()
	print("All tries passed." if failed == 0 else "%d tries failed." % failed)
	get_tree().quit(mini(failed, 1))


func _list() -> void:
	screens.show_together(_entries())
	await _wait(0.3)
	_check("it asks for the lobbies at once", said.any(func(m): return m.m == "find"))
	_check("and says that it searches", _shows(words["together.searching"]))
	screens.tell_together({"m": "lobbies", "list": []})
	await _shot("1-none")
	_check("none", _shows(words["together.none"]))
	_check("a tip about the mod manager", _shows(words["tip.lobbies"]))
	screens.tell_together({"m": "lobbies", "list": [_lobby(1, "The last truck", "Mira", 2, 3, {"needs": [{"id": "better_roads", "page": 0}]}), _lobby(2, "Night Bridge", "Oskar", 1, 2, {"locked": true, "have": true}),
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
	_check("most players first, and what can't be joined last: %s" % [order], order == ["row3", "row1", "row2", "row4"])
	_press_on("together.sort.")
	await _wait(0.1)
	order = _all("Button").map(func(b): return b.get_meta("id", "")).filter(func(n): return n.begins_with("row"))
	_check("A to Z: %s" % [order], order == ["row3", "row2", "row1", "row4"])
	find.grab_focus()
	said.clear()
	await _key(KEY_ESCAPE)
	_check("Escape leaves the text field first", said.is_empty() and not find.has_focus())
	await _key(KEY_ESCAPE)
	_check("then the window", said == [{"m": "together_closed"}])


func _pick() -> void:
	_press_on("together.open")
	await _wait(0.2)
	_check("only what can be played", _button("row1") != null and _button("row2") == null)
	await _key(KEY_DOWN)
	await _shot("4-pick")
	said.clear()
	_press_on("together.open_now")
	_check("opening, with what was chosen", said == [{"m": "open", "pack": "b", "scenario": "truck", "kind": "everyone"}])
	screens.tell_together({"m": "note", "text": "Steam doesn't answer. Try again in a moment."})


func _host() -> void:
	screens.tell_together({"m": "room", "view": _view("host")})
	await _shot("5-host")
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
	_check("nobody removes themselves", _button("remove0") == null)
	_press_on("remove3")
	await _wait(0.1)
	_check("asks once more", said.is_empty() and _shows_button(words["together.remove_sure"]))
	await _shot("5b-remove")
	_press_on("remove3")
	_check("removing", said == [{"m": "remove", "number": 3}])
	said.clear()
	_press_on("sit_scouts")
	_press_on("start")
	_check("a free seat, and starting", said == [{"m": "sit", "seat": "scouts"}, {"m": "start_together"}])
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


func _guest() -> void:
	var v := _view("guest")
	v.question = {"state": "offered", "why": "", "title": "The last truck", "version": "1.4", "host": "Mira", "data": 48000, "media": 6400000, "have": "1.3", "needs": ["better_roads"]}
	screens.tell_together({"m": "room", "view": v})
	await _shot("7-guest-asked")
	_check("a tip where mods are missing", _shows(words["tip.question"]))
	said.clear()
	_press_on("together.get")
	_press_on("together.get_without")
	_press_on("together.get_not")
	_check("three answers", said == [{"m": "get", "media": true}, {"m": "get", "media": false}, {"m": "get_not"}])
	v = _view("guest")
	v.can_media = true
	screens.tell_together({"m": "room", "view": v})
	await _shot("8-guest-ready")
	v = v.duplicate(true)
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
	v.door = true
	screens.tell_together({"m": "room", "view": v})
	await _shot("10-guest-password")
	_check("a password is asked for by the game", _shows(words["together.door"]) and not _shows(words["together.question.missing"]))
	screens.tell_together({"m": "out", "text": "The host has left, so the lobby is closed."})
	await _wait(0.1)
	_check("back in the list, with the reason", _shows("The host has left, so the lobby is closed.") and _button("together.open") != null)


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
	v.advice = [["together.advice.no_box", {"names": long}]]
	screens.tell_together({"m": "room", "view": v})
	await _shot("11-long")
	_check("no text can hold a picture or a link", _all("RichTextLabel").is_empty())
	_check("nothing leaves the window", _all("Button").all(func(b): return get_viewport().get_visible_rect().encloses(b.get_global_rect()) or not b.is_visible_in_tree() or b.get_meta("id", "").begins_with("sit") or b.get_meta("id", "").begins_with("row")))
	screens.show_together(_entries(), "This version of Defilade has changed.")
	await _wait(0.1)
	_check("not possible: says why", _button("together.open").disabled and _shows("This version of Defilade has changed."))
	screens.close_together()
	await _wait(0.1)
	_check("gone", not screens.together_is_open())


# --- Made up ------------------------------------------------------------------------------------------------------

func _entries() -> Array:
	return [{"pack": "a", "scenario": "bridge", "title": "Night Bridge", "about": "Take the bridge before the column gets there.", "group": "Night Bridge", "problems": []},
		{"pack": "b", "scenario": "truck", "title": "The last truck", "about": "One truck is still out there, and it carries what everybody waits for. Bring it home before dawn.", "group": "Examples", "problems": []},
		{"pack": "b", "scenario": "x", "title": "Broken", "about": "", "group": "Examples", "problems": ["no"]}]


func _lobby(id: int, title: String, host: String, people: int, seats: int, more := {}) -> Dictionary:
	var out := {"lobby": id, "title": title, "host": host, "people": people, "seats": seats, "versus": false, "about": "Hold out until help comes.", "minutes": 10 + id, "state": "open", "same_game": true, "locked": false, "removed": false, "box": true, "have": false, "needs": []}
	out.merge(more, true)
	return out


func _view(role: String) -> Dictionary:
	var person := func(i, name_, state, seat, more := {}) -> Dictionary:
		var p := {"number": i, "name": name_, "me": i == (0 if role == "host" else 1), "state": state, "share": 0.0, "ready": false, "seat": seat}
		p.merge(more, true)
		return p
	return {"role": role, "title": "The last truck", "about": "One truck is still out there, and it carries what everybody waits for. Bring it home before dawn.", "invited": false,
		"people": [person.call(0, "Mira", "host", "escort"), person.call(1, "Oskar", "getting" if role == "host" else "ready", "truck", {"share": 0.42}), person.call(2, "Tariq", "ready", "hunters", {"ready": true}), person.call(3, "Ines", "no_box", "")],
		"seats": [{"seat": "escort", "name": "Escort", "side": "west", "side_name": "West", "who": "Mira", "mine": role == "host", "free": false}, {"seat": "truck", "name": "Truck", "side": "west", "side_name": "West", "who": "Oskar", "mine": role != "host", "free": false},
			{"seat": "scouts", "name": "Scouts", "side": "west", "side_name": "West", "who": "", "mine": false, "free": true}, {"seat": "hunters", "name": "Hunters", "side": "east", "side_name": "East", "who": "Tariq", "mine": false, "free": false}],
		"lines": [["Mira", "This is a Scenario Box game. You need the free mod The Scenario Box to play it."], ["Tariq", "hi"], ["Ines", "one moment, I'm getting it"]],
		"advice": [["together.advice.waiting_one", {"count": 1}], ["together.advice.no_box", {"names": "Ines"}]] if role == "host" else [], "question": {}, "door": false, "running": false, "can_go_in": false, "state": "open",
		"ready": false, "can_media": false, "can_remove": role == "host", "mods": {"done": true, "shared": false, "wants": ["Oskar"], "differs": ["Oskar"], "with": []}}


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
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join("together-%s.png" % name_))
