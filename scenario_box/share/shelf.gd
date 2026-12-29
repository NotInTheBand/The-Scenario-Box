extends RefCounted
## The scenarios that the player added inside the game, from a .zip or a folder. docs/sharing.md says what a player sees of it.
##   added/<id>/       in use
##   replaced/<id>/    the one version before, or what was removed, for DAYS days
##   adding/           while one is being looked at
## Only data gets here, and nothing outside of these folders is ever changed, also not in the game's mods folder.

const HOME := "user://scenario_box"
const DAYS := 30
const DAY := 86400
const OURS := ["added", "replaced", "adding"]
const LEFTOVERS := [".ds_store", "thumbs.db", "desktop.ini"]     # what Windows and Mac put into folders
const MOST_PACKS := 20              # in one go
const MOST_FILES := 2000            # in one pack
const MOST_BYTES := 300 * 1024 * 1024     # of one pack, and of everything that is unpacked in one go
const MOST_TRIED := 40              # folders with a pack.json that are looked at in one go, also those that turn out to be no good
const MOST_FOLDERS := 20            # one inside the other, down to a pack.json
const MOST_CARD := 64 * 1024        # of mod.json
const MOST_PLAIN := 256 * 1024      # of a text that only lies beside the scenario
const MOST_NEWS := 5
const MOST_WAITING := 20
const DATA := ["json", "ogg", "mp3", "wav", "qoa", "png"]     # as in reader.gd
const MOST_NEEDS := 50              # mods that one can ask for

var load_part: Callable             # "format/reader.gd" -> script
var words_list := {}
var language := "en"
var home := HOME
## Ids that belong to scenarios which come with the Box.
var ours := []

var _waiting_known := {}            # path -> [when it was changed, whether it is a scenario]
var _looked := {}                   # what `look_into` has found so far
var _to_judge := []                 # packs of it that aren't checked yet
var _job: RefCounted                # the check of the first of them
var _ending := []                   # checks that nobody waits for any more. They end by themselves, and until then we keep them
var _turn := 0
var _left := 0                      # bytes that may still be unpacked in this look
var _from_mods := []
var _installed := []


# --- What is here

## What a mod says about itself: {"id", "name", "author", "version", "needs"}, each "" or [] if it isn't there or is odd.
static func card(folder: String) -> Dictionary:
	return card_from(_small_file(folder.path_join("mod.json")))


static func card_from(raw: PackedByteArray) -> Dictionary:
	var json := JSON.new()
	var mod = json.data if not raw.is_empty() and json.parse(raw.get_string_from_utf8().trim_prefix("\ufeff")) == OK else null
	var out := {"id": "", "name": "", "author": "", "version": "", "needs": [], "about": ""}
	if mod is Dictionary:
		for key in ["id", "name", "author", "version"]:
			if mod.get(key) is String:
				out[key] = mod[key].left(80).strip_edges()
		if mod.get("description") is String and mod.description != "A scenario for The Scenario Box.":
			out.about = mod.description.left(600).strip_edges()
		if mod.get("depends") is Array:
			out.needs = mod.depends.slice(0, MOST_NEEDS).filter(func(x): return x is String and x != "scenario_box")
	return out


static func _small_file(path: String) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	return f.get_buffer(f.get_length()) if f != null and f.get_length() <= MOST_CARD else PackedByteArray()


func ids() -> Array:
	var is_name: Callable = load_part.call("send/parcel.gd").is_name
	return _folders_in("added").filter(func(n): return is_name.call(n) and FileAccess.file_exists("%s/added/%s/pack.json" % [home, n]))


## Where packs are: those from the mods folder in `places` ({"folder", "name"}), and the added ones. If one is in both, only the newer
## counts, so that nobody has to guess which of the two they play.
func places(from_mods: Array) -> Array:
	var versions = load_part.call("share/versions.gd")
	var added := {}
	for id in ids():
		added[id] = card("%s/added/%s" % [home, id])
	var out := []
	for place in from_mods:
		var id := _twin_of(place.folder, added)
		if added.has(id) and FileAccess.file_exists(place.folder.path_join("pack.json")):
			if versions.compare(card(place.folder).version, added[id].version) <= 0:
				continue
			added.erase(id)
		out.append(place)
	for id in added:
		out.append({"folder": "%s/added/%s" % [home, id], "name": added[id].name if added[id].name != "" else id, "added": {"before": before(id)}})
	return out


# Under which id the same scenario would lie among the added ones. A folder in mods may have a name that we can't give, such as camp-0.3.
# Then its mod.json says it, and the maker has to be the same.
func _twin_of(folder: String, added: Dictionary) -> String:
	var at: String = folder.trim_suffix("/").get_file()
	if load_part.call("send/parcel.gd").is_name(at):
		return at
	var c := card(folder)
	for id in added:
		if added[id].id == c.id and added[id].author.to_lower() == c.author.to_lower():
			return id
	return ""


## The version before this one, or "" if there is none. "?" if it doesn't say.
func before(id: String) -> String:
	var folder := "%s/replaced/%s" % [home, id]
	if not FileAccess.file_exists(folder.path_join("pack.json")):
		return ""
	var version: String = card(folder).version
	return version if version != "" else "?"


## Whether this folder is one that the player added here.
func is_added(folder: String) -> bool:
	return folder.trim_suffix("/").get_base_dir() == home + "/added" and folder.trim_suffix("/").get_file() in ids()


## Scenarios in the mods folders that don't work there yet: still packed, or one folder too deep. Gives their paths.
## `from_mods` as in `places`: whoever unpacks a .zip by hand often leaves it lying beside the folder, and nothing waits then.
func waiting(dirs: Array, from_mods := []) -> Array:
	var here_already := places(from_mods).map(func(place): return card(place.folder).merged({"at": place.folder.trim_suffix("/").get_file()}))
	var out := []
	var looked := 0
	for d in dirs:
		var dir := DirAccess.open(str(d))
		if dir == null:
			continue
		for n in dir.get_files():
			if n.get_extension().to_lower() == "zip" and looked < MOST_WAITING:
				looked += 1
				if _is_scenario_zip(str(d).path_join(n), here_already):
					out.append(str(d).path_join(n))
		for n in dir.get_directories():
			var here: String = str(d).path_join(n)
			if dir.is_link(n) or FileAccess.file_exists(here.path_join("mod.json")) or FileAccess.file_exists(here.path_join("pack.json")):
				continue
			for inside in Array(DirAccess.get_directories_at(here)).slice(0, MOST_WAITING):
				var one := here.path_join(inside)
				if FileAccess.file_exists(one.path_join("pack.json")) and FileAccess.file_exists(one.path_join("mod.json")) and not _is_here(card(one), here_already):
					out.append(one)
	return out


# Looks only at the list and the one small file, and only again when the .zip was changed.
func _is_scenario_zip(path: String, here_already: Array) -> bool:
	var when := FileAccess.get_modified_time(path)
	if _waiting_known.get(path, [0])[0] != when:
		var cards := []
		var zip = load_part.call("share/unzip.gd").new()
		# The packs inside of the Box's own download came with it.
		if zip.open(path) and _box_in({"names": zip.names, "read": zip.bytes}) == "none":
			for n in zip.names:
				var mod: String = n.get_base_dir().path_join("mod.json")
				if n.get_file() == "pack.json" and zip.names.get(mod, MOST_CARD + 1) <= MOST_CARD:
					var raw = zip.bytes(mod)
					if raw != null:
						cards.append(card_from(raw))
					if cards.size() >= MOST_PACKS:
						break
			zip.close()
		_waiting_known[path] = [when, cards]
	return _waiting_known[path][1].any(func(c): return not _is_here(c, here_already))


func _is_here(c: Dictionary, here_already: Array) -> bool:
	return here_already.any(func(has):
		return (has.id == c.id or has.at == c.id) and load_part.call("share/versions.gd").compare(c.version, has.version) <= 0)


# --- Looking at something new

## Unpacks what is in these files or folders beside the others and begins to check it, on a processor core of its own, because a big
## one takes many seconds. `found` has the answer later. Whatever was looked at before is given up.
## `from_mods` as in `places`, `installed`: ids of the mods that run.
func look_into(paths: Array, from_mods: Array, installed: Array) -> void:
	stop_looking()
	_clear("adding")
	# A check that was given up may still have files open there, so nothing of it stays in the way.
	_turn += 1
	while DirAccess.dir_exists_absolute("%s/adding/%d" % [home, _turn]):
		_turn += 1
	_from_mods = from_mods
	_installed = installed
	_looked = _unpacked(paths)
	_to_judge = _looked.packs.duplicate()


## To be called in every frame. Once everything is checked, and only that one time:
##   {"packs": [...], "wrong": [{"file", "why", "with"}]}, before that {}. Of each pack:
##   id, name, author, version, titles     what it is
##   problems                              why some of it can't be played, as the page would say it
##   newer_box                             the version of the Box it was made with, if ours is older and that matters
##   lacks                                 mods it needs that aren't there or are off
##   change                                "new", "newer", "older", "same", "changed" (other files, same version) or "other" (another maker's, with the same id)
##   had                                   {"version", "author", "place"} of the one that is here, place is "added" or "mods"
##   news                                  [{"version", "text"}], what its maker says is new since then
func found() -> Dictionary:
	_ending = _ending.filter(func(job): return not job.is_done())
	if _looked.is_empty():
		return {}
	while not _to_judge.is_empty():
		if _job == null:
			_job = load_part.call("format/check_job.gd").new()
			_job.begin(_to_judge[0].folder, [], words_list, load_part)
		if not _job.is_done():
			return {}
		_judge(_to_judge.pop_front(), _job)
		_give_up()
	var out := _looked
	_looked = {}
	return out


## Nobody waits for the answer any more.
func stop_looking() -> void:
	_give_up()
	_looked = {}
	_to_judge = []


func _give_up() -> void:
	if _job != null:
		_job.stop()
		_ending.append(_job)
		_job = null


## Both in one, for whoever can wait.
func look(paths: Array, from_mods: Array, installed: Array) -> Dictionary:
	look_into(paths, from_mods, installed)
	var out := found()
	while out.is_empty():
		OS.delay_msec(1)
		out = found()
	return out


func _unpacked(paths: Array) -> Dictionary:
	var out := {"packs": [], "wrong": []}
	var tried := 0
	_left = MOST_BYTES
	for path in paths.slice(0, MOST_PACKS):
		var from := _open(str(path))
		if from.has("why"):
			out.wrong.append(_wrong(path, from.why))
			continue
		var roots := _roots(from.names)
		# The examples and starters inside of our own download aren't what somebody wants who drops it here to update the Box.
		var box := _box_in(from)
		if box != "none":
			roots = roots.filter(func(r: String) -> bool: return box != "" and not r.begins_with(box + "/"))
			out.wrong.append(_wrong(path, "the_box"))
		elif roots.is_empty():
			out.wrong.append(_wrong(path, _what_else(from.names)))
		for root in roots:
			tried += 1
			if out.packs.size() >= MOST_PACKS or tried > MOST_TRIED:
				out.wrong.append(_wrong(path, "too_many"))
				break
			var pack := _stage(from, root, str(path), "%d/%d" % [_turn, out.packs.size()])
			if pack.has("why"):
				out.wrong.append(_wrong(path, pack.why, pack.get("with", {})))
				continue
			if out.packs.any(func(p): return p.id == pack.id):
				out.wrong.append(_wrong(path, "twice", {"name": pack.id}))
				continue
			out.packs.append(pack)
		if from.has("zip"):
			from.zip.close()
	return out


func _wrong(path, why: String, with := {}) -> Dictionary:
	return {"file": str(path).get_file(), "why": why, "with": with}


# {"names": {path: size}, "read": Callable(path) -> bytes or null}, or {"why"}.
func _open(path: String) -> Dictionary:
	if DirAccess.dir_exists_absolute(path):
		var names := {}
		var top := path.trim_suffix("/").get_file()
		var why := _list(path.trim_suffix("/"), top, names, 0)
		if why != "":
			return {"why": why}
		return {"names": names, "read": func(n: String): return FileAccess.get_file_as_bytes(path.trim_suffix("/").get_base_dir().path_join(n))}
	if path.get_extension().to_lower() in ["7z", "rar"]:
		return {"why": "other_archive"}
	if path.get_extension().to_lower() != "zip":
		return {"why": "no_zip"}
	var zip = load_part.call("share/unzip.gd").new()
	if not zip.open(path):
		return {"why": zip.why}
	return {"names": zip.names, "read": zip.bytes, "zip": zip}


func _list(folder: String, as_name: String, names: Dictionary, deep: int) -> String:
	var dir := DirAccess.open(folder)
	if dir == null:
		return "unreadable"
	if deep > 8:
		return "no_scenario"
	dir.include_hidden = true
	for n in dir.get_files():
		if names.size() >= MOST_FILES * 2:
			return "too_large"
		if dir.is_link(n):
			return "links"
		var f := FileAccess.open(folder.path_join(n), FileAccess.READ)
		if f == null:
			return "unreadable"
		names[as_name.path_join(n)] = f.get_length()
	for n in dir.get_directories():
		if dir.is_link(n):
			return "links"
		var why := _list(folder.path_join(n), as_name.path_join(n), names, deep + 1)
		if why != "":
			return why
	return ""


# The folders with a pack.json, and none inside another. "" is the top of the .zip.
static func _roots(names: Dictionary) -> Array:
	var all := {}
	for n in names:
		if n.get_file() == "pack.json" and not n.begins_with("__MACOSX/") and n.count("/") <= MOST_FOLDERS:
			all[n.get_base_dir()] = true
	return all.keys().filter(func(r):
		while r != "":
			r = r.left(maxi(r.rfind("/"), 0))
			if all.has(r):
				return false
		return true)


# The folder in which The Scenario Box itself lies there, or "none". "" is the top of the .zip.
static func _box_in(from: Dictionary) -> String:
	var looked := 0
	for n in from.names:
		if n.get_file() != "mod.json" or n.count("/") > MOST_FOLDERS or from.names[n] > MOST_CARD or from.names.has(n.get_base_dir().path_join("pack.json")):
			continue
		looked += 1
		if looked > MOST_TRIED:
			break
		var raw = from.read.call(n)
		if raw != null and card_from(raw).id == "scenario_box":
			return n.get_base_dir()
	return "none"


# No scenario in it. What is it then? So that the player hears what to do with it.
static func _what_else(names: Dictionary) -> String:
	if names.keys().any(func(n): return n.get_file() == "mod.json"):
		return "a_mod"
	return "zip_in_zip" if names.keys().any(func(n): return n.get_extension().to_lower() in ["zip", "7z", "rar"]) else "no_scenario"


# Writes one pack into adding/<number>/<id>, with a number for each look and each pack in it. {"folder", "id", ...} or {"why", "with"}.
func _stage(from: Dictionary, root: String, path: String, number: String) -> Dictionary:
	var parcels = load_part.call("send/parcel.gd")
	var reader = load_part.call("format/reader.gd")
	var most := {"json": int(words_list.get("limits", {}).get("file_kb", 2048)) * 1024, "png": reader.MOST_PNG}
	for sound in reader.SOUNDS:
		most[sound] = reader.MOST_SOUND
	var inside := root + "/" if root != "" else ""
	var take := []
	var bytes := 0
	for n in from.names:
		if not n.begins_with(inside) or n.begins_with(inside + "__MACOSX/"):
			continue
		var short: String = n.trim_prefix(inside)
		var kind := short.get_extension().to_lower()
		var is_plain: bool = kind in reader.PLAIN or short.get_file() == "LICENSE"
		if short.get_file().to_lower() in LEFTOVERS or short.get_file().begins_with("._"):
			continue
		if not is_plain and not kind in reader.DATA:
			return {"why": "code", "with": {"file": short.left(80)}}
		if not _may_be_called(short, parcels):
			if is_plain:
				continue
			return {"why": "file_name", "with": {"file": short.left(80)}}
		if from.names[n] > most.get(kind, MOST_PLAIN):
			if is_plain:
				continue
			return {"why": "file_large", "with": {"file": short.left(80), "mb": most[kind] / 1048576}}
		take.append(short)
		bytes += from.names[n]
	if take.size() > MOST_FILES or bytes > MOST_BYTES:
		return {"why": "too_large"}
	var about := card_from(PackedByteArray())
	if "mod.json" in take and from.names[inside + "mod.json"] <= MOST_CARD:
		var raw = from.read.call(inside + "mod.json")
		if raw != null:
			about = card_from(raw)
	var id := ""
	for name in [about.id, root.get_file(), path.get_file().get_basename()]:
		if id == "" and parcels.is_name(name):
			id = name
	if id == "":
		return {"why": "no_id"}
	if id in ours or id == "scenario_box":
		return {"why": "ours", "with": {"name": id}}
	if bytes > _left:
		return {"why": "too_many"}
	_left -= bytes
	var to := "%s/adding/%s/%s" % [home, number, id]
	for short in take:
		var raw = from.read.call(inside + short)
		if raw == null or raw.size() != from.names[inside + short]:
			return {"why": from.zip.why if from.has("zip") and from.zip.why != "" else "damaged"}
		DirAccess.make_dir_recursive_absolute(to.path_join(short).get_base_dir())
		var f := FileAccess.open(to.path_join(short), FileAccess.WRITE)
		if f == null or not raw.is_empty() and not f.store_buffer(raw):
			return {"why": "disk"}
		f.close()
		if f.get_error() != OK or FileAccess.get_size(to.path_join(short)) != raw.size():
			return {"why": "disk"}
	return about.merged({"id": id, "folder": to, "name": about.name if about.name != "" else id}, true)


static func _may_be_called(path: String, parcels) -> bool:
	if path.length() > 160 or path.count("/") > 5:
		return false
	for part in path.trim_suffix("." + path.get_extension()).split("/"):
		if parcels._part.search(part) == null or part.to_lower().strip_edges() in parcels.TAKEN:
			return false
	return true


func _judge(pack: Dictionary, job: RefCounted) -> void:
	var versions = load_part.call("share/versions.gd")
	var reader = job.reader
	var problems := []
	var titles := []
	pack["newer_box"] = ""
	if job.good:
		reader.language = language if language in reader.texts else reader.language
		for n in reader.scenarios:
			var title = reader.scenarios[n].get("title", n)
			titles.append(reader.words(title) if title is String else n)
			for f in job.checker.stops(n):
				if not f in problems:
					problems.append(f)
	else:
		problems = reader.found
	if not problems.is_empty():
		pack.newer_box = versions.newer_box(reader)
	pack["titles"] = titles
	pack["problems"] = problems.map(func(f): return "%s: %s" % [f.file, f.text])
	pack["lacks"] = pack.needs.filter(func(id): return not id in _installed)
	pack["change"] = "new"
	pack["news"] = []
	var old := _the_old_one(pack, _from_mods)
	if old.is_empty():
		return
	pack["had"] = {"version": old.version, "author": old.author, "place": old.place}
	pack["to"] = old.at if load_part.call("send/parcel.gd").is_name(old.at) else pack.id if not _is_taken(pack.id, "") else _name_beside(pack.id, "")
	var way: int = versions.compare(pack.version, old.version)
	if print_of(old.folder) == print_of(pack.folder):
		pack.change = "same"
	elif old.author.to_lower() != pack.author.to_lower():
		pack.change = "other"
	elif way == 0:
		pack.change = "changed"
	else:
		pack.change = "newer" if way > 0 else "older"
	if pack.change == "newer":
		pack.news = news(reader, old.version)


# The one that is here already: the same id, and the same maker if there is a choice.
func _the_old_one(pack: Dictionary, from_mods: Array) -> Dictionary:
	var found := []
	for place in places(from_mods):
		if not FileAccess.file_exists(place.folder.path_join("pack.json")):
			continue
		var c := card(place.folder)
		var at: String = place.folder.trim_suffix("/").get_file()
		if at == pack.id or c.id == pack.id:
			found.append(c.merged({"folder": place.folder, "at": at, "place": "added" if place.has("added") else "mods"}))
	for one in found:
		if one.author.to_lower() == pack.author.to_lower():
			return one
	return found[0] if not found.is_empty() else {}


## What the maker says is new, the newest first: [{"version", "text"}]. Only what came after `since`.
func news(reader, since := "") -> Array:
	var versions = load_part.call("share/versions.gd")
	var all = reader.pack.get("changes")
	if not all is Dictionary or all.size() > 200:
		return []
	var good: Array = all.keys().filter(func(v): return versions.is_good(v) and all[v] is String and (since == "" or versions.compare(v, since) > 0))
	good.sort_custom(func(a, b): return versions.compare(a, b) > 0)
	return good.slice(0, MOST_NEWS).map(func(v): return {"version": v, "text": reader.words(all[v])})


## One fingerprint for all files of a pack that count, to see whether two are the same.
static func print_of(folder: String) -> String:
	var lines := []
	_prints(folder.trim_suffix("/"), "", lines, 0)
	lines.sort()
	return "\n".join(lines).sha256_text()


static func _prints(folder: String, inside: String, lines: Array, deep: int) -> void:
	var dir := DirAccess.open(folder.path_join(inside))
	if dir == null or deep > 6 or inside == "dry":
		return
	for n in dir.get_files():
		if n.get_extension() in DATA and lines.size() < MOST_FILES:
			lines.append("%s %s" % [inside.path_join(n), FileAccess.get_sha256(folder.path_join(inside).path_join(n))])
	for n in dir.get_directories():
		if not dir.is_link(n):
			_prints(folder, inside.path_join(n), lines, deep + 1)


# --- Adding, going back, removing

## Puts a pack from `look` on the shelf, in the place of the one that is here or `beside` it. Gives the folder it is in now, or "" if
## the disk didn't allow it. Then everything is as before.
func add(pack: Dictionary, beside := false) -> String:
	var id: String = pack.id
	if beside:
		id = _name_beside(pack.id, pack.get("to", ""))
	elif pack.has("to"):
		id = pack.to
	if not str(pack.folder).begins_with(home + "/adding/"):
		return ""
	return "%s/added/%s" % [home, id] if _swap_in(pack.folder, id) else ""


func _name_beside(id: String, other: String) -> String:
	var i := 2
	while _is_taken("%s_%d" % [id.left(44), i], other):
		i += 1
	return "%s_%d" % [id.left(44), i]


func _is_taken(id: String, other: String) -> bool:
	return id == other or DirAccess.dir_exists_absolute("%s/added/%s" % [home, id]) or DirAccess.dir_exists_absolute("%s/replaced/%s" % [home, id])


# `from` takes the place of added/<id>, which goes to replaced/<id>.
func _swap_in(from: String, id: String) -> bool:
	var now := "%s/added/%s" % [home, id]
	var was_here := DirAccess.dir_exists_absolute(now)
	if was_here and not _put_aside(id):
		return false
	DirAccess.make_dir_recursive_absolute(home + "/added")
	if DirAccess.rename_absolute(from, now) == OK:
		return true
	if was_here and DirAccess.rename_absolute("%s/replaced/%s" % [home, id], now) == OK:
		_undo_aside(id)
	return false


# The version before that one waits in adding/ until the next look, in case a program such as a virus scanner holds one of the folders.
func _put_aside(id: String) -> bool:
	var before_it := "%s/replaced/%s" % [home, id]
	_throw_away("adding/before/" + id)
	DirAccess.make_dir_recursive_absolute(home + "/adding/before")
	DirAccess.make_dir_recursive_absolute(home + "/replaced")
	if DirAccess.dir_exists_absolute(before_it) and DirAccess.rename_absolute(before_it, "%s/adding/before/%s" % [home, id]) != OK:
		return false
	if DirAccess.rename_absolute("%s/added/%s" % [home, id], before_it) != OK:
		_undo_aside(id)
		return false
	var since := _since()
	since[id] = Time.get_unix_time_from_system()
	_write_since(since)
	return true


func _undo_aside(id: String) -> void:
	var kept := "%s/adding/before/%s" % [home, id]
	if DirAccess.dir_exists_absolute(kept):
		DirAccess.rename_absolute(kept, "%s/replaced/%s" % [home, id])


## Off the shelf. `back` brings it back for some time.
func remove(id: String) -> bool:
	return id in ids() and _put_aside(id)


## The version before takes the place of this one, and this one waits instead. Also brings back what was removed.
func back(id: String) -> bool:
	if before(id) == "" or not load_part.call("send/parcel.gd").is_name(id):
		return false
	_throw_away("adding/back")
	DirAccess.make_dir_recursive_absolute(home + "/adding/back")
	var aside := "%s/adding/back/%s" % [home, id]
	if DirAccess.rename_absolute("%s/replaced/%s" % [home, id], aside) != OK:
		return false
	if _swap_in(aside, id):
		return true
	DirAccess.rename_absolute(aside, "%s/replaced/%s" % [home, id])
	return false


## When the page opens: what was replaced long ago goes, and what was left half done.
func clean_up() -> void:
	_clear("adding")
	var since := _since()
	var now := Time.get_unix_time_from_system()
	var changed := false
	for id in _folders_in("replaced"):
		if not since.get(id) is float or since[id] > now + DAY:
			since[id] = now
			changed = true
		elif now - since[id] > DAYS * DAY:
			_throw_away("replaced/" + id)
			since.erase(id)
			changed = true
	if changed:
		_write_since(since)


func _since() -> Dictionary:
	var json := JSON.new()
	return json.data if json.parse(_small_file(home + "/replaced/since.json").get_string_from_utf8()) == OK and json.data is Dictionary else {}


func _write_since(since: Dictionary) -> void:
	load_part.call("format/writer.gd").new().save(home + "/replaced/since.json", since)


func _folders_in(what: String) -> Array:
	var dir := DirAccess.open(home + "/" + what)
	return Array(dir.get_directories()).filter(func(n): return not dir.is_link(n)) if dir != null else []


func _clear(what: String) -> void:
	for n in _folders_in(what):
		_throw_away(what + "/" + n)


func _throw_away(path: String) -> void:
	load_part.call("send/store.gd").throw_away(home, home + "/" + path, OURS)
