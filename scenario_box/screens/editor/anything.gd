extends RefCounted
## Ctrl+K: one list with everything the window can do, place, open and find. Type a few letters, press Enter.
## It has no tools of its own. What it offers comes from the same lists as the rows on the left and the tiles above the map, so
## a new kind of thing is in here by itself. A new button of the window needs its line in `_to_do`.

const MOST_THINGS := 600

var window
var desk
var mission
var _all := []                     # [what it does, words], in the order of the list


func say(key: String, values := {}) -> String:
	return window._say(key, values)


func can_open() -> bool:
	return desk.edits != null and not window.mode in ["loading", "dry"]


func open() -> void:
	if not can_open():
		return
	_all = []
	var rows := []
	for one in _to_do() + _to_place() + _to_open() + _things():
		# [heading, name, small words, press, other words for it]
		rows.append([_all.size(), one[1], one[2], one[0], _sign_of(one[5]) if one.size() > 5 else null, one[4]])
		_all.append(one[3])
	var near := Rect2(Vector2(window._root.size.x * 0.5 - 165.0, 60.0), Vector2.ZERO)
	# Whoever types what should happen in the mission ("explosion") is asked when, and gets the trigger.
	window.blank.choose_from(near, rows, say("any.find"), func(i: Variant) -> void:
		var press: Callable = _all[i]
		_all = []
		press.call(), window.quick._elsewhere.bind(near, "") if desk.work == "mission" else Callable())
	window.blank.otherwise = func(text: String) -> Array:
		return [say("any.in_guide", {"what": text}), "F1", window.handbook.look_for.bind(text)] if window.handbook.has(text) else []


# The sign that this row of the editor's list has.
func _sign_of(row: String) -> Variant:
	return window.parts.sign_of.bind(row, window.look.SOFT) if window.parts.icons.on() and window.parts.icons.has(row) else null


# What makers from other editors call a page and what is on it.
func _other_words(row: String) -> String:
	return str(window.look.words.get("map.any.also.page_" + row, ""))


func _to_do() -> Array:
	var out := []
	var add := func(name: String, keys: String, press: Callable, also := "") -> void:
		out.append([say("any.do"), name, keys, press, also])
	var with: bool = not desk.chosen.is_empty()
	var story: bool = desk.work == "mission"
	if with:
		if story and desk.chosen.size() == 1 and window.quick.can_happen(desk.chosen[0]):
			add.call(say("any.when", {"what": desk.title_of(desk.chosen[0])}), "T", window.quick.when_this)
		if story and desk.chosen.size() == 1 and window.quick.can_be_goal(desk.chosen[0]):
			add.call(say("any.goal", {"what": desk.title_of(desk.chosen[0])}), "G", func() -> void: window.quick.ask_goal(window.quick._middle(), desk.chosen[0]))
		add.call(say("menu.copy"), "Ctrl+C", window.copy)
		add.call(say("menu.duplicate"), "Ctrl+D", window.duplicate_chosen, say("any.also.duplicate"))
		if desk.can_turn():
			add.call(say("menu.turn"), "R", window.turn_by_key.bind(false), say("any.also.turn"))
		if not story:
			add.call(say("menu.mirror"), "M", desk.mirror)
			add.call(say("menu.piece"), "", window.save_piece)
			if desk.can_line_up():
				add.call(say("menu.line_up"), "Ctrl+L", desk.line_up, say("any.also.line_up"))
			if desk.can_choose_alike():
				add.call(say("menu.alike"), "Ctrl+Shift+A", desk.choose_alike, say("any.also.alike"))
		add.call(say("menu.remove"), say("key.delete"), window.remove_chosen, say("any.also.remove"))
	for row in window.GROUPS.mission[1][1] + ["endings", "achievements"]:
		if row in mission.PARTS and row != "music":
			add.call(say("new." + row), "", _new.bind(row), say("any.also.new") + " " + say("layer." + row) + " " + _other_words(row))
	add.call(say("new.sounds"), "", _new_sound, " ".join([say("any.also.new"), say("around.tab"), window.look.words.get("map.also.sound", "")]))
	for name in window.ready_made.ALL:
		add.call(say("any.ready", {"what": say("ready." + name)}), "", func() -> void:
			_go("triggers", "mission")
			window.ready_made.open(name), " ".join([say("any.also.ready"), say("ready.%s.about" % name), window.look.words.get("map.ready.%s.also" % name, "")]))
	if window.same_for.can(desk.chosen):
		add.call(say("same_for.open"), "", window.same_for.open, say("any.also.duplicate"))
	# What the tools for houses can do has no tile of its own, only a switch above the map.
	for way in ["street", "area"]:
		add.call(say("any.houses_" + way), "", func() -> void:
			_go("buildings", "map")
			desk.many.way = way
			desk.take_tool("buildings", desk.kinds("buildings")[0]), say("any.also.houses"))
	for to in ["damage", "gone"]:
		add.call(say("any.house_" + to), "", func() -> void:
			_go("buildings", "map")
			desk.to_house = to
			desk.take_tool("changes", desk.kinds("changes")[0] if not desk.kinds("changes").is_empty() else ""), say("any.also.houses"))
	if window.last_try.is_there():
		add.call(say("last.open"), "", window.last_try.open, say("any.also.last"))
	if window.mode == "walking":
		add.call(say("foot.on_foot"), "B", func() -> void: window.stand(not window._on_foot.button_pressed, true), "3d")
		add.call(say("foot.like_game"), "Home", func() -> void: window._like_game.button_pressed = not window._like_game.button_pressed, "3d")
		add.call(say("foot.above"), "Tab", window.look_flat.bind(not window.flat), say("any.also.look"))
	if window.mode in ["map", "walking"] and (window.beside or window._has_room_beside()):
		add.call(say("foot.beside"), "U", func() -> void: window.show_beside(not window.beside), "3d " + say("any.also.look"))
	if window.view.visible:
		add.call(say("foot.sight"), "L", func() -> void: window._sight.button_pressed = not window._sight.button_pressed, say("any.also.sight"))
		for i in window.ground.LOOKS.size():
			var to: String = window.ground.LOOKS[i]
			add.call(say("any.look", {"what": say("foot.look_" + to)}), "", func() -> void:
				window._look_choice.select(i)
				window._choose_look(to), say("any.also.look"))
	add.call(say("top.play"), "F5", window.play_it, say("any.also.play"))
	var roles: Array = window.mission.ids("seats")
	if roles.size() > 1:
		for id in roles.slice(0, 12):
			add.call(say("any.play_as", {"who": window.mission.title(id)}), "", window.play_it.bind("normal", {}, window.mission.name_of(id)), say("any.also.play"))
	add.call(say("top.dry"), "F6", window.dry_run, say("any.also.dry"))
	add.call(say("top.walk") if window.mode == "map" else say("top.back"), "", window._walk_or_back, "3d")
	add.call(say("top.save"), "Ctrl+S", window.save)
	add.call(say("briefing.see"), "", func() -> void: window.seen_by_players.open(Rect2(window._root.size * 0.5, Vector2.ZERO)), say("layer.briefing"))
	add.call(say("share.open"), "", window.share_it, say("any.also.share"))
	add.call(say("any.undo"), "Ctrl+Z", window.undo)
	add.call(say("any.redo"), "Ctrl+Y", window.redo)
	add.call(say("menu.paste"), "Ctrl+V", window.paste)
	add.call(say("any.whole"), "", func() -> void: window.view.fit(window.view.whole(), 24.0), say("any.also.whole"))
	var code: Variant = desk.edits.scenario.get("map", {}).get("code")
	if desk.map_data.in_light(code, true) != "":
		var dusk: bool = desk.map_data.is_dusk(code)
		add.call(say("light.to_day" if dusk else "light.to_dusk"), "", window.set_dusk.bind(not dusk), say("any.also.light"))
	if window.can_resize():
		add.call(say("size.open"), "", window.resize.ask, say("any.also.size"))
	add.call(say("menu.measure"), "N", window.measure, say("any.also.measure"))
	add.call(say("foot.overview"), "", func() -> void: window.show_overview(not window._with_overview.button_pressed), say("any.also.overview"))
	add.call(say("foot.panels"), "H", func() -> void: window.show_panels(not window._panels.button_pressed))
	add.call(say("top.rename"), "", window._rename_scenario)
	add.call(say("book.title"), "F1", window.handbook.open, say("any.also.help"))
	return out


func _to_place() -> Array:
	var out := []
	for work in [desk.work, "map" if desk.work == "mission" else "mission"]:
		for group in window.GROUPS[work]:
			for which in group[1]:
				for kind in desk.kinds(which):
					out.append([say("any.place"), desk.kind_name(which, kind), say("layer." + which), func() -> void:
						_go(which, work)
						desk.take_tool(which, kind), say("any.also.place") + " " + desk.other_words(which, kind), which])
	for one in window.all_pieces():
		out.append([say("any.place"), one.name, say("list.pieces"), func() -> void:
			_go("works", "map")
			window.hold_piece(one.file), say("any.also.place") + " " + str(one.get("about", ""))])
	return out


func _to_open() -> Array:
	var out := []
	for work in ["mission", "map"]:
		for group in window.GROUPS[work]:
			for which in group[1]:
				out.append([say("any.open"), say("layer." + which), say("top." + work), _go.bind(which, work), _other_words(which), which])
	return out


func _things() -> Array:
	var out := []
	for row in mission.PARTS:
		for id in mission.ids(row):
			out.append([say("any.things"), desk.title_of(id), say("layer." + row), window.choose_thing.bind(id), window.words_in(desk.entry(id)).left(4000), row])
	for which in desk.ORDER:
		for id in desk.ids(which):
			if mission.part_of(id) == "":
				out.append([say("any.things"), desk.title_of(id), say("layer." + which), window.choose_thing.bind(id), "", which])
			if out.size() >= MOST_THINGS:
				return out
	return out


func _go(which: String, work: String) -> void:
	if desk.work != work:
		window.set_work(work)
	desk.take_layer(which)


func _new_sound() -> void:
	_go("music", "mission")
	window.new_entry("sounds")


func _new(row: String) -> void:
	if desk.work != "mission":
		window.set_work("mission")
	window.begin_entry(row)
