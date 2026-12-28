extends RefCounted
## Copies of maps as the game showed them, so that the World Editor can open them without the game. They stay on the
## player's own PC: a copy comes from the game, so it never goes into a pack, a pull request or a lobby.
## docs/world-editor.md says what lies in the folder. Other programs can write there too, so a copy is only used after `sound`.

const HOME := "user://scenario_box/maps"
const RULES := 1
const MOST_BYTES := 6 * 1024 * 1024
const MOST_COPIES := 200                 # of maps, and as many of maps with drawn land. The oldest go first
const FAR := 5000.0
## How many entries a list may have. The largest map of the game has less than half of what stood here for it, and one of 4 km
## has room for three times its land.
const MOST := {"streets": 12000, "houses": 12000, "bridges": 600, "problems": 200, "grounds": 24000}
const MOST_RELIEF := 40000               # letters
const LAYERS := ["towns", "roads", "rivers", "woods", "plateaus", "hills", "lakes", "fords", "fields", "starts"]
const MOST_IN_LAYER := 1000
const MOST_POINTS := 400
const MOST_RAMPS := 24

var home := HOME
var map_data: RefCounted

var _code := RegEx.create_from_string("^[A-Z0-9][A-Z0-9-]{0,59}\\z")
var _file := RegEx.create_from_string("^([A-Z0-9][A-Z0-9-]{0,59})(_[0-9a-f]{12})?\\.json\\z")


func setup(the_map_data: RefCounted, folder := HOME) -> void:
	map_data = the_map_data
	home = folder


## `map` is the one that was asked for. False if there is nothing to keep, or it couldn't be written.
func keep(map: Dictionary, survey: Dictionary) -> bool:
	var name := name_of(map)
	if name == "" or not survey.get("country") is Dictionary or DirAccess.make_dir_recursive_absolute(home) != OK:
		return false
	var path := home.path_join(name)
	if not _write(path, {"rules": RULES, "map": survey}):
		return false
	_make_room(name)
	return true


## The copy of exactly this map, with what is drawn on it. {} if there is none.
func find(map: Dictionary) -> Dictionary:
	var found := _read(name_of(map))
	if not found.is_empty():
		return found
	# The time of day changes no land, so a copy of the same map in the other light is as good.
	var other: String = map_data.in_light(map.get("code"), not map_data.is_dusk(map.get("code")))
	found = _read(name_of(map.merged({"code": other}, true))) if other != "" else {}
	return found if found.is_empty() else found.merged({"code": map.code}, true)


## The copy of the map that a code gives, without anything drawn.
func of_code(code: Variant) -> Dictionary:
	return find({"code": code})


## The codes of all maps there are copies of, the last one first.
func codes() -> Array:
	return _files(false).map(func(f: Array) -> String: return f[1].get_basename())


## Which version of the Box and of the game made these copies: {"box", "game"}. {} if the game never did.
func made_by() -> Dictionary:
	var data := _table("about.json")
	return {"box": str(data.get("box", "")).left(20), "game": str(data.get("game", "")).left(20)} if not data.is_empty() else {}


func sign(box: String, game: String) -> void:
	var now := {"box": box, "game": game}
	if made_by() != now and DirAccess.make_dir_recursive_absolute(home) == OK:
		_write(home.path_join("about.json"), {"rules": RULES}.merged(now))


# --- Files

## What the copy of a map is called, or "" if it can't have one.
func name_of(map: Dictionary) -> String:
	if not map.get("code") is String or _code.search(map.code) == null:
		return ""
	var country: Variant = map.get("country")
	var across: int = map_data.across_of(map)
	if across == 0 and (not country is Dictionary or country.is_empty()):
		return map.code + ".json"
	return "%s_%s.json" % [map.code, map_data.fingerprint({"country": country} if across == 0 else {"country": country, "half": across})]


func is_name(name: String) -> bool:
	return _file.search(name) != null


func of_name(name: String) -> Dictionary:
	return _read(name) if is_name(name) else {}


# [[date, name], ...], the newest first.
func _files(drawn: bool) -> Array:
	var out := []
	var dir := DirAccess.open(home) if DirAccess.dir_exists_absolute(home) else null
	for n in dir.get_files() if dir != null else PackedStringArray():
		var found := _file.search(n)
		if found != null and (found.get_string(2) != "") == drawn and not dir.is_link(n):
			out.append([FileAccess.get_modified_time(home.path_join(n)), n])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or a[0] == b[0] and a[1] < b[1])
	return out


func _make_room(but: String) -> void:
	for f in _files(but.contains("_")).filter(func(f: Array) -> bool: return f[1] != but).slice(MOST_COPIES - 1):
		DirAccess.remove_absolute(home.path_join(f[1]))


func _read(name: String) -> Dictionary:
	if name == "":
		return {}
	var survey: Variant = _table(name).get("map")
	return sound(survey) if survey is Dictionary else {}


func _table(name: String) -> Dictionary:
	var path := home.path_join(name)
	if not FileAccess.file_exists(path) or FileAccess.get_size(path) > MOST_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	var rules: Variant = json.data.get("rules")
	return json.data if (rules is float or rules is int) and rules == RULES else {}


# Beside it first and then swapped, so that the other program never reads half a file.
static func _write(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path + ".part", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	var good := f.get_error() == OK
	f.close()
	return good and DirAccess.rename_absolute(path + ".part", path) == OK


# --- What a file may hold

## The same survey with only what has the right shape and size. {} if it is of no use.
static func sound(survey: Dictionary) -> Dictionary:
	var half: Variant = survey.get("half")
	if not survey.get("country") is Dictionary or not _is_number(half) or half < 100.0 or half > 2048.0:
		return {}
	var out := {"code": str(survey.get("code", "")).left(60), "game": str(survey.get("game", "")).left(20), "half": half, "country": {}}
	if _is_number(survey.get("across")) and survey.across > 0:
		out["across"] = int(survey.across)
	for layer in LAYERS:
		out.country[layer] = {}
		var from: Variant = survey.country.get(layer)
		for n in from if from is Dictionary else {}:
			if out.country[layer].size() < MOST_IN_LAYER and str(n).length() <= 60 and _is_sound(from[n], layer):
				out.country[layer][str(n)] = from[n]
	for part in MOST:
		var from: Variant = survey.get(part)
		out[part] = from.slice(0, MOST[part]).filter(_is_sound.bind(part)) if from is Array else []
	# The heights behind the lines on the map, as bytes in base64.
	var relief: Variant = survey.get("relief")
	if relief is String and relief.length() <= MOST_RELIEF and relief.length() % 4 == 0 and RegEx.create_from_string("^[A-Za-z0-9+/]*=?=?\\z").search(relief) != null:
		out["relief"] = relief
	return out


static func _is_sound(entry: Variant, part: String) -> bool:
	if not entry is Dictionary:
		return false
	for key in entry:
		var value: Variant = entry[key]
		match key:
			"at", "size":
				if not _is_point(value):
					return false
			"points", "outline":
				# A round hill or lake has a single point.
				if not value is Array or value.size() < (1 if part in ["hills", "lakes"] else 2) or value.size() > MOST_POINTS or not value.all(_is_point):
					return false
			"ramps":
				if not value is Array or value.size() > MOST_RAMPS or not value.all(func(r: Variant) -> bool:
						return r is Dictionary and _is_point(r.get("at")) and _is_number(r.get("width"))):
					return false
			"kind", "name", "text", "id", "side", "banks", "note", "part_of":
				if not value is String or value.length() > 300:
					return false
			_:
				if not (_is_number(value) or value is bool):
					return false
	match part:
		"roads", "rivers", "streets", "hills", "lakes":
			return entry.has("points")
		"woods", "plateaus", "fields":
			return entry.has("outline")
		"houses", "grounds":
			return entry.has("at") and entry.has("size")
		"problems":
			return entry.has("text")
	return entry.has("at")


static func _is_number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v) and absf(v) <= 1e10


static func _is_point(p: Variant) -> bool:
	return p is Array and p.size() == 2 and p.all(func(n: Variant) -> bool: return _is_number(n) and absf(n) <= FAR)
