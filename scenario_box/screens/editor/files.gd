extends RefCounted
## Opening, saving and saving by itself. The maker's own scenarios are packs in a folder of ours, so that the
## Scenarios page can play them and a finished one can be copied into `mods` as it is.
##
## Every read goes through the pack reader, which trusts nothing, also in our own folder: a pack there may
## have come from somebody else.

const MINE := "user://scenario_box/mine"
const KEPT := "user://scenario_box/autosave"
const PAGE := 30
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
var _reader: RefCounted


func reader(of: String) -> RefCounted:
	var made = load_part.call("format/reader.gd").new()
	made.words_list = words_list
	return made if made.open(of) else null


## The scenarios of the maker: [{folder, name, title, date}], the one changed last comes first.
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
			out.append({"folder": one, "name": n, "title": from.words(from.scenarios[n].get("title", n)), "date": FileAccess.get_modified_time(_file(one, n))})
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
	folder = of
	name = which
	_date = FileAccess.get_modified_time(_file(folder, name))
	return from.scenarios[which]


## A pack of its own with one empty scenario. Nothing is written before the first save.
func fresh(title: String) -> Dictionary:
	_reader = null
	folder = ""
	name = ""
	_date = 0
	return {
		"format": 1, "version": "0.1", "title": title, "map": {"code": ""},
		"sides": {"west": {"led_by": "players"}, "east": {"led_by": "ai"}},
		"seats": {"first": {"name": "Commander", "side": "west"}}, "places": {}, "groups": {}, "goals": {}, "events": {},
	}


## From now on this is a scenario of the maker's own, whatever it was opened from.
func make_copy() -> void:
	folder = ""
	_date = 0


func is_mine() -> bool:
	return folder.begins_with(mine + "/")


## The words behind "@bridge.title", for the names that the window shows.
func words(text: Variant) -> String:
	return _reader.words(text) if _reader != null else str(text)


func save(scenario: Dictionary) -> bool:
	why = ""
	if folder == "" or not is_mine():
		if not _make_pack(scenario):
			return false
	if not _write(folder, "scenarios/%s.json" % name, scenario):
		why = "write"
		return false
	_date = FileAccess.get_modified_time(_file(folder, name))
	drop_kept()
	return true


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
	if _reader != null:
		# A copy of somebody's scenario keeps its people and its words. Pictures and voices stay behind.
		if _reader.pack.get("people") is Dictionary:
			pack["people"] = _reader.pack.people.duplicate(true)
		texts = _reader.texts
		if not texts.is_empty():
			pack.languages = texts.keys()
	for language in pack.languages:
		if not _write(to, "text/%s.json" % language, texts.get(language, {})):
			why = "write"
			return false
	var mod := {"id": free, "name": title if title != "" else free, "version": "0.1", "depends": ["scenario_box"]}
	if not _write(to, "mod.json", mod) or not _write(to, "pack.json", pack):
		why = "write"
		return false
	folder = to
	name = free
	return true


# Nothing is ever written outside the maker's own pack, whatever a name looks like.
func _write(to: String, path: String, data: Dictionary) -> bool:
	var full := to.path_join(path)
	if not to.begins_with(mine + "/") or full.simplify_path() != full or not full.begins_with(to + "/") or path.contains("\\") or path.contains(":"):
		return false
	return writer.save(full, data)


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

## True once after the file was written by another program, such as an assistant or a text editor.
func changed_outside() -> bool:
	if folder == "":
		return false
	var now := FileAccess.get_modified_time(_file(folder, name))
	if now == 0 or now == _date:
		return false
	_date = now
	return true


func read_again() -> Dictionary:
	var from := reader(folder)
	if from == null or not from.scenarios.has(name):
		why = from.found[0].text if from != null and not from.found.is_empty() else "unreadable"
		return {}
	why = wrong_shape(from.scenarios[name])
	if why != "":
		return {}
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


## What the checker for whole packs says about the open scenario: {"reader", "found"}. The window and an assistant share it.
func check_all(scenario: Dictionary) -> Dictionary:
	var reader := as_pack(scenario)
	var checker: RefCounted = load_part.call("format/checker.gd").new()
	checker.setup(reader, load_part)
	checker.check()
	var file := "scenarios/%s.json" % check_name()
	return {"reader": reader, "found": reader.found.filter(func(f: Dictionary) -> bool: return f.file == file)}


## How many of these a scenario may have.
func limit(what: String) -> int:
	if what == "starts":
		return int(words_list.get("map", {}).get("starts", [2, 6])[1])
	return int(words_list.get("limits", {}).get(what, 100))


# --- Saving by itself ----------------------------------------------------------------------------

func _kept_file() -> String:
	return kept.path_join(("%s/%s" % [folder, name]).md5_text() + ".json" if folder != "" else "new.json")


## Beside the maker's file, never into it: only Save changes that one.
func keep(scenario: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(kept)
	return writer.save(_kept_file(), {"of": folder, "name": name, "scenario": scenario})


func drop_kept() -> void:
	for file in [_kept_file(), kept.path_join("new.json")]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


## What was kept for the open scenario after its last save, or an empty Dictionary.
func kept_scenario() -> Dictionary:
	var file := _kept_file()
	if not FileAccess.file_exists(file) or (_date > 0 and FileAccess.get_modified_time(file) < _date):
		return {}
	return _read_kept(file)


func kept_new() -> Dictionary:
	var file := kept.path_join("new.json")
	return _read_kept(file) if FileAccess.file_exists(file) else {}


func _read_kept(file: String) -> Dictionary:
	if FileAccess.get_file_as_bytes(file).size() > 4 * 1024 * 1024:
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(file))
	return data.scenario if data is Dictionary and data.get("scenario") is Dictionary and wrong_shape(data.scenario) == "" else {}
