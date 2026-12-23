extends RefCounted
## Opening, saving and saving by itself. The maker's own scenarios are packs in a folder of ours, so that the
## Scenarios page can play them and a finished one can be copied into `mods` as it is.
##
## Every read goes through the pack reader, which trusts nothing, also in our own folder: a pack there may
## have come from somebody else.

const MINE := "user://scenario_box/mine"
const KEPT := "user://scenario_box/autosave"
const PAGE := 30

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
		"seats": {"first": {"title": "Commander", "side": "west"}}, "places": {}, "groups": {}, "goals": {}, "events": {},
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
	if not writer.save(_file(folder, name), scenario):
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
	var pack := {"format": 1, "languages": ["en"], "scenarios": [free]}
	var texts := {}
	if _reader != null:
		# A copy of somebody's scenario keeps its people and its words. Pictures and voices stay behind.
		for key in ["people", "languages"]:
			if _reader.pack.has(key):
				pack[key] = _reader.pack[key].duplicate(true)
		texts = _reader.texts
	DirAccess.make_dir_recursive_absolute(to.path_join("text"))
	for language in pack.languages:
		if not writer.save(to.path_join("text/%s.json" % language), texts.get(language, {})):
			why = "write"
			return false
	var mod := {"id": free, "name": title if title != "" else free, "version": "0.1", "depends": ["scenario_box"]}
	if not writer.save(to.path_join("mod.json"), mod) or not writer.save(to.path_join("pack.json"), pack):
		why = "write"
		return false
	folder = to
	name = free
	return true


# "Hold the village!" becomes hold_the_village, or hold_the_village_2 when there is one.
func _free_name(title: String) -> String:
	var plain := ""
	for c in title.to_lower().left(40):
		plain += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	while plain.contains("__"):
		plain = plain.replace("__", "_")
	plain = plain.trim_prefix("_").trim_suffix("_")
	if plain == "" or not (plain[0] >= "a" and plain[0] <= "z"):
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
static func wrong_shape(scenario: Dictionary) -> String:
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
	return ""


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
