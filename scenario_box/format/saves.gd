extends RefCounted
## A mission that is saved in the middle. The game saves the battle, and the story goes along inside of that save as one text,
## so the two always belong together. This file makes that text and reads it, and keeps a note beside each save for the page.
##
## A scenario with `"saved_as": "notes"` is saved without the game: `<place>.notes` has the story, where every group was and with how many,
## and what other mods handed over. Going on from there builds the map anew.
##
## It knows neither the game nor a window. A save can be old, damaged or somebody else's, so nothing in it is trusted.

const FOLDER := "user://scenario_box/saves"
const VERSION := 1             # raise it when the story engine can't go on with what an older one saved
const MOST := 16000000         # letters in a story
const MOST_NOTE := 1000000     # bytes in a note
const MOST_STATE := 1000000    # letters that one mod may hand over for a save
const MOST_VALUES := 200000    # and values in it
const MOST_DEEP := 32          # and levels
const PLACES := 5              # saves of one scenario. Each can take some 25 MB
const MOST_SEATS := 64         # in a note
const MOST_LISTED := 1000      # notes that are looked at for the list of all saves
## Besides PARTS a story may have "above": what Gods Eye View remembers (`save` in gods_eye/mode.gd), and "states": what other mods
## handed over (`states` in game/companions.gd), id -> plain data. "windows" is what their windows kept, role -> {id: plain data}.
## What `start` said and a battle needs again.
const START := ["scenario", "seat", "campaign", "mission", "remember", "chosen", "gone", "carry"]        # "carry": what other mods brought along from the map before, id -> plain data
## What a maker may change in a scenario without making a save useless: only words, and what is worked out from them.
const ONLY_WORDS := ["title", "about", "briefing", "minutes", "tried_with", "sums", "told"]
const PARTS := {"engine": TYPE_DICTIONARY, "start": TYPE_DICTIONARY, "groups": TYPE_DICTIONARY, "orders": TYPE_DICTIONARY, "shells": TYPE_ARRAY,
	"falling": TYPE_ARRAY, "people": TYPE_DICTIONARY, "were": TYPE_DICTIONARY, "seen": TYPE_DICTIONARY, "said": TYPE_ARRAY,
	"clock": TYPE_FLOAT, "fog": TYPE_STRING, "id": TYPE_STRING, "title": TYPE_STRING, "print": TYPE_STRING}
## The same for a save in notes. `from` is a moment of the battle, as `moment` in story/dry_run.gd gives one.
const NOTES := {"start": TYPE_DICTIONARY, "from": TYPE_DICTIONARY, "states": TYPE_DICTIONARY, "clock": TYPE_FLOAT, "id": TYPE_STRING, "title": TYPE_STRING, "print": TYPE_STRING}
const FROM := {"clock": TYPE_FLOAT, "engine": TYPE_DICTIONARY, "groups": TYPE_DICTIONARY, "dead": TYPE_ARRAY, "protected": TYPE_DICTIONARY}
const FROM_GROUP := {"in": TYPE_STRING, "at": TYPE_ARRAY, "men": TYPE_INT, "vehicles": TYPE_INT, "men_at_start": TYPE_INT, "vehicles_at_start": TYPE_INT}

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
		if not FileAccess.file_exists(place + ".json") and not FileAccess.file_exists(place + ".notes") and not DirAccess.dir_exists_absolute(place):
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


# What `to_text` was given, or null.
static func _read(text: String) -> Variant:
	var json := JSON.new()
	return JSON.to_native(_endless(json.data, "inf", INF)) if text.length() <= MOST and json.parse(text) == OK else null


## {} if it can't be read or something is missing.
static func from_text(text: String) -> Dictionary:
	var story = _read(text)
	if not story is Dictionary or not story.get("version") is int:
		return {}
	if story.version != VERSION or story.get("test") == true:
		return story
	if story.get("start") is Dictionary:
		_only_ours(story.start)
	return story if PARTS.keys().all(func(n): return typeof(story.get(n)) == PARTS[n]) and story.get("above", {}) is Dictionary and _are_states(story.get("states", {})) and _is_start(story.start) else {}


# What `start` may say besides, such as other players or a pack, never comes out of a file.
static func _only_ours(start: Dictionary) -> void:
	for n in start.keys():
		if not n in START:
			start.erase(n)


static func _is_start(start: Dictionary) -> bool:
	return start.get("scenario") is String and ["seat", "campaign", "mission"].all(func(n): return start.get(n, "") is String) \
		and ["remember", "chosen", "gone"].all(func(n): return start.get(n, {}) is Dictionary) and _are_states(start.get("carry", {}))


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


# --- What other mods hand over -----------------------------------------------------------------

## Why this can't go into a save, or "". Only plain data: texts, numbers, true and false, null, points and colours, lists of these, and
## dictionaries. An object would be gone after loading, and a file with one in it could run a script.
static func why_not_plain(state: Dictionary) -> String:
	var left := [MOST_VALUES]
	var why := _odd(state, "", 0, left)
	if why == "" and to_text(state).length() > MOST_STATE:
		why = "It is too large, at most %d letters." % MOST_STATE
	return why


static func _odd(x: Variant, at: String, deep: int, left: Array) -> String:
	left[0] -= 1
	if left[0] < 0:
		return "It has too many values, at most %d." % MOST_VALUES
	if deep > MOST_DEEP:
		return "\"%s\" is nested too deeply." % at.left(80)
	match typeof(x):
		TYPE_DICTIONARY:
			for k in x:
				var why := _odd(k, at, deep + 1, left)
				if why == "":
					why = _odd(x[k], "%s.%s" % [at, k] if at != "" else str(k), deep + 1, left)
				if why != "":
					return why
		TYPE_ARRAY:
			for i in x.size():
				var why := _odd(x[i], "%s[%d]" % [at, i], deep + 1, left)
				if why != "":
					return why
		TYPE_FLOAT:
			if is_nan(x) or x == -INF:
				return "\"%s\" isn't a number that can be saved." % at.left(80)
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return "\"%s\" isn't plain data." % at.left(80)
	return ""


static func _are_states(states: Variant) -> bool:
	return states is Dictionary and states.keys().all(func(id): return id is String and states[id] is Dictionary)


## What the windows of other mods had kept, for the roles of this scenario. Whatever is damaged or beyond the limit for all together is
## left out: only how a window looked is lost with it.
static func windows_of(story: Dictionary, seats: Dictionary) -> Dictionary:
	var out := {}
	var left := MOST_STATE
	var windows = story.get("windows")
	if windows is Dictionary:
		for seat in windows:
			if not seat is String or not seats.has(seat) or not _are_states(windows[seat]):
				continue
			left -= to_text(windows[seat]).length()
			if left < 0:
				break
			out[seat] = windows[seat]
	return out


# --- Saves in notes ----------------------------------------------------------------------------

## Writes one, and its note for the page. "" or why it couldn't. An older save in this place stays until the new one is safe.
func write_notes(story: Dictionary, place: String) -> String:
	var all := story.duplicate()
	all["version"] = VERSION
	var text := to_text(all)
	if text.length() > MOST:
		return "There is too much to remember in this battle."
	var w = load_part.call("format/writer.gd").new()
	if not w.save(folder.path_join(place + ".notes"), {"notes": text}):
		return w.why
	return "" if write_note(story.id, story, place, true) else "The battle was saved, but not the note that the Scenarios page needs to find it. Is the disk full?"


## What `write_notes` was given, or {} if it can't be read or isn't whole.
func read_notes(place: String) -> Dictionary:
	if not is_slot(place):
		return {}
	var story = _read(str(load_part.call("format/writer.gd").own(folder.path_join(place + ".notes"), MOST * 2).data.get("notes", "")))
	if not story is Dictionary or not story.get("version") is int:
		return {}
	if story.version != VERSION:
		return story
	if not NOTES.keys().all(func(n): return typeof(story.get(n)) == NOTES[n]) or not _is_start(story.start) or not _are_states(story.states) or not _is_from(story.from) or not story.get("above", {}) is Dictionary:
		return {}
	_only_ours(story.start)
	return story


static func _is_from(from: Dictionary) -> bool:
	return FROM.keys().all(func(n): return typeof(from.get(n)) == FROM[n]) and is_finite(from.clock) and from.clock >= 0.0 and from.get("said") is Array and from.said.all(func(x): return x is Dictionary) and from.dead.all(func(p): return p is String) \
		and from.get("began", {}) is Dictionary and from.get("began", {}).values().all(func(x): return x is Array and x.size() == 2 and x.all(func(y): return y is int and y >= 0 and y < 10000)) \
		and from.protected.keys().all(func(p): return p is String and from.protected[p] is String) \
		and from.groups.keys().all(func(n): return n is String and from.groups[n] is Dictionary and _is_from_group(from.groups[n]) \
			and from.engine.get("groups") is Dictionary and from.engine.groups.get(n) is Dictionary and from.engine.groups[n].get("owner") is String)


static func _is_from_group(g: Dictionary) -> bool:
	return FROM_GROUP.keys().all(func(n): return typeof(g.get(n)) == FROM_GROUP[n]) and g.at.size() == 2 and g.at.all(func(x): return x is float and absf(x) < 1e5) \
		and g.men >= 0 and g.men <= g.men_at_start and g.vehicles >= 0 and g.vehicles <= g.vehicles_at_start


func forget_notes(place: String) -> void:
	if is_slot(place):
		DirAccess.remove_absolute(folder.path_join(place + ".notes"))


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
	var notes := folder.path_join(place + ".notes")
	var out := FileAccess.get_size(notes) if FileAccess.file_exists(notes) else 0
	for f in DirAccess.get_files_at(folder.path_join(place)) if DirAccess.dir_exists_absolute(folder.path_join(place)) else []:
		out += maxi(0, FileAccess.get_size(folder.path_join(place).path_join(f)))
	return out


func _note(one: String) -> Dictionary:
	var place := folder.path_join(one)
	var f := FileAccess.open(place + ".json", FileAccess.READ)
	if f == null or f.get_length() > MOST_NOTE:
		return {}
	var json := JSON.new()
	var note = json.data if json.parse(f.get_as_text()) == OK else null
	if not note is Dictionary or not note.get("start") is Dictionary or not note.get("print") is String or not note.get("version") is float:
		return {}
	if not note.start.get("scenario") is String or not ["clock", "made"].all(func(n): return note.get(n) is float and is_finite(note[n])):
		return {}
	if not (FileAccess.file_exists(place + ".notes") if note.get("notes") == true else has_battle(place)):
		return {}
	_only_ours(note.start)
	note["slot"] = one
	for n in ["id", "title"]:              # older notes don't have them
		note[n] = note[n].left(200) if note.get(n) is String else ""
	note["seats"] = note.seats.slice(0, MOST_SEATS) if note.get("seats") is Array and note.seats.all(func(x): return x is String) else []
	return note if _is_start(note.start) else {}


static func has_battle(place: String) -> bool:
	return DirAccess.dir_exists_absolute(place) and Array(DirAccess.get_files_at(place)).any(func(f): return f.ends_with(".dsav"))


## Whether the scenario is still the one that was saved. `s` comes from `for_play`.
func fits(note: Dictionary, s: Dictionary) -> bool:
	return note.version == VERSION and note["print"] == print_of(s)


## Whether a lobby can be opened from this save. The game saves no battle with others in it and loads none for them, so only notes can.
## A mission of a campaign goes on for the one whose campaign it is.
static func is_for_lobby(note: Dictionary, s: Dictionary) -> bool:
	return note.get("notes") == true and str(note.start.get("campaign", "")) == "" and s.get("seats") is Dictionary and s.seats.size() > 1


## Beside a battle that was just saved, or `notes` of one. False if it couldn't be written. `story.seats`: the roles with a player,
## never who they were.
func write_note(id: String, story: Dictionary, place: String, notes := false) -> bool:
	var start: Dictionary = story.start.duplicate()
	start.erase("carry")                 # it can be large, and the save itself has it
	return load_part.call("format/writer.gd").new().save(folder.path_join(place + ".json"), ({"notes": true} if notes else {}).merged(
		{"version": VERSION, "id": id, "title": str(story.get("title", "")), "start": start, "print": story["print"], "clock": story.clock, "seats": story.get("seats", []), "made": Time.get_unix_time_from_system()}))


func forget_note(place: String) -> void:
	if is_slot(place):
		DirAccess.remove_absolute(folder.path_join(place + ".json"))
