extends SceneTree
# Checks and tries scenarios without the game. It needs the free Godot 4.7 program and nothing else:
#   godot --headless --no-header --script scenario_box/box.gd -- check <pack folder> [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- dry <pack folder> [name of a dry run] [--json]
#   godot --headless --no-header --script scenario_box/box.gd -- map <pack folder> [scenario] [--json]
# Exit code: 0 all is well, 1 mistakes were found or a dry run went differently, 2 it couldn't start.
# The game never runs this file.

func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


func _run(args: PackedStringArray) -> int:
	var as_json := args.has("--json")
	var plain := Array(args).filter(func(a): return not a.begins_with("--"))
	if plain.size() < 2 or not plain[0] in ["check", "dry", "map"]:
		printerr("Use it like this:\n  check <pack folder> [--json]\n  dry <pack folder> [name] [--json]\n  map <pack folder> [scenario] [--json]")
		return 2
	var home: String = get_script().resource_path.get_base_dir()
	var reader = load(home + "/format/reader.gd").new()
	reader.words_list = reader.read_words(home + "/format/words.json")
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
				for text in load(home + "/story/dry_run.gd").mistakes(plan, reader.scenarios) if plan != null else []:
					reader.say("error", path, "", text)
	if plain[0] == "map":
		return _map(home, reader, plain[2] if plain.size() > 2 else "", as_json) if good else 1
	if plain[0] == "check":
		print(JSON.stringify({"errors": checker.errors(), "found": reader.found}, "  ") if as_json else checker.as_text().strip_edges())
		return 1 if checker.errors() > 0 else 0
	if reader.found.any(func(f): return f.level == "error" and not f.file.begins_with("dry/")):
		if as_json:
			print(JSON.stringify({"errors": checker.errors(), "found": reader.found}, "  "))
		else:
			print(checker.as_text() + "Mend the errors first, then try it.")
		return 1
	return _dry(home, reader, plain[2] if plain.size() > 2 else "", as_json)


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
			var dry = load(home + "/story/dry_run.gd").new()
			var wrong: Array = dry.mistakes(plan, reader.scenarios)
			report = {"wrong": wrong} if not wrong.is_empty() else dry.play(load(home + "/story/engine.gd").new(), reader.for_play(plan.scenario), plan,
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
