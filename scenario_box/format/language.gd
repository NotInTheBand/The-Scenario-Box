extends RefCounted
## In which language the Box speaks. `words` holds our own texts, for all screens at once. A translation is a file like
## text/en.json with another name, beside it or in the player's folder, so nobody has to change the mod to try one. Whatever
## it leaves out, leaves empty or gets wrong is shown in English. A translation is only data and may come from anybody.
## How to make one is in docs/translating.md.

const OWN := "user://scenario_box/translations"      # box/<language>.json for us, <id of a pack>/<language>.json for scenarios
const MOST := 1024 * 1024                            # bytes of a file
const MOST_LETTERS := 2000                           # of a text
const MOST_FILES := 100

var own := OWN
var folder := ""                  # text/ of the mod
var english := {}
var words := {}                   # always the same Dictionary, because the screens hold on to it
var now := "en"

var _back := {}                   # an English sentence of the game layer -> its key
var _shapes := []                 # the same for sentences with something filled in: [RegEx, key, names]


func setup(the_english: Dictionary, text_folder: String) -> void:
	english = the_english
	folder = text_folder
	words.clear()
	words.merge(english)
	_back = {}
	_shapes = []
	for key: String in english:
		if key.begins_with("why.") or key.begins_with("unit."):
			if english[key].contains("{"):
				_shapes.append(_shape(key))
			else:
				_back[english[key]] = key


## The languages there are: code -> its name in itself.
func all() -> Dictionary:
	var out := {"en": str(english.get("language.name", "English"))}
	for place in [folder, own.path_join("box")]:
		if DirAccess.dir_exists_absolute(place):
			for file in Array(DirAccess.get_files_at(place)).slice(0, MOST_FILES):
				var code: String = file.get_basename()
				if file.get_extension() == "json" and is_code(code) and code != "en":
					var name = read(place.path_join(file)).get("language.name")
					if name is String and name != "" or not out.has(code):
						out[code] = name.left(30) if name is String and name != "" else code
	return out


static func is_code(text) -> bool:
	return text is String and text.length() <= 12 and RegEx.create_from_string("^[a-z][a-z0-9_]*\\z").search(text) != null


## Whether there is one for the player: what they have set, or else what the game speaks. `locale` is such as "pt_BR".
func pick(set_to: String, locale: String) -> String:
	var there := all()
	if set_to != "auto" and there.has(set_to):
		return set_to
	for code in codes(locale):
		if there.has(code):
			return code
	return "en"


## "pt_BR" -> ["pt_br", "pt"]
static func codes(locale: String) -> Array:
	var whole := locale.to_lower().replace("-", "_").left(12)
	return [whole, whole.get_slice("_", 0)]


func use(code: String) -> void:
	now = code
	var made := english.duplicate()
	if code != "en":
		for place in [folder, own.path_join("box")]:
			var theirs := read(place.path_join(code + ".json"))
			for key in theirs:
				if english.has(key) and theirs[key] != "" and same_blanks(english[key], theirs[key]):
					made[key] = theirs[key]
	words.clear()
	words.merge(made)


## What the player has for a pack that doesn't speak their language itself, or {}. `id` is the name of its folder.
func for_pack(id: String, code: String) -> Dictionary:
	if id == "" or id.contains("/") or id.contains("\\") or id.begins_with(".") or not is_code(code):
		return {}
	return read(own.path_join(id).path_join(code + ".json"))


## The texts in a file, and nothing else that may be in it.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MOST:
		return {}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not json.data is Dictionary:
		return {}
	var out := {}
	for key in json.data:
		if json.data[key] is String and json.data[key].length() <= MOST_LETTERS:
			out[key] = json.data[key]
	return out


## Whether both have the same things to fill in, such as {count}. Otherwise a player would miss something.
static func same_blanks(a: String, b: String) -> bool:
	return _blanks(a) == _blanks(b)


static func _blanks(text: String) -> Array:
	var out := {}
	for found in RegEx.create_from_string("\\{[a-z_]+\\}").search_all(text):
		out[found.get_string()] = true
	var names := out.keys()
	names.sort()
	return names


## A sentence that comes in English from a part without a window, in the player's language. These parts write English into
## the log as well, so that others can help. Each sentence stands in text/en.json as "why.<something>". Others stay as they are.
func again(text) -> String:
	if not text is String:
		return ""
	if now == "en":
		return text
	if _back.has(text):
		return words[_back[text]]
	if text.length() <= MOST_LETTERS:
		for shape in _shapes:
			var found: RegExMatch = shape[0].search(text)
			if found != null:
				var values := {}
				for i in shape[2].size():
					values[shape[2][i]] = found.get_string(i + 1)
				return words[shape[1]].format(values)
	return text


func _shape(key: String) -> Array:
	var names := []
	var made := "^"
	var at := 0
	for found in RegEx.create_from_string("\\{([a-z_]+)\\}").search_all(english[key]):
		made += _as_it_is(english[key].substr(at, found.get_start() - at)) + "(.*)"
		names.append(found.get_string(1))
		at = found.get_end()
	return [RegEx.create_from_string(made + _as_it_is(english[key].substr(at)) + "$"), key, names]


static func _as_it_is(text: String) -> String:
	return RegEx.create_from_string("([^A-Za-z0-9 ])").sub(text, "\\$1", true)


## A file for whoever translates: every text of `from` in its order, with what `theirs` has already and "" for the rest.
## What isn't in `from` any more stays at the end. {"texts", "open": keys, "wrong": keys with other blanks, "old": keys}
static func sheet(from: Dictionary, theirs: Dictionary) -> Dictionary:
	var out := {"texts": {}, "open": [], "wrong": [], "old": []}
	for key in from:
		var has: String = theirs.get(key, "")
		out.texts[key] = has
		if has == "":
			out.open.append(key)
		elif not same_blanks(str(from[key]), has):
			out.wrong.append(key)
	for key in theirs:
		if not from.has(key):
			out.texts[key] = theirs[key]
			out.old.append(key)
	return out
