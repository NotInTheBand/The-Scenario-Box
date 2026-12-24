extends Node
## Tries the screen of Gods Eye View on a made-up battle, the way a host would use it. See README.md:
##   godot --path dev/screens gods_eye.tscn                     # play with it
##   godot --path dev/screens gods_eye.tscn -- --try --shots=/some/folder

const BOX := "../../scenario_box"

var options := {}
var box := ""
var words := {}
var look: RefCounted
var stage: Node2D
var panel: CanvasLayer
var failed := 0
var closed := 0


func _ready() -> void:
	for part in OS.get_cmdline_user_args():
		options[part.get_slice("=", 0).trim_prefix("--")] = part.get_slice("=", 1)
	box = ProjectSettings.globalize_path("res://").path_join(BOX).simplify_path()
	words = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("text/en.json")))
	look = _script("screens/look.gd").new()
	look.words = words
	var settings: RefCounted = _script("settings.gd").new()
	settings.file = "user://gods_eye_settings.json"
	settings.writer = _script("format/writer.gd")
	DirAccess.remove_absolute(settings.file)
	settings.put("text_size", int(options.get("text", "100")))
	settings.put("contrast", options.has("contrast"))
	settings.put("calm", options.has("calm"))
	look.follow(settings)
	stage = preload("res://gods_eye_stage.gd").new()
	stage.look = look
	stage.settings = settings
	stage.words_list = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("format/words.json")))
	stage.signs = _script("screens/editor/symbols.gd").new()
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
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		print("FAILED  the tries stopped on the way")
		get_tree().quit(1))
	await _wait(0.3)
	await _place()
	await _choose_and_order()
	await _control()
	await _story()
	await _triggers()
	await _keys()
	await _rights()
	await _hostile()
	await _in_and_out()
	print(stage.refused)
	_check("every action has the shape that the mode wants", stage.refused.is_empty())
	_check("every word is there", _missing_words().is_empty())
	print("All tries passed." if failed == 0 else "%d tries failed." % failed)
	get_tree().quit(mini(failed, 1))


func _place() -> void:
	await _shot("1-open")
	var count: int = stage.picture.groups.size()
	_check("a new host sees what to try", panel._first != null)
	await _press("bring.mg")
	_check("a press takes it into the hand", panel.hand.held.get("units") == ["mg"] and panel.hand.held.side == "west")
	await _move(_spot(0, 40))
	_check("the line says what a click does", panel.bar._hint.text.contains("Machine gun team") and panel.bar._hint.text.contains("West"))
	await _move(_spot(35, 40))
	_check("and has room for it", panel.bar._hint.size.x > 300 and panel.bar._hint.get_line_count() <= 2)
	_check("a warning where players would see it", panel.bar._hint.text.begins_with(words["eye.hint.seen"]))
	await _shot("2-placing")
	await _click(_spot(0, 40))
	_check("a click puts it there, once", stage.picture.groups.size() == count + 1 and panel.hand.held.is_empty())
	_check("it says so, with undo", panel._did.visible and panel._did_undo.visible)
	await _key(KEY_Z, true)
	_check("undo takes it back", stage.picture.groups.size() == count)
	await _press("like.tank")
	_check("a favourite stands first", panel.tabs.bring._tiles[0][1] == ["tank"])
	await _press("bring.tank")
	await _click(_spot(-80, 30), true)
	await _click(_spot(-80, 45), true)
	_check("with Shift it stays in the hand", stage.picture.groups.size() == count + 2 and panel.hand.held.a == "place")
	await _click(_spot(-60, 45), false, MOUSE_BUTTON_RIGHT)
	_check("the right button puts it away and orders nothing", panel.hand.held.is_empty() and stage.picture.groups.size() == count + 2)
	await _key(KEY_F, true)
	_check("Ctrl+F leads to the search", panel.tabs.bring.search.has_focus())
	for letter in "hsn":
		await _letter(letter)
	_check("letters go into it and nowhere else", panel.tabs.bring.search.text == "hsn" and not panel._hidden)
	panel.tabs.bring.search.text = "snip"
	panel.tabs.bring.search.text_changed.emit("snip")
	await _key(KEY_ENTER)
	_check("Enter takes the first that fits", panel.hand.held.get("units") == ["snipers"])
	await _key(KEY_ESCAPE)
	_check("Escape puts it away", panel.hand.held.is_empty() and closed == 0)
	panel.tabs.bring.search.text = "nothing like it"
	panel.tabs.bring.search.text_changed.emit("nothing like it")
	_check("nothing found says so", _shows("Nothing is called \"nothing like it\"."))
	await _key(KEY_F, true)
	await _key(KEY_ESCAPE)
	_check("Escape empties the search", panel.tabs.bring.search.text == "")
	await _key(KEY_ESCAPE)
	_check("then gives the keys back", get_viewport().gui_get_focus_owner() == null and closed == 0)


func _choose_and_order() -> void:
	await _click(_group("bravo"))
	_check("a click chooses", panel.hand.chosen == ["bravo"] and panel.chosen.visible)
	await _click(_spot(-5, 48), false, MOUSE_BUTTON_RIGHT)
	_check("the right button sends them", stage.picture.groups.bravo.order.get("do") == "move")
	_check("first steps are ticked", panel._first._did.has("order") and panel._first._did.has("place"))
	await _click(_group("e2"), true, MOUSE_BUTTON_RIGHT)
	_check("on an enemy it is an attack, with Shift after the first", stage.picture.groups.bravo.queue.size() == 1 and stage.picture.groups.bravo.queue[0].do == "attack")
	await _click(_group("hammer"), false, MOUSE_BUTTON_RIGHT)
	_check("on an own vehicle they climb in", stage.picture.groups.bravo.order == {"do": "ride", "vehicle": "hammer"})
	await _press("first.close")
	_check("closed first steps stay away", panel._first == null and not stage.settings.value("eye_first_steps"))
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
	_check("removing one doesn't ask", not stage.picture.groups.has("e4") and not panel.chosen.visible)
	await _key(KEY_Z, true)
	_check("and comes back", stage.picture.groups.has("e4"))
	await _click(_spot(0, -70))


func _control() -> void:
	await _press("tab.here")
	_check("everybody is in the list, own side first", panel.tabs.here._order[0] == "side:west" and panel.tabs.here._rows.size() == stage.picture.groups.size())
	await _press("here.bravo")
	_check("a row chooses", panel.hand.chosen == ["bravo"])
	await _shot("6-here")
	await _press("here.bravo")
	_check("once more leads there", stage.heard.any(func(m): return m.m == "go" and m.who == ["bravo"]))
	stage.middle = Vector2.ZERO
	await _press("lock")
	_check("players can't control this", stage.picture.groups.bravo.players == false)
	await _key(KEY_L)
	_check("L lets them again", stage.picture.groups.bravo.players == true)
	await _key(KEY_D, true)
	await _click(_spot(-10, 50))
	_check("a copy", panel.hand.held.is_empty() and stage.heard[-2 if stage.heard[-1].m != "act" else -1].get("action", stage.heard[-1].get("action", {})).get("a", "copy") == "copy")
	await _click(_group("e2"))
	_check("nobody is asked for a player on a side without one", _button("lock") == null)
	await _click(_group("bravo"))
	await _press("wait")
	_check("a pause between two orders", stage.picture.groups.bravo.queue.any(func(o): return o.get("do") == "wait"))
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
	panel.tabs.tell.text.grab_focus()
	panel.tabs.tell.text.text = "The bridge is open"
	await _key(KEY_ENTER)
	_check("Enter sends a message", stage.heard.any(func(m): return m.m == "act" and m.action == {"a": "say", "text": "The bridge is open", "to": "everyone", "how": "card"}))
	panel._let_go_of_keys()
	if panel.tabs.tell._new_goal != null:
		panel.tabs.tell._new_goal.grab_focus()
		for letter in "hold":
			await _letter(letter)
		await _wait(0.4)
		_check("a goal is written while the battle goes on", panel.tabs.tell._new_goal.text == "hold" and panel.tabs.tell._new_goal.has_focus())
		await _key(KEY_ENTER)
		_check("and is there at once", stage.picture.goals.values().any(func(g): return g.text == "hold"))
		panel._let_go_of_keys()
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
	var tab: Control = panel.tabs.triggers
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
	_check("from the unit it leads here, with what fits it", panel._tab == "triggers" and _button("ready.ambush") != null and _button("ready.trap") == null)
	await _shot("t4-units")
	await _press("ready.ambush")
	await _shot("t5-ambush")
	await _press("add")
	_check("an ambush is two presses", last.call().event == {"when": {"notices": "e2"}, "do": [{"order": "e2", "do": "attack", "place": "$seen_at"}], "repeat": {"rest": "0:30"}})
	await _press("new")
	await _shot("t6-own")
	await _press("when.later")
	await _press("do.card")
	_check("a text is written at once", get_viewport().gui_get_focus_owner() is LineEdit)
	for letter in "go":
		await _letter(letter)
	await _wait(0.4)
	_check("while the battle goes on", get_viewport().gui_get_focus_owner() is LineEdit and get_viewport().gui_get_focus_owner().text == "go")
	await _key(KEY_ENTER)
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
	_check("H hides the panels", not panel._left.visible)
	await _shot("8-hidden")
	await _key(KEY_ESCAPE)
	_check("Escape brings them back", panel._left.visible and closed == 0)
	await _key(KEY_F1)
	await _shot("9-keys")
	_check("the keys belong to the sheet", stage.heard[-1] == {"m": "keys", "on": false})
	await _key(KEY_ESCAPE)
	await _key(KEY_TAB)
	_check("Tab goes into the panels", get_viewport().gui_get_focus_owner() != null)
	await _key(KEY_ESCAPE)
	await _key(KEY_SPACE)
	_check("Space pauses", stage.picture.paused)
	await _key(KEY_SPACE)
	await _key(KEY_ESCAPE)
	_check("with nothing left, Escape leads back to the team", closed == 1)
	_check("W and Q are left to the camera", not panel._key(_event(KEY_W)) and not panel._key(_event(KEY_Q)))


func _rights() -> void:
	stage.picture.rights.may = ["messages"]
	stage.picture.alone = false
	stage.picture["others"] = {"here": 1, "late": ["Mira"], "heavy": true}
	stage.picture["skirmish"] = true
	stage.picture.seats["second"] = {"title": "Mira", "side": "west", "here": true}
	stage.tell()
	await _press("tab.bring")
	_check("what isn't allowed says why", panel._off.visible and not panel.tabs.bring.visible)
	await _click(_group("alpha"))
	_check("nor orders", not panel.bar._orders.visible)
	await _click(_spot(0, 0), false, MOUSE_BUTTON_RIGHT)
	_check("nor by the right button", stage.heard[-1].get("m") != "act")
	await _press("tab.tell")
	await _shot("10-rights")
	stage.picture.rights.may = ["units", "control", "triggers", "effects", "messages"]
	stage.tell()
	await _click(_spot(0, -70))
	await _click(_group("alpha"))
	await _shot("11-two-players")
	_check("with two players one can say whose", _shows(words["eye.chosen.seat"]))


# A stranger's scenario brings the names.
func _hostile() -> void:
	var g: Dictionary = stage.picture.groups.alpha
	g.title = "[img]res://x[/img] " + "W".repeat(500)
	stage.picture.goals["x"] = {"text": "Y".repeat(3000), "state": "open"}
	for i in 200:
		stage._add("many_%d" % i, "", ["rifles"], "east", Vector2(i % 20, i / 20.0) * 6.0)
	stage.tell()
	await _press("tab.here")
	_check("a long list ends somewhere", panel.tabs.here._rows.size() <= 80 and panel.tabs.here._more.visible)
	await _shot("12-hostile")
	var window: Rect2 = get_viewport().get_visible_rect()
	_check("the way back and all orders are in the window", window.encloses(_button("back").get_global_rect()) and panel.bar._order_buttons.all(func(b) -> bool: return window.encloses(b.get_global_rect())))
	_check("nothing pushes a panel out of the window", panel.chosen.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x and panel._left.size.x < 420 * look.big)


func _in_and_out() -> void:
	stage.told.emit({"m": "closed", "why": "The battle is over."})
	await _wait(0.1)
	_check("closed, nothing is left but the reason", panel._root == null and panel.get_child_count() == 1 and _shows("The battle is over.") and not panel.is_processing_input())
	stage.tell()
	stage.told.emit({"m": "opened"})
	stage.tell()
	await _wait(0.1)
	_check("and it comes back as it was left", panel._tab == "here" and panel._why == null and panel.tabs.bring._recent[0] == "rifles")
	stage.told.emit({"m": "refused", "why": "Not in this lobby."})
	stage.told.emit({"m": "hint", "key": "F7"})
	await _wait(0.1)
	_check("a line says that it exists", _shows("F7: Gods Eye View. Change the battle from above."))


func _missing_words() -> Array:
	var out := []
	for path in ["panel", "kit", "hand", "bring", "here", "chosen", "tell", "bar", "help", "triggers"]:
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
		if b.get_meta("id", "") == id and b.is_visible_in_tree() and not b.is_queued_for_deletion():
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
	await _click(b.get_global_rect().get_center())


func _shows(text: String) -> bool:
	return panel.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == text and l.is_visible_in_tree())


func _spot(x: float, y: float) -> Vector2:
	return stage.to_screen([x, y])


func _group(n: String) -> Vector2:
	return stage.to_screen(stage.picture.groups[n].at)


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = get_viewport().get_screen_transform() * at
	event.global_position = event.position
	Input.parse_input_event(event)
	await _wait(0.05)


func _click(at: Vector2, shift := false, button := MOUSE_BUTTON_LEFT, twice := false) -> void:
	await _move(at)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = get_viewport().get_screen_transform() * at
		event.global_position = event.position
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
		event.position = get_viewport().get_screen_transform() * one[0]
		event.global_position = event.position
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
		get_viewport().get_texture().get_image().save_png(options.shots.path_join(name_ + ".png"))
