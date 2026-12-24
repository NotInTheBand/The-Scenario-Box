extends RefCounted
## The scenarios that came from other players: where they lie, what the Scenarios page shows of them, and cleaning up.
## Everything is inside `home`/incoming (while it comes) and `home`/received, and nothing here deletes anywhere else.
##   received/<16 letters of the fingerprint>/parcel.json    the list, when it came and was last played, keep or not
##   received/<16 letters of the fingerprint>/<id>/          the pack

const HOME := "user://scenario_box"
const DAYS := 30                                # after it came or was last played
const MOST_BYTES := 500 * 1024 * 1024           # all of them together
const DAY := 86400
const MOST_NOTE := 256 * 1024                   # of parcel.json

var parcels                                     # parcel.gd
var home := HOME


## What is there, newest first: [{"key", "folder", "id", "scenario", "title", "version", "came", "played", "keep", "bytes", "absent"}].
## `folder`, `name` and `absent` are what library.entries wants for a place.
func list() -> Array:
	var out := []
	for key in _folders(home + "/received"):
		var note := _read(key)
		if note.is_empty():
			continue
		var p: Dictionary = note.parcel
		var folder := "%s/received/%s/%s" % [home, key, p.id]
		if FileAccess.file_exists(folder + "/pack.json"):
			out.append({"key": key, "folder": folder, "name": p.id, "id": p.id, "scenario": p.scenario, "title": parcels.shown(p.title, 80), "version": p.version,
				"came": note.came, "played": note.played, "keep": note.keep, "bytes": parcels.bytes_of(p, false) + parcels.bytes_of(p, true),
				"absent": media_of(p)})
	out.sort_custom(func(a, b): return maxi(a.came, a.played) > maxi(b.came, b.played))
	return out


## Voices and pictures of a parcel. The checker lets them be missing, because they may come later or not at all.
static func media_of(p: Dictionary) -> Array:
	return p.files.filter(func(f): return f[0].get_extension() != "json").map(func(f): return f[0])


## Called by the taker when a pack is whole. A pack that comes again stays kept.
func came(p: Dictionary) -> void:
	var key: String = p.print.left(16)
	var before := _read(key)
	_write(key, {"parcel": _both(before, p), "came": _now(), "played": before.get("played", 0), "keep": before.get("keep", false)})


## A pack that is here already, and the host plays this scenario of it.
func used(p: Dictionary) -> void:
	var note := _read(p.print.left(16))
	if not note.is_empty() and note.parcel.scenario != p.scenario:
		note.parcel = _both(note, p)
		_write(p.print.left(16), note)


# Each scenario of a pack names voices and pictures of its own. The note keeps all of them, because all may be missing.
func _both(note: Dictionary, p: Dictionary) -> Dictionary:
	var out := p.duplicate(true)
	var has := {}
	for f in p.files:
		has[f[0].to_lower()] = true
	for f in note.get("parcel", {}).get("files", []):
		if not has.has(f[0].to_lower()):
			out.files.append(f)
	return out if parcels.why_not(out) == "" else p


func played(key: String) -> void:
	_change(key, "played", _now())


func keep(key: String, yes: bool) -> void:
	_change(key, "keep", yes)


func delete(key: String) -> void:
	if key in _folders(home + "/received"):
		throw_away(home, home + "/received/" + key)


func delete_all() -> void:
	for key in _folders(home + "/received"):
		delete(key)


## When the page opens, never during a match. `busy`: keys that must stay, such as the one the lobby uses.
## Gives the titles of what went, for the log.
func clean_up(busy := []) -> Array:
	var gone := []
	var now := _now()
	var sum := 0
	var known := {}
	for e in list():                             # newest first, so that the oldest go when there is too much
		known[e.key] = true
		sum += e.bytes
		if e.keep or e.key in busy:
			continue
		if now - maxi(e.came, e.played) > DAYS * DAY or sum > MOST_BYTES:
			sum -= e.bytes
			delete(e.key)
			gone.append(e.title)
	for key in _folders(home + "/received"):     # half a folder, after a crash for example
		if not known.has(key) and not key in busy and now - _newest(home + "/received/" + key, 0) > DAY:
			throw_away(home, home + "/received/" + key)
	for key in _folders(home + "/incoming"):
		if not key in busy and now - _newest(home + "/incoming/" + key, 0) > DAY:
			throw_away(home, home + "/incoming/" + key)
	var dir := DirAccess.open(home + "/incoming")
	if dir != null:
		for n in dir.get_files():
			if n.ends_with(".part") and now - FileAccess.get_modified_time(home + "/incoming/" + n) > DAY:
				dir.remove(n)
	return gone


## Deletes a folder inside incoming or received. A link is taken away itself, and what it leads to stays.
## `inside`: the folders of ours in which that is allowed.
static func throw_away(in_home: String, path: String, inside := ["incoming", "received"]) -> void:
	if ".." in path or "\\" in path or not inside.any(func(n): return path.begins_with("%s/%s/" % [in_home, n]) and path.length() > ("%s/%s/" % [in_home, n]).length()):
		return
	var above := DirAccess.open(path.get_base_dir())
	if above == null:
		return
	if above.is_link(path.get_file()):
		above.remove(path.get_file())
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for n in dir.get_files():
		dir.remove(n)
	for n in dir.get_directories():
		throw_away(in_home, path + "/" + n, inside)
	above.remove(path.get_file())


# Only names that this script gives. Anything else there isn't ours.
static func _folders(path: String) -> Array:
	var dir := DirAccess.open(path)
	if dir == null:
		return []
	return Array(dir.get_directories()).filter(func(n): return n.length() == 16 and n.is_valid_hex_number() and n == n.to_lower())


# parcel.json, or {} if it is missing, damaged or belongs to another folder.
func _read(key: String) -> Dictionary:
	var path := "%s/received/%s/parcel.json" % [home, key]
	var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	if f == null or f.get_length() > MOST_NOTE:
		return {}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not json.data is Dictionary or parcels.why_not(json.data.get("parcel")) != "" or json.data.parcel.print.left(16) != key:
		return {}
	var out := {"parcel": json.data.parcel}
	for k in ["came", "played"]:
		var n = json.data.get(k)
		out[k] = int(n) if (n is float or n is int) and n >= 0 and n < 1e11 else 0
	out["keep"] = json.data.get("keep") is bool and json.data.keep
	return out


func _change(key: String, what: String, value) -> void:
	var note := _read(key)
	if not note.is_empty():
		note[what] = value
		_write(key, note)


# Beside the old one first, so that a crash never leaves half a note.
func _write(key: String, note: Dictionary) -> void:
	var path := "%s/received/%s/parcel.json" % [home, key]
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	var whole := f.store_string(JSON.stringify(note))
	f.close()
	if whole:
		DirAccess.rename_absolute(path + ".new", path)


static func _newest(path: String, deep: int) -> int:
	var dir := DirAccess.open(path)
	if dir == null or deep > 6:
		return 0
	dir.include_hidden = true
	var out := 0
	for n in dir.get_files():
		out = maxi(out, FileAccess.get_modified_time(path + "/" + n))
	for n in dir.get_directories():
		if not dir.is_link(n):
			out = maxi(out, _newest(path + "/" + n, deep + 1))
	return out


static func _now() -> int:
	return int(Time.get_unix_time_from_system())
