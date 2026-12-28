extends RefCounted
## A mission that is saved in the middle. The game saves the battle, and the story goes along inside of that save as one text,
## so the two always belong together. This file makes that text and reads it, and keeps a note beside each save for the page.
## It knows neither the game nor a window. A save can be old, damaged or somebody else's, so nothing in it is trusted.

const FOLDER := "user://scenario_box/saves"
const VERSION := 1             # raise it when the story engine can't go on with what an older one saved
const MOST := 16000000         # letters in a story
const MOST_NOTE := 1000000     # bytes in a note
const PLACES := 5              # saves of one scenario. Each can take some 25 MB
const MOST_LISTED := 1000      # notes that are looked at for the list of all saves
## Besides PARTS a story may have "above": what Gods Eye View remembers (`save` in gods_eye/mode.gd).
## What `start` said and a battle needs again.
const START := ["scenario", "seat", "campaign", "mission", "remember", "chosen", "gone"]
## What a maker may change in a scenario without making a save useless: only words, and what is worked out from them.
const ONLY_WORDS := ["title", "about", "briefing", "minutes", "tried_with", "sums", "told"]
const PARTS := {"engine": TYPE_DICTIONARY, "start": TYPE_DICTIONARY, "groups": TYPE_DICTIONARY, "orders": TYPE_DICTIONARY, "shells": TYPE_ARRAY,
	"falling": TYPE_ARRAY, "people": TYPE_DICTIONARY, "were": TYPE_DICTIONARY, "seen": TYPE_DICTIONARY, "said": TYPE_ARRAY,
	"clock": TYPE_FLOAT, "fog": TYPE_STRING, "id": TYPE_STRING, "title": TYPE_STRING, "print": TYPE_STRING}

var load_part: Callable
var folder := FOLDER


## The name of a place where a scenario is saved. Each has PLACES of them, `n` from 0. It is also what the game calls the save.
static func slot(id: String, scenario: String, n := 0) -> String:
	return ((id + "/" + scenario) if n == 0 else "%s/%s/save %d" % [id, scenario, n]).sha256_text().left(16)


## Every place that a scenario has.
static func slots(id: String, scenario: String) -> Array:
	return range(PLACES).map(func(n): return slot(id, scenario, n))


## A place for one more save, or "" if all are taken.
func free_slot(id: String, scenario: String) -> String:
	for one in slots(id, scenario):
		var place := folder.path_join(one)
		if not FileAccess.file_exists(place + ".json") and not DirAccess.dir_exists_absolute(place):
			return one
	return ""


# --- The story as a text -----------------------------------------------------------------------

## Keeps whole numbers whole, and also what JSON has no word for, such as INF and Vector3. Never an object.
static func to_text(story: Dictionary) -> String:
	return JSON.stringify(_endless(JSON.from_native(story), INF, "inf"), "", false, true)


# JSON has no word for "never". `from_native` gives every text a letter in front, so a plain "inf" can't be anything else.
static func _endless(x, from, to):
	if x is Dictionary:
		for k in x:
			x[k] = _endless(x[k], from, to)
	elif x is Array:
		for i in x.size():
			x[i] = _endless(x[i], from, to)
	elif typeof(x) == typeof(from) and x == from:
		return to
	return x


## {} if it can't be read or something is missing.
static func from_text(text: String) -> Dictionary:
	if text.length() > MOST:
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	var story = JSON.to_native(_endless(json.data, "inf", INF))
	if not story is Dictionary or not story.get("version") is int:
		return {}
	if story.version != VERSION or story.get("test") == true:
		return story
	if story.get("start") is Dictionary:
		_only_ours(story.start)
	return story if PARTS.keys().all(func(n): return typeof(story.get(n)) == PARTS[n]) and story.get("above", {}) is Dictionary and _is_start(story.start) else {}


# What `start` may say besides, such as other players or a pack, never comes out of a file.
static func _only_ours(start: Dictionary) -> void:
	for n in start.keys():
		if not n in START:
			start.erase(n)


static func _is_start(start: Dictionary) -> bool:
	return start.get("scenario") is String and ["seat", "campaign", "mission"].all(func(n): return start.get(n, "") is String) \
		and ["remember", "chosen", "gone"].all(func(n): return start.get(n, {}) is Dictionary)


## Why this story can't go on with this scenario, or "". `s` comes from `for_play`.
static func why_not(story: Dictionary, s: Dictionary) -> String:
	if story.is_empty():
		return "The story in this save can't be read."
	if story.get("test") == true:
		return "This battle was saved during a try from the editor, so its story wasn't saved."
	if story.version != VERSION:
		return "This was saved with another version of The Scenario Box, which kept the story in another way."
	if story["print"] != print_of(s):
		return "The scenario was changed after this was saved, so its story can't go on from there."
	return ""


## A fingerprint of everything that decides how a scenario goes on.
static func print_of(s: Dictionary) -> String:
	var kept := s.duplicate(true)
	for n in ONLY_WORDS:
		kept.erase(n)
	for talk in kept.get("talks", {}).values():
		for line in talk.get("lines", []):
			line.erase("seconds")
			line.erase("heard")
	return JSON.stringify(kept, "", true).sha256_text()


# --- The notes for the page --------------------------------------------------------------------

## What the page says about the saves of a scenario, without opening them: [{slot, start, print, clock, made}], the newest first.
func all_of(id: String, scenario: String) -> Array:
	return _sorted(slots(id, scenario).map(_note).filter(func(note): return note.get("start", {}).get("scenario") == scenario))


## The save in this place, if it is one of this scenario, or else {}.
func about(id: String, scenario: String, place: String) -> Dictionary:
	var found := all_of(id, scenario).filter(func(note): return note.slot == place)
	return found[0] if not found.is_empty() else {}


## Every save there is, also of scenarios that are gone.
func all() -> Array:
	return _sorted(Array(DirAccess.get_files_at(folder)).filter(func(f): return f.length() == 21 and f.ends_with(".json") and is_slot(f.left(16))) \
		.slice(0, MOST_LISTED).map(func(f): return _note(f.left(16))).filter(func(note): return not note.is_empty()))


static func is_slot(name_: String) -> bool:
	return name_.length() == 16 and name_.is_valid_hex_number()


static func _sorted(notes: Array) -> Array:
	notes.sort_custom(func(a, b): return a.made > b.made)
	return notes


## The bytes of a save on the disk.
func size_of(place: String) -> int:
	var out := 0
	for f in DirAccess.get_files_at(folder.path_join(place)):
		out += maxi(0, FileAccess.get_size(folder.path_join(place).path_join(f)))
	return out


func _note(one: String) -> Dictionary:
	var place := folder.path_join(one)
	var f := FileAccess.open(place + ".json", FileAccess.READ)
	if f == null or f.get_length() > MOST_NOTE or not has_battle(place):
		return {}
	var json := JSON.new()
	var note = json.data if json.parse(f.get_as_text()) == OK else null
	if not note is Dictionary or not note.get("start") is Dictionary or not note.get("print") is String or not note.get("version") is float:
		return {}
	if not note.start.get("scenario") is String or not ["clock", "made"].all(func(n): return note.get(n) is float and is_finite(note[n])):
		return {}
	_only_ours(note.start)
	note["slot"] = one
	for n in ["id", "title"]:              # older notes don't have them
		note[n] = note[n].left(200) if note.get(n) is String else ""
	return note if _is_start(note.start) else {}


static func has_battle(place: String) -> bool:
	return DirAccess.dir_exists_absolute(place) and Array(DirAccess.get_files_at(place)).any(func(f): return f.ends_with(".dsav"))


## Whether the scenario is still the one that was saved. `s` comes from `for_play`.
func fits(note: Dictionary, s: Dictionary) -> bool:
	return note.version == VERSION and note["print"] == print_of(s)


## Beside a battle that was just saved. False if it couldn't be written.
func write_note(id: String, story: Dictionary, place: String) -> bool:
	return load_part.call("format/writer.gd").new().save(folder.path_join(place + ".json"),
		{"version": VERSION, "id": id, "title": str(story.get("title", "")), "start": story.start, "print": story["print"], "clock": story.clock, "made": Time.get_unix_time_from_system()})


func forget_note(place: String) -> void:
	if is_slot(place):
		DirAccess.remove_absolute(folder.path_join(place + ".json"))
