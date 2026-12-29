extends RefCounted
## Parts of a mission as text for the clipboard, so that they can go into another mission: what is chosen, and everything it names,
## such as the talk that a trigger plays and the area in which a group stands. A paste gives new names to what would clash and
## changes every mention. The text can come from anywhere, so nothing in it is trusted.

const MARK := "scenario_box_mission"
const PARTS := ["places", "unit_types", "values", "people", "talks", "music", "sounds", "goals", "achievements", "groups", "posts", "own_steps", "events"]
const MOST_TEXT := 1024 * 1024
const MOST := 400
const DEEP := 40
const MEDIA := ["ogg", "mp3", "wav", "qoa", "png"]     # as in reader.gd
const FILES := ["voice", "picture", "face", "file", "files"]      # these lie in the folder of the other mission
const HEARD := ["music", "sounds"]                             # nothing without their files, so these go along wherever the pack has them

var window: CanvasLayer
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission

var _name := RegEx.create_from_string("^[a-z][a-z0-9_]{0,47}\\z")


# --- Copying -------------------------------------------------------------------------------------

## The text for these entries, or "" if none of them can go along.
func text_of(chosen: Array) -> String:
	chosen = chosen.filter(func(id: String) -> bool: return mission.part_of(id) in PARTS)
	if chosen.is_empty():
		return ""
	var names := {}
	for one in desk.edits.mentions.of(desk.edits.scenario):
		if not names.has(one.id):
			names[one.id] = []
		names[one.id].append(one.to)
	var all: Array = chosen.duplicate()
	var i := 0
	while i < all.size() and all.size() < MOST:
		for to in names.get(all[i], []):
			if not to in all and mission.part_of(to) in PARTS and mission.entry(to) != null:
				all.append(to)
		i += 1
	var parts := {}
	var stands := {}
	for id in all:
		var part: String = mission.part_of(id)
		if not parts.has(part):
			parts[part] = {}
		parts[part][mission.name_of(id)] = _entry(part, mission.entry(id))
		if part == "groups" and mission.stands(id) is Vector2:
			var at: Vector2 = mission.stands(id)
			stands[mission.name_of(id)] = [at.x, at.y]
	return window.files.writer.to_text({MARK: 1, "chosen": chosen, "stands": stands, "parts": parts})


# Without files, which stay in the other folder, and with the words themselves in place of "@bridge.title".
func _plain(value: Variant, deep: int) -> Variant:
	if deep > DEEP:
		return null
	if value is Dictionary:
		var out := {}
		for key in value:
			if not (key in FILES and (value[key] is Array and value[key].any(_is_file) or _is_file(value[key]))):
				out[key] = _plain(value[key], deep + 1)
		return out
	if value is Array:
		return value.map(func(one: Variant) -> Variant: return _plain(one, deep + 1))
	return mission.words_of.call(value) if value is String and value.begins_with("@") else value


func _entry(part: String, entry: Variant) -> Variant:
	var out: Variant = _plain(entry, 0)
	if part in HEARD and entry is Dictionary:
		if window.files.has_sound(entry.get("file")):
			out["file"] = entry.file
		if entry.get("files") is Array:
			var here: Array = entry.files.filter(window.files.has_sound)
			if not here.is_empty():
				out["files"] = here
	return out


static func _is_file(value: Variant) -> bool:
	return value is String and value.get_extension() in MEDIA


# --- Pasting -------------------------------------------------------------------------------------

## What such a text holds: {"chosen", "stands", "parts"}, or {} if it is something else.
func read(text: String) -> Dictionary:
	if text.length() > MOST_TEXT or not text.contains(MARK):
		return {}
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary or not data.get(MARK) is float or not data.get("parts") is Dictionary or not _is_shallow(data, 0):
		return {}
	var out := {"chosen": [], "stands": {}, "parts": {}}
	var count := 0
	for part in PARTS:
		var entries: Variant = data.parts.get(part)
		for n in entries if entries is Dictionary else {}:
			if _name.search(n) == null or not entries[n] is Dictionary or count >= MOST:
				continue
			if not out.parts.has(part):
				out.parts[part] = {}
			out.parts[part][n] = _entry(part, entries[n])
			count += 1
	var is_there := func(id: String) -> bool: return out.parts.get(mission.part_of(id), {}).has(mission.name_of(id))
	for id in data.chosen if data.get("chosen") is Array else []:
		if id is String and id.contains(".") and is_there.call(id) and not id in out.chosen:
			out.chosen.append(id)
	for n in data.stands if data.get("stands") is Dictionary else {}:
		if desk.map_data.is_point(data.stands[n]) and is_there.call("groups." + n):
			out.stands[n] = data.stands[n]
	return out if not out.chosen.is_empty() else {}


# A number that has been a text is no whole number any more, so both take that way.
static func _same(a: Variant, b: Variant) -> bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)), "", true) == JSON.stringify(JSON.parse_string(JSON.stringify(b)), "", true)


static func _is_shallow(value: Variant, deep: int) -> bool:
	if value is Dictionary or value is Array:
		return deep < DEEP and (value.values() if value is Dictionary else value).all(func(one: Variant) -> bool: return _is_shallow(one, deep + 1))
	return true


## Puts it into the open mission, one step for undo. `to`: where the middle of what has a place comes to lie, or Vector2.INF to
## leave it where it is. Gives the new ids of what was chosen, or [] with `edits.why`.
func put(what: Dictionary, to: Vector2) -> Array:
	var half := {}
	var kept := {}                 # things that are here already, just the same: id -> true
	var again := {}                # id -> true, a second one of what is here
	for part in what.parts:
		for n in what.parts[part]:
			var id := "%s.%s" % [part, n]
			var here: Variant = mission.entry(id)
			if here != null and not id in what.chosen and (part in ["people", "unit_types"] or _same(_entry(part, here), what.parts[part][n])):
				kept[id] = true
				continue
			if here != null:
				again[id] = true
			if not half.has(part):
				half[part] = {}
			half[part][n] = what.parts[part][n].duplicate(true)
	for part in half:
		if mission.all_of(part).size() + half[part].size() > int(mission.words.get("limits", {}).get(part, 300)):
			desk.edits.why = mission.say("hint.full", {"layer": mission.say("layer." + mission.row_of("%s.%s" % [part, half[part].keys()[0]])), "most": mission.words.get("limits", {}).get(part, 300)})
			return []
	_find_places(half, what, kept, to)
	_find_people(half, kept, again)
	# A small mission of its own does the renaming, because everything that names something has to follow.
	var small: RefCounted = desk.make_edits.call(half)
	var ids := {}
	for part in half.keys():
		var taken: Dictionary = mission.taken(part)
		for n in half[part].keys():
			var id := "%s.%s" % [part, n]
			var name: String = n
			var i := 2
			# Names in the file can be ones that `free_name` would write otherwise, such as "a__b". They stay as they are.
			while taken.has(name) or ids.values().has("%s.%s" % [part, name]) or name != n and small.scenario.get(part, {}).has(name):
				name = "%s_%d" % [n.left(44), i]
				i += 1
			ids[id] = small.rename(id, name) if name != n else id
	mission._as_one(mission.say("do.paste_parts"), func() -> void:
		for part in PARTS:
			var entries: Dictionary = small.scenario.get(part, {}) if small.scenario.get(part) is Dictionary else {}
			if entries.is_empty():
				continue
			if not desk.edits.scenario.get(part) is Dictionary:
				desk.edits.set_part([part], {})
			for n in entries:
				desk.edits.set_part([part, n], entries[n])
		for id in again:
			var called: Variant = small.entry(ids[id]).get("name") if small.entry(ids[id]) is Dictionary else null
			if called is String and mission.entry(id).get("name") == called:
				mission.change(ids[id], {"name": mission.say("mission.copy_of", {"what": called}).left(48)}))
	return what.chosen.map(func(id: String) -> String: return ids.get(id, "")).filter(func(id: String) -> bool: return id != "")


# Everything that lies somewhere moves by the same way.
func _find_places(half: Dictionary, what: Dictionary, kept: Dictionary, to: Vector2) -> void:
	var data: RefCounted = desk.map_data
	var area := Rect2()
	var by := Vector2.ZERO
	if to != Vector2.INF:
		var some := PackedVector2Array()
		for id in what.chosen:
			var n: String = mission.name_of(id)
			if id.begins_with("groups.") and what.stands.has(n):
				some.append(data.point(what.stands[n]))
			elif id.begins_with("places."):
				some.append_array(data.points_of("places", what.parts.places[n]))
		if some.is_empty():
			return
		area = Rect2(some[0], Vector2.ZERO)
		for p in some:
			area = area.expand(p)
		by = to - area.get_center()
	for n in half.get("groups", {}):
		var e: Dictionary = half.groups[n]
		# Whoever stands in an area that stays where it is gets a spot of their own.
		if e.get("at") is String and by != Vector2.ZERO and what.stands.has(n) and (kept.has("places." + e.at) or not half.get("places", {}).has(e.at)):
			e["at"] = what.stands[n]
		if data.is_point(e.get("at")):
			e["at"] = data.to_data(data.point(e.at) + by)
	for n in half.get("places", {}):
		var e: Dictionary = half.places[n]
		if data.is_point(e.get("at")):
			e["at"] = data.to_data(data.point(e.at) + by)
		if e.get("path") is Array:
			e["path"] = e.path.map(func(p: Variant) -> Variant: return data.to_data(data.point(p) + by) if data.is_point(p) else p)


# A soldier with a name exists once. A side or a player role that isn't here can't be brought along, so the group gets one that is.
func _find_people(half: Dictionary, kept: Dictionary, again: Dictionary) -> void:
	var sides: Dictionary = mission.all_of("sides")
	for n in half.get("groups", {}):
		var e: Dictionary = half.groups[n]
		if e.get("people") is Array:
			e["people"] = e.people.filter(func(p: Variant) -> bool: return p is String and not kept.has("people." + p) and not again.has("people." + p) and half.get("people", {}).has(p))
			if e.people.is_empty():
				e.erase("people")
	for part in ["groups", "people", "goals", "posts"]:
		for n in half.get(part, {}):
			var e: Dictionary = half[part][n]
			if e.get("side") is String and not sides.has(e.side) and not sides.is_empty():
				var led: Array = mission.led_by_players()
				var others: Array = sides.keys().filter(func(s: Variant) -> bool: return not s in led)
				e["side"] = led[0] if e.has("seat") and not led.is_empty() else (others[0] if not others.is_empty() else sides.keys()[0])
			if e.has("seat") and (not e.seat is String or not mission.all_of("seats").has(e.seat) or str(mission.all_of("seats")[e.seat].get("side", "")) != str(e.get("side", ""))):
				var seat: String = mission.first_seat(str(e.get("side", "")))
				if seat != "":
					e["seat"] = seat
				else:
					e.erase("seat")
