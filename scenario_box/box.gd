extends SceneTree
# Checks and tries scenarios without the game. It needs the free Godot 4.7 program and nothing else:
#   godot --headless --no-header --script scenario_box/box.gd -- check <pack folder> [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- dry <pack folder> [name of a dry run] [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- through <pack folder> [scenario] [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- map <pack folder> [scenario] [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- lines <pack folder> [scenario] [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- script <pack folder> [scenario [event]]
#   godot --headless --no-header --script scenario_box/box.gd -- read <pack folder> <scenario> <text file> [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- rename <pack folder> <scenario> <part.name> <new name>
#   godot --headless --no-header --script scenario_box/box.gd -- pack <pack folder> <folder for the .zip>
#   godot --headless --no-header --script scenario_box/box.gd -- translate <pack folder> <language> [file to write]
#   godot --headless --no-header --script scenario_box/box.gd -- wav <pack folder> <folder for the .wav files>
#   godot --headless --no-header --script scenario_box/box.gd -- even <pack folder> [--again]
# "through" plays each scenario to its end by itself, the straight way from goal to goal, and names what never ran.
# "rename" changes files: the scenario and the dry runs that name this one. "translate" makes text/<language>.json or
# brings it up to date, and keeps what is translated already. It works for the folder of The Scenario Box itself, too.
# "lines" lists everything that can be recorded, with the name its file needs and whether its clip is there and still fits.
# "pack" writes a .zip and the text for its page. "wav" writes every .qoa of the pack as a .wav, for a program that works on
# sounds. "even" cuts and evens out every sound that has a "kind", and writes that under "clips" in pack.json. The sounds
# themselves stay as they are, and so does what stands there already, unless you add --again. Nothing else writes.
# Exit code: 0 all is well, 1 mistakes were found or a dry run went differently, 2 it couldn't start.
# The game never runs this file.


var _roads: RefCounted       # by_road.gd while a dry run asks it

func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


func _run(args: PackedStringArray) -> int:
	var as_json := args.has("--json")
	var plain := Array(args).filter(func(a): return not a.begins_with("--"))
	if plain.size() < 2 or not plain[0] in ["check", "dry", "through", "map", "lines", "script", "read", "rename", "pack", "translate", "wav", "even"]:
		printerr("Use it like this:\n  check <pack folder> [--json]\n  dry <pack folder> [name] [--json]\n  through <pack folder> [scenario] [--json]\n  map <pack folder> [scenario] [--json]\n  lines <pack folder> [scenario] [--json]\n"
			+ "  script <pack folder> [scenario [event]]\n  read <pack folder> <scenario> <text file> [--json]\n  rename <pack folder> <scenario> <part.name> <new name>\n"
			+ "  pack <pack folder> <folder for the .zip>\n  translate <pack folder> <language> [file]\n  wav <pack folder> <folder for the .wav files>\n  even <pack folder> [--again]")
		return 2
	var home: String = get_script().resource_path.get_base_dir()
	if plain[0] == "translate" and not FileAccess.file_exists(plain[1].path_join("pack.json")) and FileAccess.file_exists(plain[1].path_join("text/en.json")):
		var ours: Dictionary = load(home + "/format/language.gd").read(plain[1].path_join("text/en.json"))
		var list = JSON.parse_string(FileAccess.get_file_as_string(plain[1].path_join("format/words.json")))
		if list is Dictionary:
			ours.merge(load(home + "/format/language.gd").new().of_list(list))
		return _translate(home, plain[1], ours, "en", plain.slice(2))
	var reader = load(home + "/format/reader.gd").new()
	reader.words_list = reader.read_words(home + "/format/words.json")
	var about = JSON.parse_string(FileAccess.get_file_as_string(home + "/mod.json"))
	reader.words_list["box_version"] = str(about.get("version", "")) if about is Dictionary else ""
	reader.with_pieces = true
	var checker = load(home + "/format/checker.gd").new()
	var good: bool = reader.open(plain[1])
	if good:
		checker.setup(reader, func(path): return load(home + "/" + path))
		checker.check()
	else:
		checker.r = reader
	if good:
		for path in reader.files:
			if path.get_base_dir() == "dry" and path.get_extension() == "json":
				var plan = reader._read(path)
				for text in load(home + "/story/dry_run.gd").mistakes(plan, reader.scenarios, reader.pack.get("people", {})) if plan != null else []:
					reader.say("error", path, "", text)
	if not good and not plain[0] in ["check", "dry", "through"]:
		printerr(checker.as_text().strip_edges())
	if plain[0] == "map":
		return _map(home, reader, plain[2] if plain.size() > 2 else "", as_json) if good else 1
	if plain[0] == "lines":
		return _lines(home, reader, plain[2] if plain.size() > 2 else "", as_json) if good else 1
	if plain[0] in ["script", "read"]:
		return _script(home, reader, plain.slice(2), plain[0] == "read", as_json) if good else 1
	if plain[0] == "translate":
		return _translate(home, reader.folder, checker.texts_to_translate(), reader.main_language(), plain.slice(2)) if good else 1
	if plain[0] == "rename":
		return _rename(home, reader, plain.slice(2)) if good else 1
	if plain[0] == "pack":
		return _pack(home, reader, checker, plain[2] if plain.size() > 2 else "") if good else 1
	if plain[0] == "wav":
		return _wav(home, reader, plain[2] if plain.size() > 2 else "") if good else 1
	if plain[0] == "even":
		return _even(home, reader, args.has("--again")) if good else 1
	if plain[0] == "check":
		print(JSON.stringify({"errors": checker.errors(), "found": reader.found}, "  ") if as_json else checker.as_text().strip_edges())
		return 1 if checker.errors() > 0 else 0
	if reader.found.any(func(f): return f.level == "error" and not f.file.begins_with("dry/")):
		if as_json:
			print(JSON.stringify({"errors": checker.errors(), "found": reader.found}, "  "))
		else:
			print(checker.as_text() + "Mend the errors first, then try it.")
		return 1
	if plain[0] == "through":
		return _through(home, reader, plain[2] if plain.size() > 2 else "", as_json)
	return _dry(home, reader, plain[2] if plain.size() > 2 else "", as_json)


# Each scenario to its end, by itself. A mistake is one that comes to no good end this way.
func _through(home: String, reader, only: String, as_json: bool) -> int:
	if only != "" and not reader.scenarios.has(only):
		printerr("There is no scenario called \"%s\" in this pack." % only)
		return 2
	var all := {}
	var bad := 0
	for n in reader.scenarios:
		if only != "" and n != only:
			continue
		var plan := {"scenario": n, "then": [], "answers": {}}
		var dry = _dry_run(home)
		load(home + "/story/play_through.gd").answer_all(reader.scenarios[n], plan)
		dry.begin(load(home + "/story/engine.gd").new(), reader.for_play(n, "", dry.before(plan)), plan, reader.words_list, reader.words)
		var by_itself = load(home + "/story/play_through.gd").new()
		by_itself.setup(dry)
		while dry.is_running():
			dry.step()
			by_itself.go_on(plan)
		var review = load(home + "/story/review.gd")
		var quiet: Array = review.silences(dry.seen, plan, dry.t)
		var report: Dictionary = dry.finish()
		report["plan"] = plan
		report["silences"] = quiet
		report["left_open"] = review.left_open(dry.s, report)
		var idle = _dry_run(home)
		report["idle"] = review.idle_result(dry.s, idle.play(load(home + "/story/engine.gd").new(), reader.for_play(n, "", idle.before(plan)), review.idle(plan), reader.words_list, reader.words), idle.seen)
		all[n] = report
		bad += int(report.result != "won")
		if as_json:
			continue
		if only != "":
			for line in report.told:
				print("%3d:%04.1f  %s" % [int(line.t) / 60, fmod(line.t, 60), line.text])
		print("%-6s%s: %s after %d:%02d" % ["OK" if report.result == "won" else "STUCK", n, report.ending if report.ended else "no end", int(report.seconds) / 60, int(report.seconds) % 60])
		for goal in report.goals:
			if report.goals[goal] != "done" and report.result != "won":
				print("      goal %s: %s" % [goal, report.goals[goal]])
		if not report.never_ran.is_empty():
			print("      never ran: " + ", ".join(report.never_ran))
		for q in quiet:
			print("      nothing is said or shown from %d:%02d to %d:%02d" % [int(q.from) / 60, int(q.from) % 60, int(q.to) / 60, int(q.to) % 60])
		if not report.left_open.is_empty():
			print("      still open at the end: " + ", ".join(report.left_open))
		print("      if the players do nothing: " + {"lost": "it's lost", "goes_on": "nothing ends it", "holds": "it's won, but nobody fights here: the attack has to be strong enough", "won": "it's WON. That is hardly meant"}[report.idle])
	if as_json:
		print(JSON.stringify(all, "  "))
	return 1 if bad > 0 else 0


# Around water and cliffs, as far as they are drawn in the scenario.
func _way_on(home: String, map: Variant, words_list: Dictionary) -> Callable:
	var data = load(home + "/format/map_data.gd").new()
	data.setup(words_list)
	data.fords = load(home + "/format/fords.gd")
	_roads = load(home + "/edit/by_road.gd").new()
	_roads.map_data = data
	_roads.read(map if map is Dictionary else {})
	return _roads.around


# What is on the map of each scenario, in words, for those who can't look at it: AI assistants, for example.
func _map(home: String, reader, only: String, as_json: bool) -> int:
	if only != "" and not reader.scenarios.has(only):
		printerr("There is no scenario called \"%s\" in this pack." % only)
		return 2
	var data = load(home + "/format/map_data.gd").new()
	data.setup(reader.words_list)
	var all := {}
	var bad := 0
	for n in reader.scenarios:
		if only != "" and n != only:
			continue
		var s: Dictionary = reader.scenarios[n]
		var found: Array = reader.found.filter(func(f): return f.file == "scenarios/%s.json" % n and (f.where.begins_with("map") or f.where.begins_with("places")))
		var map: Dictionary = s.map if s.get("map") is Dictionary else {}
		all[n] = {"code": str(map.get("code", "")), "half": data.half_of(map), "things": data.told(s), "found": found}
		bad += int(found.any(func(f): return f.level == "error"))
		if as_json:
			continue
		print("%s: map %s%s" % [n, all[n].code, ", from %d to %d in both directions" % [-all[n].half, all[n].half] if all[n].half > 0 else ""])
		for t in all[n].things:
			print("  " + t.text)
		for f in found:
			print("  %s: %s: %s" % [f.level, f.where, f.text])
	if as_json:
		print(JSON.stringify(all, "  "))
	return 1 if bad > 0 else 0


# The triggers of a scenario as a script, or what a script would become. Neither changes a file.
# What somebody can record, as a table for a sheet or a voice program.
func _lines(home: String, reader, only: String, as_json: bool) -> int:
	var script = load(home + "/edit/lines.gd")
	var reads = script.new()
	var all := {}
	var rows := []
	for n in reader.scenarios:
		if not only in ["", n]:
			continue
		var s: Dictionary = reader.scenarios[n]
		var said: Dictionary = script.noted(s).said
		var people: Dictionary = reader.pack.get("people", {}).duplicate() if reader.pack.get("people") is Dictionary else {}
		people.merge(s.get("people", {}) if s.get("people") is Dictionary else {}, true)
		reads.setup(reader.words, load(home + "/screens/editor/files.gd").media_name, func(line): return reader.talking_of(line, people.get(line.get("who")), s))
		all[n] = reads.lines(s).map(func(l):
			var name = people[l.who].get("name", l.who) if l.who is String and people.get(l.who) is Dictionary else l.who
			return {"file": script.file_of(l), "who": reader.words(name) if name is String else "", "by": l.by if l.by is String else "", "text": l.text,
				"state": script.state(l, said), "voice": l.voice if l.voice is String else ""})
		rows.append_array(all[n].map(func(l): return [n, l.file, l.who, l.by, l.state, l.text]))
	if all.is_empty():
		printerr("There is no scenario called \"%s\" in this pack." % only)
		return 2
	print(JSON.stringify(all, "  ") if as_json else script.table(["Mission", "File", "Who", "How", "Clip", "Text"], rows))
	return 0


func _script(home: String, reader, args: Array, reads: bool, as_json: bool) -> int:
	var known: Dictionary = reader.scenarios
	if not args.is_empty() and not known.has(args[0]):
		printerr("There is no scenario called \"%s\" in this pack." % args[0])
		return 2
	if reads and (args.size() < 2 or not FileAccess.file_exists(args[1])):
		printerr("Name the scenario and the file with the script.")
		return 2
	for n in known if args.is_empty() else [args[0]]:
		var s: Dictionary = known[n]
		var script = load(home + "/format/script.gd").new()
		script.setup(reader.words_list)
		script.know(s, reader.remembered(n))
		if reads:
			var got: Dictionary = script.read(FileAccess.get_file_as_string(args[1]))
			if as_json or got.found.is_empty():
				print(JSON.stringify(got, "  ", false))
			else:
				for f in got.found:
					print("line %d: %s %s" % [f.line, f.text, f.fix])
			return 0 if got.found.is_empty() else 1
		if args.size() > 1 and (not s.get("events") is Dictionary or not s.events.has(args[1])):
			printerr("There is no event called \"%s\" in this scenario." % args[1])
			return 2
		if args.is_empty():
			print("-- %s\n" % n)
		if s.get("own_steps") is Dictionary:
			s = s.merged({"own_steps": script.with_blanks(s.own_steps)}, true)
		print(script.write({"events": {args[1]: s.events[args[1]]}} if args.size() > 1 else s))
	return 0


# Gives something another name everywhere it is named: in the scenario and in its dry runs.
func _rename(home: String, reader, args: Array) -> int:
	if args.size() != 3:
		printerr("Name the scenario, what gets another name and the new name: rename my_pack my_mission groups.guard watch")
		return 2
	var n: String = args[0]
	var old: String = args[1]
	if not reader.scenarios.has(n):
		printerr("There is no scenario called \"%s\" in this pack." % n)
		return 2
	var data = load(home + "/format/map_data.gd").new()
	data.setup(reader.words_list)
	var edits = load(home + "/edit/edits.gd").new()
	edits.setup(data, reader.scenarios[n].duplicate(true))
	edits.mentions = load(home + "/edit/mentions.gd").new()
	edits.mentions.setup(reader.words_list, data)
	var way: Array = data.split(old)
	var lists = edits.scenario.get("lists")
	if old.begins_with("lists.") and lists is Dictionary and lists.has(old.trim_prefix("lists.")):
		way = ["lists", old.trim_prefix("lists.")]
	elif way.is_empty() or edits.entry(old) == null:
		var shared = reader.pack.get(old.get_slice(".", 0))
		if shared is Dictionary and shared.has(old.get_slice(".", 1)):
			printerr("\"%s\" is in pack.json and belongs to every scenario of the pack. This command changes only one scenario." % old)
		else:
			printerr("There is no \"%s\" in this scenario. Write the part and the name, such as groups.guard or events.alarm." % old)
		return 2
	if way[0] == "endings" and reader.campaigns.values().any(func(c): return reader._uses(c, n)):
		printerr("A campaign may go on from this ending, and this command doesn't change campaigns.")
		return 2
	var how_often: int = edits.used_by(old).size()
	var to: String = edits.rename(old, args[2])
	if to == "":
		printerr(edits.why)
		return 2
	var changed := {"scenarios/%s.json" % n: edits.scenario}
	for path in reader.files:
		if path.get_base_dir() == "dry" and path.get_extension() == "json":
			var plan = reader._read(path)
			if plan is Dictionary and plan.get("scenario") == n:
				var after: Dictionary = edits.mentions.renamed_in_dry_run(plan, way[0], way[1], args[2])
				if JSON.stringify(after, "", false) != JSON.stringify(plan, "", false):
					changed[path] = after
	var writer = load(home + "/format/writer.gd").new()
	for path in changed:
		if not writer.save(reader.folder.path_join(path), changed[path]):
			printerr(writer.why)
			return 2
	print("%s is %s now. Mentions changed in the scenario: %d. Files changed: %s." % [old, to, how_often, ", ".join(changed.keys())])
	return 0


# The .zip for others, as "Publish" in the editor makes it. The version and the rest come from the files as they are.
func _pack(home: String, reader, checker, to: String) -> int:
	if to == "":
		printerr("Name the folder for the .zip, too.")
		return 2
	var packer = load(home + "/share/packer.gd").new()
	packer.load_part = func(path): return load(home + "/" + path)
	var path: String = packer.make(reader, to)
	if path == "":
		printerr({"id": "The name of the folder isn't allowed: small letters, digits and _, beginning with a letter.", "mod": "There is no mod.json.",
			"files": "There is a file in it that isn't allowed. \"check\" names it."}.get(packer.why, "It couldn't be written."))
		return 2
	var text := path.get_basename() + "-page.txt"
	var f := FileAccess.open(text, FileAccess.WRITE)
	if f != null:
		f.store_string(packer.page_text(reader))
	print("%s\n%s" % [path, text])
	if checker.errors() > 0:
		print("It has %d mistakes, so it can't all be played. \"check\" names them." % checker.errors())
	return 0


# Every .qoa of the pack as a .wav. One that is there already stays as it is, because somebody may be working on it.
func _wav(home: String, reader, to: String) -> int:
	var all: Array = reader.files.keys().filter(func(file): return file.get_extension() == "qoa")
	if to == "" or not DirAccess.dir_exists_absolute(to):
		printerr("Name a folder that is there, for the .wav files.")
		return 2
	if all.is_empty():
		print("There is no .qoa in it.")
	var bad := 0
	for file in all:
		var path := to.path_join(file.get_file().get_basename() + ".wav")
		var made: PackedByteArray = load(home + "/format/media.gd").wav_from(reader.bytes(file)) if not FileAccess.file_exists(path) else PackedByteArray()
		var f := FileAccess.open(path, FileAccess.WRITE) if not made.is_empty() else null
		if f == null or not f.store_buffer(made):
			bad += 1
			printerr("%s: %s" % [file, "There is a %s already." % path.get_file() if made.is_empty() and FileAccess.file_exists(path) else "It couldn't be written."])
		else:
			print(path)
	return 1 if bad > 0 else 0


# Every sound with a kind begins at once and is as loud as the others of its kind.
func _even(home: String, reader, again: bool) -> int:
	var clips = load(home + "/edit/clips.gd")
	var media = load(home + "/format/media.gd").new()
	var all := {}
	var elsewhere := JSON.stringify([reader.campaigns, reader.pack.get("people")])
	for n in reader.scenarios:
		clips.both(all, clips.with_kind(reader.scenarios[n].get("sounds"), reader.words_list.sound_kinds.of))
		# How a sound is cut belongs to the file. So one that is also a voice, music, or a sound without a kind stays as it is.
		var rest: Dictionary = reader.scenarios[n].duplicate()
		var others: Dictionary = rest.sounds if rest.get("sounds") is Dictionary else {}
		rest["sounds"] = others.values().filter(func(e): return e is Dictionary and not e.has("kind"))
		elsewhere += JSON.stringify(rest)
	for file in all:
		all[file]["also"] = all[file].has("also") or elsewhere.contains(JSON.stringify(file))
	var path: String = reader.folder.path_join("pack.json")
	var pack = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not pack is Dictionary:
		printerr("pack.json can't be read.")
		return 2
	var now: Dictionary = pack.clips if pack.get("clips") is Dictionary else {}
	var changed := false
	var bad := 0
	for file in all:
		if now.has(file) and not again:
			print("%s: stays as it is." % file)
			continue
		if all[file].also:
			bad += 1
			printerr("%s: Something else plays it, too, as another kind or without one. Copy the file to even it out." % file)
			continue
		var stream = media.sound_from(reader.bytes(file)) if reader.has_sound(file) else null
		if stream == null:
			bad += 1
			printerr("%s: It can't be played." % file)
			continue
		var about := {}
		about["levels"] = media.loudness_over_time(stream, clips.STEP, about)
		var made: Dictionary = clips.standard(about, stream.get_length(), all[file].level, all[file].loops)
		print("%s: %s%s" % [file, all[file].kind, "" if not made.is_empty() else ", fits as it is"] + "".join(made.keys().map(func(key): return ", %s %s" % [key, made[key]])))
		if made.is_empty():
			changed = now.erase(file) or changed
		elif now.get(file) != made:
			now[file] = made
			changed = true
	if all.is_empty():
		print("No sound in it has a \"kind\".")
	if changed:
		pack["clips"] = now
		if now.is_empty():
			pack.erase("clips")
		if not load(home + "/format/writer.gd").new().save(path, pack):
			printerr("pack.json couldn't be written.")
			return 1
	return 1 if bad > 0 else 0


# A file with every text for somebody who translates. The original isn't in it, because it stands under the same names in text/.
func _translate(home: String, folder: String, texts: Dictionary, from: String, args: Array) -> int:
	var script = load(home + "/format/language.gd")
	if args.is_empty() or not script.is_code(args[0]) or args[0] == from:
		printerr("Name a language in small letters, such as de, fr or pt_br. The texts are written in \"%s\"." % from)
		return 2
	var path: String = args[1] if args.size() > 1 else folder.path_join("text/%s.json" % args[0])
	var there := FileAccess.file_exists(path)
	var theirs: Dictionary = script.read(path)
	if there and theirs.is_empty() and FileAccess.get_file_as_string(path).strip_edges() != "{}":
		printerr("%s can't be read, so nothing was changed. Is a comma or a quotation mark missing?" % path)
		return 2
	var made: Dictionary = script.sheet(texts, theirs)
	var writer = load(home + "/format/writer.gd").new()
	if not writer.save(path, made.texts):
		printerr(writer.why)
		return 2
	print("%s: %d of %d texts are translated." % [path, texts.size() - made.open.size(), texts.size()])
	for key in made.open.slice(0, 200):
		print("  still empty  %s: %s" % [key, texts[key].replace("\n", " ").left(100)])
	if made.open.size() > 200:
		print("  and %d more" % (made.open.size() - 200))
	for key in made.wrong:
		print("  wrong        %s: what is in { } has to be the same as in \"%s\"" % [key, texts[key].left(100)])
	for key in made.old:
		print("  not used     %s" % key)
	return 1 if not made.wrong.is_empty() else 0


func _dry_run(home: String) -> RefCounted:
	var made: RefCounted = load(home + "/story/dry_run.gd").new()
	made.know_limits(load(home + "/story/from_above.gd"), load(home + "/gods_eye/limits.gd"))
	return made


func _dry(home: String, reader, only: String, as_json: bool) -> int:
	var names := []
	for path in reader.files:
		if path.get_base_dir() == "dry" and path.get_extension() == "json" and only in ["", path.get_file().get_basename()]:
			names.append(path)
	names.sort()
	if names.is_empty():
		printerr("There is no dry run %sin %s/dry." % ["called \"%s\" " % only if only != "" else "", reader.folder])
		return 2
	var bad := 0
	var all := {}
	for path in names:
		var plan = reader._read(path)
		var report := {}
		if plan == null:
			report = {"wrong": [reader.found.back().text]}
		else:
			var dry = _dry_run(home)
			var wrong: Array = dry.mistakes(plan, reader.scenarios, reader.pack.get("people", {}))
			if wrong.is_empty() and plan.get("travel") == "distance":
				dry.find_way = _way_on(home, reader.scenarios[plan.scenario].get("map", {}), reader.words_list)
			report = {"wrong": wrong} if not wrong.is_empty() else dry.play(load(home + "/story/engine.gd").new(), reader.for_play(plan.scenario, "", dry.before(plan)), plan,
				reader.words_list, reader.words)
		bad += int(not report.wrong.is_empty())
		all[path.get_file().get_basename()] = report
		if as_json:
			continue
		if only != "":
			for line in report.get("told", []):
				print("%3d:%04.1f  %s" % [int(line.t) / 60, fmod(line.t, 60), line.text])
			for n in report.get("never_ran", []):
				print("Never ran: %s" % n)
		print("%-6s%s%s" % ["OK" if report.wrong.is_empty() else "WRONG", path.get_file().get_basename(),
			": %s after %d:%02d" % [report.ending if report.ended else "no end", int(report.seconds) / 60, int(report.seconds) % 60] if report.has("ended") else ""])
		for text in report.wrong:
			print("      " + text)
	if as_json:
		print(JSON.stringify(all, "  "))
	return 1 if bad > 0 else 0
