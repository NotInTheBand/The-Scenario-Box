extends RefCounted
## What is sent when a player hasn't got the host's scenario: a list of files with sizes and fingerprints.
## `list_of` makes it on the host. `why_not` judges one that came from another computer, and trusts nothing in it.

const FORMAT := 1
const FOLDERS := ["campaigns", "scenarios", "text"]     # .json only. Unit types and people are inside these files
const MOST_DATA_FILES := 200
const MOST_MEDIA_FILES := 300
const MOST_DATA := 4 * 1024 * 1024          # all .json together
const MOST_MEDIA := 64 * 1024 * 1024        # all voices, music and pictures together: about five and a half minutes for one player
# A song of five minutes with 320 kbit/s has 12 MB. It comes after everything smaller, and nobody has to wait for it.
const MEDIA := ["ogg", "mp3", "wav", "qoa", "png"]     # as in reader.gd
const MOST_OF := {"json": 2 * 1024 * 1024, "ogg": 12 * 1024 * 1024, "mp3": 12 * 1024 * 1024, "wav": 12 * 1024 * 1024, "qoa": 12 * 1024 * 1024, "png": 2 * 1024 * 1024}
const MOST_LETTERS := 100                   # of a path
const UNSEEN := [0xad, 0x61c, 0x115f, 0x1160, 0x17b4, 0x17b5, 0x180e, 0x2800, 0x3164, 0xffa0]     # letters that look like nothing
const TAKEN := ["con", "prn", "aux", "nul", "com0", "com1", "com2", "com3", "com4", "com5", "com6", "com7", "com8", "com9",
	"lpt0", "lpt1", "lpt2", "lpt3", "lpt4", "lpt5", "lpt6", "lpt7", "lpt8", "lpt9"]     # Windows keeps these names for devices

static var _name := RegEx.create_from_string("^[a-z][a-z0-9_]{0,47}\\z")
static var _part := RegEx.create_from_string("^[A-Za-z0-9_]([A-Za-z0-9_ \\-]*[A-Za-z0-9_\\-])?\\z")
static var _hash := RegEx.create_from_string("^[0-9a-f]{64}\\z")
static var _version := RegEx.create_from_string("^[0-9A-Za-z.+\\-]{0,24}\\z")


## The parcel for one scenario of an open pack: all of its .json, and the voices, music and pictures this scenario names, apart
## from those in `left_out`.
static func list_of(reader, scenario: String) -> Dictionary:
	var mod = JSON.parse_string(reader.bytes("mod.json").get_string_from_utf8()) if reader.files.has("mod.json") else {}
	if not mod is Dictionary:
		mod = {}
	var needs := []
	if mod.get("depends") is Array:
		needs = mod.depends.filter(func(x): return is_name(x) and x != "scenario_box")
	var named := {}
	_media_in(reader.scenarios.get(scenario, {}), named)
	_media_in(reader.pack.get("people", {}), named)
	var files := []
	var without := left_out(reader, scenario)
	var paths: Array = reader.files.keys()
	paths.sort()
	for path in paths:
		if path == "mod.json" or path in without or not (_is_data(path) or named.has(path)):
			continue
		var b: PackedByteArray = reader.bytes(path)
		files.append([path, b.size(), _sha(b)])
	var p := {
		"parcel": FORMAT, "id": reader.folder.get_file(), "scenario": scenario, "title": shown(reader.words(reader.scenarios.get(scenario, {}).get("title", scenario)), 80),
		"version": mod.version if mod.get("version") is String and _version.search(mod.version) else "", "needs": needs, "files": files}
	p["print"] = fingerprint(p)
	return p


## Voices, music and pictures of this scenario that aren't sent, because they are too large: each that is so by itself, and then the
## largest until the rest fits. A match works without them, so one long song keeps nobody from getting the scenario.
static func left_out(reader, scenario: String) -> Array:
	var rest := media_named(reader, scenario).filter(func(path: String) -> bool: return reader.files.has(path) and path.get_extension() in MEDIA)
	# By name among those of one size, so that they are the same ones each time.
	rest.sort_custom(func(a: String, b: String) -> bool: return reader.files[a] > reader.files[b] or reader.files[a] == reader.files[b] and a < b)
	var out := rest.filter(func(path: String) -> bool: return reader.files[path] > MOST_OF[path.get_extension()])
	rest = rest.filter(func(path: String) -> bool: return not path in out)
	var sum: int = rest.reduce(func(all: int, path: String) -> int: return all + int(reader.files[path]), 0)
	while sum > MOST_MEDIA or rest.size() > MOST_MEDIA_FILES:
		var largest: String = rest.pop_front()
		sum -= int(reader.files[largest])
		out.append(largest)
	return out


## Why the host can't send this parcel, or "". `reader`: the open pack it was made from.
static func why_not_send(reader, p: Dictionary) -> String:
	if reader.pack.get("sending") is String and reader.pack.sending == "no":
		return "its maker doesn't want it to be sent"
	# The receiver's checker would miss a file that isn't on the list.
	var named := {}
	_media_in(reader.scenarios.get(p.scenario, {}), named, "")
	_media_in(reader.pack.get("people", {}), named, "")
	for path in named:
		if reader.files.has(path) and path.get_extension() in MEDIA and not path.begins_with("media/"):
			return "%s isn't in the folder \"media\"" % path
	return why_not(p)


## One fingerprint for everything that has to be the same in a match. Voices and pictures aren't in it: a player
## without them reads the text instead, and the host alone decides how long a line stays.
static func fingerprint(p: Dictionary) -> String:
	var lines := ["scenario box parcel %d" % FORMAT, p.id, ",".join(p.needs)]
	for f in p.files:
		if f[0].get_extension() == "json":
			lines.append("%s %d %s" % [f[0], f[1], f[2]])
	return "\n".join(lines).sha256_text()


## Why a parcel from another computer isn't taken, or "".
static func why_not(p) -> String:
	if not p is Dictionary:
		return "the list is damaged"
	if not _is(p.get("parcel"), FORMAT):
		return "it comes from another version of The Scenario Box"
	for key in ["id", "scenario"]:
		if not is_name(p.get(key)):
			return "its name isn't allowed"
	if not p.get("title") is String or p.title.length() > 80 or not p.get("version") is String or _version.search(p.version) == null:
		return "its title or version isn't allowed"
	if not p.get("print") is String or _hash.search(p.print) == null:
		return "its fingerprint is damaged"
	if not p.get("needs") is Array or p.needs.size() > 20 or not p.needs.all(is_name):
		return "its list of mods is damaged"
	if not p.get("files") is Array or p.files.size() > MOST_DATA_FILES + MOST_MEDIA_FILES:
		return "it has too many files"
	var seen := {}
	var data := 0
	var media := 0
	var count := 0
	for f in p.files:
		if not f is Array or f.size() != 3 or not f[0] is String or not (f[1] is float or f[1] is int) or not f[2] is String or _hash.search(f[2]) == null:
			return "its list of files is damaged"
		if not may_be_called(f[0]):
			return "it holds a file that isn't allowed"
		var low: String = f[0].to_lower()       # Windows takes A.json and a.json for the same file
		if seen.has(low):
			return "it holds a file twice"
		seen[low] = true
		var kind: String = f[0].get_extension()
		if f[1] != int(f[1]) or f[1] < 1 or f[1] > MOST_OF[kind]:
			return "a file in it is too large or empty"
		if kind == "json":
			data += int(f[1])
			count += 1
		else:
			media += int(f[1])
	if count > MOST_DATA_FILES or data > MOST_DATA or media > MOST_MEDIA:
		return "it is too large"
	if not seen.has("pack.json") or not seen.has(("scenarios/%s.json" % p.scenario)):
		return "the scenario isn't in it"
	if fingerprint(p) != p.print:
		return "its fingerprint doesn't fit its files"
	return ""


static func may_be_called(path: String) -> bool:
	if path.length() > MOST_LETTERS:
		return false
	if not (_is_data(path) or path.begins_with("media/") and path.count("/") <= 3 and path.get_extension() in MEDIA):
		return false
	var parts: PackedStringArray = path.get_basename().split("/")
	for part in parts:
		if _part.search(part) == null or part.to_lower().strip_edges() in TAKEN:
			return false
	return true


static func is_name(x) -> bool:
	return x is String and _name.search(x) != null and not x in TAKEN


static func bytes_of(p: Dictionary, media: bool) -> int:
	var sum := 0
	for f in p.files:
		if (f[0].get_extension() != "json") == media:
			sum += int(f[1])
	return sum


static func _is_data(path: String) -> bool:
	return path == "pack.json" or path.get_extension() == "json" and path.count("/") == 1 and path.get_slice("/", 0) in FOLDERS


static func _media_in(x, named: Dictionary, under := "media/") -> void:
	if x is Dictionary:
		for v in x.values():
			_media_in(v, named, under)
	elif x is Array:
		for v in x:
			_media_in(v, named, under)
	elif x is String and x.begins_with(under):
		named[x] = true


## Every voice and picture that this scenario names, there or not.
static func media_named(reader, scenario: String) -> Array:
	var named := {}
	_media_in(reader.scenarios.get(scenario, {}), named)
	_media_in(reader.pack.get("people", {}), named)
	return named.keys()


static func _is(x, n: int) -> bool:
	return (x is float or x is int) and x == n


# A sign that sits on top of the letter before it.
static func _is_accent(n: int) -> bool:
	return n >= 0x300 and (n < 0x370 or n >= 0x1ab0 and n < 0x1b00 or n >= 0x1dc0 and n < 0x1e00 or n >= 0x20d0 and n < 0x2100 or n >= 0xfe20 and n < 0xfe30)


## Text from another computer, fit to be shown: no control signs, none that turn the direction of writing, none that
## nobody can see, not too long.
static func shown(text: String, most: int) -> String:
	var out := ""
	for c in text.left(most * 2):
		var n := c.unicode_at(0)
		if n < 32 or (n >= 127 and n < 0xa0) or (n >= 0x200b and n <= 0x200f) or (n >= 0x2028 and n <= 0x202e) or (n >= 0x2060 and n <= 0x206f) or n == 0xfeff \
				or n >= 0xe0000 and n < 0xe1000 or n in UNSEEN:
			continue
		if _is_accent(n) and out.length() > 1 and _is_accent(out.unicode_at(out.length() - 1)) and _is_accent(out.unicode_at(out.length() - 2)):
			continue                 # a pile of them would cover the lines above
		out += " " if n >= 0x2000 and n <= 0x200a or n == 0xa0 or n == 0x3000 else c
	return out.strip_edges().left(most)


static func _sha(b: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	if not b.is_empty():
		h.update(b)
	return h.finish().hex_encode()
