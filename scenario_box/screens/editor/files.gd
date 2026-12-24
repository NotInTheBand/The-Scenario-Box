extends RefCounted
## Opening, saving and saving by itself. The maker's own scenarios are packs in a folder of ours, so that the
## Scenarios page can play them and a finished one can be copied into `mods` as it is.
##
## Every read goes through the pack reader, which trusts nothing, also in our own folder: a pack there may
## have come from somebody else.

const MINE := "user://scenario_box/mine"
const KEPT := "user://scenario_box/autosave"
const MOST_KEPT := 8 * 1024 * 1024
const SHARED := ["people", "unit_types"]      # what all scenarios of a pack have in common
const MOST_RAMPS := 12             # on one plateau, as map_check.gd has it

var load_part: Callable          # "format/reader.gd" -> script
var words_list := {}
var writer: RefCounted
var mine := MINE
var kept := KEPT
var why := ""

## What is open: `folder`, `name`, and the date of the file when it was read or written last.
var folder := ""
var name := ""
var _date := 0
var _unread := false               # another program changed the file, and what it wrote can't be read
var _reader: RefCounted
var _title_before := ""            # as it stands in the file
## The safety copy of a scenario that has no file yet. Each has one of its own, so that none takes another's place.
var _new_kept := ""


func reader(of: String) -> RefCounted:
	var made = load_part.call("format/reader.gd").new()
	made.words_list = words_list
	return made if made.open(of) else null


## The scenarios of the maker: [{folder, name, title, about, date}], the one changed last comes first.
func own() -> Array:
	if not DirAccess.dir_exists_absolute(mine):
		return []
	var out := in_folders(Array(DirAccess.get_directories_at(mine)).map(func(n: String) -> String: return mine.path_join(n)))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.date > b.date)
	return out


func in_folders(folders: Array) -> Array:
	var out := []
	for one in folders:
		var from := reader(one)
		if from == null:
			continue
		for n in from.scenarios:
			out.append({"folder": one, "name": n, "title": from.words(from.scenarios[n].get("title", n)),
				"about": from.words(from.scenarios[n].get("about", "")), "date": FileAccess.get_modified_time(_file(one, n))})
	return out


## Gives the scenario, or an empty Dictionary with `why`.
func open(of: String, which: String) -> Dictionary:
	why = ""
	var from := reader(of)
	if from == null or not from.scenarios.has(which):
		var wrong: Array = from.found if from != null else []
		why = wrong[0].text if not wrong.is_empty() else "unreadable"
		return {}
	why = wrong_shape(from.scenarios[which])
	if why != "":
		return {}
	_reader = from
	_new_kept = ""
	folder = of
	name = which
	_unread = false
	_date = FileAccess.get_modified_time(_file(folder, name))
	_title_before = words(from.scenarios[which].get("title", "")).strip_edges()
	return from.scenarios[which]


## A pack of its own with one empty scenario. Nothing is written before the first save.
func fresh(title: String) -> Dictionary:
	_reader = null
	name = ""
	_become_new()
	return {
		"format": 1, "version": "0.1", "title": title, "map": {"code": ""},
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}},
		"seats": {"first": {"name": "Commander", "side": "west"}}, "places": {}, "groups": {}, "goals": {}, "events": {},
	}


## From now on this is a scenario of the maker's own, whatever it was opened from. A copy belongs to no campaign any more, so what
## that remembers becomes values of its own.
func make_copy(scenario: Dictionary) -> void:
	for campaign in _reader.campaigns.values():
		var known: Variant = campaign.get("remember")
		if name in _scenarios_in(campaign) and known is Dictionary and scenario.get("values", {}) is Dictionary:
			scenario["values"] = scenario.get("values", {}).merged(known.duplicate(true))
	_reader.campaigns = {}
	_reader.pack.erase("campaigns")
	_become_new()


## The same for a scenario that nobody opened here, from a pack that somebody else has read.
func copy_of(from: RefCounted) -> void:
	_reader = from
	name = ""
	_title_before = ""
	_become_new()


func _scenarios_in(campaign: Dictionary) -> Array:
	var missions: Variant = campaign.get("missions")
	return missions.values().map(func(m: Variant) -> String: return str(m.get("scenario", "")) if m is Dictionary else "") if missions is Dictionary else []


func _become_new(kept_as := "") -> void:
	folder = ""
	_date = 0
	_unread = false
	_new_kept = kept_as
	while _new_kept == "" or kept_as == "" and FileAccess.file_exists(_new_kept):
		_new_kept = kept.path_join("new_%d_%04d.json" % [Time.get_unix_time_from_system(), randi() % 10000])


func is_mine() -> bool:
	return folder.begins_with(mine + "/")


## The words behind "@bridge.title", for the names that the window shows.
func words(text: Variant) -> String:
	return _reader.words(text) if _reader != null else str(text)


func save(scenario: Dictionary) -> bool:
	why = ""
	too_much = ""
	var safe := kept_file()
	var before := [folder, name, _title_before]
	var made := ""
	# Somebody may have thrown the pack away while it was open here. A scenario alone would never be found again.
	if folder == "" or not is_mine() or not FileAccess.file_exists(folder.path_join("pack.json")):
		if not _make_pack(scenario):
			return false
		made = folder
	if not _write(folder, "scenarios/%s.json" % name, scenario):
		why = "write"
		if made != "":
			# A pack without its scenario is found by nobody, and neither is a safety copy that belongs to it.
			folder = before[0]
			name = before[1]
			_title_before = before[2]
			_take_down(made)
		return false
	_unread = false
	_date = FileAccess.get_modified_time(_file(folder, name))
	_name_pack(scenario)
	forget_kept(safe)
	too_much = wrong_shape(scenario)
	var kb := FileAccess.get_size(_file(folder, name)) / 1024
	if too_much == "" and kb >= limit("file_kb"):
		too_much = "The file has %d KB, at most %d." % [kb, limit("file_kb")]
	if too_much == "":
		var again := reader(folder)
		if again == null or not again.scenarios.has(name):
			var file := "scenarios/%s.json" % name
			var wrong: Array = again.found.filter(func(f: Dictionary) -> bool: return f.file == file) if again != null else []
			too_much = wrong[0].text if not wrong.is_empty() else "The pack can't be read."
	return true

## After `save`: why what was saved can't be opened again as it is, or "".
var too_much := ""


func _make_pack(scenario: Dictionary) -> bool:
	var title := words(scenario.get("title", ""))
	var free := _free_name(title)
	var to := mine.path_join(free)
	if DirAccess.make_dir_recursive_absolute(to.path_join("scenarios")) != OK:
		why = "write"
		return false
	# What a stranger's pack.json says is never used as a file name: only the names that the reader let through.
	var pack := {"format": 1, "languages": ["en"], "scenarios": [free]}
	var texts := {}
	why = "write"
	if _reader != null:
		# A copy of somebody's scenario keeps its people and its words. Pictures and voices stay behind.
		for part in SHARED:
			if _reader.pack.get(part) is Dictionary:
				pack[part] = _reader.pack[part].duplicate(true)
		texts = _reader.texts
		if not texts.is_empty():
			pack.languages = texts.keys()
	for language in pack.languages:
		if not _write(to, "text/%s.json" % language, texts.get(language, {})):
			_take_down(to)
			return false
	var mod := {"id": free, "name": title if title != "" else free, "version": "0.1", "depends": ["scenario_box"]}
	if not _write(to, "mod.json", mod) or not _write(to, "pack.json", pack):
		_take_down(to)
		return false
	why = ""
	folder = to
	name = free
	_title_before = str(mod.name)
	return true


# Removes a pack that was begun a moment ago and couldn't be finished. It holds nothing but what `_make_pack` wrote.
func _take_down(to: String) -> void:
	if not to.begins_with(mine + "/") or to.simplify_path() != to:
		return
	for part in ["scenarios", "text", ""]:
		var at := to.path_join(part) if part != "" else to
		for n in DirAccess.get_files_at(at) if DirAccess.dir_exists_absolute(at) else PackedStringArray():
			DirAccess.remove_absolute(at.path_join(n))
		DirAccess.remove_absolute(at)


# Others see the name of the mod. A pack with this one scenario is called like it, also after it got another title.
func _name_pack(scenario: Dictionary) -> void:
	var title := words(scenario.get("title", "")).strip_edges()
	if title == "" or title == _title_before:
		return
	var file := folder.path_join("mod.json")
	var pack := reader(folder)
	if pack == null or pack.scenarios.size() != 1 or not FileAccess.file_exists(file) or FileAccess.get_size(file) > 64 * 1024:
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file)) != OK or not json.data is Dictionary or json.data.get("name") == title:
		return
	# A name that the maker wrote there by hand stays.
	if not json.data.get("name") is String or json.data.name != _title_before:
		return
	json.data["name"] = title
	if _write(folder, "mod.json", json.data):
		_title_before = title


# Nothing is ever written outside the maker's own pack, whatever a name looks like.
func _write(to: String, path: String, data: Dictionary) -> bool:
	var full := to.path_join(path)
	if not to.begins_with(mine + "/") or full.simplify_path() != full or not full.begins_with(to + "/") or path.contains("\\") or path.contains(":"):
		return false
	return writer.save(full, data)


## The dry runs of the open scenario that lie in its pack: {file: plan}. Those of a copy come along from where it was copied.
func dry_runs() -> Dictionary:
	var out := {}
	for path in _reader.files if _reader != null else []:
		if path.get_base_dir() == "dry" and path.get_extension() == "json" and out.size() < MOST_DRY_RUNS:
			var plan: Variant = _reader._read(path)
			if plan is Dictionary and plan.get("scenario") is String and plan.scenario == name:
				out[path.get_file().get_basename()] = plan
	return out

const MOST_DRY_RUNS := 40


## False if there is no file of the maker's own yet.
func save_dry_run(called: String, plan: Dictionary) -> bool:
	if folder == "" or not is_mine() or not _is_plain(called):
		return false
	plan["scenario"] = name
	return _write(folder, "dry/%s.json" % called, plan)


static func _is_plain(called: String) -> bool:
	return RegEx.create_from_string("^[a-z0-9_]{1,60}$").search(called) != null


func drop_dry_run(called: String) -> void:
	var file := folder.path_join("dry/%s.json" % called)
	if folder != "" and is_mine() and _is_plain(called) and FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)


# "Hold the village!" becomes hold_the_village, or hold_the_village_2 when there is one.
func _free_name(title: String) -> String:
	var plain := ""
	for c in title.to_lower().left(40):
		plain += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	while plain.contains("__"):
		plain = plain.replace("__", "_")
	plain = plain.trim_prefix("_").trim_suffix("_")
	# Windows keeps names such as "con" and "nul" for itself.
	if plain == "" or not (plain[0] >= "a" and plain[0] <= "z") or plain in ["con", "prn", "aux", "nul"] or plain.length() == 4 and plain.left(3) in ["com", "lpt"]:
		plain = ("map_" + plain).trim_suffix("_")
	var out := plain
	var i := 2
	while DirAccess.dir_exists_absolute(mine.path_join(out)):
		out = "%s_%d" % [plain, i]
		i += 1
	return out


static func _file(of: String, which: String) -> String:
	return of.path_join("scenarios/%s.json" % which)


# --- Somebody else changed the file --------------------------------------------------------------

## Was the file written by another program, such as an assistant or a text editor?
func is_changed_outside() -> bool:
	if folder == "":
		return false
	var now := FileAccess.get_modified_time(_file(folder, name))
	return now != 0 and (now != _date or _unread)


## The same, but true only once for each time.
func changed_outside() -> bool:
	var now := FileAccess.get_modified_time(_file(folder, name)) if folder != "" else 0
	if now == 0 or now == _date:
		return false
	_date = now
	return true


func read_again() -> Dictionary:
	_unread = true
	var from := reader(folder)
	if from == null or not from.scenarios.has(name):
		why = from.found[0].text if from != null and not from.found.is_empty() else "unreadable"
		return {}
	why = wrong_shape(from.scenarios[name])
	if why != "":
		return {}
	_unread = false
	_reader = from
	return from.scenarios[name]


## The frame has to be right before anything can be shown: which part isn't, in words. What is wrong inside
## a single thing stays, because the problem list names it and it can be mended in the window.
func wrong_shape(scenario: Dictionary) -> String:
	var text := "\"%s\" has to hold named entries, written in { }."
	for key in ["map", "sides", "places", "groups"]:
		if not scenario.get(key, {}) is Dictionary:
			return text % key
	var map: Dictionary = scenario.get("map", {})
	if not map.get("code", "") is String:
		return "\"map.code\" has to be a text."
	for key in ["works", "buildings", "changes", "craters"]:
		if not map.get(key, {}) is Dictionary:
			return text % ("map." + key)
	if map.get("country") != null:
		if not map.country is Dictionary:
			return text % "map.country"
		for key in map.country:
			if not map.country[key] is Dictionary:
				return text % ("map.country." + str(key))
	return _too_much(scenario)


# A window with tens of thousands of roads would stand still, so such a file isn't opened. The maker may have
# gone a little over what a battle allows, and has to be able to open that again and mend it. Hence twice as much.
func _too_much(scenario: Dictionary) -> String:
	var map: Dictionary = scenario.get("map", {})
	var layers := {"places": scenario.get("places", {}), "groups": scenario.get("groups", {})}
	for key in ["works", "buildings", "changes", "craters"]:
		layers[key] = map.get(key, {})
	for key in map.country if map.get("country") is Dictionary else {}:
		layers[key] = map.country[key]
	var all := 0
	for layer in layers:
		var called := str(layer).left(40)
		var most := limit(layer)
		if layers[layer].size() > most * 2:
			return "There are %d entries in \"%s\", at most %d." % [layers[layer].size(), called, most]
		for n in layers[layer]:
			var entry: Variant = layers[layer][n]
			if not entry is Dictionary:
				continue
			for key in entry:
				if not entry[key] is Array:
					continue
				var fits := MOST_RAMPS if key == "ramps" else limit("path_points" if layer in ["places", "groups"] else "line_points")
				if entry[key].size() > fits * 2:
					return "\"%s\" in \"%s\" has %d entries in \"%s\", at most %d." % [str(n).left(40), called, entry[key].size(), str(key).left(40), fits]
				all += entry[key].size()
	if all > limit("map_points") * 2:
		return "All lines and outlines together have %d points, at most %d." % [all, limit("map_points")]
	return ""


## The people that the whole pack shares.
func people() -> Dictionary:
	var shared = _reader.pack.get("people") if _reader != null else null
	return shared.duplicate(true) if shared is Dictionary else {}


func check_name() -> String:
	return name if name != "" else "mission"


## The open scenario in a pack of its own that lies nowhere, for the checker and for dry runs.
func as_pack(scenario: Dictionary) -> RefCounted:
	var made = load_part.call("format/reader.gd").new()
	made.words_list = words_list
	made.pack = {"format": 1, "languages": ["en"], "scenarios": [check_name()]}
	made.scenarios = {check_name(): scenario}
	if _reader != null:
		for part in ["folder", "language", "files", "texts", "campaigns"]:
			made.set(part, _reader.get(part))
		made.pack = _reader.pack.duplicate()
	return made


## What the checker for whole packs says about the open scenario: {"reader", "checker", "found"}. The window and an assistant share it.
func check_all(scenario: Dictionary) -> Dictionary:
	var reader := as_pack(scenario)
	var checker: RefCounted = load_part.call("format/checker.gd").new()
	checker.setup(reader, load_part)
	checker.check()
	var file := "scenarios/%s.json" % check_name()
	return {"reader": reader, "checker": checker, "found": reader.found.filter(func(f: Dictionary) -> bool: return f.file == file)}


## The open scenario, ready to be played as it is, without a file: {"reader", "wrong"}, where `wrong` holds what stops it.
## Written and read once, so that a battle gets the same as from a file.
func to_play(scenario: Dictionary) -> Dictionary:
	var as_read: Variant = JSON.parse_string(writer.to_text(scenario))
	var made := check_all(as_read if as_read is Dictionary else {})
	# A campaign of the pack names scenarios that aren't open here.
	return {"reader": made.reader, "wrong": made.checker.stops(check_name()).filter(func(f: Dictionary) -> bool: return not f.file.begins_with("campaigns/"))}


## How many of these a scenario may have.
func limit(what: String) -> int:
	if what == "starts":
		return int(words_list.get("map", {}).get("starts", [2, 6])[1])
	return int(words_list.get("limits", {}).get(what, 100))


# --- Saving by itself ----------------------------------------------------------------------------

## Where the safety copy of a scenario lies. Without a name: of the one that is open.
func kept_file(of := folder, which := name) -> String:
	if of != "":
		return kept.path_join(("%s/%s" % [of, which]).md5_text() + ".json")
	if _new_kept == "":
		_become_new()
	return _new_kept


## Beside the maker's file, never into it: only Save changes that one. `scripts` are the texts of triggers that still have a
## mistake, so that the scenario doesn't hold them.
func keep(scenario: Dictionary, scripts := {}) -> bool:
	DirAccess.make_dir_recursive_absolute(kept)
	var data := {"of": folder, "name": name, "scenario": scenario}
	if not scripts.is_empty():
		data["scripts"] = scripts
	if _reader != null:
		# A copy of somebody's scenario has no pack to find its people and words in yet, and a pack can be gone later.
		if folder == "":
			data["texts"] = _reader.texts
		for part in SHARED:
			if _reader.pack.get(part) is Dictionary:
				data[part] = _reader.pack[part]
	return writer.save(kept_file(), data)


func drop_kept() -> void:
	forget_kept(kept_file())


func forget_kept(file: String) -> void:
	if file.begins_with(kept + "/") and FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)


## What was kept for a scenario of the maker's own and never saved, or an empty Dictionary.
func kept_scenario(of := folder, which := name) -> Dictionary:
	return _read_kept(kept_file(of, which)).get("scenario", {})


## The unfinished scripts in a safety copy.
func kept_scripts(file: String) -> Dictionary:
	var all: Variant = _read_kept(file).get("scripts")
	return all if all is Dictionary else {}


## Was the scenario's file written after its safety copy?
func is_kept_older(of: String, which: String) -> bool:
	return FileAccess.get_modified_time(_file(of, which)) > FileAccess.get_modified_time(kept_file(of, which))


## Scenarios that were never saved, and changes whose own file is gone or can't be read: [{file, title, date}], the last one first.
func kept_new() -> Array:
	var out := []
	for n in DirAccess.get_files_at(kept) if DirAccess.dir_exists_absolute(kept) else PackedStringArray():
		if not n.ends_with(".json"):
			continue
		var file := kept.path_join(n)
		var data := _read_kept(file)
		if not data.is_empty() and (n == "new.json" or n.begins_with("new_") or _is_homeless(data)):
			var title: String = _reader_of(data).words(data.scenario.get("title", ""))
			out.append({"file": file, "title": str(data.get("name", "")) if title.begins_with("@") else title, "date": FileAccess.get_modified_time(file)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.date > b.date)
	return out


# Nobody can open the scenario that this copy belongs to, so nobody would be asked about the copy either.
func _is_homeless(data: Dictionary) -> bool:
	var of: Variant = data.get("of")
	if not of is String or not of.begins_with(mine + "/") or of.simplify_path() != of or of.contains("\\"):
		return false
	var from := reader(of) if DirAccess.dir_exists_absolute(of) else null
	return from == null or not from.scenarios.has(data.get("name"))


## Goes on with one of those.
func take_kept(file: String) -> Dictionary:
	var data := _read_kept(file)
	if data.is_empty():
		return {}
	_reader = _reader_of(data)
	name = data.name if _reader.is_name(data.get("name")) else ""
	_become_new(file)
	return data.scenario


# The people and words that were kept with it, as if they had been read from a pack.
func _reader_of(data: Dictionary) -> RefCounted:
	var made = load_part.call("format/reader.gd").new()
	made.words_list = words_list
	made.pack = {"format": 1}
	for part in SHARED:
		if data.get(part) is Dictionary:
			made.pack[part] = data[part]
	for language in data.texts if data.get("texts") is Dictionary else {}:
		if made.is_name(language) and data.texts[language] is Dictionary:
			made.texts[language] = data.texts[language]
	if not made.texts.is_empty():
		made.language = made.texts.keys()[0]
	return made


func _read_kept(file: String) -> Dictionary:
	if not FileAccess.file_exists(file) or FileAccess.get_size(file) > MOST_KEPT:
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(file))
	return data if data is Dictionary and data.get("scenario") is Dictionary and wrong_shape(data.scenario) == "" else {}
