extends RefCounted
## What is tried, one part after the other. Each works with the mouse and the keys, and looks into the scenario.

var t: Node

var w: CanvasLayer:
	get: return t.editor.window
var desk: RefCounted:
	get: return w.desk
var edits: RefCounted:
	get: return w.desk.edits


## `part`: only this one, after a map was chosen. So several can run side by side. "first_half", "second_half",
## "with_sounds", "own_missions" and "more_missions" are all of them together, which is what dev/check.py does.
func run(part := "") -> void:
	await _start_and_picker()
	if part == "second_half":
		_put_works()
		await look(0, 0, 1.6)
		await _second_half()
		return
	if part == "own_missions":
		await _own_missions()
		return
	if part == "more_missions":
		await _more_missions()
		return
	if not part in ["", "first_half"]:
		if part != "draw_works":
			_put_works()
			await look(0, 0, 1.6)
		await call("_" + part)
		return
	await _moving_the_view()
	await _draw_works()
	await _choose_and_move()
	await _bend_and_turn()
	await _buildings_and_craters()
	await _copies_and_pieces()
	await _land()
	await _hills()
	await _fords()
	await _lakes()
	await _fields()
	await _rivers()
	await _ready_land()
	await _layers_and_details()
	await _looks()
	await _undo_everything()
	await _problems()
	await _files()
	await _nothing_lost()
	await _kept_safe()
	await _walk()
	await _large()
	await _strangers()
	await _damaged_things()
	await _hostile()
	await _assistant()
	await _letterbox_troubles()
	await _another_map()
	await _another_size()
	await _lakes_by_itself()
	await _roads_and_names()
	await _gaps_and_ready()
	await _aim_by_keys()
	await _panels_by_keys()
	await _names_apart()
	await _houses_of_the_map()
	await _many_houses()
	await _sight()
	await _what_lies_below()
	await _measuring()
	await _as_it_was()
	await _small_map()
	await _trees_and_things()
	await _bridges_and_yards()
	await _pulled_larger()
	await _larger_text()
	if part == "":
		await _second_half()
		await _with_sounds()
		await _own_missions()
		await _more_missions()


## With larger text the whole window is drawn larger. Nothing may stick out of it, and the mouse has to mean the same place.
func _larger_text() -> void:
	desk.choose([])
	var was: float = w.look.larger
	for much in [1.15, 1.5]:
		w.look.larger = much
		w._fit_window()
		await t._wait(0.3)
		var room: Vector2 = w.get_viewport().get_visible_rect().size / much
		ok("at %d%% every button at the top is inside: %s" % [much * 100, w._play.get_global_rect()], w._play.get_global_rect().end.x <= room.x + 0.5 and w._right.get_global_rect().end.x <= room.x + 0.5)
		ok("and the list and the foot, too", w._list.get_global_rect().position.y < room.y - 60.0 and w._foot.get_global_rect().end.y <= room.y + 0.5)
		ok("letters are drawn as sharp as they are large", w.get_viewport().oversampling_override >= much * w.get_viewport().get_stretch_transform().get_scale().y * 0.99)
	var middle: Vector2 = w.view.size * 0.5
	await t.move_to(w.view.get_global_transform_with_canvas() * middle)
	var there: Vector2 = w.view.to_map(middle)
	ok("the mouse means the place it is at: %s" % w._where_text.text, w._where_text.text == "%d, %d" % [roundi(there.x), roundi(there.y)])
	desk.take_layer("country.woods")
	await t._wait(0.2)
	ok("where the land comes from is said within the map", w._land_note.visible and w._middle.get_global_rect().encloses(w._land_note.get_global_rect()))
	await t.shot("81-land-note")
	w.show_start()
	await t._wait(0.2)
	ok("the first page has everything inside", w._empty.find_children("*", "Button", true, false).all(func(b: Button) -> bool: return b.get_global_rect().end.x <= w._root.size.x))
	w._drop_empty()
	w._give_sharpness_back()
	w.look.larger = was
	w._fit_window()


## At 150% every page of the mission side has its buttons and fields in sight, and room for what is said.
# F2, where what was chosen before had a name and nothing here has one.
func _no_name_here() -> void:
	for page in [w._details, w._details.mission_details]:
		var was = page.name_field
		var gone := LineEdit.new()
		page.name_field = gone
		gone.free()
		var before: Control = w.get_viewport().gui_get_focus_owner()
		w._details.focus_name()
		ok("F2 where nothing has a name does nothing", w.get_viewport().gui_get_focus_owner() == before)
		page.name_field = was if is_instance_valid(was) else null


func _without_a_mouse() -> void:
	await escape(3)
	var got := []
	var ask := func() -> void:
		w.ask_people("Which one?", "", [["One", got.append.bind(1)], ["Two", got.append.bind(2)], ["Three", got.append.bind(3)]])
	ask.call()
	await t._wait(0.1)
	await t.key(KEY_ENTER)
	ok("Enter takes the usual answer", got == [1] and w._sheet == null)
	ask.call()
	await t._wait(0.1)
	await t.key(KEY_TAB, false, true)
	var on: Control = w.get_viewport().gui_get_focus_owner()
	ok("Tab stays inside the question", on is Button and on.text == "Two" and w._sheet.is_ancestor_of(on))
	await t.key(KEY_LEFT)
	await t.key(KEY_ENTER)
	ok("the arrows go to the answer beside it", got == [1, 3] and w._sheet == null)
	ok("a button that was left takes no focus any more", w.get_viewport().gui_get_focus_owner() == null)
	w.handbook.open("groups")
	await t._wait(0.2)
	await t.key(KEY_PAGEDOWN)
	ok("Page down reads on in the guide", w.handbook._scroll.scroll_vertical > 0)
	var chapter: int = w.handbook.at
	await t.key(KEY_TAB)
	await t.key(KEY_TAB)
	await t.key(KEY_DOWN)
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("and its chapters open without a mouse", w.handbook.at == 1 and chapter != 1)
	await t.key(KEY_ESCAPE)
	ok("Escape closes it", not w.handbook.is_open())
	w.show_start()
	await t._wait(0.1)
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("on the first page Enter begins a new scenario", w._sheet != null)
	await t.key(KEY_ENTER)
	await t._wait(0.5)
	ok("and leads on to the map", w._picker != null)
	await t.key(KEY_ESCAPE)
	await t._wait(0.3)
	ok("without a map nothing calls it fine", w._no_map.visible and not w._count.text.contains(say("problems.none_map")) and w._play.has_meta("quiet"))
	await t.push(say("next.do_map"))
	await t._wait(0.5)
	await t.key(KEY_ENTER)
	await t._wait(0.4)
	ok("which it takes", w._picker == null and not w._no_map.visible and str(edits.scenario.get("map", {}).get("code", "")) != "")
	ok("Play it stands back while the list has a step to press", w._play.has_meta("quiet"))
	w._find.grab_focus()
	await t.click(w._layer_rows.values()[1].get_global_rect().get_center())
	ok("after a click on the left no key is written into the search", desk.layer == w._layer_rows.keys()[1] and w.get_viewport().gui_get_focus_owner() == null)


## The mod manager and the Scenarios page open a mission in the same moment as the editor, which has no sizes yet then.
func _opened_at_once() -> void:
	print("--- a mission opened together with the editor")
	var one: Dictionary = w.files.in_folders(w.examples).filter(func(o: Dictionary) -> bool: return o.name.contains("last_truck"))[0]
	t.editor.close()
	await t._wait(0.2)
	t.editor.open()
	t.editor.open_file(one.folder, one.name, true)
	await t._wait(0.8)
	var all: Vector2 = w.view.whole().size * w.view.zoom
	ok("its map fills the room there is: %s of %s" % [all.round(), w.view.size], minf(w.view.size.x - all.x, w.view.size.y - all.y) < 60.0 and minf(w.view.size.x - all.x, w.view.size.y - all.y) >= 0.0)
	await t.shot("opened-at-once")


func _pages_fit() -> void:
	var all: Array = w.files.by_campaign(w.files.in_folders(w.examples)).filter(func(o: Dictionary) -> bool: return o.name in ["house_call", "three_minutes_late", "hold_your_fire"])
	ok("missions that stand in for one another share a number: %s" % [all.map(func(o: Dictionary) -> String: return "%d %s" % [o.number, o.name])],
		all.map(func(o: Dictionary) -> int: return o.number) == [4, 4, 6] and all[0].fork and not all[2].fork)
	var one: Dictionary = w.files.in_folders(w.examples).filter(func(o: Dictionary) -> bool: return o.name.contains("last_truck"))[0]
	w.open_file(one.folder, one.name, true)
	await t._wait(0.5)
	var shown: Rect2 = w.view.whole()
	ok("all of the map is in sight when a mission is opened", desk.layer == "groups" and Rect2(Vector2.ZERO, w.view.size).encloses(Rect2(w.view.to_screen(shown.position), w.view.to_screen(shown.end) - w.view.to_screen(shown.position))))
	ok("the people whom the pack brings along are counted", mission.ids("people").size() < w.mission.shared.size() and w._layer_rows.people.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == str(mission.ids("people").size() + w._others_known().size())))
	ok("numbers are whole on the left: %s" % mission.about("values.drivers_wait"), desk.ids("values").all(func(id: String) -> bool: return not mission.about(id).ends_with(".0")))
	var gone: String = w._in_our_words("There is no talk called \"nobody_there\". Did you mean \"x\"?")
	ok("what is gone is said in plain words: %s" % gone, gone.contains("%s “nobody there”" % desk.called("problem_kind.talk", "talk")))
	var was: float = w.look.larger
	w.look.larger = 1.5
	w._fit_window()
	w.set_work("mission")
	desk.choose([])
	var sheet: Control = w._mission_sheet
	for layer in ["triggers", "posts", "talks", "music", "goals", "values", "seats", "briefing", "endings", "achievements", "difficulty", "limits", "campaign", "unit_types"]:
		desk.take_layer(layer)
		await t._wait(0.15)
		var out := _sticking_out(sheet, sheet)
		ok("%s fits at 150%%: %s" % [layer, out], sheet.visible and out.is_empty())
		var row_is_there := func() -> bool: return w._layers_in.get_global_rect().grow(1).encloses(w._layer_rows[layer].get_global_rect())
		for i in 20:
			if not row_is_there.call():
				await t._wait(0.05)
		ok("the row of %s on the left is in sight" % layer, row_is_there.call())
	# Whatever is chosen, the panel at the right keeps its width. Otherwise the map would jump to the side.
	var wider := []
	for id in _one_of_each():
		desk.choose([id])
		await t._wait(0.05)
		if w._right.size.x > w.RIGHT + 0.5:
			wider.append("%s %d" % [id, w._right.size.x])
	desk.choose([])
	for work in ["map", "mission"]:
		w.set_work(work)
		await t._wait(0.1)
		if w._right.get_combined_minimum_size().x > w.RIGHT + 0.5:
			wider.append("%s, nothing chosen %d" % [work, w._right.get_combined_minimum_size().x])
	ok("the panel at the right keeps its width: %s" % [wider], wider.is_empty())
	desk.take_layer("talks")
	await t._wait(0.15)
	ok("what is said has room", sheet.now().find_children("*", "TextEdit", true, false).all(func(f: Control) -> bool: return f.size.x > 300.0))
	desk.take_layer("triggers")
	desk.choose([desk.ids("triggers")[0]])
	for view in ["lines", "nodes", "script"]:
		sheet.show_as(view)
		await t._wait(0.15)
		var out := _sticking_out(sheet._head, sheet)
		ok("a trigger as %s has a way to the others at 150%%: %s" % [view, out], out.is_empty())
	sheet.show_as("lines")
	w.dry_run()
	await t._wait(0.4)
	var out := _sticking_out(w.dry, w.dry)
	ok("the dry run fits at 150%%: %s" % [out], w.dry.is_visible_in_tree() and out.is_empty())
	w.leave_dry_run()
	var helper: bool = w._helper.visible          # not with longer words
	w.in_the_way = func() -> Rect2: return Rect2(260, 12, 114, 24)
	await t._wait(0.3)
	ok("with a button above the top there is still room for the name and Play it at 150%%: %d, %s" % [w._title.size.x, _sticking_out(w._root, w._root)], w._title.size.x >= 90.0 and w._play.get_global_rect().end.x <= w._root.get_global_rect().end.x)
	await t.shot("77-button-above-large")
	w.in_the_way = Callable()
	await t._wait(0.2)
	ok("and Claude's button comes back without it", w._helper.visible == helper and w._undo.visible)
	w._give_sharpness_back()
	w.look.larger = was
	w._fit_window()
	desk.choose([])
	desk.take_layer("talks")
	await t._wait(0.2)
	var before: Array = desk.ids("talks").filter(func(id: String) -> bool: return edits.entry(id).has("then_ask"))
	await t.push(say("ask.add"))
	await t._wait(0.2)
	await t.write("Go on?")
	await t.key(KEY_TAB)
	var new: Array = desk.ids("talks").filter(func(id: String) -> bool: return edits.entry(id).has("then_ask") and not id in before)
	ok("a question can be typed as soon as it was added: %s" % [new], new.size() == 1 and edits.entry(new[0]).then_ask.text == "Go on?")
	edits.undo()
	edits.undo()
	desk.take_layer("groups")


func _one_of_each() -> Array:
	var out := []
	for id: String in desk.edits.ids():
		var kind := id.left(id.rfind("."))
		if not out.any(func(o: String) -> bool: return o.left(o.rfind(".")) == kind):
			out.append(id)
	return out


func _sticking_out(from: Control, of: Control) -> Array:
	return from.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
		return (c is BaseButton or c is LineEdit or c is TextEdit) and c.is_visible_in_tree() and c.get_global_rect().end.x > of.get_global_rect().end.x + 1.0) \
		.map(func(c: Control) -> String: return str(c.get("text")).left(30) if c.get("text") else str(c.name))


func _second_half() -> void:
	await _mission()
	await _first_steps()
	await _next_and_play()
	await _never_stuck()
	await _views()
	await _writing_a_script()
	await _parts_of_a_trigger()
	await _side_by_side()
	await _roles()
	await _unit_types()
	await _achievements()
	await _posts_and_orders()
	await _quick_ways()
	await _ready_made()
	await _carried()
	await _own_ones()
	await _anything()
	await _what_they_say()
	await _written_line_by_line()
	await _long_list_bit_by_bit()
	await _dry_run()
	await _dry_calls()
	await _rest_of_the_format()


func _with_sounds() -> void:
	await _sounds_and_faces()
	await _sounds_around()
	await _voices()
	await _voices_by_keys()
	await _how_they_talk()
	await _own_recordings()
	await _music_queue()
	await _the_players_radio()


## These begin missions of their own, so nothing that counts on the one before comes after them.
func _own_missions() -> void:
	await _rescue()
	await _right_there()
	await _newcomer()
	await _answers()
	await _sent_before_ordered()
	await _what_leads_here()
	await _by_typing()
	await _against_each_other()
	await _wave_after_wave()
	await _campaign()
	await _a_rescue()
	await _by_itself()
	await _long_ways()
	await _broken_silence()
	await _opened_by_answer()
	await _a_raid()
	await _three_fires()
	await _the_old_guard()
	await _a_convoy()


## The rest of them, apart, because all of them at once needed nearly the whole time that one run has on GitHub's computers.
func _more_missions() -> void:
	await _by_road()
	await _counterattack()
	await _ground_stays()
	await _mended()
	await _gone_mended()
	await _lessons()
	await _advised()
	await _asked_on_the_page()
	await _goal_after_goal()
	await _long_mission()
	await _for_the_other_side()
	await _change_of_mind()
	await _beginnings()
	await _guided()
	await _handbook()
	_no_name_here()
	await _opened_at_once()
	await _pages_fit()
	await _every_thing_fits()
	await _signs()
	await _own_fit()
	await _without_a_mouse()


## What is on the map after `_draw_works`, for a part that is tried alone.
func _put_works() -> void:
	for one in [["trench", "west", [[-100, 0], [-40, -10], [20, 5]]], ["wire", "west", [[-100, -40], [20, -35]]], ["gun_nest", "west", [-60, 10]],
			["mines", "west", [[-90, -60], [-40, -65], [10, -60]]], ["trench", "east", [[-90, -110], [10, -110]]]]:
		edits.add("works", {"kind": one[0], "side": one[1], "at" if one[0] == "gun_nest" else "points": one[2]})


func say(key: String, values := {}) -> String:
	return t.look.say("map." + key, values)


func ok(what: String, good: bool) -> void:
	t._check(what, good)


## From metres on the map to the window.
func on(x: float, z: float) -> Vector2:
	return w.view.get_global_transform() * w.view.to_screen(Vector2(x, z))


func look(x: float, z: float, zoom: float) -> void:
	w.view.zoom = zoom
	w.view.refresh()
	w.view.go_to(Vector2(x, z))
	await t._wait(0.05)


func _moving_the_view() -> void:
	var view = w.view
	view.go_to(Vector2(0, 0))
	await t._wait(0.1)
	view.fit(Rect2(40, 20, 300, 200))
	await t._wait(0.1)
	ok("after a jump the land lies where the view says", view._land.position == Vector2.ZERO and view._drawn_at.centre == view.centre)


func points(id: String) -> Array:
	return edits.entry(id).get("points", edits.entry(id).get("outline", []))


## The list may have been filled anew a moment ago, and its rows have no place before the next frames.
func layer(which: String) -> void:
	await t._wait(0.05)
	await t.click(w._layer_rows[which].get_global_rect().position + Vector2(40, 14))
	await t._wait(0.05)


func escape(times := 1) -> void:
	for i in times:
		await t.key(KEY_ESCAPE)


# --- Beginning -----------------------------------------------------------------------------------

func _start_and_picker() -> void:
	t.editor.open()
	await t.shot("1-start")
	ok("New asks for a name", await t.push(say("start.new")))
	await t.key(KEY_ENTER)
	await t._wait(0.4)
	ok("then the picker shows a map", w._picker != null and w._picker.seen.size() == 1)
	for i in 3:
		await t.push(say("pick.roll"))
		await _picker_rests()
	w._picker._choose(8, "cities")
	await _picker_rests()
	ok("what was chosen stays chosen", t.near(w._picker.chosen.cities, 8))
	await t.push("Small")
	await _picker_rests()
	ok("and goes down when the map gets too small for it", t.near(w._picker.chosen.cities, 2))
	await t.push(say("pick.roll"))
	await _picker_rests()
	ok("the settings count", w._picker.seen.back().code.begins_with("W1") and w._picker.seen.size() >= 5)
	var had: int = w._picker.seen.size()
	await t.push(say("setting.autumn"))
	await _picker_rests()
	ok("a changed setting brings a map by itself", w._picker.seen.size() == had + 1 and w._picker.seen.back().code.begins_with("A"))
	await t.push(say("setting.winter"))
	await _picker_rests()
	t.game.fails = true
	await t.push(say("pick.roll"))
	await _picker_rests()
	ok("a refusal of the game is shown", w._picker._cover.visible and w._picker._note.text.begins_with("The game has changed") and w._picker._use.disabled)
	t.game.fails = false
	w._picker.show_one(2)
	await _picker_rests()
	var good: Array = w._picker.seen[2].good.filter(func(one: Dictionary) -> bool: return one.has("at"))
	ok("it says what the map is good for", not good.is_empty() and t.button(say("pick.good." + good[0].what)) != null)
	await t.shot("2-picker")
	await t.push(say("pick.good." + good[0].what))
	ok("and shows where", w._picker._around == good[0] and w._picker._view.seen().has_point(good[0].at))
	await t.shot("2-picker-where")
	var shown_before: bool = w._picker._around == good[0]
	var pressed: bool = await t.push(say("pick.good." + good[0].what))
	# Failed once on GitHub's Windows and never when tried again on a slowed-down computer, so it says what it saw (December 2026).
	ok("a second press shows the whole map again%s" % ("" if w._picker._around.is_empty() else ": %s" % [{"pressed": pressed, "shown before": shown_before, "around": w._picker._around, "at": w._picker.at, "rolls": w._picker._waiting}]), w._picker._around.is_empty())
	had = w._picker.seen.size()
	await t.push(say("pick.cancel"))
	w.open_picker()
	await t._wait(0.3)
	ok("the maps seen before are still there", w._picker.seen.size() == had and not w._picker._use.disabled)
	w._picker.show_one(2)
	await _picker_rests()
	var offered: Array = w._picker.seen.map(func(one: Dictionary) -> String: return one.code)
	pressed = await t.push(say("pick.use"))
	await _until(func() -> bool: return w._picker == null)
	var taken: bool = edits.scenario.map.code == "W2-MADE-UP-3" and edits.scenario.map.land.length() == 12 and w._picker == null
	# Failed once on GitHub's Windows and in none of 15 tries on a busy Linux computer, so it says what it saw (December 2026).
	ok("the map is in the scenario%s" % ("" if taken else ": %s" % [{"pressed": pressed, "offered": offered, "map": edits.scenario.map, "picker open": w._picker != null}]), taken)
	ok("only its code, not the game's land", not JSON.stringify(edits.scenario).contains("Kessel"))
	await t.shot("3-map")


# A chosen setting brings a map by itself a moment later, and the page moves then. A slow computer takes longer for it.
func _picker_rests() -> void:
	await t._wait(0.2)
	await _until(func() -> bool: return w._picker._wait_roll <= 0.0 and not w._picker._waiting, 10.0)
	await t.still()


func _draw_works() -> void:
	await look(0, 0, 1.6)
	await t.push("Fire trench")
	for p in [[-100, 0], [-40, -10], [20, 5]]:
		await t.click(on(p[0], p[1]))
	await t.shot("4-drawing")
	await t.key(KEY_BACKSPACE)
	ok("Backspace takes a point back", w.hand.draft.size() == 2)
	await t.click(on(20, 5))
	await t.key(KEY_ENTER)
	ok("a trench is drawn point by point", edits.ids("works") == ["works.trench_1"] and points("works.trench_1") == [[-100, 0], [-40, -10], [20, 5]] and edits.entry("works.trench_1").side == "west")
	ok("it is chosen, and the tool stays in hand", desk.chosen == ["works.trench_1"] and desk.tool.kind == "trench")
	await t.shot("5-drawn")
	await t.push("Barbed wire")
	await t.click(on(-100, -40))
	await t.click(on(20, -37))
	await t.click(on(60, -60), MOUSE_BUTTON_RIGHT)
	ok("a right click ends a line", edits.ids("works").size() == 2 and points("works.wire_1").size() == 2)
	await t.push("Gun nest")
	await t.drag([on(-60, 12), on(-60, -30)])
	ok("pulling turns what is placed", edits.entry("works.gun_nest_1").facing == 0 and edits.entry("works.gun_nest_1").at == [-60, 10])
	await t.push("Minefield")
	await t.drag([on(-90, -60), on(-40, -66), on(10, -60)])
	ok("a line can be drawn in one pull", edits.ids("works").size() == 4 and points("works.mines_1").size() < 6)
	await t.push("East")
	await t.push("Fire trench")
	await t.click(on(-90, -110))
	await t.click(on(10, -110), MOUSE_BUTTON_LEFT, true)
	await t.key(KEY_ENTER)
	ok("the other side gets its own", edits.entry("works.trench_2").side == "east")
	await t.click(on(200, 200))
	await t.key(KEY_ESCAPE)
	ok("Esc drops a line that is half drawn", w.hand.draft.is_empty() and edits.ids("works").size() == 5 and desk.tool.kind == "trench")
	await t.key(KEY_ESCAPE)
	ok("and then the tool", desk.tool.layer == "")


# --- Choosing, moving, bending -------------------------------------------------------------------

func _choose_and_move() -> void:
	await escape(2)
	await t.click(on(-70, -5))
	ok("a click chooses", desk.chosen == ["works.trench_1"])
	await t.click(on(-60, 10), MOUSE_BUTTON_LEFT, true)
	ok("with Shift one more", desk.chosen.size() == 2)
	await t.click(on(120, 100))
	ok("a click on nothing lets go", desk.chosen.is_empty())
	await t.drag([on(-130, -90), on(50, 40)])
	ok("a frame chooses what lies in it", desk.chosen.size() == 4 and not "works.trench_2" in desk.chosen)
	var before: Array = points("works.trench_1").duplicate(true)
	var steps: int = edits._done.size()
	await t.press(on(-70, -5), true)
	await t.move_to(on(-60, 5), MOUSE_BUTTON_MASK_LEFT)
	await t.move_to(on(-40, 25), MOUSE_BUTTON_MASK_LEFT)
	ok("only what is pulled is drawn anew", w.view.held.has("works.trench_1") and w.view.held.size() == 4)
	ok("and the map knows where it is", desk.things().filter(func(thing: Array) -> bool: return thing[0] == "works.trench_1")[0][2].points[0] == points("works.trench_1")[0] and points("works.trench_1") != before)
	await t.press(on(-40, 25), false)
	ok("dragging moves all of them alike", points("works.trench_1")[0] == [before[0][0] + 30, before[0][1] + 30] and edits.entry("works.gun_nest_1").at == [-30, 40])
	ok("as one step", edits._done.size() == steps + 1)
	await t.shot("6-several")
	await t.key(KEY_Z, true)
	ok("Ctrl+Z puts them back", points("works.trench_1") == before and edits.entry("works.gun_nest_1").at == [-60, 10])
	await t.key(KEY_Y, true)
	await t.key(KEY_Z, true)
	await escape()
	await t.click(on(-70, -5))
	await t.key(KEY_RIGHT)
	await t.key(KEY_DOWN, false, true)
	ok("the arrow keys move it", points("works.trench_1")[0] == [-99, 10])
	var there: Vector2 = w.view.centre
	await t.key(KEY_Z, true)
	ok("undo in sight leaves the map where it is", w.view.centre == there)
	w.view.go_to(Vector2(400, 400))
	await t.key(KEY_Z, true)
	ok("undo out of sight goes there", w.view.seen().has_point(Vector2(-80, 0)))
	desk.choose(["works.gun_nest_1"])
	await t.key(KEY_DELETE)
	w.view.go_to(Vector2(400, 400))
	await t.key(KEY_Z, true)
	ok("also to what comes back", w.view.seen().has_point(Vector2(-60, 10)))
	w.view.go_to(Vector2(400, 400))
	await t.key(KEY_Y, true)
	ok("and to where something goes", w.view.seen().has_point(Vector2(-60, 10)))
	await t.key(KEY_Z, true)
	desk.choose(["works.trench_1"])
	await look(there.x, there.y, w.view.zoom)
	var was: Vector2 = w.view.centre
	await t.drag([on(100, 100), on(60, 80)], MOUSE_BUTTON_RIGHT)
	ok("the right button moves the map", w.view.centre.is_equal_approx(was + Vector2(40, 20)) and w._menu == null)
	await look(0, 0, 1.6)


func _bend_and_turn() -> void:
	await t.click(on(-70, -5))
	await t.drag([on(-40, -10), on(-40, -25)])
	ok("a point can be dragged", points("works.trench_1")[1] == [-40, -25])
	await t.drag([on(-70, -12.5), on(-75, -30)])
	ok("the mark between two points makes a new one", points("works.trench_1").size() == 4 and points("works.trench_1")[1] == [-75, -30])
	await t.click(on(-75, -30))
	await t.key(KEY_DELETE)
	ok("Del takes a chosen point away", points("works.trench_1").size() == 3 and edits.entry("works.trench_1") != null)
	await t.key(KEY_Z, true)
	await t.key(KEY_Z, true)
	await t.key(KEY_Z, true)
	ok("and undo brings the line back", points("works.trench_1") == [[-100, 0], [-40, -10], [20, 5]])
	var handle: Vector2 = w.view.get_global_transform() * w.hand._turn_handle()
	var middle: Vector2 = on(-40, -2.5)
	await t.drag([handle, middle + Vector2(60, -60), middle + Vector2(90, 0)])
	var line: Array = points("works.trench_1")
	ok("the handle turns it", absf(line[2][0] - line[0][0]) < 12.0 and line[2][1] - line[0][1] > 110.0)
	await t.shot("7-turned")
	await t.key(KEY_Z, true)
	var faced: float = desk.map_data.facing_of(edits.entry("works.trench_1"))
	await t.key(KEY_X)
	ok("X faces it the other way", absf(absf(edits.entry("works.trench_1").facing - faced) - 180) < 1)
	await t.key(KEY_Z, true)


func _houses_of_the_map() -> void:
	print("--- houses that the map has by itself")
	var work: String = desk.work
	w.set_work("map")
	await escape(2)
	await layer("works")
	var first: Dictionary = desk.survey.houses[3]
	var at := Vector2(first.at[0], first.at[1])
	var before := JSON.stringify(edits.scenario)
	await look(at.x, at.y, 3.0)
	await t.click(on(at.x, at.y))
	ok("a click takes a house of the map in any row, and leads to its row", desk.chosen.size() == 1 and desk.houses.is_one(desk.chosen[0]) and desk.layer == "buildings")
	ok("and changes nothing yet", JSON.stringify(edits.scenario) == before)
	await t.shot("8-house-chosen")
	await t.key(KEY_DELETE)
	var id: String = edits.ids("changes")[0] if not edits.ids("changes").is_empty() else ""
	ok("Delete takes it away", id != "" and edits.entry(id).gone == true and edits.entry(id).was.size == first.size and desk.chosen.is_empty())
	await t.shot("8-house-gone")
	await t.click(on(at.x, at.y))
	ok("the outline can be chosen", desk.chosen == [id])
	await t.push("Put it back")
	ok("and brings it back", edits.ids("changes").is_empty() and desk.houses.at(at) != "")
	await t.drag([on(at.x, at.y), on(at.x + 40, at.y + 25)])
	ok("a pull takes it elsewhere", edits.ids("changes").size() == 1 and edits.ids("buildings").size() == 1)
	var made: Dictionary = edits.entry(edits.ids("buildings")[0])
	ok("as it was", made.size[0] == first.size[0] and made.facing == first.facing and made.floors == first.floors and desk.map_data.point(made.at).distance_to(at + Vector2(40, 25)) < 8.0)
	await t.shot("8-house-moved")
	await t.key(KEY_Z, true)
	ok("one undo brings all of it back", JSON.stringify(edits.scenario.map) == JSON.stringify(JSON.parse_string(before).map) or edits.ids("changes").is_empty() and edits.ids("buildings").is_empty())
	await escape(2)
	await layer("works")
	await t.drag([on(at.x, at.y), on(at.x + 30, at.y + 20)])
	ok("with trenches in hand a pull over houses is a frame and moves none", edits.ids("changes").is_empty() and desk.chosen.is_empty())
	await layer("buildings")
	desk.choose_in(Rect2(at - Vector2(60, 60), Vector2(120, 120)), [])
	var many: int = desk.chosen.size()
	ok("a frame takes a whole street", many > 2 and desk.chosen.all(desk.houses.is_one))
	desk.set_fields({"damage": 100})
	ok("damage ruins them where they are", edits.ids("changes").size() == many and edits.ids("buildings").is_empty() and desk.chosen.size() == many)
	await t.key(KEY_Z, true)
	desk.choose_in(Rect2(at - Vector2(60, 60), Vector2(120, 120)), [])
	await t.key(KEY_DELETE)
	ok("and Delete clears it", edits.ids("changes").size() == many and desk.houses.inside(Rect2(at - Vector2(60, 60), Vector2(120, 120))).is_empty())
	await t.key(KEY_Z, true)
	desk.choose([desk.houses.at(at)])
	desk.turn(90)
	ok("a house can be turned", edits.ids("buildings").size() == 1 and edits.entry(edits.ids("buildings")[0]).facing == posmod(int(first.facing) + 90, 360))
	await t.key(KEY_Z, true)
	desk.choose([desk.houses.at(at)])
	var piece: Dictionary = desk.copy()
	ok("and copied, while the first one stays", piece.get("buildings", {}).size() == 1 and edits.ids("changes").is_empty())
	var yard := {"at": [0, 0], "size": [20, 34], "facing": 180, "kind": "house", "floors": 1, "yard": true}
	var guess: Dictionary = desk.houses.as_own(yard)
	ok("a house in a yard is smaller than the yard, and near the street", guess.size[0] <= 13.6 and guess.size[1] <= 11.5 and guess.at[1] > 5 and desk.map_data.footprint(yard).encloses(desk.map_data.footprint(guess)))
	await escape(2)
	w.set_work(work)


func _many_houses() -> void:
	print("--- many houses at once")
	var work: String = desk.work
	w.set_work("map")
	await escape(2)
	await layer("buildings")
	await t.push("House")
	await t.push("Along a street")
	await look(0, 300, 2.2)
	var before: int = edits.ids("buildings").size()
	await t.click(on(-120, 300))
	await t.move_to(on(60, 290))
	ok("the houses show before they are there", desk.plan(PackedVector2Array([Vector2(-120, 300), desk.map_data.point(w.view.to_map(w.hand.pointer))])).size() > 4 and edits.ids("buildings").size() == before)
	await t.shot("8-street-plan")
	await t.click(on(60, 290))
	await t.click(on(60, 290), MOUSE_BUTTON_RIGHT)
	var many: int = edits.ids("buildings").size() - before
	ok("a line becomes a street of houses: %d" % many, many > 6 and desk.chosen.size() == many)
	await t.shot("8-street")
	await t.key(KEY_Z, true)
	ok("one undo takes the street away", edits.ids("buildings").size() == before)
	await t.push("Fill an area")
	await t.push("Mixed")
	await t.drag([on(-120, 250), on(-20, 300), on(100, 360)])
	many = edits.ids("buildings").size() - before
	ok("a frame is filled: %d" % many, many > 10 and edits.ids("buildings").any(func(id: String) -> bool: return edits.entry(id).kind == "barn" or edits.entry(id).kind == "farm"))
	await t.shot("8-area")
	await t.click(on(200, 330))
	ok("a click alone builds nothing there", edits.ids("buildings").size() - before == many)
	await layer("changes")
	await t.push("Change to a building")
	await t.push("Take away")
	await t.drag([on(-160, 200), on(0, 300), on(160, 400)])
	ok("and a frame clears it", edits.ids("buildings").size() == before)
	await t.key(KEY_Z, true)
	await t.key(KEY_Z, true)
	ok("all back", edits.ids("buildings").size() == before)
	await layer("buildings")
	await t.push("House")
	await t.push("One")
	await escape(2)
	desk.to_house = "damage"
	desk.many.mixed = false
	w.set_work(work)


# An empty scenario on the map with open ground around (0, 300), whatever ran before.
func _several_of_another_kind() -> void:
	print("--- several things made into another kind at once")
	await _open_ground()
	await look(0, 300, 6.0)
	edits.set_part(["map", "buildings"], {"a": {"kind": "house", "at": [-40, 300], "size": [12, 9], "facing": 90, "floors": 2}, "b": {"kind": "farm", "at": [0, 300], "size": [10, 9], "facing": 180},
		"c": {"kind": "house", "at": [40, 300], "size": [11, 9], "facing": 0, "damage": 100}})
	edits.set_part(["map", "props"], {"d": {"kind": "tree", "at": [0, 330], "tall": 9}})
	await layer("buildings")
	desk.choose(["buildings.a", "buildings.b", "buildings.c"])
	await t._wait(0.3)
	await t.shot("8-several")
	desk.change_kind("farm")
	var now: Array = ["a", "b", "c"].map(func(n: String) -> Dictionary: return edits.entry("buildings." + n))
	ok("three houses become farmhouses that fit: %s" % [now], now.all(func(x: Dictionary) -> bool: return x.kind == "farm" and x.size[0] <= 12 and x.get("floors", 1) == 1) and now[1].size == [10, 9])
	ok("what isn't of their kind stays: way and damage", now[0].facing == 90 and now[2].damage == 100)
	edits.undo()
	ok("in one step", edits.entry("buildings.a").kind == "house" and edits.entry("buildings.c").kind == "house" and edits.entry("buildings.a").floors == 2)
	desk.choose(["buildings.a", "props.d"])
	await t._wait(0.3)
	ok("things of two layers have no kind in common", not edits.scenario.map.props.d.kind == "house")
	await _alike_and_in_line()


func _alike_and_in_line() -> void:
	edits.set_part(["map", "props"], {"a": {"kind": "tree", "at": [-40, 330]}, "b": {"kind": "car", "at": [-10, 338], "facing": 30}, "c": {"kind": "tree", "at": [-28, 326]},
		"d": {"kind": "tree", "at": [20, 330]}, "e": {"kind": "tree", "at": [0, 336], "locked": true}})
	await layer("props")
	desk.choose(["props.c"])
	t.key(KEY_A, true, true)
	await t._wait(0.1)
	var all: Array = desk.chosen.duplicate()
	all.sort()
	ok("all trees that aren't locked are chosen: %s" % [all], all == ["props.a", "props.c", "props.d"])
	t.key(KEY_L, true)
	await t._wait(0.1)
	var trees: Dictionary = edits.scenario.map.props
	ok("and stand on one line with even gaps: %s" % [trees.c.at], trees.a.at == [-40, 330] and trees.d.at == [20, 330] and trees.c.at == [-10, 330])
	edits.undo()
	ok("in one step", edits.scenario.map.props.c.at == [-28, 326])
	desk.choose(["props.a", "props.c"])
	var steps: int = edits._done.size()
	t.key(KEY_L, true)
	await t._wait(0.1)
	ok("two alone have no line", edits._done.size() == steps)


func _open_ground() -> void:
	w.work_on(w.files.fresh("Open ground"), false)
	w._close_over()
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-3")
	w.ask_survey()
	w.set_work("map")
	await t._wait(0.6)


func _trees_and_things() -> void:
	print("--- trees, fences and other things")
	var work: String = desk.work
	await _open_ground()
	await escape(2)
	await look(0, 300, 6.0)
	await layer("props")
	var x := -60.0
	for tile in ["Tree", "Bush", "Car", "Truck", "Bale of hay", "Stack of crates"]:
		await t.push(tile)
		if tile in ["Tree", "Car"]:
			w.toast("something that was said before")
			w._toast_since -= 2000
			w._tool_changed()
			await t._wait(0.6)
			ok("%s: the line below the map speaks of turning only if it has a front, and nothing older covers it" % tile, w._hint.visible and w._hint.text == say("hint.spot" if tile == "Car" else "hint.spot_only"))
		await t.click(on(x, 280))
		x += 14.0
	ok("each is placed with one click", edits.ids("props").size() == 6)
	x = 285.0
	for tile in ["Hedge", "Stone wall", "Board fence"]:
		await t.push(tile)
		x += 12.0
		await t.click(on(-60, x))
		await t.click(on(-10, x))
		await t.click(on(20, x + 8.0))
		await t.click(on(20, x + 8.0), MOUSE_BUTTON_RIGHT)
	ok("and lines are drawn: %s" % [edits.ids("props")], edits.ids("props").size() == 9)
	await escape(2)
	await t.click(on(-32, 280))
	ok("a car can be chosen", desk.chosen.size() == 1 and edits.entry(desk.chosen[0]).kind == "car")
	await t.push("Burnt out")
	ok("and be a wreck", edits.entry(desk.chosen[0]).get("burnt") == true)
	await t.shot("8-things")
	await layer("props")
	await t.push("Tree")
	await t.push("In a row")
	await t.push("Both sides")
	await t.click(on(-60, 268))
	await t.click(on(30, 268))
	await t.shot("8-row")
	await t.click(on(30, 268), MOUSE_BUTTON_RIGHT)
	var rows: int = edits.ids("props").size()
	ok("a row of trees on both sides: %d more" % (rows - 9), rows > 25)
	edits.undo()
	ok("and one undo takes it away", edits.ids("props").size() == 9)
	await t.push("Strewn")
	await t.drag([on(-60, 330), on(-30, 340), on(-10, 355)])
	await t.shot("8-strewn")
	ok("trees are strewn over a frame: %d" % edits.ids("props").size(), edits.ids("props").size() > 15)
	edits.undo()
	await t.push("One")
	await t.push("Clear the trees")
	for p in [[-70, 326], [-20, 322], [-10, 338], [-60, 341]]:
		await t.click(on(p[0], p[1]))
	await t.click(on(-60, 341), MOUSE_BUTTON_RIGHT)
	ok("a clearing is drawn around", edits.ids("props").size() == 10)
	await t.shot("8-clearing")
	edits.undo()
	await escape(2)
	await t.drag([on(-75, 268), on(0, 290), on(60, 345)])
	ok("a frame takes them all", desk.chosen.size() == 9)
	await t.key(KEY_DELETE)
	ok("and Delete clears them", edits.ids("props").is_empty())
	w.set_work(work)


func _bridges_and_yards() -> void:
	print("--- bridges, causeways and yards")
	await _open_ground()
	await escape(2)
	desk.own("country.lakes")
	desk.own("country.roads")
	var lake: String = edits.add("country.lakes", {"kind": "lake", "points": [[-30, 300], [30, 300]], "width": 60})
	await look(0, 300, 3.2)
	await layer("props")
	var had: int = edits.ids("props").size()
	await t.push("Bridge")
	await t.move_to(on(0, 300))
	await t.shot("9-bridge-hint")
	await t.click(on(0, 300))
	var one: String = edits.ids("props").back() if edits.ids("props").size() > had else ""
	ok("one click on water is a bridge", one != "" and edits.entry(one).kind == "bridge")
	if one == "":
		return
	var line: PackedVector2Array = desk.points_of(one)
	ok("the shortest way across, up to dry ground: %s" % [line], line.size() == 2 and absf(line[0].x - line[1].x) < 1.0 and line[0].distance_to(line[1]) > 78.0 and line[0].distance_to(line[1]) < 110.0)
	ok("and nothing is wrong with it", desk.street.check.check(edits.scenario, desk.survey).all(func(f: Dictionary) -> bool: return f.get("id") != one))
	await escape(2)
	await t.click(on(0, 300))
	ok("a click on it chooses it", desk.chosen == [one])
	await t.push("Concrete")
	ok("it can be of concrete", edits.entry(one).get("look") == "concrete")
	await t.shot("9-bridge")
	await t.key(KEY_DELETE)
	await t.push("Causeway")
	await t.click(on(-85, 300))
	await t.move_to(on(80, 302))
	await t.shot("9-causeway-drawn")
	await t.click(on(80, 302))
	one = edits.ids("props").back()
	ok("two clicks are a causeway along the whole lake", edits.ids("props").size() == had + 1 and edits.entry(one).kind == "causeway" and edits.entry(one).points.size() == 2 and w.hand.draft.is_empty())
	await escape(2)
	# Too short, and mended.
	edits.change(one, {"points": [[0, 275], [0, 325]]})
	desk.choose([one])
	await t._wait(0.2)
	await t.push(desk.say("one.reach_over"))
	ok("one that is too short is made longer: %s" % [edits.entry(one).points], edits.entry(one).points[0][1] < 262 and edits.entry(one).points[1][1] > 338)
	edits.remove([one])
	# A road through the water.
	var road: String = edits.add("country.roads", {"points": [[-160, 290], [0, 310], [160, 300]]})
	desk.choose([lake])
	await t._wait(0.2)
	await t.push(desk.say("one.bridge_over"))
	ok("a road is led over the lake: %s" % [edits.entry(road).points], edits.ids("props").size() == had + 1 and desk.roads_around(lake).is_empty())
	await t._wait(0.2)
	await t.shot("9-road-on-bridge")
	await t.key(KEY_Z, true)
	ok("and one undo gives both back", edits.ids("props").size() == had and edits.entry(road).points.size() == 3)
	edits.remove([road, lake])
	await escape(2)
	await layer("buildings")
	await look(0, 300, 6.0)
	await t.push("House")
	desk.many.yard = "garden"
	await t.move_to(on(-30, 300))
	await t.shot("9-yard-hint")
	await t.click(on(-30, 300))
	var house: String = edits.ids("buildings").back()
	ok("a new house has the yard that was chosen", edits.entry(house).get("yard") == "garden")
	desk.many.yard = "farmyard"
	await t.push("Farm")
	await t.click(on(20, 300))
	desk.many.yard = "none"
	await escape(2)
	desk.choose([house])
	await t._wait(0.2)
	await t.shot("9-yards")
	edits.remove([house, edits.ids("buildings").back()])


func near_house() -> Vector2:
	return desk.map_data.point(desk.survey.houses[0].at)


func _pulled_larger() -> void:
	await _several_of_another_kind()
	print("--- sizes pulled with the mouse, houses that look at the road, craters and ruins strewn")
	await _open_ground()
	await escape(2)
	await look(0, 300, 6.0)
	await layer("buildings")
	await t.push("House")
	await t.click(on(-20, 300))
	var id: String = edits.ids("buildings").back()
	await escape(2)
	await layer("props")
	await t.push("Tree")
	await t.move_to(on(-20, 300))
	ok("a tree in a house is wrong before it is placed: %s" % desk.trouble_with("props", desk.entry_with_tool(PackedVector2Array([Vector2(-20, 300)]))), desk.trouble_with("props", desk.entry_with_tool(PackedVector2Array([Vector2(-20, 300)]))).contains("left out"))
	await t.shot("8-wrong-place")
	await escape(2)
	await layer("buildings")
	await t.push("House")
	await t.click(on(10, 300))
	await escape(2)
	desk.choose([id])
	await t.press(on(-20, 303), true)
	await t.move_to(on(-10, 303))
	await t.move_to(on(3, 303))
	ok("a house pulled into another says so while it is held: %s" % [desk.troubles_in_hand()], desk.troubles_in_hand().get(id, "").contains("stands in"))
	await t.shot("8-pulled-into")
	await t.move_to(on(-20, 303))
	ok("and not beside its old place", desk.troubles_in_hand().is_empty())
	await t.press(on(-20, 303), false)
	while edits.ids("buildings").size() > 1:
		edits.undo()
	desk.choose([id])
	var was: Dictionary = edits.entry(id).duplicate(true)
	var box: Rect2 = desk.map_data.footprint(was)
	await t.shot("8-edges")
	await t.drag([on(box.end.x, box.get_center().y), on(box.end.x + 3, 300), on(box.end.x + 5, 302)])
	var now: Rect2 = desk.map_data.footprint(edits.entry(id))
	ok("the east side comes along, the west side stays: %s, %s" % [box, now], absf(now.end.x - box.end.x - 5) < 0.6 and absf(now.position.x - box.position.x) < 0.11 and now.size.y == box.size.y)
	await t.key(KEY_R)
	box = desk.map_data.footprint(edits.entry(id))
	await t.drag([on(box.get_center().x, box.position.y), on(box.get_center().x, box.position.y - 2), on(box.get_center().x, box.position.y - 4)])
	now = desk.map_data.footprint(edits.entry(id))
	ok("also when it is turned: %s, %s" % [box, now], absf(box.position.y - now.position.y - 4) < 0.6 and absf(now.end.y - box.end.y) < 0.11 and now.size.x == box.size.x)
	await t.drag([on(now.end.x, now.get_center().y), on(now.end.x + 60, 300), on(now.end.x + 90, 300)])
	ok("never larger than it may be", w.found.filter(func(f): return f.level == "error").is_empty() and desk.map_data.footprint(edits.entry(id)).size.x <= 24.0)
	ok("and it says so: %s" % desk.size_in_words(id), desk.size_in_words(id).ends_with(desk.say("size.most")))
	for i in 5:
		edits.undo()
	ok("each pull is one step", not id in edits.ids("buildings"))
	await escape(2)
	await layer("buildings")
	await t.push("Block of flats")
	await t.click(on(-20, 300))
	id = edits.ids("buildings").back()
	await escape(2)
	desk.choose([id])
	was = edits.entry(id).duplicate(true)
	box = desk.map_data.footprint(was)
	var way: Array = [w.hand._edges().back()[0], w.view.get_global_transform() * w.hand._edges().back()[1]]
	await t.drag([way[1], way[1] + (on(8, 0) - on(0, 0) if way[0] < 2 else on(0, 8) - on(0, 0)), way[1] + (on(17, 0) - on(0, 0) if way[0] < 2 else on(0, 17) - on(0, 0))])
	ok("a block of flats gets longer by whole parts: %d, then %d, %s" % [was.sections, edits.entry(id).sections, desk.size_in_words(id)], w.hand._edges().size() == 2 and edits.entry(id).sections == was.sections + 1)
	edits.undo()
	edits.undo()
	await look(0, 300, 4.0)
	await t.push("House")
	await t.push("Fill an area")
	await t.push("With roads")
	await t.drag([on(-80, 260), on(0, 300), on(60, 350)])
	var of_code: int = desk.survey.country.roads.size()
	ok("a small village with its roads: %d houses, %d roads" % [edits.ids("buildings").size(), edits.ids("country.roads").size() - of_code], edits.ids("buildings").size() > 10 and edits.ids("country.roads").size() > of_code + 1)
	await t._wait(1.0)
	await t.shot("8-village")
	ok("and its roads lead to the next one: %s" % [w.found.filter(func(f): return f.text.contains("nowhere")).size()], w.found.filter(func(f): return f.text.contains("nowhere")).size() < 2)
	edits.undo()
	ok("which is one step", edits.ids("buildings").is_empty() and not desk.is_drawn("country.roads"))
	await t._wait(1.0)
	await t.push("With roads")
	await t.push("One")
	await look(0, 300, 6.0)
	var road: Dictionary = desk.survey.country.roads.values()[0]
	var a: Vector2 = desk.map_data.point(road.points[0])
	var b: Vector2 = desk.map_data.point(road.points[1])
	var out := (b - a).orthogonal().normalized() * 18.0
	desk.take_tool("buildings", "house")
	var all := []
	for side in [1.0, -1.0]:
		var p: Vector2 = (a + b) * 0.5 + out * side
		var made: Dictionary = desk.entry_with_tool(PackedVector2Array([p]))
		var near: Dictionary = desk.map_data.snap(p, edits.scenario, desk.survey, {"to": ["road"], "room": 30.0})
		all.append(near.to == "road" and desk.map_data.direction(made.facing).dot(near.at - p) > 0.0)
	ok("a house looks at the road beside it, from both sides", all == [true, true])
	var on_it: Vector2 = desk.map_data.snap((a + b) * 0.5 + out * 0.6, edits.scenario, desk.survey, {"to": ["road"], "room": 30.0}).at + out.normalized() * 2.0
	var beside: Dictionary = desk.entry_with_tool(PackedVector2Array([on_it]))
	desk.snap_things = false
	var as_put: Dictionary = desk.entry_with_tool(PackedVector2Array([on_it]))
	desk.snap_things = true
	ok("one that would stand on the road goes beside it: %s, %s, \"%s\"" % [as_put.at, beside.at, desk.trouble_with("buildings", beside)], desk.trouble_with("buildings", as_put).contains("on a road") and not desk.trouble_with("buildings", beside).contains("on a road"))
	await escape(2)
	await look(near_house().x, near_house().y, 5.0)
	w.hand.hold_copy(desk.pieces.read(w.home.path_join("pieces/walled_farm.json")).piece)
	await t.move_to(on(near_house().x, near_house().y))
	await t.shot("8-piece-wrong")
	ok("a piece that doesn't fit says so", desk.trouble_with("buildings", {"kind": "house", "at": desk.survey.houses[0].at, "size": [10, 10], "facing": 0}) != "")
	await escape(2)
	await look(0, 300, 6.0)
	await layer("craters")
	await t.push("Crater")
	await t.push("Strewn")
	await t.drag([on(-60, 290), on(0, 310), on(50, 340)])
	ok("craters are strewn: %d" % edits.ids("craters").size(), edits.ids("craters").size() > 20)
	await t.shot("8-shelled")
	edits.undo()
	await t.push("One")
	await layer("changes")
	await t.push(desk.kind_name("changes", ""))
	await t.push("Half")
	var before: int = edits.ids("changes").size()
	var h: Vector2 = desk.map_data.point(desk.survey.houses[0].at)
	var area := Rect2(h - Vector2(70, 70), Vector2(140, 140))
	var there: int = desk.houses.inside(area).size()
	desk.change_houses_in(area)
	ok("half of the houses in a frame: %d of %d" % [edits.ids("changes").size() - before, there], edits.ids("changes").size() - before == maxi(1, roundi(there * 0.5)))
	edits.undo()
	await t.push("With craters")
	var holes: int = edits.ids("craters").size()
	var struck := 0              # dice decide which houses and how many craters, so one time alone says little
	var made := 0
	for lap in 5:
		if lap > 0:
			edits.undo()
			desk._look_of = randi_range(1, 999999)
		desk.change_houses_in(area)
		struck += edits.ids("changes").size() - before
		made += edits.ids("craters").size() - holes
	await look(h.x, h.y, 5.0)
	ok("with craters around them: %d beside %d houses" % [made, struck], made >= struck and made <= struck * 3)
	ok("none in a house: %s" % [edits.ids("craters").map(func(id: String) -> String: return desk.trouble_with("craters", edits.entry(id))).filter(func(x: String) -> bool: return x != "")],
		edits.ids("craters").all(func(id: String) -> bool: return desk.trouble_with("craters", edits.entry(id)) == ""))
	await t.shot("8-shelled-village")
	edits.undo()
	ok("all of it one step", edits.ids("changes").size() == before and edits.ids("craters").size() == holes)
	await t.push("With craters")
	await t.push("All")
	await escape(2)


func _buildings_and_craters() -> void:
	await escape(2)
	await layer("buildings")
	await t.push("Farmhouse")
	await t.drag([on(100, -60), on(140, -60)])
	var farm = edits.entry("buildings.farm_1")
	ok("a farm is placed and faces where it was pulled", farm != null and farm.at == [100, -60] and farm.facing == 90)
	await t.push("Block of flats")
	await t.click(on(140, -100))
	await t.push("Church")
	await t.click(on(60, -90))
	ok("and more of them", edits.ids("buildings").size() == 3)
	await layer("craters")
	await t.push("Crater")
	await t.drag([on(90, -30), on(98, -30)])
	ok("a crater grows while pulled", edits.entry("craters.crater_1").radius > 6)
	await layer("changes")
	await t.push(desk.kind_name("changes", ""))
	var house: Dictionary = desk.survey.houses[0]
	await look(house.at[0], house.at[1], 3.0)
	await t.click(on(house.at[0], house.at[1]))
	ok("a click ruins a building of the map", edits.ids("changes").size() == 1 and edits.entry(edits.ids("changes")[0]).was.size == house.size)
	await t.click(on(house.at[0], house.at[1]))
	ok("only once", edits.ids("changes").size() == 1)
	await t.shot("8-ruined")
	await escape(2)
	await look(60, -60, 2.4)
	await layer("buildings")
	await t.click(on(100, -60))
	await t.shot("9-buildings")


# --- Copies --------------------------------------------------------------------------------------

func _copies_and_pieces() -> void:
	await look(0, 0, 1.6)
	await layer("works")
	await t.drag([on(-130, -80), on(50, 40)])
	var count: int = edits.ids("works").size()
	await t.key(KEY_C, true)
	var text: String = w._copied
	ok("the copy is readable text", text.begins_with("{") and text.contains("\"trench\"") and text.contains("\"own\""))
	await t.key(KEY_V, true)
	ok("pasting holds it at the pointer", not w.hand.placing.is_empty())
	await t.key(KEY_R)
	await t.move_to(on(150, 90))
	await t.shot("10-pasting")
	await t.click(on(150, 90))
	ok("a click places it", edits.ids("works").size() == count + 4 and desk.chosen.size() == 4)
	await t.key(KEY_DELETE)
	ok("Del deletes all of it", edits.ids("works").size() == count)
	await t.drag([on(-130, -80), on(50, 40)])
	await t.click(on(-70, -5), MOUSE_BUTTON_RIGHT)
	ok("a right click opens the menu", w._menu != null)
	await t.shot("11-menu")
	await t.push(say("menu.piece"))
	await t.write("Strongpoint")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("a piece is saved and listed", desk.pieces.list(w.pieces_folder).size() == 1 and w._list.get_child_count() == 3 + desk.pieces.list(w.home.path_join("pieces")).size())
	ok("those that come with the Box are good: %s" % [desk.pieces.list(w.home.path_join("pieces")).filter(func(one): return one.get("broken") or not one.found.is_empty()).map(func(one): return one.found)],
		desk.pieces.list(w.home.path_join("pieces")).size() >= 15 and desk.pieces.list(w.home.path_join("pieces")).all(func(one): return one.found.is_empty()))
	await escape(2)
	await t.click(w._list.get_child(0).get_global_rect().get_center())
	await t.key(KEY_M)
	await t.move_to(on(-120, 110))
	await t.shot("12-piece")
	await t.click(on(-120, 110))
	ok("and placed from there", edits.ids("works").size() == count + 4 and desk.chosen.all(func(id: String) -> bool: return edits.entry(id).get("part_of", "") != ""))
	await escape()
	await t.click(on(120, 40))
	await t.click(on(-120 + 60, 110 + 25))
	var id: String = desk.thing_at(desk.points_of(edits.ids("works").back())[0], 3.0)
	desk.choose(edits.with_parts([id]))
	ok("its parts are chosen together", desk.chosen.size() == 4)
	await t.key(KEY_D, true)
	ok("Ctrl+D doubles them", edits.ids("works").size() == count + 8)
	await t.key(KEY_Z, true)
	# The ready-made ones, side by side on empty land.
	count = edits.ids("props").size()
	var kept: Array = edits.ids()
	await look(300, 330, 2.6)
	var i := 0
	for one in desk.pieces.list(w.home.path_join("pieces")):
		var piece: Dictionary = desk.pieces.read(one.file).piece
		if piece.has("country"):
			continue                 # land has a try of its own
		w.hand.hold_copy(piece)
		var at := on(150 + (i % 4) * 95, 285 + (i / 4) * 90)
		await t.move_to(at)
		await t.click(at)
		i += 1
	ok("each ready-made piece can be placed: %s" % [edits.why], edits.ids("props").size() > count + 70)
	await t.shot("12-ready")
	edits.remove(edits.ids().filter(func(x): return not x in kept))
	await t.push(say("list.things"))
	await escape(2)


# --- The land ------------------------------------------------------------------------------------

func _land() -> void:
	await layer("country.woods")
	ok("land from the code isn't in the file", not edits.scenario.map.has("country"))
	var there: int = desk.ids("country.woods").size()
	await look(200, 0, 0.8)
	await t.push("Wood")
	await t.drag([on(260, -150), on(330, -190), on(420, -150), on(400, -60), on(300, -50), on(262, -140)])
	ok("the first stroke makes the layer one's own", edits.ids("country.woods").size() == there + 1)
	var name: String = edits.ids("country.woods").back()
	ok("an outline drawn by hand has few corners", points(name).size() in range(4, 20))
	ok("as one step", edits.undo_text().contains("wood") or edits.undo_text().contains("Wood"))
	await t._wait(1.0)
	ok("then the land is worked out anew", "survey" in t.game.heard and not w.view.stale)
	await t.key(KEY_Z, true)
	ok("one undo gives all of it back to the code", not desk.is_drawn("country.woods") and desk.ids("country.woods").size() == there)
	await t.key(KEY_Y, true)
	await layer("country.woods")
	await t.push("Wood")
	var woods: int = edits.ids("country.woods").size()
	await t.drag([on(100, 200), on(130, 205), on(180, 212), on(220, 220)])
	var across: String = edits.ids("country.woods").back()
	ok("a pull straight across gives a round one, as long as the pull", edits.ids("country.woods").size() == woods + 1 and absf(desk.map_data.bounds_of("country.woods", edits.entry(across)).size.x - 120.0) < 25.0
		and desk.map_data.bounds_of("country.woods", edits.entry(across)).size.y > 50.0)
	await t.shot("13-round-wood")
	await t.key(KEY_Z, true)
	await escape(2)
	await layer("country.towns")
	var town: String = desk.ids("country.towns")[0]
	var c: Vector2 = desk.map_data.middle_of("country.towns", desk.entry(town))
	await look(c.x, c.y, 0.8)
	var tall: float = w.view.size.y
	await t.drag([on(c.x, c.y), on(c.x + 60, c.y + 40)])
	ok("the map keeps its size while something is pulled, however long the hint is", w.view.size.y == tall)
	var moved: bool = desk.is_drawn("country.towns") and desk.map_data.middle_of("country.towns", edits.entry(town)).distance_to(c + Vector2(60, 40)) < 4.0
	ok("a town of the code can be dragged right away" + ("" if moved else ": %s" % [[town, c, desk.entry(town), desk.chosen, desk.tool, w.hand.doing, w.view.centre, w.view.zoom, w.view.size, t.get_window().size, on(c.x, c.y), w.hand.pointer, desk.locked, edits.undo_text(), w._sheet != null, w._toast_text.text]]), moved)
	await t._wait(0.9)
	await t.shot("13-land")
	ok("the rest can be kept as it is", await t.push(say("land.all")) and desk.is_all_drawn() and t.button(say("land.all")) == null)
	await t._wait(0.9)
	await layer("country.roads")
	var roads: int = edits.ids("country.roads").size()
	await t.push("Road")
	await t.click(on(c.x + 60, c.y + 40))
	await t.click(on(c.x - 100, c.y + 120))
	await t.click(on(c.x - 200, c.y + 100))
	await t.key(KEY_ENTER)
	ok("a road is drawn", edits.ids("country.roads").size() == roads + 1)
	await layer("country.plateaus")
	await t.push("Plateau")
	await look(-300, -250, 0.8)
	for p in [[-420, -330], [-300, -350], [-250, -260], [-330, -200], [-430, -240]]:
		await t.click(on(p[0], p[1]))
	await t.click(on(-420, -330))
	var hill: String = edits.ids("country.plateaus").back()
	ok("a click on the first corner closes an outline", points(hill).size() == 5)
	ok("it has a ramp from the start", edits.entry(hill).ramps.size() == 1)
	await t.push(say("ramp.add"))
	ok("and gets another", edits.entry(hill).ramps.size() == 2)
	await t._wait(0.9)
	await t.shot("14-high-ground")
	ok("giving a layer back", await t.push(say("land.back")) and not desk.is_drawn("country.plateaus"))
	await escape(2)
	w.view.fit(w.view.whole(), 24.0)
	await t.shot("15-whole")


# --- Left and right ------------------------------------------------------------------------------

## A river that gets wider on its way.
func _rivers() -> void:
	await layer("country.rivers")
	if desk.ids("country.rivers").is_empty():
		return
	desk.own("country.rivers")
	var river: String = edits.ids("country.rivers")[0]
	desk.choose([river])
	await t._wait(0.2)
	desk.set_fields({"width": 12})
	desk.set_fields({"mouth": 26})
	await t._wait(0.2)
	ok("a river may end wider than it begins", edits.entry(river).mouth == 26 and desk.map_data.width_of("country.rivers", edits.entry(river)) == 26.0)
	ok("and that is no problem", not w.found.any(func(f: Dictionary) -> bool: return f.level == "error"))
	for look_ in ["Reeds", "Stones"]:
		await t.push(look_)
		await t.shot("18-river-" + look_.to_lower())
	ok("its banks can be chosen", edits.entry(river).get("banks") == "stones")
	await t.key(KEY_Z, true)
	await t.key(KEY_Z, true)
	w.view.fit(w.view.whole(), 24.0)
	await t.shot("18-river")
	for i in 2:
		await t.key(KEY_Z, true)
	ok("undone, it is as wide everywhere", not edits.entry(river).has("mouth"))
	await escape(2)


## What grows somewhere, also across a wood.
func _fields() -> void:
	await layer("country.fields")
	var woods: bool = desk.is_drawn("country.woods")
	var wood: Array = desk.map_data.points_of("country.woods", desk.entry(desk.ids("country.woods")[0]))
	var free: Vector2 = desk.map_data.bounds_of("country.woods", desk.entry(desk.ids("country.woods")[0])).get_center()
	ok("there is a wood for a field to open", wood.size() > 2)
	await look(free.x, free.y, 1.4)
	await t.push("Ploughed field")
	await t.drag([on(free.x - 30, free.y - 25), on(free.x, free.y), on(free.x + 40, free.y + 25)])
	var gap: String = edits.ids("country.fields").back() if not edits.ids("country.fields").is_empty() else ""
	ok("a pull is a rectangle", gap != "" and edits.entry(gap).outline.size() == 4 and edits.entry(gap).kind == "ploughed" \
		and is_equal_approx(desk.map_data.bounds_of("country.fields", edits.entry(gap)).size.x, 70.0))
	ok("nothing happens to the wood itself", desk.is_drawn("country.woods") == woods)
	await t.push("Stubble field")
	for p in [Vector2(60, -40), Vector2(170, -60), Vector2(190, 30), Vector2(70, 50)]:
		await t.click(on(free.x + p.x, free.y + p.y))
	await t.click(on(free.x + 90, free.y), MOUSE_BUTTON_RIGHT)
	var field: String = edits.ids("country.fields").back()
	ok("corner by corner is a field of any shape", field != gap and edits.entry(field).outline.size() == 4 and edits.entry(field).kind == "stubble")
	await escape(2)
	await t.drag([on(free.x + 200, free.y), on(free.x + 201, free.y + 1)])
	ok("without a tool nothing new is drawn", edits.ids("country.fields").size() == 2)
	await t._wait(0.2)
	await t.shot("17-fields")
	await t.click(on(free.x + 120, free.y))
	ok("a click on a field chooses it", desk.chosen == [field])
	await t._wait(0.1)
	await t.shot("17-field-chosen")
	await escape(2)
	for i in 2:
		edits.undo()
	ok("two undos take both away", edits.ids("country.fields").is_empty())


# The ready-made pieces of land, each on a spot of its own, turned, and taken back in one step.
func _ready_land() -> void:
	var had: Vector2 = w.view.centre
	await t.push(say("list.pieces"))
	await t._wait(0.3)
	(w._list.get_parent() as ScrollContainer).scroll_vertical = 100000
	await t._wait(0.3)
	await t.shot("12-land-list")
	var i := 0
	for one in desk.pieces.list(w.home.path_join("pieces")):
		var piece: Dictionary = desk.pieces.read(one.file).piece
		if not piece.has("country"):
			continue
		await look(-120, 200, 0.8)
		var before: Dictionary = edits.scenario.map.duplicate(true)
		w.hand.hold_copy(piece)
		await t.move_to(on(-220, 280))
		ok("%s is seen beforehand" % one.name, not w.hand.placing.edits.ids().is_empty())
		await t.key(KEY_R)
		await t.click(on(-220, 280))
		var all := 0
		var there := 0
		for layer_ in piece.country:
			all += piece.country[layer_].size()
			there += desk.chosen.filter(func(id: String) -> bool: return desk.layer_of(id) == "country." + layer_).size()
		ok("%s is placed whole: %s" % [one.name, edits.why], there == all and all > 0)
		await escape(2)
		w.hills.finish()
		await t._wait(0.4)
		await t.shot("12-land-%d" % i)
		await t.key(KEY_Z, true)
		ok("and goes with one undo", edits.scenario.map == before)
		i += 1
	ok("there are seven or more of them", i >= 7)
	await t.push(say("list.things"))
	await escape(2)
	w.view.go_to(had)


func _lakes() -> void:
	await layer("country.lakes")
	var had: Vector2 = w.view.centre
	var free := Vector2(-300, 250)
	for p in [Vector2(-300, 250), Vector2(300, 300), Vector2(-320, -300), Vector2(330, -320), Vector2(0, 380)]:
		if not _something_near(p, 130.0):
			free = p
			break
	await look(free.x, free.y, 1.2)
	await t.push("Lake")
	ok("the brush for lakes has only a width", w._side_box.visible and w._brush_pulls.has("width") and w._brush_pulls.width.visible)
	await t.move_to(on(free.x, free.y))
	w.hand.input(_wheel(true, false))
	ok("Shift and the wheel make it wider", desk.brush_value("width") == 110.0)
	w.hand.input(_wheel(false, true))
	ok("Ctrl and the wheel do nothing here", desk.brush_value("width") == 110.0 and desk.brush_value("height") == 0.0)
	var before: int = edits.ids("country.lakes").size()
	await t.click(on(free.x, free.y))
	var lake: String = edits.ids("country.lakes").back() if edits.ids("country.lakes").size() > before else ""
	ok("one click is a round lake", lake != "" and edits.entry(lake).points.size() == 1 and edits.entry(lake).width == 110)
	await t.push("Marsh")
	await t.drag([on(free.x + 60, free.y + 90), on(free.x + 100, free.y + 110), on(free.x + 150, free.y + 100), on(free.x + 190, free.y + 130)])
	var marsh: String = edits.ids("country.lakes").back()
	ok("a pull is a long marsh", marsh != lake and edits.entry(marsh).kind == "marsh" and edits.entry(marsh).points.size() > 1)
	var half: float = w.view.half
	await look(-half, free.y, 1.0)
	await t.drag([on(-half - 120, free.y - 40), on(-half - 60, free.y - 20), on(-half + 20, free.y), on(-half + 60, free.y + 10)])
	var edge: String = edits.ids("country.lakes").back()
	ok("one that begins beside the map begins at its edge: %s" % [edits.entry(edge).get("points")], edge != marsh and edits.entry(edge).points[0][0] == -half)
	w.undo()
	ok("and one undo takes it away", not edge in edits.ids("country.lakes"))
	await look(free.x, free.y, 1.2)
	await escape(2)
	await t._wait(0.2)
	await t.shot("16-lakes")
	await t.click(on(free.x - 30, free.y + 10))
	ok("a click on the water chooses the lake", desk.chosen == [lake])
	var hold: Dictionary = w.hand._hill_handles()
	ok("it has arrows for its width, and none for a height", hold.has("wide") and not hold.has("high"))
	var from: Vector2 = w.view.get_global_transform() * hold.wide
	await t._wait(0.1)
	await t.shot("16-lake-chosen")
	await t.drag([from, from.lerp(w.view.get_global_transform() * w.view.to_screen(free), -0.4)])
	ok("a pull there makes it wider", edits.entry(lake).width > 130)
	await t.key(KEY_Z, true)
	ok("and one undo gives that back", edits.entry(lake).width == 110)
	# A road right through it, and the button that leads it around.
	var locked: bool = desk.is_locked("country.roads")
	desk.own("country.roads")
	var road: String = edits.add("country.roads", {"points": [[free.x - 160, free.y + 5], [free.x + 160, free.y + 5]]})
	desk.choose([lake])
	await t._wait(0.2)
	await t.shot("16-lake-road")
	ok("a road in the water is noticed", not locked and desk.roads_around(lake).has(road.get_slice(".", 2)))
	await t.push(desk.say("one.lead_around"))
	ok("the button leads it along the shore", edits.entry(road).points.size() > 2 and desk.roads_around(lake).is_empty())
	await t._wait(0.2)
	await t.shot("16-lake-road-around")
	await t.key(KEY_Z, true)
	ok("and one undo puts it back", edits.entry(road).points.size() == 2)
	edits.remove([road])
	desk.choose([lake])
	await t.key(KEY_DELETE)
	desk.choose([marsh])
	await t.key(KEY_DELETE)
	ok("both can be deleted", edits.ids("country.lakes").size() == before)
	await escape(2)
	w.view.go_to(had)


## Raising and cutting the land with the brush, and shaping what is there.
func _fords() -> void:
	await layer("country.fords")
	var had: Vector2 = w.view.centre
	var river: Array = desk.map_data.waters(edits.scenario.get("map", {}), w.view.survey)
	ok("the map has a river", not river.is_empty())
	if river.is_empty():
		return
	var line: PackedVector2Array = river[0].points
	var spot := line[line.size() / 2]
	await look(spot.x, spot.y, 1.2)
	await t.push("Ford")
	var before: int = edits.ids("country.fords").size()
	var dry := spot + (line[line.size() / 2 + 1] - spot).orthogonal().normalized() * 90.0
	await t.click(on(dry.x, dry.y))
	ok("a ford needs its river", edits.ids("country.fords").size() == before)
	await t.click(on(spot.x + 2, spot.y + 2))
	var ford: String = edits.ids("country.fords").back() if edits.ids("country.fords").size() > before else ""
	ok("one click on the water is a ford", ford != "" and desk.map_data.fords_of(edits.scenario.map, w.view.survey).size() == before + 1)
	ok("the rivers still come from where they came from", not desk.is_drawn("country.rivers") or edits.ids("country.rivers").size() > 0)
	await escape(1)
	await t._wait(0.2)
	await t.shot("15-ford")
	desk.choose([ford])
	await t._wait(0.2)
	await t.shot("15-ford-chosen")
	var little: Control = w._little_map(edits.scenario, false)
	little.position = Vector2(400, 300)
	little.size = Vector2(300, 200)
	little.find = func(_of: Dictionary) -> Dictionary: return w.view.survey
	w.view.add_child(little)
	ok("a small map knows its own rivers, so the ford is drawn there, too", await _until(func() -> bool: return little.map != null and not little.map.symbols.ford_of(edits.entry(ford)).is_empty()))
	little.free()
	# Below a briefing the ground goes on past the edge of the map, and what leaves the map goes on with it.
	little = w._little_map(edits.scenario, false)
	little.position = Vector2(400, 300)
	little.size = Vector2(300, 200)
	little.with_works = false
	little.find = func(_of: Dictionary) -> Dictionary: return w.view.survey
	w.view.add_child(little)
	await _until(func() -> bool: return little.map != null)
	var half: float = w.view.half
	var ends := []
	for thing in little._things.filter(func(one: Array) -> bool: return one[1] in ["country.roads", "country.rivers"]):
		var drawn: PackedVector2Array = desk.map_data.points_of(thing[1], thing[2])
		ends.append_array([drawn[0], drawn[-1]])
	var far := func(p: Vector2) -> float: return maxf(absf(p.x), absf(p.y))
	ok("below a sketch no road or river stops at the edge of the map", ends.any(func(p: Vector2) -> bool: return far.call(p) > half * 2.0) and not ends.any(func(p: Vector2) -> bool: return absf(far.call(p) - half) < 20.0))
	ok("and the mission itself keeps its own", w.view.survey.country.rivers.values().all(func(r: Dictionary) -> bool: return desk.map_data.points_of("country.rivers", r).size() < 1 or far.call(desk.map_data.points_of("country.rivers", r)[-1]) < half * 1.5))
	little.free()
	await escape(2)
	desk.choose([ford])
	await t.key(KEY_DELETE)
	ok("and it can be deleted", edits.ids("country.fords").size() == before)
	await escape(2)
	w.view.go_to(had)


func _hills() -> void:
	await layer("country.hills")
	ok("an empty row of the land has its first tool in the hand", desk.tool.kind == "hill")
	var had: Vector2 = w.view.centre
	await look(-300, 250, 0.9)
	var free := Vector2(-300, 250)
	for p in [Vector2(-300, 250), Vector2(300, 300), Vector2(-320, -300), Vector2(330, -320), Vector2(0, 380)]:
		if not _something_near(p, 130.0):
			free = p
			break
	await look(free.x, free.y, 0.9)
	await t.push("Hill")
	ok("the brush has its settings beside it", w._side_box.visible and w._brush_pulls.size() == 3)
	await t.move_to(on(free.x, free.y))
	w.hand.input(_wheel(true, false))
	ok("Shift and the wheel make it wider", desk.brush_value("width") == 150.0 and w._brush_pulls.width.value == 150.0)
	w.hand.input(_wheel(false, true))
	ok("Ctrl and the wheel make it higher", desk.brush_value("height") == 13.0)
	await t.click(on(free.x, free.y))
	var hill: String = edits.ids("country.hills").back() if not edits.ids("country.hills").is_empty() else ""
	ok("one click is a round hill", hill != "" and points(hill).size() == 1 and edits.entry(hill).width == 150)
	w.hills.finish()
	ok("the land is high there", w.hills.height(free) > 9.0)
	await t.shot("14-hill")
	await t.drag([on(free.x - 90, free.y + 60), on(free.x - 60, free.y + 90), on(free.x, free.y + 100), on(free.x + 60, free.y + 80), on(free.x + 100, free.y + 30)])
	var ridge: String = edits.ids("country.hills").back()
	ok("a stroke is a ridge", ridge != hill and points(ridge).size() in range(3, 12))
	ok("and the height of the first stands on the map", w._name_on_map(hill).ends_with(" m"))
	await t.push("Hollow")
	await t.drag([on(free.x, free.y + 150), on(free.x + 5, free.y + 100), on(free.x, free.y + 40)])
	var cut: String = edits.ids("country.hills").back()
	ok("a hollow cuts into it", edits.entry(cut).kind == "hollow")
	w.hills.finish()
	await t.shot("14-hollow")
	var little: Control = w._little_map(edits.scenario, false)
	little.position = Vector2(400, 300)
	little.size = Vector2(300, 200)
	little.show_at(free, 0.6)
	w.view.add_child(little)
	ok("a small map has the hills, too", await _until(func() -> bool: return little.map != null and little.map.hills != null and little.map.hills.relief != null))
	await t._wait(0.1)
	await t.shot("14-little")
	little.free()
	w.view.on_ground = true
	w.view.picture_land = {"hills": w.view._hills_now()}
	w.view.refresh()
	await t._wait(0.1)
	await t.shot("14-on-the-field")
	w.view.on_ground = false
	w.view.refresh()
	await escape(1)
	desk.choose([hill])
	await t._wait(0.1)
	var pulls: Dictionary = w.hand._hill_handles()
	var origin: Vector2 = w.view.get_global_transform().origin
	var before: float = edits.entry(hill).height
	await t.drag([origin + pulls.high, origin + pulls.high + Vector2(0, -12), origin + pulls.high + Vector2(0, -21)])
	ok("the arrow in the middle makes it higher", edits.entry(hill).height == before + 7)
	pulls = w.hand._hill_handles()
	await t.drag([origin + pulls.wide, origin + pulls.wide + (pulls.wide - pulls.other).normalized() * 18.0])
	ok("the one at the side makes it wider", edits.entry(hill).width == 190)
	await t.key(KEY_Z, true)
	ok("one undo for one pull", edits.entry(hill).width == 150)
	await t.drag([on(free.x + 10, free.y + 10), on(free.x + 40, free.y + 10)])
	ok("a hill is moved by its middle", absf(points(hill)[0][0] - free.x - 30.0) <= 5.0)
	await t._wait(0.2)
	w.hills.finish()
	await t.shot("14-hill-chosen")
	for i in 7:
		await t.key(KEY_Z, true)
	w._process(0.0)
	w.hills.finish()
	ok("undone, the land is flat again", w.hills.relief == null and edits.ids("country.hills").is_empty())
	w.view.fit(w.view.whole(), 24.0)
	await layer("country.hills")
	await t.push("Roll hills")
	var rolled: Array = edits.ids("country.hills")
	ok("one press lays hills all over the map", rolled.size() > 2)
	await t._wait(0.3)
	w.hills.finish()
	await t.shot("14-rolled")
	w.check()                    # on a slow computer it may not have come to it yet
	var against: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("country.hills"))
	for f: Dictionary in against:
		print("        ", f.raw, " ", edits.entry(f.id))
	ok("and none is a problem", against.is_empty())
	edits.change(rolled[0], {"height": 9.5})
	var others: Array = desk.ids("country.hills").slice(1).map(func(id: String) -> Array: return points(id))
	await t.push("Many")
	await t.push("Roll hills")
	ok("another press takes others, and leaves what was changed", edits.entry(rolled[0]).height == 9.5 and edits.ids("country.hills").size() > 2 \
		and not edits.ids("country.hills").any(func(id: String) -> bool: return points(id) in others))
	await t.key(KEY_Z, true)
	ok("one undo for a roll", edits.ids("country.hills").size() == rolled.size())
	for i in 2:
		await t.key(KEY_Z, true)
	ok("and all are gone again", edits.ids("country.hills").is_empty())
	await escape(2)
	w.view.go_to(had)


func _something_near(p: Vector2, room: float) -> bool:
	for which in ["country.towns", "country.roads", "country.rivers", "country.starts"]:
		for id in desk.ids(which):
			if desk.map_data.distance_to(which, desk.entry(id), p) < room:
				return true
	return false


func _wheel(shift: bool, ctrl: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	event.shift_pressed = shift
	event.ctrl_pressed = ctrl
	event.position = w.hand.pointer
	return event


func _layers_and_details() -> void:
	await look(0, 0, 1.6)
	await layer("works")
	desk.show_layer("works", false)
	await t.click(on(-70, -5))
	ok("what is hidden can't be chosen", desk.chosen.is_empty())
	desk.show_layer("works", true)
	desk.lock_layer("works", true)
	await t.click(on(-70, -5))
	ok("nor what is locked", desk.chosen.is_empty())
	desk.lock_layer("works", false)
	await t.click(on(-70, -5))
	await t.push(say("one.lock"))
	ok("one thing can be locked", edits.entry("works.trench_1").get("locked") == true)
	await t.key(KEY_DELETE)
	ok("then it can't be deleted", edits.entry("works.trench_1") != null)
	await t.push(say("one.lock"))
	ok("and unlocked", not edits.entry("works.trench_1").has("locked"))
	await t.push("Zigzag")
	ok("the panel sets a field", edits.entry("works.trench_1").shape == "zigzag")
	desk.change_kind("wire")
	ok("another kind leaves out what it doesn't know", edits.entry("works.trench_1").kind == "wire" and not edits.entry("works.trench_1").has("shape") and edits.entry("works.trench_1").side == "west")
	await t.key(KEY_Z, true)
	var name: LineEdit = w._details._all.find_children("*", "LineEdit", true, false)[0]
	await t.click(name.get_global_rect().get_center())
	name.select_all()
	await t.write("Front line")
	await t.key(KEY_ENTER)
	ok("it can be renamed", edits.entry("works.front_line") != null and desk.chosen == ["works.front_line"])
	name = w._details._all.find_children("*", "LineEdit", true, false)[0]
	ok("and is called in the field as in the list", name.text == "Front line" and t.button("Front line") != null)
	await t.key(KEY_Z, true)
	await t.key(KEY_A, true)
	ok("Ctrl+A chooses the layer", desk.chosen.size() == edits.ids("works").size())
	await t.push("East")
	ok("a field is set on all of them", edits.ids("works").all(func(id: String) -> bool: return edits.entry(id).side == "east"))
	await t.shot("16-many")
	await t.key(KEY_Z, true)
	w._find.text = "gun"
	w._fill_list()
	ok("names can be searched", w._list.get_child_count() >= 1 and w._list.get_child_count() < 4)
	w._find.text = ""
	w._fill_list()
	await escape(2)


## "Sight": what lies open to the mouse, to a group and to a trench. A new house gets in the way at once.
func _sight() -> void:
	desk.edits.remove(desk.ids("groups"))          # another part fills the map with as many as there may be
	w.view.fit(Rect2(-250, -190, 500, 380), 0.0)
	desk.choose([])
	await t.key(KEY_L)
	ok("L switches it on", w.eyes.on and w._sight.button_pressed)
	await t.move_to(on(-40, -60))
	await _until(func() -> bool: return w.eyes._far.size() == 1)
	await t.shot("sight-mouse")
	ok("it looks from the spot under the mouse", w.eyes._far.size() == 1 and w.eyes._far.keys()[0].distance_to(Vector2(-40, -60)) < 2.0)
	var n: String = w.mission.add("groups", {"side": "west", "units": ["rifles"], "at": [-150, 0]}, "guard")
	desk.choose([n])
	await t.move_to(on(60, -90))
	await _until(func() -> bool: return w.eyes._far.has(Vector2(-150, 0)))
	var before: PackedFloat32Array = w.eyes._far.get(Vector2(-150, 0), PackedFloat32Array())
	ok("or from the chosen group", before.size() == 360)
	await t.shot("sight-group")
	var house: String = desk.edits.add("buildings", {"kind": "farm", "at": [-120, 0], "size": [12, 12], "facing": 0, "floors": 1, "seed": 3})
	desk.choose([n])
	await _until(func() -> bool: return absf(float(w.eyes._far.get(Vector2(-150, 0), [0.0])[0]) - 24.0) < 0.1)
	var after: PackedFloat32Array = w.eyes._far.get(Vector2(-150, 0), PackedFloat32Array())
	ok("a new house is in the way at once", after.size() == 360 and absf(after[0] - 24.0) < 0.1 and before[0] > 30.0)
	desk.edits.undo()
	desk.edits.undo()
	ok("and is out of the way once it is taken back", edits.entry(house) == null and await _until(func() -> bool:
		return w.eyes.ground.houses.all(func(h: Dictionary) -> bool: return not h.box.has_point(Vector2(-120, 0)))))
	ok("a trench looks from several spots", w.eyes._along(PackedVector2Array([Vector2(0, 0), Vector2(180, 0)])) == [Vector2(30, 0), Vector2(90, 0), Vector2(150, 0)] and house != "")
	for at in [[-150, 0], [-120, 130], [150, 120]]:
		w.mission.add("groups", {"side": "east", "units": ["rifles"], "at": at}, "foe")
	await t.push("East")
	ok("a whole side can look at once", await _until(func() -> bool: return w.eyes._far.size() == 3))
	await t.shot("sight-side")
	for i in 3:
		desk.edits.undo()
	await t.key(KEY_L)
	ok("and L switches it off", not w.eyes.on)
	var area: String = w.mission.add("places", {"name": "Clearing", "at": [-40, -60], "radius": 30}, "clearing")
	desk.choose([area])
	await t._wait(0.2)
	var told: String = w.eyes.in_words(Vector2(-40, -60))
	ok("an area says how it lies: %s" % told, told != "" and w.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == told))
	await t.shot("sight-words")
	desk.edits.undo()


## Things that lie on top of each other, by name and with Alt.
func _what_lies_below() -> void:
	desk.edits.remove(desk.ids("groups") + desk.ids("places"))
	w.set_work("mission")
	w.view.fit(Rect2(-250, -190, 500, 380), 0.0)
	var large: String = w.mission.add("places", {"at": [0, 120], "radius": 90}, "large")
	var small: String = w.mission.add("places", {"at": [10, 120], "radius": 40}, "small")
	var group: String = w.mission.add("groups", {"side": "west", "units": ["rifles"], "at": [10, 120]}, "on_top")
	await t.click(on(10, 120))
	ok("the topmost comes first", desk.chosen == [group])
	var alt := func() -> void:
		await t.press(on(10, 120), true, MOUSE_BUTTON_LEFT, false, false, true)
		await t.press(on(10, 120), false, MOUSE_BUTTON_LEFT, false, false, true)
	var seen := []
	for i in 3:
		await alt.call()
		seen.append(desk.chosen[0] if desk.chosen.size() == 1 else "")
	ok("Alt goes down one by one, the smaller area first, and round again %s" % [seen], seen == [small, large, group])
	await t.click(on(10, 120), MOUSE_BUTTON_RIGHT)
	await t.shot("menu-here")
	ok("the menu names the others", t.button(desk.title_of(small)) != null and t.button(desk.title_of(large)) != null)
	await t.push(desk.title_of(large))
	ok("and takes one of them in hand", desk.chosen == [large] and w._menu == null)
	w.set_work("map")
	var road: Array = desk.ids("country.roads").filter(func(id: String) -> bool: return desk.is_land(desk.layer_of(id)))
	ok("on the map side the land counts, too, and nothing of the mission", desk.things_here(desk.map_data.middle_of("country.roads", desk.entry(road[0])), 5.0).any(func(id: String) -> bool: return desk.is_land(desk.layer_of(id))) and not desk.things_here(Vector2(10, 120), 5.0).has(group))
	for i in 3:
		desk.edits.undo()


func _measuring() -> void:
	w.set_work("mission")
	desk.choose([])
	w.view.fit(Rect2(-250, -190, 500, 380), 0.0)
	var before := JSON.stringify(desk.edits.scenario)
	await t.key(KEY_N)
	await t.click(on(-100, 0))
	await t.click(on(0, 0))
	await t.move_to(on(0, 80))
	ok("a click sets a point and chooses nothing", w.hand.tape.size() == 2 and desk.chosen.is_empty())
	ok("the line below the map says how to end it", w._hint.text == say("hint.measure"))
	await t.shot("measure")
	await t.key(KEY_BACKSPACE)
	ok("Backspace takes one back", w.hand.tape.size() == 1)
	await t.click(on(0, 80), MOUSE_BUTTON_RIGHT)
	ok("a right click ends it without a menu", not w.hand.measuring and w._menu == null and w._hint.text != say("hint.measure"))
	await t.click(on(0, 80), MOUSE_BUTTON_RIGHT)
	await t.push(say("menu.measure"))
	ok("it can begin at a spot", w.hand.tape.size() == 1 and w.hand.tape[0].distance_to(Vector2(0, 80)) < 2.0)
	await t.key(KEY_ESCAPE)
	ok("times are in words", desk.time_for(60.0) == "20 to 35 s on foot" and desk.time_for(500.0) == "3 to 5 min on foot" and desk.time_for(600.0, true) == "2 min in a vehicle")
	ok("Esc ends it, too, and nothing was changed", not w.hand.measuring and JSON.stringify(desk.edits.scenario) == before)


func _as_it_was() -> void:
	var find: Callable = w.find_survey
	var asked := []
	var survey: Dictionary = desk.survey.duplicate(true)
	w.find_survey = func(map: Dictionary) -> Dictionary:
		asked.append(map)
		return survey
	w.set_work("map")
	desk.choose([])
	await t._wait(0.2)
	var before := JSON.stringify(desk.edits.scenario)
	await t.press_key(KEY_O, true)
	await _until(func() -> bool: return w._before != null and w._before.map != null)
	ok("holding O shows the map of the code alone", w._before != null and not w._before.is_empty() and not asked.is_empty() and not asked.any(func(map: Dictionary) -> bool: return map.has("country") or map.has("buildings") or map.has("changes")))
	ok("at the same place and as large", w._before.map.centre == w.view.centre and w._before.map.zoom == w.view.zoom)
	await t.shot("before")
	await t.press_key(KEY_O, false)
	ok("letting go shows the maker's again", w._before == null and JSON.stringify(desk.edits.scenario) == before)
	w.find_survey = func(_map: Dictionary) -> Dictionary: return {}
	await t.key(KEY_O)
	ok("without a copy it says so", w._before == null and w._toast_text.text == say("before.none"))
	w.find_survey = find


func _small_map() -> void:
	desk.choose([])
	w.view.fit(w.view.whole(), 24.0)
	await t._wait(0.1)
	ok("with the whole map in sight there is no small one", not w._overview.visible)
	w.view.zoom = 3.0
	w.view.refresh()
	w.view.go_to(Vector2(0, 0))
	await t._wait(0.3)
	ok("close up there is", w._overview.visible)
	await t.shot("small-map")
	var before: float = w.view.zoom
	await t.click(w._overview.get_global_rect().get_center() + Vector2(-30, 40))
	ok("a click on it goes there and changes nothing else", w.view.centre.x < -50.0 and w.view.centre.y > 50.0 and w.view.zoom == before and desk.chosen.is_empty())
	await t.click(w._overview.global_position + w._overview._cross().get_center())
	await t._wait(0.1)
	ok("its cross puts it away", not w._overview.visible and w._toast_text.text == say("foot.overview_back"))
	w.show_overview(true)
	await t._wait(0.1)
	ok("and it comes back", w._overview.visible)
	w._overview_wish = null


## A picture of the battlefield from above, made up here, and what was drawn since.
func _picture() -> void:
	var photos: RefCounted = t._part("format/photos.gd").new()
	photos.atlas = t._part("format/atlas.gd").new()
	photos.atlas.setup(desk.map_data, OS.get_user_data_dir().path_join("pictures_try"))
	w.ground.find = photos.find
	w.ground.read = photos.read
	w._choose_look("field")
	ok("without a picture the map stays as it was, and there is a way to one", w._sheet != null and not w.view.on_ground and w.symbols.game_look)
	await t.push(say("foot.picture_later"))
	var map: Dictionary = desk.edits.scenario.map
	var made := Image.create_empty(1024, 1024, false, Image.FORMAT_RGB8)
	made.fill(Color(0.42, 0.45, 0.3))
	made.fill_rect(Rect2i(0, 0, 512, 512), Color(0.5, 0.5, 0.36))
	ok("one is wanted", not photos.has(map))
	photos.atlas.keep(map, desk.survey)
	photos.keep(map, made)
	ok("and then not any more", photos.has(map))
	photos.finish()
	w.hear({"m": "pictured"})
	for i in 200:
		await t._wait(0.02)
		if w.view.picture != null:
			break
	ok("the map shows it", w.view.on_ground and w.view.picture != null and w.view.picture.get_width() == 1024)
	await t.shot("look-field")
	var roads: Array = desk.ids("country.roads")
	var steps: int = desk.edits._done.size()
	desk.own("country.roads")
	desk.edits.remove([roads[0]])
	desk.edits.add("country.roads", {"points": [[-200, -200], [0, -120], [220, -180]], "width": 8})
	await t._wait(0.1)
	ok("other land than in the picture still has it", w.view.on_ground)
	await t.shot("look-field-changed")
	while desk.edits._done.size() > steps:
		desk.edits.undo()
	var path: String = photos.find(map).path
	for wrong in [PackedByteArray(), "RIFFxxxxWEBPVP8 ".to_ascii_buffer(), "GIF89a".to_ascii_buffer()]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		wrong.resize(64)
		f.store_buffer(wrong)
		f.close()
		ok("a damaged file is no picture", photos.read(path) == null)
	DirAccess.remove_absolute(path)
	w._choose_look("game")


## The two looks of the land, and the lines of heights that come with a map of the game.
func _looks() -> void:
	ok("the land looks as on Defilade's maps at first", w.symbols.game_look and not w.symbols._relief_in(desk.survey).lines.is_empty())
	await t.shot("look-game")
	w._choose_look("drawing")
	await t._wait(0.05)
	ok("one press makes it a drawing", not w.symbols.game_look and t.game.heard.back() == "map_look")
	await t.shot("look-drawing")
	w._choose_look("game")
	ok("and another one brings it back", w.symbols.game_look)
	await _picture()
	for strange in [null, 5, "", "AAAA", "A".repeat(50000)]:
		ok("no heights in %s" % str(strange).left(6), w.symbols._relief_in({"relief": strange}).is_empty())
	# A ring around a hill, a line that leaves the map, and a level that only just is there.
	var hill := PackedByteArray()
	for i in 100:
		hill.append(int(250.0 - 40.0 * Vector2(i % 10 - 4.5, i / 10 - 4.5).length()) if i % 10 < 9 else 0)
	var lines: Array = w.symbols.height_lines(hill, 10)
	ok("height lines are whole", lines.size() >= 4 and lines.all(func(l: Array) -> bool: return l[0].size() > 1 and Rect2(-1.01, -1.01, 2.02, 2.02).encloses(l[1])))
	ok("a hill has a ring around it", lines.any(func(l: Array) -> bool: return l[0].size() > 4 and l[0][0] == l[0][-1]))


func _undo_everything() -> void:
	var now := JSON.stringify(edits.scenario)
	var steps := 0
	while edits.can_undo():
		await t.key(KEY_Z, true)
		steps += 1
	ok("%d steps back lead to an empty scenario" % steps, steps > 20 and edits.scenario.map == {"code": ""})
	# There may be more to redo than was there at first.
	for i in steps:
		await t.key(KEY_Y, true)
	ok("and forward to the same as before", JSON.stringify(edits.scenario) == now)



func _problems() -> void:
	await escape(2)
	await look(0, 0, 1.6)
	var c: Array = desk.survey.houses[1].at
	edits.add("buildings", {"kind": "farm", "at": c, "size": [10, 9], "facing": 0, "floors": 1, "seed": 3})
	edits.add("works", {"kind": "gun_nest", "at": [5000, 0], "facing": 0})
	await t._wait(0.7)
	ok("mistakes are found by themselves", w.found.size() >= 2)
	w.view.go_to(Vector2(300, 300))
	var first: Dictionary = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("works.gun_nest"))[0]
	w._go_to_problem(first)
	await t._wait(0.1)
	ok("a click on one leads there", desk.chosen == [first.id])
	var house := "buildings.farm"
	# The check goes on beside the window, so a busy computer needs longer.
	for i in 60:
		if w.found.any(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("buildings.")):
			break
		await t._wait(0.05)
	var in_a_house: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("buildings."))
	ok("a house in a house has a way out: %s" % [in_a_house], not in_a_house.is_empty() and not w.mend.ways(in_a_house[0]).is_empty())
	if not in_a_house.is_empty():
		house = in_a_house[0].id
		var began := Time.get_ticks_msec()
		w.mend.ways(in_a_house[0])[0][1].call()
		var took := Time.get_ticks_msec() - began
		w.check()
		var stands: Array = desk.entry(house).at
		ok("it goes to the nearest free ground, %.0f m away, in %d ms" % [Vector2(stands[0] - c[0], stands[1] - c[1]).length(), took], not w.found.any(func(f: Dictionary) -> bool: return f.get("id") == house and f.level != "note") and took < 1000)
		edits.undo()
		ok("and back in one step", desk.entry(house).at == c or Vector2(desk.entry(house).at[0] - c[0], desk.entry(house).at[1] - c[1]).length() < 0.2)
		w.check()
		desk.choose([first.id])
	await look(c[0], c[1], 2.4)
	await t.shot("17-problems")
	await t.push(say("top.walk"))
	ok("with mistakes, walking asks first", w._sheet != null and w.mode == "map")
	await t.shot("18-ask")
	await escape()
	await t.key(KEY_Z, true)
	await t.key(KEY_Z, true)
	await t._wait(0.6)


# --- Files ---------------------------------------------------------------------------------------

func _files() -> void:
	var before := JSON.stringify(edits.scenario)
	w.keep()
	ok("a copy is kept before the first save", w.files.kept_new().size() == 1)
	await t.key(KEY_S, true)
	ok("Ctrl+S saves", w.is_saved() and w.files.is_mine() and w.files.kept_new().is_empty())
	var folder: String = w.files.folder
	var name: String = w.files.name
	ok("as a pack of its own", name == "my_first_scenario" and FileAccess.file_exists(folder.path_join("mod.json")) and FileAccess.file_exists(folder.path_join("pack.json")))
	w.begin.open()
	await t._wait(0.1)
	ok("the next one isn't called the first", w._sheet.find_children("*", "LineEdit", true, false)[0].text == say("start.new"))
	w._drop_sheet()
	await t.push(say("top.files"))
	await t._wait(0.1)
	ok("it is on the first page", w.files.own().size() == 1 and t.button("My first scenario") != null)
	var all: Array = w._empty.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c.get_script() == w.scripts.little_map)
	var little: Control = all[0]
	ok("with a small map of it", await _until(func() -> bool: return little.map != null) and little.map.size == little.size and little._groups().size() == edits.scenario.get("groups", {}).size())
	var of_examples := all.slice(1)
	var few: Array = w.symbols.sides
	w.symbols.sides = []             # as when the editor has just been opened
	var red: Control = w._little_map({"map": edits.scenario.map, "sides": {"red": {"led_by": "ai"}, "blue": {"led_by": "players"}}}, true)
	w._empty.add_child(red)
	ok("a small map has the colours of its own sides", await _until(func() -> bool: return red.map != null) and red.map.symbols.sides == ["blue", "red"])
	red.free()
	w.symbols.sides = few
	var broken: Control = w._little_map({"map": {"code": 5, "country": {"roads": {"a": 7, "b": {"points": "x"}}}, "works": {"c": {"at": [NAN, 1]}}}, "groups": {"d": 3, "e": {"at": "nowhere"}}, "places": [], "sides": 4}, true)
	w._empty.add_child(broken)
	ok("a damaged one has none", await _until(func() -> bool: return not broken.is_processing()) and broken.is_empty() and broken.map == null)
	broken.free()
	ok("examples don't show where anybody waits", not of_examples.is_empty() and of_examples.all(func(c: Control) -> bool: return not c.with_groups))
	var away := ScrollContainer.new()
	away.custom_minimum_size = Vector2(90, 40)
	var far: Control = w._little_map(edits.scenario, true)
	far.position.y = 400
	w._empty.add_child(away)
	away.add_child(VBoxContainer.new())
	away.get_child(0).add_child(Control.new())
	away.get_child(0).get_child(0).custom_minimum_size.y = 300
	away.get_child(0).add_child(far)
	ok("and those out of sight wait until somebody looks", await _until(func() -> bool: return of_examples[0].map != null) and far.is_processing() and far.map == null)
	away.free()
	await t.shot("19-start-with-mine")
	w.open_file(folder, name)
	await t._wait(0.3)
	ok("opened again it is the same", _same(edits.scenario, JSON.parse_string(before)))
	ok("and counts as saved", w.is_saved())
	edits.remove([edits.ids("works")[0]])
	w.keep()
	await t._wait(0.1)
	var kept_works: int = edits.ids("works").size()
	w._mark_saved()
	w.show_start()
	w.open_file(folder, name)
	await t._wait(0.1)
	ok("newer work that wasn't saved is offered", w._sheet != null)
	await t.push(say("kept.take"))
	await t._wait(0.2)
	ok("and taken", edits.ids("works").size() == kept_works and not w.is_saved())
	await t.key(KEY_S, true)
	# An assistant writes the file while it is open here.
	var file := folder.path_join("scenarios/%s.json" % name)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	data.map.works["from_outside"] = {"kind": "foxhole", "side": "west", "at": [10, 30], "facing": 0}
	await t._wait(1.1)
	w.files.writer.save(file, data)
	await t._wait(2.6)
	ok("a change from outside is taken over", edits.entry("works.from_outside") != null)
	await t.key(KEY_Z, true)
	ok("and can be undone", edits.entry("works.from_outside") == null)
	edits.add("craters", {"at": [0, 40], "radius": 3})
	await t.push(say("top.files"))
	ok("leaving asks about changes", w._sheet != null)
	await escape()
	ok("Esc stays", w._sheet == null and w._empty == null)
	w.open_file(t.box.path_join("starters"), "take_the_village", true)
	await t._wait(0.1)
	ok("an example without a map opens as a copy, and asks for one", w._picker != null and not w.files.is_mine())
	await escape()
	w.open_file(t.editor.examples[1], "cold_engine", true)
	await t._wait(0.1)
	ok("one that has a map doesn't ask", w._picker == null and not w.files.is_mine())
	w.view.fit(w._everything())
	await t.shot("20-example")
	ok("its places are shown", desk.ids("places").size() > 3)
	await t.key(KEY_S, true)
	ok("saving it makes a pack of one's own", w.files.is_mine() and w.files.own().size() == 2)
	w.open_file(folder, name)
	await t._wait(0.3)


## The same content, whatever the order and whether 5 is 5.0.
static func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		return a.size() == b.size() and a.keys().all(func(k: Variant) -> bool: return b.has(k) and _same(a[k], b[k]))
	if a is Array and b is Array:
		return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return _same(a[i], b[i]))
	return a == b


func _walk() -> void:
	t.game.heard.clear()
	var steps: int = edits._done.size()
	w.found = []
	w._start_walk()
	ok("walking covers the map while it is built", w.mode == "loading" and w._cover.visible)
	await _until(func() -> bool: return w.mode == "walking" and not w._cover.visible)
	ok("then the middle is free", w.mode == "walking" and not w.view.visible and not w._cover.visible)
	t.game.heard.clear()          # before it goes there, it may ask what the map looks like by now
	await t.shot("21-walking")
	var middle: Vector2 = w.view.get_global_rect().get_center()
	await t.move_to(middle)
	ok("and the mouse gets through to the map", w.get_viewport().gui_get_hovered_control() == null)
	var window: Window = t.get_window()
	var was := [window.size, window.content_scale_mode]
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED        # smaller, not only drawn smaller
	window.size = Vector2i(1280, 720)
	await t._wait(0.3)
	await _until(func() -> bool: return w._play.get_global_rect().end.x <= 1280.0, 3.0)          # the name gives way a picture later
	ok("in a small window, every button is still inside: %s" % w._play.get_global_rect(), w._play.get_global_rect().end.x <= 1280.0 and w._play.get_global_rect().end.x > 1200.0)
	ok("and every switch at the foot, too", w._views_open.visible and w._above_switch.visible and w._panels.get_global_rect().end.x < w._right.get_global_rect().position.x)
	window.size = was[0]
	window.content_scale_mode = was[1]
	await t._wait(0.3)
	desk.pointer_at.emit(Vector2(20, 30))
	await t._wait(0.1)
	ok("where the mouse is stands on the map", w._where.visible and w._where_text.text == "20, 30" and w._stage.get_global_rect().encloses(w._where.get_global_rect()))
	var tile: Vector2 = t.button(say("top.save")).get_global_rect().get_center()
	await t.move_to(tile)
	ok("but not through the window's own parts", w.get_viewport().gui_get_hovered_control() != null)
	await t.push("Foxhole")
	ok("a tool is in the same hand as on the map", desk.tool.layer == "works" and w.in_field() and w.hand.view == w.field_view)
	edits.add("works", {"kind": "foxhole", "side": "west", "at": [0, 0], "facing": 0})
	ok("the walk view hears about changes", "show" in t.game.heard)
	w.hear({"m": "built", "id": edits.ids("works")[0], "state": "refused", "why": "The ground is too wet here."})
	await t._wait(0.5)
	ok("what couldn't be built is a problem", w.found.any(func(f: Dictionary) -> bool: return f.text == "The ground is too wet here."))
	desk.take_tool("", "")
	desk.take_layer("country.roads")
	ok("the land is worked on with the window's own hand", w.in_field() and w.hand.view == w.field_view and not w._again.visible)
	edits.begin("A road")
	desk.own("country.roads")
	var road: String = edits.add("country.roads", {"points": [[0, 0], [60, 10]], "width": 7})
	edits.finish()
	await t._wait(0.1)
	ok("what the ground doesn't show yet can be built again: %s" % edits.why, road != "" and w._again.visible)
	var plan: Node3D = w.field_view.plan_script.new()
	plan.map_data = desk.map_data
	plan.ground = func(_p: Vector2) -> float: return 0.0
	t.add_child(plan)
	plan.built(desk.land().filter(func(one: Array) -> bool: return one[0] != road) + [["country.woods.gone", "country.woods", {"outline": [[0, 0], [40, 0], [40, 40]]}]])
	plan.show_land(desk.land())
	w.field_view._plan = plan
	w._again_text.text = w._what_waits()
	ok("and what waits is named, also what was taken away: %s" % w._again_text.text, w._again_text.text.contains(desk.title_of(road)) and w._again_text.text.contains(say("walk.taken_away", {"what": "Gone"})))
	await t.shot("21-waits")
	await t.key(KEY_L)
	ok("L says where that is shown", w._toast_text.text == say("sight.flat_only"))
	w.field_view._plan = null
	plan.free()
	await t._wait(1.5)
	ok("the game isn't asked about another map while it shows one", not "survey" in t.game.heard)
	w.build_again()
	await t._wait(1.2)
	var asked: int = t.game.heard.find("survey")
	ok("it says how the land lies now, then builds it, and we are back: %s" % [t.game.heard.slice(-6)], asked >= 0 and t.game.heard.rfind("walk") > asked and w.mode == "walking" and not w._again.visible)
	desk.take_layer("country.roads")
	edits.undo()
	await t._wait(0.1)
	ok("after undo the ground shows too much, so it can be built again", w._again.visible)
	edits.redo()
	await t._wait(0.1)
	ok("and after redo it's right", not w._again.visible)
	edits.undo()
	desk.take_layer("works")
	ok("works, too", w.in_field() and w.hand.view == w.field_view)
	w._dry_button.pressed.emit()
	await t._wait(0.3)
	ok("the dry run leads back to the flat map and begins, or says what is missing: %s" % w.mode, w.mode == "dry" or w._sheet != null)
	w.leave_dry_run()
	w._drop_sheet()
	w.set_work("map")
	w._start_walk()
	await t._wait(0.8)
	ok("and from there it goes on in 3D", w.mode == "walking")
	w._saw_whole = false          # whatever the tries before this one had left on the flat map
	await escape(2)
	await t._wait(0.2)
	ok("Esc leads back to the map", w.mode == "map" and w.view.visible and w.view.centre == Vector2(50, 50))
	w.view.fit(w.view.whole(), 24.0)
	w._start_walk()
	await _until(func() -> bool: return w.mode == "walking" and not w._cover.visible)
	await escape(2)
	await t._wait(0.2)
	ok("whoever saw the whole map before sees it again", w.mode == "map" and w.view.seen(4.0).encloses(w.view.whole()))
	while edits._done.size() > steps:
		edits.undo()
	w.keep()          # or the copy of these changes would be offered to the tries after this one


## A map with as much on it as may be: does it stay quick?
func _large() -> void:
	edits.begin("Many")
	for i in 400:
		var p := Vector2(i % 25 - 12, i / 25 - 8) * 45.0
		edits.add("works", {"kind": ["trench", "wire", "gun_nest", "mines"][i % 4], "side": "west", "at": [p.x, p.y], "points": [[p.x, p.y], [p.x + 20, p.y + 6], [p.x + 38, p.y]], "facing": 0})
	for i in 300:
		edits.add("craters", {"at": [i % 20 * 50 - 500, i / 20 * 60 - 400], "radius": 4})
	edits.finish()
	w.view.fit(w.view.whole(), 24.0)
	await t._wait(0.8)
	await layer("craters")
	await t.shot("22-large")
	var worst := 0.0
	await t.press(on(30, 30), true, MOUSE_BUTTON_RIGHT)
	for i in 30 if DisplayServer.get_name() != "headless" else 0:
		var from := Time.get_ticks_usec()
		w.view.zoom_by(1.01, Vector2(300, 300))
		await RenderingServer.frame_post_draw
		worst = maxf(worst, (Time.get_ticks_usec() - from) / 1000.0)
	await t.press(on(30, 30), false, MOUSE_BUTTON_RIGHT)
	var from := Time.get_ticks_usec()
	w.check()
	await t.key(KEY_Z, true)


## A file from a stranger, or one that somebody damaged by hand.
## Packs made to do harm or to make the window stand still.
# Every kind of thing with every field of a wrong type. The check names it, and the window has to go on.
func _damaged_things() -> void:
	var list: Dictionary = desk.map_data.w.layers
	var spots := 0
	var map := {"code": "W2-X", "country": {}}
	for layer: String in list:
		var all := {}
		for kind: String in desk.map_data.kinds(layer) if not desk.map_data.kinds(layer).is_empty() else [""]:
			for bad: Variant in [{}, ["x"], "x", true, -1e30]:
				var at := [spots % 24 * 40.0 - 480.0, spots / 24 * 40.0 - 300.0]
				spots += 1
				var made := {"locked": bad, "note": bad}
				for f: String in desk.map_data.fields_of(layer, {"kind": kind}):
					made[f] = bad
				if kind != "":
					made["kind"] = kind
				# Whichever of these the layer uses for its place.
				made.merge({"at": at, "points": [at, [at[0] + 25.0, at[1]]], "outline": [at, [at[0] + 25.0, at[1]], [at[0] + 25.0, at[1] + 25.0]]}, true)
				all["%s_%d" % [kind if kind != "" else "one", spots]] = made
		if layer.begins_with("country."):
			map.country[layer.trim_prefix("country.")] = all
		else:
			map[layer] = all
	w.work_on(w.files.fresh("Damaged").merged({"map": map}, true), false)
	w._close_over()
	w.set_work("map")
	await t._wait(0.3)
	w.check()
	var seen := 0
	for thing in desk.things().duplicate():
		if thing[1] in ["groups", "places"]:
			continue
		desk.choose([thing[0]])
		await t.get_tree().process_frame
		seen += 1
	ok("%d damaged things can be looked at" % seen, seen > 100)


func _strangers() -> void:
	var good := {"format": 1, "version": "0.1", "title": "Trap", "about": "x", "map": {"code": "W2-X"}, "sides": {"west": {"led_by": "players"}}, "seats": {"first": {"title": "x", "side": "west"}}}
	var folder: String = t.at.path_join("strange/trap")
	w.files.writer.save(folder.path_join("mod.json"), {"id": "trap", "name": "Trap"})
	w.files.writer.save(folder.path_join("text/en.json"), {"a": "b"})
	w.files.writer.save(folder.path_join("scenarios/one.json"), good)
	w.files.writer.save(folder.path_join("pack.json"), {"format": 1, "languages": ["en", "../../../victim", "../../../../victim"], "people": ["x"], "scenarios": ["one"]})
	var victims: Array = [t.at.path_join("victim.json"), t.at.get_base_dir().path_join("victim.json")]
	w.files.writer.save(victims[0], {"mine": 1})
	w.open_file(folder, "one", true)
	await t._wait(0.2)
	ok("a pack with paths for languages can be opened as a copy", edits.scenario.title == "Trap")
	w.save()
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(w.files.folder.path_join("pack.json")))
	ok("saving writes only into its own folder", w.is_saved() and JSON.parse_string(FileAccess.get_file_as_string(victims[0])) == {"mine": 1.0} and not FileAccess.file_exists(victims[1]))
	ok("and takes over only what is right", pack.languages == ["en"] and not pack.has("people") and Array(DirAccess.get_files_at(w.files.folder.path_join("text"))) == ["en.json"])
	for path in ["../x.json", "text/../../x.json", "a:b", "text\\x.json"]:
		ok("no way out through %s" % path, not w.files._write(w.files.folder, path, {}))
	DirAccess.remove_absolute(victims[0])

	var roads := {}
	for i in 30000:
		roads["r%d" % i] = {"points": [[0, 0], [90, i % 700]]}
	var ramps := []
	for i in 40000:
		ramps.append({"at": [0, 0], "width": 14})
	var huge := {"30000 roads": {"roads": roads}, "40000 ramps": {"plateaus": {"p": {"outline": [[0, 0], [90, 0], [90, 90]], "level": 1, "ramps": ramps}}}}
	for what in huge:
		var one := good.duplicate(true)
		one.map["country"] = huge[what]
		w.files.writer.save(folder.path_join("scenarios/one.json"), one)
		var before: String = str(edits.scenario.title)
		var start := Time.get_ticks_msec()
		w.show_start()
		w.open_file(folder, "one", true)
		await t._wait(0.1)
		ok("%s aren't opened: %s (%d ms)" % [what, w.files.why, Time.get_ticks_msec() - start], w._sheet != null and w.files.why.contains(what.get_slice(" ", 0)) and w.files.why.contains("at most") and edits.scenario.title == before)
		await t.key(KEY_ESCAPE)
		w.files.writer.save(w.files.kept.path_join("new.json"), {"of": "", "name": "", "scenario": one})
		ok("nor from what was kept", w.files.kept_new().is_empty())
		DirAccess.remove_absolute(w.files.kept.path_join("new.json"))
		start = Time.get_ticks_msec()
		var pasted: Dictionary = desk.pieces.from_text(JSON.stringify({"format": 1, "name": "x", "country": huge[what]}))
		ok("nor pasted: %s (%d ms)" % [pasted.found[0].text if not pasted.found.is_empty() else "", Time.get_ticks_msec() - start], pasted.piece.is_empty())
	w.work_on(good.duplicate(true), true)
	await t._wait(0.2)
	for i in 500:
		edits.add("craters", {"at": [i % 30, i / 30], "radius": 1})
	ok("a full layer takes no more", not desk.has_room("craters") and desk.has_room("works"))
	desk.take_tool("craters", "")
	ok("and the tool says so", desk.add_with_tool(Vector2(5, 5)) == "" and edits.ids("craters").size() == 500 and w._toast.visible)


func _hostile() -> void:
	var tag := "[img]user://x.tres[/img]"
	var bad := [null, 5, "x", [], {}, [1, "a"], 1e308, -1, tag, {"at": [1]}, [[0, 0]], true]
	var good := {"format": 1, "title": tag.repeat(20), "sides": {"west": {"led_by": "players"}, "east": {}}, "places": {"a": {"at": [0, 0], "radius": 30}}, "map": {"code": "W2-X", "works": {
		"t": {"kind": "trench", "side": "west", "points": [[0, 0], [40, 0]]}, "g": {"kind": "gun_nest", "side": "west", "at": [0, 20], "facing": 0}, "m": {"kind": "mines", "side": "east", "points": [[0, 9], [40, 9]], "rows": 3}},
		"buildings": {"b": {"kind": "house", "at": [50, 50], "size": [10, 10], "facing": 0, "floors": 1, "seed": 1, "damage": 0}, "f": {"kind": "block", "at": [90, 50], "sections": 2, "facing": 90, "floors": 4, "seed": 1}},
		"changes": {"c": {"at": [10, 50], "damage": 100, "was": {"size": [10, 8], "facing": 0}}}, "craters": {"k": {"at": [5, 5], "radius": 3}},
		"country": {"woods": {"w": {"outline": [[0, 0], [90, 0], [90, 90]], "density": 50}}, "plateaus": {"p": {"outline": [[100, 0], [190, 0], [190, 90]], "level": 1, "ramps": [{"at": [100, 0], "width": 14}]}},
			"towns": {"n": {"kind": "town", "at": [-90, 0], "radius": 60, "name": tag}}, "roads": {"r": {"points": [[-90, 0], [90, -90]]}}, "rivers": {"v": {"points": [[-90, 90], [90, 120]], "width": 20}}, "starts": {"s": {"at": [0, 90], "side": "west"}}}}}
	var ways := []
	_ways(good, [], ways)
	var tried := 0
	for way in ways:
		for i in 2:
			var one: Dictionary = good.duplicate(true)
			var here: Variant = one
			for key in way.slice(0, -1):
				here = here[key]
			here[way[-1]] = bad[(tried * 5 + i * 3) % bad.size()]
			tried += 1
			if w.files.wrong_shape(one) != "":
				continue
			w.work_on(one, true)
			w._close_picker()
			desk.choose_all()
			# The thing that was damaged is looked at by itself, too.
			for id in edits.ids():
				if way.size() > 2 and str(id).ends_with("." + str(way[2])) or way.size() > 3 and str(id).ends_with("." + str(way[3])):
					desk.choose([id])
			await t.get_tree().process_frame
	await t._wait(0.2)
	ok("%d damaged scenarios are shown without a script error" % tried, t.catcher.errors.is_empty())
	w.work_on(good, true)
	w.view.fit(Rect2(-160, -110, 380, 260))
	await t._wait(0.2)
	await t.shot("23-tags")
	ok("tags stay text", not w._title.text.is_empty() and w._root.find_children("*", "RichTextLabel", true, false).is_empty())


func _ways(value: Variant, way: Array, out: Array) -> void:
	for key in value.keys() if value is Dictionary else range(value.size()):
		var next := way + [key]
		out.append(next)
		if value[key] is Dictionary or value[key] is Array:
			_ways(value[key], next, out)


# --- Nothing the maker did may get lost without a word --------------------------------------------

func _file_now() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(w.files.folder.path_join("scenarios/%s.json" % w.files.name)))


func _details_field() -> TextEdit:
	return w._details.find_children("*", "TextEdit", true, false).back()


func _row_at(id: String) -> Vector2:
	for row in w._list.get_children():
		if row.has_meta("id") and row.get_meta("id") == id:
			return row.get_global_rect().get_center()
	return Vector2.ZERO


func _nothing_lost() -> void:
	var before: Dictionary = edits.scenario.duplicate(true)
	await _lost_kept_copies()
	await _lost_while_typing()
	await _lost_by_keys()
	await _lost_land()
	w._drop_sheet()
	w.files.fresh("")
	w.work_on(before, true)
	desk.take_layer("works")
	await t._wait(0.3)


# A sheet needs a moment before its buttons are in their places.
func _answer(text: String) -> bool:
	await t._wait(0.1)
	return await t.push(text)


func _lost_kept_copies() -> void:
	# Two new scenarios, neither saved.
	for title in ["First", "Second"]:
		w.work_on(w.files.fresh(title), false)
		w._close_over()
		w.keep()
	var titles: Array = w.files.kept_new().map(func(one: Dictionary) -> String: return one.title)
	titles.sort()
	ok("each new scenario has a safety copy of its own: %s" % [titles], titles == ["First", "Second"])
	w.save()
	ok("saving one leaves the other's", w.files.kept_new().map(func(one: Dictionary) -> String: return one.title) == ["First"])
	var second: String = w.files.folder
	w.show_start()
	var kept_one: Dictionary = w.files.kept_new()[0]
	ok("not the one that is open", w.files.put_new_aside(w.files.kept_file()) == "")
	w._remove_lost(kept_one)
	await t._wait(0.2)
	ok("it can be taken out of the list", w.files.kept_new().is_empty() and not w.find_children("*", "Button", true, false).any(func(b: Node) -> bool: return b.text == say("start.kept", {"what": "First"}) and not b.is_queued_for_deletion()))
	ok("and one press brings it back", await _answer(say("start.back", {"what": "First"})) and w.files.kept_new() == [kept_one])
	await t._wait(0.2)
	ok("the first page offers it", await _answer(say("start.kept", {"what": "First"})))
	ok("and goes on with it", edits.scenario.title == "First" and not w.is_saved())
	w._close_over()
	w.save()
	ok("once it is saved, nothing is offered", w.files.kept_new().is_empty())
	var first: String = w.files.folder

	# A question before opening, and somebody who goes back instead.
	edits.set_part(["title"], "First, changed")
	w.keep()
	w.open_file(second, second.get_file())
	w._close_over()
	w.open_file(first, first.get_file())
	ok("a copy that wasn't saved is offered", w._sheet != null)
	await t.key(KEY_ESCAPE)
	w.save()
	ok("who goes back there doesn't save one scenario over another: %s" % w.files.folder.get_file(), w.files.folder == second and _file_now().title == "Second"
		and JSON.parse_string(FileAccess.get_file_as_string(first.path_join("scenarios/%s.json" % first.get_file()))).title == "First")
	await t._wait(1.1)
	var other: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(first.path_join("scenarios/%s.json" % first.get_file())))
	w.files.writer.save(first.path_join("scenarios/%s.json" % first.get_file()), other)
	w.open_file(first, first.get_file())
	ok("also when the file was written later", w._sheet != null)
	await _answer(say("kept.take"))
	w._close_over()
	ok("and can be taken", edits.scenario.title == "First, changed" and w.files.folder == first and not w.is_saved())
	w.save()

	# Back to what is in the file.
	edits.set_part(["title"], "Again")
	w.keep()
	edits.undo()
	w.keep()
	ok("no copy stays once everything was taken back", w.is_saved() and w.files.kept_scenario().is_empty())

	# "Don't save" counts only once something else is opened.
	edits.set_part(["title"], "Not to be saved")
	w.keep()
	await _answer(say("top.files"))
	await _answer(say("leave.drop"))
	await t._wait(0.1)
	ok("an assistant changes nothing behind the first page", w._empty != null and w.hands_busy())
	await t.key(KEY_ESCAPE)
	ok("Esc leads back to the changes, and they aren't called saved", w._empty == null and edits.scenario.title == "Not to be saved" and not w.is_saved() and not w.files.kept_scenario().is_empty())
	w._ask_leave(w.show_start)
	await _answer(say("leave.drop"))
	w.open_file(first, first.get_file())
	ok("after that the saved one opens without a question", w._sheet == null and edits.scenario.title == "First, changed" and w.files.kept_scenario().is_empty())
	w._close_over()

	# Another program was faster.
	other = _file_now()
	other["title"] = "From outside"
	await t._wait(1.1)
	w._wait_look = -20.0
	edits.set_part(["title"], "Mine")
	w.files.writer.save(first.path_join("scenarios/%s.json" % w.files.name), other)
	w.save()
	ok("Save asks before it replaces what another program wrote", w._sheet != null and _file_now().title == "From outside")
	await _answer(say("outside.take"))
	ok("the other version can be taken", edits.scenario.title == "From outside" and w.is_saved())
	edits.undo()
	ok("and undone", edits.scenario.title == "Mine")
	await t._wait(1.1)
	w.files.writer.save(first.path_join("scenarios/%s.json" % w.files.name), other)
	w._wait_look = -20.0
	w.save()
	await _answer(say("outside.over"))
	ok("or replaced", _file_now().title == "Mine" and w.is_saved())

	# A pack that was thrown away while it was open.
	for path in ["pack.json", "mod.json", "text/en.json", "scenarios/%s.json" % w.files.name, "text", "scenarios", ""]:
		DirAccess.remove_absolute(first.path_join(path))
	edits.set_part(["title"], "Still here")
	w.save()
	ok("then saving makes a whole pack again", w.is_saved() and w.files.own().any(func(one: Dictionary) -> bool: return one.title == "Still here"))

	# Something that opens nowhere any more.
	edits.set_part(["map", "craters"], {})
	for i in 2 * int(w.files.limit("craters")) + 1:
		edits.scenario.map.craters["c_%d" % i] = {"at": [0, 0], "radius": 3}
	w.save()
	ok("a scenario too large to be opened again says so: %s" % w.files.too_much, w._sheet != null and w.files.too_much != "")
	w._drop_sheet()

	# A copy of an example lives from the people and words of its pack.
	var from: String = t.editor.examples.filter(func(f: String) -> bool: return f.get_file() == "last_truck")[0]
	w.open_file(from, "last_truck", true)
	await t._wait(0.1)
	w._close_over()
	ok("what its campaign remembers comes along as values", edits.scenario["values"].has("engineers") and w.files.check_all(edits.scenario).found.filter(func(f: Dictionary) -> bool: return f.level == "error").is_empty())
	ok("and it opens where one sees how it works", desk.work == "mission" and desk.layer == "groups")
	w.set_work("map")
	var called: String = w.files.words(edits.scenario.title)
	var people: Dictionary = w.files.people()
	w.keep()
	w.work_on(w.files.fresh("Between"), false)
	w._close_over()
	var kept: Array = w.files.kept_new()
	ok("a copy of an example is offered by its name: %s" % [kept.map(func(one: Dictionary) -> String: return one.title)], kept.size() == 1 and kept[0].title == called and not called.begins_with("@"))
	w.work_on(w.files.take_kept(kept[0].file), false)
	w._close_over()
	ok("with its people and its words", w.files.words(edits.scenario.title) == called and w.files.people() == people and not people.is_empty())
	w.save()
	ok("which are in its pack afterwards", w.is_saved() and w.files.reader(w.files.folder).pack.people == people and w.files.kept_new().is_empty())


func _lost_while_typing() -> void:
	w.work_on(w.files.fresh("Typing"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	_put_works()
	w.ask_survey()
	await t._wait(0.4)
	await layer("works")
	desk.choose(["works.trench_1"])
	await t._wait(0.2)
	_details_field().grab_focus()
	await t.write("for the ")
	w.ask_survey()                # what the map looks like comes in between
	await t.write("trench")
	await t.click(_row_at("works.wire_1"))
	await t._wait(0.2)
	ok("what was typed stays with its thing when another is clicked", desk.chosen == ["works.wire_1"] and edits.entry("works.trench_1").get("note") == "for the trench" and not edits.entry("works.wire_1").has("note"))
	_details_field().grab_focus()
	await t.write("for the wire")
	await t.push(say("top.save"))
	await t._wait(0.1)
	ok("the Save button takes over an open field", w.is_saved() and _file_now().map.works.wire_1.get("note") == "for the wire")
	var field := _details_field()
	field.grab_focus()
	field.set_caret_column(field.text.length())
	await t.write(", more")
	w.put_away()
	ok("closing keeps it, too", w.files.kept_scenario().get("map", {}).get("works", {}).get("wire_1", {}).get("note") == "for the wire, more")


func _lost_by_keys() -> void:
	desk.choose([])
	await look(0, 0, 1.6)
	t.catcher.errors.clear()
	await t.move_to(on(-60, 10))
	await t.press(on(-60, 10), true)
	await t.move_to(on(-40, 30), 1)
	await t.move_to(on(-30, 30), 1)
	await t.key(KEY_DELETE)
	await t.key(KEY_X, true)
	await t.move_to(on(0, 40), 1)
	await t.press(on(0, 40), false)
	ok("nothing is deleted while it hangs at the mouse", edits.entry("works.gun_nest_1") != null and t.catcher.errors.is_empty() and w.hand.doing == "")
	desk.take_tool("works", "wire")
	await t.move_to(on(0, 60))
	await t.press(on(0, 60), true)
	await t.move_to(on(30, 60), 1)
	await t.move_to(on(60, 70), 1)
	await t.key(KEY_ESCAPE)
	await t.press(on(60, 70), false)
	await t.click(on(0, 90))
	ok("after Esc in a line drawn by hand the next one begins with its first click", w.hand.draft.size() == 1)
	await escape(3)
	w._set_mode("walking")
	w.hear({"m": "problem", "text": "It is locked."})
	ok("what the walk view can't do is told", w._toast_text.text == "It is locked.")
	w._set_mode("map")
	w.set_work("mission")
	var a: String = w.mission.add("groups", {"side": "west", "units": ["rifles"], "at": [0, 0]}, "guard")
	var b: String = w.mission.add("groups", {"side": "west", "units": ["rifles"], "at": [50, 0]}, "guard")
	desk.choose([a])
	await t.key(KEY_X, true)
	ok("Ctrl+X takes it away", edits.entry(a) == null)
	desk.choose([])
	await t.key(KEY_V, true)
	ok("and Ctrl+V brings it back under its name", edits.entry(a) != null and desk.chosen == [a])
	edits.undo()
	edits.undo()
	desk.choose(["seats.first"])
	await t.key(KEY_X, true)
	ok("what can't be pasted stays", mission.entry("seats.first") != null and w._toast_text.text == say("copy.not_these"))
	desk.choose([a, b])
	await t.key(KEY_D, true)
	ok("Ctrl+D makes a second one of each", edits.scenario.groups.size() == 4 and desk.chosen.size() == 2 and edits.entry(desk.chosen[0]).at == [20, 20])
	edits.undo()
	ok("in one step", edits.scenario.groups.size() == 2)
	desk.choose([a, b])
	await t.key(KEY_C, true)
	await t.move_to(on(100, 60), 1)
	await t.key(KEY_V, true)
	var pasted: Array = desk.chosen.map(func(id: String) -> Vector2: return desk.map_data.point(edits.entry(id).at))
	ok("Ctrl+C and Ctrl+V put copies where the mouse is, as they stood to each other: %s" % [pasted],
		pasted.size() == 2 and ((pasted[0] + pasted[1]) * 0.5).distance_to(Vector2(100, 60)) < 3.0 and (pasted[1] - pasted[0]).distance_to(Vector2(50, 0)) < 0.5)
	edits.undo()
	ok("that is one step as well", edits.scenario.groups.size() == 2)
	var line: String = w.mission.add("places", {"path": [[0, 0], [40, 0]]}, "road")
	desk.choose([line])
	await t.key(KEY_D, true)
	ok("a second route lies beside the first", edits.entry(desk.chosen[0]).path == [[20, 20], [60, 20]])
	edits.undo()
	edits.undo()
	w.set_work("map")


func _lost_land() -> void:
	edits.add("works", {"kind": "foxhole", "side": "west", "at": [5, 5]})
	var wood: String = desk.ids("country.woods")[0]
	desk.take_layer("country.woods")
	desk.choose([wood, "works.trench_1"])
	var piece: Dictionary = desk.copy()
	ok("land from the code and what was drawn are copied together", piece.get("works", {}).size() == 1 and piece.get("country", {}).get("woods", {}).size() == 1)
	desk.change_house_at(desk.map_data.point(desk.survey.houses[0].at))
	var ruin: String = desk.chosen[0]
	var at: Array = edits.entry(ruin).at.duplicate()
	desk.nudge(Vector2(30, 0))
	ok("a ruin can't be moved away from its building", edits.entry(ruin).at == at and w._toast_text.text == say("hint.ruin_stays"))
	desk.choose([ruin, "works.trench_1"])
	var trench: Array = edits.entry("works.trench_1").points[0].duplicate()
	desk.nudge(Vector2(30, 0))
	ok("but what is chosen with it can", edits.entry(ruin).at == at and edits.entry("works.trench_1").points[0][0] == trench[0] + 30)
	desk.choose([])
	desk.code_land = {}
	desk.survey = {}
	var line := PackedVector2Array([Vector2(0, 0), Vector2(60, 0), Vector2(60, 60)])
	desk.take_tool("country.woods", "")
	desk.add_line_with_tool(line)
	desk.place_piece(piece, Vector2.ZERO, 0, false)
	ok("a layer of the land isn't taken over before it is known", edits.scenario.map.get("country", {}).is_empty() and edits.entry("works.trench_3") == null and w._toast_text.text == say("hint.land_unknown"))
	w.ask_survey()
	await t._wait(0.4)
	desk.take_tool("country.woods", "")
	var many: int = desk.ids("country.woods").size()
	desk.add_line_with_tool(line)
	ok("afterwards it is, with all that was there", many > 0 and edits.ids("country.woods").size() == many + 1)


## Maps of a size that no code has: chosen for a new map, and given to the one that is open.
func _another_size() -> void:
	print("--- a size of its own")
	w.work_on(w.files.fresh("Wide land"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W2-MADE-UP-7")
	await t._wait(1.2)
	var town: String = desk.ids("country.towns")[0]
	var at: Array = desk.entry(town).at.duplicate()
	var before := JSON.stringify(edits.scenario)
	var towns: int = desk.ids("country.towns").size()
	w.resize.ask()
	await t._wait(0.2)
	ok("the sheet knows the size", w.resize.now() == 1452 and w._sheet.find_children("*", "LineEdit", true, false)[0].text == "1452")
	var field: LineEdit = w._sheet.find_children("*", "LineEdit", true, false)[0]
	field.text = "9 km"
	field.text_changed.emit(field.text)
	field.text_submitted.emit(field.text)
	ok("what can't be is refused, with the reason", w._sheet != null and _says(w._sheet, say("size.range", {"least": 800, "most": 4000})))
	field.text = "3.2 km"
	field.text_changed.emit(field.text)
	ok("a large one comes with advice", desk.size_advice(3200) != "" and _says(w._sheet, desk.size_advice(3200)))
	await t.shot("size-sheet")
	field.text_submitted.emit(field.text)
	ok("the map is larger", w._sheet == null and edits.scenario.map.across == 3200 and absf(w.view.half - 1600.0) < 4.0)
	ok("with more towns, and the old one where it was", desk.ids("country.towns").size() > towns and desk.entry(town).at == at)
	var new_ones: Array = desk.ids("country.towns").slice(towns).map(func(id: String) -> Array: return desk.entry(id).at)
	ok("all new ones are on new land", new_ones.all(func(p: Array) -> bool: return maxf(absf(p[0]), absf(p[1])) > 726.0))
	await t._wait(1.6)
	ok("its land is known again", w.view.survey.get("across") == 3200 and not w.view.stale)
	ok("and nothing is wrong with it", w.found.filter(func(f: Dictionary) -> bool: return f.level != "note" and str(f.get("id", "")).begins_with("country")).is_empty())
	w.view.fit(w.view.whole(), 24.0)
	await t.shot("size-large")
	edits.undo()
	ok("one step back and it is as before", JSON.stringify(edits.scenario) == before and absf(w.view.half - 726.0) < 5.0)
	await t._wait(1.2)
	ok("with its land", not w.view.survey.has("across") and not w.view.stale)
	w.resize.put(2600, false)
	ok("new land can stay empty", edits.scenario.map.across == 2600 and desk.ids("country.towns").size() == towns)
	w.resize.put(1452, false)
	ok("the size of its code needs no word", not edits.scenario.map.has("across"))
	w.resize.put(800, true)
	ok("a smaller one says what lies outside", w._toast_text.text.contains(str(desk.things().filter(func(one: Array) -> bool: return w.resize.is_out(one, desk.map_data.half_across(800))).size())))
	edits.undo()
	await t._wait(1.2)
	w.resize.put(4000, true)
	var wide := JSON.stringify(edits.scenario)
	var far_ones := func() -> Array: return w.resize.MAY_LEAVE.reduce(func(all: Array, l: String) -> Array: return all + desk.edits.ids(l).filter(w.resize.is_too_far), [])
	w.resize.put(800, false)
	ok("what goes far beyond a new edge ends there", desk.edits.ids("country.rivers").size() > 0 and far_ones.call().is_empty() and w._toast_text.text.contains(say("size.undo")))
	await t._wait(1.6)
	ok("and the check has nothing against it", w.found.filter(func(f: Dictionary) -> bool: return str(f.get("raw", "")).contains("lies outside the map") and str(f.get("id", "")).get_slice(".", 1) in ["roads", "rivers", "woods", "fields"]).is_empty())
	await t.shot("size-smaller")
	edits.undo()
	ok("one step back brings all of it back", JSON.stringify(edits.scenario) == wide)
	desk.edits.set_part(["map", "across"], 800)
	await t._wait(1.6)
	var far: Array = w.found.filter(func(f: Dictionary) -> bool: return w.resize.is_too_far(str(f.get("id", ""))) and str(f.get("raw", "")).contains("lies outside the map"))
	ok("one that came there in another way has a button", not far.is_empty() and w.mend.ways(far[0]).size() == 1)
	w.mend.ways(far[0])[0][1].call()
	ok("which cuts it", not w.resize.is_too_far(far[0].id))
	edits.undo()
	edits.undo()
	edits.undo()
	w.open_picker()
	await _picker_rests()
	w._picker._choose(3000, "size")
	await _picker_rests()
	ok("a new map can be 3 km wide", w._picker.seen.back().survey.get("across") == 3000 and _says(w._picker, desk.size_advice(3000)))
	w._picker._choose_typed("2,7 km", w._picker.rows.filter(func(r: Dictionary) -> bool: return r.name == "size")[0])
	await _picker_rests()
	ok("or whatever somebody types", w._picker.seen.back().survey.get("across") == 2700)
	await t.shot("size-picker")
	w._picker.show_one(w._picker.seen.size() - 1)
	w._picker._use.pressed.emit()
	await _until(func() -> bool: return w._picker == null)
	ok("and it is in the scenario", edits.scenario.map.across == 2700 and edits.scenario.map.code.begins_with("W3") and absf(w.view.half - 1350.0) < 4.0)


func _says(where: Node, text: String) -> bool:
	return where.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == text)


# Another map can also come from undo or an assistant.
func _another_map() -> void:
	print("--- another map without the picker")
	w.work_on(w.files.fresh("Other map"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	await t._wait(1.2)
	ok("its land is asked for", w.view.survey.get("code") == "W1-MADE-UP-1" and not w.view.stale)
	var small: float = w.view.half
	edits.set_part(["map", "code"], "W3-MADE-UP-2")
	ok("its size counts at once, for Claude, too", w.view.half > small + 100.0 and w.view.stale and desk.map_data.half_of(edits.scenario.map, desk.survey) == w.view.half)
	await t._wait(1.2)
	ok("then its land is shown", w.view.survey.get("code") == "W3-MADE-UP-2" and desk.survey.code == "W3-MADE-UP-2" and not w.view.stale)
	edits.undo()
	await t._wait(1.2)
	ok("undo brings back the land, too", w.view.survey.get("code") == "W1-MADE-UP-1" and absf(w.view.half - small) < 5.0)
	edits.undo()
	await t._wait(0.2)
	ok("and without a map nothing is left of it", w.view.survey.is_empty() and desk.survey.is_empty() and not w.view.stale)
	edits.redo()
	await t._wait(1.2)
	ok("which can be done again", w.view.survey.get("code") == "W1-MADE-UP-1")
	ok("a code without a time of day offers none", not w._details.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == say("light.dusk_short")))
	edits.set_part(["map", "code"], "W1-0C3T-R1H1W1-F-C89")
	await t._wait(1.2)
	desk.own("country.roads")
	w.refresh_all()
	await t._wait(1.5)            # the land drawn just now is asked for
	var asked: int = w._ask
	var land: Dictionary = desk.survey.country.duplicate(true)
	ok("day or dusk is one press", await t.push(say("light.dusk_short")) and edits.scenario.map.code == "W1-0C3T-R1H1W1-FD-C89")
	await t._wait(1.0)
	ok("no land is asked for or changed", w._ask == asked and desk.survey.country == land and w.view.survey.code == edits.scenario.map.code and desk.code_land.has("roads") and not w.view.stale)
	w.anything.open()
	await t._wait(0.2)
	await t.write("night")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("whoever looks for the night finds it, and can take it back", edits.scenario.map.code == "W1-0C3T-R1H1W1-F-C89")
	for i in 2:
		edits.undo()
	ok("undo as well", edits.scenario.map.code == "W1-0C3T-R1H1W1-F-C89")
	for i in 2:
		edits.undo()
	await t._wait(1.2)
	ok("and the map from before comes back", w.view.survey.get("code") == "W1-MADE-UP-1")
	# Another program writes a different map into the file.
	w.save()
	await t._wait(1.1)          # dates of files count in whole seconds
	var file: Dictionary = _file_now()
	file.map.code = "W2-MADE-UP-3"
	w.files.writer.save(w.files.folder.path_join("scenarios/%s.json" % w.files.name), file)
	w._wait_look = 3.0
	await t._wait(1.5)
	ok("a file changed outside brings its land", edits.scenario.map.code == "W2-MADE-UP-3" and w.view.survey.get("code") == "W2-MADE-UP-3" and w.view.half > small + 100.0)
	# DefiladeSE's button lies above the window.
	var before: Rect2 = w._title.get_global_rect()
	w.in_the_way = func() -> Rect2: return Rect2(260, 12, 114, 24)
	await t._wait(0.2)
	ok("the name makes room for a button above it", w._title.get_global_rect().position.x >= 374.0 and w._play.get_global_rect().end.x <= w.view.get_viewport_rect().size.x)
	await t.shot("77-button-above")
	w.in_the_way = func() -> Rect2: return Rect2(260, 300, 114, 24)
	await t._wait(0.2)
	ok("and goes back when it is moved away", w._title.get_global_rect().is_equal_approx(before))
	w.in_the_way = Callable()
	w.files.drop_kept()


# No name on the map lies on another one, or on the sign of a group.
## "Realistic autumn" maps have lakes before anybody draws one. Until 26 December 2026 the flat map didn't show them.
func _lakes_by_itself() -> void:
	print("--- a map that has lakes by itself")
	w.work_on(w.files.fresh("Lakes"), false)
	w._close_over()
	edits.set_part(["map", "code"], "A2-1C4T-R1L2H2W1-F-DB9")
	await t._wait(1.2)
	var of := "country.lakes"
	var shown := func() -> Array: return desk.things().filter(func(thing: Array) -> bool: return thing[1] == of)
	ok("its lakes are on the flat map", desk.ids(of).size() == 2 and shown.call().size() == 2 and not desk.is_drawn(of))
	await layer(of)
	ok("and it says where they come from", w._land_note.visible)
	await t.shot("77-lakes-by-itself")
	edits.add("places", {"at": [0, 0], "radius": 20}, "somewhere")
	ok("nothing else takes them away", desk.ids(of).size() == 2)
	ok("the first change makes them the maker's", desk.own(of) and edits.ids(of).size() == 2 and desk.is_drawn(of))
	ok("one more comes beside them", edits.add(of, {"kind": "lake", "points": [[0, 600]], "width": 60}) != "" and shown.call().size() == 3)
	desk.give_back(of)
	await t._wait(1.2)
	ok("and the map's own can come back", edits.ids(of).is_empty() and shown.call().size() == 2)
	edits.set_part(["map", "code"], "A2-1C4T-R1L0H2W1-F-DB9")
	await t._wait(1.2)
	ok("without any it is as on other maps", shown.call().is_empty() and desk.is_drawn(of) and not w._land_note.visible)
	w.files.drop_kept()


## A new town gets a name and a road, a road with corners gets round bends, and works look to the enemy.
func _roads_and_names() -> void:
	print("--- roads that lead somewhere, and names")
	w.work_on(w.files.fresh("Roads"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	await t._wait(1.2)
	desk.own_all()
	var free := Vector2.INF
	for x in range(-360, 361, 40):
		for z in range(-360, 361, 40):
			if not free.is_finite() and not _something_near(Vector2(x, z), 110.0):
				free = Vector2(x, z)
	await layer("country.towns")
	await look(free.x, free.y, 1.2)
	await t.push("Town")
	var by: Vector2 = desk.map_data.point(desk.entry(desk.ids("country.towns")[0]).at) + Vector2(150, 0)
	ok("a town too near to another says so while it is in the hand: %s" % desk.trouble_with("country.towns", desk.entry_with_tool(PackedVector2Array([by]))),
		desk.trouble_with("country.towns", desk.entry_with_tool(PackedVector2Array([by]))).contains("m away"))
	await look(by.x, by.y, 1.2)
	await t.move_to(on(by.x, by.y))
	await t.shot("78-town-too-near")
	await escape(2)
	await layer("works")
	var wood: String = desk.ids("country.woods")[0]
	var in_it: Vector2 = desk.map_data.middle_of("country.woods", desk.entry(wood))
	await look(in_it.x, in_it.y, 1.2)
	await t.click(on(in_it.x, in_it.y))
	ok("a click on a wood chooses it, also with trenches in hand: %s" % [desk.chosen], desk.chosen.size() == 1 and desk.is_land(desk.layer_of(desk.chosen[0])))
	await layer("works")
	desk.choose([edits.add("works", {"kind": "foxhole", "side": "west", "at": [in_it.x + 300, in_it.y], "facing": 0})])
	await t.click(on(in_it.x, in_it.y))
	ok("while something is chosen, it only lets go", desk.chosen.is_empty())
	edits.undo()
	await layer("country.towns")
	await t.push("Town")
	await look(free.x, free.y, 1.2)
	await t.click(on(free.x, free.y))
	await escape(2)
	var town: String = edits.ids("country.towns").back()
	desk.choose([town])
	await t._wait(0.2)
	ok("a new town has a name", str(edits.entry(town).get("name", "")) != "" and w._details.name_field.text == edits.entry(town).name)
	w.check()
	var cut: Array = w.found.filter(func(f: Dictionary) -> bool: return f.id == town and str(f.raw).begins_with("No road leads"))
	ok("that no road leads there is said with this name", cut.size() == 1 and cut[0].text.contains(edits.entry(town).name) and not cut[0].text.contains(desk.name_of(town)))
	await t._wait(1.2)
	w.check()
	ok("also after the land was worked out anew", w.found.any(func(f: Dictionary) -> bool: return f.id == town and str(f.raw).begins_with("No road leads")))
	await t.shot("78-town-without-road")
	var roads: int = edits.ids("country.roads").size()
	ok("one press leads a road there", await t.push(say("one.lead_road")) and edits.ids("country.roads").size() == roads + 1 and desk.has_road(town))
	var road: String = edits.ids("country.roads").back()
	ok("which is chosen", desk.chosen == [road])
	w.check()
	ok("and nothing is wrong any more", not w.found.any(func(f: Dictionary) -> bool: return f.id in [town, road]))
	ok("the list says where the road leads: %s" % desk.where_is(road), desk.where_is(road).contains(edits.entry(town).name))
	await layer("country.roads")
	await t.shot("78-road-led")
	ok("no end of it is loose", desk.loose_ends(road).is_empty())
	var alone := Vector2.INF
	for x in range(-400, 401, 20):
		for z in range(-400, 401, 20):
			if not alone.is_finite() and not _something_near(Vector2(x, z), 60.0) and not _something_near(Vector2(x + 50, z), 60.0):
				alone = Vector2(x, z)
	var loose: String = edits.add("country.roads", {"points": [[alone.x, alone.y], [alone.x + 50, alone.y]]})
	desk.choose([loose])
	await t._wait(0.2)
	ok("a road in open land has two: %s" % alone, desk.loose_ends(loose) == [0, -1])
	ok("one press joins one end to the others", await t.push(say("one.join_road")) and desk.loose_ends(loose).size() == 1 and desk.points_of(loose).size() in [2, 3])
	var led: PackedVector2Array = desk.points_of(loose)
	ok("and makes no spike there: %s" % led, range(1, led.size() - 1).all(func(i: int) -> bool: return absf((led[i] - led[i - 1]).angle_to(led[i + 1] - led[i])) < deg_to_rad(111.0)))
	edits.change(loose, {"points": [[alone.x, alone.y], [alone.x + 50, alone.y]]})
	desk.choose([loose])
	w.check()
	ok("two loose ends are one line in the list", w.found.filter(func(f: Dictionary) -> bool: return f.id == loose and "leads nowhere" in f.raw).map(func(f: Dictionary) -> String: return f.text) == [say("road_both_ends")])
	edits.undo()
	await t._wait(0.2)
	ok("and the list has scrolled to it", w._list.get_children().any(func(row: Node) -> bool: return row.has_meta("id") and row.get_meta("id") == loose and row.get_global_rect().end.y < w.get_viewport().get_visible_rect().size.y))
	await t.shot("78-joined")
	await t.key(KEY_Z, true)
	ok("as one step", desk.points_of(loose).size() == 2)
	w.check()
	var nowhere: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id") == loose)
	var ways: Array = w.mend.ways(nowhere[0]) if not nowhere.is_empty() else []
	ok("the problem offers it, too: %s" % [ways.map(func(one: Array) -> String: return one[0])], ways.size() == 1)
	if ways.size() == 1:
		ways[0][1].call()
	ok("and does it", desk.points_of(loose).size() == 3)
	edits.undo()
	var dorf: String = edits.add("country.towns", {"at": [alone.x, alone.y], "radius": 50, "kind": "town", "name": "Moved"})
	var its: String = edits.add("country.roads", {"points": [[alone.x + 5, alone.y], [alone.x + 120, alone.y + 60]]})
	desk.choose([dorf])
	desk.nudge(Vector2(0, -30))
	ok("roads follow a town that moves", t.near(points(its)[0][1], alone.y - 30) and t.near(points(its)[1][1], alone.y + 60))
	edits.undo()
	ok("and go back with it", t.near(points(its)[0][1], alone.y))
	await look(alone.x, alone.y, 1.5)
	await t.drag([on(alone.x, alone.y + 6), on(alone.x + 20, alone.y + 6), on(alone.x + 40, alone.y + 6)])
	ok("also when it is pulled", desk.points_of(its)[0].distance_to(desk.hold_of(dorf)) < 6.0 and desk.hold_of(dorf).x > alone.x + 20)
	edits.undo()
	edits.undo()
	edits.undo()
	var stream: String = edits.add("country.rivers", {"points": [[alone.x, alone.y], [alone.x + 50, alone.y]], "width": 12})
	w.check()
	var ends: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id") == stream and str(f.raw).contains("in the middle of the land"))
	ok("a river that begins in the open can be led to the edge", not ends.is_empty() and w.mend.ways(ends[0]).size() == 1)
	if not ends.is_empty():
		w.mend.ways(ends[0])[0][1].call()
		w.check()
		ok("then nothing is wrong with its ends", not w.found.any(func(f: Dictionary) -> bool: return f.get("id") == stream and str(f.raw).contains("in the middle of the land")))
		edits.undo()
	edits.undo()
	var ring := func(r: float) -> Array: return range(8).map(func(i: int) -> Array: return desk.map_data.to_data(alone + Vector2.from_angle(TAU * i / 8.0) * r))
	var high: String = edits.add("country.plateaus", {"outline": ring.call(70.0), "level": 1})
	var top: String = edits.add("country.plateaus", {"outline": ring.call(25.0), "level": 2})
	stream = edits.add("country.rivers", {"points": [[-w.view.half - 20.0, alone.y + 40], [w.view.half + 20.0, alone.y + 40]], "width": 12})
	w.check()
	var cliff: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id") == stream and str(f.raw).contains("over the edge of the plateau \"" + desk.name_of(high)))
	ok("a river through high ground has a button", not cliff.is_empty() and w.mend.ways(cliff[0]).size() == 1)
	if not cliff.is_empty():
		var off: Vector2 = desk.hold_of(top) - desk.hold_of(high)
		var was_at: Vector2 = desk.hold_of(high)
		w.mend.ways(cliff[0])[0][1].call()
		w.check()
		ok("that takes it out of the way, and the upper level goes along", desk.hold_of(high) != was_at and (desk.hold_of(top) - desk.hold_of(high)).distance_to(off) < 0.5 and not w.found.any(func(f: Dictionary) -> bool: return f.get("id") in [high, top, stream] and str(f.raw).contains("plateau \"" + desk.name_of(high))))
		edits.undo()
		ok("one undo brings both back", desk.hold_of(high) == was_at and desk.hold_of(top) - desk.hold_of(high) == off)
	desk.choose([high])
	desk.remove()
	ok("deleting a plateau takes its upper level along", desk.entry(high) == null and desk.entry(top) == null)
	edits.undo()
	ok("and one undo brings back both", desk.entry(high) != null and desk.entry(top) != null)
	var start: String = desk.ids("country.starts")[0]
	var sign: Vector2 = desk.hold_of(start)
	desk.choose([])
	desk.take_tool("", "")
	ok("a starting place is hit anywhere on its sign", desk.things_here(sign + Vector2(13, 0) / w.view.zoom, 9.0 / w.view.zoom).front() == start and not start in desk.things_here(sign + Vector2(19, 0) / w.view.zoom, 9.0 / w.view.zoom))
	for i in 3:
		edits.undo()
	var mid: Vector2 = desk.map_data.middle_of("country.towns", desk.entry(town))
	var wrong := [["country.lakes", {"points": [[mid.x, mid.y]], "width": 60, "kind": "lake"}, " m of room."],
		["country.hills", {"points": [[mid.x, mid.y]], "width": 140, "height": 12, "kind": "hill"}, " m are left of this hill"], ["country.starts", {"at": [w.view.half - 5.0, 0], "side": "west"}, "This starting place is too close to the edge"],
		["country.starts", {"at": [5000, 0], "side": "west"}, "It lies outside the map"], ["places", {"at": [0, -3000], "radius": 30}, "This place lies outside the map"],
		["country.fords", {"at": [alone.x, alone.y], "width": 20}, "There is no river here"]]
	for one in wrong:
		var its_id: String = edits.add(one[0], one[1])
		w.check()
		var is_so := func(f: Dictionary) -> bool: return f.get("id") == its_id and str(f.raw).contains(one[2])
		var about: Array = w.found.filter(is_so)
		ok("%s in a wrong place has a button: %s" % [one[0], w.found.filter(func(f: Dictionary) -> bool: return f.get("id") == its_id).map(func(f: Dictionary) -> String: return f.raw)], not about.is_empty() and w.mend.ways(about[0]).size() == 1)
		if not about.is_empty() and not w.mend.ways(about[0]).is_empty():
			var since := Time.get_ticks_msec()
			w.mend.ways(about[0])[0][1].call()
			var took := Time.get_ticks_msec() - since
			w.check()
			ok("and is right afterwards, in %d ms" % took, not w.found.any(is_so) and took < 3500)
			edits.undo()
		edits.undo()
	desk.choose([loose])
	edits.undo()
	await t.key(KEY_Z, true)
	ok("one undo takes it back", edits.ids("country.roads").size() == roads and not desk.has_road(town))
	desk.choose([town])
	await t._wait(0.2)
	w._details.name_field.text = "Hill End"
	w._details.name_field.text_submitted.emit("Hill End")
	await t._wait(0.2)
	ok("the title is the name itself", edits.entry(town).get("name") == "Hill End" and desk.title_of(town) == "Hill End")
	road = edits.add("country.roads", {"points": [[free.x, free.y], [free.x + 90, free.y], [free.x + 90, free.y + 90]]})
	desk.choose([road])
	await t._wait(0.2)
	ok("a road with a corner can be rounded", await t.push(say("one.round_off")) and points(road).size() > 3 and t.near(points(road)[0][0], free.x))
	ok("then there is nothing left to round", t.button(say("one.round_off")) == null)
	await t.shot("78-round-bends")
	await t.key(KEY_Z, true)
	ok("and undo gives the corner back", points(road).size() == 3)
	edits.set_part(["groups"], {})
	edits.add("groups", {"side": desk.sides_for_piece().enemy, "units": ["rifles:8"], "at": [free.x + 300, free.y]})
	await layer("works")
	await t.push("Gun nest")
	await t.click(on(free.x - 60, free.y - 40))
	var nest: String = edits.ids("works").back()
	ok("a new gun looks to the enemy", absf(angle_difference(deg_to_rad(desk.map_data.facing_of(edits.entry(nest))), deg_to_rad(desk.map_data.degrees(Vector2(360, 40))))) < 0.2)
	await escape(2)
	w.files.drop_kept()


## Vehicles go straight across country unless an order names a way, so the editor offers the road.
func _by_road() -> void:
	print("--- by road")
	w.work_on(w.files.fresh("By road"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	await t._wait(1.2)
	w.set_work("mission")
	# Two towns with a road between them that isn't straight.
	var towns: Array = desk.ids("country.towns").map(func(id: String) -> Vector2: return desk.map_data.point(desk.entry(id).at))
	var from := Vector2.INF
	var to := Vector2.INF
	for a: Vector2 in towns:
		for b: Vector2 in towns:
			if a != b and desk.road_way(a, b).size() > 2 and (not from.is_finite() or a.distance_to(b) < from.distance_to(to)):
				from = a
				to = b
	ok("a road leads from town to town", from.is_finite())
	edits.begin("Convoy")
	for i in 2:
		edits.add("groups", {"side": desk.sides_for_piece().enemy, "units": ["truck"], "at": [from.x + i * 15, from.y]}, "truck_%d" % i)
	edits.add("groups", {"side": desk.sides_for_piece().enemy, "units": ["rifles:8"], "at": [from.x, from.y + 30]}, "men")
	edits.finish()
	var trucks: Array = edits.ids("groups").filter(func(id: String) -> bool: return id.contains("truck"))
	desk.choose(trucks)
	w.view.fit(Rect2(from, Vector2.ZERO).expand(to), 160.0)
	await t._wait(0.3)
	await t.click(on(to.x, to.y), MOUSE_BUTTON_RIGHT)
	ok("a right click offers it", t.button(say("menu.by_road")) != null)
	await t.shot("79-by-road-menu")
	await t.push(say("menu.by_road"))
	var routes: Array = edits.ids("places").filter(func(id: String) -> bool: return edits.entry(id).has("path"))
	ok("one route for both, along the road", routes.size() == 1 and edits.entry(routes[0]).path.size() > 2 and trucks.all(func(id: String) -> bool: return edits.entry(id).order == {"do": "move", "along": desk.name_of(routes[0])}))
	w.check()
	ok("nothing is wrong with it", not w.found.any(func(f: Dictionary) -> bool: return f.get("id") in routes + trucks))
	await t.shot("79-by-road")
	await t.key(KEY_Z, true)
	ok("one undo takes it back", not edits.ids("places").any(func(id: String) -> bool: return edits.entry(id).has("path")) and not edits.entry(trucks[0]).has("order"))
	desk.choose(trucks)
	await t.click(on(to.x, to.y), MOUSE_BUTTON_RIGHT, true)
	ok("Shift and a right click takes the road, too", edits.entry(trucks[0]).get("order", {}).has("along"))
	await t.key(KEY_Z, true)
	var men: String = edits.ids("groups").filter(func(id: String) -> bool: return id.contains("men"))[0]
	desk.choose([men])
	await t.click(on(to.x, to.y), MOUSE_BUTTON_RIGHT, true)
	ok("men on foot don't", edits.entry(men).get("order", {}).has("place"))
	mission.change(trucks[0], {"order": {"do": "move", "place": edits.entry(men).order.place}, "owner": "story"})
	desk.choose([trucks[0]])
	await t._wait(0.2)
	ok("an order that is there can be changed to it", await t.push(say("order.take_road")) and edits.entry(trucks[0]).order.has("along") and not edits.entry(trucks[0]).order.has("place"))
	mission.change(men, {"order": null})
	# A spot behind a wood, seen from far away.
	var best := []
	for id in desk.ids("country.woods"):
		var middle: Vector2 = desk.map_data.middle_of("country.woods", desk.entry(id))
		for k in 16:
			var goal: Vector2 = middle + Vector2.from_angle(TAU * k / 16) * 90.0
			var stand: Vector2 = goal + Vector2.from_angle(TAU * k / 16 + 2.2) * 330.0
			if best.is_empty() and not desk.is_outside(goal) and not desk.is_outside(stand) and w._under(goal).area == "":
				desk.read_ways()
				if desk.by_road.hidden(stand, goal, w.eyes.seen_from([goal])).size() > 1:
					best = [stand, goal]
	ok("somewhere a wood hides who goes round: %s" % [best], not best.is_empty())
	if not best.is_empty():
		mission.change(men, {"at": desk.map_data.to_data(best[0])})
		desk.choose([men])
		w.view.fit(Rect2(best[0], Vector2.ZERO).expand(best[1]), 200.0)
		await t._wait(0.3)
		await t.click(on(best[1].x, best[1].y), MOUSE_BUTTON_RIGHT)
		await t.shot("81-cover-menu")
		ok("men are offered a way under cover", await t.push(say("menu.under_cover")))
		ok("and get a route", edits.entry(men).get("order", {}).has("along"))
		await t.shot("81-under-cover")
		await t.key(KEY_L)
		await t._wait(0.3)
		await t.key(KEY_L)
		await t.key(KEY_Z, true)
	await escape(2)
	w.files.drop_kept()


## A trench over a road gets a gap, and ready-made places stand beside the tools.
func _gaps_and_ready() -> void:
	print("--- a gap for the road, and ready-made places")
	w.work_on(w.files.fresh("Gaps"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	await t._wait(1.2)
	desk.own("country.roads")
	edits.set_part(["map", "country", "roads"], {"r": {"points": [[-400, 0], [400, 0]]}})
	await t._wait(1.2)
	var trench: String = edits.add("works", {"kind": "trench", "side": desk.side, "points": [[10, -40], [0, 0], [12, 45]], "facing": 90})
	await layer("works")
	desk.choose([trench])
	w.check()
	await t._wait(0.2)
	ok("a trench over a road is named", w.found.any(func(f: Dictionary) -> bool: return f.id == trench and str(f.raw).begins_with("This cuts through a road")))
	await look(0, 0, 3.0)
	await t.shot("80-over-the-road")
	ok("and one press leaves a gap", await t.push(say("mend.gap")) and edits.ids("works").size() == 2)
	w.check()
	ok("then nothing is wrong", not w.found.any(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("works.")))
	ok("both parts are as the one before", edits.ids("works").all(func(id: String) -> bool: return edits.entry(id).side == desk.side and edits.entry(id).facing == 90) and t.near(points(edits.ids("works")[0])[0][1], -40.0))
	await t.shot("80-gap")
	await t.key(KEY_Z, true)
	ok("one undo joins them again", edits.ids("works") == [trench] and points(trench).size() == 3)
	desk.choose([])
	await t._wait(0.3)
	await t.shot("80-good-for")
	var over_it: Array = desk.what_for().filter(func(one: Dictionary) -> bool: return one.has("at"))
	print("    good for ", desk.what_for())
	if not over_it.is_empty():
		ok("what the map is good for stands beside it, and leads there", await t.push(say("pick.good." + over_it[0].what)) and w.view.centre.distance_to(over_it[0].at) < 5.0 and not w._spot.is_empty())
		await t.shot("80-good-there")
	await look(0, 0, 3.0)
	await t.push(say("pieces.ready"))
	ok("ready-made places come in a list", w.blank.is_open() and w.blank._shown.size() >= 15)
	ok("each with a picture of what it is", w.blank._rows.find_children("*", "Button", false, false).all(func(row: Node) -> bool: return row.get_children().any(func(one: Node) -> bool: return one.get("things") is Callable)))
	await t.shot("80-ready-made")
	await t.write("strongpoint")
	await t.key(KEY_ENTER)
	await t.click(on(60, 90))
	ok("and a click sets one down", edits.ids("works").size() > 3)
	await escape(2)
	edits.remove(edits.ids("works"))
	edits.remove(edits.ids("props"))
	edits.add("groups", {"side": "east" if desk.side == "west" else "west", "units": ["rifles"], "at": [350, 80]}, "over_there")
	w.hold_piece(w.home.path_join("pieces/strongpoint.json"))
	await t.move_to(on(60, 85))
	ok("a strongpoint turns to the enemy: %d" % w.hand.placing.turn, w.hand.placing.turn == 90)
	await t.shot("80-front")
	await t.key(KEY_R)
	await t.move_to(on(64, 85))
	ok("until the maker turns it", w.hand.placing.turn == 180)
	await t.key(KEY_R, false, true)
	await t.click(on(64, 85))
	ok("its guns look there, too", edits.ids("works").filter(func(id: String) -> bool: return edits.entry(id).kind == "gun_nest").all(func(id: String) -> bool: return edits.entry(id).facing == 90) and desk.front_of(edits.ids("works").map(edits.entry)).is_equal_approx(Vector2.RIGHT))
	await t.shot("80-front-placed")
	ok("together they are the strongpoint", w._root.find_children("*", "Label", true, false).any(func(one: Label) -> bool: return one.text == "Strongpoint"))
	var all_of_it: Array = desk.chosen.duplicate()
	ok("and can be taken apart", await t.push(say("many.apart")) and desk.edits.with_parts([all_of_it[0]]).size() == 1)
	edits.undo()
	desk.choose(all_of_it)
	ok("its parts are called like the tools", "Communication trench" in edits.ids("works").map(desk.title_of))
	var wire: String = all_of_it.filter(func(id: String) -> bool: return edits.entry(id).kind == "wire")[0]
	var under: Vector2 = desk.map_data.middle_of("works", edits.entry(wire))
	edits.add("buildings", {"kind": "house", "at": [roundi(under.x), roundi(under.y)], "size": [10, 10], "facing": 0}, "in_the_way")
	var apart: Vector2 = desk.map_data.middle_of("works", edits.entry(all_of_it[0])) - under
	w.check()
	var hit: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) in all_of_it and f.level != "note" and not w.mend.ways(f).is_empty())
	ok("a house on its wire is a problem", not hit.is_empty())
	if not hit.is_empty():
		var way: Array = w.mend.ways(hit[0])[0]
		ok("whose button says that all of it moves", way[0] == say("one.free_spot_all"))
		way[1].call()
		w.check()
		ok("and all of it does", (desk.map_data.middle_of("works", edits.entry(all_of_it[0])) - desk.map_data.middle_of("works", edits.entry(wire))).distance_to(apart) < 1.0 and desk.map_data.middle_of("works", edits.entry(wire)).distance_to(under) > 5.0)
		ok("so nothing is wrong with it any more", not w.found.any(func(f: Dictionary) -> bool: return str(f.get("id", "")) in all_of_it and f.level != "note"))
		edits.undo()
	edits.undo()
	await escape(2)
	for one in [["roadblock", 90], ["column", 0]]:
		w.hold_piece(w.home.path_join("pieces/%s.json" % one[0]))
		await t.move_to(on(-60, 14))
		ok("and on it", absf(w.hand.snapped.at.y) < 0.5)
		ok("what is made for a road lies along it: %s %d" % [one[0], w.hand.placing.turn], w.hand.placing.turn % (360 if one[0] == "roadblock" else 180) == one[1])
		await escape(1)
	await escape(2)
	w.files.drop_kept()


## Everything around the map, reached with F4.
func _panels_by_keys() -> void:
	print("--- the panels without a mouse")
	w.work_on(w.files.fresh("Panels"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	await t._wait(1.2)
	w.set_work("mission")
	var a: String = w.mission.add("groups", {"side": "west", "units": ["rifles"], "at": [0, 0]}, "guard")
	desk.choose([a])
	await t._wait(0.3)
	var focus := func() -> Control: return w.get_viewport().gui_get_focus_owner()
	var inside := func(part: Control) -> bool: return focus.call() != null and part.is_ancestor_of(focus.call())
	await t.key(KEY_F4)
	ok("F4 leads into the panel on the right", inside.call(w._right) and w._hint.text == say("hint.by_keys"))
	await t.shot("82-panel-by-keys")
	var met := {}
	for i in w.by_keys.in_reach(w._right).size():
		met[focus.call()] = true
		await t.key(KEY_TAB)
	ok("Tab goes to everything in there and stays", inside.call(w._right) and met.size() == w.by_keys.in_reach(w._right).size() and met.size() > 3)
	var chosen: Array = desk.chosen.duplicate()
	var was: PackedVector2Array = desk.points_of(a)
	await t.key(KEY_DOWN)
	ok("the arrows move the keys and not the group", inside.call(w._right) and desk.points_of(a) == was and desk.chosen == chosen)
	await t.key(KEY_F4)
	ok("again, and it's the lists on the left", inside.call(w._left))
	var row: Button = w._left.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and b.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == say("layer.goals")))[0]
	w.by_keys._go(row)
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("Enter opens a page there", desk.layer == "goals")
	await t.key(KEY_DOWN)
	ok("and the keys stay in the list", inside.call(w._left))
	await t.key(KEY_F4, false, true)
	ok("with Shift back to the right one", inside.call(w._right))
	await t.key(KEY_ESCAPE)
	ok("Esc gives the keys back to the map", focus.call() == null and w.by_keys.part == null and w._hint.text != say("hint.by_keys"))
	for i in 8:
		await t.key(KEY_F4)
		if w.by_keys.part == null:
			break
	ok("after the last panel comes the map again", w.by_keys.part == null and focus.call() == null)
	await t.key(KEY_F4)
	await t.click(on(80, 80))
	ok("a click with the mouse ends it, too", w.by_keys.part == null)


func _aim_by_keys() -> void:
	print("--- on the map without a mouse")
	w.work_on(w.files.fresh("By keys"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	await t._wait(1.2)
	w.set_work("map")
	await look(0, 60, 2.0)
	await t.move_to(on(0, 60))
	desk.take_tool("works", "foxhole")
	await t.key(KEY_RIGHT)
	await t.key(KEY_RIGHT, false, true)
	ok("the arrows lead a cross from the middle", w.aim.on and w.hand.pointer.distance_to(w.view.size * 0.5 + Vector2(56, 0)) < 1.0 and w._hint.text == say("hint.aim"))
	await t.shot("81-cross")
	await t.key(KEY_ENTER)
	ok("Enter puts it down there", desk.chosen.size() == 1 and edits.ids("works") == desk.chosen and desk.points_of(desk.chosen[0])[0].distance_to(Vector2(28, 60)) < 4.0)
	ok("and says what comes next", w._hint.text == say("hint.aim_next"))
	var first: String = desk.chosen[0]
	var was: Vector2 = desk.points_of(first)[0]
	await t.key(KEY_DOWN, false, true)
	ok("now the arrows move it", desk.points_of(first)[0].is_equal_approx(was + Vector2(0, 10)))
	await t.key(KEY_ENTER)
	await t.key(KEY_RIGHT, false, true)
	await t.key(KEY_RIGHT, false, true)
	await t.key(KEY_ENTER)
	ok("Enter goes on to the next one", edits.ids("works").size() == 2 and edits.entry(first) != null)
	desk.take_tool("works", "trench")
	await t.key(KEY_DOWN, false, true)
	await t.key(KEY_DOWN, false, true)
	await t.key(KEY_ENTER)
	for i in 3:
		await t.key(KEY_LEFT, false, true)
	await t.key(KEY_ENTER)
	ok("a line gets its points", w.hand.draft.size() == 2 and edits.ids("works").size() == 2)
	await t.key(KEY_ENTER)
	ok("and Enter in one place ends it", w.hand.draft.is_empty() and edits.ids("works").size() == 3 and desk.points_of(desk.chosen[0]).size() == 2)
	desk.choose([])
	var middle: Vector2 = w.view.centre
	for i in 20:
		await t.key(KEY_UP, false, true)
	ok("the map follows the cross", w.view.centre.y < middle.y - 50.0 and Rect2(Vector2.ZERO, w.view.size).has_point(w.hand.pointer))
	await escape(1)
	await escape(2)
	ok("Esc puts the tool away, and the arrows move the map again", desk.tool.layer == "" and w.aim.hint() == "")
	await t.key(KEY_RIGHT)
	ok("without a cross", w.aim.hint() == "" and w._hint.text != say("hint.aim"))
	w.hold_piece(w.home.path_join("pieces/orchard.json"))
	await look(-60, 90, 2.0)
	await t.key(KEY_RIGHT)
	await t.key(KEY_ENTER)
	ok("a piece goes the same way", edits.ids("props").size() > 5 and w.hand.placing.is_empty())
	await escape(2)
	w.set_work("mission")
	desk.take_tool("groups", desk.kinds("groups")[0])
	await t.key(KEY_LEFT)
	await t.key(KEY_ENTER)
	ok("and a group", edits.ids("groups").size() == 1)
	await escape(2)
	desk.take_tool("areas", desk.kinds("areas")[0])
	print("    an area is a ", desk.tool_shape())
	await t.move_to(on(-50, 80))
	await t.move_to(on(-52, 82))
	ok("the mouse leads again once it moves", not w.aim.on)
	await escape(2)
	w.files.drop_kept()


func _names_apart() -> void:
	print("--- names on the map keep apart")
	w.work_on(w.files.fresh("Crowded"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	await t._wait(1.2)
	w.set_work("mission")
	edits.begin("Crowd")
	var ids := []
	for at in [[0, 0], [30, 10], [60, -5], [80, 25], [-25, 30]]:
		ids.append(edits.add("groups", {"side": "west", "units": ["rifles:8"], "name": "A long name %d" % ids.size(), "at": at}))
	edits.add("places", {"name": "The crossing", "at": [10, 5], "radius": 30})
	edits.add("places", {"name": "The far bank", "at": [20, 0], "radius": 30})
	edits.finish()
	await look(20, 10, 1.0)
	await t._wait(0.3)
	var apart := func() -> bool:
		var all: Array = w.view._written
		for i in all.size():
			for k in i:
				if all[i][1].intersects(all[k][1]):
					print("  ", all[i], " lies on ", all[k])
					return false
		return true
	var told := func() -> Array: return w.view._written.map(func(x: Array) -> String: return x[2])
	ok("every group has its name", ids.all(func(id: String) -> bool: return id in told.call()))
	ok("and none lies on another", apart.call())
	await t.shot("78-names-apart")
	edits.add("groups", {"side": "west", "units": ["rifles:8"], "name": "Close to the edge", "at": desk.map_data.to_data(w.view.to_map(Vector2(w.view.size.x - 24.0, w.view.size.y * 0.8)))})
	await t._wait(0.3)
	var there: Array = w.view._written.filter(func(x: Array) -> bool: return x[2] == edits.ids("groups")[-1])
	ok("a name isn't cut off by the edge of the window", there.size() == 1 and there[0][1].end.x <= w.view.size.x)
	edits.undo()
	edits.begin("More")
	for i in 60:
		ids.append(edits.add("groups", {"side": "east", "units": ["rifles:8"], "name": "Another name %d" % i, "at": [i % 10 * 12 - 50, i / 10 * 12 - 30]}))
	edits.finish()
	await t._wait(0.3)
	ok("with too many, some wait", apart.call() and not ids.all(func(id: String) -> bool: return id in told.call()))
	var hidden: String = ids.filter(func(id: String) -> bool: return not id in told.call())[0]
	desk.choose([hidden])
	await t._wait(0.3)
	ok("but the chosen one has its name", hidden in told.call())
	desk.choose([])
	edits.undo()
	edits.undo()
	edits.begin("Many")
	for i in 400:
		edits.add("groups", {"side": "west", "units": ["rifles:8"], "name": "Group with a name %d" % i, "at": [i % 25 * 40 - 480, i / 25 * 40 - 300]})
	edits.finish()
	w.view.fit(w.view.whole(), 24.0)
	await t._wait(0.5)
	var took := [0.0]
	w.view._words.draw.disconnect(w.view._draw_words)
	w.view._words.draw.connect(func() -> void:
		var from := Time.get_ticks_usec()
		w.view._draw_words()
		took[0] = (Time.get_ticks_usec() - from) / 1000.0)
	w.view.refresh()
	await t._wait(0.3)
	print("  the names of 400 groups: %.1f ms, %d of them written" % [took[0], w.view._written.size()])
	w.files.drop_kept()


# --- Work that is never thrown away without a word ------------------------------------------------

func _kept_safe() -> void:
	print("--- what isn't saved is kept safe")
	var before: Dictionary = edits.scenario.duplicate(true)
	await _kept_scripts()
	await _kept_when_disk_is_full()
	await _kept_behind_a_battle()
	await _kept_from_others()
	await _kept_further()
	w._drop_sheet()
	w.files.fresh("")
	w.work_on(before, true)
	w.set_work("map")
	desk.take_layer("works")
	await t._wait(0.3)


# A script with a mistake in it isn't in the mission yet, but somebody wrote it.
func _kept_scripts() -> void:
	w.work_on(w.files.fresh("Scripts"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	edits.set_part(["events"], {"alarm": {"name": "Alarm", "when": {"after": "0:05"}, "do": [{"wait": "0:03"}]}})
	w.save()
	w._drop_sheet()
	await t._wait(0.2)
	w.set_work("mission")
	desk.choose(["events.alarm"])
	w._mission_sheet.show_as("script")
	await t._wait(0.2)
	var view: Control = w._mission_sheet.now()
	view._code.text += "\nevent(\"half_written\", { when = "
	view._typed()
	var mine: String = view._code.text
	await t._wait(1.0)
	ok("with an unfinished script not everything counts as saved", not w.is_saved())
	w._ask_leave(w.show_start)
	ok("so leaving asks first", w._sheet != null and w._empty == null)
	w._close_over()
	w.put_away()
	var folder: String = w.files.folder
	var name: String = w.files.name
	w.work_on(w.files.fresh("Between"), false)
	w._close_over()
	w.open_file(folder, name)
	ok("the safety copy is offered", w._sheet != null)
	await _answer(say("kept.take"))
	w._close_over()
	w.set_work("mission")
	desk.choose(["events.alarm"])
	w._mission_sheet.show_as("script")
	await t._wait(0.2)
	ok("and has the unfinished script", w._mission_sheet.now()._code.text == mine)
	w._mission_sheet.now().throw_away()
	w.save()
	w._drop_sheet()
	ok("thrown away and saved, nothing is left of it", w.is_saved() and w.files.kept_scenario().is_empty())
	w._mission_sheet.show_as("lines")
	w.set_work("map")


func _kept_when_disk_is_full() -> void:
	# A file where the folder should be: nothing can be written there.
	var good: String = w.files.kept
	var block: String = t.at.path_join("block")
	FileAccess.open(block, FileAccess.WRITE).store_string("x")
	w.files.kept = block
	edits.set_part(["title"], "Disk full")
	w.keep()
	ok("no copy is claimed that couldn't be written", w._saved.text == say("saved.no"))
	w.files.kept = good
	w._since_kept = w.KEEP_EVERY
	await t._wait(0.1)
	ok("and it is tried again without another change", w.files.kept_scenario().get("title") == "Disk full")
	w.save()
	w._drop_sheet()

	# The pack could be made, but not the scenario in it.
	w.work_on(w.files.fresh("Half a pack"), false)
	w._close_over()
	w.keep()
	var mine: String = w.files.mine
	var writer: RefCounted = w.files.writer
	w.files.writer = Refusing.new(writer)
	w.save()
	w._drop_sheet()
	w.files.writer = writer
	edits.set_part(["title"], "Half a pack, and more")
	w.put_away()
	ok("after a first save that failed the work is still offered", w.files.kept_new().any(func(one: Dictionary) -> bool: return one.title == "Half a pack, and more"))
	w.save()
	ok("and can be saved later", w.is_saved() and w.files.own().any(func(one: Dictionary) -> bool: return one.title == "Half a pack, and more") and w.files.mine == mine)
	w._drop_sheet()
	DirAccess.remove_absolute(block)


## A disk that is full when it comes to the scenario itself.
class Refusing extends RefCounted:
	var writer: RefCounted
	var why := "full"
	func _init(real: RefCounted) -> void:
		writer = real
	func save(path: String, data: Dictionary) -> bool:
		return false if path.contains("/scenarios/") else writer.save(path, data)
	func to_text(data: Dictionary) -> String:
		return writer.to_text(data)


# While a battle is tried, the window stands still. An assistant may go on working.
func _kept_behind_a_battle() -> void:
	w.link.turn_on()
	w.keep()
	t.editor.step_aside()
	var done: Dictionary = await ask("change", {"what": "a place", "do": [{"put": "places.behind", "as": {"at": [10, 10], "radius": 20}}]})
	await t._wait(0.2)
	ok("what an assistant changes during a try is kept at once", done.get("ok") != true or w.files.kept_scenario().get("places", {}).has("behind"))
	t.editor.come_back()
	w.link.turn_off()


func _kept_from_others() -> void:
	w.save()
	w._drop_sheet()
	# Another program writes a file that can't be read, and the maker saves.
	var file: String = w.files._file(w.files.folder, w.files.name)
	await t._wait(1.1)
	FileAccess.open(file, FileAccess.WRITE).store_string("{ \"title\": \"Theirs\", ")
	w._wait_look = 3.0
	await t._wait(0.1)
	edits.set_part(["title"], "Mine")
	w.save()
	ok("Save asks also when the other program's file couldn't be read", w._sheet != null and FileAccess.get_file_as_string(file).contains("Theirs"))
	await _answer(say("outside.over"))
	w._drop_sheet()

	# The pack was moved away, and the last changes were never saved.
	edits.set_part(["title"], "Moved away")
	w.keep()
	var folder: String = w.files.folder
	DirAccess.rename_absolute(folder, t.at.path_join("elsewhere"))
	w.work_on(w.files.fresh("Between"), false)
	w._close_over()
	ok("a safety copy is offered when its pack is gone", w.files.kept_new().any(func(one: Dictionary) -> bool: return one.title == "Moved away"))
	DirAccess.rename_absolute(t.at.path_join("elsewhere"), folder)
	ok("but not twice when it is there", not w.files.kept_new().any(func(one: Dictionary) -> bool: return one.title == "Moved away"))


func _kept_further() -> void:
	# A trigger gets another name while its script isn't finished.
	w.work_on(w.files.fresh("Further"), false)
	w._close_over()
	edits.set_part(["map", "code"], "W1-MADE-UP-1")
	edits.set_part(["events"], {"alarm": {"name": "Alarm", "when": {"after": "0:05"}, "do": [{"wait": "0:03"}]}})
	w.set_work("mission")
	desk.choose(["events.alarm"])
	w._mission_sheet.show_as("script")
	await t._wait(0.2)
	var view: Control = w._mission_sheet.now()
	view._code.text += "\nevent(\"half_written\", { when = "
	view._typed()
	await t._wait(1.0)
	var mine: String = view._code.text
	ok("an unfinished script", view._found.size() > 0)
	var now: String = mission.call_it("events.alarm", "Second alarm")
	desk.choose([now])
	await t._wait(0.2)
	ok("stays when its trigger gets another name: %s %s" % [now, w._mission_sheet.unfinished().keys()], view._code.text == mine.replace("event(\"alarm\"", "event(\"second_alarm\"") and w._mission_sheet.unfinished().keys() == [now])
	edits.undo()
	desk.choose(["events.alarm"])
	await t._wait(0.2)
	ok("and when that is taken back", view._code.text == mine)
	edits.redo()
	desk.choose([now])
	await t._wait(0.2)
	view._code.text = view._code.text.replace("\nevent(\"half_written\", { when = ", "").replace("wait(3)", "wait(4)")
	view._typed()
	view.settle()
	if view._clash:
		view._take_over(true)
	ok("finished, it changes the trigger under its new name: %s" % [mission.all_of("events")], mission.all_of("events").keys() == ["second_alarm"] and mission.all_of("events").second_alarm.do[0].wait == "0:04")
	w._mission_sheet.show_as("lines")

	# Saved dry runs before the mission has a file.
	w.work_on(_dry_mission(), false)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	w.tests.keep("hold", {"minutes": 1, "seed": 1, "then": [{"at": "0:10", "die": "riker"}]})
	w.put_away()
	var kept: String = w.files.kept_file()
	w.work_on(w.files.fresh("Between"), false)
	w._close_over()
	w.work_on(w.files.take_kept(kept), false)
	w._take_scripts(kept)
	w._close_over()
	ok("a dry run saved before the mission is in the safety copy: %s" % [w.tests.plans], w.tests.plans.has("hold"))
	w.save()
	w._drop_sheet()
	var folder: String = w.files.folder
	ok("and is written", w.files.reader(folder).files.has("dry/hold.json"))
	# Another mission of the same pack has one with the same name.
	var first: String = w.files.name
	ok("a campaign begins", w.missions.add("Next one", true) == "next_one")
	w.open_file(folder, "next_one")
	await t._wait(0.3)
	w._close_over()
	ok("a name that another mission's dry run has isn't free", not w.tests.is_free("hold"))
	# The campaign was written by somebody else meanwhile.
	var file: String = folder.path_join("campaigns/campaign.json")
	var other: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	other["about"] = "Written by hand"
	await t._wait(1.1)
	w.files.writer.save(file, other)
	w.missions.set_title("From here")
	other = JSON.parse_string(FileAccess.get_file_as_string(file))
	ok("what somebody else wrote into the campaign stays: %s, %s" % [other.get("title"), other.get("about")], other.title == "From here" and other.get("about") == "Written by hand")
	w.share_it()
	await t._wait(0.2)
	ok("Publish proposes the campaign's own words", w.share._fields.what.text == "Written by hand")
	w._drop_sheet()
	# Somebody of the campaign gets another name in one mission.
	w.open_file(folder, first)
	await t._wait(0.3)
	w._close_over()
	w.set_work("mission")
	w.missions.carry("riker", true)
	w.save()
	w._drop_sheet()
	ok("riker belongs to the whole pack", w.files.people().has("riker"))
	if mission.entry("people.riker") == null:
		mission.own_person("riker")
	now = mission.call_it("people.riker", "Colonel Riker")
	w.save()
	w._drop_sheet()
	var pack: RefCounted = w.files.reader(folder)
	ok("he stays the same man for the others: %s %s" % [now, pack.pack.people], pack.pack.people.riker.name == "Colonel Riker" and w.missions.carried() == ["riker"])
	# It is taken out of the list while it is open, and the maker goes back to it.
	DirAccess.make_dir_recursive_absolute(folder.path_join("media"))
	DirAccess.copy_absolute(t.box.path_join("../test_scenarios/test_range/media/calm.ogg"), folder.path_join("media/calm.ogg"))
	w.files.look_again()
	edits.set_part(["music"], {"calm": {"file": "media/calm.ogg"}})
	w.save()
	w._drop_sheet()
	w._remove_own(w.files.own().filter(func(o: Dictionary) -> bool: return o.folder == folder)[0])
	w._escape_over()
	ok("what lies in no file any more isn't called saved", w._empty == null and not w.is_saved())
	w.save()
	w._drop_sheet()
	pack = w.files.reader(w.files.folder)
	ok("it has a new place", w.files.folder != "" and DirAccess.dir_exists_absolute(w._removed.from))
	ok("saving it makes a whole pack again: %s" % [pack.files], w.files.folder != "" and pack.files.has("dry/hold.json") and pack.files.has("media/calm.ogg") and FileAccess.get_size(w.files.folder.path_join("media/calm.ogg")) > 0)
	# And one that is put back at once is the same as before.
	folder = w.files.folder
	w._remove_own(w.files.own().filter(func(o: Dictionary) -> bool: return o.folder == folder)[0])
	ok("taken out", w.files.folder == "" and not DirAccess.dir_exists_absolute(folder))
	for b in w._empty.find_children("*", "Button", true, false):
		if b.text.contains(w._removed.get("title", "?")):
			b.pressed.emit()
			break
	w._escape_over()
	ok("put back, it lies in its file again: %s" % w.files.folder, w.files.folder == folder and w.is_saved() and not w.files.is_changed_outside())


# --- An assistant --------------------------------------------------------------------------------

func shows(text: String) -> bool:
	return w.find_children("*", "Control", true, false).any(func(c: Node) -> bool: return (c is Label or c is Button) and c.text == text and c.is_visible_in_tree())


## Its marks on the map, the bar and the list. Leaves the mission as it was.
func _marks_and_list(at: Vector2) -> void:
	var before: String = JSON.stringify(edits.scenario)
	desk.choose([])
	var wish := "Put a second lookout north of the town. When it meets us, it falls back."
	var tools: RefCounted = w.link.tools
	await ask("change", {"what": "A second lookout", "wish": wish, "left": 2, "do": [
		{"put": "places.hill", "as": {"at": [at.x - 60, at.y - 160], "radius": 30}},
		{"put": "groups.scouts", "as": {"side": "east", "units": ["recon"], "at": "hill"}}]})
	ok("what it did is marked as new", tools.marks == {"places.hill": "new", "groups.scouts": "new"} and w.helper_mark("groups.scouts") == say("help.mark_new"))
	ok("a bar says that it is at work", w._helper_bar.visible and shows(say("help.count", {"done": 1, "all": 3})))
	await ask("change", {"what": "It falls back", "wish": wish, "left": 1, "do": [
		{"put": "events.falls_back", "as": {"when": {"notices": "scouts", "what": "west"}, "do": [{"order": "scouts", "do": "move", "place": "command_post"}]}},
		{"set": "places.command_post", "to": {"radius": 28}}]})
	ok("and changed is told from new", tools.marks.get("places.command_post") == "changed" and tools.marks.get("events.falls_back") == "new")
	desk.choose([])
	await t._wait(0.5)
	ok("the list shows the wish and every change", shows("“%s”" % wish) and shows("A second lookout") and shows("It falls back"))
	await look(at.x - 60, at.y - 60, 1.2)
	await t.shot("assistant-marks")

	await t.push(say("help.wait"))
	var got := await ask("change", {"what": "x", "do": [{"drop": "places.camp"}]})
	ok("Wait holds it back, and it hears why", got.get("ok") == false and got.text.contains("Wait") and edits.entry("places.camp") != null)
	var seen: Dictionary = await ask("look")
	ok("looking still works", seen.get("ok") == true)
	ok("Claude hears what the map is good for, as the maker does", seen.text.count("- good for ") == desk.what_for().size() and not desk.what_for().is_empty())
	print("    ", "\n    ".join(Array(seen.text.split("\n")).filter(func(line: String) -> bool: return "good for" in line)))
	await t.push(say("help.go_on"))
	await ask("change", {"what": "The old outpost goes", "wish": wish, "do": [{"set": "groups.lookout", "to": {"at": "camp", "order": null}}, {"set": "events.alarm", "to": {"do.0.place": "camp"}}, {"drop": "places.outpost"}]})
	ok("what is gone leaves its spot", tools.gone.has("places.outpost") and not tools.marks.has("places.outpost"))
	await t._wait(0.3)
	await t.shot("assistant-gone")
	w.set_work("mission")
	desk.take_layer("triggers")
	await t._wait(0.6)
	await t.shot("assistant-marks-lists")
	desk.choose(["events.falls_back"])
	await t._wait(0.4)
	ok("an open trigger says that it is new", shows("Claude: " + say("help.mark_new")))
	ok("the bar doesn't cover its head", not w._helper_bar.get_global_rect().intersects(w._mission_sheet._head.get_global_rect()))
	await t.shot("assistant-marks-trigger")
	desk.choose([])
	w.set_work("map")

	edits.change("places.hill", {"radius": 41})
	ok("what the maker changes loses its mark", not tools.marks.has("places.hill"))
	await t._wait(0.5)
	await t.push(say("help.undo_all"))
	await t._wait(0.2)
	ok("Undo all takes the whole wish back, and leaves what the maker changed", edits.entry("places.outpost") != null and edits.entry("groups.scouts") == null and edits.entry("places.hill") != null and edits.entry("places.command_post").radius == 25)
	ok("and takes the marks along", tools.marks.is_empty() and tools.gone.is_empty())
	got = await ask("look")
	ok("it hears of that", got.text.contains("took back") and got.text.contains("It falls back"))
	w.undo()
	ok("one undo brings all of it back", edits.entry("groups.scouts") != null and edits.entry("places.outpost") == null)
	w.redo()
	edits.remove(["places.hill"])

	await ask("change", {"what": "A flag", "wish": "a flag", "do": [{"put": "places.flag", "as": {"at": [at.x, at.y + 200], "radius": 12}}]})
	ok("the next wish has marks of its own", tools.marks == {"places.flag": "new"})
	desk.choose([])
	await t._wait(0.5)
	await t.push(say("help.keep_all"))
	await t._wait(0.3)
	ok("Keep all only takes the marks away", tools.marks.is_empty() and edits.entry("places.flag") != null and not shows(say("help.keep_all")))
	edits.remove(["places.flag"])
	ok("the mission is as it was", JSON.stringify(edits.scenario) == before)


## Asks as a program beside the game would: a file goes in, a file comes out.
func ask(tool: String, with := {}) -> Dictionary:
	_asked += 1
	return await ask_raw("ask_%d.json" % _asked, JSON.stringify({"tool": tool, "with": with}))

var _asked := 0


func ask_raw(file: String, text: String) -> Dictionary:
	var box: String = t.editor.folders.assistant
	var f := FileAccess.open(box.path_join("asks").path_join(file), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var answer := box.path_join("answers").path_join(file)
	for _i in 60:
		await t._wait(0.05)
		if FileAccess.file_exists(answer):
			var got = JSON.parse_string(FileAccess.get_file_as_string(answer))
			return got if got is Dictionary else {}
	return {}


## "Put Commander Riker and his guard here. When the lookout meets an enemy, the patrol comes, and when he dies, they strike back."
func riker(at: Vector2) -> Array:
	var spot := func(x: float, z: float) -> Array: return [at.x + x, at.y + z]
	return [
		{"put": "places.command_post", "as": {"at": spot.call(0, 0), "radius": 25}},
		{"put": "places.outpost", "as": {"at": spot.call(-150, 20), "radius": 40}},
		{"put": "places.camp", "as": {"at": spot.call(120, -60), "radius": 30}},
		{"put": "places.our_start", "as": {"at": spot.call(-420, 60), "radius": 30}},
		{"put": "people.riker", "as": {"name": "Commander Riker", "side": "east", "soldier": true}},
		{"put": "groups.guard", "as": {"side": "east", "units": ["rifles:6"], "at": "command_post", "people": ["riker"], "order": {"do": "hold", "place": "command_post"}}},
		{"put": "groups.lookout", "as": {"side": "east", "units": ["recon"], "at": "outpost", "order": {"do": "hold", "place": "outpost"}}},
		{"put": "groups.patrol", "as": {"side": "east", "units": ["rifles", "mg"], "at": "camp"}},
		{"put": "groups.squad", "as": {"side": "west", "units": ["rifles", "rifles"], "at": "our_start", "seat": "first"}},
		{"put": "goals.kill_riker", "as": {"do": "destroy", "group": "guard", "text": "Find Commander Riker"}},
		{"put": "events.alarm", "as": {"when": {"notices": "lookout", "what": "west"}, "do": [{"order": "patrol", "do": "move", "place": "outpost"}, {"warn": ["patrol"], "about": "$seen"}]}},
		{"put": "events.riker_dies", "as": {"when": {"dead": "riker"}, "do": [{"order": "patrol", "do": "attack", "place": "command_post"}]}},
	]


func _assistant() -> void:
	if w.link.on:
		w.link.turn_off()
	w.make_new()
	await t.write("Riker")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.push(say("pick.roll"))
	await t._wait(0.4)
	await t.push(say("pick.use"))
	await t._wait(0.6)
	var box: String = t.editor.folders.assistant
	ok("nothing listens before the maker turns it on", not FileAccess.file_exists(box.path_join("state.json")))
	await t.push(say("help.button"))
	await t.shot("assistant-off")
	await t.push(say("help.on"))
	await t._wait(0.2)
	ok("a press turns it on", w.link.on and FileAccess.file_exists(box.path_join("state.json")))
	ok("no program is put there, and none is named", not w.link.has_helper() and not FileAccess.file_exists(box.path_join(".mcp.json")))
	FileAccess.open(box.path_join("server.js"), FileAccess.WRITE).store_string("// the helper, put here by the maker")
	w.link.turn_off()
	w.link.turn_on()
	ok("with the helper there, Claude Code hears of it", FileAccess.file_exists(box.path_join(".mcp.json"))
		and FileAccess.get_file_as_string(box.path_join("server.js")).begins_with("// the helper, put"))
	DirAccess.remove_absolute(box.path_join("server.js"))
	w.link.turn_off()
	w.link.turn_on()
	ok("and without it no more", not FileAccess.file_exists(box.path_join(".mcp.json")))
	await t.shot("assistant-on")
	w._open_helper()

	var got := await ask("look")
	ok("it can look", got.get("ok") == true and got.text.contains("THE MAP") and got.text.contains("town"))
	var town: Dictionary = desk.entry(desk.ids("country.towns")[0])
	var at := Vector2(town.at[0], town.at[1]) + Vector2(town.radius + 50, 0)
	await look(at.x, at.y, 1.0)
	await t.move_to(on(at.x, at.y))
	await t.key(KEY_P)
	got = await ask("look")
	ok("it hears where \"there\" is", got.text.contains("pin A") and w.link.tools.pins[0].at.distance_to(at) < 3.0)
	got = await ask("ground", {"at": "A", "view": true})
	ok("it can ask what lies there", got.ok and got.text.contains("how far one sees") and got.text.contains("Houses within"))
	got = await ask("ground", {"at": "A", "to": desk.ids("country.towns")[1]})
	ok("and what stands in between", got.ok and got.text.contains("it is"))

	var before: String = JSON.stringify(edits.scenario)
	got = await ask("change", {"what": "A guard without a place", "do": [{"put": "places.x", "as": {"at": [0, 0], "radius": 20}}, {"put": "groups.guard", "as": {"side": "east", "units": ["riffles"], "at": "nowhere"}}]})
	ok("what the checker refuses changes nothing", got.ok == false and got.text.contains("rifles") and JSON.stringify(edits.scenario) == before)
	got = await ask("change", {"what": "Commander Riker, his guard, a lookout and a patrol", "do": riker(at)})
	ok("a whole wish is one step", got.ok and edits.scenario.groups.size() == 4 and edits.undo_text().contains("Commander Riker"))
	await look(at.x - 130, at.y, 1.3)
	w._open_helper()
	await t.shot("assistant-riker")
	w._open_helper()
	got = await ask("look")
	ok("it sees what is there now", got.text.contains("events.riker_dies") and got.text.contains("people.riker"))
	if DisplayServer.get_name() != "headless":
		got = await ask("picture", {"at": "A", "wide": 700})
		var image := Image.load_from_file(str(got.get("picture", ""))) if got.get("ok") else null
		ok("it gets a picture of the plan", image != null and image.get_width() == 1200)
		if t.options.has("shots") and image != null:
			image.save_png(t.options.shots.path_join("assistant-picture.png"))

	got = await ask("try", {"then": [{"at": "1:00", "put": "squad", "place": "outpost"}, {"at": "1:10", "notice": "lookout", "what": "squad"}, {"at": "3:00", "die": "riker"}, {"at": "5:00", "kill": "guard"}], "expect": {"ran": ["alarm", "riker_dies"], "ending": "won"}})
	ok("a dry run plays it", got.ok and not got.text.contains("Not as expected") and got.text.contains("won"))
	got = await ask("try", {"minutes": 3, "expect": {"never": ["alarm", "riker_dies"]}})
	ok("and shows that nothing comes without a reason", got.ok and not got.text.contains("Not as expected"))

	got = await ask("change", {"what": "Far away", "wish": "somewhere far", "left": 1, "do": [{"put": "places.far", "as": {"at": [9000, 0], "radius": 20}}]})
	ok("it is told when something lies outside the map", got.ok and got.text.contains("outside the map"))
	await ask("change", {"what": "Not so far", "wish": "somewhere far", "do": [{"move": "places.far", "to": "A"}]})
	var two: Array = w.link.tools.made.slice(-2)
	ok("changes for one wish belong together", two[0].request == two[1].request and two[0].left == 1 and two[1].wish == "somewhere far" and w.link.tools.made[0].request != two[0].request)
	await ask("take_back")
	await ask("take_back")
	await _marks_and_list(at)
	w.link.may_change = false
	got = await ask("change", {"what": "x", "do": [{"drop": "places.camp"}]})
	ok("it can be kept to looking", got.ok == false and got.text.contains("only look") and edits.entry("places.camp") != null and (await ask("look")).ok)
	w.link.may_change = true

	got = await ask("change", {"what": "The patrol stops at its camp", "do": [{"set": "events.alarm", "to": {"do.0.place": "camp", "do.1": {"wait": "0:10"}}}, {"rename": "places.camp", "name": "hollow"}]})
	ok("it can change a line inside a trigger, and a name everywhere", got.ok and edits.entry("events.alarm").do[0].place == "hollow" and edits.entry("events.alarm").do.size() == 2 and edits.entry("groups.patrol").at == "hollow")
	got = await ask("change", {"what": "x", "do": [{"set": "events.alarm", "to": {"do.7.place": "hollow"}}]})
	ok("a spot that isn't there is refused", got.ok == false and got.text.contains("do.7.place"))
	await ask("take_back")

	# Triggers as text, and unit types.
	var text := "-- He is avenged\nevent(\"riker_dies\", {\n  when = dead(\"riker\"),\n  run = function(e)\n    wait(5)\n    order(\"patrol\", \"attack\", \"command_post\")\n    alarmed = true\n  end,\n})\n"
	got = await ask("change", {"what": "They wait a moment", "do": [{"script": "alarmed = false\n" + text}]})
	ok("a trigger can be sent as a script", got.ok and edits.entry("events.riker_dies").do.size() == 3 and edits.entry("values.alarmed") != null and edits.entry("events.alarm") != null)
	got = await ask("read", {"ids": ["events.riker_dies"], "script": true})
	ok("and comes back the same", got.ok and got.text.strip_edges() == text.strip_edges())
	got = await ask("change", {"what": "x", "do": [{"script": text.replace("\"command_post\"", "\"comand_post\"")}]})
	ok("a wrong name is told with its line", got.ok == false and got.text.contains("line 6 of your script") and got.text.contains("command_post"))
	got = await ask("change", {"what": "x", "do": [{"script": text.replace("wait(5)", "wait(5")}]})
	ok("and a slip in the script, too", got.ok == false and got.text.contains("line "))
	w.link.tools.unfinished = {"events.riker_dies": true}
	got = await ask("change", {"what": "x", "do": [{"script": text}]})
	ok("not while the maker writes the same one", got.ok == false and got.text.contains("writing the script"))
	w.link.tools.unfinished = {}
	got = await ask("change", {"what": "Lookouts of our own", "do": [{"put": "unit_types.night_eyes", "as": {"from": "recon", "name": "Night eyes", "sight": 150}}, {"set": "groups.lookout", "to": {"units": ["night_eyes"]}}, {"rename": "unit_types.night_eyes", "name": "owls"}]})
	ok("it makes a unit type and uses it", got.ok and edits.entry("groups.lookout").units == ["owls"] and edits.entry("unit_types.owls").sight == 150)
	await ask("take_back")
	await ask("take_back")

	# A name for several groups.
	got = await ask("change", {"what": "The reserves", "do": [{"put": "lists.reserves", "as": ["patrol", "lookout"]}, {"put": "events.all_lost", "as": {"when": {"gone": "reserves"}, "do": [{"wait": "0:01"}]}}]})
	ok("it gives several groups one name", got.ok and edits.scenario.lists == {"reserves": ["patrol", "lookout"]} and (await ask("look")).text.contains("lists.reserves"))
	got = await ask("change", {"what": "x", "do": [{"put": "lists.reserves", "as": ["patrol", "nobody"]}]})
	ok("only groups that are there", got.ok == false and edits.scenario.lists.reserves.size() == 2)
	got = await ask("change", {"what": "x", "do": [{"set": "lists.reserves", "to": {"a": 1}}]})
	ok("and only as a whole", got.ok == false and got.text.contains("Write all of it"))
	got = await ask("change", {"what": "Another name", "do": [{"rename": "lists.reserves", "name": "second_line"}, {"rename": "groups.patrol", "name": "walkers"}]})
	ok("a new name goes everywhere", got.ok and edits.scenario.lists == {"second_line": ["walkers", "lookout"]} and edits.entry("events.all_lost").when.gone == "second_line")
	await ask("take_back")
	await ask("change", {"what": "No list", "do": [{"drop": ["lists.reserves", "events.all_lost"]}]})
	ok("and it can go", edits.scenario.lists.is_empty())
	await ask("take_back")
	await ask("take_back")

	# Both at the same time.
	edits.change("places.camp", {"radius": 44})
	got = await ask("change", {"what": "A larger camp", "do": [{"set": "places.camp", "to": {"radius": 50}}]})
	ok("it doesn't write over what the maker has just changed", got.ok == false and got.text.contains("44") and edits.entry("places.camp").radius == 44)
	got = await ask("change", {"what": "A larger camp", "do": [{"set": "places.camp", "to": {"radius": 50}}]})
	ok("but may, once it has seen it", got.ok and edits.entry("places.camp").radius == 50)
	edits.change("places.outpost", {"radius": 33})
	got = await ask("take_back", {"step": w.link.tools.made[0].step})
	ok("an older change can be taken back, and later work stays", got.ok and not edits.scenario.groups.has("guard") and edits.entry("places.outpost") != null and got.text.contains("places.outpost"))
	w.undo()
	ok("that can be undone, too", edits.scenario.groups.has("guard"))
	got = await ask("take_back")
	ok("the last one is just undone", got.ok and edits.entry("places.camp").radius == 44)
	edits.change("places.camp", {"locked": true})
	await ask("look")
	got = await ask("change", {"what": "Move the camp", "do": [{"move": "places.camp", "by": [10, 0]}]})
	ok("what is locked stays", got.ok == false and got.text.contains("locked"))
	edits.change("places.camp", {"locked": null})
	await ask("look")

	# While the maker drags, it waits.
	desk.take_tool("", "")
	desk.take_layer("places")
	var hold := on(edits.entry("places.camp").at[0], edits.entry("places.camp").at[1])
	await look(edits.entry("places.camp").at[0], edits.entry("places.camp").at[1], 1.3)
	hold = on(edits.entry("places.camp").at[0], edits.entry("places.camp").at[1])
	await t.move_to(hold)
	await t.press(hold, true)
	await t.move_to(hold + Vector2(40, 0), 1)
	var steps: int = w.link.tools.made.size()
	var late := func() -> void:
		await t._wait(0.6)
		ok("it waits while the maker drags", w.link.tools.made.size() == steps)
		await t.press(hold + Vector2(40, 0), false)
	late.call()
	got = await ask("change", {"what": "A note", "do": [{"put": "about", "as": "A hunt for one man."}]})
	ok("and goes on afterwards", got.ok and edits.scenario.about == "A hunt for one man.")

	await _many_by_asking()
	await _bad_asks()
	var listed: Array = JSON.parse_string(FileAccess.get_file_as_string(t.box.path_join("assistant/tools.json"))).tools.map(func(one: Dictionary) -> String: return one.name)
	var known := true
	for tool in listed:
		known = known and not (await ask(tool)).text.contains("There is no tool")
	ok("every tool that is listed is there", known and (await ask("format_disk")).text.contains("There is no tool"))

	# The land from the code becomes the maker's own with the first change, as it does by hand.
	var wood: String = desk.ids("country.woods")[0]
	got = await ask("change", {"what": "No wood here", "do": [{"drop": wood}]})
	ok("land from the code can be changed", got.ok and desk.is_drawn("country.woods") and edits.entry(wood) == null)
	w.undo()
	ok("and comes back with one undo", not desk.is_drawn("country.woods"))

	await _four_wishes(at)

	var state := FileAccess.open(box.path_join("state.json"), FileAccess.WRITE)
	state.store_string("{\"open\": true, \"by\": \"another\"}")
	state.close()
	got = await ask("look")
	ok("a second window that was turned on takes over", got.is_empty() and not w.link.on and w.link.why != "" and FileAccess.file_exists(box.path_join("state.json")))
	w.link.turn_on()
	ok("and can be taken back from", (await ask("look")).ok)
	w.link.turn_off()
	ok("off means nothing listens", not FileAccess.file_exists(box.path_join("state.json")) and (await ask("look")).is_empty())
	DirAccess.remove_absolute(box.path_join("asks/ask_%d.json" % _asked))


## The mission this was built for, wish by wish: "put some NPCs there", a commander, a lookout with a unit type of its own,
## "these go over there when this one notices an enemy", "and a counter-attack when Commander Riker dies".
func _four_wishes(at: Vector2) -> void:
	for part in ["events", "groups", "people", "places", "talks", "goals", "values", "unit_types"]:
		if edits.scenario.get(part) is Dictionary and not edits.scenario[part].is_empty():
			edits.set_part([part], {})
	await ask("look")
	var spot := func(x: float, z: float) -> Array: return [at.x + x, at.y + z]
	var wishes := {
		"Commander Riker and his guard": [
			{"put": "places.command_post", "as": {"at": spot.call(0, 0), "radius": 25}},
			{"put": "places.our_start", "as": {"at": [at.x * 0.3, at.y * 0.3], "radius": 30}},
			{"put": "people.riker", "as": {"name": "Commander Riker", "side": "east", "soldier": true, "skill": "veteran", "leader": true, "sign": "when_noticed"}},
			{"put": "groups.guard", "as": {"side": "east", "units": ["rifles:6"], "at": "command_post", "people": ["riker"], "owner": "story", "order": {"do": "hold", "place": "command_post"}}},
			{"put": "groups.squad", "as": {"side": "west", "units": ["rifles", "rifles"], "at": "our_start", "seat": "first"}},
			{"put": "goals.kill_riker", "as": {"do": "story", "text": "Find Commander Riker"}}],
		"Three lookouts who see far, and a patrol": [
			{"put": "unit_types.watchers", "as": {"from": "rifles", "name": "Watchers", "men": ["rifleman", "rifleman", "rifleman"], "sight": 140}},
			{"put": "places.outpost", "as": {"at": spot.call(-150, 20), "radius": 40}},
			{"put": "places.camp", "as": {"at": spot.call(120, -60), "radius": 30}},
			{"put": "groups.lookout", "as": {"side": "east", "units": ["watchers"], "at": "outpost", "owner": "story", "order": {"do": "hold", "place": "outpost"}}},
			{"put": "groups.patrol", "as": {"side": "east", "units": ["rifles"], "at": "camp", "owner": "story"}}],
		"The patrol comes when the lookout notices an enemy": [
			{"script": "event(\"lookout_sees\", {\n  when = notices(\"lookout\", \"west\"),\n  run = function(e)\n    warn({ \"patrol\" }, e.seen)\n    order(\"patrol\", \"move\", \"outpost\")\n  end,\n})"}],
		"A counter-attack when Commander Riker dies": [
			{"put": "places.reserve_camp", "as": {"at": spot.call(260, 80), "radius": 30}},
			{"put": "groups.reserve", "as": {"side": "east", "units": ["rifles", "rifles"], "at": "reserve_camp", "owner": "story", "waits": true}},
			{"put": "goals.beat_reserve", "as": {"do": "destroy", "group": "reserve", "waits": true, "text": "Beat back the counter-attack"}},
			{"put": "events.riker_dies", "as": {"when": {"dead": "riker"}, "do": [{"start": "beat_reserve"}, {"finish": "kill_riker"}, {"send": "reserve"}, {"order": "reserve", "do": "attack", "place": "command_post"}]}}],
	}
	var first: int = w.link.tools.made.size()
	var good := true
	for what in wishes:
		var got := await ask("change", {"what": what, "wish": what, "do": wishes[what]})
		if got.get("ok") != true:
			print("        refused: ", got.get("text"))
			good = false
	ok("the whole mission comes from four wishes", good and w.link.tools.made.size() == first + 4)
	var through := {"then": [{"at": "1:00", "put": "squad", "place": "outpost"}, {"at": "1:10", "notice": "lookout", "what": "squad"}, {"at": "4:00", "die": "riker"}, {"at": "8:00", "kill": "reserve"}],
		"expect": {"ran": ["lookout_sees", "riker_dies"], "done": ["kill_riker", "beat_reserve"], "ending": "won"}}
	var got := await ask("try", through)
	ok("it plays from the lookout to the counter-attack and its end", got.ok and not got.text.contains("Not as expected") and got.text.contains("reserve: attack command_post"))
	got = await ask("try", {"minutes": 5, "expect": {"never": ["lookout_sees", "riker_dies"]}})
	ok("and nothing of it happens by itself", got.ok and not got.text.contains("Not as expected"))
	got = await ask("try", {"through": true})
	ok("with the players' part played, too, it can be won", got.ok and got.text.begins_with("Ended with \"won\"") and got.text.contains("as a `then` of your own"))

	var before: String = JSON.stringify(edits.scenario)
	await t.key(KEY_2, true)
	await layer("triggers")
	var shown := true
	for id in ["events.lookout_sees", "events.riker_dies"]:
		desk.choose([id])
		for view in ["lines", "nodes", "script"]:
			sheet.show_as(view)
			await t._wait(0.05)
			shown = shown and sheet.view == view and sheet.id == id
			if id == "events.lookout_sees":
				await t.shot("assistant-sees-" + view)
	ok("both triggers show as sentences, nodes and script, and none of it changes the mission", shown and JSON.stringify(edits.scenario) == before)
	sheet.show_as("lines")
	await layer("groups")      # the window remembers it for the tries after this one
	await escape(3)
	await t.key(KEY_1, true)

	# Each wish alone, while the others stay.
	var had := {}
	for i in range(3, -1, -1):
		var one: Dictionary = w.link.tools.made[first + i]
		var was: String = JSON.stringify(edits.scenario)
		got = await ask("take_back", {"step": one.step})
		var left := true
		for id in one.ids:
			left = left and edits.entry(id) == null
		had[i] = got.get("ok") == true and left
		# The last one is simply undone, so it comes back with redo.
		if i == 3:
			w.redo()
		else:
			w.undo()
		had[i] = had[i] and JSON.stringify(edits.scenario) == was
		await ask("look")
	ok("each of the four can be taken back alone", had.values() == [true, true, true, true])


# Things on the PC that get in the way of the letterbox.
func _letterbox_troubles() -> void:
	print("--- troubles with the letterbox")
	var box: String = t.editor.folders.assistant
	w.link.turn_off()
	var own: String = t.at.path_join("mine/own")
	DirAccess.make_dir_recursive_absolute(own)
	FileAccess.open(own.path_join("letter.txt"), FileAccess.WRITE).store_string("mine")
	DirAccess.make_dir_recursive_absolute(box)
	DirAccess.remove_absolute(box.path_join("answers"))
	var dir := DirAccess.open(box)
	if dir.create_link(own, box.path_join("answers")) == OK:
		ok("a folder that leads elsewhere isn't used", not w.link.turn_on() and not w.link.on and w.link.why != "")
		ok("and nothing in it is deleted", FileAccess.file_exists(own.path_join("letter.txt")))
		DirAccess.remove_absolute(box.path_join("answers"))
	DirAccess.remove_absolute(own.path_join("letter.txt"))
	DirAccess.remove_absolute(own)
	ok("without it, it is turned on", w.link.turn_on())

	# Somebody writes to Claude, and the game is minimised. Without a window manager it can't be, so then this tries less.
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		await t._wait(0.5)
		var how := "minimised" if not DisplayServer.window_can_draw() else "not minimised"
		var got: Dictionary = await ask("picture")
		ok("a picture is made (%s)" % how, got.get("ok") == true and FileAccess.file_exists(str(got.get("picture"))))
		ok("and the next ask is answered (%s)" % how, (await ask("look")).get("ok") == true)
		DisplayServer.window_set_mode(mode)
		await t._wait(0.5)
	w.link.turn_off()


func _many_by_asking() -> void:
	var spot := Vector2.INF
	for x in range(-400, 400, 50):
		for z in range(-400, 400, 50):
			desk._know_ground()
			if spot == Vector2.INF and range(9).all(func(i: int) -> bool: return desk.street.check.has_room(Rect2(x + i % 3 * 50 - 10, z + i / 3 * 50 - 10, 20, 20))):
				spot = Vector2(x, z)
	var area := [[spot.x, spot.y], [spot.x + 110, spot.y + 100]]
	var before: String = JSON.stringify(edits.scenario)
	var got := await ask("change", {"what": "A hamlet", "do": [{"build": "mixed", "in": area, "roads": true}, {"build": "tree", "along": [[spot.x, spot.y - 6], [spot.x + 100, spot.y - 6]]}]})
	var houses: Array = edits.ids("buildings")
	ok("Claude lays a village with its roads: %d houses, %s" % [houses.size(), got.text.left(300)], got.ok and houses.size() > 8 and desk.is_drawn("country.roads") and edits.ids("props").size() > 8)
	await t._wait(1.0)
	got = await ask("change", {"what": "Shelled", "do": [{"ruin": area, "share": 50}, {"build": "crater", "in": area, "gap": "wide"}]})
	var down: int = houses.filter(func(id: String) -> bool: return edits.entry(id).get("damage") == 100).size()
	ok("and lets half of it be shelled: %d of %d" % [down, houses.size()], got.ok and absi(down * 2 - houses.size()) < 5 and edits.ids("craters").size() > 5)
	var h: Dictionary = desk.survey.houses[0]
	got = await ask("change", {"what": "One less", "do": [{"clear": [[h.at[0] - 25, h.at[1] - 25], [h.at[0] + 25, h.at[1] + 25]]}]})
	ok("and takes houses of the map away: %s" % got.text.left(200), got.ok and edits.ids("changes").size() > 0 and edits.ids("changes").all(func(id: String) -> bool: return edits.entry(id).get("gone") == true))
	for i in 3:
		edits.undo()
	ok("each is one step", JSON.stringify(edits.scenario) == before)
	await t._wait(1.0)
	desk._know_ground()
	var stream: PackedVector2Array = desk.map_data.points_of("country.rivers", desk.survey.country.rivers.values()[0])
	var near := stream[0]
	for i in range(1, stream.size()):
		var p := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, stream[i - 1], stream[i])
		near = p if p.length() < near.length() else near
	got = await ask("change", {"what": "A way over", "do": [{"build": "causeway", "along": [desk.map_data.to_data(near)]}, {"build": "house", "in": area, "yard": "garden"}]})
	ok("Claude lays a causeway and houses with gardens: %s" % got.text.left(200), got.ok and edits.ids("props").size() == 1 and edits.entry(edits.ids("props")[0]).points.size() == 2 and desk.with_yards() > 3)
	edits.undo()
	got = await ask("change", {"what": "A pond with a bridge", "do": [{"put": "country.lakes.pond", "as": {"kind": "lake", "points": [[spot.x + 55, spot.y + 50]], "width": 40}}, {"build": "bridge", "along": [[spot.x + 55, spot.y + 50]]}]})
	ok("and a bridge over water of the same step: %s" % got.text.left(300), got.ok and edits.ids("props").size() == 1)
	edits.undo()
	await t._wait(1.0)
	got = await ask("change", {"what": "Hills in the west", "do": [{"build": "hills", "in": [[-700, -700], [0, 700]], "amount": "many", "height": 10}]})
	var hills: Array = edits.ids("country.hills")
	ok("Claude rolls hills over a part of the map: %d, %s" % [hills.size(), got.text.left(200)], got.ok and hills.size() > 2 and hills.all(func(id: String) -> bool: return edits.entry(id).points.all(func(p: Array) -> bool: return p[0] <= 0.0)))
	edits.undo()
	ok("as one step, too", JSON.stringify(edits.scenario) == before)
	await t._wait(1.0)


func _bad_asks() -> void:
	var before: String = JSON.stringify(edits.scenario)
	var good := true
	for one in ["", "{", "[]", "7", "{\"tool\": 3}", "{\"tool\": \"change\", \"with\": 4}", "{\"tool\": \"format_disk\"}"]:
		_asked += 1
		var got := await ask_raw("ask_%d.json" % _asked, one)
		good = good and got.get("ok") == false and got.text != ""
	for with in [{}, {"what": 3, "do": []}, {"what": "x", "do": {}}, {"what": "x", "do": [3]}, {"what": "x", "do": [{}]}, {"what": "x", "do": [{"put": 3, "as": {}}]},
			{"what": "x", "do": [{"put": "places.a", "as": 3}]}, {"what": "x", "do": [{"put": "places.A b", "as": {}}]}, {"what": "x", "do": [{"put": "../../x", "as": {}}]},
			{"what": "x", "do": [{"put": "map", "as": {}}]}, {"what": "x", "do": [{"put": "events", "as": {}}]}, {"what": "x", "do": [{"put": "format", "as": 2}]},
			{"what": "x", "do": [{"drop": "title"}]}, {"what": "x", "do": [{"drop": ["groups.nobody"]}]}, {"what": "x", "do": [{"move": "groups.guard", "by": [1, 1]}]},
			{"what": "x", "do": [{"move": "places.camp", "by": "far"}]}, {"what": "x", "do": [{"turn": "places.camp", "degrees": "left"}]},
			{"what": "x", "do": [{"put": "places.a", "as": {"at": "here"}}]}, {"what": "x", "do": [{"put": "groups.a", "as": {"side": [], "units": {}, "at": 4}}]},
			{"what": "x", "do": [{"put": "works.a", "as": {"kind": [], "points": 3}}]}, {"what": "x", "do": [{"put": "country.woods.a", "as": {"outline": [[0, 0]]}}]},
			{"what": "x", "do": [{"put": "stages", "as": {"a": 1}}]}, {"what": "x", "do": [{"script": 4}]}, {"what": "x", "do": [{"script": ""}]}, {"what": "x", "do": [{"script": "os.exit()"}]}, {"what": "x", "do": [{"script": "x = 1", "drop": "events.alarm"}]}, {"what": "x", "do": [{"put": "events.a", "as": {"when": 3, "do": 4}}]},
			{"what": "x", "do": [{"put": "people.a", "as": {"name": {}, "side": 3}}]},
			{"what": "x", "do": [{"build": 3, "in": [[0, 0], [9, 9]]}]}, {"what": "x", "do": [{"build": "house"}]}, {"what": "x", "do": [{"build": "house", "in": [[0, 0], [0, 0]]}]}, {"what": "x", "do": [{"build": "house", "along": [[0, 0]]}]},
			{"what": "x", "do": [{"build": "trench", "along": [[0, 0], [9, 9]]}]}, {"what": "x", "do": [{"build": "tree", "in": [[0, 0], [9, 9]], "roads": true}]}, {"what": "x", "do": [{"build": "house", "in": [[0, 0], [90, 90]], "gap": {}}]},
			{"what": "x", "do": [{"build": "hills", "amount": []}]}, {"what": "x", "do": [{"build": "hills", "in": 4}]}, {"what": "x", "do": [{"build": "bridge"}]}, {"what": "x", "do": [{"build": "bridge", "along": [4, {}]}]}, {"what": "x", "do": [{"build": "causeway", "along": [[9000, 9000]]}]}, {"what": "x", "do": [{"build": "tree", "in": [[0, 0], [9, 9]], "yard": "garden"}]}, {"what": "x", "do": [{"build": "house", "in": [[0, 0], [9, 9]], "yard": []}]}, {"what": "x", "do": [{"build": "hills", "height": "high"}]}, {"what": "x", "do": [{"build": "hills", "on": 1}]}, {"what": "x", "do": [{"ruin": "everything"}]}, {"what": "x", "do": [{"ruin": [[5000, 5000], [5010, 5010]]}]}, {"what": "x", "do": [{"clear": [[0, 0], [90, 90]], "share": "all"}]}]:
		var got := await ask("change", with)
		if got.get("ok") != false:
			print("        let through: ", JSON.stringify(with))
			good = false
	for one in [["read", {}], ["read", {"ids": [3]}], ["ground", {}], ["ground", {"at": {}}], ["show", {}], ["show", {"ids": 3}], ["take_back", {"step": "x"}],
			["try", {"then": 3}], ["try", {"then": [{"at": "1:00", "kill": 4}]}], ["words", {"about": "nonsense"}]]:
		var got := await ask(one[0], one[1])
		if got.is_empty() or got.text == "":
			print("        no answer: ", one)
			good = false
	ok("a wrong ask gets an answer in words", good)
	ok("and changes nothing", JSON.stringify(edits.scenario) == before)


# --- The mission ---------------------------------------------------------------------------------

var mission: RefCounted:
	get: return w.mission
var sheet: Control:
	get: return w._mission_sheet


func _chip(spot: String) -> bool:
	await t.still()
	var chip: Variant = sheet._find_chip(sheet.now(), spot)
	if chip == null:
		return false
	await t.click(chip.get_global_rect().get_center())
	await t._wait(0.05)
	# The check that runs a moment after each change can draw the sentence anew between press and release.
	if not is_instance_valid(chip) and not is_instance_valid(w.blank._find):
		await t.click(sheet._find_chip(sheet.now(), spot).get_global_rect().get_center())
		await t._wait(0.05)
	return true


## Types into the open list and takes the first that fits.
func _take(text: String) -> void:
	await t.write(text)
	await t._wait(0.05)
	await t.key(KEY_ENTER)
	await t._wait(0.1)


## "These units go over there when this unit notices an enemy", with the mouse and the keys alone.
func _mission() -> void:
	await escape(3)
	# The tries before this one leave groups and triggers of their own.
	for part in ["events", "groups", "people", "places", "talks", "goals", "values"]:
		if edits.scenario.get(part) is Dictionary and not edits.scenario[part].is_empty():
			edits.set_part([part], {})
	await t.key(KEY_2, true)
	ok("Ctrl+2 goes to the mission", desk.work == "mission" and desk.layer == "groups")
	var works: int = edits.ids("works").size()
	await look(0, 0, 1.6)
	await t.push(mission.unit_name("rifles"))
	ok("a unit is a tool", desk.tool.layer == "groups")
	await t.click(on(-80, 40))
	await t._wait(0.05)
	ok("a click places a group", mission.ids("groups").size() == 1)
	await t.shot("30-first-group")
	desk.side = "east"
	await t.click(on(60, -40))
	await t.click(on(120, 60))
	await escape(2)
	var ids: Array = mission.ids("groups")
	ok("three groups, two of them of the other side", ids.size() == 3 and mission.side_of(ids[2]) == "east")
	# Whoever gets another side can't keep a role of the old one.
	edits.begin("")
	edits.set_part(["seats"], {"first": {"name": "First", "side": "west"}, "other": {"name": "Other", "side": "east"}})
	edits.set_part(["groups", mission.name_of(ids[0]), "seat"], "first")
	edits.set_part(["groups", mission.name_of(ids[2]), "owner"], "frozen")
	edits.finish()
	var as_before := JSON.stringify(edits.scenario)
	mission.to_side(ids, "east")
	ok("a group that goes to another side gets a role there", mission.entry(ids[0]).side == "east" and mission.entry(ids[0]).get("seat") == "other")
	edits.set_part(["seats", "other"], null)
	mission.to_side(ids, "west")
	ok("several at once", ids.all(func(id: String) -> bool: return mission.side_of(id) == "west") and mission.entry(ids[1]).get("seat") == "first")
	ok("frozen ones stay frozen", mission.leader(mission.entry(ids[2])) == "frozen" and not mission.entry(ids[2]).has("seat"))
	desk.choose([ids[0]])
	await t._wait(0.1)
	await t.push("East")
	ok("the panel gives it to a side without players, and its role goes", mission.side_of(ids[0]) == "east" and not mission.entry(ids[0]).has("seat"))
	for i in 4:
		edits.undo()
	ok("each is one step to undo", JSON.stringify(edits.scenario) == as_before)
	edits.undo()
	desk.choose([ids[2]])
	await t.drag([on(120, 60), on(120, 90)])
	ok("a group can be dragged", mission.entry(ids[2]).at[1] > 80)
	await t.key(KEY_R)
	ok("and turned", mission.entry(ids[2]).get("facing") != null)
	await t.key(KEY_F2)
	await t._wait(0.05)
	await t.write("Patrol")
	await t.key(KEY_ENTER)
	await t._wait(0.05)
	ids[2] = "groups.patrol"
	ok("F2 gives it a name, also in the file, and it stays chosen", mission.title(ids[2]) == "Patrol" and desk.chosen == [ids[2]])
	desk.choose([ids[1]])
	await t.key(KEY_F2)
	await t._wait(0.05)
	await t.write("Lookout")
	await t.key(KEY_ENTER)
	ids[1] = "groups.lookout"
	await layer("areas")
	desk.take_tool("areas", desk.kinds("areas")[0] if not desk.kinds("areas").is_empty() else "")
	await t.drag([on(-20, -10), on(0, 5)])
	await escape(2)
	ok("an area is drawn", mission.ids("areas").size() == 1)
	desk.choose([mission.ids("areas")[0]])
	await t.key(KEY_F2)
	await t._wait(0.05)
	await t.write("Bridge")
	await t.key(KEY_ENTER)
	await t.shot("31-map")

	desk.choose([ids[1]])
	await t.key(KEY_T)
	await t._wait(0.05)
	ok("T asks what happens to it", w.blank.is_open())
	await t.shot("32-when-this")
	await _take("lost half")
	await t._wait(0.05)
	await _take("order a group")
	await t._wait(0.2)
	ok("and makes a trigger", mission.ids("triggers").size() == 1 and desk.layer == "triggers" and sheet.visible)
	ok("the first empty blank is open", w.blank.is_open())
	await t.shot("33-first-blank")
	await _take("Patrol")
	await t._wait(0.2)
	ok("then the next one", w.blank.is_open())
	await _take("Attack")
	await t._wait(0.2)
	await _take("Bridge")
	await t._wait(0.2)
	var trigger: Dictionary = mission.entry(mission.ids("triggers")[0])
	ok("that's the whole trigger", _same(trigger.get("when"), {"half": mission.name_of(ids[1])}) and trigger.do.size() == 1 and trigger.do[0].order == mission.name_of(ids[2]) and trigger.do[0].do == "attack" and trigger.do[0].get("place") == mission.name_of(mission.ids("areas")[0]))
	await t._wait(0.6)
	ok("without a mistake in it", sheet.problems_at("do.0", true).is_empty() and sheet.problems_at("when", true).is_empty())
	await t.shot("34-lines")
	ok("the ground stayed as it was", edits.ids("works").size() == works)
	var before := JSON.stringify(edits.scenario)
	var count := 0
	while mission.ids("groups").size() > 0 and count < 60:
		await t.push(w._undo.tooltip_text)
		count += 1
	ok("all of it can be undone", mission.ids("groups").is_empty() and mission.ids("triggers").is_empty())
	for i in count:
		await t.push(w._redo.tooltip_text)
	ok("and done again", JSON.stringify(edits.scenario) == before)
	await t.key(KEY_1, true)
	ok("Ctrl+1 goes back to the map", desk.work == "map" and not sheet.visible)


## What a maker meets who has never built anything: what is missing is said in the words of the window, and leads there.
func _first_steps() -> void:
	await escape(3)
	w.work_on(w.files.fresh("First steps"), false)
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w._close_picker()
	await t.key(KEY_1, true)
	await t._wait(0.6)
	ok("the map alone doesn't claim that all is well", w._count.text == say("problems.none_map"))
	await t.key(KEY_S, true)
	await t._wait(0.1)
	ok("saving says that it can't be played yet", w.is_saved() and w._toast_text.text.contains(say("problem.no_end")))
	await t.push(say("problems.to_mission", {"count": 3}))
	await t._wait(0.5)
	ok("a click leads to the mission", desk.work == "mission")
	ok("what isn't there yet is a step and no mistake: %s" % w._count.text, w._count.text == say("problems.steps_left", {"count": 3}) and w._problems.get_child_count() == 1)
	await t.click(w._count.get_global_rect().get_center())
	await t._wait(0.1)
	ok("a click on it begins that step", desk.tool.layer == "groups")
	desk.take_tool("", "")
	desk.choose([])
	ok("nothing speaks of events or seats", w.found.size() > 1 and w.found.all(func(f: Dictionary) -> bool: return not f.text.contains("event") and not f.text.contains("seat")))
	w._go_to_problem(w.found.filter(func(f: Dictionary) -> bool: return str(f.where) == "goals")[0])
	ok("what is wrong with no single thing leads to its list", desk.layer == "goals")
	w._go_to_problem(w.found.filter(func(f: Dictionary) -> bool: return str(f.where).begins_with("seats"))[0])
	ok("a player without a group leads to the role, where one can be given to them", desk.work == "mission" and desk.chosen == ["seats.first"])
	desk.choose([])
	await layer("groups")
	await look(0, 0, 1.6)
	for side in ["west", "east"]:
		desk.side = side
		desk.take_tool("groups", "rifles")
		await t.click(on(-60 if side == "west" else 60, 30))
	await escape(2)
	var groups: Array = mission.ids("groups")
	ok("the player leads what is placed for their side, and only that", mission.leader(mission.entry(groups[0])) == "player" and mission.leader(mission.entry(groups[1])) == "ai")
	await layer("talks")
	w.new_entry("talks")
	await t._wait(0.1)
	var talk: String = mission.ids("talks")[0]
	ok("without anybody in the mission, headquarters says the first line", desk.layer == "talks" and mission.shown("person", mission.entry(talk).lines[0].who) == say("talk.far_away"))
	mission.add("people", {"name": "Riker", "side": "west"}, "riker")
	mission.put_in(talk, "lines", [{"who": "riker", "say": ""}])
	w.new_entry("triggers")
	var trigger: String = mission.ids("triggers")[0]
	mission.put_in(trigger, "do", [{"talk": mission.name_of(talk)}])
	desk.choose([talk])
	await t._wait(0.1)
	await t.key(KEY_F2)
	await t._wait(0.05)
	await t.write("Hold on!")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("a talk can be renamed, and its trigger follows", mission.ids("talks") == ["talks.hold_on"] and mission.entry(trigger).do[0].talk == "hold_on" and desk.chosen == ["talks.hold_on"])
	await layer("triggers")
	w.choose_thing(trigger)
	await t._wait(0.2)
	var chosen_row: Array = w._list.get_children().filter(func(r: Node) -> bool: return r.has_meta("id") and r.get_meta("id") == trigger)
	ok("a clicked row looks chosen while the pointer is still on it", chosen_row.size() == 1 and chosen_row[0].get_theme_stylebox("hover").bg_color.is_equal_approx(Color(w.look.ACCENT, 0.22)))
	desk.choose([])
	await t._wait(0.1)
	await t.key(KEY_T)
	await t._wait(0.2)
	ok("T with nothing chosen asks what happens", w.blank.is_open() and mission.ids("triggers").size() == 1)
	await _take(say("when.any_other").left(9))
	await t._wait(0.2)
	ok("and the last one there makes a new trigger", mission.ids("triggers").size() == 2 and mission.part_of(desk.chosen[0]) == "events")
	await escape(3)
	edits.set_part(["title"], "Second name")
	await t.key(KEY_S, true)
	await t._wait(0.1)
	var file: String = w.files.folder.path_join("mod.json")
	ok("others see the new title, too", JSON.parse_string(FileAccess.get_file_as_string(file)).name == "Second name")
	var mod: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	mod.name = "By hand"
	w.files.writer.save(file, mod)
	edits.set_part(["title"], "Third name")
	await t.key(KEY_S, true)
	await t._wait(0.1)
	ok("a name written by hand stays", JSON.parse_string(FileAccess.get_file_as_string(file)).name == "By hand")
	desk.choose([])
	await t._wait(0.1)
	if w.first_steps.is_wanted():
		await t.push(say("mission.settings"))
		await t._wait(0.1)
	await t.push(say("share.folder"))
	ok("sharing copies the way to the folder", w._toast_text.text == say("share.copied")
		and (DisplayServer.get_name() == "headless" or DisplayServer.clipboard_get().replace("\\", "/") == ProjectSettings.globalize_path(w.files.folder)))
	await _share()


## "Publish": the questions, the file, and a second version of it.
func _share() -> void:
	var id: String = w.files.folder.get_file()
	edits.set_part(["about"], null)
	await t._wait(0.2)
	await t.push(say("share.open"))
	await t._wait(0.2)
	ok("what wasn't saved is saved first", w.is_saved() and w._sheet != null)
	await t.shot("share-1")
	var share: RefCounted = w.share
	await t.key(KEY_ENTER)
	ok("without a maker it isn't made", share._warn.visible and not DirAccess.dir_exists_absolute(share.folder()))
	await t.write("Ann")
	await t.key(KEY_ENTER)
	ok("Enter goes on to what is still empty", share._fields.what.has_focus() and not DirAccess.dir_exists_absolute(share.folder()))
	share._fields.what.text = "Hold the ford until help comes."
	ok("nobody is asked for a page before there is one", not share._fields.has("page") and share._fields.version.text == "0.1")
	var photo := OS.get_user_data_dir().path_join("photo.jpg")
	FileAccess.open(photo, FileAccess.WRITE).store_string("no picture")
	ok("what isn't a picture is said to be none", not share.take_picture(photo) and share._warn.text == say("share.why.picture") and not share.has_picture())
	Image.create(3000, 1500, false, Image.FORMAT_RGB8).save_jpg(photo)
	ok("a picture for the page is taken over", share.take_picture(photo) and not share._warn.visible and share._picture_name.text == say("share.picture.there"))
	share._fields.version.text = "soon"
	await t.push(say("share.make"))
	ok("a version is numbers", share._warn.text == say("share.why.version") and share._fields.version.has_focus())
	share._fields.version.text = "0.1"
	await t.push(say("share.make"))
	await t._wait(0.1)
	await t.shot("share-2")
	var zip: String = share.folder().path_join(id + "-0.1.zip")
	ok("the file is there, and the text for its page beside it", FileAccess.file_exists(zip) and FileAccess.get_file_as_string(zip.get_basename() + "-page.txt").contains("Hold the ford until help comes."))
	ok("so is the picture, not larger than a page needs", Image.load_from_file(zip.get_basename() + ".png").get_size() == Vector2i(1920, 960) and not _names_in_zip(zip).any(func(n: String) -> bool: return n.ends_with(".png")))
	ok("lists of mods say what it is about, too", JSON.parse_string(FileAccess.get_file_as_string(w.files.folder.path_join("mod.json"))).description == "Hold the ford until help comes.")
	var was: float = w.look.larger
	w.look.larger = 1.5
	w._fit_window()
	await t._wait(0.2)
	var foot: Control = w._sheet.find_children("*", "Button", true, false).back()
	ok("with large text all of it can be reached: %s in %s" % [foot.get_global_rect(), w._root.size], foot.text == say("close") and Rect2(Vector2.ZERO, w._root.size).encloses(foot.get_global_rect()))
	await t.shot("share-large")
	w.look.larger = was
	w._fit_window()
	await t._wait(0.1)
	ok("the steps lead to a new page", w._sheet.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == say("share.step.begin")))
	ok("what it is about was written right there", edits.scenario.get("about") == "Hold the ford until help comes." and w.is_saved())
	await t.push(say("share.copy_letter"))
	ok("what a friend has to do can be sent along", w._toast_text.text == say("share.letter_copied"))
	await t.push(say("share.copy_path"))
	ok("its path is copied", w._toast_text.text == say("share.copied"))
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(w.files.folder.path_join("pack.json")))
	ok("the pack says which Box it was made with", pack.has("needs_box") == (share.box_version != ""))
	w._drop_sheet()
	edits.set_part(["about"], "Hold the ford.")
	w.share_it()
	await t._wait(0.2)
	ok("after a change the next number is there already, and the maker's name", share._fields.version.text == "0.2" and share._fields.author.text == "Ann" and share._fields.has("news"))
	await t.shot("share-3")
	share._fields.version.text = "0.1"
	share._take()
	ok("the old number isn't taken again", share._warn.visible and share._warn.text.contains("0.2"))
	share._fields.version.text = "0.2"
	share._fields.news.text = "Shorter."
	share._fields.page.text = "321"
	share._take()
	pack = JSON.parse_string(FileAccess.get_file_as_string(w.files.folder.path_join("pack.json")))
	ok("with a page the steps lead there", w._sheet.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains("mods/321")) and pack.pages == {id: 321.0})
	await t._wait(0.1)
	await t.shot("share-4")
	ok("what is new is in the file", FileAccess.file_exists(share.folder().path_join(id + "-0.2.zip")) and pack.changes == {"0.2": "Shorter."})
	w._drop_sheet()
	w.share_it()
	await t._wait(0.1)
	ok("without a change the number stays", share._fields.version.text == "0.2")
	w._drop_sheet()
	await t.key(KEY_S, true)
	ok("saving still works afterwards", w.is_saved() and not w.files.is_changed_outside())


func _names_in_zip(path: String) -> Array:
	var zip := ZIPReader.new()
	return Array(zip.get_files()) if zip.open(path) == OK else ["?.png"]


## The list of what comes next, followed from an empty mission to "Play it", and back from the battle.
func _next_and_play() -> void:
	await escape(3)
	var list: RefCounted = w.first_steps
	var asked := []
	var hear := func(m: Dictionary) -> void:
		if m.m == "play":
			asked.append(m)
	t.editor.said.connect(hear)
	w.work_on(w.files.fresh("Next"), false)
	await t._wait(0.2)
	ok("an empty mission begins with the map", list.is_wanted() and list.next() == "map")
	w._close_picker()
	await t.key(KEY_F5)
	await t._wait(0.2)
	var may := func() -> Variant: return edits.scenario.get("gods_eye")
	await _answer(say("walk.stay"))
	desk.set_work("mission")
	desk.choose([])
	await t._wait(0.2)
	ok("the settings are one sentence until the mission has what it needs", not w._details.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == say("mission.by_goals")))
	await t.push(say("mission.settings"))
	await t._wait(0.1)
	await t.push(say("mission.gods_eye.some"))
	ok("the maker can pick what a host may do from above", may.call() == mission.words.gods_eye.parts.keys())
	await t.push(mission.words.gods_eye.parts.effects.menu)
	ok("one part less", may.call() == ["units", "control", "triggers", "messages"])
	await t.shot("69-gods-eye")
	await t.push(say("mission.gods_eye.no"))
	ok("or nothing", may.call() == "no")
	await t.push(say("mission.gods_eye.yes"))
	ok("all of it needs no word in the file", not edits.scenario.has("gods_eye"))
	var rows: Array = w._details.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == say("mission.dismount"))
	ok("the switch for Dismount is there and off", rows.size() == 1 and not edits.scenario.has("dismount"))
	var switch: Array = rows[0].get_parent().find_children("*", "Button", true, false) if rows.size() == 1 else []
	ok("with two sides", switch.size() == 2)
	switch[1].pressed.emit()
	await t._wait(0.2)
	ok("on is written down", is_same(edits.scenario.get("dismount"), true))
	await t.shot("69-dismount")
	edits.undo()
	await t._wait(0.2)
	ok("and can be undone", not edits.scenario.has("dismount"))
	await t.push(say("mission.colours.side"))
	ok("units that a player can't control may look like their own", edits.scenario.get("colours") == "by_side")
	await t.push(say("mission.colours.who"))
	ok("or friendly, as at first", not edits.scenario.has("colours"))
	await t.push(say("mission.losses_hidden"))
	ok("the closing screen may do without the losses", is_same(edits.scenario.get("losses"), false))
	await t.push(say("mission.losses_shown"))
	ok("or show them, as at first", not edits.scenario.has("losses"))
	await t.key(KEY_F5)
	await t._wait(0.2)
	ok("what can't be played yet says so, and nothing starts", asked.is_empty() and w._sheet != null and desk.work == "mission" and w._problem_box.visible)
	await _answer(say("walk.stay"))
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	await look(0, 0, 1.6)
	await t._wait(0.2)
	await t.shot("70-what-comes-next")
	for one in [["ours", -60], ["theirs", 60]]:
		await escape(2)
		await t._wait(0.2)
		ok("then come groups: %s" % one[0], list.next() == one[0])
		await t.push(say("next.do_" + one[0]))
		await t._wait(0.2)
		await t.click(on(one[1], 30))
		await t._wait(0.2)
		ok("one click places it for the right side: %s" % one[0], list.is_done(one[0]))
	await t.shot("71-next-in-one-line")
	ok("while something is chosen, one line says what is next", desk.chosen.size() == 1)
	await t.push(say("next.do_goal"))
	await t._wait(0.2)
	ok("which goal is asked, and what fits stands first", w.blank.is_open() and mission.ids("goals").is_empty() and w.blank._all[0][0].do == "destroy" and w.blank._all[0][3] == say("goal.of.likely"))
	await t.shot("71-which-goal")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var goal: Dictionary = mission.entry(mission.ids("goals")[0])
	ok("the goal can be reached as it is", goal.do == "destroy" and mission.side_of("groups." + goal.group) == "east")
	await escape(2)
	await t._wait(0.6)
	ok("what is left are the triggers, which can wait", list.next() == "trigger" and w._errors_in(w._mission_found()) == 0)
	await t.shot("72-triggers-can-wait")
	await t.push(say("next.do_trigger"))
	await t._wait(0.2)
	ok("what could happen is asked, and what fits stands first", w.blank.is_open() and mission.ids("triggers").is_empty() and w.blank._all[0][1] == say("when.opening") and w.blank._all[1][0][1].has("notices"))
	await t.shot("72-what-happens")
	await t.key(KEY_DOWN)
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await _take("somebody speaks")
	await t._wait(0.2)
	await t.write("There they are!")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var seen: Dictionary = mission.entry(mission.ids("triggers")[0])
	ok("three presses and a sentence make a whole trigger: %s" % [seen], seen.when.has("notices") and seen["do"][0].has("talk") and list.is_done("trigger"))
	await escape(2)
	mission.remove([mission.ids("triggers")[0]])
	await t._wait(0.5)
	await t.push(say("next.do_trigger"))
	await t._wait(0.1)
	await _take("any other")
	await t._wait(0.1)
	await escape(2)
	ok("an empty trigger doesn't stay, and doesn't count: " + list.next(), mission.ids("triggers").is_empty() and list.next() != "play")
	mission.add("events", {"name": "Never", "when": {"after": "90:00"}, "do": [{"wait": "0:01"}]}, "never")
	w.check()          # on a slow computer it takes longer than one waits here
	ok("then players are told what it is about", list.next() == "tell")
	list.do_it("tell")
	await t._wait(0.2)
	ok("that opens the briefing, ready to write", desk.layer == "briefing" and mission.briefing().size() == 1)
	w.undo()
	await t._wait(0.2)
	await t.push(say("briefing.see"))
	ok("without a line there is nothing to see, as in the game", not w.seen_by_players.is_open())
	await t.push(say("briefing.add_line"))
	await t._wait(0.2)
	w.check()
	ok("a line that is about to be written is no mistake", w._mission_errors == 0 and list.next() != "mend")
	w._mission_sheet.get_viewport().gui_release_focus()
	await t._wait(0.4)
	ok("but it is one once it is left empty", w._mission_errors == 1)
	w.undo()
	await t.push(say("briefing.add_line"))
	await t._wait(0.2)
	await t.write("Take the bridge.")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("Enter begins the next", mission.briefing().size() == 2)
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("and Enter without a word ends it", mission.briefing().size() == 1 and mission.briefing()[0].say == "Take the bridge.")
	var as_it_was: Dictionary = edits.scenario.duplicate(true)
	await t.push(say("briefing.see"))
	await t._wait(0.4)
	var by_players: RefCounted = w.seen_by_players
	ok("it can be seen as players do", by_players.is_open() and by_players._page.briefing.lines.map(func(line: Dictionary) -> String: return line.text) == ["Take the bridge."] and not by_players._page.briefing.plan.groups.is_empty())
	await t.shot("38-as-players-do")
	await t.key(KEY_DELETE)
	await t.key(KEY_ESCAPE)
	await t._wait(0.2)
	ok("only to be read, and Escape goes back to the sheet", not by_players.is_open() and edits.scenario == as_it_was and desk.layer == "briefing")
	await t._wait(0.2)
	w.check()
	ok("then it is played", list.next() == "play")
	edits.set_part(["title"], "Not saved")
	var before: Dictionary = edits.scenario.duplicate(true)
	await t.push(say("top.play"))
	await t._wait(0.1)
	ok("it starts without being saved, as it is", asked.size() == 1 and not w.is_saved() and asked[0].reader.scenarios[asked[0].scenario].title == "Not saved")
	ok("a safety copy was made first", w.files.kept_scenario().get("title") == "Not saved")
	t.editor.step_aside()
	await t.key(KEY_DELETE)
	await t.key(KEY_Z, true)
	await t._wait(0.2)
	ok("behind the battle it hears no key", not w.visible and edits.scenario == before)
	t.editor.come_back()
	t.editor.hear({"m": "played", "text": "", "ended": true, "won": true, "seconds": 192.0, "never_ran": [mission.name_of(mission.ids("triggers")[0])]})
	await t._wait(0.2)
	ok("back, it says how it went", w.visible and w._toast_text.text.contains("3:12") and w._details.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == "Never"))
	ok("and the list has done its work", not list.is_wanted())
	await t.shot("73-back-from-the-battle")
	await t.key(KEY_Z, true)
	await t._wait(0.2)
	ok("what was done before can still be undone", edits.scenario.title == "Next")
	t.editor.hear({"m": "played", "text": "Leave the lobby or match first."})
	ok("why it didn't start is said", w._sheet != null)
	await _answer(say("close"))
	w._start_walk()
	for i in 30:                  # on a busy computer the land takes longer
		await t._wait(0.2)
		if w.mode == "walking":
			break
	ok("the mission's side is there in the walk view", w.mode == "walking" and w.in_field() and w.field_view.visible)
	await t.push(say("top.play"))
	await t._wait(0.3)
	ok("from the walk view it is played as well, after the way back", w.mode == "map" and asked.size() == 2)
	w._start_walk()
	await t._wait(0.6)
	await t.push(say("top.back"))
	await t._wait(0.3)
	ok("and only when it was asked for", w.mode == "map" and asked.size() == 2)
	# A pack may have campaigns, and those name scenarios that aren't open.
	w.files._reader = w.files.load_part.call("format/reader.gd").new()
	w.files._reader.words_list = w.files.words_list
	w.files._reader.pack = {"format": 1, "languages": ["en"], "scenarios": ["elsewhere"], "campaigns": ["war"]}
	w.files._reader.campaigns = {"war": {"title": "War", "scenarios": [{"play": "somewhere_else"}]}}
	ok("a campaign doesn't keep it from being played", w.files.to_play(edits.scenario).wrong.is_empty())
	w.files._reader = null
	list.hide(true)
	w.work_on(w.files.fresh("Other"), false)
	w._close_picker()
	ok("hidden, it stays away", not list.is_wanted())
	list.setup()
	ok("also the next time", list.hidden)
	list.hide(false)
	ok("and it can be brought back", list.is_wanted())
	t.editor.said.disconnect(hear)


## What goes wrong for somebody who builds for the first time: each time the editor says why and leads on.
func _never_stuck() -> void:
	await escape(3)
	w._drop_sheet()
	var list: RefCounted = w.first_steps
	list.hidden = false
	var asked := []
	var hear := func(m: Dictionary) -> void:
		if m.m == "play":
			asked.append(m)
	t.editor.said.connect(hear)
	var begin := func() -> void:
		w._drop_sheet()
		w.work_on(w.files.fresh("Stuck"), false)
		w._close_picker()
		await t._wait(0.2)
	await begin.call()
	w.open_picker()
	await t._wait(0.3)
	await t.push(say("pick.roll"))
	await t._wait(0.3)
	await t.push(say("pick.use"))
	await t._wait(0.4)

	# Back to before the map: nothing stands still for ever, and what needs a map leads to the list of maps.
	w.undo()
	await t._wait(0.3)
	ok("without its map nothing is worked out any more", not list.is_done("map") and not w.view.stale and w._no_map.visible)
	await layer("country.rivers")
	await t.push("River")
	await t.drag([on(-100, 0), on(0, 20), on(100, 0)])
	ok("no land is drawn before there is a map", edits.ids("country.rivers").is_empty() and w._toast_text.text == say("problem.no_map"))
	await escape(2)
	await t.push(say("top.walk"))
	ok("and looking in 3D asks for a map first", w._picker != null and w.mode == "map")
	w._close_picker()
	w.redo()
	await _until(func() -> bool: return not w.view.stale, 5.0)
	ok("the map comes back with redo: %s" % [[list.is_done("map"), w.view.half, w.view.stale]], list.is_done("map") and w.view.half > 0.0 and not w.view.stale)

	# Beside the map.
	await t.push(say("next.do_ours"))
	w.view.zoom = 0.4
	w.view.refresh()
	w.view.go_to(Vector2(w.view.half, 0))
	await t._wait(0.1)
	await t.click(on(w.view.half + 200, 0))
	await t._wait(0.2)
	ok("a click beside the map places nothing and says so", mission.ids("groups").is_empty() and w._toast_text.text == say("hint.outside"))
	ok("and the squad is still in hand", desk.tool.layer == "groups" and list.next() == "ours")
	await t.shot("73a-beside-the-map")
	await look(0, 0, 1.0)
	await t.click(on(-60, 30))
	await t._wait(0.2)
	ok("the next click on the land places it", list.is_done("ours"))
	mission.change("groups.rifle_squad", {"at": [w.view.half + 50, 0]})
	await t.still()
	ok("a group that got out there is among the problems", w.found.any(func(f: Dictionary) -> bool: return f.get("id") == "groups.rifle_squad" and f.text.contains("outside the map")))
	w.undo()
	await escape(2)

	# Played too early: the sheet leads through every step that is missing.
	for step in ["theirs", "goal"]:
		await t.key(KEY_F5)
		await t._wait(0.2)
		ok("played too early, it offers the next step: %s" % step, w._sheet != null and t.button(say("next.do_" + step)) != null and asked.is_empty())
		await t.shot("73b-too-early-" + step)
		await _press_in_sheet(say("next.do_" + step))
		if step == "theirs":
			await t.click(on(60, 30))
		else:
			await t._wait(0.2)
			await t.key(KEY_ENTER)
		await t._wait(0.2)
		ok("and its button does it", list.is_done(step))
		await escape(2)
	await t.key(KEY_F5)
	await t._wait(0.2)
	ok("then it can be played", asked.size() == 1 and w._sheet == null)

	# The enemy it was about is gone.
	desk.choose(["groups.enemy_rifle_squad"])
	await t.key(KEY_DELETE)
	await t._wait(0.1)
	await _press_in_sheet(say("used.remove_only"))
	await escape(2)
	ok("without its enemy the goal isn't done any more", list.next() == "theirs" and not list.is_done("goal"))
	await t.push(say("next.do_theirs"))
	await t.click(on(80, 60))
	await escape(2)
	mission.change(mission.ids("goals")[0], {"group": "nobody_there"})
	await t._wait(0.5)
	await t.push(say("next.mend_goal"))
	await t._wait(0.2)
	ok("the button leads to the goal that is there, and no second one is made", mission.ids("goals").size() == 1 and desk.chosen == [mission.ids("goals")[0]])

	# A goal that nothing ever finishes.
	mission.change(mission.ids("goals")[0], {"do": "story", "group": null})
	ok("a goal that nothing finishes isn't one", not list.is_done("goal"))
	edits.set_part(["events"], {"win": {"when": {"after": "0:10"}, "do": [{"if": {"after": "0:01"}, "then": [{"finish": mission.name_of(mission.ids("goals")[0])}]}]}})
	ok("with a trigger that finishes it, it is", list.is_done("goal"))
	edits.set_part(["events"], null)
	mission.change(mission.ids("goals")[0], {"do": "take"})
	await escape(2)
	await t._wait(0.5)
	await t.push(say("next.mend_goal"))
	await t._wait(0.2)
	ok("what the maker chose stays, and is opened to be filled in", mission.entry(mission.ids("goals")[0]).do == "take" and desk.chosen == [mission.ids("goals")[0]] and w._toast_text.text == say("next.fill_goal"))
	mission.change(mission.ids("goals")[0], {"do": "destroy", "group": mission.name_of(list._enemies()[0])})
	await escape(2)

	# A mistake somewhere else.
	edits.set_part(["events"], {"odd": {"when": {"after": "0:10"}, "do": [{"talk": "nothing"}]}})
	await t._wait(0.5)
	await t.key(KEY_F5)
	await t._wait(0.2)
	await _press_in_sheet(say("play.show_me"))
	ok("a mistake in a trigger is shown at its place", asked.size() == 1 and desk.chosen == ["events.odd"])
	edits.set_part(["events"], null)
	await escape(3)

	# From the dry run.
	await t._wait(0.5)
	await t.key(KEY_F6)
	await t._wait(0.2)
	ok("the dry run is open", w.mode == "dry")
	await t.key(KEY_F5)
	await t._wait(0.2)
	ok("it can be played from there, too", w.mode == "map" and asked.size() == 2)
	await t.key(KEY_F6)
	await t._wait(0.2)
	await t.push(say("top.play"))
	await t._wait(0.2)
	ok("also with the button", w.mode == "map" and asked.size() == 3)

	# Nobody leads a side.
	await begin.call()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	for n in edits.scenario.sides:
		edits.set_part(["sides", n, "led_by"], "ai")
	await t._wait(0.5)
	await t.push(say("next.do_ours"))
	ok("without a side for the player it says where to choose one", w._toast_text.text == say("next.nobody_leads") and desk.tool.layer == "")
	# What comes after this needs a mission like any other.
	await begin.call()
	t.editor.said.disconnect(hear)


# The list behind a sheet can have a button with the same words.
func _press_in_sheet(text: String) -> void:
	for b in w._sheet.find_children("*", "Button", true, false) if w._sheet != null else []:
		if b.text == text:
			await t.click(b.get_global_rect().get_center())
			await t._wait(0.05)
			return
	ok("the sheet has the button \"%s\"" % text, false)


## A mission with everything in it, put in at once, looked at and changed in all three views.
func _views() -> void:
	await escape(3)
	for part in _example():
		edits.set_part([part], _example()[part])
	w.set_work("mission")
	await look(20, 0, 1.3)
	await t._wait(0.6)
	await t.shot("40-mission")
	await layer("triggers")
	await t._wait(0.1)
	await t.shot("41-all-lines")
	desk.choose(["events.lookout_sees"])
	desk.spots = ["do.1"]
	desk.chosen_changed.emit()
	await t._wait(0.2)
	await t.shot("42-lines")
	ok("each step is a line", sheet.now()._rows.size() >= 5)
	var long: bool = not w.tell.about("if", "steps").get("soon", false)

	# Moved, added, taken out.
	var was := JSON.stringify(mission.entry(sheet.id))
	await t.key(KEY_ENTER)
	await t._wait(0.05)
	ok("Enter asks for a step", w.blank.is_open())
	await t.shot("43-add-a-step")
	await _take("smoke")
	await t._wait(0.2)
	await _take("Bridge")
	await t._wait(0.1)
	ok("and puts it after the chosen one", mission.entry(sheet.id).do[2].get("smoke") == "bridge")
	await t.key(KEY_DELETE)
	ok("Del takes it out", JSON.stringify(mission.entry(sheet.id)) == was)
	var rows: Array = sheet.now()._rows
	var from: Rect2 = sheet.now().rect_of("do.0")
	var to: Rect2 = sheet.now().end_rect()
	await t.drag([from.position + Vector2(from.size.x - 30, 10), to.position + Vector2(20, -2)])
	await t._wait(0.1)
	ok("a line can be dragged to the end", mission.entry(sheet.id).do[-1].has("talk"))
	await t.key(KEY_Z, true)
	ok("and back", JSON.stringify(mission.entry(sheet.id)) == was)
	ok("a chip opens its list", await _chip("do.0.talk") and w.blank.is_open())
	await escape()
	ok("Esc closes only the list", not w.blank.is_open() and sheet.id == "events.lookout_sees")

	await t.key(KEY_2, true, true)
	await t._wait(0.2)
	ok("Ctrl+Shift+2 shows the nodes", sheet.view == "nodes" and sheet.now()._cards.has("do.0"))
	await t.shot("44-nodes")
	var overlaps := 0
	var all: Array = sheet.now()._cards.values()
	for i in all.size():
		for j in i:
			overlaps += int(Rect2(all[i].at, all[i].size).intersects(Rect2(all[j].at, all[j].size)))
	ok("no card lies on another", overlaps == 0)
	var card: Rect2 = sheet.now().rect_of("do.0")
	await t.drag([card.position + Vector2(40, 10), card.position + Vector2(70, 160)])
	await t._wait(0.1)
	ok("a card can be put elsewhere", mission.nodes_of(sheet.id).has("do.0"))
	mission.insert(sheet.id, "do", 0, [{"wait": "0:05"}])
	ok("its place goes with it", mission.nodes_of(sheet.id).keys() == ["do.1"])
	await t.shot("45-nodes-moved")
	await t.push(say("nodes.tidy"))
	ok("Tidy up puts it back", mission.nodes_of(sheet.id).is_empty())
	mission.take_out(sheet.id, ["do.0"])
	await t._wait(0.1)
	if long:
		# From the dot of "otherwise" to an empty spot.
		var one: Dictionary = sheet.now()._cards["do.1"]
		var dot: Vector2 = sheet.now().get_global_transform() * (sheet.now().pan + (one.at + Vector2(one.size.x, one.outs["else"])) * sheet.now().zoom)
		await t.drag([dot, dot + Vector2(-60, 190)])
		await t._wait(0.05)
		ok("a dot pulled to an empty spot asks for a step", w.blank.is_open())
		await _take("wait")
		await t._wait(0.2)
		await escape()
		ok("and joins it there", mission.entry(sheet.id).do[1].get("else", [{}])[0].has("wait"))
		await t.key(KEY_Z, true)
	desk.choose([])
	await t._wait(0.2)
	await t.shot("46-all-nodes")
	ok("all triggers have a card and the lines between them are found", sheet.now()._wires.size() >= 2 and sheet.now()._folders.size() == 3)

	desk.choose(["events.lookout_sees"])
	await t.key(KEY_3, true, true)
	await t._wait(0.2)
	ok("Ctrl+Shift+3 shows the script", sheet.view == "script" and sheet.now()._code.text.contains("lookout_sees"))
	await t.shot("47-script")
	var code: CodeEdit = sheet.now()._code
	was = JSON.stringify(mission.entry(sheet.id))
	code.grab_focus()
	code.set_caret_line(code.get_line_count() - 1)
	var line := 0
	for i in code.get_line_count():
		if code.get_line(i).contains("talk("):
			line = i
	code.set_caret_line(line)
	code.set_caret_column(code.get_line(line).length())
	await t.key(KEY_ENTER)
	await t.write("wait(7")
	await t._wait(0.3)
	await t.key(KEY_ESCAPE)
	code.text = code.text.replace("wait(7)", "wait(7")
	sheet.now()._typed()
	await t._wait(1.0)
	ok("a mistake changes nothing", JSON.stringify(mission.entry(sheet.id)) == was and sheet.now()._note.visible)
	await t.shot("48-script-mistake")
	desk.choose(["events.begin"])
	await t._wait(0.1)
	desk.choose(["events.lookout_sees"])
	await t._wait(0.1)
	ok("the text is still there after a look elsewhere", code.text.contains("wait(7"))
	code.text = code.text.replace("wait(7", "wait(7)")
	sheet.now()._typed()
	await t._wait(1.0)
	ok("put right, it counts", mission.entry(sheet.id).do.any(func(s: Dictionary) -> bool: return s.has("wait")))
	await t.push(w._undo.tooltip_text)
	await t._wait(0.1)
	ok("the undo button takes it back, and the text follows", JSON.stringify(mission.entry(sheet.id)) == was and not code.text.contains("wait(7"))
	code.text = code.text.replace("\"lookout_sees\"", "\"seen\"")
	sheet.now()._typed()
	await t._wait(1.0)
	ok("another name in the text renames it", mission.entry("events.seen") != null and mission.entry("events.lookout_sees") == null and sheet.id == "events.seen")
	await t.push(w._undo.tooltip_text)
	await escape(1)
	desk.choose([])
	await t._wait(0.3)
	ok("the whole mission is one text", sheet.now()._code.text.contains("riker_dead") and sheet.now()._found.is_empty())
	await t.shot("49-script-all")
	sheet.show_as("lines")

	for row in ["talks", "goals", "values"]:
		await layer(row)
		await t._wait(0.1)
		await t.shot("5-" + row)
	# People on both sides: then each goal belongs to one.
	var goal: String = mission.ids("goals")[0]
	var other: String = mission.all_of("sides").keys().filter(func(n: String) -> bool: return not n in mission.led_by_players())[0]
	var led: Variant = mission.all_of("sides")[other].get("led_by")
	desk.edits.set_part(["sides", other, "led_by"], "players")
	mission.change(goal, {"side": other})
	await layer("goals")
	desk.choose([goal])
	await t._wait(0.2)
	await t.shot("52-goal-of-a-side")
	ok("a goal shows whose it is", mission.led_by_players().size() == 2 and mission.options("hearer").size() == 3 + mission.all_of("seats").size())
	mission.change(goal, {"side": null})
	desk.edits.set_part(["sides", other, "led_by"], led)
	ok("a new line in a talk", await _new_talk_line())
	await layer("people")
	desk.choose(["people.riker"])
	await t._wait(0.2)
	await t.shot("53-person")
	ok("a person is shown with their group", w.view.chosen.has("groups.guard"))
	await t.key(KEY_DELETE)
	await t._wait(0.1)
	ok("deleting somebody a trigger names asks first", w._sheet != null and mission.entry("people.riker") != null)
	await escape()
	await layer("groups")
	desk.choose(["groups.patrol"])
	await t._wait(0.2)
	await t.shot("54-group")
	var ours: Array = mission.all_of("groups").keys().filter(func(n: String) -> bool: return mission.entry("groups." + n).get("side") in mission.led_by_players())
	desk.choose(["groups." + ours[0]])
	await t._wait(0.2)
	ok("what most groups never need is behind a button", t.button(say("group.players.never")) == null)
	await t.push(say("group.seldom"))
	await t._wait(0.1)
	await t.push(say("group.players.never"))
	ok("nobody can command it", mission.entry("groups." + ours[0]).get("players") == false)
	await t._wait(0.1)
	await t.push(say("group.players.usual"))
	ok("as usual again", not mission.entry("groups." + ours[0]).has("players"))
	desk.choose(["groups.patrol", "groups.lookout"])
	await t._wait(0.1)
	await t.push(say("group.waits"))
	ok("several groups are set at once", mission.entry("groups.patrol").get("waits") == true and mission.entry("groups.lookout").get("waits") == true)
	await t.key(KEY_Z, true)
	w._find.text = "movement at"
	w._fill_list()
	ok("the search reads what people say", w._list.get_child_count() == 1)
	w._find.text = ""
	await _many_triggers()
	await _strange_mission()
	await t.key(KEY_1, true)


## What becomes of a text that isn't finished, or that somebody else gets in the way of.
func _writing_a_script() -> void:
	await escape(3)
	w.set_work("mission")
	# As it comes out of a file: every number with a point.
	var mine: Dictionary = edits.scenario.duplicate(true)
	mine.merge(_example(), true)
	mine.values = {"waves": {"type": "number", "start": 3}, "trucks": {"type": "number", "start": 2}}
	w.work_on(JSON.parse_string(JSON.stringify(mine)), true)
	await escape(2)
	w.set_work("mission")
	await t._wait(0.3)
	await layer("triggers")
	await t._wait(0.1)
	sheet.show_as("script")
	await t._wait(0.3)
	var view: Control = sheet.now()
	var code: CodeEdit = view._code
	var write := func(from: String, to: String, wait := 1.0) -> void:
		ok("the script holds %s" % from, code.text.contains(from))
		code.text = code.text.replace(from, to)
		view._typed()
		await t._wait(wait)
	var steps: int = edits.steps().size()
	await write.call("waves = 3", "waves = 4")
	ok("only what was written is changed", edits.steps().size() == steps + 1 and edits.steps()[-1].ids == ["values.waves"])

	var alone := func(id: String, e: Dictionary) -> void:
		edits.set_part(["events", id], e)
		desk.choose(["events." + id])
		await t._wait(0.2)
	await alone.call("pause", {"when": {"dead": "riker"}, "do": [{"wait": "0:05"}]})
	var many: int = mission.all_of("events").size()
	await write.call("event(\"pause\"", "event(\"Long Pause\"")
	ok("what can't be a name is told, and makes no second trigger", mission.all_of("events").size() == many and view._note.visible and view._found.size() == 1)
	view.throw_away()

	# Nobody has to wait for the text before saving.
	await write.call("wait(5)", "wait(6)", 0.0)
	w._let_go()
	ok("what was typed a moment ago is in it before it is saved", mission.entry("events.pause").do == [{"wait": "0:06"}])

	# Half a text, then the same trigger in sentences, then the rest of the text.
	await write.call("wait(6)", "wait(7")
	sheet.show_as("lines")
	mission.put_in("events.pause", "do.0.wait", "0:20")
	sheet.show_as("script")
	await t._wait(0.2)
	await write.call("wait(7", "wait(7)")
	ok("a change made elsewhere isn't written over without a word", mission.entry("events.pause").do == [{"wait": "0:20"}] and view._clash and view._note.visible)
	await t.shot("55-script-clash")
	await t.push(say("script.mine"))
	ok("until the maker says so", mission.entry("events.pause").do == [{"wait": "0:07"}] and not view._note.visible)

	# In the text of all triggers, only what both changed is asked about.
	desk.choose([])
	await t._wait(0.2)
	await write.call("wait(7)", "wait(8", 0.8)
	mission.put_in("events.riker_dead", "do", [{"wait": "0:33"}])
	await write.call("wait(8", "wait(8)")
	ok("two changes at different triggers both stay", mission.entry("events.riker_dead").do == [{"wait": "0:33"}] and mission.entry("events.pause").do == [{"wait": "0:08"}])

	# Another order in that text is another order in the mission, and nothing else.
	var before: Dictionary = mission.all_of("events").duplicate(true)
	var last: String = before.keys()[-1]
	var from: int = code.text.find("event(\"%s\"" % last)
	var first: int = code.text.find("event(\"")
	ok("the last trigger isn't the first", first >= 0 and from > first)
	code.text = code.text.substr(0, first) + code.text.substr(from).strip_edges() + "\n\n" + code.text.substr(first, from - first)
	view._typed()
	await t._wait(1.0)
	ok("a trigger moved in the text is moved in the mission", mission.all_of("events").keys() == [last] + before.keys().slice(0, -1) and mission.all_of("events") == before)
	edits.undo()
	ok("and undo puts it back", mission.all_of("events").keys() == before.keys() and mission.all_of("events") == before)
	await t._wait(0.2)

	# A trigger with more steps than the nodes draw says so.
	await alone.call("long", {"when": {"dead": "riker"}, "do": range(320).map(func(_i: int) -> Dictionary: return {"wait": "0:05"})})
	sheet.show_as("nodes")
	await t._wait(0.3)
	ok("nodes that leave steps out say so", w._hint.text.contains("300"))
	desk.choose(["events.pause"])
	await t._wait(0.2)
	ok("and only then", not w._hint.text.contains("300"))
	sheet.show_as("script")
	mission.remove(["events.long"])
	await t._wait(0.2)

	# What a campaign remembers is known here, too.
	desk.choose(["events.pause"])
	await t._wait(0.2)
	var reader: Variant = w.files._reader
	var made: RefCounted = w.files.as_pack(edits.scenario)
	made.campaigns = {"war": {"missions": {"first": {"scenario": w.files.check_name()}}, "remember": {"bridge_held": {"type": "switch", "start": false}}}}
	w.files._reader = made
	if made.remembered(w.files.check_name()) == ["bridge_held"]:
		await write.call("wait(8)", "bridge_held = true")
		ok("a value that the campaign remembers can be written", mission.entry("events.pause").do == [{"set": "bridge_held", "to": true}])
	else:
		ok("the campaign of this try is one", false)
	w.files._reader = reader

	# Half a text doesn't follow into another mission.
	await alone.call("pause", {"when": {"dead": "riker"}, "do": [{"wait": "0:05"}]})
	await write.call("wait(5)", "wait(")
	ok("Claude keeps off it", w.link.tools.unfinished.has("events.pause"))
	var other: Dictionary = edits.scenario.duplicate(true)
	other.events.pause.do = [{"wait": "0:44"}]
	w.work_on(other, true)
	await escape(2)
	w.set_work("mission")
	await layer("triggers")
	desk.choose(["events.pause"])
	await t._wait(0.3)
	ok("another mission shows its own trigger", code.text.contains("wait(44)") and w.link.tools.unfinished.is_empty())
	sheet.show_as("lines")


func _in_the_mission() -> void:
	await escape(3)
	for part in _example():
		edits.set_part([part], _example()[part])
	w.set_work("mission")
	var media: Control = w._mission_sheet.media
	media.open_tab = "voices"         # the page keeps the tab that was open last
	var voices: RefCounted = media.tab("voices")
	voices._out = false               # and what was being spoken: as long as that is open, new files are clips for lines
	voices._who = ""
	voices.again.clear()
	await t._wait(0.3)
	await layer("triggers")
	await t._wait(0.1)


## Conditions and steps that are taken out, joined and given other names.
func _parts_of_a_trigger() -> void:
	await _in_the_mission()
	var a := {"dead": "riker"}
	var b := {"gone": "patrol"}
	var c := {"gone": "guard"}
	var put := func(when: Variant, do := []) -> void: edits.set_part(["events", "parts"], {"when": when, "do": do})
	var left := func(when: Variant, spots: Array) -> Variant:
		put.call(when)
		mission.take_out("events.parts", spots)
		return mission.entry("events.parts").get("when")
	ok("one of three conditions goes", left.call({"all": [a, b, c]}, ["when.all.1"]) == {"all": [a, c]})
	ok("two of three leave the third", left.call({"all": [a, b, c]}, ["when.all.0", "when.all.2"]) == b)
	ok("all of them leave nothing, not something that is always true", left.call({"all": [a, b, c]}, ["when.all.0", "when.all.1", "when.all.2"]) == null)
	ok("inside another one, too", left.call({"all": [{"any": [a, b]}, c, b]}, ["when.all.0.any.0", "when.all.1"]) == {"all": [b, b]})
	ok("and with a not around it", left.call({"all": [{"not": {"any": [a, b]}}, c]}, ["when.all.0.not.any.0", "when.all.0.not.any.1"]) == c)
	put.call(a, [{"if": {"all": [b, c]}, "then": [{"wait": "0:01"}]}])
	mission.take_out("events.parts", ["do.0.if.all.0", "do.0.if.all.1"])
	ok("an if keeps its blank", mission.entry("events.parts").do == [{"if": {}, "then": [{"wait": "0:01"}]}])

	edits.set_part(["values"], {"flag": {"type": "switch", "start": false}, "waves": {"type": "number", "start": 0}})
	var offered := func(field: String) -> Array:
		w.blank.ask(Rect2(300, 300, 20, 20), "value", null, func(_v: Variant) -> void: pass, false, [], field)
		await t._wait(0.05)
		return w.blank._all.map(func(one: Array) -> Variant: return one[0])
	ok("only numbers are offered for a countdown", await offered.call("countdown") == ["waves"] and await offered.call("set") == ["flag", "waves"])
	await offered.call("show")
	w.blank._find.text = "Time left"
	w.blank._make_new("value")
	ok("and a new one is a number", edits.scenario["values"].values().filter(func(v: Dictionary) -> bool: return v.type == "number").size() == 2)
	w.blank.close()

	put.call({"any": [a, b]})
	desk.choose([])
	sheet.show_as("nodes")
	await t._wait(0.2)
	sheet.now()._drop_wire({"spot": "events.riker_dead"}, "events.parts")
	ok("a wire makes a trigger wait, also one that asks for one of several", mission.entry("events.parts").when == {"all": [{"any": [a, b]}, {"after": "0:01", "since": "riker_dead"}]})
	sheet.show_as("lines")

	edits.set_part(["own_steps"], {"fall": {"blanks": {"who": "group"}, "do": [{"if": {"is": "=men(who) > 3 and \"who\" == \"who\""}, "then": [{"send": "$who"}]}]},
		"other": {"blanks": {"who": "group"}, "do": [{"use": "fall", "who": "$who"}]}})
	put.call(a, [{"use": "fall", "who": "guard"}, {"if": b, "then": [{"use": "fall", "who": "patrol"}]}])
	desk.choose(["own_steps.fall"])
	await t._wait(0.2)
	var before := JSON.stringify(edits.scenario)
	w._details.mission_details._rename_blank("who", "party")
	ok("another name for a blank reaches its sums", mission.entry("own_steps.fall") == {"blanks": {"party": "group"}, "do": [{"if": {"is": "=men(party) > 3 and \"who\" == \"who\""}, "then": [{"send": "$party"}]}]})
	ok("and everyone who uses the step", mission.entry("events.parts").do == [{"use": "fall", "party": "guard"}, {"if": b, "then": [{"use": "fall", "party": "patrol"}]}] and mission.entry("own_steps.other").do == [{"use": "fall", "party": "$who"}])
	edits.undo()
	ok("in one step", JSON.stringify(edits.scenario) == before)

	# A text that lies in the file of texts.
	var words_of: Callable = mission.words_of
	mission.words_of = func(text: Variant) -> String: return "The bridge fell" if text == "@bridge.fell" else str(text)
	put.call(a, [{"card": "@bridge.fell"}])
	desk.choose(["events.parts"])
	await t._wait(0.3)
	ok("its blank opens", await _chip("do.0.card") and w.blank._find.text == "The bridge fell")
	await t.key(KEY_ENTER)
	# The check after a change draws the lines anew. A click that is under way then has to count all the same.
	mission.words_of = words_of
	put.call(a, [{"card": "Slow"}, {"use": "nowhere"}])
	await t._wait(0.2)
	var slow: Vector2 = sheet._find_chip(sheet.now(), "do.0.card").get_global_rect().get_center()
	await t.move_to(slow)
	await t.press(slow, true)
	await t._wait(0.5)
	await t.press(slow, false)
	await t._wait(0.05)
	ok("a slow click counts, although the check came due meanwhile", w.blank.is_open())
	w.blank.close()
	mission.words_of = func(text: Variant) -> String: return "The bridge fell" if text == "@bridge.fell" else str(text)
	put.call(a, [{"card": "@bridge.fell"}])
	ok("looked at and left, a text keeps its place in the file of texts", mission.entry("events.parts").do == [{"card": "@bridge.fell"}])
	mission.words_of = words_of

	# Where a side can stand as well as a group, and where one of several places is picked.
	put.call({"gone": "west"}, [{"pick_place": ["camp", "crossing"], "as": "where"}, {"send": "guard", "anew": true, "at": "$where"}, {"cancel": "riker_dead"}])
	desk.choose(["events.parts"])
	await t._wait(0.3)
	ok("the blank for a group offers the sides, too", await _chip("when.gone") and (mission.all_of("sides").keys() + ["guard"]).all(func(n: String) -> bool: return w.blank._all.any(func(one: Array) -> bool: return str(one[0]) == n)))
	w.blank.close()
	ok("several places can be chosen", await _chip("do.0.pick_place") and w.blank._many == ["camp", "crossing"] and w.blank._all.all(func(one: Array) -> bool: return one[0] == null or one[0] is Dictionary or mission.all_of("places").has(str(one[0]))))
	w.blank.close()

	# The check may find something new just while a blank is being pressed.
	await t._wait(0.1)
	var pressed_at: Vector2 = sheet._find_chip(sheet.now(), "when.gone").get_global_rect().get_center()
	await t.move_to(pressed_at)
	await t.press(pressed_at, true)
	sheet.now()._told = "something else"
	w._wait_check = 0.0
	await t._wait(0.2)
	await t.press(pressed_at, false)
	await t._wait(0.05)
	ok("a click isn't lost when the check is done in the middle of it", w.blank.is_open())
	w.blank.close()


## The maker and an assistant at the same trigger.
func _side_by_side() -> void:
	await _in_the_mission()
	var tools: RefCounted = w.link.tools
	var change := func(what: Dictionary) -> Dictionary: return await tools.use("change", {"what": "a try", "do": [what]})
	edits.set_part(["lists"], {"both": ["patrol", "guard"]})
	await tools.use("look", {})
	edits.set_part(["lists", "both"], ["patrol"])
	var all := {"put": "lists", "as": {"both": ["patrol", "guard", "lookout"]}}
	ok("a whole part isn't put over an entry that the maker changed", not (await change.call(all)).ok and edits.scenario.lists.both == ["patrol"])
	ok("once it was told, it is", (await change.call(all)).ok)
	edits.set_part(["lists"], {"both": ["guard"]})
	ok("nor an entry over a part", not (await change.call({"put": "lists.both", "as": ["patrol", "lookout"]})).ok)

	var many := range(60).map(func(i: int) -> Dictionary: return {"wait": "0:%02d" % i})
	edits.set_part(["events", "long"], {"when": {"dead": "riker"}, "do": many})
	var short := {"put": "events.long", "as": {"when": {"dead": "riker"}, "do": [{"wait": "0:01"}]}}
	ok("a look tells what it cuts", (await tools.use("look", {})).text.contains("This is cut"))
	ok("what was told only in part isn't written over", not (await change.call(short)).ok)
	await tools.use("read", {"ids": ["events.long"]})
	ok("but it is after it was read", (await change.call(short)).ok)

	# While the maker writes a script.
	edits.set_part(["events", "mine"], {"when": {"dead": "riker"}, "do": [{"order": "patrol", "do": "attack", "place": "bridge"}, {"wait": "0:03"}]})
	await tools.use("look", {})
	ok("the assistant changes it", (await change.call({"set": "events.mine", "to": {"do.1.wait": "0:04"}})).ok)
	desk.choose(["events.mine"])
	sheet.show_as("script")
	await t._wait(0.2)
	sheet.now()._code.text = sheet.now()._code.text.replace("wait(4)", "wait(4")
	sheet.now()._typed()
	await t._wait(0.9)
	ok("what a half written script names gets no other name", not (await change.call({"rename": "groups.patrol", "name": "riders"})).ok and mission.entry("groups.patrol") != null)
	ok("and its last change isn't taken back", not (await tools.use("take_back", {})).ok and mission.entry("events.mine") != null)
	sheet.now().throw_away()

	# While a list is open, and with a step chosen.
	sheet.show_as("lines")
	await t._wait(0.2)
	ok("a list is open", await _chip("do.0.place") and w.blank.is_open())
	w._last_key = 60.0
	ok("so the assistant waits", w.hands_busy())
	await escape()
	ok("and goes on afterwards", not w.hands_busy())
	desk.spots = ["do.1"]
	desk.chosen_changed.emit()
	await tools.use("look", {})
	var now: Array = mission.entry("events.mine").do.duplicate(true)
	ok("a step is put before the others", (await change.call({"put": "events.mine", "as": {"when": {"dead": "riker"}, "do": [{"wait": "0:09"}] + now}})).ok)
	ok("the chosen step stays the chosen one", desk.spots == ["do.2"])
	edits.undo()
	desk.spots = ["do.1"]
	await tools.use("look", {})
	ok("a chosen step is taken out", (await change.call({"put": "events.mine", "as": {"when": {"dead": "riker"}, "do": [now[0], {"wait": "0:55"}]}})).ok)
	ok("then none is chosen", desk.spots.is_empty())


func _new_talk_line() -> bool:
	await layer("talks")
	await t._wait(0.1)
	var many: int = mission.entry("talks.movement").lines.size()
	await t.push(say("talk.add_line"))
	return mission.entry("talks.movement").lines.size() + mission.entry("talks.opening").lines.size() > many + 1


func _many_triggers() -> void:
	var before: Dictionary = mission.all_of("events").duplicate(true)
	var many := {}
	for i in 1000:
		many["event_%d" % i] = {"name": "Number %d" % i, "folder": "Part %d" % (i / 100), "when": {"after": "0:%02d" % (i % 60)}, "do": [{"set": "alarm", "to": true}]}
		if i % 3 == 0:
			many["event_%d" % i].when = {"after": "0:01", "since": "event_%d" % maxi(i - 7, 0)}
	edits.set_part(["events"], many)
	await layer("triggers")
	for view in ["nodes", "lines"]:
		var from := Time.get_ticks_msec()
		sheet.show_as(view)
		var took := Time.get_ticks_msec() - from
		await t._wait(0.05)
		ok("1,000 triggers as %s open in %d ms" % [view, took], took < 1500)
	sheet.show_as("nodes")
	await t.shot("55-a-thousand")
	var made: int = sheet.now()._cards.values().filter(func(c: Dictionary) -> bool: return c.card != null).size()
	ok("only cards in view are made", made < 80)
	sheet.show_as("lines")
	edits.undo()
	ok("and are gone again", _same(mission.all_of("events"), before))


## A file from somebody else that no checker has seen: the window has to stand.
func _strange_mission() -> void:
	var before := JSON.stringify(edits.scenario)
	var bad := [null, true, 7, "x", [], {}, [[]], [null, 3], {"a": null}, "[b]bold[/b]\n\u202e", {"all": [{"any": 3}]}, {"not": {"not": {"not": null}}}]
	for part in ["groups", "places", "events", "own_steps", "people", "talks", "goals", "values", "music", "seats", "posts", "unit_types", "endings", "achievements", "lists"]:
		var made := {}
		for i in bad.size():
			made["bad_%d" % i] = bad[i]
			made["one_%d" % i] = {"name": bad[i], "when": bad[i], "do": bad[i], "units": bad[i], "at": bad[i], "side": bad[i], "lines": bad[i], "folder": bad[i], "people": bad[i],
				"repeat": bad[i], "start": bad[i], "type": bad[i], "order": bad[i], "note": bad[i], "path": bad[i] if i % 2 == 1 else null, "text": bad[i], "seat": bad[i], "stays_true": bad[i], "blanks": bad[i], "kind": bad[i], "then_ask": bad[i],
				"about": bad[i], "with": bad[i], "choices": {"one": bad[i], "two": {"value": "one_0", "name": bad[i], "of": bad[i]}, "three": {"value": "one_1", "of": {"a": bad[i]}}}, "if_empty": bad[i], "person": bad[i],
				"held_by": bad[i], "leads": bad[i], "takes": bad[i], "while_vacant": bad[i], "from": "rifles" if i % 2 == 0 else bad[i], "men": bad[i], "health": bad[i], "skill": bad[i], "special": bad[i], "mark": bad[i], "model": bad[i],
				"title": bad[i], "result": bad[i], "around": bad[i] if i % 3 == 0 else null, "of": bad[i], "heard_by": bad[i],
				"magazines": bad[i], "class": bad[i], "soldier": true, "picture": bad[i], "troops": bad[i], "file": bad[i], "for": bad[i], "loudness": bad[i], "once": bad[i]}
			made["two_%d" % i] = {"when": {"half": bad[i]}, "do": [bad[i], {"order": bad[i], "do": bad[i]}, {"use": bad[i]}, {"if": bad[i], "then": bad[i]}, {"wait": bad[i]}], "do_": 1, "rides": bad[i], "seen_by": bad[i], "lines": [{"look": bad[i], "who": bad[i], "say": bad[i]}],
				"then_ask": {"text": bad[i], "asked": bad[i], "within": bad[i], "choices": [bad[i], {"say": bad[i], "set": bad[i], "otherwise": bad[i]}, {"set": {"one_0": bad[i], "gone": bad[i]}}]}, "type": ["word", "number"][i % 2], "of": [bad[i]]}
		edits.set_part([part], made)
	var lines := []
	for one in bad:
		lines.append_array([one, {"say": one, "who": one, "look": one}, {"draw": one, "at": one}, {"draw": "arrow", "from": one, "to": "one_1", "ink": one, "text": one}, {"draw": "circle", "at": "two_1", "ink": one}])
	edits.set_part(["briefing"], lines)
	edits.set_part(["stages"], bad)
	edits.set_part(["wiped_out"], [])
	edits.set_part(["difficulty"], {"easy": {"ours": {"health": {}, "speed": "x", "none": null}, "theirs": 7}, "hard": {"ours": {"health": bad}}, "x": bad})
	edits.set_part(["gods_eye"], {"resources": {"bad": 7, "one": {"name": bad, "sign": 3, "each_minute": "x"}}, "can": {"bad": [], "one": {"do": 3, "units": 4}, "two": {"do": "bring", "units": bad, "side": bad, "costs": {"one": "x"}, "places": bad, "led_by": {"x": 3}, "most": [], "rest": 5}, "three": {"do": "smoke", "for": {}, "size": 1, "places": 1, "led_by": [], "costs": []}}})
	await t._wait(0.7)
	for row in mission.PARTS:
		await layer(row)
		for view in ["lines", "nodes", "script"] if row == "triggers" else [""]:
			if view != "":
				sheet.show_as(view)
			for id in mission.ids(row):
				desk.choose([id])
				await t.get_tree().process_frame
				if row == "triggers":
					for spot in sheet.now().spots() if view == "lines" else []:
						desk.spots = [spot]
						desk.chosen_changed.emit()
		desk.choose([])
		await t.get_tree().process_frame
	ok("a damaged mission can be looked at", true)
	sheet.show_as("lines")
	while JSON.stringify(edits.scenario) != before and edits.can_undo():
		edits.undo()
	desk.choose([])


## A field in the window, by the name of its control.
func _named(name: String) -> Control:
	for one in w._root.find_children(name, "", true, false):
		if one.is_visible_in_tree():
			return one
	return null


var _answered := 0                   # the field that got the last answer

## Presses what asks something. On a busy computer the page can still move under the mouse, and then a person presses again.
func _push_question(text: String) -> void:
	for i in 3:
		if not await t.push(text):
			await t._wait(0.2)
			continue
		if await _is_asked():
			return
		print("        pressed again: ", text)


func _is_asked() -> bool:
	for i in 40:
		var focus: Control = t.get_viewport().gui_get_focus_owner()
		if focus is LineEdit and focus.get_instance_id() != _answered:
			return true
		await t._wait(0.05)
	return false


func _answer_with(text: String) -> void:
	if not await _is_asked():
		ok("there is a question to answer with " + text, false)
		return
	_answered = t.get_viewport().gui_get_focus_owner().get_instance_id()
	await t.key(KEY_A, true)
	await t.write(text)
	await t.key(KEY_ENTER)
	await t._wait(0.1)


## A second player's role, with texts, groups and something to pick.
func _roles() -> void:
	await _in_the_mission()
	await layer("seats")
	ok("the roles are listed", sheet.visible and mission.ids("seats") == ["seats.first"])
	await _push_question(say("new.seats"))
	await t._wait(0.1)
	await _answer_with("Scouts")
	var id: String = desk.chosen[0]
	ok("a second role is made for a side that people lead", mission.entry(id).get("side") == "west" and mission.title(id) == "Scouts" and edits.scenario.seats.size() == 2)
	var field := _named("about")
	await t.click(field.get_global_rect().get_center())
	await t.write("They know every path.")
	await t.key(KEY_ENTER)
	await t.key(KEY_ENTER)
	await t.write("They are tired.")
	await t.click(_named("troops").get_global_rect().get_center())
	await t._wait(0.1)
	ok("each paragraph is a text of its own", mission.entry(id).get("about") == ["They know every path.", "They are tired."])
	await t.push(say("seat.add_group"))
	await _take("First platoon")
	ok("a group is given to the role", mission.entry("groups.first_platoon").seat == mission.name_of(id))
	desk.place_for(id)
	desk.take_tool("groups", "scouts")
	await look(0, 0, 1.0)
	await t.click(on(-200, 200))
	await t._wait(0.1)
	var placed: String = desk.chosen[0] if not desk.chosen.is_empty() else ""
	ok("a new group can be placed for a role: %s" % [mission.entry(placed)], mission.part_of(placed) == "groups" and mission.entry(placed).get("seat") == mission.name_of(id))
	w.undo()
	desk.take_tool("", "")
	await layer("seats")
	desk.choose([id])
	await t._wait(0.2)
	var asked := []
	var hear := func(m: Dictionary) -> void: asked.append(m)
	w.said.connect(hear)
	await t.push(say("seat.play"))
	w.said.disconnect(hear)
	var plays: Array = asked.filter(func(m: Dictionary) -> bool: return m.m == "play")
	ok("it can be played in that role %s" % [asked.map(func(m: Dictionary) -> String: return m.m)], plays.size() == 1 and plays[0].get("seat") == mission.name_of(id))
	ok("the words about the mission count both", w._details.mission_details._settings_in_words(edits.scenario).contains(say("mission.led.several", {"count": 2})))
	await layer("seats")
	desk.choose([id])
	await t._wait(0.1)
	# The check comes while the button is held down.
	mission.change(id, {"if_empty": "ai"})
	var press: Vector2 = t.button(say("seat.first_choice")).get_global_rect().get_center()
	await t.move_to(press)
	await t.press(press, true)
	await t._wait(0.6)
	await t.press(press, false)
	ok("a button that is held down for long still works", w._sheet != null)
	w._drop_sheet()
	w.undo()
	await _push_question(say("seat.first_choice"))
	await _answer_with("They bring")
	await _answer_with("A medic")
	await _answer_with("Engineers")
	var choice: Dictionary = mission.choices()[0]
	ok("three questions make a choice", choice.name == "They bring" and choice.of.keys() == ["a_medic", "engineers"] and edits.scenario.values[choice.value] == {"type": "word", "start": "a_medic", "of": ["a_medic", "engineers"]})
	# The sheet is made anew after each change, and checked a moment later.
	await t._wait(0.6)
	await _push_question(say("seat.add_answer"))
	await _answer_with("Mortar")
	ok("one more answer", edits.scenario.values[choice.value].of == ["a_medic", "engineers", "mortar"])
	mission.set_picked_for("groups.reserve", choice.value, ["engineers"])
	mission.set_picked_for("groups.patrol", choice.value, ["engineers", "mortar"])
	await t._wait(0.6)
	ok("groups come with an answer", mission.comes_with(choice.value, "mortar") == ["groups.patrol"] and mission.comes_with(choice.value, "engineers").size() == 2)
	ok("nothing is wrong with the role", not w.found.any(func(f: Dictionary) -> bool: return f.level == "error" and str(f.where).begins_with("seats")))
	await t.shot("60-role")
	mission.remove_answer(id, choice.key, "engineers")
	ok("an answer goes, and its groups no longer wait for it", not mission.entry("groups.reserve").has("with") and mission.entry("groups.patrol")["with"] == {choice.value: "mortar"} and not "engineers" in edits.scenario.values[choice.value].of)
	mission.remove_choice(id, choice.key)
	ok("a choice goes with the word that kept it", mission.choices().is_empty() and mission.entry("values." + choice.value) == null and not mission.entry("groups.patrol").has("with"))
	edits.undo()
	ok("in one step", mission.choices().size() == 1 and mission.entry("groups.patrol").has("with"))
	await _role_from_above(id)
	await _limits_from_above()


## Limits of Gods Eye View, from a role: a ready-made set, then changes by hand.
func _limits_from_above() -> void:
	mission.words.gods_eye.limits.erase("soon")
	var god: String = mission.ids("seats").filter(mission.is_above)[0]
	var before := JSON.stringify(edits.scenario)
	await layer("seats")
	desk.choose([god])
	await t._wait(0.2)
	await t.push(say("mission.gods_eye.limits"))
	await t._wait(0.7)
	var page: Control = sheet.now()
	ok("the page for limits opens for that role", desk.layer == "limits" and page.whose == mission.name_of(god) and shows(say("limits.ready.infantry.about")))
	for which in ["helps", "supplies", "infantry"]:
		await t.click(_named("ready_" + which).get_global_rect().get_center())
		await t._wait(0.7)
		ok("ready-made, %s: %s" % [which, _wrong_with("seats")], mission.entry(god).gods_eye.can.size() == {"helps": 3, "supplies": 4, "infantry": 2}[which] and _wrong_with("seats").is_empty() and _wrong_with("values").is_empty())
		if which != "infantry":
			edits.undo()
			await t._wait(0.7)
	ok("one step back takes all of it", edits.scenario["values"].infantry == {"type": "number", "start": 60, "least": 0, "most": 60})
	ok("it says that the host isn't limited", _named("only_they") != null)
	await t.click(_named("only_they").get_global_rect().get_center())
	await t._wait(0.7)
	ok("and one click changes that", edits.scenario.get("gods_eye") == "no" and _named("only_they") == null)
	var into := func(name: String, text: String) -> void:
		await t.click(_named(name).get_global_rect().get_center())
		await t.key(KEY_A, true)
		await t.write(text)
		await t.key(KEY_ENTER)
		await t._wait(0.7)
	await into.call("start_infantry", "80")
	ok("more at the start than there can be moves the most, too: %s" % [edits.scenario["values"].infantry], edits.scenario["values"].infantry.start == 80 and edits.scenario["values"].infantry.most == 80)
	await into.call("most_squads", "5")
	await into.call("rest_squads", "90")
	ok("how many times, and the wait: %s" % [mission.entry(god).gods_eye.can.squads], mission.entry(god).gods_eye.can.squads.most == 5 and mission.entry(god).gods_eye.can.squads.rest == "1:30")
	page.add_help("smoke")
	page.add_help("bring")
	await t._wait(0.7)
	var can: Dictionary = mission.entry(god).gods_eye.can
	ok("a second one brings what the first doesn't: %s %s" % [can.bring, _wrong_with("seats")], not can.bring.units[0] in can.squads.units and can.bring.side == can.squads.side and _wrong_with("seats").is_empty())
	await t.shot("60-limits")
	var out := _sticking_out(sheet, sheet)
	ok("nothing sticks out: %s" % [out], out.is_empty())
	edits.rename("values.infantry", "men_left")
	await t._wait(0.1)
	ok("another name of the number is followed", mission.entry(god).gods_eye.resources.has("men_left") and mission.entry(god).gods_eye.can.squads.costs == {"men_left": 1})
	page._drop_resource("men_left")
	ok("a resource goes with its prices and its number", mission.entry("values.men_left") == null and not mission.entry(god).gods_eye.can.squads.has("costs"))
	await t.push(say("limits.off"))
	ok("and without limits all is free again", mission.entry(god).gods_eye == "yes")
	page.show_for("")
	await t.push(say("limits.ready.helps"))
	ok("the same for the scenario", edits.scenario.gods_eye.can.keys() == ["fire", "smoke", "heal"])
	while JSON.stringify(edits.scenario) != before and edits.can_undo():
		edits.undo()
	ok("everything can be taken back", JSON.stringify(edits.scenario) == before)


## A role on no side, which only leads from above, and one that is the host's.
func _role_from_above(other: String) -> void:
	await layer("seats")
	desk.choose([])
	await t._wait(0.2)
	await t.push(say("seats.add_above"))
	await t._wait(0.7)
	var god: String = desk.chosen[0] if not desk.chosen.is_empty() else ""
	ok("one button makes a role from above: %s" % [mission.entry(god)], mission.is_above(god) and mission.entry(god).gods_eye == "yes" and mission.about(god) == say("seat.above_small"))
	ok("nothing is wrong with it: %s" % [w.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == god)], not w.found.any(func(f: Dictionary) -> bool: return str(f.get("id", "")) == god))
	ok("the examples in grey are ones for somebody from above", w.find_children("about", "TextEdit", true, false).any(func(field: TextEdit) -> bool: return field.placeholder_text == say("seat.about_hint_above")))
	await t.shot("61-role-from-above")
	await t.push(say("mission.gods_eye.some"))
	await t._wait(0.2)
	var parts: Array = mission.words.gods_eye.parts.keys()
	ok("it can be held to some of it", mission.entry(god).gods_eye == parts)
	for i in parts.size():
		await t.push(mission.words.gods_eye.parts[parts[i]].menu)
		await t._wait(0.1)
	ok("but not to nothing", mission.entry(god).gods_eye == [parts[-1]])
	mission.to_host(god, true)
	mission.to_host(other, true)
	ok("only one role is the host's", mission.entry(other).get("host") == true and not mission.entry(god).has("host"))
	# From a side to none and back.
	var led: Array = mission.ids("groups").filter(func(g: String) -> bool: return mission.entry(g).get("seat") == mission.name_of(other))
	mission.change(god, {"gods_eye": "yes"})
	mission.change("seats.first", {"if_empty": mission.name_of(other)})
	var told: String = mission.role_to(other, "")
	ok("a role that leaves its side leads nobody any more", not led.is_empty() and mission.is_above(other) and told == "" and led.all(func(g: String) -> bool: return mission.entry(g).get("seat") == "first") and not mission.entry("seats.first").has("if_empty"))
	told = mission.role_to("seats.first", "")
	ok("if nobody is left on a side, the AI leads it, and that is said", told != "" and mission.led_by_players().is_empty() and not mission.ids("groups").any(func(g: String) -> bool: return mission.entry(g).has("seat")))
	await t._wait(0.7)
	ok("no mistake comes of it: %s" % [w.found.filter(func(f: Dictionary) -> bool: return f.level == "error" and str(f.where).get_slice(".", 0) in ["seats", "sides", "groups"])], not w.found.any(func(f: Dictionary) -> bool: return f.level == "error" and str(f.where).get_slice(".", 0) in ["seats", "sides", "groups"]))
	desk.choose([other])
	await t._wait(0.2)
	mission.role_to(other, "west")
	await t._wait(0.2)
	ok("and with a side it is a role as any other, which may keep its view", mission.side_of(other) == "west" and mission.entry(other).gods_eye == "yes" and mission.led_by_players() == ["west"])
	for i in 4:
		edits.undo()
	desk.choose([])
	await t._wait(0.1)
	await t.shot("61-roles")
	desk.choose(["groups.patrol"])
	await t._wait(0.1)
	ok("the group says what it waits for", t.button("Mortar") != null)


## Recordings, noises or only text: for the mission, for a person and for one line, and all of it heard and seen in the editor.
func _how_they_talk() -> void:
	await _in_the_mission()
	var folder: String = w.files.folder
	edits.set_part(["people"], {"riker": {"name": "Riker", "side": "east"}, "bird": {"name": "Bird", "side": "east"}})
	edits.set_part(["talks"], {"radio_check": {"kind": "story", "lines": [{"who": "riker", "say": "Do you hear me?"}, {"who": "bird", "say": "Good.", "voice": "media/bird.ogg"}]}})
	edits.set_part(["briefing"], [{"say": "Listen.", "who": "riker"}])
	await layer("talks")
	var talking: RefCounted = sheet.talking
	var line := func(i: int) -> Dictionary: return mission.entry("talks.radio_check").lines[i]
	# The loudspeakers beside the lines, by what they say.
	var tips := func() -> Array: return sheet.now().find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and b.has_meta("sign") and b.get_meta("sign").kind in ["sound", "noise", "silent"])
	ok("a mission talks with recordings, as before", talking.of_line(line.call(0)) == "voices" and tips.call().map(func(b: Button) -> String: return b.tooltip_text) == [say("talk.no_voice"), say("talk.voice", {"file": "bird.ogg"})])
	await t.push(say("talking.noises"))
	await t._wait(0.1)
	ok("one click makes everybody talk in noises", edits.scenario.get("talking") == "noises" and talking.has_noises(line.call(0)))
	ok("and says which recordings aren't played", _texts(sheet.now()).contains(say("talking.unused", {"count": 1})) and tips.call()[1].tooltip_text.contains("bird.ogg"))
	await t.shot("69-talking-in-noises")
	await t.push(say("talking.mixed"))
	await t._wait(0.1)
	ok("with both, the recording is played again", not _texts(sheet.now()).contains(say("talking.unused", {"count": 1})) and talking.is_used(line.call(1)) and talking.has_noises(line.call(0)))
	w.sound.let_go()
	w.listen.play("talks.radio_check")
	ok("a talk played in the editor has its noises", w.sound.is_noise())
	w.listen.stop()
	ok("which stop with it", not w.sound.is_talking())
	# One line.
	await t.click(tips.call()[0].get_global_rect().get_center())
	await _take(say("talking.this_text"))
	await t._wait(0.1)
	ok("one line can be only text", line.call(0).get("talking") == "text" and tips.call()[0].tooltip_text == say("talking.line_text"))
	await t.click(tips.call()[0].get_global_rect().get_center())
	await _take(say("talking.as_others", {"how": say("talking.mixed")}))
	await t._wait(0.1)
	ok("and like the others again", not line.call(0).has("talking"))
	edits.set_part(["talking"], "noises")
	var fields := {}
	talking._choose_for(Rect2(300, 300, 20, 20), {"who": "riker", "say": "x"}, func(some: Dictionary) -> void: fields.merge(some, true))
	w.blank._done.call("media/x.ogg")
	w.blank.close()
	ok("whoever picks a recording also hears it", fields == {"voice": "media/x.ogg", "talking": "voices"})
	# A person.
	desk.choose(["people.riker"])
	await t._wait(0.1)
	var usual: Dictionary = talking.voice_of("riker")
	await t.push(say("talking.by_itself", {"how": mission.shown("noise", usual.kind)}))
	var spoke := [false]                 # noted when it begins: on a busy computer the few words are over before we look
	var listens := func(_n: Node) -> void: spoke[0] = true
	w.sound.child_entered_tree.connect(listens)
	await _take(say("talking.noise_robot"))
	await t._wait(0.1)
	w.sound.child_entered_tree.disconnect(listens)
	ok("a person gets noises of their own, and says something at once", mission.entry("people.riker").get("noise") == "robot" and spoke[0])
	await t.shot("69b-a-person-and-their-noises")
	mission.change("people.bird", {"noise": "robot"})
	await t._wait(0.1)
	ok("whoever gets the same kind gets another pitch by themselves", talking.sounds_like("bird") == "" and talking.voice_of("bird").kind == "robot")
	mission.change("people.riker", {"noise_pitch": usual.pitch})
	mission.change("people.bird", {"noise_pitch": usual.pitch + 5})
	await t._wait(0.1)
	ok("two who sound almost alike are named", _texts(w._right).contains(say("talking.like", {"who": "Bird"})) and talking.sounds_like("bird") == "riker")
	mission.change("people.bird", {"noise": "squeak"})
	await t._wait(0.1)
	ok("until one of them has another noise", talking.sounds_like("riker") == "" and not _texts(w._right).contains(say("talking.like", {"who": "Bird"})))
	await t.push(say("talking.as_mission", {"how": say("talking.noises")}))
	await _take(say("talking.text"))
	await t._wait(0.1)
	ok("or talks in another way than the mission", mission.entry("people.riker").get("talking") == "text" and talking.of_line(line.call(0)) == "text" and talking.of_line(line.call(1)) == "noises")
	mission.change("people.riker", {"talking": null})
	await layer("briefing")
	await t._wait(0.1)
	ok("the briefing has them, too", tips.call().any(func(b: Button) -> bool: return b.tooltip_text == say("talking.line_noises", {"how": mission.shown("noise", "robot")})))
	var bad: Array = w.files.check_all(edits.scenario).found.filter(func(f: Dictionary) -> bool: return f.level == "error" and (f.raw if f.has("raw") else f.text).contains("nois"))
	ok("the checker lets all of it through %s" % [bad], bad.is_empty())
	# Anything can stand there in a damaged file.
	for wrong in [3, [], {}, "x", null, true]:
		edits.set_part(["talking"], wrong)
		edits.set_part(["people", "riker"], {"name": "Riker", "side": "east", "talking": wrong, "noise": wrong, "noise_pitch": wrong})
		edits.set_part(["talks", "radio_check"], {"kind": "story", "lines": [{"who": "riker", "say": "x", "talking": wrong, "voice": wrong, "by": wrong}, {"who": wrong, "say": wrong}]})
		await layer("talks")
		desk.choose(["people.riker"])
		await t._wait(0.05)
		w.listen.play("talks.radio_check")
		await t._wait(0.05)
		w.listen.stop()
	ok("a damaged one opens, too", sheet.talking.of_line({}) == "voices")
	ok("nothing of it writes a file", w.files.folder == folder)


## Music of several tracks: put together, heard as in the battle, and left without a trace.
func _music_queue() -> void:
	await _in_the_mission()
	var from: String = t.box.path_join("../test_scenarios/test_range/media").simplify_path()
	var pc: String = t.at.path_join("tunes")
	DirAccess.make_dir_recursive_absolute(pc)
	for n in ["drums", "brass", "low strings", "alarm"]:
		DirAccess.copy_absolute(from.path_join("calm.ogg" if n != "alarm" else "tense.ogg"), pc.path_join(n + ".ogg"))
	if not w.files.is_mine():
		w.files.save(edits.scenario)
	edits.set_part(["music"], {})
	edits.set_part(["sounds"], {})             # they stand in the same row
	await layer("music")
	sheet.media.show_tab("music")
	var media: Control = sheet.media
	var music: RefCounted = media.tab("music")
	desk.choose([])
	w.get_window().files_dropped.emit(PackedStringArray(["drums", "brass", "low strings"].map(func(n: String) -> String: return pc.path_join(n + ".ogg"))))
	await _files_are_in()
	var id: String = desk.chosen[0] if not desk.chosen.is_empty() else ""
	ok("three files dropped onto the music make one queue", mission.entry(id) == {"files": ["media/drums.ogg", "media/brass.ogg", "media/low_strings.ogg"]} and id == "music.drums")
	w.get_window().files_dropped.emit(PackedStringArray([pc.path_join("alarm.ogg")]))
	await _files_are_in()
	ok("one more goes to the chosen one", music.tracks(mission.entry(id)).size() == 4 and mission.ids("music").filter(func(one_: String) -> bool: return one_.begins_with("music.")).size() == 1)
	edits.undo()
	await _until(func() -> bool: w._wait_check = 0.0; return w.found.any(func(f: Dictionary) -> bool: return f.get("id") == id))
	var ways: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id") == id).map(func(f: Dictionary) -> Array: return w.mend.ways(f))[0]
	ways[0][1].call()
	ok("music that nothing plays begins with the battle by one click", mission.entry(id).get("for") == "battle" and ways.size() == 2)
	edits.undo()
	ok("which can be undone", music.tracks(mission.entry(id)).size() == 3)
	await t._wait(0.2)
	await t.push(say("queue.trigger"))
	await _take(w.quick.likely_conditions()[0][2])
	ok("a trigger that plays it is made from here: %s" % [desk.chosen], desk.chosen.size() == 1 and mission.part_of(desk.chosen[0]) == "events" and mission.entry(desk.chosen[0]).get("do") == [{"music": "drums"}])
	ok("and other triggers find it by its name", w.quick.steps_by_name("").any(func(o: Array) -> bool: return o[0] == {"music": "drums"}))
	await layer("music")
	sheet.media.show_tab("music")
	desk.choose([id])
	await t._wait(0.2)
	await t.push(say("yes"))
	sheet.media.show_tab("files")
	mission.change(id, {"loudness": 90})
	await t._wait(0.2)
	ok("the other tabs can be looked at with music chosen", media.open_tab == "files")
	mission.change(id, {"loudness": null})
	desk.choose([])
	await t._wait(0.1)
	# A track whose file is gone.
	mission.change(id, {"files": ["media/drums.ogg", "media/gone.ogg", "media/brass.ogg"], "for": "battle"})
	w._wait_check = 0.0
	await _until(func() -> bool: return w.found.any(func(f: Dictionary) -> bool: return f.get("raw", "").contains("gone.ogg")))
	var gone: Dictionary = w.found.filter(func(f: Dictionary) -> bool: return f.get("raw", "").contains("gone.ogg"))[0]
	ways = w.mend.ways(gone)
	ok("a track that is missing is named, and can go or be replaced: %s" % gone.text, gone.id == id and gone.text.contains("gone.ogg") and gone.text.contains("can be played") and ways.size() == 2)
	ways[1][1].call()
	ok("gone", music.tracks(mission.entry(id)) == ["media/drums.ogg", "media/brass.ogg"])
	edits.undo()
	ways[0][1].call()
	await _take("low_strings.ogg")
	ok("or another one: %s" % [music.tracks(mission.entry(id))], music.tracks(mission.entry(id)) == ["media/drums.ogg", "media/low_strings.ogg", "media/brass.ogg"])
	mission.change(id, {"files": ["media/drums.ogg", "media/brass.ogg", "media/low_strings.ogg"], "for": null})
	desk.choose([])
	mission.add("music", {"file": "media/alarm.ogg"}, "Alarm")
	desk.choose(["music.alarm"])
	await t._wait(0.2)
	ok("music that is chosen brings its tab to the front", media.open_tab == "music")
	w._wait_check = 0.0
	mission.change(id, {"for": "battle"})
	await _until(func() -> bool: return w.found.any(func(f: Dictionary) -> bool: return f.get("id") == "music.alarm"))
	ways = w.mend.ways(w.found.filter(func(f: Dictionary) -> bool: return f.get("id") == "music.alarm")[0])
	ok("a second piece that nothing plays can be the one for a fight: %s" % [ways.map(func(way: Array) -> String: return way[0])], ways[0][0] == say("ready.fight_music") + " …" and ways.size() == 2)
	mission.change(id, {"for": null})
	mission.remove(["music.alarm"])
	desk.choose([id])
	await t._wait(0.2)
	ok("mixed by a click", mission.entry(id).get("shuffle") == true)
	await t.push(say("queue.over"))
	ok("one goes over into the next", mission.entry(id).get("fade") == "0:03" and not mission.entry(id).has("pause"))
	await t.push(say("queue.silence"))
	ok("or there is silence between", mission.entry(id).get("pause") == "0:10" and not mission.entry(id).has("fade"))
	await t._wait(0.5)
	await t.shot("69-music-queue")
	var was: float = w.look.larger
	w.look.larger = 1.5
	w._fit_window()
	await t._wait(0.3)
	var out := _sticking_out(sheet, sheet)
	ok("at 150%% a queue fits, with its panel: %d, %s" % [w._right.get_combined_minimum_size().x, out], w._right.get_combined_minimum_size().x <= w.RIGHT + 0.5 and out.is_empty())
	await t.shot("69-music-queue-large")
	w.look.larger = was
	w._fit_window()
	await t._wait(0.2)
	mission.change(id, {"shuffle": null, "pause": null})
	music.move_track(id, 2, 0)
	ok("a track goes to another place", music.tracks(mission.entry(id)) == ["media/low_strings.ogg", "media/drums.ogg", "media/brass.ogg"])
	music.move_track(id, 0, -1)
	music.move_track(id, 7, 0)
	music.drop_track(id, 9)
	ok("but never out of the list", music.tracks(mission.entry(id)).size() == 3)
	# Without a mouse: the keys go along with the track.
	await t._wait(0.2)
	await t.key(KEY_F4)
	w.by_keys.go(w.by_keys.in_reach(w._right).filter(func(c: Control) -> bool: return c.tooltip_text == say("queue.down"))[0])
	for i in 2:
		await t.key(KEY_ENTER)
		await t._wait(0.2)
	ok("two presses of Enter move a track down twice", music.tracks(mission.entry(id)) == ["media/drums.ogg", "media/brass.ogg", "media/low_strings.ogg"])
	for i in 2:
		await t.key(KEY_ENTER)
		await t._wait(0.2)
	ok("and at the foot of the list they lead up again", music.tracks(mission.entry(id)) == ["media/low_strings.ogg", "media/drums.ogg", "media/brass.ogg"])
	await t.key(KEY_ESCAPE)
	await t._wait(0.2)
	await t.push(say("queue.play"))
	await t._wait(0.3)
	ok("it can be heard", music.hears() == id and await _until(func() -> bool: return _song() == "media/low_strings.ogg"))
	await t.shot("69-music-queue-heard")
	await t.push(say("queue.next"))
	ok("and the next track", await _until(func() -> bool: return _song() == "media/drums.ogg"))
	mission.change(id, {"fade": "0:02"})
	await t._wait(0.2)
	await t.push(say("queue.change"))
	await t._wait(0.2)
	ok("the last seconds of a track can be heard: %s" % [music.player.now()], _song() == "media/drums.ogg" and absf(music.player.now().long - music.player.now().at - 6.0) < 1.0)
	await t._wait(4.5)
	ok("and how it goes over", _song() == "media/brass.ogg")
	mission.change(id, {"fade": null, "loudness": 40})
	ok("a new loudness is heard at once", w.heard.by_radio or await _until(func() -> bool: return absf(w.sound.music_loudness_now() - 40.0) < 1.0))
	music.drop_track(id, music.tracks(mission.entry(id)).find(_song()))
	await t._wait(0.2)
	ok("a track that is taken out ends, and the next one begins", music.hears() == id and _song() in music.tracks(mission.entry(id)))
	edits.undo()
	mission.remove([id])
	await t._wait(0.2)
	ok("music that is deleted is silent", music.hears() == "" and _song() == "")
	edits.undo()
	music.play("music.drums")
	var heard: bool = await _until(func() -> bool: return _song() != "")
	await layer("groups")
	ok("so is what plays when the maker goes to the map, where nothing could stop it", heard and music.hears() == "" and _song() == "")
	await layer("music")
	desk.choose([id])
	await t._wait(0.2)
	var folder: String = w.files.folder
	var brass: Dictionary = media.tab("files").levels_of("media/brass.ogg")
	media.tab("files")._levels["%s %d %d" % [folder.path_join("media/drums.ogg"), FileAccess.get_size(folder.path_join("media/drums.ogg")), FileAccess.get_modified_time(folder.path_join("media/drums.ogg"))]] = \
		{"levels": PackedFloat32Array(Array(brass.levels).map(func(x: float) -> float: return maxf(x - 9.0, -80.0))), "peak": brass.peak - 9.0, "seconds": brass.seconds}
	w.files.set_clips({"media/brass.ogg": {"from": 1.0}})
	await t.push(say("queue.alike"))
	await t._wait(0.5)
	var gains: Array = ["media/drums.ogg", "media/brass.ogg"].map(func(f: String) -> float: return w.files.clip(f).get("gain", 0.0))
	ok("a soft track gets louder and the loud ones softer, but keep their beginning: %s" % [gains], absf(gains[0] - gains[1] - 9.0) < 0.6 and w.files.clip("media/brass.ogg").get("from") == 1.0)
	w.files.set_clips({"media/drums.ogg": null, "media/brass.ogg": null, "media/low_strings.ogg": null})
	media.play("media/brass.ogg")
	ok("another file ends it", music.hears() == "" and w.sound.is_talking() and _song() == "")
	music.play(id)
	await layer("talks")
	ok("leaving the sheet, too", music.hears() == "" and _song() == "" and AudioServer.get_bus_index("ScenarioBoxMusic") < 0)
	await layer("music")
	sheet.media.show_tab("music")
	desk.choose([id])
	await t._wait(0.1)
	music.drop_track(id, 0)
	music.drop_track(id, 0)
	ok("one track alone is an ordinary piece again", mission.entry(id) == {"file": "media/brass.ogg", "loudness": 40})
	music.drop_track(id, 0)
	ok("and the last one stays", mission.entry(id).get("file") == "media/brass.ogg")
	edits.set_part(["music"], {"strange": {"files": [7, {}, "media/drums.ogg"], "fade": [], "pause": "x", "loudness": "loud", "for": 3}, "none_at_all": {"files": 5}, "empty": {}})
	for one in ["music.strange", "music.none_at_all", "music.empty"]:
		desk.choose([one])
		await t._wait(0.1)
		music.play(one)
		await t._wait(0.05)
	music.stop()
	ok("damaged ones are shown, too", sheet.visible)
	edits.set_part(["music"], {})
	await _ready_music(from)


## Files from the maker's PC, by their names to their lines, and music with everything that can be set.
func _sounds_around() -> void:
	await _in_the_mission()
	var from: String = t.box.path_join("../test_scenarios/test_range/media").simplify_path()
	var pc: String = t.at.path_join("around")
	DirAccess.make_dir_recursive_absolute(pc)
	for n in ["Thunder 2.ogg", "thunder 1.ogg", "rain.ogg"]:
		DirAccess.copy_absolute(from.path_join("low.ogg"), pc.path_join(n))
	edits.set_part(["places"], {"church": {"at": [0, 0], "radius": 20, "name": "Church"}})
	await layer("music")
	var media: Control = sheet.media
	await t.push(say("media.tab.around"))
	var around: RefCounted = sheet.around
	ok("sounds around have a tab of their own", media.open_tab == "around")
	ok("the button for something new follows", w._list.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == say("new.sounds")) and sheet._head.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == say("new.sounds")))
	ok("an empty one says what it is for", _texts(media).contains("Rain"))
	if not w.files.is_mine():
		w.save(func() -> void: pass)
		await t._wait(0.3)
	w.get_window().files_dropped.emit(PackedStringArray(["Thunder 2.ogg", "thunder 1.ogg", "rain.ogg"].map(func(n: String) -> String: return pc.path_join(n))))
	await _files_are_in()
	ok("files that are numbered become one sound", mission.entry("sounds.thunder") == {"files": ["media/thunder_1.ogg", "media/thunder_2.ogg"], "one": true} and mission.entry("sounds.rain") == {"file": "media/rain.ogg"})
	edits.undo()
	ok("in one step", mission.all_of("sounds").is_empty())
	edits.redo()
	ok("nothing plays them yet, and the tab says so", _texts(media).contains(say("music.never")))
	desk.choose(["sounds.rain"])
	await t._wait(0.1)
	ok("the panel shows the one that is chosen", w._details.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == "rain.ogg"))
	await t.push(say("around.always"))
	await t.push(say("music.at_battle"))
	ok("it goes on from the start", mission.entry("sounds.rain").get("repeat") == true and mission.entry("sounds.rain").get("for") == "battle")
	await t.push(say("around.everywhere"))
	await _take("Church")
	ok("it gets a place", mission.entry("sounds.rain").get("at") == "church")
	ok("and says so", _texts(media).contains("Church"))
	await t.shot("sounds_around")
	await t.push(say("around.listen"))
	await t._wait(0.2)
	ok("one can listen to it", around._player != null and around._player.heard() == ["it"])
	await t.push(say("around.stop"))
	ok("and stop it", around._player.names().is_empty() and around._heard == "")
	around.listen("sounds.thunder")
	t.editor.step_aside()
	ok("trying the battle ends it", around._player.names().is_empty())
	t.editor.come_back()
	var was: float = w.look.larger
	w.look.larger = 1.5
	w._fit_window()
	await t._wait(0.3)
	var out := _sticking_out(sheet, sheet)
	ok("at 150%% the tab fits, with its panel: %d, %s" % [w._right.get_combined_minimum_size().x, out], w._right.get_combined_minimum_size().x <= w.RIGHT + 0.5 and out.is_empty())
	await t.shot("sounds_around_large")
	w.look.larger = was
	w._fit_window()
	await t._wait(0.2)
	desk.choose(["sounds.thunder"])
	await t._wait(0.1)
	await t.push(say("around.mixed"))
	await t.shot("sounds_around_files")
	ok("all of them, mixed", mission.entry("sounds.thunder").get("shuffle") == true and not mission.entry("sounds.thunder").has("one"))
	await t.push(say("around.by_trigger"))
	await _take(say("comes.after").left(1).to_upper() + say("comes.after").substr(1))
	var made: String = desk.chosen[0] if not desk.chosen.is_empty() else ""
	ok("a trigger plays it", made.begins_with("events.") and mission.entry(made).do == [{"sound": "thunder"}])
	await escape(1)
	edits.rename("sounds.thunder", "storm")
	ok("which follows a new name", mission.entry(made).do == [{"sound": "storm"}])
	ok("a step offers the sounds, and all of them to stop", mission.options("sound").map(func(o: Array) -> String: return o[0]) == ["storm", "rain"] and mission.options("sound_or_all")[0][0] == "all")
	await layer("music")
	await t.push(say("media.tab.around"))
	await t._wait(0.5)
	ok("the check has nothing against it", not w.found.any(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("sounds.")))
	ok("every file knows what uses it", media.used_files().has("media/rain.ogg"))
	await layer("areas")
	w.place_here.put_sound(Vector2(60, 40))
	await t._wait(0.1)
	await _take("rain.ogg")
	ok("a sound from a spot on the map brings its area, and the map stays", desk.chosen == ["places.rain"] and desk.layer == "areas" and mission.entry("places.rain").at == [60, 40])
	ok("it is heard there from the start", mission.entry("sounds.rain_2") == {"file": "media/rain.ogg", "at": "rain", "repeat": true, "for": "battle"})
	ok("the area names it", w._details.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == mission.title("sounds.rain_2")))
	w.view.fit(Rect2(-260, -260, 600, 600))
	await t._wait(0.2)
	await t.shot("sounds_around_map")
	edits.undo()
	ok("one step takes both back", mission.entry("places.rain") == null and mission.entry("sounds.rain_2") == null)
	await _sound_with_a_kind()
	await _ready_sounds()
	sheet.around.ready_in = ""
	await _sounds_go_along(made)


# Files that were recorded very differently fit together once they have a kind.
func _sound_with_a_kind() -> void:
	var pc: String = t.at.path_join("kinds")
	DirAccess.make_dir_recursive_absolute(pc)
	FileAccess.open(pc.path_join("gun_1.wav"), FileAccess.WRITE).store_buffer(_many_spoken([1.0]))
	FileAccess.open(pc.path_join("gun_2.wav"), FileAccess.WRITE).store_buffer(_many_spoken([2.0]))
	await layer("music")
	await t.push(say("media.tab.around"))
	w.get_window().files_dropped.emit(PackedStringArray([pc.path_join("gun_1.wav"), pc.path_join("gun_2.wav")]))
	await _files_are_in()
	var id: String = desk.chosen[0] if not desk.chosen.is_empty() else ""
	var some: Array = mission.entry(id).get("files", [])
	await t.push(say("around.from_own"))
	ok("the mission can be heard as one's own character", edits.scenario.get("hear_from") == "own")
	await t.push(say("around.from_camera"))
	ok("or from the camera, as at first", not edits.scenario.has("hear_from"))
	ok("two files are one sound without a kind: %s" % id, some.size() == 2 and not mission.entry(id).has("kind") and some.all(func(f: String) -> bool: return w.files.clip(f).is_empty()))
	await t.push(say("around.no_kind"))
	await _take(say("around.kind_shot"))
	await t._wait(1.0)
	ok("it gets a kind, and nothing else has to be written", mission.entry(id) == {"files": some, "kind": "shot"})
	ok("its files are cut and evened out: %s" % [some.map(w.files.clip)], some.all(func(f: String) -> bool: return not w.files.clip(f).is_empty()))
	await t.shot("sound_with_a_kind")
	var one: Dictionary = w.files.clip(some[0])
	w.files.set_clips({some[0]: {"gain": 9.0}})
	sheet.around.fit(id)
	await t._wait(0.5)
	ok("what the maker set by hand stays", w.files.clip(some[0]).gain == 9.0)
	await t.push(say("around.even"))
	await t._wait(0.5)
	ok("until they ask for it", w.files.clip(some[0]) == one)
	await t.push(say("around.in_turn"))
	ok("all in turn has to be said with a kind", is_same(mission.entry(id).get("one"), false))
	await t.push(say("around.kind_shot"))
	await _take(say("around.no_kind"))
	await t._wait(1.0)
	ok("without a kind all is as before: %s" % [mission.entry(id)], mission.entry(id) == {"files": some} and some.all(func(f: String) -> bool: return w.files.clip(f).is_empty()))
	mission.remove([id])
	await t._wait(0.2)


# Whoever has no sounds of their own takes one of ours.
func _ready_sounds() -> void:
	await layer("music")
	await t.push(say("media.tab.around"))
	var before: Dictionary = edits.scenario.duplicate(true)
	var around: RefCounted = sheet.around
	var none: String = t.at.path_join("no_sounds")
	DirAccess.make_dir_recursive_absolute(none)
	around.ready_in = none
	await t.push(say("new.sounds"))
	await t._wait(0.1)
	ok("none is offered while no file is there", around.ready_ones().is_empty() and not _texts(w._root).contains(say("ready_sound")))
	await escape(1)
	# Whoever puts files there may have them in any kind, one or several.
	for one in [["low.mp3", "rain.mp3"], ["low.mp3", "bell_2.mp3"], ["low.mp3", "bell_10.mp3"], ["low.mp3", "bell_tower.mp3"], ["low.mp3", "thunderstorm.mp3"], ["two.m4a", "fire.m4a"]]:
		DirAccess.copy_absolute(w.home.path_join("../dev/tests/sounds").path_join(one[0]), none.path_join(one[1]))
	FileAccess.open(none.path_join("wind.wav"), FileAccess.WRITE).store_buffer(_many_spoken([2.0]))
	ok("one is offered as soon as a file with its name is there: %s" % [around.ready_ones()], around.ready_ones() == ["rain", "wind", "bell"])
	ok("also an .mp3 and a .wav, and several in their order", around._take_ready("rain") == ["media/rain.mp3"] and around._take_ready("wind") == ["media/wind.qoa"] and around._take_ready("bell") == ["media/bell_2.mp3", "media/bell_10.mp3"])
	around.ready_in = _sounds_made()
	await t.push(say("new.sounds"))
	await t._wait(0.1)
	await t.shot("sounds_around_ready")
	var offered := _texts(w._root).contains(say("ready_sound"))
	await _take(say("ready_sound.guns"))
	var made: Variant = mission.entry("sounds.guns")
	ok("a ready-made sound comes with its files, and plays by itself: %s" % [made], made is Dictionary and made.files.size() == 3 and made.shuffle == true and made.get("for") == "battle")
	ok("what lies there is offered, each by its name", offered and around.ready_ones() == around.READY.keys())
	for n in around.READY:
		var some: Array = around._take_ready(n)
		ok("%s is there, with a name and sound" % n, some.size() == {"thunder": 3, "guns": 3, "static": 2}.get(n, 1) and w.look.words.has("map.ready_sound." + n) and some.all(func(f: String) -> bool: return w.files.why_not_media(f) == ""))
		around.make(some, around.READY[n].duplicate())
	await t._wait(0.6)
	var said: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")).begins_with("sounds."))
	ok("the check has nothing against them but that some play nowhere yet: %s" % [said.map(func(f: Dictionary) -> String: return f.id + " " + f.text)], said.all(func(f: Dictionary) -> bool: return f.level != "error"))
	edits.set_part(["sounds"], before.sounds)
	await layer("areas")
	w.place_here.put_sound(Vector2(-60, 40))
	await t._wait(0.1)
	await _take(say("ready_sound.fire"))
	ok("one can be put on the map: %s" % [mission.entry("sounds.fire")], mission.entry("places.fire") != null and mission.entry("sounds.fire").get("at") == "fire" and mission.entry("sounds.fire").reach == 60)
	edits.undo()
	# From a trigger, by typing alone.
	w._close_picker()
	before = edits.scenario.duplicate(true)
	desk.take_layer("triggers")
	w.new_entry("triggers")
	await t._wait(0.3)
	await _take(say("comes.after").left(1).to_upper() + say("comes.after").substr(1))
	await t._wait(0.2)
	await _take("0:10")
	await t._wait(0.2)
	await _take("play a sound")
	await t._wait(0.2)
	await _take("siren")
	await t._wait(0.3)
	await _take("siren")
	await t._wait(0.3)
	await t.shot("sounds_around_trigger")
	ok("a new trigger gets one by typing alone: %s" % [mission.entry(desk.chosen[0])], mission.entry(desk.chosen[0]).get("do") == [{"sound": "siren"}] and mission.entry("sounds.siren") == {"file": "media/siren.ogg", "repeat": 3, "reach": 600, "loudness": 50})
	await escape(3)
	for part in ["sounds", "events"]:
		edits.set_part([part], before[part])
	# The ready-made trigger, in a mission without a free sound.
	edits.set_part(["sounds"], {})
	await layer("music")
	await t.push(say("media.tab.around"))
	await t.push(say("new.sounds"))
	await _take(say("ready_sound.rain"))
	desk.choose([])
	await t._wait(0.1)
	await t.push(say("ready.warning") + " …")
	await t._wait(0.2)
	var ready: RefCounted = w.ready_made
	ok("a siren that warns is offered under Sounds around: %s" % [ready.values], ready.is_open() and ready.which == "warning" and mission.is_enemy(mission.side_of("groups." + str(ready.values.who)) if not ready.values.who in desk.symbols.sides else ready.values.who))
	ready.values["place"] = mission.name_of(mission.ids("areas")[0])
	ready._fill()
	await t._wait(0.1)
	await t.shot("sounds_around_warning")
	await t.push(say("blank.sound"))
	await t._wait(0.2)
	await _take("siren")
	await t._wait(0.3)
	await _take("siren")
	await t._wait(0.3)
	ok("a new sound goes into its blank: %s" % [ready.values], ready.is_open() and ready.values.sound == "siren" and not ready._go.disabled)
	await t.shot("sounds_around_warning_full")
	await t.push(say("ready.go"))
	await t._wait(0.6)
	var warns: Array = mission.ids("triggers").filter(func(id: String) -> bool: return JSON.stringify(mission.entry(id).get("do")).contains("\"stop_sound\":\"siren\""))
	ok("it is one trigger, without a mistake: %s %s" % [warns, w.found.filter(func(f: Dictionary) -> bool: return str(f.where).begins_with("events.")).map(func(f: Dictionary) -> String: return f.where + " " + f.text)], warns.size() == 1 and not w.found.any(func(f: Dictionary) -> bool: return str(f.where).begins_with(warns[0])))
	await escape(3)
	for part in ["sounds", "events"]:
		edits.set_part([part], before[part])


# The Box brings none yet. These are only for tries.
func _sounds_made() -> String:
	return w.home.path_join("../dev/sounds/made").simplify_path()


# Copied, played in a dry run, and taken away again.
func _sounds_go_along(trigger: String) -> void:
	desk.choose(["sounds.storm"])
	var before: Dictionary = edits.scenario.duplicate(true)
	await t.key(KEY_C, true)
	await t.key(KEY_V, true)
	var second: String = desk.chosen[0] if not desk.chosen.is_empty() else ""
	ok("a sound can be copied, with its files: %s" % second, second != "sounds.storm" and second.begins_with("sounds.") and mission.entry(second).get("files") == mission.entry("sounds.storm").files)
	edits.undo()
	mission.change(trigger, {"when": {"after": "0:02"}, "do": [{"sound": "storm", "at": "church"}, {"wait": "0:03"}, {"stop_sound": "all"}]})
	var text: String = w.carry.text_of([trigger])
	var plan: Dictionary = w.late.call("with_it").new().plan(edits.scenario, ["sounds.storm"], edits.mentions, desk.map_data)
	ok("without the sound, the step that plays it goes too, and the rest stays: %s" % [plan], plan.steps == 1 and plan.changed.has(trigger) and plan.changed[trigger].do.size() == 2)
	edits.set_part(["sounds", "storm"], null)
	var ids: Array = w.carry.put(w.carry.read(text), Vector2.INF)
	ok("a trigger brings the sound it plays", ids.size() == 1 and mission.entry("sounds.storm") != null and mission.entry("sounds.storm").files.size() == 2)
	var bad: Dictionary = w.carry.read(text.replace("media/thunder_1.ogg", "../thunder.ogg").replace("media/thunder_2.ogg", "media/not_there.ogg"))
	ok("files that this pack hasn't got stay away", not bad.parts.sounds.storm.has("files"))
	w.work_on(_dry_mission(), false)
	w._close_picker()
	w.save(func() -> void: pass)
	w.set_work("mission")
	await layer("music")
	w.get_window().files_dropped.emit(PackedStringArray([t.at.path_join("around/rain.ogg")]))
	await _files_are_in()
	await t._wait(0.3)
	ok("a file dropped into a new mission is a sound there", mission.entry("sounds.rain") == {"file": "media/rain.ogg"})
	edits.rename("sounds.rain", "storm")
	edits.set_part(["events", "storm"], {"when": {"after": "0:02"}, "do": [{"sound": "storm", "at": mission.ids("areas")[0].get_slice(".", 1)}, {"wait": "0:02"}, {"stop_sound": "all"}]})
	w.dry_run()
	await t._wait(0.3)
	w.dry._goal = 8.0
	while w.dry._goal > 0.0:
		await t._wait(0.05)
	var told := _texts(w.dry.side)
	ok("the dry run says what is heard, and where", told.contains("Storm") and told.contains(mission.title("places." + str(mission.entry("events.storm").do[0].at))))
	await t.shot("sounds_around_dry_run")
	mission.change("sounds.storm", {"repeat": true})
	mission.change("events.storm", {"do": [{"sound": "storm"}, {"music": "calm"}]})
	edits.set_part(["music"], {"calm": {"file": "media/rain.ogg"}})
	await t._wait(0.2)
	w.dry.to_start()
	w.dry._goal = 3.5
	while w.dry._goal > 0.0:
		await t._wait(0.05)
	w.dry.play(true)
	await t._wait(0.2)
	ok("at 4 times the speed nothing is heard", w.dry._sound._run == null)
	# At that speed it is soon at a question and stops there, on a slow computer before the button is pressed.
	w.dry.to_start()
	await t.push(say("dry.heard"))
	w.dry._goal = 3.5
	while w.dry._goal > 0.0:
		await t._wait(0.05)
	w.dry.play(true)
	for i in 200:
		await t._wait(0.05)
		if w.dry._sound._around != null and not w.dry._sound._around.heard().is_empty():
			break
	ok("at the usual speed it is, from where it would be by then: %s" % [w.dry._sound._around.heard()], w.dry._sound._around.heard() == ["storm"] and w.dry._sound._music.now().get("name") == "calm")
	w.dry.play(false)
	await t._wait(0.1)
	ok("and a pause is quiet", w.dry._sound._run == null and w.dry._sound._around.heard().is_empty() and (w.heard.by_radio or w.sound.music_now() == ""))
	w.dry.play(true)
	await t._wait(0.1)
	await t.shot("sounds_around_dry_run_heard")
	var says: String = mission.ids("talks")[0]
	mission.change(says, {"lines": mission.entry(says).lines.map(func(l: Dictionary) -> Dictionary: return l.merged({"voice": "media/rain.ogg"}))})
	await t._wait(0.2)
	w.dry.to_start()
	w.dry._goal = 2.5
	while w.dry._goal > 0.0:
		await t._wait(0.05)
	w.dry.play(true)
	for i in 80:
		await t._wait(0.05)
		if w.sound.is_talking():
			break
	ok("a line is heard with its recording, at %.1f s" % w.dry.run.t, w.sound.is_talking() and not w.sound.is_noise())
	edits.set_part(["talking"], "noises")
	await t._wait(0.2)
	w.dry.to_start()
	w.dry._goal = 2.5
	while w.dry._goal > 0.0:
		await t._wait(0.05)
	w.dry.play(true)
	for i in 80:
		await t._wait(0.05)
		if w.sound.is_noise():
			break
	ok("or in noises", w.sound.is_noise())
	await t._wait(0.5)
	var at: float = w.sound.voice_at()
	w.dry.play(false)
	await t._wait(0.1)
	ok("which are quiet in a pause", not w.sound.is_talking())
	w.dry.play(true)
	for i in 100:                        # a busy computer takes a moment to begin, and says 0.0 until then
		await t._wait(0.02)
		if w.sound.voice_at() > 0.0:
			break
	ok("and then go on where they were: %.1f after %.1f s" % [w.sound.voice_at(), at], w.sound.is_noise() and absf(w.sound.voice_at() - at) < 0.35)
	edits.set_part(["talking"], null)
	w.leave_dry_run()
	ok("nothing of it stays", w.dry._sound._around.heard().is_empty() and w.dry._sound._run == null)


## Files are looked through beside the window.
# Music that lies in the Box's own folder `music`, here in one of the tries.
func _ready_music(from: String) -> void:
	var media: Control = sheet.media
	var music: RefCounted = media.tab("music")
	var home: String = w.home
	var was: Dictionary = edits.scenario.duplicate(true)
	w.home = t.at.path_join("box")
	desk.choose([])
	await t.push(say("new.music"))
	ok("without music of the Box nobody hears of it", w.blank.is_open() and not w.blank._all.any(func(one: Array) -> bool: return one[2] == say("queue.ready")))
	w.blank.close()
	DirAccess.make_dir_recursive_absolute(w.home.path_join("music"))
	for n in ["Low Sun (Part 2).ogg", "Low Sun (Part 1).ogg"]:
		DirAccess.copy_absolute(from.path_join("calm.ogg" if n.contains("1") else "tense.ogg"), w.home.path_join("music/" + n))
	FileAccess.open(w.home.path_join("music/licence.txt"), FileAccess.WRITE).store_string("no")
	FileAccess.open(w.home.path_join("music/Broken.mp3"), FileAccess.WRITE).store_string("no")
	await t.push(say("new.music"))
	ok("with some it is offered by its name: %s" % [music.ready_made()], w.blank._all.filter(func(one: Array) -> bool: return one[2] == say("queue.ready")).map(func(one: Array) -> String: return one[1]) == ["Broken", "Low Sun (Part 1)", "Low Sun (Part 2)"])
	await t.shot("64-ready-music")
	await _take("Part 1")
	await _files_are_in()
	var id: String = desk.chosen[0] if desk.chosen.size() == 1 else ""
	var file := "media/low_sun_part_1.ogg"
	ok("it is a new piece, with its file in the mission", mission.entry(id) == {"file": file} and FileAccess.get_file_as_bytes(w.files.folder.path_join(file)) == FileAccess.get_file_as_bytes(from.path_join("calm.ogg")))
	await t._wait(0.2)
	await t.push(say("queue.add"))
	await t.write("sun part 2")
	await t._wait(0.05)
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await _files_are_in()
	ok("and another one is its second track: %s %s" % [mission.entry(id), w._toast_text.text], mission.entry(id) == {"files": [file, "media/low_sun_part_2.ogg"]})
	await t._wait(0.2)
	await t.push(say("queue.add"))
	await _take("Broken")
	await _files_are_in()
	ok("a broken one changes nothing and says so", music.tracks(mission.entry(id)).size() == 2 and (w._sheet != null or w._toast_text.text != ""))
	await escape(1)
	w.home = home
	mission.remove([id])
	var names := ["Ночной дозор", "l'été", "Über den Fluß (2)", "e\u0301te", "夜の街"].map(func(n: String) -> String: return w.files.media_name("/" + n + ".mp3", "ogg").get_file().get_basename())
	ok("songs with names in other letters can still be told apart: %s" % [names], names == ["nochnoi_dozor", "l_ete", "ueber_den_fluss_2", "ete", "file"])
	ok("nothing else was touched", edits.scenario.get("music", {}) == was.get("music", {}))


func _files_are_in() -> void:
	if not await _until(func() -> bool: return not sheet.media.is_working(), 60.0):
		ok("files come in within a minute, or a question is in their way: %s" % [_texts(w._sheet) if w._sheet != null else ""], false)
	await t._wait(0.05)


# Somebody who speaks for a second, with silence around it, as .wav.
func _wav_of_voice(media: GDScript, loud: float, before: float, after: float) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(int((before + 1.0 + after) * 22050) * 2)
	for i in 22050:
		b.encode_s16((int(before * 22050) + i) * 2, int(sin(i * 0.06) * (0.6 + 0.4 * sin(i * 0.002)) * loud * 32767.0))
	return media.wav_file(b, 22050, 1)


## Recordings of the maker's own: .wav, .mp3 and .flac, trimmed and evened out.
func _own_recordings() -> void:
	await _in_the_mission()
	var maker: GDScript = w.late.call("format/media.gd")
	var pc: String = t.at.path_join("own")
	DirAccess.make_dir_recursive_absolute(pc)
	var put := func(called: String, b: PackedByteArray) -> String:
		FileAccess.open(pc.path_join(called), FileAccess.WRITE).store_buffer(b)
		return pc.path_join(called)
	edits.set_part(["talks"], {"gate": {"kind": "story", "lines": [{"say": "Open the gate."}, {"say": "Wait."}, {"say": "Now."}, {"say": "Go."}]}})
	await layer("music")
	var media: Control = sheet.media
	if not w.files.is_mine():
		w.save()
		await t._wait(0.3)
	var before: int = w.files.media().size()
	var tests: String = t.box.path_join("../dev/tests/sounds").simplify_path()
	var some := [put.call("gate_1.wav", _wav_of_voice(maker, 0.05, 0.8, 1.2)), put.call("gate_2.mp3", FileAccess.get_file_as_bytes(tests.path_join("low.mp3"))),
		put.call("gate_3.flac", FileAccess.get_file_as_bytes(tests.path_join("low.flac"))),
		put.call("gate_4.m4a", FileAccess.get_file_as_bytes(tests.path_join("two.m4a"))), put.call("wind.wav", _wav_of_voice(maker, 0.05, 0.5, 0.5))]
	media.tab("voices").again = {"another_1": "media/another_1.ogg"}       # marked in another mission, where it still counts
	media.add_files(some)
	ok("the window goes on while files are looked through", media.is_working())
	await _files_are_in()
	ok("a .wav, an .mp3, a .flac and what a phone recorded find their lines", mission.entry("talks.gate").lines.map(func(l: Dictionary) -> Variant: return l.get("voice")) == ["media/gate_1.qoa", "media/gate_2.mp3", "media/gate_3.qoa", "media/gate_4.qoa"])
	var clip: Dictionary = w.files.clip("media/gate_1.qoa")
	ok("a soft voice with silence around it is evened out by itself", clip.get("gain", 0.0) > 3.0 and absf(clip.get("from", 0.0) - 0.74) < 0.05 and absf(clip.get("to", 9.0) - 1.98) < 0.05)
	ok("what nobody says stays as it was", w.files.clip("media/wind.qoa") == {} and w.files.media().size() == before + 5)
	ok("a line lasts as long as what is heard of it", absf(w.files.pack_reader().sound_seconds("media/gate_1.qoa") - 1.24) < 0.1)
	ok("and a talk as long as its recordings", absf(w.leads.talk_seconds({"lines": [{"say": "Open the gate, and tell all of them to be quick about it.", "voice": "media/gate_1.qoa"}]}) - 1.54) < 0.1 \
		and w.leads.talk_seconds({"lines": [{"say": "Go.", "voice": "media/gate_1.qoa", "talking": "text"}]}) == w.leads.talk_seconds({"lines": [{"say": "Go."}]}))
	var tab: RefCounted = media.tab("files")
	media.show_tab("files")
	tab._open("media/gate_1.qoa")
	await t._wait(0.2)
	await _show(tab.wave)
	await t.shot("64b-one-recording")
	var at := func(seconds: float) -> Vector2: return tab.wave.get_global_rect().position + Vector2(tab.wave._x(seconds), 30)
	await t.drag([at.call(tab.wave.from), at.call(1.0), at.call(1.2)])
	await t._wait(0.1)
	ok("pulling the line cuts more off", absf(w.files.clip("media/gate_1.qoa").get("from", 0.0) - 1.2) < 0.03 and w.files.clip("media/gate_1.qoa").gain == clip.gain)
	await _show(tab.wave)
	var pressed := Time.get_ticks_msec()
	await t.click(at.call(1.5))
	var since := (Time.get_ticks_msec() - pressed) / 1000.0           # it plays on meanwhile, and a slow computer takes long for a click
	ok("a click plays from there: %.2f, looked at after %.2f s" % [w.sound.voice_at(), since], w.sound.is_talking() and w.sound.voice_at() > 1.3 and w.sound.voice_at() < 1.7 + since)
	await t.push(say("clip.as_recorded"))
	ok("as recorded takes all of it back, and stops what plays", w.files.clip("media/gate_1.qoa") == {} and not w.sound.is_talking())
	ok("and nothing of it is left in pack.json", not FileAccess.get_file_as_string(w.files.folder.path_join("pack.json")).contains("gate_1"))
	await t.push(say("clip.even"))
	ok("even out does it again", w.files.clip("media/gate_1.qoa") == clip)
	tab._put("media/gate_1.qoa", {"gain": 40.0, "from": 7.0})
	ok("what makes no sense is left out", w.files.clip("media/gate_1.qoa").get("gain") == 12.0 and not w.files.clip("media/gate_1.qoa").has("from"))
	put.call("gate_1.wav", _wav_of_voice(maker, 0.12, 0.0, 0.0))
	media.add_files([pc.path_join("gate_1.wav")])
	await _files_are_in()
	await t.push(say("media.replace"))
	var newer: Dictionary = w.files.clip("media/gate_1.qoa")
	ok("a new recording under the old name is evened out anew, with nothing of the old one", not newer.has("from") and newer.get("gain", 12.0) < 12.0)
	w.files.set_clips({"media/gate_1.qoa": null})
	media.fill()
	await t._wait(0.1)
	await t.push(say("clip.even_all", {"count": tab.voices().filter(func(f: String) -> bool: return w.files.clip(f).is_empty()).size()}))
	await _files_are_in()
	ok("all voices are evened out at once", w.files.clip("media/gate_1.qoa").has("gain"))
	var copy: String = w.files.copy_pack(w.files.folder, "Copied")
	ok("a copy of the pack has it, too", copy != "" and FileAccess.get_file_as_string(copy.path_join("pack.json")).contains("gate_1.qoa"))
	# Nothing is lost or replaced without a word.
	put.call("gate_2.wav", _wav_of_voice(maker, 0.2, 0.0, 0.0))
	media.add_files([pc.path_join("gate_2.wav")])
	await _files_are_in()
	ok("a new recording for a line that has one of another kind is asked about", w._sheet != null and _texts(w._sheet).contains("gate_2"))
	media.add_files([pc.path_join("wind.wav")])
	await t._wait(0.1)
	ok("what comes meanwhile waits for the answer", w._sheet != null and media.is_working())
	await t.push(say("media.replace"))
	await _files_are_in()
	ok("the line has the new one, and the old one stays in the pack", mission.entry("talks.gate").lines[1].voice == "media/gate_2.qoa" and w.files.media().any(func(f: Dictionary) -> bool: return f.file == "media/gate_2.mp3"))
	edits.undo()
	ok("which can be undone", mission.entry("talks.gate").lines[1].voice == "media/gate_2.mp3")
	DirAccess.make_dir_recursive_absolute(pc.path_join("takes/more"))
	put.call("takes/shot.wav", _wav_of_voice(maker, 0.3, 0.0, 0.1))
	put.call("takes/more/shot.wav", _wav_of_voice(maker, 0.3, 0.1, 0.0))
	put.call("takes/notes.txt", PackedByteArray([1]))
	var count: int = w.files.media().size()
	media.add_files([pc.path_join("takes"), pc.path_join("takes/more/shot.wav")])
	media.add_files([put.call("late.wav", _wav_of_voice(maker, 0.3, 0.2, 0.2))])
	await _files_are_in()
	await _files_are_in()
	ok("a folder, two files of one name and a second lot at once: all are in", w.files.media().size() == count + 3 and w._sheet == null)
	# One that was recorded far too softly.
	mission.change("talks.gate", {"lines": mission.entry("talks.gate").lines + [{"say": "Quietly."}]})
	media.add_files([put.call("gate_5.wav", _wav_of_voice(maker, 0.008, 0.3, 0.3))])
	await _files_are_in()
	ok("a voice that stays too soft is named", w.files.clip("media/gate_5.qoa").get("gain") == 12.0 and _texts(sheet).contains(say("clip.soft.far")) and _texts(sheet).count(say("clip.soft.far")) == 1)
	w.files.remove_media("media/gate_5.qoa")
	edits.undo()
	edits.undo()
	# Two hundred at once, two seconds each.
	count = w.files.media().size()
	var some_at := pc.path_join("crowd")
	DirAccess.make_dir_recursive_absolute(some_at)
	for i in 200:
		put.call("crowd/crowd %d.wav" % i, _wav_of_voice(maker, 0.002 * i + 0.02, 0.5, 0.5))
	var began := Time.get_ticks_msec()
	media.add_files([some_at])
	var longest := 0
	var last := Time.get_ticks_msec()
	while media.is_working():
		await t.get_tree().process_frame
		longest = maxi(longest, Time.get_ticks_msec() - last)
		last = Time.get_ticks_msec()
	ok("two hundred files come in at once", w.files.media().size() == count + 200)
	print("        it took %d ms, the longest picture meanwhile %d ms" % [Time.get_ticks_msec() - began, longest])
	await t.shot("64c-many-recordings")
	var rows := func() -> Array: return tab._lists.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text.get_extension() in media.MEDIA).map(func(l: Label) -> String: return l.text)
	ok("what has just come stands at the top", rows.call()[0] == "crowd_0.qoa")
	ok("a long list shows its beginning", rows.call().size() < 60 and t.button(say("clip.more", {"count": 80, "all": w.files.media().filter(func(f: Dictionary) -> bool: return f.sound).size()})) != null)
	var find: LineEdit = tab.all_in.find_children("*", "LineEdit", true, false)[0]
	find.grab_focus()
	await t.write("d_19")
	ok("typing finds a file, and the field keeps the keys", rows.call() == ["crowd_19.qoa"] + range(190, 200).map(func(i: int) -> String: return "crowd_%d.qoa" % i) and find.has_focus())
	find.text = ""
	find.text_changed.emit("")
	var idle: int = w.files.media().filter(func(f: Dictionary) -> bool: return f.sound and not media.used_files().has(f.file)).size()
	var clear: String = say("clip.remove_unused", {"count": idle})
	var was_there: bool = t.button(clear) != null
	await t.push(say("clip.unused"))
	ok("and only then a button deletes all of them", t.button(clear) != null and not was_there)
	ok("what nothing uses can be shown alone", not "gate_1.qoa" in rows.call() and "crowd_0.qoa" in rows.call())
	await t.shot("64d-used-by-nothing")
	for file in w.files.media().filter(func(f: Dictionary) -> bool: return f.file.contains("crowd")):
		w.files.remove_media(file.file)
	await t.push(say("clip.all"))
	ok("nothing is hidden afterwards", "gate_1.qoa" in rows.call())
	# From a line to its recording.
	await layer("talks")
	media.choose(Rect2(600, 300, 30, 30), "sound", "media/gate_3.qoa", func(_x: Variant) -> void: pass)
	await t._wait(0.1)
	await t.write(say("clip.change").left(6))
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("from a line one gets to its recording", media.is_visible_in_tree() and media.open_tab == "files" and tab.opened == "media/gate_3.qoa" and is_instance_valid(tab.wave) and tab.wave.is_visible_in_tree())
	await t.shot("64f-from-a-line")
	# With large text, everything still fits.
	w.look.larger = 1.5
	w._fit_window()
	tab._open("media/gate_1.qoa")
	await t._wait(0.3)
	ok("with larger text nothing sticks out", _sticking_out(sheet, sheet).is_empty())
	await t.shot("64e-larger-text")
	w.look.larger = 1.0
	w._fit_window()


# Rolls until this can be seen.
func _show(what: Control) -> void:
	sheet.media._scroll.ensure_control_visible(what)
	await t._wait(0.05)


## Files from the maker's PC, by their names to their lines, and music with everything that can be set.
# What the mission wishes of the player's radio, on the tab for music and in a trigger.
func _the_players_radio() -> void:
	await _in_the_mission()
	var shows := func(key: String) -> bool: return sheet.find_children("*", "Control", true, false).any(func(c: Control) -> bool: return (c is Label or c is Button) and c.is_visible_in_tree() and c.text == say(key))
	edits.set_part(["radio"], null)
	edits.set_part(["music"], {})
	await layer("music")
	sheet.media.show_tab("music")
	desk.choose([])
	await t._wait(0.1)
	ok("without music there is only hiding to choose", not shows.call("radio.take_over") and shows.call("radio.hide"))
	edits.set_part(["music"], {"calm": {"file": "media/calm.ogg", "for": "battle"}, "night": {"files": ["media/calm.ogg", "media/tense.ogg"]}})
	await t._wait(0.1)
	var radio: RefCounted = sheet.media.tab("radio")
	await t.push(say("radio.hide"))
	ok("hiding the radio is written down", edits.scenario.get("radio") == {"hide_widget": true})
	await t.push(say("radio.take_over"))
	await t._wait(0.1)
	ok("music that may not play there gets a warning", edits.scenario.radio.get("take_over") == false and shows.call("radio.not_heard"))
	await t.push(say("radio.take_over"))
	await t.push(say("radio.hide"))
	ok("and without a wish nothing of it stays", not edits.scenario.has("radio"))
	radio.change({"station": "night", "name": "Night watch", "dial": 60.5})
	await t._wait(0.2)
	await t.shot("radio-of-the-player")
	ok("a station has a name and a place", shows.call("radio.name") and shows.call("radio.dial"))
	ok("its music counts as used", mission.used_by("music.night").size() > 0)
	edits.rename("music.night", "watch")
	ok("and a new name is followed", edits.scenario.radio.station == "watch")
	radio.change({"station": null, "name": null, "dial": null})
	edits.undo()
	ok("undo brings it back", edits.scenario.radio.get("dial") == 60.5)
	ok("a trigger can give the music back to the radio", mission.options("music").any(func(o: Array) -> bool: return o[0] == "radio") and mission.shown("music", "radio") == say("music.radio"))
	var steers: String = mission.add("events", {"when": {"after": "0:10"}, "do": [{"music": "calm"}, {"radio_widget": "hidden"}, {"music": "radio"}]}, "Steers the radio")
	for one in [["do.0", "plays", "own"], ["do.1", "hidden", "nothing"], ["do.2", "own", "own"]]:
		w.choose_thing(steers, one[0])
		await t._wait(0.2)
		var read := w.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.is_visible_in_tree()).map(func(l: Label) -> String: return l.text)
		ok("beside step %s stands what a yes and a no notice" % one[0], say("radio.notice." + one[1]) in read and say("radio.notice." + one[2]) in read)
		if one[0] == "do.1":
			await t.shot("radio-step")
	w.choose_thing("music.watch")
	desk.choose([])
	await layer("music")
	sheet.media.show_tab("music")
	await t._wait(0.1)
	for odd in [3, [], {"station": 4, "name": [], "dial": "x", "hide_widget": 1}, {"station": "gone"}]:
		edits.set_part(["radio"], odd)
		await t._wait(0.05)
	ok("whatever stands there, the tab opens", shows.call("radio.title"))
	edits.set_part(["radio"], {"take_over": false})
	sheet.media.show_tab("files")
	await layer("goals")
	await t._wait(0.8)
	var unasked: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.where) == "radio.take_over")
	ok("music that nobody is asked about is found", unasked.size() == 1 and str(unasked[0].text).contains(say("radio.take_over")))
	if not unasked.is_empty():
		w._go_to_problem(unasked[0])
		await t._wait(0.2)
	ok("and a click on it leads to the box", shows.call("radio.title"))
	edits.set_part(["radio"], null)


func _sounds_and_faces() -> void:
	await _in_the_mission()
	var from: String = t.box.path_join("../test_scenarios/test_range/media").simplify_path()
	var pc: String = t.at.path_join("strange")
	DirAccess.make_dir_recursive_absolute(pc)
	DirAccess.copy_absolute(from.path_join("low.ogg"), pc.path_join("Radio Check 1.OGG"))
	DirAccess.copy_absolute(from.path_join("high.ogg"), pc.path_join("night watch.ogg"))
	FileAccess.open(pc.path_join("song.mp3"), FileAccess.WRITE).store_string("no")
	FileAccess.open(pc.path_join("broken.ogg"), FileAccess.WRITE).store_string("no".repeat(100))
	Image.create(1200, 1500, false, Image.FORMAT_RGB8).save_jpg(pc.path_join("Riker.jpg"))
	Image.create(9, 9, false, Image.FORMAT_RGB8).save_png(pc.path_join("small.png"))
	edits.set_part(["people"], {"riker": {"name": "Riker", "side": "east"}})
	edits.set_part(["talks"], {"radio_check": {"kind": "story", "lines": [{"who": "riker", "say": "Do you hear me?"}, {"who": "riker", "say": "Good.", "by": "near"}]}})
	edits.set_part(["briefing"], [{"say": "Listen.", "who": "riker"}])
	await layer("music")
	var media: Control = sheet.media
	ok("sounds and faces have a sheet", sheet.visible and sheet.now() == media)
	ok("every line that can be recorded has a name", media.tab("voices").lines().map(func(l: Dictionary) -> String: return l.called) == ["radio_check_1", "radio_check_2", "briefing_1"])
	if not w.files.is_mine():
		w.get_window().files_dropped.emit(PackedStringArray([pc.path_join("night watch.ogg")]))
		await t._wait(0.1)
		ok("a mission without a folder is saved first", w._sheet != null and not w.files.is_mine())
		await t.push(say("media.save"))
		await _files_are_in()
		ok("and then the file comes in", w.files.is_mine() and w.files.media().size() == 1)
	var folder: String = w.files.folder
	w.get_window().files_dropped.emit(PackedStringArray(["Radio Check 1.OGG", "night watch.ogg", "song.mp3", "broken.ogg", "Riker.jpg", "small.png"].map(func(n: String) -> String: return pc.path_join(n))))
	await _files_are_in()
	ok("four of six files fit", w.files.media().map(func(f: Dictionary) -> String: return f.file) == ["media/night_watch.ogg", "media/radio_check_1.ogg", "media/riker.png", "media/small.png"])
	ok("the others are named, with the reason", w._sheet != null and _texts(w._sheet).contains("song.mp3") and _texts(w._sheet).contains("broken.ogg"))
	await escape(1)
	ok("a recording found its line", mission.entry("talks.radio_check").lines[0].get("voice") == "media/radio_check_1.ogg" and not mission.entry("talks.radio_check").lines[1].has("voice"))
	edits.undo()
	ok("which can be undone", not mission.entry("talks.radio_check").lines[0].has("voice"))
	edits.redo()
	ok("a large photo is made smaller", w.files.media().any(func(f: Dictionary) -> bool: return f.file == "media/riker.png" and f.size.y == 512))
	DirAccess.copy_absolute(from.path_join("low.ogg"), pc.path_join("night watch.ogg"))
	media.add_files([pc.path_join("night watch.ogg")])
	await _files_are_in()
	ok("another file with the same name is asked about", w._sheet != null)
	await t.push(say("media.keep_both"))
	ok("both are kept", w.files.media().any(func(f: Dictionary) -> bool: return f.file == "media/night_watch_2.ogg"))
	media.add_files([pc.path_join("night watch.ogg")])
	await _files_are_in()
	await t.push(say("media.replace"))
	ok("or the old one goes", FileAccess.get_file_as_bytes(folder.path_join("media/night_watch.ogg")) == FileAccess.get_file_as_bytes(from.path_join("low.ogg")))
	media.add_files([pc.path_join("night watch.ogg")])
	await _files_are_in()
	sheet.around.ready_in = pc
	var listed: String = (await w.link.tools.use("read", {"ids": ["media"]})).text
	ok("Claude is told which files there are", listed.contains("- media/night_watch.ogg, ") and not listed.contains("ready-made"))
	sheet.around.ready_in = _sounds_made()
	listed = (await w.link.tools.use("read", {"ids": ["media"]})).text
	ok("and which ready-made ones, if there are any", listed.contains("ready-made") and listed.contains("crickets"))
	sheet.around.ready_in = ""
	ok("the same file once more changes nothing", w._sheet == null and w.files.media().size() == 5)
	await t.push(say("new.music"))
	await _take("night_watch.ogg")
	var id: String = desk.chosen[0] if not desk.chosen.is_empty() else ""
	ok("music begins with its file", mission.entry(id) == {"file": "media/night_watch.ogg"} and id == "music.night_watch")
	await t.push(say("music.at_briefing"))
	await t.push(say("music.at_battle"))
	ok("it plays by itself at two moments", mission.entry(id).get("for") == ["briefing", "battle"])
	await t.push(say("music.at_briefing"))
	ok("or at one", mission.entry(id).get("for") == "battle")
	edits.set_part(["events", "tune"], {"when": {"after": "0:05"}, "do": [{"music": "night_watch"}, {"music": "none"}]})
	var now: String = edits.rename(id, "evening")
	ok("its steps follow a new name, and silence stays silence", now == "music.evening" and mission.entry("events.tune").do == [{"music": "evening"}, {"music": "none"}])
	ok("a trigger offers it, none and the player's radio", mission.options("music").map(func(o: Array) -> String: return o[0]) == ["none", "radio", "evening"])
	media.play("media/night_watch.ogg", 50)
	ok("a click plays a file", w.sound.is_talking())
	media.play("media/night_watch.ogg", 50)
	ok("the next one stops it, and leaves no channel behind", not w.sound.is_talking() and AudioServer.get_bus_index("ScenarioBoxVoices") < 0)
	media.play("media/night_watch.ogg", 50)
	t.editor.step_aside()
	ok("trying the battle ends it, too", not w.sound.is_talking() and AudioServer.get_bus_index("ScenarioBoxVoices") < 0)
	t.editor.come_back()
	media.tab("voices").copy_table()
	var copied := DisplayServer.clipboard_get() if DisplayServer.get_name() != "headless" else ""
	ok("the lines to record can be copied, without those that are recorded", DisplayServer.get_name() == "headless"
		or copied.contains("radio_check_2_good\tRiker\t") and copied.contains("briefing_1_listen\tRiker\t\tListen.") and not copied.contains("radio_check_1"))
	desk.choose([])
	await t._wait(0.5)
	for which in media.TABS:
		media.show_tab(which)
		await t._wait(0.1)
		await t.shot("64-sounds-and-faces-" + which)
	var used: Dictionary = media.used_files()
	ok("who uses a file is known", used.has("media/radio_check_1.ogg") and used.has("media/night_watch.ogg") and not used.has("media/small.png"))
	media.tab("files").ask_remove("media/small.png")
	await t._wait(0.05)
	var sure: Array = w._sheet.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == say("menu.remove"))
	ok("Enter alone deletes no file for good", w._sheet.get_viewport().gui_get_focus_owner() is Button and w._sheet.get_viewport().gui_get_focus_owner().text == say("pick.cancel"))
	await t.click(sure[0].get_global_rect().get_center())
	ok("one that nobody uses can go", not FileAccess.file_exists(folder.path_join("media/small.png")) and w.files.media().size() == 4)
	ok("nothing outside of the pack can", not w.files.remove_media("../../x.png") and not w.files._write_bytes(folder, "../x.png", PackedByteArray([1])) and not w.files._write_bytes(folder, "media/x.gd", PackedByteArray([1])))
	desk.choose(["people.riker"])
	await t._wait(0.1)
	await t.push(say("person.no_picture"))
	await _take("riker.png")
	ok("a person gets a face", mission.entry("people.riker").get("picture") == "media/riker.png")
	await t.shot("65-a-face")
	# The faces that come with the Box are copied into the pack.
	if not w.files.faces().is_empty():
		var ours: Dictionary = w.files.faces()[0]
		media.choose_face(Rect2(900, 300, 100, 30), func(file: String) -> void: mission.change("people.riker", {"picture": file}))
		await t._wait(0.1)
		await t.shot("65-faces-to-choose")
		await _take(say("face." + ours.name))
		var there: String = mission.entry("people.riker").get("picture", "")
		ok("a face of ours is copied into the pack", there == w.files.media_name(ours.file) and FileAccess.get_file_as_bytes(folder.path_join(there)) == FileAccess.get_file_as_bytes(t.box.path_join(ours.file)))
		ok("every face has a name, can be read and stands under a heading", w.files.faces().all(func(f: Dictionary) -> bool:
			return w.files.face_picture(f.file) != null and not say("face." + f.name).begins_with("map.") and not say("face.of." + f.of).begins_with("map.")))
		ok("nothing else of the mod can be taken that way", w.files.add_face("../mod.json") == "" and w.files.add_face("main.gd") == "")
		w.files.remove_media(there)
		mission.change("people.riker", {"picture": "media/riker.png"})
	await layer("talks")
	await t._wait(0.1)
	await t.shot("66-talk-with-recordings")
	ok("the checker finds nothing wrong with the files", not w.files.check_all(edits.scenario).found.any(func(f: Dictionary) -> bool: return f.level == "error" and f.text.contains("file")))
	# The briefing and the endings have the same loudspeaker.
	mission.add_ending("won", {"text": "Done."})
	DirAccess.copy_absolute(from.path_join("high.ogg"), pc.path_join("briefing_1.ogg"))
	DirAccess.copy_absolute(from.path_join("high.ogg"), pc.path_join("ending_won.ogg"))
	media.add_files([pc.path_join("briefing_1.ogg"), pc.path_join("ending_won.ogg")])
	await _files_are_in()
	ok("recordings find the briefing and the ending, too", edits.scenario.briefing[0].get("voice") == "media/briefing_1.ogg" and mission.entry("endings.won").get("voice") == "media/ending_won.ogg")
	await layer("briefing")
	await t._wait(0.1)
	var beside: Array = sheet.now().find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.tooltip_text == say("talk.voice", {"file": "briefing_1.ogg"}))
	ok("the briefing shows it", beside.size() == 1)
	await t.shot("67-briefing-with-recordings")
	await layer("endings")
	desk.choose(["endings.won"])
	await t._wait(0.1)
	await t.shot("68-ending-with-recording")
	# A copy takes along what it uses.
	await t.key(KEY_S, true)
	await t._wait(0.2)
	w.files.make_copy(edits.scenario)
	w.files.keep(edits.scenario)
	var kept: Dictionary = w.files._reader_of(w.files._read_kept(w.files.kept_file())).files
	ok("a copy that isn't saved yet still finds its files", kept.has("media/riker.png"))
	ok("a copy is saved in a folder of its own", w.files.save(edits.scenario) and w.files.folder != folder)
	ok("with the files it uses, and only those", w.files.media().map(func(f: Dictionary) -> String: return f.file) == ["media/briefing_1.ogg", "media/ending_won.ogg", "media/night_watch.ogg", "media/radio_check_1.ogg", "media/riker.png"])


## Clips from a voice program, whose names say nothing about our lines: one for each line, and one long one with all of them.
func _voices() -> void:
	await _in_the_mission()
	var pc: String = t.at.path_join("strange/voices")
	DirAccess.make_dir_recursive_absolute(pc)
	edits.set_part(["people"], {"hale": {"name": "Capt. Hale", "side": "west"}, "orlov": {"name": "Orlov", "side": "west"}})
	var texts := ["The road is watched. Keep your heads down.", "Copy.", "How many do you see?", "Two trucks and a dozen men, maybe more behind the barn.", "Then we wait for dark.", "And if they move before that?"]
	var long := [2.9, 0.5, 1.4, 3.6, 1.5, 2.0]
	edits.set_part(["talks"], {"road": {"lines": range(6).map(func(i: int) -> Dictionary: return {"who": "hale" if i % 2 == 0 else "orlov", "say": texts[i]})}})
	edits.set_part(["briefing"], [])
	edits.set_part(["endings"], {})
	await layer("music")
	var media: Control = sheet.media
	var voices: RefCounted = media.tab("voices")
	voices._out = false
	voices._who = ""
	if not w.files.is_mine():
		await t.key(KEY_S, true)
		await t._wait(0.3)
	media.fill()
	await t._wait(0.1)
	await t.shot("69-voices")
	ok("all lines are there, and none has a clip", voices.lines().size() == 6 and _texts(sheet).contains(say("lines.is_missing")))
	await t.push(say("lines.program"))
	await t._wait(0.1)
	voices._who = "hale"
	media.fill()
	await t._wait(0.1)
	await t.shot("69-voices-out")
	await t.push(say("lines.copy"))
	ok("the text of one person goes out", DisplayServer.get_name() == "headless" or DisplayServer.clipboard_get() == "[long pause]".join([texts[0] + "\n\n", "\n\n" + texts[2] + "\n\n", "\n\n" + texts[4]]))
	var before: int = w.files.media().size()
	# What comes back is called after the hour and the voice.
	var paths := []
	for i in [4, 0, 2]:
		paths.append(pc.path_join("ElevenLabs_2026-12-27T18_4%d_00_George_pre_sp100_s50_sb75.wav" % i))
		FileAccess.open(paths[-1], FileAccess.WRITE).store_buffer(_many_spoken([long[i]]))
	# As a folder, and one of them once more while they are looked through.
	w.get_window().files_dropped.emit(PackedStringArray([pc]))
	w.get_window().files_dropped.emit(PackedStringArray([paths[1]]))
	await _looked_at(voices)
	ok("nothing is changed before the maker has seen it", w._sheet != null and voices.lines().all(func(l: Dictionary) -> bool: return l.voice == null) and w.files.media().size() == before)
	await t.shot("69-which-clip")
	ok("the voice is his", voices.clips_in.clips.by_voice == {"George": "hale"})
	await t.push(say("lines.in.take", {"count": 3}))
	await t._wait(0.2)
	var have: Array = voices.lines().map(func(l: Dictionary) -> Variant: return l.voice)
	ok("three clips are on their lines: %s" % [have], have == ["media/road_1_the_road_is_watched.qoa", null, "media/road_3_how_many_do_you.qoa", null, "media/road_5_then_we_wait_for.qoa", null])
	ok("each is the right one", range(3).all(func(i: int) -> bool: return absf(w.files.pack_reader().whole_seconds(str(have[i * 2])) - long[i * 2] - 0.6) < 0.2))
	ok("and evened out", not w.files.clip(have[0]).is_empty())
	ok("and whose voice it was is known the next time", voices.noted().names == {"hale": "George"})
	edits.undo()
	ok("all of it is one step back", voices.lines().all(func(l: Dictionary) -> bool: return l.voice == null) and voices.noted().names == {})
	# Several downloads at once come as a .zip.
	var packer := ZIPPacker.new()
	packer.open(t.at.path_join("clips.zip"))
	for path in paths:
		packer.start_file("clips/" + path.get_file())
		packer.write_file(FileAccess.get_file_as_bytes(path))
		packer.close_file()
	packer.close()
	w.get_window().files_dropped.emit(PackedStringArray([t.at.path_join("clips.zip")]))
	await _looked_at(voices)
	ok("a .zip with them opens the same page", w._sheet != null and voices.clips_in.clips.by_voice == {"George": "hale"} and t.button(say("lines.in.take", {"count": 3})) != null)
	voices.clips_in._close()
	await t._wait(0.1)
	edits.redo()
	var tools: RefCounted = w.link.tools
	var told: String = (await tools.use("read", {"ids": ["voices"]})).text
	ok("an assistant can read which lines still need a clip", told.contains("road_2_copy") and told.contains("\"clip\":\"missing\"") and told.contains("\"clip\":\"there\""))
	# A line that changes afterwards.
	mission.put_in("talks.road", "lines.0.say", "The road is watched! Keep your heads down...")
	media.fill()
	ok("other signs change nothing that can be heard", voices._lines.state(voices.lines()[0], voices.noted().said) == "there")
	mission.put_in("talks.road", "lines.0.say", "The bridge is watched. Keep your heads down.")
	ok("the next person is chosen by itself", voices._who == "orlov")
	voices._who = ""
	media.fill()
	await t._wait(0.1)
	ok("a changed line is named, with what its clip says", _texts(sheet).contains("“The road is watched. Keep your heads down.”"))
	voices._out = false
	voices._who = ""
	media.fill()
	await t._wait(0.1)
	await t.shot("69-changed")
	await t.push(say("lines.still_fits"))
	ok("or the maker says that it still fits", voices._lines.state(voices.lines()[0], voices.noted().said) == "there")
	# Somebody else says it now, so its clip has the wrong voice.
	var state_now := func() -> String: return voices._lines.state(voices.lines()[0], voices.noted().said)
	var first: Dictionary = voices.lines()[0]
	var from: String = first.who
	edits.put_in("talks." + first.part[1], "lines.%d.who" % first.at, "orlov")
	media.fill()
	await t._wait(0.1)
	ok("a line that somebody else says now counts as changed", state_now.call() == "changed" and voices.lines()[0].was == from and _texts(sheet).contains(say("clips_out.other_person", {"name": voices.who_says({"who": from})})))
	await t.push(say("lines.still_fits"))
	ok("that can be fine, too", state_now.call() == "there" and voices.noted().who[first.voice] == "orlov")
	edits.rename("people.orlov", "orloff")
	ok("another name for a person changes nothing", state_now.call() == "there" and voices.noted().who[first.voice] == "orloff")
	edits.undo()
	edits.undo()
	edits.undo()
	ok("back again", state_now.call() == "there" and voices.lines()[0].who == from)
	# One long recording with all that is missing.
	# As an .aiff, which stands for all kinds that are unpacked first.
	var one: String = pc.path_join("orlov all.aiff")
	var plain: PackedByteArray = _many_spoken([long[1], long[3], long[5]]).slice(44)
	plain.bswap16()
	var numbers := PackedByteArray()
	numbers.resize(4)
	numbers.encode_u32(0, plain.size() / 2)
	numbers.reverse()
	var head := "FORM0000AIFFCOMM".to_ascii_buffer() + PackedByteArray([0, 0, 0, 18, 0, 1]) + numbers + PackedByteArray([0, 16, 0x40, 0x0d, 0xac, 0x44, 0, 0, 0, 0, 0, 0]) + "SSND".to_ascii_buffer()
	numbers.encode_u32(0, plain.size() + 8)
	numbers.reverse()
	FileAccess.open(one, FileAccess.WRITE).store_buffer(head + numbers + PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]) + plain)
	voices._out = true
	w.get_window().files_dropped.emit(PackedStringArray([one]))
	await _looked_at(voices)
	ok("it is seen that it holds many lines", w._sheet != null and voices.clips_in.clips.together and voices.clips_in._good_rows().size() == 3)
	await t.shot("69-one-long-one")
	await t.push(say("lines.in.take", {"count": 3}))
	await t._wait(0.2)
	ok("and each line has its part", voices.lines().all(func(l: Dictionary) -> bool: return l.voice is String) and absf(w.files.media().filter(func(f: Dictionary) -> bool: return f.file.contains("road_4"))[0].seconds - long[3]) < 0.4)
	ok("the checker finds nothing wrong with it", not w.files.check_all(edits.scenario).found.any(func(f: Dictionary) -> bool: return f.level == "error" and (f.text.contains("file") or str(f.get("at", "")).contains("desk"))))
	# In large letters, without a mouse, and with one file that is none.
	for l in ["talks.road"]:
		for i in 6:
			mission.put_in(l, "lines.%d.say" % i, "Now they say something else, and it is the line number %d." % i)
	FileAccess.open(pc.path_join("broken.mp3"), FileAccess.WRITE).store_string("This was never a sound.")
	w.look.larger = 1.5
	w._fit_window()
	media.fill()
	w.get_window().files_dropped.emit(PackedStringArray(paths + [pc.path_join("broken.mp3")]))
	await _looked_at(voices)
	await t.shot("69-large-letters")
	ok("a file that is no sound is named", w._sheet != null and _texts(w._sheet).contains("broken.mp3"))
	var room: Rect2 = Rect2(Vector2.ZERO, w._root.size)
	ok("in large letters everything is inside", w._sheet.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not voices.clips_in._rows.is_ancestor_of(b)).all(func(b: Button) -> bool: return room.encloses(b.get_global_rect())))
	var go := false
	for i in 60:
		await t.key(KEY_TAB)
		var at: Control = w.get_viewport().gui_get_focus_owner()
		if at is Button and at.text == say("lines.in.take", {"count": voices.clips_in._good_rows().size()}):
			go = true
			break
	ok("the button is reached without a mouse", go)
	var said_before: Dictionary = voices.noted().said
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("and pressed", w._sheet == null and voices.noted().said != said_before)
	w._give_sharpness_back()
	w.look.larger = 1.0
	w._fit_window()
	media.fill()
	# Two songs are no voices: not on the tab for music, and elsewhere if the maker says so.
	var songs := []
	for n in ["track one.wav", "track two.wav", "track three.wav", "track four.wav"]:
		songs.append(pc.path_join(n))
		FileAccess.open(songs[-1], FileAccess.WRITE).store_buffer(_many_spoken([1.0 + songs.size() * 0.1]))
	media.show_tab("music")
	await t._wait(0.1)
	w.get_window().files_dropped.emit(PackedStringArray(songs.slice(0, 2)))
	await _files_are_in()
	ok("on the tab for music sounds just come in", w._sheet == null and w.files.media().any(func(f: Dictionary) -> bool: return f.file == "media/track_two.qoa"))
	media.show_tab("voices")
	await t._wait(0.1)
	mission.put_in("talks.road", "lines.0.say", "This has changed once more.")
	w.get_window().files_dropped.emit(PackedStringArray(songs.slice(2)))
	await _looked_at(voices)
	ok("beside the lines it is asked", w._sheet != null)
	await t.push(say("lines.in.no_voices"))
	await t._wait(0.3)
	ok("and the maker can say that these are no voices", w._sheet == null and w.files.media().any(func(f: Dictionary) -> bool: return f.file == "media/track_four.qoa") and voices.lines()[0].voice != "media/track_three.qoa")
	# Whoever talks in noises needs no clip.
	edits.set_part(["people", "orlov", "talking"], "noises")
	media.fill()
	await t._wait(0.1)
	await t.shot("69-noises")
	ok("whoever talks in noises needs no clip", _texts(sheet).contains(say("lines.is_noises")) and voices.lines().filter(func(l: Dictionary) -> bool: return voices._lines.state(l, voices.noted().said) == "quiet").size() == 3)
	edits.undo()
	# Somebody else's sound isn't taken for a voice.
	voices._out = false
	FileAccess.open(pc.path_join("evening.wav"), FileAccess.WRITE).store_buffer(_many_spoken([2.0]))
	w.get_window().files_dropped.emit(PackedStringArray([pc.path_join("evening.wav")]))
	await _files_are_in()
	ok("one sound with a name of its own just comes in", w._sheet == null and w.files.media().any(func(f: Dictionary) -> bool: return f.file == "media/evening.qoa"))
	# A clip chosen by hand says what the line says now, wherever it is chosen, and undo takes both back.
	var steps: Dictionary = edits.scenario.duplicate(true)
	sheet.talking._choose_for(Rect2(100, 100, 30, 30), mission.entry("talks.road").lines[1], func(fields: Dictionary) -> void: mission.put_in("talks.road", "lines.1", sheet.talking.changed(mission.entry("talks.road").lines[1], fields)))
	await t._wait(0.1)
	w.blank._done.call("media/evening.qoa")
	w.blank.close()
	await t._wait(0.1)
	ok("a clip chosen by hand is noted with what it says", voices.lines()[1].voice == "media/evening.qoa" and voices.noted().said.get("media/evening.qoa") == voices.lines()[1].text)
	edits.undo()
	ok("in one step", edits.scenario == steps)
	voices._change(voices.lines()[1], {"talking": "text"})
	ok("and here a line can be only read, too", voices._lines.state(voices.lines()[1], voices.noted().said) == "quiet")
	edits.undo()
	# What nobody uses any more can go in one step.
	media.show_tab("files")
	await t._wait(0.1)
	var used: Dictionary = media.used_files()
	var idle: int = w.files.media().filter(func(f: Dictionary) -> bool: return f.sound and not used.has(f.file)).size()
	await t.shot("69-unused")
	await t.push(say("clip.unused"))
	await t.push(say("clip.remove_unused", {"count": idle}))
	ok("before old recordings go, it is asked", w._sheet != null and idle > 1)
	await t.click(w._sheet.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == say("menu.remove"))[0].get_global_rect().get_center())
	await t._wait(0.1)
	var left: Array = w.files.media().map(func(f: Dictionary) -> String: return f.file)
	voices._out = false
	voices._who = ""
	ok("they go, and those in use stay: %s of %s" % [left, used.keys()], left.all(func(f: String) -> bool: return used.has(f) or f.ends_with(".png")) and voices.lines().all(func(l: Dictionary) -> bool: return l.voice == null or l.voice in left))


# From a mission with 40 lines to the voiced one, by somebody who has never done it: in large letters and without a mouse. Then ten
# lines change.
func _voices_by_keys() -> void:
	await _in_the_mission()
	var pc: String = t.at.path_join("strange/by_keys")
	DirAccess.make_dir_recursive_absolute(pc)
	edits.set_part(["people"], {"hale": {"name": "Capt. Hale", "side": "west"}, "orlov": {"name": "Orlov", "side": "west"}, "vega": {"name": "Vega", "side": "west"}})
	var words := "the men wait behind the barn until night comes over the river and nobody sees them go home with six trucks".split(" ")
	var talks := {}
	for k in 8:
		talks["talk_%d" % k] = {"lines": range(5).map(func(i: int) -> Dictionary: return {"who": ["hale", "orlov", "hale", "vega", "orlov"][i], "say": " ".join(words.slice(k + i, k + i + 3 + (k * 7 + i * 5) % 10)) + "."})}
	edits.set_part(["talks"], talks)
	edits.set_part(["briefing"], [])
	edits.set_part(["endings"], {})
	await layer("music")
	var media: Control = sheet.media
	var voices: RefCounted = media.tab("voices")
	voices._out = false
	voices._who = ""
	if not w.files.is_mine():
		await t.key(KEY_S, true)
		await t._wait(0.3)
	w.look.larger = 1.5
	w._fit_window()
	media.fill()
	await t._wait(0.1)
	ok("the keys lead to the lines", await _tab_to(say("media.tab.voices")))
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("and to what copies them", media.open_tab == "voices" and await _tab_to(say("lines.program")))
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("the first who speaks is chosen, not everybody", voices._who == "hale")
	await t.shot("69-by-keys")
	var presses := []
	for who in ["hale", "orlov", "vega"]:
		ok("%s is next" % who, voices._who == who)
		_presses = 0
		ok("their text can be copied", await _tab_to(say("lines.copy")))
		await t.key(KEY_ENTER)
		await t._wait(0.1)
		ok("the keys stay where they were", str(w.get_viewport().gui_get_focus_owner().text if w.get_viewport().gui_get_focus_owner() is Button else "").contains(say("lines.copy")))
		ok("the way back in is within reach", await _tab_to(say("media.add")))
		await _bring(voices, pc.path_join(who + ".wav"), voices.lines().filter(func(l: Dictionary) -> bool: return l.who == who))
		ok("the last button is reached", await _tab_to(say("lines.in.take", {"count": 16 if who != "vega" else 8})))
		await t.key(KEY_ENTER)
		await t._wait(0.3)
		await _files_are_in()
		presses.append(_presses)
	print("        presses of Tab for each of three people: ", presses)
	ok("all 40 lines have their clip", voices.lines().all(func(l: Dictionary) -> bool: return l.voice is String))
	await t.shot("69-by-keys-done")
	# Ten lines change afterwards.
	for i in 10:
		mission.put_in("talks.talk_%d" % (i % 8), "lines.%d.say" % (i % 3), "Now it is something else, and it says number %d." % i)
	voices._out = false
	voices._who = ""
	media.fill()
	await t._wait(0.1)
	await _tab_to(say("lines.program"))
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	var rounds := 0
	while voices.next_to_speak() != "" and rounds < 4:
		rounds += 1
		var who: String = voices._who
		var said: Dictionary = voices.noted().said
		var some: Array = voices.lines().filter(func(l: Dictionary) -> bool: return l.who == who and voices._lines.waits(voices._lines.state(l, said)))
		await _tab_to(say("lines.copy"))
		await t.key(KEY_ENTER)
		await _bring(voices, pc.path_join("again %d.wav" % rounds), some)
		ok("only the changed ones of %s are asked for" % who, w._sheet != null and voices.clips_in._good_rows().size() == some.size())
		await _tab_to(say("lines.in.take", {"count": some.size()}))
		await t.key(KEY_ENTER)
		await t._wait(0.3)
		await _files_are_in()
	ok("ten changed lines are spoken anew, in %d rounds" % rounds, voices.next_to_speak() == "" and rounds == 2)
	w._give_sharpness_back()
	w.look.larger = 1.0
	w._fit_window()
	# One of them didn't come out well.
	voices._out = false
	voices._who = ""
	media.fill()
	await t._wait(0.1)
	var was: Dictionary = voices.lines()[0]
	await t.push(say("lines.another_take"))
	ok("a line can wait for another take", voices._lines.state(voices.lines()[0], voices.noted().said) == "again")
	await t.shot("69-another-take")
	await t.push(say("lines.program"))
	await t._wait(0.1)
	await t.push(say("lines.copy"))
	await _bring(voices, pc.path_join("better.wav"), [was])
	ok("only that one is asked for", w._sheet != null and voices.clips_in.clips.rows.map(func(r: Dictionary) -> String: return r.line.called) == [was.called])
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await _files_are_in()
	voices._out = false
	voices._who = ""
	ok("one sound with a name of its own is no voice again", not voices.takes([pc.path_join("better.wav")]))
	ok("it has the new clip, and waits no more", voices.lines()[0].voice != was.voice and voices._lines.state(voices.lines()[0], voices.noted().said) == "there")


var _presses := 0

# With Tab to the button with these words, as somebody without a mouse would.
func _tab_to(text: String) -> bool:
	for i in 80:
		var at: Control = w.get_viewport().gui_get_focus_owner()
		if at is Button and at.text.trim_prefix("✓").strip_edges() == text:
			return true
		await t.key(KEY_TAB)
		_presses += 1
	return false


# A recording of these lines, each as long as it takes to say.
func _bring(voices: RefCounted, path: String, some: Array) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_buffer(_many_spoken(some.map(func(l: Dictionary) -> float: return voices._lines.seconds_for(l.text))))
	w.get_window().files_dropped.emit(PackedStringArray([path]))
	await _looked_at(voices)


func _looked_at(voices: RefCounted) -> void:
	await t._wait(0.1)
	while voices.clips_in._looks:
		await t._wait(0.05)
	await t._wait(0.2)


# A .wav that is loud for so many seconds each time, with pauses in between.
func _many_spoken(seconds: Array) -> PackedByteArray:
	const RATE := 22050
	var samples := PackedByteArray()
	samples.resize(int(RATE * 0.3) * 2)
	for s in seconds:
		var at := samples.size()
		samples.resize(at + (int(s * RATE) + int(RATE * 0.9 if s != seconds[-1] else RATE * 0.3)) * 2)
		for i in int(s * RATE):
			samples.encode_s16(at + i * 2, int(sin(i * 0.06) * 9000.0))
	return w.scripts["format/media.gd"].wav_file(samples, RATE, 1)


func _texts(of: Node) -> String:
	return " ".join(of.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


func _unit_types() -> void:
	await _in_the_mission()
	await layer("unit_types")
	await t.push(say("new.unit_types"))
	await _take("Scouts")
	await _answer_with("Night scouts")
	var id: String = desk.chosen[0]
	ok("a unit type asks only from which unit", mission.entry(id) == {"from": "recon", "name": "Night scouts"})
	var health: Control = _named("health")
	var number: LineEdit = health.find_children("*", "LineEdit", true, false)[0]
	await t.click(number.get_global_rect().get_center())
	await _answer_with("150")
	ok("a number is changed", mission.entry(id).get("health") == 150)
	sheet.now()._scroll.ensure_control_visible(_named("grenades"))
	await t._wait(0.1)
	number = _named("grenades").find_children("*", "LineEdit", true, false)[0]
	await t.click(number.get_global_rect().get_center())
	await _answer_with("99")
	ok("not beyond its limits", mission.entry(id).get("grenades") == 12)
	for role in ["Marksman", "Medic"]:
		await t.push(say("unit.add_man"))
		await _take(role)
	ok("men are named one by one", mission.entry(id).get("men") == ["marksman", "medic"])
	await t._wait(0.5)
	ok("nothing is wrong with it", not w.found.any(func(f: Dictionary) -> bool: return str(f.where).begins_with("unit_types")))
	await t.shot("62-unit-type")
	sheet.now().only_different = true
	sheet.fill()
	await t._wait(0.1)
	ok("only what differs can be shown", _named("speed") == null and _named("health") != null)
	await t.push(say("unit.back"))
	ok("the arrow takes a line back", sheet.now().changed(mission.entry(id)).size() == 2)
	sheet.now().only_different = false
	await t.push(say("unit.place"))
	await t._wait(0.1)
	ok("and it can be put on the map", desk.tool == {"layer": "groups", "kind": mission.name_of(id)} and not sheet.visible)
	await look(0, 0, 1.6)
	await t.click(on(0, 60))
	await escape(2)
	var group: String = mission.ids("groups").back()
	ok("as a group", mission.entry(group).units == [mission.name_of(id)] and mission.title(group) == "Night scouts")
	desk.choose([])
	await layer("unit_types")
	await t.shot("63-unit-types")
	edits.set_part(["unit_types", "tough"], {"from": mission.name_of(id), "name": "Tough"})
	desk.choose(["people.riker"])
	await t._wait(0.1)
	mission.change("people.riker", {"class": "tough"})
	await t._wait(0.5)
	ok("a person can be of such a type", t.button("Tough") != null and not w.found.any(func(f: Dictionary) -> bool: return f.level == "error" and str(f.where).begins_with("people")))


## Extras for players: by an ending, by a goal and by a trigger, and what happens when something of that is deleted.
func _achievements() -> void:
	await _in_the_mission()
	await escape(3)
	edits.set_part(["achievements"], null)
	await layer("achievements")
	ok("an empty row says what achievements are", shows(say("achievements.none")))
	await t.push(say("new.achievements"))
	await _answer_with("Everybody comes home")
	var id: String = desk.chosen[0]
	ok("a new one comes with winning", mission.entry(id) == {"title": "Everybody comes home", "ending": "won"} and mission.title(id) == "Everybody comes home")
	mission.change(id, {"about": "Win without losing a man.", "lost_at_most": 0, "within": "20:00", "level": "hard"})
	await t._wait(0.5)
	ok("the row says how it is earned: %s" % sheet.now()._earned_words(id), sheet.now()._earned_words(id).contains("20:00") and sheet.now()._earned_words(id).contains(say("achievement.lost_none")))
	ok("nothing is wrong with it %s" % [_wrong_with("achievements")], _wrong_with("achievements").is_empty())
	await t.shot("63-achievements")
	var goal: String = mission.name_of(mission.add("goals", {"do": "survive", "for": "5:00", "text": "Hold out"}, "hold out"))
	mission.change(id, {"goal": goal, "ending": null})
	await t._wait(0.1)
	await t.push(say("achievement.leads"))
	await _take("Hold out")
	await t._wait(0.2)
	var gives := func(one: String) -> bool: return JSON.stringify(mission.entry(one).get("do")).contains(JSON.stringify({"award": mission.name_of(id)}))
	ok("the button makes a trigger that awards it", mission.ids("triggers").any(gives))
	await escape(3)
	w._close_picker()
	await layer("achievements")
	desk.choose([])

	var well: String = mission.add("achievements", {"title": "The old well", "about": "Find the well.", "secret": true}, "old well")
	await t._wait(0.6)
	var asks := func() -> bool: return w.found.any(func(f: Dictionary) -> bool: return str(f.get("id", "")) == well)
	ok("one that nothing gives is named", asks.call())
	var by: String = mission.add("events", {"name": "At the well", "when": {"after": "1:00"}, "do": [{"award": mission.name_of(well)}]}, "at the well")
	await t._wait(0.6)
	ok("a trigger gives it, and nothing is left to say", not asks.call() and sheet.now()._earned_words(well).contains("At the well"))
	desk.choose([well])
	await t._wait(0.2)
	ok("its panel shows that trigger, and says that only a trigger gives it", shows(say("achievement.only_trigger")))
	await t.shot("63-achievement-by-trigger")
	ok("lists offer both", mission.options("achievement").size() == 2)

	var text: String = w.carry.text_of([by])
	ok("a copied trigger takes its achievement along", text.contains("The old well"))
	var with_goal: Dictionary = w.scripts.with_it.new().plan(edits.scenario, ["goals." + goal], edits.mentions, desk.map_data)
	ok("what needs a deleted goal goes with it", id in with_goal.gone and not well in with_goal.gone)
	desk.choose([])
	for one in mission.ids("triggers").filter(gives) + [by]:
		edits.set_part([one.get_slice(".", 0), mission.name_of(one)], null)
	edits.set_part(["achievements"], null)
	await t._wait(0.2)


## A command that is handed on, and orders given with the right mouse button.
func _posts_and_orders() -> void:
	await _in_the_mission()
	await layer("posts")
	desk.side = "east"
	await _push_question(say("new.posts"))
	await _answer_with("East command")
	var id: String = desk.chosen[0]
	for person in ["Commander Riker", "Dorn"]:
		await t.push(say("post.add"))
		await _take(person)
	ok("two people hold a post, one after the other", mission.entry(id).held_by == ["riker", "dorn"] and mission.entry("people.dorn").get("soldier") == true)
	await t._wait(0.6)
	ok("nothing is wrong with the post", not w.found.any(func(f: Dictionary) -> bool: return f.level == "error" and str(f.where).begins_with("posts")))
	await t.shot("64-post")
	ok("triggers can ask for it", mission.options("post").size() == 1)

	await layer("groups")
	await look(0, 0, 1.6)
	desk.choose(["groups.lookout"])
	await t.click(on(-20, 10), MOUSE_BUTTON_RIGHT)
	await t._wait(0.05)
	ok("a right click on an area keeps the group chosen", desk.chosen == ["groups.lookout"] and w._menu != null)
	await t.shot("65-first-order")
	await t.push(say("menu.hold_first"))
	ok("and gives its first order", mission.entry("groups.lookout").get("order") == {"do": "hold", "place": "bridge"})
	desk.choose(["groups.lookout", "groups.patrol"])
	await t.click(on(-105, 15), MOUSE_BUTTON_RIGHT)
	await t._wait(0.05)
	await t.push(say("menu.walk_route"))
	ok("a route is walked, by several groups at once", mission.entry("groups.patrol").order == {"do": "move", "along": "road"} and mission.entry("groups.lookout").order == {"do": "move", "along": "road"})
	var places: int = mission.all_of("places").size()
	await t.click(on(0, -120), MOUSE_BUTTON_RIGHT)
	await t._wait(0.05)
	await t.push(say("menu.go_first"))
	var order: Dictionary = mission.entry("groups.patrol").order
	ok("on empty ground a new area is made for it", mission.all_of("places").size() == places + 1 and order.do == "move" and mission.entry("places." + order.place) != null)
	edits.undo()
	ok("in one step for undo", mission.all_of("places").size() == places and mission.entry("groups.patrol").order.has("along"))
	mission.change("groups.patrol", {"owner": "ai", "order": null})
	mission.first_order(["groups.patrol"], "move", {"place": "bridge"})
	ok("a group of the game's AI changes over to the triggers", mission.leader(mission.entry("groups.patrol")) == "story")
	desk.choose(["groups.first_platoon"])
	await t.click(on(-20, 10), MOUSE_BUTTON_RIGHT)
	await t._wait(0.05)
	await t.push(say("menu.bring_here"))
	var goal: Dictionary = mission.entry(mission.ids("goals")[-1])
	ok("whom a player leads can be brought there, as a goal", goal.do == "reach" and goal.group == "first_platoon" and goal.place == "bridge" and not mission.entry("groups.first_platoon").has("order"))
	edits.undo()
	desk.choose(["groups.first_platoon"])
	await t.click(on(-20, 10), MOUSE_BUTTON_RIGHT)
	await t._wait(0.05)
	await t.push(say("menu.go_alone"))
	ok("or goes there without the player", mission.leader(mission.entry("groups.first_platoon")) == "story" and mission.entry("groups.first_platoon").order == {"do": "move", "place": "bridge"})
	edits.undo()
	ok("which is one step for undo", mission.leader(mission.entry("groups.first_platoon")) == "player" and not mission.entry("groups.first_platoon").has("order"))
	await escape(2)


## From what is chosen on the map to a goal, a trigger and a way of several places, without leaving the map.
## Fetching somebody and bringing them home by truck: all of it from the map.
func _rescue() -> void:
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Rescue", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}},
		"seats": {"first": {"side": "west", "name": "First"}}, "map": edits.scenario.map.duplicate(true), "places": {"home": {"at": [-200, 0], "radius": 30, "name": "Home"}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-100, 0], "name": "Squad"},
			"truck": {"units": ["truck"], "side": "west", "seat": "first", "at": [-60, 0], "name": "Truck"},
			"captives": {"units": ["rifles:4"], "side": "west", "owner": "story", "at": [100, 0], "name": "Captives"},
			"guards": {"units": ["rifles"], "side": "east", "at": [100, 60], "name": "Guards"}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	await layer("groups")
	await look(0, 0, 1.6)
	desk.choose(["groups.squad"])
	await t.click(on(-60, 0), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	ok("a right click on something else turns and deletes nothing that was chosen before", not w._menu.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text in [say("menu.remove"), say("menu.duplicate"), say("menu.turn")]) and
		t.button(say("menu.choose", {"what": "Truck"})) != null)
	await t.push(say("menu.start_in", {"what": "Truck"}))
	ok("a player's group can start in a vehicle", mission.entry("groups.squad").get("rides") == "truck" and not mission.entry("groups.squad").has("at"))
	await t.key(KEY_Z, true)
	ok("and that is one step back", not mission.entry("groups.squad").has("rides") and _same(mission.entry("groups.squad").at, [-100, 0]))
	desk.choose(["groups.squad"])
	await t.click(on(100, 60), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	ok("never in an enemy's, or in no vehicle", t.button(say("menu.start_in", {"what": "Guards"})) == null)
	await t.push(say("menu.choose", {"what": "Guards"}))
	ok("what is under the pointer can be chosen there", desk.chosen == ["groups.guards"])

	await t.click(on(100, 0))
	await t.click(on(100, 0), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	await t.shot("68-group-menu")
	await t.push(say("group.goal"))
	await _take("Home")
	await t._wait(0.1)
	ok("bringing them somewhere is one goal", mission.entry(mission.ids("goals")[-1]) == {"do": "reach", "group": "captives", "place": "home", "share": "all", "text": say("goal.as.bring", {"who": "Captives", "what": "Home"})})
	desk.choose(["groups.captives"])
	await t.key(KEY_T)
	await _take(say("when.group_near"))
	await t._wait(0.1)
	await _take(say("then.to_player", {"who": "Captives"}))
	await t._wait(0.2)
	await _take("Squad")
	await t._wait(0.2)
	var made: Dictionary = mission.entry(desk.chosen[0])
	var near: Dictionary = mission.entry("places." + made.when.enters)
	ok("somebody comes near, and they join: %s, %s" % [made, near], made.when.who == "squad" and near.around == "captives" and near.radius == 30 and
		made.do == [{"owner": "captives", "to": "player", "seat": "first"}])
	await t.shot("69-comes-near")
	ok("nothing is wrong with it", w.files.to_play(edits.scenario).wrong.is_empty())
	await escape(3)
	await layer("groups")
	desk.choose(["groups.captives"])
	var areas: int = mission.ids("areas").size()
	await t.key(KEY_T)
	await _take(say("when.side_near", {"side": mission.title("sides.east")}))
	await t._wait(0.1)
	await _take("order a group")
	await t._wait(0.2)
	ok("a second trigger uses the same area, and the open order is asked for at once", mission.ids("areas").size() == areas and w.blank.is_open())
	await escape(4)


## A finished mission, and its maker wants it otherwise.
## Where somebody stopped who built their first mission with only the guide (December 2026).
func _newcomer() -> void:
	print("--- where a newcomer stopped")
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Newcomer", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}},
		"seats": {"first": {"side": "west", "name": "First"}}, "map": edits.scenario.map.duplicate(true), "places": {"mill": {"at": [100, 0], "radius": 40, "name": "Mill"}},
		"people": {"tomas": {"name": "Tomas", "soldier": true}}, "values": {"mill_warned": {"type": "switch", "start": false}}, "goals": {"take": {"do": "take", "place": "mill", "text": "Take the mill"}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-100, 0], "name": "Squad"},
			"farm": {"units": ["rifles:2"], "side": "west", "owner": "story", "at": [0, 60], "name": "Tomas's men", "people": ["tomas"]},
			"guards": {"units": ["rifles"], "side": "east", "at": [100, 0], "name": "Guards"}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	await look(0, 0, 1.6)
	var told := func(text: String) -> bool: return w.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.is_visible_in_tree() and l.text == text)
	await layer("groups")
	desk.choose(["groups.guards"])
	await t._wait(0.2)
	ok("it says what the game's AI does without an order", told.call(say("does.ai_free")))
	mission.change("groups.guards", {"order": {"do": "hold", "place": "mill"}})
	await t._wait(0.2)
	await t.shot("90-who-leads")
	ok("and that it doesn't keep to one", told.call(say("does.ai_aim")))
	w.check()
	await t._wait(0.6)
	var holds: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("raw", "")).contains("may leave again"))
	var ways: Array = w.mend.ways(holds[0]) if holds.size() == 1 else []
	ok("holding is a problem with a button", ways.size() == 1 and ways[0][0] == say("mend.triggers_lead", {"who": "Guards"}))
	if ways.size() == 1:
		ways[0][1].call()
	await t._wait(0.2)
	ok("after it they do what the order says", mission.leader(mission.entry("groups.guards")) == "story" and told.call(say("does.defend")))

	await layer("areas")
	desk.choose(["places.mill"])
	await t.click(on(-60, -80), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	ok("a right click on empty ground offers what can stand there, also while something else is chosen", w._menu != null and t.button(say("here.area")) != null and not w._menu.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == say("menu.remove")))
	await escape(2)

	await layer("people")
	desk.choose(["people.tomas"])
	await t.key(KEY_T)
	await _take(say("when.others_near", {"side": mission.title("sides.west")}))
	await t._wait(0.1)
	await _take(say("then.talk"))
	await t._wait(0.2)
	var near: Dictionary = mission.entry("places." + mission.entry(mission.ids("triggers")[-1]).when.enters)
	ok("others of his own side come near, and the area is called after him: %s" % near, near.around == "tomas" and near.name == say("when.near_area", {"who": "Tomas"}))
	await escape(4)
	w._close_over()

	var rows: Array = w._mission_sheet.all_words("conditions") + w.quick.conditions_by_name()
	ok("a condition is found by the name of a switch", rows.any(func(one: Array) -> bool: return one[0] is Dictionary and one[0] == {"value": "mill_warned"} and one[1].contains("Mill warned")))
	await escape(3)
	edits.set_part(["events"], {})
	await t._wait(0.2)
	var before := Rect2(w.view.to_map(Vector2.ZERO), Vector2.ZERO).expand(w.view.to_map(w.view.size))
	w.dry_run()
	await t._wait(0.5)
	ok("the dry run opens", w.mode == "dry")
	var after := Rect2(w.view.to_map(Vector2.ZERO), Vector2.ZERO).expand(w.view.to_map(w.view.size))
	ok("its panels hide nothing that was to be seen: %s, %s" % [before, after], after.grow(2.0).encloses(before))
	w.leave_dry_run()
	await t._wait(0.3)
	var again := Rect2(w.view.to_map(Vector2.ZERO), Vector2.ZERO).expand(w.view.to_map(w.view.size))
	ok("and afterwards the map is as large as before: %s, %s" % [before, again], absf(again.size.y - before.size.y) < 3.0)

	# Somebody from the list of people gets a place on the map.
	await layer("people")
	w.new_entry("people")
	await t._wait(0.2)
	var pavel: String = desk.chosen[0]
	mission.change(pavel, {"name": "Pavel"})
	await t._wait(0.2)
	ok("a new person is on the player's side", mission.side_of(pavel) == "west")
	await t.shot("91-put-on-the-map")
	await t.push(say("person.put"))
	await t.click(on(-20, -90))
	await t._wait(0.2)
	var with: Dictionary = mission.entry(mission.group_with(mission.name_of(pavel))) if mission.group_with(mission.name_of(pavel)) != "" else {}
	ok("a click puts them there, alone and led by triggers: %s" % with, with.get("units") == ["rifles:1"] and with.get("owner") == "story" and not with.has("seat") and Vector2(with.at[0], with.at[1]).distance_to(Vector2(-20, -90)) < 2.0)

	# Who comes near, and how near.
	var talk: String = mission.add("talks", {"kind": "story", "lines": [{"who": mission.name_of(pavel), "say": "Hello."}], "then_ask": {"text": "Cross?", "within": "0:25", "choices": [{"say": "Yes", "otherwise": true}, {"say": "No"}]}}, "ferry")
	var area: String = mission.add("places", {"name": "Near Pavel", "around": mission.name_of(pavel), "radius": 30}, "near pavel")
	var met: String = mission.add("events", {"name": "Met", "when": {"enters": mission.name_of(area), "who": "west"}, "do": [{"talk": mission.name_of(talk)}]}, "met")
	desk.choose([met])
	await t._wait(0.2)
	w._mission_sheet._choose_step("when")
	await t._wait(0.2)
	await t.shot("92-how-near")
	ok("the condition says that they don't count themselves", told.call(say("step.others_only", {"who": "Pavel"})) and told.call(say("step.how_near")))
	await escape(3)

	# A goal's own words follow what it asks for.
	desk.choose(["goals.take"])
	await t._wait(0.2)
	var goal: Dictionary = mission.entry("goals.take")
	mission.change("goals.take", {"text": w.quick.text_for(goal)})
	w._details.mission_details._change_goal(mission.entry("goals.take"), {"do": "hold", "for": "2:00"})
	ok("they follow another task", mission.entry("goals.take").text == say("goal.as.hold", {"what": "Mill"}))
	mission.change("goals.take", {"text": "My words"})
	w._details.mission_details._change_goal(mission.entry("goals.take"), {"do": "take", "for": null})
	ok("but the maker's own stay", mission.entry("goals.take").text == "My words")
	await t._wait(0.6)

	# Another answer after everything was played by itself.
	mission.change("goals.take", {"do": "story", "place": null, "for": null})
	mission.change(met, {"do": [{"talk": mission.name_of(talk)}, {"wait": "0:05"}, {"finish": "take"}]})
	await t._wait(0.6)
	w.dry_run()
	await t._wait(0.3)
	w.dry.play_through()
	for i in 200:
		await t._wait(0.05)
		if w.dry._outcome != "":
			break
	ok("it was answered by itself: %s" % [w.found.map(func(f: Dictionary) -> String: return f.text)], w.dry.plan != null and w.dry.plan.get("answers") == {mission.name_of(talk): 1})
	await t.push(say("dry.ask_again"))
	for i in 100:
		await t._wait(0.05)
		if not w.dry._question.is_empty():
			break
	await t.shot("93-another-answer")
	ok("the question can be answered differently", w.dry._question.get("talk") == mission.name_of(talk) and t.button("No") != null)
	if t.button("No") != null:
		await t.push("No")
	ok("with the other answer", w.dry.plan.answers == {mission.name_of(talk): 2})
	w.leave_dry_run()

	# Won seconds after the answer: what it was to bring a little later never begins, and the run says so.
	mission.add("values", {"type": "switch", "start": false}, "hold it")
	mission.change(talk, {"then_ask": {"text": "Cross?", "within": "0:25", "choices": [{"say": "Yes", "set": {"hold_it": true}, "otherwise": true}, {"say": "No"}]}})
	mission.change(met, {"do": [{"finish": "take"}, {"talk": mission.name_of(talk)}]})
	mission.add("events", {"name": "Counterattack", "when": {"value": "hold_it"}, "stays_true": "0:05", "do": [{"card": "Here they come"}]}, "counterattack")
	await t._wait(0.6)
	w.dry_run()
	await t._wait(0.3)
	w.dry.play_through()
	for i in 200:
		await t._wait(0.05)
		if w.dry._outcome != "":
			break
	ok("won before the answer could do anything: %s" % w.dry._outcome, w.dry._outcome == say("dry.through_no_time", {"trigger": "Counterattack"}))
	w.leave_dry_run()
	await t._wait(0.3)


func _right_there() -> void:
	print("--- a right click on empty ground places things")
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Right there", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "map": edits.scenario.map.duplicate(true)}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	var town: Dictionary = edits.entry("country.towns.town_1") if edits.entry("country.towns.town_1") is Dictionary else desk.entry(desk.ids("country.towns")[0])
	var at: Vector2 = desk.map_data.point(town.at)
	await look(at.x, at.y, 2.0)
	await t.click(on(at.x + 200, at.y), MOUSE_BUTTON_RIGHT)
	await t.shot("40-right-there")
	await t.push(say("here.units", {"side": "East"}))
	await t.write("rifle")
	await t.key(KEY_ENTER)
	ok("soldiers stand where the click was, and are chosen", desk.chosen.size() == 1 and edits.entry(desk.chosen[0]).side == "east" and desk.map_data.point(edits.entry(desk.chosen[0]).at).distance_to(at + Vector2(200, 0)) < 2.0)
	ok("no tool stays in the hand, and the side is as before", desk.tool.layer == "" and desk.side == "west")
	await escape(2)
	await t.click(on(at.x + 200, at.y + 60), MOUSE_BUTTON_RIGHT)
	await t.push(say("here.again", {"what": desk.mission.unit_name("rifles"), "side": "East"}))
	ok("the same once more is one click", mission.ids("groups").size() == 2)
	await t.key(KEY_Z, true)
	ok("and one step back", mission.ids("groups").size() == 1)
	await escape(2)
	var foe: String = mission.ids("groups")[0]
	desk.choose([foe])
	await t._wait(0.1)
	await t.push(say("group.add_unit"))
	ok("two squads are called so: %s" % mission.title(foe), mission.title(foe) == "Enemy rifle squads")
	mission.set_units(foe, ["truck", "truck"])
	ok("the editor's own name goes along with the units", mission.title(foe) == "Enemy trucks" and mission.has_usual_name(foe))
	mission.to_side([foe], "west")
	ok("and with the side", mission.title(foe) == "Trucks")
	mission.set_units(foe, ["truck"])
	ok("one is one again", mission.title(foe) == "Truck")
	mission.call_it(foe, "The last truck")
	mission.set_units(mission.ids("groups")[0], ["truck", "truck"])
	ok("a name that the maker gave stays", mission.title(mission.ids("groups")[0]) == "The last truck")
	while mission.title(mission.ids("groups")[0]) != "Enemy rifle squad":
		edits.undo()
	await escape(2)
	await t.click(on(at.x, at.y), MOUSE_BUTTON_RIGHT)
	await t.push(say("here.goal"))
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var place: String = edits.scenario.places.keys()[0] if edits.scenario.get("places") is Dictionary and not edits.scenario.places.is_empty() else ""
	ok("a goal in a town: the area has the town's name", place != "" and mission.title("places." + place) == town.name and mission.ids("goals").size() == 1 and mission.entry(mission.ids("goals")[0]).place == place)
	await t.shot("40-goal-there")
	await escape(2)
	desk.add_area({"at": [at.x, at.y], "radius": 20})
	ok("the name isn't given twice", mission.ids("areas").filter(func(id: String) -> bool: return mission.title(id) == town.name).size() == 1)
	w.set_work("map")
	await t._wait(0.2)
	await t.click(on(at.x + 200, at.y), MOUSE_BUTTON_RIGHT)
	var works: int = edits.ids("works").size()
	await t.push(say("here.build"))
	await t.write("fire trench")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.click(on(at.x + 230, at.y + 10))
	await t.click(on(at.x + 230, at.y + 10), MOUSE_BUTTON_RIGHT)
	ok("a trench begins there and goes on with the mouse", edits.ids("works").size() == works + 1 and desk.points_of(edits.ids("works")[-1])[0].distance_to(at + Vector2(200, 0)) < 2.0)
	await escape(2)
	w.set_work("mission")

	# A building is something to make goals and triggers with, and pieces are found by their name.
	await t._wait(0.2)
	var spot := at + Vector2(200, 100)
	edits.add("buildings", {"at": [spot.x, spot.y], "size": [12, 9], "facing": 0, "kind": "farm", "floors": 1}, "lone_farm")
	await escape(2)
	desk.choose([])
	var kind: String = desk.kind_name("buildings", "farm")
	var areas: int = mission.ids("areas").size()
	await t.click(on(spot.x, spot.y), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	await t.shot("40-at-a-building")
	await t.push(say("here.goal_building", {"what": kind}))
	await t._wait(0.1)
	await t.write("destroy the buildings")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var made: Array = mission.ids("areas").filter(func(id: String) -> bool: return mission.title(id).begins_with(kind))
	ok("a goal with a building gets an area just around it", mission.ids("areas").size() == areas + 1 and made.size() == 1 and mission.entry(mission.ids("triggers")[-1]).get("when") == {"ruined": mission.name_of(made[0])})
	desk.choose([])
	await t.click(on(spot.x + 1, spot.y + 1), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	var offered: bool = await t.push(say("menu.when"))      # the click means the area now, which lies on top
	await t._wait(0.1)
	ok("the same area serves its triggers", offered and mission.ids("areas").size() == areas + 1 and w.blank.is_open())
	await escape(2)
	w.anything.open()
	await t._wait(0.1)
	await t.write("strongpoint")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("Ctrl+K puts a piece into the hand", desk.work == "map" and not w.hand.placing.is_empty())
	w._list_kind = "pieces"
	w._fill_list()
	await t._wait(0.2)
	var high: float = w._list.get_parent_control().size.y
	for group in ["group.upon", "group.land"]:
		await t.click(w._layers.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == say(group))[0].get_global_rect().get_center())
		await t._wait(0.2)
	await t.shot("40-folded")
	ok("a click on a heading makes room for the list, and the row at work stays %s" % [w._layer_rows.keys()], w._layer_rows.keys() == [desk.layer] and w._list.get_parent_control().size.y > high + 200)
	await t.click(w._layers.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == say("group.land"))[0].get_global_rect().get_center())
	await t._wait(0.2)
	ok("another one brings them back", w._layer_rows.has("country.hills"))
	w._folded_groups.clear()
	w._list_kind = "things"
	w._fill_list()
	for one in [["recon", "groups", "recon"], ["mountain", "country.hills", "hill"], ["bunker", "works", "dugout"]]:
		await escape(2)
		w.anything.open()
		await t._wait(0.1)
		await t.write(one[0])
		await t.key(KEY_ENTER)
		await t._wait(0.2)
		ok("%s is found under another name, %s" % [one[0], desk.tool], desk.tool.layer == one[1] and desk.tool.kind == one[2])
	await escape(2)
	w.set_work("mission")


## A question, what follows from each answer, and an ending of its own, without leaving the triggers.
func _written_labels(in_what: Control) -> Array:
	return in_what.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)


# From "New trigger" to a trigger that runs, only by typing what one would say.
func _by_typing() -> void:
	print("--- a trigger from nothing, only by typing")
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Typing", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": edits.scenario.map.duplicate(true),
		"groups": {"truck": {"units": ["truck"], "side": "west", "seat": "first", "at": [-100, 0], "name": "Truck"},
			"ambush": {"units": ["rifles"], "side": "east", "owner": "story", "at": [100, 0], "name": "Ambush"}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.2)
	w.new_entry("triggers")
	await t._wait(0.3)
	var id: String = desk.chosen[0]
	ok("a new trigger asks at once when it runs", w.blank.is_open() and mission.title(id) == say("new.trigger_name"))
	await t.write("enemy near ambush")
	await t.key(KEY_ENTER)
	await t._wait(0.4)
	ok("somebody comes near is there, too, with the area it needs", mission.entry(id).get("when", {}).get("who") == "west" and mission.entry("places.%s" % mission.entry(id).get("when", {}).get("enters")).get("around") == "ambush")
	ok("it is called after what it waits for", mission.title(id) == "West is in " + say("where_is", {"who": "Ambush"}))
	ok("and asks what it does next", w.blank.is_open())
	await t.write("attack")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.write("ambush")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.write("truck")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var step: Dictionary = mission.entry(id).do[0] if not mission.entry(id).do.is_empty() else {}
	ok("a group can be what is attacked, wherever it goes: %s" % [step], step.get("order") == "ambush" and step.get("do") == "attack" and mission.entry("places.%s" % step.get("place")).get("around") == "truck")
	await t.shot("41-typed")
	var before: int = mission.ids("areas").size()
	await t.key(KEY_Z, true)
	ok("one step back takes the area away with it", mission.ids("areas").size() == before - 1)
	await escape(2)
	mission.add("places", {"name": "Mill", "at": [60, 60], "radius": 30}, "mill")
	w.new_entry("triggers")
	await t._wait(0.3)
	id = desk.chosen[0]
	ok("what fits this mission stands first: %s" % [w.blank._shown.slice(0, 5).map(func(one: Array) -> String: return one[1])], w.blank._shown[0][3] == say("goal.of.likely") and w.blank._shown.slice(0, 6).any(func(one: Array) -> bool: return one[1].contains("Mill")))
	await escape(1)
	desk.choose([])
	w._wait_check = 0.0
	await t._wait(0.4)
	ok("a new trigger that is left untouched goes away again", mission.entry(id) == null)
	w.new_entry("triggers")
	await t._wait(0.3)
	id = desk.chosen[0]
	ok("a trigger that was just begun isn't called wrong", not w.found.any(func(f: Dictionary) -> bool: return str(f.get("id")) == id))
	await t.write("truck reaches mill")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("a group and an area by their names", mission.entry(id).get("when") == {"enters": "mill", "who": "truck"})
	await t.write("countdown")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var steps: Array = mission.entry(id).do
	ok("the first countdown brings its number and its place on the screen: %s" % [steps], steps.size() == 2 and steps[0] == {"countdown": "time_left", "for": "5:00"} and steps[1].get("show") == "time_left" and mission.entry("values.time_left").type == "number")
	await t.key(KEY_Z, true)
	ok("one step back takes all of it away", mission.entry(id).do.is_empty() and mission.entry("values.time_left") == null)


# Which triggers belong together, and how late each step comes.
func _what_leads_here() -> void:
	print("--- what leads to a trigger, and when its steps come")
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Leads", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": edits.scenario.map.duplicate(true), "people": {"holt": {"name": "Holt", "side": "west"}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-100, 0], "name": "Squad"}},
		"values": {"mercy": {"type": "switch", "start": false, "name": "Mercy"}},
		"talks": {"plea": {"kind": "story", "lines": [{"who": "holt", "say": "They want to go. What shall we do with them?"}],
			"then_ask": {"asked": "first", "text": "Do you let them go?", "choices": [{"say": "Yes", "set": {"mercy": true}}, {"say": "No"}]}}},
		"events": {"ask": {"name": "They ask", "when": {"after": "0:05"}, "do": [{"talk": "plea"}, {"wait": "0:30"}, {"say": "holt", "text": "Well?"}]},
			"go": {"name": "They go", "when": {"value": "mercy"}, "do": []}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.2)
	var words := func(all: Array) -> Array: return all.map(func(one: Dictionary) -> String: return one.id)
	ok("a question leads to whoever waits for its answer", words.call(w.leads.around("events.ask").after) == ["events.go"] and words.call(w.leads.around("events.go").before) == ["events.ask"])
	ok("nobody knows how long an answer takes, so no step after a question has a time", w.leads.times(mission.entry("events.ask").do) == [0.0, -1.0, -1.0])
	var long: float = w.leads.talk_seconds({"lines": [{"who": "holt", "say": "Listen."}]})
	ok("otherwise a talk and waiting count", w.leads.times([{"talk": "plain"}, {"wait": "0:30"}, {"set": "mercy", "to": true}]).slice(1) == [-1.0, -1.0] and long > 1.0 and w.leads.times([{"wait": "0:30"}, {"set": "mercy", "to": true}]) == [0.0, 30.0])
	desk.choose(["events.go"])
	await t._wait(0.2)
	await t.push("They ask")
	await t._wait(0.2)
	ok("and a click on it in the panel goes there", desk.chosen == ["events.ask"])
	await t.shot("41-leads")


# An order to a group that comes later: a step in front sends it, once, and one undo takes both back.
func _sent_before_ordered() -> void:
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Later", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": edits.scenario.map.duplicate(true), "places": {"mill": {"at": [0, 0], "radius": 60, "name": "Mill"}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-100, 0], "name": "Squad"},
			"guards": {"units": ["rifles"], "side": "east", "at": [100, 0], "name": "Guards", "waits": true}},
		"events": {"alarm": {"when": {"enters": "mill", "who": "squad"}, "do": [{"order": null, "do": "attack", "place": null}]}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	desk.choose(["events.alarm"])
	await t._wait(0.3)
	w._mission_sheet.next_blank("do.0")
	await t._wait(0.2)
	var names: Array = w.blank._shown.map(func(one: Array) -> String: return one[1])
	ok("groups that listen to triggers are offered before one that a player leads", names.find("Guards") == 0 and names.find("Squad") == 1)
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var steps: Array = mission.entry("events.alarm").do
	ok("whoever gets an order and comes later is sent in first", steps.size() == 2 and steps[0] == {"send": "guards"} and steps[1].order == "guards")
	ok("and it goes on with the next blank of the order", desk.spots == ["do.1"] and w.blank.is_open())
	await escape(1)
	var lead: String = w._say("mend.triggers_lead", {"who": "Guards"})
	await t.push(lead)
	await t._wait(0.2)
	ok("one click hands them to the triggers", mission.leader(mission.entry("groups.guards")) == "story")
	edits.undo()
	edits.undo()
	ok("one undo takes back order and sending", mission.entry("events.alarm").do == [{"order": null, "do": "attack", "place": null}])
	await escape(2)
	# "Lost, if they reach the mill" in two picks, and the ready-made one knows whose side it is about.
	await layer("groups")
	desk.choose(["groups.guards"])
	await t.key(KEY_T)
	await t.write("reaches mill")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("lost")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("a place can be chosen by name at once, and how the mission ends", _same(mission.entry(desk.chosen[0]).get("when"), {"enters": "mill", "who": "guards"}) and mission.entry(desk.chosen[0]).get("do") == [{"end": "lost"}])
	ok("a way to lose isn't a goal yet", not w.first_steps.is_done("goal"))
	await escape(3)
	for one in [["guards", "exit", "lost"], ["squad", "exit", "won"], ["guards", "all_gone", "won"], ["squad", "all_gone", "lost"]]:
		await layer("groups")
		desk.choose(["groups." + one[0]])
		w.ready_made.open(one[1])
		ok("%s, %s: %s" % one, w.ready_made.values.ending == one[2])
		await escape(1)


func _answers() -> void:
	print("--- a talk, a question and two answers beside the trigger")
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Answers", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": edits.scenario.map.duplicate(true), "people": {"holt": {"name": "Holt", "side": "west", "soldier": true}, "orlov": {"name": "Orlov", "side": "east", "soldier": true}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-100, 0], "name": "Squad", "people": ["holt"]},
			"garrison": {"units": ["rifles"], "side": "east", "at": [100, 0], "name": "Garrison", "people": ["orlov"]}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	desk.choose(["groups.garrison"])
	await t.key(KEY_T)
	await t.write("near")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.write("say")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("Don't shoot. Let us go.")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var trigger: String = desk.chosen[0]
	var talk: Dictionary = mission.entry(mission.ids("talks")[0]) if not mission.ids("talks").is_empty() else {}
	ok("what is typed and confirmed is a talk, by somebody the trigger is about", talk.get("lines") == [{"who": "orlov", "say": "Don't shoot. Let us go."}] and mission.entry(trigger).do == [{"talk": "dont_shoot"}])
	await t.push(say("ask.add"))
	await t._wait(0.2)
	await t.write("Do you let them go?")
	await t.key(KEY_TAB)
	await t._wait(0.1)
	await t.key(KEY_A, true)
	await t.write("Yes, go")
	await t.key(KEY_TAB)
	await t._wait(0.1)
	await t.key(KEY_A, true)
	await t.write("No")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	var ask: Dictionary = mission.entry("talks.dont_shoot").get("then_ask", {"text": "", "choices": [{}, {}]})
	ok("Tab goes from field to field, although the panel is made anew", ask.text == "Do you let them go?" and ask.choices[0].say == "Yes, go" and ask.choices[1].say == "No" and not w.blank.is_open())
	await t.shot("41-question")
	await t.push(say("ask.then"))
	await t.write("Garrison off")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var first: String = desk.chosen[0]
	ok("an answer has its own trigger, called after it", mission.title(first) == say("ask.answered", {"answer": "Yes, go"}) and mission.entry(first).do == [{"remove": "garrison"}])
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("the next step offers first what has to do with this trigger", w.blank._shown[0][1] == say("then.order_one", {"who": "Garrison"}) and w.blank._shown[1][1] == say("then.remove", {"who": "Garrison"}))
	await t.write("mission is over")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("Peace")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("a new ending is written where it is needed", mission.entry(first).do[1] == {"end": "peace"} and mission.entry("endings.peace") == {"result": "won", "title": "Peace"})
	ok("and all that can be played", w.files.to_play(edits.scenario).wrong.is_empty())
	await t.shot("41-ending")
	desk.choose([trigger])
	desk.spots = ["do.0"]
	desk.chosen_changed.emit()
	await t._wait(0.1)
	await t.push(say("talk.add_line"))
	await t._wait(0.2)
	await t.write("Hold your fire!")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("another line is written there, and Enter begins the next", mission.entry("talks.dont_shoot").lines.size() == 3 and mission.entry("talks.dont_shoot").lines[1].say == "Hold your fire!")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("Enter without a word ends it", mission.entry("talks.dont_shoot").lines.size() == 2)
	await escape(3)


## A side goes from the game's AI to a player and back, with all that has to follow.
func _against_each_other() -> void:
	print("--- two people against each other")
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Against", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": edits.scenario.map.duplicate(true), "places": {"town": {"at": [0, 0], "radius": 30, "name": "Town"}}, "goals": {"town": {"do": "hold", "place": "town", "for": "3:00", "text": "Hold the town"}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-100, 0]}, "guards": {"units": ["rifles"], "side": "east", "at": [100, 0]},
			"frozen": {"units": ["rifles"], "side": "east", "owner": "frozen", "at": [140, 0]}, "sent": {"units": ["rifles"], "side": "east", "waits": true, "at": [160, 0]}},
		"events": {"later": {"when": {"after": "1:00"}, "do": [{"send": "sent"}]}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	var before := JSON.stringify(edits.scenario)
	await layer("seats")
	w.new_entry("seats")
	await t._wait(0.3)
	await t.push("East")
	await t._wait(0.3)
	ok("a new role can go to the other side, which a player leads then: %s" % mission.title(desk.chosen[0]), mission.led_by_players() == ["west", "east"] and mission.first_seat("east") == mission.name_of(desk.chosen[0]) and mission.entry("groups.guards").seat == mission.first_seat("east") and mission.title(desk.chosen[0]) == say("new.seat_of_side", {"side": "East"}))
	ok("then nobody is called the enemy: " + w.first_steps.called("theirs"), w.first_steps.called("theirs") == say("next.for_side", {"side": "East"}))
	w.undo()
	w.undo()
	ok("in two steps back", JSON.stringify(edits.scenario) == before)
	w.toast(mission.lead_side("east", "players"))
	await t._wait(0.3)
	var seat: String = mission.first_seat("east")
	ok("a player for the other side gets a role, and the groups that nobody else leads", seat != "" and mission.entry("groups.guards").seat == seat and not mission.entry("groups.frozen").has("seat") and not mission.entry("groups.sent").has("seat"))
	ok("no two roles share a name: %s" % mission.title("seats." + seat), mission.title("seats." + seat) == say("new.seat_of_side", {"side": "East"}) and mission.new_seat_name("west") == say("new.seat_number", {"count": 3}))
	ok("the goal stays with whom it was for", mission.entry("goals.town").side == "west")
	ok("and it can be played at once", w.files.to_play(edits.scenario).wrong.is_empty())
	w.check()
	var alone: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id", "") == "sides.east")
	ok("a side without a goal is named", alone.size() == 1)
	desk.take_layer("triggers")
	w._go_to_problem(alone[0])
	ok("and a click leads to the goals", desk.work == "mission" and desk.layer == "goals" and desk.chosen.is_empty())
	w.mend.ways(alone[0])[0][1].call()
	await t._wait(0.1)
	var offered: Array = w.blank._shown.map(func(one: Array) -> Variant: return one[0])
	ok("its goals are against the others: %s" % [offered.slice(0, 3)], offered.any(func(one: Variant) -> bool: return one is Dictionary and one.get("do") == "destroy" and one.get("group") == "squad") and not offered.any(func(one: Variant) -> bool: return one is Dictionary and one.get("do") == "destroy" and one.get("group") == "guards"))
	await escape()
	w.quick.ask_goal()
	await t._wait(0.1)
	await t.write("East")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("Destroy")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("a new goal asks whose it is first: %s" % [mission.ids("goals")], mission.ids("goals").size() == 2 and mission.entry(mission.ids("goals")[1]).get("side") == "east")
	w.undo()
	desk.choose(["goals.town"])
	await t._wait(0.2)
	await t.push(say("goal.for_other", {"side": "East"}))
	await t._wait(0.2)
	ok("the same goal for the other side is one click", mission.ids("goals").size() == 2 and mission.entry(desk.chosen[0]).side == "east" and mission.entry(desk.chosen[0]).place == "town" and t.button(say("goal.for_other", {"side": "West"})) == null)
	await t.shot("42-against")
	mission.change("goals.town", {"do": "destroy", "group": "guards", "place": null, "for": null, "text": "Destroy them"})
	await t.key(KEY_F6)
	await t._wait(0.2)
	for whose in ["West", "East"]:
		if whose == "West":
			w.dry.play_through()
		else:
			w.dry._shows.filter(func(one: Dictionary) -> bool: return one.has("press"))[0].press.call()
		for i in 200:
			await t._wait(0.05)
			if w.dry._outcome != "":
				break
		ok("the dry run can be won by %s: %s" % [whose, w.dry._outcome], w.dry._outcome.begins_with(whose + " can win"))
	ok("both are compared at the end", w.dry._shows.any(func(one: Dictionary) -> bool: return one.text.contains("West can win in ") and one.text.contains("East in ")) and not w.dry._shows.any(func(one: Dictionary) -> bool: return one.has("press")))
	await t.shot("42-through-both")
	await t.key(KEY_F6)
	await t._wait(0.2)
	edits.undo()
	mission.lead_side("east", "ai")
	ok("back to the AI, nothing of the player stays", JSON.stringify(edits.scenario) == before or mission.ids("goals").size() == 1 and mission.first_seat("east") == "" and not mission.entry("groups.guards").has("seat") and not mission.entry("goals.town").has("side"))
	ok("and it can be played", w.files.to_play(edits.scenario).wrong.is_empty())
	edits.undo()
	edits.undo()
	edits.undo()
	ok("each of these is one step", JSON.stringify(edits.scenario) == before)
	# Everyone for themselves: sides are added in the settings of the mission.
	mission.lead_side("east", "players")
	desk.choose([])
	w._details.mission_details.settings_open = true
	w._details.fill()
	await t._wait(0.3)
	var two := JSON.stringify(edits.scenario)
	await t.push(say("mission.add_side"))
	await t._wait(0.3)
	ok("a third side comes with a player: %s" % [mission.led_by_players()], mission.led_by_players() == ["west", "east", "north"] and mission.first_seat("north") != "")
	ok("it has a colour of its own", w.symbols.side_colour("north") != w.symbols.side_colour("east") and w.symbols.side_colour("north") != w.symbols.side_colour("west"))
	await t.shot("42-three-sides")
	w.undo()
	ok("in one step back", JSON.stringify(edits.scenario) == two)
	while mission.may_add_side():
		mission.add_side()
	ok("six at most", mission.all_of("sides").size() == 6 and mission.add_side() == "")
	for n in mission.all_of("sides"):
		if not mission.used_by("sides." + n).any(func(one: Dictionary) -> bool: return str(one.id).begins_with("groups.")):
			mission.add("groups", {"units": ["rifles"], "side": n, "seat": mission.first_seat(n), "at": [0, 60 * mission.all_of("sides").keys().find(n)]}, "")
	ok("and it can be played: %s" % [w.files.to_play(edits.scenario).wrong], w.files.to_play(edits.scenario).wrong.is_empty())
	ok("a side with a group stays", mission.why_keep_side("north") != "")
	mission.lead_side("north", "ai")
	for id in mission.ids("groups"):
		if mission.side_of(id) == "north":
			edits.set_part(["groups", mission.name_of(id)], null)
	ok("without one it can go: %s" % mission.why_keep_side("north"), mission.why_keep_side("north") == "")
	mission.drop_side("north")
	ok("and is gone", not mission.all_of("sides").has("north") and w.files.to_play(edits.scenario).wrong.is_empty())
	await escape(3)


## Waves from the list at T, one more later, and towns as places without drawing an area first.
func _wave_after_wave() -> void:
	print("--- wave after wave")
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Waves", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": edits.scenario.map.duplicate(true).merged({"country": {"towns": {"mill_end": {"at": [0, 0], "kind": "town", "radius": 40, "name": "Mill End"}}}}, true),
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [0, 0]}, "one": {"units": ["rifles"], "side": "east", "at": [100, 0]},
			"two": {"units": ["rifles"], "side": "east", "at": [140, 0]}, "three": {"units": ["rifles"], "side": "east", "at": [160, 0]}}}, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	var ready: RefCounted = w.ready_made
	desk.choose(["groups.one"])
	await t.key(KEY_T)
	await t.write("wave")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("T finds what is ready-made, with this group in it", ready.is_open() and ready.which == "waves" and ready.values.groups == ["one"])
	ready.values["groups"] = ["one", "two"]
	await t.push(say("blank.place"))
	await t.write("mill")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var area: String = str(ready.values.place)
	ok("a town is a place without drawing one", mission.title("places." + area) == "Mill End" and mission.entry("places." + area).radius >= 20)
	await t.push(say("ready.go"))
	await t._wait(0.2)
	ok("with no goal yet, beating them wins and gives players one, and losing the place loses", w.files.to_play(edits.scenario).wrong.is_empty() and mission.ids("triggers").size() == 4 and mission.ids("goals").size() == 1 and JSON.stringify(edits.scenario.events).contains("{\"holds\":\"%s\",\"side\":\"east\"}" % area))
	var told: Array = mission.ids("goals")
	ok("and players are told what to do", told.size() == 1 and mission.entry(told[0]).do == "story" and mission.entry(mission.ids("triggers")[2]).do == [{"finish": mission.name_of(told[0])}, {"end": "won"}])
	w.dry_run()
	await t._wait(0.3)
	w.dry.play_through()
	for i in 200:
		await t._wait(0.05)
		if w.dry._outcome != "":
			break
	ok("played by itself nobody leaves the place, and it is won: %s" % w.dry._outcome, w.dry.run.engine.ended() and w.dry.run.engine.report().result == "won")
	w.leave_dry_run()
	desk.choose(["groups.three"])
	ready.open("waves")
	await t._wait(0.1)
	ok("a later one knows the place and what it comes after", ready.values.place == area and ready._after != "")
	await t.shot("43-one-more-wave")
	ready.make()
	await t._wait(0.2)
	var all := JSON.stringify(edits.scenario.events)
	ok("it comes after the second, and has to be beaten, too", mission.ids("triggers").size() == 5 and all.contains('{"half":"two"}') and all.contains('{"gone":"three"}') and mission.ids("triggers").any(func(id: String) -> bool: return mission.title(id) == say("ready.wave", {"number": 3})))
	desk.choose(["groups.squad"])
	ready.open("waves")
	ok("the player's own squad doesn't attack: %s" % [ready.values.groups], not "squad" in ready.values.groups)
	w._drop_sheet()
	var fourth: String = mission.add("groups", {"side": "east", "units": ["rifles"], "at": [90, 90], "waits": true}, "four")
	desk.choose([])
	ready.open("waves")
	ok("without a choice it takes who comes later and isn't sent yet: %s" % [ready.values.groups], ready.values.groups == [mission.name_of(fourth)])
	w._drop_sheet()
	edits.undo()
	desk.choose(["groups.three"])
	await t._wait(0.2)
	w._open_menu(Vector2(300, 300), Vector2(60, 60))
	await t._wait(0.1)
	await t.push(say("menu.place_here"))
	await t._wait(0.1)
	ok("a right click with something chosen can still place something", desk.chosen.is_empty() and w._menu != null and t.button(say("here.area")) != null)
	await escape(4)


## Three missions one after the other, what goes from one to the next, and that nothing of the maker's gets lost on the way.
func _campaign() -> void:
	print("--- a campaign")
	await escape(3)
	w._close_picker()
	var first: Dictionary = w.files.fresh("Bridge at Dawn")
	first.map.code = edits.scenario.map.code
	first["people"] = {"reyk": {"name": "Reyk", "side": "west", "soldier": true}}
	first["values"] = {"bridge_stands": {"type": "switch", "start": true}, "trucks": {"type": "number", "start": 3}}
	first["goals"] = {"wait": {"do": "survive", "for": "1:00", "text": "Hold on"}}
	first["groups"] = {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [0, 0], "people": ["reyk"]}}
	first.groups["others"] = {"units": ["engineers"], "side": "west", "seat": "first", "at": [60, 0]}
	first.groups["prisoner"] = {"units": ["rifles:1"], "side": "west", "owner": "frozen", "at": [90, 0]}
	first.groups["them"] = {"units": ["rifles"], "side": "east", "at": [300, 0]}
	first["endings"] = {"traded": {"result": "won", "title": "Traded"}}
	w.work_on(first, false)
	await t._wait(0.4)
	w._close_over()
	w.set_work("mission")
	desk.take_layer("campaign")
	await t._wait(0.3)
	var missions: RefCounted = w.missions
	ok("no campaign yet", not missions.is_there() and t.button(say("campaign.begin")) != null)
	await t.push(say("campaign.begin"))
	await t.write("Second Day")
	await t.key(KEY_ENTER)
	await t._wait(0.5)
	var folder: String = w.files.folder
	ok("the next mission is open, on the same land and for the same players", w.files.name == "second_day" and edits.scenario.map.code == first.map.code and edits.scenario.seats == first.seats and w.is_saved())
	ok("whom the player leads comes along, with their group, where they stood: %s" % [edits.scenario.groups], edits.scenario.groups.has("squad") and edits.scenario.groups.squad.people == ["reyk"] and mission.stands("groups.squad") == Vector2.ZERO and mission.shared.has("reyk"))
	ok("the players begin with the same groups, without the others", edits.scenario.groups.keys() == ["squad", "others"] and not edits.scenario.groups.others.has("people"))
	mission.remove(["groups.others"])
	w.save()
	await t._wait(0.2)
	desk.take_layer("campaign")
	await t._wait(0.2)
	ok("people of the other missions can be ticked here", t.button("Reyk") != null)
	mission.change("groups.squad", {"at": [40, 0]})
	ok("their group here is one of its own", missions._scenario("bridge_at_dawn").groups.squad.at[0] == 0)
	mission.edits.undo()
	w.save()
	await t._wait(0.2)
	ok("a win in the first leads to it", missions.in_order() == ["bridge_at_dawn", "second_day"] and missions.ways("bridge_at_dawn")[0] == {"ended": "won", "to": "second_day"})
	ok("the first is as it was", FileAccess.file_exists(folder.path_join("scenarios/bridge_at_dawn.json")) and missions._scenario("bridge_at_dawn").groups.squad.people == ["reyk"])
	missions.add("Third Day", true)
	ok("one more comes after the open one", missions.in_order() == ["bridge_at_dawn", "second_day", "third_day"])
	desk.take_layer("campaign")
	mission.add("goals", {"do": "survive", "for": "1:00", "text": "Hold on"}, "Hold on")
	await t._wait(0.2)
	await t.push(say("campaign.open"))
	await t._wait(0.2)
	ok("with changes that aren't saved, it asks first", w._sheet != null and w.files.name == "second_day")
	await t.push(say("campaign.save_and_open"))
	await t._wait(0.5)
	ok("then the first one opens, and nothing is lost", w.files.name == "bridge_at_dawn" and missions._scenario("second_day").goals.size() == 1)
	desk.take_layer("campaign")
	missions.remember("bridge_stands")
	missions.remember("trucks")
	await t._wait(0.3)
	ok("what is remembered leaves the mission and is still known in it", mission.ids("values").is_empty() and mission.options("value").any(func(one: Array) -> bool: return one[0] == "trucks") and w.is_saved())
	# "Keep them alive" is done only once the battle is over. So the trigger waits for the opposite, and runs before any that ends it.
	mission.add("events", {"when": {"after": "9:00"}, "do": [{"end": "won"}]}, "over")
	var guard: String = mission.add("goals", {"do": "keep_alive", "person": "reyk", "text": "Keep Reyk Holm alive", "optional": true}, "guard")
	missions.remember_goal(guard)
	var alive: String = missions.kept_by(guard)
	ok("a goal that lasts holds until it fails", alive != "" and missions.remembered()[alive].start == true and edits.scenario.events.values()[0].when == {"failed": "guard"} and edits.scenario.events.values()[0].do == [{"set": alive, "to": false}])
	ok("it keeps the name in it: " + mission.title("values." + alive), mission.title("values." + alive) == "Keep Reyk Holm alive")
	ok("two are two", missions.goals_elsewhere().is_empty())
	w.save()
	await t._wait(0.3)
	missions.forget(alive)
	await t._wait(0.1)
	ok("before it is forgotten, it says which mission needs it", w._sheet != null and missions.remembered().has(alive))
	await t.push(say("campaign.forget_it"))
	await t._wait(0.1)
	ok("then it is gone", not missions.remembered().has(alive))
	mission.remove([guard] + mission.ids("triggers"))
	w.save()
	await t._wait(0.3)
	# A goal that isn't needed can matter later.
	var bonus: String = mission.add("goals", {"do": "survive", "for": "0:30", "text": "Save the depot", "optional": true}, "Save the depot")
	await t._wait(0.3)
	w.save()
	w.open_other("second_day")
	await t._wait(0.4)
	desk.take_layer("campaign")
	await t._wait(0.2)
	await t.push(say("campaign.remember_goal", {"goal": "Save the depot"}))
	await t._wait(0.8)
	var kept: Array = missions.remembered().keys().filter(func(v: String) -> bool: return not v in ["bridge_stands", "trucks"])
	ok("a goal of the first is remembered from the second, which stays open: %s" % [kept], kept.size() == 1 and w.files.name == "second_day" and desk.layer == "campaign" and missions._scenario("bridge_at_dawn").events.values().any(func(e: Dictionary) -> bool: return e.do == [{"set": kept[0], "to": true}]) and t.button(say("campaign.remember_goal", {"goal": "Save the depot"})) == null)
	w.quick.when_value(kept[0], Rect2(300, 300, 0, 0))
	await t.write(say("when.value_off"))
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write(say("then.talk"))
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("and the second can ask for it: %s" % [edits.scenario.events], edits.scenario.events.values().any(func(e: Dictionary) -> bool: return w.parts.same(e.when, {"value": kept[0], "equals": false})))
	await escape(3)
	w.keep()           # as after a while at work
	while not w.is_saved() and edits.can_undo():
		edits.undo()
	missions.set_value(kept[0], null)
	w.open_other("bridge_at_dawn")
	await t._wait(0.4)
	mission.remove([bonus] + mission.ids("triggers"))
	w.save()
	desk.take_layer("campaign")
	await t._wait(0.3)
	await t.push(say("campaign.another_way"))
	ok("another way can hang on an ending or on what is remembered", w.blank._all.size() == 1 + 4 + 2)
	await t.write("bridge off")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	missions.set_way("bridge_at_dawn", 0, missions.ways("bridge_at_dawn")[0].merged({"to": "third_day"}, true))
	ok("it stands before the one that always holds", missions.ways("bridge_at_dawn")[0] == {"ended": "won", "if": {"value": "bridge_stands", "equals": false}, "to": "third_day"} and missions.ways("bridge_at_dawn")[1].to == "second_day")
	missions.carry("reyk", true)
	await t._wait(0.2)
	await t.shot("44-campaign")
	var pack: RefCounted = w.files.reader(folder)
	ok("who stays dead is known to the whole pack", pack.pack.people.has("reyk") and missions.carried() == ["reyk"])
	ok("the checker has nothing against the campaign", not missions.mistakes().keys().any(func(file: String) -> bool: return file.begins_with("campaigns/")) and missions.mistakes().has("scenarios/third_day.json"))
	# The game's side of it.
	var campaign: RefCounted = w.files.load_part.call("format/campaign.gd").new()
	var step: Dictionary = campaign.leads({"scenario": "bridge_at_dawn"}, pack, "won", true, {"bridge_stands": false, "trucks": 3}, {"reyk": "dead"})
	ok("in a battle it leads where the maker said", step.to == "third_day" and step.gone == {"reyk": "gone"} and campaign.leads({"scenario": "bridge_at_dawn"}, pack, "won", true, {"bridge_stands": true}, {}).to == "second_day")
	# A dry run of the first leads into one of the next, with what it left.
	mission.add("events", {"when": {"after": "0:05"}, "do": [{"set": "bridge_stands", "to": true}, {"add": "trucks", "by": -1}, {"end": "won"}]}, "won")
	w.save()
	await t._wait(0.2)
	w.dry_run()
	w.dry.go_to(20.0)
	await _until(func() -> bool: return not w.dry.is_working())
	await t._wait(0.2)
	ok("the dry run says where the campaign goes on", w.mode == "dry" and t.button(say("campaign.go_on", {"what": "Second Day"})) != null)
	await t.push(say("campaign.go_on", {"what": "Second Day"}))
	await _until(func() -> bool: return w.mode == "dry" and w.files.name == "second_day", 20.0)
	ok("and the next one begins with what this one left", w.files.name == "second_day" and w.mode == "dry" and w.dry.plan.get("remember", {}).get("trucks") == 2 and w.dry.run.engine._m.remember.trucks == 2)
	w.leave_dry_run()
	missions.set_gone("reyk", true)
	ok("a battle gets the same", missions.for_battle().gone == {"reyk": "gone"} and missions.for_battle().remember.trucks == 2)
	desk.take_layer("campaign")
	await t._wait(0.3)
	await t.shot("46-try-it-as-if")
	w._played({"seconds": 60.0, "ended": true, "won": true, "ending": "won", "never_ran": [], "remember": {"bridge_stands": true, "trucks": 1}, "people": {}})
	ok("after a battle it offers the next one", w._sheet != null and t.button(say("campaign.go_on_play")) != null and missions.next_after({"ending": "won", "result": "won"}).gone == ["reyk"])
	w._drop_sheet()
	w.open_file(folder, "second_day")
	await t._wait(0.4)
	w.set_work("mission")
	await t._wait(0.2)
	await layer("people")
	await t.push("Reyk")
	await t._wait(0.2)
	mission.change("people.reyk", {"name": "Sgt. Reyk"})
	w.save()
	await t._wait(0.2)
	pack = w.files.reader(folder)
	ok("somebody changed here is changed in every mission", pack.pack.people.reyk.name == "Sgt. Reyk" and not pack.scenarios.bridge_at_dawn.has("people") and pack.for_play("bridge_at_dawn").people.reyk.name == "Sgt. Reyk")
	missions.take_out("second_day")
	ok("taken out, the others close the gap, and its file stays", missions.in_order() == ["bridge_at_dawn", "third_day"] and missions.ways("bridge_at_dawn")[1].to == "third_day" and "second_day" in missions.left_over() and FileAccess.file_exists(folder.path_join("scenarios/second_day.json")))
	missions.undo()
	ok("and back again", missions.in_order().size() == 3)
	missions.set_value("bridge_stands", null)
	ok("no way asks for what is forgotten", missions.ways("bridge_at_dawn").size() == 2)
	w.show_start()
	await t._wait(0.2)
	await t.shot("45-campaign-at-the-start")
	ok("the first page shows them together and in order", w.files.own().filter(func(one: Dictionary) -> bool: return one.campaign == "Bridge at Dawn").map(func(one: Dictionary) -> String: return one.name) == ["bridge_at_dawn", "second_day", "third_day"] and t.button("2. Second Day") != null)
	ok("the page has them, too", w.files.own().filter(func(one: Dictionary) -> bool: return one.folder == folder).size() == 3)
	await escape(3)


func _change_of_mind() -> void:
	await escape(3)
	var from: String = t.editor.examples.filter(func(f: String) -> bool: return f.get_file() == "last_truck")[0]
	w.open_file(from, "last_truck", true)
	await t._wait(0.6)
	w._close_over()
	w.set_work("mission")
	await t._wait(0.3)
	await layer("triggers")
	w._mission_sheet.show_as("nodes")
	await t._wait(0.3)
	var nodes: Control = w._mission_sheet.now()
	ok("a long mission has all its triggers in the picture, as small as they may get", nodes._cards.size() == mission.ids("triggers").size() and nodes.zoom >= 0.3 and nodes.seen().intersects(nodes._whole()))
	await t.shot("46-long-mission")
	var frames: Array = nodes._folders.map(func(x: Dictionary) -> Rect2: return x.rect)
	var over := 0
	for i in frames.size():
		for j in i:
			over += int(frames[i].intersects(frames[j]))
	var all: Vector2 = nodes._whole().size
	ok("folders stand side by side, none on another, and fill a window: %s" % all, frames.size() > 2 and over == 0 and all.y < all.x * 1.5 and all.x < all.y * 3.0)
	var cards: Array = nodes._cards.values()
	ok("none lies on another", not cards.any(func(a: Dictionary) -> bool: return cards.any(func(b: Dictionary) -> bool: return a != b and Rect2(a.at, a.size).intersects(Rect2(b.at, b.size)))))
	# Each folder has a frame of its own, and lines between two of them go wherever the other one lies.
	var inside: Array = nodes._wires.filter(func(x: Dictionary) -> bool: return mission.folder(x.from) == mission.folder(x.to))
	ok("most lines in a folder lead to the right: circles can't", not inside.is_empty() and inside.filter(func(x: Dictionary) -> bool: return nodes._cards[x.from].at.x >= nodes._cards[x.to].at.x).size() * 4 < inside.size())
	w._mission_sheet.show_as("lines")
	desk.choose(["events.column_two_calls"])
	await t._wait(0.3)
	ok("a trigger shows what is said in its talks", w._mission_sheet.first_words("do.1").contains("falling back") and w._mission_sheet.first_words("do.2") == "")
	await layer("talks")
	desk.choose(["talks.opening"])
	await t._wait(0.3)
	var says: Array = w._mission_sheet.find_children("*", "TextEdit", true, false).filter(func(x: TextEdit) -> bool: return x.is_visible_in_tree())
	ok("a long line is read in full", says.any(func(x: TextEdit) -> bool: return x.text.length() > 60 and x.get_v_scroll_bar().max_value <= x.get_v_scroll_bar().page + 0.5 and x.size.y > 50))
	says[0].grab_focus()
	await t.key(KEY_END, true)
	await t.write(" Over.")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var lines: Array = mission.entry("talks.opening").lines
	ok("Enter keeps it and begins the next line", mission.read(lines[0].say).ends_with(" Over.") and lines[1].say == "" and t.get_viewport().gui_get_focus_owner() is TextEdit)
	await t.write("Out.")
	await escape(3)
	ok("which is then written", mission.entry("talks.opening").lines[1].say == "Out.")

	await layer("groups")
	desk.choose(["groups.cut_off"])
	var before := JSON.stringify(edits.scenario)
	await t.key(KEY_DELETE)
	await t._wait(0.1)
	await _press_in_sheet(say("used.remove_all"))
	await t._wait(0.5)
	ok("a group goes with the steps, triggers and goals that make no sense without it", mission.entry("groups.cut_off") == null and mission.entry("goals.crossroads") == null and
		mission.entry("events.crossroads_clear") == null and edits.used_by("groups.cut_off").is_empty() and w.files.to_play(edits.scenario).wrong.is_empty())
	ok("the rest of a trigger stays", mission.entry("events.trucks_roll").do.any(func(step: Dictionary) -> bool: return step.get("order") == "trucks") and not mission.entry("events.trucks_roll").do.any(func(step: Dictionary) -> bool: return step.get("send") == "cut_off"))
	await t.key(KEY_Z, true)
	ok("one step back brings all of it back", JSON.stringify(edits.scenario) == before)
	# Every group and area once: whatever is found, what comes out has to stay whole.
	var with_it: RefCounted = w.late.call("with_it").new()
	var broken := []
	for id in mission.ids("groups") + mission.ids("areas") + mission.ids("goals") + mission.ids("talks") + mission.ids("values"):
		var plan: Dictionary = with_it.plan(edits.scenario, [id], edits.mentions, desk.map_data)
		if plan.gone.has(id) or plan.changed.keys().any(func(c: String) -> bool: return c in plan.gone or not plan.changed[c].get("do") is Array):
			broken.append(id)
	ok("no plan contradicts itself: %s" % [broken], broken.is_empty() and JSON.stringify(edits.scenario) == before)


func _quick_ways() -> void:
	await _in_the_mission()
	await layer("groups")
	await look(0, 0, 1.6)
	var quick: RefCounted = w.quick
	var goals: int = mission.ids("goals").size()
	await t.click(on(-20, 12))
	ok("a click inside an area takes it, also while groups are in hand", desk.chosen == ["places.bridge"])
	await t.key(KEY_G)
	await _take("hold")
	await t._wait(0.1)
	var goal: Dictionary = mission.entry(mission.ids("goals")[-1])
	ok("G makes a goal of it that needs nothing more", mission.ids("goals").size() == goals + 1 and goal == {"do": "hold", "place": "bridge", "for": "5:00", "text": say("goal.as.hold", {"what": "Bridge"})})
	ok("and the map stays", desk.layer == "areas" and not w._mission_sheet.visible)
	desk.choose(["groups.lookout"])
	await t.key(KEY_G)
	ok("an enemy can be destroyed, or not be noticed", w.blank._shown.size() == 2 and w.blank._shown[0][0] == {"do": "destroy", "group": "lookout"} and w.blank._shown[1][0].unless_failed)
	await escape(1)
	desk.choose(["groups.first_platoon"])
	await t.key(KEY_G)
	var may: Array = w.blank._shown.map(func(row: Array) -> Variant: return row[0].do)
	ok("one's own men are kept alive or brought somewhere: %s" % [may], may.count("keep_alive") == 1 and may.count("reach") == mission.ids("areas").size() + desk.spots_without_area(Vector2.ZERO).size() + 1 and not "destroy" in may)
	await escape(2)
	await t.key(KEY_G)
	await t.write("lookout destroy")
	ok("without anything chosen all goals are there, by words in any order", w.blank._shown.size() == 1 and w.blank._shown[0][0] == {"do": "destroy", "group": "lookout"})
	await escape(1)
	await layer("goals")
	await t.push(say("new.goals"))
	await t.write(say("goal.on_map.place"))
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.click(on(-20, 12))
	await t._wait(0.1)
	ok("New goal can ask for a place on the map", mission.entry(desk.chosen[0]) == {"do": "take", "place": "bridge", "text": say("goal.as.take", {"what": "Bridge"})})

	await layer("areas")
	desk.choose(["places.bridge"])
	await t.key(KEY_T)
	await _take(say("when.side_enters", {"side": mission.title("sides.east")}))
	await t._wait(0.1)
	await _take(say("then.end"))
	await t._wait(0.1)
	ok("T works with an area", _same(mission.entry(desk.chosen[0]).when, {"enters": "bridge", "who": "east"}) and mission.entry(desk.chosen[0]).do == [{"end": null}])
	await escape(1)
	ok("Esc closes the list", desk.layer == "triggers")
	await escape(3)
	ok("then leads back to the map", desk.layer == "groups" and not w._mission_sheet.visible)
	for one in [["goals", "done"], ["talks", "said"], ["triggers", "after"], ["values", "value"]]:
		var id: String = mission.ids(one[0])[0]
		ok("T knows what can happen to one of the %s" % one[0], quick._what_happens(id)[0][0].has(one[1]))
		await layer(one[0])
		desk.choose([id])
		await t.key(KEY_T)
		ok("and asks: %s" % one[0], w.blank.is_open())
		await escape(1)

	await layer("groups")
	desk.choose(["groups.patrol"])
	mission.change("groups.patrol", {"order": null})
	var areas: int = mission.ids("areas").size()
	var before := JSON.stringify(edits.scenario)
	for p in [Vector2(60, 100), Vector2(0, 110), Vector2(-20, 12)]:
		await t.click(on(p.x, p.y), MOUSE_BUTTON_RIGHT, true)
		await t._wait(0.1)
	var way: Array = quick.way_of("groups.patrol")
	ok("Shift and a right click add one place after the other", way.size() == 3 and way.map(func(o: Dictionary) -> String: return o.do) == ["move", "move", "move"] and way[2].place == "bridge" and mission.ids("areas").size() == areas + 2)
	ok("each waits for the one before", way[1].get("and_wait") == true and not way[2].has("and_wait") and mission.entry(quick.chain_of("groups.patrol")).when == {"any": [{"arrived": "patrol"}, {"gave_up": "patrol"}]})
	var arrows: Array = w.arrows().filter(func(a: Dictionary) -> bool: return a.group == "groups.patrol" and a.text in ["1", "2", "3"])
	ok("the map numbers them, each from where the last one ended", arrows.size() == 3 and arrows[1].from == arrows[0].to[-1] and arrows[2].from == arrows[1].to[-1])
	await t.click(on(-20, 12), MOUSE_BUTTON_RIGHT)
	await t._wait(0.05)
	await t.push(say("menu.attack_then"))
	ok("the menu adds another kind", quick.way_of("groups.patrol")[-1].do == "attack" and quick.way_of("groups.patrol").size() == 4)
	await t._wait(0.6)
	ok("the checker finds nothing wrong with it", not w.found.any(func(f: Dictionary) -> bool: return f.level == "error" and str(f.where).contains(mission.name_of(quick.chain_of("groups.patrol")))))
	await t.shot("66-way")
	for i in 4:
		edits.undo()
	ok("each is one step for undo", JSON.stringify(edits.scenario) == before)
	mission.first_order(["groups.patrol"], "patrol", {"along": "road"})
	await t.click(on(60, 100), MOUSE_BUTTON_RIGHT, true)
	ok("after a patrol without an end nothing follows, and it says so", quick.way_of("groups.patrol").size() == 1 and mission.ids("areas").size() == areas and w._toast_text.text.contains(mission.title("groups.patrol")))
	desk.choose(["groups.first_platoon"])
	await t.click(on(60, 100), MOUSE_BUTTON_RIGHT, true)
	ok("whom a player leads gets no order this way", not mission.entry("groups.first_platoon").has("order") and w._toast_text.text == say("menu.no_order"))

	desk.choose([])
	var words := []
	w._mission_sheet.ask_word("steps", Rect2(), func(e: Dictionary) -> void: words.append(e))
	await t.write("order group")
	ok("the long list knows the words of the short one", w.blank._shown[0][0] is Dictionary and w.blank._shown[0][0].has("order") and w.blank._shown.any(func(one: Array) -> bool: return one[0] is String and one[0] == "order"))
	w.blank._find.clear()
	await t.write("spawn")
	ok("and those of other editors", w.blank._shown[0][0] is String and w.blank._shown[0][0] == "send")
	w.blank._find.clear()
	await t.write("when all the enemies are destroyed by magic")
	ok("what has only some of the words is there as the closest", not w.blank._shown.is_empty() and w.blank._shown.size() <= w.blank.CLOSEST + 1 and w.blank._shown.back()[0].has(w.blank.OTHERWISE) and _written_labels(w.blank._rows).has(say("blank.closest")))
	await escape(2)
	desk.choose([])
	w.found = []
	w._fill_problems()
	await t._wait(0.1)
	ok("without problems their list is small", w._problem_box.size.y < 110.0)


## Every ready-made trigger, filled in and made: the checker finds nothing wrong with any of them, and a dry run goes through.
func _ready_made() -> void:
	await _in_the_mission()
	for part in ["music", "sounds"]:
		edits.set_part([part], null)
	mission.add("music", {"file": "media/march.ogg"}, "march")
	mission.add("sounds", {"file": "media/horn.ogg", "repeat": true}, "horn")
	await layer("groups")
	await look(0, 0, 1.6)
	var ready: RefCounted = w.ready_made
	ready.which = "warning"          # the last one, with no blank for several groups
	desk.choose(["groups.lookout", "groups.patrol", "groups.reserve"])
	await t.key(KEY_T)
	await t._wait(0.1)
	ok("T with several groups offers what is ready-made", ready.is_open() and ready.values.groups == ["lookout", "patrol", "reserve"])
	ok("and knows where players are: %s" % [ready.values.place], ready.values.place != null and not ready._go.disabled)
	ready.values["place"] = null
	ready._fill()
	await t._wait(0.05)
	await t.push(say("blank.place"))
	await t._wait(0.05)
	ok("its blanks open over it", w.blank.is_open())
	await t.key(KEY_ESCAPE)
	ok("Esc closes only the list", not w.blank.is_open() and ready.is_open())
	await t.key(KEY_ENTER)
	await t._wait(0.05)
	ok("Enter opens the first empty blank", w.blank.is_open())
	await t.push(say("blank.on_map"))
	await t._wait(0.1)
	ok("for a click on the map it goes away", w._sheet == null)
	await t.click(on(-20, 12))
	await t._wait(0.1)
	ok("and comes back with the place", ready.is_open() and ready.values.place == "bridge" and not ready._go.disabled)
	await t.shot("67-ready-made")
	var before := JSON.stringify(edits.scenario)
	var steps: int = edits.steps().size()
	await t.push(say("ready.go"))
	await t._wait(0.1)
	ok("one step for undo", edits.steps().size() == steps + 1 and w._sheet == null and desk.layer == "groups")
	var made: Array = mission.ids("triggers").filter(func(id: String) -> bool: return mission.entry(id).get("folder") == say("ready.waves"))
	ok("three waves, each after the one before, and the place can fall", made.size() == 4 and mission.entry(made[2]).when.any[1].since == mission.name_of(made[1]) and mission.entry(made[1]).do == [{"send": "patrol"}])
	edits.undo()
	await _waves_from_nothing(ready)
	_names_and_words()
	var usual := {"what": "Boats leave in", "groups": ["patrol", "reserve"], "group": "lookout", "place": "bridge", "who": "west", "person": "hale", "text": "Here they come!", "question": "Hold or go?", "first": "Hold", "second": "Go", "ending": "lost", "time": "2:00", "count": 1, "music": "march", "calm": "none", "sound": "horn"}
	for name in ready.ALL:
		desk.choose([])
		ready.open(name)
		for blank in ready.ALL[name]:
			ready.values[blank] = usual[blank]
		if name == "rescue":
			ready.values["person"] = "riker"      # has to stand somewhere
		ready._fill()
		await t._wait(0.02)
		ok("%s: every blank is in its sentence" % name, ready.ALL[name].keys().all(func(blank: String) -> bool: return say("ready.%s.says" % name).contains("{%s}" % blank)))
		var was: Array = mission.ids("triggers")
		ready.make()
		var fresh: Array = mission.ids("triggers").filter(func(id: String) -> bool: return not id in was)
		w._wait_check = 0.0
		await t._wait(0.5)
		var wrong: Array = w.found.filter(func(f: Dictionary) -> bool: return f.level == "error" and fresh.any(func(id: String) -> bool: return str(f.where).begins_with(id)))
		ok("%s: it becomes triggers without a mistake %s" % [name, wrong], not fresh.is_empty() and wrong.is_empty())
		ok("%s: and none has a blank left" % name, fresh.all(func(id: String) -> bool: return not JSON.stringify(mission.entry(id)).contains("null")))
		edits.undo()
	mission.add("groups", {"side": "east", "units": ["rifles"], "at": [30, 30], "name": "Raiders", "waits": true}, "raiders")
	desk.choose([])
	ok("music for a fight never takes a sound", ready.ALL.has("fight_music") and {"sound": "horn"} in w.quick._music("").map(func(o: Array) -> Dictionary: return o[0]) and not {"music": "horn"} in w.quick._music("").map(func(o: Array) -> Dictionary: return o[0]))
	# Ctrl+K knows what should happen, too, and asks when.
	w.anything.open()
	w.blank._find.text = "explosion"
	w.blank._fill()
	ok("what should happen is found with Ctrl+K", not w.blank._shown.is_empty() and str(w.blank._shown[0][1]).contains("Explosion"))
	w.blank._find.text = "stealth"
	w.blank._fill()
	ok("and with few answers a goal of that kind stands below them", w.blank._shown.size() > 1 and w.blank._shown[0][0] is int and w.blank._shown.back()[0] is Dictionary)
	w.blank.close()
	# While one searches, the headings are gone. The side then stands beside units of the same name.
	w.quick.new_group(w.quick._middle(), false, func(_id: String) -> void: pass)
	await t._wait(0.1)
	w.blank._find.text = mission.unit_name("rifles").to_lower()
	w.blank._fill()
	var sides: Array = w.blank._rows.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	ok("a unit that both sides have says whose it is", mission.title("sides.east") in sides and mission.title("sides.west") in sides)
	w.blank.close()
	# Goals are found by what people call them.
	w.quick.ask_goal()
	for wish in {"capture the bridge": "take", "defend": "hold", "eliminate all enemies": "destroy", "escape": "reach", "don't get seen": "story", "rescue the hostage": null}:
		w.blank._find.text = wish
		w.blank._fill()
		var first: Dictionary = w.blank._shown[0][0] if not w.blank._shown.is_empty() else {}
		ok("a goal called \"%s\"" % wish, first.get("do") == {"capture the bridge": "take", "defend": "hold", "eliminate all enemies": "destroy", "escape": "reach", "don't get seen": "story"}.get(wish) and not first.is_empty())
	w.blank.close()
	w.quick.ask_what_happens()
	await t._wait(0.1)
	await t.write("until helicopter")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("the words of a wish find it", ready.is_open() and ready.which == "clock" and ready.values.what == say("ready.clock.left"))
	await escape(2)
	desk.choose(["places.bridge"])
	ready.open("ambush")
	ok("an ambush takes whoever nobody sends", ready.values.groups == ["raiders"])
	ready.make()
	ok("and they are there from the start, or nobody would ever see them", not mission.entry("groups.raiders").has("waits") and mission.entry("groups.raiders").order.quiet)
	edits.undo()
	edits.undo()
	desk.choose([])
	ok("nothing of them stays", JSON.stringify(edits.scenario) == before)
	# Without anybody in the mission, words at the beginning need nothing but the words. The keyboard is enough.
	var people: Dictionary = edits.scenario.people
	edits.scenario.people = {}
	ready.open("opening")
	await t._wait(0.1)
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.write("Get those trucks through.")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("somebody far away says them", ready.values.person == ready.FAR and not ready._go.disabled)
	await t.push(say("talk.far_away"))
	await t._wait(0.1)
	await t.write("Major Brandt")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("or somebody new", mission.title("people.%s" % ready.values.person) == "Major Brandt")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	var spoken: Array = edits.scenario.talks.values().filter(func(e: Dictionary) -> bool: return mission.read(e.lines[0].say) == "Get those trucks through.")
	ok("and Enter makes it", w._sheet == null and spoken.size() == 1 and mission.title("people." + spoken[0].lines[0].who) == "Major Brandt")
	edits.undo()
	edits.undo()
	edits.scenario.people = people
	await layer("triggers")
	await t.push(say("ready.open"))
	ok("it is there under Triggers, too", ready.is_open())
	await escape(2)


## A long goal keeps whole words in the name that the campaign remembers it by, and Ctrl+K finds what somebody says.
func _names_and_words() -> void:
	var short: String = w.missions._short("Stop the attack from the south road", 31)
	ok("a long name ends with a whole word", short == "Stop the attack from the south" and w.missions._short("Take it", 31) == "Take it")
	var talk: String = mission.ids("talks")[0]
	var said: String = w.words_in(mission.entry(talk))
	ok("Ctrl+K knows what is said", said.length() > 20 and w.anything._things().any(func(one: Array) -> bool: return one[4] == said.left(4000)))


## Holding a bridge of the map against waves, with nobody there yet to attack it.
func _waves_from_nothing(ready: RefCounted) -> void:
	# Tries before this one may have left a mission without a known map.
	var no_land: bool = not desk.survey.get("bridges") is Array
	if no_land:
		edits.set_part(["map"], {"code": "W2-MADE-UP-1"})
		w._shown_code = ""
		await t._wait(1.2)
	var before := JSON.stringify(edits.scenario)
	var groups: Array = mission.ids("groups")
	var spots: Array = desk.bridges_without_area(Vector2.ZERO)
	ok("the map's bridges have names: %s of %s" % [spots, desk.survey.get("bridges")], not spots.is_empty() and spots.all(func(one: Array) -> bool: return not one[1].is_empty() and desk.spot_at(one[0]).is_finite()))
	var area: String = desk.area_on_town(spots[0][0])
	ok("and one becomes an area", mission.title(area) == spots[0][1] and not desk.bridges_without_area(Vector2.ZERO).any(func(one: Array) -> bool: return one[0] == spots[0][0]))
	var goal: String = mission.add("goals", {"text": "Hold it", "do": "hold", "place": mission.name_of(area), "for": "5:00"}, "Hold it")
	desk.choose([area])
	ready.open("waves")
	ready.values["groups"] = ready.NEW.duplicate()
	ready.values["count"] = 2
	ready.values["time"] = "4:00"
	ready._after = ""
	ready._tell = true
	ready._fill()
	ok("a goal that ends before the last wave is named", shows(say("ready.waves.too_short", {"goal": "Hold it", "time": "5:00", "last": "8:20"})))
	ready.make()
	await t._wait(0.1)
	var fresh: Array = mission.ids("groups").filter(func(id: String) -> bool: return not id in groups)
	var to: Vector2 = desk.hold_of(area)
	ok("six new squads, all of the enemy, far from there and on the map", fresh.size() == 6 and fresh.all(func(id: String) -> bool: return mission.is_enemy(mission.side_of(id)) and mission.stands(id).distance_to(to) > 200.0 and mission.entry(id).waits))
	ok("the goal lasts until then", mission.entry(goal)["for"] == "10:00")
	# Somebody of ours on the very middle of the place gives no direction to come from.
	var there: String = mission.add("groups", {"side": mission.led_by_players()[0], "units": ["rifles"], "at": [to.x, to.y]}, "In the middle")
	var others: Array = groups.filter(func(id: String) -> bool: return mission.entry(id) is Dictionary and not mission.is_enemy(mission.side_of(id)))
	var stood := {}
	for id in others:
		stood[id] = mission.entry(id).get("at")
		mission.put_in(id, "at", [to.x, to.y])
	var from: Array = ready._where_they_come_from(to, mission.side_of(fresh[0]), 3)
	ok("they also come when the players stand on the very middle: %s" % [from], from.size() == 3 and from.all(func(p: Vector2) -> bool: return p.distance_to(to) > 200.0))
	for i in others.size() + 1:
		edits.undo()
	ok("players read of each wave", mission.ids("triggers").filter(func(id: String) -> bool: return JSON.stringify(mission.entry(id)).contains(say("ready.waves.they_attack", {"place": mission.title(area)}))).size() == 3)
	desk.choose([area])
	ready.open("charge")
	ok("a charge on a bridge promises nothing about it", ready.values.place == mission.name_of(area) and shows(say("ready.charge.about_bridge")))
	ready.make()
	ok("and its goal is reached once it has gone up", mission.ids("triggers").any(func(id: String) -> bool: return JSON.stringify(mission.entry(id)["do"]).contains("\"finish\"")) and not mission.ids("triggers").any(func(id: String) -> bool: return JSON.stringify(mission.entry(id)).contains("\"ruined\":\"%s\"" % mission.name_of(area))))
	for i in 4:
		edits.undo()
	ok("and all of it goes with undo", JSON.stringify(edits.scenario) == before)
	if no_land:
		edits.undo()


## The maker's own scenarios on the first page: a copy, and out of the list and back.
func _own_ones() -> void:
	await escape(3)
	w.work_on(w.files.fresh("First one"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.save()
	var folder: String = w.files.folder
	w.show_start()
	await t._wait(0.2)
	await t.shot("68-own-ones")
	var titles := func() -> Array: return w.files.own().map(func(o: Dictionary) -> String: return o.title)
	ok("it is in the list", "First one" in titles.call())
	await t.push(say("start.copy"))
	await t._wait(0.2)
	ok("a copy has a name of its own and isn't written yet", edits.scenario.title == say("mission.copy_of", {"what": "First one"}) and not w.is_saved() and w.files.folder == "" and not edits.scenario.title in titles.call())
	w.save()
	ok("saving puts it beside the first one", edits.scenario.title in titles.call() and "First one" in titles.call() and w.files.folder != folder)
	var second: String = w.files.folder
	edits.set_part(["title"], "Changed")
	var one: Dictionary = w.files.own().filter(func(o: Dictionary) -> bool: return o.folder == second)[0]
	w._ask_remove_own(one)
	ok("what is open and changed can't be removed", w._sheet == null and w._toast_text.text == say("start.is_open"))
	w.save()
	w.show_start()
	one = w.files.own().filter(func(o: Dictionary) -> bool: return o.folder == second)[0]
	w._ask_remove_own(one)
	await _answer(say("start.remove"))
	await t._wait(0.2)
	ok("out of the list, but not deleted", not DirAccess.dir_exists_absolute(second) and not "Changed" in titles.call() and FileAccess.file_exists(w._removed.from.path_join("pack.json")))
	await t.push(say("start.back", {"what": "Changed"}))
	await t._wait(0.1)
	ok("and back again", FileAccess.file_exists(second.path_join("pack.json")) and "Changed" in titles.call() and w._removed.is_empty())
	for bad in ["", w.files.mine, w.files.mine + "/", w.files.mine + "/../kept", w.files.mine + "/a/b", "res://", folder.get_base_dir().get_base_dir()]:
		ok("nothing else can be put aside: %s" % bad.get_file(), w.files.put_aside(bad) == "")
	w._drop_empty()
	await _copy_of_a_campaign()
	w.work_on(w.files.fresh("Next"), false)
	w._close_picker()


## A whole campaign at once: from the examples and from one's own.
func _copy_of_a_campaign() -> void:
	var from: String = t.editor.examples[0]
	w.show_start()
	await t._wait(0.2)
	var all := func() -> Array: return w.files.own().filter(func(o: Dictionary) -> bool: return o.campaign != "")
	var before: int = all.call().size()
	await t.push(say("start.copy_campaign"))
	await t._wait(0.3)
	await t.shot("68-campaign-copied")
	ok("what is said there lies over the page", w._toast.is_visible_in_tree() and w._toast.get_parent() == w._root and w._toast.get_index() > w._empty.get_index())
	var title := say("mission.copy_of", {"what": "Hold Your Fire"})
	var copied: Array = all.call().filter(func(o: Dictionary) -> bool: return o.campaign == title)
	ok("the copy is under one's own, with every mission in order: %s" % [copied.map(func(o: Dictionary) -> String: return o.name)], copied.size() == 7 and all.call().size() == before + 7 and copied.map(func(o: Dictionary) -> String: return o.name) == w.files.by_campaign(w.files.in_folders([from])).map(func(o: Dictionary) -> String: return o.name))
	if copied.is_empty():
		return
	var old: RefCounted = w.files.reader(from)
	var made: RefCounted = w.files.reader(copied[0].folder)
	ok("missions, words and people are the same", JSON.stringify([made.scenarios, made.texts, made.pack.people], "", true) == JSON.stringify([old.scenarios, old.texts, old.pack.people], "", true))
	var campaign: Dictionary = made.campaigns.hold_your_fire.duplicate(true)
	campaign.title = old.campaigns.hold_your_fire.title
	ok("and what leads from one to the next", JSON.stringify(campaign, "", true) == JSON.stringify(old.campaigns.hold_your_fire, "", true))
	var runs := func(r: RefCounted) -> Array: return r.files.keys().filter(func(p: String) -> bool: return p.begins_with("dry/"))
	ok("dry runs come along", runs.call(made).size() == runs.call(old).size() and runs.call(old).size() > 30)
	var mod: Dictionary = JSON.parse_string(made.bytes("mod.json").get_string_from_utf8())
	ok("it is a mod of its own: %s" % [mod], mod.id == copied[0].folder.get_file() and mod.id != "last_truck" and not mod.has("author"))
	# One of one's own, with a sound, and a page of its own on Nexus Mods.
	var folder: String = copied[0].folder
	w.files.writer.save(folder.path_join("pack.json"), made.pack.merged({"pages": {mod.id: 7, "other": 8}, "changes": {"0.1": "x"}}))
	DirAccess.make_dir_recursive_absolute(folder.path_join("media/voices"))
	DirAccess.copy_absolute(t.box.path_join("../test_scenarios/test_range/media/calm.ogg"), folder.path_join("media/voices/calm.ogg"))
	var second: String = w.files.copy_pack(folder, "Second")
	made = w.files.reader(second)
	ok("sounds come along, its page doesn't: %s" % w.files.why, made != null and made.files.has("media/voices/calm.ogg") and made.pack.pages.keys() == ["other"] and not made.pack.has("changes"))
	w.open_file(folder, "last_truck")
	await t._wait(0.3)
	w._close_picker()
	w.desk.edits.set_part(["title"], "Not saved")
	w._copy_campaign(copied[0])
	ok("work that isn't saved has to be saved first", w._toast_text.text == say("start.is_open"))
	w.save()
	var there: int = DirAccess.get_directories_at(w.files.mine).size()
	var f := FileAccess.open(folder.path_join("scenarios/house_call.json"), FileAccess.WRITE)
	f.store_string("{ not right")
	f.close()
	ok("a pack with a file that can't be read isn't copied in part", w.files.copy_pack(folder, "Third") == "" and w.files.why == "start.copy_unread")
	var good: RefCounted = w.files.writer
	w.files.writer = FullDisk.new()
	w.files.writer.good = good
	ok("and a full disk leaves nothing behind", w.files.copy_pack(second, "Fourth") == "" and w.files.why == "start.copy_failed" and DirAccess.get_directories_at(w.files.mine).size() == there)
	w.files.writer = good
	w.files.let_go()
	w._drop_empty()


class FullDisk extends RefCounted:
	var good: RefCounted
	var left := 5
	func save(path: String, data: Dictionary) -> bool:
		left -= 1
		return left > 0 and good.save(path, data)


## Ctrl+K finds everything the window can do. Several groups are changed together.
func _anything() -> void:
	await _in_the_mission()
	await layer("groups")
	await look(0, 0, 1.6)
	var open := func() -> void:
		await t.key(KEY_K, true)
		await t._wait(0.05)
	await open.call()
	ok("Ctrl+K opens the list", w.blank.is_open() and w.anything._all.size() > 60)
	await t.shot("69-anything")
	await t.write("tank")
	await t.key(KEY_ENTER)
	ok("a tool is found by its name, and in the hand", desk.tool.layer == "groups" and desk.tool.kind == "tank")
	await t.key(KEY_ESCAPE)
	await open.call()
	await t.write("river")
	await t.key(KEY_ENTER)
	ok("also one of the map", desk.work == "map" and desk.layer == "country.rivers")
	await t.key(KEY_ESCAPE)
	await open.call()
	await t.write("add switch")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("something new, by other words", desk.work == "mission" and desk.layer == "values" and desk.chosen.size() == 1)
	edits.undo()
	await open.call()
	await t.write("template waves")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("what is ready-made", w.ready_made.is_open() and w.ready_made.which == "waves")
	await t.key(KEY_ESCAPE)
	await open.call()
	await t.write("line of sight")
	await t.key(KEY_ENTER)
	ok("what lies open to a group", w.eyes.on)
	w._sight.button_pressed = false
	await open.call()
	await t.write("decision")
	ok("a page by a word from another editor", not w.blank._shown.is_empty() and str(w.blank._shown[0][1]).to_lower().contains(say("layer.talks").to_lower().left(4)))
	await t.key(KEY_ESCAPE)
	await open.call()
	await t.write("hatched")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("what the editor doesn't have is looked up in the guide", w.handbook.is_open() and "picker" in w.handbook.chapters[w.handbook.at].here and w.handbook._scroll.scroll_vertical > 0)
	await t.key(KEY_ESCAPE)
	await open.call()
	await t.write("defilade's map")
	await t.key(KEY_ENTER)
	ok("the looks of the map", w.ground.now == "game" and w._look_choice.selected == w.ground.LOOKS.find("game"))
	w._look_choice.select(0)
	w._choose_look(w.ground.LOOKS[0])
	await open.call()
	await t.write("houses street")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("houses along a street", desk.work == "map" and desk.tool.layer == "buildings" and desk.many.way == "street" and w._side_box.visible)
	desk.many.way = "one"
	await t.key(KEY_ESCAPE)
	await open.call()
	await t.write("take houses away")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	ok("and houses gone", desk.tool.layer == "changes" and desk.to_house == "gone")
	await t.key(KEY_ESCAPE)
	await open.call()
	await t.write("lookout")
	await t.key(KEY_ENTER)
	ok("and a thing of the mission", desk.chosen == ["groups.lookout"])
	for one in w.anything._to_do() + w.anything._to_place() + w.anything._to_open() + w.anything._things():
		ok("everything in it has a name and works: %s" % one[1], one[1] != "" and not one[1].begins_with("map.") and one[3].is_valid())

	await layer("groups")
	desk.choose(["groups.lookout", "groups.patrol", "groups.reserve"])
	await t._wait(0.1)
	var before := JSON.stringify(edits.scenario)
	await t.push(say("acts.frozen"))
	ok("three groups get one leader", desk.chosen.all(func(id: String) -> bool: return mission.leader(mission.entry(id)) == "frozen"))
	edits.undo()
	ok("in one step for undo", JSON.stringify(edits.scenario) == before)
	w._details.mission_details._change_all(func(e: Dictionary) -> Dictionary: return {"units": ["rifles:4"]})
	await t._wait(0.1)
	await t.shot("70-several")
	var order := {"do": "hold", "place": mission.name_of(mission.ids("areas")[0])}
	w._details.mission_details._change_all(func(_e: Dictionary) -> Dictionary: return {"order": order})
	w._details.fill()
	ok("and one first order", desk.chosen.all(func(id: String) -> bool: return mission.entry(id).order == order))
	desk.choose(["groups.lookout"])
	edits.undo()
	edits.undo()
	ok("all of it can be taken back", JSON.stringify(edits.scenario) == before)


## A story from the area on the map: a talk, a question, and what each answer leads to. Names in the file follow the maker's.
# A long list shows its first entries at once, and the rest comes in the pictures after that.
func _long_list_bit_by_bit() -> void:
	desk.take_layer("talks")          # also if another mission's were there just before
	await t._wait(0.1)
	w.open_file(t.box.path_join("examples/last_truck"), "hold_your_fire", true)
	await t._wait(0.5)
	desk.take_layer("groups")
	await t._wait(0.2)
	var sheet: Control = w._mission_sheet._sheets
	var ids: Array = w.mission.ids("talks")
	var there := func() -> Array: return sheet._all.get_children().map(func(one: Node) -> int: return ids.find_custom(func(id: String) -> bool: return sheet._kept.has(id) and sheet._kept[id][1] == one)).filter(func(at: int) -> bool: return at >= 0)      # how people talk stands above them
	desk.take_layer("talks")
	var first: Array = there.call()
	ok("the first talks are there at once, not all of them: %d of %d" % [first.size(), ids.size()], first.size() > 0 and first.size() < ids.size() and sheet.is_filling())
	desk.take_layer("goals")
	desk.take_layer("talks")
	ok("away and back begins anew", there.call().size() > 0 and sheet.is_filling())
	await t.get_tree().process_frame
	desk.edits.change(ids[-1], {"title": "Changed meanwhile"})
	w.refresh_all()
	await t._wait(0.1)
	ok("a little later all are there, each once and in order", there.call() == range(ids.size()) and not sheet.is_filling())
	desk.take_layer("groups")
	await t._wait(0.1)
	desk.choose([ids[-1]])
	ok("whoever comes for a certain one finds all at once", there.call() == range(ids.size()))
	desk.choose([])
	desk.take_layer("triggers")
	var every: RefCounted = w._mission_sheet._views.lines._every
	var triggers: Array = w.in_order(w.mission.ids("triggers"))
	var rows := func() -> Array: return every._rows.filter(func(one: Dictionary) -> bool: return one.id != "").map(func(one: Dictionary) -> String: return one.id)
	var some: Array = rows.call()
	ok("the first triggers are there at once, not all: %d of %d" % [some.size(), triggers.size()], some.size() > 0 and some.size() < triggers.size())
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	every._on_row(press, some[0], every._rows.filter(func(one: Dictionary) -> bool: return one.id == some[0])[0].row)
	every._from = ""
	ok("all are there as soon as one is held, to be dragged anywhere", rows.call() == triggers and every._into.get_child_count() == every._rows.size())
	desk.take_layer("groups")
	desk.take_layer("triggers")
	var began: bool = every.is_filling()
	await t._wait(0.1)
	ok("and otherwise a little later, each once and in order", began and rows.call() == triggers and not every.is_filling())
	desk.take_layer("goals")
	await t._wait(0.3)
	var goals: Array = w.mission.ids("goals")
	var boxes := func() -> Array: return goals.map(func(id: String) -> Node: return sheet._kept[id][1])
	var before: Array = boxes.call()
	desk.choose([goals[1]])
	var after: Array = boxes.call()
	ok("choosing a goal makes only that one anew", range(goals.size()).filter(func(i: int) -> bool: return before[i] != after[i]) == [1] and sheet._all.get_children() == after)
	desk.edits.change(goals[0], {"name": "Quite another name"})
	w.refresh_all()
	var names := func() -> Array: return sheet._all.find_children("*", "Label", true, false).filter(func(one: Label) -> bool: return one.text == "Quite another name")
	ok("a new name is there at once, wherever goals are shown", names.call().size() >= 1 and not before[2] in boxes.call())
	desk.edits.undo()
	w.refresh_all()
	ok("and gone when it is undone", names.call().is_empty())
	await t._wait(0.2)


func _written_line_by_line() -> void:
	print("--- a talk, line by line")
	await _in_the_mission()
	await layer("talks")
	var had: Array = mission.ids("talks")
	await t.push(say("new.talks"))
	await t._wait(0.2)
	var writing := func() -> Control: return w.get_viewport().gui_get_focus_owner()
	ok("a new talk begins with its first line", writing.call() is TextEdit and mission.ids("talks").size() == had.size() + 1)
	await t.write("Halt! Who is there?")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var id := "talks.halt_who_is_there"
	ok("and is named after it: %s" % [desk.chosen], mission.entry(id) != null and desk.chosen == [id] and mission.entry(id).lines.size() == 2)
	ok("Enter begins the next line", writing.call() is TextEdit and writing.call().text == "")
	await t.write("A friend.")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("Prove it.")
	await t.key(KEY_UP, false, false, true)
	await t._wait(0.2)
	ok("Alt and an arrow move a line, with what was just written: %s" % [mission.entry(id).lines], mission.entry(id).lines.map(func(l: Dictionary) -> String: return l.say) == ["Halt! Who is there?", "Prove it.", "A friend."])
	ok("the keys stay in it", writing.call() is TextEdit and writing.call().text == "Prove it.")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("a new line lies behind it", mission.entry(id).lines.size() == 4 and mission.entry(id).lines[2].say == "")
	await t.key(KEY_BACKSPACE)
	await t._wait(0.2)
	ok("Backspace takes an empty line away and goes back", mission.entry(id).lines.size() == 3 and writing.call().text == "Prove it.")
	await t.shot("51-line-by-line")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("Enter begins one more", mission.entry(id).lines.size() == 4)
	var panel: Control = w._mission_sheet.now()._kept[id][1]
	await t.click(panel.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == say("ask.add"))[0].get_global_rect().get_center())
	await t._wait(0.3)
	ok("an empty line that is left goes by itself: %s" % [mission.entry(id).lines], mission.entry(id).lines.size() == 3)
	ok("and the question has the keys", writing.call() is LineEdit)
	await t.write("Who goes first?")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("We do")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("They do")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var asked: Dictionary = mission.entry(id).get("then_ask", {})
	ok("Enter goes from the question through the answers: %s" % [asked], asked.get("text") == "Who goes first?" and asked.choices.map(func(c: Dictionary) -> String: return c.say) == ["We do", "They do"])
	ok("a name is the first sentence if it says enough", w.scripts.sheets.name_from("You came. I did not think so.") == "You came." and w.scripts.sheets.name_from("Halt! Who is there?") == "Halt! Who is there?" and w.scripts.sheets.name_from("Do we burn it or leave it?") == "Do we burn it")
	mission.add("events", {"when": {"after": "0:05"}, "do": [{"talk": id.get_slice(".", 1)}]}, "plays it")
	await layer("triggers")
	desk.choose(["events.plays_it"])
	await t._wait(0.3)
	ok("a trigger shows what is asked: %s" % w._mission_sheet.first_words("do.0"), w._mission_sheet.first_words("do.0").ends_with(say("ask.asks", {"question": "Who goes first?", "answers": "We do / They do"})))
	await t.shot("51-asked-in-the-sentence")
	edits.remove(["events.plays_it"])
	await layer("talks")
	desk.choose([id])
	mission.change(id, {"then_ask": null})
	await t._wait(0.3)
	# How it looks to players.
	mission.change(id, {"then_ask": {"text": "Do we let him in?", "within": "0:10", "choices": [{"say": "Yes"}, {"say": "No", "otherwise": true}]}})
	await t._wait(0.2)
	var hear: Array = w._mission_sheet.now()._kept[id][1].find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.tooltip_text == say("listen.tip"))
	hear[0].pressed.emit()
	await t._wait(0.9)
	ok("a talk can be played as players see it", w.listen.is_on() and w.listen._screen._line_words.text == "Halt! Who is there?")
	await t.shot("51-listen")
	await t.key(KEY_SPACE)
	await t._wait(0.2)
	ok("Space goes on to the next line", w.listen._screen._line_words.text == "Prove it.")
	await t.key(KEY_SPACE)
	await t.key(KEY_SPACE)
	await t._wait(0.4)
	ok("its question comes at the end, with the answers", w.listen._screen._ask != null and w.listen._screen._choices.size() == 2)
	await t.shot("51-listen-question")
	w.listen._screen._choices[0].pressed.emit()
	await t._wait(0.3)
	ok("an answer says what follows", w.listen._screen._notice != null and w.listen._screen._ask == null)
	await t.key(KEY_ESCAPE)
	await t._wait(0.1)
	ok("Esc stops it", not w.listen.is_on() and w.listen.get_child_count() == 0)
	mission.change(id, {"then_ask": null})
	await t._wait(0.2)

	var sheet: Control = w._mission_sheet.now()
	var before: Array = sheet._all.get_children()
	mission.put_in(id, "lines.2.say", "A friend, I swear.")
	await t._wait(0.2)
	var after: Array = sheet._all.get_children()
	ok("a change in one talk makes only its own panel anew", after.size() == before.size() and range(after.size()).filter(func(i: int) -> bool: return after[i] != before[i]).size() == 1)
	edits.remove([had[0]])
	await t._wait(0.2)
	ok("one that is gone leaves the page", sheet._all.get_child_count() == after.size() - 1)
	edits.undo()
	await t._wait(0.2)
	ok("and comes back in its place", sheet._all.get_child_count() == after.size() and sheet._kept[had[0]][1].get_index() == 1)         # below how people talk


func _what_they_say() -> void:
	await _in_the_mission()
	await layer("areas")
	var start: Dictionary = edits.scenario.duplicate(true)
	desk.choose(["places.command_post"])
	await t.key(KEY_T)
	await t._wait(0.05)
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	var names: Array = w.blank._shown.map(func(one: Array) -> String: return one[1])
	ok("groups that a trigger can order are offered by name, and what they do there", say("then.attack_here", {"who": mission.title("groups.lookout")}) in names)
	await t.write("say")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("then somebody speaks", w.blank.is_open())
	await t.write("Halt")
	await t.push(say("new.talks"))
	await t._wait(0.1)
	await t.key(KEY_A, true)
	await t.write("Do we burn it or leave it?")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var talk := "talks.do_we_burn_it"
	ok("the new talk begins with its line, and somebody says it", mission.entry(talk) != null and mission.entry(talk).lines[0].say == "Do we burn it or leave it?" and mission.entry(talk).lines[0].who != null)
	ok("and the trigger plays it", mission.entry(desk.chosen[0]).do == [{"talk": "do_we_burn_it"}])

	desk.choose([talk])
	mission.change(talk, {"then_ask": {"text": "", "within": "0:30", "choices": [{"say": "Yes"}, {"say": "No", "otherwise": true}]}})
	mission.put_in(talk, "then_ask.text", "Well?")
	mission.insert(talk, "then_ask.choices", 2, [{"say": "Yes!"}])
	await t._wait(0.1)
	var before := JSON.stringify(edits.scenario)
	await t.push(say("ask.then"))
	await t._wait(0.05)
	await t.write("mission ends")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("won")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	var choices: Array = mission.entry(talk).then_ask.choices
	var word: String = choices[0].set.keys()[0]
	ok("an answer leads to a trigger, and one word remembers all answers", choices.map(func(c: Dictionary) -> String: return c.set[word]) == ["yes", "no", "yes_2"]
		and mission.entry(desk.chosen[0]).when == {"value": word, "equals": "yes"} and mission.entry(desk.chosen[0]).do == [{"end": "won"}])
	ok("the talk knows it", w.quick.after_answer(talk, 0) == desk.chosen and w.quick.after_answer(talk, 1).is_empty())
	mission.insert(talk, "then_ask.choices", 3, [{"say": "Ask me later"}])
	w.quick._new_trigger("Later", {}, {}, w.quick._remember.bind(talk, 3))
	ok("a later answer gets its place in the same word", mission.entry("values." + word).of == ["nothing_yet", "yes", "no", "yes_2", "ask_me_later"] and mission.entry(desk.chosen[0]).when == {"value": word, "equals": "ask_me_later"})
	edits.undo()
	edits.undo()
	edits.undo()
	edits.undo()
	ok("all that is one step for undo", JSON.stringify(edits.scenario) == before)
	desk.choose([talk])
	await t._wait(0.1)
	await t.shot("71-answers")

	edits.set_part(["groups"], start.groups)
	var new_one: String = mission.add("groups", {"units": ["rifles"], "side": "east", "at": [0, 0], "name": say("one.group")}, say("one.group"))
	edits.set_part(["events", "about_it"], {"when": {"gone": mission.name_of(new_one)}, "do": []})
	var now: String = mission.call_it(new_one, "Bridge party")
	ok("its name in the file goes along with its first name, wherever it is used", now == "groups.bridge_party" and mission.entry("events.about_it").when.gone == "bridge_party")
	edits.undo()
	ok("in one step", mission.entry(new_one) != null and mission.entry("events.about_it").when.gone == mission.name_of(new_one))
	ok("one that somebody chose stays", mission.call_it("groups.guard", "Other people") == "groups.guard" and mission.entry("groups.guard").name == "Other people")
	for part in ["steps", "conditions"]:
		for word_ in mission.words[part]:
			var told: String = w.means(str(mission.words[part][word_].get("says", "")))
			ok("no names out of the file in what \"%s\" means" % word_, not told.contains("`") or told.contains("$") or told.contains("\""))
	ok("nor in a problem", w.named("\"riker\" may be dead by then. Say it with \"if_dead\".") == "\"%s\" may be dead by then. Say it with \"%s\"." % [mission.title("people.riker"), say("field.if_dead")])


## Parts of a mission go through the clipboard into another one, with all that belongs to them.
func _carried() -> void:
	await _in_the_mission()
	await look(0, 0, 1.6)
	var carry: RefCounted = w.carry
	var count: int = mission.ids("triggers").size()
	desk.choose(["events.lookout_sees"])
	await t.key(KEY_C, true)
	await t.key(KEY_V, true)
	var second: String = desk.chosen[0]
	ok("a second trigger in the same mission names the same things", mission.ids("triggers").size() == count + 1 and _same(mission.entry(second).do, mission.entry("events.lookout_sees").do) and mission.title(second) == say("mission.copy_of", {"what": mission.title("events.lookout_sees")}))
	edits.undo()
	ok("one undo takes it away again, with its new name", mission.ids("triggers").size() == count)
	await layer("groups")
	desk.choose(["groups.guard", "groups.patrol"])
	await t.key(KEY_C, true)
	await t.move_to(on(0, 60), 1)
	await t.key(KEY_V, true)
	var made: Array = desk.chosen.map(func(id: String) -> Dictionary: return mission.entry(id))
	ok("a copy of a group stands where the mouse is, also if the first one stood in an area", made.size() == 2 and made[0].at is Array and mission.ids("areas").size() == 2)
	ok("and nobody is there twice", not made[0].has("people") and mission.ids("people").size() == 3)
	edits.undo()
	desk.choose(["events.lookout_sees", "groups.lookout", "groups.guard"])
	var text: String = carry.text_of(desk.chosen)
	var from: Dictionary = edits.scenario.duplicate(true)

	w.work_on(w.files.fresh("Another mission"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	await t._wait(0.2)
	mission.add("places", {"name": "My bridge", "at": [90, 90], "radius": 10}, "bridge")
	mission.add("groups", {"side": "west", "units": ["rifles"], "at": [0, 0]}, "patrol")
	var here: Dictionary = edits.scenario.duplicate(true)
	var ids: Array = carry.put(carry.read(text), Vector2.INF)
	var trigger: Dictionary = mission.entry(ids[0])
	var orders: Array = trigger.do.filter(func(s: Variant) -> bool: return s is Dictionary and s.has("order"))
	ok("in another mission it comes with the groups, areas and talks it names", ids.size() == 3 and orders.all(func(s: Dictionary) -> bool: return mission.entry("groups." + s.order) != null and mission.entry("places." + s.place) != null))
	ok("what is there keeps its name, and what comes gets another", mission.entry("places.bridge") == here.places.bridge and mission.entry("groups.patrol") == here.groups.patrol and mission.entry("places.bridge_2").name == "Bridge")
	ok("and every mention follows", JSON.stringify(trigger).contains("\"patrol_2\"") and JSON.stringify(trigger).contains("\"bridge_2\"") and not JSON.stringify(trigger).contains("\"bridge\""))
	ok("people come with their group", mission.entry(ids[2]).people == ["riker"] and mission.entry("people.riker") != null)
	w._wait_check = 0.0
	await t._wait(0.5)
	ok("nothing is wrong with what came", not w.found.any(func(f: Dictionary) -> bool: return f.level == "error" and ids.any(func(id: String) -> bool: return str(f.where).begins_with(id))))
	edits.undo()
	ok("one step for undo", _same(edits.scenario, here))
	# Names in a file that the editor itself wouldn't give. Looking for a free one has to come to an end.
	for odd in ["guard_", "a__b", "g".repeat(41)]:
		edits.set_part(["groups", odd], {"side": "west", "units": ["rifles"], "at": [30, 30]})
		var again: Dictionary = edits.scenario.duplicate(true)
		desk.choose(["groups." + odd])
		var more: Array = carry.put(carry.read(carry.text_of(desk.chosen)), Vector2(60, 60))
		ok("a second one of \"%s\"" % odd.left(12), more.size() == 1 and more[0] != "groups." + odd and desk.map_data.point(mission.entry(more[0]).at) == Vector2(60, 60))
		edits.undo()
		ok("and back in one step", _same(edits.scenario, again))
		edits.set_part(["groups", odd], null)
	ok("no name has a line break at its end", carry.read(JSON.stringify({"scenario_box_mission": 1, "chosen": ["groups.a\n"], "stands": {}, "parts": {"groups": {"a\n": {"side": "west", "units": ["rifles"], "at": [0, 0]}}}})).get("parts", {}).is_empty())
	here = edits.scenario.duplicate(true)
	for bad in ["", "{}", "{\"scenario_box_mission\": 1}", "[1, 2]", text.replace("\"guard\"", "\"../guard\""), text.replace("\"parts\"", "\"part\""),
			JSON.stringify({"scenario_box_mission": 1, "chosen": ["groups.a", 5, "sides.west", "groups.b"], "stands": {"a": "x"}, "parts": {"groups": {"a": {"at": [1], "people": 7, "side": 3, "seat": {}, "units": "x"}, "b": 4}, "places": {"p": {"path": [1, [2, 3], "x"], "at": {}}}, "events": 3}})]:
		var what: Dictionary = carry.read(bad)
		if not what.is_empty():
			carry.put(what, Vector2(10, 10))
			await t._wait(0.1)
			edits.undo()
	ok("damaged text does no harm", _same(edits.scenario, here) and t.catcher.errors.is_empty())
	ok("the mission it came from is as it was", from.events.has("lookout_sees"))


func _example() -> Dictionary:
	var long: bool = not w.tell.about("if", "steps").get("soon", false)
	var sees := {"notices": "lookout", "what": "west"} if not w.tell.about("notices", "conditions").get("soon", false) else {"enters": "bridge", "who": "west"}
	var attack := {"order": "patrol", "do": "attack", "place": "bridge"}
	return {
		"places": {
			"bridge": {"name": "Bridge", "at": [-20, 0], "radius": 30}, "command_post": {"name": "Command post", "at": [130, -60], "radius": 25},
			"road": {"name": "The road", "path": [[-150, 20], [-60, 10], [40, 0], [130, -50]]},
		},
		"people": {
			"riker": {"name": "Commander Riker", "side": "east", "soldier": true}, "dorn": {"name": "Dorn", "side": "east"}, "hale": {"name": "Hale", "side": "west"},
		},
		"groups": {
			"first_platoon": {"name": "First platoon", "side": "west", "seat": "first", "units": ["rifles", "rifles", "recon"], "at": [-130, 30], "facing": 90},
			"lookout": {"name": "Lookout", "side": "east", "owner": "story", "units": ["recon"], "at": [20, -90], "facing": 270},
			"patrol": {"name": "Patrol", "side": "east", "owner": "story", "units": ["rifles", "rifles"], "at": [80, 70], "facing": 270},
			"guard": {"name": "Riker's guard", "side": "east", "owner": "story", "units": ["rifles"], "at": "command_post", "people": ["riker"]},
			"reserve": {"name": "Reserve", "side": "east", "owner": "story", "units": ["rifles"], "at": [170, 40], "waits": true},
		},
		"talks": {
			"opening": {"kind": "story", "lines": [{"who": "hale", "say": "The bridge is right in front of us."}, {"who": "hale", "by": "near", "say": "Keep your heads down."}]},
			"movement": {"kind": "battle", "lines": [{"who": "dorn", "say": "Movement at the river!"}]},
		},
		"goals": {"take_bridge": {"do": "take", "place": "bridge", "text": "Take the bridge"}, "no_noise": {"do": "story", "text": "Stay unseen", "optional": true}},
		"values": {"alarm": {"type": "switch", "start": false}, "waves": {"type": "number", "start": 0, "least": 0}},
		"events": {
			"begin": {"name": "It begins", "folder": "The crossing", "when": {"after": "0:03"}, "do": [{"talk": "opening"}, {"start": "no_noise"}]},
			"lookout_sees": {"name": "The lookout sees them", "folder": "The crossing", "note": "The patrol only goes if Riker can still give the order.", "when": sees, "stays_true": "0:03", "do": [
				{"talk": "movement"},
				{"if": {"not": {"dead": "riker"}}, "then": [attack, {"wait_until": {"arrived": "patrol"}, "give_up": "3:00"}], "else": [{"order": "patrol", "do": "withdraw", "place": "command_post"}]} if long else attack,
				{"set": "alarm", "to": true}]},
			"bridge_falls": {"name": "The bridge falls", "folder": "The crossing", "when": {"all": [{"holds": "bridge", "side": "west"}, {"value": "alarm"}]}, "do": [{"order": "guard", "do": "hold", "place": "command_post"}, {"fail": "no_noise"}]},
			"riker_dead": {"name": "Riker is dead", "folder": "Riker", "when": {"dead": "riker"}, "do": [{"send": "reserve"}, {"order": "reserve", "do": "attack", "place": "command_post"}, {"event": "smoke", "on": true}]},
			"post_taken": {"name": "The post is taken", "folder": "Riker", "when": {"all": [{"holds": "command_post", "side": "west"}, {"after": "2:00", "since": "riker_dead"}]}, "do": [{"finish": "take_bridge"}]},
			"smoke": {"name": "Smoke for the guard", "off": true, "when": {"half": "guard"}, "do": [{"smoke": "command_post", "for": "0:40"}]},
		},
	}


# --- The dry run ---------------------------------------------------------------------------------

func _dry_mission() -> Dictionary:
	var s: Dictionary = w.files.fresh("The Crossing")
	s.map = {"code": "W2-MADE-UP-1"}
	s.places = {"bridge": {"name": "Bridge", "at": [0, 0], "radius": 30}, "post": {"name": "Command post", "at": [120, -40], "radius": 30}}
	s.groups = {
		"platoon": {"name": "1st squad", "side": "west", "units": ["rifles"], "at": [-120, 20], "owner": "player", "seat": "first"},
		"patrol": {"name": "Patrol", "side": "east", "units": ["rifles"], "at": [90, 60], "owner": "story"},
		"guard": {"name": "Riker's guard", "side": "east", "units": ["rifles"], "at": "post", "owner": "story", "people": ["riker"]},
		"reserve": {"name": "Reserve", "side": "east", "units": ["rifles"], "at": [150, -100], "owner": "story", "waits": true}}
	s.people = {"riker": {"name": "Riker", "soldier": true}}
	s.goals = {"take": {"name": "Take the bridge", "text": "Take the bridge", "do": "destroy", "group": "guard"}}
	s.talks = {"hello": {"kind": "story", "lines": [{"who": "riker", "say": "That is the bridge."}],
		"then_ask": {"text": "Do they surrender?", "within": "0:20", "choices": [{"say": "Yes", "otherwise": true}, {"say": "Never"}]}}}
	s.events = {
		"begins": {"name": "It begins", "when": {"after": "0:03"}, "do": [{"talk": "hello"}]},
		"sees": {"name": "The patrol sees them", "when": {"notices": "patrol", "what": "platoon"}, "do": [{"order": "patrol", "do": "attack", "place": "bridge"}]},
		"dead": {"name": "Riker is dead", "when": {"dead": "riker"}, "do": [{"send": "reserve"}, {"order": "reserve", "do": "attack", "place": "post"}]},
		"held": {"name": "The bridge is held", "when": {"enters": "bridge", "who": "platoon"}, "do": [{"card": "Well done"}]}}
	return s


# Which file of music is heard. The Box's own player knows by itself, Radio is asked.
func _song() -> String:
	return w._mission_sheet.media.tab("music").player.now().get("file", "") if w.heard.by_radio else w.sound.music_now()


func _until(done: Callable, seconds := 6.0) -> bool:
	var left := seconds
	while left > 0.0 and not done.call():
		await t._wait(0.05)
		left -= 0.05
	return done.call()


func _titles() -> Array:
	return w.dry._rows.map(func(row: Dictionary) -> String: return row.title)


## Briefing, endings, questions, stages, lists of groups, areas that move, groups that ride.
func _rest_of_the_format() -> void:
	await escape(3)
	w._close_picker()
	w.work_on(_dry_mission(), false)
	w.set_work("mission")
	await t._wait(0.6)
	var was := JSON.stringify(edits.scenario)

	# The briefing.
	await layer("briefing")
	await t.push(say("briefing.add_line"))
	await t._wait(0.1)
	await t.write("Hold the bridge.")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.write("They come from the east.")
	await t.key(KEY_TAB)
	await t._wait(0.3)
	var lines: Array = mission.briefing()
	ok("the briefing is written line by line", lines.size() == 2 and lines[0].say == "Hold the bridge." and lines[1].say == "They come from the east." and lines[0].who == lines[1].who)
	# What the check said about the empty line stands above, and the lines move up once it is gone.
	for _i in 50:
		if not w.found.any(func(f: Dictionary) -> bool: return str(f.get("where", "")).begins_with("briefing")):
			break
		await t._wait(0.1)
	await t._wait(0.1)
	var last: Control = sheet.now().find_children("*", "TextEdit", true, false)[1]
	await t.click(last.get_global_rect().get_center())
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("Enter begins one more", mission.briefing().size() == 3)
	await t.key(KEY_BACKSPACE)
	await t._wait(0.2)
	ok("Backspace takes the empty one away", mission.briefing().size() == 2 and w.get_viewport().gui_get_focus_owner() is TextEdit)
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await layer("goals")
	await t._wait(0.2)
	ok("an empty line that is left goes by itself", mission.briefing().size() == 2)
	await layer("briefing")
	await t._wait(0.2)
	await t.push(say("briefing.look"))
	await t._wait(0.1)
	await t.write("bridge")
	await t.key(KEY_ENTER)
	ok("a line can speak of a place", mission.briefing()[0].get("look") == "bridge")
	await t.push(say("briefing.add_arrow"))
	await t.push(say("briefing.add_circle"))
	var page: Control = sheet.now()
	page._change(2, "from", mission.name_of(mission.ids("areas")[1]))
	page._change(2, "to", "bridge")
	page._change(3, "at", "bridge")
	page._change(3, "text", "Here")
	await t._wait(0.6)
	ok("drawings, too, and nothing is wrong with it %s" % [_wrong_with("briefing")], mission.briefing().size() == 4 and _wrong_with("briefing").is_empty())
	await t.shot("70-briefing")

	# Endings.
	await layer("endings")
	ok("both usual endings are there", shows(say("ending.usual_words")))
	await t.push(say("ending.own_words"))
	await t._wait(0.1)
	ok("one can have words of the maker's own", mission.entry("endings.won") != null and desk.chosen == ["endings.won"])
	w.new_entry("endings")
	await t._wait(0.1)
	mission.change(desk.chosen[0], {"text": "The bridge stands, but few are left."})
	await t._wait(0.6)
	ok("and there can be others %s" % [_wrong_with("endings")], mission.ids("endings").size() == 2 and _wrong_with("endings").is_empty() and mission.options("ending").size() == 3)
	await t.shot("71-endings")

	# A question after a talk.
	await layer("talks")
	mission.add("talks", {"kind": "story", "lines": []}, "Charges")
	mission.add("values", {"type": "switch", "start": false}, "Blown")
	desk.choose(["talks.charges"])
	for i in mission.ids("talks").size() + 1:
		var add: Button = t.button(say("ask.add"))
		if mission.entry("talks.charges").has("then_ask") or add == null:
			break
		mission._as_one("", func() -> void: w.quick.ask_players("talks.charges"))
	await t._wait(0.1)
	mission.put_in("talks.charges", "then_ask.text", "Blow the bridge?")
	mission.put_in("talks.charges", "then_ask.choices.0.set", {"blown": true})
	mission.insert("talks.charges", "then_ask.choices", 2, [{"say": "Ask me later"}])
	await t._wait(0.6)
	var ask: Dictionary = mission.entry("talks.charges").then_ask
	ok("a talk can end with a question %s" % [_wrong_with("talks.charges")], ask.choices.size() == 3 and ask.choices[1].otherwise == true and _wrong_with("talks.charges").is_empty())
	await t.shot("72-question")
	mission.take_out("talks.charges", ["then_ask.choices.0.set"])
	ok("what an answer sets can go again", not mission.entry("talks.charges").then_ask.choices[0].has("set"))

	# Stages.
	await layer("triggers")
	desk.choose([])
	mission.set_stages(["quiet", "attack"])
	var one: String = mission.ids("triggers")[0]
	mission.change(one, {"stage": "quiet", "do": [{"stage": "attack"}]})
	mission.rename_stage("attack", "The storm")
	ok("a stage gets its new name everywhere", mission.stages() == ["quiet", "the_storm"] and mission.entry(one).do[0].stage == "the_storm" and mission.uses_stage("the_storm") == [one])
	await t._wait(0.3)
	ok("the stages are listed beside the triggers", shows(say("stage.all").to_upper()) or shows(say("stage.all")))
	await t.shot("73-stages")

	# Several groups under one name.
	var some: Array = mission.ids("groups").slice(0, 2)
	await layer("groups")
	desk.choose(some)
	await t._wait(0.1)
	await t.push(say("lists.make"))
	await t._wait(0.1)
	await t.write("The guards")
	await t.key(KEY_ENTER)
	await t._wait(0.6)
	ok("two groups get one name %s" % [_wrong_with("lists")], mission.lists() == {"the_guards": some.map(mission.name_of)} and _wrong_with("lists").is_empty())
	desk.choose([])
	await t._wait(0.1)
	ok("the name is listed beside the map", shows(say("lists.title").to_upper()) or shows(say("lists.title")))
	mission.change(one, {"when": {"gone": null}, "do": [{"warn": null, "about": "west"}]})
	desk.choose([one])
	await t._wait(0.3)
	for spot in ["when.gone", "do.0.warn"]:
		if await _chip(spot):
			await _take("The guards")
			await escape()
	await t._wait(0.6)
	ok("a trigger can ask about that name, and warn all of them %s" % [_wrong_with(one)], mission.entry(one).when.gone == "the_guards" and mission.entry(one).do[0].warn == "the_guards" and _wrong_with(one).is_empty())
	await t.shot("75-list-in-trigger")
	mission.change(one, {"when": {"after": "0:03"}, "do": []})
	mission.set_list("the_guards", [])
	ok("and it can go", not edits.scenario.has("lists"))

	# Riding, and areas that move.
	mission.add("groups", {"side": "west", "units": ["truck"], "at": [-200, 10], "owner": "story"}, "Lorry")
	desk.choose([some[0]])
	var details: RefCounted = w._details.mission_details
	ok("a group with a vehicle can carry others", mission.can_carry(some[0]).has("groups.lorry") and mission.can_carry("groups.lorry").is_empty())
	details._get_in("lorry")
	await t._wait(0.6)
	ok("a group rides from the start %s" % [_wrong_with(some[0])], mission.entry(some[0]).get("rides") == "lorry" and not mission.entry(some[0]).has("at") and _wrong_with(some[0]).is_empty() and not "groups.lorry" in mission.can_carry("groups.lorry"))
	details._get_in(null)
	ok("and gets out where the vehicle stands", mission.entry(some[0]).at == [-200, 10] and not mission.entry(some[0]).has("rides"))
	var area: String = mission.add("places", {"at": [0, 0], "radius": 30}, "Around them")
	desk.choose([area])
	await t._wait(0.1)
	await t.push(say("area.stays"))
	await t._wait(0.1)
	await t.write(mission.title("groups.lorry"))
	await t.key(KEY_ENTER)
	await t._wait(0.6)
	ok("an area goes with a group %s" % [_wrong_with(area)], mission.entry(area).get("around") == "lorry" and not mission.entry(area).has("at") and _wrong_with(area).is_empty())
	await t.shot("74-moving-area")

	# Words, and who hears of a goal.
	var word: String = mission.add("values", {"type": "word", "start": "north", "of": ["north", "south"]}, "Way")
	desk.choose([word])
	await t._wait(0.6)
	ok("a word has its list %s" % [_wrong_with(word)], shows("south") and _wrong_with(word).is_empty())

	# Easy, normal and hard.
	await layer("difficulty")
	ok("the usual levels are told in words", shows(sheet.now()._in_words(mission.level("easy"), mission.words.unit_types.fields)) and mission.level("easy").theirs.accuracy == 75 and not edits.scenario.has("difficulty"))
	mission.set_level("hard", mission.level("hard"))
	await t._wait(0.1)
	var field: LineEdit = sheet.now().find_child("hard_theirs_health", true, false)
	await t.click(field.get_global_rect().get_center())
	await t.key(KEY_A, true)
	await t.write("150")
	await t.key(KEY_ENTER)
	mission.set_in_level("hard", "theirs", "nerve", 100)
	await t._wait(0.6)
	ok("a level can have numbers of its own %s %s" % [edits.scenario.difficulty, _wrong_with("difficulty")], JSON.parse_string(JSON.stringify(edits.scenario.difficulty)) == {"hard": {"theirs": {"accuracy": 130.0, "reaction": 130.0, "health": 150.0}}} and _wrong_with("difficulty").is_empty())
	var sentence: LineEdit = sheet.now().find_child("hard_says", true, false)
	await t.click(sentence.get_global_rect().get_center())
	await t.write("Six more come")
	await t.key(KEY_ENTER)
	await t._wait(0.6)
	ok("and a sentence that the player reads %s" % [_wrong_with("difficulty")], mission.level_says("hard") == "Six more come" and mission.level("hard").theirs.health == 150 and _wrong_with("difficulty").is_empty())
	await t.shot("76-difficulty")
	mission.set_level_says("hard", "")
	ok("which goes again without a trace", not edits.scenario.difficulty.has("says"))
	mission.set_begins("easy")
	await t._wait(0.6)
	ok("a mission can name the level it begins with %s" % [_wrong_with("difficulty")], mission.begins_on() == "easy" and shows(say("difficulty.begins")) and _wrong_with("difficulty").is_empty() and mission.level("hard").theirs.health == 150)
	mission.set_begins("")
	ok("and which goes again, too", not edits.scenario.difficulty.has("begins"))
	var asked := []
	var hear := func(message: Dictionary) -> void: asked.append(message)
	w.said.connect(hear)
	await t.push(say("difficulty.play", {"level": "Hard"}))
	w.said.disconnect(hear)
	ok("it can be played on that level", asked.any(func(m: Dictionary) -> bool: return m.m == "play" and m.difficulty == "hard"))
	mission.set_picked_for(some[1], "difficulty", ["normal", "hard"])
	desk.take_layer("groups")
	desk.choose([some[1]])
	await t._wait(0.6)
	ok("a group can be there on some levels only %s" % [_wrong_with(some[1])], shows("Normal, Hard") and _wrong_with(some[1]).is_empty())
	await t.shot("77-group-on-levels")
	mission.set_difficulty("none")
	ok("or there is only normal", mission.has_one_level() and mission.choices_and_level() == mission.choices())
	while JSON.stringify(edits.scenario) != was and edits.can_undo():
		w.undo()
	ok("all of it can be undone", JSON.stringify(edits.scenario) == was)


func _wrong_with(what: String) -> Array:
	return w.found.filter(func(f: Dictionary) -> bool: return f.level == "error" and (str(f.get("id", "")).begins_with(what) or str(f.get("where", "")).begins_with(what))).map(func(f: Dictionary) -> String: return f.text)


func _dry_run() -> void:
	await escape(3)
	w._close_picker()
	w.work_on(_dry_mission(), false)
	await t._wait(0.6)
	var errors: Array = w._mission_found().filter(func(f: Dictionary) -> bool: return f.level == "error")
	ok("the mission for the dry run has no mistake %s" % [errors], errors.is_empty())
	var before := JSON.stringify(edits.scenario)
	await t.push(say("top.dry"))
	await t._wait(0.2)
	var dry: Control = w.dry
	ok("the button opens it, at the start", w.mode == "dry" and dry.visible and dry.side.visible and not w._details.visible and dry.run.t < 0.3)
	await look(20, 0, 2.2)
	await t.push(say("dry.next"))
	ok("Next thing goes on to the first trigger", await _until(func() -> bool: return "It begins" in _titles()) and dry.run.t < 4.0)
	await t.key(KEY_RIGHT)
	ok("the question waits for an answer", await _until(func() -> bool: return not dry._question.is_empty() or dry.is_working() == false and await_next(dry)))
	await t.shot("66-dry-question")
	await t.push("Never")
	ok("an answer goes into the plan, and the run is back where it was", await _until(func() -> bool: return dry.plan.answers.get("hello") == 2 and not dry.is_working()) and dry._question.is_empty())
	var waits: Array = dry.missing("sees")
	ok("a trigger that hasn't run says what it waits for: %s" % [waits], waits.size() == 1 and waits[0].contains("Patrol") and waits[0].contains("1st squad"))
	await t.push(say("dry.let_notice"))
	await t._wait(0.1)
	await t.write("patrol")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.write("1st")
	await t.key(KEY_ENTER)
	ok("noticing sets the trigger off", await _until(func() -> bool: return "The patrol sees them" in _titles()))
	ok("and its order stands under it in words", dry._rows.any(func(row: Dictionary) -> bool: return row.lines.any(func(l: String) -> bool: return l.contains("Patrol") and l.contains("Bridge"))))
	dry.go_to(dry.run.t + 12.0)
	await _until(func() -> bool: return not dry.is_working())
	var at: Array = dry.run.groups.patrol.at
	ok("the group walks on the map", Vector2(at[0], at[1]).distance_to(Vector2(90, 60)) > 10.0 and w.view.things.call().any(func(x: Array) -> bool: return x[0] == "groups.patrol" and x[2].at == at))
	var asked := []
	var hear := func(m: Dictionary) -> void: asked.append(m)
	w.said.connect(hear)
	var clock: float = dry.run.t
	await t.shot("67-play-from-here")
	await t.push(say("dry.play_here"))
	w.said.disconnect(hear)
	var play: Array = asked.filter(func(m: Dictionary) -> bool: return m.m == "play")
	ok("the battle can begin at this moment, with everybody where they are", play.size() == 1 and play[0].from.clock == clock and
		play[0].from.groups.patrol.at == at and not play[0].from.engine.is_empty())
	w.hear({"m": "played", "text": "", "ended": false, "won": false, "seconds": 9.0, "never_ran": []})
	ok("coming back leads to the same moment, with all that was let happen", await _until(func() -> bool: return w.mode == "dry" and not dry.is_working()) and
		absf(dry.run.t - clock) < 0.2 and dry.plan.answers.get("hello") == 2 and "The patrol sees them" in _titles())
	await t.click(on(120, -40))
	await t._wait(0.15)
	ok("a click on a group asks what happens to it", w.blank.is_open())
	await t.write("dies")
	await t.key(KEY_ENTER)
	ok("a dead person sets off the next one", await _until(func() -> bool: return "Riker is dead" in _titles()))
	await _until(func() -> bool: return not dry.is_working())
	ok("the reserve comes onto the field, the guard has one man less", dry.run.groups.has("reserve") and w._name_on_map("groups.guard").contains("left"))
	await t.shot("67-dry-run")
	var now: float = dry.run.t
	var rows: Array = _titles()
	dry.go_to(4.0)
	await _until(func() -> bool: return not dry.is_working())
	ok("going back forgets what came later, not what is planned", dry.run.t < 5.0 and _titles().size() < rows.size() and dry.plan.then.size() == 2)
	dry.go_to(now)
	await _until(func() -> bool: return not dry.is_working())
	ok("and played again it comes out the same", _titles() == rows)
	ok("the scenario is as it was", JSON.stringify(edits.scenario) == before)
	await t.push(say("dry.keep"))
	await t._wait(0.1)
	await t.write("Riker falls")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("it is kept as a test", w.tests.plans.has("riker_falls") and "dead" in w.tests.plans.riker_falls.expect.ran and "held" in w.tests.plans.riker_falls.expect.never)
	await t.key(KEY_ESCAPE)
	await t._wait(0.2)
	ok("Esc leads back to the mission", w.mode == "map" and w._details.visible and not dry.visible and w._left_side.visible)
	w.save()
	await t._wait(0.2)
	var file: String = w.files.folder.path_join("dry/riker_falls.json")
	ok("saving the mission writes the test into its pack", FileAccess.file_exists(file))
	edits.rename("groups.patrol", "scouts")
	w._changed(["groups.scouts"])
	ok("a new name is followed", w.tests.plans.riker_falls.then[0].notice == "scouts")
	ok("and the test still holds", await _until(func() -> bool: return not w._tests_late and not w.tests.is_busy()) and w.tests.results.get("riker_falls") == [])
	w.undo()
	ok("undoing it as well", w.tests.plans.riker_falls.then[0].notice == "patrol")
	mission.change("events.dead", {"when": {"wounded": "riker"}})
	w.tests.budget = 0           # so the last one always ends just as its time is used up
	ok("a change that breaks it turns up among the problems", await _until(func() -> bool: return w.found.any(func(f: Dictionary) -> bool: return f.get("test") == "riker_falls"), 30.0))
	w.tests.budget = 4
	await t._wait(0.2)
	await t.shot("68-dry-test-fails")
	# With no time to spare every call plays one bit, so the last run ends together with the time for that picture.
	var usual: int = w.tests.budget
	w.tests.budget = 0
	w.tests.start_again()
	var told := 0
	for i in 5000:
		told += int(w.tests.go_on())
		if w.tests.is_getting_ready():
			OS.delay_msec(1)
	w.tests.budget = usual
	ok("that all are played is told once, also when time runs out with the last one", told == 1 and not w.tests.results.riker_falls.is_empty())
	w._go_to_problem(w.found.filter(func(f: Dictionary) -> bool: return f.has("test"))[0])
	ok("which opens it and plays it to its end", w.mode == "dry" and await _until(func() -> bool: return dry._ended))
	await t._wait(0.1)
	await t.shot("69-dry-test-open")
	ok("and says what is different", dry._note.text.contains("Riker is dead"))
	mission.change("events.dead", {"when": {"dead": "riker"}})
	ok("a change while it plays is taken up", await _until(func() -> bool: return "Riker is dead" in _titles(), 8.0))
	mission.change("events.dead", {"do": [{"send": "nobody_there"}]})
	await t._wait(0.5)
	ok("a mistake stops it and says so", w._toast_text.text == say("dry.broken"))
	await t.key(KEY_F6)
	ok("F6 leads out as well", w.mode == "map")
	await t.key(KEY_F6)
	await t._wait(0.2)
	ok("with a mistake it doesn't begin", w.mode == "map" and w._sheet != null)
	await _answer(say("walk.stay"))
	w.undo()
	# What a stranger's pack brings along, or somebody wrote by hand.
	var odd := {"odd_minutes": {"minutes": 1e12}, "odd_seats": {"seats": {"first": [1], "nobody": {}}}, "odd_list": {"then": [5, {"at": 3}, {"at": "1:00", "kill": ["a"]}]},
		"odd_expect": {"expect": {"ran": [3, "nothing"], "winner": 4}}, "odd_answers": {"answers": {"hello": -7}, "then": [{"at": "0:01", "kill": "guard", "leave": -5}]}, "odd_chosen": {"chosen": {"a": "b"}}}
	for n in odd:
		w.tests.plans[n] = odd[n]
	w.tests.budget = 60
	w.tests.start_again()
	ok("odd tests are played or refused, and none hangs", await _until(func() -> bool: return w.tests.results.size() == w.tests.plans.size(), 12.0))
	for n in odd:
		w.dry_run(n)
		await t._wait(0.1)
		w.leave_dry_run()
		w.tests.drop(n)
	var began := Time.get_ticks_msec()
	await t.key(KEY_F6)
	w.dry.go_to(900.0)
	await _until(func() -> bool: return not w.dry.is_working(), 10.0)
	print("        15 minutes of a dry run in %d ms" % (Time.get_ticks_msec() - began))
	ok("a long way is played in a moment", w.dry.run.t > 890.0)
	await t.key(KEY_ESCAPE)
	w.tests.drop("riker_falls")
	ok("a test that is deleted is gone from the pack", not FileAccess.file_exists(file))


## What a player can call for has a button while it can be pressed, also a second time after its rest.
func _dry_buildings() -> void:
	await escape(3)
	w._close_picker()
	var s := _dry_mission()
	s.places["depot"] = {"at": [60, 40], "radius": 15}
	s.places["church"] = {"at": [200, 40], "radius": 15}
	s.events["gone"] = {"name": "The depot is gone", "when": {"ruined": "depot"}, "do": [{"collapse": "church"}]}
	w.work_on(s, false)
	await t._wait(0.6)
	ok("a trigger about buildings has no mistake", w._mission_found().filter(func(f: Dictionary) -> bool: return f.level == "error").is_empty())
	await t.key(KEY_F6)
	await t._wait(0.2)
	var dry: Control = w.dry
	ok("it says what it waits for: %s" % [dry.missing("gone")], "".join(dry.missing("gone")).contains("buildings in Depot are down"))
	dry.go_to(2.0)
	await _until(func() -> bool: return not dry.is_working())
	await t.push(say("dry.let_more"))
	await t._wait(0.1)
	await t.write("come down")
	await t._wait(0.1)
	await t.shot("70-dry-buildings")
	await t.key(KEY_ENTER)
	ok("the maker lets them come down", await _until(func() -> bool: return "The depot is gone" in _titles()) and dry.plan.then[0].get("ruin") == "depot")
	ok("and reads what follows: %s" % [dry._rows.map(func(row: Dictionary) -> Array: return row.lines)], dry._rows.any(func(row: Dictionary) -> bool: return row.lines.any(func(l: String) -> bool: return l.contains("Church") and l.contains("come down"))))
	await t.key(KEY_ESCAPE)


## Limits in Gods Eye View: the maker sees what somebody above can afford and when, and lets them do it.
func _dry_above() -> void:
	mission.words.gods_eye.limits.erase("soon")
	await escape(3)
	w._close_picker()
	var s := _dry_mission()
	s["gods_eye"] = "no"
	s["values"] = s.get("values", {}).merged({"supplies": {"type": "number", "start": 20, "least": 0, "most": 40}})
	s["seats"] = s.get("seats", {}).merged({"above": {"name": "Somebody up there", "gods_eye": {"resources": {"supplies": {"name": "Supplies", "each_minute": 10}}, "can": {
		"squads": {"do": "bring", "units": ["rifles", "mg"], "side": "west", "costs": {"supplies": 2}, "for_each": "man", "led_by": "ai"},
		"smoke": {"do": "smoke", "for": "0:25", "costs": {"supplies": 2}, "most": 2, "rest": "1:00"}, "well": {"do": "heal", "side": "west"}}}}})
	w.work_on(s, false)
	await t._wait(0.6)
	var errors: Array = w._mission_found().filter(func(f: Dictionary) -> bool: return f.level == "error")
	ok("the mission with limits has no mistake %s" % [errors], errors.is_empty())
	await t.key(KEY_F6)
	await t._wait(0.2)
	var dry: Control = w.dry
	dry.go_to(2.0)
	await _until(func() -> bool: return not dry.is_working())
	await t._wait(0.3)
	var there := func(entry: String) -> Button: return dry._above_box.find_child("above_" + entry, true, false)
	ok("what somebody above has stands beside the run", there.call("squads") != null and there.call("smoke") != null and there.call("well") != null)
	await t.shot("71-dry-above")
	await t.click(there.call("squads").get_global_rect().get_center())
	await t._wait(0.2)
	await t.write("Rifle")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("spot")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("a spot on the map can be clicked", dry.above.is_aiming())
	await t.shot("71-dry-above-aim")
	await t.click(on(100, -60))
	await _until(func() -> bool: return not dry.is_working())
	await t._wait(0.3)
	var x: Dictionary = dry.plan.then.back() if not dry.plan.then.is_empty() else {}
	ok("it goes into the plan: %s" % [x], x.get("above") == "squads" and x.get("by") == "above" and x.get("units") == ["rifles"] and x.has("place") and x.get("as") == "squads_1")
	ok("they are on the map, under a name", w.view.things.call().any(func(thing: Array) -> bool: return thing[0] == "groups.squads_1") and w._name_on_map("groups.squads_1") == "Rifle squad 1")
	ok("it is paid, and the next one can't be yet: %s" % there.call("squads").tooltip_text, dry.run.engine.value("supplies") == 4 and there.call("squads").disabled)
	await t.shot("72-dry-above-paid")
	dry.go_to(40.0)
	await _until(func() -> bool: return not dry.is_working())
	await t._wait(0.3)
	ok("later it can be paid again", not there.call("squads").disabled)
	dry.above.press("above", "smoke", Rect2(0, 0, 10, 10))
	await t._wait(0.2)
	await t.write("Bridge")
	await t.key(KEY_ENTER)
	await _until(func() -> bool: return not dry.is_working())
	await t._wait(0.3)
	ok("smoke, too, and then it has to wait", dry.plan.then.size() == 2 and there.call("smoke").disabled)
	await t.shot("73-dry-above-waits")
	var why := ""
	dry.above._let({"above": "smoke", "by": "above", "place": "bridge"})
	why = w._toast_text.text
	ok("what can't be done only says why: %s" % why, dry.plan.then.size() == 2 and why.contains("Ready again"))
	dry._keep_as("from_above")
	ok("it is kept with the dry run", w.tests.plans.from_above.then.size() == 2 and w.tests.plans.from_above.then[0].units == ["rifles"])
	w.tests.start_again()
	ok("and comes out the same: %s" % [w.tests.results], await _until(func() -> bool: return not w._tests_late and not w.tests.is_busy()) and w.tests.results.get("from_above") == [])
	dry.let({"kill": "squads_1", "leave": 3})
	await _until(func() -> bool: return not dry.is_working())
	ok("those who came can fall like all others", dry.run.groups.squads_1.men == 3 and w._name_on_map("groups.squads_1").contains("3 left"))
	dry.forget(dry.plan.then[0])
	await _until(func() -> bool: return not dry.is_working())
	ok("whoever doesn't come takes along what was said about them", dry.plan.then.size() == 1 and not dry.run.groups.has("squads_1"))
	await t.key(KEY_ESCAPE)
	w.tests.drop("from_above")


func _dry_calls() -> void:
	await _dry_buildings()
	await _dry_above()
	await escape(3)
	w._close_picker()
	var s := _dry_mission()
	s.events["smoke"] = {"name": "Smoke falls", "when": {"called": "Smoke on the bridge"}, "repeat": {"rest": "0:10", "most": 2}, "do": [{"card": "Smoke!"}]}
	w.work_on(s, false)
	await t._wait(0.6)
	var errors: Array = w._mission_found().filter(func(f: Dictionary) -> bool: return f.level == "error")
	ok("the mission with a call has no mistake %s" % [errors], errors.is_empty())
	await t.key(KEY_F6)
	await t._wait(0.2)
	var dry: Control = w.dry
	var there := func() -> bool: return t.button("Smoke on the bridge") != null
	dry.go_to(2.0)
	ok("a call has a button", await _until(there))
	await t.shot("70-dry-call")
	await t.push("Smoke on the bridge")
	ok("which sets off its trigger", await _until(func() -> bool: return "Smoke falls" in _titles()))
	ok("and goes into the plan", dry.plan.then.size() == 1 and dry.plan.then[0].get("call") == "smoke")
	ok("while it rests there is no button", await _until(func() -> bool: return not dry.is_working() and not there.call()))
	dry.go_to(dry.run.t + 12.0)
	ok("then it comes back", await _until(there))
	await t.push("Smoke on the bridge")
	ok("and works again", await _until(func() -> bool: return _titles().count("Smoke falls") == 2))
	dry.go_to(dry.run.t + 15.0)
	ok("after the last time it is gone for good", await _until(func() -> bool: return not dry.is_working() and dry._calls.is_empty()) and not there.call())
	await t.key(KEY_ESCAPE)


func await_next(dry: Control) -> bool:
	if dry._question.is_empty():
		dry.next()
	return false
# --- Learning it ---------------------------------------------------------------------------------

func _choose_map() -> void:
	await t._wait(0.4)
	await t.push(say("pick.use"))
	await t._wait(0.3)


## Every half-finished mission: chosen with the mouse, put on a map, and then it can be played as it is.
func _beginnings() -> void:
	await escape(3)
	var all: Array = w.begin.choices()
	ok("there are half-finished missions to begin with", all.size() >= 7)
	for one in all.slice(2):
		w.make_new()
		await t._wait(0.1)
		if one == all[2]:
			await t.shot("80-begin-with")
		for b in w._sheet.find_children("*", "Button", true, false):
			if b.get_meta("begin", "") == one[0]:
				await t.click(b.get_global_rect().get_center())
		await t.key(KEY_ENTER)
		ok("%s: it gets a map of its own" % one[1], w._picker != null and edits.scenario.title == one[1] and not edits.scenario.has("about"))
		var before := JSON.stringify(edits.scenario)
		await _choose_map()
		ok("%s: its places have moved" % one[1], desk.work == "mission" and JSON.stringify(edits.scenario.places) != JSON.stringify(JSON.parse_string(before).places))
		ok("%s: it can be played at once" % one[1], w.files.to_play(edits.scenario).wrong.is_empty())
		await t._wait(0.6)
		ok("%s: nothing to complain about: %s" % [one[1], w.found.filter(func(f: Dictionary) -> bool: return f.level != "note")], w.found.filter(func(f: Dictionary) -> bool: return f.level != "note").is_empty())
		await t.shot("81-" + one[0])
		await t.key(KEY_Z, true)
		ok("%s: one step takes the map back with all of it" % one[1], JSON.stringify(edits.scenario) == before)
		await t.key(KEY_Y, true)
	ok("a second map asks before it moves anything", await _second_map())


func _second_map() -> bool:
	var before := JSON.stringify(edits.scenario.places)
	w.open_picker()
	await t._wait(0.3)
	await t.push(say("pick.roll"))
	await _choose_map()
	var asked: bool = w._sheet != null and JSON.stringify(edits.scenario.places) == before
	await _answer(say("begin.move_yes"))
	await t._wait(0.2)
	return asked and JSON.stringify(edits.scenario.places) != before


## The guided first mission, done as its card says, with the mouse and the keys. The ring has to be around what is pressed.
func _guided() -> void:
	await escape(3)
	await t.key(KEY_1, true)      # on the mission side, the guide rightly leaves out one press
	var g: RefCounted = w.guided
	t.game._latest = 0            # always the same first map, however many were rolled before: on some a wood or a river lies where this clicks
	w.make_new()
	await t._wait(0.1)
	for b in w._sheet.find_children("*", "Button", true, false):
		if b.get_meta("begin", "") == "guided":
			await t.click(b.get_global_rect().get_center())
	await t.key(KEY_ENTER)
	await t._wait(0.4)
	ok("the guide begins in the map picker", g.on and g._shown == ["map", "use"] and g._box.get_parent() == w._picker)
	await t.shot("82-guided-map")
	await _press_ring("use")
	await t._wait(0.3)
	ok("then it stands on the right", g._box.get_parent() != null and g._box.is_visible_in_tree() and not w.first_steps.is_wanted())
	await _press_ring("mission")
	if g._shown[1] == "layer":    # another row was open there before
		await _press_ring("layer")
	await t.shot("83-guided-tool")
	await _press_ring("tool")
	await look(0, 0, 1.6)
	await t.click(on(-80, 40))
	await t._wait(0.1)
	ok("the squad is there, and the enemy is next", g.next() == "theirs")
	await _press_ring("side")
	await t.click(on(80, 40))
	await t._wait(0.1)
	w.check()
	var called: Array = w.found.filter(func(f: Dictionary) -> bool: return not w.first_steps.covers(f)).map(func(f: Dictionary) -> String: return str(f.get("raw", f.text)))
	ok("nothing is called a problem yet: %s, %d left" % [called, w._left_in_mission()], called.is_empty() and w._left_in_mission() == 1)
	await _press_ring("layer")
	ok("the ring is around the large button, not around the small one beside it", g._target != null and w._mission_sheet.is_ancestor_of(g._target))
	await _press_ring("new")
	await t.shot("84-guided-goal")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("the first line of the list is a whole goal: %s" % [mission.entry(mission.ids("goals")[0])], g.next() == "trigger")
	var goal: String = mission.ids("goals")[0]
	var whole: Dictionary = mission.entry(goal).duplicate(true)
	mission.put(goal, {"do": "take", "text": "Take it"})
	await t._wait(0.1)
	ok("a goal without its place isn't done", g.next() == "goal")
	mission.put(goal, whole)
	await t._wait(0.1)
	await _press_ring("layer")
	ok("no word of a tool while none is in the hand", g._shown == ["trigger", "choose"])
	ok("the ring is around the enemy on the map", g._spot.has_point(on(80, 40)))
	desk.take_tool("groups", "rifles")
	await t._wait(0.1)
	ok("with one it says how to put it away", g._shown == ["trigger", "drop"] and not g._spot.has_area())
	await escape(1)
	await t.shot("84b-guided-enemy")
	await t.click(on(80, 40))
	await t._wait(0.1)
	ok("the enemy is chosen, and it asks for T", g._shown == ["trigger", "press"])
	await t.shot("85-guided-trigger")
	await t.key(KEY_T)
	await t._wait(0.05)
	await _take("lost half")
	await t._wait(0.05)
	await _take("somebody speaks")
	await t._wait(0.2)
	await t.write("They are leaving!")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("only playing is left, and it can be played", g.next() == "play" and w.files.to_play(edits.scenario).wrong.is_empty())
	ok("the ring is around Play it", g._target == w._play)
	await t.shot("86-guided-play")
	await t.key(KEY_Z, true)
	await t._wait(0.1)
	ok("a step that was taken back comes again", g.next() == "trigger")
	await t.key(KEY_Y, true)
	t.editor.hear({"m": "played", "text": "", "ended": true, "won": true, "seconds": 100.0, "never_ran": []})
	await t._wait(0.2)
	ok("after playing it says what else there is", g._shown[0] == "end")
	ok("first of all that players want to be told", g._shown[1] == "tell")
	await t.shot("87-guided-end")
	await t.push(say("next.do_tell"))
	await t._wait(0.1)
	ok("a button leads to the briefing, with the first line ready to write", desk.layer == "briefing" and mission.briefing().size() == 1 and w.get_viewport().gui_get_focus_owner() is TextEdit)
	desk.take_layer("groups")
	await t._wait(0.2)
	ok("left empty it goes again, so the mission can be played", mission.briefing().is_empty())
	desk.take_layer("briefing")
	await t._wait(0.1)
	edits.set_part(["briefing"], [{"who": "$command", "say": "Take the village."}])
	await t._wait(0.2)
	ok("once it is written, that is gone", g._shown == ["end", ""])
	await t.push(say("guided.read_on"))
	await t._wait(0.1)
	ok("and leads into the guide", w.handbook.is_open() and "next" in w.handbook.chapters[w.handbook.at].here)
	await escape()
	w.work_on(w.files.fresh("Another"), false)
	w._close_picker()
	await t._wait(0.1)
	ok("another mission ends it", not g.on and w._problem_box.visible)


func _press_ring(part: String) -> void:
	await t._wait(0.1)
	var g: RefCounted = w.guided
	ok("the ring shows what to press: %s" % ", ".join(g._shown), g._shown.size() == 2 and g._shown[1] == part and g._target != null and g._target.is_visible_in_tree())
	if g._target != null:
		await t.click(g._target.get_global_rect().get_center())
	await t._wait(0.1)


func _handbook() -> void:
	await escape(3)
	var book: RefCounted = w.handbook
	w.work_on(_example(), true)
	w._close_picker()
	await t._wait(0.2)
	var rows := []
	for work in w.GROUPS:
		for group in w.GROUPS[work]:
			rows.append_array(group[1])
	var open_at := rows + ["start", "picker", "guided", "walk", "next"]
	ok("every row on the left has its chapter", open_at.all(func(row: String) -> bool: return book.chapters.any(func(c: Dictionary) -> bool: return row in c.here)))
	ok("and only one", open_at.all(func(row: String) -> bool: return book.chapters.filter(func(c: Dictionary) -> bool: return row in c.here).size() == 1))
	ok("nothing of the way it is written is left", book.chapters.all(func(c: Dictionary) -> bool: return not c.blocks.is_empty() and c.blocks.all(func(b: Array) -> bool: return not b[1].contains("**") and not b[1].contains("](") and not b[1].begins_with(">") and not b[1].begins_with("#"))))
	await t.key(KEY_2, true)
	await layer("triggers")
	await t.key(KEY_F1)
	await t._wait(0.1)
	ok("F1 opens it where the maker is", book.is_open() and "triggers" in book.chapters[book.at].here)
	await t.shot("88-guide")
	var before := JSON.stringify(edits.scenario)
	await t.key(KEY_DELETE)
	await t.key(KEY_Z, true)
	ok("behind it nothing hears the keys", JSON.stringify(edits.scenario) == before)
	book._find.grab_focus()
	await t.write("counter-attack")
	await t._wait(0.1)
	ok("words are found in it", book._matching().size() in range(1, book.chapters.size()) and book.at in book._matching())
	await escape()
	ok("Escape closes it", not book.is_open())
	w.show_start()
	await t._wait(0.1)
	await t.key(KEY_F1)
	await t._wait(0.1)
	ok("on the first page it opens at the beginning", book.is_open() and "start" in book.chapters[book.at].here)
	await escape()
	ok("and leaves the first page as it was", w._empty != null and not book.is_open())
	await t.shot("89-first-page")


## A lost battle says first what lost it, and who was gone by then.
func _why_it_was_lost(log: Array, report: Dictionary) -> void:
	var before: Dictionary = {"m": "played", "text": "", "ended": false, "won": false, "seconds": 12.0, "never_ran": report.never_ran, "waited": w.last_try._waited.duplicate(true), "goals": report.goals, "log": log}
	var ours: String = mission.name_of(mission.ids("groups").filter(func(id: String) -> bool: return mission.leader(mission.entry(id)) == "player")[0])
	var theirs: String = mission.name_of(mission.ids("groups").filter(func(id: String) -> bool: return mission.is_enemy(mission.side_of(id)))[0])
	var place: String = mission.name_of(mission.ids("areas")[0])
	mission.add("goals", {"do": "hold", "place": place, "for": "1:00", "text": "Hold it"}, "held")
	mission.add("goals", {"do": "keep_alive", "group": ours, "text": "Live"}, "alive")
	mission.add("goals", {"do": "story", "text": "Be quick"}, "quick")
	var lost: Array = log.duplicate(true) + [{"t": 10.0, "event": "", "step": "goal", "text": "\"held\" is failed"},
		{"t": 11.0, "event": "too_early", "step": "fail", "text": "fail quick", "did": true}, {"t": 11.0, "event": "", "step": "goal", "text": "\"quick\" is failed"},
		{"t": 12.0, "event": "", "step": "goal", "text": "\"alive\" is failed"}, {"t": 12.0, "event": "", "step": "end", "text": "lost"}]
	w.hear(before.merged({"ended": true, "log": lost, "goals": {"held": "failed", "alive": "failed", "quick": "failed"}, "fell": {ours: [0, 8]}, "there": {"held": [theirs]}}, true))
	await t._wait(0.3)
	await t.shot("49-why-it-was-lost")
	var says: Array = w._details.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	for text in [say("last.because.alone_who", {"at": "0:10", "where": mission.title("places." + place), "who": mission.title("groups." + theirs)}), say("last.because.trigger", {"at": "0:11", "what": "Too early"}),
			say("last.because.dead", {"at": "0:12", "who": mission.title("groups." + ours)}), say("last.silent_lost")]:
		ok("a lost battle says: " + text, text in says)
	ok("and what it cost", says.any(func(l: String) -> bool: return l.begins_with(say("last.losses", {"fell": 8, "men": 8})) and l.contains(mission.title("groups." + ours))))
	for id in ["goals.held", "goals.alive", "goals.quick"]:
		mission.remove([id])
	w.hear(before)
	await t._wait(0.3)


## Two players against each other: what West gets for the town, East gets, too.
func _for_the_other_side() -> void:
	print("--- the same for the other side")
	var code: String = edits.scenario.map.code
	w.open_file(t.box.path_join("starters"), "a_town_for_two", true)
	await t._wait(0.5)
	edits.scenario.map.code = code
	await escape()
	w.set_work("mission")
	desk.take_layer("triggers")
	await t._wait(0.3)
	for one in [["west_tank", "Tank of West", "west", "first"], ["east_tank", "Tank 2", "east", "second"]]:
		mission.add("groups", {"name": one[1], "side": one[2], "units": ["rifles"], "at": one[2] + "_start", "seat": one[3], "waits": one[2] == "west"}, one[0])
	mission.add("goals", {"side": "west", "do": "hold", "place": "town", "for": "2:00", "text": "West holds the town with its tank", "group": "west_tank"}, "west_tank_goal")
	var once: String = mission.add("events", {"name": "West has the town, not East", "when": {"all": [{"holds": "town", "side": "west"}, {"not": {"holds": "town", "side": "east"}}]},
		"do": [{"send": "west_tank"}, {"card": "West gets a tank", "to": "first"}, {"start": "west_tank_goal"}, {"order": "west_squad", "do": "move", "place": "west_start"}, {"finish": "west_holds"}]}, "west_gets_a_tank")
	ok("the trigger is there", once != "")
	desk.choose([once])
	await t._wait(0.3)
	await t.push(say("same_for.open"))
	ok("the goal of West's tank goes along", w.same_for.of == "groups.west_tank" and "goals.west_tank_goal" in w.same_for.own)
	await t.push("Tank 2")
	await t._wait(0.1)
	await t.shot("47-for-the-other-side")
	await t.push(say("same_for.go_one"))
	await t._wait(0.3)
	var now: Variant = mission.entry(desk.chosen[0]) if desk.chosen.size() == 1 and desk.chosen[0] != once else {}
	ok("sides and roles are turned round", now.get("when") == {"all": [{"holds": "town", "side": "east"}, {"not": {"holds": "town", "side": "west"}}]} and now.do[0].send == "east_tank" and now.do[1].to == "second")
	ok("and so are the words", now.get("name") == "East has the town, not West" and mission.read(now.do[1].card) == "East gets a tank")
	var goal: Variant = mission.entry("goals." + str(now.do[2].start))
	ok("its goal is the other side's", goal != null and goal.side == "east" and goal.group == "east_tank" and mission.read(goal.text) == "East holds the town with its tank")
	ok("what is there for each side changes places", now.do[3].order == "east_squad" and now.do[3].place == "east_start" and now.do[4].finish == "east_holds")
	ok("its tank comes later, too", mission.entry("groups.east_tank").get("waits") == true)
	ok("nothing is wrong with them", w.found.filter(func(f: Dictionary) -> bool: return f.level == "error").is_empty())
	ok("West's own stays as it was", mission.entry(once).do[0].send == "west_tank" and mission.entry("goals.west_tank_goal").side == "west" and edits.scenario.sides.keys() == ["west", "east"])
	mission.add("events", {"name": "Seen by both", "when": {"after": "0:30"}, "do": [{"wait": "0:02"}, {"card": "Look"}]}, "seen_by_both")
	mission.add("talks", {"kind": "story", "lines": [{"who": "observer", "say": "Listen."}]}, "listen")
	mission.put_in("events.seen_by_both", "do.2", {"talk": "listen"})
	w._wait_check = 0.0
	await t._wait(0.6)
	for one in [["events.seen_by_both", 0, "everyone"], ["talks.listen", 2, "east"]]:
		var found: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id") == one[0] and str(f.get("raw")).contains("Every side gets this"))
		ok("a way out is offered for %s" % one[0], found.size() == 1 and w.mend.ways(found[0]).size() == 3)
		if found.size() == 1:
			w.mend.ways(found[0])[one[1]][1].call()
	ok("they say for whom it is: %s" % [mission.entry("events.seen_by_both")], mission.entry("events.seen_by_both").do[1].get("to") == "everyone" and mission.entry("talks.listen").get("heard_by") == "east")
	mission.remove(["events.seen_by_both", "talks.listen"])
	await _through_for_both()


func _through_for_both() -> void:
	mission.remove(mission.ids("goals").filter(func(id: String) -> bool: return id.contains("tank")) + mission.ids("triggers").filter(func(id: String) -> bool: return id.contains("tank")) + ["groups.west_tank", "groups.east_tank"])
	await t._wait(0.5)
	w.dry_run()
	await t._wait(0.3)
	for side in ["west", "east"]:
		w.dry.play_through("" if side == "west" else side)
		await _until(func() -> bool: return w.dry._ended, 30.0)
		await t._wait(0.3)
		ok("%s can win, and only its own men move: %s" % [side, w.dry._outcome], w.dry._is_won and w.dry.run.engine.report().winner == side
			and w.dry.plan.then.all(func(x: Dictionary) -> bool: return not x.has("walk") or mission.side_of("groups." + x.walk) == side))
	var idle := func() -> bool: return w.dry._shows.any(func(one: Dictionary) -> bool: return one.text.begins_with(say("dry.idle_nobody").get_slice("{", 0)))
	await _until(idle, 20.0)
	ok("nobody wins if neither does anything", idle.call())
	w.dry._shows.filter(func(one: Dictionary) -> bool: return one.get("button") == say("dry.speak"))[0].does.call()
	await t._wait(0.2)
	await t.write("The mill is empty.")
	await t.key(KEY_ENTER)
	await t._wait(0.5)
	ok("it says for whom that is", edits.scenario.talks.values().any(func(e: Dictionary) -> bool: return mission.read(e.lines[0].say) == "The mill is empty." and e.get("heard_by") in ["east", "everyone"]))
	ok("so nobody is warned of it", not w.found.any(func(f: Dictionary) -> bool: return f.text.contains(say("problem.both_see"))))


## A long mission: choose several triggers, order and folders, and "The same for others".
func _long_mission() -> void:
	print("--- a long mission")
	w.open_file(t.box.path_join("examples/side_by_side"), "nine_loads", true)
	# Its makers put everything into folders. Here that is still to be done.
	for part in ["events", "own_steps"]:
		for e: Dictionary in edits.scenario[part].values():
			e.erase("folder")
	await t._wait(0.5)
	w.set_work("mission")
	await t._wait(0.3)
	desk.take_layer("triggers")
	await t._wait(0.3)
	var every: RefCounted = w._mission_sheet.now()._every
	var row := func(id: String) -> Rect2: return every._rows.filter(func(r: Dictionary) -> bool: return r.id == id)[0].row.get_global_rect()
	var trucks := ["events.truck_1_loads", "events.truck_1_unloads", "events.truck_1_is_lost"]
	var all: Array = mission.ids("triggers")
	ok("the mission is one with trucks", trucks.all(func(id: String) -> bool: return id in all) and all.size() > every.SEARCH_FROM)

	# What the makers of the mission wrote by hand for truck 2 has to come out again.
	var was := {}
	for id in ["events.truck_2_loads", "events.truck_2_unloads", "events.truck_2_is_lost", "values.truck_2_full"]:
		was[id] = mission.entry(id).duplicate(true)
	mission.remove(was.keys())
	await t._wait(0.3)
	desk.choose(trucks)
	await t._wait(0.3)
	await t.push(say("same_for.open"))
	ok("what is named most is offered first, and its switch with it", w.same_for.of == "groups.truck_1" and w.same_for.own == ["values.truck_1_full"])
	await t.push(mission.title("groups.truck_2"))
	await t._wait(0.1)
	await t.shot("47-the-same-for-others")
	await t.push(say("same_for.go", {"count": 3}))
	await t._wait(0.3)
	ok("the same for truck 2 is what was written by hand", was.keys().all(func(id: String) -> bool:
		var now: Variant = mission.entry(id)
		if now == null:
			return false
		now = now.duplicate(true)
		var before: Dictionary = was[id].duplicate(true)
		now.erase("name")
		before.erase("name")
		return JSON.stringify(now) == JSON.stringify(before)))
	ok("they are chosen, and stand behind the others", desk.chosen.size() == 3 and mission.ids("triggers").find(desk.chosen[0]) == mission.ids("triggers").find(trucks[2]) + 1)
	ok("nothing is wrong with them", w.found.filter(func(f: Dictionary) -> bool: return f.level == "error").is_empty())
	desk.edits.undo()
	ok("one step back takes them away", was.keys().all(func(id: String) -> bool: return mission.entry(id) == null))
	desk.edits.undo()
	ok("a name inside another one stays", w.same_for.with_name("truck_1 truck_10 Truck_1", "truck_1", "x") == "x truck_10 x" and w.same_for.with_name("Truck 1 is lost", "Truck 1", "Truck 2") == "Truck 2 is lost")

	# With the mouse: Shift takes all between, a drag moves them.
	desk.choose([])
	await t._wait(0.3)
	w.choose_up_to(trucks[0])
	w.choose_up_to(trucks[2])
	await t._wait(0.3)
	ok("Shift chooses all between", desk.chosen.size() == 3 and trucks.all(func(id: String) -> bool: return id in desk.chosen))
	mission.put_in_folder(trucks, "Trucks")
	await t._wait(0.3)
	var loads := "events.truck_2_loads"
	var to: Rect2 = row.call(trucks[1])
	await t.drag([row.call(loads).position + Vector2(60, 12), Vector2(to.get_center().x, to.position.y + 2)])
	await t._wait(0.3)
	ok("a drag moves a trigger between two others, into their folder", mission.folder(loads) == "Trucks" and mission.ids("triggers").filter(func(id: String) -> bool: return mission.folder(id) == "Trucks") == [trucks[0], loads, trucks[1], trucks[2]])
	desk.edits.undo()
	await t._wait(0.2)
	ok("and one step back undoes it", mission.folder(loads) == "" and mission.ids("triggers") == all)
	await t.click(every._rows[0].row.get_global_rect().get_center())
	await t._wait(0.2)
	ok("a folder can be closed", every._rows.filter(func(r: Dictionary) -> bool: return r.folder == "Trucks").size() == 1)
	await t.click(every._rows[0].row.get_global_rect().get_center())
	await t._wait(0.2)
	every._wanted = "truck 1 lost"
	every._fill_rows()
	var found: Array = every._rows.filter(func(r: Dictionary) -> bool: return r.id != "").map(func(r: Dictionary) -> String: return r.id)
	ok("words find triggers", trucks[2] in found and not "events.opening" in found and found.size() < all.size())
	every._wanted = ""
	every._fill_rows()
	await t._wait(0.2)
	await t.shot("48-long-mission")
	await t.click(row.call(trucks[0]).get_center())
	await t._wait(0.3)
	ok("a click opens one", w._mission_sheet.id == trucks[0])

	# After a battle: what ran, and when. The story engine itself writes what the battle would.
	desk.choose([])
	mission.add("events", {"name": "Too early", "when": {"after": "0:03"}, "do": [{"order": "rush", "do": "move", "place": "north"}]}, "too_early")
	mission.add("events", {"name": "Much later", "when": {"after": "9:00"}, "do": [{"end": "lost"}]}, "much_later")
	await t._wait(0.3)
	w.dry_run()
	w.dry.go_to(12.0)
	await _until(func() -> bool: return not w.dry.is_working())
	var log: Array = w.dry.run.engine.what_happened().duplicate(true)
	var report: Dictionary = w.dry.run.engine.report()
	var waited := {}
	for n in report.never_ran:
		waited[n] = w.dry.run.engine.why_not(n)
	w.leave_dry_run()
	desk.choose([])
	w.set_work("mission")
	w.hear({"m": "played", "text": "", "ended": false, "won": false, "seconds": 12.0, "never_ran": report.never_ran, "waited": waited, "goals": report.goals, "log": log})
	await t._wait(0.3)
	await t.shot("48-last-try")
	var on_right: Array = w._details.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	ok("on the right stands what never ran, and why: %s" % [w.last_try.why("much_later")], w.last_try.why("much_later").size() == 1 and say("last.silent_left") in on_right and on_right.any(func(l: String) -> bool: return l.contains("9:00") and l.contains("0:12") or l == w.last_try.why(report.never_ran[0])[0]))
	await _why_it_was_lost(log, report)
	desk.choose(["events.much_later"])
	await t._wait(0.2)
	ok("and beside the trigger itself", w._details.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == say("last.never_here")))
	desk.choose([])
	desk.take_layer("triggers") if desk.has_method("set_layer") else await layer("triggers")
	await t._wait(0.3)
	ok("the list of triggers says which ran and which didn't", w.last_try.of("events.too_early") == say("last.once", {"at": "0:03"}) and w.last_try.never_ran("events.much_later") and not w.last_try.never_ran("events.opening"))
	await t.shot("49-which-ran")
	await t.push(say("last.open"))
	await t._wait(0.2)
	await t.shot("50-what-happened")
	var lines: Array = w.last_try.lines()
	ok("what happened is told in order, in the maker's words", lines.size() > 1 and lines.any(func(l: Dictionary) -> bool: return l.text == "Too early") and range(1, lines.size()).all(func(i: int) -> bool: return lines[i].t >= lines[i - 1].t) and not lines.any(func(l: Dictionary) -> bool: return l.text.contains("map.last")))
	await t.click(w._sheet.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Too early")[0].get_global_rect().get_center())
	await t._wait(0.2)
	ok("and leads to the trigger", w._sheet == null and desk.chosen == ["events.too_early"])
	desk.choose(["events.too_early"])
	mission.call_it("events.too_early", "Too late")
	ok("also under another name", mission.entry("events.too_late") != null and not w.last_try.never_ran("events.too_late"))


## One man with a name, guards who walk round and round, and "Free somebody": a rescue from three clicks on an empty map.
func _trucks_home() -> void:
	w.work_on(w.files.fresh("Convoy"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	mission.add("groups", {"name": "Trucks", "side": "west", "seat": "first", "units": ["truck", "truck", "truck"], "at": [-150, 0]}, "trucks")
	mission.add("groups", {"name": "Guards", "side": "west", "seat": "first", "units": ["rifles"], "at": [-150, 40]}, "guards")
	mission.add("groups", {"name": "Enemy rifle squad", "side": "east", "units": ["rifles"], "at": [140, 40]}, "foe")
	await look(0, 0, 1.0)
	desk.choose(["groups.trucks"])
	desk.take_tool("groups", "truck")
	desk.choose(["groups.trucks"])
	await t._wait(0.2)
	w._details.mission_details._new_person()
	await t._wait(0.2)
	w.check()
	ok("somebody with trucks is a man of their own, and no unit is in the hand any more: %s" % [w.found], desk.tool.layer == "" and mission.part_of(desk.chosen[0]) == "people" and not w.found.any(func(f: Dictionary) -> bool: return f.get("id", "") == "groups.trucks") and w._hint.text == say("hint.person"))
	mission.edits.undo()
	mission.add("people", {"name": "Dr. Weil", "side": "west", "soldier": true}, "weil")
	mission.add("groups", {"side": "west", "seat": "first", "units": ["medic"], "people": ["weil"], "at": [-150, 80]}, "medic")
	w.quick.ask_goal()
	await t._wait(0.1)
	await t.write("Weil")
	await t._wait(0.1)
	ok("somebody with a name can be brought somewhere under that name: %s" % [w.blank._shown.map(func(one: Array) -> String: return str(one[1]))], w.blank._shown.any(func(one: Array) -> bool: return one[1] == say("goal.bring_on_map", {"who": "Dr. Weil"})))
	await escape()
	mission.edits.undo()
	mission.edits.undo()
	w.quick.ask_goal()
	await t._wait(0.1)
	ok("bringing the trucks somewhere is the first thing in the list", str(w.blank._shown[0][1]).contains("the trucks"))
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.click(on(200, -120))
	await t._wait(0.2)
	var goal: Dictionary = mission.entry(mission.ids("goals")[0])
	ok("the goal knows whom and where: %s" % [goal.text], goal["do"] == "reach" and goal.group == "trucks" and goal.share == "all" and goal.text.begins_with("Bring the trucks to "))
	ok("with a trigger for the case that they are lost", mission.ids("triggers").map(mission.entry).any(func(e: Dictionary) -> bool: return e.when == {"gone": "trucks"} and e.do[0].has("fail")))
	ok("which isn't yet what happens in the mission", not w.first_steps.is_done("trigger"))
	w.check()
	ok("so nothing is a dead end", w.quick.dead_ends().is_empty())
	mission.remove([mission.ids("triggers")[0]])
	w.check()
	var said: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("raw") == w.mend.DEAD_END)
	ok("without it the list of problems says so: %s" % [said.map(func(f: Dictionary) -> String: return f.text)], said.size() == 1)
	var ways: Array = w.mend.ways(said[0])
	ok("and one press mends it", ways.size() == 1)
	ways[0][1].call()
	ok("done", w.quick.dead_ends().is_empty() and mission.ids("triggers").size() == 1)
	desk.choose([])
	await t.key(KEY_T)
	await t._wait(0.1)
	ok("T with nothing chosen asks what happens", w.blank.is_open() and w.blank._all[0][1] == say("when.opening"))
	await _take("ambush")
	await t._wait(0.2)
	ok("the only enemy lies in wait, on the land around them: %s" % [w.ready_made.values], w.ready_made.is_open() and w.ready_made.values.groups == ["foe"] and not w.ready_made._go.disabled)
	await t.shot("38-ambush")
	await t.push(say("ready.go"))
	await t._wait(0.2)
	var trap: Dictionary = mission.entry(mission.ids("triggers")[-1])
	var land: Dictionary = mission.entry("places.%s" % trap.when.enters)
	ok("whoever comes near them is attacked there: %s" % [land], trap.when.who == "west" and JSON.stringify(land.at) in ["[140,40]", "[140.0,40.0]"] and trap["do"][0].place == trap.when.enters and mission.entry("groups.foe").order.quiet)
	w.check()
	ok("without a problem", w._errors_in(w._mission_found()) == 0)
	var never: Array = mission.ids("triggers").map(mission.name_of)
	var fails: String = never[0]
	w.hear({"m": "played", "text": "", "ended": true, "won": true, "seconds": 200.0, "never_ran": never})
	await t._wait(0.2)
	ok("after a victory nobody hears that nothing failed", not fails in w.last_try.silent() and w.last_try.silent().size() == 1 and not w._toast_text.text.contains(mission.title("events." + fails)))
	w.hear({"m": "played", "text": "", "ended": true, "won": false, "seconds": 200.0, "never_ran": never})
	await t._wait(0.2)
	ok("and a defeat says only that", w._toast_text.text == say("play.lost", {"time": "3:20"}))
	w.last_try.forget()
	for folder in t.editor.examples:
		for one in w.files.in_folders([folder]):
			w.open_file(folder, one.name, true)
			await t._wait(0.05)
			ok("%s has no dead end %s" % [one.name, w.quick.dead_ends()], w.quick.dead_ends().is_empty())


func _a_rescue() -> void:
	print("--- a rescue")
	await _trucks_home()
	w.work_on(w.files.fresh("Rescue"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	desk.take_layer("groups")
	await look(0, 0, 1.6)
	mission.add("groups", {"name": "Scouts", "side": "west", "seat": "first", "units": ["recon"], "at": [-150, 0]}, "scouts")
	await t.click(on(60, -40), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	await t.push(say("here.units", {"side": "West"}))
	await t._wait(0.1)
	await t.write("prisoner")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.write("Doctor Hale")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var hale: String = desk.chosen[0] if desk.chosen.size() == 1 else ""
	ok("one man with a name, in a group called like him", mission.part_of(hale) == "groups" and mission.entry(hale).units == ["rifles:1"] and mission.entry(hale).name == "Doctor Hale" and mission.entry("people.doctor_hale").soldier)
	edits.undo()
	ok("in one step", mission.ids("people").is_empty() and mission.ids("groups") == ["groups.scouts"])
	edits.redo()

	mission.add("groups", {"name": "Guards", "side": "east", "owner": "story", "units": ["rifles"], "at": [40, 0]}, "guards")
	desk.choose(["groups.guards"])
	await t._wait(0.1)
	for at in [Vector2(40, 60), Vector2(110, 60), Vector2(110, 0)]:
		await t.click(on(at.x, at.y), MOUSE_BUTTON_RIGHT, true)
		await t._wait(0.1)
	ok("three places are a way with an end", w.quick.can_go_round("groups.guards") and w.quick.way_of("groups.guards").size() == 3)
	var before := JSON.stringify(edits.scenario)
	await t.click(on(40, 60), MOUSE_BUTTON_RIGHT, true)
	await t._wait(0.2)
	ok("the first one once more closes it", w.quick.goes_round("groups.guards") and w.quick.way_of("groups.guards")[-1].place == w.quick.way_of("groups.guards")[0].place)
	await t.click(on(-60, 60), MOUSE_BUTTON_RIGHT, true)
	await t._wait(0.1)
	ok("nothing can come after it", w.quick.way_of("groups.guards").size() == 4)
	await t.push(say("group.round"))
	await t._wait(0.1)
	ok("and it can be switched off", not w.quick.goes_round("groups.guards") and JSON.stringify(edits.scenario) == before)
	await t.push(say("group.round"))
	await t._wait(0.1)

	desk.choose([hale])
	await t._wait(0.1)
	mission.add("places", {"name": "Boat", "at": [-150, 90], "radius": 20}, "boat")
	w.ready_made.open("rescue")
	ok("the person comes from the group", w.ready_made.values.person == "doctor_hale")
	w.ready_made.values["place"] = "boat"
	w.ready_made._fill()
	await t._wait(0.1)
	await t.shot("51-a-rescue")
	await t.push(say("ready.go"))
	w._wait_check = 0.0
	await t._wait(0.5)
	ok("that is a whole mission", w.found.filter(func(f: Dictionary) -> bool: return f.level == "error").is_empty() and mission.ids("goals").size() == 3 and mission.entry(hale).owner == "frozen" and mission.entry(hale).prisoner == true)
	await t.shot("52-a-rescue-on-the-map")
	w.dry_run()
	w.dry.go_to(300.0)
	await _until(func() -> bool: return not w.dry.is_working())
	ok("the guards go on walking", w.dry.run.engine.report().events.guards_the_way > 2)
	w.dry.let({"at": "5:00", "put": "scouts", "place": "near_doctor_hale"})
	w.dry.go_to(310.0)
	await _until(func() -> bool: return not w.dry.is_working())
	ok("he is free as soon as they are with him", w.dry.run.engine.report().goals.free_doctor_hale == "done" and w.dry.run.engine.report().goals.bring_doctor_hale == "open")
	w.dry.let({"at": "5:10", "put": mission.name_of(hale), "place": "boat"})
	w.dry.go_to(320.0)
	await _until(func() -> bool: return not w.dry.is_working())
	ok("and at the boat it is won", w.dry.run.engine.report().result == "won")
	w.leave_dry_run()
	await _prisoner_first()


## The same from the other end: the prisoner stands there before anybody could free him, and G knows what he is for.
func _prisoner_first() -> void:
	w.work_on(w.files.fresh("Prisoner"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("map")
	await t._wait(0.3)
	await look(0, 0, 1.6)
	await t.click(on(60, -40), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	await t.push(say("here.units", {"side": "West"}))
	await t._wait(0.1)
	ok("soldiers are offered on the side of the map, too", desk.work == "mission")
	await t.write("prisoner")
	await t.key(KEY_ENTER)
	await t._wait(0.1)
	await t.write("Keller")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var keller: String = desk.chosen[0]
	mission.add("places", {"name": "Boat", "at": [-150, 90], "radius": 20}, "boat")
	await t.key(KEY_T)
	await t._wait(0.1)
	var rows: Array = w.blank._shown.map(func(one: Variant) -> String: return str(one))
	ok("T says first that he can be freed, and nothing about half of him", rows[0].contains(say("goal.this.rescue")) and not rows.any(func(one: String) -> bool: return one.contains(say("when.half"))))
	await t.key(KEY_ESCAPE)
	await t.key(KEY_G)
	await t._wait(0.1)
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("and so does G", w.ready_made.which == "rescue" and w.ready_made.values.person == "keller")
	w.ready_made.values["place"] = "boat"
	w.ready_made._fill()
	await t._wait(0.1)
	await t.push(say("ready.go"))
	await t._wait(0.3)
	ok("it works before the player has anybody", mission.ids("goals").size() == 3 and mission.title("places.near_keller") == say("ready.rescue.near", {"who": "Keller"}))
	desk.side = "east"
	desk.take_tool("groups", "rifles")
	await t.click(on(80, 0))
	await t._wait(0.2)
	var guards: String = desk.chosen[0]
	ok("an enemy beside him guards him: %s %s" % [mission.entry(guards), mission.entry(keller)], mission.acts(mission.entry(guards)) == "defend" and guards != keller)
	await t.click(on(-200, -90))
	await t._wait(0.2)
	ok("one further away does what enemies do", mission.acts(mission.entry(desk.chosen[0])) == "hunt")
	edits.undo()
	edits.undo()
	ok("both are one step each", mission.ids("groups") == [keller] and mission.ids("areas").size() == 2)
	desk.side = "west"
	desk.take_tool("groups", "rifles")
	await t.click(on(-150, 0))
	await t._wait(0.2)
	var squad: String = mission.name_of(desk.chosen[0])
	await escape(2)
	w.dry_run()
	w.dry.let({"at": "0:10", "put": squad, "place": "near_keller"})
	w.dry.go_to(20.0)
	await _until(func() -> bool: return not w.dry.is_working())
	ok("who comes later frees him, too", w.dry.run.engine.report().goals.free_keller == "done")
	w.leave_dry_run()
	desk.choose([])
	var hunter: String = mission.add("groups", {"name": "Garrison", "side": "east", "units": ["rifles"], "at": [-140, 95]}, "garrison")
	var take: String = mission.add("goals", {"do": "take", "place": "boat", "text": "Take the boat"}, "take")
	w.choose_thing(take)
	await t._wait(0.2)
	await t.push(say("acts.let_stay"))
	ok("a goal to take a place keeps its defenders there", mission.acts(mission.entry(hunter)) == "defend" and mission.entry(hunter).order.place == "boat")



## A mission in steps: one goal opens after the other, and what happens at each of them stands with it.
func _goal_after_goal() -> void:
	print("--- goal after goal")
	w.work_on(w.files.fresh("Steps"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	await t._wait(0.1)
	mission.add("places", {"name": "Bridge", "at": [0, 0], "radius": 40}, "bridge")
	mission.add("goals", {"do": "take", "place": "bridge", "text": "Take the bridge"}, "take")
	mission.add("goals", {"do": "survive", "for": "5:00", "text": "Survive"}, "survive")
	w.choose_thing("goals.take")
	await t._wait(0.2)
	await t.key(KEY_G)
	await t.write("hold bridge")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var hold: String = desk.chosen[0]
	ok("G on a goal makes the one that comes after it", mission.entry(hold).get("do") == "hold" and mission.entry(hold).get("after") == "take" and not mission.entry(hold).get("waits", false))
	ok("and it stands further in", w._mission_sheet._sheets._depth(hold) == 1 and w._mission_sheet._sheets._depth("goals.take") == 0)
	ok("right behind it", mission.ids("goals") == ["goals.take", hold, "goals.survive"])
	await t.push(say("menu.down"))
	await t._wait(0.2)
	ok("goals change places", mission.ids("goals") == ["goals.take", "goals.survive", hold])
	edits.undo()
	ok("in one step", mission.ids("goals")[-1] == "goals.survive")

	w.choose_thing("goals.take")
	await t._wait(0.2)
	await t.push(say("goal.when_done"))
	await t._wait(0.1)
	await t.write("somebody speaks")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.write("Now hold it!")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var made: Dictionary = mission.entry(mission.ids("triggers")[0]) if not mission.ids("triggers").is_empty() else {}
	ok("what happens once it is reached", made.get("when") == {"done": "take"} and made.get("do", [{}])[0].has("talk"))
	ok("somebody far away says it, because nobody is there yet", mission.ids("people").size() == 1 and mission.all_of("talks").values()[0].lines[0].who == mission.name_of(mission.ids("people")[0]))
	w.choose_thing("goals.take")
	await t._wait(0.2)
	ok("the page of goals tells it", w._mission_sheet._sheets.find_children("*", "RichTextLabel", true, false).any(func(l: RichTextLabel) -> bool: return l.get_parsed_text().contains("Now hold it")))
	await t.shot("53-goal-after-goal")
	mission.change("goals.take", {"after": mission.name_of(hold)})
	await t._wait(0.2)
	ok("two that wait for each other don't hang it", w._mission_sheet._sheets._depth("goals.take") == 1)


## What mends a problem with one click: each way takes away exactly the problem it stands under.
func _mended() -> void:
	print("--- mended with one click")
	w.work_on(w.files.fresh("Mended"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	desk.take_layer("groups")
	mission.add("people", {"name": "Ann", "side": "west"}, "ann")
	mission.add("people", {"name": "Riker", "side": "east", "soldier": true}, "riker")
	mission.add("groups", {"name": "Squad", "side": "west", "owner": "ai", "units": ["rifles"], "at": [-100, 0], "people": ["riker"], "colour": "red"}, "squad")
	mission.add("groups", {"name": "Late", "side": "east", "units": ["rifles"], "at": [100, 0], "waits": true}, "late")
	mission.add("groups", {"name": "Early", "side": "east", "units": ["rifles"], "at": [100, 50]}, "early")
	mission.add("goals", {"do": "destroy", "group": "early", "text": "Destroy them", "waits": true}, "destroy")
	mission.add("endings", {"result": "won", "title": "Traded"}, "traded")
	mission.add("talks", {"kind": "story", "lines": [{"who": "riker", "say": "Here they come."}]}, "come")
	mission.add("talks", {"kind": "story", "lines": []}, "empty")
	mission.add("events", {"name": "Send", "when": {"after": "0:30"}, "do": [{"send": "early"}, {"talk": "come"}], "off": true}, "send")
	var shown := {}
	w._wait_check = 0.0
	await t._wait(0.5)
	for f in w.found:
		for way in w.mend.ways(f):
			shown[way[0]] = f.raw
	print("   ", shown.keys())
	await t.shot("54-mended")
	var wanted := [say("mend.there_at_once"), say("mend.comes_later"), say("mend.goal_at_once"), say("mend.delete"), say("mend.turn_on"), say("mend.cannot_die", {"who": "Riker"}), say("mend.change_side", {"who": "Riker", "side": "West"}),
		say("mend.take_out"), say("mend.lead_them", {"side": "West"}), say("mend.first_line")]
	for text in wanted:
		ok("there is a way: " + text, shown.has(text))
		var raw := str(shown.get(text, ""))
		var ways: Array = []
		for f in w.found:
			if f.get("raw", "") == raw:
				ways += w.mend.ways(f).filter(func(way: Array) -> bool: return way[0] == text)
		if ways.is_empty():
			continue
		ways[0][1].call()
		w._wait_check = 0.0
		await t._wait(0.45)
		ok("and it mends it", not w.found.any(func(f: Dictionary) -> bool: return f.get("raw", "") == raw))
		if text == say("mend.there_at_once"):
			edits.undo()
			w._wait_check = 0.0
			await t._wait(0.45)
			ok("in one step", w.found.any(func(f: Dictionary) -> bool: return f.get("raw", "") == raw))
	var again: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("raw", "")).contains("waits, but no event ever sends"))
	w.mend.ways(again[0])[2][1].call()
	w._wait_check = 0.0
	await t._wait(0.45)
	ok("a trigger for those who wait, whole from the start", desk.chosen.size() == 1 and mission.entry(desk.chosen[0]).do == [{"send": "late"}] and not w.found.any(func(f: Dictionary) -> bool: return str(f.get("raw", "")).contains("no event ever sends")))


## Something was deleted that others name: another one everywhere, or they go, too. Also in a saved test.
func _gone_mended() -> void:
	print("--- mending what names something that is gone")
	w.work_on(w.files.fresh("Gone"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	mission.add("groups", {"name": "Guards", "side": "east", "units": ["rifles"], "at": [100, 0]}, "guards")
	mission.add("groups", {"name": "Raiders", "side": "east", "units": ["rifles"], "at": [100, 50]}, "raiders")
	mission.add("events", {"name": "Fall back", "when": {"gone": "guards"}, "do": [{"order": "guards", "do": "hold"}, {"end": "won"}]}, "fall_back")
	mission.add("events", {"name": "Lamp", "when": {"value": "lamp"}, "do": [{"set": "lamp", "to": false}, {"end": "lost"}]}, "lamp")
	w.tests.keep("sweep", {"scenario": "gone", "minutes": 2, "then": [{"at": "0:10", "kill": "guards"}, {"at": "0:20", "kill": "raiders"}], "expect": {"ran": ["fall_back", "nowhere"]}})
	w.tests_changed()
	mission.change("groups.guards", {})
	edits.set_part(["groups", "guards"], null)
	var about := func(text: String) -> Array: return w.found.filter(func(f: Dictionary) -> bool: return str(f.get("text", "")).contains(text))
	var press := func(f: Dictionary, words: String) -> bool:
		for way in w.mend.ways(f):
			if way[0].begins_with(words):
				way[1].call()
				return true
		return false
	ok("a group that is gone is a problem", await _until(func() -> bool: return not about.call("“guards”").is_empty()))
	ok("a switch is offered where one was asked for", w.found.any(func(f: Dictionary) -> bool: return w.mend.ways(f).any(func(way: Array) -> bool: return way[0] == say("mend.make_switch", {"name": "lamp"}))))
	ok("another one can be chosen", press.call(about.call("“guards”")[0], say("mend.another")))
	await t._wait(0.2)
	await t.write("Raiders")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("it takes the place everywhere", mission.entry("events.fall_back").when == {"gone": "raiders"} and mission.entry("events.fall_back").do[0].order == "raiders")
	w.undo()
	ok("in one step back", mission.entry("events.fall_back").when == {"gone": "guards"} and mission.entry("events.fall_back").do[0].order == "guards")
	w._wait_check = 0.0
	await t._wait(0.5)
	await t.shot("54-gone")
	ok("or what names it goes, too", not about.call("“guards”").is_empty() and press.call(about.call("“guards”")[0], "Take out"))
	await t._wait(0.5)
	mission.add("people", {"name": "The pilot", "side": "west"}, "pilot")
	mission.add("groups", {"name": "Pilot", "side": "west", "units": [], "at": [0, 60], "people": ["pilot"], "owner": "story"}, "pilot_group")
	w._wait_check = 0.0
	await t._wait(0.5)
	var empty: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id", "") == "groups.pilot_group")
	ok("somebody alone in a group is one man, with one click", empty.any(func(f: Dictionary) -> bool: return press.call(f, say("mend.alone"))) and mission.entry("groups.pilot_group").units == ["rifles:1"] and mission.entry("people.pilot").soldier)
	mission.add("groups", {"name": "Search", "side": "west", "units": ["rifles"], "at": [0, 0], "seat": "first"}, "search")
	mission.add("places", {"name": "Home", "at": [-100, 0], "radius": 30}, "home")
	mission.add("goals", {"do": "reach", "group": "pilot_group", "place": "home", "text": "Home"}, "home_goal")
	ok("a goal for somebody who can be lost says so", w.quick.dead_ends() == ["goals.home_goal"])
	mission.add("goals", {"do": "keep_alive", "person": "pilot", "text": "Alive"}, "alive")
	ok("but not if their death loses the mission already", w.quick.dead_ends().is_empty())
	mission.remove(["goals.home_goal", "goals.alive", "groups.search", "groups.pilot_group", "people.pilot"])
	ok("and nothing names it any more", about.call("“guards”").is_empty())
	mission.add("values", {"type": "switch", "start": false}, "lamp")
	mission.add("events", {"name": "Fall back", "when": {"gone": "raiders"}, "do": [{"end": "won"}]}, "fall_back")
	w._wait_check = 0.0
	ok("the saved test says it in plain words", await _until(func() -> bool: return w.found.any(func(f: Dictionary) -> bool: return f.get("test") == "sweep" and f.text.contains("isn't there any more") and not f.text.contains("[")), 12.0))
	var test: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("test") == "sweep")
	ok("and what is gone comes out of it", not test.is_empty() and press.call(test[0], say("mend.out_of_test")) and w.tests.plans.sweep.then == [{"at": "0:20", "kill": "raiders"}] and w.tests.plans.sweep.expect.ran == ["fall_back"])


## The rest of the list: every problem says what happens to players, and most have a button that mends it.
func _advised() -> void:
	print("--- problems as advice")
	w.work_on(w.files.fresh("Advice"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	desk.take_layer("groups")
	edits.set_part(["stages"], ["first", "second"])
	mission.add("people", {"name": "Ann", "side": "west"}, "ann")
	mission.add("people", {"name": "Bo", "side": "west", "skill": "veteran"}, "bo")
	mission.add("groups", {"name": "Squad", "side": "west", "seat": "first", "units": ["rifles"], "at": [-100, 0], "people": ["ann"]}, "squad")
	mission.add("groups", {"name": "Guards", "side": "east", "owner": "story", "units": ["rifles"], "at": [100, 0]}, "guards")
	mission.add("places", {"name": "Bridge", "at": [0, 0], "radius": 40}, "bridge")
	mission.add("places", {"name": "Round", "path": [[0, 0], [50, 50]]}, "round")
	mission.add("values", {"type": "number", "start": 0}, "left")
	mission.add("goals", {"do": "story", "text": "Find out"}, "find_out")
	mission.add("goals", {"do": "story", "unless_failed": true, "text": "Stay unseen"}, "unseen")
	mission.add("talks", {"kind": "story", "lines": [{"who": "ann", "say": "Only {shots} shots left."}], "then_ask": {"text": "Go on?", "within": "0:30", "choices": []}}, "asks")
	mission.add("events", {"name": "Early", "when": {"after": "0:10"}, "do": [{"talk": "asks"}]}, "early")
	mission.add("talks", {"kind": "story", "lines": [{"who": "ann", "say": "Now what?"}], "then_ask": {"text": "Wait?", "within": "0:30", "choices": [{"say": "Wait"}, {"say": "Go", "otherwise": true}]}}, "unheard")
	mission.add("events", {"name": "Unheard", "when": {"after": "0:20"}, "do": [{"talk": "unheard"}]}, "unheard")
	mission.add("events", {"name": "Too late", "when": {"after": "9:00", "since": "early"}, "do": [{"end": "lost"}]}, "too_late")
	mission.add("events", {"name": "Early", "when": {"after": "0:05"}, "do": [{"set": "left", "to": 0}]}, "quietly")
	mission.change("events.too_late", {"when": {"after": "9:00", "since": "quietly"}})
	mission.add("events", {"name": "Nothing", "when": {"after": "0:30"}, "do": []}, "nothing")
	mission.add("events", {"name": "Whenever", "do": [{"say_nothing": 1}]}, "whenever")
	mission.add("events", {"name": "Again", "when": {"enters": "bridge", "who": "west"}, "do": [{"wait_until": {"gone": "guards"}}], "repeat": {}}, "again")
	mission.add("events", {"name": "Walk", "when": {"ran_out": "left"}, "do": [{"order": "guards", "do": "patrol", "along": "round", "and_wait": true}, {"order": "guards", "do": "move"}]}, "walk")
	mission.add("events", {"name": "Dead", "when": {"dead": "bo"}, "do": [{"set": "left", "to": 1}]}, "dead")
	w._wait_check = 0.0
	await t._wait(0.5)
	var plain := true
	for f in w.found:
		if f.text == w._in_our_words("") or w.advice.on(f.raw).is_empty():
			plain = false
			print("     no advice for: ", f.raw)
	ok("the checker's own words are nowhere", plain)
	await t.shot("57-advice")
	var offered := {}
	for f in w.found:
		for way in w.mend.ways(f):
			offered[way[0]] = f.raw
	print("    ", offered.keys())
	for key in [["choose_when"], ["choose_step"], ["choose_now"], ["rest"], ["only_once"], ["rounds"], ["dont_wait"], ["trigger_finishes"], ["trigger_fails"], ["counts_down"], ["add_answers"],
			["make_value", {"name": "shots"}], ["into_group", {"who": "Bo"}], ["soldier", {"who": "Bo"}], ["soldier", {"who": "Ann"}], ["take_out"], ["show_time"], ["follows", {"answer": "Wait"}]]:
		ok("there is a button for " + key[0], offered.has(say("mend." + key[0], key[1] if key.size() > 1 else {})))
	# Those that are done with the click itself.
	for key in [["rest"], ["give_up"], ["rounds"], ["counts_down"], ["add_answers"], ["make_value", {"name": "shots"}], ["soldier", {"who": "Ann"}], ["take_out"]]:
		var text := say("mend." + key[0], key[1] if key.size() > 1 else {})
		var before := {}
		for f in w.found:
			for way in w.mend.ways(f):
				if way[0] == text and before.is_empty():
					before = f
					way[1].call()
		w._wait_check = 0.0
		await t._wait(0.45)
		ok("and it mends it: " + text, not before.is_empty() and not w.found.any(func(f: Dictionary) -> bool: return f.get("raw") == before.raw and f.get("id") == before.get("id")))
		w.blank.close()
	for key in ["choose_when", "choose_step", "trigger_finishes"]:
		for f in w.found:
			for way in w.mend.ways(f):
				if way[0] == say("mend." + key):
					way[1].call()
					break
		await t._wait(0.4)
		ok("a list to choose from: " + key, w.blank.is_open() and desk.chosen.size() == 1 and mission.part_of(desk.chosen[0]) == "events")
		if key == "choose_when":
			await t.shot("58-advice-choose")
		w.blank.close()
		await t._wait(0.1)


## On the page of talks a question gets the keys at once, or its letters would run commands.
func _asked_on_the_page() -> void:
	print("--- a question on the page of talks")
	w.work_on(w.files.fresh("Asked"), false)
	w._close_picker()
	w.set_work("mission")
	mission.add("people", {"name": "Ann", "side": "west"}, "ann")
	mission.add("talks", {"kind": "story", "lines": [{"who": "ann", "say": "They are late."}]}, "late")
	desk.take_layer("talks")
	await t._wait(0.3)
	await t.push(say("ask.add"))
	await t._wait(0.3)
	await t.write("Wait or go?")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("what is typed is the question", mission.entry("talks.late").then_ask.text == "Wait or go?" and not w.blank.is_open())
	await t.shot("59-asked")
	await t.push(say("ask.then"))
	await t._wait(0.3)
	ok("and what follows is one click away", w.blank.is_open())
	w.blank.close()


## A goal that an answer opens waits for it and isn't needed to win. A question to the players is ready-made.
func _opened_by_answer() -> void:
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Choice", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": {"code": edits.scenario.map.code}, "places": {"far": {"at": [400, 0], "radius": 30, "name": "Far"}}, "goals": {"go": {"do": "reach", "place": "far", "text": "Go there"}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-400, 0], "name": "Squad"}}}, false)
	await t._wait(0.6)
	w._close_over()
	w.set_work("mission")
	desk.choose([])
	w.quick.ask_what_happens()
	await t._wait(0.2)
	await t.write("choice")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("\"choice\" finds the question", w.ready_made.is_open() and w.ready_made.which == "question")
	for words in ["Doctor, there's a child in Kessel.", "Do we turn round?", "We go", "We don't"]:
		await t.key(KEY_ENTER)
		await t._wait(0.15)
		await t.write(words)
		await t.key(KEY_ENTER)
		await t._wait(0.15)
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var talk: String = desk.chosen[0] if desk.chosen.size() == 1 else ""
	ok("the talk is open, with its question: %s" % [mission.entry(talk)], talk.begins_with("talks.") and mission.entry(talk).then_ask.choices.map(func(c: Dictionary) -> String: return c.say) == ["We go", "We don't"])
	ok("it is called as it was written", mission.title(talk) == "Do we turn round?")
	await t.push(say("ask.then"))
	await t._wait(0.3)
	await t.write("goal")
	await t._wait(0.1)
	ok("\"goal\" begins with opening one: %s" % [w.blank._shown.slice(0, 4)], w.blank._shown[0][0] is Dictionary and w.blank._shown[0][0].has("start") or str(w.blank._shown[0][0]) == "start")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.write("Look after the child")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.write("get to far")
	await t.key(KEY_ENTER)
	await t._wait(0.5)
	var made: Array = edits.scenario.goals.values().filter(func(g: Dictionary) -> bool: return g.text == "Look after the child")
	ok("the goal waits, counts only once it is open, and is what players have to do: %s" % [made], made.size() == 1 and made[0].get("waits") == true and made[0].get("once_open") == true and made[0].do == "reach")
	ok("the step opens it", edits.scenario.events.values().any(func(e: Dictionary) -> bool: return e.do.any(func(step: Dictionary) -> bool: return step.has("start") and edits.scenario.goals.get(step.start) == made[0])))
	await t.shot("59-goal-by-answer")
	mission.change("goals." + str(edits.scenario.goals.keys()[-1]), {"waits": null})
	w._wait_check = 0.0
	await t._wait(0.6)
	ok("one that is there from the start is named", w.found.any(func(f: Dictionary) -> bool: return str(f.get("raw", f.text)).contains("starts this goal, but it is there")))
	# Somebody new for a line, without leaving the talk.
	w.quick.set_speaker(w.quick.SOMEBODY_NEW, talk, "lines.0")
	await t._wait(0.1)
	await t.write("Nurse Hale")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("a line gets somebody new", mission.title("people." + mission.entry(talk).lines[0].who) == "Nurse Hale")
	# Whoever is asked "when?" and types what should happen then is understood.
	desk.choose(["groups.squad"])
	w.quick.when_this()
	await t._wait(0.1)
	await t.write("white flag")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("it asks when that happens", w.blank.is_open() and w.blank._find.placeholder_text == say("when.for_step"))
	await t.write("half")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("and the trigger is whole", desk.chosen.size() == 1 and mission.entry(desk.chosen[0]).get("when") == {"half": "squad"} and mission.entry(desk.chosen[0]).get("do") == [{"surrender": "squad"}])
	desk.choose([])
	w.new_entry("triggers")
	await t._wait(0.2)
	await t.write("explosion")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("a new trigger keeps it and asks again when", w.blank.is_open() and mission.entry(desk.chosen[0]).do.size() == 1 and mission.entry(desk.chosen[0]).do[0].has("explode"))
	await escape(2)
	desk.choose([])
	w.quick.ask_what_happens()
	await t._wait(0.1)
	await t.write("endure")
	ok("a goal is found there, too: %s" % [w.blank._shown.slice(0, 2).map(func(o: Array) -> String: return o[1])], w.blank._shown.any(func(o: Array) -> bool: return o[1] == say("blank.as_goal", {"what": say("goal.survive")})))
	await escape(1)
	for typed in {"after 2 minutes": "2:00", "wait 45 seconds": "0:45", "after 1:30": "1:30", "10min": "10:00", "enemy near": "", "9999 minutes": ""}:
		ok("time in “%s”" % typed, w.quick.time_in(typed) == {"after 2 minutes": "2:00", "wait 45 seconds": "0:45", "after 1:30": "1:30", "10min": "10:00", "enemy near": "", "9999 minutes": ""}[typed])
	w._forget_untouched(desk.chosen[0] if not desk.chosen.is_empty() else "")
	w.new_entry("triggers")
	await t._wait(0.2)
	await t.write("after 2 minutes")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("a time that was typed isn't asked for again: %s" % [mission.entry(desk.chosen[0]).get("when")], mission.entry(desk.chosen[0]).get("when") == {"after": "2:00"})
	await escape(1)
	# Whatever is begun, its empty blanks aren't called mistakes while it is being written.
	for part in ["conditions", "steps"]:
		for word in w.tell.menu(part).map(func(o: Dictionary) -> String: return o.word):
			var entry: Variant = w._mission_sheet.fresh(word, part)
			mission.put(desk.chosen[0], {"name": "Begun", "when": entry if part == "conditions" else {"after": "0:10"}, "do": [entry] if part == "steps" else [{"end": "won"}]})
			w.filling(desk.chosen[0])
			w._wait_check = 0.0
			for i in 40:
				await t._wait(0.03)
				if w._wait_check < 0.0:
					break
			var red: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == desk.chosen[0] and f.level == "error").map(func(f: Dictionary) -> String: return str(f.get("raw", f.text)))
			if not red.is_empty() and word != "break":       # which stands in a repetition or nowhere
				ok("%s isn't wrong before it is written: %s" % [word, red], false)
	# An ending of one's own gets its words where the battle ends.
	var ending: String = mission.add("endings", {"title": "At a price", "result": "won"}, "at a price")
	var last: String = mission.add("events", {"when": {"done": "go"}, "do": [{"end": mission.name_of(ending)}]}, "last")
	desk.choose([last])
	desk.spots = ["do.0"]
	desk.chosen_changed.emit()
	await t._wait(0.3)
	var areas: Array = w._details.mission_details._all.find_children("*", "TextEdit", true, false).filter(func(e: TextEdit) -> bool: return e.placeholder_text == say("ending.text_hint"))
	ok("its words are asked for beside the step, and nothing that doesn't count", areas.size() == 1)
	if areas.size() == 1:
		areas[0].grab_focus()
		await t.write("Three men stay at the well.")
		areas[0].release_focus()
		await t._wait(0.2)
	ok("and written there", mission.read(mission.entry(ending).get("text", "")) == "Three men stay at the well.")


## Nothing is said for a long time, and one click puts words where the players come past just then.
func _broken_silence() -> void:
	await escape(3)
	w._close_picker()
	w.work_on({"format": 1, "title": "Silence", "sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}}, "seats": {"first": {"side": "west", "name": "First"}},
		"map": {"code": edits.scenario.map.code}, "places": {"far": {"at": [400, 0], "radius": 30, "name": "Far"}}, "goals": {"go": {"do": "reach", "place": "far", "text": "Go there"}},
		"groups": {"squad": {"units": ["rifles"], "side": "west", "seat": "first", "at": [-400, 0], "name": "Squad"}}}, false)
	await t._wait(0.6)
	var dry: Control = w.dry
	var quiet := func() -> Array: return dry._shows.filter(func(one: Dictionary) -> bool: return one.has("does"))
	w.dry_run()
	await t._wait(0.3)
	dry.play_through()
	await _until(func() -> bool: return dry._ended, 20.0)
	ok("one long silence", quiet.call().size() == 1)
	if quiet.call().is_empty():
		w.leave_dry_run()
		return
	await t.push(say("dry.speak"))
	await t._wait(0.2)
	await t.write("Halfway. Keep going.")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var area: Variant = mission.entry(desk.chosen[0]) if desk.chosen.size() == 1 else null
	ok("an area lies about halfway: %s" % [area], w.mode != "dry" and area is Dictionary and area.at[0] > -340.0 and area.at[0] < 340.0)
	ok("and somebody speaks there", edits.scenario.events.values().any(func(e: Dictionary) -> bool: return e.when.get("who") == "squad" and mission.read(edits.scenario.talks[e.do[0].talk].lines[0].say) == "Halfway. Keep going."))
	w.dry_run()
	await t._wait(0.3)
	dry.play_through()
	await _until(func() -> bool: return dry._ended, 20.0)
	ok("it is heard on the way: %s" % [_titles()], _titles().has("Halfway. Keep going"))
	await t.shot("58-silence")
	w.leave_dry_run()
	edits.undo()
	ok("one step back takes all of it away", edits.scenario.get("events", {}).is_empty() and edits.scenario.get("talks", {}).is_empty() and edits.scenario.places.size() == 1 and edits.scenario.get("people", {}).is_empty())
	# Somebody who walks there and is too late is told to be too late, and not that the area is in the wrong place.
	w.leave_dry_run()
	mission.add("events", {"name": "Too soon", "when": {"after": "0:20"}, "do": [{"end": "lost"}]}, "too_soon")
	mission.add("events", {"name": "At last", "when": {"enters": "far", "who": "west"}, "do": [{"card": "There"}]}, "at_last")
	await t._wait(0.3)
	w.dry_run()
	await t._wait(0.3)
	w.dry.play_through()
	await _until(func() -> bool: return w.dry._ended, 20.0)
	await t._wait(0.2)
	var words := say("dry.missed_late", {"who": "West", "place": "Far", "far": "|"})
	ok("they were still on the way: %s" % [w.dry._shows.map(func(one: Dictionary) -> String: return one.text)], w.dry._shows.any(func(one: Dictionary) -> bool: return one.text.begins_with(words.get_slice("|", 0))))
	w.leave_dry_run()
	# Won with a goal still open: the dry run names it, and one click has the trigger say first that it's done.
	mission.put("events.too_soon", {"name": "Too soon", "when": {"after": "0:05"}, "do": [{"card": "Well done"}, {"end": "won"}]})
	await t._wait(0.3)
	for again in 2:
		w.dry_run()
		await t._wait(0.3)
		w.dry.play_through()
		await _until(func() -> bool: return w.dry._ended, 20.0)
		await t._wait(0.2)
		var rows: Array = w.dry._rows.filter(func(row: Dictionary) -> bool: return row.has("end"))
		ok("the open goal is named only while it is open", rows.size() == 1 and rows[0].still_open == (["go"] if again == 0 else []))
		if again == 0:
			w.dry._finish_goal(rows[0], "go")
			ok("and the trigger says that it's done", mission.entry("events.too_soon").do == [{"card": "Well done"}, {"finish": "go"}, {"end": "won"}])
		w.leave_dry_run()
	# An ending that nothing leads to offers the way there, and "caught" finds who may give up.
	mission.add("endings", {"title": "Alive", "result": "won"}, "alive")
	await _until(func() -> bool: return w.found.any(func(f: Dictionary) -> bool: return f.get("id", "") == "endings.alive"), 5.0)
	var lonely: Array = w.found.filter(func(f: Dictionary) -> bool: return f.get("id", "") == "endings.alive")
	ok("it offers a trigger for it first", not lonely.is_empty() and w.mend.ways(lonely[0])[0][0] == say("ending.leads"))
	# Whoever is ordered to go when the last goal is done has no time for it.
	mission.change("events.at_last", {"when": {"done": "go"}, "do": [{"order": "squad", "do": "attack", "place": "far"}]})
	mission.put("events.too_soon", {"name": "Later", "when": {"after": "50:00"}, "do": [{"end": "lost"}]})
	await t._wait(0.3)
	w.dry_run()
	await t._wait(0.3)
	w.dry.play_through()
	await _until(func() -> bool: return w.dry._ended, 20.0)
	await t._wait(0.2)
	var too_late: Array = w.dry._shows.filter(func(one: Dictionary) -> bool: return one.get("button", "") == say("goal.next"))
	ok("it says that the battle is over by then: %s" % [w.dry._shows.map(func(one: Dictionary) -> String: return one.text)], too_late.size() == 1)
	if too_late.size() == 1:
		too_late[0].does.call()
		await t._wait(0.3)
		ok("and asks for the goal after it, where they attack among the first", w.blank.is_open() and not w.dry.visible and w.blank._shown.slice(0, 2).any(func(one: Array) -> bool: return one[0] is Dictionary and one[0] == {"do": "take", "place": "far"}))
		w.blank.close()
	# One goal about several enemies, with G.
	var pair: Array = [w.desk.new_group("artillery", "east", Vector2(-300, 300)), w.desk.new_group("artillery", "east", Vector2(-300, 420))]
	desk.choose(pair)
	await t._wait(0.2)
	await t.key(KEY_G)
	await t._wait(0.2)
	var all_of_them: Array = mission.all_of("goals").values().filter(func(g: Dictionary) -> bool: return g.do == "destroy")
	ok("one goal for both: %s %s" % [all_of_them, mission.lists()], all_of_them.size() == 1 and mission.lists().get(all_of_them[0].group) == pair.map(mission.name_of) and not w.found.any(func(f: Dictionary) -> bool: return f.level == "error"))
	var by_name: Array = w.quick.conditions_by_name().map(func(one: Array) -> Dictionary: return one[0])
	ok("conditions can ask for all of them", by_name.has({"gone": mission.lists().keys()[0]}) and by_name.has({"alive": mission.lists().keys()[0]}))
	edits.undo()
	ok("one step takes both back", mission.lists().is_empty() and mission.all_of("goals").size() == 1)
	mission.change(pair[0], {"owner": "story", "order": desk.hold_there(pair[0])})
	mission.change(pair[0], {"at": [570, -640], "order": null})
	mission.change(pair[0], {"order": desk.hold_there(pair[0])})
	var post: String = str(mission.entry(pair[0]).order.get("place"))
	ok("players don't read the editor's name for a position: %s" % mission.title("places." + post), mission.title("places." + post) != say("acts.post", {"who": mission.title(pair[0])}) or w.quick.text_for({"do": "take", "place": post}) == say("goal.as.take", {"what": say("goal.a_position")}) and not mission.title("places." + post) in w.quick.text_for({"do": "destroy", "group": mission.name_of(pair[0])}))
	ok("whoever stays can't arrive", not w.quick._all_goals(pair[0]).any(func(one: Array) -> bool: return one[0].has("never") and one[0].never.has("enters")))
	# A sentence written where a step is asked for is what somebody says.
	var talks: int = mission.all_of("talks").size()
	desk.choose(["events.at_last"])
	await t._wait(0.3)
	w._mission_sheet.ask_word("steps", Rect2(400, 200, 0, 0), func(entry: Dictionary) -> void:
		mission.insert("events.at_last", "do", 1, [entry]))
	w.blank._find.text = "The guns are silent. We are coming."
	w.blank._fill()
	ok("the sentence is offered as a talk: %s" % [w.blank._shown.map(func(one: Array) -> String: return one[1])], w.blank._shown.any(func(one: Array) -> bool: return one[0] is Dictionary and one[0].has(w.blank.OTHERWISE)))
	w.blank._at = w.blank._shown.size() - 1
	w.blank._take()
	await t._wait(0.2)
	ok("and is said there: %s" % [mission.entry("events.at_last").do], mission.all_of("talks").size() == talks + 1 and mission.entry("events.at_last").do[1].has("talk"))
	edits.undo()
	ok("one step takes it back", mission.all_of("talks").size() == talks and mission.entry("events.at_last").do.size() == 1)
	# The list of all triggers says what runs again, and a name made by itself ends with a whole word.
	var minute: String = mission.add("events", {"name": say("new.trigger_name"), "when": {"all": [{"after": "1:00"}, {"alive": "squad"}, {"alive": mission.name_of(pair[0])}]}, "do": [{"fire": "far"}], "repeat": {"rest": "1:00"}}, "Every minute")
	ok("a long name says that more follows: " + mission.title(minute), mission.title(minute).ends_with("…") and mission.title(minute).length() <= 48)
	desk.choose([])
	desk.take_layer("triggers")
	await t._wait(0.3)
	ok("how often stands in the list", w._mission_sheet.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.ends_with(say("trigger.again_after", {"time": "1:00"}))))
	mission.remove([minute])
	# An enemy truck doesn't go looking for a fight, a squad does.
	var truck: String = w.desk.new_group("truck", "east", Vector2(300, 300))
	var foes: String = w.desk.new_group("rifles", "east", Vector2(300, 380))
	ok("an enemy truck stays where it is put", mission.acts(mission.entry(truck)) == "defend" and mission.acts(mission.entry(foes)) == "hunt")
	ok("somebody can give up", w.quick.conditions_by_name().any(func(one: Array) -> bool: return one[0] == {"captured": "squad"} and "caught" in one[5]))


func _long_ways() -> void:
	print("--- a dry run on the ground there is")
	var s := _dry_mission()
	var half: float = desk.map_data.half_of(s.map, desk.survey)
	s.map["country"] = {"rivers": {"brook": {"points": [[30, -half], [30, half]], "width": 24}}, "roads": {}}
	s.events = {"off": {"name": "Off", "when": {"after": "0:05"}, "do": [{"order": "patrol", "do": "attack", "place": "bridge"}]},
		"stuck": {"name": "They give up", "when": {"gave_up": "patrol"}, "do": [{"card": "Nobody comes"}]}}
	s.places.bridge.at = [-60, 60]
	w.work_on(s, false)
	await t._wait(1.0)
	w.dry_run()
	var dry: Control = w.dry
	await t._wait(0.3)
	ok("a new dry run goes by the way", dry.plan.travel == "distance")
	dry.go_to(12.0)
	await _until(func() -> bool: return not dry.is_working())
	var said := []
	for row in dry._rows:
		said += row.lines
	ok("nothing leads over the river, and it says so: %s" % [said], said.any(func(text: String) -> bool: return text.contains("can't get to Bridge")) and said.any(func(text: String) -> bool: return text.contains("Nobody comes")))
	ok("the patrol stays on its side", dry.run.groups.patrol.at[0] > 40.0)
	await t.shot("58-no-way")
	w.leave_dry_run()
	# A road crosses it far to the south.
	edits.add("country.roads", {"points": [[-100, 260], [160, 260]]}, "south")
	await t._wait(0.4)
	w.dry_run()
	await t._wait(0.3)
	dry.go_to(60.0)
	await _until(func() -> bool: return not dry.is_working())
	var way: Array = dry.run.ways().get("patrol", [])
	ok("now they go round by the road: %s" % [way], way.any(func(p: Array) -> bool: return p[1] > 240.0))
	await t._wait(0.3)
	await t.shot("58-round-by-road")
	ok("which takes them as long as it is far", not dry.run.engine._m.groups.patrol.went == "done")
	dry.go_to(300.0)
	await _until(func() -> bool: return not dry.is_working())
	ok("and they arrive", dry.run.inside("patrol", "bridge") > 0)
	dry._set_travel("0:30")
	ok("a time of one's own counts for every order", dry.plan.travel == "0:30" and dry.run.find_way.is_null())
	dry._set_travel("")
	ok("and an empty field goes by the way again", dry.plan.travel == "distance")
	w.leave_dry_run()
	# Two trucks have to be stopped. They drive past an ambush, or far away from it.
	for near in [true, false]:
		s = _dry_mission()
		s.map["country"] = {"roads": {}, "rivers": {}, "lakes": {}}
		s.places = {"far": {"name": "Weir", "at": [600, 40 if near else 500], "radius": 30}}
		s.groups = {"ambush": {"name": "Ambush", "side": "west", "units": ["rifles"], "at": [0, 0], "owner": "story"},
			"trucks": {"name": "Convoy", "side": "east", "units": ["truck", "truck"], "at": [-600, 40 if near else 500], "owner": "story"}}
		s.goals = {"stop": {"name": "Stop them", "text": "Stop them", "do": "destroy", "group": "trucks"}}
		s.people = {}
		s.talks = {}
		s.events = {"drive": {"when": {"after": "0:05"}, "do": [{"order": "trucks", "do": "hold", "place": "far"}]},
			"away": {"when": {"enters": "far", "who": "trucks"}, "do": [{"fail": "stop"}]}}
		w.work_on(s, false)
		await t._wait(0.6)
		w.dry_run()
		await t._wait(0.2)
		ok("the mission can be played: %s" % [w.files.to_play(edits.scenario).wrong], dry.run != null)
		dry.play_through()
		await _until(func() -> bool: return dry._ended, 12.0)
		var shown: Array = dry._shows.map(func(one: Dictionary) -> String: return one.text)
		ok("%s: %s" % ["the ambush stops them" if near else "it says that they came past nobody", shown], dry.run.engine.report().goals.stop == "done" if near else shown.any(func(text: String) -> bool: return text.contains("never came nearer")))
		if not near:
			await t.shot("58-past-nobody")
		w.leave_dry_run()


## The dry run plays the players' part, and a group is pulled somewhere on its map.
func _by_itself() -> void:
	print("--- played through by itself")
	w.work_on(_dry_mission(), false)
	await t._wait(0.5)
	var before := JSON.stringify(edits.scenario)
	w.dry_run()
	await t._wait(0.3)
	var dry: Control = w.dry
	await look(0, 0, 1.2)
	var mine: Array = mission.ids("groups").filter(func(id: String) -> bool: return mission.leader(mission.entry(id)) == "player" and dry.run.groups.has(mission.name_of(id)))
	var n: String = mission.name_of(mine[0])
	var at: Array = dry.run._where(n)
	await t.drag([on(at[0], at[1]), on(at[0] + 30, at[1] - 70)])
	await t._wait(0.3)
	ok("a group that is pulled somewhere walks there %s" % [dry.plan.then], dry.plan.then.size() == 1 and dry.plan.then[0].walk == n and dry.run.is_walking(n))
	await t.push(say("dry.through"))
	ok("it comes to an end", await _until(func() -> bool: return dry._ended))
	ok("and says how: " + dry._outcome, dry._outcome != "" and dry.plan.then.size() > 1 and dry.plan.then[0].walk == n)
	await t._wait(0.2)
	ok("what the run shows stands beside it", dry._shows.size() > 1 and dry._shows[0].text != "")
	ok("with who meets whom, because nobody fights here", dry._shows.any(func(one: Dictionary) -> bool: return one.text.begins_with(say("dry.fight").left(24)) and not one.text.contains("{")))
	print("     ", dry._shows.map(func(one: Dictionary) -> String: return one.text))
	ok("and what happens if the players do nothing", await _until(func() -> bool: return dry._idle == null) and dry._shows[1].text.begins_with(say("dry.idle_goes_on").left(20)))
	await t._wait(0.2)
	await t.shot("55-by-itself")
	var steps: int = dry.plan.then.size()
	dry.go_to(10.0)
	await _until(func() -> bool: return not dry.is_working())
	ok("going back leaves the plan as it is", dry.plan.then.size() == steps and dry.run.t < 11.0)
	for x in dry.plan.then:
		ok("in words: " + dry.told(x), dry.told(x) != "")
	w.leave_dry_run()
	ok("the mission is as it was", JSON.stringify(edits.scenario) == before)


func _a_raid() -> void:
	print("--- a raid")
	w.work_on(w.files.fresh("Raid"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	await look(0, 0, 1.6)
	mission.add("groups", {"name": "Scouts", "side": "west", "seat": "first", "units": ["recon"], "at": [-150, 0]}, "scouts")
	mission.add("groups", {"name": "Patrol", "side": "east", "owner": "story", "units": ["rifles"], "at": [40, 0]}, "patrol")
	mission.add("places", {"name": "Depot", "at": [40, 0], "radius": 40}, "depot")
	desk.take_layer("areas")
	await t._wait(0.1)
	var at := Vector2(40, 0)
	ok("in an area the sign of a group is the group", desk.thing_at(at, 1.0) == "groups.patrol" and desk.thing_at(at + Vector2(0, 32), 1.0) == "places.depot")
	desk.choose(["places.depot"])
	await t.key(KEY_G)
	await t._wait(0.1)
	await t.write("blow")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("the area and the side are filled in", w.ready_made.is_open() and w.ready_made.values.place == "depot" and w.ready_made.values.who == "west")
	await t.push(say("ready.go"))
	await t._wait(0.2)
	for one in [["groups.patrol", "notice"], ["groups.scouts", "may be lost"]]:
		desk.choose([one[0]])
		await t.key(KEY_G)
		await t._wait(0.1)
		await t.write(one[1])
		await t.key(KEY_ENTER)
		await t._wait(0.2)
	var goals: Dictionary = mission.all_of("goals")
	var events: Dictionary = mission.all_of("events").duplicate()
	ok("three goals, two of them extra %s" % [goals.keys()], goals.size() == 3 and goals.values().filter(func(g: Dictionary) -> bool: return g.get("unless_failed") == true and g.get("optional") == true).size() == 2)
	ok("each with its trigger", events.values().any(func(e: Dictionary) -> bool: return e.when == {"notices": "patrol", "what": "west"}) and events.values().any(func(e: Dictionary) -> bool: return e.when == {"men": "scouts", "at_most": mission.men_in("recon") - 1}))
	edits.undo()
	ok("goal and trigger are one step", mission.all_of("goals").size() == 2 and mission.all_of("events").size() == events.size() - 1)
	edits.redo()
	w._wait_check = 0.0
	await t._wait(0.5)
	ok("nothing keeps it from being played", w._mission_errors == 0)
	w.dry_run()
	await t._wait(0.2)
	await t.push(say("dry.through"))
	ok("played through", await _until(func() -> bool: return w.dry._ended))
	ok("it can be won, and only what loses something never ran: " + w.dry._outcome, w.dry.run.engine.report().result == "won" and w.dry.run.engine.report().goals.values().all(func(how: String) -> bool: return how == "done") and not w.dry._outcome.contains("never"))
	w.leave_dry_run()

	# With a building there it counts that it is down, whoever did it.
	w.work_on(w.files.fresh("Demolition"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	mission.add("groups", {"name": "Scouts", "side": "west", "seat": "first", "units": ["recon"], "at": [-150, 0]}, "scouts")
	mission.add("places", {"name": "Bare field", "at": [-60, -90], "radius": 5}, "field")
	mission.add("places", {"name": "Depot", "at": [60, -40], "radius": 20}, "depot")
	edits.add("buildings", {"at": [60, -40], "size": [14, 12], "facing": 0, "kind": "house", "floors": 2}, "depot")
	await t._wait(0.2)
	ok("a building stands in one, none in the other", desk.has_building("places.depot") and not desk.has_building("places.field"))
	for words in ["destroy the buildings", "blow"]:
		desk.choose(["places.depot"])
		await t.key(KEY_G)
		await t._wait(0.1)
		await t.write(words)
		await t.key(KEY_ENTER)
		await t._wait(0.2)
		if w.ready_made.is_open():
			await t.push(say("ready.go"))
			await t._wait(0.2)
		var last: Dictionary = mission.entry(mission.ids("triggers")[-1])
		ok("%s: reached once it is down %s" % [words, last], last.when == {"ruined": "depot"} and last.do == [{"finish": mission.name_of(mission.ids("goals")[-1])}])
		w.dry_run()
		await t._wait(0.2)
		await t.push(say("dry.through"))
		ok("played through", await _until(func() -> bool: return w.dry._ended))
		ok("and won: " + w.dry._outcome, w.dry.run.engine.report().result == "won" and w.dry.plan.then.any(func(x: Dictionary) -> bool: return x.has("ruin" if words != "blow" else "call")))
		w.leave_dry_run()
		await t._wait(0.2)
	desk.choose(["places.depot"])
	await t.key(KEY_T)
	await t._wait(0.1)
	ok("T asks for it, too", w.blank._shown.any(func(one: Array) -> bool: return one[1] == say("when.ruined")))
	await t.key(KEY_ESCAPE)

	# The sign of the goal stands at the building, and all of it is called anew with the area.
	var blown: String = mission.ids("goals")[-1]
	ok("the goal has its place", mission.entry(blown).get("place") == "depot")
	desk.choose([blown])
	mission.change(blown, {"optional": true})
	mission.change(mission.ids("goals")[0], {"text": "My Depot, my words"})
	mission.call_it("places.depot", "Radio house")
	ok("what the editor wrote follows a new name: " + mission.title(blown), mission.title(blown) == say("ready.charge.goal", {"what": "Radio house"}))
	var press: Array = mission.all_of("events").values().filter(func(e: Dictionary) -> bool: return e.when is Dictionary and e.when.has("all"))
	ok("so do its triggers and the button of the players", press.size() == 1 and press[0].when.all[1].called == say("ready.charge.call", {"what": "Radio house"}) and press[0].name == mission.title(blown) and mission.all_of("events").values().any(func(e: Dictionary) -> bool: return e.name == say("ready.charge.down", {"what": "Radio house"})))
	ok("the maker's own words stay", mission.title(mission.ids("goals")[0]) == "My Depot, my words")

	# A house in the middle of a chosen area is still a house, and everything knows which one was meant.
	mission.add("places", {"name": "The whole town", "at": [60, -40], "radius": 150}, "town")
	mission.remove(["places.radio_house"] if mission.entry("places.radio_house") is Dictionary else ["places.depot"])
	desk.choose(["places.town"])
	w._open_menu(w.view.to_screen(Vector2(60, -40)), Vector2(60, -40))
	await t._wait(0.1)
	await t.push(say("here.goal_building", {"what": desk.kind_name("buildings", "house")}))
	await t._wait(0.1)
	await t.write("blow")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("the house is filled in, not the town", w.ready_made.is_open() and w.ready_made.values.place != "town" and desk.is_just_a_building("places." + str(w.ready_made.values.place)))
	await t.key(KEY_ESCAPE)

	# Everybody has to get out, found by the words that makers use for it.
	for words in ["get everybody", "everyone out", "reach", "retreat", "back home"]:
		w.quick.ask_goal()
		await t._wait(0.1)
		await t.write(words)
		await t._wait(0.1)
		ok("found with \"%s\"" % words, w.blank._shown.any(func(one: Array) -> bool: return one[1] == say("goal.everybody_on_map")))
		await t.key(KEY_ESCAPE)
	desk.choose(mission.ids("goals"))
	await t._wait(0.2)
	ok("asked once for all of them", await t.push(say("no")))
	ok("several goals become a bonus at once", mission.all_of("goals").values().all(func(g: Dictionary) -> bool: return g.get("optional") == true))


## What a maker with only the guide needed for a mission with stages and a unit type of one's own.
func _the_old_guard() -> void:
	print("--- the old guard")
	w.work_on(w.files.fresh("The Old Guard"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	await look(0, 0, 1.0)
	mission.add("unit_types", {"from": "rifles", "name": "Veterans", "nerve": 200}, "veterans")
	mission.add("unit_types", {"from": "veterans", "name": "Old guard"}, "old_guard")
	mission.add("groups", {"name": "Guard", "side": "west", "seat": "first", "units": ["old_guard"], "at": [0, 0]}, "guard")
	await t._wait(0.3)
	ok("a unit of one's own has the sign of the one it was made from", mission.drawn("groups.guard").kind == "rifles")
	ok("one man is one man", mission.options("unit").any(func(one: Array) -> bool: return one[0] == "medic" and one[2] == say("mission.one_man")))

	mission.add("people", {"name": "Hale", "side": "west"}, "hale")
	edits.set_part(["briefing"], [{"who": "hale", "say": "Hold the mill."}])
	await layer("briefing")
	await t.push(say("briefing.see"))
	await t._wait(0.4)
	ok("the briefing calls it by its name", shows("Old guard"))
	await t.key(KEY_ESCAPE)
	await t._wait(0.2)

	mission.set_stages(["dig_in", "the_attack"])
	await layer("triggers")
	w.check()
	var never: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("raw", "")).contains("ever goes to the stage"))
	ok("a stage that nobody goes to is called by its name: %s" % [never.map(func(f: Dictionary) -> String: return f.text)], never.size() == 1 and never[0].text.contains("The attack"))
	var ways: Array = w.mend.ways(never[0])
	ok("its trigger comes first, and it can be taken out", ways.map(func(one: Array) -> String: return one[0]) == [say("mend.ask_when"), say("mend.take_out")])
	ways[0][1].call()
	await t._wait(0.2)
	await t.write("after")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var goes: Array = mission.ids("triggers")
	ok("the trigger for it is made: %s" % [mission.all_of("events")], goes.size() == 1 and mission.entry(goes[0]).when.has("after") and mission.entry(goes[0]).do == [{"stage": "the_attack"}])
	w.blank.close()
	mission.change(goes[0], {"stage": "dig_in", "when": {"after": "1:00"}})
	desk.choose([])
	await t._wait(0.3)
	ok("the list says when a trigger listens", shows(mission.title(goes[0]) + "   ·   " + say("trigger.in_stage", {"stage": "Dig in"})))

	# One more on hard comes with the one it is like, and has to be beaten, too.
	mission.add("groups", {"name": "Wave", "side": "east", "owner": "ai", "units": ["rifles"], "at": [150, 0], "waits": true}, "wave")
	mission.add("events", {"name": "Wave", "when": {"after": "0:20"}, "do": [{"send": "wave"}]}, "wave")
	mission.add("goals", {"do": "destroy", "group": "wave", "text": "Beat them"}, "beat")
	mission.add("events", {"name": "Beaten", "when": {"all": [{"gone": "wave"}, {"alive": "guard"}]}, "do": [{"end": "won"}]}, "beaten")
	mission.add("events", {"name": "Found", "when": {"any": [{"notices": "wave", "what": "guard"}, {"notices": "guard", "what": "wave"}, {"shot_at": "wave"}]}, "do": [{"card": "Found"}]}, "found")
	await layer("difficulty")
	await t._wait(0.2)
	await t.push(say("difficulty.one_more", {"level": mission.level_name("hard")}))
	await t._wait(0.2)
	ok("the enemy comes first on hard", w.blank.is_open() and w.blank._shown[0][0] == "groups.wave")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	var more: Array = mission.ids("groups").filter(func(id: String) -> bool: return mission.entry(id).get("with") == {"difficulty": "hard"})
	ok("one more is there on hard: %s" % [more], more.size() == 1 and mission.entry(more[0]).units == ["rifles"] and mission.entry(more[0]).waits)
	var its_name: String = mission.name_of(more[0])
	ok("it comes with the first", mission.entry("triggers.wave" if mission.entry("triggers.wave") != null else "events.wave").do == [{"send": "wave"}, {"send": its_name}])
	var both: String = mission.lists().keys()[0]
	ok("both have to be beaten: %s" % [mission.lists()], mission.lists()[both] == ["wave", its_name] and mission.entry("goals.beat").group == both and mission.all_of("events").beaten.when.all[0] == {"gone": both})
	ok("what one of them notices or suffers counts like that of the first", mission.all_of("events").found.when.any == [{"notices": both, "what": "guard"}, {"notices": "guard", "what": both}, {"shot_at": both}])
	ok("the sheet names it", shows(mission.title(more[0])))
	w.check()
	ok("and nothing is wrong with that: %s" % [w.found.map(func(f: Dictionary) -> String: return f.raw)], not w.found.any(func(f: Dictionary) -> bool: return f.level == "error"))
	await t.shot("67-one-more-on-hard")
	edits.undo()
	ok("one step takes it back", mission.lists().is_empty() and mission.all_of("groups").size() == 2)


## What a maker with only the guide needed for a mission with two roles, a choice, a commander and a counter.
func _three_fires() -> void:
	print("--- three fires")
	w.work_on(w.files.fresh("Fires"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	await look(0, 0, 1.0)
	mission.add("groups", {"name": "Scouts", "side": "west", "seat": "first", "units": ["recon"], "at": [-150, 0]}, "scouts")
	mission.add("groups", {"name": "Staff", "side": "east", "owner": "story", "units": ["rifles"], "at": [140, 0]}, "staff")
	mission.add("places", {"name": "Mill", "at": [40, 0], "radius": 40}, "mill")
	mission.add("places", {"name": "Halt", "at": [140, 0], "radius": 40}, "halt")
	mission.add("goals", {"do": "take", "place": "mill", "text": "Take Mill"}, "mill")
	mission.add("goals", {"do": "take", "place": "halt", "text": "Take Halt"}, "halt")

	# A group for an answer that isn't on the map yet.
	var role := "seats.first"
	mission.add_choice(role, "What do you bring?", ["A mortar", "A sniper"])
	var value: String = mission.choices()[0].value
	await layer("seats")
	desk.choose([role])
	await t._wait(0.2)
	w.quick.new_group(Rect2(600, 300, 10, 10), false, func(_made: String) -> void: pass, role, {"with": {value: "a_sniper"}})
	await t._wait(0.2)
	await t.write("sniper")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.click(on(-200, 100))
	await t._wait(0.2)
	var came: Array = mission.comes_with(value, "a_sniper")
	ok("a new group comes with the answer and is led by this role %s" % [came], came.size() == 1 and mission.entry(came[0]).get("seat") == "first" and mission.entry(came[0]).side == "west")
	var asks: Array = w.quick._what_happens("values." + value)
	ok("a choice is asked for by its answers: %s" % [asks.map(func(one: Array) -> String: return one[1])], asks.size() == 2 and asks[1] == [{"value": value, "equals": "a_sniper"}, say("when.value_is", {"answer": "A sniper"})])

	# A post for a squad in which nobody has a name yet.
	var post: String = mission.add("posts", {"name": "Command", "side": "east", "held_by": []}, "command")
	for called in ["Col. Dragan", "Capt. Ilic"]:
		desk.choose([post])
		await t._wait(0.2)
		await t.push(say("post.add"))
		await t._wait(0.1)
		await t.write(say("post.one_of", {"who": "Staff"}))
		await t.key(KEY_ENTER)
		await t._wait(0.3)
		await t.write(called)
		await t.key(KEY_ENTER)
		await t._wait(0.2)
	var held: Array = mission.entry(post).held_by
	ok("two men of the squad hold it, one after the other %s" % [held], held.map(func(n: String) -> String: return mission.title("people." + n)) == ["Col. Dragan", "Capt. Ilic"] and mission.entry("groups.staff").people == held)
	desk.choose([post])
	await t._wait(0.1)
	await t.key(KEY_T)
	await t._wait(0.2)
	ok("what can happen to a post", w.blank._shown.map(func(one: Array) -> String: return one[1]) == [say("when.vacant"), say("when.taken_over", {"who": "Capt. Ilic"})])
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.write("speaks")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.write("Their colonel is down.")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var line: Dictionary = mission.all_of("talks").values()[0].lines[0]
	ok("no enemy tells the players of it, but %s" % mission.title("people." + line.who), mission.entry("people." + line.who).side == "west")

	# Whoever is sent in by a trigger can't stand there from the start.
	var sends: String = mission.add("events", {"name": "Send them", "when": {"after": "1:00"}, "do": [{"send": null}]}, "sends")
	w.blank.close()
	desk.choose([sends])
	await t._wait(0.2)
	if not w.blank.is_open():
		await t.push(w.blank.empty_text("group", "send"))
		await t._wait(0.2)
	await t.write("sniper")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("the group that is sent comes later from now on", mission.entry(sends).do == [{"send": mission.name_of(came[0])}] and mission.entry(came[0]).get("waits") == true)
	edits.undo()
	ok("in one step", mission.entry(sends).do == [{"send": null}] and not mission.entry(came[0]).has("waits"))
	mission.remove([sends])

	# One more for each goal: a copy with another goal is called by it.
	mission.add("values", {"name": "Fires", "type": "number", "start": 0}, "fires")
	ok("whoever counts begins with one", w._mission_sheet.fresh("add", "steps").by == 1)
	var runs_out := func() -> bool: return w.quick._what_happens("values.fires").any(func(one: Array) -> bool: return one[0].has("ran_out"))
	ok("a plain counter can't run out", not runs_out.call())
	var clock: String = mission.add("events", {"name": "Clock", "do": [{"countdown": "fires", "for": "1:00"}]}, "clock")
	ok("one that counts down can", runs_out.call())
	mission.remove([clock])
	var first: String = mission.add("events", {"name": "Take Mill: is done", "when": {"done": "mill"}, "do": [{"add": "fires", "by": 1}]}, "one")
	var second: String = mission.duplicate_entry(first)
	desk.choose([second])
	await t._wait(0.2)
	for chip in w.find_children("*", "Button", true, false):
		if chip.text == "Take Mill" and chip.is_visible_in_tree():
			await t.click(chip.get_global_rect().get_center())
			break
	await t._wait(0.2)
	await t.write("halt")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("the copy is about the other goal, by name too: " + mission.title(second), mission.entry(second).when == {"done": "halt"} and mission.title(second) == "Take Halt: is done")
	edits.undo()
	ok("in one step", mission.entry(second).when == {"done": "mill"} and mission.title(second).ends_with(say("mission.copy_of", {"what": ""})))
	edits.redo()

	# Clicked in the list on the left, the open trigger is meant, no longer the step that was chosen in it.
	desk.spots = ["do.0"]
	w.choose_thing(second)
	ok("Del would take the trigger", desk.spots.is_empty())

	# A goal that opens later asks when, like a group.
	var late: String = mission.add("goals", {"do": "destroy", "side": "west", "group": "staff", "text": "Destroy the enemy", "waits": true}, "late")
	desk.choose([late])
	await t._wait(0.2)
	await t.push(w.blank.empty_text("when"))
	await t._wait(0.1)
	await t.write("take halt done")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var by: Array = w.quick.senders_of(late)
	ok("one trigger opens it, and the page stays", by.size() == 1 and mission.entry(by[0]).when == {"done": "halt"} and mission.entry(by[0]).do == [{"start": "late"}] and desk.chosen == [late])

	# An ending says when it comes, and the list of what can happen knows it by name.
	var ending: String = mission.add("endings", {"title": "Quietly", "result": "won"}, "quietly")
	desk.choose([ending])
	await t._wait(0.2)
	await t.push(say("ending.leads"))
	await t._wait(0.1)
	await t.write("take mill done")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("the ending has its trigger", mission.all_of("events").values().any(func(e: Dictionary) -> bool: return e.when == {"done": "mill"} and e.do == [{"end": "quietly"}]))
	ok("other triggers can choose it by name", w.quick._things_to_do(late).any(func(one: Array) -> bool: return one[1] == say("then.end_as", {"ending": "Quietly"})))

	# Cards in the middle are chosen together like the rows on the left.
	desk.choose(["goals.mill"])
	await layer("goals")
	desk.choose(["goals.mill"])
	await t._wait(0.2)
	for sign in w.find_children("*", "Label", true, false):
		if sign.text == "Take Halt" and sign.is_visible_in_tree():
			var at: Vector2 = sign.get_global_rect().get_center()
			await t.move_to(at)
			await t.press(at, true, MOUSE_BUTTON_LEFT, false, true)
			await t.press(at, false, MOUSE_BUTTON_LEFT, false, true)
			break
	await t._wait(0.2)
	ok("Shift chooses several cards %s" % [desk.chosen], desk.chosen.size() == 2)
	mission.remove(["endings.quietly"] + mission.ids("triggers").filter(func(id: String) -> bool: return mission.entry(id).do == [{"end": "quietly"}]))

	# Played through twice, the second time with something else picked: the first way isn't in the way.
	w._wait_check = 0.0
	await t._wait(0.5)
	ok("the mission can be played: %s" % [w.files.to_play(edits.scenario).wrong], w.files.to_play(edits.scenario).wrong.is_empty())
	w.dry_run()
	await t._wait(0.3)
	var steps := []
	for i in 2:
		w.dry.play_through()
		await _until(func() -> bool: return w.dry._ended, 12.0)
		steps.append(w.dry.plan.then.size())
	ok("the same way twice, not one upon the other %s" % [steps], w.dry._ended and steps[0] > 0 and steps[0] == steps[1])
	w.leave_dry_run()


## A convoy: a way on the map, the goal to stop it in time, and the first drawing of the briefing where they meet.
## Take a town, then the enemy wants it back: what a maker builds first, and what used to be won before anybody came.
func _counterattack() -> void:
	print("--- a counterattack")
	var fresh: Dictionary = w.files.fresh("Weir")
	fresh["map"] = {"code": "W2-MADE-UP-1", "country": {"towns": {"weir": {"at": [0, 0], "kind": "town", "radius": 60, "name": "Weir"}}}}
	w.work_on(fresh, false)
	w._close_picker()
	w.set_work("mission")
	await t._wait(0.4)
	var town: Dictionary = desk.entry("country.towns.weir")
	var place := "weir"
	await look(town.at[0], town.at[1], 0.6)
	desk.side = "west"
	desk.take_tool("groups", "rifles")
	await t.click(on(town.at[0] - 400, town.at[1] + 200))
	desk.side = "east"
	desk.take_tool("groups", "rifles")
	await t.click(on(town.at[0], town.at[1]))
	var garrison: String = desk.chosen[0]
	ok("the enemy's first squad says whose it is: " + desk.title_of(garrison), desk.title_of(garrison) == "Enemy rifle squad" and garrison == "groups.enemy_rifle_squad")
	await t.click(on(town.at[0] + 250, town.at[1]))
	ok("and the second has a number", desk.title_of(desk.chosen[0]) == "Enemy rifle squad 2")
	mission.call_it(desk.chosen[0], "Reserve")
	ok("a name of one's own renames it in the file, too", mission.entry("groups.reserve") is Dictionary)
	await t.key(KEY_ESCAPE)
	# Hold: the place where they stand is filled in.
	desk.choose([garrison])
	await t._wait(0.1)
	ok("an enemy put into a town holds it, and one outside goes for the player", mission.acts(mission.entry(garrison)) == "defend" and mission.acts(mission.entry("groups.reserve")) == "hunt")
	await t.push(say("acts.hunt"))
	ok("with one click they go for the player", mission.acts(mission.entry(garrison)) == "hunt")
	await t.push(say("acts.defend"))
	ok("and stay with another", mission.entry(garrison).get("owner") == "story" and mission.acts(mission.entry(garrison)) == "defend")
	ok("who holds stays where they are %s" % [mission.entry(garrison).get("order")], mission.entry(garrison).order == {"do": "hold", "place": place} and mission.title("places." + place) == town.name)
	ok("players read where, not what the group is called", w.quick.text_for({"do": "destroy", "group": mission.name_of(garrison)}) == say("goal.as.destroy_at", {"place": town.name}))
	await t._wait(0.1)
	w._details.mission_details._order_to("attack")
	await t._wait(0.2)
	mission.change(garrison, {"order": null})
	w._details.mission_details._order_to("move")
	await t._wait(0.2)
	ok("what an order needs is asked for at once", w.blank.is_open())
	w.blank.close()
	mission.change(garrison, {"order": null})
	await t.push(say("acts.orders"))
	await t._wait(0.2)
	ok("which order is asked for at once", w.blank.is_open())
	w.blank.close()
	# What fits stands at the top of the goals.
	await escape(2)
	await t.push(say("next.do_goal"))
	await t._wait(0.2)
	var top: Array = w.blank._all.slice(0, 3).map(func(one: Array) -> String: return one[1])
	ok("goals that fit: %s" % [top], top[0] == say("goal.as.take", {"what": "Weir"}) and top[1] == say("goal.as.destroy_all"))
	await t.shot("63-goals-that-fit")
	await t.write("take")
	ok("a place by click is there when one writes take", w.blank._shown.any(func(one: Array) -> bool: return one[1] == say("goal.on_map.place")))
	w.blank.close()
	# The goal, and those who come once it is reached.
	mission.add("goals", {"do": "take", "place": place, "text": "Take Weir"}, "take weir")
	desk.choose(["groups.reserve"])
	mission.change("groups.reserve", {"waits": true})
	await t._wait(0.2)
	await t.push(w.blank.empty_text("when"))
	ok("when they come is asked right there", w.blank.is_open())
	await t.write("take weir done")
	await t.shot("64-comes-when")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	var by: Array = w.quick.senders_of("groups.reserve")
	ok("one trigger sends them, and the map stays", by.size() == 1 and mission.entry(by[0]).when == {"done": "take_weir"} and mission.entry(by[0]).do == [{"send": "reserve"}] and desk.chosen == ["groups.reserve"])
	w._wait_check = 0.0
	await t._wait(0.5)
	var late: Array = w.found.filter(func(f: Dictionary) -> bool: return str(f.get("raw", "")).contains("comes too late"))
	ok("it is said that they come too late: %s" % [late.map(func(f: Dictionary) -> String: return f.text)], late.size() == 1)
	await t.shot("65-too-late")
	# With two goals open at once nobody knows which is last. Then the dry run says it.
	mission.add("goals", {"do": "destroy", "group": mission.name_of(garrison), "text": "Destroy them"}, "destroy")
	w.dry_run()
	await t._wait(0.3)
	await t.push(say("dry.through"))
	await _until(func() -> bool: return w.dry._ended)
	await t._wait(0.2)
	ok("the dry run says it, too: " + w.dry._outcome, w.dry._warns)
	await t.shot("66-too-late-in-the-dry-run")
	w.leave_dry_run()
	mission.remove(["goals.destroy"])
	var ways: Array = w.mend.ways(late[0])
	ok("ways out: %s" % [ways.map(func(way: Array) -> String: return way[0])], ways.size() == 3)
	ways[0][1].call()
	w._wait_check = 0.0
	await t._wait(0.5)
	ok("the first makes the goal that comes after it %s" % [w.found.map(func(f: Dictionary) -> String: return f.text)], mission.ids("goals").size() == 2 and mission.entry(mission.ids("goals")[1]).after == "take_weir" and not w.found.any(func(f: Dictionary) -> bool: return str(f.get("raw", "")).contains("too late")))
	w.dry_run()
	await t._wait(0.3)
	await t.push(say("dry.through"))
	await _until(func() -> bool: return w.dry._ended)
	ok("and now they are fought: " + w.dry._outcome, not w.dry._warns and w.dry._outcome != "")
	w.leave_dry_run()
	# Places are called after the town beside them, because players read it in goals.
	var middle := Vector2(town.at[0], town.at[1])
	ok("a place beside a town says where: %s, %s" % [desk.name_near(middle + Vector2(0, -150)), desk.name_near(middle + Vector2(40, 0))], desk.name_near(middle + Vector2(0, -150)) == "North of Weir" and desk.name_near(middle + Vector2(40, 0)) == "East Weir" and desk.name_near(middle + Vector2(600, 0)) == "")
	# Somebody who isn't there yet, made from the blank of a step.
	desk.side = "west"
	var sent: String = mission.add("events", {"name": "Help", "when": {"done": "take_weir"}, "do": [{"send": null}]}, "help")
	desk.choose([sent])
	await t._wait(0.3)
	w._mission_sheet.next_blank("do.0")
	await t._wait(0.2)
	w._wait_check = 0.0
	await t._wait(0.6)
	ok("while the trigger is being written, nothing in it is called wrong", not w.found.any(func(f: Dictionary) -> bool: return str(f.get("id", "")) == sent) and w._blanks_left == 1)
	await escape(1)
	desk.choose([])
	await t._wait(0.3)
	ok("the list doesn't say to play while something is wrong", w.first_steps.next() == "mend" and w.first_steps._shown == "mend")
	desk.choose([sent])
	await t._wait(0.2)
	w._mission_sheet.next_blank("do.0")
	await t._wait(0.2)
	await t.push(say("blank.new_group"))
	await t._wait(0.2)
	ok("which unit is asked, enemies first", w.blank.is_open() and w.blank._all[0][0][0] == "east")
	await t.shot("67-a-new-group")
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	await t.shot("68-where-they-come")
	var many: int = mission.ids("groups").size()
	await t.click(on(town.at[0] - 100, town.at[1] - 150))
	await t._wait(0.3)
	var step: Dictionary = mission.entry(sent).do[0]
	ok("one click puts it there, it comes later, and the trigger has it: %s" % [step], mission.ids("groups").size() == many + 1 and step.send is String and mission.entry("groups." + step.send).waits == true and desk.chosen == [sent] and desk.side == "west")
	mission.remove([sent])
	edits.set_part(["minutes"], 20)
	ok("a time that is far off is noticed", not w.last_try.is_about_right(4) and w.last_try.is_about_right(17))
	w.hear({"m": "played", "text": "", "ended": true, "won": true, "seconds": 220.0, "never_ran": []})
	await escape(2)
	await t._wait(0.2)
	await t.shot("69-all-went-well")
	await t.push(say("last.minutes", {"minutes": 4}))
	ok("and put right with one click", edits.scenario.minutes == 4)
	# A choice made while a name is still being written: both count, and the panel shows what belongs to the choice.
	mission.add("goals", {"do": "destroy", "text": "New goal"}, "new")
	desk.choose(["goals.new"])
	await t._wait(0.3)
	var fields: Array = w._details.find_children("*", "LineEdit", true, false).filter(func(one: LineEdit) -> bool: return one.text == "New goal")
	fields[0].grab_focus()
	fields[0].text = "Take it back"
	var picks: Array = w._details.find_children("*", "OptionButton", true, false)
	var kinds: Array = mission.words.goals.keys()
	picks[0].item_selected.emit(kinds.find("take"))
	await t._wait(0.3)
	var shown: Array = w._details.find_children("*", "OptionButton", true, false)
	ok("a kind chosen while the name is written: %s" % [mission.entry("goals.new")], mission.entry("goals.new").do == "take" and mission.entry("goals.new").text == "Take it back" and not is_instance_valid(picks[0]) and shown[0].selected == kinds.find("take"))


func _a_convoy() -> void:
	print("--- a convoy")
	w.work_on(w.files.fresh("Convoy"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	await look(0, 0, 1.6)
	mission.add("groups", {"name": "Ambush", "side": "west", "seat": "first", "units": ["rifles"], "at": [20, 90]}, "ambush")
	mission.add("groups", {"name": "Convoy", "side": "east", "owner": "story", "units": ["rifles"], "at": [-200, 0]}, "convoy")
	desk.choose(["groups.convoy"])
	await t._wait(0.1)
	await t.click(on(-60, 10), MOUSE_BUTTON_RIGHT, true)
	await t._wait(0.1)
	await t.click(on(120, 0), MOUSE_BUTTON_RIGHT, true)
	await t._wait(0.1)
	var way: Array = w.quick.way_of("groups.convoy").map(func(order: Dictionary) -> String: return order.place)
	await t.key(KEY_G)
	await t._wait(0.1)
	await t.write("before it")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	ok("G on a group with a way: stop it before its end", way.size() == 2 and mission.ids("goals").size() == 1 and mission.ids("triggers").any(func(id: String) -> bool: return mission.entry(id).get("when") == {"enters": way[1], "who": "convoy"} and mission.entry(id).do[0].has("fail")))
	await layer("briefing")
	await t._wait(0.2)
	await t.push(say("briefing.add_arrow"))
	await t._wait(0.2)
	var arrow: Dictionary = mission.briefing()[-1]
	ok("the first arrow leads from the players to where they meet it %s" % [arrow], arrow.get("to") == way[0] and arrow.has("from") and desk.map_data.point(mission.entry("places." + arrow.from).at) == Vector2(20, 90))
	ok("and nothing is wrong with it", _wrong_with("briefing").is_empty())
	await _a_third_truck()
	await _trucks_to_a_town()


## The starter with the trucks says "one is lost" and "both are through" by numbers. A third truck may not make them wrong.
func _a_third_truck() -> void:
	mission.add("groups", {"name": "Trucks", "side": "west", "owner": "story", "units": ["truck", "truck"], "at": [0, 200]}, "trucks")
	mission.add("events", {"name": "One is lost", "when": {"any": [{"vehicles": "trucks", "at_most": 1}, {"gone": "trucks"}]}, "do": [{"order": "trucks", "do": "stop"}]}, "one_lost")
	mission.add("events", {"name": "All are there", "when": {"vehicles": "trucks", "at_least": 2}, "do": [{"card": "Through"}]}, "all_there")
	mission.add("events", {"name": "Somebody is", "when": {"vehicles": "trucks", "at_least": 1}, "do": [{"card": "One"}]}, "some")
	await layer("groups")
	desk.choose(["groups.trucks"])
	await t._wait(0.2)
	await t.push(say("group.add_unit"))
	await t._wait(0.2)
	ok("with a third truck, 'one is lost' and 'all of them' count three", mission.entry("events.one_lost").when.any[0].at_most == 2 and mission.entry("events.all_there").when.at_least == 3)
	ok("another number is the maker's own", mission.entry("events.some").when.at_least == 1)
	ok("and the maker hears of it: %s" % w._toast_text.text, "One is lost" in w._toast_text.text and "All are there" in w._toast_text.text and not "Somebody" in w._toast_text.text)
	await t.key(KEY_Z, true)
	ok("one step back takes back all of it", mission.entry("groups.trucks").units.size() == 2 and mission.entry("events.one_lost").when.any[0].at_most == 1 and mission.entry("events.all_there").when.at_least == 2)
	# "A, and B or C": the button beside the condition writes it.
	desk.choose(["events.one_lost"])
	await t._wait(0.3)
	mission.put_in("events.one_lost", "when", {"all": [{"after": "0:05"}, {"half": "trucks"}]})
	await t._wait(0.3)
	sheet._choose_step("when.all.1")
	await t._wait(0.2)
	await t.push(say("step.or_else"))
	await t._wait(0.2)
	await t.write("some time")
	await t.key(KEY_ENTER)
	await t._wait(0.4)
	var both: Dictionary = mission.entry("events.one_lost").when
	ok("'or something else' stands beside that one only: %s" % [both], both.get("all") is Array and both.all.size() == 2 and both.all[1].get("any") is Array and both.all[1].any.size() == 2 and both.all[1].any[0] == {"half": "trucks"})
	await escape(2)
	ok("a third goes beside them", mission.add_or("events.one_lost", "when.all.1.any.0", {"after": "9:00"}) == "when.all.1.any.1" and mission.entry("events.one_lost").when.all[1].any.size() == 3)
	ok("beside one that is turned round, too", mission.put_in("events.some", "when", {"not": {"half": "trucks"}}) != false and mission.add_or("events.some", "when.not", {"after": "9:00"}) == "when.any.1" and mission.entry("events.some").when.any[0] == {"not": {"half": "trucks"}})
	# "The tank comes": typed by name, also when it still stands there from the start.
	mission.add("groups", {"name": "Old tank", "side": "west", "owner": "player", "units": ["tank"], "at": [40, 200]}, "old_tank")
	desk.choose(["groups.convoy"])
	await t.key(KEY_T)
	await t._wait(0.2)
	await t.write("lost half")
	await t.key(KEY_ENTER)
	await t._wait(0.3)
	await t.write("tank comes")
	await t._wait(0.1)
	ok("and before anything that it could be ordered", w.blank._shown[0][0] is Dictionary and w.blank._shown[0][0].has("send"))
	await t.key(KEY_ENTER)
	await t._wait(0.4)
	ok("who is sent by a trigger comes later", mission.ids("triggers").any(func(id: String) -> bool: return mission.entry(id).get("do") == [{"send": "old_tank"}]) and mission.entry("groups.old_tank").get("waits") == true)
	await escape(2)
	await t.key(KEY_Z, true)
	ok("one step takes back both", not mission.entry("groups.old_tank").has("waits") and not JSON.stringify(mission.all_of("events")).contains("old_tank"))
	# Whoever is picked by chance and sent then doesn't wait for a wave any more.
	mission.add("groups", {"name": "Spare", "side": "east", "owner": "story", "units": ["rifles"], "at": [200, 200], "waits": true}, "spare")
	var ready: RefCounted = w.ready_made
	ok("a group that nobody sends is offered", "spare" in ready._idle())
	mission.add("events", {"name": "Pick", "when": {"after": "9:00"}, "do": [{"pick": ["spare"], "as": "chosen"}, {"send": "$chosen"}]}, "pick")
	ok("and one that is picked by chance isn't", not "spare" in ready._idle())


## Trucks that go by themselves and have to arrive: put down, sent, and asked for, with the tool still in the hand.
func _trucks_to_a_town() -> void:
	var fresh: Dictionary = w.files.fresh("Trucks")
	fresh["map"] = {"code": "W2-MADE-UP-1", "country": {"towns": {"weir": {"at": [60, 0], "kind": "town", "radius": 60, "name": "Weir"}}}}
	w.work_on(fresh, false)
	w._close_picker()
	w.set_work("mission")
	await look(0, 0, 1.0)
	await t._wait(0.3)
	var towns: Array = desk.towns_without_area(Vector2.ZERO)
	var town: Dictionary = desk.entry(towns[0])
	var middle: Vector2 = desk.map_data.point(town.at)
	desk.take_tool("groups", "truck")
	var truck: String = mission.add("groups", {"side": "west", "seat": "first", "units": ["truck", "truck"], "at": [middle.x - 150, middle.y]}, "truck")
	mission.add("places", {"at": [middle.x - 150, middle.y + 120], "radius": 20, "name": "Elsewhere"}, "elsewhere")
	desk.choose([truck])
	await t.click(on(middle.x, middle.y), MOUSE_BUTTON_RIGHT)
	await t._wait(0.1)
	ok("a right click with the tool in the hand asks at once where they go", w._menu != null and desk.chosen == [truck] and desk.tool.layer == "")
	await t.push(say("menu.go_alone"))
	var aim: Variant = mission.entry(truck).get("order", {}).get("place")
	ok("in the middle of a town the whole town is meant", aim is String and mission.title("places." + str(aim)) == str(town.name))
	await t.key(KEY_G)
	await t._wait(0.1)
	var rows: Array = w.blank._shown.map(func(one: Variant) -> String: return str(one))
	var first := rows.find_custom(func(one: String) -> bool: return one.contains(say("goal.this.bring", {"place": town.name})))
	var other := rows.find_custom(func(one: String) -> bool: return one.contains(say("goal.this.bring", {"place": "Elsewhere"})))
	ok("G offers the place where they go before all others", first >= 0 and first < other)
	await t.write(say("goal.this.bring", {"place": town.name}))
	await t.key(KEY_ENTER)
	await t._wait(0.2)
	ok("and the goal says what players bring where: %s" % mission.title(mission.ids("goals")[-1]), mission.title(mission.ids("goals")[-1]) == say("goal.as.bring", {"who": say("goal.own.one", mission.unit_words("truck", true)), "what": town.name}))


## Choosing a group while areas are in hand brings more tools above the map. The ground stays under the mouse meanwhile.
func _ground_stays() -> void:
	print("--- the ground stays")
	w.work_on(w.files.fresh("Ground"), false)
	w._close_picker()
	edits.set_part(["map", "code"], "W2-MADE-UP-1")
	w.set_work("mission")
	await look(0, 0, 1.6)
	var group: String = mission.add("groups", {"side": "west", "units": ["rifles"], "at": [60, 40]}, "squad")
	mission.add("places", {"at": [-60, 40], "radius": 30}, "spot")
	desk.take_layer("areas")
	await t._wait(0.3)
	var at := on(60, 40)
	var high: float = w.view.size.y
	await t.press(at, true, MOUSE_BUTTON_LEFT)
	await t._wait(0.1)
	ok("there is less room for the map now", w.view.size.y < high)
	ok("and the ground is where it was", on(60, 40).distance_to(at) < 1.0)
	await t.press(at + Vector2(1, 1), false, MOUSE_BUTTON_LEFT)
	ok("so a click pulls nothing", desk.chosen == [group] and mission.entry(group).at == [60, 40])


## Clicks, pulls and keys at random, for `seconds`, on both halves of the work. Another one each time with SEED=2 and so on.
## Mistakes in the scripts count as everywhere, and undo has to lead back to where it began.
func _at_random(seconds := 60.0) -> void:
	var number := maxi(1, int(OS.get_environment("SEED")))
	seed(number)
	await escape(3)
	edits.finish()
	var before := JSON.stringify(edits.scenario, "", true)
	edits._done.clear()             # or Ctrl+Z on the way would take back what was there before
	var had := 0
	var last := []
	var until := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < until and t.catcher.errors.is_empty():
		last.append(await _something())
		var kept: Array = desk.things().duplicate()
		desk.forget()
		if not _are_alike(kept, desk.things()):
			ok("the map shows what is there, after %s" % last[-1], false)
			break
		if last.size() > 6:
			last.pop_front()
		if w._sheet != null:
			w._drop_sheet()
	if not t.catcher.errors.is_empty():
		print("        the last things done: ", last)
	await escape(4)
	edits.finish()
	var steps: int = edits._done.size() - had
	while edits._done.size() > had and not edits.undo().is_empty():
		pass
	ok("undo leads back over %d steps, seed %d" % [steps, number], steps > 5 and JSON.stringify(edits.scenario, "", true) == before)


# Letting go rounds the numbers a little, and that isn't told.
func _are_alike(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		var one: PackedVector2Array = desk.map_data.points_of(a[i][1], a[i][2])
		var other: PackedVector2Array = desk.map_data.points_of(b[i][1], b[i][2])
		if a[i][0] != b[i][0] or a[i][2].keys() != b[i][2].keys() or one.size() != other.size():
			return false
		for k in one.size():
			if one[k].distance_to(other[k]) > 0.2:
				return false
	return true


func _something() -> String:
	var spot := func() -> Vector2: return w.view.get_global_rect().position + Vector2(randf_range(20, w.view.size.x - 20), randf_range(80, w.view.size.y - 20))
	if randf() < 0.05:
		w.set_work("mission" if desk.work == "map" else "map")
	if randf() < 0.05:
		w.view.zoom_by([0.5, 2.0].pick_random(), w.view.size * 0.5)
		w.view.go_to(Vector2(randf_range(-300, 300), randf_range(-300, 300)))
	var way := [spot.call()]
	for i in randi_range(1, 6):
		way.append(way[0] + Vector2(randf_range(-200, 200), randf_range(-200, 200)))
	var dice := randi() % 14
	if dice < 2:
		desk.take_layer((desk.map_data.layers() if desk.work == "map" else ["groups", "areas", "routes"]).pick_random())
		return "layer " + desk.layer
	if dice < 5:
		await t.key(KEY_1 + randi() % 8)
		await t.drag(way)
		await t.click(spot.call())
		return "tool %s: %s" % [desk.tool, way]
	if dice < 7:
		await t.click(way[0], MOUSE_BUTTON_LEFT, randf() < 0.2)
		return "click at %s" % way[0]
	if dice < 9:
		await t.drag(way)
		return "pull along %s" % [way]
	if dice < 10:
		await t.click(way[0], MOUSE_BUTTON_RIGHT)
		var rows: Array = w._menu.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not b.disabled) if w._menu != null else []
		if rows.is_empty() or randf() < 0.5:
			return "right click at %s" % way[0]
		var row: Button = rows.pick_random()
		var text := row.text
		await t.click(row.get_global_rect().get_center())
		return "right click at %s, then %s" % [way[0], text]
	var ctrl := dice == 13
	var press: Key = ([KEY_Z, KEY_Z, KEY_Y, KEY_C, KEY_V, KEY_D, KEY_A] if ctrl else [KEY_DELETE, KEY_R, KEY_ENTER, KEY_M, KEY_X, KEY_N, KEY_L, KEY_O, KEY_BACKSPACE, KEY_LEFT, KEY_UP, KEY_V, KEY_F]).pick_random()
	await t.key(press, ctrl)
	return ("Ctrl+" if ctrl else "") + OS.get_keycode_string(press)


## Every row, condition and step has a sign of its own, and without pictures everything is drawn the way it was.
func _signs() -> void:
	var icons: RefCounted = w.parts.icons
	var without := []
	for row: String in w._layer_rows:
		if not icons.has(row):
			without.append(row)
	for part in ["conditions", "steps"]:
		for word: String in w.mission.words.get(part, {}):
			var under := str(w.tell.about(word, part).get("under", ""))
			if not icons.has(icons.for_word(part, word, under)) or not (icons.WORDS[part].has(word) or icons.HEADINGS.has(under)):
				without.append(word)
	for name: String in w.ready_made.ALL:
		if not icons.has(icons.READY.get(name, "")):
			without.append(name)
	ok("every row, condition, step and ready-made trigger has a sign: %s" % [without], without.is_empty())
	w.ready_made.open()
	await t.shot("signs-ready")
	w._close_over()
	var had: bool = w.look.art
	for work in ["map", "mission"]:
		w.set_work(work)
		for layer: String in w._layer_rows:
			desk.take_layer(layer)
			await t.shot("signs-" + layer.replace(".", "-"))
	var was: float = w.look.larger
	w.look.larger = 1.5
	w._fit_window()
	for layer in ["works", "buildings", "groups", "triggers"]:
		w.set_work("mission" if layer in ["groups", "triggers"] else "map")
		desk.take_layer(layer)
		await t.shot("signs-150-" + layer)
	w.look.larger = was
	w._fit_window()
	w.set_work("mission")
	desk.take_layer("groups")
	w.look.art = false
	w.refresh_views()
	ok("without pictures the signs and unit boxes are the old ones", not icons.on() and not w.symbols.is_clear() and w.parts.sign_of("groups", Color.WHITE) == null)
	w.look.art = had


## At 150%, what is there only for missions of one's own: their names on the first page, the campaign, a role and a unit type.
func _own_fit() -> void:
	var from: Dictionary = w.files.in_folders(w.examples).filter(func(o: Dictionary) -> bool: return o.name.contains("last_truck"))[0]
	var folder: String = w.files.copy_pack(from.folder, "Names to read")
	var was: float = w.look.larger
	w.look.larger = 1.5
	w._fit_window()
	w.show_start()
	await t._wait(0.3)
	var cut: Array = w._empty.find_children("*", "Label", true, false).filter(func(l: Label) -> bool:
		return l.text.begins_with("2. ") and l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x > l.size.x + 1.0)
	ok("names of one's own missions can be read: %s" % [cut.map(func(l: Label) -> String: return "%s in %d" % [l.text, l.size.x])], cut.is_empty())
	w._drop_empty()
	w.open_file(folder, from.name)
	await t._wait(0.4)
	w._close_picker()
	w.set_work("mission")
	var sheet: Control = w._mission_sheet
	for layer in ["campaign", "seats", "unit_types"]:
		desk.take_layer(layer)
		if layer != "campaign":
			if mission.ids(layer).is_empty():
				w.begin_entry(layer)
				await t._wait(0.3)
				w._close_over()
			if not mission.ids(layer).is_empty():
				desk.choose([mission.ids(layer)[0]])
		await t._wait(0.3)
		var out := _sticking_out(sheet, sheet)
		ok("%s with something in it fits at 150%%: %s" % [layer, out], out.is_empty() and sheet.visible)
	w.look.larger = was
	w._fit_window()


## One of every kind that can be on a map, with each tool: at 150% nothing widens the panel at the right or sticks out of the middle.
func _every_thing_fits() -> void:
	var list: Dictionary = desk.map_data.w.layers
	var map := {"code": "W2-X", "country": {}}
	var spots := 0
	for layer: String in list:
		var all := {}
		for kind: String in desk.map_data.kinds(layer) if not desk.map_data.kinds(layer).is_empty() else [""]:
			var at := [spots % 24 * 40.0 - 480.0, spots / 24 * 40.0 - 300.0]
			spots += 1
			var made := {} if kind == "" else {"kind": kind}
			# Whichever of these the layer uses for its place.
			made.merge({"at": at, "points": [at, [at[0] + 25.0, at[1]]], "outline": [at, [at[0] + 25.0, at[1]], [at[0] + 25.0, at[1] + 25.0]]})
			all["%s_%d" % [kind if kind != "" else "one", spots]] = made
		if layer.begins_with("country."):
			map.country[layer.trim_prefix("country.")] = all
		else:
			map[layer] = all
	w.work_on(w.files.fresh("Every kind").merged({"map": map}, true), false)
	w._close_over()
	var was: float = w.look.larger
	w.look.larger = 1.5
	w._fit_window()
	w.set_work("map")
	await t._wait(0.3)
	var wider := []
	var seen := 0
	for thing in desk.things().duplicate():
		desk.choose([thing[0]])
		await t.get_tree().process_frame
		seen += 1
		if w._right.get_combined_minimum_size().x > w.RIGHT + 0.5:
			wider.append("%s %d" % [thing[0], w._right.get_combined_minimum_size().x])
	ok("%d kinds of things keep the panel at the right as it is: %s" % [seen, wider], seen > 40 and wider.is_empty())
	desk.choose([])
	var out := []
	for work in ["map", "mission"]:
		w.set_work(work)
		for layer: String in w._layer_rows:
			desk.take_layer(layer)
			await t.get_tree().process_frame
			await t.get_tree().process_frame
			out.append_array(_sticking_out(w._middle, w._middle).map(func(s: String) -> String: return "%s: %s" % [layer, s]))
			for kind: String in desk.map_data.kinds(layer) if list.has(layer) else []:
				desk.take_tool(layer, kind)
				await t.get_tree().process_frame
				out.append_array(_sticking_out(w._side_box, w._middle).map(func(s: String) -> String: return "%s %s: %s" % [layer, kind, s]))
			desk.take_tool("", "")
			if w._play.get_global_rect().end.x > w._root.get_global_rect().end.x + 0.5:
				out.append("%s pushes Play it out" % layer)
	ok("the tools of every page are inside of the window: %s" % [out], out.is_empty())
	w.look.larger = was
	w._fit_window()


## Each of our demos opens with what to look at and what to try, and every one of these leads to something that is there.
func _lessons() -> void:
	var lessons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(t.box.path_join("examples/lessons.json")))
	var with := {}
	for pack in DirAccess.get_directories_at(t.box.path_join("examples")):
		var folder: String = t.box.path_join("examples").path_join(pack)
		for file in DirAccess.get_files_at(folder.path_join("scenarios")):
			with[file.get_basename()] = folder
	ok("every demo has a lesson", with.keys().all(func(n: String) -> bool: return lessons.has(n)) and with.size() == lessons.size())
	for n: String in with:
		w.open_file(with[n], n, true)
		await t._wait(0.1)
		ok(n + " knows which demo it was", w.lesson.demo() == n)
		var ids: Array = lessons[n].look + lessons[n].try
		var rows: Array = w.lesson._rows(n)
		ok(n + ": everything it points to is there", rows.map(func(row: Dictionary) -> String: return row.id) == ids)
		ok(n + ": and has its words, not longer than the panel shows", rows.all(func(row: Dictionary) -> bool: return not row.words.begins_with("map.") and row.words.length() <= 170))
		ok(n + ": no words are left over", not t.look.words.has("map.lesson.%s.look%d" % [n, lessons[n].look.size() + 1]) and not t.look.words.has("map.lesson.%s.try%d" % [n, lessons[n].try.size() + 1]))
		await t.shot("lesson-%s" % n)
		for i in rows.size():
			var there := _beside("%s: %s" % [w.lesson._kind(rows[i].id), w.mission.title(rows[i].id)] if i == 0 else say("lesson.next"))
			ok(n + ": a button leads to " + rows[i].id, there != null)
			if there == null:
				break
			there.pressed.emit()
			await t._wait(0.05)
			ok(n + ": then it is chosen, with what to notice", w.desk.chosen == [rows[i].id] and _reads(rows[i].words) and w._right.get_combined_minimum_size().x <= w.RIGHT + 0.5)
		await t.shot("lesson-%s-last" % n)
		_beside(say("lesson.back")).pressed.emit()
		await t._wait(0.05)
		ok(n + ": and back to the list", w.desk.chosen.is_empty() and _reads(say("lesson.title")))
	# Hidden, taken back, and with something deleted that it names.
	_beside(say("lesson.hide_tip")).pressed.emit()
	await t._wait(0.05)
	ok("hidden", not _reads(say("lesson.title")) and w.lesson.demo() == "")
	edits.undo()
	await t._wait(0.05)
	ok("and back with undo", _reads(say("lesson.title")))
	var of: String = w.lesson.demo()
	var before: int = w.lesson._rows(of).size()
	edits.set_part(lessons[of].try[-1].split("."), null)
	await t._wait(0.05)
	ok("what the maker deleted is left out", w.lesson._rows(of).size() == before - 1)
	for wrong in [7, "", "../x", [], {}, null]:
		edits.set_part(["desk", "demo"], wrong)
		await t._wait(0.02)
		ok("no lesson for %s" % str(wrong), w.lesson.demo() == "" and not _reads(say("lesson.title")))


# A button in the panel on the right. A blank of a trigger may be called the same.
func _beside(text: String) -> Button:
	for button: Button in w._details.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and (button.text == text or button.tooltip_text == text):
			return button
	return null


func _reads(words: String) -> bool:
	return w._details.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.is_visible_in_tree() and label.text == words)
