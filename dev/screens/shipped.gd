extends "res://main.gd"
## Shows the missions that come with the mod on our screens, one after the other, and names every text that doesn't fit.
## Each is played through by `story/play_through.gd`, and its messages go to the screens. See README.md.

const UNITS := "format/words.json"
const PLACES := ["cold_engine", "face_to_face", "last_truck", "seven_more", "side_by_side", "small_battles", "up_there"]
const NO_COVER_YET := ["somebody_up_there"]        # its picture is ordered

var _lib: RefCounted
var _list := []
var _cut := {}                    # texts that were already named


# A dry run that also keeps what it would show, with the time.
const LISTENS := "extends \"%s\"\nvar heard := []\nfunc _show(m: Dictionary, answers: Dictionary, look_up: Callable) -> void:\n\theard.append([t, m.duplicate(true)])\n\tsuper(m, answers, look_up)\n"


func _tries() -> void:
	screens.last_look = 0.0
	_backdrop("page")
	_lib = _script("format/library.gd").new()
	_lib.load_part = _script
	_lib.words_list = _script("format/reader.gd").read_words(box.path_join(UNITS))
	_lib.progress_file = "user://shipped/progress.json"
	_lib.campaign_file = "user://shipped/campaigns.json"
	for file in [_lib.progress_file, _lib.campaign_file]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	_lib.patience = 60000
	var ids := PLACES.map(func(n: String) -> Dictionary:
		return {folder = box.path_join("examples").path_join(n), name = str(_script("format/library.gd").mod_in(box.path_join("examples").path_join(n)).get("name", n)), ours = true})
	if options.has("packs"):
		for folder: String in options.packs.split(","):
			ids.append({folder = folder, name = folder.get_file()})
	_list = _lib.entries(ids, [])
	var ids_again := ids.duplicate(true)
	_check("every mission that comes with the mod can be played", not _list.is_empty() and _list.all(func(e: Dictionary) -> bool: return e.problems.is_empty()))
	if not "--no-art" in OS.get_cmdline_user_args():
		_check("a mission of somebody else with the same name has none", screens.look.cover("/somewhere/mods/last_truck", "last_truck") == null
			and screens.look.cover(box.path_join("examples/last_truck"), "../people/voss") == null)
		for e in _list:
			if e.scenario in NO_COVER_YET:
				_check("%s has no cover yet. Once it has one, take it out of NO_COVER_YET" % e.scenario, screens.look.cover(e.pack, e.scenario) == null)
			else:
				_check("%s has a cover" % e.scenario, screens.look.cover(e.pack, e.scenario) != null)
	_check("each of them says what it shows", _list.filter(func(e: Dictionary) -> bool: return e.get("ours", false)).all(func(e: Dictionary) -> bool: return words.has("page.demo." + e.scenario)))
	screens.show_page(_list)
	await _wait(0.2)
	var only: String = options.get("mission", "")
	for i in _list.size():
		if only == "" or only in _list[i].scenario:
			screens.choose(_list[i].pack, _list[i].scenario)
			await _picture("%s-1-page" % _list[i].scenario)
	await _take_along(_list.filter(func(e: Dictionary) -> bool: return e.scenario == "until_morning"))
	# A word that is in the name of one mission and in what is told about others: Enter has to play the one with the name.
	for x in [["nine", "nine_loads"], ["until", "until_morning"]]:
		screens._page._search.text = x[0]
		screens._page._search.text_changed.emit(x[0])
		_check("searching for \"%s\"" % x[0], screens._page.entries[screens._page._chosen].scenario == x[1] and screens._page._at == 0)
	screens._page._search.clear()
	screens.close_page()
	for e in _list:
		if only == "" or only in e.scenario:
			await _mission(e)
	# The page once more, with what was won and where the campaign stands.
	_backdrop("page")
	_list = _lib.entries(ids_again, [])
	screens.show_page(_list)
	await _picture("z-page-later")


# Alone, the page asks what the roles take along.
func _take_along(some: Array) -> void:
	for e: Dictionary in some:
		screens.choose(e.pack, e.scenario)
		await _wait(0.1)
		var said := []
		var listen := func(m: Dictionary) -> void: said.append(m)
		screens.said.connect(listen)
		for b in screens._page.find_children("*", "Button", true, false).filter(func(x: Button) -> bool: return x.get_meta("id", "") == "brings_tool"):
			b.pressed.emit()
			_check("the next answer stands there", "AN ANTI-TANK TEAM" in b.text)
		screens._page._play()
		screens.said.disconnect(listen)
		_check("and goes into the battle", said.size() == 1 and said[0].get("picks") == {"tool": "rockets"})


func _mission(e: Dictionary) -> void:
	_backdrop("battle")
	var reader = _lib.reader_for(e.pack)
	var data: Dictionary = reader.for_play(e.scenario)
	var seat: String = options.get("seat", _script("format/library.gd").first_seat(data))
	var units := {}
	for n in _lib.words_list.units:
		units[n] = _lib.words_list.units[n].get("says", n)
	var run := _played(data, reader)
	var alone: bool = e.get("seats", 1) < 2
	var media: RefCounted = _script("format/media.gd").new()
	screens.begin_scenario({pack = e.pack, scenario = e.scenario, data = data, people = data.get("people", {}), seat = seat, alone = alone, host = true,
		picture = func(file: Variant) -> Variant: return media.picture(reader, file) if screens.look.art_home != "" else null,
		words = reader.words, units = units, plan = _lib.plan_of(e.scenario, data, seat, reader.words)})
	if data.has("briefing"):
		screens._play.alone = true               # with others it is read from the lobby, and looks the same
		screens.show({m = "ready"})
		await _picture("%s-2-briefing" % e.scenario)
		screens._briefing.begun.emit()
		screens._play.alone = alone
	# The moments with the longest line, the longest question and the most at the side, and the end.
	var most := {}
	var goals := {}
	for x in run.heard:
		var m: Dictionary = x[1]
		if not _is_for(m, data, seat):
			continue
		if m.m in ["goal", "counter", "call"]:
			var id: String = m.m + str(m.get(m.m))
			if m.get("state") in ["gone", "hidden"]:
				goals.erase(id)
			else:
				goals[id] = true
		for one in [["line", str(m.get("say", "")), 3], ["ask", "".join(m.get("choices", [])), 4], ["card", str(m.get("text", "")) + str(m.get("sub", "")), 5]]:
			var size: int = reader.words(one[1]).length() if m.m == one[0] else -1
			if size > most.get(one[0], [-1])[0]:
				most[one[0]] = [size, x[0], one[2]]
		if goals.size() > most.get("side", [-1])[0]:
			most["side"] = [goals.size(), x[0], 6]
	var from := 0
	var stops := most.keys()
	stops.sort_custom(func(a: String, b: String) -> bool: return most[a][1] < most[b][1])
	for name: String in stops:
		var until: float = most[name][1]
		while from < run.heard.size() and run.heard[from][0] <= until:
			_hear(run.heard[from], data, seat)
			from += 1
		if name != "card":
			screens._talk.end_card()           # our clock jumps, so the title would still stand there
			screens.tick(until)
		await _picture("%s-%d-%s" % [e.scenario, most[name][2], name])
	while from < run.heard.size():
		_hear(run.heard[from], data, seat)
		from += 1
	if screens._ending != null:
		await _picture("%s-7-end" % e.scenario)
	else:
		_check("%s comes to an end" % e.scenario, e.scenario == "nine_loads")
	screens.end_scenario()


func _hear(x: Array, data: Dictionary, seat: String) -> void:
	screens.tick(x[0])
	if _is_for(x[1], data, seat):
		var m: Dictionary = x[1]
		if m.m == "end":
			m = m.merged({losses = {data.seats[seat].side: {men = 14, vehicles = 1}, "others": {men = 37, vehicles = 2}}})
			m["record"] = _lib.record(screens._play.pack, screens._play.scenario, _lib.reader_for(screens._play.pack), m.ending, m.result == "won", m.seconds)
			var play: Dictionary = {pack = screens._play.pack, scenario = screens._play.scenario}
			var reader = _lib.reader_for(play.pack)
			# With others only the one that the scenario names itself, as in main.gd.
			var next: Dictionary = _lib.named_next(play, reader, _list) if not screens._play.get("alone", true) else _lib.next_mission(play, reader, m.ending, m.result == "won", m.get("remember", {}), _list, m.get("people", {}))
			if not next.is_empty():
				m["next"] = next.title
				m["next_is"] = _list.filter(func(e: Dictionary) -> bool: return e.pack == next.pack and e.scenario == next.scenario)[0]
			var over: Dictionary = _lib.campaign_over(play, reader, m.ending, m.result == "won", m.get("remember", {}), m.get("people", {}))
			if not over.is_empty():
				m["over"] = over
			_lib.remember(_lib.id_of(play.pack), play.scenario, m.ending, m.result == "won", m.seconds)
			var step: Dictionary = _lib.campaign().leads(play, reader, m.ending, m.result == "won", m.get("remember", {}), m.get("people", {}))
			if not step.is_empty():
				_lib.campaign().ended(_lib.id_of(play.pack), reader, step, m.get("remember", {}))
		# In a battle the first names stand on the map and aren't said. Here is no map.
		if m.m != "mark" or not m.has("place") or x[0] >= screens.NAMES_FIRST:
			screens.show(m)


static func _is_for(m: Dictionary, data: Dictionary, seat: String) -> bool:
	var to: String = m.get("to", "everyone")
	return to in ["", "everyone", seat, data.seats[seat].side] or (data.seats[seat].side == "" and data.sides.has(to))


func _played(data: Dictionary, reader) -> RefCounted:
	var listens := GDScript.new()
	listens.source_code = LISTENS % box.path_join("story/dry_run.gd")
	_check("the dry run can be listened to", listens.reload() == OK)
	var plan := {scenario = data.get("id", "x"), then = [], answers = {}}
	var player = _script("story/play_through.gd")
	player.answer_all(data, plan)
	var dry: RefCounted = listens.new()
	dry.begin(_script("story/engine.gd").new(), data, plan, _lib.words_list, reader.words)
	player = player.new()
	player.setup(dry)
	while dry.is_running():
		dry.step()
		player.go_on(plan)
	dry.finish()
	return dry


func _picture(name: String) -> void:
	await _wait(0.1)
	while screens._talk != null and screens._talk._keeping:          # the goals are still finding a size that fits
		await _wait(0.1)
	if screens._talk != null:
		screens._talk.show_words()
		if screens._talk._line != null:
			screens._talk._line_words.visible_ratio = 1.0
	await _shot(name)
	for l: Label in screens.find_children("*", "Label", true, false):
		if not l.is_visible_in_tree() or l.text == "" or _cut.has(l.text):
			continue
		var cut := l.max_lines_visible > 0 and l.get_line_count() > l.max_lines_visible
		# In a row of a list, longer words may end in dots. What wraps has to fit in every language.
		if not cut and not options.has("long") and not options.has("text") and l.autowrap_mode == TextServer.AUTOWRAP_OFF and l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
			var shown: String = l.text.to_upper() if l.uppercase else l.text
			cut = l.get_theme_font("font").get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x > l.size.x + 1.0
		if cut:
			_cut[l.text] = true
			_check("%s: all of it can be read: %s" % [name, l.text], false)
