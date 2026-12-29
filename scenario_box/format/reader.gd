extends RefCounted
# Reads a scenario pack from its folder. A pack comes from a stranger: only the kinds in DATA count, nothing goes
# through the engine's own loading, and no path may leave the folder.

const SOUNDS := ["ogg", "mp3", "wav", "qoa"]     # what can be heard. Whoever has to know asks here
const MEDIA := ["ogg", "mp3", "wav", "qoa", "png"]
const DATA := ["json", "ogg", "mp3", "wav", "qoa", "png"]
const PLAIN := ["txt", "md"]        # may lie in the folder, are never read
const LEFTOVERS := [".ds_store", "thumbs.db", "desktop.ini"]     # Windows and Mac put these there by themselves. Never read
const MOST_FILES := 2000
const MOST_DEEP := 6
const MOST_NESTED := 40     # lists and entries inside of each other in a file
const MOST_FOUND := 500
const MOST_SOUND := 20 * 1024 * 1024
const LEAST_GAIN := -24.0           # dB, in "clips"
const MOST_GAIN := 12.0
const MOST_PNG := 8 * 1024 * 1024
const MOST_PIXELS := 2048

var words_list := {}                # words.json
var folder := ""
var language := "en"
var pack := {}
var campaigns := {}
var scenarios := {}
var pieces := {}                    # reusable pieces of a map
var with_pieces := false            # read them, too. Only for the editor and the checks outside the game: a battle never needs them
var texts := {}                     # language -> key -> text
var extra := {}                     # key -> text: a translation from the player's own folder, which goes first
var absent := []                    # voices and pictures that may be missing: a player who got the pack from a host may not have them yet
var files := {}                     # path inside the pack -> size
var sums := {}                      # every sum of the scenarios as a tree, once the checker has read them
var found := []:                    # what is wrong: {level, file, where, text, near}
	set(list):
		found = list
		_wrong_files = {}

var stopped := false                # set by check_job.gd from outside: nobody waits for the outcome any more, so end soon

var _wrong_files := {}              # files with an error in `found`
var _listed := 0                    # files and folders seen
var _taken := 0                     # bytes of all .json files read
var _seconds := {}                  # sound -> its length
var _clips := {}                    # sound -> its entry in "clips", looked through
var _name := RegEx.create_from_string("^[a-z][a-z0-9_]*\\z")
var _path := RegEx.create_from_string("^[A-Za-z0-9_][A-Za-z0-9_ \\-]*(/[A-Za-z0-9_][A-Za-z0-9_ \\-]*)*\\.[a-z0-9]+\\z")
var _string := RegEx.create_from_string("\"[^\\\\\"]*+(?:\\\\.[^\\\\\"]*+)*+\"")
var _token := RegEx.create_from_string("\"[^\\\\\"]*+(?:\\\\.[^\\\\\"]*+)*+\"|[{}\\[\\],:]")


static func read_words(path: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


## Reads everything. False if the pack can't be used at all. What is wrong is in `found` either way.
func open(from: String) -> bool:
	folder = from.trim_suffix("/")
	pack = {}
	campaigns = {}
	scenarios = {}
	pieces = {}
	texts = {}
	files = {}
	_listed = 0
	_taken = 0
	_seconds = {}
	_clips = {}
	found = []
	if not DirAccess.dir_exists_absolute(folder):
		say("error", "", "", "There is no folder here: %s" % folder)
		return false
	_list("", 0)
	var data = _read("pack.json")
	if data == null:
		return false
	pack = data
	for lang in names_in(pack, "languages", "pack.json", ["en"]):
		var table = _read("text/%s.json" % lang)
		texts[lang] = table if table != null else {}
	language = main_language()
	for n in names_in(pack, "campaigns", "pack.json", []):
		var c = _read("campaigns/%s.json" % n)
		if c != null and c.get("missions") is Dictionary and c.missions.size() > limit("missions", 200):
			say("error", "campaigns/%s.json" % n, "missions", "There are %d missions, at most %d." % [c.missions.size(), limit("missions", 200)])
		elif c != null:
			campaigns[n] = c
	for n in names_in(pack, "scenarios", "pack.json", []):
		var s = _read("scenarios/%s.json" % n)
		if s != null:
			scenarios[n] = s
	var named := names_in(pack, "pieces", "pack.json", []) if with_pieces else []
	if named.size() > limit("pieces", 100):
		say("warning", "pack.json", "pieces", "There are more than %d pieces, and only the first %d are read." % [limit("pieces", 100), limit("pieces", 100)])
	for n in named.slice(0, limit("pieces", 100)):
		var p = _read("pieces/%s.json" % n)
		if p != null:
			pieces[n] = p
	_taken = 0                  # dry runs are read one by one, later
	return true


## `goes_on`: a mistake for the maker that keeps nobody from playing, such as a sound or picture that is missing.
func say(level: String, file: String, where: String, text: String, near := "", goes_on := false) -> void:
	if found.is_empty():
		_wrong_files = {}
	# Remarks can't push out mistakes: every file with an error keeps one, or it would count as good. A mistake that keeps nobody
	# from playing is like a remark here.
	var stops := level == "error" and not goes_on
	if found.size() >= MOST_FOUND and (not stops or _wrong_files.has(file)):
		return
	if stops:
		_wrong_files[file] = true
	var f := {"level": level, "file": file, "where": where, "text": text}
	if goes_on:
		f["goes_on"] = true
	if near != "":
		f["near"] = near
	found.append(f)


## The language that the maker writes in: the first one. Only there a text has to be.
func main_language() -> String:
	return texts.keys()[0] if not texts.is_empty() else "en"


## Under which key a text is looked up. One that stands in the scenario itself can be translated, too.
static func key_of(text: String) -> String:
	return text.substr(1) if text.begins_with("@") else "text:" + text


## A text of the pack in the player's language: "@bridge.title", or the words themselves.
func words(text) -> String:
	if not text is String:
		return ""
	var key := key_of(text)
	for table in [extra, texts.get(language, {})]:
		if table.get(key) is String and table[key] != "":
			return table[key]
	if text.begins_with("@"):
		for table in texts.values():
			if table.get(key) is String and table[key] != "":
				return table[key]
	return text


func is_name(text) -> bool:
	return text is String and text.length() <= limit("name_letters", 48) and _name.search(text) != null


## The id of a mod, as DefiladeSE knows it. Others than ours write them with large letters, too.
static func is_mod_id(text) -> bool:
	return text is String and text.length() <= 60 and RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9_.-]*\\z").search(text) != null


func limit(what: String, otherwise: int) -> int:
	return int(words_list.get("limits", {}).get(what, otherwise))


## The list of names under `key`, without the ones that aren't names.
func names_in(data: Dictionary, key: String, file: String, otherwise: Array) -> Array:
	var list = data.get(key, otherwise)
	if not list is Array:
		say("error", file, key, "This has to be a list.")
		return []
	var most := limit(key, 100)
	if list.size() > most and key != "pieces":          # those are only for the editor, which says so itself
		say("error", file, key, "There are %d %s, at most %d." % [list.size(), key, most])
	var good := []
	for n in list.slice(0, most + 1 if key == "pieces" else most):
		if not is_name(n):
			say("error", file, key, "%s isn't a name. Names are small letters, digits and _, and begin with a letter." % JSON.stringify(n))
		elif n in good:
			say("warning", file, key, "\"%s\" is in this list twice." % n)
		else:
			good.append(n)
	return good


static func is_sound(path) -> bool:
	return path is String and path.get_extension() in SOUNDS


static func is_media(path) -> bool:
	return path is String and path.get_extension() in MEDIA


## Whether a scenario may name this sound. Looks only at the list, as `has_file` does.
func has_sound(path) -> bool:
	return is_sound(path) and files.has(path)


## Whether a scenario may name this file. Looks only at the text and the list made in open(), never at the disk.
func has_file(path, ending: String) -> bool:
	return path is String and path.get_extension() == ending and files.has(path)


func bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(folder.path_join(path)) if files.has(path) else PackedByteArray()


## How long a sound of the pack is heard, in seconds: without the silence that its entry in "clips" cuts off. 0 if it can't be told.
func sound_seconds(path) -> float:
	if not has_sound(path):
		return 0.0
	var all := whole_seconds(path)
	var c := clip(path)
	return maxf(0.0, minf(all, c.get("to", all)) - c.get("from", 0.0))


## How long the file itself is. Many lines may name one, so it is looked at once.
func whole_seconds(path: String) -> float:
	if not path.get_extension() in SOUNDS or not files.has(path):
		return 0.0
	if not _seconds.has(path):
		match path.get_extension():
			"ogg": _seconds[path] = _length_of(FileAccess.open(folder.path_join(path), FileAccess.READ))
			"mp3": _seconds[path] = _mp3_seconds(bytes(path))
			"wav": _seconds[path] = _wav_seconds(FileAccess.open(folder.path_join(path), FileAccess.READ))
			"qoa": _seconds[path] = _qoa_seconds(FileAccess.open(folder.path_join(path), FileAccess.READ))
	return _seconds[path]


## What pack.json says about a sound, as far as it makes sense: {"gain": dB, "from": seconds, "to": seconds}, all optional.
func clip(path: String) -> Dictionary:
	var all = pack.get("clips")
	var c = all.get(path) if all is Dictionary else null
	if not c is Dictionary or c.is_empty() or not files.has(path):
		return {}
	if not _clips.has(path):
		_clips[path] = clip_from(c, whole_seconds(path))
	return _clips[path]


## After its entry was changed in `pack`.
func forget_clip(path: String) -> void:
	_clips.erase(path)


## The entry without what is wrong in it.
static func clip_from(c: Dictionary, seconds: float) -> Dictionary:
	var out := {}
	for key in ["gain", "from", "to"]:
		var x = c.get(key)
		if (x is float or x is int) and is_finite(x):
			out[key] = float(x)
	if out.has("gain"):
		out.gain = clampf(out.gain, LEAST_GAIN, MOST_GAIN)
	# At least a tenth of a second has to be left.
	if out.get("from", 0.0) < 0.0 or out.get("to", seconds) > seconds + 0.05 or out.get("to", seconds) - out.get("from", 0.0) < 0.1:
		out.erase("from")
		out.erase("to")
	return out


# The pieces of an .mp3 are counted, because what it says itself may be wrong. media.gd looks closer before it is played.
static func _mp3_seconds(b: PackedByteArray) -> float:
	const SPEEDS := [[0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0], [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0]]
	var at := 0
	if b.size() > 10 and b.slice(0, 3).get_string_from_ascii() == "ID3":
		at = 10 + ((b[6] & 127) << 21 | (b[7] & 127) << 14 | (b[8] & 127) << 7 | b[9] & 127) + (10 if b[5] & 16 else 0)
	var out := 0.0
	var lost := 0
	while at >= 0 and at + 4 <= b.size() and lost < 4096:
		var kind := b[at + 1] >> 3 & 3
		var third := b[at + 2]
		var kbit: int = SPEEDS[0 if kind == 3 else 1][third >> 4]
		if b[at] != 0xff or b[at + 1] & 0xe6 != 0xe2 or kind == 1 or kbit == 0 or third & 0x0c == 0x0c:
			at = b.find(0xff, at + 1)
			lost += 1
			continue
		var rate: int = [44100, 48000, 32000][third >> 2 & 3] >> [2, 0, 1, 0][kind]
		var many := 1152 if kind == 3 else 576
		at += many * 125 * kbit / rate + (third >> 1 & 1)
		if at <= b.size():
			out += float(many) / rate
	# The first piece often only counts the others, and there is a little silence in front and behind.
	return minf(out, 3600.0) if out > 0.1 else 0.0


static func _wav_seconds(f: FileAccess) -> float:
	if f == null or f.get_length() < 44 or f.get_buffer(4).get_string_from_ascii() != "RIFF":
		return 0.0
	f.seek(8)
	if f.get_buffer(4).get_string_from_ascii() != "WAVE":
		return 0.0
	var a_second := 0
	for i in 100:
		var name_ := f.get_32()
		var size := f.get_32()
		var here := f.get_position()
		if f.eof_reached() or name_ == 0x20746d66 and size < 16:
			return 0.0
		if name_ == 0x20746d66:
			f.get_16()
			var channels := f.get_16()
			var rate := f.get_32()
			f.seek(here + 14)
			a_second = channels * rate * f.get_16() / 8
		elif name_ == 0x61746164:
			return minf(float(mini(size, f.get_length() - here)) / a_second, 3600.0) if a_second >= 8000 else 0.0
		f.seek(mini(here + size + (size & 1), f.get_length()))
	return 0.0


# As many samples as it says, but never more than its size can hold.
static func _qoa_seconds(f: FileAccess) -> float:
	var b := f.get_buffer(16) if f != null else PackedByteArray()
	if b.size() < 16 or b.slice(0, 4).get_string_from_ascii() != "qoaf":
		return 0.0
	var rate := b[9] << 16 | b[10] << 8 | b[11]
	var count := mini(b[4] << 24 | b[5] << 16 | b[6] << 8 | b[7], f.get_length() * 5 / 2 / maxi(b[8], 1))
	return minf(float(count) / rate, 3600.0) if rate >= 8000 else 0.0


static func _length_of(f: FileAccess) -> float:
	if f == null:
		return 0.0
	var b := f.get_buffer(58)
	if b.size() < 58 or b.slice(0, 4).get_string_from_ascii() != "OggS" or b.slice(29, 35).get_string_from_ascii() != "vorbis":
		return 0.0
	var rate := b.decode_u32(40)
	f.seek(maxi(0, f.get_length() - 70000))
	b = f.get_buffer(70000)
	for i in range(b.size() - 14, -1, -1):
		if b[i] == 79 and b[i + 1] == 103 and b[i + 2] == 103 and b[i + 3] == 83:
			var samples := b.decode_s64(i + 6)
			return clampf(float(samples) / rate, 0.0, 3600.0) if rate >= 8000 and samples > 0 else 0.0
	return 0.0


## Width and height of a .png from its header, before anything is unpacked.
func png_size(path: String) -> Vector2i:
	var f := FileAccess.open(folder.path_join(path), FileAccess.READ) if has_file(path, "png") else null
	var b := f.get_buffer(24) if f != null else PackedByteArray()
	if b.size() < 24 or b.slice(12, 16).get_string_from_ascii() != "IHDR":
		return Vector2i.ZERO
	var at := func(i: int) -> int: return b[i] << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3]
	return Vector2i(at.call(16), at.call(20))


## The ready-made steps of the Box that this scenario uses. One of its own with the same name goes before.
func ready_steps(s: Dictionary) -> Dictionary:
	var ready: Dictionary = words_list.get("ready", {}).get("own_steps", {})
	var own: Dictionary = s.own_steps if s.get("own_steps") is Dictionary else {}
	var out := {}
	var todo := [s.get("events"), own]
	while not todo.is_empty():
		var x = todo.pop_back()
		if x is Dictionary:
			var used = x.get("use")
			if used is String and ready.has(used) and not own.has(used):
				out[used] = ready[used]
			todo.append_array(x.values())
		elif x is Array:
			todo.append_array(x)
	return out


## A scenario as the story engine takes it: with its people, remembered values and the length of every line.
## Only for a scenario in which the checker found no errors. `before` is what a campaign brings along from the missions
## before: "remember" with its values, and "gone" with the people who died, each with "gone" or "replaced". It can also have
## "chosen" with the difficulty, for the briefing.
func for_play(scenario: String, campaign := "", before := {}) -> Dictionary:
	if not scenarios.has(scenario):
		return {}
	var s: Dictionary = scenarios[scenario].duplicate(true)
	s["name"] = scenario
	for seat in s.get("seats", {}).values():
		if not seat.has("side"):
			seat["side"] = ""            # only from above, on no side. So nobody after this has to ask whether it is there
	var people: Dictionary = pack.get("people", {}).duplicate(true)
	people.merge(s.get("people", {}), true)
	s["people"] = people
	s["own_steps"] = ready_steps(s).duplicate(true).merged(s.get("own_steps", {}))
	s["unit_types"] = unit_types(s)
	s["sums"] = sums
	s["levels"] = levels(s)
	s["values"] = s.get("values", {}).merged({"difficulty": difficulty_value()}, true)
	s.erase("desk")
	s["told"] = _told()
	s["remember"] = {}
	for n in campaigns:
		if n == campaign or (campaign == "" and _uses(campaigns[n], scenario)):
			s["remember"].merge(campaigns[n].get("remember", {}).duplicate(true))
	_without(s, before.get("gone", {}))
	if s.has("briefing"):
		var known := {}
		for values in [s.get("values", {}), s["remember"]]:
			for v in values:
				known[v] = values[v].get("start")
		known.merge(before.get("remember", {}), true)
		var level = before.get("chosen", {}).get("difficulty")
		if level is String and s["levels"].has(level):
			known["difficulty"] = level
			s["level"] = level                     # for the sketch and "You lead" (library.is_there)
		s["briefing"] = s.briefing.filter(func(b): return not b.has("if") or fits(b["if"], known))
	for t in s.get("talks", {}).values():
		for line in t.get("lines", []):
			line["heard"] = talking_of(line, people.get(line.get("who")), s)
			line["seconds"] = line_seconds(line)
	for line in s.get("briefing", []):
		if line.has("say"):
			line["heard"] = talking_of(line, people.get(line.get("who")), s)
	for n in s.get("sounds", {}):
		s.sounds[n] = whole_sound(s.sounds[n], words_list.get("sound_kinds", {}).get("of", {}))
	var units := units_for(s["unit_types"])
	for g in s.get("groups", {}).values():
		g["counted_in"] = "vehicles" if _only_vehicles(g, units) and own_men(g, people).is_empty() else "men"
	return s


## The texts of all languages that have a value in them, as "@key" -> names of values. The engine sends those along.
func _told() -> Dictionary:
	var in_braces := RegEx.create_from_string("\\{([a-z][a-z0-9_]*)(:time)?\\}")
	var out := {}
	for table in texts.values():
		for key in table:
			if not out.has("@" + key):
				out["@" + key] = []
			if table[key] is String and table[key].contains("{"):
				for found in in_braces.search_all(table[key]):
					if not found.get_string(1) in out["@" + key]:
						out["@" + key].append(found.get_string(1))
	return out


## Takes people out who died in an earlier mission. The engine counts them as dead, and a group of nobody else isn't there.
static func _without(s: Dictionary, gone: Dictionary) -> void:
	for p in s.people:
		s.people[p].erase("gone")            # a file can't say so
		if gone.has(p):
			s.people[p]["gone"] = true
	for g in s.get("groups", {}).values():
		g.erase("left_out")
		for p in g.get("people", []).filter(func(x): return gone.has(x) and s.people.has(x)):
			g.people.erase(p)
			if gone[p] == "replaced" and s.people[p].has("class"):
				g["units"] = g.get("units", []) + ["%s:1" % s.people[p]["class"]]
			elif s.people[p].has("class") and g.people.is_empty() and g.get("units", []).is_empty():
				g["left_out"] = true


## A question about one value, like the condition `value`, but asked outside of a battle: by the ways of a campaign and in briefings.
static func fits(asked: Dictionary, values: Dictionary) -> bool:
	var value = values.get(str(asked.get("value", "")))
	if asked.has("equals"):
		# A sum in a scenario gives 3, and the file says 3.0.
		if [value, asked.equals].all(func(x): return x is float or x is int):
			return is_equal_approx(value, asked.equals)
		return str(value) == str(asked.equals) if typeof(value) != typeof(asked.equals) else value == asked.equals
	if asked.has("at_least") or asked.has("at_most"):
		if not [asked.get("at_least", 0.0), asked.get("at_most", 0.0)].all(func(x): return x is float or x is int):
			return false
		return (value is float or value is int) and value >= float(asked.get("at_least", -INF)) and value <= float(asked.get("at_most", INF))
	return value is bool and value


## How difficult a scenario can be, finished: level -> {"ours": {field: percent}, "theirs": {...}}. What the scenario
## doesn't say about a level is as in words.json. Empty if there is only one level: because the scenario says so, or
## because people lead both sides, where it would help one against the other.
func levels(s: Dictionary) -> Dictionary:
	var own = s.get("difficulty", {})
	var led: int = s.sides.values().filter(func(x): return x is Dictionary and str(x.get("led_by")) == "players").size() if s.get("sides") is Dictionary else 0
	if not own is Dictionary or led > 1:
		return {}
	var about: Dictionary = words_list.get("difficulty", {})
	var out := {}
	for level in about.get("levels", {}):
		out[level] = own[level] if own.get(level) is Dictionary else about.usual.get(level, {})
	return out


## What the maker says about the levels, in the player's language: level -> sentence. A level without one isn't there.
func levels_say(s: Dictionary) -> Dictionary:
	var own = s.difficulty.get("says") if s.get("difficulty") is Dictionary else null
	var out := {}
	for level in levels(s) if own is Dictionary else {}:
		var text := words(own.get(level)).strip_edges()
		if text != "":
			out[level] = text.left(limit("level_letters", 90))
	return out


## The level that is chosen until the player picks another one for this scenario, "" if it is the one picked last anywhere.
func begins_on(s: Dictionary) -> String:
	var to = s.difficulty.get("begins") if s.get("difficulty") is Dictionary else null
	return to if to is String and levels(s).has(to) else ""


## What every scenario has among its values without saying so.
func difficulty_value() -> Dictionary:
	return {"type": "word", "of": words_list.get("difficulty", {}).get("levels", {}).keys(), "start": "normal"}


## How a line is heard: `voices` (its recording), `noises`, `mixed` (noises where there is no recording) or `text`. The line says
## it, or else whoever speaks, or else the scenario. Each may be anything, because the editor asks about damaged ones, too.
static func talking_of(line: Variant, person: Variant = null, scenario: Variant = null) -> String:
	for one in [line, person, scenario]:
		if one is Dictionary and one.get("talking") is String and one.talking in ["voices", "noises", "mixed", "text"]:
			return one.talking
	return "voices"


## An entry of `sounds` with all that its `kind` fills in. One without a kind stays as it is. The entry may be anything, because the
## editor asks about damaged ones, too.
static func whole_sound(entry: Variant, kinds: Dictionary) -> Variant:
	var kind: Variant = kinds.get(entry.get("kind")) if entry is Dictionary and entry.get("kind") is String else null
	if not kind is Dictionary:
		return entry
	var out: Dictionary = entry.duplicate(true)
	for key in ["loudness", "reach", "vary", "carries"]:
		if not out.has(key):
			out[key] = kind[key]
	if not out.has("one"):
		out["one"] = not out.get("shuffle", false)
	return out


## Whether a recording of this line would be played. A line of `for_play` has what counts for it in `heard`.
static func wants_recording(line: Variant, person: Variant = null, scenario: Variant = null) -> bool:
	return talking_of(line, person, scenario) in ["voices", "mixed"]


## How long a line stays: its voice, or the longest of its texts, so that nobody's language is cut short.
func line_seconds(line: Dictionary) -> float:
	var voice := sound_seconds(line["voice"]) if line.get("voice") is String and line.get("heard", "voices") in ["voices", "mixed"] else 0.0
	if voice > 0.0:
		return voice + 0.3
	var say_ = line.get("say", "")
	var letters: int = letters_of(say_) if not say_.begins_with("@") else 0
	for table in texts.values() + [extra]:
		var t = table.get(key_of(say_))
		if t is String:
			letters = maxi(letters, letters_of(t))
	return seconds_for(letters)


## How many letters there are to read. A Chinese, Japanese or Korean sign takes as long as two, or such a line would be gone too soon.
static func letters_of(text: String) -> int:
	if text.to_utf8_buffer().size() < text.length() * 2:
		return text.length()             # most texts, without a look at each letter
	var signs := 0
	for i in text.length():
		signs += int(text.unicode_at(i) >= 0x3040 and text.unicode_at(i) <= 0xD7FF)
	return text.length() + signs


## How long so many letters stay.
static func seconds_for(letters: int) -> float:
	return snappedf(1.5 + 0.06 * letters, 0.01)


func _uses(campaign: Dictionary, scenario: String) -> bool:
	if not campaign.get("missions") is Dictionary:
		return false
	for m in campaign.missions.values():
		if m is Dictionary and m.get("scenario") is String and m.scenario == scenario:
			return true
	return false


## The names of what the campaigns with this scenario remember.
func remembered(scenario: String) -> Array:
	var names := {}
	for c in campaigns.values():
		if _uses(c, scenario) and c.get("remember") is Dictionary:
			names.merge(c.remember)
	return names.keys()


## The unit types a scenario can use, finished: nobody else has to follow "from". Those with a mistake that matters
## are left out, because the checker asks too. In each: "unit" (the word it began with), "vehicle", "says",
## "men" (how many a whole one has), "roles" if its men were chosen, and what it changes, under "with".
func unit_types(s: Dictionary) -> Dictionary:
	var all := {}
	for part in [pack.get("unit_types"), s.get("unit_types")]:
		if part is Dictionary:
			all.merge(part, true)
	if all.size() > limit("unit_types", 60):      # the checker says so. Following them all could take minutes
		return {}
	var about: Dictionary = words_list.get("unit_types", {})
	var units: Dictionary = words_list.get("units", {})
	var out := {}
	for n in all:
		var chain := []
		var at = n
		while at is String and not units.has(at) and all.get(at) is Dictionary and chain.size() < about.get("deep", 8):
			chain.push_front(all[at])
			at = all[at].get("from")
		if not at is String or not units.has(at) or units.has(n):
			continue
		var unit: Dictionary = units[at]
		var with := {}
		# "pair": the first man never comes alone
		var full := {"unit": at, "pair": unit.get("pair", false), "vehicle": unit.get("vehicle", false), "says": unit.says, "men": int(unit.get("men", 1)), "with": with}
		for step in chain:
			if step.get("name") is String:
				full.says = step.name
			for f in about.get("fields", {}):
				if step.has(f):
					with[f] = step[f]
		if with.get("men") is Array and not full.vehicle:
			full["roles"] = with.men
			full.men = 0
			for role in with.men:
				full.men += int(about.roles[role].men) if role is String and about.roles.has(role) else 1
			full.pair = not with.men.is_empty() and with.men[0] is String and about.roles.get(with.men[0], {}).get("men", 1) > 1
		with.erase("men")
		out[n] = full
	return out


## The people of a group who bring a man of their own, because they have a "class". The others are among the men of its units.
static func own_men(group: Dictionary, people: Dictionary) -> Array:
	var all = group.get("people")
	return all.filter(func(p): return p is String and people.get(p) is Dictionary and people[p].has("class")) if all is Array else []


## Every word a group may have under "units", with what `unit_types` gave.
func units_for(types: Dictionary) -> Dictionary:
	var out: Dictionary = types.duplicate()
	out.merge(words_list.get("units", {}), true)
	return out


func _only_vehicles(group: Dictionary, units: Dictionary) -> bool:
	for u in group.get("units", []):
		if not units.get(String(u).get_slice(":", 0), {}).get("vehicle", false):
			return false
	return true


func _list(inside: String, deep: int) -> void:
	var here := folder if inside == "" else folder + "/" + inside
	var dir := DirAccess.open(here)
	if dir == null:
		say("error", inside, "", "This folder can't be read.")
		return
	dir.include_hidden = true
	for n in dir.get_directories():
		var path := n if inside == "" else inside + "/" + n
		if _one_too_many(path):
			return
		if dir.is_link(n):
			say("error", path, "", "A pack may not hold links to other places.")
		elif deep >= MOST_DEEP:
			say("error", path, "", "The folders are nested too deeply.")
		else:
			_list(path, deep + 1)
	for n in dir.get_files():
		var path := n if inside == "" else inside + "/" + n
		var kind := n.get_extension().to_lower()
		if _one_too_many(path):
			return
		if dir.is_link(n):
			say("error", path, "", "A pack may not hold links to other places.")
		elif kind in PLAIN or n == "LICENSE" or n.to_lower() in LEFTOVERS or n.begins_with("._"):
			continue
		elif not kind in DATA:
			say("error", path, "", "A scenario pack holds only data: .json, .ogg, .mp3, .wav, .qoa and .png. This kind of file isn't allowed.")
		elif _path.search(path) == null:
			say("error", path, "", "File names here may only have letters, digits, _, - and spaces, and the ending in small letters.")
		else:
			var f := FileAccess.open(here + "/" + n, FileAccess.READ)
			var size := f.get_length() if f != null else 0
			var most: int = {"json": limit("file_kb", 2048) * 1024, "png": MOST_PNG}.get(kind, MOST_SOUND)
			if size > most:
				say("error", path, "", "This file is too large: %d KB, at most %d." % [size / 1024, most / 1024])
			else:
				files[path] = size


func _one_too_many(path: String) -> bool:
	_listed += 1
	if _listed == MOST_FILES + 1:
		say("error", path, "", "There are more than %d files and folders." % MOST_FILES)
	return _listed > MOST_FILES or stopped


func _read(path: String):
	if stopped:
		return null
	if not files.has(path):
		if not found.any(func(f): return f.file == path):
			say("error", path, "", "This file is missing.")
		return null
	_taken += files[path]
	if _taken > limit("pack_kb", 8192) * 1024:
		say("error", path, "", "The .json files of this pack are too large together: more than %d KB." % limit("pack_kb", 8192))
		return null
	return parse(path, bytes(path).get_string_from_utf8())


## A text with JSON in it as named entries, or null. What is wrong with it goes to `found`, under the name `path`.
func parse(path: String, text: String):
	text = text.trim_prefix("\ufeff")
	if text.strip_edges() == "":
		say("error", path, "", "This file is empty, or not saved as UTF-8 text.")
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		say("error", path, "line %d" % (json.get_error_line() + 1), "This isn't valid JSON: %s" % json.get_error_message())
		return null
	# Looking at every sign of a big file takes longer than all the rest, so only if something doesn't add up.
	if _entries_in(json.data, 1) != _string.sub(text, "", true).count(":") and not _nesting_is_fine(path, text):         # only now: in a text without an end, looking for one from every quote would take hours
		return null
	if not json.data is Dictionary:
		say("error", path, "", "The file has to begin with { and hold named entries.")
		return null
	return json.data


# How many named entries there are, or -1 if it is nested deeper than `_nesting_is_fine` allows.
static func _entries_in(x, deep: int) -> int:
	if deep > MOST_NESTED:
		return -1
	var sum: int = x.size() if x is Dictionary else 0
	for v in x.values() if x is Dictionary else x if x is Array else []:
		if v is Dictionary or v is Array:
			var more := _entries_in(v, deep + 1)
			if more < 0:
				return -1
			sum += more
	return sum


# The JSON reader keeps the last of two entries with one name and says nothing, so an event could vanish.
func _nesting_is_fine(path: String, text: String) -> bool:
	var open := []          # for each level: null for a list, or its names so far
	var before := ""
	var line := 1
	var counted := 0        # up to here
	var twice := 0
	for m in _token.search_all(text):
		var t := m.get_string()
		match t:
			"{":
				if stopped:
					return false
				open.append({})
			"[":
				open.append(null)
			"}", "]":
				open.pop_back()
			":":
				if before.begins_with("\"") and not open.is_empty() and open.back() is Dictionary:
					if open.back().has(before):
						line += text.count("\n", counted, m.get_start()) if m.get_start() > counted else 0
						counted = m.get_start()
						say("error", path, "line %d" % line, "The entry %s is here twice, and only one of them would count." % before.left(60))
						twice += 1
						if twice == 20:
							return true
					open.back()[before] = true
		if open.size() > MOST_NESTED:
			say("error", path, "", "This is nested too deeply.")
			return false
		before = t
	return true
