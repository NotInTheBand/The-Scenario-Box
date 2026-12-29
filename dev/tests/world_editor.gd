extends SceneTree
# What the World Editor (docs/world-editor.md) is made of, without a window: the copies of maps, the folder of the game, land
# made here, and the answers in the game's place. The window itself is tried by world_editor/tries.gd.
#   godot --headless --no-header --path . --script dev/tests/world_editor.gd

const LAYERS := ["towns", "roads", "rivers", "woods", "plateaus", "hills", "lakes", "fords", "fields", "starts"]

var map_data = load("res://scenario_box/format/map_data.gd").new()
var checker = load("res://scenario_box/format/map_check.gd").new()
var own_land = load("res://scenario_box/edit/own_land.gd").new()
var atlas_script: GDScript = load("res://scenario_box/format/atlas.gd")
var home_script: GDScript = load("res://world_editor/home.gd")
var at := ""
var ok := 0
var bad := 0


func _init() -> void:
	map_data.setup(JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/format/words.json")))
	checker.setup(map_data)
	own_land.checker = checker
	own_land.map_data = map_data
	at = OS.get_temp_dir().path_join("world_editor_%d" % OS.get_process_id())
	for m in get_method_list():
		if m.name.begins_with("test_"):
			call(m.name)
			wipe(at)
	print("%d right, %d wrong" % [ok, bad])
	quit(1 if bad else 0)


func is_true(what: bool, text: String) -> void:
	if what:
		ok += 1
	else:
		bad += 1
		print("WRONG: ", text)


func wipe(folder: String) -> void:
	var dir := DirAccess.open(folder) if DirAccess.dir_exists_absolute(folder) else null
	if dir == null:
		return
	dir.include_hidden = true
	for n in dir.get_directories():
		if not dir.is_link(n):
			wipe(folder.path_join(n))
	for n in dir.get_files():
		dir.remove(n)
	DirAccess.remove_absolute(folder)


func put(file: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(at.path_join(file).get_base_dir())
	var f := FileAccess.open(at.path_join(file), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func settings(size := 1) -> Dictionary:
	return {"size": size, "season": "W", "dusk": 0, "towns": 1, "rivers": 1, "hills": 1, "woods": 1}


func an_atlas() -> RefCounted:
	var a = atlas_script.new()
	a.setup(map_data, at.path_join("maps"))
	return a


# As if the game had shown it.
func from_game(code: String, seed_ := 7) -> Dictionary:
	var s: Dictionary = own_land.make(settings(), seed_)
	s.erase("own")
	s.code = code
	s.houses = []
	for town in s.country.towns.values():
		s.houses.append({"at": [town.at[0] + 8, town.at[1]], "size": [10, 8], "facing": 0, "kind": "house", "floors": 1})
	return s


func same(a: Variant, b: Variant) -> bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a))) == JSON.stringify(JSON.parse_string(JSON.stringify(b)))


# --- Land made here

func test_cut_at_the_edge() -> void:
	var line := PackedVector2Array([Vector2(-900, 0), Vector2(0, 0), Vector2(0, 900), Vector2(300, 900), Vector2(300, 0), Vector2(310, 0)])
	var pieces: Array = own_land.within(line, 500.0, 400.0, false)
	is_true(pieces.size() == 2, "a line that comes back is two")
	is_true(pieces[0].size() == 3 and pieces[0][0].is_equal_approx(Vector2(-500, 0)) and pieces[0][2].is_equal_approx(Vector2(0, 500)), "it ends past the edge, in the same direction")
	is_true(pieces[1].size() == 3 and pieces[1][0].is_equal_approx(Vector2(300, 500)) and pieces[1][2] == Vector2(310, 0), "and so does the rest")
	is_true(own_land.within(PackedVector2Array([Vector2(-900, 450), Vector2(900, 450)]), 500.0, 400.0, false).is_empty(), "what only passes by isn't there")
	is_true(own_land.within(PackedVector2Array([Vector2(-900, 10), Vector2(900, 10)]), 500.0, 400.0, false).size() == 1, "a line with both ends far outside is")
	var wood := PackedVector2Array([Vector2(0, 0), Vector2(900, 0), Vector2(900, 200), Vector2(0, 200)])
	var left: Array = own_land.within(wood, 500.0, 400.0, true)
	is_true(left.size() == 1 and Array(left[0]).all(func(p: Vector2) -> bool: return p.x <= 500.1), "an outline is cut, too")


func test_own_land() -> void:
	for size in [1, 2, 3]:
		var s: Dictionary = own_land.make(settings(size), size * 11)
		is_true(LAYERS.all(func(n): return s.country[n] is Dictionary) and s.own, "all of the land is drawn")
		is_true(not s.has("houses"), "nobody claims to know its houses")
		is_true(same(s, own_land.make(settings(size), size * 11)), "the same dice give the same land")
		var found: Array = checker.check({"map": {"code": s.code, "country": s.country}, "sides": {"west": {}, "east": {}}}, s)
		is_true(found.filter(func(f): return f.level == "error").is_empty(), "the checks find no mistake in it: %s" % [found])
		var empty: Dictionary = own_land.empty(settings(size), 3)
		is_true(empty.country.towns.is_empty() and empty.country.starts.size() == 2, "empty land has only its starting places")


func test_sizes_of_their_own() -> void:
	for across in [800, 1800, 4000]:
		var s: Dictionary = own_land.make(settings(across), across)
		is_true(s.across == across and absf(s.half * 2.0 - across) < 7.3, "%d m from edge to edge: %s" % [across, s.half])
		var map := {"code": s.code, "across": across, "country": s.country}
		is_true(map_data.is_map_of(s, map) and map_data.half_of(map) == s.half, "scenario and survey agree")
		var found: Array = checker.check({"map": map, "sides": {"west": {}, "east": {}}}, s)
		is_true(found.filter(func(f): return f.level == "error").is_empty(), "%d m: no mistake in it: %s" % [across, found])
	is_true(own_land.make(settings(4000), 5).country.towns.size() > own_land.make(settings(3), 5).country.towns.size(), "more land has more towns")


func test_land_around_a_map() -> void:
	for seed_ in 3:
		var before: Dictionary = own_land.make(settings(2), seed_)
		var map := {"code": before.code, "across": 3000, "country": before.country}
		var was := JSON.stringify(before.country)
		var now: Dictionary = own_land.around(before.country, map, before.half, map_data.half_of(map), seed_)
		is_true(JSON.stringify(before.country) == was, "the land from before isn't touched")
		for layer in ["towns", "roads", "woods", "plateaus", "starts"]:
			is_true(before.country[layer].keys().all(func(n): return same(now[layer][n], before.country[layer][n])), "all %s stay as they were" % layer)
		is_true(now.towns.size() > before.country.towns.size() and now.woods.size() > before.country.woods.size(), "there is more of it")
		is_true(now.towns.keys().filter(func(n): return not before.country.towns.has(n)).all(func(n): return maxf(absf(now.towns[n].at[0]), absf(now.towns[n].at[1])) > before.half), "all of it outside")
		is_true(now.rivers.values().all(func(r): return maxf(absf(r.points[0][0]), absf(r.points[0][1])) > map_data.half_of(map)), "rivers go on to the new edge")
		map.country = now
		var found: Array = checker.check({"map": map, "sides": {"west": {}, "east": {}}}, {})
		is_true(found.filter(func(f): return f.level == "error").is_empty(), "no mistake in it: %s" % [found])


# --- Copies of maps

func test_copies() -> void:
	var a := an_atlas()
	is_true(a.codes() == [] and a.of_code("W1-A") == {} and a.made_by() == {}, "nothing is there at first")
	var s := from_game("W1-A")
	is_true(a.keep({"code": "W1-A"}, s) and same(a.of_code("W1-A").country, s.country), "a copy comes back as it was")
	is_true(a.of_code("W1-A").houses.size() == s.houses.size(), "with its houses")
	var drawn := {"code": "W1-A", "country": {"towns": {"t": {"kind": "town", "at": [0, 0], "radius": 50}}}}
	is_true(a.keep(drawn, s) and a.codes() == ["W1-A"], "one with drawn land isn't a map to choose")
	is_true(not a.find(drawn).is_empty(), "but it is found again")
	drawn.country.towns.t.radius = 60
	is_true(a.find(drawn).is_empty(), "only as long as nothing else is drawn")
	a.sign("0.1.0", "v1")
	is_true(a.made_by() == {"box": "0.1.0", "game": "v1"}, "it says who made it")


func test_other_light() -> void:
	var a := an_atlas()
	var code := "W2-1C2T-R0H0W0-F-Y698T"
	is_true(a.keep({"code": code}, from_game(code)), "a map in daylight is kept")
	var dusk: String = map_data.in_light(code, true)
	is_true(dusk == "W2-1C2T-R0H0W0-FD-Y698T" and map_data.is_dusk(dusk) and not map_data.is_dusk(code) and map_data.in_light(dusk, false) == code, "dusk is one letter of the code")
	is_true(map_data.in_light("W1-0C3T-R1H1W1-FC-D", true) == "W1-0C3T-R1H1W1-FDC-D" and map_data.in_light("A2-1C4T-R1L2H2W1-FE-DB9", true) == "A2-1C4T-R1L2H2W1-FED-DB9", "with other letters around it, too")
	is_true(["", "W1-A", "A3U-I00001S-D", null, 5].all(func(x: Variant) -> bool: return map_data.in_light(x, true) == ""), "a code without a light to choose has none")
	is_true(a.of_code(dusk).code == dusk and same(a.of_code(dusk).country, a.of_code(code).country), "the copy counts for both")


func test_bad_codes() -> void:
	var a := an_atlas()
	for code in ["", "../x", "..", "a/b", "C:\\x", "\\\\server\\x", "W1 A", "w1", "about", "A".repeat(61), "W1\nA", null, 5, ["W1"]]:
		is_true(not a.keep({"code": code}, from_game("W1-A")) and a.of_code(code) == {}, "no file for the code %s" % [code])
	is_true(not DirAccess.dir_exists_absolute(at) or DirAccess.get_files_at(at).is_empty(), "nothing beside the folder")


func test_bad_copies() -> void:
	var a := an_atlas()
	var good := from_game("W1-A")
	for text in ["", "{", "[]", "null", "{\"rules\": 2}", "{\"rules\": 1}", "{\"rules\": 1, \"map\": []}", "{\"rules\": 1, \"map\": {}}", "{\"rules\": \"1\", \"map\": {}}"]:
		put("maps/W1-A.json", text)
		is_true(a.of_code("W1-A") == {}, "no map in %s" % text)
	for half in ["x", 0, -5, 1e9, null, []]:
		var s := good.duplicate(true)
		s.half = half
		put("maps/W1-A.json", JSON.stringify({"rules": 1, "map": s}))
		is_true(a.of_code("W1-A") == {}, "no map that is %s wide" % [half])
	# Whatever one entry holds, only this entry is left out.
	var junk := [null, 5, "x", [], {}, {"at": "x"}, {"at": [1]}, {"at": [1, "2"]}, {"at": [1e9, 0]}, {"points": [[0, 0]]}, {"points": 5}, {"outline": [[0, 0], 3]}, {"at": [0, 0], "size": "big"},
		{"at": [0, 0], "size": [1, 1], "kind": []}, {"at": [0, 0], "size": [1, 1], "floors": {}}, {"outline": [[0, 0], [9, 0], [9, 9]], "ramps": [5]}]
	for part in LAYERS + ["houses", "streets", "bridges", "grounds", "problems"]:
		var s := good.duplicate(true)
		if part in LAYERS:
			for i in junk.size():
				s.country[part]["junk_%d" % i] = junk[i]
		else:
			s[part] = s.get(part, []) + junk
		put("maps/W1-A.json", JSON.stringify({"rules": 1, "map": s}))
		var got: Dictionary = a.of_code("W1-A")
		is_true(not got.is_empty() and got.country.towns.size() >= good.country.towns.size(), "junk in %s leaves the rest" % part)
		var stand := a_stand_in(a)
		is_true(not stand.survey_of({"code": "W1-A", "country": {"towns": {}}}).is_empty() and stand.unseen_towns(got) is Dictionary, "and nothing trips over what is left of %s" % part)
		stand.free()
	for relief in [null, 5, [], "x", "ab!=", "A".repeat(40004)]:
		is_true(not atlas_script.sound(good.merged({"relief": relief})).has("relief"), "no heights in %s" % [str(relief).left(8)])
	is_true(atlas_script.sound(good.merged({"relief": "AAAA"})).relief == "AAAA", "sound heights stay")
	var many := good.duplicate(true)
	many.houses = range(13000).map(func(i): return {"at": [i % 500, 0], "size": [5, 5]})
	is_true(atlas_script.sound(many).houses.size() == 12000, "no more houses than a map can have")
	put("maps/W1-A.json", " ".repeat(6 * 1024 * 1024 + 1))
	is_true(a.of_code("W1-A") == {}, "a huge file isn't read")


func test_room() -> void:
	var a := an_atlas()
	for i in 205:
		put("maps/W1-%d.json" % i, "{}")
	a.keep({"code": "W1-NEW"}, from_game("W1-NEW"))
	is_true(a.codes().size() == 200 and "W1-NEW" in a.codes(), "old copies make room, the new one stays")


# --- Answers in the game's place

func a_stand_in(a: RefCounted) -> Node:
	var s = load("res://world_editor/stand_in.gd").new()
	s.atlas = a
	s.own_land = own_land
	s.map_data = map_data
	s.say = func(key: String, _values := {}) -> String: return key
	return s


func test_answers() -> void:
	var a := an_atlas()
	var s := a_stand_in(a)
	is_true(s.rows({})[0].choices.size() == 2 and s.rows({"land": "seen"}).size() > 3, "without copies there is nothing to choose from the game")
	is_true(s.rows({"land": "empty"}).size() == 4, "empty land has few settings")
	var made: Dictionary = s._roll({"settings": {}})
	is_true(made.m == "rolled" and made.survey.own, "new land with the usual settings")
	is_true(s._roll({"settings": {"land": "empty", "size": 3}}).survey.half > 1000, "empty land as large as asked for")
	var wide: Dictionary = s._roll({"settings": {"size": 3000}})
	is_true(wide.survey.across == 3000 and s.survey_of({"code": wide.code, "across": 3000, "country": wide.survey.country}).across == 3000, "or as wide as somebody types")
	is_true(s._roll({"settings": {"size": 90000}}).survey.across == 4000, "but no wider than Defilade can have")
	is_true(s._roll({"code": "w1-none"}).m == "problem", "a code that nobody here knows")
	is_true(not s.survey_of({"code": made.code, "country": made.survey.country}).is_empty(), "land that is all drawn needs no copy")
	is_true(s.survey_of({"code": "W1-A"}).is_empty() and s.survey_of({}).is_empty() and s.survey_of({"country": 5}).is_empty(), "otherwise it is unknown")
	is_true(s._why_unknown({"code": "W2-MADE-UP-5"}) == "land.first_try" and s._why_unknown({"code": "W1-A"}) == "land.unknown", "and it says why")
	var evening: Dictionary = s._roll({"settings": {"season": "A", "dusk": 1}, "like": made.survey})
	is_true(evening.code == "A" + made.code.substr(1).replace("-F-", "-FD-") and evening.survey.country == made.survey.country and evening.survey.own, "another season and light, but the same land")
	is_true(s._roll({"settings": {"season": "A"}, "like": {"own": true, "code": "nonsense"}}).survey.country != made.survey.country, "land without such a code is made anew")
	made = s._roll({"settings": {"land": "empty", "size": 3}})
	var astray: Dictionary = made.survey.country.duplicate(true)
	astray.roads.clear()                 # even empty land has one road by chance, which can happen to lie there
	astray.roads["astray"] = {"points": [[-300, 301], [-280, 330], [-250, 335]], "width": 6}
	var after := {"code": made.code, "country": astray}
	is_true(checker.check({"map": after, "sides": {"west": {}, "east": {}}}, s.survey_of(after)).any(func(f: Dictionary) -> bool: return "leads nowhere" in f.text and "astray" in str(f)), "a drawn road that leads nowhere is still told once its land is known")
	# What a maker can draw is in the survey, and what is damaged isn't, because the 3D view believes all of it.
	var drawn: Dictionary = made.survey.country.duplicate(true)
	drawn.lakes["pond"] = {"kind": "lake", "points": [[0, 0]], "width": 60, "banks": "reeds", "note": "Shallow"}
	drawn.hills["knoll"] = {"kind": "hill", "points": [[200, 0]], "width": 90, "height": 8, "part_of": "a"}
	var sound: Dictionary = s.survey_of({"code": made.code, "country": drawn}).country
	is_true(sound.lakes.has("pond") and sound.hills.has("knoll") and same(sound.roads, drawn.roads) and same(sound.rivers, drawn.rivers), "all that can be drawn is there")
	for part in LAYERS:
		for junk in [null, 5, "x", [], {}, {"points": "x", "outline": 3, "at": null}, {"points": [[null, 3]], "outline": [[1e30, "x"]], "at": [true, 1]}]:
			drawn[part]["junk"] = junk
			is_true(not s.survey_of({"code": made.code, "country": drawn}).country[part].has("junk"), "junk in %s isn't: %s" % [part, junk])
		drawn[part].erase("junk")
	var seen := from_game("W1-A")
	a.keep({"code": "W1-A"}, seen)
	is_true(not s.survey_of({"code": "W1-A", "country": {"lakes": {"junk": 5}}}).country.lakes.has("junk"), "nor on a map that the game has shown")
	var wider: Dictionary = s.survey_of({"code": "W1-A", "across": 2000})
	var smaller: Dictionary = s.survey_of({"code": "W1-A", "across": 800})
	is_true(["houses", "grounds", "bridges"].all(func(part): return smaller[part].all(func(e): return maxf(absf(e.at[0]), absf(e.at[1])) < smaller.half)), "or smaller, and then nothing of it lies outside")
	is_true(absf(wider.half - 1000.0) < 4.0 and wider.houses.size() == seen.houses.size() and wider.country.towns.size() == seen.country.towns.size(), "a map from the game can be made larger")
	is_true(s.rows({})[0].choices.size() == 3 and s.rows({"land": "seen"}).size() == 2, "a copy can be chosen")
	is_true(s._roll({"code": "w1-a"}).code == "W1-A" and s._roll({"settings": {"land": "seen", "map": "W1-A"}}).code == "W1-A", "by its code and from the list")
	is_true(s.unseen_towns(s.survey_of({"code": "W1-A"})).is_empty(), "its houses are known")
	var towns: Dictionary = seen.country.towns.duplicate(true)
	towns[towns.keys()[0]].at[0] += 40
	var moved: Dictionary = s.survey_of({"code": "W1-A", "country": {"towns": towns}})
	is_true(moved.houses.size() < seen.houses.size() and s.unseen_towns(moved).size() >= 1, "a town that was moved has unknown houses")
	is_true(not moved.problems.is_empty(), "and what the game does around it is said to be open")
	s.free()


# --- The game's folder

func env(values: Dictionary) -> Callable:
	return func(n: String) -> String: return values.get(n, "")


func test_finding_the_game() -> void:
	var inside := "Godot/app_userdata/Defilade"
	var proton := "steamapps/compatdata/5246700/pfx/drive_c/users/steamuser/AppData/Roaming/" + inside
	for one in [["Windows", "win/" + inside, {"APPDATA": at.path_join("win").replace("/", "\\") if OS.get_name() == "Windows" else at.path_join("win")}],
			["macOS", "mac/Library/Application Support/" + inside, {"HOME": at.path_join("mac")}],
			["Linux", "lin/.local/share/Steam/" + proton, {"HOME": at.path_join("lin")}],
			["Linux", "flat/.var/app/com.valvesoftware.Steam/.local/share/Steam/" + proton, {"HOME": at.path_join("flat")}]]:
		var h = home_script.new()
		h.look(at.path_join("own"), one[0], env(one[2]))
		is_true(h.game == "" and h.folder == at.path_join("own/scenario_box"), "without the game our own folder is used on " + one[0])
		DirAccess.make_dir_recursive_absolute(at.path_join(one[1]))
		h.look(at.path_join("own"), one[0], env(one[2]))
		is_true(h.folder == at.path_join(one[1]).path_join("scenario_box"), "the game's folder is found: " + one[1])
		is_true(not DirAccess.dir_exists_absolute(h.folder), "and nothing is made there by looking")
	put("disk/.local/share/Steam/steamapps/libraryfolders.vdf", "\"libraryfolders\" { \"0\" { \"path\"  \"%s\" } }" % at.path_join("second"))
	DirAccess.make_dir_recursive_absolute(at.path_join("second").path_join(proton))
	var h = home_script.new()
	h.look(at.path_join("own"), "Linux", env({"HOME": at.path_join("disk")}))
	is_true(h.game == at.path_join("second").path_join(proton), "Steam's other disks are looked at, too")
	h.look(at.path_join("own"), "Linux", env({}))
	is_true(h.game == "", "no home, no game")


# Our mod manager says which folder it means, and the program has to save where the manager looks.
func test_started_by_the_manager() -> void:
	var inside: String = home_script.INSIDE
	for n in ["first", "other = disk"]:
		DirAccess.make_dir_recursive_absolute(at.path_join(n).path_join(inside))
	var first := env({"APPDATA": at.path_join("first")})
	var other := at.path_join("other = disk").path_join(inside)
	var h = home_script.new()
	h.look(at.path_join("own"), "Windows", first, other.replace("/", "\\"))
	is_true(h.game == other, "the manager's folder comes first")
	for wrong in ["", at.path_join("own"), at.path_join("gone").path_join(inside), at.path_join("own/../../x")]:
		h.look(at.path_join("own"), "Windows", first, wrong)
		is_true(h.game == at.path_join("first").path_join(inside), "and any other folder is left alone: " + wrong)
	h.look(at.path_join("own"), "Windows", first, other)
	var mine := other.path_join("scenario_box/mine")
	for t in [[mine.path_join("night"), "Windows", "night"], [mine.to_upper().replace("/", "\\") + "\\night\\", "Windows", "night"], [mine.to_upper().path_join("night"), "Linux", ""],
			[mine, "Windows", ""], [mine.path_join("../added/night"), "Windows", ""], [mine.path_join("a/b"), "Windows", ""], ["C:/Defilade/mods/night", "Windows", ""]]:
		is_true(h.own_pack(t[0], t[1]) == (mine.path_join(t[2]) if t[2] != "" else ""), "one's own or a stranger's: %s" % [t])


func test_bringing_missions() -> void:
	put("own/scenario_box/mine/one/pack.json", "{}")
	put("own/scenario_box/mine/one/scenarios/a.json", "{}")
	put("own/scenario_box/mine/one/main.gd", "x")
	put("own/scenario_box/mine/two/pack.json", "{\"from\": \"here\"}")
	put("own/scenario_box/mine/three/notes.txt", "")
	put("mac/Library/Application Support/Godot/app_userdata/Defilade/scenario_box/mine/two/pack.json", "{\"from\": \"game\"}")
	var h = home_script.new()
	var own := at.path_join("own")
	h.look(own, "macOS", env({"HOME": at.path_join("mac")}))
	is_true(h.left_behind(own) == ["one"], "only what is a mission and isn't there yet")
	is_true(h.bring(own, ["one"]).is_empty() and h.left_behind(own).is_empty(), "it is copied")
	is_true(FileAccess.file_exists(h.folder.path_join("mine/one/scenarios/a.json")) and not FileAccess.file_exists(h.folder.path_join("mine/one/main.gd")), "with its data and nothing else")
	is_true(h.bring(own, ["two"]) == ["two"] and FileAccess.get_file_as_string(h.folder.path_join("mine/two/pack.json")).contains("game"), "and never over one that is there")
