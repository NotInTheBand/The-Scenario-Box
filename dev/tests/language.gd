extends SceneTree
# Tests languages: godot --headless --no-header --path . --script dev/tests/language.gd [-- part of a test's name]
# None of this needs the game.

const HOME := "res://scenario_box/"

var here := OS.get_cache_dir().path_join("scenario_box_language_%d" % OS.get_process_id())
var english: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/en.json"))
var words: Dictionary = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
var ran := 0
var bad := 0


func _init() -> void:
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			var before := bad
			remove(here)
			DirAccess.make_dir_recursive_absolute(here)
			call(m.name)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	remove(here)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func same(a, b, what: String) -> void:
	check(a == b, "%s: %s, and should be %s" % [what, str(a), str(b)])


func put(path: String, what) -> void:
	DirAccess.make_dir_recursive_absolute(here.path_join(path).get_base_dir())
	FileAccess.open(here.path_join(path), FileAccess.WRITE).store_string(what if what is String else JSON.stringify(what))


func remove(folder: String) -> void:
	if DirAccess.dir_exists_absolute(folder):
		for f in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(f))
		for d in DirAccess.get_directories_at(folder): remove(folder.path_join(d))
		DirAccess.remove_absolute(folder)


func copy(from: String, to: String) -> void:
	for f in DirAccess.get_files_at(from): put(to.path_join(f), FileAccess.get_file_as_string(from.path_join(f)))
	for d in DirAccess.get_directories_at(from): copy(from.path_join(d), to.path_join(d))


func made():
	var out = load(HOME + "format/language.gd").new()
	out.own = here.path_join("own")
	out.setup(english, here.path_join("text"))
	return out


func reader_of(folder: String, language := "", translations = null) -> Array:
	var reader = load(HOME + "format/reader.gd").new()
	reader.words_list = words
	reader.open(here.path_join(folder))
	if language != "":
		var library = load(HOME + "format/library.gd").new()
		library.language = language
		library.translations = translations
		library._speak(reader)
	var checker = load(HOME + "format/checker.gd").new()
	checker.setup(reader, func(path): return load(HOME + path))
	checker.check()
	return [reader, checker]


# --- Our own words

func test_a_translation() -> void:
	var l = made()
	same(l.all(), {"en": "English"}, "at first there is only one")
	put("text/de.json", {"language.name": "Deutsch", "page.play": "Spielen", "page.back": "", "page.played": "Oft gespielt", "no.such": "x", "page.title": 5, "why.leave_first": "Verlass erst die Lobby.",
		"why.needs_mod": "Es fehlt: {mod}"})
	put("own/box/de.json", {"page.play": "Los"})
	put("own/box/pt_br.json", {"language.name": "Português"})
	put("own/box/notes.txt", "x")
	put("own/box/FR.json", {})            # not DE.json: on Windows that is de.json
	same(l.all(), {"en": "English", "de": "Deutsch", "pt_br": "Português"}, "all that there are")
	var held: Dictionary = l.words
	l.use("de")
	same(held["page.play"], "Los", "the player's own goes first, also in windows that are open")
	same([held["page.back"], held["page.played"], held["page.title"], held.has("no.such"), held.size()], [english["page.back"], english["page.played"], english["page.title"], false, english.size()], "what is empty, lacks a blank or isn't a text is English")
	same(l.again("Leave the lobby or match first."), "Verlass erst die Lobby.", "a sentence of another part")
	same(l.again("It needs the mod \"Winter (2) {x}\", which isn't there or is off."), "Es fehlt: Winter (2) {x}", "with something filled in")
	same([l.again("Something else."), l.again(null)], ["Something else.", ""], "others stay")
	same([l.pick("auto", "de_AT"), l.pick("auto", "pt_BR"), l.pick("auto", "pt_PT"), l.pick("auto", "ja"), l.pick("en", "de"), l.pick("xx", "de")], ["de", "pt_br", "en", "en", "en", "de"], "which one is taken")
	l.use("en")
	same(held["page.play"], english["page.play"], "and back")
	same(l.again("Leave the lobby or match first."), "Leave the lobby or match first.", "also there")


func test_damaged_translations() -> void:
	var l = made()
	for what in ["", "{", "[1]", "null", "x".repeat(2000000), "{\"page.play\": {\"a\": 1}, \"page.back\": \"%s\"}" % "x".repeat(5000)]:
		put("text/de.json", what)
		l.use("de")
		same(l.words, english, "a file such as %s changes nothing" % what.left(20))
		check(l.all().has("de"), "but it is there")
	for id in ["", "..", "../x", "a/b", "a\\b", ".hidden"]:
		same(l.for_pack(id, "de"), {}, "no way out of the folder with %s" % id)
	same(l.for_pack("x", "../de"), {}, "nor with the language")


## The sentences that other parts write in English have to stand in en.json letter by letter, or they stay English.
func test_sentences_are_still_the_same() -> void:
	var code := ""
	for path in ["main.gd", "format/library.gd", "story/engine.gd"]:
		code += FileAccess.get_file_as_string(HOME + path)
	for folder in ["game", "online"]:
		for f in DirAccess.get_files_at(HOME + folder):
			if f.ends_with(".gd"):
				code += FileAccess.get_file_as_string(HOME + folder + "/" + f)
	var plain := RegEx.create_from_string("%[sd]").sub(code.replace("\\\"", "\""), "{}", true)
	for key in english:
		if key.begins_with("why.") and not key in ["why.gone_notice", "why.gone_people", "why.gone_supplies", "why.gone_buildings", "why.gone_moving"]:          # put together from two parts
			var text := RegEx.create_from_string("\\{[a-z_]+\\}").sub(english[key], "{}", true)
			check(plain.contains("\"%s\"" % text), "%s isn't said anywhere: %s" % [key, english[key]])
	for x in [["why.gone_notice", "notices what soldiers see"], ["why.gone_people", "has people with a name and a skill of their own"], ["why.gone_supplies", "asks about ammunition or helps up the wounded"], ["why.gone_buildings", "brings buildings down or asks about them"], ["why.gone_moving", "sets groups down somewhere else"]]:
		check(plain.contains(x[1]) and english[x[0]].contains(x[1]), x[0])
	for layer in words.map.layers:
		same(english.get("map.kind." + layer), words.map.layers[layer].one, "the layer " + layer)
		for kind in words.map.layers[layer].get("kinds", {}):
			same(english.get("map.kind." + kind), words.map.layers[layer].kinds[kind].one, "the kind " + kind)
			var own = words.map.layers[layer].kinds[kind].get("fields", {})
			for f in own:
				same(english.get("map.what.%s.%s" % [kind, f]), own[f].get("text"), "the field %s of %s" % [f, kind])
		for f in words.map.layers[layer].get("fields", {}):
			same(english.get("map.what.%s.%s" % [layer, f]), words.map.layers[layer].fields[f].get("text"), "the field %s of %s" % [f, layer])
	for f in words.map.fields:
		same(english.get("map.what." + f), words.map.fields[f].text, "the field " + f)
		for one in words.map.fields[f].get("choices", {}):
			same(english.get("map.what.%s.%s" % [f, one]), words.map.fields[f].choices[one], "the choice " + one)
	for n in words.units:
		same(english.get("unit." + n), words.units[n].says, "the unit " + n)
	for n in words.orders:
		same(english.get("eye.order." + n), words.orders[n].menu, "the order " + n)


## The translations that come with the mod. A text that they don't have yet is no mistake: players read it in English.
func test_ours() -> void:
	var l = made()
	var listed: Dictionary = l.of_list(words.duplicate(true))
	for file in DirAccess.get_files_at(HOME + "text"):
		if file == "en.json":
			continue
		var theirs: Dictionary = l.read(HOME + "text/" + file)
		check(not l.is_code(file.get_basename() + "\n"), "a line break is no part of a code")
		check(l.is_code(file.get_basename()) and str(theirs.get("language.name", "")).length() in range(1, 31), "%s says which language it is" % file)
		for key in theirs:
			if key.begins_with("words.") and key != "words.alone":
				check(listed.has(key) and l.same_fields(listed.get(key, ""), theirs[key]), "%s, %s: gone from the word list, or with other blanks: %s" % [file, key, theirs[key]])
			if english.has(key):
				check(theirs[key] != "" and l.same_blanks(english[key], theirs[key]), "%s, %s has other blanks than the English: %s" % [file, key, theirs[key]])


## The word list in another language says the same things, and only what is read is different.
func test_the_word_list() -> void:
	var tell = load(HOME + "story/tell.gd").new()
	for what in tell.FIXED:
		if what != "alone":
			same(english.get("map.tell." + what), tell.FIXED[what], "the words for " + what)
	var headings := {}
	for part in ["conditions", "steps"]:
		for word in words[part]:
			headings[words[part][word].under] = true
	for under in headings:
		same(english.get("map.heading." + under.to_lower().replace(" ", "_")), under, "the heading " + under)
	var l = made()
	check(is_same(l.over(words), words), "in English it is the very same list")
	var before := JSON.stringify(words)
	put("text/de.json", {"unit.tank": "Panzer", "map.tell.and": " und ", "words.alone": "wenn ", "words.conditions.gone.menu": "Weg", "words.conditions.gone.sentence": "{gone} weg ist",
		"words.conditions.dead.sentence": "{wrong} tot ist", "words.conditions.after.sentence": "seit {since|Beginn {after} vergangen", "words.conditions.men.sentence.2": "{men} höchstens {at_most} Mann hat",
		"words.steps.send.shown.anew.true": "noch einmal", "words.skills.green": "Neu", "words.steps.wait.takes": "group", "words.nothing.at.all": "x"})
	l.use("de")
	var ours: Dictionary = l.over(words)
	same(JSON.stringify(words), before, "the list itself stays as it is")
	same([ours.units.tank.says, ours.conditions.gone.menu, ours.steps.send.shown.anew["true"], ours.skills.green, ours.steps.wait.takes], ["Panzer", "Weg", "noch einmal", "Neu", words.steps.wait.takes], "what is read, and nothing else")
	same([ours.conditions.dead.sentence, ours.conditions.after.sentence], [words.conditions.dead.sentence, words.conditions.after.sentence], "a sentence with other blanks or broken brackets stays in English")
	tell.setup(ours)
	same(tell.plain(tell.condition({"all": [{"gone": "guards"}, {"men": "west", "at_most": 3}]}, "when")), "guards weg ist und west höchstens 3 Mann hat", "a sentence")
	same(tell.alone("x"), "wenn x", "a condition by itself")
	tell.setup(words)
	same(tell.alone("x"), "x", "which English doesn't need")


# --- Scenarios

## The later of two lines with the same key wins without a word, and the first sentence is never shown.
func test_no_key_twice() -> void:
	for file in ["en", "de"]:
		var seen := {}
		for line in FileAccess.get_file_as_string(HOME + "text/%s.json" % file).split("\n"):
			var key: String = line.get_slice("\"", 1) if line.begins_with("  \"") else ""
			check(key == "" or not seen.has(key), "%s.json has %s twice" % [file, key])
			seen[key] = true


## A text that a script asks for by its whole name is there. The part in front of it is put on by the script's own `say`, so any will do.
func test_nothing_is_missing() -> void:
	var ends := {}
	for key: String in english:
		var at := 0
		while at >= 0:
			ends[key.substr(at)] = true
			at = key.find(".", at) + 1 if key.find(".", at) >= 0 else -1
	var asks := RegEx.create_from_string("\\b_?say\\(\"([a-z0-9_]+(?:\\.[a-z0-9_]+)+)\"\\s*[,)]")
	var folders := [HOME]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		folders.append_array(Array(DirAccess.get_directories_at(folder)).map(func(n: String) -> String: return folder.path_join(n)))
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				for m in asks.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
					check(ends.has(m.get_string(1)), "%s asks for \"%s\", which en.json hasn't got" % [file, m.get_string(1)])
	# What stands under "words." belongs to the word list, not to en.json, and another test looks at it.
	for key in JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/de.json")):
		check(key == "language" or key.begins_with("words.") or english.has(key), "de.json has %s, which en.json hasn't got any more" % key)


func test_a_pack_in_two_languages() -> void:
	copy("res://dev/tests/night_bridge", "night")
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(here.path_join("night/pack.json")))
	var main: String = reader_of("night")[0].main_language()
	var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(here.path_join("night/text/%s.json" % main)))
	var key: String = texts.keys()[0]
	var other: String = texts.keys()[1]
	pack.languages = [main, "fr"]
	put("night/pack.json", pack)
	put("night/text/fr.json", {key: "Le premier", other: ""})
	var o := reader_of("night", "fr_ca")
	same([o[0].language, o[0].words("@" + key), o[0].words("@" + other)], ["fr", "Le premier", texts[other]], "what isn't translated is in the maker's language")
	same(o[1].errors(), 0, "and a translation that isn't finished keeps nobody from playing")
	check(o[0].found.any(func(f): return f.level == "warning" and f.text.contains("fr.json")), "but it is mentioned")
	put("own/night/fr.json", {other: "Le deuxième", "text:In the scenario itself": "Dans le scénario"})
	o = reader_of("night", "fr", made())
	same([o[0].words("@" + key), o[0].words("@" + other), o[0].words("In the scenario itself")], ["Le premier", "Le deuxième", "Dans le scénario"], "the player's own translation")
	put("own/night/it.json", {key: "Il primo"})
	same(reader_of("night", "it", made())[0].words("@" + key), "Il primo", "also into a language that the pack doesn't have")
	same(o[0].line_seconds({"say": "x"}), 1.56, "a short line")
	o[0].extra = {"text:x": "x".repeat(100)}
	same(o[0].line_seconds({"say": "x"}), 7.5, "a line stays as long as its longest translation needs")


func test_a_file_for_translators() -> void:
	copy("res://dev/tests/night_bridge", "night")
	var box = load(HOME + "box.gd")
	var run := func(args: Array) -> int:
		var out := []
		return OS.execute(OS.get_executable_path(), ["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"), "--script", "scenario_box/box.gd", "--", "translate"] + args, out)
	check(box != null, "the commands")
	var folder := here.path_join("night")
	same(run.call([folder, "sv"]), 0, "it is made")
	var file := folder.path_join("text/sv.json")
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	check(sheet.size() > 10 and sheet.values().all(func(t): return t == ""), "with every text, all empty")
	var key: String = sheet.keys()[2]
	sheet[key] = "Tredje"
	sheet["gone.key"] = "Gammal"
	sheet.erase(sheet.keys()[3])
	put("night/text/sv.json", sheet)
	same(run.call([folder, "sv"]), 0, "again")
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	same([after[key], after["gone.key"], after.size()], ["Tredje", "Gammal", sheet.size() + 1], "what was there stays, and what was missing comes back")
	put("night/text/sv.json", "{ broken")
	same(run.call([folder, "sv"]), 2, "a file with a mistake")
	same(FileAccess.get_file_as_string(file), "{ broken", "isn't touched")
	same([run.call([folder, "../x"]), run.call([folder])], [2, 2], "only for a language")
	same(run.call([ProjectSettings.globalize_path(HOME), "sv", here.path_join("box.json")]), 0, "for the Box itself, into another place")
	same(JSON.parse_string(FileAccess.get_file_as_string(here.path_join("box.json"))).size(), english.size() + made().of_list(words.duplicate(true)).size(), "all of it, with the word list")
