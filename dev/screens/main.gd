extends Node
## Shows and tries our screens without the game. See README.md.

const BOX := "../../scenario_box"

var tester_menu: CanvasLayer
var screens: Node
var button: Node
var said := []
var failed := 0
var box := ""
var options := {}
var backdrop: TextureRect
var words := {}


func _ready() -> void:
	for part in OS.get_cmdline_user_args():
		options[part.get_slice("=", 0).trim_prefix("--")] = part.get_slice("=", 1)
	box = ProjectSettings.globalize_path("res://").path_join(BOX).simplify_path()
	# Our own copy of the words, read the way the mod will read them.
	words = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("text/en.json")))
	words = _translated(words, options.get("language", ""), box)
	if options.has("long"):
		words = _longer(words)
	screens = _script("screens/screens.gd").new()
	if not "--no-art" in OS.get_cmdline_user_args():
		screens.art_home = ProjectSettings.globalize_path("res://").path_join("../../scenario_box/art").simplify_path()
	_check("all scripts load", screens.setup(func(file: String) -> GDScript: return _script("screens/" + file), words))
	screens.said.connect(func(message: Dictionary) -> void: said.append(message))
	var settings: RefCounted = _script("settings.gd").new()
	settings.file = "user://screens_settings.json"
	settings.writer = _script("format/writer.gd")
	DirAccess.remove_absolute(settings.file)
	# For looking at everything the way somebody with other settings sees it.
	settings.put("text_size", int(options.get("text", "100")))
	settings.put("contrast", options.has("contrast"))
	settings.put("calm", options.has("calm"))
	settings.put("side_shapes", options.has("shapes"))
	screens.use_settings(settings)
	var map_data: RefCounted = _script("format/map_data.gd").new()
	map_data.setup(JSON.parse_string(FileAccess.get_file_as_string(box.path_join("format/words.json"))))
	screens.land = func() -> Control:
		var land: Control = _script("screens/editor/little_map.gd").new()
		land.look = screens.look
		land.map_data = map_data
		land.view_script = _script("screens/editor/map_view.gd")
		land.symbols = _script("screens/editor/symbols.gd").new()
		land.symbols.map_data = map_data
		return land
	add_child(screens)
	screens.know_manager("", "nexusmods.com/defilade/mods/208", true)
	var back := CanvasLayer.new()
	back.layer = -5
	backdrop = TextureRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.add_child(backdrop)
	add_child(back)
	# Every pixel as it is. Without it a small window shows as much as one of 1600x900, only smaller.
	if options.has("unscaled"):
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if options.has("size"):
		get_window().size = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	# A mistake in a script stops what waits for it. Then this ends the run. All of it takes about 80 seconds here, and more on
	# GitHub's computers, where 90 was too short (December 2026).
	get_tree().create_timer(240.0).timeout.connect(func() -> void:
		print("FAILED  the tries stopped on the way")
		get_tree().quit(1))
	await _wait(0.3)
	await _tries()
	print("All tries passed." if failed == 0 else "%d tries failed." % failed)
	get_tree().quit(mini(failed, 1))


func _tries() -> void:
	if options.has("only"):
		await call("_" + options.only)
		return
	await _menu_and_page()
	await _with_land()
	await _from_others()
	await _adding()
	await _battle()
	await _sounds()
	await _noises()
	await _radio()
	await _signs()
	await _role_from_above()
	if not options.has("text"):
		await _options()
	await _hostile()


# The land lies below the sketch, on the page and in the briefing, and gives nothing away.
func _with_land() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("examples/last_truck/scenarios/radio_silence.json")))
	var plan: Dictionary = _script("format/library.gd").plan_of("land", data, data.seats.keys()[0])
	var own := {pack = "land", scenario = "land", title = "Its own land", about = "A sketch on the land that the maker drew.", group = "Land", mods = [], problems = [], plan = plan}
	screens.show_page([own])
	await _wait(0.4)
	var sketch: Control = screens._page.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return "land" in c and "content" in c)[0]
	var land: Control = sketch._land
	_check("the page shows the land", not land.is_empty() and land.map.zoom > 0.0 and not sketch._unknown.visible)
	_check("without the places where they start and what was built", land._things.all(func(t: Array) -> bool: return not t[1] in ["works", "country.starts"]))
	await _shot("2b-page-land")
	screens.close_page()
	screens.begin_scenario({data = data, seat = data.seats.keys()[0], alone = true, plan = plan, units = {}, people = {}})
	screens.show({m = "loading", part = "placing"})
	screens.show({m = "ready"})
	await _wait(0.4)
	await _shot("2c-briefing-land")
	screens.end_scenario()


func _menu_and_page() -> void:
	_backdrop("menu")
	tester_menu = preload("res://fake_menu.gd").new()
	tester_menu.look = screens.look
	add_child(tester_menu)
	button = _script("game/main_menu.gd").new()
	button.get_game = func() -> Node: return self
	add_child(button)
	button.opened.connect(func() -> void: screens.show_page(_entries()))
	await _wait(0.7)
	_check("the button is in the menu", button.works and tester_menu._buttons.size() == 9 and tester_menu._buttons[3].text == "SCENARIOS")
	tester_menu._buttons[2].grab_focus()
	await _key(KEY_DOWN)
	_check("the arrow keys reach it", tester_menu._buttons[3].has_focus())
	await _shot("1-menu")
	_backdrop("page")
	await _key(KEY_ENTER)
	_check("one that can be played is", _shows(words["page.data_only"]))
	_check("Enter opens the page and hides the menu", screens.page_is_open() and not tester_menu.visible)
	await _shot("2-page")
	await _key(KEY_DOWN)
	await _shot("3-page-finished")
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _shot("4-page-problem")
	said.clear()
	await _key(KEY_ENTER)
	_check("a broken scenario can't be started", said.is_empty())
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	_check("Enter starts the chosen one", said == [{m = "start", pack = "box_examples", scenario = "convoy"}])
	screens.show({m = "problem", pack = "box_examples", scenario = "convoy", found = [{text = "The group \"trucks\" starts at \"raod\", but there is no such place. Did you mean \"road\"?"}]})
	await _wait(0.1)
	_check("a refused scenario isn't called free of code", not _shows(words["page.data_only"]))
	_check("a problem shows on the page", screens._page.entries[3].problems.size() == 1 and screens._page._chosen == 3)
	screens.choose("box_examples", "ambush")
	screens.show({m = "problem", pack = "box_examples", scenario = "stand", text = "Leave the lobby or match first."})
	await _wait(0.1)
	_check("what only didn't start is chosen, says why, and can be tried again", screens._page._chosen == 2 and _shows("Leave the lobby or match first.") and not _button("page.play").disabled)
	await _shot("4b-page-stopped")
	_check("normal at first", _shows(words["level.normal_help"]))
	await _press("level.hard")
	_check("a click makes it hard, for the next time too", screens._page.level == "hard" and screens.settings.value("difficulty") == "hard" and _shows(words["level.hard_help"]))
	_button("level.easy").grab_focus()
	await _key(KEY_ENTER)
	_check("and the keys make it easy", screens.settings.value("difficulty") == "easy" and _shows(words["level.easy_help"]) and screens.page_is_open())
	screens.choose("crossing", "crossing")
	await _wait(0.1)
	_check("a level without a sentence of its own has ours", _shows(words["level.easy_help"]))
	await _press("level.hard")
	_check("and one with a sentence says what is different there", _shows(screens._page.entries[0].levels_say.hard) and not _shows(words["level.hard_help"]))
	await _shot("4d-page-level")
	await _press("level.easy")
	# One that names the level it begins with.
	screens.choose("box_examples", "stand")
	await _wait(0.1)
	screens._page.entries[0].merge({"begins": "hard", "which": "crossing/crossing"})
	screens.choose("crossing", "crossing")
	await _wait(0.1)
	_check("a scenario can name the level it begins with", screens._page.level == "hard")
	await _press("level.normal")
	screens.choose("box_examples", "stand")
	await _wait(0.1)
	_check("a pick for it changes nothing for the others", screens._page.level == "easy" and screens.settings.value("difficulty") == "easy")
	screens.choose("crossing", "crossing")
	await _wait(0.1)
	_check("and is still there", screens._page.level == "normal")
	for key in ["begins", "which"]:
		screens._page.entries[0].erase(key)
	screens.choose("box_examples", "stand")
	await _wait(0.1)
	said.clear()
	await _press("page.play")
	_check("trying again", said == [{m = "start", pack = "box_examples", scenario = "stand"}] and not screens._entries[2].has("stopped"))
	said.clear()
	await _key(KEY_ESCAPE)
	_check("Escape asks to go back", said == [{m = "page_closed"}])
	screens.close_page()
	button.give_back()
	await _wait(0.1)
	_check("the menu is back, with our button chosen", tester_menu.visible and tester_menu._buttons[3].has_focus())
	tester_menu.queue_free()
	await _wait(0.1)
	tester_menu = preload("res://fake_menu.gd").new()
	tester_menu.look = screens.look
	add_child(tester_menu)
	await _wait(0.7)
	_check("a new menu gets the button again", tester_menu._buttons.size() == 9)
	screens.show_page(_entries())
	await _wait(0.1)
	_check("the page comes back with the same one chosen", screens._page._chosen == 2)
	screens.close_page()
	screens.show_page([])
	tester_menu.hide()
	await _shot("5-page-empty")
	_check("a tip about the mod manager on an empty page", _shows(words["tip.empty"]))
	said.clear()
	await _key(KEY_ENTER)
	_check("an empty page has something to do, and Enter does it", said == [{m = "add_ask"}])
	screens.show_page(_entries())
	await _wait(0.1)
	_check("a scenario that turns up takes its place", screens._page._chosen >= 0 and not screens._page._nothing.visible and screens._page._rows[screens._page._at].has_focus())
	screens.show_page([], "Defilade has changed.")
	_check("why nothing can start is said on an empty page, too", _shows("Defilade has changed."))
	screens.show_page(_entries(), "Defilade has changed, and The Scenario Box needs an update before it can start battles again. Look for a newer version where you got this one.")
	await _shot("5e-page-blocked")
	_check("and above the list, with Play off", _shows("Defilade has changed, and The Scenario Box needs an update before it can start battles again. Look for a newer version where you got this one.") and _button("page.play").disabled)
	screens.show_page(_entries())
	_check("once it can, that is gone", not screens._page._blocked.visible and not _button("page.play").disabled)
	screens.close_page()
	await _finding()
	await _folders()
	await _checking()
	await _saved_on_the_page()
	await _saves()
	await _achievements()
	await _into_the_editor()
	await _manager()
	await _notice()
	await _no_radio()
	await _no_dismount()
	tester_menu.queue_free()


# Demos say what they are, once, and lead into the editor. So does what the player built.
func _into_the_editor() -> void:
	var list := _entries()
	for i in list.size():
		list[i].erase("chapter")
		list[i]["ours" if i > 0 else "mine"] = true
	screens.show_page(list)
	await _wait(0.1)
	var page = screens._page
	_check("ours lie in one folder, below the player's own", page._heads.keys() == ["mine", "ours"] and page._heads.ours.get_index() > page._heads.mine.get_index() and words["page.demos"] in _under(page._heads.ours))
	screens._page.choose(1)
	await _wait(0.1)
	said.clear()
	await _press("page.demo_open")
	_check("a demo is opened as a copy", said == [{m = "edit", pack = list[1].pack, scenario = list[1].scenario, copy = true}])
	screens._page.choose(0)
	await _shot("5e-page-own")
	said.clear()
	await _press("page.own_open")
	_check("one's own is opened as it is", said == [{m = "edit", pack = list[0].pack, scenario = list[0].scenario, copy = false}])
	screens.close_page()
	screens._last = []


# How many on the page, all of them on a page of their own, and what a battle says about them.
func _achievements() -> void:
	var list := _entries()
	var all := []
	for i in 24:
		all.append({title = ["Not a scratch", "Quiet hands", ""][i % 3], about = ["Win without losing a man.", "Take the bridge before anybody notices you, and let the crew of the second truck go.", ""][i % 3], earned = i < 2, secret = i % 3 == 2})
	for i in 4:
		list[i]["achievements"] = all.slice(0, [24, 3, 1, 5][i])
	screens.show_page(list)
	for i in 3:
		screens._page.choose(i)
		await _shot("5j-page-achievements-%d" % i)
		_check("nothing is pushed out of the window", _in_window(screens._page))
		_check("the page says how many", _reads(words["achievement.button"].format({earned = mini(2, list[i].achievements.size()), all = list[i].achievements.size()})))
	screens._page.choose(0)
	await _wait(0.1)
	for b in screens._page.find_children("*", "Button", true, false):
		if b.text == words["achievement.button"].format({earned = 2, all = 24}).to_upper():
			b.grab_focus()
	await _key(KEY_ENTER)
	await _shot("5k-achievements")
	_check("they have a page of their own", screens._achievements != null and not screens._page.visible and not screens.page_is_in_front() and _in_window(screens._achievements))
	_check("a secret one keeps its secret", _reads(words["achievement.secret"]) and _reads(words["achievement.count"].format({earned = 2, all = 24})))
	await _key(KEY_DOWN)
	_check("the keys scroll", screens._achievements._scroll.scroll_vertical > 0)
	await _key(KEY_ESCAPE)
	_check("Escape leads back", screens._achievements == null and screens._page.visible)
	screens.close_page()
	var data := {title = "The Crossing", sides = {west = {led_by = "players"}, east = {led_by = "story"}}, seats = {one = {side = "west", name = "Assault"}, two = {side = "west", name = "Support"}},
		goals = {a = {text = "Take the bridge"}}, achievements = {clean = {title = "Not a scratch", about = "Win without losing a man.", ending = "won"}, well = {title = "Down the well", secret = true}, hers = {title = "Hers"}}}
	screens.begin_scenario({data = data, seat = "one", alone = false, plan = {}, units = {}, people = {}})
	_check("whose it is", ["everyone", "west", "one"].all(screens.is_mine) and not ["east", "two", "", null].any(screens.is_mine))
	screens.show({m = "achievement", achievement = "well", "for" = "one", text = "Down the well", sub = "Look into the old well behind the mill.", "new" = true})
	screens.show({m = "goal", t = 1, goal = "a", state = "open", text = "Take the bridge"})
	screens.tick(4.5)
	await _wait(0.3)
	_check("a goal goes first", _reads("Take the bridge") and not _reads(words["achievement.told"]))
	screens.tick(12.0)
	screens.tick(12.1)
	await _shot("20j-achievement")
	_check("then what was earned", _reads(words["achievement.told"]) and _reads("Down the well"))
	screens.show({m = "achievement", achievement = "hers", "for" = "two", text = "Hers"})
	await _wait(0.2)
	_check("and what somebody else did", _reads(words["achievement.other"].format({who = "Support", what = "Hers"})))
	screens.show({m = "achievement", achievement = "clean", "for" = "everyone", text = "Not a scratch"})
	screens.show({m = "end", ending = "won", result = "won", results = {west = "won"}, seconds = 200, goals = {a = "done"}, achieved = {well = "one", hers = "two", clean = "everyone", gone = "everyone"}})
	await _wait(2.5)
	await _shot("20k-end-achievements")
	_check("the closing screen has one's own", _reads("Not a scratch") and _reads("Down the well") and not _reads("Hers") and _reads(words["achievement.new"]))
	screens.end_scenario()


# A battle that was saved in the middle.
func _saved_on_the_page() -> void:
	var list := _entries()
	list[1].saved = {time = 272.0, changed = false}
	list[2].saved = {time = 60.0, changed = true}
	screens.show_page(list)
	await _wait(0.1)
	screens._page.choose(1)
	await _shot("5b-page-saved")
	_check("nothing is pushed out of the window", _in_window(screens._page))
	_check("the save can be seen in the list and beside it", _reads(words["state.saved"].format({time = "4:32"})) and _reads(words["page.continue"].format({time = "4:32"})))
	screens._page.take_focus()
	said.clear()
	await _key(KEY_ENTER)
	_check("Enter goes on", said == [{m = "continue", pack = "box_examples", scenario = "ambush"}])
	said.clear()
	await _press("page.from_start")
	_check("the other button begins anew", said == [{m = "start", pack = "box_examples", scenario = "ambush"}])
	list[1].progress = {won = true, best = 300.0, times = 2, endings = []}
	list[1].saved.before_win = true
	screens.show_page(list)
	await _wait(0.1)
	screens._page.choose(1)
	await _shot("5b-page-saved-won")
	screens._page.take_focus()
	said.clear()
	await _key(KEY_ENTER)
	_check("won since the save, Enter plays it again", said == [{m = "start", pack = "box_examples", scenario = "ambush"}] and _reads(words["page.again"]))
	said.clear()
	for b in screens._page.find_children("*", "Button", true, false):
		if b.text == words["page.continue"].format({time = "4:32"}).to_upper():
			await _click(b.get_global_rect().get_center())
			break
	await _wait(0.1)
	_check("and the save can still go on", said == [{m = "continue", pack = "box_examples", scenario = "ambush"}])
	list[1].erase("progress")
	list[1].saved.erase("before_win")
	screens.show_page(list)
	await _wait(0.1)
	screens._page.choose(1)
	said.clear()
	await _press("saved.delete")
	_check("deleting asks first", said.is_empty() and _reads(words["saved.sure"]))
	await _press("received.no")
	await _press("saved.delete")
	await _press("received.yes")
	_check("and then deletes", said == [{m = "forget", pack = "box_examples", scenario = "ambush"}])
	screens._page.choose(2)
	await _shot("5c-page-save-changed")
	said.clear()
	screens._page.take_focus()
	await _key(KEY_ENTER)
	_check("a save that doesn't fit any more isn't offered", said == [{m = "start", pack = "box_examples", scenario = "stand"}])
	screens.close_page()
	screens.tell("This saved battle belongs to \"Ambush\", but its story can't go on. The scenario isn't there any more. You can fight on without goals and talks, or leave and start it anew under Scenarios.")
	await _shot("5d-told")
	for key in [KEY_TAB, KEY_ENTER]:
		await _key(key)
	await _wait(0.1)
	_check("a window with a line of text closes with Enter", screens._sheet == null)


# All saves in one place.
func _saves() -> void:
	var list := _entries()
	list[1].saved = {time = 760.0, changed = false, count = 3}
	screens.show_page(list)
	screens._page.choose(1)
	await _shot("5e-page-saves-several")
	_check("several saves are told", _reads(words["saved.several"].format({count = 3, time = "12:40"})))
	said.clear()
	await _press("saved.all")
	_check("and lead to all of this one", said == [{m = "saves", pack = "box_examples", scenario = "ambush"}])
	said.clear()
	await _press("saves.button")
	_check("the button at the top leads to all", said == [{m = "saves", pack = "", scenario = ""}])
	var all := _saved_list(list)
	screens.show_saves(all, ["", ""])
	await _shot("5f-saves")
	var page: CanvasLayer = screens._saves
	_check("the saves take the place of the page", not screens._page.visible and not screens.page_is_in_front() and page._rows.size() == all.size())
	said.clear()
	await _key(KEY_DOWN)
	await _wait(0.1)
	var was := _button("saved.delete", page).get_global_rect()
	await _key(KEY_DELETE)
	await _wait(0.1)
	_check("a double click on Delete deletes nothing", not _button("received.yes", page).get_global_rect().intersects(was))
	_check("deleting asks first", said.is_empty() and _reads(words["saved.sure"]))
	await _shot("5g-saves-delete")
	await _key(KEY_ESCAPE)
	_check("Escape is a no and leaves the page open", screens.saves_are_open() and not page._asks)
	await _key(KEY_DELETE)
	await _click(_button("received.yes", page).get_global_rect().get_center())
	_check("a yes deletes this one", said == [{m = "forget", pack = all[1].pack, scenario = all[1].scenario, slot = all[1].slot}])
	screens.show_saves(all.slice(0, 1) + all.slice(2))
	await _wait(0.1)
	_check("its neighbour is chosen then", page._rows.size() == all.size() - 1 and page._at == 1)
	screens.show_saves(all)
	page._rows[1].grab_focus()
	await _shot("5g-saves-for-two")
	_check("nothing sticks out", _in_window(page) and _button("saves.alone", page) != null)
	said.clear()
	await _click(_button("saves.with_others", page).get_global_rect().get_center())
	_check("one for several leads to a lobby", said == [{m = "together", pack = all[1].pack, scenario = all[1].scenario, slot = all[1].slot}] and not screens.saves_are_open())
	screens.show_saves(all, ["", ""])
	page = screens._saves
	page._rows[-1].grab_focus()
	await _shot("5h-saves-gone")
	said.clear()
	await _key(KEY_ENTER)
	_check("one that can't go on isn't started", said.is_empty() and _button("saves.continue", page).disabled)
	page._rows[0].grab_focus()
	await _wait(0.1)
	await _key(KEY_ENTER)
	_check("Enter goes on", said == [{m = "continue", pack = all[0].pack, scenario = all[0].scenario, slot = all[0].slot}])
	_check("and the page is there again", not screens.saves_are_open() and screens._page.visible)
	screens.show_saves(all, ["box_examples", "ambush"])
	await _shot("5i-saves-of-one")
	_check("only those of one scenario at first", screens._saves._rows.size() == 2)
	await _key(KEY_ESCAPE)
	_check("Escape leads back", not screens.saves_are_open() and screens.page_is_open())
	screens.show_saves([], [])
	await _shot("5j-saves-none")
	screens.close_page()
	_check("nothing is left of it", not screens.saves_are_open())


func _saved_list(list: Array) -> Array:
	var now := Time.get_unix_time_from_system()
	var out := []
	for x in [[0, 1510.0, 0, {people = 3, says = "Day two, near the school. Four soldiers with you, fuel for one more trip."}], [1, 760.0, 3000, {level = "hard", people = 2, for_lobby = true}], [1, 272.0, 90000, {level = "normal"}],
			[2, 60.0, 400000, {why = "The scenario was changed after this was saved, so its story can't go on from there."}],
			[3, 95.0, 900000, {why = "The scenario isn't there any more."}]]:
		var e: Dictionary = list[x[0]]
		out.append({pack = e.pack, scenario = e.scenario, slot = "s%d" % out.size(), title = e.title, group = e.group, plan = e.plan, time = x[1], made = now - x[2], size = 23000000}.merged(x[3]))
	out[0].size = 120000
	return out


# While packs are checked, the page is filled again and again. Only what says something new may be made anew.
func _filled_again(page: CanvasLayer, many: Array) -> void:
	await _wait(0.1)
	var rows: Array = page._rows.duplicate()
	var sheet: Node = page._detail.get_child(0)
	screens.show_page(many.duplicate(true))
	_check("nothing new: the rows and the sheet stay as they are", page._rows == rows and page._detail.get_child(0) == sheet)
	var news: Array = many.duplicate(true)
	news[0].title = "A better name"
	news.insert(3, {pack = "late", scenario = "one", group = "Came later", title = "Another one", about = ""})
	screens.show_page(news)
	_check("what is new is there, and the others stay", page._rows.filter(func(r: Button) -> bool: return r in rows).size() == rows.size() - 1 and page._rows.size() == rows.size() + 1)
	_check("the one that was chosen still is", page.entries[page._chosen].title == "Hill 60" and page._rows[page._at].has_focus())
	# However it came to its rows, it says the same as a page that was just opened.
	var says := func(of: CanvasLayer) -> Array: return of._list.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	for turn in 12:
		var some: Array = news.duplicate(true)
		seed(turn)
		some.shuffle()
		some = some.slice(0, 1 + turn % some.size())
		for e: Dictionary in some:
			if turn % 3 == 0 and e.has("progress"): e.erase("progress")
			if turn % 4 == 1: e.group = "All of them"
		page._chosen_name = []
		page._touched = false
		screens.show_page(some)
		var fresh = page.get_script().new()
		for what in ["look", "plan_script", "land", "tips", "entries", "folders_open"]:
			fresh.set(what, page.get(what))
		page.get_parent().add_child(fresh)
		var good: bool = says.call(page) == says.call(fresh) and page._shown == fresh._shown and page._rows.map(func(r: Button) -> int: return r.get_index()) == fresh._rows.map(func(r: Button) -> int: return r.get_index())
		fresh.queue_free()
		if not good or turn == 11:
			_check("filled in any order it says the same as a new page (%d)" % turn, good)
	var row: Button = page._rows[-1]
	row.pressed.emit()
	_check("a row that stayed leads to what it says now", page._at == page._rows.size() - 1 and page.entries[page._chosen].title in says.call(page))
	screens.show_page(many)
	page.choose(5)
	await _wait(0.1)


# The small line in a folder of the list.
func _under(head: Button) -> String:
	return head.find_children("*", "Label", true, false)[1].text


# One folder for ours, one for the player's own, and one for each maker.
func _folders() -> void:
	var by := func(pack: String, name: String, title: String, who: String, more := {}) -> Dictionary:
		return {pack = pack, scenario = title.to_snake_case(), group = name, title = title, about = "", by = who, version = "1.0", minutes = 10, players = [1], plan = {id = title}}.merged(more)
	var list := [
		by.call("own", words["page.yours"], "Hill 60", "", {mine = true}),
		by.call("winter", "Winter Pack", "First Snow", "bert"),
		by.call("winter", "Winter Pack", "Thaw", "bert"),
		by.call("river", "River Pack", "The Ford", "Ann", {progress = {won = true, times = 1, best = 60.0}}),
		by.call("coast", "The Coast", "The Coast", "ANN "),
		by.call("fake", "Not Ours", "Not Ours", "The Scenario Box"),
		by.call("nobody", "Lost Pack", "Lost", ""),
		by.call("user://received/1/x", words["page.received"], "Night March", "", {received = {keep = false, days = 9}}),
		by.call("demo", "Small Battles", "Ambush", "", {ours = true}),
		by.call("demo", "Small Battles", "Convoy", "", {ours = true}),
	]
	screens._last = []
	screens._folders_open.clear()
	screens.show_page(list.duplicate(true))
	await _wait(0.1)
	var page = screens._page
	var titles := func() -> Array: return screens._page._shown.map(func(i: int) -> String: return screens._page.entries[i].title)
	_check("own first, then by maker, ours last", page._heads.keys() == ["mine", "by ann", "by bert", "by the scenario box", "unknown", "received", "ours"])
	_check("only the folder it begins in is open", titles.call() == ["Hill 60"] and page._rows[0].has_focus())
	_check("a maker's name in other letters is the same maker, and what was won is counted", _under(page._heads["by ann"]) == words["folder.won"].format({count = 2, won = 1}))
	await _shot("2f-page-folders")
	await _key(KEY_DOWN)
	_check("the arrows stop at folders", page._heads["by ann"].has_focus() and page._chosen == 0)
	said.clear()
	await _key(KEY_ENTER)
	_check("Enter opens one, stays there and starts nothing", titles.call() == ["Hill 60", "The Ford", "The Coast"] and page._heads["by ann"].has_focus() and said.is_empty())
	await _key(KEY_DOWN)
	_check("down leads into it", page.entries[page._chosen].title == "The Ford" and page._rows[1].has_focus())
	await _key(KEY_LEFT)
	_check("left leads back to it", page._heads["by ann"].has_focus())
	await _key(KEY_LEFT)
	await _wait(0.1)
	_check("and closes it. What was chosen stays at the right", titles.call() == ["Hill 60"] and page._heads["by ann"].has_focus() and page.entries[page._chosen].title == "The Ford" and _shows("The Ford"))
	screens.show_page(list.duplicate(true))
	await _wait(0.1)
	_check("a list that comes anew leaves it closed", titles.call() == ["Hill 60"] and page._heads["by ann"].has_focus() and page.entries[page._chosen].title == "The Ford")
	await _key(KEY_RIGHT)
	_check("right opens it", titles.call() == ["Hill 60", "The Ford", "The Coast"])
	await _key(KEY_LEFT)
	await _click(page._heads["by bert"].get_global_rect().get_center())
	await _wait(0.1)
	_check("a click opens one as well", titles.call() == ["Hill 60", "First Snow", "Thaw"])
	await _shot("2g-page-folder-open")
	page._search.text = "ann"
	page.fill()
	_check("a maker can be searched, and the folder is open", titles.call() == ["The Ford", "The Coast"] and page._heads.keys() == ["by ann"])
	page._heads["by ann"].pressed.emit()
	_check("also there it can be closed", page._rows.is_empty() and page._heads.size() == 1)
	page._search.text = "convoy"
	page.fill()
	_check("and what is searched next is seen", titles.call() == ["Convoy"])
	page._search.text = ""
	page.fill()
	_check("what was found stays in sight", "Convoy" in titles.call() and page.entries[page._chosen].title == "Convoy" and page._at >= 0)
	screens.choose("nobody", "lost")
	_check("one in a closed folder can be chosen from outside", page.entries[page._chosen].title == "Lost" and page._at >= 0)
	screens.close_page()
	screens.show_page(list.duplicate(true))
	await _wait(0.1)
	_check("the next time the same folders are open", "First Snow" in titles.call() and not "The Ford" in titles.call())
	screens.close_page()
	screens._last = []
	screens._folders_open.clear()
	list[4]["progress"] = {won = false, times = 1, last = 50.0}
	screens.show_page(list)
	await _wait(0.1)
	_check("after a battle the last one stands at the top, and all folders are closed", screens._page._rows.size() == 1 and screens._page._chosen == 4)
	await _shot("2h-page-folders-last")
	screens.close_page()
	screens._last = []
	screens._folders_open.clear()


# Search, filters and what was played last.
func _finding() -> void:
	var many := _entries()
	many[0]["seats"] = 2
	many[1].progress["last"] = 100.0
	many[2].progress["last"] = 200.0
	many.append({pack = "own", scenario = "hill", group = "Made by you", title = "Hill 60", about = "", mine = true})
	screens._last = []
	screens._folders_open.merge({mine = true, unknown = true}, true)
	screens.show_page(many)
	await _wait(0.1)
	var page = screens._page
	var titles := func() -> Array: return page._shown.map(func(i: int) -> String: return many[i].title)
	var filter := func(which: String) -> void:
		for b in page._chips.get_children():
			if b.get_meta("filter") == which:
				b.pressed.emit()
	_check("what was played last comes first and is chosen", titles.call()[0] == "Last stand" and titles.call().size() == 7 and page._at == 0 and page._rows[0].has_focus())
	await _shot("2b-page-last")
	page._heads.unknown.grab_focus()
	await _key(KEY_DOWN)
	_check("down goes on to the next row", page._chosen == 0 and page._rows[page._at].has_focus())
	await _key(KEY_F, 0, true)
	_check("Ctrl+F leads to the search", page._search.has_focus())
	_check("the list still shows which one is chosen", page._rows[page._at].get_theme_stylebox("normal").border_width_left > 0 and page._rows.filter(func(r: Button) -> bool: return r.get_theme_stylebox("normal").border_width_left > 0).size() == 1)
	for letter in "was":
		await _key(OS.find_keycode_from_string(letter.to_upper()), letter.unicode_at(0))
	_check("letters go into the search, also those that move the list", page._search.text == "was" and page._search.has_focus())
	page._search.text = "TRUCK first"
	page.fill()
	_check("every word counts, in any order", titles.call() == ["Ambush"] and page._chosen == 1)
	await _shot("2c-page-search")
	await _key(KEY_ENTER)
	_check("Enter leads to the list and starts nothing", page._rows[0].has_focus() and page._search.text != "")
	await _key(KEY_F, 0, true)
	page._search.text = "nowhere"
	page.fill()
	await _shot("2d-page-nothing")
	said.clear()
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check("nothing found leads back to everything", titles.call().size() == 7 and page._search.text == "" and said.is_empty())
	await _wait(0.1)
	filter.call("mine")
	_check("mine", titles.call() == ["Hill 60"] and page._chosen == 5)
	filter.call("several")
	_check("for several", titles.call() == ["The Crossing"])
	filter.call("new")
	_check("new", titles.call() == ["Hill 60", "The Crossing", "Convoy", "Night Bridge"])
	screens.choose("box_examples", "ambush")
	_check("one that a filter hides can be chosen from outside", page._chosen == 1 and page._filter == "all")
	await _key(KEY_F, 0, true)
	page._search.text = "hill"
	page.fill()
	await _key(KEY_ESCAPE)
	_check("Escape clears the search first and keeps the place", page._search.text == "" and page._chosen == 5 and said.is_empty() and page._rows[page._at].has_focus())
	await _filled_again(page, many)
	filter.call("mine")
	many.pop_back()
	screens.show_page(many)
	_check("a filter that ran out shows everything", page._filter == "all" and page._chosen >= 0 and page._chips.get_children().all(func(b: Button) -> bool: return b.get_meta("filter") != "mine"))
	screens.close_page()
	screens._last = []
	var unplayed := many.slice(0, 3).map(func(e: Dictionary) -> Dictionary:
		var out := e.duplicate()
		out.erase("progress")
		return out)
	screens.show_page([unplayed[2]])
	screens.show_page([unplayed[0], unplayed[2]])
	await _wait(0.1)
	_check("a better place to begin that comes later is chosen, as long as nobody has touched the page", screens._page._chosen == 0)
	screens._page.choose(1)
	screens.show_page([unplayed[1], unplayed[0], unplayed[2]])
	await _wait(0.1)
	_check("what the player chose stays", screens._page._chosen == 2)
	screens.close_page()
	many[1]["campaign"] = {title = "The Long Road", last = 300.0}
	screens._last = []
	screens.show_page(many)
	await _wait(0.1)
	_check("where a campaign goes on comes first, also if it was won before", screens._page._chosen == 1 and screens._page._at == 0 and _shows(words["state.campaign"]) and _shows(words["page.campaign"]))
	await _shot("2e-page-campaign")
	screens.close_page()
	many[1].erase("campaign")
	many[2].progress.won = true
	screens._last = []
	screens.show_page(many)
	await _wait(0.1)
	_check("if the last one is won, the first unfinished one is chosen", screens._page._chosen == 0)
	screens.close_page()
	screens.come_back_to(many[1].pack, many[1].scenario)
	screens.show_page(many)
	await _wait(0.1)
	_check("after a mission of a campaign the next one is chosen", screens._page._chosen == 1)
	screens.close_page()
	screens._last = []


# Packs that aren't checked yet, and a list that comes anew when one of them is.
func _checking() -> void:
	var why := ["It hasn't been checked yet, so nothing of it is used."]
	var list := _entries().slice(0, 4)
	list.append({pack = "huge", scenario = "", title = "Thirty Years", about = "", group = "Thirty Years", mods = [], checking = "now", problems = why})
	list.append({pack = "later", scenario = "", title = "Hill 81", about = "", group = "Hill 81", mods = [], checking = "waits", problems = why})
	screens._last = []
	screens.show_page(list.duplicate(true))
	screens.choose("huge", "")
	await _wait(0.1)
	_check("a pack that is being checked says so", _shows(words["state.checking_now"]) and _shows(words["state.checking_waits"]) and _shows(words["page.checking"]) and not _shows(words["page.problems"]))
	await _shot("4c-page-checking")
	said.clear()
	await _key(KEY_ENTER)
	_check("Enter doesn't start it", said.is_empty())
	await _press("page.check_not")
	_check("the player needn't wait", said == [{m = "check_not", pack = "huge"}])
	list[4].checking = "stopped"
	screens.show_page(list.duplicate(true))
	await _wait(0.1)
	_check("it stays chosen", screens._page._chosen == 4 and _shows(words["page.not_checked"]))
	await _shot("4d-page-not-checked")
	said.clear()
	await _press("page.check")
	_check("and can be checked after all", said == [{m = "check", pack = "huge"}])
	screens.show({m = "problem", pack = "crossing", scenario = "crossing", text = "Leave the lobby or match first."})
	screens.choose("huge", "")
	var done := _entries().slice(0, 4)
	done.append({pack = "huge", scenario = "one", title = "The First Winter", about = "It begins.", group = "Thirty Years", mods = [], problems = [], plan = {id = "one"}})
	screens.show_page(done)
	await _wait(0.1)
	_check("its first scenario takes its place", screens._page._chosen == 4 and _shows("The First Winter") and not _button("page.play").disabled)
	_check("why another one didn't start is still there", screens._page.entries[0].get("stopped") == "Leave the lobby or match first.")
	screens.close_page()


# The tips about our mod manager and the sheet behind them.
# After a crash or an update of the game.
func _notice() -> void:
	var told: String = screens.look.say("care.stopped", {what = "\"The Last Truck\", the battle"})
	screens.tell_notice(told)
	screens.show_page(_entries())
	await _wait(0.1)
	_check("the page says in one line that the game stopped", _shows(told.left(told.find(". ") + 1)) and not _shows(told))
	_check("the list still has the focus", screens._page._rows[screens._page._at].has_focus())
	await _shot("5d-notice")
	screens.choose(screens._entries[0].pack, screens._entries[0].scenario)
	await _wait(0.1)
	_check("with a line above the list, everything still fits into the window", screens._page._keys.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y)
	said.clear()
	await _press("care.more")
	_check("and the rest when asked", _shows(told))
	await _press("care.copy")
	_check("the report is asked for", said == [{m = "copy_report"}] and screens._page.before_all._copy.text == words["care.copied"].to_upper())
	said.clear()
	await _press("care.hide")
	_check("it can be hidden", said == [{m = "notice_hidden"}] and not screens._page.before_all.visible)
	screens.close_page()
	screens.show_page(_entries())
	await _wait(0.1)
	_check("and stays away", not _shows(told))
	screens.close_page()


# Defilade - Radio plays all our sound, and it can be missing, off, too old or broken.
func _no_radio() -> void:
	for trouble in ["missing", "off", "old", "broken"]:
		screens.know_radio({"trouble": trouble, "version": "0.0.9", "address": "example.com/defilade-radio", "folder": "D:/Games/Defilade/mods"})
		screens.show_page(_entries())
		await _wait(0.1)
		_check("the page says that Radio is " + trouble, _shows(words["radio.%s.line" % trouble]))
		if trouble == "missing":
			await _shot("5e-radio-line")
		await _press("radio.what")
		_check("and what to do about it", screens._no_radio != null and _reads(words["radio.%s.title" % trouble]))
		await _shot("5e-radio-" + trouble)
		await _key(KEY_ESCAPE)
		_check("it closes, and the page is still there", screens._no_radio == null and screens.page_is_open())
		screens.close_page()
	screens.show_page(_entries())
	await _press("radio.what")
	screens.know_radio({})
	await _wait(0.1)
	_check("Radio comes: sheet and line go, and the page says so", screens._no_radio == null and not screens._page.before_all.visible and _shows(words["radio.back"]))
	screens.know_radio({"trouble": "off"})
	await _wait(0.1)
	_check("it goes while the page is there", _shows(words["radio.off.line"]))
	screens.close_page()
	screens.show_page(_entries())
	await _press("care.hide")
	screens.close_page()
	screens.show_page(_entries())
	await _wait(0.1)
	_check("hidden once, it stays away", not _shows(words["radio.off.line"]))
	screens.close_page()
	screens.know_radio({})


func _no_dismount() -> void:
	for trouble in ["missing", "off", "broken"]:
		screens.know_dismount({"trouble": trouble, "version": "0.1.0", "address": "", "folder": "D:/Games/Defilade/mods"})
		screens.show_page(_entries())
		await _wait(0.1)
		_check("the page says that Dismount is " + trouble, _shows(words["dismount.%s.line" % trouble]))
		if trouble == "missing":
			await _shot("5e-dismount-line")
		await _press("radio.what")
		_check("and what to do about that", screens._no_radio != null and _reads(words["dismount.%s.title" % trouble]))
		await _shot("5e-dismount-" + trouble)
		await _key(KEY_ESCAPE)
		screens.close_page()
	screens.know_radio({"trouble": "off"})
	screens.show_page(_entries())
	await _wait(0.1)
	_check("without both, Radio is named first", _shows(words["radio.off.line"]) and not _shows(words["dismount.broken.line"]))
	screens.close_page()
	screens.know_radio({})
	screens.show_page(_entries())
	screens.know_dismount({})
	await _wait(0.1)
	_check("Dismount comes: the line goes, and the page says so", not screens._page.before_all.visible and _shows(words["dismount.back"]))
	screens.close_page()


func _manager() -> void:
	screens.show_page(_entries())
	await _wait(0.1)
	_check("one line at the bottom", _shows(words["tip.page"]))
	screens.choose("night", "one")
	await _wait(0.1)
	_check("a certain scenario can be chosen, and one more line where a mod is missing", screens._page._chosen == 4 and _shows(words["tip.needs"]))
	said.clear()
	screens.show_manager()
	await _shot("5b-manager")
	await _key(KEY_DOWN)
	await _key(KEY_ESCAPE)
	_check("the keys belong to the sheet until it is closed", screens._manager == null and screens.page_is_open() and screens._page._chosen == 4 and said.is_empty())
	screens.tips.want(false)
	await _wait(0.1)
	_check("tips can be hidden, all at once", said == [{m = "tips", on = false}] and not _any_tip())
	screens.close_page()
	screens.know_manager("0.6.1", "nexusmods.com/defilade/mods/208", true)
	screens.show_page(_entries())
	screens.choose("night", "one")
	await _wait(0.1)
	_check("who has it isn't told to get it", not _shows(words["tip.page"]) and _shows(words["tip.needs.have"]))
	await _shot("5c-manager-there")
	screens.close_page()
	screens.know_manager("", "nexusmods.com/defilade/mods/208", true)


func _any_tip() -> bool:
	return screens.find_children("*", "PanelContainer", true, false).any(func(p: Control) -> bool: return p.has_meta("tip") and p.is_visible_in_tree())


func _battle() -> void:
	_backdrop("battle")
	await _wait(0.1)
	var data := {
		title = "The Crossing", seats = {first = {side = "west"}},
		goals = {
			take = {text = "Take the bridge"}, hold = {text = "Hold the bridge until the convoy is across"},
			orlov = {text = "Keep Sgt. Orlov alive", optional = true},
		},
		endings = {won_at_a_price = {result = "won", title = "Won at a price", text = "The convoy is across. Not everyone who held the door for it is."}},
	}
	screens.begin_scenario({
		pack = "crossing", scenario = "crossing", data = data, seat = "first", alone = true, host = true,
		people = {orlov = {name = "Sgt. Orlov", side = "west", soldier = true}, hale = {name = "Capt. Hale", side = "west"}, voice = {name = "Unknown voice", side = "east"}},
		words = func(text: String) -> String: return text,
	})
	for part in ["players", "works", "placing", "host"]:
		screens.show({m = "loading", part = part, share = 0.5, title = "The Crossing", pack = "crossing", scenario = "crossing"})
		_check("a word while waiting: " + part, _waits() == words["wait." + part])
		if part == "players":
			_check("the host can stop waiting", screens._wait.find_children("*", "Button", true, false).size() == 1)
		if part in ["players", "works"]:
			await _shot("5d-waiting" if part == "players" else "5d-curtain")
	screens.show({m = "loading", part = "join", share = 0.1, title = "The Crossing", host = "Ana"})
	_check("on the way to a host there is a way back", _waits() == words["wait.join"].format({host = "Ana"}) and screens._curtain.find_children("*", "Button", true, false).size() == 1)
	await _shot("5d-join")
	said.clear()
	screens._curtain.find_children("*", "Button", true, false)[0].pressed.emit()
	_check("and it says so", said == [{"m": "leave"}])
	screens.nothing_loads()
	screens.show({m = "loading", part = "map", share = 0.1})
	_check("a guest and the walk view have the game's own picture while a map loads", _waits() == "")
	screens.show({m = "loading", part = "map", share = 0.1, hides = true})
	_check("a battle of ours is covered beneath it", _waits() == words["wait.map"])
	screens.show({m = "loading", part = "host"})
	screens.tick(50.0)
	screens.tick(50.5)
	_check("the same time as before says nothing", _waits() != "")
	screens.tick(51.5)
	_check("a battle that goes on does", _waits() == "")
	screens.show({m = "loading", part = "placing", share = 0.8})
	screens.show({m = "sign", who = "orlov", on = true, to = "west"})
	_check("a sign above somebody who was just placed doesn't show half a battlefield", _waits() == words["wait.placing"])
	said.clear()
	screens.show({m = "ready"})
	_check("then the line is gone", _waits() == "")
	_check("the battle may begin once everything stands", said == [{m = "begin"}])
	screens.tick(0.0)
	screens.show({m = "card", t = 0, text = "The Crossing", sub = "04:10, east bank", seconds = 5})
	await _wait(1.2)
	await _shot("6-title")
	await _wait(4.2)
	for goal in ["take", "orlov"]:
		screens.show({m = "goal", t = 6, goal = goal, state = "open"})
	screens.show({m = "card", t = 7, text = "The shells brought it down on the far bank", seconds = 3})
	await _wait(1.0)
	var headline: Array = screens._talk._card.find_children("*", "Label", true, false).map(func(x: Label) -> Rect2: return x.get_global_rect())
	_check("a long headline ends before the goals", headline.all(func(x: Rect2) -> bool: return not x.intersects(screens._talk._goals_box.get_global_rect())))
	await _shot("6b-long-title")
	await _wait(2.6)
	screens.tick(20.0)
	screens.show({m = "line", t = 20, talk = "quiet", line = 1, who = "orlov", say = "Two on the bridge, one asleep by the truck. We go when the engine starts.", by = "near", seconds = 5.0})
	screens.tick(23.0)
	await _wait(2.6)
	await _shot("7-line-near")
	screens.show({m = "line_end", talk = "quiet", line = 1, cut = false})
	screens.show({m = "counter", counter = "left", state = "open", text = "They pull out, {who} says", have = 95, unit = "seconds", with = {who = "Hale"}})
	screens.show({m = "counter", counter = "saved", state = "open", text = "Wounded brought back", have = 3, need = 12, unit = "count"})
	screens.show({m = "counter", counter = "left", state = "open", text = "They pull out, {who} says", have = 94, unit = "seconds", with = {who = "Hale"}})
	_check("numbers stand above the goals and are kept up to date", screens._talk._counter_rows.values().map(func(row: Control) -> Array: return [row.get_child(0).text, row.get_child(1).text]) == [["They pull out, Hale says", "1:34"], ["Wounded brought back", words["goals.count"].format({have = 3, need = 12})]])
	screens.show({m = "call", call = "smoke", state = "ready", text = "Smoke on the {what}", left = 2, with = {what = "bridge"}})
	screens.show({m = "call", call = "guns", state = "rests", text = "Mortars on the ridge", until = 290.0})
	screens.show({m = "call", call = "trucks", state = "busy", text = "The trucks"})
	screens.show({m = "call", call = "half", text = "Only half a message"})
	screens.tick(screens._talk.now + 0.1)
	_check("a call without a state can't be pressed", screens._talk._call_buttons.half.disabled)
	_check("what could never be called for yet isn't listed", not screens._talk._call_buttons.trucks.visible and screens._talk._call_buttons.guns.visible)
	screens.show({m = "call", call = "trucks", state = "ready", text = "The trucks"})
	screens.show({m = "call", call = "trucks", state = "busy", text = "The trucks"})
	_check("from then on it stays, also when it's busy", screens._talk._call_buttons.trucks.visible)
	screens.show({m = "call", call = "half", state = "gone"})
	screens._talk.restyle()
	said.clear()
	await _wait(0.1)
	await _click(screens._talk._call_buttons.guns.get_global_rect().get_center())
	_check("what rests can't be called for", said.is_empty())
	await _click(screens._talk._call_buttons.smoke.get_global_rect().get_center())
	await _click(screens._talk._call_buttons.smoke.get_global_rect().get_center())
	_check("a call is sent once", said == [{m = "call", call = "smoke", seat = "first"}])
	screens.tick(screens._talk.now + 4.0)
	_check("and can be pressed again when nothing came back", not screens._talk._call_buttons.smoke.disabled)
	said.clear()
	await _key(KEY_F6)
	await _key(KEY_ENTER)
	_check("F6 and Enter call, too", said == [{m = "call", call = "smoke", seat = "first"}])
	screens.show({m = "call", call = "trucks", state = "gone"})
	_check("what is gone leaves the list", screens._talk._call_buttons.keys() == ["smoke", "guns"])
	screens.show({m = "call", call = "smoke", state = "ready", text = "Smoke on the bridge", left = 1})
	_check("also after the player changed how text looks", screens._talk._counters_list.get_child_count() == 2)
	screens.show({m = "goal", t = 200, goal = "take", state = "done"})
	screens.show({m = "goal", t = 200, goal = "hold", state = "open", have = 24, need = 300, unit = "seconds"})
	_check("a goal that wins stands above an extra one that was there first", screens._talk._goal_rows.keys().slice(0, 2) == ["hold", "orlov"])
	screens.tick(200.0)
	screens.show({m = "line", t = 200, talk = "taken", line = 2, who = "hale", say = "Good. Watch the ridge, they will want it back. I can send you the mortars or the trucks. Not both.", by = "radio", seconds = 7.0})
	screens.show({m = "ask", t = 200, ask = 1, talk = "taken", text = "What do you ask Hale for?", choices = ["The mortars. We hold the bridge.", "The trucks. We get the wounded out."], until = 230.0, default = 2, seats = ["first"]})
	screens.tick(204.0)
	await _wait(2.7)
	await _shot("8-line-radio-and-choice")
	var faces := _script("screens/portrait.gd")
	_check("somebody looks the same as a role and in a talk", faces.looks_of("Capt. Haddad", true) == faces.looks_of("Captain Haddad: the shield", true))
	_check("and two people don't", faces.looks_of("Sgt. Reyk", true) != faces.looks_of("Cpl. Lind", true))
	said.clear()
	await _click(_first_choice())
	_check("a click on an answer sends it", said == [{m = "answer", ask = 1, choice = 1, seat = "first"}])
	await _click(_first_choice())
	_check("and only once", said.size() == 1)
	screens.show({m = "answered", ask = 1, choice = 1, by = "first"})
	await _wait(0.1)
	said.clear()
	await _click(Vector2(800, 700))
	_check("a click on a line skips it", said == [{m = "skip", talk = "taken", line = 2, seat = "first"}])
	screens.show({m = "line_end", talk = "taken", line = 2, cut = true})
	screens.show({m = "line", t = 210, talk = "x", line = 1, who = "voice", say = "You have ten minutes to leave our bridge.", by = "radio", seconds = 4.0})
	screens.show({m = "mark", t = 210, mark = 1, text = "They come from the ridge", place = "ridge", ink = "red"})
	screens.tick(213.0)
	await _wait(0.4)
	await _shot("9-line-enemy-and-note")
	_check("an unknown message is reported", not screens.show({m = "something_new"}))
	screens.show({
		m = "end", t = 1102, result = "won", ending = "won_at_a_price", why = "", seconds = 1102, next = "Ambush",
		record = {best = 1102.0, before = 1265.0, new_best = true, endings = [{title = "The bridge is lost", seen = true, new = false}, {title = "Won at a price", seen = true, new = true}, {title = "?", seen = false, new = false}, {title = "?", seen = false, new = false}]},
		goals = {take = "done", hold = "done", orlov = "failed"}, losses = {west = {men = 11, vehicles = 1}, east = {men = 34, vehicles = 2}},
	})
	await _wait(0.6)
	_check("first only the headline over the battlefield, and nothing to press by mistake", get_viewport().gui_get_focus_owner() == null and _reads(words["end.numbers"]) and screens._ending.get_child(0).get_children()[1].modulate.a == 0.0)
	await _shot("10-end-headline")
	await _wait(1.8)
	_check("then the buttons, and the main one has the keys", get_viewport().gui_get_focus_owner() == screens._ending._buttons[0])
	screens.last_look = 0.0
	await _shot("10-end-won")
	said.clear()
	await _key(KEY_ENTER)
	_check("the first button leads to the next mission", said == [{m = "leave", then = "next"}])
	await _end_from_above()
	screens.show({
		m = "end", t = 412, result = "lost", ending = "lost", why = "They hold the bridge, and the convoy has turned back.", seconds = 412,
		goals = {take = "done", hold = "failed"}, losses = {west = {men = 19}, east = {men = 22}},
		warning = "Your saved war changed while this scenario ran. That shouldn't happen. A copy from before is kept.",
	})
	await _wait(0.8)
	await _shot("11-end-lost")
	said.clear()
	await _click(screens._ending.note.button.get_global_rect().get_center())
	_check("a click asks for the saved war back", said == [{m = "put_back"}])
	screens.show({m = "war_back", good = false, text = "Your saved war couldn't be put back. The copy is in C:/Users/Somebody/AppData/Roaming/Godot/app_userdata/Defilade/scenario_box/war."})
	await _shot("11b-war-not-back")
	_check("if that fails it can be tried again", screens._ending.note.button.visible and not screens._ending.note.button.disabled)
	screens.show({m = "war_back", good = true, text = "Your saved war is back as it was before the scenario."})
	await _shot("11c-war-back")
	_check("once it is back, the button is gone", not screens._ending.note.button.visible)
	said.clear()
	await _key(KEY_ENTER)
	_check("after a defeat it is Again", said == [{m = "again"}])
	screens.end_scenario()
	await _briefing(data)
	await _pause(data)
	await _end_with_others(data)
	await _tried_from_the_editor(data)
	await _left_in_the_middle()


# The bar above the game's own pause menu. A grey sheet of about the same size stands in for that menu.
func _pause(data: Dictionary) -> void:
	_backdrop("battle")
	var theirs := CanvasLayer.new()
	theirs.layer = 46
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	theirs.add_child(middle)
	var grey := ColorRect.new()
	grey.color = Color(0.1, 0.11, 0.12, 0.9)
	grey.custom_minimum_size = Vector2(1235, 660)
	middle.add_child(grey)
	grey.add_child(screens.look.label("The game's own pause menu", 20, screens.look.FAINT))
	screens.begin_scenario({data = data, seat = "first", alone = true, people = {orlov = {name = "Sgt. Orlov", side = "west"}, hale = {name = "Capt. Hale", side = "west"}, voice = {name = "Unknown voice", side = "east"}}})
	screens.pause(true)
	_check("before anything was said there is a bar, too", screens._pause != null)
	screens.pause(false)
	screens.tick(494.0)
	screens.show({m = "goal", t = 6, goal = "take", state = "done"})
	screens.show({m = "goal", t = 6, goal = "orlov", state = "open"})
	screens.show({m = "goal", t = 200, goal = "hold", state = "open", have = 24, need = 300, unit = "seconds"})
	screens.show({m = "line", t = 20.0, talk = "a", line = 1, who = "orlov", say = "Two on the bridge, one asleep by the truck. We go when the engine starts."})
	screens.show({m = "line", t = 200.0, talk = "b", line = 1, who = "hale", say = "Good. Watch the ridge, they will want it back. I can send you the mortars or the trucks. Not both.", by = "radio"})
	screens.show({m = "ask", t = 205.0, ask = 1, text = "What do you ask Hale for?", choices = ["The mortars. We hold the bridge.", "The trucks."], until = 230.0, default = 2, seats = ["first"]})
	screens.show({m = "answered", t = 211.0, ask = 1, choice = 1, by = "first"})
	screens.show({m = "line", t = 478.0, talk = "c", line = 1, who = "voice", say = "You have ten minutes to leave our bridge."})
	add_child(theirs)
	screens.pause(true)
	await _shot("11j-pause")
	var bar: Control = screens._pause._bar
	var button_ := func(key: String) -> Vector2:
		for b in screens._pause._bar.get_children():
			if b.get_meta("key", "") == key:
				return b.get_global_rect().get_center()
		return Vector2(-1, -1)
	var bar_ := func() -> Rect2: return screens._pause._bar.get_parent().get_global_rect()
	var button := Rect2(bar_.call().position + Vector2(-60, -4), Vector2(80, 26))
	screens._pause.in_the_way = func() -> Rect2: return button
	screens._pause._make_way()
	await _wait(0.1)
	_check("the bar goes aside for DefiladeSE's button, or below it where there is no room", not bar_.call().intersects(button))
	_check("and stays in the window", bar_.call().end.x <= get_viewport().get_visible_rect().size.x)
	screens._pause.in_the_way = Callable()
	screens._pause._make_way()
	await _wait(0.1)
	_check("the bar leaves the game's menu free", not bar.get_parent().get_global_rect().intersects(grey.get_global_rect()))
	said.clear()
	await _click(button_.call("pause.again"))
	_check("starting over asks first", said.is_empty())
	await _shot("11k-pause-sure")
	await _click(button_.call("pause.play_on"))
	await _click(button_.call("pause.leave"))
	await _click(button_.call("pause.leave_yes"))
	_check("Leave leaves", said == [{m = "leave", then = "page"}])
	screens.pause(false)
	screens.pause(true)
	await _wait(0.1)
	said.clear()
	await _click(button_.call("pause.again"))
	await _click(button_.call("pause.again"))
	_check("Start over starts over", said == [{m = "again"}])
	screens.pause(false)
	screens.pause(true)
	await _wait(0.1)
	said.clear()
	await _click(button_.call("pause.again"))
	_check("the question fits into the window", get_viewport().get_visible_rect().encloses(bar_.call()))
	await _click(button_.call("pause.again_fresh"))
	_check("or on a fresh map", said == [{m = "again", fresh = true}])
	for why in ["down", "loaded"]:
		screens._play.needs_map = func() -> String: return why
		screens.pause(false)
		screens.pause(true)
		await _wait(0.1)
		said.clear()
		await _click(button_.call("pause.again"))
		_check("where the map has to be new (%s), the question says so" % why, _reads(screens.look.say("pause.again_" + why)) and button_.call("pause.again_fresh").x < 0)
		_check("and still fits into the window", get_viewport().get_visible_rect().encloses(bar_.call()))
		await _shot("11k2-pause-new-map-" + why)
		await _click(button_.call("pause.again"))
		_check("and one button does it", said == [{m = "again"}])
	screens._play.erase("needs_map")
	screens._play.data.briefing = [{who = "hale", say = "Take the bridge before the fog lifts, and hold it."}]
	screens.pause(false)
	screens.pause(true)
	await _wait(0.1)
	await _click(button_.call("pause.told"))
	await _shot("11l-pause-told")
	var seen: Array = screens._pause.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check("the briefing can be read again above it", screens._pause.told.briefing.all(func(l: Dictionary) -> bool: return l.text in seen) and not screens._pause.told.briefing.is_empty())
	_check("what was said can be read again, with the answer", "You have ten minutes to leave our bridge." in seen and "The mortars. We hold the bridge." in seen and "8:14" in seen[0] and "Keep Sgt. Orlov alive" in seen)
	await _key(KEY_ESCAPE)
	_check("Escape closes only the sheet", screens._pause != null and not screens._pause.is_sheet_open())
	for i in 40:
		screens.show({m = "line", t = 480.0 + i, talk = "c", line = i, who = "hale", say = "Line %d" % i})
	screens.pause(false)
	screens.pause(true)
	await _wait(0.1)
	await _click(button_.call("pause.told"))
	await _wait(0.2)
	var scroll: ScrollContainer = screens._pause._sheet.find_children("*", "ScrollContainer", true, false)[1]
	_check("a long list begins at the end", scroll.scroll_vertical > 200)
	await _shot("11m-pause-long")
	await _saving(button_)
	screens._play.alone = false
	screens.pause(false)
	screens.pause(true)
	_check("with others there is only what was said", button_.call("pause.again").x < 0 and button_.call("pause.told").x > -1)
	screens.show({m = "end", result = "lost", ending = "lost", seconds = 500})
	screens.pause(true)
	_check("it goes when the battle is over", screens._pause == null)
	screens._play.alone = true
	screens.show({m = "end", result = "lost", ending = "lost", seconds = 500, saved = 272.0})
	await _wait(0.6)
	await _shot("11q-lost-with-a-save")
	said.clear()
	await _key(KEY_ENTER)
	_check("after a defeat the save comes first", said == [{m = "leave", then = "saved"}])
	_play_level("normal")
	screens.show({m = "end", result = "lost", ending = "lost", seconds = 500, saved = 272.0})
	await _wait(0.6)
	await _shot("11r-lost-try-easier")
	_check("a defeat says what would be easier", _reads(screens.look.say("end.easier_says", {level = words["level.easy"], what = words["level.easy_help"]})))
	said.clear()
	var easier: Button = screens._ending._buttons[2]          # after the save and "Play again"
	_check("it says on what", easier.text == screens.look.say("end.easier_easy").to_upper())
	easier.pressed.emit()
	_check("after a defeat it can be tried one step easier", said == [{m = "again", level = "easy"}])
	screens.show({m = "end", result = "won", ending = "won", seconds = 500})
	_check("not after a victory", not screens._ending.ending.has("easier"))
	_play_level("easy")
	screens.show({m = "end", result = "lost", ending = "lost", seconds = 500})
	_check("nothing is easier than easy", not screens._ending.ending.has("easier"))
	# A new map beside the quick way, with the most buttons there can be.
	_play_level("normal")
	screens._play.needs_map = func() -> String: return ""
	screens.show({m = "end", result = "lost", ending = "lost", seconds = 500, saved = 272.0})
	await _wait(0.6)
	await _shot("11s-lost-new-map")
	said.clear()
	var newer: Button = screens._ending._buttons[2]          # right after "Play again"
	_check("the closing screen offers a new map", newer.text == screens.look.say("pause.again_fresh").to_upper())
	_check("and all buttons are in the window", screens._ending._buttons.all(func(b: Button) -> bool: return get_viewport().get_visible_rect().encloses(b.get_global_rect())))
	newer.pressed.emit()
	_check("which starts over on it", said == [{m = "again", fresh = true}])
	screens.show({m = "loading", part = "works", share = 0.6, why = "wish", title = "Ambush"})
	_check("and the loading screen says why it takes longer", screens._curtain.get_meta("words").text.begins_with(screens.look.say("wait.fresh_wish")))
	await _shot("11t-loading-new-map")
	screens.show({m = "left", then = "again"})
	screens._play.needs_map = func() -> String: return "down"
	screens.show({m = "end", result = "lost", ending = "lost", seconds = 500})
	_check("no choice where the map has to be new anyway", not screens._ending.ending.fresh)
	screens._play.erase("needs_map")
	screens.show({m = "end", result = "won", ending = "won", seconds = 500, saved = 272.0})
	_check("after a victory it isn't offered", not screens._ending.ending.has("saved"))
	screens.show({m = "end", result = "lost", ending = "lost", seconds = 500, nobody_left = "everyone"})
	_check("a side that was wiped out hears why it lost", screens._ending.ending.why == screens.look.say("end.nobody_left"))
	screens.end_scenario()
	theirs.queue_free()


func _play_level(level: String) -> void:
	screens._play.level = level
	screens._play.data.levels = {easy = {}, normal = {}, hard = {}}


# Save in the bar, and what the question before leaving says.
func _saving(button_: Callable) -> void:
	var open_again := func() -> void:
		screens.pause(false)
		screens.pause(true)
		await _wait(0.1)
		said.clear()
	await open_again.call()
	_check("no Save if the battle can't be saved", button_.call("pause.save").x < 0)
	screens._play.may_save = func() -> bool: return true
	await open_again.call()
	var usual := get_tree().root.content_scale_factor
	var before: float = screens._pause._bar.get_parent().get_global_rect().size.x
	# A bit too small for the bar as it is. With large text and long words it is as small as it gets, so those keep their window.
	var too_small: float = get_viewport().get_visible_rect().size.x / (before * 0.95)
	if screens.look.big == 1.0:
		get_tree().root.content_scale_factor = usual * maxf(1.0, too_small)
	await _wait(0.1)
	var fits := func() -> bool: return get_viewport().get_visible_rect().encloses(screens._pause._bar.get_parent().get_global_rect())
	_check("the bar follows when the window gets smaller under it", fits.call())
	get_tree().root.content_scale_factor = usual
	await _wait(0.1)
	_check("and when it's as large as before", fits.call() and absf(screens._pause._bar.get_parent().get_global_rect().size.x - before) < 1.0)
	get_tree().root.content_scale_factor = usual * 1.25
	await open_again.call()
	var all_there: Rect2 = screens._pause._bar.get_parent().get_global_rect()
	_check("every button is there with everything a quarter larger, too: %d of %d wide" % [all_there.size.x, get_viewport().get_visible_rect().size.x], get_viewport().get_visible_rect().encloses(all_there))
	await _shot("11m-pause-larger")
	get_tree().root.content_scale_factor = usual
	await open_again.call()
	await _click(button_.call("pause.leave"))
	_check("leaving says that nothing was saved", _reads(words["pause.leave_unsaved"]))
	await _click(button_.call("pause.play_on"))
	await _click(button_.call("pause.save"))
	_check("Save saves", said == [{m = "save", new = true}] and _reads(words["pause.saving"]))
	screens.show({m = "saved", good = true, clock = 520.0, text = ""})
	await _shot("11n-pause-saved")
	_check("and says so", _reads(words["pause.saved"].format({time = "8:40"})))
	await _wait(0.1)
	await _click(button_.call("pause.leave"))
	_check("then leaving only asks", _reads(words["pause.leave_sure"]))
	await open_again.call()
	await _click(button_.call("pause.save"))
	await _shot("11o-pause-replace")
	_check("a save isn't replaced without a question", said.is_empty() and _reads(words["pause.save_where"].format({time = "8:40"})))
	_check("the question fits, too", fits.call())
	await _click(button_.call("pause.save_new"))
	_check("one more save", said == [{m = "save", new = true}])
	screens.show({m = "saved", good = true, clock = 520.0, text = "", full = true})
	await open_again.call()
	await _click(button_.call("pause.save"))
	await _shot("11o-pause-full")
	_check("without room there is only the place of the last", said.is_empty() and button_.call("pause.save_new").x < 0 and fits.call())
	await _click(button_.call("pause.replace"))
	_check("and it is taken", said == [{m = "save", new = false}])
	screens.show({m = "saved", good = false, clock = 530.0, text = "Defilade couldn't save it: %s." % "the disk is full ".repeat(20)})
	await _shot("11p-pause-not-saved")
	_check("the reason stays inside of the window", screens._pause._bar.get_parent().get_global_rect().size.x < get_viewport().get_visible_rect().size.x)
	await _click(button_.call("pause.close"))
	await _wait(0.1)
	_check("back in the bar, the old save is still known", button_.call("pause.save").x > -1 and screens._pause.told.saved == 520.0)
	var spoken := {m = "line", talk = "save", line = 1, who = "", say = "Still on the screen.", t = 519.0, seconds = 5}
	screens.show(spoken)
	var kept: Array = screens._said_so_far.duplicate(true)
	screens.show({m = "continued", clock = 520.0, said = kept})
	screens.show(spoken)
	_check("a line that was on the screen while saving isn't there twice", screens._said_so_far.size() == kept.size() and kept[-1].text == "Still on the screen.")
	screens._play.erase("may_save")


## Talking without words, as in an old game.
func _noises() -> void:
	var sound: Node = screens.sound
	var says := "Two on the bridge, one asleep by the truck. Do we go in?"
	screens.begin_scenario({
		data = {title = "Beep", seats = {first = {side = "west"}}, briefing = [{say = "This is the only crossing.", who = "hale", heard = "noises"}, {say = "And the farm?", who = "orlov", by = "radio", heard = "mixed"}, {say = "Leave it alone.", who = "hale", heard = "text"}],
			talks = {a = {lines = [{who = "orlov", say = says, heard = "noises"}]}}},
		seat = "first", alone = true, plan = {}, units = {}, people = {hale = {name = "Capt. Hale", side = "west", noise = "gruff"}, orlov = {name = "Sgt. Orlov", side = "west", soldier = true, noise = "blip", noise_pitch = 120}},
		words = func(text: String) -> String: return text, sound = func(_file: Variant) -> AudioStream: return null, picture = func(_file: Variant) -> Texture2D: return null})
	screens.show({m = "loading", part = "placing"})
	screens.show({m = "ready"})
	await _wait(0.1)
	_check("the briefing talks in noises", sound.is_noise() and sound._voice.bus == "ScenarioBoxNoises" and screens._briefing._heard == 0)
	sound.line_over.emit()
	_check("each line with its own", screens._briefing._heard == 1 and sound.is_noise())
	sound.stop_line()
	sound.line_over.emit()
	_check("and stops before a line that is only text", screens._briefing._heard == -1 and not sound.is_talking())
	await _key(KEY_ENTER)
	screens.tick(10.0)
	var line := {m = "line", t = 10, talk = "a", line = 1, who = "orlov", say = says, by = "near", seconds = 5.0, noises = true}
	screens.show(line)
	var words: Label = screens._talk._line_words
	screens.tick(10.5)
	await _wait(0.1)
	var some := words.visible_ratio
	_check("a line has noises while its letters come", sound.is_noise() and sound._voice.playing and (some == 1.0 if screens.look.calm else some > 0.1 and some < 0.5))
	_check("music would step back for it, but less than for a voice", sound._quiet > 0.0 and sound._quiet <= sound.FOR_NOISES)
	await _shot("27-line-with-noises")
	var nods := range(20).map(func(i: int) -> float:
		screens._talk.tick(10.5 + i * 0.05)
		return screens._talk._line_at.face.nod)
	_check("whoever talks nods with the words, but not without motion: %s" % [nods], nods.min() == 0.0 and (nods.max() == 0.0 if screens.look.calm else nods.max() > 0.5))
	screens._talk.tick(10.5)
	await _wait(0.4)
	_check("they wait when the battle does", sound._voice.stream_paused and words.visible_ratio == some)
	screens.tick(11.5)
	await _wait(0.1)
	_check("and go on where the text is", not sound._voice.stream_paused and absf(sound._voice.get_playback_position() - 1.55) < 0.3)
	await _slow_battle(line)
	screens.show(line.merged({seconds = 3.5, gone = 1.5}, true))
	screens.tick(11.5)
	_check("whoever comes in the middle of a line begins there", absf(sound._voice.get_playback_position() - 1.5) < 0.2 and screens._talk._line_words.visible_ratio > 0.4 and absf(screens._talk._line.left - 0.7) < 0.05)
	screens.settings.put("subtitles", false)
	screens.show(line)
	_check("the words of such a line always stay", words != screens._talk._line_words and screens._talk._line_words.visible)
	screens.settings.put("subtitles", true)
	screens.tick(16.4)
	_check("at its end all of it stands there", screens._talk._line_words.visible_ratio >= 1.0)
	screens.show({m = "line_end", talk = "a", line = 1})
	_check("without the text there are no noises", not sound.is_talking())
	screens.settings.put("noises", 0)
	screens.show(line)
	_check("whoever turned them off reads in peace", not sound.is_talking() and screens._talk._line_words.visible)
	screens.show({m = "line_end", talk = "a", line = 1})
	screens.settings.put("noises", 60)
	_check("in the options one hears how loud they are", sound.is_noise())
	screens.end_scenario()
	_check("and nothing of that stays", not sound.is_talking())


# With hundreds of men a battle can run at half its speed, or faster than the clock.
func _slow_battle(line: Dictionary) -> void:
	var sound: Node = screens.sound
	for speed in [0.4, 2.0]:
		screens.tick(10.0)
		screens.show(line)
		var from := Time.get_ticks_msec()
		var most := 0.0
		var at := 0.0
		while at < 1.6 and sound.is_noise():
			at = (Time.get_ticks_msec() - from) / 1000.0 * speed
			screens.tick(10.0 + at)
			await _wait(0.03)
			most = maxf(most, absf(sound._voice.get_playback_position() - at))
		_check("noises keep to their text in a battle at %s times its speed: %.2f s" % [speed, most], at >= 1.6 and most < 0.45)
	screens.show({m = "line_end", talk = "a", line = 1, cut = true})
	_check("a line that is skipped takes its noises along", not sound.is_talking())
	await _wait(0.3)
	_check("the music stays down between two lines", sound._quiet > 0.3)
	await _wait(sound.STAYS_DOWN + 1.0)
	_check("and comes back once nobody speaks", sound._quiet == 0.0)
	screens.tick(11.5)


## Recordings, music and faces, with the files of The Test Range.
func _sounds() -> void:
	var media := _script("format/media.gd")
	var files := box.path_join("../test_scenarios/test_range")
	var channels := AudioServer.bus_count
	var play := {
		data = {title = "Can you hear me?", seats = {first = {side = "west"}}, music = {
				calm = {"file": "media/calm.ogg", "for": "briefing", "loudness": 50}, tense = {files = ["media/tense.ogg", "media/calm.ogg"]}, last = {"file": "media/calm.ogg", "for": ["won"], "once": true}},
			sounds = {rain = {"file": "media/tense.ogg", "repeat": true, "for": ["briefing", "battle"], "loudness": 40}, guns = {"files": ["media/low.ogg", "media/high.ogg"], "at": "hill"}, wind = {"file": "media/tense.ogg", "repeat": true, "for": "won"}},
			briefing = [{say = "This is the only crossing for twenty kilometres.", who = "hale", voice = "media/low.ogg"}, {say = "And the farm?", who = "orlov", by = "radio", voice = "media/high.ogg"}, {say = "Leave it alone.", who = "hale"}],
			endings = {won = {result = "won", text = "The convoy is across.", voice = "media/low.ogg"}}},
		seat = "first", alone = true, plan = {}, units = {},
		people = {hale = {name = "Capt. Hale", side = "west", picture = "media/low.png"}, orlov = {name = "Sgt. Orlov", side = "west", soldier = true, picture = "media/high.png"}},
		words = func(text: String) -> String: return text,
		sound = func(file: String) -> AudioStream:
			var made: AudioStream = media.sound_from(FileAccess.get_file_as_bytes(files.path_join(file.replace("trimmed", "calm"))))
			if made != null and file.contains("trimmed"):
				made.set_meta("from", 2.0)
				made.set_meta("to", 3.5)
			return made,
		picture = func(file: String) -> Texture2D: return ImageTexture.create_from_image(Image.load_from_file(files.path_join(file)))}
	var sound: Node = screens.sound
	screens.begin_scenario(play)
	_check("no channels before there is something to hear", AudioServer.bus_count == channels)
	screens.show({m = "loading", part = "placing"})
	screens.show({m = "ready"})
	await _wait(0.1)
	_check("the briefing is read aloud, with its music", sound.is_talking() and sound.music_now() == "media/calm.ogg" and AudioServer.bus_count == channels + sound.CHANNELS.size())
	_check("it rains in the briefing", screens.around.heard() == ["rain"])
	_check("the first line is the one being read", screens._briefing._heard == 0)
	await _shot("25-briefing-aloud")
	sound.line_over.emit()
	_check("then the next", screens._briefing._heard == 1 and sound.is_talking())
	sound.stop_line()
	sound.line_over.emit()
	_check("and silence after the last recording", screens._briefing._heard == -1 and not sound.is_talking())
	screens._briefing._listen.pressed.emit()
	_check("the button reads it once more", sound.is_talking())
	screens._briefing._listen.pressed.emit()
	_check("and stops it", not sound.is_talking())
	screens.know_radio({"trouble": "off"})
	await _wait(0.1)
	_check("without Radio the briefing says why it is silent, and offers nobody to read it", _reads(words["radio.off.line"]) and not screens._briefing._listen.visible)
	await _shot("25b-briefing-unheard")
	screens.know_radio({})
	await _wait(0.1)
	screens.know_dismount({"trouble": "missing"})
	_check("without Dismount a mission that doesn't use it says nothing", not screens._briefing._lack.visible)
	screens.know_dismount({})
	play.data.dismount = true
	screens.know_dismount({"trouble": "missing"})
	await _wait(0.1)
	_check("one that uses it does", screens._briefing._lack.visible and _reads(words["dismount.missing.mission"]))
	await _shot("25c-briefing-without-dismount")
	screens.know_dismount({})
	_check("until it comes", not screens._briefing._lack.visible)
	_check("with it again it does", not _reads(words["radio.off.line"]) and screens._briefing._listen.visible)
	screens._briefing._listen.pressed.emit()
	await _key(KEY_ENTER)
	_check("Begin ends both", not sound.is_talking() and sound.music_now() == "")
	_check("the rain of the briefing goes with it", screens.around.names().is_empty())
	screens.tick(1.0)
	screens.show({m = "sound", sound = "rain", n = 1, seed = 5, starts = 0.0, loudness = 40, fade = 0.0})
	screens.show({m = "sound", sound = "guns", n = 2, seed = 5, starts = 0.0, loudness = 100, fade = 0.0, place = "hill"})
	screens.show({m = "sound", sound = "nothing", n = 3, seed = 5, starts = 0.0, loudness = 100, fade = 0.0})
	screens.tick(1.02)
	await _wait(0.1)
	_check("sounds of the battle: one is heard, one is nowhere, one isn't there", screens.around.names() == ["rain"] and screens.around._all[-1].player != null and not "guns" in screens.around.heard())
	var line := {m = "line", t = 1, talk = "a", line = 1, who = "orlov", say = "Two on the bridge, one asleep by the truck.", by = "radio", seconds = 9.0, voice = "media/low.ogg"}
	screens.show({m = "music", music = "tense", fade = 0.0})
	screens.show(line)
	screens.tick(1.1)
	await _wait(0.2)
	_check("a line with a recording is heard and read", sound.is_talking() and screens._talk._line_words.visible)
	_check("music steps back for it", sound._quiet > 0.0)
	_check("and the rain a little", AudioServer.get_bus_volume_linear(AudioServer.get_bus_index("ScenarioBoxAround")) < 0.8)
	await _wait(0.4)
	_check("it waits when the battle does", sound._voice.stream_paused and not sound._music.stream_paused)
	screens.tick(1.2)
	await _wait(0.1)
	_check("and goes on with it", not sound._voice.stream_paused)
	screens.show({m = "line_end", talk = "a", line = 1, cut = true})
	_check("a skipped line falls silent", not sound.is_talking())
	screens.show(line.merged({voice = "media/trimmed.ogg", seconds = 1.8}, true))
	_check("a trimmed recording begins where it was cut", sound.is_talking() and absf(sound.voice_at() - 2.0) < 0.1)
	screens.show({m = "line_end", talk = "a", line = 1, cut = true})
	screens.show(line.merged({voice = "media/trimmed.ogg", seconds = 0.7}, true))
	_check("and whoever comes later hears the rest of what is left", sound.is_talking() and absf(sound.voice_at() - 2.8) < 0.1)
	screens.show({m = "line_end", talk = "a", line = 1, cut = true})
	screens.show(line.merged({voice = "media/gone.ogg"}, true))
	_check("without its file a line is only read", not sound.is_talking() and screens._talk._line_words.visible)
	screens.show({m = "line_end", talk = "a", line = 1, cut = true})
	screens.show({m = "next_track", fade = 0.0})
	_check("a track can be skipped", sound.music_now() == "media/calm.ogg")
	screens.show({m = "music", music = "last", fade = 0.0, back = true})
	screens.show({m = "music_loudness", loudness = 50.0, fade = 0.0})
	_check("something short goes in between, and all of it is softer", screens.music.now().name == "last" and sound._level == 0.5)
	screens.settings.put("subtitles", false)
	screens.settings.put("voices", 75)
	screens.show(line)
	_check("without subtitles its words stay away", sound.is_talking() and not screens._talk._line_words.visible)
	await _shot("26-line-without-subtitles")
	_check("but are kept under what was said", screens._said_so_far.size() == 5)
	sound.stop_line()
	sound.line_over.emit()
	_check("and come back once it is over", screens._talk._line_words.visible)
	screens.show(line)
	screens.settings.put("voices", 0)
	_check("whoever turns voices off in the middle of a line gets its words", screens._talk._line_words.visible)
	screens.show(line)
	_check("and those of the next", screens._talk._line_words.visible)
	screens.settings.put("voices", 100)
	screens.settings.put("subtitles", true)
	screens.settings.put("music", 0)
	_check("music can be off alone", AudioServer.is_bus_mute(AudioServer.get_bus_index("ScenarioBoxMusic")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("ScenarioBoxVoices")))
	screens.settings.put("music", 70)
	screens.settings.put("sounds", 0)
	_check("and so can the surroundings", AudioServer.is_bus_mute(AudioServer.get_bus_index("ScenarioBoxAround")))
	screens.settings.put("sounds", 80)
	sound._chimed = -10.0
	screens.show({m = "ask", ask = 1, talk = "a", text = "What do you need?", choices = ["Trucks", "Mortars"], until = 90.0, default = 1})
	_check("a question that waits is heard, over a channel of its own", sound._chime != null and sound._chime.playing and sound._chime.bus == "ScenarioBoxSignals")
	screens._talk.close_ask()
	screens.settings.put("signals", 0)
	sound._remove(sound._chime)
	sound._chime = null
	screens._talk.news.emit("done")
	_check("whoever wants no tones gets none", sound._chime == null)
	sound._chimed = -10.0
	screens.settings.put("signals", 50)
	_check("changing how loud they are lets one hear it", sound._chime != null)
	screens.show({m = "end", result = "won", ending = "won", seconds = 60})
	_check("the ending is read aloud, with its own music", sound.is_talking() and sound.music_now() == "media/calm.ogg")
	await _wait(0.1)
	_check("and with sounds of its own", screens.around.names() == ["wind"])
	screens.end_scenario()
	_check("afterwards nothing of it is left", AudioServer.bus_count == channels and not sound.is_talking() and sound.music_now() == "")


# The mission asks for the player's radio. A made-up one that only remembers what it hears.
class MadeUpRadio extends RefCounted:
	signal changed
	signal song_changed
	var log := []
	var state := "asking"
	var asked := {}
	func is_open() -> bool: return true
	func load_bytes(_bytes: Variant, _how: Variant) -> RefCounted: return null
	func add_station(what: Dictionary) -> RefCounted:
		log.append(["station", what.name, what.dial])
		return null
	func take_over(what: Dictionary) -> RefCounted:
		asked = what
		state = "asking"
		return self
	func answer() -> String: return state
	func is_heard() -> bool: return state == "yes"
	func playing() -> Dictionary: return {}
	func lend(_on: bool) -> bool: return true
	func play(list: String, _how: Variant) -> bool: log.append(["play", list]); return true
	func widget(how: String) -> bool: log.append(["widget", how]); return true
	func end() -> void: state = "over"
	func reply(yes: bool) -> bool:
		log.append(["reply", yes])
		state = "yes" if yes else "no"
		changed.emit()
		return true


func _radio() -> void:
	var radio := MadeUpRadio.new()
	var data := {title = "Cold Engine", seats = {first = {side = "west"}}, sides = {west = {name = "West"}}, goals = {reach = {text = "Reach the broken-down truck"}, home = {text = "Bring Ilva and Tomas home"}},
		briefing = [{say = "Our supply truck has died here. Ilva and Tomas are still in it."}, {say = "A small post holds the crossing. Take it first, or you won't get back."}],
		music = {calm = {file = "media/calm.ogg"}}, radio = {station = "calm", name = "Night watch"}}
	var play := {pack = "p", scenario = "cold", data = data, seat = "first", alone = true, plan = _entries()[0].plan}
	screens.steer.use(radio)
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	await _wait(0.5)
	_check("the mission asks on the briefing's page, and its station is there", screens._briefing.question != null and radio.asked.own_question and ["station", "Night watch", 54.5] in radio.log)
	await _shot("26-briefing-radio")
	var ask: Control = screens._briefing.question
	_check("the question is in the window", get_viewport().get_visible_rect().encloses(ask.get_global_rect()))
	await _key(KEY_ESCAPE)
	_check("going back is no answer", not radio.log.any(func(l: Array) -> bool: return l[0] == "reply"))
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	await _wait(0.1)
	ask = screens._briefing.question
	ask._yes.grab_focus()
	await _key(KEY_ENTER)
	_check("a yes counts at once", ["reply", true] in radio.log and screens._briefing != null)
	await _shot("26b-briefing-radio-yes")
	screens._briefing._go.grab_focus()
	await _key(KEY_ENTER)
	_check("and stays when it begins", radio.log.count(["reply", true]) == 1 and not ["reply", false] in radio.log)
	screens.show({"m": "radio_widget", "to": "everyone", "is": "locked"})
	_check("a trigger locks the radio", radio.log.back() == ["widget", "locked"])
	screens.end_scenario()
	_check("then the radio is the player's again", radio.state == "over")
	radio.log.clear()
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	await _wait(0.1)
	ask = screens._briefing.question
	_check("next time the same answer counts, said in words and with no button ticked", not ask._yes.text.begins_with("✓") and ask._under.text == screens.look.say("radio.ask.before_yes") and ["reply", true] in radio.log)
	await _shot("26d-briefing-radio-before")
	ask._no.pressed.emit()
	_check("and can be changed", ask._no.text.begins_with("✓") and not ask._yes.text.begins_with("✓") and radio.log.back() == ["reply", false])
	screens.steer.use(null)
	_check("without the radio there is nothing to ask", not ask.visible)
	screens.steer.use(radio)
	screens.end_scenario()
	play.scenario = "other"
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	await _wait(0.1)
	await _key(KEY_ENTER)
	_check("beginning without an answer is a no", radio.log.back() == ["reply", false] and screens._briefing == null)
	screens.end_scenario()
	play.testing = true
	screens.begin_scenario(play)
	_check("a try from the editor plays the music without a question", screens.steer.answer() == "yes" and not screens._testing._silent.visible)
	radio.state = "no"
	radio.changed.emit()
	await _wait(0.1)
	_check("and says so if the maker's own radio goes on", screens._testing._silent.visible)
	await _shot("26c-testing-radio")
	screens.end_scenario()
	screens.steer.use(null)


func _briefing(data: Dictionary) -> void:
	data = data.duplicate(true)
	data.minutes = 15
	data.goals.ridge = {text = "Take the ridge", waits = true}
	data.goals.home = {text = "Bring them home", after = "take"}
	data.groups = {a = {side = "west", seat = "first", units = ["rifles", "rifles", "mg:3"]}, b = {side = "west", seat = "first", units = ["rifles", "guard"]},
		c = {side = "west", seat = "first", units = ["tank"], waits = true}, d = {side = "east", units = ["tank"]}, e = {side = "west", seat = "first", owner = "story", units = ["truck"]},
		f = {side = "west", seat = "first", units = ["tank"], with = {difficulty = "easy"}}, g = {side = "west", seat = "first", units = ["mg"], with = {brings = "mg"}}}
	data.unit_types = {guard = {name = "Bridge guard"}}
	data.briefing = [
		{say = "This is the only crossing for twenty kilometres. A squad guards it. A convoy with wounded men has to be across before it gets light.", who = "hale", look = "bridge"},
		{say = "They will come back over the ridge. Be dug in by then.", who = "hale", look = "ridge"}, {say = "And the farm?", who = "orlov"},
		{draw = "arrow", from = "farm", to = "bridge", ink = "blue", text = "First platoon"}, {draw = "circle", at = "ridge", ink = "red", text = "Reserve"}, {draw = "cross", at = "bridge", ink = "black"}, {draw = "arrow", from = "nowhere", to = "bridge"}]
	var play := {data = data, seat = "first", alone = true, plan = _entries()[0].plan, units = {rifles = "Rifle squad", mg = "Machine gun team", tank = "Tank"},
		people = {orlov = {name = "Sgt. Orlov", side = "west"}, hale = {name = "Capt. Hale", side = "west"}}}
	screens.begin_scenario(play)
	screens.show({m = "loading", part = "placing"})
	said.clear()
	screens.show({m = "ready"})
	_check("the curtain stays until the briefing has come in", screens._curtain != null or screens.look.calm)
	await _wait(0.5)
	_check("and then goes", screens._curtain == null and screens._briefing != null)
	await _shot("11h-briefing")
	var seen: Array = screens._briefing.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check("the briefing waits for the player", said.is_empty() and _waits() == "")
	# Captain Hale says the first two lines. The second one has the name and, where there is room for figures, the face as well.
	var faces: int = screens._briefing._rows.filter(func(r: Control) -> bool: return r.get_children().any(func(c: Node) -> bool: return c.get_script() == screens._briefing.portrait_script)).size()
	_check("every line shows who says it", seen.count("Capt. Hale") == 2 and faces == (3 if screens.look.big < 1.25 else 0))
	_check("it says what they lead", "%s, Machine gun team, Bridge guard" % words["briefing.several"].format({count = 3, name = "Rifle squad"}) in seen)
	screens._play.data.level = "easy"
	_check("and on easy what is only there then", screens._troops().ends_with(", Tank"))
	screens._play.data.level = "normal"
	_check("and their goals, but none that comes later", "Take the bridge" in seen and not "Take the ridge" in seen and not "Bring them home" in seen)
	await _key(KEY_P)
	await _key(KEY_DOWN)
	_check("other keys do nothing", said.is_empty())
	await _key(KEY_ENTER)
	_check("Enter begins the battle, once", said == [{m = "begin"}] and screens._briefing == null)
	screens.tick(0.5)
	screens.show({m = "goal", goal = "take", state = "open"})
	screens.tick(0.6)
	_check("a goal from the briefing isn't told once more", screens._talk._goals.has("take") and screens._talk._news.is_empty() and screens._talk._told == null)
	screens.show({m = "goal", goal = "ridge", state = "open"})
	_check("another one is", screens._talk._news.size() == 1)
	screens.end_scenario()
	screens.show({m = "left", then = "again"})
	said.clear()
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	_check("who starts over doesn't read it again", said == [{m = "begin"}] and screens._briefing == null)
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	await _wait(0.1)
	said.clear()
	await _key(KEY_ESCAPE)
	_check("Escape leads back to the page", said == [{m = "leave", then = "page"}])
	for i in 12:
		data.briefing.append({say = "A long story that somebody wrote because they had so much to say about this bridge, and it goes on and on. ".repeat(5), who = "hale"})
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	await _wait(0.1)
	await _key(KEY_DOWN)
	_check("a long one can be scrolled with the keys", screens._briefing._scroll.scroll_vertical > 0 and get_viewport().get_visible_rect().encloses(screens._briefing._go.get_global_rect()))
	await _shot("11i-briefing-long")
	play.alone = false
	said.clear()
	screens.begin_scenario(play)
	screens.show({m = "ready"})
	_check("with others nobody is kept waiting", said == [{m = "begin"}])
	screens.end_scenario()


# All ways lead back to the lobby, for the host and for those who joined.
# A battle that the host changed in Gods Eye View.
func _end_from_above() -> void:
	screens.show({m = "end", t = 1102, result = "won", ending = "won", seconds = 1102, goals = {take = "done", hold = "done"}, losses = {west = {men = 11}, east = {men = 34}},
		above = ["3:12  Rifle squad placed (2 times)", "5:40  Tank placed", "5:52  Tank: attack here", "9:05  Told everyone: The bridge must hold until dawn"], keep = true})
	await _wait(0.8)
	await _shot("10b-end-from-above")
	said.clear()
	screens._ending._keep.grab_focus()          # with large text it lies further down
	await _wait(0.2)
	await _click(screens._ending._keep.get_global_rect().get_center())
	_check("it can be kept, once", said == [{m = "keep_work"}] and screens._ending._keep.disabled)
	screens.show({m = "kept", good = true, text = "Kept as \"The Last Truck, with changes\". It's under Scenarios, with your own."})
	await _shot("10c-kept")
	_check("and says where it is", not screens._ending._keep.visible and screens._ending._buttons[0].has_focus())


func _end_with_others(data: Dictionary) -> void:
	for host in [true, false]:
		screens.begin_scenario({data = data, people = {}, seat = "first", alone = false, host = host})
		var played := [["west", "The hammer", "Mira", false], ["west", "The line", "Oskar", true], ["east", "The long arm", "Tariq", false], ["east", "Colonel Voss, who has the hill and the road", "a name that is really very long", false]]
		screens.show({m = "end", t = 412, result = "lost", ending = "lost", why = "They hold the bridge.", seconds = 412, goals = {take = "failed"}, results = {} if host else {west = "lost", east = "won"},
			played = [] if host else played.map(func(p: Array) -> Dictionary: return {side = p[0], side_name = p[0].capitalize(), role = p[1], who = p[2], me = p[3]})})
		await _wait(0.7)
		await _shot("11f-end-host" if host else "11g-end-guest")
		said.clear()
		await _key(KEY_ENTER)
		_check("who played stands there", _reads(words["end.played"]) == (not host))
		_check("one button, back to the lobby (host: %s)" % host, screens._ending._buttons.size() == 1 and said == [{m = "leave", then = "page"}])
		if host:
			screens.show({m = "end", t = 412, result = "won", ending = "won", seconds = 412, goals = {take = "done"}, next = "The Mill"})
			await _wait(0.7)
			await _shot("11f-end-host-next")
			said.clear()
			await _key(KEY_ENTER)
			_check("the host is offered the one that the scenario names, with everybody", _reads("The Mill") and screens._ending._buttons.size() == 2 and said == [{m = "leave", then = "next"}])
		screens.end_scenario()


# Somebody who leads only from above, on no side: picked on the page, and a closing screen that is neither won nor lost.
func _role_from_above() -> void:
	var list := _entries()
	list[1].alone_as = [{seat = "first", name = "Commander"}, {seat = "god", name = "Game master"}]
	screens.show_page(list)
	await _wait(0.1)
	screens._page.choose(1)
	await _wait(0.1)
	var chip: Button = screens._page.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.get_meta("id", "") == "alone_as")[0]
	_check("the page says as whom one plays", "COMMANDER" in chip.text)
	chip.pressed.emit()
	await _shot("20-page-as-whom")
	_check("and another can be picked: %s" % chip.text, "GAME MASTER" in chip.text)
	said.clear()
	screens._page.play.emit(list[1].pack, list[1].scenario)
	_check("then the battle begins as them", said.size() == 1 and said[0].get("seat") == "god")
	screens.close_page()
	var data := {title = "The Crossing", sides = {west = {led_by = "players", name = "The Watch"}, east = {led_by = "players"}}, seats = {first = {side = "west", name = "One"}, god = {side = "", name = "Game master", gods_eye = "yes"}},
		goals = {take = {side = "west", text = "Take the bridge"}, keep = {side = "east", text = "Keep the bridge"}}}
	for x in [[{west = "won", east = "lost"}, "The Watch"], [{}, screens.look.say("end.players_won")]]:
		screens.begin_scenario({data = data, people = {}, seat = "god", alone = true})
		screens.show({m = "end", t = 412, result = "won", ending = "won", seconds = 412, goals = {take = "done", keep = "failed"}, results = x[0]})
		await _wait(2.6)
		_check("from above it is only over", screens._ending.ending.result == "over" and _reads(words["end.over_for_all"]) and x[1] in screens._ending.ending.why)
		await _shot("20-end-only-from-above-%d" % x[0].size())
		screens.end_scenario()
	for seat in ["god", "first"]:
		screens.begin_scenario({data = data, people = {}, seat = seat, alone = true})
		screens.show({m = "sign", who = "ben", name = "Ben", on = true, to = "east"})
		_check("what the players earn is theirs, as %s" % seat, ["everyone", "west", "first", "god", ""].filter(screens.is_mine) == (["god"] if seat == "god" else ["everyone", "west", "first"]))
		_check("the first side of the players looks like one's own, as %s" % seat, screens._colour("west") == screens.look.OURS and screens._colour("east") != screens.look.OURS)
		_check("signs of the other side, as %s" % seat, screens._signs._signs.is_empty() == (seat == "first"))
		await _story_from_above(seat)
		screens.end_scenario()


# What is said to a role from above isn't said to "the players", and many calls fit in the window while it just watches.
func _story_from_above(seat: String) -> void:
	var talk: Node = screens._talk
	var made_for_it := seat == "god"
	screens.show({m = "counter", counter = "left", state = "open", text = "Until the fog lifts", have = 95, unit = "seconds"})
	screens.cover_goals(true)
	screens.show({m = "card", text = "You decide", sub = "How hard it gets", to = seat, seconds = 5.0})
	await _wait(0.1)
	_check("a title for this role alone is said as it is, as %s" % seat, (screens.look.say("eye.card", {text = "You decide"}) in _words_in(talk._notice)) != made_for_it)
	screens.cover_goals(false)
	await _wait(0.1)
	_check("the numbers stand where they always do, as %s" % seat, talk._goals_box.visible and talk._goals_box.offset_top == talk.GOALS_TOP)
	if made_for_it:
		for i in 6:
			screens.show({m = "call", call = "more%d" % i, state = "ready", text = "Get the wounded up, new ammunition"})
		await _wait(0.3)
		_check("with many calls the last one is still in the window", talk._goals_box.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y)
		await _shot("20-role-from-above")


func _words_in(box: Node) -> Array:
	return box.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text) if box != null else []


# A battle that the maker started from the editor: a bar with the way back, also at the end.
func _tried_from_the_editor(data: Dictionary) -> void:
	screens.begin_scenario({data = data, people = {}, seat = "first", testing = true})
	screens.tick(1.0)
	screens.show({m = "line", t = 60, talk = "x", line = 1, who = "voice", say = "You have ten minutes to leave our bridge.", by = "radio", seconds = 4.0})
	screens.tick(75.0)
	await _wait(0.1)
	screens.show({m = "goal", t = 75, goal = "take", state = "open"})
	screens.tick(75.1)
	await _wait(0.4)
	await _shot("11h-trying-it")
	_check("a new goal isn't hidden behind the bar", is_instance_valid(screens._talk._told) and not screens._talk._told.get_global_rect().intersects(screens._testing._pane.get_global_rect()))
	var buttons: Array = screens._testing._buttons
	said.clear()
	await _click(buttons[0].get_global_rect().get_center())
	_check("while trying it, it can be started again", said == [{m = "again"}] and buttons.all(func(b: Button) -> bool: return b.disabled))
	screens.end_scenario()
	screens.begin_scenario({data = data, people = {}, seat = "first", testing = true})
	await _wait(0.2)
	said.clear()
	await _click(screens._testing._buttons[1].get_global_rect().get_center())
	_check("and left for the editor", said == [{m = "leave", then = "editor"}])
	screens.pause(true)
	screens._pause.leave.emit()
	_check("from the pause, too", said.size() == 2 and said[1] == said[0])
	screens.pause(false)
	screens.show({m = "end", t = 192, result = "won", ending = "won", seconds = 192, goals = {take = "done"}})
	await _wait(0.7)
	await _shot("11i-end-of-a-try")
	_check("the closing screen takes the bar's place", screens._testing == null and screens._ending._buttons.size() == 2)
	said.clear()
	await _key(KEY_ENTER)
	_check("its first button leads to the editor", said == [{m = "leave", then = "editor"}])
	screens.end_scenario()


func _waits() -> String:
	if screens._curtain != null:
		return screens._curtain.get_meta("words").text
	return screens._wait.find_children("*", "Label", true, false)[0].text if screens._wait != null else ""


func _from_others() -> void:
	_backdrop("page")
	var ours := _entries().slice(0, 4)
	var one := {pack = "user://received/1/ford", scenario = "ford", group = words["page.received"], title = "The Ford", minutes = 12, players = [1, 3], about = "Three platoons, one shallow river. Whoever crosses first has the village.",
		plan = {id = "ford", side = "west", places = {river = {path = [[-300, -40], [-60, 10], [120, -30], [320, 40]]}, village = {at = [60, -150], radius = 60}}, goals = ["village"], groups = {}}, received = {keep = false, days = 23}}
	var two := {pack = "user://received/2/hill", scenario = "hill", group = words["page.received"], title = "Hill 60", about = "Hold.", plan = {id = "hill"}, received = {keep = false, days = 1}}
	screens.show_page(ours + [one, two])
	_check("our own scenarios can't be deleted here", _button("received.delete") == null)
	screens._page.choose(4)
	await _shot("15-from-another-player")
	said.clear()
	await _press("received.keep")
	_check("Keep is passed on", said == [{m = "keep", pack = one.pack, on = true}])
	one.received = {keep = true, days = 23}
	# A new one came in the meantime, above it in the list.
	screens.show_page(ours + [two, one])
	await _shot("16-kept")
	_check("it stays chosen, and shows that it is kept", screens._page._chosen == 5 and _shows(words["received.kept"]))
	said.clear()
	await _press("received.delete")
	await _shot("17-delete-asked")
	_check("Delete asks first", said.is_empty() and _shows(words["received.sure"]))
	await _press("received.no")
	_check("No changes nothing", said.is_empty() and _shows(words["received.kept"]))
	await _press("received.delete")
	await _press("received.yes")
	_check("Yes deletes it", said == [{m = "delete", pack = one.pack}])
	screens.show_page(ours + [two])
	await _wait(0.1)
	_check("then its neighbour is chosen", screens._page._chosen == 4 and _shows(words["received.goes_soon"]))
	screens.close_page()


# Adding a scenario from a file, and what the page shows of it afterwards.
func _adding() -> void:
	_backdrop("page")
	var ours := _entries().slice(0, 4)
	screens.show_page(ours)
	said.clear()
	await _press("page.add")
	_check("the button asks for the sheet", said == [{m = "add_ask"}])
	screens.show_add(["C:/mods/ford-0.1.zip"])
	await _shot("18-add")
	_check("what lies in the mods folder is offered first", _add_button("add.take_waiting").has_focus())
	said.clear()
	await _key(KEY_ENTER)
	_check("and looked at with one key", said == [{m = "add_look", paths = ["C:/mods/ford-0.1.zip"]}])
	var pack := {id = "ford", name = "The Ford", author = "Ann", version = "1.1", titles = ["The Ford", "The Way Back"], problems = [], newer_box = "", lacks = ["winter"], change = "newer",
		had = {version = "1.0", author = "Ann", place = "added"}, news = [{version = "1.1", text = "A second mission, and more time for the first one."}]}
	screens.show_add([], {}, true)
	await _shot("18b-add-looking")
	_check("a big one can be stopped with one key", _add_button("add.stop").has_focus() and _add_button("add.choose") == null)
	await _key(KEY_ENTER)
	_check("and then the sheet is gone", not screens.add_is_open() and screens.page_is_open())
	screens.show_add([], {}, true)
	screens.show_add([], {packs = [pack], wrong = []})
	await _shot("19-add-update")
	said.clear()
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	_check("Enter updates, and only once", said == [{m = "add", chosen = [[0, false]]}])
	pack.merge({change = "other", had = {version = "2.0", author = "Bob", place = "added"}, news = [], lacks = [], newer_box = "0.9", problems = ["x"]}, true)
	screens.show_add([], {packs = [pack], wrong = []})
	await _shot("20-add-another-maker")
	said.clear()
	await _key(KEY_ENTER)
	_check("of two makers both are kept", said == [{m = "add", chosen = [[0, true]]}])
	pack.merge({change = "older", had = {version = "2.0", author = "Ann", place = "added"}, newer_box = "", problems = []}, true)
	screens.show_add([], {packs = [pack], wrong = []})
	_check("an older one isn't the usual answer", _add_button("add.older") != null and _add_button("add.keep") != null)
	screens.show_add([], {packs = [pack.merged({change = "same"}, true)], wrong = []})
	await _shot("20b-add-already")
	_check("nobody is asked to add what is there already", screens._add._all.get_child(0).text == words["add.already"])
	screens.show_add([], {packs = [], wrong = [{file = "scenario-box-0.1.0.zip", why = "the_box", with = {}}]})
	await _shot("20c-add-the-box")
	pack.had.place = "mods"
	screens.show_add([], {packs = [pack], wrong = []})
	_check("and can't take the place of one in the mods folder", _add_button("add.older") == null)
	var many := range(9).map(func(i: int) -> Dictionary: return pack.merged({name = "Mission %d [b]x[/b] " % i + "long ".repeat(30), author = "A\u202enn" + "n".repeat(80), change = ["new", "same", "older"][i % 3]}, true))
	screens.show_add([], {packs = many, wrong = range(6).map(func(i: int) -> Dictionary: return {file = "holiday%d.zip" % i, why = "code", with = {file = "main.gd"}})})
	await _shot("21-add-many")
	_check("its buttons stay on the screen", screens._add._main.get_global_rect().end.y < get_viewport().get_visible_rect().size.y)
	said.clear()
	await _key(KEY_ENTER)
	_check("of several the new ones are added", said == [{m = "add", chosen = [[0, false], [3, false], [6, false]]}])
	screens.show_add([], {packs = [], wrong = [{file = "winter.zip", why = "a_mod", with = {}}]})
	await _shot("22-add-nothing")
	for why in ["unreadable", "no_zip", "other_archive", "damaged", "locked", "links", "names", "method", "too_large", "too_many", "twice", "a_mod", "the_box", "zip_in_zip", "no_scenario", "code", "file_name", "file_large", "no_id", "ours", "disk"]:
		_check("there are words for \"%s\"" % why, words.has("add.why." + why))
	await _key(KEY_ESCAPE)
	_check("Esc closes the sheet and not the page", screens._add == null and screens.page_is_open())
	var one := {pack = "user://scenario_box/added/ford", scenario = "ford", group = "The Ford", title = "The Ford", minutes = 12, players = [1, 3], about = "Three platoons, one shallow river.", plan = {id = "ford"},
		version = "1.1", by = "Ann", page = 57, added = {before = "1.0"}}
	screens.show_page(ours + [one])
	screens.choose(one.pack, "ford")
	screens.tell_page({text = "\"The Ford\" is version 1.1 now."})
	await _shot("23-added")
	_check("the foot stays in the window", _button("page.back").get_global_rect().end.y <= get_viewport().get_visible_rect().size.y)
	said.clear()
	await _wait(0.1)
	for b in screens._page.find_children("*", "Button", true, false):
		if b.text == words["added.back"].format({version = "1.0"}).to_upper():
			b.pressed.emit()
	_check("going back is passed on", said == [{m = "go_back", pack = one.pack}])
	said.clear()
	await _press("added.remove")
	await _shot("24-remove-asked")
	_check("removing asks first", said.is_empty() and _shows(words["added.sure"]))
	await _press("added.yes")
	_check("then it is passed on", said == [{m = "remove_pack", pack = one.pack}])
	screens.close_page()


func _add_button(key: String) -> Button:
	for b in screens._add.find_children("*", "Button", true, false):
		if b.get_meta("id", "") == key:
			return b
	return null


func _button(key: String, page: Node = null) -> Button:
	for b in (page if page != null else screens._page).find_children("*", "Button", true, false):
		if b.text == words[key].to_upper():
			return b
	return null


func _press(key: String) -> void:
	await _wait(0.1)
	await _click(_button(key).get_global_rect().get_center())
	await _wait(0.1)


func _left_in_the_middle() -> void:
	_backdrop("page")
	screens.show({m = "left", then = "menu"})
	_check("leaving says nothing when all is well", screens._sheet == null)
	screens.show_page(_entries())
	screens.show({m = "left", then = "page", warning = "Your saved war isn't what it was before this scenario. A copy is in C:/Users/Somebody/AppData/Roaming/Godot/app_userdata/Defilade/scenario_box/war."})
	await _shot("11d-left-with-warning")
	said.clear()
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	_check("the keys reach only the sheet", said == [{m = "put_back"}])
	screens.show({m = "war_back", good = true, text = "Your saved war is back as it was before the scenario."})
	await _shot("11e-left-war-back")
	said.clear()
	await _key(KEY_ESCAPE)
	_check("Escape closes the sheet, not the page", said.is_empty() and screens._sheet == null and screens.page_is_open())
	await _key(KEY_ENTER)
	_check("then the page has the keys again", said.size() == 1 and said[0].m == "start")
	screens.close_page()


## Names above people. A few pillars stand in for them, on a plain field.
# The sheet with the player's settings, by keyboard only, and a question answered without the mouse.
func _options() -> void:
	_backdrop("page")
	var settings: RefCounted = screens.settings
	screens.show_page(_entries())
	screens.choose("night", "one")
	await _wait(0.1)
	said.clear()
	await _press("page.options")
	await _shot("20-options")
	var sheet = screens._options
	_check("the page has a button for the options", sheet != null and sheet._row_with_focus() == 0)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check("the arrows change a value and stop at the last", settings.value("text_size") == 150 and screens.look.px(20) == 30 and sheet._row_with_focus() == 0)
	await _key(KEY_DOWN)
	await _key(KEY_RIGHT)
	_check("strong contrast", settings.value("contrast") and screens.look.INK == Color.WHITE)
	await _shot("21-options-large")
	_check("the sheet stays in the window", Rect2(Vector2.ZERO, screens.get_viewport().get_visible_rect().size).encloses(sheet._middle.get_child(0).get_global_rect()))
	for i in 5:
		await _key(KEY_DOWN)
	await _wait(0.1)
	_check("a row further down comes into view", sheet._row_with_focus() == 6 and sheet._middle.get_child(0).get_global_rect().encloses(sheet._rows[6][0].get_global_rect()) and sheet._rows[6][0].get_global_rect().end.y < sheet._close.get_global_rect().position.y)
	await _shot("21b-options-down")
	for i in 4:
		await _key(KEY_UP)
	await _key(KEY_RIGHT)
	_check("enemies by shape", settings.value("side_shapes") and screens.look.shapes)
	await _key(KEY_DOWN)
	await _key(KEY_RIGHT)
	_check("less motion", settings.value("calm") and screens.look.calm)
	await _key(KEY_ESCAPE)
	await _wait(0.1)
	_check("Escape leads back to the page, where the same one is chosen", screens._options == null and screens.page_is_open() and screens._page._chosen == 4 and said.is_empty())
	await _shot("22-page-large")
	await _another_language()
	await _seats_named_by_a_key()
	screens.close_page()
	_backdrop("battle")
	screens.begin_scenario({data = {title = "The Crossing", seats = {first = {side = "west"}}, goals = {take = {text = "Take the bridge"}}}, seat = "first", alone = true, people = {hale = {name = "Capt. Hale", side = "west"}}})
	screens.show({m = "goal", t = 6, goal = "take", state = "open"})
	screens.tick(10.0)
	screens.show({m = "line", t = 10, talk = "taken", line = 2, who = "hale", say = "Good. Watch the ridge, they will want it back. I can send you the mortars or the trucks. Not both.", by = "radio", seconds = 7.0})
	screens.tick(10.1)
	_check("without motion the whole line is there at once", screens._talk._line_words.visible_ratio == 1.0 and screens._talk._line.modulate.a == 1.0)
	said.clear()
	await _key(KEY_F6)
	_check("F6 skips a line", said == [{m = "skip", talk = "taken", line = 2, seat = "first"}])
	screens.show({m = "ask", t = 10, ask = 3, talk = "taken", text = "What do you ask Hale for?", choices = ["The mortars. We hold the bridge.", "The trucks. We get the wounded out."], until = 40.0, default = 2, seats = ["first"]})
	said.clear()
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check("before F6 the keys belong to the battle", said.is_empty() and screens._talk._on == -1)
	await _key(KEY_F6)
	await _key(KEY_DOWN)
	await _shot("23-question-by-key")
	await _key(KEY_ENTER)
	_check("F6, Down and Enter answer a question", said == [{m = "answer", ask = 3, choice = 2, seat = "first"}])
	await _key(KEY_ENTER)
	_check("and only once", said.size() == 1)
	screens.show({m = "answered", ask = 3, choice = 2, by = "first"})
	screens.pause(true)
	await _wait(0.1)
	said.clear()
	await _shot("24-pause-large")
	await _key(KEY_F6)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_check("the bar above the pause menu works by keyboard, too", screens._options != null)
	settings.put("text_size", 100)
	settings.put("contrast", false)
	settings.put("calm", false)
	settings.put("side_shapes", false)
	await _key(KEY_ESCAPE)
	await _wait(0.1)
	_check("back in the pause, with usual text", screens._pause != null and screens._options == null and screens.look.px(20) == 20 and screens.look.INK != Color.WHITE)
	screens.pause(false)
	screens.end_scenario()
	DirAccess.remove_absolute(settings.file)


# Somebody has put a translation into their folder. What main.gd does with the choice is done here by hand.
func _another_language() -> void:
	var language: RefCounted = _script("format/language.gd").new()
	language.own = "user://screens_translations"
	DirAccess.make_dir_recursive_absolute(language.own.path_join("box"))
	var file: String = language.own.path_join("box/xx.json")
	FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify({"language.name": "Xish", "page.title": "Xenarios", "options.close": "Xone", "why.leave_first": "Xeave first."}))
	language.setup(words.duplicate(), "")
	screens.look.words = language.words
	screens.look.language = language
	var use := func(_key_: String) -> void: language.use(language.pick(screens.settings.value("language"), "en"))
	screens.settings.changed.connect(use)
	screens.heard.by_radio = true
	screens.show_options()
	await _wait(0.1)
	_check("with Radio, how loud it is stands on the radio and not here", _reads(words["options.loudness.by_radio"]) and not _reads(words["options.voices.about"]))
	await _shot("22c-options-by-radio")
	await _key(KEY_ESCAPE)
	screens.heard.by_radio = false
	screens.show_options()
	await _wait(0.1)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check("another language, also on the sheet itself", screens.settings.value("language") == "xx" and screens._options._close.text == "XONE")
	await _shot("22b-options-language")
	_check("nor with one row more", Rect2(Vector2.ZERO, screens.get_viewport().get_visible_rect().size).encloses(screens._options._middle.get_child(0).get_global_rect()))
	await _key(KEY_ESCAPE)
	await _wait(0.1)
	_check("and on the page behind it", _shows("Xenarios"))
	screens.show({m = "problem", pack = "box_examples", scenario = "stand", text = "Leave the lobby or match first."})
	await _wait(0.1)
	_check("and what other parts say", _shows("Xeave first."))
	screens.settings.put("language", "auto")
	screens.settings.changed.disconnect(use)
	screens.look.words = words
	screens.look.language = null
	DirAccess.remove_absolute(file)


# "Left bank has left the battle": the sentence is ours, the names are texts of the mission. Both in the player's language.
func _seats_named_by_a_key() -> void:
	var language: RefCounted = _script("format/language.gd").new()
	language.setup(JSON.parse_string(FileAccess.get_file_as_string(box.path_join("text/en.json"))), box.path_join("text"))
	screens.look.language = language
	var texts := {"en": {"@mill.left": "Left bank", "@mill.right": "Right bank"}, "de": {"@mill.left": "Linkes Ufer", "@mill.right": "Rechtes Ufer"}}
	var should := {"en": [["Left bank has left the battle", "Their men listen to Right bank now."], ["Left bank has nobody left", "Some of Right bank's men listen to them now."]],
		"de": [["Linkes Ufer hat das Gefecht verlassen", "Ihre Leute hören jetzt auf Rechtes Ufer."], ["Linkes Ufer hat niemanden mehr", "Einige Leute von Rechtes Ufer hören jetzt auf dieses Kommando."]]}
	var names := {"_who": "@mill.left", "_other": "@mill.right"}
	for code in ["en", "de"]:
		language.use(code)
		screens.begin_scenario({pack = "mill", scenario = "mill", data = {title = "The Mill", seats = {first = {side = "west"}}}, seat = "first", alone = false, host = false, people = {}, words = func(text: String) -> String: return texts[code].get(text, text)})
		screens.show({m = "started"})
		for i in 2:
			screens.show({m = "card", text = ["{_who} has left the battle", "{_who} has nobody left"][i], sub = ["Their men listen to {_other} now.", "Some of {_other}'s men listen to them now."][i], names = names, seconds = 5.0})
			await _wait(0.1)
			for line: String in should[code][i]:
				_check("a role named by a key, in %s: %s" % [code, line], _reads(line))
		await _shot("22d-role-left-" + code)
		screens.end_scenario()
	screens.look.language = null


func _signs() -> void:
	backdrop.hide()
	var field := Node3D.new()
	add_child(field)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(600, 600)
	field.add_child(ground)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.4, 0.42, 0.36)
	ground.material_override = paint
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	field.add_child(sun)
	var camera := Camera3D.new()
	field.add_child(camera)
	camera.look_at_from_position(Vector3(0, 26, 34), Vector3(0, 0, -2))
	camera.make_current()
	var spots := {riker = [6.0, 0.0, -6.0], voss = [7.2, 0.0, -7.0], orlov = [-9.0, 0.0, 4.0], far = [-30.0, 0.0, -120.0], behind = [0.0, 0.0, 90.0], hidden = [0.0, 0.0, 8.0]}
	for n in spots:
		var man := MeshInstance3D.new()
		man.mesh = CapsuleMesh.new()
		man.mesh.radius = 0.35
		man.mesh.height = 1.8
		man.position = Vector3(spots[n][0], 0.9, spots[n][2])
		field.add_child(man)
	var people := {riker = {name = "Commander Riker", side = "east"}, voss = {name = "Lt. Voss", side = "east"}, orlov = {name = "Sgt. Orlov", side = "west"},
		far = {name = "Capt. Hale", side = "west"}, behind = {name = "Behind", side = "west"}, hidden = {name = "The spy", side = "east"}}
	screens.begin_scenario({data = {title = "x", seats = {first = {side = "west"}}}, seat = "first", people = people, where = func(what: String, n: String) -> Variant: return spots.get(n) if what == "person" else null})
	for n in ["orlov", "far", "behind"]:
		screens.show({m = "sign", who = n, on = true, to = "west"})
	screens.show({m = "sign", who = "riker", on = true, to = "everyone"})
	screens.show({m = "sign", who = "voss", on = true})
	screens.show({m = "sign", who = "hidden", on = true, to = "east"})
	await _wait(0.8)
	await _shot("18-signs")
	_check("signs of our side, of everyone, and those meant for us", _signs_seen() == ["Capt. Hale", "Commander Riker", "Lt. Voss", "Sgt. Orlov"])
	var boxes: Array = screens._signs._signs.values().filter(func(s: Dictionary) -> bool: return s.sign.visible).map(func(s: Dictionary) -> Rect2: return s.sign.get_global_rect())
	_check("none lies over another", boxes.all(func(a: Rect2) -> bool: return boxes.all(func(b: Rect2) -> bool: return a == b or not a.intersects(b))))
	_check("the names have room", boxes.all(func(r: Rect2) -> bool: return r.size.x > 60))
	var orlov: Control = screens._signs._signs.orlov.sign
	var foot := orlov.position + Vector2(orlov.size.x * 0.5 * orlov.scale.x, orlov.size.y)
	_check("it points at the head", foot.distance_to(camera.unproject_position(Vector3(-9, 2.3, 4))) < 10.0)
	# The game's own signs of units lie above ours, so ours make way.
	var game_marks: Array[Rect2] = [Rect2(foot - Vector2(20, 26), Vector2(40, 28)), Rect2(foot - Vector2(30, 60), Vector2(40, 28)), Rect2(foot - Vector2(20, 500), Vector2(40, 28))]
	screens._signs.marks = func() -> Array: return game_marks
	await _wait(1.0)
	var name_ := orlov.get_global_rect()
	_check("a name makes way for the game's signs", game_marks.all(func(r: Rect2) -> bool: return not r.intersects(name_)))
	_check("but only for those near it", name_.position.y > foot.y - 200.0)
	screens._signs.marks = Callable()
	await _wait(1.0)
	_check("and comes back down", Vector2(orlov.position.x + orlov.size.x * 0.5 * orlov.scale.x, orlov.position.y + orlov.size.y).distance_to(foot) < 3.0)
	screens.show({m = "sign", who = "riker", on = true, to = "west"})
	screens.show({m = "sign", who = "riker", on = false, to = "everyone"})
	spots.erase("voss")
	await _wait(0.1)
	_check("one of two is enough, and nobody there means no sign", _signs_seen() == ["Capt. Hale", "Commander Riker", "Sgt. Orlov"])
	var signs: CanvasLayer = screens._signs
	for i in 250:
		screens.show({"m": "mark", "mark": 1000 + i, "text": "Sign %d" % i, "spot": [0.0, 0.0, 0.0]})
	_check("signs on the map without end: only the newest stay", not signs.has(["mark", 1100]) and signs.has(["mark", 1249]) and signs._signs.has("orlov"))
	for i in 250:
		signs.take(["mark", 1000 + i])
	signs.put(["goal", "x"], "Take the mill", Color.WHITE, Vector3.ZERO)
	signs.put(["goal", "x"], "Hold the mill", Color.WHITE, Vector3.ZERO)
	_check("other words are shown", signs._signs[["goal", "x"]].sign.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "Hold the mill"))
	signs.take(["goal", "x"])
	screens.show({m = "sign", who = "riker", on = false, to = "west"})
	await _wait(0.1)
	_check("a sign goes away", _signs_seen() == ["Capt. Hale", "Sgt. Orlov"])
	await _places(camera)
	await _heard_from_orlov()
	screens.show({m = "end", result = "won", ending = "won", seconds = 5})
	# Against each other: "won" for one side is "lost" for the other.
	var mine: String = screens._side()
	for x in [[{m = "end", result = "won", ending = "won", results = {mine: "lost", "other": "won"}}, ["lost", false]], [{m = "end", result = "lost", ending = "won", results = {mine: "won", "other": "lost"}}, ["won", true]],
			[{m = "end", result = "won", ending = "price", results = {mine: "lost", "other": "won"}}, ["price", false]], [{m = "end", result = "lost", ending = "lost", results = {mine: "lost", "other": "lost"}}, ["lost", false]]]:
		_check("the end for this side: %s" % str(x[1]), screens.how_it_ended(x[0]) == x[1])
	await _wait(0.1)
	_check("at the end all go", screens._signs == null)
	# Somebody without a side.
	var seat: String = screens._play.seat
	screens._play.data.seats["above"] = {"name": "The storm"}
	screens._play.seat = "above"
	screens._play.alone = false
	screens.show({m = "end", result = "won", ending = "won", results = {mine: "won"}, seconds = 5, goals = {}, helped = true, helped_by = ["Mira", "Ben"]})
	_check("nothing is won or lost for somebody without a side", screens._ending.ending.result == "over" and screens._ending.ending.why == screens.look.say("end.players_won"))
	_check("and who changed the battle", screens._ending.ending.together and _reads(screens.look.say("end.helped_by", {names = "Mira, Ben"})))
	await _wait(screens._ending.last_look + 1.0)
	await _shot("19-no-side")
	screens.show({m = "end", result = "lost", ending = "lost", results = {mine: "lost"}, seconds = 5, goals = {}})
	_check("they hear who has lost, too", screens._ending.ending.why == screens.look.say("end.players_lost"))
	# Where people play against each other: the side as the maker calls it, everybody's goals, and themselves apart from both.
	var data: Dictionary = screens._play.data
	var before := {"sides": data.get("sides"), "goals": data.get("goals")}
	data.sides = {mine: {"led_by": "players", "name": "The Watch"}, "other": {"led_by": "players"}}
	data.goals = {"take": {"side": mine, "text": "Take the bridge"}, "keep": {"side": "other", "text": "Keep the bridge"}, "secret": {"side": "other", "text": "A secret"}}
	screens.show({m = "end", result = "won", ending = "won", results = {mine: "won", "other": "lost"}, seconds = 5, goals = {"take": "done", "keep": "failed"},
		played = [{"who": "Mira", "me": false, "side": mine, "side_name": "The Watch", "role": "Squad"}, {"who": "Ben", "me": false, "side": "other", "side_name": "Other", "role": "Squad"}, {"who": "Tariq", "me": true, "side": "", "side_name": "", "role": "The storm"}]})
	_check("they read the side's own name", screens._ending.ending.why == screens.look.say("end.side_won", {side = "The Watch"}))
	_check("and the goals of all sides, but no secret ones", screens._ending.ending.goals.map(func(g: Dictionary) -> String: return g.text) == ["Take the bridge", "Keep the bridge"])
	_check("and stand apart in the list", _reads(screens.look.say("end.from_above")))
	await _wait(screens._ending.last_look + 1.0)
	await _shot("19-no-side-of-two")
	for key in before:
		if before[key] == null:
			data.erase(key)
		else:
			data[key] = before[key]
	screens._play.seat = seat
	screens._play.alone = true
	screens._play.data.seats.erase("above")
	screens.show({m = "end", result = "lost", ending = "lost", results = {mine: "lost", "other": "lost"}, seconds = 5, goals = {}})
	await _shot("19-nobody-wins")
	screens.end_scenario()
	field.queue_free()
	backdrop.show()


# The battlefield as somebody in it hears it: marks around them for the sounds with a kind.
func _heard_from_orlov() -> void:
	var hearing: CanvasLayer = screens.hearing
	_check("without the mission's wish nobody's ears count", not hearing.is_wanted() and not screens.around.ear.is_valid())
	hearing.kinds = JSON.parse_string(FileAccess.get_file_as_string(box.path_join("format/words.json"))).sound_kinds.of
	hearing.who = "orlov"
	screens.use_ears()
	_check("with it the sounds are heard from there", screens.around.ear.is_valid() and screens.around.ear.call().at == Vector3(-9, 0, 4))
	screens.tick(100.0)
	for x in [["shot", 60, -10, 600], ["steps", -8, 15, 30], ["voice", -24, -10, 60], ["breaking", -9, -18, 120], ["creature", -30, 8, 80], ["engine", 40, 60, 200]]:
		hearing.add({"n": 0, "sound": x[0], "starts": 100.0, "loudness": 100, "spot": [x[1], 0, x[2]]}, {"kind": x[0], "reach": x[3]}, 20.0)
	await _wait(0.1)
	_check("a mark for each", hearing._page.marks.size() == 6)
	_check("around the one who hears", hearing._page.middle.distance_to(get_viewport().get_camera_3d().unproject_position(Vector3(-9, 1, 4))) < 1.0)
	await _shot("18d-marks")
	screens.settings.put("hear_from", false)
	await _wait(0.1)
	_check("one switch turns off both", hearing._page.marks.is_empty() and not screens.around.ear.is_valid())
	screens.settings.put("hear_from", true)
	await _wait(0.1)
	_check("and on again", not hearing._page.marks.is_empty() and screens.around.ear.is_valid())
	hearing.who = ""
	screens.use_ears()


# Goals, words on the map and "look here", at the places that the game layer says.
func _places(camera: Camera3D) -> void:
	screens._play.can_look = true
	screens.tick(10.0)
	screens.show({m = "goal", goal = "hold", state = "open", text = "Hold the bridge", have = 10, need = 300, unit = "seconds", spot = [4, 0.5, -22]})
	screens.show({m = "mark", mark = 1, text = "{what} expected", with = {what = "Column"}, ink = "red", spot = [-24, 0, -40]})
	screens.show({m = "look", text = "They come from here", spot = [140, 0, -30]})
	screens.show({m = "look", spot = [2, 0, 300]})
	screens.show({m = "goal", goal = "live", state = "open", text = "Keep Sgt. Orlov alive"})
	await _wait(0.8)
	await _shot("18b-places")
	var there := ["Capt. Hale", "Column expected", "Hold the bridge", words["look.here"], "Sgt. Orlov", "They come from here"]
	there.sort()                 # "Look here" begins with another letter in other languages
	_check("goals, words and places to look at stand on the field", _signs_seen() == there)
	var sign_of := func(id: Array) -> Control: return screens._signs._signs[id].sign
	var hold: Control = sign_of.call(["goal", "hold"])
	var foot: Vector2 = hold.position + Vector2(hold.size.x * 0.5, hold.size.y + hold.stem + hold.TIP) * hold.scale
	_check("a goal stands on its place", foot.distance_to(camera.unproject_position(Vector3(4, 0.5, -22))) < 3.0)
	var window := get_viewport().get_visible_rect()
	var ahead: Control = sign_of.call(["look", 1])
	var back: Control = sign_of.call(["look", 2])
	_check("what isn't in the window waits at its edge and points there", window.encloses(ahead.get_global_rect()) and ahead.points.x > 0.0 and ahead.position.x > window.size.x * 0.5 and not ahead.get_global_rect().intersects(screens._talk._goals_box.get_global_rect())
		and window.encloses(back.get_global_rect()) and back.points.y > 0.0)
	said.clear()
	await _key(KEY_F5)
	await _key(KEY_F5)
	_check("F5 looks at the newest place, and then at the one before", said == [{m = "look_at", spot = [2.0, 0.0, 300.0]}, {m = "look_at", spot = [140.0, 0.0, -30.0]}])
	# In a skirmish the goals stand at the left, because the game builds at the right there.
	screens.show({m = "look", text = "And from here", spot = [-260, 0, -30]})
	screens._talk.at_left = true
	screens._signs.goals_left = true
	screens._talk.restyle()
	await _wait(0.4)
	await _shot("18b-places-skirmish")
	var goals: Rect2 = screens._talk._goals_box.get_global_rect()
	_check("in a skirmish the goals stand at the left, and no sign on them", goals.end.x < window.size.x * 0.4 and window.encloses(goals)
		and screens._signs._signs.values().all(func(one): return not one.sign.visible or not one.get("leads", false) or not one.sign.get_global_rect().intersects(goals)))
	screens._talk.at_left = false
	screens._signs.goals_left = false
	screens._talk.restyle()
	await _wait(0.3)
	goals = screens._talk._goals_box.get_global_rect()
	screens.make_way(Vector3(goals.position.x - 100.0, goals.get_center().y, 90.0))
	_check("a wheel beside the goals leaves them there", screens._talk._goals_box.visible)
	screens.make_way(Vector3(goals.position.x - 60.0, goals.get_center().y, 90.0))
	_check("one below them has their place", not screens._talk._goals_box.visible)
	screens.make_way(Vector3.ZERO)
	_check("and they are back once it is shut", screens._talk._goals_box.visible and screens._talk._goals_box.get_global_rect() == goals)
	screens.tick(10.0 + 21.0 * screens.look.pace)
	screens.show({m = "goal", goal = "hold", state = "done", text = "Hold the bridge"})
	screens.show({m = "mark", mark = 1, text = "{what} expected", with = {what = "Column"}, ink = "red", spot = [-24, 0, -40]})
	await _wait(0.1)
	_check("a done goal and an old place go, words on the map stay", _signs_seen() == ["Capt. Hale", "Column expected", "Sgt. Orlov"])
	screens.show({m = "mark", mark = 1, text = "Column is here", ink = "red", spot = [-24, 0, -40]})
	await _wait(0.1)
	_check("new words take the place of the old ones", _signs_seen() == ["Capt. Hale", "Column is here", "Sgt. Orlov"])
	said.clear()
	await _key(KEY_F5)
	_check("then F5 belongs to the game again", said.is_empty())
	for spot in [[1, 2], "x", [NAN, 0, 0]]:
		screens.show({m = "look", text = "Nowhere", spot = spot})


func _signs_seen() -> Array:
	var out := []
	for s in screens._signs._signs.values():
		if s.sign.visible:
			out.append(s.sign.get_meta("made_of")[0])
	out.sort()
	return out


## Text and values that a careless or unfriendly scenario might bring.
func _hostile() -> void:
	var tag := "[img]user://x.tres[/img]\u202e\u0007 "
	_backdrop("page")
	_check("tags stay text, invisible characters go", screens.look.plain(tag) == "[img]user://x.tres[/img]")
	var long := "Endless words without mercy ".repeat(60)
	screens.show_page([{pack = "x", scenario = "x", title = long, about = long, group = long, minutes = 99999999, players = [1, 9000], mods = [long, long],
		plan = {id = "x", side = "west", places = {a = {at = ["x", null], radius = "wide"}, b = {at = [1e300, 2]}, c = 5, d = {path = [[1, 2], "no", [3]]}, e = {at = [0, 0], radius = 1e9}}, groups = [1], goals = "none"},
		progress = {won = true, times = 3, best = 1e7, endings = [{title = long, seen = true}, {title = "", seen = false}]}}])
	await _shot("12-hostile-page")
	screens.close_page()
	screens.begin_scenario({data = {title = long, goals = {a = {text = long}}, seats = 3}, people = {}, seat = "y"})
	screens.show({m = "card", text = long, sub = long, seconds = 5})
	screens.show({m = "goal", goal = "a", state = "whatever"})
	screens.show({m = "line", who = "nobody", say = long, by = "?", seconds = 3})
	screens.show({m = "ask", ask = 2, text = long, choices = [long, "", long, long, long, long], until = 9, seats = ["other"]})
	await _wait(1.0)
	await _shot("13-hostile-battle")
	screens.show({m = "end", result = "?", why = long, goals = {a = "done"}})
	await _wait(0.7)
	await _shot("14-hostile-end")
	screens.end_scenario()
	# As much as a closing screen can hold.
	var goals := {}
	var states := {}
	var endings := []
	for i in 9:
		goals["g%d" % i] = {text = "A goal with a rather long name, number %d" % i, optional = true}
		states["g%d" % i] = "done"
		endings.append({title = "An ending with a rather long name, number %d" % i, seen = i % 2 == 0, new = i == 8})
	screens.begin_scenario({data = {title = "Full", goals = goals}, seat = "", people = {}})
	screens.show({m = "end", result = "won", ending = "won", why = "Word ".repeat(80), seconds = 5000, goals = states, warning = "Your saved war isn't what it was before.",
		record = {best = 5000.0, before = 6000.0, new_best = true, endings = endings}, next = "The next mission has a very long name", anew = "A mission further on"})
	await _wait(0.7)
	await _shot("14b-full-end")
	var lowest: Control = screens._ending._buttons[0]
	_check("the buttons stay in the window", lowest.get_global_rect().end.y < get_viewport().get_visible_rect().size.y - 10.0)
	screens.end_scenario()


func _entries() -> Array:
	var bridge := {road = {path = [[-420, 190], [-250, 150], [-120, 40], [40, -20], [210, -40], [430, -170]]}, bridge = {at = [40, -20], radius = 45}, ridge = {at = [250, -210], radius = 70}, farm = {at = [-260, 110], radius = 38}}
	return [
		{pack = "crossing", scenario = "crossing", group = "The Scenario Box", title = "The Crossing", levels = ["easy", "normal", "hard"], levels_say = {hard = "A second bridge is down, and all the trucks have to go round by the old mill behind Harlan"}, minutes = 15, players = [1, 2],
			about = "One platoon, one bridge, one night. A convoy with wounded men has to be across before it gets light, and the other side knows it too.",
			plan = {id = "crossing", side = "west", places = bridge, goals = ["bridge"], groups = {a = {side = "west", at = "farm"}, b = {side = "west", at = "farm"}, c = {side = "west", at = "farm"}, d = {side = "east", at = "bridge"}}}},
		{pack = "box_examples", scenario = "ambush", group = "Examples", title = "Ambush", levels = ["easy", "normal", "hard"], minutes = 5, players = [1], about = "Let the first truck pass. Then don't let anything else through.",
			plan = {id = "ambush", side = "west", places = {road = {path = [[0, 300], [60, 100], [20, -80], [120, -300]]}, wood = {at = [-90, 40], radius = 60}, bend = {at = [55, 90], radius = 40}}, goals = ["bend"], groups = {a = {side = "west", at = "wood"}, b = {side = "west", at = "wood"}}},
			progress = {won = true, level = "hard", times = 4, best = 252.0, endings = [{title = "Nobody got through", seen = true}, {title = "One truck escaped", seen = true}, {title = "?", seen = false}]}},
		{pack = "box_examples", scenario = "stand", group = "Examples", title = "Last stand", levels = ["easy", "normal", "hard"], minutes = 8, players = [1], about = "Twelve men and a trench.", plan = {id = "stand", side = "west", places = {trench = {at = [0, 0], radius = 60}}, goals = ["trench"], groups = {a = {side = "west", at = "trench"}}}, progress = {won = false, times = 1}},
		{pack = "box_examples", scenario = "convoy", group = "Examples", title = "Convoy", minutes = 10, players = [1], about = "Six trucks, one road.", plan = {id = "convoy"}},
		{pack = "night", scenario = "one", group = "From others", title = "Night Bridge", minutes = 20, players = [1, 2], about = "Take the crossing before dawn and hold it.", plan = {id = "night"}, mods = ["Winter Vehicles"], lacks = ["Winter Vehicles"],
			problems = ["It needs the mod \"Winter Vehicles\", which isn't installed or is turned off.", "It was made for a newer Scenario Box. Yours is 0.1, it needs 0.2."]},
	]


# Our texts in another language, put together the way the mod does it.
static func _translated(all: Dictionary, code: String, box_folder: String) -> Dictionary:
	if code == "":
		return all
	var language: RefCounted = load(box_folder.path_join("format/language.gd")).new()
	language.own = "user://no_translations"
	language.setup(all, box_folder.path_join("text"))
	language.use(code)
	# What other parts say is found again by its English words, so those stay.
	for key: String in all:
		if key.begins_with("why.") or key.begins_with("unit."):
			language.words[key] = all[key]
	return language.words


# Every text 40% longer, as other languages are, with letters that English doesn't have.
static func _longer(all: Dictionary) -> Dictionary:
	var out := {}
	for key: String in all:
		var text: String = all[key]
		var more := ""
		while more.length() < text.length() * 0.4:
			more += "ßäöéü "[more.length() % 6]
		# What other parts say is found again by its English words, so those stay.
		if key.begins_with("why.") or key.begins_with("unit."):
			out[key] = text
			continue
		out[key] = text + " " + more.strip_edges() if text.length() > 1 else text
	return out


func _script(file: String) -> GDScript:
	# Compiled from text, as DefiladeSE does it.
	var made := GDScript.new()
	made.source_code = FileAccess.get_file_as_string(box.path_join(file))
	return made if made.reload() == OK else null


func _backdrop(which: String) -> void:
	if which == "page" and not options.has(which):
		which = "menu"
	if options.has(which):
		backdrop.texture = ImageTexture.create_from_image(Image.load_from_file(options[which]))
	else:
		var plain := GradientTexture2D.new()
		plain.gradient = Gradient.new()
		plain.gradient.colors = [Color(0.2, 0.2, 0.16), Color(0.08, 0.08, 0.07)] if which == "menu" else [Color(0.85, 0.86, 0.88), Color(0.62, 0.64, 0.67)]
		plain.fill_to = Vector2(1, 1)
		backdrop.texture = plain


func _shows(text: String) -> bool:
	return screens._page.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == text)


# Anywhere on our screens, also on a button, whose letters are all big.
func _reads(text: String) -> bool:
	return (screens.find_children("*", "Label", true, false) + screens.find_children("*", "Button", true, false)).any(func(l: Control) -> bool: return l.text in [text, text.to_upper()] and l.is_visible_in_tree())


# Whether every button that can be seen lies inside of the window.
# What lies in a list that scrolls may be above or below what can be seen of it. Then the list has to be in the window, and the button not too wide.
func _in_window(what: Node) -> bool:
	var window := get_viewport().get_visible_rect()
	return what.find_children("*", "Button", true, false).all(func(b: Control) -> bool:
		if not b.is_visible_in_tree():
			return true
		var place := b.get_global_rect().grow(-1.0)
		var over := b.get_parent()
		while over != what and not over is ScrollContainer:
			over = over.get_parent()
		if over is ScrollContainer:
			var list: Rect2 = over.get_global_rect().grow(-1.0)
			return window.encloses(list) and place.position.x >= window.position.x and place.end.x <= window.end.x
		return window.encloses(place))


func _first_choice() -> Vector2:
	for node in screens._talk._ask.find_children("*", "Button", true, false):
		return node.get_global_rect().get_center()
	return Vector2.ZERO


func _key(code: Key, letter := 0, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = letter
		event.ctrl_pressed = ctrl
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.05)


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = get_window().get_final_transform() * at
		event.global_position = event.position
		Input.parse_input_event(event)
		await _wait(0.05)


func _shot(name: String) -> void:
	await _wait(0.25)
	var out := _outside(screens)
	if not out.is_empty():
		_check("%s: nothing sticks out of the window: %s" % [name, ", ".join(out)], false)
	var far := _not_by_key(screens)
	if not far.is_empty():
		_check("%s: the keys reach every button: %s" % [name, ", ".join(far)], false)
	if options.has("shots"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(options.shots.path_join(name + ".png"))


# The buttons and panels that reach past an edge of the window. What lies in something that scrolls may.
static func _outside(all: Node) -> Array:
	var window: Rect2 = all.get_viewport().get_visible_rect().grow(1.0)
	var out := []
	for part in all.find_children("*", "Control", true, false):
		if not part.is_visible_in_tree() or not (part is Button or part is PanelContainer):
			continue
		var above: Node = part.get_parent()
		while above != null and not above is ScrollContainer:
			above = above.get_parent()
		if above == null and not window.encloses(part.get_global_rect()):
			out.append(part.text if part is Button else "a panel %s" % part.get_global_rect())
	return out


# The buttons beside the one with the keys that can be pressed, but that neither Tab nor the arrows lead to from where the keys are.
static func _not_by_key(all: Node) -> Array:
	var now: Control = all.get_viewport().gui_get_focus_owner()
	if now == null:
		return []            # the keys belong to the battle
	# What lies directly on a layer. A sheet that covers the window keeps the keys away from what is below it, and has to.
	var piece := func(part: Node) -> Node:
		while part.get_parent() != null and not part.get_parent() is CanvasLayer:
			part = part.get_parent()
		return part
	var found := {now: true}
	var next := [now]
	while not next.is_empty():
		var at: Control = next.pop_back()
		var ways := [at.find_next_valid_focus(), at.find_prev_valid_focus()]
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			ways.append(at.find_valid_focus_neighbor(side))
		for to in ways:
			if to != null and not found.has(to):
				found[to] = true
				next.append(to)
	var out := []
	for part in all.find_children("*", "BaseButton", true, false):
		if part.is_visible_in_tree() and not part.disabled and part.get_viewport() == now.get_viewport() and piece.call(part) == piece.call(now) and not found.has(part):
			out.append(str(part.get("text")) if str(part.get("text")) != "" else str(part.get_path()))
	return out


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(what: String, good: bool) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	if not good:
		failed += 1
		if options.has("why"):
			print("        ", said)
