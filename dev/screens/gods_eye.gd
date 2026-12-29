extends Node
## Tries the screen of Gods Eye View on a made-up battle, the way a host would use it. See README.md:
##   godot --path dev/screens gods_eye.tscn                     # play with it
##   godot --path dev/screens gods_eye.tscn -- --try --shots=/some/folder

const BOX := "../../scenario_box"

var _asks_for_list := 0
var options := {}
var box := ""
var words := {}
var look: RefCounted
var stage: Node2D
var panel: CanvasLayer
var failed := 0
var closed := 0
var covered := 0.0                     # how far down the screen says that its top is taken
var where: Window                      # the window that mouse and keys go to


func _ready() -> void:
	where = get_window()
	for part in OS.get_cmdline_user_args():
		options[part.get_slice("=", 0).trim_prefix("--")] = part.get_slice("=", 1)
	box = ProjectSettings.globalize_path("res://").path_join(BOX).simplify_path()
	words = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("text/en.json")))
	words = load("res://main.gd")._translated(words, options.get("language", ""), box)
	look = _script("screens/look.gd").new()
	look.words = words
	look.art_home = box.path_join("art") if not options.has("no-art") else ""
	var settings: RefCounted = _script("settings.gd").new()
	settings.file = "user://gods_eye_settings.json"
	settings.writer = _script("format/writer.gd")
	DirAccess.remove_absolute(settings.file)
	settings.put("text_size", int(options.get("text", "100")))
	settings.put("contrast", options.has("contrast"))
	settings.put("calm", options.has("calm"))
	settings.put("side_shapes", options.has("shapes"))
	look.follow(settings)
	stage = preload("res://gods_eye_stage.gd").new()
	stage.look = look
	stage.settings = settings
	stage.words_list = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("format/words.json")))
	stage.signs = _script("screens/editor/symbols.gd").new()
	stage.signs.look = look
	stage.load_part = _script
	add_child(stage)
	panel = _script("screens/gods_eye/panel.gd").new()
	_check("all scripts load", panel.setup(stage, look))
	stage.told.connect(panel.show_message)
	panel.said.connect(stage.hear)
	panel.said.connect(func(m: Dictionary) -> void: closed += int(m.m == "close"))
	add_child(panel)
	stage.told.emit({"m": "opened"})
	stage.tell()
	if not options.has("try"):
		return
	get_tree().create_timer(150.0).timeout.connect(func() -> void:
		print("FAILED  the tries stopped on the way")
		get_tree().quit(1))
	await _wait(0.3)
	await _place()
	await _choose_and_order()
	await _control()
	await _story()
	await _triggers()
	await _tidy_up()
	await _commander()
	await _keys()
	await _rights()
	await _limits()
	await _waits()
	await _without_a_team()
	await _hostile()
	await _question()
	await _in_and_out()
	await _second()
	print(stage.refused)
	_check("every action has the shape that the mode wants", stage.refused.is_empty())
	_check("every word is there", _missing_words().is_empty())
	print("All tries passed." if failed == 0 else "%d tries failed." % failed)
	get_tree().quit(mini(failed, 1))


func _place() -> void:
	await _shot("1-open")
	var count: int = stage.picture.groups.size()
	_check("a new host sees what to try", panel.desk._first != null)
	await _press("bring.mg")
	_check("a press takes it into the hand", panel.hand.held.get("units") == ["mg"] and panel.hand.held.side == "west")
	await _move(_spot(0, 40))
	_check("the line says what a click does", panel.desk.bar._hint.text.contains("Machine gun team") and panel.desk.bar._hint.text.contains("West"))
	await _move(_spot(35, 40))
	_check("and has room for it", panel.desk.bar._hint.size.x > 300 and panel.desk.bar._hint.get_line_count() <= 2)
	_check("a warning where players would see it", panel.desk.bar._hint.text.begins_with(words["eye.hint.seen"]))
	await _shot("2-placing")
	await _click(_spot(0, 40))
	_check("a click puts it there, once", stage.picture.groups.size() == count + 1 and panel.hand.held.is_empty())
	await _wait(0.3)
	_check("what was placed is chosen", panel.hand.chosen == [stage.picture.groups.keys()[-1]])
	if panel.desk.size.y < panel.desk.LOW * panel.desk.look.big:
		_check("in a low window it stands at the top", panel.desk._did.get_global_rect().end.y < panel.desk.size.y * 0.35)
	_check("it says so, with undo", panel.desk._did.visible and panel.desk._did_undo.visible)
	await _key(KEY_Z, true)
	_check("undo takes it back", stage.picture.groups.size() == count)
	await _press("like.tank")
	_check("a favourite stands first", panel.desk.tabs.bring._tiles[0][1] == ["tank"])
	await _press("bring.tank")
	await _click(_spot(-80, 30), true)
	await _click(_spot(-80, 45), true)
	_check("with Shift it stays in the hand", stage.picture.groups.size() == count + 2 and panel.hand.held.a == "place")
	await _click(_spot(-60, 45), false, MOUSE_BUTTON_RIGHT)
	_check("the right button puts it away and orders nothing", panel.hand.held.is_empty() and stage.picture.groups.size() == count + 2)
	await _key(KEY_F, true)
	_check("Ctrl+F leads to the search", panel.desk.tabs.bring.search.has_focus())
	for letter in "hsn":
		await _letter(letter)
	_check("letters go into it and nowhere else", panel.desk.tabs.bring.search.text == "hsn" and not panel.desk._hidden)
	panel.desk.tabs.bring.search.text = "snip"
	panel.desk.tabs.bring.search.text_changed.emit("snip")
	await _key(KEY_ENTER)
	_check("Enter takes the first that fits", panel.hand.held.get("units") == ["snipers"])
	await _key(KEY_ESCAPE)
	_check("Escape puts it away", panel.hand.held.is_empty() and closed == 0)
	panel.desk.tabs.bring.search.text = "nothing like it"
	panel.desk.tabs.bring.search.text_changed.emit("nothing like it")
	_check("nothing found says so", _shows("Nothing is called \"nothing like it\"."))
	await _key(KEY_F, true)
	await _key(KEY_ESCAPE)
	_check("Escape empties the search", panel.desk.tabs.bring.search.text == "")
	await _key(KEY_ESCAPE)
	_check("then gives the keys back", where.gui_get_focus_owner() == null and closed == 0)


func _choose_and_order() -> void:
	panel.hand.choose([])
	var before_it: int = stage.heard.size()
	await _click(_spot(-5, 48), false, MOUSE_BUTTON_RIGHT)
	_check("a right click with nobody chosen says what is missing", _shows("Click a unit first, then right click where it should go.") and stage.heard.slice(before_it).all(func(m): return m.m != "act"))
	await _click(_group("bravo"))
	_check("a click chooses", panel.hand.chosen == ["bravo"] and panel.desk.chosen.visible)
	await _wait(0.4)
	panel.desk._first.hide()               # as in a low window
	panel.hand.pointed = {}
	_check("without room for the first steps, the next one stands at the foot", panel.desk.bar.hint() == words["eye.first.next"].format({"step": words["eye.first.order"]}))
	await _click(_spot(-5, 48), false, MOUSE_BUTTON_RIGHT)
	_check("the right button sends them", stage.picture.groups.bravo.order.get("do") == "move")
	_check("first steps are ticked", panel.desk._first._did.has("order") and panel.desk._first._did.has("place"))
	await _click(_group("e2"), true, MOUSE_BUTTON_RIGHT)
	_check("on an enemy it is an attack, with Shift after the first", stage.picture.groups.bravo.queue.size() == 1 and stage.picture.groups.bravo.queue[0].do == "attack" and stage.picture.groups.bravo.queue[0].get("near") == "e2")
	await _key(KEY_3)
	await _click(_group("hammer"))
	_check("a hold put down on a friend stays with them", stage.picture.groups.bravo.order.get("do") == "hold" and stage.picture.groups.bravo.order.get("near") == "hammer" and panel.desk.kit.order_name(stage.picture.groups.bravo.order).ends_with("Hammer"))
	await _click(_group("hammer"), false, MOUSE_BUTTON_RIGHT)
	_check("on an own vehicle they climb in", stage.picture.groups.bravo.order == {"do": "ride", "vehicle": "hammer"})
	if not panel.desk._first.visible:          # with large text the chosen ones need the room
		panel.hand.choose([])
		await _wait(0.4)
	await _press("first.close")
	panel.hand.choose(["bravo"])
	await _wait(0.4)
	_check("closed first steps stay away", panel.desk._first == null and not stage.settings.value("eye_first_steps"))
	await _click(_group("alpha"))
	await _shot("3-chosen")
	await _key(KEY_3)
	_check("a number holds an order", panel.hand.held.get("do") == "hold" and panel.hand.held.who == ["alpha"])
	await _move(_spot(-10, -20))
	await _shot("4-order")
	await _click(_spot(-10, -20))
	_check("the click says where", stage.picture.groups.alpha.order.get("do") == "hold")
	await _click(_group("alpha"), false, MOUSE_BUTTON_LEFT, true)
	_check("a double click chooses all of that kind", panel.hand.chosen.size() == 2 and "bravo" in panel.hand.chosen)
	await _drag(_spot(-100, -60), _spot(100, 70))
	_check("a box chooses everybody in it", panel.hand.chosen.size() > 8)
	await _shot("5-many")
	_check("both sides are pointed out", _button("only.west") != null)
	var count: int = stage.picture.groups.size()
	await _key(KEY_DELETE)
	_check("removing many asks first", stage.picture.groups.size() == count)
	await _press("only.west")
	_check("only one side stays chosen", panel.hand.chosen_sides() == ["west"])
	await _click(_group("e4"))
	await _key(KEY_DELETE)
	_check("removing one doesn't ask", not stage.picture.groups.has("e4") and not panel.desk.chosen.visible)
	await _key(KEY_Z, true)
	_check("and comes back", stage.picture.groups.has("e4"))
	await _click(_spot(0, -70))


func _control() -> void:
	panel.hand.choose([])
	await _key(KEY_M)
	await _wait(0.4)
	_check("M shows the small map", panel.desk._corner != null and panel.desk._corner.is_visible_in_tree())
	await _shot("3c-corner")
	await _click(panel.desk._corner.get_global_rect().get_center())
	_check("a click on it flies there and orders nothing", stage.heard.any(func(m): return m.m == "go" and m.has("at")))
	stage.middle = Vector2.ZERO
	await _key(KEY_M)
	_check("and away", panel.desk._corner == null)
	await _press("tab.here")
	_check("everybody is in the list, own side first", panel.desk.tabs.here._order[0] == "side:west" and panel.desk.tabs.here._rows.size() == stage.picture.groups.size())
	await _press("here.bravo")
	_check("a row chooses", panel.hand.chosen == ["bravo"])
	await _shot("6-here")
	await _press("here.bravo")
	_check("once more leads there", stage.heard.any(func(m): return m.m == "go" and m.get("who") == ["bravo"]))
	stage.middle = Vector2.ZERO
	await _press("more")
	await _press("safe")
	var one: String = panel.hand.chosen[0]
	_check("nothing can kill them", stage.picture.groups[one].get("safe") == true)
	var called: String = stage.picture.groups[one].title
	await _wait(0.2)
	panel.desk.chosen._name.grab_focus()
	for letter in "ox":
		await _letter(letter)
	stage.picture.groups[one].hurt += 1
	await _wait(0.4)
	_check("a name can be written while they are shot at", panel.desk.chosen._name.has_focus() and panel.desk.chosen._name.text == "ox")
	await _shot("3b-more")
	await _key(KEY_ENTER)
	await _wait(0.3)
	_check("and is taken", stage.picture.groups[one].title == "ox" and _shows("ox"))
	stage.picture.groups[one].title = called
	stage.picture.groups[one].hurt -= 1
	await _press("more")
	await _wait(0.3)
	await _press("lock")
	_check("players can't control this", stage.picture.groups.bravo.players == false)
	await _key(KEY_L)
	_check("L lets them again", stage.picture.groups.bravo.players == true)
	await _key(KEY_C, true)
	panel.hand.choose([])
	await _key(KEY_V, true)
	_check("Ctrl+C and Ctrl+V take a copy in the hand", panel.hand.held.get("a") == "copy" and panel.hand.held.who == ["bravo"])
	await _key(KEY_ESCAPE)
	await _key(KEY_D, true)
	await _click(_spot(-10, 50))
	_check("a copy", panel.hand.held.is_empty() and stage.heard[-2 if stage.heard[-1].m != "act" else -1].get("action", stage.heard[-1].get("action", {})).get("a", "copy") == "copy")
	await _click(_group("e2"))
	_check("nobody is asked for a player on a side without one", _button("lock") == null)
	await _click(_group("bravo"))
	await _press("wait")
	_check("a pause between two orders", stage.picture.groups.bravo.queue.any(func(o): return o.get("do") == "wait"))
	var waiting: Array = stage.picture.groups.bravo.queue.map(func(o): return o.do)
	await _shot("3q-queue")
	await _press("unqueue.0")
	_check("one waiting order can be left out", stage.picture.groups.bravo.queue.map(func(o): return o.do) == waiting.slice(1))
	await _key(KEY_2, true)
	await _click(_spot(0, -70))
	var event := _event(KEY_2)
	event.alt_pressed = true
	Input.parse_input_event(event)
	await _wait(0.05)
	_check("Alt and a number chooses who was kept on it", panel.hand.chosen == ["bravo"] and panel.hand.held.is_empty())
	await _press("tab.here")
	await _press("ai.east")
	_check("a whole side goes to the AI", stage.picture.sides.east.ai)
	await _shot("6-side-ai")
	await _press("tab.bring")
	await _press("bring.rifles")
	var count: int = stage.picture.groups.size()
	await _move(_spot(-20, 60))
	await _key(KEY_ENTER)
	_check("Enter puts it where the mouse is", stage.picture.groups.size() == count + 1 and panel.hand.held.is_empty())
	await _press("meanwhile")
	_check("the own team goes to the AI meanwhile", stage.picture.meanwhile == "ai")


func _story() -> void:
	await _press("tab.tell")
	panel.desk.tabs.tell.text.grab_focus()
	panel.desk.tabs.tell.text.text = "The bridge is open"
	await _key(KEY_ENTER)
	_check("Enter sends a message", stage.heard.any(func(m): return m.m == "act" and m.action == {"a": "say", "text": "The bridge is open", "to": "everyone", "how": "card"}))
	panel.desk.let_go_of_keys()
	if panel.desk.tabs.tell._new_goal != null:
		panel.desk.tabs.tell._new_goal.grab_focus()
		for letter in "hold":
			await _letter(letter)
		await _wait(0.4)
		_check("a goal is written while the battle goes on", panel.desk.tabs.tell._new_goal.text == "hold" and panel.desk.tabs.tell._new_goal.has_focus())
		await _key(KEY_ENTER)
		_check("and is there at once", stage.picture.goals.values().any(func(g): return g.text == "hold"))
		panel.desk.let_go_of_keys()
	await _press("effect.fire")
	await _shot("7-story")
	await _click(_spot(40, 0))
	var last: Dictionary = stage.heard.filter(func(m): return m.m == "act")[-1].action
	_check("artillery where the click was", last.a == "do" and last.steps[0].fire is Array and absf(last.steps[0].fire[0] - 40.0) < 1.0 and last.steps[0].size == "medium")
	await _press("finish.bridge")
	_check("a goal asks first", stage.heard.filter(func(m): return m.m == "act")[-1].action == last)
	await _press("finish.bridge")
	_check("and is done at the second press", stage.heard.filter(func(m): return m.m == "act")[-1].action == {"a": "do", "steps": [{"finish": "bridge"}]})


func _triggers() -> void:
	var last := func() -> Dictionary: return stage.heard.filter(func(m): return m.m == "act")[-1].action
	panel.hand.choose([])
	await _press("tab.triggers")
	var tab: Control = panel.desk.tabs.triggers
	await _shot("t1-triggers")
	await _press("ready.trap")
	_check("a ready-made one asks for its place at once", panel.hand.held.get("a") == "pick" and _button("add").disabled)
	await _shot("t2-place")
	await _click(_spot(30, -30))
	_check("one click fills it", not _button("add").disabled and panel.hand.held.is_empty())
	await _shot("t3-filled")
	await _press("add")
	var made: Dictionary = last.call()
	_check("a trigger as the scenario format has it", made.a == "trigger" and made.event.when.enters is Array and made.event["do"][0].fire == made.event.when.enters)
	_check("back in the list", not tab.busy() and stage.picture.events.has(stage.picture.events.keys()[-1]) and stage.picture.events.values()[-1].by_host)
	await _click(_group("e2"))
	await _press("trigger")
	_check("from the unit it leads here, with what fits it", panel.desk._tab == "triggers" and _button("ready.ambush") != null and _button("ready.trap") == null)
	await _shot("t4-units")
	await _press("ready.ambush")
	await _shot("t5-ambush")
	await _press("add")
	_check("an ambush is two presses", last.call().event == {"when": {"notices": "e2"}, "do": [{"order": "e2", "do": "attack", "place": "$seen_at"}], "repeat": {"rest": "0:30"}})
	_check("what waits for the chosen unit is on top", _shows(panel.look.say("eye.trigger.about")) and _shows(panel.look.say("eye.trigger.others")))
	await _shot("t5-about")
	var latest: String = stage.picture.events.keys()[-1]
	await _press("trigger." + latest)
	await _press("copy." + latest)
	_check("one more like it", tab.busy() and tab.editing == "" and tab.draft.when == {"notices": "e2"} and not _button("add").disabled)
	await _key(KEY_ESCAPE)
	await _press("trigger." + latest)
	await _press("new")
	await _shot("t6-own")
	await _press("when.later")
	await _press("do.card")
	_check("a text is written at once", get_viewport().gui_get_focus_owner() is LineEdit)
	for letter in "go":
		await _letter(letter)
	await _wait(0.4)
	_check("while the battle goes on", get_viewport().gui_get_focus_owner() is LineEdit and get_viewport().gui_get_focus_owner().text == "go")
	stage.picture.goals["new"] = {"text": "Something new", "state": "open"}
	await _wait(0.4)
	_check("and changes", get_viewport().gui_get_focus_owner() is LineEdit and get_viewport().gui_get_focus_owner().text == "go")
	stage.picture.goals.erase("new")
	await _key(KEY_ENTER)
	await _wait(0.3)          # what was written goes away, and the buttons move up
	await _press("and_then")
	await _shot("t7-more")
	await _press("do.bring")
	await _shot("t8-units-place")
	await _click(_spot(60, 40))
	await _click(_spot(-20, 0))
	await _press("blank.do.1.bring")
	await _press("kind.tank")
	await _shot("t9-kinds")
	await _press("that_is_all")
	await _press("blank.when.in")
	await _shot("t10-time")
	await _press("fill.2:00")
	await _shot("t11-long")
	await _press("add")
	made = last.call()
	_check("reinforcements come along", made.event["do"][0] == {"wait": "2:00"} and made["with"].groups.new_group_0.units == ["rifles", "tank"])
	await _press("trigger." + stage.picture.events.keys()[-1])
	await _shot("t12-open")
	_check("open, it says what it waits for", _shows("○  Alpha has lost half  (6 of 4)"))
	await _press("change." + stage.picture.events.keys()[-1])
	_check("it can be changed", tab.busy() and tab.draft.when == {"in": "2:00"})
	await _key(KEY_ESCAPE)
	_check("Escape leaves the draft, not the view", not tab.busy() and closed == 0)
	await _press("run." + stage.picture.events.keys()[-1])
	await _press("theirs")
	await _shot("t13-running")
	_check("one can be stopped", _button("stop." + stage.picture.events.keys()[-1]) != null)
	panel.hand.choose(["e1", "e3", "e5"])
	await _wait(0.4)
	await _press("ready.fall_back")
	await _click(_spot(80, -60))
	await _shot("t14-many")
	await _press("add")
	_check("three units get one each", last.call().a == "many" and last.call().actions.size() == 3)
	await _press("new")
	await _press("when.more")
	await _shot("t15-all-words")
	await _press("leave")
	panel.hand.choose([])


func _keys() -> void:
	panel.hand.choose([])
	await _key(KEY_H)
	_check("H hides the panels", not panel.desk._left.visible)
	await _shot("8-hidden")
	await _key(KEY_ESCAPE)
	_check("Escape brings them back", panel.desk._left.visible and closed == 0)
	await _key(KEY_F1)
	await _wait(0.1)
	await _shot("9-keys")
	var shut: Control = where.gui_get_focus_owner()
	_check("the list of keys fits, with its button", shut is Button and where.get_visible_rect().encloses(shut.get_global_rect()))
	_check("the keys belong to the sheet", stage.heard[-1] == {"m": "keys", "on": false})
	await _key(KEY_ESCAPE)
	await _key(KEY_TAB)
	_check("Tab goes into the panels", where.gui_get_focus_owner() != null)
	await _key(KEY_ESCAPE)
	await _key(KEY_SPACE)
	_check("Space pauses", stage.picture.paused)
	await _key(KEY_SPACE)
	await _key(KEY_ESCAPE)
	_check("with nothing left, Escape leads back to the team", closed == 1)
	_check("W and Q are left to the camera", not panel.desk._key(_event(KEY_W)) and not panel.desk._key(_event(KEY_Q)))


class Idle extends RefCounted:
	var who := []
	func idle() -> Dictionary:
		return {"who": who, "men": 12, "vehicles": 0}


# The sheet for the AI commander.
func _commander() -> void:
	var tab: String = panel.desk._tab
	var c: Dictionary = stage.picture.commander
	await _press("tab.here")
	await _press("commander.east")
	await _wait(0.1)
	_check("the sheet comes with that side", panel.desk._command != null and panel.desk._command._choice.sides == ["east"])
	await _shot("8c-commander")
	await _press("commander.may.fire")
	_check("what it may do is said", c.fire)
	panel.desk._command._wish.grab_focus()
	for letter in "wzg":
		await _type(letter)
	_check("letters go into the line, not to the camera or the battle", panel.desk._command._wish.text == "wzg")
	panel.desk._command._wish.text = "Attack in waves, but let us hold the bridge"
	await _press("commander.start")
	_check("it begins", c.on and c.sides == ["east"] and c.wish.begins_with("Attack in waves"))
	c.merge({"heard": true, "locked": 2, "plan": "Two squads go along the river, the tank waits behind the wood until the bridge is lost.", "steps": [{"n": 1, "t": 65.0, "text": "\"Guns\": holds this place", "why": "They cover the bridge", "can": true, "gone": false}, {"n": 2, "t": 80.0, "text": "Rifle squad on the way by Truck, 300 m to go", "why": "A reserve", "can": true, "gone": false}]}, true)
	stage.tell()
	await _wait(0.1)
	_check("what it did is there with its reason", _shows("They cover the bridge") and _shows(words["eye.commander.is.here"]))
	await _shot("8d-commander-at-work")
	await _press("commander.back.1")
	_check("each step can be taken back", c.steps[0].gone and _button("commander.back.1") == null)
	await _press("commander.wait")
	_check("it waits", c.paused)
	await _press("commander.go_on")
	await _press("commander.free")
	_check("everybody is free again", c.locked == 0 and _button("commander.free") == null)
	await _press("commander.stop")
	_check("and it ends", not c.on)
	c.alone = false
	c.can = "With other players, an AI commands only once all of them have agreed to that."
	c.can_ask = true
	stage.tell()
	await _wait(0.1)
	_check("with others it asks first", _button("commander.ask") != null and _button("commander.start").disabled and _button("commander.may.fire") == null)
	await _shot("8e-commander-with-others")
	panel.desk.step_back()
	await _wait(0.1)
	_check("Escape closes it", panel.desk._help == null)
	c.merge({"alone": true, "can": "", "can_ask": false}, true)
	stage.tell()
	await _press("tab." + tab)


func _type(letter: String) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = OS.find_keycode_from_string(letter.to_upper())
		e.unicode = letter.unicode_at(0) if down else 0
		e.pressed = down
		where.push_input(e)
	await _wait(0.03)


func _tidy_up() -> void:
	var kit: RefCounted = panel.desk.kit
	var had = kit.units
	var idle := Idle.new()
	kit.units = idle
	var most: Array = stage.picture.limits.men.duplicate()
	stage.tell()
	_check("nothing to tidy up while there is room", _button("tidy") == null)
	stage.picture.limits.men[1] = 10
	stage.tell()
	await _press("tidy")
	_check("nobody can go", _shows(words["eye.tidy.nobody"]) and panel.desk._tidy == null)
	idle.who = ["guns", "alpha"]
	await _press("tidy")
	await _wait(0.1)
	_check("who could go is chosen", panel.hand.chosen == ["guns", "alpha"] and panel.desk._tidy != null)
	await _shot("8b-tidy")
	await _press("tidy.no")
	_check("a no changes nothing", panel.desk._tidy == null and panel.hand.chosen.is_empty() and stage.picture.groups.has("guns"))
	await _press("tidy")
	await _click(_group("e2"))
	_check("the question goes when somebody else is chosen", panel.desk._tidy == null)
	await _press("tidy")
	await _press("tidy.yes")
	_check("a yes is one step", stage.heard.filter(func(m): return m.m == "act")[-1].action == {"a": "remove", "who": ["guns", "alpha"]})
	await _key(KEY_Z, true)
	stage.picture.limits.men = most
	kit.units = had
	stage.tell()


## In a window that doesn't hold the battle.
func _waits() -> void:
	_check("the list is only for whoever decides", _button("list") == null)
	var had: Dictionary = stage.picture.get("rights", {})
	var alone: bool = stage.picture.get("alone", false)
	stage.picture.merge({"rights": had.merged({"leader": true}, true), "alone": false}, true)
	stage.tell()
	await _wait(0.1)
	_asks_for_list = 0
	panel.wants_list.connect(func() -> void: _asks_for_list += 1, CONNECT_ONE_SHOT)
	await _press("list")
	_check("who has it", _asks_for_list == 1)
	await _shot("10f-leader")
	stage.picture.merge({"rights": had, "alone": alone}, true)
	stage.tell()
	for one in [["eye.waits", {"count": 1}], ["eye.waits.slow", {"count": 3, "slow": true}], ["eye.waits.broken", {"open": false}], ["eye.waits.behind", {"behind": true}]]:
		stage.told.emit({"m": "waits", "count": 0, "slow": false, "open": true, "behind": false, "of": []}.merged(one[1], true))
		await _wait(0.1)
		var line: Label = panel.desk._waits
		_check("it says what it waits for: " + one[0], line.visible and line.text == words[one[0]].format(one[1]) and Rect2(Vector2.ZERO, panel.desk.size).encloses(line.get_global_rect()))
		if one[0] == "eye.waits.slow":
			await _shot("10e-waiting")
	stage.told.emit({"m": "waits", "count": 0, "slow": false, "open": true, "behind": false, "of": []})
	_check("and nothing when it doesn't", not panel.desk._waits.visible)


## Somebody who only looks from above: a role without soldiers, or a host without a role.
func _without_a_team() -> void:
	var before: Dictionary = stage.picture.duplicate(true)
	panel.hand.choose([])
	stage.picture.own_side = ""
	stage.tell()
	await _wait(0.1)
	_check("without a team nothing is said of one", not _shows(words["eye.meanwhile"]) and _button("back").text == words["eye.watch"].to_upper())
	_check("the players' side keeps its colour", panel.desk.kit.side_colour("west") == look.OURS and panel.desk.kit.side_colour("east") == look.THEIRS)
	await _press("tab.bring")
	panel.desk.tabs.bring.side = ""
	stage.tell()
	_check("and a new unit has a side", panel.desk.tabs.bring.side == "west")
	var chosen_before: String = panel.desk.tabs.bring.leads
	panel.desk.tabs.bring.leads = ""
	_check("and whoever brings it in leads it, without a team", panel.desk.tabs.bring._leader() == "story")
	panel.desk.tabs.bring.leads = chosen_before
	panel.desk._show_first()
	stage.tell()
	_check("the first steps are the four, with another way back", panel.desk._first.steps == ["look", "place", "order", "back"] and _shows(words["eye.first.watch"].format({"key": panel.desk.kit.key})))
	await _shot("10b-without-a-team")
	stage.picture.rights.may = ["messages"]
	stage.tell()
	await _wait(0.1)
	_check("who may only send messages is shown that", panel.desk._first.steps == ["look", "tell", "back"] and _shows(words["eye.first.tell"]) and not _shows(words["eye.first.place"]))
	await _press("tab.tell")
	await _shot("10c-only-messages")
	panel.desk.show_help()
	await _wait(0.1)
	_check("the list of keys has only those that work", not _shows(words["eye.key.lock.does"]) and _shows(words["eye.key.go.does"]) and _shows(words["eye.key.back.watch"]))
	await _shot("10d-keys-only-messages")
	panel.desk.show_help()
	panel.desk._first.done.emit()
	stage.picture = before
	stage.tell()


func _rights() -> void:
	stage.picture.rights.may = ["messages"]
	stage.picture.alone = false
	stage.picture["others"] = {"here": 1, "late": ["Mira"], "heavy": true}
	stage.picture["skirmish"] = true
	stage.picture.seats["second"] = {"title": "Mira", "side": "west", "here": true}
	stage.tell()
	await _press("tab.bring")
	_check("what isn't allowed says why", panel.desk._off.visible and not panel.desk.tabs.bring.visible)
	await _click(_group("alpha"))
	_check("nor orders", not panel.desk.bar._orders.visible)
	await _click(_spot(0, 0), false, MOUSE_BUTTON_RIGHT)
	_check("nor by the right button", stage.heard[-1].get("m") != "act")
	await _press("tab.tell")
	await _shot("10-rights")
	stage.picture.rights.may = ["units", "control", "triggers", "effects", "messages"]
	stage.tell()
	await _click(_spot(0, -70))
	await _click(_group("alpha"))
	await _shot("11-two-players")
	stage.picture.groups.alpha.merge({"owner": "player", "seat": "second"}, true)
	stage.tell()
	await _press("tab.here")
	_check("the list says whose group it is", panel.desk.tabs.here._rows.alpha.under.text.contains(panel.desk.kit.look.plain(stage.picture.seats.second.title, 24)))
	await _press("tab.bring")
	_check("with two players one can say whose", _shows(words["eye.chosen.seat"]))
	# Somebody asks the host to look.
	panel.covers_top.connect(func(to: float) -> void: covered = to)
	stage.picture.others = {"here": 2, "calls": [{"who": 4, "name": "Mira", "role": "Scout", "ago": 1.0, "at": [10.0, 20.0]}, {"who": 5, "name": "W".repeat(60), "role": "", "ago": 9.0}], "muted": []}
	stage.tell()
	await _wait(0.1)
	_check("notes for the players begin below it", covered > panel.desk._calls.get_global_rect().end.y)
	await _shot("12-called")
	_check("who calls stands at the top, and only a place can be gone to", _shows("Mira (Scout) is calling you") and panel.desk._calls.get_child_count() == 2 and panel.desk._calls.get_child(0).find_children("*", "Button", true, false).size() == 2)
	await _press("call_go")
	_check("the host goes there", stage.heard[-1] == {"m": "call_go", "who": 4})
	await _press("call_mute")
	_check("or wants no more of it", stage.heard[-1] == {"m": "call_mute", "who": 5, "on": true})
	stage.picture.others.calls = []
	stage.tell()
	await _press("call_undo")
	_check("which can be taken back", stage.heard[-1] == {"m": "call_mute", "who": 5, "on": false})
	stage.picture.others = {"here": 1, "late": ["Mira"], "heavy": true}
	stage.tell()
	_check("then nothing is left of it", panel.desk._calls.get_child_count() == 0)
	# The other player leads the other side.
	_check("nobody plays there, so nobody can be given units", not panel.desk.kit.is_led("east"))
	stage.picture.seats.second.side = "east"
	stage.tell()
	panel.hand.choose(panel.desk.kit.groups_of("east").slice(0, 1))
	await _wait(0.1)
	_check("an opponent's units can be handed over and locked, too", _button("lock") != null and panel.desk.chosen.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text.contains(words["eye.owner.player"])))
	stage.picture.seats.second.side = "west"
	stage.tell()
	panel.hand.choose([])


# What a mission lets its God spend. The numbers count as in gods_eye/limits.gd, and stage.pay stands in for the battle.
func _limits() -> void:
	var before: Dictionary = stage.picture.duplicate(true)
	panel.hand.choose([])
	stage.picture.own_side = ""
	stage.picture.places = {"wall": {"at": [-60, 30], "radius": 22, "name": "Wall"}, "farm": {"at": [0, 60], "radius": 20, "name": "Farm"}}
	stage.picture["allowance"] = {"limits": {"resources": {"infantry": {"name": "Infantry", "sign": "men"}, "supplies": {"name": "Supplies", "each_minute": 12}},
		"can": {"squads": {"do": "bring", "units": ["rifles", "mg", "medic"], "side": "west", "costs": {"infantry": 1}, "for_each": "man", "places": ["wall", "farm"]},
			"tank": {"do": "bring", "units": ["tank"], "side": "west", "costs": {"supplies": 40}, "most": 1}, "smoke": {"do": "smoke", "for": "0:25", "most": 2, "rest": "1:00"},
			"guns": {"do": "fire", "name": "Guns of the fleet", "size": "large", "for": "0:20", "costs": {"supplies": 20}}, "heal": {"do": "heal", "side": "west", "costs": {"supplies": 5}}}},
		"resources": {"infantry": 14.0, "supplies": 26.5}, "can": {"tank": {"left": 1, "ready_at": 0.0}, "smoke": {"left": 2, "ready_at": 0.0}}}
	stage.tell()
	await _wait(0.2)
	_check("a card says once that there is only so much", _shows(words["eye.limit.card"]))
	await _press("tab.bring")
	await _shot("15-limits")
	await _press("limit.close")
	var bring: Control = panel.desk.tabs.bring
	_check("what there is stands below the tabs", _shows("Infantry") and _shows("14") and _shows("26") and _shows("+12 a minute"))
	_check("only what the mission has is offered", bring._tiles.map(func(t: Array) -> String: return t[1][0]) == ["rifles", "mg", "medic", "tank"] and bring.side == "west")
	_check("without tabs, search and choices that lead nowhere", _button("tab.triggers") == null and not bring.search.visible and not _shows(words["eye.bring.leads"]) and _button("like.mg") == null)
	await _press("bring.tank")
	_check("what can't be paid says why, and when it can", panel.hand.held.is_empty() and _shows("You need 14 more Supplies. Enough in about 1:10."))
	await _press("bring.rifles")
	await _move(_spot(10, -40))
	_check("the hand knows where it may go", not panel.hand.good and panel.desk.bar._hint.text.begins_with("Only here: Wall, Farm.") and stage.heard.any(func(m: Dictionary) -> bool: return m.m == "spots" and m.of.size() == 2))
	var count: int = stage.picture.groups.size()
	await _click(_spot(10, -40), true)
	_check("and a click elsewhere asks for nothing", stage.picture.groups.size() == count and _shows("Only here: Wall, Farm."))
	await _move(_spot(-60, 25))
	_check("the price stands at the foot", panel.hand.good and panel.desk.bar._hint.text.begins_with("Costs 8 Infantry."))
	await _shot("15b-limits-placing")
	await _click(_spot(-60, 25))
	await _wait(0.2)
	_check("then less is left", stage.picture.groups.size() == count + 1 and _shows("6") and stage.heard[-1].m == "spots" or _shows("6"))
	await _press("bring.rifles")
	_check("something smaller is named", _shows("Infantry left: 6. Still possible: Machine gun team."))
	await _press("tab.tell")
	_check("no words to the players, no goals to end", not panel.desk.tabs.tell.text.is_visible_in_tree() and _button("finish.bridge") == null and _button("goal.new") == null and _button("effect.look") == null)
	_check("effects say what is left of them", _button("limit.smoke").text == "Smoke   2 left" and _button("limit.guns").text == "Guns of the fleet   20 Supplies")
	await _press("limit.smoke")
	_check("the step is the maker's", panel.hand.held.steps == [{"smoke": "$here", "for": "0:25"}])
	await _click(_spot(0, 0))
	await _wait(0.4)
	_check("the wait runs down on its button", _button("limit.smoke").text.begins_with("Smoke   0:5") or _button("limit.smoke").text == "Smoke   1:00")
	await _press("limit.smoke")
	_check("and says so when pressed", panel.hand.held.is_empty() and panel.desk._did_label.text.begins_with("Ready again in "))
	await _shot("15c-limits-effects")
	await _click(_group("alpha"))
	_check("nobody is led who can't be", _button("trigger") == null and _button("lock") == null and _button("copy") == null and not panel.desk.bar._orders.visible)
	_check("healing has its price", _button("heal").text.ends_with("5 Supplies"))
	await _shot("15d-limits-chosen")
	var asked: int = stage.heard.size()
	await _click(_spot(-20, -20), false, MOUSE_BUTTON_RIGHT)
	await _key(KEY_DELETE)
	_check("nor by keys and mouse", stage.heard.slice(asked).all(func(m: Dictionary) -> bool: return m.m != "act"))
	panel.desk.show_help()
	await _wait(0.1)
	_check("the list of keys has only those that work here", not _shows(words["eye.key.lock.does"]) and not _shows(words["eye.key.remove.does"]) and _shows(words["eye.key.place.does"]))
	panel.desk.show_help()
	panel.hand.choose([])
	stage.picture.allowance.resources.infantry = 0.0
	stage.picture.allowance.can.tank.left = 0
	stage.tell()
	await _press("tab.bring")
	_check("nothing left says what still works", _shows("Nothing left to send. You can still look around and use: Smoke, Guns of the fleet, Heal."))
	await _shot("15e-limits-nothing-left")
	# A mission with a single thing, and without anything to spend.
	stage.picture.allowance = {"limits": {"can": {"smoke": {"do": "smoke", "for": "0:25"}}}}
	stage.tell()
	await _wait(0.1)
	_check("only its tabs are there", _button("tab.bring") == null and _button("tab.tell") != null and panel.desk._tab == "tell" and not panel.desk._spend.visible)
	stage.picture = before
	stage.tell()
	await _wait(0.1)
	_check("without limits everything is back", _button("tab.bring") != null and _button("tab.triggers") != null and not panel.desk._spend.visible)
	await _press("tab.bring")
	_check("and nothing has a price", bring.search.visible and bring._tiles.all(func(t: Array) -> bool: return t[2] == null))


# A stranger's scenario brings the names.
func _hostile() -> void:
	var g: Dictionary = stage.picture.groups.alpha
	g.title = "[img]res://x[/img] " + "W".repeat(500)
	stage.picture.goals["x"] = {"text": "Y".repeat(3000), "state": "open"}
	for i in 200:
		stage._add("many_%d" % i, "", ["rifles"], "east", Vector2(i % 20, i / 20.0) * 6.0)
	var t := Time.get_ticks_usec()
	for i in 10:
		panel.hear({"m": "picture", "picture": stage.picture})
	print("        a picture with %d groups takes %.1f ms" % [stage.picture.groups.size(), (Time.get_ticks_usec() - t) / 10000.0])
	stage.tell()
	await _press("tab.here")
	_check("a long list ends somewhere", panel.desk.tabs.here._rows.size() <= 80 and panel.desk.tabs.here._more.visible)
	await _shot("12-hostile")
	panel.hand.choose(["alpha"])
	await _wait(0.4)
	await _shot("12-hostile")
	var window: Rect2 = get_viewport().get_visible_rect()
	_check("the way back and all orders are in the window", window.encloses(_button("back").get_global_rect()) and panel.desk.bar._order_buttons.all(func(b) -> bool: return window.encloses(b.get_global_rect())))
	_check("nothing pushes a panel out of the window", panel.desk.chosen.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x and panel.desk._left.size.x < 420 * look.big)


# A question of the story while the host is up here.
func _question() -> void:
	var screens: Node = _script("screens/screens.gd").new()
	screens.setup(func(file: String) -> GDScript: return _script("screens/" + file), words)
	add_child(screens)
	move_child(screens, 0)
	screens.use_settings(stage.settings)
	panel.keys_elsewhere = screens.answers_with_keys
	for seat in ["above", "first"]:
		screens.begin_scenario({"data": {"title": "x", "seats": {"above": {"name": "Umpire"}, "first": {"side": "west"}}}, "people": {}, "seat": seat, "alone": false, "host": true})
		_check("the goals are called theirs only for a role without a side: " + seat, screens._talk._goals_title.text.to_lower() == words["goals.theirs" if seat == "above" else "goals.title"].to_lower())
	screens.begin_scenario({"data": {"title": "x", "goals": {"hold": {"text": "Hold the bridge"}}}, "people": {}, "seat": "first", "alone": false, "host": true})
	screens.show({"m": "goal", "goal": "hold", "state": "open", "text": "Hold the bridge"})
	screens.show({"m": "mark", "mark": 1, "text": "The convoy is at the mill"})
	panel.desk._show_first()
	await _wait(0.1)
	_check("the first steps cover no words of the story", not screens._talk._notice.get_global_rect().intersects(panel.desk._first.get_global_rect()))
	screens.show({"m": "card", "text": "Two Sides", "under": "", "seconds": 6.0})
	screens.cover_goals(true)
	await _wait(0.1)
	_check("a title card makes room", screens._talk._card == null)
	screens.show({"m": "card", "text": "Two Sides", "seconds": 6.0})
	await _wait(0.1)
	_check("one that comes later is only a line", screens._talk._notice != null and screens._talk._notice.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "The players read: Two Sides") and screens._talk._card == null)
	screens.show({"m": "ask", "ask": 1, "text": "Blow the bridge?", "choices": ["Yes", "No"], "default": 1, "until": 40.0, "seats": ["first"]})
	panel.covers_bottom.connect(screens.bottom_is_taken)
	panel.hand.choose(["alpha"])
	await _wait(0.4)
	var answers_at: Array = screens._talk._choices.map(func(b: Button) -> Rect2: return b.get_global_rect())
	_check("the orders cover no answer", not panel.desk.bar._order_buttons.is_empty() and panel.desk.bar._order_buttons.all(func(b) -> bool: return answers_at.all(func(a: Rect2) -> bool: return not a.intersects(b.get_global_rect()))) and answers_at.all(func(a: Rect2) -> bool: return a.position.y > 0.0))
	await _shot("12-question")
	panel.hand.choose([])
	var answers := []
	screens.said.connect(func(m: Dictionary) -> void: answers.append(m))
	var before := closed
	await _key(KEY_F6)
	await _key(KEY_ESCAPE)
	_check("Escape only leaves the question", closed == before and not screens.answers_with_keys())
	await _key(KEY_F6)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check("the arrows and Enter answer it", answers.size() == 1 and answers[0].get("choice") == 2)
	panel.desk._first.done.emit()
	await _mission(screens, answers)
	screens.queue_free()
	panel.keys_elsewhere = Callable()


# The mission's own numbers and buttons, which stand beside the goals everywhere else.
func _mission(screens: Node, answers: Array) -> void:
	await _wait(0.3)
	screens._talk.close_ask()
	_check("without numbers or buttons there is no tab for them", _button("tab.mission") == null)
	panel.mission = screens.for_above
	panel.calls_for = screens.call_for
	panel._memory.erase("saw_mission")
	panel.settings.put("eye_first_steps", true)
	stage.told.emit({"m": "closed", "why": ""})
	screens.show({"m": "counter", "counter": "fog", "state": "open", "text": "Until the fog lifts", "have": 521.0, "unit": "seconds"})
	screens.show({"m": "counter", "counter": "feet", "state": "open", "text": "On their feet", "have": 14.0, "need": 19})
	var all := {"mill": "Men at the mill", "wood": "Men in the wood", "car": "An armoured car for the chapel", "smoke": "Smoke to hide Holt's squad", "help": "Get the wounded up, new ammunition"}
	for name in all:
		screens.show({"m": "call", "call": name, "state": "ready", "text": all[name]}.merged({"left": 2} if name == "smoke" else {}))
	stage.told.emit({"m": "opened"})
	stage.tell()
	await _wait(0.6)
	_check("what the mission has for a player is open at first", panel.desk._tab == "mission" and _shows("Until the fog lifts") and _shows("8:41") and all.values().all(func(t: String) -> bool: return _shows(t)))
	var window: Rect2 = get_viewport().get_visible_rect()
	_check("all of its buttons are in the panel", all.keys().all(func(n: String) -> bool: return _button("mission." + n) != null and panel.desk._left.get_global_rect().encloses(_button("mission." + n).get_global_rect())))
	_check("beside the first steps, which name them", panel.desk._first.steps.has("call") and panel.desk._first.visible and not panel.desk._first.get_global_rect().intersects(panel.desk._left.get_global_rect()) and window.encloses(panel.desk._first.get_global_rect()))
	await _shot("12b-mission")
	answers.clear()
	await _press("mission.mill")
	_check("a press calls for it, as beside the goals", answers.size() == 1 and answers[0].get("m") == "call" and answers[0].get("call") == "mill")
	await _wait(0.1)
	_check("and it can't be pressed twice", _button("mission.mill").disabled and panel.desk._first._did.has("call"))
	screens.show({"m": "call", "call": "mill", "state": "gone"})
	screens.show({"m": "call", "call": "wood", "state": "rests", "text": all.wood, "until": 60.0})
	await _wait(0.4)
	_check("one that is gone goes, one that rests says how long", _button("mission.mill") == null and _button("mission.wood").disabled and _shows("1:00"))
	await _press("tab.bring")
	await _wait(0.3)
	var roomy: bool = window.size.y >= 640.0 * look.big
	_check("the numbers stay in sight where there is room", _shows("On their feet") == roomy)
	await _shot("12c-mission-bring-in")
	await _key(KEY_F6)
	await _wait(0.4)
	_check("its key leads to the buttons", panel.desk._tab == "mission" and screens.answers_with_keys())
	await _shot("12d-mission-keys")
	await _key(KEY_ENTER)
	_check("and Enter calls", answers.size() == 2 and answers[1].get("call") == "car")
	panel.hand.choose(["alpha"])
	await _wait(0.4)
	await _shot("12e-mission-chosen")
	await _press("tab.mission")
	await _wait(0.4)
	_check("a press on the tab brings them back beside whoever is chosen", _button("mission.smoke") != null)
	panel.hand.choose([])
	for name in all:
		screens.show({"m": "call", "call": name, "state": "gone"})
	for name in ["fog", "feet"]:
		screens.show({"m": "counter", "counter": name, "state": "gone"})
	await _wait(0.4)
	_check("once nothing is left, the tab goes", _button("tab.mission") == null and panel.desk._tab == "bring")
	panel.desk._first.done.emit()
	await _press("tab.here")
	panel.mission = Callable()
	panel.calls_for = Callable()


func _in_and_out() -> void:
	stage.told.emit({"m": "closed", "why": "The battle is over."})
	await _wait(0.1)
	_check("closed, nothing is left but the reason", panel.desk == null and panel.get_child_count() == 1 and _shows("The battle is over."))
	stage.tell()
	stage.told.emit({"m": "opened"})
	stage.tell()
	await _wait(0.1)
	_check("and it comes back as it was left", panel.desk._tab == "here" and panel._why == null and panel.desk.tabs.bring._recent[0] == "rifles")
	stage.told.emit({"m": "closed", "why": ""})
	stage.told.emit({"m": "refused", "why": "Not in this lobby."})
	stage.told.emit({"m": "hint", "key": "F7"})
	await _wait(0.1)
	_check("a line says that it exists", _shows("F7: Gods Eye View. Change the battle from above."))


# The map in a window of its own.
func _second() -> void:
	stage.picture.groups.erase("alpha")
	for i in 200:
		stage.picture.groups.erase("many_%d" % i)
	stage.picture.goals.erase("x")
	stage.told.emit({"m": "opened", "inside": true, "window": false})
	stage.tell()
	await _press("window")
	await _wait(0.4)
	var second: Window = panel.second
	_check("the map opens in a window of the system", second != null and second.visible and second.get_window_id() > 0)
	if second == null:
		return
	where = second
	_check("the land is on it", second._ground._land.size() == 8)
	_check("the ford lies on its river", not second._ground.symbols.ford_of(stage.land().map.country.fords.ford).is_empty())
	var at: Vector2 = second.view.to_screen(Vector2(-10, 60))
	stage.picture["others"] = {"here": 1, "calls": [{"who": 4, "name": "Mira", "role": "", "ago": 1.0, "at": [40.0, 70.0]}, {"who": 5, "name": "x", "ago": 1.0, "at": ["a", null]}]}
	stage.tell()
	await _wait(0.3)
	await _shot("13a-called")
	stage.picture.erase("others")
	stage.tell()
	await _press("tab.bring")
	await _press("bring.mg")
	_check("what is taken there is in the hand in both", panel.hand.held.get("units") == ["mg"])
	await _move(at)
	await _shot("13-second")
	var count: int = stage.picture.groups.size()
	await _click(at)
	var made: Dictionary = stage.picture.groups[stage.picture.groups.keys()[-1]]
	_check("a click on the map puts it there", stage.picture.groups.size() == count + 1 and Vector2(made.at[0], made.at[1]).distance_to(Vector2(-10, 60)) < 1.0)
	_check("the answer stands in that window", second.desk._did.visible)
	await _click(second.view.to_screen(Vector2(stage.picture.groups.bravo.at[0], stage.picture.groups.bravo.at[1])))
	await _shot("13b-second-chosen")
	second.desk.tell_did({"ok": false, "why": "A long reason why this can't be done here and now, with more words than any window has room for in one line. ".repeat(2)})
	await _wait(0.2)
	await _shot("13c-long")
	var room := Rect2(Vector2.ZERO, second.get_visible_rect().size)
	_check("a long message stays between the panels", room.encloses(second.desk._did.get_global_rect()) and second.desk._did.get_global_rect().end.x <= second.desk.chosen.get_global_rect().position.x + 1.0)
	second.desk._did_left = 0.01
	await _key(KEY_F, true)
	_check("Ctrl+F finds the search, also in a folded panel", where.gui_get_focus_owner() == second.desk.tabs.bring.search and second.desk.tabs.bring.is_visible_in_tree())
	await _key(KEY_ESCAPE)
	panel.hand.choose([])
	await _click(second.view.to_screen(Vector2(stage.picture.groups.bravo.at[0], stage.picture.groups.bravo.at[1])))
	_check("a click chooses, for both", panel.hand.chosen == ["bravo"] and panel.desk.chosen.visible and second.desk.chosen.visible)
	await _click(second.view.to_screen(Vector2(-40, 70)), false, MOUSE_BUTTON_RIGHT)
	_check("the right button orders", stage.picture.groups.bravo.order.get("do") == "move")
	await _drag(second.view.to_screen(Vector2(stage.picture.groups.bravo.at[0], stage.picture.groups.bravo.at[1])), second.view.to_screen(Vector2(-60, 60)))
	_check("pulling moves who is chosen", stage.heard.any(func(m): return m.m == "act" and m.action.a == "put"))
	await _drag(second.view.to_screen(Vector2(-130, -40)), second.view.to_screen(Vector2(-10, 90)))
	_check("a frame chooses who is in it", panel.hand.chosen.size() > 3)
	var middle: Vector2 = second.view.centre
	var down := _event(KEY_W)
	down.window_id = second.get_window_id()
	Input.parse_input_event(down)
	await _wait(0.15)
	var up: InputEventKey = down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(0.05)
	_check("W flies over the map", second.view.centre.y < middle.y - 2.0 and second._keys.is_empty())
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	_check("Escape never closes it", panel.second == second and stage.picture.inside)
	where = get_window()
	await _press("back")
	_check("back with the team, the map stays", panel.desk == null and panel.second == second and not stage.picture.inside)
	where = second
	for g in stage.picture.groups.values():
		g["seen"] = false
	stage.tell()
	await _wait(0.05)
	_check("and shows only what the team sees", second._ground.units.filter(func(u): return u[1] == "groups" and u[2].side == "east").is_empty())
	await _press("see")
	_check("or everybody", not second._ground.units.filter(func(u): return u[1] == "groups" and u[2].side == "east").is_empty())
	var frame := Rect2(Vector2.ZERO, second.get_visible_rect().size)
	_check("both ways out are in the window", ["window", "back"].all(func(id): return _button(id) != null and frame.encloses(_button(id).get_global_rect())))
	await _shot("14-second-alone")
	second.position = Vector2i(40, 50)
	await _wait(0.1)
	await _press("window")
	where = get_window()
	_check("closed, it is remembered", panel.second == null and stage.settings.value("eye_window").size() == 5 and stage.settings.value("eye_window")[4] == 0)
	_check("the game has its keys again", stage.heard.filter(func(m): return m.m == "hands").is_empty() or stage.heard.filter(func(m): return m.m == "hands")[-1].on)
	_places()


# Where the window goes, for monitors that nobody here has.
func _places() -> void:
	var place: Callable = _script("screens/gods_eye/second.gd").place
	var left := Rect2i(-1920, 0, 1920, 1040)
	var home := Rect2i(0, 0, 2560, 1400)
	var right := Rect2i(2560, 200, 1920, 1040)
	_check("a monitor on the right comes first", right.encloses(place.call([], [left, home, right], 1)))
	_check("or the other one", left.encloses(place.call([], [left, home], 1)))
	_check("with one monitor it is at its right edge", home.encloses(place.call([], [home], 0)) and place.call([], [home], 0).end.x == home.end.x)
	_check("it comes back to where it was", place.call([2700, 300, 1000, 700, 0], [home, right], 0) == Rect2i(2700, 300, 1000, 700))
	_check("a monitor that is gone doesn't hide it", home.encloses(place.call([2700, 300, 1000, 700, 0], [home], 0)))
	_check("nor a strange number", home.encloses(place.call([99999, -99999, 1, 1, 0], [home], 0)))


func _missing_words() -> Array:
	var out := []
	for path in ["panel", "desk", "second", "kit", "hand", "bring", "here", "chosen", "tell", "bar", "help", "triggers", "commander"]:
		var found := RegEx.create_from_string("\"(eye\\.[a-z_.]*[a-z_])\"")
		for m in found.search_all(FileAccess.get_file_as_string(box.path_join("screens/gods_eye/%s.gd" % path))):
			if not words.has(m.get_string(1)):
				out.append(m.get_string(1))
	if not out.is_empty():
		print("missing: ", out)
	return out


# --- Tools ---

func _script(path: String) -> GDScript:
	if not FileAccess.file_exists(box.path_join(path)):
		return null
	var made := GDScript.new()
	made.source_code = FileAccess.get_file_as_string(box.path_join(path))
	return made if made.reload() == OK else null


func _check(what: String, good: bool) -> void:
	failed += int(not good)
	print("%s  %s" % ["ok    " if good else "FAILED", what])


func _button(id: String) -> Button:
	for b in panel.find_children("*", "Button", true, false):
		if b.get_meta("id", "") == id and b.is_visible_in_tree() and b.get_window() == where and not b.is_queued_for_deletion():
			return b
	return null


func _press(id: String) -> void:
	var b := _button(id)
	if b == null or b.disabled:
		return _check("the button %s is there" % id, false)
	for up in b.get_parent_control().get_children() if false else [b]:
		var over: Node = up.get_parent()
		while over != null:
			if over is ScrollContainer:
				over.ensure_control_visible(b)
			over = over.get_parent()
	await _wait(0.05)
	b = _button(id)                     # it may have been built anew meanwhile
	await _click(b.get_global_rect().get_center())


func _shows(text: String) -> bool:
	return panel.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == text and l.is_visible_in_tree())


func _spot(x: float, y: float) -> Vector2:
	return stage.to_screen([x, y])


func _group(n: String) -> Vector2:
	return stage.to_screen(stage.picture.groups[n].at)


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = where.get_screen_transform() * at
	event.global_position = event.position
	event.window_id = where.get_window_id()
	Input.parse_input_event(event)
	await _wait(0.05)


func _click(at: Vector2, shift := false, button := MOUSE_BUTTON_LEFT, twice := false) -> void:
	await _move(at)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = where.get_screen_transform() * at
		event.global_position = event.position
		event.window_id = where.get_window_id()
		event.button_index = button
		event.pressed = down
		event.shift_pressed = shift
		event.double_click = twice
		Input.parse_input_event(event)
		await _wait(0.03)
	await _wait(0.05)


func _drag(from: Vector2, to: Vector2) -> void:
	await _move(from)
	for one in [[from, true], [to, false]]:
		await _move(one[0])
		var event := InputEventMouseButton.new()
		event.position = where.get_screen_transform() * one[0]
		event.global_position = event.position
		event.window_id = where.get_window_id()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = one[1]
		Input.parse_input_event(event)
		await _wait(0.04)


func _event(code: Key, ctrl := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	event.ctrl_pressed = ctrl
	event.window_id = where.get_window_id()
	return event


func _key(code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var event := _event(code, ctrl)
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.03)


func _letter(letter: String) -> void:
	var event := _event(OS.find_keycode_from_string(letter.to_upper()))
	event.unicode = letter.unicode_at(0)
	Input.parse_input_event(event)
	await _wait(0.03)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(name_: String) -> void:
	await _wait(0.2)
	if options.has("shots"):
		await RenderingServer.frame_post_draw
		where.get_texture().get_image().save_png(options.shots.path_join(name_ + ".png"))
